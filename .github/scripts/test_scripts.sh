#!/usr/bin/env bash
# Tests get_version.sh against a fake `sf`, and record_version.sh against a local origin. Run from the repo root.
set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPTS_DIR/../.." && pwd)"
FAILURES=0

# Writes an sfdx-project.json with core at the given versionNumber, plus any extra alias JSON:
write_project() {
  local aliases="${2:-{\}}"
  jq -n --arg version "$1" --argjson aliases "$aliases" '{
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
print_released_json() {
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

# Records a failure unless get_version.sh picks the expected version-name for run_get_version's arguments:
assert_version() {
  local actual
  actual=$(run_get_version "${@:3}")
  assert_equal "$1" "$2" "$actual"
}

# Records a failure unless the jq filter reads the expected value from the JSON:
assert_json_value() {
  local actual
  actual=$(jq -r "$3" <<< "$4")
  assert_equal "$1" "$2" "$actual"
}

# Runs get_version.sh for package "core" in a fresh directory and prints its version-name, or "error":
run_get_version() {
  local project_version="$1" released_json="$2" input_version="${3:-}" work_dir output
  work_dir=$(mktemp -d)
  output=$(
    cd "$work_dir"
    write_project "$project_version"
    install_fake_sf "$released_json"
    PATH="$work_dir/bin:$PATH" PACKAGE=core INPUT_VERSION="$input_version" GITHUB_OUTPUT="$work_dir/out" \
      bash "$SCRIPTS_DIR/get_version.sh" > /dev/null 2>&1 && sed -n 's/^version-name=//p' "$work_dir/out" || echo error
  )
  rm -rf "$work_dir"
  echo "$output"
}

# Checks version selection across release states:
test_get_version() {
  local released_422 released_two
  released_422=$(print_released_json 4.2.2)
  released_two=$(print_released_json 4.2.9 4.2.10)
  assert_version "unchanged project version gets the next patch" "v4.2.3" 4.2.2.NEXT "$released_422"
  assert_version "manual bump is kept" "v4.3.0" 4.3.0.NEXT "$released_422"
  assert_version "unreleased version is rebuilt" "v4.2.3" 4.2.3.NEXT "$released_422"
  assert_version "stale project version can't reuse a release" "v4.2.3" 4.2.0.NEXT "$released_422"
  assert_version "numeric build component is ignored" "v4.2.3" 4.2.2.1 "$released_422"
  assert_version "releases compare numerically" "v4.2.11" 4.2.2.NEXT "$released_two"
  assert_version "package with no releases uses its version" "v1.0.0" 1.0.0.NEXT '{"result":[]}'
  assert_version "input version wins" "v5.0.0" 4.2.2.NEXT "$released_422" 5.0.0
  assert_version "input version still respects the floor" "v4.2.3" 4.2.2.NEXT "$released_422" 4.1.0
  assert_version "Dev Hub failure fails the step" "error" 4.2.2.NEXT fail
}

# Commits all changes in the current repo:
commit_all() {
  git add --all
  git -c user.name=test -c user.email=test@example.com commit --quiet --message "$1"
}

# Creates a bare origin with core at 4.2.2 on main, and a clone of it in ./clone:
init_origin() {
  git init --quiet --bare origin.git
  git clone --quiet origin.git clone 2> /dev/null
  (
    cd clone
    git checkout --quiet -b main
    write_project 4.2.2.NEXT
    commit_all "Initial"
    git push --quiet origin main
  )
}

# Moves main past the current clone, as other runs would, ending with a later push that raises core to 5.0.0:
advance_main() {
  # Another job records the plugin's version on main after this job's checkout:
  write_project 4.2.2.NEXT '{"plugin@1.0.1-1": "04tPLUGIN"}'
  jq '(.packageDirectories[1].versionNumber) = "1.0.1.NEXT"' sfdx-project.json > tmp.json && mv tmp.json sfdx-project.json
  commit_all "Packaged plugin"
  git push --quiet origin main
  # A later push raises core to 5.0.0 on main before this job records 4.2.3:
  jq '(.packageDirectories[0].versionNumber) = "5.0.0.NEXT"' sfdx-project.json > tmp.json && mv tmp.json sfdx-project.json
  commit_all "Bump core to 5.0.0"
  git push --quiet origin main
}

# Records core version 4.2.3 from the current clone, writing outputs to the given file:
run_record_version() {
  PATH="$REPO_ROOT/node_modules/.bin:$PATH" PACKAGE=core VERSION_NUMBER=4.2.3.NEXT VERSION_NAME=v4.2.3 \
    GITHUB_OUTPUT="$1" bash "$SCRIPTS_DIR/record_version.sh" > /dev/null 2>&1
}

# Records a version after other runs moved main, keeping their changes:
test_record_version() {
  local work_dir built_sha release_sha project_json
  work_dir=$(mktemp -d)
  (
    cd "$work_dir"
    init_origin
    cd clone
    built_sha=$(git rev-parse HEAD)
    advance_main
    git reset --quiet --hard "$built_sha"
    # This job's `sf package version create` added its alias to the packaged commit's sfdx-project.json:
    write_project 4.2.3.NEXT '{"core@4.2.3-1": "04tCORE"}'
    run_record_version "$work_dir/out"
    project_json=$(git --git-dir=../origin.git show main:sfdx-project.json)
    release_sha=$(sed -n 's/^release-sha=//p' "$work_dir/out")
    assert_json_value "later push's higher core version kept" "5.0.0.NEXT" '.packageDirectories[0].versionNumber' "$project_json"
    assert_json_value "core alias recorded" "04tCORE" '.packageAliases["core@4.2.3-1"]' "$project_json"
    assert_json_value "plugin version kept" "1.0.1.NEXT" '.packageDirectories[1].versionNumber' "$project_json"
    assert_json_value "plugin alias kept" "04tPLUGIN" '.packageAliases["plugin@1.0.1-1"]' "$project_json"
    assert_equal "tag falls back to the packaged commit when main moved" "$built_sha" "$release_sha"
    exit "$FAILURES"
  ) || FAILURES=$((FAILURES + $?))
  rm -rf "$work_dir"
}

# Records a version when main hasn't moved since the packaged commit:
test_record_version_on_unmoved_main() {
  local work_dir project_json main_sha release_sha
  work_dir=$(mktemp -d)
  (
    cd "$work_dir"
    init_origin
    cd clone
    write_project 4.2.3.NEXT '{"core@4.2.3-1": "04tCORE"}'
    run_record_version "$work_dir/out"
    project_json=$(git --git-dir=../origin.git show main:sfdx-project.json)
    main_sha=$(git --git-dir=../origin.git rev-parse main)
    release_sha=$(sed -n 's/^release-sha=//p' "$work_dir/out")
    assert_json_value "core version recorded" "4.2.3.NEXT" '.packageDirectories[0].versionNumber' "$project_json"
    assert_equal "tag is the version commit" "$main_sha" "$release_sha"
    exit "$FAILURES"
  ) || FAILURES=$((FAILURES + $?))
  rm -rf "$work_dir"
}

test_get_version
test_record_version
test_record_version_on_unmoved_main
if [[ "$FAILURES" -gt 0 ]]; then
  echo "$FAILURES failure(s)"
  exit 1
else
  echo "All script tests passed"
fi
