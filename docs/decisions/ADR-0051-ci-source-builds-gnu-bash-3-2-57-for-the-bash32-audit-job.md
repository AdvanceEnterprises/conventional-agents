---
type: adr
id: ADR-0051
status: proposed
decision_scope: workflow
reversible: yes
related_specs:
  - FS-0022
  - FS-0049
superseded_by: null
created: 2027-01-02
updated: 2027-01-02
---

# ADR-0051: CI source-builds GNU Bash 3.2.57 for the bash32 audit job

## Status

- Proposed

## Context and Problem Statement

The `bash32-audit-compatibility` job in `.github/workflows/lint-docs.yml`
exercises the delivery and GitHub-binding audit fixtures under a real GNU Bash
3.2 parser. It ran on the `macos-14` pool and used the macOS system Bash
(3.2.57), so it needed no build step. Since 2026-12-20 the org's plan cannot
schedule that pool: every PR failed the job in about one second with
"configuration 'macos-14-arm64-us-default' is not supported", which produced no
coverage while still occupying a required-looking slot in the workflow.

Issue #264 option 2 keeps the audit and moves it to a Linux runner. Ubuntu ships
no Bash 3.2 package, so the job must obtain a real 3.2 binary itself. The
question this ADR answers: **how does CI obtain the Bash 3.2.57 interpreter the
audit needs, and what does that choice cost?**

## Decision Drivers

- The audit's value is the real 3.2 parser; a syntax shim or a Bash 5 run with
  compatibility flags is not evidence.
- No dependency on a pool the org cannot schedule.
- Keep the build honest and bounded: one interpreter, one known tarball, inside
  the job's existing 10-minute timeout.
- The job restores signal; it must not silently become a merge gate.

## Considered Options

### Option A — Keep the macOS runner

Wait for pool access to return and keep using the system Bash. Zero build cost,
but the job has produced no signal for months and cannot be validated while the
pool is unavailable.

### Option B — Source-build GNU Bash 3.2.57 on ubuntu-latest

Fetch the official GNU tarball, verify its sha256, build with gnu89 flags, and
run the fixtures with the built binary. Costs a build per run, but removes the
pool dependency and exercises exactly the interpreter the compatibility claim is
about.

### Option C — Drop the job

Accept that Bash 3.2 compatibility is untested in CI. Cheapest, but it retires a
documented compatibility floor (FS-0013) without evidence, and issue #264
rejected it.

## Decision Outcome

**Chosen option: Option B — Source-build GNU Bash 3.2.57 on ubuntu-latest.**

The `bash32-audit-compatibility` job builds GNU Bash 3.2.57 from
`https://ftp.gnu.org/gnu/bash/bash-3.2.57.tar.gz`, pinned by the sha256 of the
tarball, and runs `test/FS-0040/claim-audit-binding.bats`,
`test/FS-0040/claim-audit-rename.bats`, `test/FS-0041/status-vs-delivery.bats`,
and `test/FS-0022/bash32-compat.bats` under the built binary with `CA_BASH32`
exported. A skipped bash32 test is not success (FS-0049): the export is what
keeps the suite from reporting a skip as coverage.

`-std=gnu89` is the load-bearing compiler flag; the `-Wno-error=` pair is inert
belt-and-braces. `--without-bash-malloc` is required by the 3.2 build tooling
under a modern libc. The job is **not** among trunk's required status contexts:
it restores signal, it is not merge-blocking enforcement.

### Consequences

#### Positive

- The audit runs again and exercises the real 3.2 parser on every PR.
- No macOS pool dependency; the job runs on the same ubuntu-latest image as the
  rest of the workflow.
- The interpreter is pinned by version (3.2.57, asserted in the log) and by
  tarball hash.

#### Negative

- About 100 s of build cost per run. An `actions/cache` build cache is the
  obvious future optimization; it is not adopted here because cache invalidation
  and poisoning would need their own review.
- The job fetches and executes a tarball. The sha256 pin limits the exposure;
  the tarball is still third-party source compiled on the runner.
- BSD-userland coverage is no longer incidentally exercised: the old job ran
  the fixtures under macOS utilities as well as macOS Bash. The compatibility
  claim (FS-0013) is about the Bash 3.2 language and parser, not BSD coreutils,
  so this is a real but narrow loss.

#### Neutral

- FS-0049's Non-Goal ("installing or building Bash 3.2 in GitHub Actions")
  remains scoped to that spec's opt-in test design; it is not a repo-wide
  prohibition. This job is a separate CI concern governed by this ADR.
- No required-check set changes.

## Validation

- **Signal:** the job log prints the built binary's `--version` and the bats
  version; the build step asserts the exact `3.2.57` patchlevel.
- **Signal:** `test/FS-0022/bash32-compat.bats` runs rather than skips, because
  `CA_BASH32` is exported.
- **Signal:** a `sha256sum -c` mismatch fails the build before any source runs.
- **Review checkpoint:** the first ten PR runs after merge; if the build flakes
  or pushes the job near its timeout, revisit the cache option.

## Links

- `FS-0022`: Gate coverage — owns `.github/workflows/lint-docs.yml`.
- `FS-0049`: Bash 3.2 regression coverage for the status consistency gate — the
  opt-in test design this job wires into CI.
- `.github/workflows/lint-docs.yml` — the job this ADR records.
- Issue #264 — the decision to keep the audit on a Linux runner (option 2).
