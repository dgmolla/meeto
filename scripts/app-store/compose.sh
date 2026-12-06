#!/bin/bash
# compose.sh <raw dir> <out dir>
# <raw dir> holds iphone/f1..f8.png and ipad/f1..f8.png, written by the review-capture tests in
# App/MeadowUITests/AppStoreCaptureUITests.swift. Writes <out dir>/iphone-1..8.png (1320x2868) and ipad-1..8.png (2064x2752).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
RAW="$(cd "$1" && pwd)"; mkdir -p "$2"; OUT="$(cd "$2" && pwd)"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
for i in 5 6 7; do python3 -I "$HERE/crop_sheet.py" "$RAW/ipad/f$i.png" "$RAW/ipad/crop-f$i.png"; done
PROFILE="$(mktemp -d)"; trap 'rm -rf "$PROFILE"' EXIT
dims() { [ "$1" = iphone ] && echo 1320,2868 || echo 2064,2752; }
for d in iphone ipad; do
  for f in 1 2 3 4 5 6 7 8; do
    "$CHROME" --headless=new --disable-gpu --hide-scrollbars --user-data-dir="$PROFILE" --no-first-run \
      --allow-file-access-from-files --force-device-scale-factor=1 --window-size="$(dims $d)" --virtual-time-budget=3000 \
      --screenshot="$OUT/$d-$f.png" "file://$HERE/compose.html?d=$d&f=$f&raw=file://$RAW" >/dev/null 2>&1
  done
done
ls "$OUT"
