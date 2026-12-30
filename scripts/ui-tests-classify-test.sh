#!/usr/bin/env bash
# Pins how scripts/ui-tests.sh reads a UI test run: any failed test fails it, a run where nothing
# passed fails it, and only a run that ended with no failed test may be retried as infrastructure.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/ui-tests-lib.sh"

fail=0
expect() { # expected, exit status, counts
  local got; got="$(classify "$2" "$3")"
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
[ "$fail" -eq 0 ] && echo "ui-tests classification: ok"
exit "$fail"
