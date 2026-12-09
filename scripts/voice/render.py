#!/usr/bin/env python3
"""Render Bee's fixed lines as AAC clips, check each by transcribing it back, and write the manifest.

Usage (from the repository root, inside the voice environment; see scripts/voice/README.md):
    python scripts/voice/render.py [--lines scripts/voice/lines.txt] [--work DIR] [--only TEXT ...] [--max-takes 4]

A clip is kept only when Whisper hears exactly the line's words and its pace lands in the band (voice_common.PACE_BAND).
The clone speaks faster than a child can follow, so each take is slowed toward PACE_TARGET with a pitch-preserving time stretch.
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
from voice_common import (PACE_MIN_WORDS, PACE_TARGET, SETTINGS_VERSION, VOICE_NAME, clip_id, in_band, normalise, pace_wpm,  # noqa: E402
                          word_count)

ROOT = Path(__file__).resolve().parents[2]
CLIPS = ROOT / "Packages/MeadowEngine/Sources/MeadowEngine/Clips"
REFERENCE = Path(__file__).resolve().parent / "reference"
CLONE_MODEL = "mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit"
WHISPER_MODEL = "mlx-community/whisper-large-v3-turbo-asr-fp16"
# A clip too short to time (under PACE_MIN_WORDS words) cannot be paced from its length, so every take is slowed by this fixed amount.
SHORT_CLIP_TEMPO = 0.72
# Stretching speech much below this smears it. A take that would need more is made again; the last take may go down to FLOOR_TEMPO.
GOOD_TEMPO = 0.8
FLOOR_TEMPO = 0.45


def stretch(src: Path, dst: Path, tempo: float) -> None:
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(src), "-af", f"rubberband=tempo={tempo:.4f}:formant=preserved",
                    "-ar", "24000", "-ac", "1", str(dst)], check=True)


def encode(wav: Path, out: Path) -> None:
    """AAC in an m4a, mono, matched loudness. 48 kbit/s keeps a few hundred clips well under 15 MB."""
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav), "-af", "loudnorm=I=-18:TP=-1.5:LRA=9",
                    "-ar", "24000", "-ac", "1", "-c:a", "aac", "-b:a", "48k", "-movflags", "+faststart", "-vn", str(out)], check=True)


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
    ap.add_argument("--only", nargs="*", help="render just these lines, even when a clip exists")
    ap.add_argument("--max-takes", type=int, default=8)
    ap.add_argument("--fresh", action="store_true", help="clone every line again instead of reusing takes in the work folder")
    args = ap.parse_args()

    import mlx.core as mx
    from mlx_audio.stt import load as load_stt
    from mlx_audio.tts.utils import load_model

    lines = [l.strip() for l in Path(args.lines).read_text().splitlines() if l.strip()]
    manifest_path = CLIPS / "manifest.json"
    manifest = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
    clips = manifest.get("clips", {}) if manifest.get("settings") == SETTINGS_VERSION else {}
    work = Path(args.work); work.mkdir(parents=True, exist_ok=True); CLIPS.mkdir(parents=True, exist_ok=True)

    wanted = args.only if args.only else [l for l in lines if not (l in clips and (CLIPS / clips[l]["file"]).exists())]
    ref_audio = REFERENCE / "bright-friend.wav"
    ref_text = (REFERENCE / "bright-friend.txt").read_text().strip()
    print(f"{len(wanted)} of {len(lines)} lines to render", flush=True)

    tts = None; sr = 24000
    stt = load_stt(WHISPER_MODEL)

    def listen(path: Path, text: str):
        r = stt.generate(str(path), language="en")
        return normalise(r.text) == normalise(text), r.text

    def length(path: Path) -> float:
        info = sf.info(path)
        return info.frames / info.samplerate

    def save() -> None:
        manifest_path.write_text(json.dumps({"voice": VOICE_NAME, "settings": SETTINGS_VERSION, "clips": dict(sorted(clips.items()))}, indent=1, ensure_ascii=False) + "\n")

    failures = []
    for n, text in enumerate(wanted, 1):
        name = clip_id(text); raw = work / f"{name}.wav"; slow = work / f"{name}.slow.wav"; ok = False; note = ""
        for take in range(args.max_takes):
            if args.fresh or take > 0 or not raw.exists():
                if tts is None:
                    tts = load_model(CLONE_MODEL); sr = getattr(tts, "sample_rate", 24000)
                mx.random.seed(100 + take)
                res = tts.generate(text=text, ref_audio=str(ref_audio), ref_text=ref_text, language="English")
                sf.write(raw, trim(np.concatenate([np.array(r.audio) for r in res]).astype(np.float32), sr), sr)
            timed = word_count(text) >= PACE_MIN_WORDS
            tempo = PACE_TARGET / pace_wpm(text, length(raw)) if timed else SHORT_CLIP_TEMPO
            tempo = min(1.0, tempo)
            last = take == args.max_takes - 1
            if timed and tempo < (FLOOR_TEMPO if last else GOOD_TEMPO):
                note = f"take {take} needs tempo {tempo:.2f}"; print("  " + note, flush=True); raw.unlink(); continue
            tempo = max(FLOOR_TEMPO, tempo)
            stretch(raw, slow, tempo)
            same, heard = listen(slow, text)
            wpm = pace_wpm(text, length(slow))
            if not (same and in_band(text, wpm)):
                note = f"take {take} pace {wpm:.0f} or words {heard!r}"; print("  " + note, flush=True); raw.unlink(); continue
            m4a = CLIPS / f"{name}.m4a"; encode(slow, m4a)
            clips[text] = {"file": m4a.name, "seconds": round(length(slow), 2), "take": take, "tempo": round(tempo, 2), "wpm": round(wpm)}
            ok = True
            break
        print(f"[{n}/{len(wanted)}] {'ok ' if ok else 'FAIL'} {text}", flush=True)
        if not ok:
            failures.append(text)
        mx.clear_cache()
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
