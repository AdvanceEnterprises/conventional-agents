---
type: feature-spec
id: FS-0043
status: implemented
title: Cron attribution enforcement — require terminal mode=autonomous after the adoption boundary
owner: ajoeofalltrades
test_required: true
interfaces:
  - "scripts/cross-repo-lint.sh"
  - "scripts/README.md"
  - "workflows/git-and-gh-conventions.md"
  - "test/FS-0043/**"
  - ".github/agent-attribution-exemptions.tsv"
  - "docs/specifications/README.md"
  - "docs/change-plans/README.md"
  - "CHANGELOG.md"
related_adrs: [ADR-0021, ADR-0024, ADR-0026, ADR-0027]
supersedes: []
requires: [FS-0017]
tags: [attribution, cron, autonomous, quality-gates, history, detection]
created: 2026-10-03
updated: 2026-12-31
---

<!--
PARSING_HINTS:
- This document defines desired behavior.
- Generate tests ONLY from the section titled "Success Criteria".
- Treat "Non-Goals" and "Out of Scope" as hard constraints.
- Do NOT infer requirements not explicitly stated.
- Do NOT implement unless status == approved.
- Interfaces listed here define allowed surface area for code changes.
-->

# Feature Spec: Cron attribution enforcement — require terminal mode=autonomous after the adoption boundary

## Status

- Implemented

## Plan Status

- **PLAN-0049 is `approved`.** The historical window before the adoption boundary
  is grandfathered; this companion enforces the existing ADR-0021 norm for new
  cron-authored commits without rewriting history.
- The implementation touches `scripts/`, so the final revision needs a recorded
  approval under ADR-0026/ADR-0027 before code is written.

## Summary

ADR-0021 requires unattended actors to identify themselves with a dedicated
identity and a terminal `mode=autonomous` marker. FS-0017's structural parser
currently treats the field as optional for every actor, so the cron address can
produce a structurally valid but semantically incomplete trailer.

This companion keeps historical commits intact and adds a boundary-aware rule to
the existing cross-repository attribution audit. Cron identities before the
configured adoption boundary are reported as grandfathered. Cron commits after
the boundary fail the audit unless their parsed `Agent-Attribution:` trailer
ends with `mode=autonomous`.

## Goals

- Enforce the ADR-0021 marker for cron actor identities after a documented,
  configurable adoption boundary.
- Preserve and report pre-boundary history without rewriting it.
- Keep interactive-agent attribution behavior unchanged.
- Make the rule visible in the existing cross-repository audit and its digest
  output.
- Add focused fixtures for pass, fail, grandfathered, malformed, and mixed
  ranges.

## Non-Goals

- Rewriting or amending historical commits.
- Requiring `mode=autonomous` on interactive-agent identities.
- Treating an email address as proof that a commit was unattended when its
  identity is not configured as a cron actor.
- Changing the existing structural field order or canonical vocabulary gate.
- Calling GitHub or a remote service from the attribution audit.

## Interfaces

- `scripts/cross-repo-lint.sh` — boundary-aware cron check and diagnostics.
- `scripts/README.md` — configuration, grandfathering, and remediation.
- `workflows/git-and-gh-conventions.md` — reconcile the conditional field
  description with ADR-0021's mandatory cron rule.
- `test/FS-0043/**` — disposable Git-history attribution fixtures.
- `.github/agent-attribution-exemptions.tsv` — the recorded-exemption ledger for
  commits that already landed non-conforming (SC-8).
- The document indexes and `CHANGELOG.md` track the package.

## Success Criteria

- **SC-1 — post-boundary cron commits require the marker.** A cron-authored
  commit after the adoption boundary with a trailer lacking terminal
  `mode=autonomous` is reported as bad and makes the audit non-zero.
- **SC-2 — terminal shape is enforced.** `mode=autonomous` in the middle of a
  trailer, followed by another field, does not satisfy the rule.
- **SC-3 — pre-boundary history is grandfathered.** A cron-authored commit at or
  before the boundary is reported as grandfathered and does not fail solely for
  lacking the marker.
- **SC-4 — interactive agents remain unchanged.** An interactive-agent commit
  without `mode=` follows the existing structural result and is not rejected by
  this companion rule.
- **SC-5 — configuration is explicit.** The boundary can be overridden by an
  environment variable for consumers and fixtures; an invalid boundary fails
  loudly instead of silently disabling enforcement.
- **SC-6 — existing audit coverage remains.** Missing and malformed trailers,
  README checks, and duplicate checks retain their current behavior.
- **SC-7 — no history mutation.** The source and fixtures prove that the audit
  only reads Git history and emits diagnostics.
- **SC-8 — landed nonconformance is recorded, never silently excused.** A
  post-boundary cron commit that already landed without the marker fails SC-1
  until it is reconciled. The reconciliation is an explicit ledger beside the
  history it describes (`.github/agent-attribution-exemptions.tsv` in the
  audited repository, overridable with `CA_ATTRIBUTION_EXEMPTIONS`), one
  `<40-hex sha><TAB><YYYY-MM-DD><TAB><evidence>` line per commit. Requirements:
  matching is by exact full SHA; a malformed line fails the audit closed; an
  entry that matches no audited commit is inert (the ledger is per repository);
  the exemption covers **only** the terminal-marker rule and never a missing,
  malformed, or wrongly formatted trailer; an exempted commit is still reported
  (`EXEMPT`), the per-repo `OK` line states how many exemptions carried it, and
  the run emits an `EXEMPT: N …` summary — a green audit never conceals that it
  was carried by a record rather than by conformance.
- **SC-9 — the digest line is a stable, partitional output contract.** When
  cron identities are configured, the audit emits one line per repository of
  the form `DIGEST <repo>: cron attribution — <n> audited, <n> missing
  mode=autonomous, <n> unreadable timestamp, <n> grandfathered, <n> exempt
  (boundary: <ISO-8601>)`. The marker outcomes partition the audited set exactly
  (`audited = missing + unreadable + grandfathered + exempt + marker-ok`):
  every audited commit that fails the rule lands in a failure bucket rather than
  in the marker-ok remainder, and a commit whose marker was never evaluated
  because its committer timestamp is unreadable is reported as `unreadable
  timestamp`, never as `missing mode=autonomous`. A commit reconciled by the
  exact-SHA ledger is reported in `exempt`, not `missing`. The line summarizes
  the cron-attribution marker rule only; structural trailer-format failures
  remain reported by the per-commit `BAD` lines and the aggregate failure count
  (SC-6), even if a marker-bearing malformed trailer falls in the marker-ok
  remainder. The line is suppressed when no cron identity is configured.

## Edge Cases

- The comparison uses commit timestamps and an ISO-8601 boundary; equality is
  grandfathered.
- Committer time (`%ct`) is the comparison basis: the audit checks the commit
  as landed in the repository, so a rebase that moves a commit across the
  boundary is re-evaluated at its new position.
- A cron commit whose timestamp cannot be read is reported as a failure
  (fail closed), never silently grandfathered by a failed comparison.
- A cron actor is identified by the configured cron email list, not by a loose
  substring match on commit subject.
- A commit can be reported for both an existing structural problem and a missing
  autonomous marker; the output names both causes.
- A consumer can set `CRON_ATTRIBUTION_BOUNDARY` and `CRON_AGENT_EMAILS` without
  changing the framework source.
- A commit that already landed non-conforming is not rewritten (SC-7); it is
  recorded by exact SHA with its evidence and reported as `EXEMPT` on every run.
  An exemption is not transferable: rebasing or cherry-picking the same change
  produces a new SHA, which is evaluated on its own and is **not** exempt.
  A ledger is data about one repository's history, so a multi-repo sweep reads
  each repo's own ledger and never applies another repo's entries.

## Out of Scope

- Fixing the historical 55 nonconforming commits in place.
- Server-side branch protection or GitHub required-check configuration.
- Cron webhook delivery or Notion mirror delivery.

## Dependencies

- FS-0017 for the existing trailer format and actor allowlist.
- ADR-0021 for the mandatory unattended marker.
- ADR-0024 for detection over prevention.
- ADR-0026/ADR-0027 for approval routing on the script surface.

## Rollout / Migration

The framework adopts the boundary on the implementation revision's date. The
existing history remains auditable and is explicitly labeled grandfathered. New
cron commits must use the terminal marker; the maintenance prompt and any other
cron writer must be updated in the same operational rollout.

A commit that lands after the boundary without the marker is a live failure, not
a grandfathering case: it is reconciled by recording its exact SHA and evidence
in the audited repository's `.github/agent-attribution-exemptions.tsv` (SC-8) so
the audit stays honest about what it excused, rather than by moving the boundary
forward — which would silently weaken the rule for every commit in the widened
window — or by rewriting history, which SC-7 forbids.

## Open Questions

- None blocking.
