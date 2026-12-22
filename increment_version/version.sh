#!/bin/bash
# Determine the next version from git tags and the HEAD commit message.
#
# Environment
#   CONVENTIONAL_COMMITS  'false' to ignore conventional commit prefixes
#   DEFAULT_PATCH         'false' to not release when nothing selects a version
#   TAG                   Explicit tag, overrides everything in the commit message
#                         except Release: none, must not be older than the latest
#                         version
#   PREFIX                Prefix for the generated tag output
set -euo pipefail

types='build|chore|ci|docs|fix|perf|refactor|revert|style|test'
scope='(\([a-zA-Z0-9-]+\))?'
re_major="^(feat|${types})${scope}!:|BREAKING CHANGE:"
re_minor="^feat${scope}:\s"
re_patch="^(${types})${scope}:\s"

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

# True if version $1 is strictly newer than $2
newer() {
  [ "$1" != "$2" ] && [ "$(printf '%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$1" ]
}

# True if conventional commits are enabled and the message matches $1
conventional() {
  [ "${CONVENTIONAL_COMMITS:-true}" != false ] && grep -qP "$1" <<< "$message"
}

message=$(git log -1 --pretty=format:%B HEAD | tr -d '\r')

# Any line after the subject is accepted, not only the last paragraph, because
# GitHub appends Co-authored-by in a separate paragraph for squash merges.
footer_line=$(tail -n +2 <<< "$message" | grep -i '^release:' | tail -n 1 || true)
read -r footer <<< "${footer_line#*:}"

next=
explicit=
if [ "${footer,,}" = none ]; then
  echo "Release: none, not incrementing version or creating a tag"
elif [ -n "${TAG:-}" ]; then
  echo "Using explicit tag ${TAG}"
  tag_version=${TAG#"${PREFIX:-}"}
  tag_version=${tag_version#v}
  if ! [[ "$tag_version" =~ ^(${number}\.${number}\.${number})(-[^+]*)?(\+.*)?$ ]]; then
    echo "Tag ${TAG} is not a version, it can not be compared to the latest version"
    explicit=$current
  elif [ "${BASH_REMATCH[1]}${BASH_REMATCH[5]}" = "$latest" ]; then
    # Falls through to the existing tag, so a different prefix does not create
    # another one
    echo "Tag ${TAG} is the current version, nothing to create"
  elif [ -z "$latest" ] || newer "${BASH_REMATCH[1]}" "$latest"; then
    explicit=$tag_version
  else
    # Also fails for a dry run, which only skips the later steps in action.yml
    echo "::error::Tag ${TAG} is older than the latest version ${latest}"
    exit 1
  fi
elif [ -n "$footer_line" ]; then
  if [[ "$footer" =~ ^v?${number}\.${number}$ ]]; then
    line=${footer#v}
    if [ -n "$latest" ] && [ "$line" = "${major}.${minor}" ]; then
      echo "Release ${line} exists at ${latest}, incrementing patch"
      next="${line}.$((patch + 1))"
    elif [ -z "$latest" ] || newer "$line" "${major}.${minor}"; then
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
elif conventional "$re_major"; then
  next="$((major + 1)).0.0"
elif conventional "$re_minor"; then
  next="${major}.$((minor + 1)).0"
elif conventional "$re_patch"; then
  next="${major}.${minor}.$((patch + 1))"
elif [ "${DEFAULT_PATCH:-true}" != false ]; then
  echo "Nothing in the commit message selects a version, defaulting to patch"
  next="${major}.${minor}.$((patch + 1))"
else
  echo "Nothing in the commit message selects a version, not incrementing"
fi

if [ -n "$explicit" ]; then
  version=$explicit
  tag=$TAG
elif [ -n "$next" ]; then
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

echo "Current version ${current}, new version ${version}, tag ${tag:-(none)}"
{
  echo "current-version=${current}"
  echo "version=${version}"
  echo "tag=${tag}"
} >> "$GITHUB_OUTPUT"
