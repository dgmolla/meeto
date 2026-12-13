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
    ap.add_argument("--max-takes", type=int, default=8)
    ap.add_argument("--seed", type=int, default=WHOLE_SEED)
    ap.add_argument("--plan", action="store_true", help="print the work, its time and the memory to declare, then stop")
    args = ap.parse_args(argv)

    out_dir, record = Path(args.out), Path(args.record)
    manifest_path = out_dir / MANIFEST_NAME
    sentences = [l.strip() for l in Path(args.sentences).read_text().splitlines() if l.strip()]
    if args.sample:
        step = len(sentences) / args.sample
        sentences = [sentences[int(i * step)] for i in range(args.sample)]
    manifest = load_manifest(manifest_path)
    made = dict(manifest.get("sentences", {}))
    store = recipes.take_store()
    ref_audio = render.REFERENCE / "bright-friend.wav"
    ref_text = (render.REFERENCE / "bright-friend.txt").read_text().strip()
    reference = recipes.reference_key(ref_audio, ref_text)

    def take_key(s: str, t: int) -> str:
        return recipes.clone_key(spoken_whole(s), args.seed + t, reference)

    def take_path(s: str, t: int) -> Path:
        return store / f"{take_key(s, t)}.wav"

    def current(s: str) -> bool:
        e = made.get(s)
        return bool(e) and (out_dir / e["file"]).exists() and e["recipe"] == finish_key(take_key(s, e["take"]), args.bitrate)

    todo = [s for s in sentences if not current(s)]
    cloned = sum(1 for s in todo if not take_path(s, made[s]["take"] if s in made else 0).exists())
    if args.plan:
        seconds = cloned * SECONDS_PER_CLONE * (1 + (1 - FIRST_TRY_PASS)) + len(todo) * SECONDS_PER_HEAR * (1 + (1 - FIRST_TRY_PASS))
        print(f"{len(sentences)} sentences: {len(sentences) - len(todo)} up to date at {args.bitrate}\n"
              f"clone  {cloned:6d}  (voice model, about {SECONDS_PER_CLONE:g} s each)\n"
              f"hear   {len(todo):6d}  (Whisper, about {SECONDS_PER_HEAR:g} s each)\n"
              f"time   about {seconds / 3600:.1f} h, more for sentences made again\n"
              f"declare {recipes.CLONE_MEMORY_MIB if cloned else CHECK_MEMORY_MIB} MiB in the heavy-run line")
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

    # Each sentence is tried from the take it was kept at, else from take 0; a rejected one goes on to its next take.
    state = {s: made[s]["take"] if s in made else 0 for s in todo}
    unmade = [s for s in manifest.get("unmade", []) if s in set(sentences) and s not in state]
    failed = {}
    print(f"{len(todo)} of {len(sentences)} sentences to make at {args.bitrate}", flush=True)
    with tempfile.TemporaryDirectory() as tmp_name:
        tmp = Path(tmp_name)
        while state:
            chunk = sorted(state, key=lambda s: state[s])[:CHUNK]
            missing = [s for s in chunk if not take_path(s, state[s]).exists()]
            if missing:
                render.run_stage("clone", {"ref_audio": str(ref_audio), "ref_text": ref_text,
                                           "jobs": [{"spoken": spoken_whole(s), "seed": args.seed + state[s], "out": str(take_path(s, state[s]))} for s in missing]}, tmp)

            def finish(s: str) -> Path:
                m4a = tmp / f"{clip_id(s)}.m4a"
                encode(take_path(s, state[s]), m4a, args.bitrate)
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
                if ok:
                    made[s] = {"file": m4a.name, "seconds": round(hearing.seconds(m4a), 2), "take": t, "wpm": round(pace_wpm(s, hearing.seconds(m4a))),
                               "seed": args.seed, "clone": recipes.CLONE_VERSION, "recipe": finish_key(take_key(s, t), args.bitrate)}
                    shutil.move(m4a, out_dir / m4a.name)
                    del state[s]
                else:
                    print(f"  take {t} {why}: {s}", flush=True)
                    m4a.unlink(missing_ok=True)
                    state[s] = t + 1
                    if state[s] >= args.max_takes:
                        del state[s]; failed[s] = why
                        if s in made:  # a clip made at another bitrate whose finish at this one fails every take: the sentence plays pieced rather than at two qualities
                            (out_dir / made.pop(s)["file"]).unlink(missing_ok=True)
            unmade = sorted(set(unmade) | set(failed))
            for s in list(made):  # a sentence now made is no longer unmade
                if s in unmade:
                    unmade.remove(s)
            save(unmade)
            print(f"[{len(made)} made, {len(state)} left, {len(unmade)} unmade]", flush=True)
    # Drop clips for sentences no longer on the list, so the app does not ship dead audio, and the hearing of files no clip has any more.
    wanted = set(Path(args.sentences).read_text().split("\n"))
    if not args.sample:
        for s in [s for s in made if s not in wanted]:
            (out_dir / made[s]["file"]).unlink(missing_ok=True); del made[s]
    save(unmade)
    if not args.sample:
        hearing.prune({file_sha256(out_dir / e["file"]) for e in made.values()})
        hearing.save()
    if unmade:
        print(f"{len(unmade)} sentences with no clean take; they play from their pieced clips", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
