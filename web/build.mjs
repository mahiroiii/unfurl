import { build } from "esbuild";
import { access, cp, mkdir, readFile, rm } from "node:fs/promises";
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

// ----------------------------------------------------- end of Koodo Reader

// The reading engine is Koodo Reader's, so the app ships its licence (AGPL-3.0)
// and the list of what it takes from Koodo Reader and other projects.
await cp(path.join(koodo, "LICENSE"), path.join(dist, "LICENSE.txt"));
await cp("../NOTICE.md", path.join(dist, "NOTICE.md"));
for (const name of ["reader.html", "host.css", "migrate.html"])
  await cp(path.join("host", name), path.join(dist, name));
await cp("engine/engine.html", path.join(dist, "engine.html"));

try {
  await build({
    entryPoints: {
      host: "host/host.js",
      migrate: "host/migrate.js",
      engine: "engine/engine.js",
    },
    bundle: true,
    minify: true,
    outdir: dist,
    external: ["/lib/pdfjs/pdf.mjs"],
    format: "iife",
    target: "chrome100",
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
