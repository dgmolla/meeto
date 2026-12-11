#!/usr/bin/env python3
"""Render Bee's fixed lines as AAC clips, check each by transcribing it back, and write the manifest.

Usage (from the repository root, inside the voice environment; see scripts/voice/README.md):
    python scripts/voice/render.py [--lines scripts/voice/lines.txt] [--work DIR] [--only TEXT ...] [--max-takes 4]

A clip is kept only when Whisper hears exactly the line's words and its pace lands in the band (voice_common.PACE_BAND).
The clone speaks faster than a child can follow, so each take is slowed toward PACE_TARGET (counted with the pause Speaker leaves after a
sentence) with a pitch-preserving time stretch to no less than MIN_TEMPO of its speed (a deeper stretch smears speech). A take whose words differ, or whose pace is still outside the band after that stretch, is made again, up to eight takes.
Template pieces (scripts/voice/pieces.txt: the words between numbers, such as "plus") are rendered as lines are, except that one with a number after it is said with a comma added (voice_common.piece_text) so the voice keeps going; it is then cut tight to their speech (tighten) like the number clips, because they are joined inside a sentence. Numbers 0 to 999 are rendered in two tones, still going ("forty seven,") and ending ("forty seven."), at the clone's own pace, and checked by the words alone.
Names (scripts/voice/names.txt) are rendered as the sentence "Hi, Maya!" and judged by words, with the name by sound (voice_common.name_clip_matches); one that gets no clean take is left out.
A line whose clip is already in the manifest is skipped, so a re-run renders only new or reworded lines.
A take already in the work folder is reused (--fresh renders again); takes are named by the words the voice is asked to say, so changing piece_text makes new takes. Models run on this Mac only; the app ships the clips.
"""
import argparse
import gc
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
from voice_common import (NUMBER_BITRATE, NUMBER_MAX, SETTINGS_VERSION, TONES, VOICE_NAME, clip_id, ends_lower, in_band, normalise,  # noqa: E402
                          name_clip_matches, name_key, name_text, number_clip_name, number_text, pace_wpm, piece_text, tempo_for)

ROOT = Path(__file__).resolve().parents[2]
CLIPS = ROOT / "Packages/MeadowEngine/Sources/MeadowEngine/Clips"
REFERENCE = Path(__file__).resolve().parent / "reference"
BATCH = 50  # clips cloned before the voice model is freed and they are listened to
CLONE_MODEL = "mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit"
WHISPER_MODEL = "mlx-community/whisper-large-v3-turbo-asr-fp16"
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


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--lines", default=str(Path(__file__).resolve().parent / "lines.txt"))
    ap.add_argument("--work", default=str(ROOT / ".build/voice"))
    ap.add_argument("--pieces", default=str(Path(__file__).resolve().parent / "pieces.txt"))
    ap.add_argument("--names", default="none", help="render the names to greet (\"Hi, Maya!\") in this file, such as scripts/voice/names.txt; none (the default) leaves the name clips as they are. Names that failed every take are tried again each time, so ask for names only when the list or the voice settings changed")
    ap.add_argument("--numbers", default=f"0-{NUMBER_MAX}", help="range of numbers to render, such as 0-999, or none")
    ap.add_argument("--redo-joins", action="store_true",
                    help="drop the template pieces and the numbers in --numbers from the manifest so they are encoded again from the kept takes (after a change to tighten() or the bitrate)")
    ap.add_argument("--only", nargs="*", help="render just these lines, even when a clip exists")
    ap.add_argument("--seed", type=int, default=100, help="first random seed of a clip's takes; another one makes another reading of the same words, for a clip heard wrong inside a sentence")
    ap.add_argument("--max-takes", type=int, default=8)
    ap.add_argument("--fresh", action="store_true", help="clone every line again instead of reusing takes in the work folder")
    args = ap.parse_args()

    import mlx.core as mx
    mx.set_cache_limit(1 << 30)  # do not let MLX's cache grow past 1 GB on top of a model
    mx.set_memory_limit(7 << 30)  # the voice model alone peaks near 6.4 GiB and Whisper near 2 GiB; a shared Mac has about 7 GiB free
    from mlx_audio.stt import load as load_stt
    from mlx_audio.tts.utils import load_model

    def read_list(path: str) -> list:
        return [l.strip() for l in Path(path).read_text().splitlines() if l.strip()] if Path(path).exists() else []

    lines = read_list(args.lines) + [p for p in read_list(args.pieces) if p not in read_list(args.lines)]
    manifest_path = CLIPS / "manifest.json"
    manifest = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
    current = manifest.get("settings") == SETTINGS_VERSION
    clips = manifest.get("clips", {}) if current else {}
    numbers = {t: dict(manifest.get("numbers", {}).get(t, {})) for t in TONES} if current else {t: {} for t in TONES}
    names = dict(manifest.get("names", {})) if current else {}
    if not current and manifest.get("names") and args.names == "none":
        # A settings change drops every clip, name clips too; saving now would write an empty names map and leave the name files unused.
        print("the voice settings changed, so every clip is made again, name clips too: pass --names scripts/voice/names.txt", file=sys.stderr)
        return 1
    first, _, last = args.numbers.partition("-")
    if args.redo_joins:
        for text in set(read_list(args.pieces)):
            if text in clips:
                (CLIPS / clips[text]["file"]).unlink(missing_ok=True); del clips[text]
        if args.numbers != "none":
            for tone in TONES:
                for n in range(int(first), int(last) + 1):
                    if str(n) in numbers[tone]:
                        (CLIPS / numbers[tone][str(n)]["file"]).unlink(missing_ok=True); del numbers[tone][str(n)]
    work = Path(args.work); work.mkdir(parents=True, exist_ok=True); CLIPS.mkdir(parents=True, exist_ok=True)

    wanted = args.only if args.only else [l for l in lines if not (l in clips and (CLIPS / clips[l]["file"]).exists())]
    wanted_numbers = [] if args.numbers == "none" else [(n, tone) for n in range(int(first), int(last) + 1) for tone in TONES
                                                       if not (str(n) in numbers[tone] and (CLIPS / numbers[tone][str(n)]["file"]).exists())]
    ref_audio = REFERENCE / "bright-friend.wav"
    ref_text = (REFERENCE / "bright-friend.txt").read_text().strip()
    print(f"{len(wanted)} of {len(lines)} lines and {len(wanted_numbers)} number clips to render", flush=True)

    # The voice model and Whisper together peaked at 7.5 to 9 GB of GPU memory, more than a shared Mac has free, so they are never loaded together:
    # each batch is cloned with the voice model, which is then freed, and only then listened to with Whisper.
    sr = 24000

    def free() -> None:
        gc.collect(); mx.clear_cache()

    def length(path: Path) -> float:
        info = sf.info(path)
        return info.frames / info.samplerate

    def save() -> None:
        body = {"voice": VOICE_NAME, "settings": SETTINGS_VERSION, "clips": dict(sorted(clips.items())),
                "numbers": {t: dict(sorted(numbers[t].items(), key=lambda kv: int(kv[0]))) for t in TONES},
                "names": dict(sorted(names.items()))}
        manifest_path.write_text(json.dumps(body, indent=1, ensure_ascii=False) + "\n")

    def duration(m4a: Path) -> float:
        return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(m4a)],
                                    capture_output=True, text=True, check=True).stdout)

    # Every clip to make: a line or template piece (kind "line", judged by words and pace), or a number in a tone (judged by its words alone).
    # A number is said at the clone's own pace so they match, and one to three words have no pace to judge.
    pieces = set(read_list(args.pieces))
    jobs = [{"kind": "line", "key": t, "spoken": piece_text(t) if t in pieces else t, "name": clip_id(t), "take": clip_id(piece_text(t) if t in pieces else t), "join": t in pieces} for t in wanted]
    jobs += [{"kind": "number", "key": (n, tone), "spoken": number_text(n, tone), "name": number_clip_name(n, tone), "take": number_clip_name(n, tone), "join": True} for n, tone in wanted_numbers]
    # A name is a short greeting sentence of its own. The recogniser has no single spelling for a name, so it is judged by name_clip_matches, and a name
    # that gets no clean take is left out of the manifest: the app greets that nickname with "Hi there!" instead.
    listed = {} if args.names == "none" else {name_key(n): n for n in reversed(read_list(args.names)) if name_key(n)}
    jobs += [{"kind": "name", "key": k, "spoken": name_text(n), "name": clip_id(name_text(n)), "take": clip_id(name_text(n)), "join": False, "plain": n}
             for k, n in sorted(listed.items()) if not (k in names and (CLIPS / names[k]["file"]).exists())]
    print(f"{len(jobs)} clips in all", flush=True)

    def clone(batch: list, t: int) -> None:
        """One take, number `t`, for each job in the batch that has none yet; reuses take 0 from the work folder unless --fresh."""
        nonlocal sr
        todo = [j for j in batch if args.fresh or t > 0 or not (work / f"{j['take']}.wav").exists()]
        if not todo:
            return
        tts = load_model(CLONE_MODEL); sr = getattr(tts, "sample_rate", 24000)
        for j in todo:
            mx.random.seed(args.seed + t)
            res = tts.generate(text=j["spoken"], ref_audio=str(ref_audio), ref_text=ref_text, language="English")
            sf.write(work / f"{j['take']}.wav", trim(np.concatenate([np.array(r.audio) for r in res]).astype(np.float32), sr), sr)
        del tts; free()
        print(f"  voice model peak {mx.get_peak_memory() / 2**30:.1f} GiB", flush=True); mx.reset_peak_memory()

    def judge(batch: list, t: int) -> list:
        """Listen to each job's encoded take; keep the clean ones and return the jobs that need another take."""
        stt = load_stt(WHISPER_MODEL)
        again = []
        for j in batch:
            text, name = j["spoken"], j["name"]; raw = work / f"{j['take']}.wav"; m4a = CLIPS / f"{name}.m4a"
            if j["kind"] in ("line", "name"):
                slow = work / f"{j['take']}.slow.wav"; tempo = tempo_for(text, length(raw))
                stretch(raw, slow, tempo)
                if j["join"]:
                    tighten(slow, slow)
                encode(slow, m4a)
            else:
                tight = work / f"{j['take']}.tight.wav"; tighten(raw, tight); encode(tight, m4a, NUMBER_BITRATE)
            # Listen to the encoded clip, the one the app ships: AAC can turn a clean take into a misheard word.
            r = stt.generate(str(m4a), language="en"); heard = r.text
            same = name_clip_matches(heard, j["plain"]) if j["kind"] == "name" else normalise(heard) == normalise(text)
            seconds = duration(m4a)
            if j["kind"] == "name":
                if same:
                    names[j["key"]] = {"file": m4a.name, "seconds": round(seconds, 2), "take": t}
                    print(f"ok   {text}  (heard {heard!r})", flush=True); continue
                print(f"  take {t} heard {heard!r}: {text}", flush=True)
            elif j["kind"] == "line":
                wpm = pace_wpm(text, seconds)
                if same and in_band(text, wpm):
                    clips[j["key"]] = {"file": m4a.name, "seconds": round(seconds, 2), "take": t, "tempo": round(tempo, 2), "wpm": round(wpm)}
                    print(f"ok   {text}", flush=True); continue
                print(f"  take {t} pace {wpm:.0f} or words {heard!r}: {text}", flush=True)
            else:
                if same:
                    num, tone = j["key"]; samples, rate = sf.read(raw, dtype="float32")
                    numbers[tone][str(num)] = {"file": m4a.name, "seconds": round(seconds, 2), "take": t, "fall": round(ends_lower(samples, rate), 1)}
                    print(f"ok   {j['key']}", flush=True); continue
                print(f"  take {t} heard {heard!r}: {j['key']}", flush=True)
            m4a.unlink(missing_ok=True); raw.unlink(); again.append(j)
        del stt; free()
        print(f"  Whisper peak {mx.get_peak_memory() / 2**30:.1f} GiB", flush=True); mx.reset_peak_memory()
        return again

    failures = []
    pending = jobs
    for t in range(args.max_takes):
        if not pending:
            break
        again = []
        for start in range(0, len(pending), BATCH):
            batch = pending[start:start + BATCH]
            clone(batch, t)
            again += judge(batch, t)
            save()
            print(f"[take {t}: {start + len(batch)}/{len(pending)}]", flush=True)
        pending = again
    # A name with no clean take is not a failure: it is greeted with "Hi there!". It is listed so a person can see which names that is.
    unclean = sorted(j["key"] for j in pending if j["kind"] == "name")
    failures = [str(j["key"]) for j in pending if j["kind"] != "name"]
    if unclean:
        print(f"{len(unclean)} names with no clean take (greeted with 'Hi there!'):", ", ".join(unclean), flush=True)

    # Drop clips whose line is no longer spoken, so the app does not ship dead audio.
    keep = set(lines)
    for text in [t for t in clips if t not in keep]:
        (CLIPS / clips[text]["file"]).unlink(missing_ok=True); del clips[text]
    if args.names != "none":
        for key in [k for k in names if k not in listed]:
            (CLIPS / names[key]["file"]).unlink(missing_ok=True); del names[key]
    save()
    if failures:
        print("clips with no clean take:", *failures, sep="\n  ")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
