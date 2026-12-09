#!/usr/bin/env python3
"""Cut the short reference clip Bee's voice is cloned from, and write what it says.

Usage: python scripts/voice/make_reference.py SOURCE.wav
SOURCE is a take of the designed "bright friend" voice. The reference is the start of it, up to the first pause of 0.35 s
or more after 3 s (or 9 s at most), so it is whole phrases, slowed to REFERENCE_TEMPO because the clone speaks about as fast as its
reference and the plan's pace is slower than the chosen sample. Its words come from Whisper, not from what was asked for.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

OUT = Path(__file__).resolve().parent / "reference"
REFERENCE_TEMPO = 0.85


def cut_point(a: np.ndarray, sr: int, min_s: float = 3.0, max_s: float = 9.0, pause_s: float = 0.35) -> int:
    hop = int(sr * 0.02)
    rms = np.array([np.sqrt(np.mean(a[i:i + hop] ** 2)) for i in range(0, len(a) - hop, hop)])
    run = 0
    for i, r in enumerate(rms):
        run = run + 1 if r < 0.01 else 0
        if run * 0.02 >= pause_s and i * 0.02 > min_s:
            return min((i - run // 2) * hop, int(max_s * sr))
        if i * 0.02 > max_s:
            break
    return min(len(a), int(max_s * sr))


def main() -> None:
    from mlx_audio.stt import load
    a, sr = sf.read(sys.argv[1], dtype="float32")
    if a.ndim > 1:
        a = a.mean(axis=1)
    ref = a[: cut_point(a, sr)]
    OUT.mkdir(exist_ok=True)
    whole = OUT / "bright-friend-whole.wav"
    sf.write(whole, ref, sr, subtype="PCM_16")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(whole), "-af", f"rubberband=tempo={REFERENCE_TEMPO}:formant=preserved",
                    "-ac", "1", "-sample_fmt", "s16", str(OUT / "bright-friend.wav")], check=True)
    whole.unlink()
    ref = sf.read(OUT / "bright-friend.wav", dtype="float32")[0]
    text = load("mlx-community/whisper-large-v3-turbo-asr-fp16").generate(str(OUT / "bright-friend.wav"), language="en").text.strip()
    (OUT / "bright-friend.txt").write_text(text + "\n")
    print(f"reference {len(ref) / sr:.1f} s: {text}")


if __name__ == "__main__":
    main()
