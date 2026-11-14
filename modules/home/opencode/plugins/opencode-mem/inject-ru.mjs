#!/usr/bin/env node
// Inject a Russian dictionary into the prebuilt opencode-mem web bundle.
//
// Upstream ships the web UI with hardcoded translations (en/de/zh/ar/tr/nl)
// inside a hashed, minified asset. The dictionary is module-scoped, so the
// only non-invasive place to add a language is that bundle itself.
//
// The dictionary is keyed by content, not by the minified variable name or
// the asset hash, so a version bump keeps working. Missing keys stay English
// at runtime (upstream fallback); a missing anchor fails the build loudly.
import { readFileSync, writeFileSync, readdirSync, unlinkSync } from "node:fs";
import { join } from "node:path";
import { spawnSync } from "node:child_process";

const [webDir, dictPath] = process.argv.slice(2);
if (!webDir || !dictPath) {
  console.error("usage: inject-ru.mjs <dist/web> <ru.json>");
  process.exit(2);
}

const fail = (msg) => {
  console.error(`inject-ru: ${msg}`);
  process.exit(1);
};

const bundle = readdirSync(join(webDir, "assets")).find(
  (name) => /^index-.*\.js$/.test(name) && !name.endsWith(".ru.js"),
);
if (!bundle) fail("no dist/web/assets/index-*.js found");
const bundlePath = join(webDir, "assets", bundle);
let js = readFileSync(bundlePath, "utf8");

// Upstream starts the translation table with the English object. The exact
// prefix (language tag + first key) is stable across 2.32.0 and 2.42.0 and
// does not depend on the minified variable that holds the table.
const anchor = '{en:{"tab-stats":';
const at = js.indexOf(anchor);
if (at < 0) fail(`translation anchor ${anchor} not found in ${bundle}`);

// The English value object begins right after "en:".
const enOpen = at + 4;
if (js[enOpen] !== "{") fail(`unexpected translation layout in ${bundle}`);

// Find the matching close brace, skipping quoted strings (values are
// backtick-quoted by the minifier, keys are double-quoted).
const matchingBrace = (src, open) => {
  let depth = 0;
  let i = open;
  while (i < src.length) {
    const c = src[i];
    if (c === '"' || c === "'" || c === "`") {
      const quote = c;
      i++;
      while (i < src.length) {
        if (src[i] === "\\") i += 2;
        else if (src[i] === quote) { i++; break; }
        else i++;
      }
      continue;
    }
    if (c === "{") depth++;
    else if (c === "}" && --depth === 0) return i;
    i++;
  }
  throw new Error("unbalanced braces in translation table");
};

const enClose = matchingBrace(js, enOpen);
const enLiteral = js.slice(enOpen, enClose + 1);
const en = new Function(`return (${enLiteral})`)();
const ru = JSON.parse(readFileSync(dictPath, "utf8"));

const placeholders = (text) => [...text.matchAll(/\{([a-zA-Z0-9_]+)\}/g)].map((m) => m[1]).sort().join(",");
const missing = [];
for (const key of Object.keys(en)) {
  if (!(key in ru)) { missing.push(key); continue; }
  const a = placeholders(en[key]);
  const b = placeholders(ru[key]);
  if (a !== b) fail(`placeholder mismatch for "${key}": en=[${a}] ru=[${b}]`);
}
for (const [key, value] of Object.entries(ru)) {
  if (typeof value !== "string" || !value.trim()) fail(`empty translation for "${key}"`);
}
const extra = Object.keys(ru).filter((key) => !(key in en));

if (js.startsWith(",ru:", enClose + 1)) {
  console.log("inject-ru: bundle already contains ru");
} else {
  js = `${js.slice(0, enClose + 1)},ru:${JSON.stringify(ru)}${js.slice(enClose + 1)}`;
}

// Best-effort cosmetic patches: keep them non-fatal so a future upstream
// rewrite only costs a warning instead of a broken build.
const patch = (from, to, label) => {
  const count = js.split(from).length - 1;
  if (count === 0) {
    console.warn(`inject-ru: skipped ${label} (pattern not found)`);
    return;
  }
  js = js.split(from).join(to);
};

patch(
  "n===`de`?`de-DE`:`en-US`;",
  "n===`de`?`de-DE`:n===`ru`?`ru-RU`:`en-US`;",
  "ru-RU date locale",
);
patch('aria-label="Close" title="Close"', 'aria-label="Закрыть" title="Закрыть"', "toast close label");
patch('aria-label="Main"', 'aria-label="Основная навигация"', "nav label");
patch('aria-label="Notifications"', 'aria-label="Уведомления"', "toast region label");

const check = spawnSync(process.execPath, ["--input-type=module", "--check"], {
  input: js,
  encoding: "utf8",
});
if (check.status !== 0) fail(`patched bundle is not valid JavaScript: ${check.stderr.trim()}`);

// Assets are served with "immutable" cache headers. Keep the URL stable and
// the browser would reuse the cached English bundle after an update, so the
// patched file gets a new name and index.html is repointed to it.
const patchedBundle = bundle.replace(/\.js$/, ".ru.js");
writeFileSync(join(webDir, "assets", patchedBundle), js);
unlinkSync(bundlePath);

const indexPath = join(webDir, "index.html");
let html = readFileSync(indexPath, "utf8");
const assetRef = `/assets/${bundle}`;
if (!html.includes(assetRef)) fail(`index.html does not reference ${assetRef}`);
html = html.replaceAll(assetRef, `/assets/${patchedBundle}`);

const title = "OpenCode Memory Explorer";
if (html.includes(`<title>${title}</title>`)) {
  html = html.replace(`<title>${title}</title>`, `<title>${ru["title"]}</title>`);
} else {
  console.warn("inject-ru: skipped index.html title (pattern not found)");
}
writeFileSync(indexPath, html);

console.log(
  `inject-ru: ru keys=${Object.keys(ru).length}, missing=${missing.length}, extra=${extra.length}` +
    (missing.length ? ` (missing: ${missing.join(", ")})` : ""),
);
