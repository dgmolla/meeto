#!/usr/bin/env python3
"""Word-for-word check: transcribe every shipped clip and compare it to the line the manifest says it speaks.

Usage (inside the voice environment): python scripts/voice/check.py [--lines scripts/voice/lines.txt] [--manifest PATH]
Exits 1 and names each clip whose words differ or whose pace is outside the band, each line with no clip and each clip with no line.
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from voice_common import PACE_BAND, in_band, normalise, pace_wpm  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
CLIPS = ROOT / "Packages/MeadowEngine/Sources/MeadowEngine/Clips"


def seconds(path) -> float:
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)], capture_output=True, text=True, check=True)
    return float(out.stdout)


def compare(lines, clips, transcribe, seconds=seconds):
    """Problems found, as strings. `transcribe(path)` returns the text heard in a clip, `seconds(path)` its length."""
    problems = [f"no clip: {t}" for t in lines if t not in clips]
    problems += [f"no line: {t}" for t in clips if t not in set(lines)]
    for text, info in clips.items():
        path = CLIPS / info["file"]
        if not path.exists():
            problems.append(f"missing file {info['file']}: {text}")
            continue
        heard = transcribe(path)
        wpm = pace_wpm(text, seconds(path))
        if normalise(heard) != normalise(text):
            problems.append(f"differs: wanted {text!r}, heard {heard!r}")
        elif not in_band(text, wpm):
            problems.append(f"pace {wpm:.0f} words a minute, outside {PACE_BAND[0]}-{PACE_BAND[1]}: {text}")
    return problems


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--lines", default=str(Path(__file__).resolve().parent / "lines.txt"))
    ap.add_argument("--manifest", default=str(CLIPS / "manifest.json"))
    args = ap.parse_args()
    import mlx.core as mx
    from mlx_audio.stt import load as load_stt
    mx.set_cache_limit(1 << 30)
    stt = load_stt("mlx-community/whisper-large-v3-turbo-asr-fp16")
    lines = [l.strip() for l in Path(args.lines).read_text().splitlines() if l.strip()]
    clips = json.loads(Path(args.manifest).read_text())["clips"]
    def transcribe(path):
        return stt.generate(str(path), language="en").text.strip()

    problems = compare(lines, clips, transcribe)
    for p in problems:
        print(p)
    print(f"{len(clips)} clips, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
