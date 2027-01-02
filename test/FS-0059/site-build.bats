#!/usr/bin/env bats
# FS-0059 (SC-1, SC-2, SC-3, SC-7, SC-9) — the project site builds from the
# repository's own public Markdown and publishes exactly the declared artifact
# set. These tests run the real locked install/build path; they do not stub the
# generator, and they never contact GitHub.
#
# The site build needs the site-scoped dependency tree. Under the hermetic
# `npm run validate` (npm_config_offline with an empty cache) the suite skips
# with an actionable message rather than fetching; the CI `test-bats` job and
# any local run with network install the locked tree and execute the suite.

load "helpers"

setup_file() {
  cd "$(site_repo_root)"
  require_site_deps
  npm run -s site:check
}

setup() {
  REPO_ROOT="$(site_repo_root)"
  SITE_OUT="$REPO_ROOT/site/_site"
}

@test "test_sc_1__locked_node24_eleventy_build" {
  run jq -r '.engines.node' "$REPO_ROOT/site/package.json"
  [ "$status" -eq 0 ]
  case "$output" in
    *24*) ;;
    *) echo "site/package.json does not declare a Node 24 engine: $output"; return 1 ;;
  esac

  run jq -r '.devDependencies["@11ty/eleventy"]' "$REPO_ROOT/site/package.json"
  [ "$status" -eq 0 ]
  [ -n "$output" ]

  [ -f "$REPO_ROOT/site/package-lock.json" ]
  run jq -r '.packages["node_modules/@11ty/eleventy"].version' "$REPO_ROOT/site/package-lock.json"
  [ "$status" -eq 0 ]
  [ "$output" = "$(jq -r '.devDependencies["@11ty/eleventy"]' "$REPO_ROOT/site/package.json")" ]

  # The root package must not acquire the site's dependencies.
  run jq -r '((.dependencies // {}) + (.devDependencies // {})) | keys[]' "$REPO_ROOT/package.json"
  [ "$status" -eq 0 ]
  case "$output" in
    *11ty*|*eleventy*) echo "root package.json depends on the site toolchain"; return 1 ;;
  esac

  # The locked build produced the entry page.
  [ -f "$SITE_OUT/index.html" ]
}

@test "test_sc_2__canonical_sources_are_read_at_build_time" {
  local copy="$BATS_TEST_TMPDIR/checkout"
  local source

  mkdir -p "$copy"
  for source in \
    README.md \
    INTEGRATION.md \
    docs/specifications/README.md \
    docs/change-plans/README.md \
    docs/decisions/README.md; do
    mkdir -p "$copy/$(dirname "$source")"
    cp "$REPO_ROOT/$source" "$copy/$source"
  done
  mkdir -p "$copy/site"
  cp -R "$REPO_ROOT/site/src" "$copy/site/src"
  cp -R "$REPO_ROOT/site/lib" "$copy/site/lib"
  cp "$REPO_ROOT/site/eleventy.config.js" "$REPO_ROOT/site/package.json" "$copy/site/"
  ln -s "$REPO_ROOT/site/node_modules" "$copy/site/node_modules"

  printf '\n\nSC2-SENTINEL-MARKER only-in-the-checkout\n' >> "$copy/README.md"

  cd "$copy/site"
  run node "$copy/site/node_modules/.bin/eleventy" --quiet
  [ "$status" -eq 0 ]

  # The edited source is reflected in the rebuilt route…
  run grep -c 'SC2-SENTINEL-MARKER' "$copy/site/_site/index.html"
  [ "$status" -eq 0 ]
  [ "$output" -ge 1 ]

  # …without a maintained copy of any canonical document inside site/.
  run grep -rl 'SC2-SENTINEL-MARKER' "$REPO_ROOT/site"
  [ "$status" -ne 0 ]
  [ ! -e "$REPO_ROOT/site/README.md" ]
  [ ! -e "$REPO_ROOT/site/INTEGRATION.md" ]

  # A missing required source fails the build instead of rendering a stale copy.
  rm "$copy/INTEGRATION.md"
  run node "$copy/site/node_modules/.bin/eleventy" --quiet
  [ "$status" -ne 0 ]
  [[ "$output" == *"required source 'INTEGRATION.md' is unreadable"* ]]
}

@test "test_sc_3__exact_publication_page_set" {
  run bash -c "cd '$SITE_OUT' && find . -type f | sed 's|^\./||' | sort"
  [ "$status" -eq 0 ]
  local expected
  expected="404.html
adopt/index.html
assets/site.css
index.html
reference/index.html"
  [ "$output" = "$expected" ]
}

@test "test_sc_7__nested_404_assets_resolve" {
  [ -f "$SITE_OUT/404.html" ]

  # The 404 page is served for nested paths, so its asset and navigation links
  # must be project-prefix-absolute, not document-relative.
  run grep -c 'href="/conventional-agents/assets/site.css"' "$SITE_OUT/404.html"
  [ "$status" -eq 0 ]
  [ "$output" -eq 1 ]

  run grep -c 'href="/conventional-agents/"' "$SITE_OUT/404.html"
  [ "$status" -eq 0 ]
  [ "$output" -ge 1 ]

  run grep -c 'href="/conventional-agents/adopt/"' "$SITE_OUT/404.html"
  [ "$status" -eq 0 ]
  [ "$output" -ge 1 ]

  run bash -c "grep -q '<h1' '$SITE_OUT/404.html'"
  [ "$status" -eq 0 ]
}

@test "test_fs59__rebuild_cleans_stale_output" {
  # Round-B regression (CA #281): Eleventy merges new output into an existing
  # output directory rather than replacing it, so a reused workspace could
  # publish a stale artifact from a previous build (for example a page whose
  # source route was removed). check-site.mjs must remove the build output
  # before regenerating, so the validated tree is only what this build made.
  printf '<html lang="en"><head><title>stale</title></head><body>stale</body></html>' \
    > "$SITE_OUT/adopt/index.html.stale-tmp"
  run npm run -s site:check
  echo "$output" >&2
  [ "$status" -eq 0 ]
  [ ! -e "$SITE_OUT/adopt/index.html.stale-tmp" ]
}

@test "test_sc_9__no_retired_private_publication_apparatus" {
  run grep -rIl -e 'reviewed_source_digest' -e 'reviewed-source-digest' -e 'content-manifest' \
    "$REPO_ROOT/site" "$REPO_ROOT/scripts/check-site.mjs" \
    --exclude-dir=node_modules --exclude-dir=_site
  [ "$status" -ne 0 ]

  # Source links identify the public repository on its branch path; no SHA is
  # used as a publication boundary.
  run grep -rIEq 'conventional-agents/(blob|tree)/[0-9a-f]{7,40}/' "$SITE_OUT"
  [ "$status" -ne 0 ]
}
