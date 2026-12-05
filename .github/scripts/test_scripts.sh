#!/usr/bin/env bash
# Tests get_version.sh against a fake `sf`, and record_version.sh against a local origin. Run from the repo root.
set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPTS_DIR/../.." && pwd)"
FAILURES=0

# Writes an sfdx-project.json with one package at the given versionNumber, plus any extra alias JSON:
write_project() {
  local aliases="${3:-{\}}"
  jq -n --arg version "$1" --arg pkg "$2" --argjson aliases "$aliases" '{
    packageDirectories: [
      {path: "src/core", package: "core", versionNumber: $version, versionName: "v0"},
      {path: "src/plugin", package: "plugin", versionNumber: "1.0.0.NEXT", versionName: "v1.0.0"}
    ],
    packageAliases: ({core: "0HoCORE", plugin: "0HoPLUGIN"} + $aliases)
  }' > sfdx-project.json
}

# Installs a fake `sf` that lists the given released versions, or fails when given "fail":
install_fake_sf() {
  mkdir -p bin
  if [[ "$1" == "fail" ]]; then
    printf '#!/usr/bin/env bash\nexit 1\n' > bin/sf
  else
    printf '#!/usr/bin/env bash\necho %q\n' "$1" > bin/sf
  fi
  chmod +x bin/sf
}

# Prints a fake `sf package version list` result for the given #.#.# versions:
released_json() {
  printf '%s\n' "$@" | jq -R 'split(".") | map(tonumber) | {MajorVersion: .[0], MinorVersion: .[1], PatchVersion: .[2]}' |
    jq -cs '{result: .}'
}

# Records a failure unless the actual value equals the expected one:
assert_equal() {
  if [[ "$2" != "$3" ]]; then
    echo "FAIL: $1: expected '$2', got '$3'"
    FAILURES=$((FAILURES + 1))
  else
    echo "ok: $1"
  fi
}

# Runs get_version.sh for package "core" in a fresh directory and prints its version-name, or "error":
run_get_version() {
  local project_version="$1" released="$2" input="${3:-}" work output
  work=$(mktemp -d)
  output=$(
    cd "$work"
    write_project "$project_version" core
    install_fake_sf "$released"
    PATH="$work/bin:$PATH" PACKAGE=core INPUT_VERSION="$input" GITHUB_OUTPUT="$work/out" \
      bash "$SCRIPTS_DIR/get_version.sh" > /dev/null 2>&1 && sed -n 's/^version-name=//p' "$work/out" || echo error
  )
  rm -rf "$work"
  echo "$output"
}

# Checks version selection across release states:
test_get_version() {
  local released_422 released_two
  released_422=$(released_json 4.2.2)
  released_two=$(released_json 4.2.9 4.2.10)
  assert_equal "unchanged project version gets the next patch" "v4.2.3" "$(run_get_version 4.2.2.NEXT "$released_422")"
  assert_equal "manual bump is kept" "v4.3.0" "$(run_get_version 4.3.0.NEXT "$released_422")"
  assert_equal "unreleased version is rebuilt" "v4.2.3" "$(run_get_version 4.2.3.NEXT "$released_422")"
  assert_equal "stale project version can't reuse a release" "v4.2.3" "$(run_get_version 4.2.0.NEXT "$released_422")"
  assert_equal "numeric build component is ignored" "v4.2.3" "$(run_get_version 4.2.2.1 "$released_422")"
  assert_equal "releases compare numerically" "v4.2.11" "$(run_get_version 4.2.2.NEXT "$released_two")"
  assert_equal "package with no releases uses its version" "v1.0.0" "$(run_get_version 1.0.0.NEXT '{"result":[]}')"
  assert_equal "input version wins" "v5.0.0" "$(run_get_version 4.2.2.NEXT "$released_422" 5.0.0)"
  assert_equal "input version still respects the floor" "v4.2.3" "$(run_get_version 4.2.2.NEXT "$released_422" 4.1.0)"
  assert_equal "Dev Hub failure fails the step" "error" "$(run_get_version 4.2.2.NEXT fail)"
}

# Commits all changes in the current repo:
commit_all() {
  git add --all
  git -c user.name=test -c user.email=test@example.com commit --quiet --message "$1"
}

# Records a version after other runs moved main, keeping their changes:
test_record_version() {
  local work built release_sha project
  work=$(mktemp -d)
  (
    cd "$work"
    git init --quiet --bare origin.git
    git clone --quiet origin.git clone 2> /dev/null
    cd clone
    git checkout --quiet -b main
    write_project 4.2.2.NEXT core
    commit_all "Initial"
    git push --quiet origin main
    built=$(git rev-parse HEAD)
    # Another job records the plugin's version on main after this job's checkout:
    write_project 4.2.2.NEXT core '{"plugin@1.0.1-1": "04tPLUGIN"}'
    jq '(.packageDirectories[1].versionNumber) = "1.0.1.NEXT"' sfdx-project.json > tmp.json && mv tmp.json sfdx-project.json
    commit_all "Packaged plugin"
    git push --quiet origin main
    # A later push raises core to 5.0.0 on main before this job records 4.2.3:
    jq '(.packageDirectories[0].versionNumber) = "5.0.0.NEXT"' sfdx-project.json > tmp.json && mv tmp.json sfdx-project.json
    commit_all "Bump core to 5.0.0"
    git push --quiet origin main
    git reset --quiet --hard "$built"
    # This job's `sf package version create` added its alias to the packaged commit's sfdx-project.json:
    write_project 4.2.3.NEXT core '{"core@4.2.3-1": "04tCORE"}'
    PATH="$REPO_ROOT/node_modules/.bin:$PATH" PACKAGE=core VERSION_NUMBER=4.2.3.NEXT VERSION_NAME=v4.2.3 \
      GITHUB_OUTPUT="$work/out" bash "$SCRIPTS_DIR/record_version.sh" > /dev/null 2>&1
    project=$(git --git-dir=../origin.git show main:sfdx-project.json)
    release_sha=$(sed -n 's/^release-sha=//p' "$work/out")
    assert_equal "later push's higher core version kept" "5.0.0.NEXT" "$(jq -r '.packageDirectories[0].versionNumber' <<< "$project")"
    assert_equal "core alias recorded" "04tCORE" "$(jq -r '.packageAliases["core@4.2.3-1"]' <<< "$project")"
    assert_equal "plugin version kept" "1.0.1.NEXT" "$(jq -r '.packageDirectories[1].versionNumber' <<< "$project")"
    assert_equal "plugin alias kept" "04tPLUGIN" "$(jq -r '.packageAliases["plugin@1.0.1-1"]' <<< "$project")"
    assert_equal "tag falls back to the packaged commit when main moved" "$built" "$release_sha"
    exit "$FAILURES"
  ) || FAILURES=$((FAILURES + $?))
  rm -rf "$work"
}

# Records a version when main hasn't moved since the packaged commit:
test_record_version_on_unmoved_main() {
  local work
  work=$(mktemp -d)
  (
    cd "$work"
    git init --quiet --bare origin.git
    git clone --quiet origin.git clone 2> /dev/null
    cd clone
    git checkout --quiet -b main
    write_project 4.2.2.NEXT core
    commit_all "Initial"
    git push --quiet origin main
    write_project 4.2.3.NEXT core '{"core@4.2.3-1": "04tCORE"}'
    PATH="$REPO_ROOT/node_modules/.bin:$PATH" PACKAGE=core VERSION_NUMBER=4.2.3.NEXT VERSION_NAME=v4.2.3 \
      GITHUB_OUTPUT="$work/out" bash "$SCRIPTS_DIR/record_version.sh" > /dev/null 2>&1
    project=$(git --git-dir=../origin.git show main:sfdx-project.json)
    main_sha=$(git --git-dir=../origin.git rev-parse main)
    assert_equal "core version recorded" "4.2.3.NEXT" "$(jq -r '.packageDirectories[0].versionNumber' <<< "$project")"
    assert_equal "tag is the version commit" "$main_sha" "$(sed -n 's/^release-sha=//p' "$work/out")"
    exit "$FAILURES"
  ) || FAILURES=$((FAILURES + $?))
  rm -rf "$work"
}

test_get_version
test_record_version
test_record_version_on_unmoved_main
if [[ "$FAILURES" -gt 0 ]]; then
  echo "$FAILURES failure(s)"
  exit 1
fi
echo "All script tests passed"
