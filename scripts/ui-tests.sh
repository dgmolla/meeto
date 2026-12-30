#!/usr/bin/env bash
# Runs the app's UI tests (App/MeadowUITests) on one simulator phone: `se` (iPhone SE, 3rd generation,
# on the oldest iOS runtime installed) or `pro` (the newest iPhone Pro on the newest runtime).
# scripts/verify.sh --ui <se|pro> calls it. The review-capture tests (they need MEADOW_SCREENSHOT_DIR)
# are not run. It fails when any test fails, and when no test passed.
# Optional: UI_TEST_TIMEOUT_SECONDS (default 2400), UI_RESULTS_DIR (default .build/ui-results).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
PHONE="${1:?usage: ui-tests.sh se|pro}"
TIMEOUT="${UI_TEST_TIMEOUT_SECONDS:-2400}"
RESULTS="${UI_RESULTS_DIR:-$ROOT/.build/ui-results}"
DERIVED="${DERIVED_DATA_PATH:-$ROOT/.build/ui-derived}"
mkdir -p "$RESULTS"

source "$ROOT/scripts/ui-tests-lib.sh"
source "$ROOT/scripts/timeout-lib.sh"

read -r RUNTIME TYPE VERSION NAME < <(pick_device | sed -E 's/^(\S+) (\S+) ([0-9.]+) (.*)$/\1 \2 \3 \4/')
printf 'ui-tests: %s on iOS %s\n' "$NAME" "$VERSION"

SIM=""
cleanup() { [ -z "$SIM" ] || { xcrun simctl shutdown "$SIM" 2>/dev/null || true; xcrun simctl delete "$SIM" 2>/dev/null || true; }; }
trap cleanup EXIT

run_once() { # attempt number; leaves the result at $RESULTS/attempt-N.xcresult
  local n="$1" result="$RESULTS/attempt-$1.xcresult"
  rm -rf "$result"
  cleanup
  SIM="$(xcrun simctl create "meadow-ui-$PHONE-$$-$n" "$TYPE" "$RUNTIME")"
  xcrun simctl boot "$SIM"
  xcrun simctl bootstatus "$SIM" -b >/dev/null
  local status=0
  # Capture tests are skipped by name; the others that need MEADOW_SCREENSHOT_DIR skip themselves.
  run_with_timeout "$TIMEOUT" \
    xcodebuild test \
      -project App/Meadow.xcodeproj \
      -scheme Meadow \
      -destination "platform=iOS Simulator,id=$SIM" \
      -derivedDataPath "$DERIVED" \
      -resultBundlePath "$result" \
      -only-testing:MeadowUITests \
      -skip-testing:MeadowUITests/AppStoreCaptureUITests \
      CODE_SIGNING_ALLOWED=NO \
    || status=$?
  LAST_STATUS=$status
  LAST_COUNTS="$(read_counts "$result")"
}

LAST_STATUS=0 LAST_COUNTS=""
for attempt in 1 2; do
  run_once "$attempt"
  verdict="$(classify "$LAST_STATUS" "$LAST_COUNTS")"
  printf 'ui-tests: attempt %s: %s (exit %s, passed/failed/skipped: %s)\n' "$attempt" "$verdict" "$LAST_STATUS" "${LAST_COUNTS:-unreadable}"
  case "$verdict" in
    pass) exit 0 ;;
    infra) [ "$attempt" -eq 1 ] && echo "ui-tests: the run ended with no failed test; one retry on a fresh simulator" && continue ;;
  esac
  break
done
echo "ui-tests: failed" >&2
exit 1
