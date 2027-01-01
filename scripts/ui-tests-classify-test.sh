#!/usr/bin/env bash
# Pins how scripts/ui-tests.sh reads a UI test run: any failed test fails it, a run where nothing
# passed fails it, and only a run that ended with no failed test may be retried as infrastructure.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/ui-tests-lib.sh"

fail=0
expect() { # expected, exit status, counts, attach-only flag
  local got; got="$(classify "$2" "$3" "${4:-0}")"
  if [ "$got" != "$1" ]; then echo "classify '$2' '$3': expected $1, got $got" >&2; fail=1; fi
}
expect pass         0 "186 0 3"
expect tests-failed 65 "180 1 3"
expect tests-failed 0 "180 1 3"
expect no-tests     0 "0 0 186"
expect no-tests     0 ""
expect infra        65 ""
expect infra        65 "50 0 0"
expect infra        70 "0 0 0"
expect timed-out    143 ""
expect timed-out    137 "50 0 0"
expect no-tests     0 "None 0 0"
expect no-tests     0 x
expect infra        65 x
# A failed test is retried only when every failure was the runner failing to attach to the app.
expect infra        65 "50 2 0" 1
expect tests-failed 65 "50 2 0" 0
expect no-tests     0 "0 0 5" 1
tmp="$(mktemp)"; trap 'rm -f "$tmp"' EXIT
attach='/Users/runner/x.swift:9: error: -[MeadowUITests.A testA] : Failed to get background assertion for target app with pid 1: Timed out'
other='/Users/runner/x.swift:21: error: -[MeadowUITests.B testB] : XCTAssertEqual failed'
check_attach() { # expected flag, log text
  printf '%s\n' "$2" > "$tmp"; local got; got="$(attach_only "$tmp")"
  if [ "$got" != "$1" ]; then echo "attach_only: expected $1, got $got for: $2" >&2; fail=1; fi
}
check_attach 1 "$attach"
check_attach 1 "$attach"$'\n'"$attach"
check_attach 0 "$attach"$'\n'"$other"
check_attach 0 "$other"
check_attach 0 "** TEST FAILED **"
[ "$fail" -eq 0 ] && echo "ui-tests classification: ok"
exit "$fail"
