// Cover handling: shrinking extracted covers for storage and deriving the
// generated "catalogue" design used when a book has no cover of its own.

const loadImage = (src) =>
  new Promise((resolve, reject) => {
    const image = new Image();
    image.onload = () => resolve(image);
    image.onerror = reject;
    image.src = src;
  });

/**
 * Downscales a cover to at most 640px high and samples the colour of its
 * spine edge, which tints the 3D book's spine when that style is chosen.
 */
export async function processCover(dataUrl) {
  const image = await loadImage(dataUrl);
  const scale = Math.min(1, 640 / image.naturalHeight, 440 / image.naturalWidth);
  const width = Math.max(1, Math.round(image.naturalWidth * scale));
  const height = Math.max(1, Math.round(image.naturalHeight * scale));
  const canvas = document.createElement("canvas");
  canvas.width = width;
  canvas.height = height;
  const context = canvas.getContext("2d");
  context.drawImage(image, 0, 0, width, height);
  const strip = context.getImageData(0, 0, Math.max(1, Math.round(width * 0.08)), height).data;
  let r = 0;
  let g = 0;
  let b = 0;
  const count = strip.length / 4;
  for (let i = 0; i < strip.length; i += 4) {
    r += strip[i];
    g += strip[i + 1];
    b += strip[i + 2];
  }
  const tint = [r, g, b].map((value) => Math.round(value / count));
  const blob = await new Promise((resolve) =>
    canvas.toBlob(resolve, "image/webp", 0.86)
  );
  return { blob, tint, aspect: width / height };
}

const hash = (text) => {
  let value = 2166136261;
  for (let i = 0; i < text.length; i++) {
    value ^= text.charCodeAt(i);
    value = Math.imul(value, 16777619);
  }
  return value >>> 0;
};

// Muted inks for the cover panel, close to the monochrome reference look.
const inks = ["#17181B", "#1D2B3A", "#23362B", "#3A1F22", "#2D2738", "#2F3337", "#3B3226"];
const papers = ["#F6F5F1", "#F2F1EC", "#F4F2EE", "#EFEEEA", "#F5F3EF"];

export function designFor(book, index) {
  const seed = hash(book.id || book.name || "");
  return {
    number: String(index + 1).padStart(2, "0"),
    code: "NO." + String(index + 1).padStart(3, "0"),
    serial:
      (book.format || "BOOK").slice(0, 4) +
      "-" +
      (seed % 100000).toString().padStart(5, "0"),
    ink: inks[seed % inks.length],
    paper: papers[(seed >>> 8) % papers.length],
  };
}

const luminance = ([r, g, b]) => (0.299 * r + 0.587 * g + 0.114 * b) / 255;

/** Spine colours for the "tinted" style, derived from the cover edge. */
export function spineTint(tint) {
  if (!tint) return null;
  const light = luminance(tint) > 0.6;
  return {
    paper: `rgb(${tint.join(",")})`,
    text: light ? "rgba(20,22,26,0.86)" : "rgba(255,255,255,0.92)",
    muted: light ? "rgba(20,22,26,0.45)" : "rgba(255,255,255,0.55)",
  };
}

/** A display title: the reader's own name for the book, then metadata, then
 * the file name without its extension. */
export function bookTitle(book) {
  return book.customTitle?.trim() || originalTitle(book);
}

export function originalTitle(book) {
  return (
    book.title?.trim() ||
    (book.name || "").replace(/\.[^.]+$/, "").trim() ||
    book.name
  );
}

/** Book thickness grows slowly with the file size. */
export function thicknessFactor(book) {
  const kb = Math.max(1, (book.size || 0) / 1024);
  return Math.min(1.3, Math.max(0.78, 0.62 + Math.log10(kb) * 0.14));
}
