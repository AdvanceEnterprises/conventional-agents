---

type: change-plan
role: implementer
language: n/a
status: draft
related_specs:
  - FS-0057
related_adrs:
  - ADR-0018
  - ADR-0022
  - ADR-0029
  - ADR-0036
  - ADR-0050
consensus_required: false
touches:
  - skills/in-cycle-re-review/SKILL.md
  - skills/index.md
  - docs/specifications/FS-0057-in-cycle-re-review-trace-convention.md
  - docs/change-plans/PLAN-0061-implement-fs-0057-in-cycle-re-review-trace.md
  - docs/specifications/README.md
  - docs/change-plans/README.md
  - CHANGELOG.md
  - test/FS-0057/in-cycle-re-review-trace.bats
created: 2026-10-27
updated: 2026-12-29

---

<!--
`touches:` declares every path this plan will modify, as repo-relative paths or
globs. It is compared against the governing FS's `interfaces:` to route approval:

- Entirely within the FS's `interfaces:` → the plan is derivative of an
  already-approved decision and may self-approve.
- Anything outside them → the plan proposes scope no human sanctioned, and
  requires human approval.

Certain paths always require human approval regardless of the FS's `interfaces:`.
See ADR-0027 for the reserved set and the rationale.

Under-declaring here is a process violation, not a shortcut: the document hygiene
gate checks touched files against the FS `interfaces:` at PR time, so an
under-declared plan fails later and louder.
|-->

## 1. Feature / Issue Reference

* Feature Spec ID(s): FS-0057
* Related ADR ID(s): ADR-0018, ADR-0022, ADR-0029, ADR-0036, ADR-0050
* Issue / PR Reference: #220

Human approval of FS-0057 was recorded by Joey Clark in the approval commit
carrying the `Approved-By:` / `Approved-Artifacts:` trailers (commit
`8688c2f22ee364bf0875d58e3d57050f2434eaee` ("docs: record human approval of
FS-0057 and PLAN-0061, PR #259"), per ADR-0026). FS-0057 remains
`approved`; that approval is provisional while this PR is unmerged and
authorizes implementation only on this branch.

This plan was approved by that same record, but the round-B review amendment
that corrects its `touches:` scope (below) voids the recorded approval under
rule 6a of `scripts/check-status.sh` (ADR-0026, ADR-0050). Per that rule's
recovery path, the plan returns to `status: draft` pending re-approval, and the
approver re-records it by re-carrying the trailers on a later commit that
touches this plan.

## 2. Scope of Change

**This plan WILL (across this PR and the follow-up change):**

* Add a new subsection to `guidelines/ROLE_CONTRACT.md` recording the reviewer
  obligation to post a delta-review trace when a PR head changes after a model's
  review.
* Add a new subsection to `workflows/session-modes.md` under autonomous and
  consensus modes describing the trace-posting step.
* Create `skills/in-cycle-re-review/SKILL.md` containing the exact comment
  template and once-per-head dedupe rule.
* Define the parser test surface `test/FS-0057/in-cycle-re-review-trace.bats`
  that runs the skill's published regex through a byte-mode POSIX engine and
  covers its rejection cases.
* Register the new skill in `skills/index.md`.
* Update `CHANGELOG.md` with a consumer-framed entry because the change touches
  exported surface (`guidelines/`, `workflows/`, `skills/`).

**Delivery is staged.** FS-0057 is approved in this change by a recorded human
approval (ADR-0026); the approval is provisional until the PR merges. This PR
carries FS-0057, this plan, `skills/in-cycle-re-review/SKILL.md`, the
`skills/index.md` registration, both index rows, the parser test
`test/FS-0057/in-cycle-re-review-trace.bats`, and the `CHANGELOG.md` entry.

The remaining implementation items land in a follow-up change after merge:

* `guidelines/ROLE_CONTRACT.md` and `workflows/session-modes.md` implement the
  spec's declared `interfaces:` in the reviewer and mode documentation. They
  are deferred to keep this change's diff reviewable, not because approval is
  outstanding.

`CHANGELOG.md` is **not** deferred: rule 7 (`scripts/check-status.sh:1005-1074`)
requires a consumer-framed entry naming FS-0057 at the moment the spec reaches
`approved`, so the entry lands in this change. `CHANGELOG.md` is exempt from
rule 6 containment (`scripts/check-status.sh:943-948`), so no `interfaces:`
entry is required for it; FS-0057 lists it only for consistency with sibling
specs. The `touches:` set above is this PR's actual file set.

**This change will NOT:**

* Modify GitHub branch protection or required checks.
* Backfill trace comments on existing PRs.
* Change how the promotion gate evaluates head age.

## 3. Tests Driving This Change

* Test file(s):

  * `test/FS-0057/in-cycle-re-review-trace.bats`

* Target test(s):

  * `test_sc_1__trace_posted_after_head_change`
  * `test_sc_2__no_trace_when_head_unchanged`
  * `test_sc_3__dedupe_once_per_head_per_model`
  * `test_sc_4__parseable_format`

The parser test `test/FS-0057/in-cycle-re-review-trace.bats` is part of this PR
(declared in `touches:` above): it runs the published regex from the skill
through `LC_ALL=C grep -E` and ships with this change, not with the follow-up.

## 4. Files to Be Modified

Only list files that will be changed.

In this PR:

* `skills/in-cycle-re-review/SKILL.md`
* `test/FS-0057/in-cycle-re-review-trace.bats`
* `skills/index.md`
* `docs/specifications/README.md` — FS-0057 index row
* `docs/change-plans/README.md` — PLAN-0061 index row
* `docs/specifications/FS-0057-in-cycle-re-review-trace-convention.md`
* `docs/change-plans/PLAN-0061-implement-fs-0057-in-cycle-re-review-trace.md`
* `CHANGELOG.md`

The two index rows track the front-matter status of the documents above and are
kept in sync by `check:status` (rule 2). They are declared in `touches:`
because this PR writes them.

Deferred to the follow-up implementation change (see "Delivery is staged"
in §2):

* `guidelines/ROLE_CONTRACT.md`
* `workflows/session-modes.md`

## 5. Implementation Steps (High-Level)

Describe concrete steps without code.

Implementation (this PR) and the re-approval transition (after the round-B
amendment re-opened the plan, so step 4 is a fresh approval transition, not a
re-carriage of the prior one):

1. Draft the exact trace-comment template and once-per-head dedupe rule in the
   new skill file.
2. Register the skill in `skills/index.md` and add the FS-0057/PLAN-0061 index
   rows.
3. Add the consumer-framed `CHANGELOG.md` entry naming FS-0057 (rule 7 requires
   it at `approved`), **before** the approval record.
4. Record the approval: flip this plan back to `approved`, set `approved_by:`,
   and commit with `Approved-By:` / `Approved-Artifacts:` trailers per ADR-0026.
   (FS-0057's `approved` status from the recorded approval at
   `8688c2f22ee364bf0875d58e3d57050f2434eaee` ("docs: record human approval of
FS-0057 and PLAN-0061, PR #259") stands and is not re-flipped.)

After approval, in the follow-up change:

1. Add the reviewer-role subsection to `guidelines/ROLE_CONTRACT.md` referencing
   the skill.
2. Add the autonomous/consensus mode subsection to `workflows/session-modes.md`
   referencing the skill.

## 6. Constraints and Guardrails

* Spec constraints:

  * FS-0057 Non-Goals / Out of Scope.

* ADR constraints:

  * ADR-0018: trace comments must preserve single-identity attribution.
  * ADR-0022: the posting act is part of autonomous/consensus meta-mode
    workflow.
  * ADR-0029: the comment or an associated commit must carry the reviewing
    model's attribution.
  * ADR-0036: attribution vocabulary must match the canon.

* Architecture constraints:

  * The convention must not require a new substrate; it reuses PR comments.

## 7. Risks and Edge Cases

* Risk: a model could omit a negative delta trace. Mitigation: the promotion
  gate still requires the latest commit to be newer than each reviewer's most
  recent comment; missing traces are flagged by the tick.
* Edge case: a rebase-only head change triggers a trace. Accepted per FS-0057
  because SHA audit matters.

## 8. Validation

* Tests expected to pass:

  * `test/FS-0057/in-cycle-re-review-trace.bats`

* Manual checks (if any):

  * None.

## 9. Explicit Non-Changes

State what will NOT be modified.

* `scripts/check-status.sh`
* `.github/workflows/`
* Branch protection rulesets.

## 10. Readiness Check

* [x] Spec is approved (recorded approval under ADR-0026; provisional until
  merge)
* [x] Tests exist or are clearly defined — defined in §3; the file lands with the
  follow-up implementation change
* [x] Scope is minimal and explicit
* [x] No architectural changes implied

## Declaration

I affirm that:

* This plan reflects the full intended scope of implementation
* No additional behavior will be introduced
* Any deviation will require revising this plan before coding

agent-stance: mode=architecture-planning; role=Head Architect; model=ollama-cloud/kimi-k2.7-code; session=implementation; rationale=draft implementation plan for the in-cycle re-review trace convention
