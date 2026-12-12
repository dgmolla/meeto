"""How the voice model says a batch of jobs: the one place render.py and the 40-number gate (measure_clone.py) make takes, so the gate measures what a run does.

Two changes to mlx-audio's own steps, each kept only while the gate (measure_clone.py) shows the same 40 numbers sound the same both ways:
- tail: the model decodes the reference's codes together with the new ones and cuts the reference's share off the audio. Only the last `tail` frames
  (12 a second) are kept as that lead-in, so a take no longer decodes the whole reference every time.
- batch: up to 8 jobs are said in one call of mlx-audio's batch_generate, which shares the reference's setup and runs the talker once for all of them.
  The batch is seeded once, from its first job's seed, so a take of a batch is stored under its own job's key but is not reproducible alone.
"""
import numpy as np

# What measure_clone.py's gate kept: 25 frames (2 s) of the reference is the lead-in mlx-audio's own streaming decode uses; a call says up to 8 jobs.
# None keeps mlx-audio's full-reference decode; a batch of 1 keeps one job per call (generate).
TAIL_FRAMES = 25
BATCH_SIZE = 8


def use_tail(tts, frames: int) -> None:
    """Make tts decode only the last `frames` frames of the reference ahead of each new take (the private _decode_icl_generated_codes is where
    batch_generate decodes; its signature is pinned by requirements.txt)."""
    original = tts._decode_icl_generated_codes
    tts._decode_icl_generated_codes = lambda generated, ref_codes: original(generated, ref_codes[:, :, -frames:])


def samples_of(results, count: int) -> list:
    """Each job's audio, in job order, from a batch call's results."""
    audio = [[] for _ in range(count)]
    for r in results:
        audio[r.sequence_idx].append(np.array(r.audio))
    return [np.concatenate(a).astype(np.float32) for a in audio]


def say(tts, mx, jobs, ref_audio, ref_text, tail=TAIL_FRAMES, batch=BATCH_SIZE):
    """Say every job's words and yield (job, samples) as each group finishes. A job is {"spoken", "seed", ...}."""
    if tail:
        use_tail(tts, tail)
    # Close lengths together, so a group does not wait on its longest member while the short ones sit finished.
    ordered = sorted(jobs, key=lambda j: len(j["spoken"]))
    for group in (ordered[i:i + batch] for i in range(0, len(ordered), batch)):
        mx.random.seed(group[0]["seed"])
        if batch == 1 and not tail:
            res = tts.generate(text=group[0]["spoken"], ref_audio=ref_audio, ref_text=ref_text, language="English")
            audio = [np.concatenate([np.array(r.audio) for r in res]).astype(np.float32)]
        else:
            res = tts.batch_generate(texts=[j["spoken"] for j in group], ref_audio=ref_audio, ref_text=ref_text, lang_code="auto")
            audio = samples_of(res, len(group))
        for job, samples in zip(group, audio):
            yield job, samples
        mx.clear_cache()
