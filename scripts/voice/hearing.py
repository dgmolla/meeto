"""The one place a voice clip is heard: Whisper with greedy decoding, and a committed record of what each file sounded like.

The record (hearing.json) maps a file's SHA-256 to the words Whisper heard in it and the file's length in seconds, under one recogniser and its settings. A file with the same bytes
is never heard again by render.py, check.py or check_joins.py; a changed file has a new hash and is heard once. The record stores the words,
never a pass or fail, so a change to normalise() or the pace band needs no new hearing. A record made by another recogniser or other settings
is ignored whole, because its words may differ.
"""
import hashlib
import json
import os
import subprocess
from pathlib import Path

RECORD = Path(__file__).resolve().parent / "hearing.json"
RECOGNISER = "mlx-community/whisper-large-v3-turbo-asr-fp16"
# A single temperature, not Whisper's default tuple: the tuple retries a doubtful hearing at higher temperatures, which sample at random, so one file
# was heard three ways in three runs. Greedy decoding hears the same words every time, which is what lets a recorded hearing stand for the file.
SETTINGS = {"language": "en", "temperature": 0.0}
# A check holds only Whisper (about 3 GB measured); this is what to declare in the heavy-run line and where MLX is held to.
CHECK_MEMORY_MIB = 3584


def recogniser_key(model: str = RECOGNISER, settings: dict = SETTINGS) -> str:
    return hashlib.sha256(json.dumps({"model": model, "settings": settings}, sort_keys=True).encode()).hexdigest()[:16]


def file_sha256(path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def audio_seconds(path) -> float:
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)], capture_output=True, text=True, check=True)
    return float(out.stdout)


def join_key(hashes, gap: float, rate: int) -> str:
    """A joined sentence is its clips' hashes in order, the silence between them and the sample rate they are joined at."""
    return hashlib.sha256(f"{gap}|{rate}|{','.join(hashes)}".encode()).hexdigest()


def limit_memory(mx, mib: int = CHECK_MEMORY_MIB) -> None:
    """Hold MLX to the memory a script declares, and its cache to 1 GB on top of the model."""
    mx.set_cache_limit(1 << 30)
    mx.set_memory_limit(mib << 20)


def load_whisper():
    from mlx_audio.stt import load
    return load(RECOGNISER)


class Hearing:
    def __init__(self, path=RECORD, loader=load_whisper, recogniser: str = RECOGNISER, settings: dict = SETTINGS, measure=audio_seconds):
        self.measure = measure
        self.path, self.loader, self.recogniser, self.settings = Path(path), loader, recogniser, settings
        self.key = recogniser_key(recogniser, settings)
        self.files, self.joins = {}, {}
        self.fresh = set()  # hashes the model heard during this run, new or as a spot check
        self.new = set()  # hashes the record lacked, heard and recorded during this run
        self.dirty = False  # the record holds something the file does not
        self._model = None
        if self.path.exists():
            data = json.loads(self.path.read_text())
            if data.get("recogniser", {}).get("key") == self.key:
                self.files, self.joins = data.get("files", {}), data.get("joins", {})

    def _transcribe(self, path) -> str:
        if self._model is None:
            self._model = self.loader()
        return self._model.generate(str(path), **self.settings).text.strip()

    def listen(self, path) -> str:
        """Hear a file with the model, whatever the record holds."""
        text = self._transcribe(path)
        self.fresh.add(file_sha256(path))
        return text

    def entry(self, path) -> dict:
        """The record's words and length for a file: from the record when its bytes were heard before, else heard and measured now and recorded."""
        sha = file_sha256(path)
        if sha not in self.files:
            self.files[sha] = {"words": self._transcribe(path), "seconds": round(self.measure(path), 3)}
            self.fresh.add(sha); self.new.add(sha); self.dirty = True
        return self.files[sha]

    def hear(self, path) -> str:
        return self.entry(path)["words"]

    def seconds(self, path) -> float:
        return self.entry(path)["seconds"]

    def hear_join(self, key: str, make_wav) -> str:
        """The words in a joined sentence; `make_wav()` returns the path of its audio and is called only when the record has no hearing for the key."""
        if key not in self.joins:
            self.joins[key] = self._transcribe(make_wav())
            self.dirty = True
        return self.joins[key]

    def prune(self, keep_files) -> None:
        """Forget files that no clip has the bytes of any more."""
        kept = {k: v for k, v in self.files.items() if k in keep_files}
        self.dirty = self.dirty or len(kept) != len(self.files)
        self.files = kept

    def release(self) -> None:
        self._model = None

    def save(self) -> None:
        if not self.dirty:
            return
        body = {"recogniser": {"model": self.recogniser, "settings": self.settings, "key": self.key},
                "files": dict(sorted(self.files.items())), "joins": dict(sorted(self.joins.items()))}
        tmp = self.path.with_suffix(".tmp")
        tmp.write_text(json.dumps(body, indent=0, ensure_ascii=False) + "\n")
        os.replace(tmp, self.path); self.dirty = False  # a run stopped mid-write keeps the last whole record
