#!/usr/bin/env bash
# Decides whether the TestFlight workflow should ship the checked-out commit, and writes
# upload=true or upload=false to $GITHUB_OUTPUT. Needs full history, tags and gh.
# It ships only the head of main whose Verify check passed, and only when something other
# than a build record changed since the last uploaded build.
#
# Usage: MEADOW_EXPECTED_SHA=<sha> scripts/release/gate.sh
set -euo pipefail

ROOT="${MEADOW_REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
REPO="${MEADOW_GITHUB_REPO:-dgmolla/meeto}"
SHA="${MEADOW_EXPECTED_SHA:?MEADOW_EXPECTED_SHA is the commit this run is for}"
PBXPROJ="App/Meadow.xcodeproj/project.pbxproj"

answer() { # true|false reason
  printf 'gate: upload=%s: %s\n' "$1" "$2"
  [ -z "${GITHUB_OUTPUT:-}" ] || printf 'upload=%s\n' "$1" >> "$GITHUB_OUTPUT"
  exit 0
}

cd "$ROOT"
git fetch --quiet --tags origin main
[ "$SHA" = "$(git rev-parse origin/main)" ] || answer false "$SHA is no longer the head of main; the newer commit has its own run."
[ "$SHA" = "$(git rev-parse HEAD)" ] || answer false "the checkout is not $SHA."

verify="$(gh api "repos/$REPO/commits/$SHA/check-runs?per_page=100&check_name=Verify" \
  --jq '[.check_runs[] | select(.app.slug == "github-actions") | .conclusion // "pending"] | unique | join(",")')"
[ "$verify" = success ] || answer false "the Verify check on $SHA is '${verify:-missing}', not success."

# The highest build number with a tag is the last upload. Its tag sits on a local version bump
# when the upload had to raise the number, and that commit's parent is what main held.
last="$(git tag --list 'build/*' | sed -E 's/^.*-([0-9]+)$/\1 &/' | sort -n | tail -n1 | cut -d' ' -f2)"
[ -n "$last" ] || answer true "no build has been uploaded yet."
base="$(git rev-parse "$last^{commit}")"
git merge-base --is-ancestor "$base" HEAD || base="$(git rev-parse "$base^")"

others="$(git diff --name-only "$base" HEAD | grep -v -E '^docs/release/receipts/[^/]+\.json$' | grep -v -x "$PBXPROJ" || true)"
project="$(git diff -U0 "$base" HEAD -- "$PBXPROJ" | grep -E '^[+-]' | grep -v -E '^(\+\+\+|---) ' \
  | grep -v -E '^[+-][[:space:]]*CURRENT_PROJECT_VERSION = [0-9]+;$' || true)"
[ -n "$others$project" ] || answer false "only build records changed since $last."
answer true "main has changes since $last."
