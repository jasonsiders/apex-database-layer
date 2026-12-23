#!/usr/bin/env bash
# Commits the packaged version and the aliases `sf package version create` added to sfdx-project.json, on top of the
# latest main. The commit is rebuilt from scratch on each attempt, so jobs packaging other versions in parallel can't
# make it conflict; only the push is retried.
# Run it on the packaged commit, before anything else commits. Env: PACKAGE, VERSION_NUMBER, VERSION_NAME, GITHUB_OUTPUT.
# Output: release-sha, the commit to tag: the version commit if it sits directly on the packaged commit, else that commit.
set -euo pipefail
shopt -s inherit_errexit

MAX_ATTEMPTS=5
BUILT_SHA=$(git rev-parse HEAD)

# Prints the package aliases that this run added to the packaged commit's sfdx-project.json:
read_new_aliases() {
  local built_project
  built_project=$(git show "${BUILT_SHA}:sfdx-project.json")
  jq --argjson built_project "$built_project" \
    '.packageAliases | with_entries(select($built_project.packageAliases[.key] == null))' sfdx-project.json
}

# Writes this run's version and the given aliases into the checked-out sfdx-project.json. Keeps a higher version that a
# later push set on main, so that push's own run still packages it:
apply_version() {
  jq --arg package "$PACKAGE" --arg number "$VERSION_NUMBER" --arg name "$VERSION_NAME" --argjson aliases "$1" \
    'def parts: split(".")[:3] | map(tonumber);
    (.packageDirectories[] | select(.package == $package)) |=
      if ($number | parts) >= (.versionNumber | parts) then .versionNumber = $number | .versionName = $name else . end |
      .packageAliases += $aliases' sfdx-project.json > sfdx-project.json.tmp
  mv sfdx-project.json.tmp sfdx-project.json
  npx prettier --write sfdx-project.json
}

# Resets to the latest main and commits this run's version on it:
rebuild_version_commit() {
  git fetch --depth=1 origin main
  git reset --hard FETCH_HEAD
  apply_version "$1"
  git commit --all --message "Packaged $PACKAGE version $VERSION_NAME"
}

# Rebuilds the version commit and pushes it; each push that fails because main moved waits longer than the last:
attempt_push() {
  ATTEMPT=$((ATTEMPT + 1))
  rebuild_version_commit "$NEW_ALIASES"
  if git push origin HEAD:main; then
    PUSHED=true
  else
    echo "main moved during attempt $ATTEMPT of $MAX_ATTEMPTS; retrying"
    sleep $((ATTEMPT * 5))
  fi
}

# Prints the commit to tag: the version commit when nothing landed between it and the packaged commit:
pick_release_sha() {
  local parent
  parent=$(git rev-parse HEAD^)
  if [[ "$parent" == "$BUILT_SHA" ]]; then
    git rev-parse HEAD
  else
    echo "$BUILT_SHA"
  fi
}

NEW_ALIASES=$(read_new_aliases)
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
PUSHED=false
ATTEMPT=0
while [[ "$PUSHED" == false && "$ATTEMPT" -lt "$MAX_ATTEMPTS" ]]; do
  attempt_push
done
if [[ "$PUSHED" == true ]]; then
  RELEASE_SHA=$(pick_release_sha)
  echo "release-sha=$RELEASE_SHA" >> "$GITHUB_OUTPUT"
else
  echo "::error::Couldn't push the version commit for $PACKAGE $VERSION_NAME after $MAX_ATTEMPTS attempts"
  exit 1
fi
