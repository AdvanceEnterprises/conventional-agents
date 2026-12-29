---
name: in-cycle-re-review
description: "Posts a discoverable trace comment when a reviewer re-verifies a changed PR head, without breaking the once-per-PR reviewer dedupe contract. Use during autonomous or consensus review rounds after an implementer revises a head in response to review feedback, or when deciding whether a re-review needs its own full review section."
license: MIT
---

# In-Cycle Re-Review Skill

## Source Documents

- `docs/specifications/FS-0057-in-cycle-re-review-trace-convention.md` — the
  governing feature spec (`status: approved`)
- `docs/change-plans/PLAN-0061-implement-fs-0057-in-cycle-re-review-trace.md` —
  the delivery plan and its staged follow-up change
- `guidelines/ROLE_CONTRACT.md` — Role 4: Reviewer (`ROLE_CONTRACT.md:311-348`)
- `docs/decisions/ADR-0036-attribution-vocabulary-canon-and-history-integrity.md` —
  the vocabulary canon behind the model token form (`status: proposed` —
  binding upon acceptance)
- `test/FS-0057/in-cycle-re-review-trace.bats` — the parser test surface for
  the published regex

## When to use

Use this skill when an autonomous or consensus session has performed a new
reviewer round on a PR whose head changed after that reviewer's most recent
comment. The skill ensures the re-verification leaves a discoverable trace on
the PR without breaking the once-per-PR reviewer dedupe contract.

## Once-per-head rule

The once-per-PR reviewer dedupe contract is a reviewer-dispatch rule: it is
enforced by the dispatch configuration that assigns review rounds, which lives
outside this repository (dispatcher prompt / automation configuration, not a
governed document here). The shape the dispatcher applies is:

> A PR counts as reviewed by model M once M has posted a full review whose
> header begins with M's designated review section (e.g.
> `## DeepSeek V4.1 Flash Review`). After that, M must not post another full
> review under the same header for the same PR.

This rule is not yet recorded in-repo: `guidelines/ROLE_CONTRACT.md` Role 4:
Reviewer (`:311-348`) covers observation-only review duties but not the dedupe
rule. PLAN-0061's follow-up change adds the reviewer subsection that records
it; until then, this skill quotes the dispatcher-applied shape above so the
level-three heading rationale below is traceable to a named source (FS-0057
makes preserving the "review a given PR exactly once" contract a Goal).

When the PR head changes, M may perform a delta re-review. The result is posted
as a **trace comment**, not as a new full review. A trace comment uses a
level-three heading so the dedupe rule still treats the PR as reviewed exactly
once by M.

## Trace comment format

Post a single PR comment line per model per changed head:

```text
### ollama-cloud/deepseek-v4.1-flash delta re-review on 3f9c1a2b4d5e6f708192a3b4c5d6e7f8091a2b3c round 2: pass - no new findings
```

The model slot carries the canonical provider-qualified token —
`provider/vendor/model[:variant]`, as in the `model=` field of an
`Agent-Attribution:` trailer (e.g. `ollama-cloud/deepseek-v4.1-flash`). A bare
display name (`deepseek-v4.1-flash`) is **not** canonical here: a trace feed
that accumulates display names would fork the attribution vocabulary away from
the trailers the canon governs. ADR-0036 is `status: proposed` — binding upon
acceptance; the token form is applied now so the trace feed composes with the
canon as written, and the normative dependency matures with the ADR's own
acceptance rather than ahead of it.

The line MUST contain, in this order:

- A level-three heading (`###`) beginning with the provider-qualified model
  token and the literal words `delta re-review`.
- The literal word `on` followed by the full 40-character commit SHA of the head
  that was re-reviewed. Abbreviated SHAs are rejected by the parser.
- The literal word `round` followed by the decimal round number for this model on
  this PR — a positive integer. `round 0` is not a valid round: the parser
  rejects it, and the suite covers that rejection.
- A colon.
- A verdict of `pass`, `warn`, `fail`, or `skipped`.
- An optional ASCII hyphen-minus (`-`) and one-line rationale. A typographic em
  dash (`—`) is **not** a valid separator; post `-`.

The exact regex used by the tick digest parser is:

```text
^### (.+?) delta re-review on ([0-9a-f]{40}) round ([1-9][0-9]*): (pass|warn|fail|skipped)( - (.*))?$
```

Capture groups, in order: 1 = model, 2 = commit SHA, 3 = round number,
4 = verdict, 5 = the optional `- rationale` segment, 6 = its text.

The pattern is engine-agnostic on purpose:

- The model field is `(.+?)`, not `[^\n]+?`. POSIX ERE does not interpret `\n`
  as newline inside a bracket expression: under a byte-oriented engine
  (`grep -E` with `LC_ALL=C`) the class `[^\n]` is the two literal characters
  `\` and `n`, so any model name containing the letter `n` fails to match. The
  same drift applies to `\s`, a GNU extension that BSD `grep -E` reads as a
  literal `s`. `.+?` avoids bracket expressions entirely.
- The rationale separator is a literal single space around the ASCII hyphen,
  written as ` - ` rather than `\s*-\s*` for the same reason.

The separator is ASCII-only on purpose. Under a byte-oriented engine (POSIX
`grep -E` with `LC_ALL=C`, or any byte-mode parser), U+2014 decodes to three
bytes and a character class that contained it would match the leading byte
only — leaving the trailing bytes at the head of the rationale capture. The
parser is not guaranteed to run in a code-point locale, so an em dash in the
trace line both risks that corruption and fails to match this regex in a
byte-mode engine. The four contract fields (model, SHA, round, verdict) are
unaffected; only the optional rationale is at stake, which is not a reason to
publish a line that parses differently on different engines.

The parser suite `test/FS-0057/in-cycle-re-review-trace.bats` runs this exact
pattern through `LC_ALL=C grep -E`, so a regression in either direction (a
model name with an ASCII letter dropped from the class, or an engine-specific
escape reintroduced) fails `npm test`.

## Runnable examples

Example 1 — the re-review completed but the review packet could not be
reconstructed, so the round reports `skipped` (note the provider-qualified
token from a different vendor than the primary example):

```text
### anthropic/claude-sonnet-5 delta re-review on 9a4f1a2b4d5e6f708192a3b4c5d6e7f8091a2b3c round 3: skipped - review packet unavailable
```

Example 2 — a dedupe-skip decision (no trace is posted). The model's last
trace on this PR was round 2 at the current head, so posting would duplicate
coverage:

```text
# Last trace for ollama-cloud/deepseek-v4.1-flash on this PR:
#   "... delta re-review on 3f9c1a2b4d5e6f708192a3b4c5d6e7f8091a2b3c round 2: pass - ok"
# Current PR head:
#   3f9c1a2b4d5e6f708192a3b4c5d6e7f8091a2b3c (unchanged)
# Decision: skip. The head has not changed since the round-2 trace; another
# trace for the same model + SHA violates the dedupe contract (FS-0057 SC-3).
```

## Pre-post checklist

Before posting a trace comment, confirm every item:

- [ ] The model slot carries the provider-qualified token (ADR-0036), not a bare display name.
- [ ] The SHA is the full 40-character hex of the re-reviewed head (`[0-9a-f]{40}`).
- [ ] The round number follows "Round numbering" below: round 2 for the first trace, incrementing per model per PR.
- [ ] The separator before the rationale is exactly ` - ` (ASCII hyphen-minus, single ASCII spaces).
- [ ] The whole trace is one line: `###` at the start of the line, nothing after the rationale.
- [ ] No existing trace comment on this PR already covers this model + SHA, in
      any round; if one does, post nothing. Round does not participate in the
      dedupe key: a same-head trace with a newly derived round is still a
      duplicate (FS-0057 SC-3).

## Round numbering

The round number is per model and per PR:

- Round 1 is the model's initial full review. It is posted under the full review
  header, not as a trace comment.
- The first trace comment on a head change is round 2; each further delta trace on
  the same PR increments the counter.
- A force-push that rewrites history resets the counter, because the previously
  reviewed SHA is no longer reachable. The first trace comment after such a reset
  is round 2 again.

## Procedure

1. Detect the previous review comment from M on the PR and extract its SHA.
2. Compare with the current PR head.
3. If they differ, run the delta review.
4. Derive the round number per "Round numbering" above.
5. Post the trace comment using the format above.
6. If a trace for the same model and the same SHA already exists — in any
   round — skip posting. The dedupe key is model + SHA regardless of round
   (FS-0057 SC-3): a same-head trace with a newly derived round would be an
   additional trace for the same model and head, which SC-3 forbids.

## Common pitfalls

| Pitfall | Consequence |
| --- | --- |
| Abbreviated SHA (short hash) | Unparseable; the tick flags the trace as an exception |
| Missing round number | Unparseable; SC-2 fields cannot be extracted |
| Em dash (`—`) instead of ASCII hyphen | Unparseable in byte-mode `grep -E`; rationale capture corrupts |
| Bare display model name (`deepseek-v4.1-flash`) | Parses, but forks the attribution vocabulary from ADR-0036 and the `Agent-Attribution:` trailers |
| Re-posting a trace for an unchanged head | Breaks the once-per-head dedupe contract (FS-0057 SC-3) |
| Multi-line trace or heading not at line start | The `###` anchor fails; the line is unparseable |
| Non-ASCII whitespace before the hyphen | Drifts from the literal ` - ` separator; unparseable under `LC_ALL=C` |
| `round 0` (or any non-positive round) | Rejected by the parser; the round slot is a positive integer (`[1-9][0-9]*`), so a trace must name round 1 (full review) or the delta round it derives |

## Failure modes

- If the review packet cannot be reconstructed, post:
  `### ollama-cloud/deepseek-v4.1-flash delta re-review on <40-character-sha> round <n>: skipped - review packet unavailable`,
  substituting the provider-qualified model token, the full 40-character head
  SHA and the derived round number. A shortened SHA, a missing round number, or
  an em dash in place of the ASCII hyphen makes the line unparseable, and an
  unparseable trace is flagged as an exception by the tick.
- If the head changed but the re-review did not complete, do not transition the
  PR to ready; flag it for human decision.

## Attribution

The trace comment is attributed to the reviewing model by the trace line
itself: the model token and the round number in the heading carry the reviewer
identity and the round. If the comment is posted by an implementer session on
behalf of the reviewer, the implementing commit carries its own ordinary
`Agent-Attribution:` trailer describing that posting session — `actor`,
`model`, `role`, `session`, and the optional `mode` field, the fields the
repository's durable trailer grammar permits
(`test/FS-0017/commit-attribution.bats`). It therefore names the posting
session, not the reviewing model or a review round; re-derive both from the
trace line when reconstructing provenance.

## Related conventions

- `guidelines/ROLE_CONTRACT.md` — Role 4: Reviewer (`ROLE_CONTRACT.md:311-348`,
  Purpose through Avoid When) is the live reviewer-role section and this skill
  cites it. What is pending is not the section but the **in-cycle delta-review
  obligation subsection inside Role 4**, which lands in PLAN-0061's follow-up
  change together with the dispatch-side dedupe text quoted above.
- `workflows/session-modes.md` — the trace-posting step lands as a new
  subsection under autonomous/consensus modes in the same follow-up change.
- `FS-0057` — governing feature spec, `status: approved` (approval recorded in
  this PR's change). Both follow-up edits are therefore authorized; they land
  in PLAN-0061's follow-up change rather than alongside the skill. Re-check
  this sentence whenever a status transition lands after the skill is drafted.
- `ADR-0036` — the `model=` vocabulary. It is `status: proposed` — binding upon
  acceptance; until it is accepted, the provider-qualified token in the model
  slot above is this skill's requirement, shaped to match the canon so no
  migration is owed if the canonical form is confirmed.
