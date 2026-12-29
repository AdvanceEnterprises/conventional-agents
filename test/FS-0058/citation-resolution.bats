#!/usr/bin/env bats
# FS-0058 — local governed-ID citation resolution gate.
#
# check-citations.sh scans governed documents and fails when a cited
# FS/PLAN/ADR ID does not resolve in the repository's own registries.
# This suite is the regression coverage for FS-0058 / PLAN-0063; it does
# not cover cross-PR stale-citation drift (FS-0040 / PLAN-0046).

SCRIPT="$BATS_TEST_DIRNAME/../../scripts/check-citations.sh"

new_repo() {
  local repo="$1"
  mkdir -p "$repo/docs/specifications" "$repo/docs/change-plans" \
           "$repo/docs/decisions"
  git -C "$repo" init -q -b trunk
  git -C "$repo" config user.name "Fixture"
  git -C "$repo" config user.email "fixture@example.test"
}

seed_docs() {
  local repo="$1"
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
EOF
  cat > "$repo/docs/change-plans/PLAN-0001-live.md" <<'EOF'
---
type: change-plan
id: PLAN-0001
status: approved
---
# PLAN-0001
EOF
  cat > "$repo/docs/decisions/ADR-0001-live.md" <<'EOF'
---
type: adr
id: ADR-0001
status: accepted
---
# ADR-0001
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "seed"
}

@test "passes when all citations resolve" {
  local repo="$BATS_TEST_TMPDIR/ok"
  new_repo "$repo"
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
See ADR-0001 and PLAN-0001.
EOF
  cat > "$repo/docs/change-plans/PLAN-0001-live.md" <<'EOF'
---
type: change-plan
id: PLAN-0001
status: approved
---
# PLAN-0001
Implements FS-0001.
EOF
  cat > "$repo/docs/decisions/ADR-0001-live.md" <<'EOF'
---
type: adr
id: ADR-0001
status: accepted
---
# ADR-0001
Driven by FS-0001.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "seed"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 0 ]
  echo "$output" | grep -qF "OK: all governed-ID citations resolve"
}

@test "fails on unresolved FS citation" {
  local repo="$BATS_TEST_TMPDIR/missing-fs"
  new_repo "$repo"; seed_docs "$repo"
  cat > "$repo/docs/decisions/ADR-0001-live.md" <<'EOF'
---
type: adr
id: ADR-0001
status: accepted
---
# ADR-0001
See FS-9999.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "cite missing fs"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 1 ]
  echo "$output" | grep -qF "FS-9999"
}

@test "fails on unresolved PLAN citation" {
  local repo="$BATS_TEST_TMPDIR/missing-plan"
  new_repo "$repo"; seed_docs "$repo"
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
Tracked by PLAN-9999.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "cite missing plan"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 1 ]
  echo "$output" | grep -qF "PLAN-9999"
}

@test "fails on unresolved ADR citation" {
  local repo="$BATS_TEST_TMPDIR/missing-adr"
  new_repo "$repo"; seed_docs "$repo"
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
Requires ADR-9999.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "cite missing adr"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 1 ]
  echo "$output" | grep -qF "ADR-9999"
}

@test "exempted IDs are not reported" {
  local repo="$BATS_TEST_TMPDIR/exempt"
  new_repo "$repo"; seed_docs "$repo"
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
See FS-9999 for a future spec.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "cite exempt fs"

  run env CA_TARGET_REPO="$repo" CA_CITATION_EXEMPT="FS-9999" bash "$SCRIPT"

  [ "$status" -eq 0 ]
  echo "$output" | grep -qF "OK: all governed-ID citations resolve"
}

@test "command-line exemptions combine with environment" {
  local repo="$BATS_TEST_TMPDIR/exempt-cli"
  new_repo "$repo"; seed_docs "$repo"
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
See FS-9999 and PLAN-9999.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "cite two exempt ids"

  run env CA_TARGET_REPO="$repo" CA_CITATION_EXEMPT="FS-9999" \
    bash "$SCRIPT" --exempt PLAN-9999

  [ "$status" -eq 0 ]
}

@test "self-citation is allowed" {
  local repo="$BATS_TEST_TMPDIR/self"
  new_repo "$repo"; seed_docs "$repo"
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
This is FS-0001.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "self cite"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 0 ]
}

@test "comma-separated environment exemptions are honored" {
  local repo="$BATS_TEST_TMPDIR/exempt-env-comma"
  new_repo "$repo"; seed_docs "$repo"
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
See FS-9999 and PLAN-9999.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "cite two exempt ids"

  run env CA_TARGET_REPO="$repo" CA_CITATION_EXEMPT="FS-9999,PLAN-9999" bash "$SCRIPT"

  [ "$status" -eq 0 ]
  echo "$output" | grep -qF "OK: all governed-ID citations resolve"
}

@test "invalid exemption token exits 2 with a diagnostic" {
  run bash "$SCRIPT" --exempt FOO

  [ "$status" -eq 2 ]
  echo "$output" | grep -qF "invalid exemption 'FOO'"
}

@test "malformed environment exemption exits 2 instead of aborting silently" {
  local repo="$BATS_TEST_TMPDIR/bad-env-exempt"
  new_repo "$repo"; seed_docs "$repo"

  # A filter that matched nothing used to kill the script under
  # `set -euo pipefail` (exit 1, zero bytes) before the scan ran. It must be a
  # usage error naming the offending token, with no silent truncated report.
  run env CA_TARGET_REPO="$repo" CA_CITATION_EXEMPT="FS-9999,not-an-id" bash "$SCRIPT"

  [ "$status" -eq 2 ]
  echo "$output" | grep -qF "invalid exemption 'not-an-id'"
}

@test "invalid input exits with usage" {
  run bash "$SCRIPT" --not-a-flag

  [ "$status" -eq 2 ]
  echo "$output" | grep -qF "unknown option"
}

@test "non-directory CA_TARGET_REPO exits 2" {
  run env CA_TARGET_REPO="/nonexistent/path" bash "$SCRIPT"

  [ "$status" -eq 2 ]
}

@test "a bad RIPGREP_CONFIG_PATH does not produce a false OK" {
  local repo="$BATS_TEST_TMPDIR/bad-ripgrep-config"
  new_repo "$repo"; seed_docs "$repo"
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
See FS-9999.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "cite missing fs"

  # A config written for a newer rg: --definitely-not-a-flag is an unknown
  # option, and the old code swallowed rg's error with `|| true`, reporting
  # exit 0 "OK" from an empty scan. `--no-config` must ignore the ambient
  # config so the real finding (FS-9999) is still reported, non-zero.
  local bad_config="$BATS_TEST_TMPDIR/ripgrep.conf"
  printf '%s\n' '--definitely-not-a-flag' > "$bad_config"

  run env CA_TARGET_REPO="$repo" RIPGREP_CONFIG_PATH="$bad_config" bash "$SCRIPT"

  [ "$status" -eq 1 ]
  echo "$output" | grep -qF "FS-9999"
}

@test "an id-less registry file does not abort the scan" {
  local repo="$BATS_TEST_TMPDIR/id-less-registry-file"
  new_repo "$repo"; seed_docs "$repo"
  # One id-less file per registry directory, each named so it sorts last: the
  # id-less file used to be the last thing register_ids saw, leaving the
  # function returning 1, and `set -euo pipefail` killed the sort pipeline with
  # exit 1 and zero output before the scan ran. A skipped file is normal input,
  # not a scan failure.
  printf '# notes\nNo front matter, no numeric ID token.\n' \
    > "$repo/docs/specifications/FS-zzz-notes.md"
  printf '# notes\nNo front matter, no numeric ID token.\n' \
    > "$repo/docs/change-plans/PLAN-zzz-notes.md"
  printf '# notes\nNo front matter, no numeric ID token.\n' \
    > "$repo/docs/decisions/ADR-zzz-notes.md"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "id-less registry notes"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 0 ]
  [ -n "$output" ]
  echo "$output" | grep -qF "OK: all governed-ID citations resolve"
}

@test "the grep fallback runs when rg is absent from PATH" {
  local repo="$BATS_TEST_TMPDIR/no-rg"
  new_repo "$repo"; seed_docs "$repo"
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
See FS-9999.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "cite missing fs"

  # A PATH holding every external tool the scan needs except rg: the pure-grep
  # fallback of scan_files is otherwise unreachable, so a broken fallback could
  # ship a false OK on hosts without ripgrep. Symlinks keep the fixture honest —
  # nothing else about the environment changes.
  local bin="$BATS_TEST_TMPDIR/no-rg-bin"
  mkdir -p "$bin"
  local tool resolved
  for tool in bash awk sed grep find sort tr basename mktemp rm cat; do
    resolved="$(command -v "$tool" 2>/dev/null)" || continue
    ln -sf "$resolved" "$bin/$tool"
  done
  [ -x "$bin/bash" ]
  [ -x "$bin/grep" ]

  # Guard the fixture itself: if rg were reachable the run below would take the
  # ripgrep branch and this case would cover nothing.
  run env PATH="$bin" "$bin/bash" -c 'command -v rg'
  [ "$status" -eq 1 ]

  run env CA_TARGET_REPO="$repo" PATH="$bin" "$bin/bash" "$SCRIPT"

  [ "$status" -eq 1 ]
  echo "$output" | grep -qF "unresolved governed-ID citation"
  echo "$output" | grep -qF "FS-9999"
}

@test "a ripgrep read error fails closed instead of reporting OK" {
  local repo="$BATS_TEST_TMPDIR/rg-read-error"
  new_repo "$repo"; seed_docs "$repo"
  # The repo carries a real unresolved citation, so a read error swallowed as
  # "no matches" would report a false OK — the failure mode this branch exists
  # to prevent.
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
See FS-9999.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "cite missing fs"

  # rg exit >= 2 is a read error (permission denied, unreadable file). The stub
  # reproduces that status and records the call, so the assertions below prove
  # the branch was reached by an actual invocation rather than skipped.
  local bin="$BATS_TEST_TMPDIR/rg-error-bin"
  local marker="$BATS_TEST_TMPDIR/rg-invoked"
  mkdir -p "$bin"
  cat > "$bin/rg" <<EOF
#!/usr/bin/env bash
printf 'invoked\n' >> "$marker"
exit 2
EOF
  chmod +x "$bin/rg"

  run env CA_TARGET_REPO="$repo" PATH="$bin:$PATH" bash "$SCRIPT"

  [ "$status" -eq 2 ]
  echo "$output" | grep -qF "ripgrep failed while scanning the governed corpus"
  echo "$output" | grep -qF "exit 2"
  [ -s "$marker" ]
}

@test "a body horizontal rule is not front matter: the filename ID is kept (M2)" {
  local repo="$BATS_TEST_TMPDIR/body-frontmatter"
  new_repo "$repo"; seed_docs "$repo"
  # A malformed registry doc with `---` / `id: FS-0777` / `---` in its BODY:
  # the old parser treated any `---` line as front matter, registered FS-0777
  # instead of deriving FS-0002 from the filename, and the body citation
  # `FS-0777` then falsely resolved — exit 0, no findings.
  cat > "$repo/docs/specifications/FS-0002-body-rule.md" <<'EOF'
# FS-0002

---

id: FS-0777

---

Cites FS-0777.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "body horizontal rule not front matter"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 1 ]
  echo "$output" | grep -qF "docs/specifications/FS-0002-body-rule.md"
  echo "$output" | grep -qF "FS-0777"
}

@test "a failing find cannot empty the scan (M1, portable traversal)" {
  local repo="$BATS_TEST_TMPDIR/find-fails"
  new_repo "$repo"; seed_docs "$repo"
  cat > "$repo/docs/specifications/FS-0001-live.md" <<'EOF'
---
type: feature-spec
id: FS-0001
status: approved
---
# FS-0001
See FS-9999.
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "cite missing fs"

  # Simulate macOS BSD find: GNU-only `-maxdepth` is rejected with a usage
  # error and exit 1. The old code ran find inside process substitution, so the
  # error was swallowed, SCAN_FILES stayed empty, and the script reported
  # "no governed documents to scan" instead of scanning. Traversal no longer
  # shells out to find at all.
  local bin="$BATS_TEST_TMPDIR/find-fails-bin"
  local stub="$bin/find"
  mkdir -p "$bin"
  printf '#!/usr/bin/env bash\necho "find: -maxdepth: unknown option" >&2\nexit 1\n' > "$stub"
  chmod +x "$stub"

  run env CA_TARGET_REPO="$repo" PATH="$bin:$PATH" bash "$SCRIPT"

  [ "$status" -eq 1 ]
  echo "$output" | grep -qF "unresolved governed-ID citation"
  echo "$output" | grep -qF "FS-9999"
}

@test "the scan stays at the top level of each registry directory" {
  local repo="$BATS_TEST_TMPDIR/top-level-scope"
  new_repo "$repo"; seed_docs "$repo"
  # Markdown nested below a registry directory is out of scope (FS-0058): the
  # glob replaces the GNU `find -maxdepth 1` without widening the corpus.
  mkdir -p "$repo/docs/specifications/nested"
  printf '# notes\nCites FS-9999 in a nested file.\n' \
    > "$repo/docs/specifications/nested/notes.md"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "nested markdown out of scope"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 0 ]
  [ -n "$output" ]
  echo "$output" | grep -qF "OK: all governed-ID citations resolve"
}
