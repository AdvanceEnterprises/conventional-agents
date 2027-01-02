#!/usr/bin/env bats
# FS-0059 (SC-4, SC-5) — link resolution and the validator's fail-closed
# behaviour. Positive cases run against the real build; negative cases mutate a
# throwaway copy of the output tree so a broken link can never be confused with
# the checked-in site.
#
# Like site-build.bats, this suite needs the site-scoped dependency tree and
# skips under the hermetic `npm run validate` when that tree is absent.

load "helpers"

setup_file() {
  cd "$(site_repo_root)"
  require_site_deps
  npm run -s site:check
}

setup() {
  REPO_ROOT="$(site_repo_root)"
  SITE_OUT="$REPO_ROOT/site/_site"
  VALIDATOR="$REPO_ROOT/scripts/check-site.mjs"
}

fresh_copy() {
  local dest="$1"
  rm -rf "$dest"
  cp -R "$SITE_OUT" "$dest"
}

inject_link() {
  python3 - "$1" "$2" <<'PY'
import sys

path, href = sys.argv[1], sys.argv[2]
with open(path, encoding="utf-8") as handle:
    html = handle.read()
html = html.replace("</main>", '<p><a href="%s">injected</a></p>\n    </main>' % href, 1)
with open(path, "w", encoding="utf-8") as handle:
    handle.write(html)
PY
}

validate() {
  run bash -c "node '$VALIDATOR' --no-build --output '$1' 2>&1"
}

@test "test_sc_4__internal_and_fragment_links_resolve" {
  validate "$SITE_OUT"
  [ "$status" -eq 0 ]

  # Repository-relative source links become public trunk links, never dangling
  # site paths or document-relative ones.
  run grep -c 'href="https://github.com/AdvanceEnterprises/conventional-agents/blob/trunk/CONTRIBUTING.md"' "$SITE_OUT/index.html"
  [ "$status" -eq 0 ]
  [ "$output" -eq 1 ]
  run grep -rIc 'href="\./' "$SITE_OUT"
  [ "$status" -ne 0 ]

  local copy="$BATS_TEST_TMPDIR/case"

  # A fragment with no matching anchor fails and names the fragment.
  fresh_copy "$copy"
  inject_link "$copy/index.html" "#no-such-anchor-in-this-page"
  validate "$copy"
  [ "$status" -ne 0 ]
  [[ "$output" == *"missing fragment target #no-such-anchor-in-this-page"* ]]

  # A site path with no output file fails and names the expected file.
  fresh_copy "$copy"
  inject_link "$copy/index.html" "/conventional-agents/no-such-route/"
  validate "$copy"
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not resolve to an output file (expected no-such-route/index.html)"* ]]

  # An unsafe scheme is rejected rather than treated as a local path.
  fresh_copy "$copy"
  inject_link "$copy/index.html" "javascript:alert(1)"
  validate "$copy"
  [ "$status" -ne 0 ]
  [[ "$output" == *"unsupported or unsafe URL scheme"* ]]

  # A path outside the configured project prefix is rejected.
  fresh_copy "$copy"
  inject_link "$copy/index.html" "/some-other-project/page/"
  validate "$copy"
  [ "$status" -ne 0 ]
  [[ "$output" == *"outside the configured project prefix"* ]]

  # External HTTP(S), mail, telephone, and protocol-relative URLs are by-type
  # accepted even though no output file named like them exists.
  fresh_copy "$copy"
  inject_link "$copy/index.html" "https://example.test/elsewhere"
  validate "$copy"
  [ "$status" -eq 0 ]
  fresh_copy "$copy"
  inject_link "$copy/index.html" "mailto:maintainer@example.test"
  validate "$copy"
  [ "$status" -eq 0 ]
}

@test "test_sc_5__validator_fails_closed_without_network" {
  local copy="$BATS_TEST_TMPDIR/case"

  # An extra file left behind by an earlier build is rejected, not ignored.
  fresh_copy "$copy"
  : > "$copy/stale-page.html"
  validate "$copy"
  [ "$status" -ne 0 ]
  [[ "$output" == *"unexpected artifact: stale-page.html"* ]]

  # A missing expected page is named.
  fresh_copy "$copy"
  rm "$copy/reference/index.html"
  validate "$copy"
  [ "$status" -ne 0 ]
  [[ "$output" == *"missing artifact: reference/index.html"* ]]

  # Deterministic and offline: two runs with the proxy environment pointed at a
  # dead port produce identical results, so the validator cannot be reaching a
  # network service.
  fresh_copy "$copy"
  local first second
  run env HTTP_PROXY=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9 \
    ALL_PROXY=http://127.0.0.1:9 node "$VALIDATOR" --no-build --output "$copy"
  [ "$status" -eq 0 ]
  first="$output"
  run env HTTP_PROXY=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9 \
    ALL_PROXY=http://127.0.0.1:9 node "$VALIDATOR" --no-build --output "$copy"
  [ "$status" -eq 0 ]
  second="$output"
  [ "$first" = "$second" ]
}
