// The reader frame: opens a book with Koodo Reader's reading engine (kookit)
// and reports positions and gestures to the app.
//
// Derived from Koodo Reader (AGPL-3.0). Besides the two imports marked below,
// readerConfig(), renditionOptions() and loadFont() follow Koodo Reader's own
// code; each says where it comes from.
import { detect } from "chardet";
// From Koodo Reader: its reading engine and its CAJ to PDF converter.
import * as Kookit from "koodo-reader/src/assets/lib/kookit.min.js";
import { convertCajToPdf } from "koodo-reader/src/utils/file/cajUtil.ts";
import { readWebArchive } from "./mhtml.js";
import { TxtBook } from "./txt.js";
import { bindPull, Flow, glide, inMotion, watchScrolling } from "./scroll.js";
import "./engine.css";

// ------------------------------------------------------------------ styling

const toRgba = (hex) => {
  const value = parseInt(hex.slice(1), 16);
  return `rgba(${(value >> 16) & 255},${(value >> 8) & 255},${value & 255},1)`;
};

/**
 * Reader settings expressed as Koodo Reader's configuration keys.
 * From Koodo Reader: these keys, and the ConfigService shape in bookCss(), are
 * what its StyleHelper.getDefaultCss() reads (src/utils/reader/styleUtil.ts).
 */
function readerConfig(style) {
  const overwrite = style.dark ? "yes" : "no";
  return {
    fontSize: String(style.fontSize),
    lineHeight: String(style.lineHeight),
    letterSpacing: String(style.letterSpacing || 0),
    paraSpacing: String(style.paraSpacing || 0),
    fontFamily: style.fontFamily || "",
    subFontFamily: "",
    textColor: toRgba(style.fg),
    backgroundColor: toRgba(style.bg),
    textAlign: style.justify ? "Justify" : "",
    isBold: style.bold ? "yes" : "no",
    isIndent: style.indent ? "yes" : "no",
    isOverwriteText: overwrite,
    isOverwriteBackground: overwrite,
    isOverwriteLink: "no",
    isHyphenation: "no",
    isItalic: "no",
    isUnderline: "no",
    isShadow: "no",
    isMergeWord: "no",
    isOSNight: "no",
    appSkin: "",
    textOrientation: "",
    readerMode: style.scroll ? "scroll" : "single",
  };
}

function bookCss(style, key, format) {
  const config = readerConfig(style);
  const service = {
    getReaderConfig: (name) => config[name] ?? "",
    getAllListConfig: () => [],
    getObjectConfig: () => ({}),
    getItem: () => null,
  };
  const touch = style.scroll ? "pan-y" : "none";
  return (
    Kookit.StyleHelper.getDefaultCss(service, key) +
    `html,body{touch-action:${touch} !important;-webkit-tap-highlight-color:transparent;}` +
    // The indent and justify overrides would push lone images off-centre.
    `:is(p,div):has(>img:only-child,>svg:only-child,>a:only-child>img){text-indent:0 !important;text-align:center !important;}` +
    // Chapter headings ignore the justify setting: centred as books usually
    // set them, but flush left in plain text. The selector mirrors the
    // engine's own so it wins on order.
    `h1:not(.hide),h2,h3,h4,h5,h6{text-align:${format === "TXT" ? "start" : "center"} !important;text-indent:0 !important;}` +
    `::selection{background:${style.accent || "#f3a6a68c"}}`
  );
}

/** Page geometry and colours live on the engine document as CSS variables. */
function applyFrame(style) {
  const root = document.documentElement.style;
  root.setProperty("--page-bg", style.bg);
  root.setProperty("--page-fg", style.fg);
  root.setProperty("--pad-top", style.padTop + "px");
  root.setProperty("--pad-bottom", style.padBottom + "px");
  root.setProperty("--pad-left", style.padLeft + "px");
  root.setProperty("--pad-right", style.padRight + "px");
  document.documentElement.classList.toggle("dark", !!style.dark);
}

/** The part of the frame that holds the text, set up to scroll if it has to. */
function pageArea(style, scrolls) {
  const area = document.querySelector("#page-area");
  document.documentElement.classList.toggle("scrolls", scrolls);
  // The engine takes the width of the area for that of the text, but a
  // scrolling one reaches across the margins as well.
  if (scrolls)
    Object.defineProperty(area, "clientWidth", {
      get: () => window.innerWidth - style.padLeft - style.padRight,
    });
  return area;
}

// Follows Koodo Reader's font loading in src/utils/reader/styleUtil.ts. Only
// the imported font in use is loaded: `style.font` is its { name, url }.
async function loadFont(rendition, style) {
  if (!style.font || !rendition?.displayFontUrl) return;
  try {
    await rendition.displayFontUrl(style.font.name, style.font.url);
  } catch {
    // A broken font file must not keep the book from rendering.
  }
}

// ------------------------------------------------------------------ gestures

const boundDocs = new WeakSet();

const selected = (doc) => {
  const selection = doc.getSelection?.();
  return !!selection && !selection.isCollapsed && !!selection.toString().trim();
};

// Books lie in frames of their own, so a touch in the margin reaches another
// document than the one that holds the selection.
const selectable = new Set();
const hasSelection = () => [...selectable].some(selected);
const clearSelections = () => {
  for (const doc of selectable) if (selected(doc)) doc.getSelection().removeAllRanges();
};

/** Translates a point inside a nested book frame to this window. */
function toEngine(doc, x, y) {
  let view = doc.defaultView;
  while (view && view !== window && view.frameElement) {
    const rect = view.frameElement.getBoundingClientRect();
    x += rect.left;
    y += rect.top;
    view = view.parent;
  }
  return { x, y };
}

function bindGestures(doc, emit) {
  if (!doc || boundDocs.has(doc)) return;
  boundDocs.add(doc);
  let start = null;
  doc.addEventListener(
    "pointerdown",
    (event) => {
      if (!event.isPrimary || event.button > 0) return;
      start = {
        id: event.pointerId,
        x: event.clientX,
        y: event.clientY,
        time: performance.now(),
        // A touch on moving text is there to stop it.
        drag: inMotion() ? "stop" : "",
      };
    },
    { passive: true }
  );
  doc.addEventListener(
    "pointermove",
    (event) => {
      if (!start || event.pointerId !== start.id || start.drag) return;
      // After a long press the same finger goes on to extend the selection.
      if (hasSelection()) return;
      const dx = event.clientX - start.x;
      const dy = event.clientY - start.y;
      if (Math.abs(dx) > 12 && Math.abs(dx) > Math.abs(dy) * 1.25) {
        start.drag = "x";
        emit({ type: "dragstart", dir: dx < 0 ? 1 : -1 });
      } else if (Math.abs(dy) > 12 && Math.abs(dy) > Math.abs(dx)) {
        start.drag = "y";
      }
    },
    { passive: true }
  );
  doc.addEventListener("pointerup", (event) => {
    if (!start || event.pointerId !== start.id) return;
    const gesture = start;
    start = null;
    const dx = event.clientX - gesture.x;
    const dy = event.clientY - gesture.y;
    if (gesture.drag === "x") {
      emit({ type: "swipe", dir: dx < 0 ? 1 : -1 });
      return;
    }
    if (gesture.drag) return;
    if (Math.hypot(dx, dy) > 10 || performance.now() - gesture.time > 450) return;
    if (hasSelection()) {
      // A tap beside the selection only puts it away. In the book itself the
      // browser does that; in the margin it is up to us.
      if (!selected(doc)) clearSelections();
      return;
    }
    if (event.target?.closest?.("a[href], button, input, textarea, select")) return;
    const point = toEngine(doc, event.clientX, event.clientY);
    emit({
      type: "tap",
      x: point.x / window.innerWidth,
      y: point.y / window.innerHeight,
    });
  });
  doc.addEventListener("pointercancel", () => {
    start = null;
  });
}

function bindAll(rendition, emit, describe) {
  const scrolls = document.documentElement.classList.contains("scrolls");
  const gestures = (doc) => {
    bindGestures(doc, emit);
    if (scrolls)
      bindPull(doc, document.querySelector("#page-area"), (dir) => emit({ type: "pull", dir }));
  };
  const bind = (doc) => {
    gestures(doc);
    bindSelection(doc, emit, describe);
  };
  gestures(document);
  for (const doc of rendition?.getAllDocuments?.() || []) bind(doc);
  for (const frame of document.querySelectorAll("iframe")) {
    try {
      bind(frame.contentDocument);
    } catch {
      // Cross-origin frames are not expected; ignore them.
    }
  }
}

// ------------------------------------------------------------------ selection

const selectionDocs = new WeakSet();

/** The part of a range that is on screen, as a box in this window. */
function visibleBox(doc, range) {
  const { x, y } = toEngine(doc, 0, 0);
  const view = document.querySelector("#page-area").getBoundingClientRect();
  const box = { left: Infinity, top: Infinity, right: -Infinity, bottom: -Infinity };
  for (const rect of Array.from(range.getClientRects()).slice(0, 400)) {
    const left = Math.max(view.left, x + rect.left);
    const top = Math.max(view.top, y + rect.top);
    const right = Math.min(view.right, x + rect.right);
    const bottom = Math.min(view.bottom, y + rect.bottom);
    if (right <= left || bottom <= top) continue;
    box.left = Math.min(box.left, left);
    box.top = Math.min(box.top, top);
    box.right = Math.max(box.right, right);
    box.bottom = Math.max(box.bottom, bottom);
  }
  return box.left === Infinity ? null : box;
}

// Reports the selection of each document anew, once the text has moved.
const reports = new Set();
const reportSelections = () => reports.forEach((report) => report());

/**
 * Reports selected text and where it is. `describe` adds what the book knows
 * about it; `first` tells it that a long press has just picked a word, before
 * the reader adjusts the selection.
 */
function bindSelection(doc, emit, describe) {
  if (!doc || selectionDocs.has(doc)) return;
  selectionDocs.add(doc);
  selectable.add(doc);
  let timer = 0;
  let shown = false;
  let picked = "";
  const report = () => {
    timer = 0;
    const selection = doc.getSelection?.();
    const text = selected(doc) ? selection.toString() : "";
    const range = text ? selection.getRangeAt(0) : null;
    const box = range && visibleBox(doc, range);
    if (!box) {
      if (shown) emit({ type: "selection", text: "" });
      shown = false;
      return;
    }
    const key = [text, range.startOffset, range.endOffset].join("|");
    if (!shown) picked = key;
    shown = true;
    emit({
      type: "selection",
      text,
      box,
      ...describe?.(doc, range, key === picked),
    });
  };
  reports.add(report);
  doc.addEventListener("selectionchange", () => {
    clearTimeout(timer);
    timer = setTimeout(report, 90);
  });
}

// ------------------------------------------------------------------ PDF

let pdfjsLoader = null;
async function pdfjs() {
  if (!pdfjsLoader) {
    pdfjsLoader = import("/lib/pdfjs/pdf.mjs").then((module) => {
      module.GlobalWorkerOptions.workerSrc = "/lib/pdfjs/pdf.worker.mjs";
      return module;
    });
  }
  return pdfjsLoader;
}

async function loadPdf(data) {
  const lib = await pdfjs();
  return lib.getDocument({
    data,
    cMapUrl: "/lib/pdfjs/cmaps/",
    cMapPacked: true,
    standardFontDataUrl: "/lib/pdfjs/standard_fonts/",
    isEvalSupported: false,
  }).promise;
}

async function pdfOutline(pdf) {
  const items = [];
  async function walk(nodes, level) {
    for (const node of nodes || []) {
      let page = null;
      try {
        const dest =
          typeof node.dest === "string"
            ? await pdf.getDestination(node.dest)
            : node.dest;
        if (dest?.[0]) page = (await pdf.getPageIndex(dest[0])) + 1;
      } catch {
        page = null;
      }
      if (page) items.push({ label: node.title, level, page });
      await walk(node.items, level + 1);
    }
  }
  try {
    await walk(await pdf.getOutline(), 0);
  } catch {
    return [];
  }
  return items;
}

async function openPDF(data, saved, options) {
  const pdf = await loadPdf(data);
  const area = pageArea(options.style, false);
  const canvas = document.createElement("canvas");
  canvas.className = "pdf-page";
  canvas.hidden = true; // until there is something on it
  area.append(canvas);
  const outline = await pdfOutline(pdf);
  let page = Math.min(Math.max(1, Number(saved?.page) || 1), pdf.numPages);
  let task = null;
  async function draw(number) {
    page = Math.min(Math.max(1, number), pdf.numPages);
    const sheet = await pdf.getPage(page);
    const size = sheet.getViewport({ scale: 1 });
    const scale = Math.min(
      area.clientWidth / size.width,
      area.clientHeight / size.height
    );
    const viewport = sheet.getViewport({
      scale: scale * Math.min(devicePixelRatio, 3),
    });
    task?.cancel();
    const target = document.createElement("canvas");
    target.width = Math.ceil(viewport.width);
    target.height = Math.ceil(viewport.height);
    task = sheet.render({ canvasContext: target.getContext("2d"), viewport });
    try {
      await task.promise;
    } catch (error) {
      if (error?.name === "RenderingCancelledException") return;
      throw error;
    }
    canvas.width = target.width;
    canvas.height = target.height;
    canvas.style.width = size.width * scale + "px";
    canvas.style.height = size.height * scale + "px";
    canvas.getContext("2d").drawImage(target, 0, 0);
    canvas.hidden = false;
    sheet.cleanup();
    const chapterIndex = outline.findLastIndex((item) => item.page <= page);
    options.onLocation({
      position: { page },
      chapter: outline[chapterIndex]?.label || "",
      chapterIndex,
      page,
      total: pdf.numPages,
      percentage: pdf.numPages > 1 ? (page - 1) / (pdf.numPages - 1) : 1,
    });
  }
  await draw(page);
  bindGestures(document, options.onGesture);
  return {
    chapters: outline.map((item) => ({ label: item.label, level: item.level })),
    async turn(step) {
      const before = page;
      await draw(page + step);
      return page !== before;
    },
    jump: (index) => draw(outline[index].page),
    goToPercent: (fraction) =>
      draw(Math.round(fraction * (pdf.numPages - 1)) + 1),
    chapterStep: (step) => draw(page + step * 10),
    async applyStyle(style) {
      applyFrame(style);
    },
    destroy: () => pdf.destroy(),
  };
}

// ------------------------------------------------------------------ books

// From Koodo Reader: the options its viewer passes to BookHelper.getRendition()
// (src/containers/viewer/component.tsx), filled with this app's values.
function renditionOptions(format, style, saved, charset) {
  return {
    format,
    readerMode: style.scroll ? "scroll" : "single",
    isMobile: "no",
    animation: "none",
    charset: charset || "utf-8",
    textRules: [],
    parserRegex: "",
    pageGap: 0,
    fullTranslationMode: "no",
    isAllowScript: "no",
    isScannedPDF: "no",
    isConvertPDF: "no",
    scale: 1,
    backgroundColor: toRgba(style.bg),
    isDarkMode: style.dark ? "yes" : "no",
    isIndent: style.indent ? "yes" : "no",
    paraSpacingValue: "1.5",
    titleSizeValue: "1.2",
    isFixedLayout: saved?.layout === "pre-paginated" ? "yes" : "no",
    password: "",
  };
}

async function readBytes(file, format) {
  // PDF.js and some codecs require an ArrayBuffer from the reader frame's realm.
  let data = await new Blob([file]).arrayBuffer();
  if (format === "MHTML") return { data: readWebArchive(data), format: "HTML" };
  if (format === "CAJ") return { data: await convertCajToPdf(data), format: "PDF" };
  return { data, format };
}

async function openBook(file, originalFormat, saved, options) {
  const { data, format } = await readBytes(file, originalFormat);
  let style = options.style;
  applyFrame(style);
  if (format === "PDF") return openPDF(data, saved, options);
  if (format === "TXT") return openText(data, saved, options);
  const settings = renditionOptions(format, style, saved);
  const create = () => Kookit.BookHelper.getRendition(data, settings, Kookit);
  let rendition = create();
  let layout = saved?.layout;
  if (!layout && ["EPUB", "MOBI", "AZW", "AZW3"].includes(format)) {
    layout = (await rendition.getMetadata()).layout || "reflowable";
    if (layout === "pre-paginated") {
      settings.isFixedLayout = "yes";
      rendition = create();
    }
  }
  const fixed = settings.isFixedLayout === "yes";
  const scrolls = !!style.scroll;
  // Comics and the like scroll as one long strip of pages, books by chapter.
  const strip = scrolls && !!rendition.renderComicPage;
  const area = pageArea(style, scrolls);
  await rendition.renderTo(area);
  await loadFont(rendition, style);
  if (!fixed) await rendition.setStyle(bookCss(style, options.key, format));
  const chapters = rendition
    .flatChapter(rendition.getChapter())
    .map((item) => ({ ...item, level: item.level || 0 }));
  // Titles repeat within a book, so the place in it decides first.
  const currentChapter = (position) => {
    const at = Number(position.chapterDocIndex);
    const exact = chapters.findLastIndex(
      (item) => item.href === position.chapterHref && item.index === at
    );
    if (exact >= 0) return exact;
    const titled = chapters.findIndex((item) => item.label === position.chapterTitle);
    return titled >= 0 ? titled : chapters.findLastIndex((item) => item.index <= at);
  };

  async function update() {
    const position = rendition.getPosition() || {};
    const progress = (await rendition.getProgress()) || {};
    const percentage = Number(progress.percentage ?? position.percentage) || 0;
    options.onLocation({
      position: { ...position, layout },
      chapter: position.chapterTitle || "",
      chapterIndex: currentChapter(position),
      page: scrolls && !strip ? 0 : Number(progress.currentPage) || 0,
      total: scrolls && !strip ? 0 : Number(progress.totalPage) || 0,
      percentage: Math.min(1, Math.max(0, percentage)),
    });
  }

  const docIndex = () => Number(rendition.getPosition()?.chapterDocIndex) || 0;
  const onward = document.createElement("button");
  onward.id = "onward";
  onward.addEventListener("click", () => options.onGesture({ type: "pull", dir: 1 }));

  const lastDoc = () => rendition.getChapterDoc().length - 1;

  /** Makes the frame as tall as its chapter. */
  function fit() {
    const frame = rendition.getIframe();
    const top = area.scrollTop;
    // The text only tells its own height in a frame that is no taller.
    frame.height = "0px";
    frame.height = rendition.getDocument().documentElement.scrollHeight + "px";
    area.scrollTop = top;
  }

  /** Readies a chapter for scrolling, with the next one waiting below it. */
  function settle() {
    if (!scrolls || strip) return;
    const at = docIndex();
    onward.textContent = chapters.find((item) => item.index > at)?.label || "";
    onward.classList.toggle("last", at >= lastDoc());
    area.append(onward);
    fit();
    for (const image of rendition.getDocument().images)
      if (!image.complete) image.addEventListener("load", fit, { once: true });
  }

  /** Goes somewhere else in the book. */
  async function go(action) {
    onward.remove();
    await action();
    settle();
    await update();
  }
  // Pages without text (full-page images) share their position, so the page
  // number has to tell them apart.
  const signature = async () => {
    const position = rendition.getPosition() || {};
    const progress = (await rendition.getProgress()) || {};
    return [
      position.chapterDocIndex,
      position.percentage,
      position.count,
      position.text,
      progress.currentPage,
    ].join("|");
  };
  // Restores the position the way Koodo Reader's viewer does (isFirst).
  if (rendition.getChapterDoc().length) {
    await rendition.goToPosition(
      JSON.stringify({ chapterDocIndex: 0, ...saved, isFirst: true })
    );
  }
  rendition.on("rendered", () => {
    bindAll(rendition, options.onGesture);
    update();
  });
  bindAll(rendition, options.onGesture);
  settle();
  if (scrolls) {
    const rested = async () => {
      await rendition.record();
      await update();
      reportSelections();
    };
    watchScrolling(area, () => {}, rested);
  }
  await update();

  return {
    scrolls,
    chapters: chapters.map(({ label, level }) => ({ label, level })),
    glide: (step) => glide(area, step, style),
    /** Past the end of a chapter, into its neighbour. */
    async cross(step) {
      const before = docIndex();
      if (strip || (step < 0 ? before <= 0 : before >= lastDoc())) return false;
      const top = area.scrollTop;
      await go(async () => {
        // The engine changes chapters only at the very end of one.
        area.scrollTop = step < 0 ? 0 : area.scrollHeight;
        await (step < 0 ? rendition.prev() : rendition.next());
      });
      const crossed = docIndex() !== before;
      if (!crossed) area.scrollTop = top;
      else if (step > 0) area.scrollTop = 0;
      // Backwards, one arrives at the end.
      else area.scrollTop = rendition.getIframe().clientHeight - area.clientHeight + 24;
      return crossed;
    },
    async turn(step) {
      const before = await signature();
      await (step < 0 ? rendition.prev() : rendition.next());
      await update();
      bindAll(rendition, options.onGesture);
      return (await signature()) !== before;
    },
    jump(index) {
      const item = chapters[index];
      return go(() => rendition.goToChapter(item.index, item.href, item.label));
    },
    goToPercent: (fraction) => go(() => rendition.goToPercentage(fraction)),
    chapterStep: (step) =>
      go(() => (step < 0 ? rendition.prevChapter() : rendition.nextChapter())),
    async applyStyle(next) {
      style = next;
      applyFrame(next);
      if (fixed) return;
      const position = rendition.getPosition();
      await loadFont(rendition, next);
      await rendition.setStyle(bookCss(next, options.key, format));
      await go(async () => {
        if (position) await rendition.goToPosition(JSON.stringify(position));
      });
    },
    destroy() {},
  };
}

// ------------------------------------------------------------------ plain text

function decodeText(bytes, charset) {
  try {
    return new TextDecoder(charset).decode(bytes);
  } catch {
    return new TextDecoder("utf-8").decode(bytes);
  }
}

const detectCharset = (bytes) =>
  detect(bytes.subarray(0, Math.min(bytes.length, 65536))) || "UTF-8";

/**
 * Plain text. Chapters come from ./txt.js rather than the engine's own TXT
 * parser, so that readers can correct them; the engine lays out and pages
 * the sections it is given. Positions are offsets into the text, exact to
 * the character whatever the font size or the chapters.
 */
async function openText(data, saved, options) {
  const bytes = new Uint8Array(data);
  const charset = options.marks?.charset || detectCharset(bytes);
  const book = new TxtBook(decodeText(bytes, charset), charset, options.marks);
  let { style } = options;
  const settings = renditionOptions("TXT", style, saved, charset);
  const rendition = Kookit.BookHelper.getRendition(new ArrayBuffer(0), settings, Kookit);
  rendition.parse = async () => {
    rendition.book = book.engineBook();
  };
  // The engine would look through every paragraph after each turn to note the
  // position, which update() below does in a few steps.
  rendition.record = async () => {};
  await rendition.parse();
  const scrolls = !!style.scroll;
  const area = pageArea(style, scrolls);
  await rendition.renderTo(area);
  await loadFont(rendition, style);
  await rendition.setStyle(bookCss(style, options.key, "TXT"));

  const flow = scrolls ? new Flow(area, book, () => rendition.getIframe()) : null;
  const total = Math.max(1, book.text.length);
  const section = () =>
    flow ? book.sectionAt(topOffset()) : Number(rendition.getPosition()?.chapterDocIndex) || 0;
  const blocks = () =>
    Array.from(rendition.getDocument().querySelectorAll("[data-o]"));

  /** The box of the character `at` places into a block. */
  function charBox(block, at) {
    const node = block.firstChild;
    if (!node || block.dataset.h) return block.getClientRects()[0];
    const range = block.ownerDocument.createRange();
    const from = Math.max(0, Math.min(at, node.length - 1));
    range.setStart(node, from);
    range.setEnd(node, Math.min(from + 1, node.length));
    return range.getClientRects()[0] || block.getClientRects()[0];
  }

  // A place gone to by scrolling comes to stand this far below the edge, clear
  // of the fading; what is above it counts as read.
  const lead = 14;

  // Whether a box is at or past the top of what is on screen.
  const reached = (box) =>
    !box || (scrolls ? box.bottom > area.scrollTop + lead + 1 : box.right > 1);

  const search = (count, passed) => {
    let low = 0;
    let high = count;
    while (low < high) {
      const middle = (low + high) >> 1;
      if (passed(middle)) high = middle;
      else low = middle + 1;
    }
    return low;
  };

  /** The offset of the first character on screen. */
  function topOffset() {
    const list = blocks();
    if (!list.length) return book.sections[flow ? flow.from : section()].start;
    const index = Math.min(
      list.length - 1,
      search(list.length, (i) => {
        const boxes = list[i].getClientRects();
        return reached(boxes[boxes.length - 1]);
      })
    );
    const block = list[index];
    const start = Number(block.dataset.o);
    const length = block.firstChild?.length || 0;
    if (!length || block.dataset.h) return start;
    return start + Math.min(length - 1, search(length, (i) => reached(charBox(block, i))));
  }

  /** Scrolls the section on screen to an offset inside it. */
  async function reveal(offset) {
    const list = blocks();
    if (!list.length) return;
    const index = Math.max(
      0,
      search(list.length, (i) => Number(list[i].dataset.o) > offset) - 1
    );
    const box = charBox(list[index], offset - Number(list[index].dataset.o));
    if (!box) return;
    if (scrolls) {
      area.scrollTo(0, Math.max(0, box.top - lead));
      return;
    }
    const doc = rendition.getDocument();
    const left = box.left - doc.body.getBoundingClientRect().left;
    // Pages are columns with the engine's gap between them.
    const gap = parseFloat(getComputedStyle(doc.documentElement).columnGap) || 0;
    await rendition.goToPage(Math.floor((left + 1) / (area.clientWidth + gap)) + 1);
  }

  async function show(offset, again = false) {
    const index = book.sectionAt(offset);
    const there = flow ? flow.has(index) : index === section();
    if (again || !there || !blocks().length) {
      await rendition.goToChapterDocIndex(index);
      flow?.start(index);
    }
    await reveal(offset);
    if (flow) {
      // With the text that follows in place, the spot can come up to the top.
      flow.fill();
      await reveal(offset);
    }
    await update();
  }

  async function update() {
    const progress = flow ? {} : rendition.getChapterProgress() || {};
    const page = Number(progress.currentPage) || 0;
    const pages = Number(progress.totalPage) || 0;
    const offset = topOffset();
    const index = flow ? book.sectionAt(offset) : section();
    const chapterIndex = book.headingAt(offset);
    const chapter = book.headings[chapterIndex]?.title || "";
    const ended = flow
      ? flow.to === book.sections.length && flow.end <= area.scrollTop + area.clientHeight
      : index === book.sections.length - 1 && page >= pages;
    options.onLocation({
      position: {
        offset,
        chapterDocIndex: String(index),
        chapterTitle: chapter,
        text: book.text.slice(offset, offset + 60),
        percentage: String(offset / total),
      },
      chapter,
      chapterIndex,
      page,
      total: pages,
      percentage: ended ? 1 : Math.min(1, offset / total),
    });
  }

  /** The offset a DOM point stands for, or null outside the book's text. */
  function pointOffset(node, at) {
    const element = node.nodeType === Node.ELEMENT_NODE ? node : node.parentElement;
    const block = element?.closest("[data-o]");
    if (!block) return null;
    if (block.dataset.h) return Number(block.dataset.o);
    const range = block.ownerDocument.createRange();
    range.selectNodeContents(block);
    range.setEnd(node, at);
    return Number(block.dataset.o) + range.toString().length;
  }

  const passage = (start, end) => {
    [start, end] = book.trim(start, end);
    return {
      start,
      end,
      title: book.text.slice(start, end).replace(/\s+/g, " "),
      check: book.check(start, end),
    };
  };

  /** What the toolbar over a selection can do with it. */
  function describe(doc, range, first) {
    for (const title of doc.querySelectorAll("h1[data-h]")) {
      if (!range.intersectsNode(title)) continue;
      const heading = book.headings[Number(title.dataset.h)];
      if (heading) return { heading: { start: heading.start, title: heading.title } };
    }
    let start = pointOffset(range.startContainer, range.startOffset);
    let end = pointOffset(range.endContainer, range.endOffset);
    if (start === null || end === null) {
      // The selection reaches past the first or last paragraph.
      const inside = blocks().filter((block) => range.intersectsNode(block));
      if (!inside.length) return {};
      const last = inside[inside.length - 1];
      start ??= Number(inside[0].dataset.o);
      end ??= Number(last.dataset.o) + last.textContent.length;
    }
    if (end <= start) return {};
    if (first) {
      // A long press picks one word. On a short line of its own, the whole
      // line is what a reader means to make a heading.
      const [from, to] = book.trimmedLine(book.lineAt(start));
      if (end <= to && to - from <= 40) return { passage: passage(from, to) };
    }
    return { passage: passage(start, end) };
  }

  const publish = () => ({
    chapters: book.chapters(),
    cancelled: book.cancelled(),
    marks: book.marks,
  });

  /** Changes the marks and shows the text at `offset` again. */
  async function mark(marks, offset) {
    book.setMarks(marks);
    // Reads the sections made from the new headings.
    await rendition.refreshContent();
    await show(offset, true);
    return publish();
  }

  rendition.on("rendered", () => bindAll(rendition, options.onGesture, describe));
  await show(book.offsetOf(saved), true);
  bindAll(rendition, options.onGesture, describe);
  if (flow) {
    let told = 0;
    const moved = () => {
      flow.fill();
      if (performance.now() - told < 200) return;
      told = performance.now();
      update();
    };
    const rested = () => {
      flow.trim();
      update();
      reportSelections();
    };
    watchScrolling(area, moved, rested);
  }

  return {
    scrolls,
    ...publish(),
    glide: (step) => glide(area, step, style),
    // The text runs on from chapter to chapter; past its ends lies nothing.
    cross: async () => false,
    async turn(step) {
      const place = () => [section(), rendition.getChapterProgress()?.currentPage].join("|");
      const before = place();
      await (step < 0 ? rendition.prev() : rendition.next());
      await update();
      return place() !== before;
    },
    jump: (index) => show(book.headings[index].start),
    goToPercent: (fraction) => show(Math.min(total - 1, Math.floor(fraction * total))),
    async chapterStep(step) {
      const { headings, sections } = book;
      const here = section();
      if (!headings.length) {
        const next = Math.max(0, Math.min(sections.length - 1, here + step));
        return show(sections[next].start);
      }
      let index = book.headingAt(topOffset()) + step;
      while (headings[index] && headings[index].section === here) index += step;
      if (index >= headings.length) return undefined;
      return show(index < 0 ? 0 : headings[index].start);
    },
    async applyStyle(next) {
      const offset = topOffset();
      style = next;
      applyFrame(next);
      await loadFont(rendition, next);
      await rendition.setStyle(bookCss(next, options.key, "TXT"));
      await show(offset, true);
    },
    setHeadings: (ranges, offset) => mark(book.withHeadings(ranges), offset),
    dropHeadings: (starts, offset) =>
      mark(book.withoutHeadings(starts), offset ?? topOffset()),
    setMarks: (marks, offset) => mark(marks, offset ?? topOffset()),
    similar: (start, cancel) => book.similar(start, cancel),
    destroy() {},
  };
}

// Some decoders report malformed input from an asynchronous callback and leave
// their render promise pending. Surface that failure to the surrounding UI.
function guarded(task) {
  return new Promise((resolve, reject) => {
    const fail = (event) =>
      reject(event.reason || event.error || new Error("Reader error"));
    const clear = () => {
      window.removeEventListener("error", fail);
      window.removeEventListener("unhandledrejection", fail);
    };
    window.addEventListener("error", fail);
    window.addEventListener("unhandledrejection", fail);
    task().then(resolve, reject).finally(clear);
  });
}

window.openLocalBook = (file, format, saved, options) =>
  guarded(() => openBook(file, format, saved, options));

// ------------------------------------------------------------------ metadata

async function pdfMetadata(data) {
  const pdf = await loadPdf(data);
  try {
    const info = (await pdf.getMetadata())?.info || {};
    const sheet = await pdf.getPage(1);
    const size = sheet.getViewport({ scale: 1 });
    const viewport = sheet.getViewport({ scale: 640 / size.height });
    const canvas = document.createElement("canvas");
    canvas.width = Math.ceil(viewport.width);
    canvas.height = Math.ceil(viewport.height);
    const context = canvas.getContext("2d");
    context.fillStyle = "#fff";
    context.fillRect(0, 0, canvas.width, canvas.height);
    await sheet.render({ canvasContext: context, viewport }).promise;
    return {
      title: info.Title || "",
      author: info.Author || "",
      cover: canvas.toDataURL("image/jpeg", 0.86),
    };
  } finally {
    pdf.destroy();
  }
}

async function inspectBook(file, originalFormat) {
  if (originalFormat === "CAJ") return {};
  const { data, format } = await readBytes(file, originalFormat);
  if (format === "PDF") return pdfMetadata(data);
  const style = { bg: "#ffffff", fg: "#000000", fontSize: 16, lineHeight: 1.5 };
  // Plain text carries no metadata; its title comes from the file name.
  if (format === "TXT") return {};
  const rendition = Kookit.BookHelper.getRendition(
    data,
    renditionOptions(format, style, null),
    Kookit
  );
  const meta = (await rendition.getMetadata()) || {};
  return {
    title: meta.title || meta.name || "",
    author: meta.author || meta.creator || "",
    cover: typeof meta.cover === "string" && meta.cover.startsWith("data:image")
      ? meta.cover
      : "",
    layout: meta.layout || "",
    language: meta.language || "",
    publisher: meta.publisher || "",
  };
}

window.inspectLocalBook = (file, format) =>
  Promise.race([
    guarded(() => inspectBook(file, format)),
    new Promise((resolve) => setTimeout(() => resolve({}), 20000)),
  ]);
