import path from "node:path";
import { fileURLToPath } from "node:url";

import { normalizeBasePath, renderSourcePages, REPOSITORY_URL } from "./lib/source-pages.js";

const SITE_DIR = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(SITE_DIR, "..");

/**
 * The Pages project site is served under `/<repository>/`. The default is this
 * repository's own project path; `SITE_PATH_PREFIX` lets a local or staged
 * build exercise a different prefix without editing the checked-in default.
 */
const BASE_PATH = normalizeBasePath(process.env.SITE_PATH_PREFIX || "conventional-agents");

export default function eleventyConfig(config) {
  config.addPassthroughCopy({ "src/assets": "assets" });

  config.addGlobalData("site", () => ({
    basePath: BASE_PATH,
    repositoryUrl: REPOSITORY_URL,
    sourceUrl: `${REPOSITORY_URL}/blob/trunk/`,
  }));

  config.addGlobalData("pages", () =>
    renderSourcePages({ repoRoot: REPO_ROOT, basePath: BASE_PATH }),
  );

  return {
    dir: {
      input: "src",
      includes: "_includes",
      data: "_data",
      output: "_site",
    },
    templateFormats: ["njk"],
    markdownTemplateEngine: "njk",
    htmlTemplateEngine: "njk",
  };
}
