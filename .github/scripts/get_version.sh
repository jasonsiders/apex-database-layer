#!/usr/bin/env bash
# Picks the version to package: the requested version (INPUT_VERSION, else sfdx-project.json's), raised to at least one
# patch above the package's latest released version. Each release records its version in sfdx-project.json, so an
# ordinary push gets the next patch, and a push that sets a higher version in sfdx-project.json keeps it.
# Env: PACKAGE (required), INPUT_VERSION (optional #.#.#), GITHUB_OUTPUT (file the outputs are appended to).
set -euo pipefail
# Functions run in $(...) subshells; without this, a failed command inside one wouldn't stop the script:
shopt -s inherit_errexit

# Prints the package's #.#.# version from sfdx-project.json, without the build component (NEXT or a number):
read_project_version() {
  jq -r --arg package "$PACKAGE" \
    '.packageDirectories[] | select(.package == $package) | .versionNumber | split(".")[:3] | join(".")' \
    sfdx-project.json
}

# Increments the patch number of a #.#.# version:
bump_patch() {
  local major minor patch
  IFS=. read -r major minor patch <<< "$1"
  echo "${major}.${minor}.$((patch + 1))"
}

# Prints the higher of two #.#.# versions:
pick_higher_version() {
  printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1
}

# Prints the highest released version in the Dev Hub; nothing for a package with none:
fetch_latest_released_version() {
  local package_id
  package_id=$(jq -r --arg package "$PACKAGE" '.packageAliases[$package] // empty' sfdx-project.json)
  if [[ -n "$package_id" ]]; then
    sf package version list --packages "$package_id" --released --json | \
      jq -r '[.result[]?] | sort_by(.MajorVersion, .MinorVersion, .PatchVersion) | last // empty |
        "\(.MajorVersion).\(.MinorVersion).\(.PatchVersion)"'
  fi
}

# Prints the requested version, raised to one patch above the latest release:
pick_version() {
  local latest_release floor
  latest_release=$(fetch_latest_released_version)
  if [[ -n "$latest_release" ]]; then
    floor=$(bump_patch "$latest_release")
    echo "Requested $1; latest released $latest_release" >&2
    pick_higher_version "$1" "$floor"
  else
    echo "Requested $1; no released versions" >&2
    echo "$1"
  fi
}

PROJECT_VERSION=$(read_project_version)
REQUESTED_VERSION="${INPUT_VERSION:-$PROJECT_VERSION}"
VERSION=$(pick_version "$REQUESTED_VERSION")
echo "Using version $VERSION"
{
  echo "version-number=${VERSION}.NEXT"
  echo "version-name=v${VERSION}"
} >> "$GITHUB_OUTPUT"
