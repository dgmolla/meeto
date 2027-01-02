#!/usr/bin/env bash
# Runs the app's UI tests (App/MeadowUITests) on one simulator phone: `se` (iPhone SE, 3rd generation,
# on the oldest iOS runtime installed) or `pro` (the newest iPhone Pro on the newest runtime the selected Xcode supports).
# scripts/verify.sh --ui <se|pro> <shard> calls it; the test classes are split over four shards in
# scripts/ui-test-shards.txt, one CI job each. Every review-capture test skips itself without
# MEADOW_SCREENSHOT_DIR, so none runs. It fails when any test fails, and when no test passed.
# Optional: UI_TEST_TIMEOUT_SECONDS (default 3600: a shard took 21 to 46 minutes on a GitHub runner, and a retry of such a shard fits the 130-minute job) bounds one run of the tests, UI_BOOT_TIMEOUT_SECONDS
# (default 240) one simulator boot, UI_RESULTS_DIR (default .build/ui-results). A run the limit stops
# fails with no retry; a retry after another infrastructure fault must still fit the workflow job's
# 130 minutes: two attempts of the measured 21 to 46 minute shards fit with room, and two that ran to the 3600 s limit leave about 10 minutes for boots, checkout and the upload.
set -euo pipefail

# The test run is signed as Xcode signs a simulator build by itself (no profile needed): CODE_SIGNING_ALLOWED=NO
# strips the iCloud entitlement, and CloudKit then traps the app. verify.sh's build-for-testing stays unsigned.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
PHONE="${1:?usage: ui-tests.sh se|pro <shard 1-4>}"
SHARD="${2:?usage: ui-tests.sh se|pro <shard 1-4>}"
TIMEOUT="${UI_TEST_TIMEOUT_SECONDS:-3600}"
BOOT_TIMEOUT="${UI_BOOT_TIMEOUT_SECONDS:-240}"
RESULTS="${UI_RESULTS_DIR:-$ROOT/.build/ui-results}"
DERIVED="${DERIVED_DATA_PATH:-$ROOT/.build/ui-derived}"
mkdir -p "$RESULTS"

source "$ROOT/scripts/ui-tests-lib.sh"
source "$ROOT/scripts/timeout-lib.sh"

SHARD_ARGS=($(shard_args "$SHARD"))
[ "${#SHARD_ARGS[@]}" -gt 0 ] || { echo "ui-tests: no test class is on shard $SHARD" >&2; exit 1; }

read -r RUNTIME TYPE VERSION NAME < <(pick_device)
printf 'ui-tests: %s on iOS %s, shard %s: %s\n' "$NAME" "$VERSION" "$SHARD" "${SHARD_ARGS[*]#-only-testing:MeadowUITests/}"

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
        "${SHARD_ARGS[@]}" 2>&1 | tee "$RESULTS/attempt-$n.log" \
      || status=$?
  else
    status=1 # a boot that timed out is infrastructure, not the test run's own time limit
    echo "ui-tests: the simulator did not come up" >&2
  fi
  LAST_STATUS=$status
  LAST_COUNTS="$(read_counts "$result")"
  LAST_ATTACH=0
  [ ! -f "$RESULTS/attempt-$n.log" ] || LAST_ATTACH="$(attach_only "$RESULTS/attempt-$n.log")"
}

LAST_STATUS=0 LAST_COUNTS="" LAST_ATTACH=0
for attempt in 1 2; do
  run_once "$attempt"
  verdict="$(classify "$LAST_STATUS" "$LAST_COUNTS" "$LAST_ATTACH")"
  printf 'ui-tests: attempt %s: %s (exit %s, passed/failed/skipped: %s)\n' "$attempt" "$verdict" "$LAST_STATUS" "${LAST_COUNTS:-unreadable}"
  case "$verdict" in
    pass) exit 0 ;;
    infra) [ "$attempt" -eq 1 ] && echo "ui-tests: no test failed for the app or the test (the runner or simulator failed); one retry on a fresh simulator" && continue ;;
  esac
  break
done
echo "ui-tests: failed" >&2
exit 1
