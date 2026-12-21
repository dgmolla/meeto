#!/usr/bin/env bash
# Tests for the runner-only scripts, runner-signing.sh and record-branch.sh, from the ask for
# cloud builds: no keychain of a person's Mac is ever touched, the runner's keychain and keys are
# always deleted, and each build leaves release/build-N with its receipt. security and asc are
# stubs; HOME is a scratch folder.
# shellcheck disable=SC2015
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/meadow-runnertest.XXXXXX")"
trap 'rm -rf "${TMP:?}"' EXIT
STUBS="$TMP/stubs"; mkdir -p "$STUBS"
LOG="$TMP/calls.log"; : > "$LOG"
PASSED=0; FAILED=0
ok() { PASSED=$((PASSED+1)); }
bad() { FAILED=$((FAILED+1)); printf 'FAIL: %s\n    %s\n' "$1" "${OUT:-}"; }
expect_eq() { if [ "$2" = "$3" ]; then ok; else OUT="got '$2' want '$3'"; bad "$1"; fi; }

cat > "$STUBS/security" <<STUB
#!/usr/bin/env bash
echo "security \$1" >> "$LOG"
last="\${@: -1}"
case "\$1" in
  create-keychain) touch "\$last";;
  delete-keychain) unlink "\$last";;
  import) [ "\${STUB_IMPORT_FAIL:-}" != 1 ];;
  cms) printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>UUID</key><string>OUR-UUID</string></dict></plist>';;
esac
STUB
cat > "$STUBS/asc" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "profiles list") echo '{"data":[{"id":"OTHER","attributes":{"name":"Fitsy App Store"}},{"id":"MEADOW","attributes":{"name":"Meadow App Store"}}]}';;
  "profiles download") [ "$4" = MEADOW ] || exit 1; while [ $# -gt 0 ]; do [ "$1" = --output ] && echo profile > "$2"; shift; done;;
esac
STUB
chmod +x "$STUBS"/*

signing() { # setup|cleanup
  OUT="$(HOME="$TMP/home" RUNNER_TEMP="$TMP/rt" GITHUB_ACTIONS="${ON_RUNNER-true}" GITHUB_ENV="$TMP/env" \
    MEADOW_P12_BASE64="$(printf 'p12 bytes' | base64)" MEADOW_P12_PASSWORD=pw PATH="$STUBS:$PATH" bash "$HERE/runner-signing.sh" "$1" 2>&1)"; RC=$?
}
left_on_runner() { find "$TMP/rt" -type f | wc -l | tr -d ' '; }
NEW="$TMP/home/Library/Developer/Xcode/UserData/Provisioning Profiles"
OLD="$TMP/home/Library/MobileDevice/Provisioning Profiles"
mkdir -p "$TMP/rt" "$NEW"; echo mine > "$NEW/SOMEONE-ELSE.mobileprovision"

ON_RUNNER="" signing setup
[ "$RC" -ne 0 ] && [ ! -s "$LOG" ] && ok || bad "setup off a runner refuses before any security call"
ON_RUNNER="" signing cleanup
[ "$RC" -ne 0 ] && [ ! -s "$LOG" ] && ok || bad "cleanup off a runner refuses before any security call"

signing setup
expect_eq "setup succeeds" "$RC" 0
expect_eq "setup hands the keychain to later steps" "$(cat "$TMP/env")" "MEADOW_SIGNING_KEYCHAIN=$TMP/rt/meadow-signing.keychain-db"
[ -f "$NEW/OUR-UUID.mobileprovision" ] && [ -f "$OLD/OUR-UUID.mobileprovision" ] && ok || bad "the Meadow profile is installed in both folders"
[ ! -e "$TMP/rt/meadow-signing.p12" ] && ok || bad "setup leaves no p12 file"
signing cleanup
expect_eq "cleanup succeeds" "$RC" 0
expect_eq "cleanup leaves nothing on the runner" "$(left_on_runner)" 0
expect_eq "cleanup removes only the profile it installed" "$(ls "$NEW")$(ls "$OLD")" "SOMEONE-ELSE.mobileprovision"
signing cleanup
expect_eq "cleanup with nothing left still succeeds" "$RC" 0

STUB_IMPORT_FAIL=1 signing setup
[ "$RC" -ne 0 ] && ok || bad "a failed import stops setup"
signing cleanup
expect_eq "cleanup after a failed setup deletes the keychain and p12" "$(left_on_runner)" 0

# record-branch.sh, after an upload that raised the number (release/build-13 exists) and one that
# did not.
for bumped in yes no; do
  d="$(mktemp -d "$TMP/fx.XXXXXX")"; WORK="$d/work"
  git init -q --bare -b main "$d/origin.git"
  git clone -q "$d/origin.git" "$WORK" 2>/dev/null
  git -C "$WORK" config user.name tester; git -C "$WORK" config user.email t@example.com
  git -C "$WORK" checkout -q -b main
  mkdir -p "$WORK/docs/release/receipts"; echo '{}' > "$WORK/docs/release/receipts/0.1-12.json"
  git -C "$WORK" add -A; git -C "$WORK" commit -q -m init; git -C "$WORK" push -q origin main 2>/dev/null
  if [ "$bumped" = yes ]; then
    git -C "$WORK" checkout -q -b release/build-13; echo 13 > "$WORK/version"; git -C "$WORK" add version
    git -C "$WORK" commit -q -m bump; git -C "$WORK" checkout -q main
  fi
  echo '{"build": 13}' > "$WORK/docs/release/receipts/0.1-13.json"
  : > "$TMP/output"
  OUT="$(MEADOW_REPO_ROOT="$WORK" GITHUB_OUTPUT="$TMP/output" bash "$HERE/record-branch.sh" 2>&1)"; RC=$?
  expect_eq "bumped=$bumped: succeeds" "$RC" 0
  expect_eq "bumped=$bumped: names the receipt for the artifact" "$(cat "$TMP/output")" $'receipt=docs/release/receipts/0.1-13.json\nbuild=13'
  expect_eq "bumped=$bumped: the pushed branch holds the receipt" "$(git -C "$d/origin.git" show release/build-13:docs/release/receipts/0.1-13.json)" '{"build": 13}'
  expect_eq "bumped=$bumped: the branch keeps the version bump" "$(git -C "$d/origin.git" show release/build-13:version 2>/dev/null)" "$([ "$bumped" = yes ] && echo 13)"
  expect_eq "bumped=$bumped: the receipt commit is not on main" "$(git -C "$d/origin.git" log --format=%s main | head -n1)" init
done

printf '\n%d passed, %d failed\n' "$PASSED" "$FAILED"
[ "$FAILED" -eq 0 ]
