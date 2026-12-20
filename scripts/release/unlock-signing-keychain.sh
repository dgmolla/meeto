#!/usr/bin/env bash
# Unlocks the Meadow signing keychain for a release run. A secrets manager injects its password
# as MEADOW_SIGNING_KEYCHAIN_PASSWORD for this one program only; the meadow-release skill says how.
# The password goes to `security -i` on stdin, never on a command line, and is never printed.
#
# Usage (as an injected program, never with the password typed in a shell):
#   scripts/release/unlock-signing-keychain.sh
set -euo pipefail

KEYCHAIN="${MEADOW_SIGNING_KEYCHAIN:-$HOME/Library/Keychains/meadow-signing.keychain-db}"
BOUND="${MEADOW_KEYCHAIN_TIMEOUT:-20}"

[ -n "${MEADOW_SIGNING_KEYCHAIN_PASSWORD:-}" ] \
  || { printf 'unlock: STOP: no keychain password was injected.\n' >&2; exit 1; }

# security -i reads one quoted command per line; escape the two characters that end a quoted word.
pw="$MEADOW_SIGNING_KEYCHAIN_PASSWORD"
unset MEADOW_SIGNING_KEYCHAIN_PASSWORD # so security and perl do not inherit it
pw="${pw//\\/\\\\}"
pw="${pw//\"/\\\"}"

rc=0
printf 'unlock-keychain -p "%s" "%s"\n' "$pw" "$KEYCHAIN" \
  | perl -e '$SIG{ALRM} = "DEFAULT"; alarm shift; exec @ARGV or exit 127' "$BOUND" security -i >/dev/null 2>&1 || rc=$?
unset pw

case "$rc" in
  0) printf 'unlock: signing keychain unlocked.\n' ;;
  142) printf 'unlock: STOP: unlocking timed out after %s s.\n' "$BOUND" >&2; exit 1 ;;
  *) printf 'unlock: STOP: the keychain did not unlock; check the kept password.\n' >&2; exit 1 ;;
esac
