// Covers are stored small: the shelf never shows them large.

const loadImage = (src) =>
  new Promise((resolve, reject) => {
    const image = new Image();
    image.onload = () => resolve(image);
    image.onerror = reject;
    image.src = src;
  });

/**
 * Downscales a cover to at most 800px high and samples the colour of its
 * spine edge, which can tint the book's spine on the shelf.
 */
export async function shrinkCover(dataUrl) {
  const image = await loadImage(dataUrl);
  const scale = Math.min(1, 800 / image.naturalHeight, 560 / image.naturalWidth);
  const width = Math.max(1, Math.round(image.naturalWidth * scale));
  const height = Math.max(1, Math.round(image.naturalHeight * scale));
  const canvas = document.createElement("canvas");
  canvas.width = width;
  canvas.height = height;
  const context = canvas.getContext("2d", { willReadFrequently: true });
  context.fillStyle = "#fff";
  context.fillRect(0, 0, width, height);
  context.drawImage(image, 0, 0, width, height);
  const edge = Math.max(1, Math.round(width * 0.08));
  const pixels = context.getImageData(0, 0, edge, height).data;
  const sum = [0, 0, 0];
  for (let i = 0; i < pixels.length; i += 4)
    for (let c = 0; c < 3; c++) sum[c] += pixels[i + c];
  return {
    cover: canvas.toDataURL("image/webp", 0.88).split(",")[1],
    tint: sum.map((value) => Math.round(value / (pixels.length / 4))),
    aspect: width / height,
  };
}
