#!/usr/bin/env python3
"""Join check: say sentences the way Speaker does (their clips back to back with the piece gap) and read the words of each join from the hearing record, hearing only a join the record lacks (a new set of clip hashes or gap).

Usage (inside the voice environment), after the engine writes a sample of the sentences it would join:
    MEADOW_WRITE_JOINS=/path/joins.json swift test --package-path Packages/MeadowEngine --filter testWriteJoinSampleWhenAsked
    python scripts/voice/check_joins.py /path/joins.json
Prints two lists and two counts. A word difference is a sentence whose joined clips are not heard as that sentence (a spelling of the same sound, such as "for" for "four", is not a difference): what a wrong number or a wrong template piece looks like. A break is a sentence-ending mark heard inside a sentence, a join long enough to be heard as a pause between sentences. Exits 1 only on a word difference; breaks are a measure to bring down, not a pass or fail.
The tone of a clip is not heard here: the engine sweep checks which tone each join uses.
"""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hearing import CHECK_MEMORY_MIB, Hearing, file_sha256, join_key, limit_memory  # noqa: E402
from voice_common import PIECE_GAP, same_sound, sentence_breaks  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
CLIPS = ROOT / "Packages/MeadowEngine/Sources/MeadowEngine/Clips"
RATE = 24000


def decode(path: Path):
    import numpy as np
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", str(path), "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32)


def join(files, clips_dir: Path = CLIPS):
    """The clips one after another with PIECE_GAP seconds of silence between them, as Speaker plays a joined sentence."""
    import numpy as np
    gap = np.zeros(int(RATE * PIECE_GAP), np.float32)
    out = []
    for n, f in enumerate(files):
        if n:
            out.append(gap)
        out.append(decode(clips_dir / f))
    return np.concatenate(out)


def check_sample(sample, hearing, clips_dir: Path = CLIPS, tmp: Path = None):
    """Word differences and breaks in a sample of joined sentences. A join is heard once per set of clip hashes and gap, then read from the record."""
    import soundfile as sf
    differing, broken = [], []
    for item in sample:
        key = join_key([file_sha256(clips_dir / f) for f in item["files"]], PIECE_GAP, RATE)

        def make_wav():
            wav = tmp / "join.wav"
            sf.write(wav, join(item["files"], clips_dir), RATE)
            return wav

        heard = hearing.hear_join(key, make_wav)
        if same_sound(heard) != same_sound(item["sentence"]):
            differing.append(f"differs: wanted {item['sentence']!r}, heard {heard!r}")
        elif sentence_breaks(heard) > sentence_breaks(item["sentence"]):
            broken.append(f"broken: {item['sentence']!r} was heard as {heard!r}")
    return differing, broken


def main() -> int:
    sample = json.loads(Path(sys.argv[1]).read_text())
    import mlx.core as mx
    limit_memory(mx, CHECK_MEMORY_MIB)
    hearing = Hearing()
    held = len(hearing.joins)
    with tempfile.TemporaryDirectory() as tmp:
        differing, broken = check_sample(sample, hearing, tmp=Path(tmp))
    hearing.save()
    for line in differing + broken:
        print(line)
    print(f"{len(sample)} joined sentences, {len(differing)} word differences, {len(broken)} heard with a break; {len(hearing.joins) - held} joins heard new, the rest read from the record")
    return 1 if differing else 0


if __name__ == "__main__":
    sys.exit(main())
