#!/usr/bin/env python3
"""Render Bee's fixed lines as AAC clips, check each by transcribing it back, and write the manifest.

Usage (from the repository root, inside the voice environment; see scripts/voice/README.md):
    python scripts/voice/render.py [--lines scripts/voice/lines.txt] [--work DIR] [--only TEXT ...] [--max-takes 4]

A clip is kept only when Whisper hears exactly the line's words and its pace lands in the band (voice_common.PACE_BAND).
The clone speaks faster than a child can follow, so each take is slowed toward PACE_TARGET (counted with the pause Speaker leaves after a
sentence) with a pitch-preserving time stretch to no less than MIN_TEMPO of its speed (a deeper stretch smears speech). A take whose words differ, or whose pace is still outside the band after that stretch, is made again, up to eight takes.
Template pieces (scripts/voice/pieces.txt: the words between numbers, such as "plus") are rendered as lines are. Numbers 0 to 999 are rendered in two tones, still going ("forty seven,") and ending ("forty seven."), at the clone's own pace, and checked by the words alone.
A line whose clip is already in the manifest is skipped, so a re-run renders only new or reworded lines.
A take already in the work folder is reused (--fresh renders again). Models run on this Mac only; the app ships the clips.
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
from voice_common import (NUMBER_BITRATE, NUMBER_MAX, SETTINGS_VERSION, TONES, VOICE_NAME, clip_id, ends_lower, in_band, normalise,  # noqa: E402
                          number_clip_name, number_text, pace_wpm, tempo_for)

ROOT = Path(__file__).resolve().parents[2]
CLIPS = ROOT / "Packages/MeadowEngine/Sources/MeadowEngine/Clips"
REFERENCE = Path(__file__).resolve().parent / "reference"
CLONE_MODEL = "mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit"
WHISPER_MODEL = "mlx-community/whisper-large-v3-turbo-asr-fp16"
def stretch(src: Path, dst: Path, tempo: float) -> None:
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(src), "-af", f"rubberband=tempo={tempo:.4f}:formant=preserved",
                    "-ar", "24000", "-ac", "1", str(dst)], check=True)


def encode(wav: Path, out: Path, bitrate: str = "48k") -> None:
    """AAC in an m4a, mono, matched loudness. 48 kbit/s keeps a few hundred sentences, and 24 for the two thousand number clips, well under 20 MB."""
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav), "-af", "loudnorm=I=-18:TP=-1.5:LRA=9",
                    "-ar", "24000", "-ac", "1", "-c:a", "aac", "-b:a", bitrate, "-movflags", "+faststart", "-vn", str(out)], check=True)


def trim(x: np.ndarray, sr: int, thr: float = 0.006) -> np.ndarray:
    idx = np.where(np.abs(x) > thr)[0]
    if not len(idx):
        return x
    pad = np.zeros(int(sr * 0.08), np.float32)
    return np.concatenate([pad, x[max(idx[0] - int(sr * 0.01), 0): idx[-1] + int(sr * 0.02)], pad])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--lines", default=str(Path(__file__).resolve().parent / "lines.txt"))
    ap.add_argument("--work", default=str(ROOT / ".build/voice"))
    ap.add_argument("--pieces", default=str(Path(__file__).resolve().parent / "pieces.txt"))
    ap.add_argument("--numbers", default=f"0-{NUMBER_MAX}", help="range of numbers to render, such as 0-999, or none")
    ap.add_argument("--only", nargs="*", help="render just these lines, even when a clip exists")
    ap.add_argument("--max-takes", type=int, default=8)
    ap.add_argument("--fresh", action="store_true", help="clone every line again instead of reusing takes in the work folder")
    args = ap.parse_args()

    import mlx.core as mx
    mx.set_cache_limit(1 << 30)  # the voice model and Whisper together held about 5 GB of GPU memory; do not let the cache grow past 1 GB on top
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
    work = Path(args.work); work.mkdir(parents=True, exist_ok=True); CLIPS.mkdir(parents=True, exist_ok=True)

    wanted = args.only if args.only else [l for l in lines if not (l in clips and (CLIPS / clips[l]["file"]).exists())]
    first, _, last = args.numbers.partition("-")
    wanted_numbers = [] if args.numbers == "none" else [(n, tone) for n in range(int(first), int(last) + 1) for tone in TONES
                                                       if not (str(n) in numbers[tone] and (CLIPS / numbers[tone][str(n)]["file"]).exists())]
    ref_audio = REFERENCE / "bright-friend.wav"
    ref_text = (REFERENCE / "bright-friend.txt").read_text().strip()
    print(f"{len(wanted)} of {len(lines)} lines and {len(wanted_numbers)} number clips to render", flush=True)

    tts = None; sr = 24000
    stt = load_stt(WHISPER_MODEL)

    def listen(path: Path, text: str):
        r = stt.generate(str(path), language="en")
        return normalise(r.text) == normalise(text), r.text

    def length(path: Path) -> float:
        info = sf.info(path)
        return info.frames / info.samplerate

    def save() -> None:
        body = {"voice": VOICE_NAME, "settings": SETTINGS_VERSION, "clips": dict(sorted(clips.items())),
                "numbers": {t: dict(sorted(numbers[t].items(), key=lambda kv: int(kv[0]))) for t in TONES}}
        manifest_path.write_text(json.dumps(body, indent=1, ensure_ascii=False) + "\n")

    def duration(m4a: Path) -> float:
        return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(m4a)],
                                    capture_output=True, text=True, check=True).stdout)

    def take(spoken: str, name: str, n: int):
        """One raw take of `spoken`, cloned from the reference; reused from the work folder for take 0 unless --fresh."""
        nonlocal tts, sr
        raw = work / f"{name}.wav"
        if args.fresh or n > 0 or not raw.exists():
            if tts is None:
                tts = load_model(CLONE_MODEL); sr = getattr(tts, "sample_rate", 24000)
            mx.random.seed(100 + n)
            res = tts.generate(text=spoken, ref_audio=str(ref_audio), ref_text=ref_text, language="English")
            sf.write(raw, trim(np.concatenate([np.array(r.audio) for r in res]).astype(np.float32), sr), sr)
        return raw

    failures = []
    for n, text in enumerate(wanted, 1):
        name = clip_id(text); slow = work / f"{name}.slow.wav"; ok = False
        for t in range(args.max_takes):
            raw = take(text, name, t)
            tempo = tempo_for(text, length(raw))
            stretch(raw, slow, tempo)
            # Listen to the encoded clip, the one the app ships: AAC can turn a clean take into a misheard word.
            m4a = CLIPS / f"{name}.m4a"; encode(slow, m4a)
            same, heard = listen(m4a, text)
            seconds = duration(m4a)
            wpm = pace_wpm(text, seconds)
            if not (same and in_band(text, wpm)):
                print(f"  take {t} pace {wpm:.0f} or words {heard!r}", flush=True); m4a.unlink(missing_ok=True); raw.unlink(); continue
            clips[text] = {"file": m4a.name, "seconds": round(seconds, 2), "take": t, "tempo": round(tempo, 2), "wpm": round(wpm)}
            ok = True
            break
        print(f"[{n}/{len(wanted)}] {'ok ' if ok else 'FAIL'} {text}", flush=True)
        if not ok:
            failures.append(text)
        mx.clear_cache()
        save()

    # A number is checked by its words alone: one to three words have no pace to judge, and every number is said at the clone's own pace so they match.
    for k, (num, tone) in enumerate(wanted_numbers, 1):
        spoken = number_text(num, tone); name = number_clip_name(num, tone); ok = False
        for t in range(args.max_takes):
            raw = take(spoken, name, t)
            m4a = CLIPS / f"{name}.m4a"; encode(raw, m4a, NUMBER_BITRATE)
            same, heard = listen(m4a, spoken)
            if not same:
                print(f"  take {t} heard {heard!r}", flush=True); m4a.unlink(missing_ok=True); raw.unlink(); continue
            samples, rate = sf.read(raw, dtype="float32")
            numbers[tone][str(num)] = {"file": m4a.name, "seconds": round(duration(m4a), 2), "take": t, "fall": round(ends_lower(samples, rate), 1)}
            ok = True
            break
        print(f"[{k}/{len(wanted_numbers)}] {'ok ' if ok else 'FAIL'} {num} {tone}", flush=True)
        if not ok:
            failures.append(f"{num} {tone}")
        mx.clear_cache()
        if k % 25 == 0:
            save()

    # Drop clips whose line is no longer spoken, so the app does not ship dead audio.
    keep = set(lines)
    for text in [t for t in clips if t not in keep]:
        (CLIPS / clips[text]["file"]).unlink(missing_ok=True); del clips[text]
    save()
    if failures:
        print("lines with no clean take:", *failures, sep="\n  ")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
