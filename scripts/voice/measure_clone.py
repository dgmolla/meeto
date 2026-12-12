#!/usr/bin/env python3
"""The gate for a change to how the voice model makes takes (clone.py): the same 40 shipped numbers made both ways, and the longest lines for the memory peak.

Usage (inside the voice environment, through the heavy-run line; declare 8192 MiB, one model process at a time):
    python scripts/voice/measure_clone.py [--out DIR] [--variants shipped tail batch4 batch8 equal lines-shipped lines-8 equal-lines]

Every number variant makes the same 40 numbers (every 25th from 0, both tones) at seed 100, take 0, the way a first-time run does, each in a fresh process whose peak memory and time are
recorded. The takes are finished like number clips, heard once by greedy Whisper in a scratch record (never hearing.json), and each variant after `shipped` (the voice model's own
full-reference decode, one job a call) is held to it:
- the share heard right first time is no lower by more than one clip,
- the mean clip length (pace) is within 5 percent,
- decoding only the tail must give the same sound as decoding the whole reference for the very codes a take generated, by spectrogram (a vocoder with less lead-in shifts the waveform's phase a little, so the waveforms themselves differ; checked on all 40 takes in a process of its own, `equal`, so its double decode does not count in any peak or time), and must be told apart from another reading by the long lines: two different readings of the same lines (the shipped and batch takes) score 0.47 at most, the tail decode 0.98. Short numbers are often read alike twice (up to 0.99), so a numbers way passes only when the lines were compared too. A tail variant with either comparison missing fails.
The `lines-*` variants say the 8 longest lines the shipped way, in one batch of 8, and are held the same way; their peaks set render.py's memory cap and the declaration.
A variant that fails is dropped: it is not set in clone.py. Samples to compare by ear are kept in OUT/ear: `equal-X` and `batch8-X` are the same codes decoded from the whole reference and from the tail.
"""
import argparse
import json
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
import clone  # noqa: E402
import recipes  # noqa: E402
import render  # noqa: E402
from hearing import Hearing, limit_memory  # noqa: E402
from voice_common import NUMBER_BITRATE, TONES, normalise, number_clip_name, number_text  # noqa: E402

# variant: reference frames decoded (None: the whole reference), jobs a call, and which words it says.
# `shipped` and `lines-shipped` are the base the others are held to; `equal` is not a way of making takes but decodes the batch8 takes both ways, to compare them.
EQUAL, EQUAL_LINES = "equal", "equal-lines"
EQUALS = (EQUAL, EQUAL_LINES)
VARIANTS = {
    "shipped": (None, 1, "numbers"), "tail": (25, 1, "numbers"), "batch4": (25, 4, "numbers"), "batch8": (25, 8, "numbers"), EQUAL: (25, 8, "numbers"),
    "lines-shipped": (None, 1, "lines"), "lines-8": (25, 8, "lines"), EQUAL_LINES: (25, 8, "lines"),
}
BASES = {"numbers": "shipped", "lines": "lines-shipped"}
DEFAULT_RUN = ["shipped", "tail", "batch4", "batch8", EQUAL, "lines-shipped", "lines-8", EQUAL_LINES]
SEED = recipes.DEFAULT_SEED
SAMPLE_COUNT = 40
LONGEST = 8  # the longest lines say the most at once: the peak that sets the voice model's memory cap
MAX_FEWER_RIGHT = 1  # clips fewer heard right first time than the shipped path that still count as the same share
LENGTH_RATIO = (0.95, 1.05)
MATCH = 0.95  # least correlation of the log spectrograms of a take decoded from the tail and from the whole reference


def the_numbers() -> list:
    """The 40 numbers: every 25th from 0, still and ending alternating."""
    return [{"number": 25 * i, "tone": TONES[i % 2]} for i in range(SAMPLE_COUNT)]


def verdict(base: dict, var: dict, matches=None, tail: bool = False, other=None, lines_match=None) -> list:
    """Why a variant fails the gate against the shipped one; empty when it passes. A variant that decodes the tail (`tail`) needs `matches`, the least spectrogram correlation between
    its takes decoded from the tail and from the whole reference, at `MATCH` or more. That alone cannot tell a tail decode from another reading of the same words (short numbers are often
    read alike twice, up to 0.99), so it also needs the long lines' comparison: `lines_match`, their least correlation of the same kind, must be above `other`, the best correlation of
    two different readings of the same lines."""
    why = []
    if var["right"] < base["right"] - MAX_FEWER_RIGHT:
        why.append(f"heard right first time {var['right']} of {var['count']}, shipped {base['right']}")
    ratio = var["seconds"] / base["seconds"]
    if not LENGTH_RATIO[0] <= ratio <= LENGTH_RATIO[1]:
        why.append(f"mean clip length is {ratio:.2f} of the shipped path's")
    if tail:
        if matches is None:
            why.append("no comparison of the tail decode with the whole-reference decode was measured")
        elif matches < MATCH:
            why.append(f"tail-decoded audio matches the whole-reference decode only to {matches:.3f}")
        if lines_match is None or other is None:
            why.append("the long lines were not compared, and only they tell a tail decode from another reading of the same words")
        elif lines_match <= other:
            why.append(f"on the long lines the tail decode ({lines_match:.3f}) is no closer to the whole decode than another reading of the same words ({other:.3f})")
    return why


def the_lines() -> list:
    """The longest lines to say, as words."""
    lines = sorted({l.strip() for l in (Path(__file__).resolve().parent / "lines.txt").read_text().splitlines() if l.strip()}, key=len)
    return lines[-LONGEST:]


def log_spectrogram(x: np.ndarray, size: int = 1024, hop: int = 256) -> np.ndarray:
    window = np.hanning(size)
    frames = [np.abs(np.fft.rfft(x[i:i + size] * window)) for i in range(0, max(len(x) - size, 1), hop)]
    return np.log10(np.array(frames) + 1e-4)


def correlation(a: np.ndarray, b: np.ndarray) -> float:
    """How alike two takes of the same length sound: the correlation of their log spectrograms (1.0 for the same sound; an unrelated take of the same words is far lower)."""
    n = min(len(a), len(b))
    x, y = log_spectrogram(a[:n]).ravel(), log_spectrogram(b[:n]).ravel()
    return float(np.corrcoef(x, y)[0, 1])


def stage(variant: str, spec_file: str) -> int:
    """In its own process: make the takes of one variant and record its peak memory and time."""
    recipes.require_environment()
    import mlx.core as mx
    tail, batch, _ = VARIANTS[variant]
    mx.set_cache_limit(1 << 30)
    mx.set_memory_limit(render.CLONE_CAP_MIB << 20)
    from mlx_audio.tts.utils import load_model
    spec = json.loads(Path(spec_file).read_text())
    tts = load_model(recipes.CLONE_MODEL); sr = getattr(tts, "sample_rate", 24000)
    matches = []
    if variant in EQUALS:
        full = tts._decode_icl_generated_codes
        clone.use_tail(tts, tail)
        short = tts._decode_icl_generated_codes

        def both(generated, ref_codes):
            a, b = np.array(full(generated, ref_codes)), np.array(short(generated, ref_codes))
            matches.append(correlation(a, b))
            return mx.array(a)  # the take is the whole-reference decode, so equal-X and batch8-X are the same codes decoded both ways
        tts._decode_icl_generated_codes = both
    mx.reset_peak_memory()
    t0 = time.time()
    for j, samples in clone.say(tts, mx, spec["jobs"], spec["ref_audio"], spec["ref_text"], tail=None if variant in EQUALS else tail, batch=batch):
        render.write_take(Path(j["out"]), render.trim(samples, sr), sr)
    Path(spec["result"]).write_text(json.dumps({"peak_gib": mx.get_peak_memory() / 2**30, "seconds": time.time() - t0, "matches": matches}))
    return 0


def hear_stage(spec_file: str) -> int:
    recipes.require_environment()
    import mlx.core as mx
    limit_memory(mx)
    spec = json.loads(Path(spec_file).read_text())
    hearing = Hearing(path=spec["record"])
    for path in spec["files"]:
        hearing.hear(path)
    hearing.save()
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(Path(tempfile.gettempdir()) / "measure_clone"))
    ap.add_argument("--variants", nargs="+", default=DEFAULT_RUN, choices=list(VARIANTS))
    ap.add_argument("--stage", help=argparse.SUPPRESS)
    ap.add_argument("--hear-stage", help=argparse.SUPPRESS)
    ap.add_argument("--spec", help=argparse.SUPPRESS)
    args = ap.parse_args()
    if args.stage:
        return stage(args.stage, args.spec)
    if args.hear_stage:
        return hear_stage(args.hear_stage)

    out = Path(args.out); out.mkdir(parents=True, exist_ok=True)
    ref_audio = render.REFERENCE / "bright-friend.wav"
    ref_text = (render.REFERENCE / "bright-friend.txt").read_text().strip()
    record = out / "hearing.json"
    me = str(Path(__file__).resolve())
    report, files_of, takes = {}, {}, {}
    for variant in args.variants:
        vdir = out / variant; vdir.mkdir(exist_ok=True)
        if VARIANTS[variant][2] == "numbers":
            items = [(number_text(n["number"], n["tone"]), number_clip_name(n["number"], n["tone"])) for n in the_numbers()]
        else:
            items = [(text, f"line{i}") for i, text in enumerate(the_lines())]
        jobs = [{"spoken": text, "seed": SEED, "out": str(vdir / f"{name}.wav")} for text, name in items]
        (vdir / "spec.json").write_text(json.dumps({"jobs": jobs, "ref_audio": str(ref_audio), "ref_text": ref_text, "result": str(vdir / "result.json")}))
        subprocess.run([sys.executable, me, "--stage", variant, "--spec", str(vdir / "spec.json")], check=True)
        result = json.loads((vdir / "result.json").read_text())
        files = []
        for (text, name), j in zip(items, jobs):
            m4a = vdir / f"{name}.m4a"
            render.tighten(Path(j["out"]), vdir / "t.wav"); render.encode(vdir / "t.wav", m4a, NUMBER_BITRATE)
            files.append(str(m4a))
        (vdir / "hear.json").write_text(json.dumps({"files": files, "record": str(record)}))
        subprocess.run([sys.executable, me, "--hear-stage", str(vdir / "hear.json")], check=True)
        heard = Hearing(path=record)
        ok = [normalise(heard.hear(f)) == normalise(j["spoken"]) for f, j in zip(files, jobs)]
        report[variant] = {"count": len(files), "right": sum(ok), "seconds": float(np.mean([heard.seconds(f) for f in files])),
                           "peak_gib": result["peak_gib"], "time": result["seconds"], "match": min(result["matches"]) if result["matches"] else None,
                           "wrong": [f"{j['spoken']} -> {heard.hear(f)}" for f, j, good in zip(files, jobs, ok) if not good]}
        files_of[variant] = files
        takes[variant] = [j["out"] for j in jobs]

    # Two readings of the same words are what a match must be told apart from. Short numbers are often read alike twice, so only the lines separate them.
    others = {}
    for kind, (first, second) in {"numbers": ("shipped", "tail"), "lines": ("lines-shipped", "lines-8")}.items():
        if first in takes and second in takes:
            scores = [correlation(sf.read(a, dtype="float32")[0], sf.read(b, dtype="float32")[0]) for a, b in zip(takes[first], takes[second])]
            others[kind] = {"min": min(scores), "mean": float(np.mean(scores)), "max": max(scores)}
    report["other_reading"] = others
    print(f"\n{'variant':14} {'right':>6} {'mean s':>7} {'peak GiB':>9} {'time s':>7}")
    for v, r in report.items():
        if v != "other_reading":
            print(f"{v:14} {r['right']:>3}/{r['count']:<2} {r['seconds']:7.3f} {r['peak_gib']:9.2f} {r['time']:7.1f}   wrong: {r['wrong']}")
    for kind, o in others.items():
        print(f"two readings of the same {kind} sound alike to {o['min']:.3f} at least, {o['mean']:.3f} on average, {o['max']:.3f} at most (threshold {MATCH})")
    for v in EQUALS:
        if v in report:
            print(f"{v}: tail decode sounds like the whole decode to {report[v]['match']:.4f} at worst")
    for v, r in report.items():
        kind = VARIANTS.get(v, (0, 0, ""))[2]
        base = report.get(BASES.get(kind))
        if v == "other_reading" or v in BASES.values() or v in EQUALS or not base:
            continue
        equal = report.get(EQUAL if kind == "numbers" else EQUAL_LINES)
        lines_equal = report.get(EQUAL_LINES)
        why = verdict(base, r, equal["match"] if equal else None, tail=VARIANTS[v][0] is not None,
                      other=others["lines"]["max"] if "lines" in others else None, lines_match=lines_equal["match"] if lines_equal else None)
        print(f"{v}: {'PASS' if not why else 'DROP'}" + "".join(f"\n   - {w}" for w in why))
    ear = out / "ear"; ear.mkdir(exist_ok=True)
    for v, files in files_of.items():
        for i in ((1, 13, 26, 39) if VARIANTS[v][2] == "numbers" else (0, 3, 7)):
            (ear / f"{v}-{Path(files[i]).name}").write_bytes(Path(files[i]).read_bytes())
    (out / "report.json").write_text(json.dumps(report, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
