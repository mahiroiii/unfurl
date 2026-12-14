import {
  ALargeSmall,
  ChevronLeft,
  ChevronsLeft,
  ChevronsRight,
  List,
  Moon,
  Sun,
} from "lucide-react";
import { AnimatePresence, motion } from "motion/react";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import {
  addFont,
  getFile,
  listFonts,
  removeFont,
  updateBook,
} from "../library.js";
import { levelToLinear } from "../brightness.js";
import { bookTitle } from "../covers.js";
import { formatPercent } from "../format.js";
import {
  beginTurn,
  capturePage,
  isNative,
  onVolumeKey,
  system,
  useBack,
  useInsets,
} from "../native.js";
import { fontStack, setSettings, themeById, useSettings } from "../settings.js";
import { TitlePage } from "../shelf/CoverArt.jsx";
import { Range } from "../ui/controls.jsx";
import { toast } from "../ui/toast.jsx";
import {
  PageShot,
  Strips,
  pageLook,
  positionKey,
  readerPads,
  savedPosition,
} from "./PageShot.jsx";
import ReaderSettings from "./ReaderSettings.jsx";
import Toc from "./Toc.jsx";

// Reader animation setting → native page-turn style.
const TURN_STYLES = { sliding: "slide", overlay: "cover", mimical: "curl" };
const curlSupported = system.curlSupported();
const barSpring = { type: "spring", stiffness: 420, damping: 40 };

const frames = (count) =>
  new Promise((resolve) => {
    const step = () => (--count <= 0 ? resolve() : requestAnimationFrame(step));
    requestAnimationFrame(step);
  });
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export default function Reader({
  book,
  cover,
  catalog,
  page,
  pageRect,
  onClose,
  onRecord,
}) {
  const { t, i18n } = useTranslation();
  const settings = useSettings();
  const insets = useInsets();
  const theme = themeById(settings.theme);
  const scroll = settings.readerMode === "scroll";
  const title = bookTitle(book);
  const look = pageLook(settings, insets);

  const [frameKey, setFrameKey] = useState(0);
  const [status, setStatus] = useState("loading");
  const [opened, setOpened] = useState(false);
  // A cached page also gives the chapter and page lines, so nothing on
  // screen changes when the real page replaces it.
  const [loc, setLoc] = useState(() => ({
    chapter: page?.chapter || "",
    page: page?.page || 0,
    total: page?.total || 0,
    percentage: page ? page.percentage : book.progress || 0,
  }));
  const [chapters, setChapters] = useState([]);
  const [bars, setBars] = useState(false);
  const [panel, setPanel] = useState(null);
  const [seek, setSeek] = useState(null);
  const [fonts, setFonts] = useState([]);

  const frame = useRef(null);
  const ctrl = useRef(null);
  const loadId = useRef(0);
  const turnState = useRef(null);
  const queued = useRef(0);
  const busy = useRef(false);
  const seekRef = useRef(null);
  const pending = useRef(null);
  const saveTimer = useRef(0);
  const appliedStyle = useRef("");
  const onRecordRef = useRef(onRecord);
  onRecordRef.current = onRecord;
  const insetsRef = useRef(insets);
  insetsRef.current = insets;
  const positionRef = useRef(savedPosition(book.id));
  // The position and look of the page picture now in the cache.
  const shotRef = useRef(
    book.page ? { at: book.page.at, look: book.page.look } : null
  );
  const shotTimer = useRef(0);
  const closing = useRef(false);

  const { top: padTop, bottom: padBottom } = readerPads(insets);
  const style = useMemo(
    () => ({
      bg: theme.bg,
      fg: theme.fg,
      dark: theme.dark,
      fontSize: settings.fontSize,
      lineHeight: settings.lineHeight,
      letterSpacing: settings.letterSpacing,
      paraSpacing: settings.paraSpacing,
      fontFamily: fontStack(settings.fontFamily),
      justify: settings.justify,
      indent: settings.indent,
      bold: settings.bold,
      scroll,
      padTop,
      padBottom,
      padX: settings.margin,
      accent: theme.dark ? "rgba(142,166,255,0.38)" : "rgba(61,99,221,0.24)",
    }),
    [
      theme,
      settings.fontSize,
      settings.lineHeight,
      settings.letterSpacing,
      settings.paraSpacing,
      settings.fontFamily,
      settings.justify,
      settings.indent,
      settings.bold,
      settings.margin,
      scroll,
      padTop,
      padBottom,
    ]
  );
  const styleKey = JSON.stringify([
    style.bg,
    style.fg,
    style.fontSize,
    style.lineHeight,
    style.letterSpacing,
    style.paraSpacing,
    style.fontFamily,
    style.justify,
    style.indent,
    style.bold,
    fonts.map((font) => font.name),
  ]);

  const live = useRef(null);
  live.current = {
    status,
    bars,
    panel,
    settings,
    theme,
    style,
    styleKey,
    fonts,
    loc,
    look,
  };

  // ---------------------------------------------------------------- progress

  // The newest record this reader has saved, handed to the shelf on close.
  const saved = useRef(null);

  const flush = useCallback(() => {
    clearTimeout(saveTimer.current);
    saveTimer.current = 0;
    const patch = pending.current;
    pending.current = null;
    if (!patch) return Promise.resolve(null);
    return updateBook(book.id, patch)
      .then((record) => (saved.current = record || saved.current))
      .catch(() => null);
  }, [book.id]);

  const locate = useCallback(
    (next) => {
      setLoc({
        chapter: next.chapter || "",
        page: next.page || 0,
        total: next.total || 0,
        percentage: next.percentage || 0,
      });
      positionRef.current = next.position;
      try {
        localStorage.setItem("position/" + book.id, JSON.stringify(next.position));
      } catch {
        // Storage full: the position is still kept in the book record.
      }
      pending.current = {
        progress: next.percentage || 0,
        chapter: next.chapter || "",
        lastRead: Date.now(),
      };
      if (!saveTimer.current) saveTimer.current = setTimeout(flush, 1500);
    },
    [book.id, flush]
  );

  useEffect(
    () => () => {
      // Progress saved while reading has not reached the shelf yet.
      flush().then(() => saved.current && onRecordRef.current?.(saved.current));
    },
    [flush]
  );

  // ---------------------------------------------------------------- loading

  const gesture = useRef(null);
  const load = useCallback(async () => {
    const element = frame.current;
    const id = ++loadId.current;
    const alive = () => id === loadId.current;
    try {
      const [file, fontList] = await Promise.all([
        getFile(book.id),
        listFonts().catch(() => []),
      ]);
      if (!alive()) return;
      if (!file) throw new Error("The book file is missing");
      setFonts(fontList);
      appliedStyle.current = live.current.styleKey;
      const controller = await element.contentWindow.openLocalBook(
        file,
        book.format,
        savedPosition(book.id),
        {
          style: live.current.style,
          fonts: fontList,
          key: book.id,
          onLocation: (next) => alive() && locate(next),
          onGesture: (event) => alive() && gesture.current(event),
          onChapters: (next) => alive() && setChapters(next),
        }
      );
      if (!alive()) {
        controller?.destroy?.();
        return;
      }
      ctrl.current = controller;
      setChapters(controller.chapters || []);
      setStatus("ready");
      setOpened(true);
    } catch {
      if (alive()) setStatus("error");
    }
  }, [book.id, book.format, locate]);

  const reopen = useCallback(() => {
    loadId.current++;
    ctrl.current?.destroy?.();
    ctrl.current = null;
    turnState.current = null;
    queued.current = 0;
    busy.current = false;
    setStatus("loading");
    setFrameKey((key) => key + 1);
  }, []);

  // Typography applies live; geometry changes need a fresh layout.
  useEffect(() => {
    if (status !== "ready" || appliedStyle.current === styleKey) return undefined;
    const id = setTimeout(() => {
      appliedStyle.current = styleKey;
      ctrl.current
        ?.applyStyle({ ...live.current.style, fonts: live.current.fonts })
        .catch(() => {});
    }, 140);
    return () => clearTimeout(id);
  }, [styleKey, status]);

  const layoutKey = [padTop, padBottom, settings.margin, scroll].join("|");
  const layoutRef = useRef(layoutKey);
  useEffect(() => {
    if (layoutRef.current === layoutKey) return undefined;
    const id = setTimeout(() => {
      layoutRef.current = layoutKey;
      reopen();
    }, 420);
    return () => clearTimeout(id);
  }, [layoutKey, reopen]);

  useEffect(() => {
    let timer = 0;
    let size = innerWidth + "x" + innerHeight;
    const onResize = () => {
      if (timer) return;
      timer = setTimeout(() => {
        timer = 0;
        const next = innerWidth + "x" + innerHeight;
        if (next === size) return;
        size = next;
        reopen();
      }, 350);
    };
    addEventListener("resize", onResize);
    return () => {
      removeEventListener("resize", onResize);
      clearTimeout(timer);
    };
  }, [reopen]);

  // ---------------------------------------------------------------- turning

  const edge = useCallback(
    (direction) =>
      toast(t(direction > 0 ? "Last page" : "First page"), {
        id: "edge",
        duration: 1500,
      }),
    [t]
  );

  const instantTurn = useCallback(
    async (direction) => {
      const controller = ctrl.current;
      if (!controller || busy.current) return;
      busy.current = true;
      try {
        if (!(await controller.turn(direction))) edge(direction);
      } catch {
        // A failed turn leaves the current page in place.
      } finally {
        busy.current = false;
      }
    },
    [edge]
  );

  /**
   * Native turns run in four steps: Android snapshots the page, the engine
   * turns underneath the snapshot, Android animates the snapshot away, and
   * a cancelled drag turns back before the snapshot is removed.
   */
  const turn = useCallback(
    function turn(direction, drag = false) {
      const controller = ctrl.current;
      const { status, settings, theme } = live.current;
      if (!controller || status !== "ready") return;
      const animated =
        isNative &&
        settings.animation !== "none" &&
        settings.readerMode !== "scroll";
      if (!animated) {
        instantTurn(direction);
        return;
      }
      const current = turnState.current;
      if (busy.current || (current && current.stage !== "animating")) {
        if (!drag) queued.current = direction;
        return;
      }
      let kind = TURN_STYLES[settings.animation] || "slide";
      if (kind === "curl" && !curlSupported) kind = "slide";
      const state = { stage: "capture", turned: false };
      turnState.current = state;
      const runQueued = () => {
        const next = queued.current;
        queued.current = 0;
        if (next) turn(next);
      };
      const handle = beginTurn(
        { style: kind, direction, paper: theme.bg, drag },
        async (event) => {
          if (event === "ready") {
            state.stage = "turning";
            let changed = false;
            try {
              changed = await controller.turn(direction);
            } catch {
              changed = false;
            }
            state.turned = changed;
            if (!changed) {
              queued.current = 0;
              handle.end();
              edge(direction);
              return;
            }
            await frames(2);
            state.stage = "animating";
            handle.run();
            runQueued();
          } else if (event === "cancelled") {
            if (state.turned) {
              try {
                await controller.turn(-direction);
              } catch {
                // The snapshot is removed either way.
              }
              await frames(2);
            }
            handle.end();
          } else if (event === "failed") {
            if (turnState.current === state) turnState.current = null;
            instantTurn(direction);
          } else if (event === "done") {
            if (turnState.current === state) turnState.current = null;
            runQueued();
          }
        }
      );
      if (!handle) {
        turnState.current = null;
        instantTurn(direction);
      }
    },
    [edge, instantTurn]
  );

  gesture.current = (event) => {
    const { status, bars, settings } = live.current;
    if (status !== "ready") return;
    const scrolling = settings.readerMode === "scroll";
    const nativeDrag = isNative && settings.animation !== "none" && !scrolling;
    if (event.type === "tap") {
      if (bars) setBars(false);
      else if (!scrolling && event.x < 0.3) turn(-1);
      else if (!scrolling && event.x > 0.7) turn(1);
      else setBars(true);
    } else if (event.type === "dragstart" && nativeDrag) {
      setBars(false);
      turn(event.dir, true);
    } else if (event.type === "swipe" && !nativeDrag && !scrolling) {
      setBars(false);
      turn(event.dir);
    }
  };

  useEffect(
    () =>
      onVolumeKey((direction) => {
        setBars(false);
        turn(direction);
      }),
    [turn]
  );

  async function navigate(action) {
    const controller = ctrl.current;
    if (!controller || busy.current || turnState.current) return;
    busy.current = true;
    try {
      await action(controller);
    } catch {
      // Navigation failures keep the current page.
    } finally {
      busy.current = false;
    }
  }

  function commitSeek() {
    const value = seekRef.current;
    if (value == null) return;
    seekRef.current = null;
    setSeek(null);
    navigate((controller) => controller.goToPercent(value));
  }

  // ---------------------------------------------------------------- page cache

  // A picture of the page is kept for the next time this book opens. It is
  // taken once the page has stayed put with nothing drawn over it.
  const shotFresh = useCallback(() => {
    const shot = shotRef.current;
    return (
      !!shot &&
      shot.look === live.current.look &&
      shot.at === positionKey(positionRef.current)
    );
  }, []);

  const quiet = useCallback(() => {
    const { status, bars, panel } = live.current;
    return (
      status === "ready" &&
      !bars &&
      !panel &&
      seekRef.current == null &&
      !turnState.current &&
      !busy.current &&
      !document.querySelector(".toast")
    );
  }, []);

  const takeShot = useCallback(async () => {
    const { look, loc } = live.current;
    const { top, bottom } = readerPads(insetsRef.current);
    const at = positionKey(positionRef.current);
    const width = innerWidth;
    const height = innerHeight;
    if (!(await capturePage(book.id, top, height - bottom))) return false;
    // The page moved on while the picture was being saved.
    if (live.current.look !== look || positionKey(positionRef.current) !== at)
      return false;
    shotRef.current = { at, look };
    const record = await updateBook(book.id, {
      page: {
        v: Date.now(),
        look,
        at,
        w: width,
        h: height,
        top,
        bottom,
        chapter: loc.chapter,
        page: loc.page,
        total: loc.total,
        percentage: loc.percentage,
      },
    }).catch(() => null);
    if (record) {
      saved.current = record;
      onRecordRef.current?.(record);
    }
    return true;
  }, [book.id]);

  useEffect(() => {
    if (!isNative || status !== "ready" || bars || panel || seek != null)
      return undefined;
    const attempt = () => {
      if (shotFresh()) return;
      if (quiet()) takeShot();
      else shotTimer.current = setTimeout(attempt, 500);
    };
    shotTimer.current = setTimeout(attempt, 700);
    return () => clearTimeout(shotTimer.current);
  }, [status, bars, panel, seek, loc, look, shotFresh, quiet, takeShot]);

  // Leaving right after a page turn: let the turn land, then take the
  // picture, so the book closes over the page on screen and opens on it
  // next time.
  const close = useCallback(async () => {
    if (closing.current) return;
    closing.current = true;
    clearTimeout(shotTimer.current);
    if (isNative) {
      for (let i = 0; i < 16 && (turnState.current || busy.current); i++)
        await sleep(50);
      if (!shotFresh() && quiet())
        await Promise.race([takeShot(), sleep(700)]);
    }
    onClose();
  }, [onClose, shotFresh, quiet, takeShot]);

  // ---------------------------------------------------------------- system

  useEffect(() => {
    system.theme(theme.dark, theme.bg);
  }, [theme]);
  useEffect(() => {
    system.keepAwake(settings.keepAwake);
    return () => system.keepAwake(false);
  }, [settings.keepAwake]);
  useEffect(() => {
    system.volumeKeys(settings.volumeKeys);
    return () => system.volumeKeys(false);
  }, [settings.volumeKeys]);
  useEffect(() => {
    system.immersive(settings.immersive && !bars && !panel);
  }, [settings.immersive, bars, panel]);
  useEffect(() => {
    const level = settings.brightnessLevel;
    system.brightness(level < 0 ? -1 : levelToLinear(level));
  }, [settings.brightnessLevel]);
  useEffect(
    () => () => {
      system.immersive(false);
      system.brightness(-1);
    },
    []
  );

  useBack(true, close);

  // ---------------------------------------------------------------- fonts

  async function addCustomFont(file) {
    const name = file.name
      .replace(/\.[^.]+$/, "")
      .replace(/["'\\<>;{}()]/g, "")
      .trim()
      .slice(0, 48);
    try {
      if (!name) throw new Error("Unnamed font");
      const face = new FontFace(name, await file.arrayBuffer());
      await face.load();
      document.fonts.add(face);
      await addFont(name, file);
      setFonts(await listFonts());
      setSettings({ fontFamily: "custom:" + name });
    } catch {
      toast(t("Could not read font"));
    }
  }

  async function removeCustomFont(name) {
    try {
      await removeFont(name);
      setFonts(await listFonts());
      if (live.current.settings.fontFamily === "custom:" + name)
        setSettings({ fontFamily: "default" });
    } catch {
      toast(t("Error happened"));
    }
  }

  // ---------------------------------------------------------------- view

  const chapterIndex = useMemo(
    () =>
      loc.chapter
        ? chapters.findIndex((chapter) => chapter.label === loc.chapter)
        : -1,
    [chapters, loc.chapter]
  );
  const percent = seek ?? loc.percentage;
  const ready = status === "ready";

  function toggleNight() {
    const current = live.current.settings;
    setSettings({
      theme: theme.dark
        ? current.dayTheme || "paper"
        : current.nightTheme || "dusk",
    });
  }

  return (
    <div
      className={"reader" + (theme.dark ? " is-dark" : "")}
      style={{
        "--paper": theme.bg,
        "--ink": theme.fg,
        "--sub": theme.sub,
        "--pad-x": settings.margin + "px",
        "--raised": theme.dark
          ? "color-mix(in srgb, var(--ink) 16%, var(--paper))"
          : "#ffffff",
      }}
    >
      <iframe
        key={frameKey}
        ref={frame}
        className="reader-frame"
        src="/engine.html"
        title={title}
        onLoad={load}
      />
      <Strips
        chapter={loc.chapter || title}
        page={loc.page}
        total={loc.total}
        percentage={loc.percentage}
      />

      <AnimatePresence>
        {!ready && (
          <motion.div
            key="placeholder"
            className="rd-placeholder"
            initial={false}
            exit={{ opacity: 0 }}
            transition={{ duration: 0.32 }}
          >
            {!opened &&
              (page ? (
                <PageShot book={book} page={page} sync />
              ) : (
                <TitlePage
                  title={title}
                  author={book.author}
                  style={
                    pageRect && { ...pageRect, right: "auto", bottom: "auto" }
                  }
                />
              ))}
            {status === "loading" && (
              <span
                className={"spinner" + (page && !opened ? " spinner-late" : "")}
                role="status"
                aria-label={t("Loading")}
              />
            )}
            {status === "error" && (
              <div className="rd-error" role="alert">
                <p>{t("Could not open this book")}</p>
                <button type="button" className="btn btn-secondary" onClick={close}>
                  {t("Back")}
                </button>
              </div>
            )}
          </motion.div>
        )}
      </AnimatePresence>

      <AnimatePresence>
        {bars && ready && (
          <motion.header
            key="top"
            className="rd-bar rd-top"
            initial={{ y: "-105%" }}
            animate={{ y: 0 }}
            exit={{ y: "-105%" }}
            transition={barSpring}
          >
            <button
              type="button"
              className="icon-btn ghost"
              aria-label={t("Back")}
              onClick={close}
            >
              <ChevronLeft size={24} />
            </button>
            <div className="rd-title">
              <strong>{title}</strong>
              {loc.chapter && <span>{loc.chapter}</span>}
            </div>
            <button
              type="button"
              className="icon-btn ghost"
              aria-label={t("Content")}
              onClick={() => setPanel("toc")}
            >
              <List size={21} />
            </button>
          </motion.header>
        )}
        {bars && ready && (
          <motion.footer
            key="bottom"
            className="rd-bar rd-bottom"
            initial={{ y: "105%" }}
            animate={{ y: 0 }}
            exit={{ y: "105%" }}
            transition={barSpring}
          >
            <div className="rd-progress">
              <button
                type="button"
                className="icon-btn ghost"
                aria-label={t("Previous chapter")}
                onClick={() => navigate((controller) => controller.chapterStep(-1))}
              >
                <ChevronsLeft size={20} />
              </button>
              <div className="rd-seek">
                <Range
                  label={t("Progress")}
                  min={0}
                  max={1000}
                  step={1}
                  value={Math.round(percent * 1000)}
                  onChange={(value) => {
                    seekRef.current = value / 1000;
                    setSeek(value / 1000);
                  }}
                  onPointerUp={commitSeek}
                  onKeyUp={commitSeek}
                />
                <AnimatePresence>
                  {seek != null && (
                    <motion.output
                      className="rd-seek-label"
                      initial={{ opacity: 0, y: 4 }}
                      animate={{ opacity: 1, y: 0 }}
                      exit={{ opacity: 0 }}
                      style={{ left: `calc(11px + (100% - 22px) * ${seek})` }}
                    >
                      {formatPercent(seek, i18n.language, 1)}
                    </motion.output>
                  )}
                </AnimatePresence>
              </div>
              <button
                type="button"
                className="icon-btn ghost"
                aria-label={t("Next chapter")}
                onClick={() => navigate((controller) => controller.chapterStep(1))}
              >
                <ChevronsRight size={20} />
              </button>
            </div>
            <div className="rd-actions">
              <button type="button" onClick={() => setPanel("toc")}>
                <List size={21} />
                <span>{t("Content")}</span>
              </button>
              <button type="button" onClick={toggleNight}>
                {theme.dark ? <Sun size={21} /> : <Moon size={21} />}
                <span>{t(theme.dark ? "Day" : "Night")}</span>
              </button>
              <button type="button" onClick={() => setPanel("settings")}>
                <ALargeSmall size={22} />
                <span>{t("Settings")}</span>
              </button>
            </div>
          </motion.footer>
        )}
      </AnimatePresence>

      <Toc
        open={panel === "toc"}
        onClose={() => setPanel(null)}
        book={book}
        cover={cover}
        catalog={catalog}
        title={title}
        chapters={chapters}
        current={chapterIndex}
        percentage={loc.percentage}
        onJump={(index) => {
          setPanel(null);
          setBars(false);
          navigate((controller) => controller.jump(index));
        }}
      />
      <ReaderSettings
        open={panel === "settings"}
        onClose={() => setPanel(null)}
        fonts={fonts}
        onAddFont={addCustomFont}
        onRemoveFont={removeCustomFont}
      />
    </div>
  );
}
