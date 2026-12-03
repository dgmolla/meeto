#!/usr/bin/env bash
# Tests for scripts/release/testflight.sh. git is real (a throwaway origin and clone);
# asc, gh, xcodebuild and security are stubs on PATH that log every call, so nothing
# here reaches App Store Connect, the keychain or GitHub.
# The fixture uses the project's real project.pbxproj.
# shellcheck disable=SC2015,SC2016,SC1091
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
SUT="$HERE/testflight.sh"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/meadow-tftest.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
STUBS="$TMP/stubs"; mkdir -p "$STUBS"
LOG="$TMP/calls.log"
PASSED=0; FAILED=0

# Decoys that must never reach the script's output.
DECOY_KEY="KEYID1234567"; DECOY_ISSUER="ISSUER-0000-AAAA"; DECOY_URL="X-Amz-Signature=SECRETSIG"; DECOY_PW="hunter2pw"

write_stubs() {
  cat > "$STUBS/asc" <<STUB
#!/usr/bin/env bash
echo "asc \$*" >> "$LOG"
case "\$1 \$2" in
  "builds next-build-number") echo '{"nextBuildNumber": '"\${STUB_ASC_NEXT:-3}"', "keyId":"$DECOY_KEY","issuerId":"$DECOY_ISSUER"}';;
  "builds upload") echo '{"buildId":"B-1","upload":{"url":"https://u.example/p?$DECOY_URL"},"password":"$DECOY_PW"}';;
  "builds wait") [ "\${STUB_ASC_STATE:-VALID}" = VALID ] || exit 1;;
  "builds info")
    if [ "\${STUB_ASC_ENC-false}" = "" ]; then echo '{"data":{"id":"B-1","attributes":{"processingState":"VALID","usesNonExemptEncryption":null}}}'
    else echo '{"data":{"id":"B-1","attributes":{"processingState":"VALID","usesNonExemptEncryption":false}}}'; fi;;
  "builds update"|"builds add-groups") echo '{}';;
  "builds groups") [ "\${STUB_IN_GROUP:-0}" = 1 ] && echo '{"groups":[{"id":"G-1","attributes":{"name":"Internal"}}]}' || echo '{"groups":[]}';;
  "testflight groups") [ "\${STUB_GROUP_EXISTS:-1}" = 1 ] && echo '{"data":[{"id":"G-1","attributes":{"name":"Internal"}}]}' || echo '{"data":[]}';;
  *) case "\$1" in --version) echo "asc 7.0.0";; *) echo "unexpected asc call \$*" >&2; exit 9;; esac;;
esac
STUB
  cat > "$STUBS/gh" <<STUB
#!/usr/bin/env bash
echo "gh \$*" >> "$LOG"
case "\${STUB_GH_MODE:-ok}" in
  ok) echo '{"check_runs":[{"status":"completed","conclusion":"success"}]}';;
  none) echo '{"check_runs":[]}';;
  pending) echo '{"check_runs":[{"status":"in_progress","conclusion":null}]}';;
  failing) echo '{"check_runs":[{"status":"completed","conclusion":"failure"}]}';;
  error) exit 1;;
esac
STUB
  cat > "$STUBS/xcodebuild" <<STUB
#!/usr/bin/env bash
echo "xcodebuild \$*" >> "$LOG"
case "\$1" in
  -version) echo "Xcode 26.0"; echo "Build version 17A1";;
  archive) while [ \$# -gt 0 ]; do [ "\$1" = -archivePath ] && mkdir -p "\$2"; shift; done;;
  -exportArchive) while [ \$# -gt 0 ]; do [ "\$1" = -exportPath ] && { mkdir -p "\$2"; echo ipa-bytes > "\$2/Meadow.ipa"; }; shift; done;;
esac
STUB
  cat > "$STUBS/security" <<STUB
#!/usr/bin/env bash
echo "security \$*" >> "$LOG"
exit "\${STUB_KEYCHAIN_RC:-0}"
STUB
  chmod +x "$STUBS"/*
}

make_fixture() { # builds $WORK (clone on main, equal to origin/main) and $ORIGIN
  local d; d="$(mktemp -d "$TMP/fx.XXXXXX")"
  ORIGIN="$d/origin.git"; WORK="$d/work"
  git init -q --bare -b main "$ORIGIN"
  git clone -q "$ORIGIN" "$WORK" 2>/dev/null
  git -C "$WORK" config user.name tester; git -C "$WORK" config user.email t@example.com
  git -C "$WORK" checkout -q -b main
  mkdir -p "$WORK/App/Meadow.xcodeproj" "$WORK/scripts"
  cp "$REPO/App/Meadow.xcodeproj/project.pbxproj" "$WORK/App/Meadow.xcodeproj/"
  printf '#!/usr/bin/env bash\nexit "${STUB_VERIFY_RC:-0}"\n' > "$WORK/scripts/verify.sh"; chmod +x "$WORK/scripts/verify.sh"
  git -C "$WORK" add -A; git -C "$WORK" commit -q -m init; git -C "$WORK" push -q origin main 2>/dev/null
  : > "$LOG"
}

run_ts() { # args...; sets OUT and RC
  OUT="$(MEADOW_REPO_ROOT="$WORK" PATH="$STUBS:$PATH" MEADOW_GITHUB_REPO=owner/repo bash "$SUT" "$@" 2>&1)"; RC=$?
}

ok()   { PASSED=$((PASSED+1)); }
bad()  { FAILED=$((FAILED+1)); printf 'FAIL: %s\n' "$1"; printf '%s\n' "$OUT" | tail -n 8 | sed 's/^/    /'; }
expect_refusal() { # name fragment
  if [ "$RC" -ne 0 ] && printf '%s' "$OUT" | grep -q -- "$2"; then ok; else bad "$1 (rc=$RC, wanted '$2')"; fi
}
expect_eq() { if [ "$2" = "$3" ]; then ok; else OUT="got '$2' want '$3'"; bad "$1"; fi; }
no_call() { if grep -q -E -- "$2" "$LOG"; then OUT="$(cat "$LOG")"; bad "$1"; else ok; fi; }
has_call() { if grep -q -- "$2" "$LOG"; then ok; else OUT="$(cat "$LOG")"; bad "$1"; fi; }

write_stubs
# shellcheck source=testflight.sh
source "$SUT"
set +e  # the sourced script sets -e; failed checks must be counted, not fatal

echo "-- pure helpers"
expect_eq "ASC ahead of repo wins" "$(target_build_number 9 3)" 9
expect_eq "repo ahead of ASC wins (build 3 in repo, ASC next 3 equal)" "$(target_build_number 3 3)" 3
expect_eq "repo 3, ASC next 2 uses 3, never lowered" "$(target_build_number 2 3)" 3
expect_eq "repo 2, ASC latest 2 (next 3) bumps to 3" "$(target_build_number 3 2)" 3
expect_eq "tag name" "$(tag_name 0.1 3)" "build/0.1-3"
expect_eq "checks failing" "$(echo '{"check_runs":[{"status":"completed","conclusion":"success"},{"status":"completed","conclusion":"failure"}]}' | checks_state)" failing
expect_eq "checks pending" "$(echo '{"check_runs":[{"status":"queued"}]}' | checks_state)" pending
expect_eq "checks none" "$(echo '{"check_runs":[]}' | checks_state)" none
r="$(receipt_json 0.1 3 abc build/0.1-3 sha B-1 VALID Internal already-set 2026-12-02T00:00:00Z "Xcode 26.0" "asc 7.0.0")"
expect_eq "receipt keys" "$(printf '%s' "$r" | python3 -I -c 'import json,sys;print(",".join(json.load(sys.stdin)))')" \
  "version,build,commit,tag,ipaSha256,ascBuildId,processingState,internalGroup,encryptionFlag,uploadedAt,xcode,asc"
expect_eq "receipt build is a number" "$(printf '%s' "$r" | python3 -I -c 'import json,sys;print(type(json.load(sys.stdin)["build"]).__name__)')" int

echo "-- refusals"
make_fixture; echo x >> "$WORK/scripts/verify.sh"; run_ts --dry-run --assume-latest-build 2
expect_refusal "refuses a dirty tracked tree" "uncommitted changes"
make_fixture; git -C "$WORK" checkout -q -b feature; run_ts --dry-run --assume-latest-build 2
expect_refusal "refuses a branch other than main" "Ship from main"
make_fixture; echo y > "$WORK/f"; git -C "$WORK" add f; git -C "$WORK" commit -q -m ahead; run_ts --dry-run --assume-latest-build 2
expect_refusal "refuses main ahead of origin/main" "not equal to origin/main"
make_fixture; git clone -q "$ORIGIN" "$TMP/other" 2>/dev/null; git -C "$TMP/other" config user.name t; git -C "$TMP/other" config user.email t@e.com
echo z > "$TMP/other/g"; git -C "$TMP/other" add g; git -C "$TMP/other" commit -q -m remote; git -C "$TMP/other" push -q origin main 2>/dev/null; run_ts --dry-run --assume-latest-build 2
expect_refusal "refuses main behind origin/main" "not equal to origin/main"; rm -rf "$TMP/other"
make_fixture; STUB_VERIFY_RC=1 run_ts --dry-run --assume-latest-build 2
expect_refusal "refuses when the project gate fails" "verify.sh failed"
make_fixture; STUB_GH_MODE=failing run_ts --dry-run --assume-latest-build 2
expect_refusal "refuses failing GitHub checks" "failing"
make_fixture; STUB_GH_MODE=pending run_ts --dry-run --assume-latest-build 2
expect_refusal "refuses pending GitHub checks" "still running"
make_fixture; STUB_GH_MODE=error run_ts --dry-run --assume-latest-build 2
expect_refusal "refuses when GitHub checks cannot be read" "Could not read GitHub checks"
make_fixture; STUB_KEYCHAIN_RC=1 run_ts
expect_refusal "refuses a locked keychain in a real run" "keychain is locked"
no_call "locked keychain stops before any asc call" "^asc "
make_fixture; run_ts --assume-latest-build 2
expect_refusal "assumed build number is refused outside dry-run" "only works with --dry-run"
make_fixture; run_ts --dry-run
expect_refusal "dry-run without an assumed number is refused (it must not call asc)" "needs --assume-latest-build"

echo "-- dry run"
make_fixture; STUB_GH_MODE=none run_ts --dry-run --assume-latest-build 2
expect_eq "dry-run exits 0" "$RC" 0
no_call "dry-run makes no asc call" "^asc "
no_call "dry-run never touches the keychain" "^security "
no_call "dry-run never builds" "^xcodebuild "
expect_eq "dry-run leaves no untracked files in the repo" "$(git -C "$WORK" status --porcelain --untracked-files=all)" ""
expect_eq "dry-run stays on main" "$(git -C "$WORK" rev-parse --abbrev-ref HEAD)" main
printf '%s' "$OUT" | grep -q 'Target: 3' && ok || bad "dry-run assumes 2, picks 3"
printf '%s' "$OUT" | grep -q 'build/0.1-3' && ok || bad "dry-run shows the tag"
printf '%s' "$OUT" | grep -q 'PROVISIONING_PROFILE_SPECIFIER=Meadow\\ App\\ Store' && ok || bad "dry-run shows the archive command"
make_fixture; run_ts --dry-run --assume-latest-build 1
sed -i '' 's/CURRENT_PROJECT_VERSION = 2;/CURRENT_PROJECT_VERSION = 3;/' "$WORK/App/Meadow.xcodeproj/project.pbxproj"
git -C "$WORK" commit -q -am "repo says 3"; git -C "$WORK" push -q origin main 2>/dev/null; run_ts --dry-run --assume-latest-build 2
printf '%s' "$OUT" | grep -q 'Target: 3' && printf '%s' "$OUT" | grep -q 'No bump needed' && ok || bad "repo 3 and ASC 2: uses 3 with no bump"
run_ts --dry-run --assume-latest-build 8
printf '%s' "$OUT" | grep -q 'Target: 9' && ok || bad "ASC ahead of repo: uses ASC next, never lowers"

echo "-- tag already on origin"
make_fixture; git -C "$WORK" tag build/0.1-3 HEAD; git -C "$WORK" push -q origin build/0.1-3 2>/dev/null
echo q > "$WORK/q"; git -C "$WORK" add q; git -C "$WORK" commit -q -m q; git -C "$WORK" push -q origin main 2>/dev/null
run_ts --dry-run --assume-latest-build 2
expect_refusal "refuses a tag on origin at a different commit" "already exists on origin"

echo "-- real run with stubs (repo 2, ASC next 3)"
make_fixture; BEFORE_PBX="$(git -C "$WORK" rev-parse HEAD:App/Meadow.xcodeproj/project.pbxproj)"
run_ts
expect_eq "real run succeeds" "$RC" 0
R="$WORK/docs/release/receipts/0.1-3.json"
[ -f "$R" ] && ok || bad "receipt written"
expect_eq "receipt build" "$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["build"])' "$R")" 3
expect_eq "receipt ascBuildId" "$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["ascBuildId"])' "$R")" B-1
expect_eq "receipt encryptionFlag when ASC already has it" "$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["encryptionFlag"])' "$R")" already-set
IPA="$(find "$WORK/build/release" -name '*.ipa' | head -n1)"
expect_eq "receipt ipaSha256 is the exported file's" "$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["ipaSha256"])' "$R")" "$(shasum -a 256 "$IPA" | cut -d' ' -f1)"
expect_eq "bump commit is on a release branch and main is untouched" "$(git -C "$WORK" rev-parse main)" "$(git -C "$WORK" rev-parse origin/main)"
expect_eq "bump changes only CURRENT_PROJECT_VERSION lines" "$(git -C "$WORK" diff main release/build-3 --numstat | tr -s '[:space:]' ' ')" "4 4 App/Meadow.xcodeproj/project.pbxproj "
expect_eq "bump changes exactly those lines" "$(git -C "$WORK" diff main release/build-3 -U0 | grep -E '^[+-][^+-]' | sed -E 's/^([+-]).*(CURRENT_PROJECT_VERSION = [0-9]+;).*/\1\2/' | sort | uniq -c | tr -s ' ' | sed 's/^ //' | tr '\n' ' ')" "4 +CURRENT_PROJECT_VERSION = 3; 4 -CURRENT_PROJECT_VERSION = 2; "
expect_eq "no signing change after build (tracked tree clean)" "$(git -C "$WORK" status --porcelain --untracked-files=no)" ""
git -C "$WORK" show release/build-3:App/Meadow.xcodeproj/project.pbxproj | grep -c 'CODE_SIGN_STYLE = Automatic;' | grep -qx 4 && ok || bad "signing style stays Automatic"
expect_eq "tag pushed to origin at the build commit" "$(git -C "$ORIGIN" rev-parse build/0.1-3)" "$(git -C "$WORK" rev-parse release/build-3)"
has_call "adds the build to the group" "^asc builds add-groups --build-id B-1 --group G-1"
no_call "encryption flag not set when already set" "builds update"
no_call "never submits, creates versions or touches review" "submit|review|versions|--include-sensitive|testers"
for decoy in "$DECOY_KEY" "$DECOY_ISSUER" "$DECOY_URL" "$DECOY_PW"; do
  if printf '%s' "$OUT" | grep -q "$decoy" || grep -q "$decoy" "$R"; then OUT="leaked $decoy"; bad "output and receipt hide secrets"; else ok; fi
done
grep -q -- '--keychain' "$LOG" && grep -q 'PROVISIONING_PROFILE_SPECIFIER=Meadow App Store' "$LOG" && ok || bad "archive got manual signing overrides"
[ "$BEFORE_PBX" != "" ] && ok

echo "-- real run variants"
make_fixture; STUB_ASC_ENC="" run_ts
has_call "sets the encryption flag when unset" "builds update --build-id B-1 --uses-non-exempt-encryption=false"
grep -q '"set-by-script"' "$WORK/docs/release/receipts/0.1-3.json" && ok || bad "receipt records set-by-script"
make_fixture; STUB_IN_GROUP=1 run_ts
no_call "does not add a build already in the group" "add-groups"
make_fixture; STUB_GROUP_EXISTS=0 run_ts
expect_refusal "stops when the Internal group is missing" "does not exist"
no_call "never creates groups" "add-groups"
make_fixture; STUB_ASC_STATE=INVALID run_ts
expect_refusal "fails when the build is INVALID" "did not reach VALID"
make_fixture; STUB_ASC_NEXT=9 run_ts
[ -f "$WORK/docs/release/receipts/0.1-9.json" ] && ok || bad "ASC ahead of repo ships build 9"

printf '\n%d passed, %d failed\n' "$PASSED" "$FAILED"
[ "$FAILED" -eq 0 ]
