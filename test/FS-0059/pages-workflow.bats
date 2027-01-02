#!/usr/bin/env bats
# FS-0059 (SC-6, SC-8) — the Pages workflow's shape and the repository gates
# that must hold for the package to be publishable. The workflow is parsed as
# YAML rather than pattern-grepped, so a reordering or a moved step does not
# produce a false pass.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd -P)"
  WORKFLOW="$REPO_ROOT/.github/workflows/pages.yml"
}

@test "test_sc_6__pull_requests_upload_and_only_trunk_deploys" {
  [ -f "$WORKFLOW" ]

  run python3 - "$WORKFLOW" <<'PY'
import sys

import yaml

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
doc = yaml.safe_load(text)

# PyYAML implements YAML 1.1, where an unquoted `on` key is the boolean True.
triggers = doc.get("on", doc.get(True))
assert isinstance(triggers, dict), f"workflow triggers are not a mapping: {triggers!r}"
assert "pull_request_target" not in triggers, "pull_request_target is forbidden (secret exposure)"
assert "pull_request" in triggers, "pull requests must build the site"
assert triggers["push"]["branches"] == ["trunk"], (
    f"push trigger must be trunk only: {triggers['push']!r}"
)

assert doc["permissions"]["contents"] == "read", "top-level token must be read-only"
assert "secrets." not in text, "the workflow must not reference repository secrets"


def find_step(steps, uses=None, run_contains=None):
    for step in steps:
        if uses and str(step.get("uses", "")).startswith(uses):
            return step
        if run_contains and run_contains in str(step.get("run", "")):
            return step
    raise AssertionError(f"missing step: uses={uses!r} run_contains={run_contains!r}")


jobs = doc["jobs"]
build = jobs["build"]
assert "environment" not in build, "the build job must not require a protected environment"
build_steps = build["steps"]

node_step = find_step(build_steps, uses="actions/setup-node")
assert str(node_step["with"]["node-version"]) == "24", node_step["with"]

find_step(build_steps, run_contains="npm --prefix site ci")
find_step(build_steps, run_contains="npm run site:check")

upload = find_step(build_steps, uses="actions/upload-pages-artifact")
assert upload["with"]["path"] == "site/_site", upload["with"]

deploy = jobs["deploy"]
assert deploy["needs"] == "build", deploy.get("needs")
assert deploy["environment"]["name"] == "github-pages", deploy.get("environment")
condition = str(deploy["if"])
assert "github.event_name == 'push'" in condition, condition
assert "github.ref == 'refs/heads/trunk'" in condition, condition
find_step(deploy["steps"], uses="actions/deploy-pages")
assert deploy["permissions"]["pages"] == "write", deploy["permissions"]
assert deploy["permissions"]["id-token"] == "write", deploy["permissions"]
assert "contents" not in deploy["permissions"] or deploy["permissions"]["contents"] == "read"

print("workflow shape ok")
PY
  [ "$status" -eq 0 ]
  [[ "$output" == *"workflow shape ok"* ]]
}

@test "test_sc_8__repository_and_workflow_gates_pass" {
  # The workflow parses as YAML (the same check CI runs, plus its shape above).
  run python3 -c "import yaml,sys; yaml.safe_load(open(sys.argv[1], encoding='utf-8'))" "$WORKFLOW"
  [ "$status" -eq 0 ]

  # FS/PLAN are approved symmetrically and the governed indexes list them.
  run grep -c '^status: approved' "$REPO_ROOT/docs/specifications/FS-0059-public-github-pages-project-website.md"
  [ "$status" -eq 0 ]
  [ "$output" -eq 1 ]
  run grep -c '^status: approved' "$REPO_ROOT/docs/change-plans/PLAN-0064-implement-fs-0059-public-github-pages-project-website.md"
  [ "$status" -eq 0 ]
  [ "$output" -eq 1 ]

  run bash -c "cd '$REPO_ROOT' && bash scripts/check-status.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"All status checks passed."* ]]
}
