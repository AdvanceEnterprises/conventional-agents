#!/usr/bin/env bash
# cross-repo-lint.sh — Validate ADR/FS/PLAN consistency across sibling repos
#
# Checks:
#   1. Agent-Attribution trailer format (FS-0017) across recent commits
#      (anchored; fails closed on shallow clones that cannot resolve the anchor)
#   2. README index consistency (all doc files referenced)
#   3. FS/PLAN numbering validity within each repo (no duplicate IDs)
#   4. Post-boundary cron attribution requires terminal mode=autonomous
#      and emits a digest line summarizing cron-attribution coverage.
#      Already-landed nonconforming commits are reported as EXEMPT only when
#      an exact SHA is recorded in the audited repo's exemption ledger.
#
# Bash 3.2+ compatible (no associative arrays).
#
# Usage:
#   ./scripts/cross-repo-lint.sh                    # heuristic repo discovery
#   CA_REPO_DIRS="/path/to/ca:/path/to/ff:/path/to/pp" ./scripts/cross-repo-lint.sh
#   CA_TARGET_REPO="/path/to/ca" ./scripts/cross-repo-lint.sh   # single repo
#
# Environment:
#   CA_REPO_DIRS     — colon-separated list of repo roots (defaults to heuristics)
#   CA_TARGET_REPO   — single repo path override (takes precedence over CA_REPO_DIRS)
#   STRICT_TOOLS     — set to 1 to fail on missing tools (default: 0)
#   COMMIT_RANGE     — git log range for attribution check. The range must already
#                      exist locally; this script never fetches a remote.
#   CRON_ATTRIBUTION_BOUNDARY — ISO-8601 UTC timestamp or epoch seconds. Cron
#                      commits at or before the boundary are grandfathered.
#                      Default: 2026-10-03T00:00:00Z (the adoption boundary).
#   CRON_AGENT_EMAILS — space-separated unattended actor emails. Empty by
#                      default; set explicitly to enable attribution checks.
#   CA_ATTRIBUTION_EXEMPTIONS — path to a recorded-exemption ledger for the
#                      terminal mode=autonomous rule. Default: the audited
#                      repo's .github/agent-attribution-exemptions.tsv. A
#                      named path that does not exist fails closed.
#   CA_SKIP_ATTRIBUTION — set to 1 to skip the attribution check entirely
#                      when the allowlists are unconfigured; the run reports
#                      SKIP, never "enforced".
set -euo pipefail

FRAMEWORK_HOME="$(cd "$(dirname "$0")/.." && pwd)"
STRICT_TOOLS="${STRICT_TOOLS:-0}"
COMMIT_RANGE="${COMMIT_RANGE:-}"
CRON_ATTRIBUTION_BOUNDARY="${CRON_ATTRIBUTION_BOUNDARY:-2026-10-03T00:00:00Z}"
DIED=false

err() { echo "FAIL: $*" >&2; DIED=true; }
info() { echo "  $*"; }

# ── tool check ────────────────────────────────────────────────────────────────
# Only enforce tool presence when STRICT_TOOLS=1 (default: warn and continue).
# The list covers every command the script uses, including coreutils used
# mid-run (head, sort, uniq, tr, basename, awk, sed, grep).
if [ "$STRICT_TOOLS" = "1" ]; then
  for _tool in git grep sed awk basename head sort uniq tr date; do
    if ! command -v "$_tool" >/dev/null 2>&1; then
      echo "ERROR: required tool '$_tool' not found" >&2
      exit 1
    fi
  done
fi

# ── locate repos ─────────────────────────────────────────────────────────────
REPOS=()
if [ -n "${CA_TARGET_REPO:-}" ]; then
  [ -d "$CA_TARGET_REPO/.git" ] && REPOS=("$CA_TARGET_REPO")
elif [ -n "${CA_REPO_DIRS:-}" ]; then
  IFS=':' read -ra _repos <<< "$CA_REPO_DIRS"
  for _r in "${_repos[@]}"; do
    [ -d "$_r/.git" ] && REPOS+=("$_r")
  done
else
  # Heuristic: walk up from $FRAMEWORK_HOME to find sibling repos of the
  # governance stack this script lints. The sibling-name set is empty by
  # default — a caller names its layout explicitly via CA_SIBLING_NAMES
  # (space-separated), or points at the target with CA_REPO_DIRS /
  # CA_TARGET_REPO. The unconfigured heuristic resolves nothing.
  PARENT="$(cd "$FRAMEWORK_HOME/.." && pwd)"
  for _name in ${CA_SIBLING_NAMES:-}; do
    _dir="$PARENT/$_name"
    [ -d "$_dir/.git" ] && REPOS+=("$_dir")
  done
fi

if [ ${#REPOS[@]} -eq 0 ]; then
  echo "ERROR: Could not locate any repos. Set CA_REPO_DIRS or CA_TARGET_REPO, or name siblings via CA_SIBLING_NAMES." >&2
  exit 1
fi

# Print repo names using basename
_repo_names=""
for _r in "${REPOS[@]}"; do
  [ -n "$_repo_names" ] && _repo_names="$_repo_names, "
  _repo_names="$_repo_names$(basename "$_r")"
done
echo "==> cross-repo-lint: ${#REPOS[@]} repos = $_repo_names"
echo ""

# ── helper: resolve default branch ───────────────────────────────────────────
_resolve_default_branch() {
  local repo="$1"
  local result
  # origin/HEAD symbolic-ref returns e.g. "refs/remotes/origin/trunk"; strip to bare name
  result="$(git -C "$repo" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null)" || result=""
  result="${result##refs/remotes/origin/}"
  if [ -z "$result" ]; then
    # Try common branch names
    for _try in trunk main master; do
      if git -C "$repo" rev-parse --verify "origin/$_try" >/dev/null 2>&1; then
        result="$_try"
        break
      fi
    done
  fi
  echo "${result:-trunk}"
}

# Convert the configured cron adoption boundary to epoch seconds. Accepting
# epoch seconds keeps the check portable on systems whose `date` implementations
# disagree about ISO-8601 parsing; the documented/default form remains UTC ISO.
_parse_cron_boundary() {
  local value="$1" parsed=""
  if printf '%s\n' "$value" | grep -qE '^[0-9]+$'; then
    printf '%s\n' "$value"
    return 0
  fi
  if ! printf '%s\n' "$value" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'; then
    return 1
  fi
  # GNU/coreutils date (Linux) first.
  parsed="$(date -u -d "$value" +%s 2>/dev/null || true)"
  if [ -z "$parsed" ]; then
    # BSD date (macOS) fallback for the documented UTC form.
    parsed="$(date -ju -f '%Y-%m-%dT%H:%M:%SZ' "$value" +%s 2>/dev/null || true)"
  fi
  if printf '%s\n' "$parsed" | grep -qE '^[0-9]+$'; then
    printf '%s\n' "$parsed"
    return 0
  fi
  return 1
}

if ! CRON_BOUNDARY_EPOCH="$(_parse_cron_boundary "$CRON_ATTRIBUTION_BOUNDARY")"; then
  echo "ERROR: invalid CRON_ATTRIBUTION_BOUNDARY '$CRON_ATTRIBUTION_BOUNDARY' — use ISO-8601 UTC (YYYY-MM-DDTHH:MM:SSZ) or epoch seconds" >&2
  exit 1
fi

# ── recorded exemptions for the cron-boundary rule (FS-0043 SC-8) ────────────
# A post-boundary cron commit that ALREADY LANDED without the terminal marker
# cannot be repaired here: rewriting the commit falsifies the audit record, and
# FS-0043's non-goals plus workflows/git-and-gh-conventions.md forbid editing
# trailers retroactively ("the trailer is the audit record"). The reconciliation
# is an explicit, reviewed ledger of exact commit SHAs, each carrying its own
# evidence. The rule keeps enforcing for every other commit, and an exempted
# commit is still REPORTED (never silently absorbed into a green run).
#
# Resolution, per audited repository:
#   1. CA_ATTRIBUTION_EXEMPTIONS — explicit path, one ledger for every repo.
#      A named ledger that does not exist fails closed: the caller's recorded
#      evidence went missing, which must not read as "no exemptions".
#   2. <repo>/.github/agent-attribution-exemptions.tsv — the default. The ledger
#      lives beside the history it describes, so a consumer carries its own and
#      a multi-repo sweep never cross-applies another repo's exemptions.
#   3. neither present — no exemptions, exactly the pre-ledger behavior.
# Line format: <40-hex sha><TAB><YYYY-MM-DD recorded><TAB><evidence>
# `#` comments and blank lines are ignored. Anything else is a hard failure.
#
# Scope is deliberately narrow: only the terminal-mode=autonomous rule (SC-1) is
# exemptible. A missing, malformed, or wrongly formatted trailer is never
# covered — those remedies are "write it" and "move it", not "record it".
CA_ATTRIBUTION_EXEMPTIONS="${CA_ATTRIBUTION_EXEMPTIONS:-}"
_EX_SHA=()
_EX_DATE=()
_EX_REASON=()

# Load one repository's ledger into the _EX_* globals. Called per repo, after the
# repo is known to exist; a malformed entry records an error (fail closed) and is
# skipped, so the rest of the ledger still reports accurately.
_load_attribution_exemptions() {
  local repo="$1" name="$2" path line sha date reason lineno=0
  _EX_SHA=()
  _EX_DATE=()
  _EX_REASON=()
  if [ -n "$CA_ATTRIBUTION_EXEMPTIONS" ]; then
    path="$CA_ATTRIBUTION_EXEMPTIONS"
    if [ ! -f "$path" ]; then
      err "$name: CA_ATTRIBUTION_EXEMPTIONS names '$path', which does not exist — a named exemption ledger fails closed rather than silently exempting nothing"
      return 0
    fi
  else
    path="$repo/.github/agent-attribution-exemptions.tsv"
    [ -f "$path" ] || return 0
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    lineno=$((lineno + 1))
    case "$line" in
      ''|'#'*) continue ;;
    esac
    # Tab-separated; the evidence field is free text and keeps embedded spaces.
    sha=""
    date=""
    reason=""
    IFS=$'\t' read -r sha date reason <<<"$line"
    if ! printf '%s\n' "$sha" | grep -qE '^[0-9a-f]{40}$'; then
      err "$name: exemption ledger $path line $lineno — first field must be a full 40-character lowercase commit SHA (got '${sha}')"
      continue
    fi
    if ! printf '%s\n' "$date" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'; then
      err "$name: exemption ledger $path line $lineno — second field must be the recorded date as YYYY-MM-DD (got '${date}')"
      continue
    fi
    if [ -z "$(printf '%s' "$reason" | tr -d '[:space:]')" ]; then
      err "$name: exemption ledger $path line $lineno — third field must record the evidence for the exemption"
      continue
    fi
    _EX_SHA+=("$sha")
    _EX_DATE+=("$date")
    _EX_REASON+=("$reason")
  done <"$path"
}

# Echo the index of a matching exemption, or fail. Exact-SHA match only: a short
# prefix would let a typo silently excuse a different commit.
_exemption_index() {
  local sha="$1" i=0
  while [ "$i" -lt "${#_EX_SHA[@]}" ]; do
    if [ "${_EX_SHA[$i]}" = "$sha" ]; then
      printf '%s\n' "$i"
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}
# Canonical display form of the boundary (PR #254 round-B review): the FS-0043
# digest suffix pins the shape `boundary: <ISO-8601>`, so when an epoch-second
# value was configured, the emitted output normalizes it back to UTC ISO while
# the raw configured value remains the comparison input (CRON_BOUNDARY_EPOCH).
_epoch_to_iso() {
  local iso=""
  iso="$(date -u -d "@$1" '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || true)"
  if [ -z "$iso" ]; then
    iso="$(date -u -r "$1" '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || true)"
  fi
  printf '%s' "$iso"
}
CRON_BOUNDARY_DISPLAY="$CRON_ATTRIBUTION_BOUNDARY"
if printf '%s\n' "$CRON_ATTRIBUTION_BOUNDARY" | grep -qE '^[0-9]+$'; then
  _iso="$(_epoch_to_iso "$CRON_ATTRIBUTION_BOUNDARY")"
  if printf '%s\n' "$_iso" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'; then
    CRON_BOUNDARY_DISPLAY="$_iso"
  else
    # SC-5: an all-digit value `date` cannot represent (e.g. a number past
    # the range of `date -d @N`) must fail loudly here, before any audit
    # output; SC-8 forbids emitting the raw numeric in the digest suffix.
    echo "ERROR: invalid CRON_ATTRIBUTION_BOUNDARY '$CRON_ATTRIBUTION_BOUNDARY' — epoch value is not a representable date (out of range)" >&2
    exit 1
  fi
fi

# ── check 1: Agent-Attribution format ───────────────────────────────────────
echo "─── check 1: Agent-Attribution trailer format (FS-0017) ───"
# FS-0017: actor name is freeform (may contain parentheses, e.g.
# "Hermes Agent (cron)"); ADR-0021 adds a terminal `; mode=autonomous`
# field for unattended actors. The structural regex accepts both; the
# boundary-aware rule below makes it mandatory for post-boundary cron commits.
ATTRIBUTION_RE='^Agent-Attribution:[[:space:]]*actor=[^;]+;[[:space:]]*model=[^;]+;[[:space:]]*role=[^;]+;[[:space:]]*session=[^;]+(;[[:space:]]*mode=[^;]+)?$'
# Body-scan pattern for the MALFORMED diagnosis (#154). A commit whose
# trailer-parser result is empty is MALFORMED only when the message body
# genuinely carries the canonical trailer — this pattern recognises that
# shape. It MUST stay a strict prefix of ATTRIBUTION_RE's required-key
# sequence: if a key is ever added ahead of `actor=` in ATTRIBUTION_RE,
# update this pattern too, or MALFORMED commits silently re-classify as
# MISSING (the wrong remedy). The #170 review pinned this contract.
BODY_TRAILER_RE='^Agent-Attribution:[[:space:]]*actor='
# Actor emails that must carry an Agent-Attribution trailer. Empty by
# default: each instance configures its own actor aliases explicitly via
# AGENT_EMAILS (and CRON_AGENT_EMAILS for unattended actors), and a
# consumer adopts the pattern with its own addresses. Review-posting
# identities never author commits and are deliberately absent. An
# attribution run with both lists empty fails closed (FS-0047 SC-9) —
# set them, or opt out explicitly with CA_SKIP_ATTRIBUTION=1.
AGENT_EMAILS="${AGENT_EMAILS:-}"
# The cron list is separate from the general agent allowlist because the
# semantic rule is conditional on actor identity. It is independently
# overridable for consumers that use a different unattended address.
CRON_AGENT_EMAILS="${CRON_AGENT_EMAILS:-}"
# Floor for the anchored attribution audit (parity with
# ATTRIBUTION_MIN_ANCHOR in test/FS-0017/commit-attribution.bats): the
# audited range never shrinks below this boundary even if a release tag is
# moved/deleted. Only applies when the floor resolves in the linted repo —
# untagged consumer repos fall back to their ~20 window.
ATTRIBUTION_MIN_ANCHOR="${ATTRIBUTION_MIN_ANCHOR:-v2.1.0}"
TOTAL_BAD=0
EXEMPT_TOTAL=0
for REPO in "${REPOS[@]}"; do
  REPO_NAME="$(basename "$REPO")"
  if ! git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1; then
    echo "  SKIP  $REPO_NAME (not a git repo)"
    continue
  fi

  # Documented opt-out (FS-0047 SC-9, scripts/README.md). An instance with both
  # allowlists unconfigured may set CA_SKIP_ATTRIBUTION=1, and the run must then
  # report SKIP rather than any failure. Resolve it BEFORE range selection: the
  # shallow-clone guard below is part of the attribution audit, so it must not
  # turn an explicit opt-out into a hard failure on a repo that was never going
  # to be audited (review round B, PR #255).
  if [ -z "${AGENT_EMAILS}${CRON_AGENT_EMAILS}" ] && [ "${CA_SKIP_ATTRIBUTION:-0}" = "1" ]; then
    echo "  SKIP  $REPO_NAME (attribution unconfigured; CA_SKIP_ATTRIBUTION=1 — cron boundary not enforced)"
    continue
  fi

  # Resolve default branch and commit range. The validation surface is
  # hermetic: callers must prepare any remote refs before invoking this script.
  DEFAULT_BRANCH="$(_resolve_default_branch "$REPO")"
  # Anchored audit (work item #141): the default range starts at the OLDER
  # of the newest v*-tagged release reachable from the default branch and
  # the ATTRIBUTION_MIN_ANCHOR floor (when it resolves in this repo) — a
  # missing trailer outside a fixed ~20-commit window can no longer pass,
  # and a moved/deleted tag cannot silently shrink the audited set.
  # `--first-parent` keeps the tag anchor deterministic on the release line.
  # Repos without release tags or a resolvable floor fall back to the
  # ~20 window. On pull_request, CI overrides COMMIT_RANGE to the PR's own
  # commits (see lint-docs.yml).
  if [ -n "${COMMIT_RANGE:-}" ]; then
    RANGE="$COMMIT_RANGE"
  else
    # Issue #221: a shallow clone cannot perform the anchored audit that #141
    # relies on, so shallow state is decided BEFORE anchor selection rather than
    # only when no anchor resolves. A depth-limited clone still fetches the tags
    # that point into its window, so `git describe` can return a recent release
    # even though the floor (and the history behind it) is absent; anchoring
    # there audits a truncated range and reports OK — the exact fail-open shape
    # #221 was filed against. Fail closed whenever the clone is shallow and the
    # floor does not resolve locally, independent of which other tags resolve.
    _is_shallow="$(git -C "$REPO" rev-parse --is-shallow-repository 2>/dev/null || printf 'unknown')"
    if [ "$_is_shallow" = "unknown" ]; then
      err "$REPO_NAME: Git cannot determine whether the repository is shallow; the attribution audit cannot be anchored safely. Repair the checkout or set an explicit COMMIT_RANGE"
      continue
    fi
    _floor=""
    if [ -n "$ATTRIBUTION_MIN_ANCHOR" ] && git -C "$REPO" rev-parse --verify --quiet "$ATTRIBUTION_MIN_ANCHOR" >/dev/null 2>&1; then
      _floor="$ATTRIBUTION_MIN_ANCHOR"
    fi
    if [ "$_is_shallow" = "true" ] && [ -z "$_floor" ]; then
      err "$REPO_NAME: repository is shallow and the ATTRIBUTION_MIN_ANCHOR floor does not resolve locally — a release tag inside the fetched window would silently anchor the audit to a truncated range (issue #221). Repair with 'git fetch --unshallow' or set an explicit COMMIT_RANGE that exists in the local clone"
      continue
    fi
    _anchor="$(git -C "$REPO" describe --first-parent --tags --match 'v*' --abbrev=0 "origin/$DEFAULT_BRANCH" 2>/dev/null || true)"
    _range_bottom=""
    if [ -n "$_anchor" ] && [ -n "$_floor" ]; then
      if git -C "$REPO" merge-base --is-ancestor "$_anchor" "$_floor"; then
        RANGE="$_anchor..origin/$DEFAULT_BRANCH"
        _range_bottom="$_anchor"
      else
        RANGE="$_floor..origin/$DEFAULT_BRANCH"
        _range_bottom="$_floor"
      fi
    elif [ -n "$_anchor" ]; then
      RANGE="$_anchor..origin/$DEFAULT_BRANCH"
      _range_bottom="$_anchor"
    elif [ -n "$_floor" ]; then
      RANGE="$_floor..origin/$DEFAULT_BRANCH"
      _range_bottom="$_floor"
    else
      # Reachable only on a non-shallow clone: the shallow case failed closed
      # above, so the ~20 fallback can no longer hide truncated history.
      RANGE="origin/$DEFAULT_BRANCH~20..origin/$DEFAULT_BRANCH"
    fi

    # PR #255 review round B: resolving the floor is NOT proof the anchored
    # history is complete. A shallow clone can fetch the floor tag as a
    # detached boundary commit ('git fetch --depth 1 <remote> tag v2.1.0')
    # while the clone's own shallow boundary still cuts the floor-to-head
    # path — RANGE resolves, rev-list walks only the fetched window, and
    # commits between the boundary and the floor are never visited, so a
    # missing trailer below the boundary can yield OK (fail-open). Prove the
    # path instead of trusting the resolved ref: every shallow-boundary
    # commit must be at-or-below the RANGE bottom, i.e. merge-base must
    # PROVE it an ancestor (through a cut it can only fail, so an
    # unprovable boundary fails closed, and a boundary on a disconnected
    # side branch that is not on the audited path is skipped). Explicit
    # COMMIT_RANGE is the caller's declaration and is not gated here.
    if [ "$_is_shallow" = "true" ] && [ -n "$_range_bottom" ]; then
      _shallow_file="$(git -C "$REPO" rev-parse --path-format=absolute --git-path shallow 2>/dev/null || true)"
      if [ -z "$_shallow_file" ]; then
        case "$(git -C "$REPO" rev-parse --git-dir 2>/dev/null || true)" in
          /*) _shallow_file="$(git -C "$REPO" rev-parse --git-dir)/shallow" ;;
          *) _shallow_file="$REPO/$(git -C "$REPO" rev-parse --git-dir)/shallow" ;;
        esac
      fi
      if [ ! -f "$_shallow_file" ]; then
        err "$REPO_NAME: repository is shallow but the shallow-boundary file cannot be read — the completeness of the floor-to-head path cannot be proven. Repair with 'git fetch --unshallow' or set an explicit COMMIT_RANGE that exists in the local clone"
        continue
      fi
      _boundary_path_cut=""
      while IFS= read -r _boundary; do
        [ -z "$_boundary" ] && continue
        # On the audited path = reachable from origin/<default branch> yet not
        # PROVABLY an ancestor of the range bottom. merge-base cannot walk
        # through a shallow cut, so an unprovable boundary (cut ancestry, e.g.
        # a disconnected floor fetch whose window boundary sits above it)
        # fails closed; a boundary below the floor — at or older than it —
        # proves ancestor and lets the anchored audit proceed.
        if git -C "$REPO" merge-base --is-ancestor "$_boundary" "origin/$DEFAULT_BRANCH" >/dev/null 2>&1 &&
           ! git -C "$REPO" merge-base --is-ancestor "$_boundary" "$_range_bottom" >/dev/null 2>&1; then
          _boundary_path_cut="$_boundary"
          break
        fi
      done < "$_shallow_file"
      if [ -n "$_boundary_path_cut" ]; then
        err "$REPO_NAME: shallow boundary <$_boundary_path_cut> lies between the anchored range bottom ($_range_bottom) and origin/$DEFAULT_BRANCH — commits between the boundary and the floor were never fetched, so the anchored audit would silently skip them (PR #255 review round B). Repair with 'git fetch --unshallow' or set an explicit COMMIT_RANGE that exists in the local clone"
        continue
      fi
    fi
  fi

  # Resolve the RANGE itself, not its two endpoints (issue #194). `git rev-parse
  # --verify` accepts a single rev, and the null object hash resolves as one —
  # but `git rev-list "<null>..HEAD"` errors, so an endpoint-wise check passed
  # while the audit loop iterated zero commits and printed OK; that is exactly
  # the shape GitHub produces for `github.event.before` on a new-branch push.
  # `rev-list` parses the whole range, and — unlike rev-parse — needs no output
  # to succeed: `--max-count=1` bounds the walk, and an empty-but-resolvable
  # range (A == B) still exits 0 with no commits, auditing nothing as the
  # caller declared.
  if ! git -C "$REPO" rev-list --max-count=1 "$RANGE" >/dev/null 2>&1; then
    err "$REPO_NAME: commit range $RANGE is unavailable locally — it does not resolve in this checkout; fetch or prepare the refs, or correct the range, before running cross-repo lint"
    continue
  fi

  BAD_COUNT=0
  MISSING_COUNT=0
  MALFORMED_COUNT=0
  # Cron-attribution marker outcomes partition the audited set exactly:
  #   audited = missing mode=autonomous + unreadable timestamp
  #             + grandfathered + exempt + marker-ok
  # CRON_BAD_COUNT includes only the two failure buckets; exemptions are
  # reported separately and do not turn an explicitly reconciled commit BAD.
  CRON_MISSING_COUNT=0
  CRON_UNREADABLE_COUNT=0
  CRON_GRANDFATHERED_COUNT=0
  CRON_EXEMPT_COUNT=0
  CRON_AUDITED_COUNT=0
  if [ -z "${AGENT_EMAILS}${CRON_AGENT_EMAILS}" ]; then
    err "$REPO_NAME: AGENT_EMAILS and CRON_AGENT_EMAILS are empty — attribution checks cannot run; set them explicitly, or set CA_SKIP_ATTRIBUTION=1 to skip"
    continue
  fi
  _load_attribution_exemptions "$REPO" "$REPO_NAME"
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    COMMIT_HASH=$(echo "$line" | awk '{print $1}')
    AUTHOR_EMAIL=$(git -C "$REPO" log -1 --format="%ae" "$COMMIT_HASH" 2>/dev/null)
    RAW=$(git -C "$REPO" log -1 --format="%(trailers:key=Agent-Attribution,only,separator=%n)" "$COMMIT_HASH" 2>/dev/null | head -1)
    COMMIT_EPOCH=$(git -C "$REPO" log -1 --format="%ct" "$COMMIT_HASH" 2>/dev/null)

    # Check if this commit is agent-authored
    _is_agent=false
    for _ae in $AGENT_EMAILS $CRON_AGENT_EMAILS; do
      [ "$AUTHOR_EMAIL" = "$_ae" ] && _is_agent=true && break
    done
    _is_cron=false
    for _ce in $CRON_AGENT_EMAILS; do
      [ "$AUTHOR_EMAIL" = "$_ce" ] && _is_cron=true && break
    done
    if $_is_cron; then
      CRON_AUDITED_COUNT=$((CRON_AUDITED_COUNT + 1))
    fi

    if [ -z "$RAW" ]; then
      # In-scope offenders so far were all reported as "missing". Two distinct
      # failure modes hide behind that word, and they need opposite responses:
      # a commit that genuinely lacks the trailer needs it written; a commit
      # whose trailer is syntactically present but unreachable by git's trailer
      # parser needs it MOVED — the two confirmed shapes are a trailer
      # displaced by a following paragraph, and a value wrapped across a
      # continuation line. Body-scan separates them.
      # The failing set is unchanged — only the diagnosis differs (issue #154).
      # The scan matches the canonical trailer shape — the `actor=` key directly
      # following the token — so a typo'd or unrelated line (`Agent-Attribution :`,
      # lowercase, missing actor key) is still reported MISSING: the remedy there
      # is still "write it". Only a line that IS the canonical trailer but that
      # git's parser cannot reach is MALFORMED: the remedy is "move it".
      if $_is_agent; then
        if git -C "$REPO" log -1 --format=%B "$COMMIT_HASH" 2>/dev/null | grep -qE "$BODY_TRAILER_RE"; then
          MALFORMED_COUNT=$((MALFORMED_COUNT + 1))
          TOTAL_BAD=$((TOTAL_BAD + 1))
          echo "  BAD  $REPO_NAME <$COMMIT_HASH> malformed Agent-Attribution trailer (present in the message body but unreachable by git's trailer parser — displaced by a following paragraph, or wrapped across lines)"
        else
          MISSING_COUNT=$((MISSING_COUNT + 1))
          TOTAL_BAD=$((TOTAL_BAD + 1))
          echo "  BAD  $REPO_NAME <$COMMIT_HASH> missing Agent-Attribution trailer (agent-authored: $AUTHOR_EMAIL)"
        fi
        if $_is_cron; then
          # A cron commit with no trailer, or with one git's parser cannot
          # reach, cannot end in the terminal marker: it fails the same rule
          # the digest summarizes. Count it in the missing bucket so no
          # failing cron commit hides in the implied "ok" remainder.
          CRON_MISSING_COUNT=$((CRON_MISSING_COUNT + 1))
        fi
      fi
    elif ! echo "$RAW" | grep -qE "$ATTRIBUTION_RE"; then
      BAD_COUNT=$((BAD_COUNT + 1))
      TOTAL_BAD=$((TOTAL_BAD + 1))
      echo "  BAD  $REPO_NAME <$COMMIT_HASH> wrong format: $RAW"
    fi

    # ADR-0021 is conditional by actor, not by the generic trailer grammar:
    # cron identities after the adoption boundary must end in the autonomous
    # marker. Equality is intentionally grandfathered so a boundary can be
    # pinned to an exact commit timestamp without an off-by-one surprise.
    # The timestamp comparison uses committer time (%ct) deliberately: the
    # audit checks the commit as landed in this repository, and a rebase that
    # moves a commit across the boundary should be re-evaluated there.
    if $_is_cron && [ -n "$RAW" ]; then
      if ! printf '%s\n' "$COMMIT_EPOCH" | grep -qE '^[0-9]+$'; then
        # Fail closed: a cron commit whose timestamp cannot be read must not
        # be silently grandfathered by a failed `[` comparison (issue #144
        # review; the comparison below is numeric and needs a validated value).
        # This is its own bucket: the marker was never evaluated, so reporting
        # it as "missing mode=autonomous" would misdescribe a commit that
        # carries the marker (issue #254 review).
        CRON_UNREADABLE_COUNT=$((CRON_UNREADABLE_COUNT + 1))
        TOTAL_BAD=$((TOTAL_BAD + 1))
        echo "  BAD  $REPO_NAME <$COMMIT_HASH> cron attribution timestamp unreadable (empty committer time) — cannot evaluate the boundary (boundary: $CRON_BOUNDARY_DISPLAY)"
      elif [ "$COMMIT_EPOCH" -gt "$CRON_BOUNDARY_EPOCH" ]; then
        if ! echo "$RAW" | grep -qE ';[[:space:]]*mode=autonomous$'; then
          if _ex_idx="$(_exemption_index "$COMMIT_HASH")"; then
            # Recorded, evidenced reconciliation of an already-landed commit —
            # reported, never silent, and never a blanket excuse for a new one.
            CRON_EXEMPT_COUNT=$((CRON_EXEMPT_COUNT + 1))
            EXEMPT_TOTAL=$((EXEMPT_TOTAL + 1))
            echo "  EXEMPT $REPO_NAME <$COMMIT_HASH> cron attribution missing terminal mode=autonomous — recorded ${_EX_DATE[$_ex_idx]}: ${_EX_REASON[$_ex_idx]}"
          else
            CRON_MISSING_COUNT=$((CRON_MISSING_COUNT + 1))
            TOTAL_BAD=$((TOTAL_BAD + 1))
            echo "  BAD  $REPO_NAME <$COMMIT_HASH> cron attribution missing terminal mode=autonomous (boundary: $CRON_BOUNDARY_DISPLAY)"
          fi
        fi
      else
        CRON_GRANDFATHERED_COUNT=$((CRON_GRANDFATHERED_COUNT + 1))
        echo "  INFO $REPO_NAME <$COMMIT_HASH> cron attribution grandfathered (commit timestamp: $COMMIT_EPOCH; boundary: $CRON_BOUNDARY_DISPLAY)"
      fi
    fi
  done < <(git -C "$REPO" log --format="%H %s" "$RANGE" 2>/dev/null)
  # Derived only from the two failure buckets — exempt, grandfathered, and
  # marker-ok outcomes do not increment the failing count.
  CRON_BAD_COUNT=$((CRON_MISSING_COUNT + CRON_UNREADABLE_COUNT))
  _cron_suffix="cron boundary enforced (boundary: $CRON_BOUNDARY_DISPLAY)"
  [ -z "$CRON_AGENT_EMAILS" ] && _cron_suffix="cron boundary NOT configured (CRON_AGENT_EMAILS empty)"
  if [ "$BAD_COUNT" -eq 0 ] && [ "$MISSING_COUNT" -eq 0 ] && [ "$MALFORMED_COUNT" -eq 0 ] && [ "$CRON_BAD_COUNT" -eq 0 ]; then
    if [ "$CRON_EXEMPT_COUNT" -gt 0 ]; then
      # A green run must never hide the fact that it was carried by recorded
      # exemptions; the count is part of the result, not a footnote.
      echo "  OK   $REPO_NAME (all $RANGE commits pass — $CRON_EXEMPT_COUNT recorded historical exemption(s) applied; $_cron_suffix)"
    else
      echo "  OK   $REPO_NAME (all $RANGE commits have correct attribution format; $_cron_suffix)"
    fi
  fi
  # Issue #187 digest: one line summarizing cron-attribution marker coverage so
  # the audit result is not buried in per-commit grandfathered INFO lines. The
  # marker outcomes partition the audited set exactly:
  #   audited = missing mode=autonomous + unreadable timestamp
  #             + grandfathered + exempt + marker-ok
  # Missing includes cron commits with no trailer or one git's parser cannot
  # reach; unreadable timestamp is separate because the marker could not be
  # evaluated. Exact-SHA exemptions are reported in their own bucket. The
  # marker-ok remainder does not imply that the full trailer format passed —
  # structural failures remain visible in the per-commit BAD lines and total.
  if [ -n "$CRON_AGENT_EMAILS" ]; then
    echo "  DIGEST $REPO_NAME: cron attribution — $CRON_AUDITED_COUNT audited, $CRON_MISSING_COUNT missing mode=autonomous, $CRON_UNREADABLE_COUNT unreadable timestamp, $CRON_GRANDFATHERED_COUNT grandfathered, $CRON_EXEMPT_COUNT exempt (boundary: $CRON_BOUNDARY_DISPLAY)"
  fi
done
if [ "$TOTAL_BAD" -gt 0 ]; then
  err "$TOTAL_BAD commit(s) with agent-attribution issues across repos"
fi
if [ "$EXEMPT_TOTAL" -gt 0 ]; then
  echo "EXEMPT: $EXEMPT_TOTAL recorded historical exemption(s) applied — evidence lives in the audited repo's .github/agent-attribution-exemptions.tsv (override: CA_ATTRIBUTION_EXEMPTIONS). Exemptions are exact-SHA and cover only the terminal mode=autonomous rule."
fi
echo ""

# ── check 2: README index consistency ───────────────────────────────────────
echo "─── check 2: README index consistency ───"
for REPO in "${REPOS[@]}"; do
  REPO_NAME="$(basename "$REPO")"
  for doc_type in decisions specifications change-plans; do
    dir="$REPO/docs/$doc_type"
    [ -d "$dir" ] || continue
    readme="$dir/README.md"
    [ -f "$readme" ] || continue
    for f in "$dir"/*.md; do
      [ -f "$f" ] || continue
      BASE=$(basename "$f")
      [ "$BASE" = "README.md" ] && continue
      # Extract ID from frontmatter (between --- delimiters)
      ID=$(awk '/^---$/{f=1; next} f&&/^---$/{exit} f&&/^id:/{print $2; exit}' "$f" 2>/dev/null)
      [ -z "$ID" ] && continue
      if ! grep -qF "$ID" "$readme" 2>/dev/null; then
        DOC_ID="${BASE%.md}"
        if ! grep -qF "$DOC_ID" "$readme" 2>/dev/null; then
          err "$REPO_NAME: $ID ($BASE) has no README index entry in $doc_type/README.md"
        fi
      fi
    done
  done
done
if ! $DIED; then echo "  OK   All docs referenced in README indexes"; fi
echo ""

# ── check 3: FS/PLAN numbering validity within each repo (no duplicates) ────
echo "─── check 3: FS/PLAN numbering validity within each repo (no duplicates) ───"
UNIQUE_OK=true
for REPO in "${REPOS[@]}"; do
  REPO_NAME="$(basename "$REPO")"
  for spec_dir in "$REPO/docs/specifications" "$REPO/docs/change-plans"; do
    [ -d "$spec_dir" ] || continue
    for f in "$spec_dir"/FS-*.md "$spec_dir"/PLAN-*.md; do
      [ -f "$f" ] || continue
      [ -f "$f" ] || continue
      BASE=$(basename "$f")
      _is_fs=false; _is_plan=false
      echo "$BASE" | grep -qE '^FS-[0-9]+' && _is_fs=true
      echo "$BASE" | grep -qE '^PLAN-[0-9]+' && _is_plan=true
      $_is_fs || $_is_plan || continue

      # Extract the ID prefix from filename (with original zero-padding)
      _fn_id="$(echo "$BASE" | sed -n 's/^\(FS-[0-9][0-9]*\|PLAN-[0-9][0-9]*\).*$/\1/p')"
      [ -z "$_fn_id" ] && continue

      # Check frontmatter id: field matches filename ID
      _fm_id=$(awk '/^---$/{f=1; next} f&&/^---$/{exit} f&&/^id:/{print $2; exit}' "$f" 2>/dev/null)
      if [ -n "$_fm_id" ] && [ "$_fm_id" != "$_fn_id" ]; then
        err "$REPO_NAME: $BASE has frontmatter id: $_fm_id but filename suggests $_fn_id"
      fi
    done
  done
done
# Check for intra-repo collisions using sort/uniq (Bash 3.2 compatible)
for REPO in "${REPOS[@]}"; do
  REPO_NAME="$(basename "$REPO")"
  for spec_dir in "$REPO/docs/specifications" "$REPO/docs/change-plans"; do
    [ -d "$spec_dir" ] || continue
    _collisions=$(for f in "$spec_dir"/FS-*.md "$spec_dir"/PLAN-*.md; do
      [ -f "$f" ] || continue
      BASE=$(basename "$f")
      echo "$BASE" | grep -qE '^(FS|PLAN)-[0-9]+' || continue
      # Extract just the FS-#### / PLAN-#### prefix so FS-0017-foo.md and
      # FS-0017-bar.md collide correctly.
      echo "$BASE" | sed -n 's/^\(FS-[0-9][0-9]*\|PLAN-[0-9][0-9]*\).*$/\1/p'
    done | sort | uniq -d)
    if [ -n "$_collisions" ]; then
      err "$REPO_NAME: duplicate IDs in $spec_dir: $(echo "$_collisions" | tr '\n' ' ')"
      UNIQUE_OK=false
    fi
  done
done
if $UNIQUE_OK && ! $DIED; then echo "  OK   No duplicate IDs within repos"; fi
echo ""

# ── summary ─────────────────────────────────────────────────────────────────
if $DIED; then
  echo "FAIL: One or more cross-repo lint checks failed." >&2
  exit 1
else
  echo "OK: All cross-repo lint checks passed for ${#REPOS[@]} repos."
fi
