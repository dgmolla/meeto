#!/usr/bin/env python3
"""Make each number sentence of scripts/voice/sentences.txt whole, in one go, and write Clips/sentences.json.

Usage (from the repository root, inside the voice environment; see scripts/voice/README.md):
    python scripts/voice/render_whole.py --plan            # print the work, time and memory to declare; load no model
    python scripts/voice/render_whole.py [--bitrate 24k] [--sample N] [--max-takes 8]

Why: a sentence pieced from number and template clips ends each clip like a sentence, so a listener hears stops inside it (a recogniser heard a break inside 92 of 300
sample sentences pieced, 5 of 300 said whole). Said whole, in the same voice, the sentence runs on to its end.

How: the voice model is given the sentence with its numbers as words ("How many tens are in forty seven?"), several to a call as new clips are made (clone.py). Nothing is slowed
afterwards: the model has no speed setting, so the pace is whatever the reading has, kept only when it is a child's pace (voice_common.PACE_BAND, counted with the pause Speaker leaves
after a sentence). A take is kept when Whisper hears exactly the sentence's words, its pace is in the band and no break is heard inside it (a mark that ends a sentence before the
last character). Up to --max-takes readings are tried; a sentence with none that passes is named `unmade` and plays from its pieced clips, as it did before.

The takes are the same take store as render.py's, keyed by words, seed, model, reference and clone version, so a run never says a sentence it already holds. Finishing (loudness and AAC at --bitrate)
is keyed by the take and the bitrate: change the bitrate and the next run finishes every take again with no voice model, then hears the new files. A sentence made at an earlier bitrate keeps its take.
Hearing is kept apart in hearing-sentences.json so hearing.json stays the size of the pieced clips.

The voice model runs in one process and Whisper in another (render.run_stage), so they never share memory. Run through the heavy-run line declaring what --plan says.
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import recipes  # noqa: E402
import render  # noqa: E402
from hearing import CHECK_MEMORY_MIB, Hearing, file_sha256  # noqa: E402
from voice_common import VOICE_NAME, clip_id, in_band, number_words, pace_wpm, same_sound, sentence_breaks  # noqa: E402

import re  # noqa: E402

SENTENCES = HERE / "sentences.txt"
RECORD = HERE / "hearing-sentences.json"
MANIFEST_NAME = "sentences.json"
WHOLE_SEED = 700  # the seed the samples of the captain's listening card were made at; take t is seed + t
FINISH_VERSION = 1  # bump when the whole-sentence finish (cut, loudness) changes, so every take is finished again
DEFAULT_BITRATE = "24k"
CHUNK = 200  # sentences cloned, finished and heard before the manifest is saved
SECONDS_PER_CLONE = 1.3  # measured on the 300-sentence sample: 6.5 min for 300 in batches of 8
SECONDS_PER_HEAR = 1.1  # 5.5 min for 300
FIRST_TRY_PASS = 0.89  # 267 of 300 passed everything on the first try


def spoken_whole(sentence: str) -> str:
    """The sentence as the voice is asked to say it: digits as words, as the number clips are asked, with the first letter in capitals."""
    text = re.sub(r"\d+", lambda m: number_words(int(m.group())), sentence)
    return text[0].upper() + text[1:]


def finish_key(take_key: str, bitrate: str) -> str:
    return hashlib.sha256(json.dumps({"version": FINISH_VERSION, "take": take_key, "bitrate": bitrate, "kind": "whole"}, sort_keys=True).encode()).hexdigest()[:20]


def judge(sentence: str, heard: str, seconds: float) -> tuple:
    """(passes, why not): the words are the sentence's, its pace is in the band, and no break is heard inside it."""
    wpm = pace_wpm(sentence, seconds)
    if same_sound(heard) != same_sound(sentence):
        return False, f"words {heard!r}"
    if sentence_breaks(heard) > sentence_breaks(sentence):
        return False, f"break {heard!r}"
    if not in_band(sentence, wpm):
        return False, f"pace {wpm:.0f}"
    return True, ""


def encode(wav: Path, out: Path, bitrate: str) -> None:
    render.encode(wav, out, bitrate)


def load_manifest(path: Path) -> dict:
    return json.loads(path.read_text()) if path.exists() else {}


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sentences", default=str(SENTENCES))
    ap.add_argument("--out", default=str(render.CLIPS), help="folder the clips and sentences.json are written to")
    ap.add_argument("--record", default=str(RECORD), help="where what Whisper heard is kept")
    ap.add_argument("--bitrate", default=DEFAULT_BITRATE, help="AAC bit rate of every clip, such as 24k or 48k")
    ap.add_argument("--sample", type=int, help="make only an equal spread of N sentences of the list")
    ap.add_argument("--only", nargs="*", help="with --seed: the sentences to say again at that seed, replacing their clips")
    ap.add_argument("--seed", type=int, help="the first seed of another reading of the --only sentences; a clip kept earlier keeps its own take unless this is given")
    ap.add_argument("--max-takes", type=int, default=8)
    ap.add_argument("--plan", action="store_true", help="print the work, its time and the memory to declare, then stop")
    args = ap.parse_args(argv)
    if (args.seed is None) != (not args.only):
        ap.error("--seed and --only go together: only a named sentence is said again")

    out_dir, record = Path(args.out), Path(args.record)
    manifest_path = out_dir / MANIFEST_NAME
    sentences = [l.strip() for l in Path(args.sentences).read_text().splitlines() if l.strip()]
    listed = set(sentences)
    if args.sample:
        step = len(sentences) / args.sample
        sentences = [sentences[int(i * step)] for i in range(args.sample)]
    manifest = load_manifest(manifest_path)
    made = dict(manifest.get("sentences", {}))
    store = recipes.take_store()
    ref_audio = render.REFERENCE / "bright-friend.wav"
    ref_text = (render.REFERENCE / "bright-friend.txt").read_text().strip()
    reference = recipes.reference_key(ref_audio, ref_text)
    reseed = set(args.only or [])

    def is_kept(s: str) -> bool:
        """A clip already made, whose file is there, is kept: only its own take is finished again, never another reading, unless --seed names its sentence."""
        return s in made and s not in reseed and (out_dir / made[s]["file"]).exists()

    def start(s: str) -> tuple:
        """The seed, take and clone version a sentence starts from: its kept clip's own, else take 0 of the run's seed at the current clone version."""
        if is_kept(s):
            e = made[s]
            return e.get("seed", WHOLE_SEED), e["take"], e.get("clone", recipes.CLONE_VERSION)
        return (args.seed if s in reseed else WHOLE_SEED), 0, recipes.CLONE_VERSION

    def take_key(s: str, seed: int, t: int, version: int) -> str:
        return recipes.clone_key(spoken_whole(s), seed + t, reference, version)

    def take_path(s: str, seed: int, t: int, version: int) -> Path:
        return store / f"{take_key(s, seed, t, version)}.wav"

    def current(s: str) -> bool:
        if not is_kept(s):
            return False
        seed, t, version = start(s)
        return made[s]["recipe"] == finish_key(take_key(s, seed, t, version), args.bitrate)

    def kept_take_missing(s: str) -> bool:
        seed, t, version = start(s)
        return is_kept(s) and not take_path(s, seed, t, version).exists()

    todo = [s for s in sentences if not current(s)]
    left = [s for s in todo if kept_take_missing(s)]
    todo = [s for s in todo if s not in left]
    new = [s for s in todo if not is_kept(s)]
    cloned = sum(1 for s in new if not take_path(s, start(s)[0], 0, recipes.CLONE_VERSION).exists())
    refinish = len(todo) - len(new)
    if args.plan:
        retry = 1 + (1 - FIRST_TRY_PASS)
        seconds = (cloned * SECONDS_PER_CLONE + len(todo) * SECONDS_PER_HEAR) * retry
        # A new sentence the judge rejects makes the run clone its next take, which no plan can count; a run of kept clips only finishes their own takes again and hears them.
        memory = recipes.CLONE_MEMORY_MIB if new else CHECK_MEMORY_MIB if todo else recipes.FINISH_MEMORY_MIB
        print(f"{len(sentences)} sentences: {len(sentences) - len(todo) - len(left)} up to date at {args.bitrate}\n"
              f"clone  {cloned:6d}  (voice model, about {SECONDS_PER_CLONE:g} s each)\n"
              f"finish {refinish:6d}  (kept clips finished again from their own takes; a rejected one stays as it is)\n"
              f"hear   {len(todo):6d}  (Whisper, about {SECONDS_PER_HEAR:g} s each)\n"
              f"time   about {seconds / 3600:.1f} h, more for sentences made again\n"
              f"declare {memory} MiB in the heavy-run line"
              + (f"\nkept   {len(left):6d}  (kept clips whose take is not in the take store: left as they are)" if left else ""))
        return 0

    out_dir.mkdir(parents=True, exist_ok=True); store.mkdir(parents=True, exist_ok=True)
    recipes.require_environment()
    hearing = Hearing(path=record, loader=lambda: (_ for _ in ()).throw(RuntimeError("Whisper runs in its own process")))

    def save(unmade: list) -> None:
        body = {"voice": VOICE_NAME, "recipes": {"clone": recipes.CLONE_VERSION, "finish": FINISH_VERSION, "bitrate": args.bitrate},
                "sentences": dict(sorted(made.items())), "unmade": sorted(unmade)}
        tmp = manifest_path.with_suffix(".tmp")
        tmp.write_text(json.dumps(body, indent=0, ensure_ascii=False) + "\n")
        os.replace(tmp, manifest_path)

    if left:
        print(f"{len(left)} kept clips left as they are: their takes are not in the take store ({store})", flush=True)
    # Each sentence is tried from its start; a rejected new one goes on to its next take, a rejected kept one stays as it is and is named.
    state = {s: start(s)[1] for s in todo}
    unmade = [s for s in manifest.get("unmade", []) if s in listed and s not in state]
    failed, failed_kept = {}, []
    print(f"{len(todo)} of {len(sentences)} sentences to make at {args.bitrate}", flush=True)
    with tempfile.TemporaryDirectory() as tmp_name:
        tmp = Path(tmp_name)
        while state:
            chunk = sorted(state, key=lambda s: state[s])[:CHUNK]
            # The kept take of a kept clip, at its own seed and clone version; a take that has to be made is keyed at the current version.
            path = lambda s: take_path(s, start(s)[0], state[s], start(s)[2] if is_kept(s) else recipes.CLONE_VERSION)  # noqa: E731
            missing = [s for s in chunk if not path(s).exists()]
            if missing:
                render.run_stage("clone", {"ref_audio": str(ref_audio), "ref_text": ref_text,
                                           "jobs": [{"spoken": spoken_whole(s), "seed": start(s)[0] + state[s], "out": str(path(s))} for s in missing]}, tmp)

            def finish(s: str) -> Path:
                m4a = tmp / f"{clip_id(s)}.m4a"
                encode(path(s), m4a, args.bitrate)
                return m4a

            with ThreadPoolExecutor(render.FINISH_WORKERS) as pool:
                files = list(pool.map(finish, chunk))
            unheard = [str(f) for f in files if file_sha256(f) not in hearing.files]
            if unheard:
                render.run_stage("hear", {"files": unheard, "record": str(record)}, tmp)
                hearing = Hearing(path=record, loader=hearing.loader)
            for s, m4a in zip(chunk, files):
                t = state[s]
                ok, why = judge(s, hearing.hear(m4a), hearing.seconds(m4a))
                seed, _, version = start(s)
                version = version if is_kept(s) else recipes.CLONE_VERSION
                if ok:
                    made[s] = {"file": m4a.name, "seconds": round(hearing.seconds(m4a), 2), "take": t, "wpm": round(pace_wpm(s, hearing.seconds(m4a))),
                               "seed": seed, "clone": version, "recipe": finish_key(take_key(s, seed, t, version), args.bitrate)}
                    shutil.move(m4a, out_dir / m4a.name)
                    del state[s]
                    continue
                print(f"  take {t} {why}: {s}", flush=True)
                m4a.unlink(missing_ok=True)  # the clip in the clips folder, if one is kept there, is untouched
                if is_kept(s):
                    del state[s]; failed_kept.append(s)  # never replaced by another reading unless --seed names it
                    continue
                state[s] = t + 1
                if state[s] >= args.max_takes:
                    del state[s]; failed[s] = why
            unmade = sorted((set(unmade) | set(failed)) - set(made))
            save(unmade)
            print(f"[{len(made)} made, {len(state)} left, {len(unmade)} unmade]", flush=True)
    # Drop clips for sentences no longer on the list, so the app does not ship dead audio.
    if not args.sample:
        wanted = set(Path(args.sentences).read_text().split("\n"))
        for s in [s for s in made if s not in wanted]:
            (out_dir / made[s]["file"]).unlink(missing_ok=True); del made[s]
    save(unmade)
    if not args.sample:
        hearing.prune({file_sha256(out_dir / e["file"]) for e in made.values()})
        hearing.save()
    if unmade:
        print(f"{len(unmade)} sentences with no clean take; they play from their pieced clips", flush=True)
    if failed_kept:
        print("kept clips whose new finish was rejected, left as they are:", *failed_kept, sep="\n  ")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
