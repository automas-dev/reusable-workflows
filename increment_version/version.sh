#!/bin/bash
# Determine the next version from git tags and the HEAD commit message.
#
# Environment
#   CONVENTIONAL_COMMITS  'false' to ignore conventional commit prefixes
#   DEFAULT_PATCH         'false' to not release when nothing selects a version
#   TAG                   Explicit tag, overrides the generated tag output, must not
#                         be older than the latest version
#                         (ignored with Release: none)
#   PREFIX                Prefix for the generated tag output
set -euo pipefail

types='build|chore|ci|docs|fix|perf|refactor|revert|style|test'
scope='(\([a-zA-Z0-9-]+\))?'
re_major="^(feat|${types})${scope}!:.*|BREAKING CHANGE:"
re_minor="^feat${scope}:\s.*"
re_patch="^(${types})${scope}:\s.*"

number='(0|[1-9][0-9]*)'

git fetch --quiet --force origin 'refs/tags/*:refs/tags/*'

# Newest release version without the v prefix
latest=$(git tag -l | sed -nE "s/^v?(${number}\.${number}\.${number})$/\1/p" | sort -V | tail -n 1)
current=${latest:-0.0.0}
IFS=. read -r major minor patch <<< "$current"

# Print the existing tag for the current version, if any
current_tag() {
  local candidate
  for candidate in "${PREFIX:-}${current}" "v${current}" "$current"; do
    if git show-ref --quiet --verify "refs/tags/${candidate}"; then
      echo "$candidate"
      return
    fi
  done
}

message=$(git log -1 --pretty=format:%B HEAD | tr -d '\r')

# Any line after the subject is accepted, not only the last paragraph, because
# GitHub appends Co-authored-by in a separate paragraph for squash merges.
footer=$(tail -n +2 <<< "$message" | sed -nE 's/^release:[[:space:]]*(.*[^[:space:]])?[[:space:]]*$/\1/Ip' | tail -n 1)
has_footer=$(tail -n +2 <<< "$message" | grep -ci '^release:' || true)

next=
if [ "$has_footer" -gt 0 ]; then
  if [ "${footer,,}" = none ]; then
    echo "Release: none, not incrementing version or creating a tag"
    TAG=
  elif [[ "$footer" =~ ^v?${number}\.${number}$ ]]; then
    new_major=${BASH_REMATCH[1]}
    new_minor=${BASH_REMATCH[2]}
    line="${new_major}.${new_minor}"
    if [ -n "$latest" ] && [ "$line" = "${major}.${minor}" ]; then
      echo "Release ${line} exists at ${latest}, incrementing patch"
      next="${line}.$((patch + 1))"
    elif [ -z "$latest" ] || ((new_major > major || (new_major == major && new_minor > minor))); then
      echo "Release ${line} is new"
      next="${line}.0"
    else
      echo "::error::Release ${line} is older than the latest version ${latest}"
      exit 1
    fi
  else
    echo "::error::Invalid Release footer '${footer}', expected <major>.<minor> or none"
    exit 1
  fi
else
  increment=
  if [ "${CONVENTIONAL_COMMITS:-true}" != false ]; then
    if grep -qP "$re_major" <<< "$message"; then
      increment='major'
    elif grep -qP "$re_minor" <<< "$message"; then
      increment='minor'
    elif grep -qP "$re_patch" <<< "$message"; then
      increment='patch'
    fi
  fi
  if [ -z "$increment" ] && [ "${DEFAULT_PATCH:-true}" != false ]; then
    echo "Nothing in the commit message selects a version, defaulting to patch"
    increment='patch'
  fi

  case "$increment" in
    major) next="$((major + 1)).0.0" ;;
    minor) next="${major}.$((minor + 1)).0" ;;
    patch) next="${major}.${minor}.$((patch + 1))" ;;
    *) echo "Nothing in the commit message selects a version, not incrementing" ;;
  esac
fi

if [ -n "$next" ]; then
  default_branch=$(git ls-remote --symref origin HEAD | sed -nE 's|^ref: refs/heads/(.*)\tHEAD$|\1|p')
  if [ "${GITHUB_REF:-}" != "refs/heads/${default_branch}" ]; then
    # Semver does not allow leading zeros in numeric pre-release identifiers
    next="${next}-pre.$(git rev-parse --short HEAD | sed 's/^0*//')"
  fi
  version=$next
  tag="${PREFIX:-}${next}"
else
  # No release, use the tag that already exists for the current version (if any)
  version=$current
  tag=$(current_tag)
fi

if [ -n "${TAG:-}" ]; then
  echo "Overriding version tag with ${TAG}"
  tag=$TAG
  # Tags that are not a version can not be compared
  tag_version=${TAG#"${PREFIX:-}"}
  if [ -n "$latest" ] && [[ "$tag_version" =~ ^v?${number}\.${number}\.${number}(-.*)?$ ]]; then
    tag_major=${BASH_REMATCH[1]}
    tag_minor=${BASH_REMATCH[2]}
    tag_patch=${BASH_REMATCH[3]}
    if [ "${tag_major}.${tag_minor}.${tag_patch}" = "$latest" ] && [ -z "${BASH_REMATCH[4]}" ]; then
      # Use the existing tag so a different prefix does not create another one
      tag=$(current_tag)
      echo "Tag ${TAG} is the current version, nothing to create"
    elif ! ((tag_major > major || (tag_major == major && (tag_minor > minor || (tag_minor == minor && tag_patch > patch))))); then
      echo "::error::Tag ${TAG} is older than the latest version ${latest}"
      exit 1
    fi
  fi
fi

echo "Current version ${current}, new version ${version}, tag ${tag:-(none)}"
{
  echo "current-version=${current}"
  echo "version=${version}"
  echo "tag=${tag}"
} >> "$GITHUB_OUTPUT"
