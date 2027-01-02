# Shared helpers for the FS-0059 project-site suites.
#
# The site build needs the site-scoped dependency tree. `npm run validate` is
# deliberately hermetic (scripts/run-validation.sh exports npm_config_offline
# with an empty cache), so a suite running inside it must never fetch. These
# helpers make that explicit: with the dependencies already installed the
# suites run normally; without them, an offline run skips with an actionable
# message instead of failing on a network call the contract forbids.

site_repo_root() {
  (cd "$BATS_TEST_DIRNAME/../.." && pwd -P)
}

site_deps_installed() {
  [ -x "$(site_repo_root)/site/node_modules/.bin/eleventy" ]
}

site_npm_offline() {
  case "$(printf '%s' "${npm_config_offline:-}" | tr '[:upper:]' '[:lower:]')" in
    true | 1 | yes) return 0 ;;
  esac
  return 1
}

require_site_deps() {
  site_deps_installed && return 0
  if site_npm_offline; then
    skip "project-site dependencies are not installed and npm is offline (hermetic validation run); run: npm --prefix site ci --ignore-scripts"
  fi
  npm --prefix site ci --ignore-scripts >/dev/null
  site_deps_installed || skip "project-site dependencies could not be installed from site/package-lock.json"
}
