#!/usr/bin/env bash
# One-command Meadow ship to the Internal TestFlight group: check, number, tag,
# archive, export, upload, wait for processing, add to the group, write a receipt.
# It never submits for App Review, creates an App Store version or releases.
# See .claude/skills/meadow-release/SKILL.md for the four release states.
#
# A real run happens on a GitHub runner (.github/workflows/testflight.yml), which makes its own
# signing keychain; no Mac of a person holds one.
#
# Usage: scripts/release/testflight.sh [--dry-run [--assume-latest-build N]] [--help]
#
# Dry-run runs the safety checks, computes the build number without calling asc,
# prints the exact commands, and stops before archive. It makes no archive, signing,
# upload or asc call and writes only to a temp dir (the project gate it runs does
# build the app into the ignored .build/ folder).
set -euo pipefail

# Not secrets: the team ID and the profile name may appear in code and output.
ASC_APP_ID="${MEADOW_ASC_APP_ID:-6841773084}"
TEAM_ID="62462MS3TC"
PROFILE_NAME="Meadow App Store"
GITHUB_REPO="${MEADOW_GITHUB_REPO:-dgmolla/meeto}"
GROUP_NAME="${MEADOW_TESTFLIGHT_GROUP:-Internal}"
KEYCHAIN="${MEADOW_SIGNING_KEYCHAIN:-}"
# The check run of the job this script runs in: it is still in progress, so it cannot count.
OWN_CHECK="${MEADOW_OWN_CHECK:-}"
WAIT_TIMEOUT="${MEADOW_WAIT_TIMEOUT:-40m}"
SCHEME="Meadow"
PROJECT_REL="App/Meadow.xcodeproj"
PBXPROJ_REL="$PROJECT_REL/project.pbxproj"

if [ -n "${MEADOW_REPO_ROOT:-}" ]; then
  ROOT="$MEADOW_REPO_ROOT"
else
  ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
fi

DRY_RUN=0
ASSUME_LATEST="${MEADOW_ASSUME_LATEST_BUILD:-}"

UPLOADED=0; BUMP_BRANCH=""; LOCAL_TAG=""; UPLOAD_NOTE=""
START_REF=""

die() { printf 'testflight: STOP: %s\n' "$*" >&2; exit 1; }

# The branch name the working copy started on, or the commit when it started detached. The run
# returns here on success and when it undoes a failure before the upload. A task's working copy
# cannot check out main while the project folder holds it, so the run never assumes main exists.
capture_start_ref() {
  START_REF="$(git -C "$ROOT" symbolic-ref -q --short HEAD)" \
    || START_REF="$(git -C "$ROOT" rev-parse HEAD)"
}

# Runs on every exit. Before the upload starts, a failed run undoes its own local branch and
# tag so the next run starts clean. From the moment the upload starts, those are the only
# references to the commit behind a build number App Store Connect may already hold
# (--wait keeps running after the binary has reached Apple), so they are kept.
on_exit() {
  local rc=$?
  trap - EXIT
  if [ "$rc" -ne 0 ] && [ "$DRY_RUN" = 0 ]; then
    if [ "$UPLOADED" = 1 ]; then
      printf 'testflight: The build %s. Do not reuse its build number; check App Store Connect before running the workflow again.\n' "$UPLOAD_NOTE" >&2
    else
      if [ -n "$BUMP_BRANCH" ]; then
        git -C "$ROOT" checkout -q -f "$START_REF" 2>/dev/null || true
        git -C "$ROOT" branch -q -D "$BUMP_BRANCH" 2>/dev/null || true
      fi
      [ -z "$LOCAL_TAG" ] || git -C "$ROOT" tag -d "$LOCAL_TAG" >/dev/null 2>&1 || true
      [ -z "$BUMP_BRANCH$LOCAL_TAG" ] || printf 'testflight: Undid this run'"'"'s local branch and tag; the working copy is back on %s.\n' "$START_REF" >&2
    fi
  fi
  exit "$rc"
}

say() { printf '%s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
# A runner is gone after its run, so a failure has to show why in the run's own log.
show_log_end() { tail -n 60 "$1" >&2; }
show_cmd() { printf '  $ '; printf '%q ' "$@"; printf '\n'; }

usage() {
  cat <<'USAGE'
Usage: scripts/release/testflight.sh [--dry-run [--assume-latest-build N]] [--help]

Ships origin/main to the Internal TestFlight group. HEAD must equal origin/main, on any
branch or detached. A real run uploads without a card only when the upload rule in
.claude/skills/meadow-release/SKILL.md ("Who may do what") allows it; otherwise the captain
approves it on a card first. Real runs belong to the TestFlight workflow, which sets
MEADOW_SIGNING_KEYCHAIN.

  --dry-run               Run the safety checks, show every command, stop before
                          archive. Makes no archive, signing, upload or asc call;
                          writes only to a temp dir (the gate builds into .build/).
  --assume-latest-build N With --dry-run: pretend App Store Connect's latest build
                          number is N (or set MEADOW_ASSUME_LATEST_BUILD).
  --help                  This text.

Environment: MEADOW_SIGNING_KEYCHAIN (required in a real run), MEADOW_OWN_CHECK (the GitHub
check run of the job running this script, left out of the checks),
MEADOW_TESTFLIGHT_GROUP (default Internal), MEADOW_WAIT_TIMEOUT,
MEADOW_KEYCHAIN_TIMEOUT (default 20 s, the keychain check), MEADOW_ASC_TIMEOUT (default 120 s,
the first asc call).
There is no flag that skips a safety check.
USAGE
}

# ---- Pure helpers (unit-tested by sourcing this file) -----------------------

# Never lower or reuse a number: the larger of ASC's next number and the project's.
target_build_number() {
  local asc_next="$1" repo_current="$2"
  if [ "$asc_next" -gt "$repo_current" ]; then echo "$asc_next"; else echo "$repo_current"; fi
}

tag_name() { printf 'build/%s-%s' "$1" "$2"; }

# State of a check-runs response: none | ok | pending | failing. The optional argument names a
# GitHub Actions check run to leave out.
checks_state() {
  python3 -I -c '
import json, sys
own = sys.argv[1]
# The UI tests workflow reports and blocks nothing, so its eight "UI tests (...)" checks, pending or red, never hold an upload.
runs = [r for r in json.load(sys.stdin).get("check_runs", [])
        if not (own and r.get("name") == own and (r.get("app") or {}).get("slug") == "github-actions")
        and not r.get("name", "").startswith("UI tests (")]
if not runs:
    print("none"); sys.exit()
state = "ok"
for r in runs:
    if r.get("status") != "completed":
        if state == "ok": state = "pending"
    elif r.get("conclusion") not in ("success", "neutral", "skipped"):
        state = "failing"
print(state)
' "${1:-}"
}

# First value stored under KEY anywhere in the JSON on stdin; empty when absent or null.
json_find() {
  python3 -I -c '
import json, sys
key = sys.argv[1]
def walk(o):
    if isinstance(o, dict):
        if key in o and not isinstance(o[key], (dict, list)):
            return o[key]
        for v in o.values():
            r = walk(v)
            if r is not None: return r
    elif isinstance(o, list):
        for v in o:
            r = walk(v)
            if r is not None: return r
    return None
try:
    data = json.load(sys.stdin)
except ValueError:
    sys.exit(1)
r = walk(data)
if r is not None: print(str(r).lower() if isinstance(r, bool) else r)
' "$1"
}

# "id<TAB>name" for every object with an id and a name (top-level or under attributes).
json_groups() {
  python3 -I -c '
import json, sys
def walk(o):
    if isinstance(o, dict):
        name = o.get("name") or (o.get("attributes") or {}).get("name")
        if "id" in o and name:
            print("%s\t%s" % (o["id"], name))
        for v in o.values(): walk(v)
    elif isinstance(o, list):
        for v in o: walk(v)
try:
    walk(json.load(sys.stdin))
except ValueError:
    sys.exit(1)
'
}

receipt_json() {
  python3 -I -c '
import json, sys
keys = ["version","build","commit","tag","ipaSha256","ascBuildId","processingState","internalGroup","encryptionFlag","uploadedAt","xcode","asc"]
d = dict(zip(keys, sys.argv[1:]))
d["build"] = int(d["build"])
print(json.dumps(d, indent=2))
' "$@"
}

project_values() { # NAME -> distinct values in the project file, one per line
  grep -E "^[[:space:]]*$1 = " "$ROOT/$PBXPROJ_REL" | sed -E "s/^[[:space:]]*$1 = ([^;]*);.*/\1/" | sort -u
}

single_value() {
  local name="$1" vals
  vals="$(project_values "$name")"
  [ -n "$vals" ] || die "$name not found in $PBXPROJ_REL."
  [ "$(printf '%s\n' "$vals" | wc -l | tr -d ' ')" = 1 ] || die "$name has more than one value in $PBXPROJ_REL; make them agree first."
  printf '%s' "$vals"
}

# ---- Safety checks ----------------------------------------------------------

check_clean_tree() {
  [ -z "$(git -C "$ROOT" status --porcelain --untracked-files=no)" ] \
    || die "The working tree has uncommitted changes to tracked files. Commit or discard them first."
}

check_main_current() {
  # Any HEAD is shippable as long as it is the commit origin/main points at: a local branch
  # (main or another) or a detached HEAD.
  git -C "$ROOT" fetch --quiet origin main || die "Could not fetch origin/main."
  [ "$(git -C "$ROOT" rev-parse HEAD)" = "$(git -C "$ROOT" rev-parse origin/main)" ] \
    || die "HEAD is not equal to origin/main: main has moved past this commit, or the commit is not on main."
}

check_gate() {
  say "Running the project gate (scripts/verify.sh)..."
  local log
  log="$(mktemp "${TMPDIR:-/tmp}/meadow-gate.XXXXXX")"
  if ! (cd "$ROOT" && scripts/verify.sh) >"$log" 2>&1; then
    show_log_end "$log"
    rm -f "$log"
    die "scripts/verify.sh failed; its last lines are above."
  fi
  rm -f "$log"
}

check_github_checks() {
  local sha body state
  sha="$(git -C "$ROOT" rev-parse HEAD)"
  body="$(gh api "repos/$GITHUB_REPO/commits/$sha/check-runs?per_page=100" 2>/dev/null)" \
    || die "Could not read GitHub checks for HEAD. Check that the GitHub token may read checks (the workflow job needs checks: read)."
  state="$(printf '%s' "$body" | checks_state "$OWN_CHECK")"
  case "$state" in
    ok) say "GitHub checks for HEAD: all passed." ;;
    none) say "GitHub reports no checks for HEAD." ;;
    pending) die "GitHub checks for HEAD are still running. Wait for them." ;;
    *) die "GitHub checks for HEAD are failing." ;;
  esac
}

# Runs a command and kills it after the given seconds (exit 142, SIGALRM). macOS has no timeout(1),
# and a keychain query that waits on a prompt never returns on its own.
run_bounded() { # seconds command... -> its exit status, or 142 when cut off
  local secs="$1"; shift
  perl -e '$SIG{ALRM} = "DEFAULT"; alarm shift; exec @ARGV or exit 127' "$secs" "$@"
}

check_keychain() {
  # Reads keychain settings only; never a password. A locked or missing keychain fails,
  # and a query that waits on a prompt is cut off rather than held for good.
  local rc=0
  [ -n "$KEYCHAIN" ] || die "MEADOW_SIGNING_KEYCHAIN is not set. Uploads run in the TestFlight workflow (.github/workflows/testflight.yml)."
  run_bounded "${MEADOW_KEYCHAIN_TIMEOUT:-20}" security show-keychain-info "$KEYCHAIN" >/dev/null 2>&1 || rc=$?
  case "$rc" in
    0) ;;
    142) die "Reading the signing keychain timed out; it is waiting on a prompt." ;;
    *) die "The signing keychain is locked or missing." ;;
  esac
}

# ---- Build steps ------------------------------------------------------------

write_export_options() { # dir bundle_id -> path
  local bundle="$2" path="$1/ExportOptions.plist"
  cat > "$path" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>signingStyle</key><string>manual</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>signingCertificate</key><string>Apple Distribution</string>
  <key>provisioningProfiles</key>
  <dict><key>$bundle</key><string>$PROFILE_NAME</string></dict>
</dict>
</plist>
PLIST
  plutil -lint "$path" >/dev/null || die "Generated ExportOptions.plist is invalid."
  printf '%s' "$path"
}

# Signing overrides reach every target when passed on the command line, and the package's
# resource bundle (MeadowEngine_MeadowEngine) rejects a provisioning profile. So the values
# are keyed by bundle id: only the app's id resolves them; every other target falls back
# to its own project settings via $(inherited).
write_signing_xcconfig() { # dir bundle_id -> path
  local key path="$1/signing.xcconfig"
  key="$(printf '%s' "$2" | sed -E 's/[^A-Za-z0-9]/_/g')"
  cat > "$path" <<XCC
MEADOW_STYLE_$key = Manual
MEADOW_PROFILE_$key = $PROFILE_NAME
MEADOW_IDENTITY_$key = Apple Distribution
CODE_SIGN_STYLE = \$(MEADOW_STYLE_\$(PRODUCT_BUNDLE_IDENTIFIER:identifier):default=\$(inherited))
PROVISIONING_PROFILE_SPECIFIER = \$(MEADOW_PROFILE_\$(PRODUCT_BUNDLE_IDENTIFIER:identifier):default=\$(inherited))
CODE_SIGN_IDENTITY = \$(MEADOW_IDENTITY_\$(PRODUCT_BUNDLE_IDENTIFIER:identifier):default=\$(inherited))
OTHER_CODE_SIGN_FLAGS = --keychain "$KEYCHAIN"
XCC
  printf '%s' "$path"
}

# Sets ARCHIVE_CMD, EXPORT_CMD and EXPORT_DIR, writing the two signing files they name.
prepare_build() { # build_dir bundle_id
  local archive="$1/Meadow.xcarchive" opts xcconfig
  EXPORT_DIR="$1/export"
  opts="$(write_export_options "$1" "$2")"
  xcconfig="$(write_signing_xcconfig "$1" "$2")"
  ARCHIVE_CMD=(xcodebuild archive -project "$ROOT/$PROJECT_REL" -scheme "$SCHEME"
    -configuration Release -destination 'generic/platform=iOS' -archivePath "$archive"
    -xcconfig "$xcconfig")
  EXPORT_CMD=(xcodebuild -exportArchive -archivePath "$archive" -exportPath "$EXPORT_DIR" -exportOptionsPlist "$opts")
}

# Signs and exports without uploading; sets IPA.
archive_and_export() { # build_dir bundle_id
  prepare_build "$1" "$2"
  "${ARCHIVE_CMD[@]}" >"$1/archive.log" 2>&1 || { show_log_end "$1/archive.log"; die "Archive failed. See $1/archive.log."; }
  "${EXPORT_CMD[@]}" >"$1/export.log" 2>&1 || { show_log_end "$1/export.log"; die "Export failed. See $1/export.log."; }
  IPA="$(find "$EXPORT_DIR" -maxdepth 1 -name '*.ipa' | head -n1)"
  [ -n "$IPA" ] || die "Export produced no .ipa."
  check_no_signing_changes
}

bump_build_number() { # target
  local target="$1" branch="release/build-$1"
  git -C "$ROOT" show-ref --verify --quiet "refs/heads/$branch" && die "Local branch $branch already exists."
  git -C "$ROOT" checkout --quiet -b "$branch"
  BUMP_BRANCH="$branch"
  sed -i '' -E "s/^([[:space:]]*CURRENT_PROJECT_VERSION = )[0-9]+;/\1$target;/" "$ROOT/$PBXPROJ_REL"
  git -C "$ROOT" add "$PBXPROJ_REL"
  git -C "$ROOT" commit --quiet -m "chore(release): set build number to $target (local, not pushed to main)"
}

check_tag_free() { # tag commit
  local remote
  remote="$(git -C "$ROOT" ls-remote --tags origin "refs/tags/$1" | cut -f1)" \
    || die "Could not read tags from origin."
  if [ -n "$remote" ] && [ "$remote" != "$2" ]; then
    die "Tag $1 already exists on origin at a different commit. Pick a new build number."
  fi
}

check_no_signing_changes() {
  local changed
  changed="$(git -C "$ROOT" status --porcelain --untracked-files=no)"
  [ -z "$changed" ] || die "The build changed tracked files (signing must stay out of git): $(printf '%s' "$changed" | tr '\n' ';')"
  [ "$(grep -c 'CODE_SIGN_STYLE = Automatic;' "$ROOT/$PBXPROJ_REL")" = "$(grep -c 'CODE_SIGN_STYLE' "$ROOT/$PBXPROJ_REL")" ] \
    || die "The project's signing style is no longer Automatic."
}

main() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1 ;;
      --assume-latest-build) shift; ASSUME_LATEST="${1:-}"; [ -n "$ASSUME_LATEST" ] || die "--assume-latest-build needs a number." ;;
      --help|-h) usage; exit 0 ;;
      *) usage >&2; die "Unknown argument: $1" ;;
    esac
    shift
  done
  if [ -n "$ASSUME_LATEST" ]; then
    [ "$DRY_RUN" = 1 ] || die "--assume-latest-build only works with --dry-run."
    case "$ASSUME_LATEST" in ''|*[!0-9]*) die "The assumed build number must be a whole number." ;; esac
  elif [ "$DRY_RUN" = 1 ]; then
    die "--dry-run makes no asc call, so it needs --assume-latest-build N."
  fi

  # A real run reaches codesign and a keychain, which on a person's Mac can raise a password prompt.
  [ "$DRY_RUN" = 1 ] || [ "${GITHUB_ACTIONS:-}" = true ] \
    || die "A real run happens only in the TestFlight workflow (.github/workflows/testflight.yml). Here, use --dry-run."

  capture_start_ref
  trap on_exit EXIT
  trap 'exit 130' INT TERM
  step "1. Safety checks"
  check_clean_tree
  check_main_current
  check_gate
  check_github_checks
  if [ "$DRY_RUN" = 1 ]; then
    say "Signing keychain check skipped in dry-run (a dry run never touches the keychain)."
  else
    check_keychain
    say "Signing keychain is readable."
  fi

  local version current asc_next target commit tag bundle tmp build_dir
  version="$(single_value MARKETING_VERSION)"
  current="$(single_value CURRENT_PROJECT_VERSION)"
  bundle="$(project_values PRODUCT_BUNDLE_IDENTIFIER | grep -v 'UITests$' | head -n1)"

  step "2. Build number (never reused, never lowered)"
  if [ "$DRY_RUN" = 1 ]; then
    asc_next=$((ASSUME_LATEST + 1))
    say "Assumed latest build on App Store Connect: $ASSUME_LATEST (no asc call made)."
  else
    # asc can wait on a prompt for its key; this call runs before anything is committed or tagged.
    # asc's own status is read on its own: with pipefail, a pipeline reports json_find's failure first.
    local asc_out asc_rc=0
    asc_out="$(run_bounded "${MEADOW_ASC_TIMEOUT:-120}" asc builds next-build-number --app "$ASC_APP_ID" --version "$version" --platform IOS)" \
      || asc_rc=$?
    [ "$asc_rc" -ne 142 ] || die "asc did not answer within ${MEADOW_ASC_TIMEOUT:-120} s; App Store Connect may be slow or unreachable."
    [ "$asc_rc" -eq 0 ] || die "asc could not report the next build number."
    asc_next="$(printf '%s' "$asc_out" | json_find nextBuildNumber || true)"
    case "$asc_next" in ''|*[!0-9]*) die "Could not read the next build number from asc." ;; esac
  fi
  target="$(target_build_number "$asc_next" "$current")"
  say "Project build: $current. ASC next: $asc_next. Target: $target (version $version)."
  tag="$(tag_name "$version" "$target")"

  if [ "$DRY_RUN" = 1 ]; then
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/meadow-release-dry.XXXXXX")"
    build_dir="$tmp"
    commit="$(git -C "$ROOT" rev-parse HEAD)"
    if [ "$target" -gt "$current" ]; then
      say "Would commit locally on branch release/build-$target: CURRENT_PROJECT_VERSION $current -> $target (4 lines)."
      commit="<new local commit on top of $commit>"
    else
      say "No bump needed."
    fi
  else
    build_dir="$ROOT/build/release/$version-$target"
    mkdir -p "$build_dir"
    if [ "$target" -gt "$current" ]; then
      bump_build_number "$target"
      say "Committed the bump locally on release/build-$target."
    fi
    commit="$(git -C "$ROOT" rev-parse HEAD)"
  fi

  step "3. Tag $tag"
  check_tag_free "$tag" "$commit"
  if [ "$DRY_RUN" = 1 ]; then
    say "Would tag $commit as $tag and push the tag after the upload succeeds."
  else
    git -C "$ROOT" tag "$tag" "$commit" 2>/dev/null || die "Local tag $tag already exists. Delete it or pick a new build number."
    LOCAL_TAG="$tag"
  fi

  step "4. Archive and export (manual Release signing applied at build time only)"
  if [ "$DRY_RUN" = 1 ]; then
    prepare_build "$build_dir" "$bundle"
    show_cmd "${ARCHIVE_CMD[@]}"
    show_cmd "${EXPORT_CMD[@]}"
    step "5-9. Upload, wait, encryption flag, group, receipt (would run)"
    show_cmd asc builds upload --app "$ASC_APP_ID" --ipa "<ipa>" --wait
    show_cmd asc builds wait --build-id "<id>" --timeout "$WAIT_TIMEOUT" --fail-on-invalid
    show_cmd asc builds info --build-id "<id>"
    show_cmd asc builds update --build-id "<id>" --uses-non-exempt-encryption=false "(only if unset)"
    show_cmd asc testflight groups list --app "$ASC_APP_ID" --name "$GROUP_NAME" --internal
    show_cmd asc builds add-groups --build-id "<id>" --group "<group id>" "(only if not already a member)"
    say "Would write docs/release/receipts/$version-$target.json (not committed)."
    say ""
    say "Dry run complete: stopped before archive. Nothing was archived, signed or uploaded, no asc call was made, and nothing was written outside $tmp (the gate may have built into .build/)."
    rm -rf "$tmp"
    return 0
  fi

  archive_and_export "$build_dir" "$bundle"
  local ipa="$IPA"
  say "Exported $(basename "$ipa"); the project's tracked files are unchanged."

  step "5. Upload"
  local up_json build_id ipa_sha
  ipa_sha="$(shasum -a 256 "$ipa" | cut -d' ' -f1)"
  UPLOADED=1
  UPLOAD_NOTE="may have reached App Store Connect as build $target (local tag $tag)"
  up_json="$(asc builds upload --app "$ASC_APP_ID" --ipa "$ipa" --wait)" || die "Upload failed. Do not retry with the same build number until you check App Store Connect."
  build_id="$(printf '%s' "$up_json" | json_find buildId)" || build_id=""
  if [ -z "$build_id" ]; then
    build_id="$(asc builds info --app "$ASC_APP_ID" --build-number "$target" --version "$version" --platform IOS | json_find id)" || build_id=""
  fi
  [ -n "$build_id" ] || die "Uploaded, but could not find the build id. Look it up in App Store Connect."
  UPLOAD_NOTE="$build_id is already uploaded and tagged $tag"
  say "Uploaded. ASC build id: $build_id"
  git -C "$ROOT" push --quiet origin "refs/tags/$tag" || die "Upload succeeded but pushing tag $tag failed."

  step "6. Wait for VALID"
  asc builds wait --build-id "$build_id" --timeout "$WAIT_TIMEOUT" --fail-on-invalid >/dev/null \
    || die "The build did not reach VALID (invalid, failed or timed out). Check App Store Connect."
  local info state enc
  info="$(asc builds info --build-id "$build_id")" || die "Could not read the build's details from asc."
  state="$(printf '%s' "$info" | json_find processingState)" || die "asc's build details were not readable."
  [ "$state" = VALID ] || die "Processing state is '${state:-unknown}', not VALID."
  say "Processed: VALID."

  step "7. Encryption flag"
  enc="$(printf '%s' "$info" | json_find usesNonExemptEncryption)" || die "asc's build details were not readable."
  local enc_note
  if [ -z "$enc" ]; then
    asc builds update --build-id "$build_id" --uses-non-exempt-encryption=false >/dev/null \
      || die "Could not set the encryption flag."
    enc_note="set-by-script"
  else
    enc_note="already-set"
  fi
  say "Encryption flag: $enc_note."

  step "8. Internal group"
  local group_id members
  group_id="$(asc testflight groups list --app "$ASC_APP_ID" --name "$GROUP_NAME" --internal | json_groups | awk -F'\t' -v n="$GROUP_NAME" '$2==n {print $1; exit}')" \
    || die "Could not read TestFlight groups from asc."
  [ -n "$group_id" ] || die "No internal TestFlight group named '$GROUP_NAME'. This script only uses internal groups and never creates groups or testers."
  members="$(asc builds groups list --build-id "$build_id" | json_groups | cut -f1)" \
    || die "Could not read the build's groups from asc."
  if printf '%s\n' "$members" | grep -qx "$group_id"; then
    say "Build is already in $GROUP_NAME."
  else
    asc builds add-groups --build-id "$build_id" --group "$group_id" >/dev/null || die "Could not add the build to $GROUP_NAME."
    say "Added the build to $GROUP_NAME."
  fi

  step "9. Receipt"
  local receipt="$ROOT/docs/release/receipts/$version-$target.json"
  mkdir -p "$(dirname "$receipt")"
  receipt_json "$version" "$target" "$commit" "$tag" "$ipa_sha" "$build_id" "$state" "$GROUP_NAME" "$enc_note" \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$(xcodebuild -version | head -n1)" "$(asc --version | head -n1)" > "$receipt"
  say "Wrote $receipt (not committed)."

  git -C "$ROOT" checkout --quiet "$START_REF"
  say ""
  say "Done: uploaded, processed and in $GROUP_NAME. Not submitted, not released."
  if [ -n "$BUMP_BRANCH" ]; then
    say "Next: record build $target in a small PR titled 'chore(release): record build $target' with the receipt"
    say "and the CURRENT_PROJECT_VERSION bump (local branch $BUMP_BRANCH, tag $tag)."
  else
    say "Next: record build $target in a small PR titled 'chore(release): record build $target' with the receipt (tag $tag)."
  fi
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi
