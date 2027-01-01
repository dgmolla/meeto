#!/usr/bin/env bash
# The one gate command for Meadow: secrets scan, engine tests, app build-for-testing.
# CI runs this same script; run it locally before you call a change done.
# Optional: BUILD_TIMEOUT_SECONDS (default 1200) bounds the app build.
#
# `scripts/verify.sh --ui se 2` or `--ui pro 3` runs one of four shards of the app's UI tests on that
# phone instead (see scripts/ui-tests.sh); CI runs all eight beside the plain run, as separate checks in their own workflow.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
BUILD_TIMEOUT_SECONDS="${BUILD_TIMEOUT_SECONDS:-1200}"

if [ "${1:-}" = "--ui" ]; then
  exec scripts/ui-tests.sh "${2:?usage: verify.sh --ui se|pro <shard>}" "${3:?usage: verify.sh --ui se|pro <shard>}"
fi

step() { printf '\n==> %s\n' "$1"; }

source "$ROOT/scripts/timeout-lib.sh"

secrets_scan() {
  local failed=0

  # Signing material must never be tracked, whatever its content.
  # -z keeps non-ASCII paths unquoted; a git failure stops the script (pipefail) instead of scanning nothing.
  local names tracked
  names="$(git ls-files -z | tr '\0' '\n')"
  tracked="$(printf '%s\n' "$names" | grep -Ei '\.(p8|p12|cer|mobileprovision|certSigningRequest|keychain|keychain-db)$|(^|/)\.env(\..*)?$|(^|/)\.asc/' || true)"
  if [ -n "$tracked" ]; then
    echo "Tracked signing or environment files:" >&2
    echo "$tracked" >&2
    failed=1
  fi

  # Key blocks and well-known token shapes inside tracked text files.
  local pattern='-----BEGIN ([A-Z]+ )?PRIVATE KEY-----|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{50,}|xox[baprs]-[A-Za-z0-9-]{10,}|sk-[A-Za-z0-9]{32,}'
  # File names only (-l): printing a matched line could leak the secret into the log.
  local hits
  hits="$(git ls-files -z | xargs -0 grep -I -l -E -e "$pattern" -- 2>/dev/null || true)"
  if [ -n "$hits" ]; then
    echo "Possible secrets in tracked files:" >&2
    echo "$hits" >&2
    failed=1
  fi
  return "$failed"
}

step "Secrets scan"
secrets_scan
echo "clean"

step "UI test result rules"
scripts/ui-tests-classify-test.sh
scripts/ui-tests-shards-check.sh

step "Engine tests (swift test)"
(cd Packages/MeadowEngine && swift test)

step "App build-for-testing (limit ${BUILD_TIMEOUT_SECONDS}s)"
# Signing is switched off: this proves the app and UI tests compile, not that they are signed.
run_with_timeout "$BUILD_TIMEOUT_SECONDS" \
  xcodebuild build-for-testing \
    -project App/Meadow.xcodeproj \
    -scheme Meadow \
    -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "${DERIVED_DATA_PATH:-$ROOT/.build/verify-derived}" \
    CODE_SIGNING_ALLOWED=NO \
    -quiet

printf '\nverify: all steps passed\n'
