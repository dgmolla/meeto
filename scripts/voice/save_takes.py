#!/usr/bin/env python3
"""Save the original take of every shipped voice clip in the take store, so no later re-finish or rebuild has to make a new reading of a clip kids hear.

The shipped clips were made one clip a call at their own seed and take, with the whole reference decoded: the base code before clone.py. This script remakes each clip's take
that way (render.py's clone step with no tail and one job a call), finishes it exactly as render.py finishes a take, and compares the result with the shipped file.
A take is stored, under the key its clip's manifest entry gives it, only when its finished file is the shipped clip again (see sounds_the_same). A take that is not
is left out and named: it is a different reading from the one kids hear, and the take store must never hold one. Nothing here writes a clip or the manifest.

Usage (from the repository root, inside the voice environment, run through the heavy-run line declaring what --plan says):
    python scripts/voice/save_takes.py --plan            # count the takes to save and print the memory to declare; load no model
    python scripts/voice/save_takes.py --sample 40       # save and check a spread of 40 first
    python scripts/voice/save_takes.py                   # every shipped clip whose take is not in the store yet; a rerun resumes
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
import recipes  # noqa: E402
import render  # noqa: E402
from voice_common import NUMBER_MAX  # noqa: E402

GROUP = 100  # takes made, finished and compared in one model process before they are stored, so a stopped run keeps what it saved
MIN_CORRELATION = 0.99  # the same take, finished the same way, decodes to the same waveform; another take of the same words does not (it is near 0)
MAX_SECONDS_APART = 0.02
SAVE_MEMORY_MIB = 8192  # the one-a-call whole-reference way peaks at 6.9 GiB on the longest lines (README), above render.py's batched cap; measure_clone.py declares the same for it
MODEL_CAP_MIB = 7168  # held to this in the model's process, a GiB under the declaration
SECONDS_PER_OLD_TAKE = 2.5  # measured: the one-a-call way made 40 numbers in 97.6 s


def decode(path: Path, rate: int = 24000) -> np.ndarray:
    tmp = Path(tempfile.mkdtemp())
    try:
        wav = tmp / "a.wav"
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(path), "-ar", str(rate), "-ac", "1", str(wav)], check=True)
        return sf.read(wav, dtype="float32")[0]
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def sounds_the_same(shipped: np.ndarray, made: np.ndarray, rate: int = 24000) -> tuple:
    """(matches, correlation, seconds apart): two decoded clips are the same take when they are as long (within MAX_SECONDS_APART) and their waveforms correlate."""
    apart = abs(len(shipped) - len(made)) / rate
    n = min(len(shipped), len(made))
    a, b = shipped[:n].astype(np.float64), made[:n].astype(np.float64)
    norm = np.linalg.norm(a) * np.linalg.norm(b)
    corr = float(a @ b / norm) if norm else 0.0
    return corr >= MIN_CORRELATION and apart <= MAX_SECONDS_APART, corr, apart


def spread(items: list, count: int, group=lambda item: None) -> list:
    """`count` items spread evenly, an equal share from each group (a line, a number in each tone) so a sample holds every kind; a group smaller than its share gives all it has."""
    groups = {}
    for item in items:
        groups.setdefault(group(item), []).append(item)
    if count >= len(items):
        return items
    chosen, left = [], count
    for i, members in enumerate(sorted(groups.values(), key=len)):
        share = left // (len(groups) - i)
        picked = members if share >= len(members) else [members[k * len(members) // share] for k in range(share)]
        chosen += picked; left -= len(picked)
    return [item for item in items if item in chosen]


def kind_of(job: dict):
    return job["key"][1] if job["kind"] == "number" else "line"


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--lines", default=str(Path(__file__).resolve().parent / "lines.txt"))
    ap.add_argument("--pieces", default=str(Path(__file__).resolve().parent / "pieces.txt"))
    ap.add_argument("--numbers", default=f"0-{NUMBER_MAX}", help="range of numbers, such as 0-999, or none")
    ap.add_argument("--plan", action="store_true", help="count the takes to save and print the memory to declare, then stop")
    ap.add_argument("--sample", type=int, help="save only this many takes, spread over the missing ones")
    ap.add_argument("--rejects", help="a folder to keep the finished files of takes that did not match, to listen to")
    args = ap.parse_args(argv)

    pieces = render.read_list(args.pieces)
    lines = render.read_list(args.lines) + [p for p in pieces if p not in render.read_list(args.lines)]
    manifest = json.loads((render.CLIPS / "manifest.json").read_text())
    clips = manifest.get("clips", {})
    numbers = {t: dict(manifest.get("numbers", {}).get(t, {})) for t in manifest.get("numbers", {})}
    store = recipes.take_store()
    ref_audio = render.REFERENCE / "bright-friend.wav"
    ref_text = (render.REFERENCE / "bright-friend.txt").read_text().strip()
    reference = recipes.reference_key(ref_audio, ref_text)

    jobs = recipes.make_jobs(pieces, lines, recipes.number_range(args.numbers))
    todo = recipes.shipped_without_take(jobs, clips, numbers, store, reference, render.CLIPS)
    if args.sample:
        todo = spread(todo, args.sample, kind_of)
    memory = SAVE_MEMORY_MIB if todo else recipes.FINISH_MEMORY_MIB
    print(f"{len(jobs)} shipped clips: {len(todo)} takes to save, about {len(todo) * SECONDS_PER_OLD_TAKE / 60:.0f} min\ndeclare {memory} MiB in the heavy-run line", flush=True)
    if args.plan or not todo:
        return 0

    store.mkdir(parents=True, exist_ok=True)
    saved, rejected, started = 0, [], time.time()
    with tempfile.TemporaryDirectory() as tmp_name:
        tmp = Path(tmp_name)
        for first in range(0, len(todo), GROUP):
            group = todo[first:first + GROUP]
            raw = tmp / "raw"; raw.mkdir(exist_ok=True)
            for j in group:
                j["raw"] = raw / f"{j['name']}.wav"
            render.run_stage("clone", {"ref_audio": str(ref_audio), "ref_text": ref_text, "tail": None, "batch": 1, "cap_mib": MODEL_CAP_MIB,
                                       "jobs": [{"spoken": j["spoken"], "seed": j["seed"], "out": str(j["raw"])} for j in group]}, tmp)

            def check(j: dict) -> tuple:
                render.finish_take(j, j["raw"], tmp)
                entry = recipes.entry_of(j, clips, numbers)
                shipped = decode(render.CLIPS / entry["file"])
                return sounds_the_same(shipped, decode(tmp / f"{j['name']}.m4a"))

            with ThreadPoolExecutor(render.FINISH_WORKERS) as pool:
                verdicts = list(pool.map(check, group))
            for j, (same, corr, apart) in zip(group, verdicts):
                if same:
                    out = store / f"{recipes.clone_key(j['spoken'], j['seed'], reference, j['version'])}.wav"
                    part = out.with_suffix(".part")
                    shutil.copyfile(j["raw"], part)
                    os.replace(part, out)
                    saved += 1
                else:
                    rejected.append((j["key"], corr, apart))
                    if args.rejects:
                        Path(args.rejects).mkdir(parents=True, exist_ok=True)
                        shutil.copyfile(tmp / f"{j['name']}.m4a", Path(args.rejects) / f"{j['name']}.m4a")
                (tmp / f"{j['name']}.m4a").unlink(missing_ok=True)
            shutil.rmtree(raw, ignore_errors=True)
            low = min((c for _, c, _ in verdicts), default=1.0)
            print(f"[{min(first + GROUP, len(todo))}/{len(todo)}] saved {saved}, not the shipped take {len(rejected)}, lowest match {low:.4f}, {(time.time() - started) / 60:.1f} min", flush=True)
    if rejected:
        print("takes that did not match their shipped clip, not saved (key, correlation, seconds apart):", *[f"  {k} {c:.4f} {a:.3f}" for k, c, a in rejected], sep="\n")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
