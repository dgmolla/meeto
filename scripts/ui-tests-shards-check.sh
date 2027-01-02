#!/usr/bin/env bash
# Fails when a UI test class is not in scripts/ui-test-shards.txt, is listed twice or in a shard
# that does not exist, or when the file names a class that is gone: a class missing there would run
# on no shard and no check would show it.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/ui-tests-lib.sh"
# Attributes and modifiers may come before `class` (`@MainActor final class`, `public final class`).
classes="$(grep -hE '^[[:space:]]*(@[A-Za-z]+[[:space:]]+)*((public|internal|open|final)[[:space:]]+)*class [A-Za-z0-9_]+[[:space:]]*:[^{]*XCTestCase' "$ROOT"/App/MeadowUITests/*.swift | sed -E 's/.*class ([A-Za-z0-9_]+).*/\1/' | sort)"
listed="$(grep -vE '^(#|$)' "$ROOT/scripts/ui-test-shards.txt" | awk '{print $1}' | sort)"
status=0
if [ "$classes" != "$listed" ]; then
  echo "ui-test-shards.txt and the UI test classes differ:" >&2
  diff <(echo "$classes") <(echo "$listed") >&2 || true
  status=1
fi
if grep -vE '^(#|$)' "$ROOT/scripts/ui-test-shards.txt" | grep -vqE "^[A-Za-z0-9_]+ [1-$UI_SHARDS]$"; then
  echo "ui-test-shards.txt has a line that is not '<class> <shard 1-$UI_SHARDS>'" >&2
  status=1
fi
[ "$status" -eq 0 ] && echo "ui test shards: every class is on one shard"
exit "$status"
