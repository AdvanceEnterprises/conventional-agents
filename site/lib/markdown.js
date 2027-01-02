/**
 * Markdown rendering for the project site.
 *
 * The site has no second content tree: every rendered route is produced from a
 * canonical Markdown file already tracked by this repository. This module is
 * the only place that turns that Markdown into HTML, so link handling lives
 * here too.
 *
 * Link rules (FS-0059 SC-4):
 * - fragment-only links stay on the page;
 * - external URLs (http/https/mailto/tel, protocol-relative) are left alone;
 * - a repository-relative path that maps to a rendered route becomes a
 *   site-relative link under the configured project base path;
 * - any other repository-relative path becomes a public GitHub `blob/trunk`
 *   source link (or `tree/trunk` for a directory), so nothing dangles;
 * - a path that would escape the repository root fails the build.
 */

import path from "node:path";
import MarkdownIt from "markdown-it";

const EXTERNAL_URL = /^(?:[a-zA-Z][a-zA-Z0-9+.-]*:|\/\/)/;

/** GitHub-style heading slug, used for in-page fragment targets. */
export function slugifyHeading(text) {
  return text
    .normalize("NFKD")
    .toLowerCase()
    .replace(/[`*_~[\]()]/g, "")
    .replace(/[^\p{L}\p{N}\s-]/gu, "")
    .trim()
    .replace(/\s+/g, "-");
}

/** Adds stable `id` attributes to headings, de-duplicating within a page. */
function headingAnchors(md) {
  md.core.ruler.push("heading_anchors", (state) => {
    const seen = state.env?.anchors instanceof Map ? state.env.anchors : new Map();
    for (let i = 0; i < state.tokens.length; i += 1) {
      const token = state.tokens[i];
      if (token.type !== "heading_open") continue;
      const inline = state.tokens[i + 1];
      const text = inline && inline.type === "inline" ? inline.content : "";
      const base = slugifyHeading(text) || "section";
      const seenCount = seen.get(base) ?? 0;
      seen.set(base, seenCount + 1);
      token.attrSet("id", seenCount === 0 ? base : `${base}-${seenCount}`);
    }
  });
}

/**
 * @param {object} options
 * @param {string} options.basePath project-site base path, e.g. "/conventional-agents/"
 * @param {string} options.repoUrl  public repository URL, no trailing slash
 * @param {Map<string,string>} options.routes repo-relative source path -> site route
 */
export function createMarkdownRenderer({ basePath, repoUrl, routes }) {
  const md = new MarkdownIt({ html: false, linkify: false, typographer: false });
  md.use(headingAnchors);

  const blobBase = `${repoUrl}/blob/trunk/`;
  const treeBase = `${repoUrl}/tree/trunk/`;

  function rewriteUrl(url, sourcePath) {
    const raw = String(url).trim();
    if (raw === "" || raw.startsWith("#")) return raw;
    if (EXTERNAL_URL.test(raw)) return raw;

    const hashAt = raw.indexOf("#");
    const fragment = hashAt === -1 ? "" : raw.slice(hashAt);
    let pathPart = hashAt === -1 ? raw : raw.slice(0, hashAt);

    let query = "";
    const queryAt = pathPart.indexOf("?");
    if (queryAt !== -1) {
      query = pathPart.slice(queryAt);
      pathPart = pathPart.slice(0, queryAt);
    }
    if (pathPart === "") return `${query}${fragment}`;

    const rooted = pathPart.startsWith("/");
    const relative = rooted ? pathPart.replace(/^\/+/, "") : pathPart;
    const resolved = rooted
      ? path.posix.normalize(relative)
      : path.posix.normalize(path.posix.join(path.posix.dirname(sourcePath), relative));

    if (resolved === ".." || resolved.startsWith("../")) {
      throw new Error(
        `site build: link '${raw}' in '${sourcePath}' escapes the repository root`,
      );
    }

    const route = routes.get(resolved);
    if (route !== undefined) return `${basePath}${route}${query}${fragment}`;

    const directoryLink = resolved.endsWith("/") || resolved === ".";
    const linkedPath = resolved === "." ? "" : resolved;
    const encoded = linkedPath
      .split("/")
      .map((segment) => encodeURIComponent(segment))
      .join("/");
    return `${directoryLink ? treeBase : blobBase}${encoded}${query}${fragment}`;
  }

  md.core.ruler.push("rewrite_links", (state) => {
    const sourcePath = state.env?.sourcePath;
    if (!sourcePath) throw new Error("site build: markdown rendered without a sourcePath");
    for (const token of state.tokens) {
      if (token.type !== "inline" || !Array.isArray(token.children)) continue;
      for (const child of token.children) {
        if (child.type === "link_open") {
          child.attrSet("href", rewriteUrl(child.attrGet("href"), sourcePath));
        } else if (child.type === "image") {
          child.attrSet("src", rewriteUrl(child.attrGet("src"), sourcePath));
        }
      }
    }
  });

  return {
    render(markdown, sourcePath, anchors = new Map()) {
      return md.render(markdown, { sourcePath, anchors });
    },
    rewriteUrl,
  };
}
