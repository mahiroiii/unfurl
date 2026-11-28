// Offline library stored in IndexedDB. Version 1 (the first offline build)
// only had "books" and "files"; version 2 adds covers and imported fonts and
// keeps every existing record.
const database = new Promise((resolve, reject) => {
  const request = indexedDB.open("offline-library", 2);
  request.onupgradeneeded = () => {
    const db = request.result;
    if (!db.objectStoreNames.contains("books"))
      db.createObjectStore("books", { keyPath: "id" });
    if (!db.objectStoreNames.contains("files")) db.createObjectStore("files");
    if (!db.objectStoreNames.contains("covers")) db.createObjectStore("covers");
    if (!db.objectStoreNames.contains("fonts"))
      db.createObjectStore("fonts", { keyPath: "name" });
  };
  request.onsuccess = () => resolve(request.result);
  request.onerror = () => reject(request.error);
});

async function read(store, key) {
  const db = await database;
  return new Promise((resolve, reject) => {
    const objects = db.transaction(store).objectStore(store);
    const request = key === undefined ? objects.getAll() : objects.get(key);
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

async function change(stores, action) {
  const db = await database;
  return new Promise((resolve, reject) => {
    const tx = db.transaction(stores, "readwrite");
    let result;
    tx.oncomplete = () => resolve(result);
    tx.onabort = () => reject(tx.error);
    result = action(...stores.map((name) => tx.objectStore(name)));
  });
}

export const listBooks = () => read("books");
export const getBook = (id) => read("books", id);
export const getFile = (id) => read("files", id);
export const getCover = (id) => read("covers", id);

export async function addBook(file, format) {
  // SAF providers can omit the modification time. Identify the actual bytes so
  // two editions with matching names and sizes each retain their own progress.
  const bytes = await file.arrayBuffer();
  const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  const id = Array.from(hash, (byte) =>
    byte.toString(16).padStart(2, "0")
  ).join("");
  const existing = await getBook(id);
  if (existing) return { book: existing, isNew: false };
  const record = {
    id,
    name: file.name,
    format,
    size: file.size,
    added: Date.now(),
  };
  await change(["books", "files"], (books, files) => {
    files.put(new Blob([bytes]), id);
    books.put(record);
  });
  return { book: record, isNew: true };
}

/** Merges fields into a book record and returns the updated record. */
export async function updateBook(id, patch) {
  let updated = null;
  await change(["books"], (books) => {
    const request = books.get(id);
    request.onsuccess = () => {
      if (!request.result) return;
      updated = { ...request.result, ...patch };
      books.put(updated);
    };
  });
  return updated;
}

export async function setCover(id, blob) {
  await change(["covers"], (covers) => {
    covers.put(blob, id);
  });
}

export async function removeBook(id) {
  await change(["books", "files", "covers"], (books, files, covers) => {
    books.delete(id);
    files.delete(id);
    covers.delete(id);
  });
  localStorage.removeItem("position/" + id);
}

export const listFonts = () => read("fonts");

export async function addFont(name, blob) {
  await change(["fonts"], (fonts) => {
    fonts.put({ name, blob, added: Date.now() });
  });
}

export async function removeFont(name) {
  await change(["fonts"], (fonts) => {
    fonts.delete(name);
  });
}
