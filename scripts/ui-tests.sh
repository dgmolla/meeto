#!/usr/bin/env bash
# Runs the app's UI tests (App/MeadowUITests) on one simulator phone: `se` (iPhone SE, 3rd generation,
# on the oldest iOS runtime installed) or `pro` (the newest iPhone Pro on the newest runtime the selected Xcode supports).
# scripts/verify.sh --ui <se|pro> calls it. Every review-capture test skips itself without
# MEADOW_SCREENSHOT_DIR, so none runs. It fails when any test fails, and when no test passed.
# Optional: UI_TEST_TIMEOUT_SECONDS (default 5100: the suite needs about 60 minutes on a GitHub runner) bounds one run of the tests, UI_BOOT_TIMEOUT_SECONDS
# (default 240) one simulator boot, UI_RESULTS_DIR (default .build/ui-results). A run the limit stops
# fails with no retry; a retry after another infrastructure fault has only what is left of the
# workflow job's 100 minutes, and the job's own limit then fails it.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
PHONE="${1:?usage: ui-tests.sh se|pro}"
TIMEOUT="${UI_TEST_TIMEOUT_SECONDS:-5100}"
BOOT_TIMEOUT="${UI_BOOT_TIMEOUT_SECONDS:-240}"
RESULTS="${UI_RESULTS_DIR:-$ROOT/.build/ui-results}"
DERIVED="${DERIVED_DATA_PATH:-$ROOT/.build/ui-derived}"
mkdir -p "$RESULTS"

source "$ROOT/scripts/ui-tests-lib.sh"
source "$ROOT/scripts/timeout-lib.sh"

read -r RUNTIME TYPE VERSION NAME < <(pick_device)
printf 'ui-tests: %s on iOS %s\n' "$NAME" "$VERSION"

SIM=""
cleanup() { [ -z "$SIM" ] || { xcrun simctl shutdown "$SIM" 2>/dev/null || true; xcrun simctl delete "$SIM" 2>/dev/null || true; }; }
trap cleanup EXIT

run_once() { # attempt number; leaves the result at $RESULTS/attempt-N.xcresult
  local n="$1" result="$RESULTS/attempt-$1.xcresult"
  rm -rf "$result"
  cleanup
  local status=0
  # A simulator that will not create or boot ends the attempt with no result, which classify
  # reads as infrastructure; bootstatus -b boots the device itself.
  if SIM="$(xcrun simctl create "meadow-ui-$PHONE-$$-$n" "$TYPE" "$RUNTIME")" \
     && run_with_timeout "$BOOT_TIMEOUT" xcrun simctl bootstatus "$SIM" -b >/dev/null; then
    run_with_timeout "$TIMEOUT" \
      xcodebuild test \
        -project App/Meadow.xcodeproj \
        -scheme Meadow \
        -destination "platform=iOS Simulator,id=$SIM" \
        -derivedDataPath "$DERIVED" \
        -resultBundlePath "$result" \
        -only-testing:MeadowUITests \
        CODE_SIGNING_ALLOWED=NO \
      || status=$?
  else
    status=1 # a boot that timed out is infrastructure, not the test run's own time limit
    echo "ui-tests: the simulator did not come up" >&2
  fi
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
