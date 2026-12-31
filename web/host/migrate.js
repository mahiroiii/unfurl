// Moves the library of version 2, which this WebView kept in IndexedDB and
// localStorage, into the app's own files. See Migration.java for the other
// side. Nothing here changes the old library, so a move that fails part way
// can be repeated; the app removes it later with receive({ command: "erase" }).

const native = window.UnfurlMigration;
const report = (event, data) => native.report(JSON.stringify({ event, ...data }));

const DATABASE = "offline-library";
const STORES = ["books", "files", "covers", "fonts"];
const PIECE = 768 * 1024; // a multiple of three, so base64 pieces join up

/** The old database, or null if this device never had one. */
function openLibrary() {
  return new Promise((resolve, reject) => {
    let fresh = false;
    // Without a version this opens whichever one exists.
    const request = indexedDB.open(DATABASE);
    request.onupgradeneeded = (event) => {
      if (event.oldVersion !== 0) return;
      // There was none: do not leave an empty one behind.
      fresh = true;
      request.transaction.abort();
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => (fresh ? resolve(null) : reject(request.error));
    request.onblocked = () => reject(new Error("The old library is in use"));
  });
}

/** One read in a transaction of its own: none stays open while copying. */
function read(db, store, method, ...args) {
  return new Promise((resolve, reject) => {
    if (!db.objectStoreNames.contains(store)) {
      resolve(method === "get" ? undefined : []);
      return;
    }
    const request = db.transaction(store).objectStore(store)[method](...args);
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

const toBase64 = (blob) =>
  new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result.slice(reader.result.indexOf(",") + 1));
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(blob);
  });

/** Copies one file; throws unless Android confirms that it arrived whole. */
async function copy(kind, name, blob, progress) {
  if (native.has(kind, name, blob.size)) {
    progress(blob.size);
    return;
  }
  if (!native.open(kind, name)) throw new Error("Could not create the file");
  for (let at = 0; at < blob.size; at += PIECE) {
    const piece = blob.slice(at, at + PIECE);
    if (!native.write(await toBase64(piece))) throw new Error("Could not write the file");
    progress(piece.size);
  }
  if (!native.close(blob.size)) throw new Error("The copy does not match");
}

const parse = (text) => {
  try {
    return JSON.parse(text);
  } catch {
    return null;
  }
};

async function move() {
  const db = await openLibrary();
  if (!db) {
    report("done", { books: [], fonts: [], settings: oldSettings(), missing: [] });
    return;
  }
  const records = await read(db, "books", "getAll");
  const fonts = await read(db, "fonts", "getAll");
  const total =
    records.reduce((sum, book) => sum + (Number(book.size) || 0), 0) +
    fonts.reduce((sum, font) => sum + (font.blob?.size || 0), 0);
  const needed = total * 1.05 + 32 * 1024 * 1024;
  if (native.freeSpace() < needed) {
    db.close();
    report("failed", { reason: "space", needed: Math.ceil(needed) });
    return;
  }
  let moved = 0;
  const progress = (title, index) => (size) => {
    moved += size;
    report("progress", {
      title,
      index,
      count: records.length,
      fraction: total ? Math.min(1, moved / total) : 1,
    });
  };
  const books = [];
  const missing = [];
  for (const [index, book] of records.entries()) {
    const title = book.customTitle || book.title || book.name || "";
    const file = await read(db, "files", "get", book.id);
    if (!file) {
      // The old app could not open this book either.
      missing.push(title);
      continue;
    }
    await copy("book", book.id, file, progress(title, index + 1));
    let hasCover = false;
    if (book.hasCover) {
      const cover = await read(db, "covers", "get", book.id);
      if (cover) {
        try {
          await copy("cover", book.id, cover, () => {});
          hasCover = true;
        } catch {
          // The app draws a cover instead.
        }
      }
    }
    const { page, ...record } = book;
    books.push({
      ...record,
      hasCover,
      position: parse(localStorage.getItem("position/" + book.id)),
    });
  }
  const names = [];
  for (const font of fonts) {
    if (!font.blob) continue;
    const file = font.name.replace(/[\/\\\0]/g, "").replace(/^\.+/, "").slice(0, 100) || "font";
    await copy("font", file, font.blob, progress(font.name, records.length));
    names.push({ name: font.name, file, added: font.added || 0 });
  }
  db.close();
  report("done", { books, fonts: names, settings: oldSettings(), missing });
}

// Settings moved keys when the app was renamed.
const oldSettings = () =>
  parse(localStorage.getItem("unfurl-settings")) ||
  parse(localStorage.getItem("koodo-offline-settings"));

function erase() {
  const request = indexedDB.deleteDatabase(DATABASE);
  request.onsuccess = () => {
    localStorage.clear();
    report("erased", {});
  };
  request.onerror = request.onblocked = () => report("kept", {});
}

window.receive = (text) => {
  const { command } = parse(text) || {};
  if (command === "erase") erase();
  else if (command === "move")
    move().catch((error) =>
      report("failed", { reason: "error", message: String(error?.message || error) })
    );
};

report("ready", { stores: STORES });
