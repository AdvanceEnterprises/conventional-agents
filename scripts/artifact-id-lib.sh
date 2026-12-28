# artifact-id-lib.sh — shared proposal-class artifact-ID / filename resolution
# for check-run-batch.sh and check-run-manifest.sh (FS-0050). Sourced, never
# executed.
#
# Two legal filename shapes resolve to the same artifact ID:
#   docs/<dir>/<ID>-<slug>.md   (e.g. docs/decisions/ADR-0049-agent-runs.md)
#   docs/<dir>/<ID>.md          (e.g. docs/decisions/ADR-0005.md)
# A bare-ID shape is a legitimate front-matter identity (issue: ADR-0000 through
# ADR-0010 carry no slug); a detector must not treat it as unresolvable.

# artifact_id_of_path <path> — print the FS-/PLAN-/ADR- ID named by a
# proposal-class path, e.g.
#   docs/specifications/FS-0050-run-batch-tier-integrity-check.md -> FS-0050
#   docs/decisions/ADR-0001.md                                   -> ADR-0001
# Fails for index READMEs and non-document paths.
artifact_id_of_path() {
  local path="$1" base kind rest num
  case "$path" in
    docs/specifications/*|docs/change-plans/*|docs/decisions/*) ;;
    *) return 1 ;;
  esac
  base="${path##*/}"
  case "$base" in
    FS-[0-9][0-9][0-9][0-9]-*.md|FS-[0-9][0-9][0-9][0-9].md|PLAN-[0-9][0-9][0-9][0-9]-*.md|PLAN-[0-9][0-9][0-9][0-9].md|ADR-[0-9][0-9][0-9][0-9]-*.md|ADR-[0-9][0-9][0-9][0-9].md) ;;
    *) return 1 ;;
  esac
  kind="${base%%-*}"
  rest="${base#*-}"
  num="${rest%%-*}"
  num="${num%.md}"
  case "$num" in
    [0-9][0-9][0-9][0-9]) ;;
    *) return 1 ;;
  esac
  printf '%s-%s' "$kind" "$num"
}

# artifact_path_of_id <id> <tree-files> — print the proposal-class document
# path carrying <id> in the given tracked-file list (e.g. from
# `git ls-tree -r --name-only`), or:
#   exit 0  path printed
#   exit 1  shape recognized, no matching document
#   exit 2  unrecognized ID shape
# Both filename shapes (ID-slug.md and bare ID.md) resolve to the same ID, so
# a legal front-matter identity can never be permanently uncompensatable.
artifact_path_of_id() {
  local id="$1" tree_files="$2" pat file
  case "$id" in
    FS-[0-9][0-9][0-9][0-9])   pat="^docs/specifications/$id(-[^/]*)?\.md$" ;;
    PLAN-[0-9][0-9][0-9][0-9]) pat="^docs/change-plans/$id(-[^/]*)?\.md$" ;;
    ADR-[0-9][0-9][0-9][0-9])  pat="^docs/decisions/$id(-[^/]*)?\.md$" ;;
    *) return 2 ;;
  esac
  file="$(printf '%s\n' "$tree_files" | { grep -E "$pat" || true; } | head -n 1)"
  [ -n "$file" ] || return 1
  printf '%s' "$file"
}
