#!/bin/bash
# Tests for version.sh using temporary git repos
set -euo pipefail

script="$(cd "$(dirname "$0")" && pwd)/version.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
failed=0

# check <expected "version tag" or error> <existing tags> <message> [VAR=value...]
check() {
  local expected=$1 tags=$2 message=$3 actual
  shift 3
  rm -rf "$tmp/origin" "$tmp/clone" "$tmp/output"
  git init -q -b main "$tmp/origin"
  git -C "$tmp/origin" commit -q --allow-empty -m init
  for t in $tags; do git -C "$tmp/origin" tag "$t"; done
  git -C "$tmp/origin" commit -q --allow-empty -m "$(printf '%b' "$message")"
  git clone -q --depth 1 "file://$tmp/origin" "$tmp/clone"
  if (cd "$tmp/clone" && env GITHUB_REF=refs/heads/main PREFIX=v TAG= \
    GITHUB_OUTPUT="$tmp/output" "$@" "$script") > "$tmp/log" 2>&1; then
    actual="$(sed -n 's/^version=//p' "$tmp/output") $(sed -n 's/^tag=//p' "$tmp/output")"
    actual=$(sed -E 's/pre\.[0-9a-f]+/pre.SHA/g' <<< "$actual")
  elif grep -q '^::error::' "$tmp/log"; then
    actual=error
  else
    actual="crash: $(cat "$tmp/log")"
  fi
  if [ "$actual" = "$expected" ]; then
    echo "ok   $message $*"
  else
    echo "FAIL $message $*: expected '$expected', got '$actual'"
    failed=1
  fi
}

tags='0.1.9 0.1.10 1.0.6 v1.1.2 v1.1.12 v1 v1.1 v9.0.0-pre.abc'

# Release footer
check '1.1.13 v1.1.13' "$tags" 'Msg\n\nRelease: 1.1'
check 'error' "$tags" 'Msg\n\nRelease: 1.0'
check 'error' "$tags" 'Msg\n\nRelease: 0.1'
check '1.2.0 v1.2.0' "$tags" 'fix!: Msg\n\nRelease: 1.2'
check '2.0.0 v2.0.0' "$tags" 'Msg\n\nrelease: v2.0'
check '1.10.0 v1.10.0' "$tags" 'Msg\n\nRelease: 1.10'
check 'error' "$tags" 'Msg\n\nRelease: 0.2'
check 'error' "$tags" 'Msg\n\nRelease: 1.2.3'
check 'error' "$tags" 'Msg\n\nRelease:'
check '1.2.0 v1.2.0' "$tags" 'Msg\r\n\r\nRelease: 1.2 \r\n\r\n---------\r\n\r\nCo-authored-by: A <a@example.com>'
check '1.2.0 v1.2.0' "$tags" 'Msg\n\nRelease: 1.2' CONVENTIONAL_COMMITS=false
check '1.2.0-pre.SHA v1.2.0-pre.SHA' "$tags" 'Msg\n\nRelease: 1.2' GITHUB_REF=refs/heads/dev
check '0.0.0 v0.0.0' '' 'Msg\n\nRelease: 0.0'
check '1.3.1 v1.3.1' 'v1.2.0 v1.3.0' 'Msg\n\nRelease: 1.3'
check 'error' 'v1.2.0 v1.3.0' 'Msg\n\nRelease: 1.2'

# No release
check '1.1.12 v1.1.12' "$tags" 'feat: Msg\n\nRelease: none'
check '1.1.12 v1.1.12' "$tags" 'fix: Msg\n\nRelease: none'
check '1.1.12 v1.1.12' "$tags" 'feat!: Msg\n\nBREAKING CHANGE: it broke\n\nRelease: none'
check '1.1.12 v1.1.12' "$tags" 'Msg\n\nRelease: none' TAG=v3.0.0
check '1.1.12 v1.1.12' "$tags" 'feat: Msg\n\nRelease: none' PREFIX=
check '1.1.12 v1.1.12' "$tags" 'Msg\n\nRelease: none' GITHUB_REF=refs/heads/dev
check '0.0.0 ' '' 'Msg\n\nRelease: none'

# Conventional commits
check '2.0.0 v2.0.0' "$tags" 'feat(api)!: Msg'
check '2.0.0 v2.0.0' "$tags" 'fix: Msg\n\nBREAKING CHANGE: it broke'
check '1.2.0 v1.2.0' "$tags" 'feat: Msg'
check '1.1.13 v1.1.13' "$tags" 'fix: Msg'
check '1.1.13 v1.1.13' "$tags" 'feat: Msg' CONVENTIONAL_COMMITS=false DEFAULT_PATCH=true
check '1.1.12 v1.1.12' "$tags" 'feat: Msg' CONVENTIONAL_COMMITS=false

# Default
check '1.1.12 v1.1.12' "$tags" 'Msg'
check '1.1.12 v1.1.12' "$tags" 'Msg' DEFAULT_PATCH=false
check '1.1.13 v1.1.13' "$tags" 'Msg' DEFAULT_PATCH=true
check '0.0.0 ' '' 'Msg'
check '0.0.1 v0.0.1' '' 'Msg' DEFAULT_PATCH=true
check '1.2.0 v1.2.0' "$tags" 'feat: Msg' DEFAULT_PATCH=true
check '1.1.12 v1.1.12' "$tags" 'feat: Msg\n\nRelease: none' DEFAULT_PATCH=true
check '1.1.12 custom' "$tags" 'Msg' TAG=custom

# Explicit tag
check '1.1.13 v1.1.13' "$tags" 'Msg' TAG=v1.1.13
check '1.10.0 1.10.0' "$tags" 'Msg' TAG=1.10.0
check '2.0.0 v2.0.0' "$tags" 'Msg' TAG=v2.0.0
check '1.2.0 app-1.2.0' "$tags" 'Msg' TAG=app-1.2.0 PREFIX=app-
check '1.1.13-pre.SHA v1.1.13-pre.SHA' "$tags" 'Msg' TAG=v1.1.13-pre.abc
check '1.1.12 v1.1.12' "$tags" 'Msg' TAG=v1.1.12
check '1.1.12 v1.1.12' "$tags" 'Msg' TAG=1.1.12
check 'error' "$tags" 'Msg' TAG=v1.1.12-pre.abc
check 'error' "$tags" 'Msg' TAG=v1.1.3
check 'error' "$tags" 'Msg' TAG=v1.0.99
check 'error' "$tags" 'Msg' TAG=v0.9.0
check 'error' "$tags" 'Msg' TAG=v1.0.0+build1
check '0.0.0 v0.0.0' '' 'Msg' TAG=v0.0.0

# Explicit tag overrides the commit message, except Release: none
check '1.2.0 v1.2.0' "$tags" 'feat!: Msg\n\nRelease: 3.0' TAG=v1.2.0
check '1.2.0 v1.2.0' "$tags" 'Msg\n\nRelease: 1.0' TAG=v1.2.0
check '1.2.0 v1.2.0' "$tags" 'Msg\n\nRelease: invalid' TAG=v1.2.0
check '1.1.12 v1.1.12' "$tags" 'feat: Msg\n\nRelease: 1.2' TAG=v1.1.12
check 'error' "$tags" 'feat: Msg' TAG=v1.0.0
check 'error' "$tags" 'Msg\n\nRelease: 1.2' TAG=v1.0.0
check '1.1.12 v1.1.12' "$tags" 'Msg\n\nRelease: none' TAG=v1.0.0

# The increment step must always run, so a dry run fails for an older tag
step=$(sed -n '/name: Get next version/,/name: Create Version Tag/p' "$(dirname "$script")/action.yml")
if grep -q 'version\.sh' <<< "$step" && ! grep -qE '^ +if:|dry-run' <<< "$step"; then
  echo "ok   increment step does not depend on dry-run"
else
  echo "FAIL increment step depends on dry-run"
  failed=1
fi

exit "$failed"
