#!/usr/bin/env python3
"""Word-for-word check: transcribe every shipped clip and compare it to the line the manifest says it speaks.

Usage (inside the voice environment): python scripts/voice/check.py [--lines scripts/voice/lines.txt] [--manifest PATH]
Exits 1 and names each clip whose words differ, each line with no clip and each clip with no line.
"""
import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from voice_common import normalise  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
CLIPS = ROOT / "Packages/MeadowEngine/Sources/MeadowEngine/Clips"


def compare(lines, clips, transcribe):
    """Problems found, as strings. `transcribe(path)` returns the words heard in a clip."""
    problems = [f"no clip: {t}" for t in lines if t not in clips]
    problems += [f"no line: {t}" for t in clips if t not in set(lines)]
    for text, info in clips.items():
        path = CLIPS / info["file"]
        if not path.exists():
            problems.append(f"missing file {info['file']}: {text}")
            continue
        heard = transcribe(path)
        if normalise(heard) != normalise(text):
            problems.append(f"differs: wanted {text!r}, heard {heard!r}")
    return problems


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--lines", default=str(Path(__file__).resolve().parent / "lines.txt"))
    ap.add_argument("--manifest", default=str(CLIPS / "manifest.json"))
    args = ap.parse_args()
    from mlx_audio.stt import load as load_stt
    stt = load_stt("mlx-community/whisper-large-v3-turbo-asr-fp16")
    lines = [l.strip() for l in Path(args.lines).read_text().splitlines() if l.strip()]
    clips = json.loads(Path(args.manifest).read_text())["clips"]
    problems = compare(lines, clips, lambda p: stt.generate(str(p), language="en").text.strip())
    for p in problems:
        print(p)
    print(f"{len(clips)} clips, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
