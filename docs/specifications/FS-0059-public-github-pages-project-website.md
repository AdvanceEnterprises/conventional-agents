---
type: feature-spec
id: FS-0059
status: approved
title: Public GitHub Pages project website
owner: ajoeofalltrades
test_required: true
interfaces:
  - "site/"
  - "scripts/check-site.mjs"
  - "scripts/README.md"
  - ".github/workflows/pages.yml"
  - ".gitignore"
  - "package.json"
  - "test/FS-0059/"
  - "docs/specifications/FS-0059-public-github-pages-project-website.md"
  - "docs/specifications/README.md"
  - "docs/change-plans/PLAN-0064-implement-fs-0059-public-github-pages-project-website.md"
  - "docs/change-plans/README.md"
  - "CHANGELOG.md"
related_adrs: [ADR-0012, ADR-0015, ADR-0027]
supersedes: []
requires: []
tags: [website, github-pages, eleventy, adoption, documentation, public]
created: 2026-12-01
updated: 2027-01-01
---
<!--
PARSING_HINTS:
- This document defines desired behavior.
- Generate tests ONLY from the section titled "Success Criteria".
- Treat "Non-Goals" and "Out of Scope" as hard constraints.
- Do NOT infer requirements not explicitly stated.
- `interfaces:` bounds which change plans may self-approve (ADR-0027) —
  draw it narrowly; a loose `interfaces:` widens agent authority.
- Do NOT implement unless status == approved.
- Interfaces listed here define allowed surface area for code changes.
-->

# Feature Spec: Public GitHub Pages project website

## Status

- Approved (recorded operator approval, 2027-01-01; ADR-0026 trailer on the
  approving commit).

## Plan Status

- `PLAN-0064` is the governing implementation recipe and is `approved`.
- This package is for issue [#207](https://github.com/AdvanceEnterprises/conventional-agents/issues/207).
- The plan touches reserved paths under `ADR-0027`; the recorded human approval
  covers that surface explicitly rather than relying on mechanical
  self-approval.

## Summary

Publish a small adopter-facing GitHub Pages site from the now-public
`conventional-agents` repository. Eleventy will render the repository's existing
public Markdown sources directly at build time: the repository overview, the
adoption/integration guide, and the canonical Feature Spec, Change Plan, and ADR
indexes. The site is a presentation layer over the public repository, not a
private-source derivative or a second content authority.

The site build is local and reproducible. A repository-local `site:check` command
verifies the generated page set and internal links. An official GitHub Pages
workflow builds and uploads an artifact for every pull request, while only a push
to `trunk` may deploy through the `github-pages` environment. Environment
protection remains a human-owned GitHub setting.

## Goals

- Give adopters a clear public front door for the framework without requiring
  them to start in the repository's governance corpus.
- Render canonical Markdown already tracked by this repository instead of
  maintaining copied or curated page content.
- Provide four stable project-site routes: overview, adoption guide,
  canonical-reference index, and 404 recovery.
- Make the project-site base path work for a repository Pages site at
  `/conventional-agents/`, including nested 404 asset resolution.
- Detect missing generated pages and broken internal links before an artifact can
  be published.
- Make pull-request builds inspectable while keeping deployment limited to
  `trunk` and the protected `github-pages` environment.
- Keep the site build dependency surface isolated under `site/` with a committed
  lockfile and an explicit Node 24 LTS toolchain.

## Non-Goals

- A private-source or curated public derivative. The repository is public and is
  the source of truth.
- A reviewed-source digest, content-manifest attestation, source snapshot, or
  other publication-boundary layer.
- SHA-pinned links used to conceal or separate the repository identity. Source
  links may identify the public repository and use the public `trunk` path.
- Mirroring every repository Markdown file into the site. The initial page set is
  limited to the four routes and the explicit canonical source inputs below.
- Search, comments, analytics, a custom domain, a theme marketplace, or a
  JavaScript application shell.
- Changing repository visibility, branch protection, Pages settings, or the
  `github-pages` environment from repository code.
- Deploying a site, merging a pull request, changing draft status, or adding a
  live site URL to the root README as part of this package.
- Replacing the canonical source documents with generated HTML or modifying those
  source documents to suit the site.

## Users / Stakeholders

- New adopters deciding whether and how to integrate conventional-agents.
- Maintainers who need the site to stay synchronized with the public repository
  documents.
- Contributors reviewing the exact Pages artifact produced by a pull request.
- The human repository owner who controls environment reviewers, merges, and
  deployment.

## Interfaces

The implementation may modify only the following declared surfaces:

- `site/` — Eleventy configuration, site-scoped package metadata and lockfile,
  templates, source readers, styles, and generated-output configuration.
- `scripts/check-site.mjs` — the repository-local build-output and internal-link
  validator.
- `scripts/README.md` — the validator's documented command and contract.
- `.github/workflows/pages.yml` — the official Pages build/upload/deploy
  workflow.
- `.gitignore` — the ignored Eleventy output directory.
- `package.json` — the root `site:check` entry point.
- `test/FS-0059/` — regression coverage for the build, source contract, link
  validator, and workflow shape.
- This spec, its governing plan, the two governed-document indexes, and
  `CHANGELOG.md` — the draft/approval record for the package.

The source inputs are read but not modified:

- `README.md` — overview source for `/`.
- `INTEGRATION.md` — adoption source for `/adopt/`.
- `docs/specifications/README.md`, `docs/change-plans/README.md`, and
  `docs/decisions/README.md` — canonical-reference sources for `/reference/`.

## Source Contract

The site has no separate content manifest. The Eleventy source readers use the
repository-relative paths named above and fail the build when a required source
is absent. A change to one of those Markdown files is therefore reflected by the
next site build without copying the document into `site/`.

Repository-relative Markdown links from the rendered sources are converted to
public GitHub links on the `trunk` path when the target is not one of the four
site routes. Site navigation and links between the four rendered routes remain
site-relative and are checked by `site:check`. No link uses a source-repository
SHA as a publication boundary.

The 404 page is the one intentionally site-authored page. It contains a route
recovery link and uses the same layout and asset path as the other pages; it does
not duplicate a canonical repository document.

## Success Criteria

### SC-1: Isolated Node 24 Eleventy build

Given Node 24 LTS and a clean checkout, when `npm --prefix site ci` and
`npm run site:check` run from the repository root, then Eleventy completes
without a network fetch outside the declared `site/package-lock.json` dependency
graph and the command exits `0`.

The site package declares Node 24 compatibility, uses Eleventy as its
static-site generator, and contains its own committed `package-lock.json`. The
root package does not acquire the site's dependencies.

### SC-2: Direct canonical Markdown rendering

Given a required source file changes in the checkout, when the site is rebuilt,
then the corresponding rendered route contains the changed source content
without a maintained duplicate of that document under `site/`.

The source-to-route mapping is fixed:

- `README.md` → `_site/index.html`.
- `INTEGRATION.md` → `_site/adopt/index.html`.
- The three `docs/*/README.md` indexes → `_site/reference/index.html`.

A missing source file or an unreadable source causes a non-zero build/check
result. The implementation does not require a reviewed digest, content manifest,
or source snapshot.

### SC-3: Stable project-site page set and presentation

Given a successful build, the output contains exactly these tracked publication
artifacts and no generated source mirror:

- `_site/index.html`.
- `_site/adopt/index.html`.
- `_site/reference/index.html`.
- `_site/404.html`.
- `_site/assets/site.css`.

Each HTML page has a document language, a useful title, a visible heading, and
navigation to the rendered routes. The pages render without client-side
JavaScript. The generated links honor the `/conventional-agents/` project-site
base path, and the 404 page's stylesheet and navigation work when GitHub Pages
serves it for a nested missing route.

### SC-4: Repository and site link resolution

Given the generated output and its HTML links, when `site:check` examines every
`href` and `src`, then:

- Site-relative links resolve to an output file, with directory URLs resolving
  to `index.html`.
- Fragment links resolve to an `id` or named anchor in the target output page.
- Repository-relative links that are not rendered routes resolve to public
  `https://github.com/AdvanceEnterprises/conventional-agents/blob/trunk/...`
  source links rather than dangling site paths.
- External HTTP(S), mail, and fragment-only links are handled according to their
  URL type and are not mistaken for local output files.
- A missing file, missing fragment, unsafe `javascript:` URL, or site path
  outside the configured project prefix makes the validator fail.

### SC-5: `site:check` is a deterministic local validator

Given a build output, when `site:check` runs, then it checks the exact page set
in SC-3 and the link rules in SC-4 without contacting GitHub or any other network
service. It exits non-zero and identifies the offending path for an
extra/missing artifact or broken link. Re-running it against unchanged input
produces the same result.

### SC-6: Pull-request artifact and trunk-only deployment

Given a pull request event, when `.github/workflows/pages.yml` runs, then it
checks out the change with Node 24, installs from `site/package-lock.json`, runs
the site validation, and uploads the generated Pages artifact; no deployment job
runs for the pull request.

Given a push event whose ref is exactly `refs/heads/trunk`, when the same
workflow runs, then it deploys the checked artifact with the official Pages
deployment action and the `github-pages` environment. A push or event for any
other ref cannot reach the deploy job. The workflow declares only the permissions
required for checkout, artifact publication, and Pages deployment, and does not
pass repository secrets to pull-request code.

The `github-pages` environment's required reviewers are an external
human-controlled prerequisite. The workflow references that environment but does
not claim that YAML can create or prove its reviewer configuration.

### SC-7: 404 recovery is a first-class route

Given a request for a missing project-site path, when GitHub Pages serves
`_site/404.html`, then the page exists, uses the project-site base path
correctly, and offers a working link back to the overview and a working link to
the adoption guide. Its local asset and navigation links pass SC-4.

### SC-8: Repository gate and workflow-shape coverage

Given the implementation revision, when the repository validation runs, then
`npm run check:status`, the documentation lint command, `npm run site:check`, the
FS-0059 regression tests, and a YAML parse of `.github/workflows/pages.yml` all
pass. The status check sees symmetric `approved` FS/PLAN rows with the recorded
approval trailer.

### SC-9: No retired privacy apparatus is required

Given a fresh checkout and a site build, then the site has no required
`reviewed_source_digest`, publication-boundary digest, generated content
manifest, private-repository credential, or SHA-pinned source URL. The only
source authority is the public repository content named in the Source Contract,
and the build remains usable when the repository is treated as public.

## Edge Cases

- The site is served at the repository project prefix rather than the domain
  root; absolute links must retain `/conventional-agents/`.
- A source document links to a repository file that is not one of the four
  rendered routes; the renderer must produce a public GitHub source link instead
  of a broken site-relative URL.
- A source document contains a fragment link; the generated heading IDs must be
  checked against the rendered target.
- A required source file is deleted, renamed, or unreadable; the build fails
  closed rather than rendering a stale copy.
- A stale file remains under `_site/` from an earlier build; the build/check
  removes or rejects it so SC-3 remains exact.
- A pull request comes from a fork; it receives the build/artifact path but never
  the deployment path or deployment credentials.
- The `github-pages` environment has no required reviewer configured; the
  repository workflow remains structurally correct, but first deployment is
  blocked as an external launch prerequisite rather than silently treated as
  protected.

## Out of Scope

- The closed, unmerged FS-0044 / PLAN-0050 / ADR-0044 private-source publication
  package and its reviewed-digest machinery.
- A new architecture decision record. This package uses the accepted workflow,
  tool-location, and reserved-path decisions in `ADR-0012`, `ADR-0015`, and
  `ADR-0027`; it does not revive the superseded private-derivative decision.
- Rendering all individual FS, PLAN, ADR, research, orchestration, or validation
  documents as site pages.
- Any change to the canonical Markdown source inputs listed in the Source
  Contract.
- GitHub environment provisioning, required-reviewer configuration,
  branch-protection changes, repository visibility changes, or a live
  browser/deployment smoke test.

## Dependencies

- Node 24 LTS and npm.
- Eleventy and its transitive dependencies installed only from
  `site/package-lock.json`.
- GitHub Pages official actions for artifact upload and deployment.
- A public `AdvanceEnterprises/conventional-agents` repository and the existing
  canonical Markdown source files.
- `ADR-0012` — agents do not merge or perform other non-overridable safety-gate
  actions.
- `ADR-0015` — tool and gate location conventions.
- `ADR-0027` — `.github/workflows/`, `scripts/`, and `package.json` require
  human approval even when declared in `interfaces:`.
- Issue [#207](https://github.com/AdvanceEnterprises/conventional-agents/issues/207).

## Rollout / Migration

- This revision records the operator approval of the FS and `PLAN-0064` and
  carries the implementation in the same draft PR, split into an approval commit
  (proposal-class paths only) and an implementation commit.
- Before any first deployment, a human enables Pages for the repository,
  configures and reads back the required reviewers on the `github-pages`
  environment, and verifies branch protection; this package does not perform
  that configuration.
- Deployment and the live site URL remain outside this implementation task. The
  root README is updated only in a later human-approved launch change after a
  live smoke check.

## Observability

- The local validator reports each missing/extra artifact and broken link with
  its source output path.
- The Pages workflow exposes the build log and uploaded artifact on pull requests
  and the deploy job result on a protected `trunk` push.
- No analytics, visitor tracking, or runtime service is introduced.

## Security / Privacy

- Data handled: public repository Markdown and static assets only.
- Pull-request builds are treated as untrusted build input and have no deployment
  path; deployment is guarded by the exact `trunk` ref and the `github-pages`
  environment.
- No repository credential, secret, private source, or reviewed publication
  digest is required by the build.
- Source links intentionally identify the public repository and use its public
  `trunk` paths; the site does not pretend to be an anonymous derivative.

## Open Questions

- None block implementation. Required reviewers on the `github-pages`
  environment are an external human-owned launch prerequisite, not a design
  choice delegated to the implementation.
