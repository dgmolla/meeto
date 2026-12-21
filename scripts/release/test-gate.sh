#!/usr/bin/env bash
# Tests for scripts/release/gate.sh, from the ask for cloud builds: ship only the head of main
# whose Verify check passed, and skip a merge that only records a build. git is real (a throwaway
# origin and clone holding the project's real project.pbxproj); gh is a stub that runs the
# gate's own jq filter over a check-runs answer.
# shellcheck disable=SC2016
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/meadow-gatetest.XXXXXX")"
trap 'rm -rf "${TMP:?}"' EXIT
STUBS="$TMP/stubs"; mkdir -p "$STUBS"
PBX="App/Meadow.xcodeproj/project.pbxproj"
PASSED=0; FAILED=0

cat > "$STUBS/gh" <<'STUB'
#!/usr/bin/env bash
filter=""
while [ $# -gt 0 ]; do [ "$1" = --jq ] && filter="$2"; shift; done
run() { printf '{"name":"Verify","status":"%s","conclusion":%s,"app":{"slug":"github-actions"}}' "$1" "$2"; }
case "${STUB_VERIFY:-success}" in
  success) runs="$(run completed '"success"')";;
  failure) runs="$(run completed '"failure"')";;
  running) runs="$(run in_progress null)";;
  missing) runs="";;
esac
printf '{"check_runs":[%s]}' "$runs" | jq -r "$filter"
STUB
chmod +x "$STUBS/gh"

# Writes the project's four CURRENT_PROJECT_VERSION lines, and any other sed edit given.
edit_project() {
  sed -E "$1" "$WORK/$PBX" > "$WORK.pbxproj" && cp "$WORK.pbxproj" "$WORK/$PBX"
}
build_number() { edit_project "s/CURRENT_PROJECT_VERSION = [0-9]+;/CURRENT_PROJECT_VERSION = $1;/"; }
commit() { git -C "$WORK" add -A; git -C "$WORK" commit -q -m "$1"; git -C "$WORK" push -q origin main 2>/dev/null; }

# main at project build 12, uploaded as build 12 from that commit.
make_fixture() {
  local d; d="$(mktemp -d "$TMP/fx.XXXXXX")"
  WORK="$d/work"
  git init -q --bare -b main "$d/origin.git"
  git clone -q "$d/origin.git" "$WORK" 2>/dev/null
  git -C "$WORK" config user.name tester; git -C "$WORK" config user.email t@example.com
  git -C "$WORK" checkout -q -b main
  mkdir -p "$WORK/App/Meadow.xcodeproj" "$WORK/docs/release/receipts"
  cp "$REPO/$PBX" "$WORK/$PBX"
  build_number 12
  echo app > "$WORK/App/View.swift"
  commit init
  git -C "$WORK" tag build/0.1-12; git -C "$WORK" push -q origin build/0.1-12 2>/dev/null
}
merge_feature() { echo "$1" >> "$WORK/App/View.swift"; commit "feat: $1"; }
merge_record() { build_number "$1"; echo '{}' > "$WORK/docs/release/receipts/0.1-$1.json"; commit "chore(release): record build $1"; }
# A build whose number had to be raised: the tag sits on a bump commit that never reaches main.
upload_with_bump() {
  git -C "$WORK" checkout -q -b "release/build-$1"; build_number "$1"
  git -C "$WORK" commit -q -am "chore(release): set build number to $1"
  git -C "$WORK" tag "build/0.1-$1"; git -C "$WORK" push -q origin "build/0.1-$1" 2>/dev/null
  git -C "$WORK" checkout -q main
}

gate() { # expected-sha
  : > "$TMP/output"
  OUT="$(MEADOW_REPO_ROOT="$WORK" MEADOW_EXPECTED_SHA="$1" GITHUB_OUTPUT="$TMP/output" PATH="$STUBS:$PATH" bash "$HERE/gate.sh" 2>&1)"; RC=$?
}
head_sha() { git -C "$WORK" rev-parse HEAD; }
expect() { # name true|false reason-fragment
  if [ "$RC" = 0 ] && [ "$(cat "$TMP/output")" = "upload=$2" ] && printf '%s' "$OUT" | grep -q -- "$3"; then PASSED=$((PASSED+1))
  else FAILED=$((FAILED+1)); printf 'FAIL: %s (rc=%s)\n    %s\n' "$1" "$RC" "$OUT"; fi
}

make_fixture; merge_feature one; gate "$(head_sha)"
expect "a feature merge ships" true "changes since build/0.1-12"
make_fixture; gate "$(head_sha)"
expect "the commit already uploaded does not ship again" false "only build records"
make_fixture; merge_record 13; gate "$(head_sha)"
expect "a merge that only records a build is skipped" false "only build records"
make_fixture; merge_feature one; upload_with_bump 13; merge_record 13; gate "$(head_sha)"
expect "the record of a bumped build is skipped" false "only build records"
make_fixture; merge_feature one; upload_with_bump 13; merge_feature two; merge_record 13; gate "$(head_sha)"
expect "a feature merged just before the record still ships" true "changes since build/0.1-13"
make_fixture; edit_project 's/CODE_SIGN_STYLE = Automatic;/CODE_SIGN_STYLE = Manual;/'; commit "chore: project"; gate "$(head_sha)"
expect "a project change beyond the build number ships" true "changes since"
make_fixture; merge_feature one; OLD="$(head_sha)"; merge_feature two; git -C "$WORK" checkout -q "$OLD"; gate "$OLD"
expect "a commit main has moved past is skipped" false "no longer the head of main"
for state in failure running missing; do
  make_fixture; merge_feature one; STUB_VERIFY=$state gate "$(head_sha)"
  expect "Verify $state blocks the upload" false "not success"
done
make_fixture; git -C "$WORK" push -q origin :refs/tags/build/0.1-12 2>/dev/null; git -C "$WORK" tag -d build/0.1-12 >/dev/null; gate "$(head_sha)"
expect "with no uploaded build yet, main ships" true "no build has been uploaded"

printf '\n%d passed, %d failed\n' "$PASSED" "$FAILED"
[ "$FAILED" -eq 0 ]
