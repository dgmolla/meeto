"""What each voice step makes is named by its recipe, so a run redoes only the steps whose recipe changed.

Three steps make a clip, each keyed by what goes into it:
- Clone: the voice model says the words. Its key (clone_key) is the words it is asked to say, the seed, the model, the reference and the clone version of the take (CLONE_VERSION for a new one, the kept clip's own for a kept one).
  A take is a WAV in the take store under that key and is never deleted by a run, so a later finish or a reworded neighbour needs no new cloning.
- Finish: slow, cut, loudness and AAC. Its key (finish_key) is the take's key, the kind of clip and FINISH_VERSION; the manifest keeps it as the clip's `recipe`.
  Change the stretch, cut, loudness or bitrate, bump FINISH_VERSION, and the next run re-finishes every clip from its stored take with no voice model.
- Hear: Whisper's words for the finished file, keyed by the file's SHA-256 in hearing.json (hearing.py); a file that did not change is not heard again.

`plan` counts the work from these keys alone, with no model, so `render.py --plan` can say what a run costs before it starts.
"""
import hashlib
import json
import os
from pathlib import Path

from hearing import CHECK_MEMORY_MIB, file_sha256
from voice_common import NUMBER_MAX, TONES, clip_id, number_clip_name, number_text, piece_text

CLONE_MODEL = "mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit"
# Bump when how a take is cloned changes (model settings, trimming of the raw take), so takes made the old way are not reused for a NEW clip; a kept clip keeps its own take's version (below).
# 2: a take decodes the reference's tail and a group of up to 8 is said in one call (clone.py). A kept clip keeps the version of the take it was made from
# (its manifest entry's `clone`, LEGACY_CLONE_VERSION when absent), so a bump changes only new takes and never the clips kids already hear.
CLONE_VERSION = 2
LEGACY_CLONE_VERSION = 1
# The seed a clip's takes start at unless the run is given another; a clip made before the manifest kept its seed was made at this one.
DEFAULT_SEED = 100
# Bump when how a take is finished changes (slow-down, cut, loudness, bitrate), so every clip is finished again from its take.
FINISH_VERSION = 1
# The finish every clip shipped before the manifest kept a recipe was made with. Such a clip is judged, and stamped, at this version rather than the current one,
# so a FINISH_VERSION bump finishes it again from its take instead of recording the new finish on a file that was never made with it.
LEGACY_FINISH_VERSION = 1

# Rough seconds per clip a step takes on this Mac, from the numbers task: the voice model, six ffmpeg runs at a time, and Whisper's padded 30-second window.
SECONDS_PER_CLONE = 4.0
SECONDS_PER_FINISH = 0.02
SECONDS_PER_HEAR = 1.0
# What to declare in the heavy-run line: the voice model's process (capped at 6.5 GiB) and Whisper's (capped at 3.5 GiB) never share a process, so a run needs the larger one it may use.
CLONE_MEMORY_MIB = 7168  # the 6.5 GiB cap and about 0.5 GiB for Python and the files it holds
FINISH_MEMORY_MIB = 512


def pins(path=None) -> dict:
    """The pinned package versions in requirements.txt."""
    path = Path(path) if path else Path(__file__).resolve().parent / "requirements.txt"
    found = {}
    for line in path.read_text().splitlines():
        line = line.split("#")[0].strip()
        if line:
            name, _, version = line.partition("==")
            found[name.strip().lower()] = version.strip()
    return found


def environment_problems(pinned: dict, installed) -> list:
    """What differs between the pins and the installed packages; `installed(name)` returns a version or None."""
    problems = []
    for name, version in pinned.items():
        have = installed(name)
        if have != version:
            problems.append(f"{name}: pinned {version}, installed {have or 'nothing'}")
    return problems


def installed_version(name: str):
    from importlib.metadata import PackageNotFoundError, version
    try:
        return version(name)
    except PackageNotFoundError:
        return None


def require_environment() -> None:
    """Stop before a model step runs in an environment other than the pinned one."""
    problems = environment_problems(pins(), installed_version)
    if problems:
        raise SystemExit("the voice environment is not the pinned one (scripts/voice/requirements.txt):\n  " + "\n  ".join(problems))


def take_store() -> Path:
    """Where raw takes live between tasks: a folder in the Mac's user library, which no task's cleanup removes. MEADOW_VOICE_TAKES moves it."""
    override = os.environ.get("MEADOW_VOICE_TAKES")
    return Path(override) if override else Path.home() / "Library/Application Support/Meadow Voice/takes"


def reference_key(audio_path, text: str) -> str:
    return hashlib.sha256(f"{file_sha256(audio_path)}|{text}".encode()).hexdigest()[:16]


def clone_key(spoken: str, seed: int, reference: str, version=None) -> str:
    body = {"model": CLONE_MODEL, "version": CLONE_VERSION if version is None else version, "spoken": spoken, "seed": seed, "reference": reference}
    return hashlib.sha256(json.dumps(body, sort_keys=True).encode()).hexdigest()[:20]


def finish_key(job: dict, take_key: str, version=None) -> str:
    body = {"version": FINISH_VERSION if version is None else version, "take": take_key, "kind": job["kind"], "join": job["join"]}
    return hashlib.sha256(json.dumps(body, sort_keys=True).encode()).hexdigest()[:20]


def make_jobs(pieces, wanted_lines, numbers) -> list:
    """Every clip a run may make: a line or template piece (judged by words and pace) and a number in a tone (judged by words alone).
    A piece, and every number, is joined inside a sentence, so it is cut tight."""
    piece_set = set(pieces)
    jobs = [{"kind": "line", "key": t, "spoken": piece_text(t) if t in piece_set else t, "name": clip_id(t), "join": t in piece_set}
            for t in wanted_lines]
    jobs += [{"kind": "number", "key": (n, tone), "spoken": number_text(n, tone), "name": number_clip_name(n, tone), "join": True}
             for n, tone in numbers]
    return jobs


def number_range(spec: str) -> list:
    if spec == "none":
        return []
    first, _, last = spec.partition("-")
    return [(n, tone) for n in range(int(first), int(last or first) + 1) for tone in TONES]


def entry_of(job: dict, clips: dict, numbers: dict):
    if job["kind"] == "line":
        return clips.get(job["key"])
    n, tone = job["key"]
    return numbers.get(tone, {}).get(str(n))


def start(entry, seed: int, reseed: bool) -> tuple:
    """The seed and take a job starts from: its kept clip's own, so a re-finish uses the take that was heard and kept; a new clip, or a run given --seed, starts at take 0 of that seed."""
    if entry and not reseed:
        return entry.get("seed", DEFAULT_SEED), entry["take"]
    return seed, 0


def take_version(entry, reseed: bool = False) -> int:
    """The clone version of the take a job starts from: its kept clip's own (the legacy version when the entry does not say), else the current one for a new take."""
    if entry and not reseed:
        return entry.get("clone", LEGACY_CLONE_VERSION)
    return CLONE_VERSION


def usable_version(entry, reseed: bool, kept: bool, store: Path, spoken: str, seed: int, reference: str) -> int:
    """The clone version a job's first take is keyed at: its entry's own while that take is in the store (or the clip is kept, to be left alone when it is not), else the current one.
    A take that has to be cloned is only ever made, and keyed, at CLONE_VERSION: a version-1 key names a take made the old way."""
    version = take_version(entry, reseed)
    return version if kept or (store / f"{clone_key(spoken, seed, reference, version)}.wav").exists() else CLONE_VERSION


def is_kept(entry, reseed: bool, clips_dir=None) -> bool:
    """A clip already made, whose file is there, is kept: its own take is finished again and never replaced by another take, and only --seed asks for another reading of it.
    A clip whose file is gone has nothing to keep and is made like a new one."""
    return bool(entry) and not reseed and (clips_dir is None or (Path(clips_dir) / entry["file"]).exists())


def kept_take_key(job: dict, entry: dict, reference: str) -> str:
    """The clone key of a manifest entry's own take: its seed (the default one when the entry has none), take and clone version."""
    return clone_key(job["spoken"], entry.get("seed", DEFAULT_SEED) + entry["take"], reference, take_version(entry))


def recipe_of(job: dict, entry: dict, reference: str) -> str:
    """The recipe a manifest entry's clip was made with: the one it records, or for a clip finished before recipes existed, its own take finished at LEGACY_FINISH_VERSION."""
    return entry["recipe"] if "recipe" in entry else finish_key(job, kept_take_key(job, entry, reference), LEGACY_FINISH_VERSION)


def is_current(job: dict, entry, clips_dir: Path, reference: str) -> bool:
    """A clip is up to date when its file exists and the recipe it was made with is the one its own take and FINISH_VERSION give now.
    An entry with no recipe is current only while FINISH_VERSION is still LEGACY_FINISH_VERSION, and the run stamps it with that recipe."""
    if not entry or not (clips_dir / entry["file"]).exists():
        return False
    return recipe_of(job, entry, reference) == finish_key(job, kept_take_key(job, entry, reference))


def todo_jobs(jobs, clips: dict, numbers: dict, clips_dir: Path, reference: str, force: bool) -> list:
    """The jobs a run makes: every one when forced (--only), else those that are not current."""
    return [j for j in jobs if force or not is_current(j, entry_of(j, clips, numbers), clips_dir, reference)]


def plan(jobs, clips: dict, numbers: dict, store: Path, seed: int, reference: str, reseed: bool = False, clips_dir=None) -> dict:
    """The work a run would do for the jobs it makes (todo_jobs), counted without loading a model. A job is counted at its first take; takes the judge rejects add more.
    A finished file's bytes are not known before it is made, so every job is counted as heard."""
    todo = {"clone": 0, "finish": 0, "hear": 0, "kept": 0, "new": 0}
    for job in jobs:
        entry = entry_of(job, clips, numbers)
        job_seed, t = start(entry, seed, reseed)
        kept = is_kept(entry, reseed, clips_dir)
        version = usable_version(entry, reseed, kept, store, job["spoken"], job_seed + t, reference)
        todo["new"] += not kept
        if (store / f"{clone_key(job['spoken'], job_seed + t, reference, version)}.wav").exists():
            todo["finish"] += 1
            todo["hear"] += 1
        elif kept:
            todo["kept"] += 1  # a kept clip whose take is not in the store: cloning it now would make a new reading, so the clip stays as it is
        else:
            todo["clone"] += 1
            todo["finish"] += 1
            todo["hear"] += 1
    return todo


def shipped_without_take(jobs, clips: dict, numbers: dict, store: Path, reference: str, clips_dir: Path) -> list:
    """The shipped clips (an entry whose file is there, made at LEGACY_CLONE_VERSION) whose own take, at its own seed and take number, is not in the store.
    A take of a later clone version was made in a batch and cannot be made again alone, so it is never listed.
    Each job comes back with its `seed` (the model's seed for that take), `take` and `version`; save_takes.py remakes these the old way."""
    missing = []
    for job in jobs:
        entry = entry_of(job, clips, numbers)
        if not is_kept(entry, False, clips_dir):
            continue
        job_seed, t = start(entry, DEFAULT_SEED, False)
        version = take_version(entry)
        if version == LEGACY_CLONE_VERSION and not (store / f"{clone_key(job['spoken'], job_seed + t, reference, version)}.wav").exists():
            missing.append({**job, "seed": job_seed + t, "take": t, "version": version})
    return missing


def estimate(todo: dict) -> dict:
    seconds = todo["clone"] * SECONDS_PER_CLONE + todo["finish"] * SECONDS_PER_FINISH + todo["hear"] * SECONDS_PER_HEAR
    # A new take the judge rejects makes the run clone the next one, which no plan can count, so a run with any clone or new clip declares the voice model's memory.
    # A kept clip is never given another take, so a run that only finishes kept takes again loads no voice model, but it still hears every file in Whisper's process (held to CHECK_MEMORY_MIB).
    memory = CLONE_MEMORY_MIB if todo["clone"] or todo.get("new") else CHECK_MEMORY_MIB if todo["hear"] else FINISH_MEMORY_MIB
    return {"seconds": seconds, "memory_mib": memory}


def format_plan(todo: dict, total: int, current: int) -> str:
    est = estimate(todo)
    minutes = est["seconds"] / 60
    return "\n".join([
        f"{total} clips: {current} up to date",
        f"clone  {todo['clone']:5d}  (voice model, about {SECONDS_PER_CLONE:g} s each)",
        f"finish {todo['finish']:5d}  (ffmpeg, about {SECONDS_PER_FINISH:g} s each)",
        f"hear   {todo['hear']:5d}  (Whisper, about {SECONDS_PER_HEAR:g} s each)",
        f"time   about {minutes:.0f} min, more when takes are rejected and made again",
        f"declare {est['memory_mib']} MiB in the heavy-run line",
        *([f"kept   {todo['kept']:5d}  (shipped clips whose take is not in the take store: left as they are)"] if todo.get("kept") else []),
    ])
