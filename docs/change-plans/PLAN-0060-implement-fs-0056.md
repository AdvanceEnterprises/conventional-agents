---

type: change-plan
role: implementer
language: bash
status: draft
related_specs:
  - FS-0056
related_adrs:
  - ADR-0012
  - ADR-0015
  - ADR-0018
  - ADR-0026
  - ADR-0027
  - ADR-0029
  - ADR-0041
  - ADR-0047
  - ADR-0049
consensus_required: false
touches:
  - scripts/eligibility-gate.sh
  - scripts/direct-merge-digest.sh
  - scripts/README.md
  - .github/workflows/eligibility-gate-override.yml
  - .github/workflows/lint-docs.yml
  - package.json
  - docs/decisions/ADR-0041-narrow-direct-to-trunk-merge-exception-for-reversible-maintenance.md
  - docs/specifications/FS-0056-narrow-direct-to-trunk-merge-exception.md
  - docs/change-plans/PLAN-0060-implement-fs-0056.md
  - test/FS-0056/eligibility-gate.bats
  - test/FS-0056/direct-merge-digest.bats
  - CHANGELOG.md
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

* Feature Spec ID(s): FS-0056
* Related ADR ID(s): ADR-0012, ADR-0015, ADR-0018, ADR-0026, ADR-0027, ADR-0029, ADR-0041, ADR-0047, ADR-0049
* Issue / PR Reference: #151

## 2. Scope of Change

**This change WILL:**

* Create `scripts/eligibility-gate.sh` implementing the `ADR-0041` Phase 1
  path-based eligibility predicate over the built-in category table defined in
  FS-0056 §Eligible Category Matching (Phase 1). The gate reports category
  eligibility only and never reads or honours an `Approved-By:` trailer.
* Create `scripts/direct-merge-digest.sh` emitting the per-sweep JSON Lines
  digest defined in FS-0056 §Interfaces, with `category_matched`,
  `rollback_ref`, and a commit-keyed `attribution` array (one entry per commit
  of the range, taken from that commit's own `Agent-Attribution:` trailer),
  failing closed when a claimed range does not match git or when any commit in
  a range lacks a parseable `Agent-Attribution:` trailer; singular per-PR
  attribution fields are not emitted.
* Add an `eligibility-gate` job to `.github/workflows/lint-docs.yml` that runs
  the gate and reports the category branch of the required status check; making
  the check required on trunk is the separate human-reviewed ruleset change
  named in §9.
* Add a `.github/workflows/eligibility-gate-override.yml` human-approval-branch
  reporter per FS-0056 §Approval Semantics: `workflow_dispatch`-only, keyed to
  a named PR via `pr_number` and `head_sha` inputs, publishing the same
  `eligibility-gate` check name on the PR's head SHA after re-verifying the
  review conditions from GitHub's server-side state — `APPROVED` review from a
  reviewer in the `ELIGIBILITY_GATE_HUMAN_REVIEWERS` Actions variable,
  non-dismissed (stale-review dismissal enforced), head-SHA match — and
  publishing `failure` on any unmet or unverifiable condition. The
  reviewer-allowlist variable and the dismissal setting are set by the separate
  human-reviewed ruleset change, not by this workflow.
* Add `eligibility-gate` and `digest:direct-merges` npm script entries in
  `package.json`.
* Document both scripts in `scripts/README.md` — purpose, when each runs, what a
  failure means — and declare the responsible role, per `ADR-0015`'s Category 1
  introduction requirements.
* Provide bats tests under `test/FS-0056/` covering every Success Criterion in
  FS-0056, including the trailer-is-not-approval and digest cases.
* Add a consumer-framed `CHANGELOG.md` entry because the change touches
  exported surface (`scripts/`).

**This change will NOT:**

* Implement Phase 2 content-aware eligibility (`updated:` refreshes) unless
  `ADR-0041` Phase 2 is separately accepted.
* Add or modify a `config/gates.yml` in this repository, or read one for this
  repository's own check: the category table is compiled into the gate, per
  FS-0056 and `FS-0024`'s non-goals.
* Add a rule to `scripts/check-status.sh`. That script is a local
  git+filesystem checker with no PR/check-run primitives and cannot observe an
  `eligibility-gate` pass; the verdict is enforced by the ruleset requiring the
  status check, and audited through the digest.
* Change the merge prohibition in `ADR-0012` or any role contract.

## 3. Tests Driving This Change

* Test file(s):

  * `test/FS-0056/eligibility-gate.bats`
  * `test/FS-0056/direct-merge-digest.bats`

* Target test(s), each mapped to its FS-0056 Success Criterion:

  * `test_sc_1__eligible_category_passes` — SC 1
  * `test_sc_1__reports_matched_category` — SC 1
  * `test_sc_2__reserved_path_fails` — SC 2
  * `test_sc_2__mixed_diff_fails` — SC 2
  * `test_sc_2__cat2_diff_without_skill_md_fails` — SC 2 (cat2-skills
    condition (a))
  * `test_sc_2__cat2_new_skill_without_index_row_fails` — SC 2 (cat2-skills
    condition (b))
  * `test_sc_2__cat2_helper_registered_in_ci_fails` — SC 2 (cat2-skills
    condition (d))
  * `test_sc_3__trailer_is_not_approval` — SC 3
  * `test_sc_4__digest_entry_emitted` — SC 4
  * `test_sc_4__digest_attribution_commit_keyed` — SC 4
  * `test_sc_4__digest_fails_closed_on_missing_attribution` — SC 4
  * `test_sc_5__fail_closed_on_unresolved_base` — SC 5
  * `test_sc_5__fail_closed_on_invalid_builtin_table` — SC 5

## 4. Files to Be Modified

Only list files that will be changed.

* `scripts/eligibility-gate.sh`
* `scripts/direct-merge-digest.sh`
* `scripts/README.md`
* `.github/workflows/eligibility-gate-override.yml`
* `.github/workflows/lint-docs.yml`
* `package.json`
* `docs/decisions/ADR-0041-narrow-direct-to-trunk-merge-exception-for-reversible-maintenance.md`
  (Required Control 3 and the §Implementation Notes companion-FS sentence, plus
  the `updated:` front matter — the three ADR-0041 locations FS-0056 §Approval
  Semantics updates in its round-B revision)
* `docs/specifications/FS-0056-narrow-direct-to-trunk-merge-exception.md`
* `docs/change-plans/PLAN-0060-implement-fs-0056.md`
* `test/FS-0056/eligibility-gate.bats`
* `test/FS-0056/direct-merge-digest.bats`
* `CHANGELOG.md`

## 5. Implementation Steps (High-Level)

Describe concrete steps without code.

1. Implement `scripts/eligibility-gate.sh`:
   * Take the diff base from the single caller-supplied input
     `ELIGIBILITY_BASE`, which is an exact git ref or SHA. Resolve it with
     `git rev-parse --verify --quiet "$ELIGIBILITY_BASE"` and fail closed with
     `fail-closed` (exit 1) if it is unset, empty, or does not resolve. The
     script never prefixes, rewrites, or guesses the value: whether it is
     `origin/<branch>` or a raw SHA is entirely the caller's decision. There is
     no `GITHUB_BASE_REF` and no default fallback ref — a missing input is a
     fail-closed run, not a guessed diff.
   * Read the full PR diff with `git diff "$ELIGIBILITY_BASE...HEAD"`.
   * Validate the built-in category table at startup (every path pattern and
     line-shape regex compiles; category ids non-empty and unique) and fail
     closed before evaluating any diff on a malformed entry.
   * Match the diff against the validated built-in Phase 1 category table from
     FS-0056 §Eligible Category Matching; apply the README table-row
     line-shape condition for `cat-readme-index`, and for `cat2-skills` the
     four structural conditions: SKILL.md present per touched skill
     directory, `skills/index.md` row catalogued (existing on the base, or
     added in the diff), declared Category-2 no-CI-enforcement posture in the
     effective SKILL.md, and no changed path referenced as a tool by
     `package.json`, `.github/workflows/**`, or a Category 1
     `scripts/README.md` entry in the tree at HEAD (the tree-based probe, so
     registrations invisible to the diff still fail the gate).
   * Check the `ADR-0027` reserved set (`scripts/`, `.github/workflows/`,
     `package.json`, `docs/decisions/`, `guidelines/ROLE_CONTRACT.md`) and fail
     closed on any match — except `docs/decisions/README.md`, which the
     `cat-readme-index` category admits when its row predicate passes
     (FS-0056 §Eligible Category Matching governs: the reserved-path rule
     blocks `docs/decisions/` *content* changes, while the FS's second
     category explicitly admits its index-row sync).
   * Apply the halt variable: exit 1 with `halted by operator: <id>` when
     `ELIGIBILITY_GATE_HALT` names `all` or the matched category.
   * Exit 0 printing `eligible` and the category id, or 1 naming the first
     ineligible path. Do not read commit trailers as approval.
2. Implement `scripts/direct-merge-digest.sh`:
   * Accept a sweep id and the PR numbers the sweep merged.
   * For each PR, re-verify the landed commit range, touched paths, and
     `Agent-Attribution:` trailer against git; derive `category_matched` with
     the same matcher the gate uses; compute `rollback_ref` as
     `git revert <sha>`.
   * Build `attribution` as an array with one entry per commit of the range in
     landed order, each parsed from that commit's own trailer, and emit it in
     the JSONL object — no per-PR singular `actor`/`model`/`session` fields.
   * Emit one JSON Lines entry per PR, fail closed on any mismatch and on any
     commit in a range lacking a parseable trailer, and print the count of
     direct merges per category for the Observability metric.
3. Add the gate as an `eligibility-gate` job in
   `.github/workflows/lint-docs.yml`, passing `ELIGIBILITY_GATE_HALT` from the
   repository Actions variable into the script's environment.
   * Configure the job's checkout with `fetch-depth: 0` (the depth this
     workflow's other base-diffing jobs use — see the `lint-docs` diff steps)
     or add an explicit `git fetch origin "${{ github.base_ref }}"` step, so a
     branch-ref `ELIGIBILITY_BASE` resolves.
   * Set `ELIGIBILITY_BASE` explicitly per event before running the gate:
     `pull_request` events set it to `origin/${{ github.base_ref }}`; `push`
     events set it to `${{ github.event.before }}` — the raw before-SHA,
     passed through verbatim. The gate resolves that SHA WITHOUT any
     `origin/` prefix, so the push path is a valid revision (`git diff
     <before-sha>...HEAD`); because `github.event.before` is the pushed
     branch's prior tip and therefore an ancestor of the new head, the
     merge-base three-dot form degenerates to the correct two-dot diff.
     Exporting the before-SHA as `GITHUB_BASE_REF` and diffing
     `origin/${GITHUB_BASE_REF:-trunk}` was the round-B defect and is not
     done. A zero SHA (`000...0`, new-branch creation) leaves
     `ELIGIBILITY_BASE` unset so the gate fails closed with an explicit
     diagnostic instead of diffing against a guess.
4. Add `.github/workflows/eligibility-gate-override.yml` implementing the
   FS-0056 §Approval Semantics contract: `workflow_dispatch` trigger with
   required inputs `pr_number` and `head_sha`; API re-verification of the head
   SHA against the PR's current head, of an `APPROVED` review from a
   `ELIGIBILITY_GATE_HUMAN_REVIEWERS` member, and of non-dismissed review
   state; publication of the `eligibility-gate` check run (success on the
   verified head SHA with the PR/reviewer/actor/run summary, `failure`
   otherwise). Dispatch identity is never the authority.
5. Add the `eligibility-gate` and `digest:direct-merges` npm script entries.
6. Add the `scripts/README.md` Category 1 entries for both scripts, each naming
   the responsible role: Role 0 (Head Architect) owns the gate's coverage and
   approves changes to it; Role 3 (Implementer) makes the fixes that keep it
   green.
7. Write the bats tests listed in §3.
8. Add a consumer-framed `CHANGELOG.md` entry.

## 6. Constraints and Guardrails

* Spec constraints:

  * FS-0056 Success Criteria and Out of Scope.

* ADR constraints:

  * ADR-0012: agents do not merge; the gate only reports eligibility.
  * ADR-0015: Category 1 introduction requirements — `package.json`,
    `scripts/README.md`, approved FS, declared role.
  * ADR-0026: a commit trailer is not an approval authority; the human branch is
    a ruleset-required review.
  * ADR-0027: reserved paths always require human approval.
  * ADR-0041: the exact eligible categories and fail-closed posture.

* Architecture constraints:

  * The gate must be vendorable, but this repository's own category table is
    compiled into the script — `FS-0024` rules out a populated
    `config/gates.yml` here, and `scripts/check-status.sh`'s hardcoded
    `RESERVED_PATHS` is the precedent.
  * The gate script stays network-free and reads only git and environment
    values, so it can run inside the existing `lint-docs` workflow.

## 7. Risks and Edge Cases

* Risk: the gate script itself could be widened by an agent. Mitigation:
  `scripts/` is reserved, so changes require human approval.
* Risk: an agent writes an `Approved-By:` trailer to claim human approval.
  Mitigation: the gate ignores trailers; the ruleset requires a human review.
* Risk: a gate run in a clone without the diff base resolvable. Mitigation: the
  `eligibility-gate` job checks out with `fetch-depth: 0` (or explicitly
  fetches the base ref, per §5 step 3) and sets `ELIGIBILITY_BASE` explicitly
  per event — an `origin/<branch>` ref on `pull_request`, the raw before-SHA
  on `push` (resolved without an `origin/` prefix), unset on a zero-SHA push —
  and the gate fails closed with an explicit diagnostic instead of diffing
  against a guessed base.
* Risk: an agent dispatches the override reporter to fabricate the human
  branch. Mitigation: dispatch identity is non-authoritative (`ADR-0018`/
  `ADR-0047`); the job re-verifies the server-side `APPROVED` review state
  against `ELIGIBILITY_GATE_HUMAN_REVIEWERS` with stale-review dismissal
  enforced, matches the head SHA against the PR's current head, and publishes
  `failure` on any unmet or unverifiable condition.
* Edge case: a PR whose diff mixes an eligible category with an ineligible path
  fails closed, even when most of the diff is eligible — the human-approval
  branch of `ADR-0041` is then the only route.

## 8. Validation

* Tests expected to pass:

  * `test/FS-0056/eligibility-gate.bats`
  * `test/FS-0056/direct-merge-digest.bats`

* Manual checks (if any):

  * Run the gate against a sample of recent PRs and verify the verdicts
    match `ADR-0041` intent.
  * Run the digest against one completed sweep and confirm a human can read the
    category and commit range without opening individual PRs.

## 9. Explicit Non-Changes

State what will NOT be modified.

* `guidelines/ROLE_CONTRACT.md`
* `scripts/check-status.sh`
* `docs/decisions/` content other than ADR-0041 §Required Control 3, the
  §Implementation Notes companion-FS sentence, and the `updated:` front matter
  (the three ADR-0041 locations FS-0056 §Approval Semantics updates).
* `config/gates.yml` (does not exist in this repository and must not be created).
* Branch protection rulesets and repository configuration outside the workflow
  changes: the required status check, the reviewer-list
  (`ELIGIBILITY_GATE_HUMAN_REVIEWERS`) Actions variable, and the stale-review
  dismissal setting are a separate, human-reviewed PR.

## 10. Readiness Check

* [x] Spec is draft (implementation blocked until approved)
* [x] Tests exist or are clearly defined (§3 names thirteen cases mapped to the
  six FS-0056 Success Criteria; the bats files land with implementation)
* [x] Scope is minimal and explicit
* [x] No architectural changes implied

## Declaration

I affirm that:

* This plan reflects the full intended scope of implementation
* No additional behavior will be introduced
* Any deviation will require revising this plan before coding

agent-stance: mode=architecture-planning; role=Head Architect; model=ollama-cloud/kimi-k2.7-code; session=implementation; rationale=draft implementation plan for the ADR-0041 direct-to-trunk merge exception
agent-stance: mode=autonomous; role=implementer; model=deepseek-v4.1-flash; session=conventional-agents-maintenance; rationale=revision for the Minimax M3 review (PR #257): ruleset-carried approval branch, resolvable diff base, built-in category table, digest in scope, sunset cadence, halt/rollback
