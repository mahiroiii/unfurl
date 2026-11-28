import mhtml from "mhtml2html";

// The bundled parser expects a bare text/html part and leaves a base64 HTML
// root encoded. Normalize those two MIME details before resolving resources.
export function readWebArchive(bytes) {
  const message = new TextDecoder().decode(bytes);
  const header = /^Content-Type:[ \t]*text\/html\b([^\r\n]*)/im.exec(message);
  const charset =
    header?.[1].match(/charset\s*=\s*["']?([^;"'\s]+)/i)?.[1] || "utf-8";
  const archive = mhtml.parse(
    message.replace(
      /^Content-Type:[ \t]*text\/html;[^\r\n]*/gim,
      "Content-Type: text/html"
    )
  );
  const root = archive.media[archive.index];
  if (root.encoding.toLowerCase() === "base64") {
    const payload = Uint8Array.from(atob(root.data), (char) =>
      char.charCodeAt(0)
    );
    root.data = new TextDecoder(charset).decode(payload);
    root.encoding = "8bit";
  }
  const doc = mhtml.convert(archive).window.document;
  for (const image of doc.querySelectorAll('img[src^="cid:"]')) {
    const part = archive.frames["<" + image.getAttribute("src").slice(4) + ">"];
    if (part?.encoding === "base64" && part.type.startsWith("image/")) {
      image.src = "data:" + part.type + ";base64," + part.data;
    }
  }
  return new TextEncoder().encode(doc.documentElement.outerHTML).buffer;
}
