#!/bin/bash
# compose.sh <raw dir> <out dir>
# <raw dir> holds iphone/f1..f8.png and ipad/f1..f8.png, written by the review-capture tests in
# App/MeadowUITests/AppStoreCaptureUITests.swift. Writes <out dir>/iphone-1..8.png (1320x2868) and ipad-1..8.png (2064x2752).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
RAW="$(cd "$1" && pwd)"; mkdir -p "$2"; OUT="$(cd "$2" && pwd)"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
for d in iphone ipad; do for f in 1 2 3 4 5 6 7 8; do
  [ -f "$RAW/$d/f$f.png" ] || { echo "compose: missing capture $RAW/$d/f$f.png" >&2; exit 1; }
done; done
# Frame 5 ends in a footnote the sheet cuts mid-line: trim the capture above it.
python3 -I "$HERE/crop_sheet.py" "$RAW/ipad/f5.png" "$RAW/ipad/crop-f5.png" 38
for i in 6 7; do python3 -I "$HERE/crop_sheet.py" "$RAW/ipad/f$i.png" "$RAW/ipad/crop-f$i.png"; done
PROFILE="$(mktemp -d)"; trap 'rm -rf "$PROFILE"' EXIT
dims() { [ "$1" = iphone ] && echo 1320,2868 || echo 2064,2752; }
# Render beside the output and move into place, so a failed render never replaces a committed frame.
for d in iphone ipad; do
  for f in 1 2 3 4 5 6 7 8; do
    TMP="$OUT/.render-$d-$f.png"
    "$CHROME" --headless=new --disable-gpu --hide-scrollbars --user-data-dir="$PROFILE" --no-first-run \
      --allow-file-access-from-files --force-device-scale-factor=1 --window-size="$(dims $d)" --virtual-time-budget=3000 \
      --screenshot="$TMP" "file://$HERE/compose.html?d=$d&f=$f&raw=file://$RAW" >/dev/null 2>"$PROFILE/chrome.log" \
      && [ -s "$TMP" ] || { echo "compose: render of $d frame $f failed" >&2; tail -5 "$PROFILE/chrome.log" >&2; rm -f "$TMP"; exit 1; }
    mv "$TMP" "$OUT/$d-$f.png"
  done
done
ls "$OUT"
