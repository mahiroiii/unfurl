// The reader frame: opens a book with Koodo Reader's reading engine (kookit)
// and reports positions and gestures to the app.
//
// Derived from Koodo Reader (AGPL-3.0). Besides the two imports marked below,
// readerConfig(), renditionOptions() and loadFonts() follow Koodo Reader's own
// code; each says where it comes from.
import { detect } from "chardet";
// From Koodo Reader: its reading engine and its CAJ to PDF converter.
import * as Kookit from "koodo-reader/src/assets/lib/kookit.min.js";
import { convertCajToPdf } from "koodo-reader/src/utils/file/cajUtil.ts";
import { readWebArchive } from "./mhtml.js";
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
  root.setProperty("--pad-x", style.padX + "px");
  document.documentElement.classList.toggle("dark", !!style.dark);
}

// Follows Koodo Reader's font loading in src/utils/reader/styleUtil.ts.
const fontUrls = new Map();
async function loadFonts(rendition, fonts) {
  if (!rendition?.displayFontUrl) return;
  for (const font of fonts || []) {
    try {
      if (!fontUrls.has(font.name))
        fontUrls.set(font.name, URL.createObjectURL(font.blob));
      await rendition.displayFontUrl(font.name, fontUrls.get(font.name));
    } catch {
      // A broken font file must not keep the book from rendering.
    }
  }
}

// ------------------------------------------------------------------ gestures

const boundDocs = new WeakSet();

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
        drag: "",
      };
    },
    { passive: true }
  );
  doc.addEventListener(
    "pointermove",
    (event) => {
      if (!start || event.pointerId !== start.id || start.drag) return;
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
    const selection = doc.getSelection?.();
    if (selection && !selection.isCollapsed && selection.toString().trim()) return;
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

function bindAll(rendition, emit) {
  bindGestures(document, emit);
  for (const doc of rendition?.getAllDocuments?.() || []) bindGestures(doc, emit);
  for (const frame of document.querySelectorAll("iframe")) {
    try {
      bindGestures(frame.contentDocument, emit);
    } catch {
      // Cross-origin frames are not expected; ignore them.
    }
  }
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
  const area = document.querySelector("#page-area");
  const canvas = document.createElement("canvas");
  canvas.className = "pdf-page";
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
    sheet.cleanup();
    let chapter = "";
    for (const item of outline) if (item.page <= page) chapter = item.label;
    options.onLocation({
      position: { page },
      chapter,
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
    parserRegex: "^(?:第.{1,16}[章节卷回部篇]|[Cc]hapter\\s+\\d+).*",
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
  const style = options.style;
  applyFrame(style);
  if (format === "PDF") return openPDF(data, saved, options);
  const charset =
    format === "TXT"
      ? detect(new Uint8Array(data, 0, Math.min(data.byteLength, 65536)))
      : null;
  const settings = renditionOptions(format, style, saved, charset);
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
  const area = document.querySelector("#page-area");
  if (format === "TXT" && saved) await rendition.renderTo(area, saved);
  else await rendition.renderTo(area);
  await loadFonts(rendition, options.fonts);
  if (!fixed) await rendition.setStyle(bookCss(style, options.key, format));
  const listChapters = () =>
    rendition
      .flatChapter(rendition.getChapter())
      .map((item) => ({ ...item, level: item.level || 0 }));
  let chapters = listChapters();

  async function update() {
    const position = rendition.getPosition() || {};
    const progress = (await rendition.getProgress()) || {};
    const percentage = Number(progress.percentage ?? position.percentage) || 0;
    options.onLocation({
      position: { ...position, layout },
      chapter: position.chapterTitle || "",
      page: Number(progress.currentPage) || 0,
      total: Number(progress.totalPage) || 0,
      percentage: Math.min(1, Math.max(0, percentage)),
    });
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
  await update();

  // From Koodo Reader's viewer: the engine first lays out only part of a TXT
  // book, so once the first page is up, parse the whole file and publish the
  // full chapter list. The partial list already numbers chapters as the full
  // one does (earlier ones are placeholders), so an index stays valid. Books
  // without chapter headings ("Chapter 0") come out whole. Everything else
  // waits for the parse.
  let parsing = null;
  if (format === "TXT" && chapters[0]?.label !== "Chapter 0") {
    parsing = new Promise((resolve) => setTimeout(resolve, 1000))
      .then(() => rendition.refreshContent())
      .then(async () => {
        chapters = listChapters();
        options.onChapters?.(chapters);
        await update();
      })
      .catch(() => {
        // The part already laid out stays readable.
      });
  }

  return {
    get chapters() {
      return chapters;
    },
    async turn(step) {
      await parsing;
      const before = await signature();
      await (step < 0 ? rendition.prev() : rendition.next());
      await update();
      bindAll(rendition, options.onGesture);
      return (await signature()) !== before;
    },
    async jump(index) {
      await parsing;
      const item = chapters[index];
      await rendition.goToChapter(item.index, item.href, item.label);
      await update();
    },
    async goToPercent(fraction) {
      await parsing;
      await rendition.goToPercentage(fraction);
      await update();
    },
    async chapterStep(step) {
      await parsing;
      await (step < 0 ? rendition.prevChapter() : rendition.nextChapter());
      await update();
    },
    async applyStyle(next) {
      applyFrame(next);
      if (fixed) return;
      await parsing;
      if (next.fonts) options.fonts = next.fonts;
      const position = rendition.getPosition();
      await loadFonts(rendition, options.fonts);
      await rendition.setStyle(bookCss(next, options.key, format));
      if (position) await rendition.goToPosition(JSON.stringify(position));
      await update();
    },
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
  const charset =
    format === "TXT"
      ? detect(new Uint8Array(data, 0, Math.min(data.byteLength, 65536)))
      : null;
  const rendition = Kookit.BookHelper.getRendition(
    data,
    renditionOptions(format, style, null, charset),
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
