#!/usr/bin/env node
/**
 * check-site.mjs — repository-local project-site gate (FS-0059, ADR-0015).
 *
 * Builds the Eleventy site under `site/` and then validates the artifact it
 * produced:
 *
 *   1. the output is exactly the publication set below — nothing missing,
 *      nothing extra, nothing stale;
 *   2. every HTML page carries a document language, a title, a visible heading,
 *      and navigation to the three rendered routes;
 *   3. every `href`/`src` resolves: site paths to an output file (directory URLs
 *      to `index.html`), fragments to an `id`/named anchor, external HTTP(S),
 *      mail, and telephone URLs by type — and nothing else. An unsupported
 *      scheme, a path outside the configured project prefix, a missing file, or
 *      a missing fragment fails the check.
 *
 * No network access: the build reads the checkout and the committed lockfile's
 * installed dependencies; this validator only reads the output tree.
 *
 * Usage:
 *   node scripts/check-site.mjs                  # build, then validate site/_site
 *   node scripts/check-site.mjs --no-build       # validate the existing output
 *   node scripts/check-site.mjs --output DIR     # validate DIR instead of site/_site
 *   node scripts/check-site.mjs --base-path /x/  # override the project prefix
 *
 * Exit status: 0 when the site is publishable, 1 otherwise.
 */

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const SCRIPT_DIR = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(SCRIPT_DIR, "..");
const SITE_DIR = path.join(REPO_ROOT, "site");
const DEFAULT_OUTPUT = path.join(SITE_DIR, "_site");
const DEFAULT_BASE_PATH = "/conventional-agents/";

/** The complete publication set (FS-0059 SC-3). */
export const EXPECTED_ARTIFACTS = [
  "404.html",
  "adopt/index.html",
  "assets/site.css",
  "index.html",
  "reference/index.html",
];

/** Site routes every page must link to (navigation contract, SC-3). */
const NAVIGATION_TARGETS = ["", "adopt/", "reference/"];

const EXTERNAL_URL = /^(?:https?:|mailto:|tel:)/i;
const ANY_SCHEME = /^[a-zA-Z][a-zA-Z0-9+.-]*:/;
const LINK_ATTRIBUTE = /(?:href|src)\s*=\s*(?:"([^"]*)"|'([^']*)')/gi;
const ANCHOR_ID = /\sid\s*=\s*(?:"([^"]*)"|'([^']*)')/gi;
const ANCHOR_NAME = /<a\b[^>]*\sname\s*=\s*(?:"([^"]*)"|'([^']*)')/gi;

function parseArgs(argv) {
  const options = { build: true, output: DEFAULT_OUTPUT, basePath: DEFAULT_BASE_PATH };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--no-build") {
      options.build = false;
    } else if (arg === "--output") {
      const value = argv[++i];
      if (!value) throw new Error("--output requires a directory");
      options.output = path.resolve(process.cwd(), value);
    } else if (arg.startsWith("--output=")) {
      options.output = path.resolve(process.cwd(), arg.slice("--output=".length));
    } else if (arg === "--base-path") {
      const value = argv[++i];
      if (!value) throw new Error("--base-path requires a value");
      options.basePath = value;
    } else if (arg.startsWith("--base-path=")) {
      options.basePath = arg.slice("--base-path=".length);
    } else {
      throw new Error(`unknown argument: ${arg}`);
    }
  }
  if (!options.basePath.startsWith("/") || !options.basePath.endsWith("/")) {
    throw new Error(`base path must start and end with '/': ${options.basePath}`);
  }
  return options;
}

function runBuild() {
  const bin = path.join(SITE_DIR, "node_modules", ".bin", "eleventy");
  if (!fs.existsSync(bin)) {
    console.error(
      "ERROR: site dependencies are not installed — run `npm --prefix site ci --ignore-scripts` first.",
    );
    process.exit(1);
  }
  // Eleventy merges new output into an existing directory rather than
  // replacing it, so a reused workspace could publish a stale artifact from a
  // previous build (e.g. a page whose source route was removed). The build
  // output is removed before the generator runs, so the validated tree can
  // only be what THIS build produced. The canonical output dir is
  // site/_site (eleventy.config.js: output: "_site").
  const buildOutput = path.join(SITE_DIR, "_site");
  fs.rmSync(buildOutput, { recursive: true, force: true });
  try {
    execFileSync(bin, ["--quiet"], { cwd: SITE_DIR, stdio: "inherit" });
  } catch (error) {
    console.error("ERROR: the Eleventy build failed; no artifact was validated.");
    if (error.status) console.error(`       build exit status: ${error.status}`);
    process.exit(1);
  }
}

function listFiles(root) {
  const files = [];
  const walk = (dir, prefix) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      const absolute = path.join(dir, entry.name);
      const relative = prefix ? `${prefix}/${entry.name}` : entry.name;
      if (entry.isDirectory()) walk(absolute, relative);
      else files.push(relative);
    }
  };
  walk(root, "");
  return files.sort();
}

function decodeEntities(value) {
  return value
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'");
}

function collectMatches(html, pattern) {
  const values = [];
  pattern.lastIndex = 0;
  let match = pattern.exec(html);
  while (match) {
    values.push(match[1] ?? match[2] ?? "");
    match = pattern.exec(html);
  }
  return values;
}

function anchorsOf(html) {
  const anchors = new Set(collectMatches(html, ANCHOR_ID));
  for (const name of collectMatches(html, ANCHOR_NAME)) anchors.add(name);
  return anchors;
}

function validatePresentation(pagePath, html, basePath, problems) {
  const fail = (message) => problems.push(`${pagePath}: ${message}`);
  if (!/<html\b[^>]*\slang\s*=\s*"[^"]+"/i.test(html)) fail("missing a document language on <html>");
  const title = html.match(/<title>([^<]*)<\/title>/i);
  if (!title || title[1].trim() === "") fail("missing a non-empty <title>");
  if (!/<h1\b[^>]*>[\s\S]*?\S[\s\S]*?<\/h1>/i.test(html)) fail("missing a visible <h1> heading");
  for (const route of NAVIGATION_TARGETS) {
    const href = `${basePath}${route}`;
    const escaped = href.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    if (!new RegExp(`href\\s*=\\s*"${escaped}"`, "i").test(html)) {
      fail(`navigation does not link to ${href}`);
    }
  }
}

function validateLinks(pagePath, html, context, problems) {
  const { outputDir, fileSet, anchorsByPage, basePath } = context;
  const pageDir = path.posix.dirname(pagePath);
  for (const rawValue of collectMatches(html, LINK_ATTRIBUTE)) {
    const raw = decodeEntities(rawValue).trim();
    const fail = (message) => problems.push(`${pagePath}: link "${rawValue}" — ${message}`);
    if (raw === "") {
      fail("empty URL");
      continue;
    }
    if (EXTERNAL_URL.test(raw) || raw.startsWith("//")) continue;
    if (ANY_SCHEME.test(raw)) {
      fail("unsupported or unsafe URL scheme");
      continue;
    }

    const hashAt = raw.indexOf("#");
    const fragment = hashAt === -1 ? "" : raw.slice(hashAt + 1);
    let pathPart = hashAt === -1 ? raw : raw.slice(0, hashAt);
    const queryAt = pathPart.indexOf("?");
    if (queryAt !== -1) pathPart = pathPart.slice(0, queryAt);

    let targetPage;
    if (pathPart === "") {
      targetPage = pagePath;
    } else {
      let localPath;
      if (pathPart.startsWith("/")) {
        if (!pathPart.startsWith(basePath)) {
          fail(`site path is outside the configured project prefix ${basePath}`);
          continue;
        }
        localPath = pathPart.slice(basePath.length);
      } else {
        localPath = path.posix.join(pageDir === "." ? "" : pageDir, pathPart);
      }

      let decoded;
      try {
        decoded = decodeURIComponent(localPath);
      } catch {
        fail("malformed percent-encoding");
        continue;
      }
      const normalized = path.posix.normalize(decoded);
      if (normalized === ".." || normalized.startsWith("../")) {
        fail("path escapes the site output directory");
        continue;
      }
      const candidate = normalized === "." || normalized === "" ? "index.html" : normalized;
      const resolved = candidate.endsWith("/") ? `${candidate}index.html` : candidate;
      if (!fileSet.has(resolved)) {
        fail(`does not resolve to an output file (expected ${resolved})`);
        continue;
      }
      targetPage = resolved;
    }

    if (fragment === "") continue;
    if (!targetPage.endsWith(".html")) {
      fail("fragment target is not an HTML page");
      continue;
    }
    const anchors = anchorsByPage.get(targetPage);
    if (!anchors || !anchors.has(fragment)) {
      fail(`missing fragment target #${fragment} in ${targetPage}`);
    }
  }
}

function main() {
  let options;
  try {
    options = parseArgs(process.argv.slice(2));
  } catch (error) {
    console.error(`ERROR: ${error.message}`);
    process.exit(1);
  }

  if (options.build) runBuild();

  if (!fs.existsSync(options.output) || !fs.statSync(options.output).isDirectory()) {
    console.error(`ERROR: no site output at ${options.output} — run the build first.`);
    process.exit(1);
  }

  const actual = listFiles(options.output);
  const problems = [];

  const fileSet = new Set(actual);
  for (const expected of EXPECTED_ARTIFACTS) {
    if (!fileSet.has(expected)) problems.push(`missing artifact: ${expected}`);
  }
  for (const found of actual) {
    if (!EXPECTED_ARTIFACTS.includes(found)) problems.push(`unexpected artifact: ${found}`);
  }

  const htmlPages = actual.filter((file) => file.endsWith(".html"));
  const anchorsByPage = new Map();
  for (const page of htmlPages) {
    const html = fs.readFileSync(path.join(options.output, page), "utf8");
    anchorsByPage.set(page, anchorsOf(html));
  }

  let linkCount = 0;
  for (const page of EXPECTED_ARTIFACTS.filter((file) => file.endsWith(".html"))) {
    if (!fileSet.has(page)) continue;
    const html = fs.readFileSync(path.join(options.output, page), "utf8");
    validatePresentation(page, html, options.basePath, problems);
    validateLinks(page, html, { ...options, fileSet, anchorsByPage }, problems);
    linkCount += collectMatches(html, LINK_ATTRIBUTE).length;
  }

  if (problems.length > 0) {
    for (const problem of problems) console.error(`ERROR: ${problem}`);
    console.error(`site:check FAILED — ${problems.length} problem(s).`);
    process.exit(1);
  }

  console.log(
    `site:check OK — ${EXPECTED_ARTIFACTS.length} artifacts, ${linkCount} links verified under ${options.basePath}`,
  );
}

main();
