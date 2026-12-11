#!/bin/bash
# Fails if a listing field in docs/release/app-store/listing.md is over Apple's limit.
set -euo pipefail
cd "$(dirname "$0")/../.."
python3 -I - <<'PY'
import re, sys
text = open("docs/release/app-store/listing.md", encoding="utf-8").read()
limits = {"name": 30, "subtitle": 30, "promo": 170, "keywords": 100, "description": 4000, "whatsnew": 4000}
bad = 0
for key, limit in limits.items():
    m = re.search(r"```text %s\n(.*?)\n```" % key, text, re.S)
    if not m:
        print("missing field:", key); bad += 1; continue
    n = len(m.group(1))
    print("%-12s %4d / %d" % (key, n, limit))
    if n > limit:
        bad += 1
sys.exit(1 if bad else 0)
PY
