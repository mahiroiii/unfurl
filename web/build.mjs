import { build } from "esbuild";
import { access, cp, mkdir, readFile, readdir, rm, writeFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
process.chdir(here);
const dist = path.join(here, "dist");

// ------------------------------------------------------------ Koodo Reader
// Every input read from `koodo` is Koodo Reader's (AGPL-3.0) or ships with
// it; NOTICE.md lists them. They are kept in ../koodo under the paths they
// have in the Koodo Reader repository, so KOODO_DIR can name a full checkout
// instead, e.g. to take a newer reading engine.
const koodo = path.resolve(process.env.KOODO_DIR || path.join(here, "../koodo"));
try {
  await access(path.join(koodo, "src/assets/lib/kookit.min.js"));
} catch {
  throw new Error(`No Koodo Reader files at ${koodo}.`);
}

await rm(dist, { recursive: true, force: true });
await mkdir(dist, { recursive: true });

// Runtime libraries from Koodo Reader's public/lib: kookit-css is part of
// its reading engine, the others are third-party.
for (const name of ["kookit-css", "7z-wasm", "libunrar", "pdfjs", "caj2pdf-rust"]) {
  await cp(path.join(koodo, "public/lib", name), path.join(dist, "lib", name), {
    recursive: true,
  });
}

// Koodo Reader's translations of the strings this app shares with it. The
// app's own strings (locales/*.json) go on top.
const sharedKeys = [
  "Back",
  "Cancel",
  "Save",
  "Close",
  "Confirm",
  "Delete",
  "Details",
  "More",
  "Author",
  "Publisher",
  "Format",
  "Progress",
  "Added on",
  "Content",
  "Font size",
  "Line height",
  "Letter spacing",
  "Paragraph spacing",
  "Margin",
  "Brightness",
  "Justify",
  "Bold",
  "Default",
  "Theme",
  "Appearance",
  "Sort",
  "Search",
  "Loading",
  "Next chapter",
  "Previous chapter",
  "Page turning animation",
  "None",
  "Overlay",
  "Unsupported file format",
  "Failed to import",
  "Error happened",
];
const koodoLocales = path.join(koodo, "src/assets/locales");
const resources = {};
for (const file of await readdir(koodoLocales)) {
  if (!file.endsWith(".json")) continue;
  const values = JSON.parse(await readFile(path.join(koodoLocales, file), "utf8"));
  resources[file.slice(0, -5)] = {
    translation: Object.fromEntries(
      sharedKeys.filter((key) => values[key]).map((key) => [key, values[key]])
    ),
  };
}
// ----------------------------------------------------- end of Koodo Reader

for (const file of await readdir("locales")) {
  if (!file.endsWith(".json")) continue;
  const language = file.slice(0, -5);
  const values = JSON.parse(await readFile(path.join("locales", file), "utf8"));
  resources[language] = {
    translation: { ...resources[language]?.translation, ...values },
  };
}
await writeFile(path.join(dist, "languages.json"), JSON.stringify(resources));
await cp("index.html", path.join(dist, "index.html"));
await cp("engine/engine.html", path.join(dist, "engine.html"));

try {
  await build({
    entryPoints: { app: "src/main.jsx", engine: "engine/engine.js" },
    bundle: true,
    minify: true,
    outdir: dist,
    external: ["/lib/pdfjs/pdf.mjs"],
    format: "iife",
    target: "chrome100",
    jsx: "automatic",
    loader: { ".woff2": "file", ".woff": "file" },
    assetNames: "assets/[name]-[hash]",
    nodePaths: [path.join(here, "node_modules")],
    // Imports of "koodo-reader/…" are the Koodo Reader files in `koodo`.
    alias: { "koodo-reader": koodo },
    define: { global: "globalThis", "process.env.NODE_ENV": '"production"' },
    inject: ["./globals.js"],
    logLevel: "silent",
    // liteofd declares ESM metadata but distributes a CommonJS/UMD entry.
    plugins: [
      {
        name: "liteofd-umd",
        setup(bundler) {
          bundler.onResolve({ filter: /^liteofd$/ }, () => ({
            path: path.join(here, "node_modules/liteofd/dist/index.js"),
            namespace: "umd",
          }));
          bundler.onLoad(
            { filter: /.*/, namespace: "umd" },
            async ({ path: file }) => ({
              contents:
                "module.exports = {};\n" + (await readFile(file, "utf8")),
              loader: "js",
            })
          );
        },
      },
    ],
  });
} catch (error) {
  for (const item of error.errors || []) console.error(item.text);
  throw new Error("Unable to bundle the reader");
}
