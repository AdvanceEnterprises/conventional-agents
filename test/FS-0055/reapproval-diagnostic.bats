#!/usr/bin/env bats
# FS-0055 — run-time diagnostics for amended PLAN approval records.

set -euo pipefail

SCRIPT="$BATS_TEST_DIRNAME/../../scripts/check-status.sh"
APPROVER='Human Reviewer <human@example.test>'

new_repo() {
  local repo="$1"
  mkdir -p "$repo/docs/specifications" "$repo/docs/change-plans" \
           "$repo/docs/decisions" "$repo/config"
  git -C "$repo" init -q
  git -C "$repo" config user.name "Fixture Author"
  git -C "$repo" config user.email "author@example.test"
  cat > "$repo/config/gates.yml" <<'YAML'
reserved_paths: []
exported_prefixes: []
YAML
}

seed_human_approved_plan() {
  local repo="$1"
  local status="${2:-approved}"
  cat > "$repo/docs/specifications/FS-0001-sample.md" <<'FS'
---
type: feature-spec
id: FS-0001
status: approved
title: Sample scope
interfaces:
  - docs/overview.md
---
# FS-0001: Sample scope
FS
  cat > "$repo/docs/change-plans/PLAN-0001-sample.md" <<PLAN
---
type: change-plan
id: PLAN-0001
status: $status
related_specs:
  - FS-0001
approved_by: "$APPROVER"
touches:
  - docs/overview.md
---
# PLAN-0001
PLAN
  printf '| FS-0001 | Sample scope | approved |\n' > "$repo/docs/specifications/README.md"
  printf '| PLAN-0001 | Sample plan | FS-0001 | %s |\n' "$status" > "$repo/docs/change-plans/README.md"
  printf '# Decisions\n' > "$repo/docs/decisions/README.md"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "Approve sample plan" -m "Approved-By: $APPROVER"
}

seed_self_approved_plan() {
  local repo="$1"
  cat > "$repo/docs/specifications/FS-0001-sample.md" <<'FS'
---
type: feature-spec
id: FS-0001
status: approved
title: Sample scope
interfaces:
  - docs/overview.md
---
# FS-0001: Sample scope
FS
  cat > "$repo/docs/change-plans/PLAN-0001-sample.md" <<'PLAN'
---
type: change-plan
id: PLAN-0001
status: approved
related_specs:
  - FS-0001
touches:
  - docs/overview.md
---
# PLAN-0001
PLAN
  printf '| FS-0001 | Sample scope | approved |\n' > "$repo/docs/specifications/README.md"
  printf '| PLAN-0001 | Sample plan | FS-0001 | approved |\n' > "$repo/docs/change-plans/README.md"
  printf '# Decisions\n' > "$repo/docs/decisions/README.md"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "Create self-approved sample plan"
}

@test "SC1: a later plan-touching commit without approval fails with voiding SHA and both recovery paths" {
  local repo="$BATS_TEST_TMPDIR/sc1"
  new_repo "$repo"
  seed_human_approved_plan "$repo"
  printf '\nAmended after approval.\n' >> "$repo/docs/change-plans/PLAN-0001-sample.md"
  git -C "$repo" add docs/change-plans/PLAN-0001-sample.md
  git -C "$repo" commit -q -m "Amend plan without re-approval"
  local voiding_sha
  voiding_sha=$(git -C "$repo" log -1 --format='%H' -- docs/change-plans/PLAN-0001-sample.md)

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  # Canary: if the gate cannot create its front-matter cache (for example a
  # caller TMPDIR that does not exist), it exits 1 for an unrelated reason and
  # rule 6a never runs. Fail with that reason named, not a bare status error.
  [[ "$output" != *"could not create the front-matter cache"* ]]
  [ "$status" -eq 1 ]
  [[ "$output" == *"$voiding_sha"* ]]
  [[ "$output" == *"re-carrying Approved-By"* ]]
  [[ "$output" == *"status: draft and re-approving"* ]]
}

@test "SC2: a matching Approved-By trailer on the latest touching commit emits no rule 6a diagnostic" {
  local repo="$BATS_TEST_TMPDIR/sc2"
  new_repo "$repo"
  seed_human_approved_plan "$repo"
  printf '\nAmended and re-approved.\n' >> "$repo/docs/change-plans/PLAN-0001-sample.md"
  git -C "$repo" add docs/change-plans/PLAN-0001-sample.md
  git -C "$repo" commit -q -m "Amend and re-approve plan" -m "Approved-By: $APPROVER"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 0 ]
  [[ "$output" != *"was amended after its Approved-By record"* ]]
}

@test "SC3: a self-approved plan amended outside its FS interfaces says human approval is now required" {
  local repo="$BATS_TEST_TMPDIR/sc3"
  new_repo "$repo"
  seed_self_approved_plan "$repo"
  python3 - "$repo/docs/change-plans/PLAN-0001-sample.md" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
text = p.read_text(encoding="utf-8")
text = text.replace("  - docs/overview.md\n---", "  - docs/overview.md\n  - docs/private.md\n---", 1)
p.write_text(text, encoding="utf-8")
PY
  git -C "$repo" add docs/change-plans/PLAN-0001-sample.md
  git -C "$repo" commit -q -m "Expand self-approved plan outside interface"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 1 ]
  # Rule 6 already rejects touches outside the FS boundary; FS-0055 requires
  # this amended self-approval case to say plainly that a human is required.
  [[ "$output" == *"requires human approval"* ]]
}

@test "SC4: an approved to in-progress transition without a re-carry names the transition commit" {
  local repo="$BATS_TEST_TMPDIR/sc4"
  new_repo "$repo"
  seed_human_approved_plan "$repo"
  python3 - "$repo/docs/change-plans/PLAN-0001-sample.md" "$repo/docs/change-plans/README.md" <<'PY'
from pathlib import Path
import sys
for name in sys.argv[1:]:
    p = Path(name)
    text = p.read_text(encoding="utf-8")
    text = text.replace("status: approved", "status: in-progress", 1)
    text = text.replace("| approved |", "| in-progress |", 1)
    p.write_text(text, encoding="utf-8")
PY
  git -C "$repo" add docs/change-plans/PLAN-0001-sample.md docs/change-plans/README.md
  git -C "$repo" commit -q -m "Transition plan to in-progress without re-approval"
  local transition_sha
  transition_sha=$(git -C "$repo" log -1 --format='%H' -- docs/change-plans/PLAN-0001-sample.md)

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 1 ]
  [[ "$output" == *"Voiding commit: $transition_sha."* ]]
}

@test "rule 6a honors rule 6's draft guard" {
  local repo="$BATS_TEST_TMPDIR/draft"
  new_repo "$repo"
  seed_human_approved_plan "$repo" draft
  printf '\nDraft amendment without approval.\n' >> "$repo/docs/change-plans/PLAN-0001-sample.md"
  git -C "$repo" add docs/change-plans/PLAN-0001-sample.md
  git -C "$repo" commit -q -m "Amend draft plan without approval"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 0 ]
  [[ "$output" != *"was amended after its Approved-By record"* ]]
}

@test "multiple plans voided by one commit each receive one diagnostic" {
  local repo="$BATS_TEST_TMPDIR/multiple"
  new_repo "$repo"
  seed_human_approved_plan "$repo"
  cp "$repo/docs/change-plans/PLAN-0001-sample.md" "$repo/docs/change-plans/PLAN-0002-sample.md"
  python3 - "$repo/docs/change-plans/PLAN-0002-sample.md" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
p.write_text(p.read_text(encoding="utf-8").replace("PLAN-0001", "PLAN-0002"), encoding="utf-8")
PY
  printf '| PLAN-0002 | Sample plan two | FS-0001 | approved |\n' >> "$repo/docs/change-plans/README.md"
  git -C "$repo" add docs/change-plans/PLAN-0002-sample.md docs/change-plans/README.md
  git -C "$repo" commit -q -m "Approve second sample plan" -m "Approved-By: $APPROVER"
  printf '\nShared unapproved amendment.\n' >> "$repo/docs/change-plans/PLAN-0001-sample.md"
  printf '\nShared unapproved amendment.\n' >> "$repo/docs/change-plans/PLAN-0002-sample.md"
  git -C "$repo" add docs/change-plans/PLAN-0001-sample.md docs/change-plans/PLAN-0002-sample.md
  git -C "$repo" commit -q -m "Amend both plans without re-approval"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 1 ]
  local diagnostic_count
  diagnostic_count=$(printf '%s\n' "$output" | grep -cF "was amended after its Approved-By record")
  [ "$diagnostic_count" -eq 2 ]
  [[ "$output" == *"PLAN-0001-sample.md was amended"* ]]
  [[ "$output" == *"PLAN-0002-sample.md was amended"* ]]
}

@test "a trailer from the plan approver's own commit does not renew approval" {
  local repo="$BATS_TEST_TMPDIR/self-authored-trailer"
  new_repo "$repo"
  seed_human_approved_plan "$repo"
  printf '\nAttempted self-approved amendment.\n' >> "$repo/docs/change-plans/PLAN-0001-sample.md"
  git -C "$repo" add docs/change-plans/PLAN-0001-sample.md
  git -C "$repo" -c user.name="Human Reviewer" -c user.email="human@example.test" \
    commit -q -m "Attempt self-approval" -m "Approved-By: $APPROVER"
  local voiding_sha
  voiding_sha=$(git -C "$repo" log -1 --format='%H' -- docs/change-plans/PLAN-0001-sample.md)

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 1 ]
  [[ "$output" == *"Voiding commit: $voiding_sha."* ]]
}

@test "an untouched human-approved plan produces no rule 6a diagnostic" {
  local repo="$BATS_TEST_TMPDIR/baseline"
  new_repo "$repo"
  seed_human_approved_plan "$repo"

  run env CA_TARGET_REPO="$repo" bash "$SCRIPT"

  [ "$status" -eq 0 ]
  [[ "$output" != *"was amended after its Approved-By record"* ]]
}
