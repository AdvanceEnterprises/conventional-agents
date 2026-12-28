#!/usr/bin/env bash
# check-run-batch.sh — validate a batch-acceptance commit's tier integrity.
#
# Implements FS-0050 / ADR-0049 (supersedes ADR-0045). A *batch-acceptance commit* — a commit carrying
# an Approved-Artifacts: trailer (the batch list of a recorded approval, per
# ADR-0026) — must accept only proposal-class documents and change no
# implementation surface.
#
# Proposal-class locations: docs/specifications/, docs/change-plans/,
# docs/decisions/, their index READMEs, and CHANGELOG.md. Every other path
# (scripts/, test/, .github/, package.json, integrations/, templates/,
# workflows/, guidelines/, ...) is forbidden in a batch-acceptance diff.
#
# Artifact IDs and their front-matter status are resolved against the tree at
# the commit being validated, not the working tree (PLAN-0056 §7). ID-to-file
# resolution is shared with check-run-manifest.sh via artifact-id-lib.sh, so
# both detectors accept the same legal filename shapes.
#
# Changed paths are enumerated with `git diff-tree -c --root`, which reports
# only content introduced by the commit itself (present in none of its
# parents), plus the root commit's files. A clean merge therefore contributes
# no changed paths — a clean merge carrying an Approved-Artifacts: trailer is
# never judged against branch-side or trunk-side paths.
#
# Error handling fails closed: a shallow or otherwise incomplete clone is
# refused outright (`git rev-parse --is-shallow-repository`), and an
# unavailable diff-tree is an error, never an empty change set.
#
# This is a DETECTION check, not prevention: it reports an overreaching batch
# and exits non-zero, but does not block a merge and does not enforce the
# reserved-path approval gate (ADR-0027 / ADR-0012 concerns). It does NOT
# re-validate the ADR-0026 approval shape (including the self-approval
# comparison — see check-run-manifest.sh, which runs this check per batch
# commit and reports an Approved-By: naming the commit's own author/committer).
#
# Read-only; never fetches or edits. Bash 3.2 compatible — no associative arrays.
set -euo pipefail

# Shared proposal-class artifact-ID / filename resolution for both detectors.
if [ -f "${0%/*}/artifact-id-lib.sh" ]; then
  . "${0%/*}/artifact-id-lib.sh"
else
  echo "ERROR: ${0%/*}/artifact-id-lib.sh not found." >&2
  exit 2
fi

if [ -n "${CA_TARGET_REPO:-}" ]; then
  if ! REPO_ROOT="$(cd "$CA_TARGET_REPO" 2>/dev/null && pwd)"; then
    echo "ERROR: CA_TARGET_REPO='$CA_TARGET_REPO' is not a directory." >&2
    exit 2
  fi
else
  if ! REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)"; then
    echo "ERROR: cannot resolve a Git worktree; run from a repository or set CA_TARGET_REPO." >&2
    exit 2
  fi
fi
cd "$REPO_ROOT"

# Fail closed: a shallow or otherwise incomplete clone enumerates untrustworthy
# changed-path and status sets, so the detectors refuse to run rather than
# report clean on unavailable history.
SHALLOW="$(git rev-parse --is-shallow-repository 2>/dev/null || echo unavailable)"
case "$SHALLOW" in
  false) ;;
  *)
    echo "ERROR: repository history is shallow or unavailable ('$SHALLOW'); the tier-integrity check requires full history." >&2
    exit 2 ;;
esac

usage() {
  cat <<'EOF'
Usage: check-run-batch.sh [<commit-ish>] [--help]

Validate the tier integrity of a batch-acceptance commit (one carrying an
Approved-Artifacts: trailer). Defaults to HEAD.

Exit codes:
  0  no batch-acceptance commit, or a clean proposal-only batch
  1  the batch overreaches (forbidden path, or a missing/unaccepted artifact)
  2  unavailable history, invalid input, or a non-Git working tree

Read-only; never fetches or edits.
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  "") COMMIT="HEAD" ;;
  *) COMMIT="$1" ;;
esac

if ! git cat-file -e "$COMMIT^{commit}" 2>/dev/null; then
  echo "ERROR: '$COMMIT' is not a commit in this repository." >&2
  exit 2
fi

# The batch list. valueonly joins multiple Approved-Artifacts: trailers with
# newlines; each trailer value may itself contain a comma- or space-separated
# list of IDs. The split below tolerates all three shapes.
APPROVED="$(git log -1 --format='%(trailers:key=Approved-Artifacts,valueonly)' "$COMMIT" 2>/dev/null || true)"

# No Approved-Artifacts trailer => not a batch-acceptance commit; not in scope.
if [ -z "$(printf '%s' "$APPROVED" | tr -d ' ,\n')" ]; then
  exit 0
fi

status=0

# Changed paths in this commit only (not a parent's). `-c` emits the combined
# diff — content present in none of the commit's parents — so a clean merge
# contributes nothing (a plain per-commit diff prints nothing at all for merge
# commits, while the per-parent union `-m` produces would wrongly judge a
# clean merge against branch-side and trunk-side paths). The root commit needs
# --root for the same reason. Emptiness is only meaningful when this succeeds;
# a caller must fail closed on a non-zero status instead of treating an
# unavailable diff as "no changes".
if ! CHANGED="$(git diff-tree -c --root --no-commit-id --name-only -r "$COMMIT" 2>/dev/null | sort -u)"; then
  echo "ERROR: cannot enumerate changed paths for $COMMIT; refusing to treat an unavailable diff as 'no changes' (fail closed)." >&2
  exit 2
fi
for path in $CHANGED; do
  [ -n "$path" ] || continue
  case "$path" in
    docs/specifications/*|docs/change-plans/*|docs/decisions/*|CHANGELOG.md) ;;
    *) echo "ERROR: batch-acceptance commit $COMMIT touches forbidden path: $path" >&2; status=1 ;;
  esac
done

# Tracked files at the commit being validated (not the working tree), so the
# artifact resolution and status read are correct for any commit-ish.
TREE_FILES="$(git ls-tree -r --name-only "$COMMIT" 2>/dev/null || true)"

# Resolution lives in artifact_path_of_id (artifact-id-lib.sh), shared with
# check-run-manifest.sh.

# Every listed artifact must resolve to an existing proposal-class document in
# an accepted/approved/implemented state. Tokens are split on commas and
# whitespace before exact matching, so both `ID-1, ID-2` and `ID-1 ID-2` list
# shapes are accepted, and two Approved-Artifacts: trailer lines are joined
# (newline) by the trailer parser and split here as well.
while IFS= read -r id; do
  id="$(printf '%s' "$id" | tr -d '[:space:]')"
  [ -z "$id" ] && continue
  # Resolve via the shared resolution contract: an unrecognized shape, a
  # missing document, and bare-ID filename shapes are handled in one place.
  RESOLVE_RC=0
  RESOLVED="$(artifact_path_of_id "$id" "$TREE_FILES")" || RESOLVE_RC=$?
  if [ "$RESOLVE_RC" -eq 2 ]; then
    echo "ERROR: unrecognized artifact ID '$id' in $COMMIT (expected FS-/PLAN-/ADR-)." >&2
    status=1
    continue
  elif [ "$RESOLVE_RC" -ne 0 ]; then
    echo "ERROR: $id has no matching proposal-class document at $COMMIT." >&2
    status=1
    continue
  fi
  file="$RESOLVED"
  st="$(git show "$COMMIT:$file" 2>/dev/null | sed -n 's/^status:[[:space:]]*//p' | head -n 1 | tr -d '[:space:]"')"
  case "$st" in
    accepted|approved|implemented) ;;
    *) echo "ERROR: $id is '$st' — a batch acceptance may only name accepted/approved/implemented artifacts." >&2; status=1 ;;
  esac
done <<< "$(printf '%s' "$APPROVED" | tr ' ,' '\n')"

exit "$status"
