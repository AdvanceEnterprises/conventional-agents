/**
 * Source contract for the project site (FS-0059 SC-2).
 *
 * Each route is rendered from canonical Markdown already tracked by this
 * repository. Nothing here copies a source document into `site/`: the files are
 * read from the checkout at build time and a missing or empty source fails the
 * build rather than rendering a stale page.
 */

import fs from "node:fs";
import path from "node:path";
import { createMarkdownRenderer } from "./markdown.js";

export const REPOSITORY_URL = "https://github.com/AdvanceEnterprises/conventional-agents";

export const PAGES = [
  {
    key: "overview",
    route: "",
    title: "Overview",
    description:
      "A prescriptive governance framework for agentic development: role contracts, process gates, templates, and workflow patterns.",
    sources: ["README.md"],
  },
  {
    key: "adopt",
    route: "adopt/",
    title: "Adoption guide",
    description:
      "How conventional-agents integrates with a host repository and how it resolves conflicts between instruction sources.",
    sources: ["INTEGRATION.md"],
  },
  {
    key: "reference",
    route: "reference/",
    title: "Canonical reference",
    description:
      "The repository's own indexes of Feature Specs, Change Plans, and Architecture Decision Records.",
    sources: [
      "docs/specifications/README.md",
      "docs/change-plans/README.md",
      "docs/decisions/README.md",
    ],
  },
];

/** Repo-relative source path -> site route (relative to the project base path). */
export const ROUTES = new Map(
  PAGES.flatMap((page) => page.sources.map((source) => [source, page.route])),
);

function readSource(repoRoot, source) {
  const absolute = path.join(repoRoot, source);
  let text;
  try {
    text = fs.readFileSync(absolute, "utf8");
  } catch (error) {
    throw new Error(
      `site build: required source '${source}' is unreadable (${error.code || error.message})`,
    );
  }
  if (text.trim() === "") {
    throw new Error(`site build: required source '${source}' is empty`);
  }
  return text;
}

/**
 * @param {object} options
 * @param {string} options.repoRoot absolute path to the repository checkout
 * @param {string} options.basePath project-site base path with leading/trailing slash
 */
export function renderSourcePages({ repoRoot, basePath }) {
  const renderer = createMarkdownRenderer({
    basePath,
    repoUrl: REPOSITORY_URL,
    routes: ROUTES,
  });

  const pages = {};
  for (const page of PAGES) {
    // One anchor registry per rendered page: the reference route concatenates
    // three source documents, whose headings collide by design ("Lifecycle"
    // appears in both the FS and PLAN indexes).
    const anchors = new Map();
    const sections = page.sources.map((source) =>
      renderer.render(readSource(repoRoot, source), source, anchors),
    );
    pages[page.key] = {
      ...page,
      sources: [...page.sources],
      html: sections.join('\n<hr class="source-divider">\n'),
    };
  }
  return pages;
}

/** Normalizes a project path such as "conventional-agents" or "/x/" for use in URLs. */
export function normalizeBasePath(value) {
  const trimmed = String(value || "").trim();
  if (trimmed === "" || trimmed === "/") return "/";
  return `/${trimmed.replace(/^\/+/, "").replace(/\/+$/, "")}/`;
}
