import { Plus, Search, Settings2, X } from "lucide-react";
import {
  AnimatePresence,
  animate,
  motion,
  useMotionValue,
  useTransform,
} from "motion/react";
import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
  useSyncExternalStore,
} from "react";
import { useTranslation } from "react-i18next";
import {
  addBook,
  getCover,
  getFile,
  listBooks,
  removeBook,
  updateBook,
} from "./library.js";
import { bookTitle, originalTitle } from "./covers.js";
import { enrichBook, formatOf } from "./importer.js";
import { dropPage, system, useBack, useInsets } from "./native.js";
import { getSettings, themeById, useSettings } from "./settings.js";
import { cachedPage, pageLook } from "./reader/PageShot.jsx";
import Reader from "./reader/Reader.jsx";
import BookPanel from "./shelf/BookPanel.jsx";
import Grid from "./shelf/Grid.jsx";
import Shelf3D from "./shelf/Shelf3D.jsx";
import { BookSheet, LibrarySheet } from "./shelf/sheets.jsx";
import { Toaster, dismiss, toast } from "./ui/toast.jsx";

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const nextFrame = () => new Promise((resolve) => requestAnimationFrame(resolve));
const recency = (book) => Math.max(book.lastRead || 0, book.added || 0);

function sortIds(books, sort, language) {
  const list = [...books];
  if (sort === "title") {
    const collator = new Intl.Collator(language, { numeric: true });
    list.sort((a, b) => collator.compare(bookTitle(a), bookTitle(b)));
  } else if (sort === "added") {
    list.sort((a, b) => (b.added || 0) - (a.added || 0));
  } else {
    list.sort((a, b) => recency(b) - recency(a));
  }
  return list.map((book) => book.id);
}

const darkQuery = matchMedia("(prefers-color-scheme: dark)");
const subscribeDark = (listener) => {
  darkQuery.addEventListener("change", listener);
  return () => darkQuery.removeEventListener("change", listener);
};

function EmptyState({ onImport }) {
  const { t } = useTranslation();
  return (
    <motion.div
      className="empty"
      initial={{ opacity: 0, y: 14 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.45, ease: [0.22, 1, 0.36, 1] }}
    >
      <div className="empty-books" aria-hidden="true">
        <i />
        <i />
        <i />
        <i />
      </div>
      <h2>{t("Your shelf is empty")}</h2>
      <p>{t("Import EPUB, PDF, TXT and more to start reading")}</p>
      <button type="button" className="btn btn-primary" onClick={onImport}>
        <Plus size={19} />
        {t("Import books")}
      </button>
    </motion.div>
  );
}

export default function App() {
  const { t, i18n } = useTranslation();
  const settings = useSettings();
  const insets = useInsets();
  const systemDark = useSyncExternalStore(subscribeDark, () => darkQuery.matches);
  const dark =
    settings.appearance === "system" ? systemDark : settings.appearance === "dark";

  const [books, setBooks] = useState(null);
  const [order, setOrder] = useState([]);
  const [covers, setCovers] = useState({});
  const [focusId, setFocusId] = useState(null);
  const [searching, setSearching] = useState(false);
  const [query, setQuery] = useState("");
  const [librarySheet, setLibrarySheet] = useState(false);
  const [detailId, setDetailId] = useState(null);
  const [reading, setReading] = useState(null);
  // Where the opened book's first page ended up on screen; the reader's
  // loading page takes the same place so the hand-over is seamless.
  const [pageRect, setPageRect] = useState(null);
  // The cached picture of the page the opened book was left on, if any: the
  // book opens onto it and the reader shows it until the real page is ready.
  const [readingPage, setReadingPage] = useState(null);
  // The focused book once the shelf has settled on it.
  const [restingId, setRestingId] = useState(null);
  const [phase, setPhase] = useState("shelf"); // shelf | opening | reading | closing
  const openProgress = useMotionValue(0);
  const picker = useRef(null);
  const phaseRef = useRef(phase);
  phaseRef.current = phase;
  const insetsRef = useRef(insets);
  insetsRef.current = insets;
  const orderRef = useRef(order);
  orderRef.current = order;
  const booksRef = useRef(books);
  booksRef.current = books;

  // ---------------------------------------------------------------- theme

  useEffect(() => {
    const root = document.documentElement;
    if (settings.appearance === "system") delete root.dataset.theme;
    else root.dataset.theme = settings.appearance;
  }, [settings.appearance]);

  useEffect(() => {
    if (phase === "shelf" || phase === "closing")
      system.theme(dark, dark ? "#16181C" : "#EEF1F5");
  }, [dark, phase]);

  // ---------------------------------------------------------------- library

  const showCover = useCallback((id, blob) => {
    if (!blob) return;
    const url = URL.createObjectURL(blob);
    setCovers((map) => {
      if (map[id]) setTimeout(() => URL.revokeObjectURL(map[id]), 1000);
      return { ...map, [id]: url };
    });
  }, []);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      let list = [];
      try {
        list = await listBooks();
      } catch {
        toast(t("Error happened"));
      }
      if (cancelled) return;
      const ids = sortIds(list, getSettings().sort, i18n.language);
      setBooks(list);
      setOrder(ids);
      setFocusId(ids[0] || null);
      for (const book of list) {
        if (!book.hasCover) continue;
        try {
          const blob = await getCover(book.id);
          if (!cancelled) showCover(book.id, blob);
        } catch {
          // The generated cover is shown instead.
        }
      }
    })();
    return () => {
      cancelled = true;
    };
  }, []); // eslint-disable-line react-hooks/exhaustive-deps

  const replaceBook = useCallback((record) => {
    setBooks((list) => {
      const rest = (list || []).filter((book) => book.id !== record.id);
      return [...rest, record];
    });
  }, []);

  // Books from the first offline build only know their file name: read their
  // titles, authors and covers in the background, one at a time.
  const migrating = useRef(false);
  useEffect(() => {
    if (!books || migrating.current) return;
    const pending = books.filter((book) => !book.metaVersion);
    if (!pending.length) return;
    migrating.current = true;
    (async () => {
      for (const book of pending) {
        while (phaseRef.current !== "shelf") await sleep(800);
        try {
          const file = await getFile(book.id);
          if (!file) continue;
          const result = await enrichBook(book, file);
          replaceBook(result.book);
          showCover(book.id, result.cover);
        } catch {
          // Keep the file name; the next launch will try again.
        }
        await sleep(150);
      }
      migrating.current = false;
    })();
  }, [books, replaceBook, showCover]);

  const sortRef = useRef(settings.sort);
  useEffect(() => {
    if (!books || sortRef.current === settings.sort) return;
    sortRef.current = settings.sort;
    setOrder(sortIds(books, settings.sort, i18n.language));
  }, [settings.sort, books, i18n.language]);

  const importFiles = useCallback(
    async (files) => {
      if (!files.length) return;
      let added = 0;
      let unsupported = 0;
      let failed = 0;
      let focus = null;
      for (let i = 0; i < files.length; i++) {
        const file = files[i];
        toast(
          files.length > 1
            ? t("Importing {{current}}/{{total}}", {
                current: i + 1,
                total: files.length,
              })
            : t("Loading"),
          { id: "import", duration: 0 }
        );
        const format = formatOf(file.name);
        if (!format) {
          unsupported++;
          continue;
        }
        try {
          const { book, isNew } = await addBook(file, format);
          focus = book.id;
          if (!isNew) {
            if (files.length === 1) toast(t("Already in your library"));
            continue;
          }
          const result = await enrichBook(book, file);
          added++;
          const list = [
            ...(booksRef.current || []).filter((entry) => entry.id !== book.id),
            result.book,
          ];
          booksRef.current = list;
          setBooks(list);
          setOrder(sortIds(list, getSettings().sort, i18n.language));
          showCover(book.id, result.cover);
        } catch {
          failed++;
        }
      }
      dismiss("import");
      if (added) toast(t("Imported {{count}} books", { count: added }));
      if (unsupported) toast(t("Unsupported file format"));
      if (failed) toast(t("Failed to import"));
      if (focus) setFocusId(focus);
    },
    [t, i18n.language, showCover]
  );

  const deleteBook = useCallback(
    async (book) => {
      try {
        await removeBook(book.id);
      } catch {
        toast(t("Error happened"));
        return;
      }
      dropPage(book.id);
      setDetailId(null);
      const ids = orderRef.current;
      const index = ids.indexOf(book.id);
      const next = ids.filter((id) => id !== book.id);
      setOrder(next);
      setFocusId(next[Math.min(Math.max(index, 0), next.length - 1)] ?? null);
      setBooks((list) => list.filter((entry) => entry.id !== book.id));
      setCovers((map) => {
        if (!map[book.id]) return map;
        const url = map[book.id];
        setTimeout(() => URL.revokeObjectURL(url), 1000);
        const rest = { ...map };
        delete rest[book.id];
        return rest;
      });
    },
    [t]
  );

  /** An empty name, or the original one, drops the custom title. */
  const renameBook = useCallback(
    async (book, title) => {
      const value = title.trim();
      const customTitle = value && value !== originalTitle(book) ? value : "";
      if (customTitle === (book.customTitle || "")) return;
      try {
        const updated = await updateBook(book.id, { customTitle });
        if (updated) replaceBook(updated);
      } catch {
        toast(t("Error happened"));
      }
    },
    [replaceBook, t]
  );

  // ---------------------------------------------------------------- views

  const byId = useMemo(
    () => new Map((books || []).map((book) => [book.id, book])),
    [books]
  );
  // Stable catalogue numbers (N01, NO.001) in the order books were added.
  const catalog = useMemo(() => {
    const list = [...(books || [])].sort(
      (a, b) => (a.added || 0) - (b.added || 0) || a.id.localeCompare(b.id)
    );
    return new Map(list.map((book, index) => [book.id, index]));
  }, [books]);
  const needle = query.trim().toLowerCase();
  const shelfBooks = useMemo(() => {
    const list = order.map((id) => byId.get(id)).filter(Boolean);
    if (!needle) return list;
    return list.filter((book) =>
      [bookTitle(book), book.title, book.author, book.name].some((value) =>
        value?.toLowerCase().includes(needle)
      )
    );
  }, [order, byId, needle]);
  const focused =
    shelfBooks.find((book) => book.id === focusId) || shelfBooks[0] || null;
  const threeD = settings.shelfStyle !== "grid";

  const focusedId = focused?.id;
  useEffect(() => {
    if (phase !== "shelf" || !focusedId) return undefined;
    const timer = setTimeout(() => setRestingId(focusedId), 250);
    return () => clearTimeout(timer);
  }, [focusedId, phase]);

  // The cached page inside the book being opened, read or closed, or else
  // the one the shelf rests on, so its picture has loaded before a tap
  // swings the cover open.
  const shotBook = reading
    ? byId.get(reading.id)
    : focused && focused.id === restingId
      ? focused
      : null;
  const shotPage =
    phase === "opening"
      ? readingPage
      : cachedPage(shotBook, pageLook(settings, insets));
  const shot = shotBook && shotPage ? { id: shotBook.id, page: shotPage } : null;

  // ---------------------------------------------------------------- reading

  const openBook = useCallback(
    (book) => {
      if (phaseRef.current !== "shelf") return;
      setDetailId(null);
      setFocusId(book.id);
      setReading(book);
      setPageRect(null);
      setReadingPage(
        cachedPage(book, pageLook(getSettings(), insetsRef.current))
      );
      if (getSettings().shelfStyle !== "grid") {
        setPhase("opening");
        animate(openProgress, 1, {
          duration: 1.05,
          ease: [0.55, 0.05, 0.25, 1],
        }).then(() => {
          const page = document.querySelector(
            `.book[data-id="${CSS.escape(book.id)}"] .face-page`
          );
          const rect = page?.getBoundingClientRect();
          if (rect) {
            const { left, top, width, height } = rect;
            setPageRect({ left, top, width, height });
          }
          setPhase("reading");
        });
      } else {
        setPhase("reading");
      }
    },
    [openProgress]
  );

  const closeBook = useCallback(async () => {
    if (phaseRef.current !== "reading") return;
    if (openProgress.get() > 0) {
      // The reader may have just saved the page on screen: let the shelf
      // render it and decode the picture, so the book closes over that page.
      await nextFrame();
      await nextFrame();
      const picture = document.querySelector(".face-page .page-shot img");
      if (picture)
        await Promise.race([picture.decode().catch(() => {}), sleep(300)]);
      setPhase("closing");
      animate(openProgress, 0, {
        duration: 0.95,
        delay: 0.12,
        ease: [0.45, 0, 0.2, 1],
      }).then(() => {
        setPhase("shelf");
        setReading(null);
      });
    } else {
      setPhase("shelf");
      setReading(null);
    }
  }, [openProgress]);

  const closeSearch = useCallback(() => {
    setSearching(false);
    setQuery("");
  }, []);
  useBack(searching && phase === "shelf", closeSearch);

  const chrome = useTransform(openProgress, [0, 0.3], [1, 0]);
  const chromeY = useTransform(openProgress, [0, 0.3], [0, 16]);
  const readerTheme = themeById(settings.theme);
  const detail = detailId ? byId.get(detailId) : null;

  return (
    <div
      className="app"
      style={{
        "--reader-paper": readerTheme.bg,
        "--reader-ink": readerTheme.fg,
      }}
    >
      <div
        className="library"
        style={{ visibility: phase === "reading" ? "hidden" : "visible" }}
        aria-hidden={phase === "reading"}
      >
        {books && books.length === 0 && (
          <EmptyState onImport={() => picker.current?.click()} />
        )}
        {books && books.length > 0 && shelfBooks.length === 0 && (
          <p className="no-results">{t("No matching books")}</p>
        )}
        {shelfBooks.length > 0 &&
          (threeD ? (
            <>
              <Shelf3D
                books={shelfBooks}
                covers={covers}
                catalog={catalog}
                spineStyle={settings.spineStyle}
                focusId={focusId}
                onFocus={setFocusId}
                onOpen={openBook}
                openProgress={openProgress}
                openingId={phase === "shelf" ? null : reading?.id}
                disabled={phase !== "shelf"}
                shot={shot}
              />
              {focused && (
                <BookPanel
                  book={focused}
                  catalog={catalog.get(focused.id) ?? 0}
                  onOpen={openBook}
                  onMore={(book) => setDetailId(book.id)}
                  style={{ opacity: chrome, y: chromeY }}
                />
              )}
            </>
          ) : (
            <Grid
              books={shelfBooks}
              covers={covers}
              catalog={catalog}
              onOpen={openBook}
              onMore={(book) => setDetailId(book.id)}
            />
          ))}

        <motion.header className="lib-header" style={{ opacity: chrome }}>
          <AnimatePresence mode="popLayout" initial={false}>
            {searching ? (
              <motion.div
                key="search"
                className="search-field"
                initial={{ opacity: 0, scale: 0.97 }}
                animate={{ opacity: 1, scale: 1 }}
                exit={{ opacity: 0, scale: 0.97 }}
                transition={{ duration: 0.2 }}
              >
                <Search size={18} aria-hidden="true" />
                <input
                  autoFocus
                  type="search"
                  value={query}
                  placeholder={t("Search books")}
                  aria-label={t("Search books")}
                  enterKeyHint="search"
                  onChange={(event) => setQuery(event.target.value)}
                />
                <button
                  type="button"
                  className="icon-btn ghost"
                  aria-label={t("Close")}
                  onClick={closeSearch}
                >
                  <X size={18} />
                </button>
              </motion.div>
            ) : (
              <motion.div
                key="title"
                className="lib-heading"
                initial={{ opacity: 0, y: -6 }}
                animate={{ opacity: 1, y: 0 }}
                exit={{ opacity: 0, y: -6 }}
                transition={{ duration: 0.2 }}
              >
                <h1>{t("Library")}</h1>
                <p>{t("{{count}} books", { count: books?.length || 0 })}</p>
              </motion.div>
            )}
          </AnimatePresence>
          {!searching && (
            <div className="lib-actions">
              <button
                type="button"
                className="icon-btn"
                aria-label={t("Search")}
                onClick={() => setSearching(true)}
              >
                <Search size={20} />
              </button>
              <button
                type="button"
                className="icon-btn"
                aria-label={t("Settings")}
                onClick={() => setLibrarySheet(true)}
              >
                <Settings2 size={20} />
              </button>
              <button
                type="button"
                className="icon-btn icon-btn-primary"
                aria-label={t("Import books")}
                onClick={() => picker.current?.click()}
              >
                <Plus size={22} />
              </button>
            </div>
          )}
        </motion.header>
      </div>

      <AnimatePresence>
        {phase === "reading" && reading && (
          <motion.div
            key={reading.id}
            className="reader-layer"
            initial={threeD ? false : { opacity: 0, scale: 1.03 }}
            animate={{ opacity: 1, scale: 1 }}
            exit={{ opacity: 0 }}
            transition={{ duration: 0.26, ease: [0.22, 1, 0.36, 1] }}
          >
            <Reader
              book={reading}
              cover={covers[reading.id]}
              catalog={catalog.get(reading.id) ?? 0}
              page={readingPage}
              pageRect={pageRect}
              onClose={closeBook}
              onRecord={replaceBook}
            />
          </motion.div>
        )}
      </AnimatePresence>

      <LibrarySheet open={librarySheet} onClose={() => setLibrarySheet(false)} />
      <BookSheet
        book={detail}
        cover={detail ? covers[detail.id] : null}
        catalog={detail ? catalog.get(detail.id) ?? 0 : 0}
        onClose={() => setDetailId(null)}
        onOpen={openBook}
        onDelete={deleteBook}
        onRename={renameBook}
      />
      <input
        ref={picker}
        type="file"
        multiple
        hidden
        onChange={(event) => {
          const files = Array.from(event.target.files || []);
          event.target.value = "";
          importFiles(files);
        }}
      />
      <Toaster />
    </div>
  );
}
