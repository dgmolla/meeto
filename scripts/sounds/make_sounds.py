#!/usr/bin/env python3
"""Makes Meadow's success sounds: the Pollen trail chime for a right answer, its softer step note and the finish tune for the Done screen.

Nothing is sampled or downloaded: each cue is a few synthesised glass notes in a small fixed room, so the
files can be remade exactly. Ported from the plan's synth.js (Pollen trail direction only).

    python3 scripts/sounds/make_sounds.py            # writes App/Meadow/Sounds/pollen-right.wav, pollen-step.wav and pollen-finish.wav

Levels: the peak is trimmed so a right-answer cue measures about -24 LUFS (6 dB under Bee's voice) and a step
note about -26 LUFS and the finish tune about -21 LUFS; `ffmpeg -i f.wav -af ebur128 -f null -` reads them. A cue is at most 1.1 s long and fades
out over its last 0.35 s, so the next card never waits on it. The finish tune is at most 3.6 s and fades out over its last 0.7 s.
"""
import math
import struct
import sys
import wave
from pathlib import Path

SR = 44100
TAU = math.pi * 2

# [ratio, amplitude, decay seconds] per partial, and the attack in seconds.
GLASS = {"p": [(1, 1, 0.34), (2.76, 0.3, 0.14), (5.4, 0.1, 0.07)], "a": 0.002}
MUSICBOX = {"p": [(1, 1, 1.0), (2, 0.32, 0.55), (3, 0.14, 0.32), (4.95, 0.07, 0.18), (6.8, 0.04, 0.1)], "a": 0.0015}

# Notes: (start seconds, MIDI note, gain).
CUES = {
    "pollen-right": {"peak_db": -13.0,
                     "notes": [(0, 98, 0.75), (0.055, 100, 0.65), (0.11, 103, 0.6), (0.165, 107, 0.5)]},
    "pollen-step": {"peak_db": -15.5,
                    "notes": [(0, 103, 0.7), (0.06, 107, 0.45)]},
    # A music-box climb with a low bass, then a glass sparkle on top: it plays as the flower starts to grow.
    "pollen-finish": {"peak_db": -10.7, "seconds": 3.6, "fade_out": 0.7, "inst": MUSICBOX,
                      "notes": [(0, 91, 1), (0.2, 93, 1), (0.4, 95, 1), (0.6, 98, 1), (0.8, 95, 0.8), (1.0, 98, 1), (1.2, 103, 1),
                                (0, 79, 0.45), (0.8, 74, 0.4), (1.2, 79, 0.5), (1.2, 86, 0.4),
                                (1.32, 107, 0.3, GLASS), (1.38, 110, 0.25, GLASS), (1.44, 115, 0.2, GLASS)]},
}
MAX_SECONDS = 1.1
FADE_OUT = 0.35


def mtof(m):
    return 440 * 2 ** ((m - 69) / 12)


def add_note(buf, start_s, midi, gain, inst=GLASS):
    start = round(start_s * SR)
    f = mtof(midi)
    nyq = SR / 2
    # Higher notes lose some brightness so nothing is shrill.
    bright = 0.6 if midi > 96 else (0.8 if midi > 88 else 1)
    for idx, (ratio, amp0, decay) in enumerate(inst["p"]):
        fp = f * ratio
        if fp >= nyq * 0.9:
            continue
        amp = gain * amp0 * (1 if idx == 0 else bright)
        tau = decay * (0.8 if midi > 90 else 1)
        n = min(round(tau * 7 * SR), len(buf) - start)
        phase = idx * 0.7
        for k in range(n):
            t = k / SR
            a = t / inst["a"] if t < inst["a"] else 1
            tail = (n - k) / 256 if k > n - 256 else 1
            buf[start + k] += amp * a * tail * math.exp(-t / tau) * math.sin(TAU * fp * t + phase)


def room(x, wet):
    """A small fixed room: four combs and two all-passes (Schroeder), mixed in at `wet`."""
    combs = [[round(s * SR), [0.0] * round(s * SR), 0] for s in (0.0297, 0.0371, 0.0411, 0.0437)]
    aps = [[round(s * SR), [0.0] * round(s * SR), 0] for s in (0.005, 0.0017)]
    y = [0.0] * len(x)
    damp = 0.0
    for n, xn in enumerate(x):
        s = 0.0
        for c in combs:
            d, b, i = c
            out = b[i]
            b[i] = xn + out * 0.72
            c[2] = (i + 1) % d
            s += out
        damp += 0.35 * (s - damp)
        s = damp * 0.25
        for a in aps:
            d, b, i = a
            bo = b[i]
            v = s + 0.6 * bo
            b[i] = v
            a[2] = (i + 1) % d
            s = bo - 0.6 * v
        y[n] = xn + wet * s
    return y


def render(name):
    cue = CUES[name]
    length = round(cue.get("seconds", MAX_SECONDS) * SR)
    dry = [0.0] * length
    for note in cue["notes"]:
        t, m, g = note[:3]
        add_note(dry, t, m, g, note[3] if len(note) > 3 else cue.get("inst", GLASS))
    y = room(dry, 0.9)
    peak = max(abs(v) for v in y) or 1
    k = 10 ** (cue["peak_db"] / 20) / peak
    fade_in = round(0.002 * SR)
    fade_out = round(cue.get("fade_out", FADE_OUT) * SR)
    for j in range(length):
        e = j / fade_in if j < fade_in else 1
        if j > length - fade_out:
            e *= (length - j) / fade_out
        y[j] *= k * e
    return y


def write(path, samples):
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", max(-32768, min(32767, round(v * 32767)))) for v in samples))


if __name__ == "__main__":
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / "App/Meadow/Sounds"
    out.mkdir(parents=True, exist_ok=True)
    for name in CUES:
        write(out / f"{name}.wav", render(name))
        print("wrote", out / f"{name}.wav")
