#!/usr/bin/env python3
"""Render Bee's fixed lines as AAC clips, check each by transcribing it back, and write the manifest.

Usage (from the repository root, inside the voice environment; see scripts/voice/README.md):
    python scripts/voice/render.py --plan      # print the work, time and memory to declare; load no model
    python scripts/voice/render.py [--lines scripts/voice/lines.txt] [--only TEXT ...] [--max-takes 8]

A clip is kept only when Whisper hears exactly the line's words and its pace lands in the band (voice_common.PACE_BAND).
The clone speaks faster than a child can follow, so each take is slowed toward PACE_TARGET (counted with the pause Speaker leaves after a
sentence) with a pitch-preserving time stretch to no less than MIN_TEMPO of its speed (a deeper stretch smears speech). A take whose words differ, or whose pace is still outside the band after that stretch, is made again, up to eight takes.
Template pieces (scripts/voice/pieces.txt: the words between numbers, such as "plus") are rendered as lines are, except that one with a number after it is said with a comma added (voice_common.piece_text) so the voice keeps going; it is then cut tight to their speech (tighten) like the number clips, because they are joined inside a sentence. Numbers 0 to 999 are rendered in two tones, still going ("forty seven,") and ending ("forty seven."), at the clone's own pace, and checked by their words alone.

Each step is keyed by its recipe (recipes.py), so a run makes only what changed: a clip whose recipe is current is skipped, a take already in the take store is never cloned again, and a file Whisper has already heard is not heard again.
The voice model runs in one process, Whisper in another, and this script, which loads neither, runs ffmpeg between them. Models run on this Mac only; the app ships the clips.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
import clone  # noqa: E402
import recipes  # noqa: E402
from hearing import CHECK_MEMORY_MIB, Hearing, file_sha256, limit_memory  # noqa: E402
from voice_common import (NUMBER_BITRATE, NUMBER_MAX, TONES, VOICE_NAME, ends_lower, in_band, normalise,  # noqa: E402
                          pace_wpm, tempo_for)

ROOT = Path(__file__).resolve().parents[2]
CLIPS = ROOT / "Packages/MeadowEngine/Sources/MeadowEngine/Clips"
REFERENCE = Path(__file__).resolve().parent / "reference"
BATCH = 50  # clips cloned, finished and heard before the manifest is saved
CLONE_CAP_MIB = 6656  # measured peaks (measure_clone.py, probes): 8 numbers a call 5.3 GiB, the 8 longest lines in one call 6.1; the old one-at-a-time way peaked at 6.4 and 6.9
FINISH_WORKERS = 6  # ffmpeg runs at a time; finishing costs 15 to 20 ms a clip at this width
def stretch(src: Path, dst: Path, tempo: float) -> None:
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(src), "-af", f"rubberband=tempo={tempo:.4f}:formant=preserved",
                    "-ar", "24000", "-ac", "1", str(dst)], check=True)


def encode(wav: Path, out: Path, bitrate: str = "48k") -> None:
    """AAC in an m4a, mono, matched loudness. 48 kbit/s keeps a few hundred sentences, and the same for the two thousand number clips, so the voice does not change at a number."""
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav), "-af", "loudnorm=I=-18:TP=-1.5:LRA=9",
                    "-ar", "24000", "-ac", "1", "-c:a", "aac", "-b:a", bitrate, "-movflags", "+faststart", "-vn", str(out)], check=True)


def trim(x: np.ndarray, sr: int, thr: float = 0.006) -> np.ndarray:
    idx = np.where(np.abs(x) > thr)[0]
    if not len(idx):
        return x
    pad = np.zeros(int(sr * 0.08), np.float32)
    return np.concatenate([pad, x[max(idx[0] - int(sr * 0.01), 0): idx[-1] + int(sr * 0.02)], pad])


def tighten(src: Path, dst: Path, thr: float = 0.006) -> None:
    """Cut a take to its speech with a hair of silence at each end. Clips joined inside a sentence ("plus", "forty seven") must not carry the 0.08 s pads
    that trim() leaves for lines, or each join grows by about 0.2 s and is heard as a break between sentences."""
    x, sr = sf.read(src, dtype="float32")
    idx = np.where(np.abs(x) > thr)[0]
    if len(idx):
        x = x[max(idx[0] - int(sr * 0.015), 0): idx[-1] + int(sr * 0.03)]
    sf.write(dst, x, sr)


def write_take(out: Path, samples, sr: int) -> None:
    """Put a take in the store whole: written under a name only this writer has, then renamed, so two tasks cloning one take never write one file
    and a run stopped mid-write leaves no half take under a recipe's name."""
    fd, part = tempfile.mkstemp(suffix=".part", dir=out.parent)
    os.close(fd)
    sf.write(part, samples, sr, format="WAV")
    os.replace(part, out)


def finish_take(job: dict, raw: Path, tmp: Path) -> float:
    """Slow, cut, loudness and AAC from a raw take into tmp/<name>.m4a; returns the tempo used."""
    m4a, tempo, step = tmp / f"{job['name']}.m4a", 1.0, tmp / f"{job['name']}.wav"
    if job["kind"] == "line":
        tempo = tempo_for(job["spoken"], sf.info(raw).frames / sf.info(raw).samplerate)
        stretch(raw, step, tempo)
        if job["join"]:
            tighten(step, step)
        encode(step, m4a)
    else:
        tighten(raw, step); encode(step, m4a, NUMBER_BITRATE)
    return tempo


def read_list(path: str) -> list:
    return [l.strip() for l in Path(path).read_text().splitlines() if l.strip()] if Path(path).exists() else []


def clone_stage(job_file: str) -> int:
    """Runs in its own process: say each job's words with the voice model and write the raw take, then exit so the model's memory goes back."""
    recipes.require_environment()
    import mlx.core as mx
    mx.set_cache_limit(1 << 30)  # do not let MLX's cache grow past 1 GB on top of a model
    from mlx_audio.tts.utils import load_model
    spec = json.loads(Path(job_file).read_text())
    mx.set_memory_limit(spec.get("cap_mib", CLONE_CAP_MIB) << 20)  # the old way's longest lines peak above the batched way's cap (save_takes.py)
    tts = load_model(recipes.CLONE_MODEL); sr = getattr(tts, "sample_rate", 24000)
    # save_takes.py asks for the old way (no tail, one job a call) to remake a shipped take; a run of render.py takes the defaults.
    for j, samples in clone.say(tts, mx, spec["jobs"], spec["ref_audio"], spec["ref_text"], tail=spec.get("tail", clone.TAIL_FRAMES), batch=spec.get("batch", clone.BATCH_SIZE)):
        write_take(Path(j["out"]), trim(samples, sr), sr)
    print(f"  voice model peak {mx.get_peak_memory() / 2**30:.1f} GiB", flush=True)
    return 0


def hear_stage(job_file: str) -> int:
    """Runs in its own process: hear each file once with Whisper, record the words, then exit."""
    recipes.require_environment()
    import mlx.core as mx
    limit_memory(mx, CHECK_MEMORY_MIB)
    spec = json.loads(Path(job_file).read_text())
    hearing = Hearing(path=spec["record"]) if spec.get("record") else Hearing()  # render_whole.py keeps its own record
    for path in spec["files"]:
        hearing.hear(path)
        hearing.save()
    print(f"  Whisper peak {mx.get_peak_memory() / 2**30:.1f} GiB", flush=True)
    return 0


def run_stage(name: str, payload: dict, tmp: Path) -> None:
    """Run one model step in a fresh process, so the voice model and Whisper never share memory or outlive their step."""
    job_file = tmp / f"{name}.json"
    job_file.write_text(json.dumps(payload))
    subprocess.run([sys.executable, str(Path(__file__).resolve()), f"--stage-{name}", str(job_file)], check=True)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--lines", default=str(Path(__file__).resolve().parent / "lines.txt"))
    ap.add_argument("--pieces", default=str(Path(__file__).resolve().parent / "pieces.txt"))
    ap.add_argument("--numbers", default=f"0-{NUMBER_MAX}", help="range of numbers to render, such as 0-999, or none")
    ap.add_argument("--only", nargs="*", help="run just these lines, even when a clip exists")
    ap.add_argument("--seed", type=int, help=f"first random seed of the takes of the clips made, {recipes.DEFAULT_SEED} unless given; another one makes another reading of the same words, for a clip heard wrong inside a sentence. A clip kept earlier keeps its own seed and take unless this is given")
    ap.add_argument("--max-takes", type=int, default=8)
    ap.add_argument("--plan", action="store_true", help="print the clone, finish and hear work, its time and the memory to declare, then stop")
    ap.add_argument("--stage-clone", metavar="JOBS", help=argparse.SUPPRESS)
    ap.add_argument("--stage-hear", metavar="JOBS", help=argparse.SUPPRESS)
    args = ap.parse_args(argv)
    if args.stage_clone:
        return clone_stage(args.stage_clone)
    if args.stage_hear:
        return hear_stage(args.stage_hear)

    pieces = read_list(args.pieces)
    lines = read_list(args.lines) + [p for p in pieces if p not in read_list(args.lines)]
    manifest_path = CLIPS / "manifest.json"
    manifest = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
    clips = manifest.get("clips", {})
    numbers = {t: dict(manifest.get("numbers", {}).get(t, {})) for t in TONES}
    store = recipes.take_store()
    ref_audio = REFERENCE / "bright-friend.wav"
    ref_text = (REFERENCE / "bright-friend.txt").read_text().strip()
    reference = recipes.reference_key(ref_audio, ref_text)

    all_jobs = recipes.make_jobs(pieces, lines, recipes.number_range(args.numbers))
    only = set(args.only or [])
    jobs = [j for j in all_jobs if j["key"] in only] if only else all_jobs
    seed, reseed = (args.seed if args.seed is not None else recipes.DEFAULT_SEED), args.seed is not None
    todo_jobs = recipes.todo_jobs(jobs, clips, numbers, CLIPS, reference, force=bool(only))
    if args.plan:
        todo = recipes.plan(todo_jobs, clips, numbers, store, seed, reference, reseed, CLIPS)
        print(recipes.format_plan(todo, len(all_jobs), len(all_jobs) - len(todo_jobs)))
        return 0

    CLIPS.mkdir(parents=True, exist_ok=True); store.mkdir(parents=True, exist_ok=True)
    hearing = Hearing()

    def stamp(job: dict) -> None:
        """A clip finished before recipes existed was made from the default seed, the first clone version and the first finish: record them and the recipe they give.
        The recipe is the one it was made with, never the current FINISH_VERSION's: a run stamps after it has chosen its jobs, so a clip a bump should finish again, and this run did not, must still read as not current afterwards."""
        entry = recipes.entry_of(job, clips, numbers)
        if entry and "recipe" not in entry and (CLIPS / entry["file"]).exists():
            entry["seed"] = entry.get("seed", recipes.DEFAULT_SEED)
            entry["clone"] = recipes.LEGACY_CLONE_VERSION
            entry["recipe"] = recipes.recipe_of(job, entry, reference)

    for j in all_jobs:
        stamp(j)
    for j in todo_jobs:
        entry = recipes.entry_of(j, clips, numbers)
        j["seed"], j["t0"] = recipes.start(entry, seed, reseed)  # a kept clip is made again from its own take
        j["kept"] = recipes.is_kept(entry, reseed, CLIPS)
        j["clone0"] = recipes.usable_version(entry, reseed, j["kept"], store, j["spoken"], j["seed"] + j["t0"], reference)  # and from the clone version that take was made at, while it is in the store

    def kept_take_missing(j: dict) -> bool:
        return j["kept"] and not (store / f"{recipes.clone_key(j['spoken'], j['seed'] + j['t0'], reference, j['clone0'])}.wav").exists()

    # A kept clip is never replaced by a new reading: when its own take is not in the store, cloning it again would be one (a batch cannot reproduce a take alone), so it stays as it is.
    left = [j for j in todo_jobs if kept_take_missing(j)]
    if left:
        print(f"{len(left)} kept clips left as they are: their takes are not in the take store ({store})", flush=True)
    todo_jobs = [j for j in todo_jobs if j not in left]
    print(f"{len(todo_jobs)} of {len(all_jobs)} clips to make", flush=True)

    def save() -> None:
        body = {"voice": VOICE_NAME, "recipes": {"clone": recipes.CLONE_VERSION, "finish": recipes.FINISH_VERSION},
                "clips": dict(sorted(clips.items())),
                "numbers": {t: dict(sorted(numbers[t].items(), key=lambda kv: int(kv[0]))) for t in TONES}}
        manifest_path.write_text(json.dumps(body, indent=1, ensure_ascii=False) + "\n")

    def version(j: dict, t: int) -> int:
        """The kept take keeps its own clone version; every take made after it is made, and keyed, at the current one."""
        return j["clone0"] if t == j["t0"] else recipes.CLONE_VERSION

    def take_path(j: dict, t: int) -> Path:
        return store / f"{recipes.clone_key(j['spoken'], j['seed'] + t, reference, version(j, t))}.wav"

    def finish(j: dict, t: int, tmp: Path) -> float:
        return finish_take(j, take_path(j, t), tmp)

    def judge(j: dict, t: int, tempo: float, tmp: Path) -> bool:
        """Read the finished file's words from the hearing record and keep the clip, moving it into the clips folder, when they and the pace are right."""
        text, m4a = j["spoken"], tmp / f"{j['name']}.m4a"
        heard, seconds = hearing.hear(m4a), hearing.seconds(m4a)
        same = normalise(heard) == normalise(text)
        recipe = recipes.finish_key(j, recipes.clone_key(text, j["seed"] + t, reference, version(j, t)))
        if j["kind"] == "line":
            wpm = pace_wpm(text, seconds)
            if same and in_band(text, wpm):
                clips[j["key"]] = {"file": m4a.name, "seconds": round(seconds, 2), "take": t, "tempo": round(tempo, 2), "wpm": round(wpm), "seed": j["seed"], "clone": version(j, t), "recipe": recipe}
                shutil.move(m4a, CLIPS / m4a.name)
                print(f"ok   {text}", flush=True); return True
            print(f"  take {t} pace {wpm:.0f} or words {heard!r}: {text}", flush=True)
        else:
            if same:
                num, tone = j["key"]; samples, rate = sf.read(take_path(j, t), dtype="float32")
                numbers[tone][str(num)] = {"file": m4a.name, "seconds": round(seconds, 2), "take": t, "fall": round(ends_lower(samples, rate), 1), "seed": j["seed"], "clone": version(j, t), "recipe": recipe}
                shutil.move(m4a, CLIPS / m4a.name)
                print(f"ok   {j['key']}", flush=True); return True
            print(f"  take {t} heard {heard!r}: {j['key']}", flush=True)
        m4a.unlink(missing_ok=True)  # the clip in the clips folder, if one is kept there, is untouched
        return False

    pending, failures = todo_jobs, []
    with tempfile.TemporaryDirectory() as tmp_name:
        tmp = Path(tmp_name)
        for r in range(args.max_takes):
            dropped = [j for j in pending if j["t0"] + r >= args.max_takes]  # a job that starts at a later take has fewer left; with none left it has no clean take
            failures += dropped
            pending = [j for j in pending if j not in dropped]
            if not pending:
                break
            again = []
            for start in range(0, len(pending), BATCH):
                batch = pending[start:start + BATCH]
                missing = [j for j in batch if not take_path(j, j["t0"] + r).exists()]
                if missing:
                    run_stage("clone", {"ref_audio": str(ref_audio), "ref_text": ref_text,
                                        "jobs": [{"spoken": j["spoken"], "seed": j["seed"] + j["t0"] + r, "out": str(take_path(j, j["t0"] + r))} for j in missing]}, tmp)
                with ThreadPoolExecutor(FINISH_WORKERS) as pool:
                    tempos = list(pool.map(lambda j: finish(j, j["t0"] + r, tmp), batch))
                unheard = [str(tmp / f"{j['name']}.m4a") for j in batch if file_sha256(tmp / f"{j['name']}.m4a") not in hearing.files]
                if unheard:
                    run_stage("hear", {"files": unheard}, tmp)
                    hearing = Hearing()
                for j, tempo in zip(batch, tempos):
                    if not judge(j, j["t0"] + r, tempo, tmp):
                        # A kept clip whose take does not hold up stays as it was and is named as a failure; it is never replaced by a new take unless --seed asks.
                        (failures if j["kept"] else again).append(j)
                save()
                print(f"[take {r}: {start + len(batch)}/{len(pending)}]", flush=True)
            pending = again
    failures = [str(j["key"]) for j in failures + pending]

    # Drop clips whose line is no longer spoken, so the app does not ship dead audio.
    keep = set(lines)
    for text in [t for t in clips if t not in keep]:
        (CLIPS / clips[text]["file"]).unlink(missing_ok=True); del clips[text]
    save()
    if failures:
        print("clips with no clean take:", *failures, sep="\n  ")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
