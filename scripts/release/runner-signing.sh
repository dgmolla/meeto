#!/usr/bin/env bash
# Signing on a GitHub runner: a throwaway keychain holding the distribution certificate, and the
# App Store profile fetched with asc. It refuses to run anywhere else, so it can never touch the
# keychains of a person's Mac.
#
# Usage: scripts/release/runner-signing.sh setup|cleanup
# setup needs MEADOW_P12_BASE64, MEADOW_P12_PASSWORD and asc's ASC_* variables, and exports
# MEADOW_SIGNING_KEYCHAIN to later steps.
set -euo pipefail

PROFILE_NAME="Meadow App Store"

die() { printf 'runner-signing: STOP: %s\n' "$*" >&2; exit 1; }

[ "${GITHUB_ACTIONS:-}" = true ] || die "This only runs on a GitHub runner."
: "${RUNNER_TEMP:?}"
KEYCHAIN="$RUNNER_TEMP/meadow-signing.keychain-db"
P12="$RUNNER_TEMP/meadow-signing.p12"
PROFILE="$RUNNER_TEMP/meadow.mobileprovision"
PROFILE_DIRS=("$HOME/Library/MobileDevice/Provisioning Profiles" "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles")

profile_uuid() { security cms -D -i "$PROFILE" | plutil -extract UUID raw -o - -; }

setup() {
  : "${MEADOW_P12_BASE64:?}" "${MEADOW_P12_PASSWORD:?}" "${GITHUB_ENV:?}"
  local password id uuid dir
  password="$(openssl rand -hex 24)"
  (umask 077; printf '%s' "$MEADOW_P12_BASE64" | base64 --decode > "$P12")
  security create-keychain -p "$password" "$KEYCHAIN"
  security set-keychain-settings -lut 21600 "$KEYCHAIN"
  security unlock-keychain -p "$password" "$KEYCHAIN"
  security import "$P12" -f pkcs12 -k "$KEYCHAIN" -P "$MEADOW_P12_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
  # Without the partition list codesign asks for the password in a dialog nobody can answer.
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$KEYCHAIN" >/dev/null
  security list-keychains -d user -s "$KEYCHAIN" "$HOME/Library/Keychains/login.keychain-db"
  rm -f "$P12"

  id="$(asc profiles list --profile-type IOS_APP_STORE --profile-state ACTIVE --paginate \
    | python3 -I -c 'import json,sys
ids=[p["id"] for p in json.load(sys.stdin)["data"] if p["attributes"]["name"]==sys.argv[1]]
print(ids[0] if len(ids)==1 else "")' "$PROFILE_NAME")"
  [ -n "$id" ] || die "Expected exactly one active App Store profile named '$PROFILE_NAME'."
  asc profiles download --id "$id" --output "$PROFILE" >/dev/null
  uuid="$(profile_uuid)"
  for dir in "${PROFILE_DIRS[@]}"; do
    mkdir -p "$dir"
    cp "$PROFILE" "$dir/$uuid.mobileprovision"
  done
  printf 'MEADOW_SIGNING_KEYCHAIN=%s\n' "$KEYCHAIN" >> "$GITHUB_ENV"
  printf 'runner-signing: keychain and profile ready.\n'
}

cleanup() {
  local dir uuid
  [ ! -e "$KEYCHAIN" ] || security delete-keychain "$KEYCHAIN"
  if [ -f "$PROFILE" ]; then
    uuid="$(profile_uuid)"
    for dir in "${PROFILE_DIRS[@]}"; do
      rm -f "${dir:?}/${uuid:?}.mobileprovision"
    done
  fi
  rm -f "$P12" "$PROFILE"
  printf 'runner-signing: keychain and key files removed.\n'
}

case "${1:-}" in
  setup) setup ;;
  cleanup) cleanup ;;
  *) die "Usage: scripts/release/runner-signing.sh setup|cleanup" ;;
esac
