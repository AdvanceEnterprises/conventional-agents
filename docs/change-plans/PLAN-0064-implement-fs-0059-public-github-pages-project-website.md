---
type: change-plan
role: implementer
language: javascript
status: approved
approved_by: "Joey Clark <administrator@ajoeofalltrades.dev>"
related_specs: [FS-0059]
related_adrs:
  - ADR-0012
  - ADR-0015
  - ADR-0027
touches:
  - ".gitignore"
  - ".github/workflows/pages.yml"
  - "CHANGELOG.md"
  - "docs/specifications/FS-0059-public-github-pages-project-website.md"
  - "docs/specifications/README.md"
  - "docs/change-plans/PLAN-0064-implement-fs-0059-public-github-pages-project-website.md"
  - "docs/change-plans/README.md"
  - "package.json"
  - "scripts/README.md"
  - "scripts/check-site.mjs"
  - "site/"
  - "test/FS-0059/"
created: 2026-12-01
updated: 2027-01-01
---
<!--
PARSING_HINTS:
- Document type: change-plan
- Intended role: Implementer (Role 3)
- Treat the completed plan as a binding contract for implementation.
- If implementation would exceed this plan, the plan must be revised first.
- `touches:` is authoritative for approval routing. See ADR-0027.
-->

# PLAN-0064: Implement FS-0059 — public GitHub Pages project website

## Approval Routing

This plan **cannot self-approve**. Its `touches:` set includes the reserved paths
`.github/workflows/`, `scripts/`, and `package.json` under `ADR-0027`, as well as
the workflow and build-validator machinery those paths contain. The operator
approved `FS-0059` and this plan on 2027-01-01, and the approval commit carries
the ADR-0026 `Approved-By:` trailer with an author identity different from the
commit author. Approval materializes on three surfaces together — `status:
approved`, `approved_by:` front matter, and the governed index rows.

This plan's `touches:` set is fixed by that approval commit. Any later edit to
this plan requires a fresh human approval record because the status gate reads
the most recent commit touching the plan file. The implementation is one draft PR
against `trunk`; it is never merged, marked ready, or deployed by the
implementing agent.

The approval commit is split from the implementation commit inside that PR: the
approval commit touches proposal-class paths only (this spec, this plan, the two
index READMEs, and `CHANGELOG.md`) and carries `Approved-By:` together with
`Approved-Artifacts: FS-0059, PLAN-0064`; the implementation commit touches code
and configuration paths and carries `Approved-By:` alone, so the
batch-tier detector treats it as an ordinary reserved-path approval rather than
an overreaching batch.

## 1. Feature / Issue Reference

* Feature Spec ID: `FS-0059`
* Related ADRs: `ADR-0012` (non-overridable safety gates), `ADR-0015`
  (tool taxonomy and introduction process), and `ADR-0027` (reserved-path
  approval routing).
* Issue: [#207 — Publish curated GitHub Pages project website](https://github.com/AdvanceEnterprises/conventional-agents/issues/207)
* Baseline: fresh `origin/trunk`; the repository is public after the G9 flip.
* Superseded premise: the closed, unmerged FS-0044 / PLAN-0050 / ADR-0044
  private-derivative package is not a dependency and contributes no digest or
  curation machinery to this plan.

## 2. Scope of Change

**This change WILL:**

* Add a site-scoped Node 24 LTS package under `site/` with Eleventy and a
  committed `site/package-lock.json`.
* Read the repository's canonical public Markdown at build time: `README.md`
  for the overview, `INTEGRATION.md` for adoption, and the three governed
  index READMEs for the canonical-reference page. Do not copy those documents
  into a second maintained source tree.
* Render the four stable routes required by `FS-0059`: `/`, `/adopt/`,
  `/reference/`, and `/404.html`, plus one shared stylesheet asset.
* Rewrite repository-relative links from rendered Markdown to public
  `https://github.com/AdvanceEnterprises/conventional-agents/blob/trunk/...`
  links when the target is not one of the rendered site routes. Keep
  route-to-route links site-relative and project-prefix-aware.
* Add a root `site:check` command and `scripts/check-site.mjs` that build the
  site, enforce the exact output set, and fail on broken local links or
  fragments without contacting a network service.
* Add regression coverage under `test/FS-0059/` for the source mapping, page
  set, 404 path, link checker, forbidden retired publication apparatus, and
  Pages workflow shape.
* Add `.github/workflows/pages.yml` using official GitHub Pages actions. Every
  pull request builds and uploads an artifact. Only a push to the exact
  `refs/heads/trunk` ref may deploy through the `github-pages` environment.
* Document the validator in `scripts/README.md`, register only the root
  `site:check` entry in `package.json`, ignore generated `site/_site/`, and
  update the governed indexes plus the changelog record.

**This change will NOT:**

* Add a private/curated derivative boundary, reviewed source digest, content
  manifest, source snapshot, SHA-pinned publication links, or repository
  credential requirement.
* Copy the canonical Markdown sources into `site/`, render the entire `docs/`
  corpus, or change any of the source Markdown inputs.
* Add search, analytics, a custom domain, comments, a JavaScript application
  shell, a runtime service, or a live deployment URL.
* Change repository visibility, branch protection, Pages settings, or the
  required-reviewer configuration of the `github-pages` environment.
* Give pull-request builds deployment credentials or a path to the deploy job.
* Merge a PR, push directly to `trunk`, change the PR out of draft state, or
  deploy the site.
* Add a new ADR. The accepted workflow and reserved-path constraints already
  apply; the withdrawn private-derivative decision is not revived.

## 3. Tests Driving This Change

Test files under `test/FS-0059/`:

* `site-build.bats` — SC-1, SC-2, SC-3, SC-7, and SC-9. Runs the locked site
  install/check path, verifies the four HTML routes and stylesheet, proves the
  source inputs are read directly, verifies nested 404 asset links, and checks
  that no retired digest/manifest/SHA publication apparatus is required.
* `site-links.bats` — SC-4 and SC-5. Exercises valid route and fragment links,
  repository-source link rewriting, missing output targets, missing fragments,
  unsafe URLs, extra output files, and missing expected pages. The negative
  cases must fail with a path-specific diagnostic.
* `pages-workflow.bats` — SC-6 and SC-8. Parses `.github/workflows/pages.yml`,
  checks the Node 24 and locked `site` install path, verifies pull-request
  artifact upload, verifies the exact `trunk` deployment guard and
  `github-pages` environment, and confirms the workflow does not deploy a PR.

Target test names carry the Success Criterion identifier:

* `test_sc_1__locked_node24_eleventy_build`
* `test_sc_2__canonical_sources_are_read_at_build_time`
* `test_sc_3__exact_publication_page_set`
* `test_sc_4__internal_and_fragment_links_resolve`
* `test_sc_5__validator_fails_closed_without_network`
* `test_sc_6__pull_requests_upload_and_only_trunk_deploys`
* `test_sc_7__nested_404_assets_resolve`
* `test_sc_8__repository_and_workflow_gates_pass`
* `test_sc_9__no_retired_private_publication_apparatus`

The tests may use a temporary copy of `_site/` for negative link cases. They
must not make GitHub calls, deploy, mutate the source Markdown, or rely on a
live Pages site.

## 4. Files to Be Modified

* `.gitignore` — ignore `site/_site/`.
* `.github/workflows/pages.yml` — new Pages build/upload/deploy workflow.
* `CHANGELOG.md` — one consumer-framed entry for the approved package stating
  that implementation ships in the draft PR and that deployment remains a
  human-controlled launch step.
* `docs/specifications/FS-0059-public-github-pages-project-website.md` — this
  governing FS and its approval record.
* `docs/specifications/README.md` — FS-0059 index row.
* `docs/change-plans/PLAN-0064-implement-fs-0059-public-github-pages-project-website.md` — this plan and its approval record.
* `docs/change-plans/README.md` — PLAN-0064 index row.
* `package.json` — root `site:check` script only; no Eleventy dependency here.
* `scripts/README.md` — validator contract and invocation.
* `scripts/check-site.mjs` — new deterministic build-output/link validator.
* `site/` — `package.json`, `package-lock.json`, Eleventy configuration,
  source readers/templates, shared layout/styles, and the four route sources.
* `test/FS-0059/` — the Bats suites described in §3. Generated `site/_site/`
  is not committed.

No source Markdown file named in `FS-0059`'s Source Contract is modified.

## 5. Implementation Steps (High-Level)

1. Create the site-scoped package metadata with Eleventy, the Node 24 engine
   declaration, and a lockfile produced by the exact dependency set. Add the
   root script and ignored build output without adding root-level site
   dependencies.
2. Implement the Eleventy configuration and shared layout. Read each required
   canonical Markdown path from the repository root at build time, fail on a
   missing/unreadable source, render the three content routes, and keep the
   404 page as the only site-authored content page.
3. Implement project-prefix-aware navigation, repository-relative link
   rewriting to public `trunk` source URLs, heading fragments, and the shared
   stylesheet. Keep the output static and usable with JavaScript disabled.
4. Write `scripts/check-site.mjs` as a deterministic local validator. Clean the
   output directory before the build, compare the output against the exact
   expected artifact set, scan HTML `href`/`src` values, resolve local paths and
   fragments, and fail with an actionable diagnostic. Do not perform network
   checks.
5. Write the FS-0059 regression tests first for the validator's positive and
   negative cases, then finish the site implementation until they pass. Add a
   workflow parser test that handles the GitHub Actions `on` key correctly.
6. Add `.github/workflows/pages.yml` with explicit Node 24 setup, the
   site-scoped lockfile install, the build/check command, pull-request artifact
   upload, least-privilege permissions, concurrency cancellation, and a
   deploy job guarded by both the push event and exact `trunk` ref. Set the
   deploy job's environment to `github-pages`; do not attempt to configure its
   reviewers in YAML.
7. Update `scripts/README.md`, the governed index rows, and the `CHANGELOG.md`
   record. Keep FS-0059 and PLAN-0064 symmetric at `approved` under the recorded
   approval; implementation code does not self-approve the documents.
8. Run the validation set in §8, inspect the final diff for undeclared paths,
   and open exactly one draft PR against `trunk`. Read back the PR's base,
   draft state, head SHA, changed files, and checks. Comment on issue #207 with
   the draft PR URL only after that readback. Never merge, mark ready, or
   deploy.

## 6. Constraints and Guardrails

* Spec constraints: every `FS-0059` Non-Goal, Out-of-Scope item, source mapping,
  output path, and Success Criterion is binding. In particular, no digest,
  manifest, private derivative, or SHA-pinned publication boundary may be
  reintroduced as an implementation convenience.
* ADR constraints:
  * `ADR-0012` keeps merge and deployment authority with humans. The agent may
    build and upload a PR artifact, but it does not merge, change draft state,
    or deploy.
  * `ADR-0015` governs the location and introduction of the root validator and
    its command registration.
  * `ADR-0027` makes `.github/workflows/`, `scripts/`, and `package.json`
    reserved. The recorded approval covers them.
* Toolchain constraints: Node 24 LTS; site dependencies are installed with
  `npm ci` from `site/package-lock.json`; no `npx` download or root dependency
  is allowed.
* Workflow constraints: use official GitHub Pages artifact/deployment
  actions, exact `refs/heads/trunk` gating, the `github-pages` environment,
  and permissions no broader than the job requires. A PR must never enter the
  deploy job, even when its branch name resembles `trunk`.
* Publication constraints: generated output is disposable under `site/_site/`
  and must not become a second canonical source. Public GitHub source links use
  `blob/trunk`, not a secret or a privacy-preserving derivative URL.

## 7. Risks and Edge Cases

* **A copied Markdown source drifts.** Read the source paths from the checkout
  at build time and test by changing a temporary source copy before building.
* **Relative links become dangling at a project prefix.** Centralize URL
  normalization and exercise route, fragment, and nested-404 cases in the
  validator tests.
* **A repository-local link points to a page that is not rendered.** Rewrite it
  to the public GitHub `blob/trunk` path rather than pretending the site mirrors
  the whole repository.
* **A stale output file survives a rebuild.** Remove the output directory before
  Eleventy runs or have the validator reject any file outside the exact set.
* **The link checker passes by skipping malformed URLs.** Treat unsupported
  schemes, `javascript:` URLs, missing targets, and missing fragments as hard
  failures; skip only explicitly recognized external/mail/telephone forms.
* **A fork pull request gains deployment access.** Keep deployment in a separate
  job guarded by event/ref and the `github-pages` environment; do not expose
  deploy permissions or secrets to the PR build path.
* **Pages is configured at the domain root instead of the project prefix.** The
  build contract is the repository project path `/conventional-agents/`; a
  different hosting shape is a separate launch decision, not an implementation
  fallback.
* **The environment has no required reviewers.** Record this as an external
  launch blocker in the PR/issue evidence; do not claim YAML established the
  protection.

## 8. Validation

Run from the repository root after implementation:

* `npm --prefix site ci --ignore-scripts` — locked site dependency install.
* `npm run site:check` — Eleventy build, exact artifact set, and internal-link
  validation.
* `npm run check:status` — FS/PLAN pairing and README index consistency.
* `npm run lint:docs` — governed Markdown lint.
* `bats test/FS-0059/` — FS-specific regression coverage.
* `python3 -c 'import yaml,sys; yaml.safe_load(open(".github/workflows/pages.yml"))'` —
  workflow YAML parse, plus the workflow-shape assertions in the Bats suite.
* `git diff --check` — whitespace and patch integrity.
* `git status --short` and a changed-path comparison against `touches:` — no
  undeclared implementation paths.
* `npm test` when practical, with any timeout or incomplete result reported as
  unverified rather than green.

The CI handoff requires real output for `npm run check:status`, `site:check`,
the workflow YAML parse, and the FS-0059 tests. Local validation never includes
a deployment or a live browser smoke check.

## 9. Explicit Non-Changes

* The canonical source Markdown (`README.md`, `INTEGRATION.md`, and the three
  `docs/*/README.md` indexes) remains unchanged.
* No root Eleventy dependency, second package lockfile, generated `_site/`
  commit, or content-manifest/digest file is added.
* No existing workflow is weakened or replaced; the new Pages workflow is the
  only new workflow file in this package.
* No `ADR-0044` revival, `ADR-0052` authoring, private repository capability
  check, source concealment, or SHA-pinning is added.
* No repository visibility, branch-protection, Pages environment, required
  reviewer, custom-domain, or DNS setting is changed.
* No root README site URL is added before a later human-controlled deployment
  and deep-link smoke check.
* No merge, draft-to-ready transition, direct push to `trunk`, or deployment is
  performed by this plan's implementation agent.

## 10. Readiness Check

* [x] `FS-0059` is human-approved and its interfaces cover the full future
      implementation surface.
* [x] `PLAN-0064` is human-approved with the exact reserved-path touches above.
* [x] Tests exist or are clearly defined — §3 maps each Success Criterion to a
      regression suite.
* [x] The source-to-route mapping and exact output set are explicit.
* [x] The implementation contains no private/curated derivative or digest layer.
* [x] The workflow has a PR artifact path and an exact trunk-only deployment
      path through `github-pages`.
* [ ] Required reviewers on `github-pages` are configured and read back by a
      human before any first deployment; this remains an external launch
      prerequisite, not part of this package.
* [ ] No deployment or issue-closing mutation happens before the draft PR
      readback.

## Declaration

I affirm that this plan reflects the full intended implementation scope for
`FS-0059`; no additional behavior will be introduced; and any deviation,
including a new rendered source, workflow surface, validator rule, or launch
setting, requires revising this plan before coding and repeating the appropriate
human approval.
