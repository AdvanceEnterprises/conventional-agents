---
type: adr
id: ADR-0051
status: proposed
decision_scope: system
reversible: unknown
related_specs: [FS-0046]
superseded_by: null
created: 2026-11-12
updated: 2026-12-29
---
<!--
PARSING_HINTS:
- This document records a decision and its rationale.
- Treat accepted ADRs as binding constraints.
- Do NOT modify implementation choices that conflict with this ADR.
- Do NOT invent new options or reinterpret the decision.
- Use this document only to constrain or explain behavior, not to generate code.
-->
# ADR-0051: Human review is the approval signal for agent-authored pull requests

## Status

- Proposed

## Context and Problem Statement

This repository is public and has exactly one human participant. That person is the
sole organisation member, the sole collaborator, the sole entry in `CODEOWNERS`
(`* @ajoeofalltrades`), and the author of every open pull request.

Those are GitHub account facts, not a reliable actor classification. This
instance uses one GitHub login for human and agent activity, so
`pulls/{n}.user.login` alone cannot establish that a PR or review was human-made.
The classifier below therefore treats GitHub identity, commit author metadata,
and review evidence as separate fields rather than silently equating the shared
login with the human.

GitHub does not count self-approval, and the rule binds both directions on the same
PR. With `required_approving_review_count: 1` and `require_code_owner_reviews: true`,
a pull request authored by the only code owner cannot satisfy its own review
requirement. Under the current single-login instance this lands on the invariant
itself, not merely on the detector's ability to attribute a review: an agent-authored
PR is authored by the login the human uses, so the human cannot submit an `APPROVED`
review on it at all — the platform refuses it for the same reason it refuses
self-approval. That refusal has been documented here for a single agent account
below; it treats a login reviewing its own pull request identically whatever kind
of account holds it. The invariant is therefore **platform-unsatisfiable until a distinct agent
identity exists**; in shared-login mode the detector reports `unknown` and the gate
is inert. What the identity transition buys is *availability* of the control, not
merely verifiability of its evidence. A human-authored PR, separately, still needs an
explicit platform bypass unless a distinct eligible reviewer is available; that
platform result is distinct from this ADR's policy classification.

The record shows this is not theoretical. Sampling pinned merges by pull-request
number so the sample does not rot with recency, and naming the reviewer of each
recorded review: the recorded review state is `COMMENTED`, never `APPROVED`, and the
earliest two record only a bot review — no human review exists at all on them:

```text
#252  merged 2026-11-12T00:03:53Z  author=ajoeofalltrades  reviews=1  states=[COMMENTED]  reviewer=copilot-pull-request-reviewer[bot]
#256  merged 2026-11-12T00:03:30Z  author=ajoeofalltrades  reviews=1  states=[COMMENTED]  reviewer=copilot-pull-request-reviewer[bot]
#258  merged 2026-12-25T00:36:18Z  author=ajoeofalltrades  reviews=1  states=[COMMENTED]  reviewer=ajoeofalltrades
#266  merged 2026-12-25T00:36:14Z  author=ajoeofalltrades  reviews=0
```

`ADR-0026` already defines what approval *is* — a recorded act, not a conversational
tone — and it is not in question here. What is missing is which signal carries that
act for a pull request, and where it is evaluated. One boundary matters for how the
two relate: a GitHub `APPROVED` review satisfies this ADR's merge predicate only. It
carries no `Approved-By:` trailer, transitions no document status, and is not
`ADR-0026` approval of any document in the pull request; a reader must not flip an
FS or PLAN to approved on the strength of it.

**Adding a second collaborator does not fix this instance's shape — but adding a
second *human code owner* would, and that is a real option this instance cannot
exercise (Option E below).** The review requirement keys on the *pull request
author*, and the only code owner *is* that author. A second account can submit a
review, but it cannot satisfy a code-owner requirement it does not own. A second
*human* appended to `CODEOWNERS` is the supported exception: that person owns the
requirement and can approve the sole human's pull requests, including the
agent-authored ones. What forecloses it here is a fact, not the mechanism — this
instance has exactly one human participant, so there is no second human to add. The
claim is absolute only when scoped to agent collaborators: however many *agent*
collaborators are added, none can be made a required code owner without becoming
the agent-approves-agent path this ADR exists to close (Option B).

What changes the outcome is who opens the pull request. If an agent-authored pull
request is reviewed by the human, the human's review is both non-author and a
code-owner review — the same repository configuration is unsatisfiable in one shape
and satisfiable in the other. That satisfiability arrives only once the agent has a
GitHub identity distinct from the human's; for as long as one login plays both
parts, the human cannot approve the agent-authored PR at all, and the gate is inert.

## Decision Drivers

- The review gate must be satisfiable for the pull requests that actually need it.
- A control that a governed party can satisfy on its own is not a control.
- The mechanism must be expressible in platform-attested records, not reconstructed
  from git history.
- A bypass and a vacuous satisfaction are different states and must be named
  differently.

## Considered Options

### Option A — Keep the current configuration; record the bypass as a residual

Honest, and it costs nothing. But it leaves a required review context that is red or
bypassed on every merge, so the signal carries no information either way.

### Option B — Add the agent account to `CODEOWNERS`

Makes the requirement satisfiable, and makes the governed party a required reviewer
of the governance. Once two agent accounts exist, agent-approves-agent satisfies the
code-owner requirement on an agent pull request. This is the hole the requirement
exists to close.

### Option C — Human-only `CODEOWNERS`; a non-author human approval is the gate

The invariant is stated in its own terms rather than as a platform approximation,
and it is checked against records the platform writes.

### Option D — Require merge commits and disable squash

Addresses attribution preservation (`ADR-0025`), not authorship of the pull request.
It leaves the review requirement exactly as unsatisfiable as it is today.

### Option E — Add a second human code owner

A second human appended to `CODEOWNERS` owns the review requirement and can approve
the sole human's pull requests, human-authored and agent-authored alike, so
`require_code_owner_reviews` becomes satisfiable without weakening the gate or
involving any agent account. This is a supported platform shape, and it is rejected
here on a factual ground, not a design one: this instance has exactly one human
participant, so there is no second human available to add. If a second maintainer
ever joins, Option E becomes the preferred shape, and this ADR's agent-authored
predicate remains the classification underneath it.

## Decision Outcome

**Chosen option: Option C.**

### The invariant

**At merge time, every pull request classified as agent-authored MUST carry an
`APPROVED` review from an eligible, non-author human identity on the final PR
head.** The review must be a live, non-dismissed platform review; an approval on
an earlier head does not qualify.

A PR is **agent-authored** when its platform author is in the configured agent
set or any commit returned by `GET /repos/{owner}/{repo}/pulls/{n}/commits` has
an author email in the configured agent set. A mixed or hybrid PR is
agent-authored if any commit is agent-authored, and stacked PRs are classified
from every returned commit rather than the head alone. A PR is policy-
**human-authored** only when its platform author is in the human set and every
commit is in the human set. Ambiguous or incomplete identity evidence is
`unknown`, never human-authored.

**Precondition stated against the invariant itself:** the invariant above is
platform-unsatisfiable until a distinct agent GitHub identity exists. In
shared-login mode the detector reports `unknown` for the review and the gate is
inert. This is a precondition for the control to exist, recorded here because it
gates the invariant rather than an implementation detail — its resolution is the
identity transition below, not ordinary setup work.

A human-authored pull request therefore satisfies this **policy predicate**
without requiring a human review. That is not a claim of GitHub self-approval:
the platform protection result is reported separately, and a human-authored PR
still needs the platform's required review or an explicitly recorded platform
bypass before it can merge.

### Identity classification and the single-login transition

The human and agent sets are versioned detector configuration, reviewed with the
future detector's FS/PLAN; they are not inferred from the display name, the
active `gh` credential, or whichever login happens to appear on a PR. The
configuration contains both GitHub logins and Git author-email sets, rejects
overlap, and defines the transition date or revision for moving from the current
shared-login mode to distinct accounts. Missing, overlapping, or stale identity
configuration produces `unknown` and a human hold.

During the current shared-login period, the GitHub API can expose the same
`user.login` for a human review and an agent review. Commit authorship can still
classify the PR, but it cannot prove the actor behind a review. Consequently a
shared-login `APPROVED` review is never accepted as the human signal by itself;
the detector reports the review as identity-unverifiable until the repository
has distinct human and agent GitHub identities or an explicitly governed,
platform-attested human identity source. The same identity rule applies to the
merge-act leg, not only to reviews: under a shared login, `merged_by.login` is the
shared login, which is in the human set by construction, so a merge performed with
the human's token proves only that whoever held it held the credential — the leg
that is supposed to attest the human's merge act is identity-unverifiable for the
same reason, as is the merged commit's committer. The transition does not reinterpret
historical reviews: records without a provable reviewer identity remain
`unknown`.

### `CODEOWNERS` stays human-only

The governed party must not be a required reviewer of the governance. This follows
from the same rule that produced the invariant.

**With a second agent identity this stops being a matter of taste and becomes the
control that carries the gate.** One agent account cannot approve its own pull
request — GitHub forbids self-approval — so a single-agent installation is blocked
by construction. Two agent accounts remove that accident: account B can submit an
`APPROVED` review on account A's pull request, and the review is non-author, so
nothing in the review requirement objects.

The remaining barrier is the code-owner requirement. `write` permission is
sufficient to merge a pull request whose protection requirements are satisfied, so
if agent identities were code owners, agent-approves-agent would be a complete merge
path: A authors, B approves, B's approval satisfies the code-owner requirement, and
either account merges. Human-only `CODEOWNERS` is what makes that path unavailable.

Therefore, for any installation with more than one agent identity:

- No agent account appears in `CODEOWNERS`, at any scope, for any reason.
- An agent's `APPROVED` review is **evidence, never the approval signal**. It cannot
  satisfy the invariant, and a check that accepted it would be measuring credentials
  held by agents rather than human presence.
- `write` and nothing higher — `maintain` can reach settings that `write` cannot.

Separation of duties still improves with two identities: one account authors, a
second reviews, and the human approves and merges. That is three distinct
identities doing three distinct jobs, and it is strictly better than one account
doing all of them. It is only safe while the code-owner requirement stays
human-only, which is why that clause is stated as a prohibition rather than a
preference.

### The agent account authors the pull request

The human reviews and merges; the agent opens. This is the only shape in which the
requirement is both satisfiable and non-trivial — and it is satisfiable, not merely
well-formed, only after the agent's GitHub identity is distinct from the human's.
Under the current shared login the invariant is platform-unsatisfiable rather than
merely identity-unverifiable: the platform refuses the human's `APPROVED` review on
a PR authored by the same login, so the gate is inert and the detector reports
`unknown` until the transition completes.

Capability separation is a **precondition, not a consequence**, and it is already
decided: `ADR-0048` requires that a worker hold no usable GitHub write credential
and that the publisher hold one narrowly scoped credential that cannot merge. This
ADR does not restate that decision; it depends on it. Until the human's credential
is removed from agent environments, every signal below records *who held the token*,
not who was present, and this ADR's checks inherit that weakness.

### The rule lives in the current-state document

`workflows/git-and-gh-conventions.md` states the convention in the present tense.
Per `ADR-0030` rule 3, quoted exactly — *"Same-change obligation, at acceptance. An
ADR that changes a rule names the governing current-state document, and that
document is updated in the same change that accepts the ADR — not in the change
that proposes it."* — the document update is held with the ADR until acceptance, not
made in the change that proposes it: a proposed ADR has not changed anything yet,
and this pull request deliberately does not touch
`workflows/git-and-gh-conventions.md`. The placement remains load-bearing rather
than cosmetic: `current-state-update` is a required context, so stating the
invariant there means changing it requires touching that document, which the
existing gate already enforces — from the moment of acceptance, not before.

### The control is split: pre-merge prevention, post-merge detection

The invariant has three evidence legs, and the original draft of this ADR wrongly
concluded from one of them that the whole control must be post-merge. The review
predicate — a live, non-dismissed `APPROVED` review from an eligible non-author
human on the final PR head — contains no `merged_at` and no merge commit. Every
input to it — the PR author, the complete list returned by
`GET /repos/{owner}/{repo}/pulls/{n}/commits`, the review list with its
`commit_id` values — exists before the merge. The record bears this out on an open
pull request:

```text
#250 (open): merged=False  merged_at=None
```

The review predicate is therefore enforceable pre-merge: a required status check,
re-run on every `synchronize` event, classifies the pull request and requires a
qualifying approval on each new PR head. `dismiss_stale_reviews: true` is set in the
live protection configuration, so a later push invalidates the stale approval and
the required context must re-pass on the new head — exactly the "no later push
leaves the final head unapproved" semantics the invariant requires. A required
context enforces classification plus approval, and therefore *prevents* a bad
merge; it does not merely record one.

The merge-act leg is the only leg unknowable before the merge: `merged_by` and
`merge_commit_sha` do not exist until the merge happens. That leg is enforced by a
post-merge audit running on `push` to the default branch. The audit resolves the
pull request or pull requests associated with the pushed commits via
`GET /repos/{owner}/{repo}/commits/{sha}/pulls` rather than from the trunk tip
alone, processes every commit in the push payload rather than only the tip, and
treats a push whose commits have no associated pull request — a direct push to the
default branch — as reported, never skipped.

So the record should say precisely: the review half of this control prevents, the
merge-act half detects. Before the identity transition lands, the pre-merge half is
additionally inert on agent-authored pull requests — it can classify the authorship
but can only report `unknown` for the review, and it must not pass on that — and the
pre-merge gate only becomes a prevention once a distinct agent identity makes the
review satisfiable.

### Evidence comes from platform-attested records only

- **Agent authorship** — `GET /repos/{owner}/{repo}/pulls/{n}/commits` for the
  complete PR commit list, classified against the configured agent author-email
  set. The branch's commits retain their original authors and remain queryable
  after the merge. A PR author login is an input to the classification, not the
  sole authority during the shared-login transition.
- **The human's review** — `GET /repos/{owner}/{repo}/pulls/{n}/reviews`,
  requiring `state=APPROVED`, `user.login` in the configured human GitHub login
  set, a reviewer distinct from the PR author in multi-login mode, and
  `commit_id` equal to the final pre-merge PR head. The qualifying approval is
  the effective review state, **scoped per reviewer**: the list endpoint returns
  reviews chronologically, so the latest review submitted on the final head by
  the approving human must be `APPROVED` — a later comment-only review, or a
  later `APPROVED` review from any other reviewer, does not withdraw it. An
  approval superseded by a later `CHANGES_REQUESTED` from any reviewer on the
  same head — or by any other unresolved blocking review from any reviewer — is
  no longer the effective state and does not qualify; a blocking review is
  resolved only by that reviewer's later `APPROVED` review on the same head or
  by an explicit dismissal of that review. The approval must not be dismissed, and
  no later push may leave the
  final head without a qualifying approval; approval is re-established only by
  a fresh `APPROVED` review submitted on the current head. In shared-login
  mode, the review is identity-unverifiable rather than human evidence.
- **The human's merge act** — the pull-request record's `merged_by.login` must
  be in the configured human set and must be bound to `merged_at` and the exact
  `merge_commit_sha`. The merged commit's committer is corroborating evidence,
  not a substitute for `merged_by`; rebase and squash strategies resolve through
  the PR's merge event, and the merge-commit strategy is excluded rather than
  handled because the live protection sets `required_linear_history: true`, so
  merge commits cannot land on the default branch. In shared-login mode,
  `merged_by` — like the merged commit's committer — is identity-unverifiable
  rather than human evidence, by the same rule as reviews.

Three consequences follow, and each is a constraint on the implementation:

1. **The aggregate verdict is three-valued.** For each pull request, the detector
   reports `pass`, `violation`, or `unknown`. Any `unknown` evidence leg — authorship
   classification, review attribution, or merge-act attribution — yields `unknown`
   overall, never `pass`, and the report names the leg that failed. In particular,
   a review reported `unknown` under a shared login with `merged_by.login` in the
   human set is still `unknown`: the merge-act value attests credential possession,
   not the human's act, and it cannot upgrade an unverifiable review leg into a
   passing human signal.
2. **Do not compute a git range.** After a rebase merge there is no merge commit to
   anchor a range to, and `merge-base` against present-day trunk gives the wrong
   answer once other pull requests have landed. Read the API's commit list.
3. **Branch commits and merged commits are different objects.** A rebase merge
   produces a merged commit with the same author but a different committer:

   ```text
   PR head        a0d1ecbe  author=hermes-agent@…  committer=hermes-agent@…
   merged commit  9cffae5b  author=hermes-agent@…  committer=administrator@ajoeofalltrades.dev
   ```

   No single object carries both authorship and the human's merge act. The check
   reads both.
4. **Every commit in the pull request counts, not the head.** Stacked pull requests
   here already carry commits from more than one author; head-only verification
   blesses the tip and ignores the rest.

## Consequences

### Positive

- The review gate becomes satisfiable for exactly the pull requests that need it,
  and vacuous for the ones that do not.
- The invariant is stated in the language of the rule rather than in the platform's
  approximation of it, so it survives a change of platform configuration.
- Code-owner review stops being a proxy that the governed party can satisfy.

### Negative

- The merge-act half of the control detects after the merge. A bad `merged_by` /
  `merge_commit_sha` binding is recorded, not blocked. The review half runs as a
  required pre-merge context and does prevent, but before the identity transition
  it can only report `unknown` on agent-authored pull requests, so the total
  prevention is partial until the distinct agent identity exists.
- Until `ADR-0048` conformance lands, the evidence proves credential possession
  rather than human presence. That limitation belongs in the detector's own docs,
  not in a footnote.
- A human-authored pull request is policy-exempt from the human-review predicate,
  but it is not platform-self-approved. The detector must report the policy result
  and the protection/bypass result separately.
- Shared-login reviews remain identity-unverifiable; the detector must not turn
  that ambiguity into a passing human signal.

### Neutral

- The identity-transition date or revision is detector configuration, defined but
  not fixed by this ADR; the invariant above is binding in form from acceptance,
  whichever date is chosen.

## Validation

- A merged pull request is classified as agent-authored when its configured PR
  author is an agent or any commit returned by the PR commits API is agent-
  authored; a mixed or stacked PR is not reduced to its head commit.
- A merged agent-authored pull request whose review record contains no eligible
  human `APPROVED` review on the final PR head, or whose approval was dismissed,
  invalidated by a later push, or superseded by a later blocking review on the
  same head, is reported.
- A qualifying review is accepted only when its `user.login` is in the configured
  human set and the merge record binds `merged_by`, `merged_at`, and
  `merge_commit_sha`; the merged commit committer is corroboration only.
- Acceptance coverage for the effective review state: a human approves the final
  head and then submits `CHANGES_REQUESTED` on the same head, and the detector
  treats the earlier `APPROVED` record as superseded rather than passing; a
  fresh `APPROVED` review on the current head re-establishes approval.
- Acceptance coverage for a different reviewer requesting changes: a blocking
  review submitted by a reviewer other than the approving human also supersedes
  the earlier approval, and the aggregate verdict does not pass on it.
- Acceptance coverage for review-state scoping per reviewer: a later
  comment-only review on the final head (including a bot's non-blocking
  review), and a later `APPROVED` review from a reviewer other than the
  approving human, do NOT disqualify the qualifying approval — the detector
  scopes the effective-state test to the approving reviewer's latest review.
- A merged pull request with only human commits is reported as policy
  satisfaction, while the GitHub protection result and any bypass are reported
  separately rather than as self-approval.
- A shared-login review that cannot be attributed to a distinct human identity is
  reported as `unknown`/identity-unverifiable, not as a passing human review.
- A shared-login pull request whose review is `unknown` but whose `merged_by.login`
  is in the human set is reported `unknown` overall with the review leg named as
  the failing leg; the human-set `merged_by` attests credential possession, not the
  human's act, and never upgrades the aggregate to `pass`.
- A stacked pull request with commits from more than one author is evaluated on
  every commit, not the head.
- With the human's credential removed from agent environments, an attempted
  publisher-context merge fails and is visible as an isolation violation rather
  than a silent retry (`ADR-0048`).

## What this ADR does not decide

- **Whether a fork is created, and where it lives.** The fork is a hosting decision;
  this ADR's shape works in the upstream repository as soon as agents open the pull
  requests.
- **Branch protection values themselves** — required contexts, dismissal settings,
  admin enforcement. Those are configuration, and they are recorded where the
  configuration lives.
- **The feature specification and plan for the detector.** This ADR fixes the
  invariant and the evidence sources; the detector's behaviour, failure modes,
  identity-set transition, and tests belong in an `FS` and `PLAN`. Those
  documents MUST carry acceptance tests for agent-only approvals, final-head
  binding, dismissed/stale approvals, `merged_by` binding, mixed/stacked PRs,
  human-only PRs, and shared-login `unknown` results before implementation is
  approved.
- **The CI trust boundary** — a worker without credentials can still propose code
  that later executes in a privileged workflow. `ADR-0048` names that as a separate
  boundary and this ADR does not close it.
- **The collision with `ADR-0041` — named here, resolved by amendment there, and
  unresolved between the two until one is amended.** `ADR-0041` (proposed) grants
  agents narrow direct-to-trunk merge authority for reversible maintenance,
  audited by a maintenance digest instead of a per-PR human merge. This ADR
  requires a human `merged_by` on every agent-authored pull request, with no
  exception. As written, accepting `ADR-0041` unchanged would make every sanctioned
  direct-to-trunk merge a reported violation under this ADR, and accepting this ADR
  first would make `ADR-0041` unimplementable without amendment. The clause this
  ADR states is: **the invariant and merge-act predicate bind any direct-to-trunk
  path for agent-authored pull requests, including a sanctioned `ADR-0041` merge.**
  Either `ADR-0041` is amended to name this ADR and register its direct-to-trunk
  merges as declared, *reported* exceptions — the post-merge detector flags them,
  and the maintenance digest is what distinguishes a sanctioned flag from a real
  one — or its sanctioned categories are excluded by detector configuration. Which
  of the two resolutions is taken is not decided here, and neither proposal should
  reach `accepted` while the interaction is unresolved. Separately, `ADR-0041`'s
  recorded premise that trunk carries no GitHub branch-protection or
  required-review ruleset is now stale — the live protection sets twelve required
  contexts with `required_approving_review_count: 1` and
  `require_code_owner_reviews: true` — so that premise needs revisiting in
  `ADR-0041` independently of which resolution is chosen.
- **The collision with the draft `FS-0046` / `PLAN-0052` trunk-governance
  package — named here, and unresolved between the two while both are
  proposals.** `FS-0046` (draft; implemented by draft `PLAN-0052`) specifies a
  trunk protection ruleset that requires a pull request and one approving
  review **with no bypass actors**. In this single-human instance that ruleset
  is unsatisfiable for every pull request the sole human authors, while this ADR
  treats a human-authored pull request as policy-vacuous and assumes a recorded
  platform bypass exists for the rare agent-authored one. An implementer holding
  both documents receives contradictory instructions for the same gate. As with
  `ADR-0041`: either `FS-0046` is amended to a bypass-for-humans shape that the
  detector then reports separately, or it is rejected/superseded in favor of this
  ADR's shape — and neither proposal should reach `accepted` while the interaction
  is unresolved. The detector's bypass-reporting obligation applies to whichever
  shape wins.

## Links

- `ADR-0026` — approval is a recorded act (the definition of approval; unchanged).
- `ADR-0030` — decision records versus current-state documents (rule placement,
  quoted in "The rule lives in the current-state document" above).
- `ADR-0047` — authorized intent identity and the human grant.
- `ADR-0048` — worker and publisher credential separation (the capability
  precondition this ADR depends on).
- `ADR-0025` — merge strategy preserves per-commit attribution.
- `ADR-0041` — narrow direct-to-trunk merge authority for reversible maintenance
  (a proposed decision this ADR constrains; the collision is named, not resolved,
  in "What this ADR does not decide" above).
- `workflows/git-and-gh-conventions.md` — the current-state document that will carry
  the invariant.
