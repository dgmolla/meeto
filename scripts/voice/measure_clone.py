#!/usr/bin/env python3
"""The gate for a change to how the voice model makes takes (clone.py): the same 40 shipped numbers made both ways.

Usage (inside the voice environment, through the heavy-run line; declare 8192 MiB):
    python scripts/voice/measure_clone.py [--out DIR] [--variants shipped tail batch4 batch8 batch8-cache256 equal]

Every variant makes the same 40 numbers (every 25th from 0, both tones) at seed 100, take 0, the way a first-time run does, each in a fresh process whose peak memory and time are
recorded. The takes are finished like number clips, heard once by greedy Whisper in a scratch record (never hearing.json), and each variant after `shipped` (the voice model's own
full-reference decode, one job a call) is held to it:
- the share heard right first time is no lower by more than one clip,
- the mean clip length (pace) is within 5 percent,
- decoding only the tail must give the same sound as decoding the whole reference for the very codes a take generated, by spectrogram (a vocoder with less lead-in shifts the waveform's phase a little, so the waveforms themselves differ; checked on all 40 takes in a process of its own, `equal`, so its double decode does not count in any peak or time).
A variant that fails is dropped: it is not set in clone.py. Samples to compare by ear are kept in OUT/ear. The run prints the table and each variant's peak memory, from which
render.py's memory declaration is set.
"""
import argparse
import json
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import clone  # noqa: E402
import recipes  # noqa: E402
import render  # noqa: E402
from hearing import Hearing, limit_memory  # noqa: E402
from voice_common import NUMBER_BITRATE, TONES, normalise, number_clip_name, number_text  # noqa: E402

# variant: (reference frames decoded, jobs a call, MLX cache MiB)
VARIANTS = {"shipped": (None, 1, 1024), "tail": (25, 1, 1024), "batch4": (25, 4, 1024), "batch8": (25, 8, 1024), "batch8-cache256": (25, 8, 256)}
EQUAL = "equal"  # not a way of making takes: decodes the batch8 takes both ways, to compare them
VARIANTS[EQUAL] = (25, 8, 1024)
SEED = recipes.DEFAULT_SEED
SAMPLE_COUNT = 40
MAX_FEWER_RIGHT = 1  # clips fewer heard right first time than the shipped path that still count as the same share
LENGTH_RATIO = (0.95, 1.05)
MATCH = 0.95  # least correlation of the log spectrograms of a take decoded from the tail and from the whole reference


def the_numbers() -> list:
    """The 40 numbers: every 25th from 0, still and ending alternating."""
    return [{"number": 25 * i, "tone": TONES[i % 2]} for i in range(SAMPLE_COUNT)]


def verdict(base: dict, var: dict, matches=None) -> list:
    """Why a variant fails the gate against the shipped one; empty when it passes. `matches` is the least correlation between a take decoded from the tail and from the whole reference, for a variant that decodes the tail."""
    why = []
    if var["right"] < base["right"] - MAX_FEWER_RIGHT:
        why.append(f"heard right first time {var['right']} of {var['count']}, shipped {base['right']}")
    ratio = var["seconds"] / base["seconds"]
    if not LENGTH_RATIO[0] <= ratio <= LENGTH_RATIO[1]:
        why.append(f"mean clip length is {ratio:.2f} of the shipped path's")
    if matches is not None and matches < MATCH:
        why.append(f"tail-decoded audio matches the whole-reference decode only to {matches:.3f}")
    return why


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
    tail, batch, cache_mib = VARIANTS[variant]
    mx.set_cache_limit(cache_mib << 20)
    mx.set_memory_limit(render.CLONE_CAP_MIB << 20)
    from mlx_audio.tts.utils import load_model
    spec = json.loads(Path(spec_file).read_text())
    tts = load_model(recipes.CLONE_MODEL); sr = getattr(tts, "sample_rate", 24000)
    matches = []
    if variant == EQUAL:
        full = tts._decode_icl_generated_codes
        clone.use_tail(tts, tail)
        short = tts._decode_icl_generated_codes

        def both(generated, ref_codes):
            a, b = np.array(full(generated, ref_codes)), np.array(short(generated, ref_codes))
            matches.append(correlation(a, b))
            return mx.array(b)
        tts._decode_icl_generated_codes = both
    mx.reset_peak_memory()
    t0 = time.time()
    for j, samples in clone.say(tts, mx, spec["jobs"], spec["ref_audio"], spec["ref_text"], tail=None if variant == EQUAL else tail, batch=batch):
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
    ap.add_argument("--variants", nargs="+", default=["shipped", "tail", "batch8", "batch8-cache256", EQUAL], choices=list(VARIANTS))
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
    numbers = the_numbers()
    record = out / "hearing.json"
    me = str(Path(__file__).resolve())
    report = {}
    for variant in args.variants:
        vdir = out / variant; vdir.mkdir(exist_ok=True)
        jobs = [{"spoken": number_text(n["number"], n["tone"]), "seed": SEED, "out": str(vdir / f"{number_clip_name(n['number'], n['tone'])}.wav")} for n in numbers]
        (vdir / "spec.json").write_text(json.dumps({"jobs": jobs, "ref_audio": str(ref_audio), "ref_text": ref_text, "result": str(vdir / "result.json")}))
        subprocess.run([sys.executable, me, "--stage", variant, "--spec", str(vdir / "spec.json")], check=True)
        result = json.loads((vdir / "result.json").read_text())
        files = []
        for n, j in zip(numbers, jobs):
            m4a = vdir / f"{number_clip_name(n['number'], n['tone'])}.m4a"
            render.tighten(Path(j["out"]), vdir / "t.wav"); render.encode(vdir / "t.wav", m4a, NUMBER_BITRATE)
            files.append(str(m4a))
        (vdir / "hear.json").write_text(json.dumps({"files": files, "record": str(record)}))
        subprocess.run([sys.executable, me, "--hear-stage", str(vdir / "hear.json")], check=True)
        heard = Hearing(path=record)
        ok = [normalise(heard.hear(f)) == normalise(j["spoken"]) for f, j in zip(files, jobs)]
        report[variant] = {"count": len(files), "right": sum(ok), "seconds": float(np.mean([heard.seconds(f) for f in files])),
                           "peak_gib": result["peak_gib"], "time": result["seconds"], "match": min(result["matches"]) if result["matches"] else None,
                           "wrong": [f"{j['spoken']} -> {heard.hear(f)}" for f, j, good in zip(files, jobs, ok) if not good]}

    print(f"\n{'variant':8} {'right':>6} {'mean s':>7} {'peak GiB':>9} {'time s':>7}")
    for v, r in report.items():
        print(f"{v:8} {r['right']:>3}/{r['count']:<2} {r['seconds']:7.3f} {r['peak_gib']:9.2f} {r['time']:7.1f}   wrong: {r['wrong']}")
    base = report.get("shipped")
    match = report[EQUAL]["match"] if EQUAL in report else None
    for v, r in report.items():
        if not base or v in ("shipped", EQUAL):
            continue
        why = verdict(base, r, match if VARIANTS[v][0] else None)
        print(f"{v}: {'PASS' if not why else 'DROP'}" + (f" (tail decode sounds like the whole decode to {match:.4f} at worst)" if match is not None and VARIANTS[v][0] else "") + "".join(f"\n   - {w}" for w in why))
    ear = out / "ear"; ear.mkdir(exist_ok=True)
    for v in report:
        for n in (numbers[1], numbers[13], numbers[26], numbers[39]):
            name = f"{number_clip_name(n['number'], n['tone'])}.m4a"
            (ear / f"{v}-{name}").write_bytes((out / v / name).read_bytes())
    (out / "report.json").write_text(json.dumps(report, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
