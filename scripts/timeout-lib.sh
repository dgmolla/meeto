# Sourced by scripts/verify.sh and scripts/ui-tests.sh.

# macOS ships no timeout(1). The watchdog signals only the one build process
# (xcodebuild reaps its own children). Its sleeps have their output closed and
# are killed with the watchdog, so a piped run never waits for a stray timer.
run_with_timeout() {
  local seconds="$1"; shift
  "$@" &
  local pid=$!
  (
    sleep "$seconds" </dev/null >/dev/null 2>&1 &
    timer=$!
    trap 'kill "$timer" 2>/dev/null; exit 0' TERM
    wait "$timer"
    echo "verify: timed out after ${seconds}s: $*" >&2
    kill -TERM "$pid" 2>/dev/null
    sleep 5 </dev/null >/dev/null 2>&1
    kill -KILL "$pid" 2>/dev/null
  ) &
  local watchdog=$!
  local status=0
  wait "$pid" || status=$?
  kill "$watchdog" 2>/dev/null || true
  wait "$watchdog" 2>/dev/null || true
  return "$status"
}
