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
from voice_common import (NUMBER_MAX, PACE_BAND, TONES, in_band, name_clip_matches, name_key, name_text, normalise,  # noqa: E402
                          number_words, pace_wpm, same_sound)  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
CLIPS = ROOT / "Packages/MeadowEngine/Sources/MeadowEngine/Clips"


def seconds(path) -> float:
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)], capture_output=True, text=True, check=True)
    return float(out.stdout)


def compare_numbers(numbers, transcribe):
    """Problems with the number clips: all 0 to NUMBER_MAX in both tones, each heard as its own words (spellings of one sound, such as "Too" for "Two", count as the same)."""
    problems = []
    for tone in TONES:
        have = numbers.get(tone, {})
        for n in range(NUMBER_MAX + 1):
            info = have.get(str(n))
            if info is None:
                problems.append(f"no number clip: {n} {tone}")
            elif not (CLIPS / info["file"]).exists():
                problems.append(f"missing file {info['file']}: {n} {tone}")
            else:
                heard = transcribe(CLIPS / info["file"])
                if same_sound(heard) != same_sound(number_words(n)):  # a one-word clip such as "Two" is often written "Too"
                    problems.append(f"number differs: wanted {n} {tone}, heard {heard!r}")
        problems += [f"no number: {k} {tone}" for k in have if not (k.isdigit() and int(k) <= NUMBER_MAX)]
    return problems


def compare_names(names, listed, transcribe):
    """Problems with the name clips: each is heard as "Hi, <name>!", and none is for a name the list no longer holds. A listed name with no clip is fine (it is greeted with "Hi there!")."""
    problems = []
    by_key = {name_key(n): n for n in listed}
    for key, info in names.items():
        if key not in by_key:
            problems.append(f"no name: {key}")
        elif not (CLIPS / info["file"]).exists():
            problems.append(f"missing file {info['file']}: {key}")
        else:
            heard = transcribe(CLIPS / info["file"])
            if not name_clip_matches(heard, by_key[key]):
                problems.append(f"name differs: wanted {name_text(by_key[key])!r}, heard {heard!r}")
    return problems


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
    ap_pieces = Path(args.lines).with_name("pieces.txt")
    lines = [l.strip() for l in (Path(args.lines).read_text() + ap_pieces.read_text()).splitlines() if l.strip()]
    manifest = json.loads(Path(args.manifest).read_text())
    clips = manifest["clips"]
    def transcribe(path):
        return stt.generate(str(path), language="en").text.strip()

    names_path = Path(args.lines).with_name("names.txt")
    listed = [l.strip() for l in names_path.read_text().splitlines() if l.strip()] if names_path.exists() else []
    problems = (compare(lines, clips, transcribe) + compare_numbers(manifest.get("numbers", {}), transcribe)
                + compare_names(manifest.get("names", {}), listed, transcribe))
    for p in problems:
        print(p)
    print(f"{len(clips)} clips and {sum(len(v) for v in manifest.get('numbers', {}).values())} number clips and {len(manifest.get('names', {}))} of {len(listed)} listed name clips, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
