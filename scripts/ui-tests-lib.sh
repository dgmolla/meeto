# Helpers for scripts/ui-tests.sh, sourced so scripts/verify.sh can test the classification without a simulator.

PHONE="${PHONE:-}"
pick_device() { # prints "<runtime id> <device type id> <iOS version> <device name>" for $PHONE
  python3 -I - "$PHONE" <<'PY'
import json, subprocess, sys, re
phone = sys.argv[1]
rt = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "runtimes", "-j"]))["runtimes"]
dt = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devicetypes", "-j"]))["devicetypes"]
rt = [r for r in rt if r.get("isAvailable") and r["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")]
if not rt:
    sys.exit("ui-tests: no iOS simulator runtime is installed")
key = lambda r: tuple(int(x) for x in r["version"].split("."))
# Major and minor only: runtime 26.4.1 belongs to SDK 26.4. A runtime newer than the selected Xcode's simulator SDK (a beta image) cannot be driven by it.
sdk = tuple(int(x) for x in subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"], text=True).strip().split("."))
rt = [r for r in rt if key(r)[:2] <= sdk[:2]] or sys.exit("ui-tests: no iOS runtime the selected Xcode supports")
if phone == "se":
    runtime = min(rt, key=key)
    types = [d for d in dt if d["name"] == "iPhone SE (3rd generation)"]
else:
    runtime = max(rt, key=key)
    types = sorted((d for d in dt if re.fullmatch(r"iPhone \d+ Pro", d["name"])),
                   key=lambda d: int(d["name"].split()[1]))[-1:]
if not types:
    sys.exit("ui-tests: no device type for " + phone)
print(runtime["identifier"], types[0]["identifier"], runtime["version"], types[0]["name"])
PY
}

# Prints "<passed> <failed> <skipped>" from an xcresult bundle, or nothing when it cannot be read.
read_counts() {
  xcrun xcresulttool get test-results summary --path "$1" 2>/dev/null | python3 -I -c '
import json, sys
d = json.load(sys.stdin)
print(d.get("passedTests", 0), d.get("failedTests", 0), d.get("skippedTests", 0))
' 2>/dev/null || true
}

# Prints 1 when the xcodebuild log holds failed-test lines and every one is the test runner failing to
# attach to the app ("Failed to get background assertion"), which says nothing about the app or the test.
attach_only() { # log path
  python3 -I - "$1" <<'PY'
import re, sys
lines = [l for l in open(sys.argv[1], errors="replace") if re.search(r": error: -\[", l)]
print(1 if lines and all("Failed to get background assertion for target app" in l for l in lines) else 0)
PY
}

# A failure counts as infrastructure when no test failed (the run ended without a readable result, or with
# none failed) or when every failed test failed only because the runner could not attach to the app. Any other
# failed test is the app's or the test's, and is never retried.
classify() { # exit status, counts, attach-only flag -> pass | tests-failed | no-tests | infra | timed-out
  local status="$1" counts="${2:-}" attach="${3:-0}"
  # run_with_timeout ends the run with SIGTERM or SIGKILL, which leaves no readable result, so a test
  # that had already failed would look like infrastructure and pass on the retry.
  case "$status" in 143|137) echo timed-out; return ;; esac
  if [ -z "$counts" ]; then [ "$status" -eq 0 ] && echo no-tests || echo infra; return; fi
  set -- $counts
  local passed="${1:-}" failed="${2:-}"
  # Counts that are not numbers are an unreadable result: fail closed, never pass.
  case "$passed$failed" in *[!0-9]*|"") [ "$status" -eq 0 ] && echo no-tests || echo infra; return ;; esac
  if [ "$failed" -gt 0 ]; then [ "$attach" = 1 ] && echo infra || echo tests-failed
  elif [ "$status" -ne 0 ]; then echo infra
  elif [ "$passed" -eq 0 ]; then echo no-tests
  else echo pass; fi
}



UI_SHARDS=4

# Prints one -only-testing argument per class on shard $1.
shard_args() {
  local root; root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  grep -vE '^(#|$)' "$root/scripts/ui-test-shards.txt" | awk -v s="$1" '$2 == s { print "-only-testing:MeadowUITests/" $1 }'
}
