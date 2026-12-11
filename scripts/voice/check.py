#!/usr/bin/env python3
"""Word-for-word check: read the words in every shipped clip from the hearing record and compare them to the line the manifest says it speaks.

Usage (inside the voice environment): python scripts/voice/check.py [--lines scripts/voice/lines.txt] [--manifest PATH] [--spot 100]
A file is heard only when its bytes are not in the hearing record (hearing.py, which also holds each clip's length), plus a random spot check of --spot files the record already holds, heard again
to see that the record still stands. Declare CHECK_MEMORY_MIB (3.5 GB) in the heavy-run line.
Exits 1 and names each clip whose words differ or whose pace is outside the band, each line with no clip and each clip with no line.
"""
import argparse
import json
import random
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hearing import CHECK_MEMORY_MIB, Hearing, file_sha256, limit_memory  # noqa: E402
from voice_common import NUMBER_MAX, PACE_BAND, TONES, in_band, normalise, number_words, pace_wpm, same_sound  # noqa: E402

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


def spot_check(hearing, paths, count, rng=random):
    """Hear `count` random files the record already held and compare them to the record. Files heard this run are fresh already and are not drawn."""
    held = [p for p in paths if file_sha256(p) not in hearing.fresh]
    problems = []
    for path in rng.sample(held, min(count, len(held))):
        recorded, now = hearing.hear(path), hearing.listen(path)
        if normalise(recorded) != normalise(now):  # as compare() judges a line, so a hearing that would change a verdict is reported
            problems.append(f"spot check: {path.name} was recorded as {recorded!r} and is now heard as {now!r}")
    return problems


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--lines", default=str(Path(__file__).resolve().parent / "lines.txt"))
    ap.add_argument("--manifest", default=str(CLIPS / "manifest.json"))
    ap.add_argument("--spot", type=int, default=100, help="how many already-heard files to hear again (a number above the clip count hears them all)")
    args = ap.parse_args()
    import mlx.core as mx
    limit_memory(mx, CHECK_MEMORY_MIB)
    hearing = Hearing()
    ap_pieces = Path(args.lines).with_name("pieces.txt")
    lines = [l.strip() for l in (Path(args.lines).read_text() + ap_pieces.read_text()).splitlines() if l.strip()]
    manifest = json.loads(Path(args.manifest).read_text())
    clips = manifest["clips"]
    numbers = manifest.get("numbers", {})

    def transcribe(path):
        text = hearing.hear(path)
        hearing.save()  # a stopped run keeps what it heard; writes only after a file was heard
        return text

    problems = compare(lines, clips, transcribe, hearing.seconds) + compare_numbers(numbers, transcribe)
    paths = [CLIPS / v["file"] for v in clips.values()] + [CLIPS / v["file"] for t in numbers.values() for v in t.values()]
    paths = [p for p in paths if p.exists()]
    new = len(hearing.new)
    spot = spot_check(hearing, paths, args.spot)
    problems += spot
    if not problems:  # a record kept while clips fail is not pruned, so a fix and a re-run does not hear the rest again
        hearing.prune({file_sha256(p) for p in paths})
    hearing.save()
    for p in problems:
        print(p)
    print(f"{len(clips)} clips and {sum(len(v) for v in numbers.values())} number clips: {len(paths) - new} read from the record, "
          f"{new} heard new, {len(hearing.fresh) - new} heard again as a spot check, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
