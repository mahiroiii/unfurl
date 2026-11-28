import { setCover, updateBook } from "./library.js";
import { processCover } from "./covers.js";

export const formats = [
  "EPUB", "PDF", "MOBI", "AZW", "AZW3", "FB2", "TXT", "CBZ", "CBR", "CB7",
  "CBT", "MD", "DOCX", "DOC", "RTF", "HTML", "HTM", "XHTML", "XML", "MHTML",
  "PPTX", "PPT", "XPS", "OXPS", "DJVU", "DJV", "OFD", "CAJ",
];

export function formatOf(name) {
  const extension = (name.split(".").pop() || "").toUpperCase();
  return formats.includes(extension) ? extension : null;
}

// One inspection at a time: each parses a whole book.
let queue = Promise.resolve();
function serial(task) {
  const run = queue.then(task, task);
  queue = run.catch(() => {});
  return run;
}

/**
 * Reads metadata in a throwaway engine frame, so the parsed book is released
 * as soon as the frame is removed.
 */
function inspect(file, format) {
  return new Promise((resolve) => {
    const frame = document.createElement("iframe");
    frame.className = "inspector";
    frame.tabIndex = -1;
    frame.setAttribute("aria-hidden", "true");
    let finished = false;
    const finish = (value) => {
      if (finished) return;
      finished = true;
      clearTimeout(timer);
      frame.remove();
      resolve(value && typeof value === "object" ? value : {});
    };
    const timer = setTimeout(() => finish({}), 30000);
    frame.onload = async () => {
      try {
        finish(await frame.contentWindow.inspectLocalBook(file, format));
      } catch {
        finish({});
      }
    };
    frame.src = "/engine.html";
    document.body.append(frame);
  });
}

const clean = (value) =>
  (Array.isArray(value) ? value.join(", ") : typeof value === "string" ? value : "")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, 200);

// "书名(作者).txt", the usual naming of plain-text novels.
const txtName = /^(.+?)\s*[（(]([^()（）]{1,20})[)）]\s*$/;

/**
 * Fills in title, author and cover for a stored book. The record is marked
 * with `metaVersion` even when nothing could be read, so it is not retried.
 */
export function enrichBook(book, file) {
  return serial(async () => {
    const meta = await inspect(file, book.format);
    const patch = {
      metaVersion: 1,
      title: clean(meta.title),
      author: clean(meta.author),
      publisher: clean(meta.publisher),
      language: clean(meta.language),
      layout: clean(meta.layout),
    };
    if (book.format === "TXT" && !patch.author) {
      const match = book.name.replace(/\.[^.]+$/, "").match(txtName);
      if (match && !/\d|版|卷|集|篇|部|章|edition/i.test(match[2])) {
        patch.title = match[1].trim();
        patch.author = match[2].trim();
      }
    }
    let cover = null;
    if (meta.cover) {
      try {
        const result = await processCover(meta.cover);
        if (result.blob) {
          await setCover(book.id, result.blob);
          cover = result.blob;
          patch.hasCover = true;
          patch.tint = result.tint;
          patch.coverAspect = result.aspect;
        }
      } catch {
        // The generated cover design is used instead.
      }
    }
    const record = (await updateBook(book.id, patch)) || { ...book, ...patch };
    return { book: record, cover };
  });
}
