#!/usr/bin/env bash
# After a successful upload in the TestFlight workflow: puts the new receipt on release/build-N
# (on top of the version bump when there was one) and pushes it, ready for the record pull request.
# Writes receipt=<path> and build=<N> to $GITHUB_OUTPUT first, so the receipt is kept even if the
# push fails.
set -euo pipefail

ROOT="${MEADOW_REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
cd "$ROOT"

receipt="$(git ls-files --others --exclude-standard -- 'docs/release/receipts/*.json')"
[ -n "$receipt" ] && [ "$(printf '%s\n' "$receipt" | wc -l | tr -d ' ')" = 1 ] \
  || { echo "record-branch: STOP: expected one new receipt, found: ${receipt:-none}" >&2; exit 1; }
build="$(basename "$receipt" .json)"
build="${build##*-}"
branch="release/build-$build"
[ -z "${GITHUB_OUTPUT:-}" ] || printf 'receipt=%s\nbuild=%s\n' "$receipt" "$build" >> "$GITHUB_OUTPUT"

if git show-ref --verify --quiet "refs/heads/$branch"; then
  git checkout --quiet "$branch"
else
  git checkout --quiet -b "$branch"
fi
git add -- "$receipt"
git commit --quiet -m "chore(release): record build $build"
git push --quiet origin "$branch"
printf 'record-branch: pushed %s.\n' "$branch"
