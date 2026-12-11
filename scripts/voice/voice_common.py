"""Shared pieces of the voice scripts: how a line is named and how spoken words are compared."""
import hashlib
import re

# The voice Bee has: the "bright friend" designed voice, cloned from a short reference so every clip sounds like one person.
VOICE_NAME = "bright-friend"
SETTINGS_VERSION = 4

# Numbers 0 to 999 are made twice: with the voice still going (a number in the middle of a sentence, so more words follow)
# and with it falling (the last thing in a sentence). Speaker joins them to the template pieces with a short gap (SpokenClips.pieceGap).
NUMBER_MAX = 999
TONES = ("still", "ending")
NUMBER_BITRATE = "48k"
# The silence Speaker leaves between the clips of one joined sentence (SpokenClips.pieceGap); keep the two the same.
PIECE_GAP = 0.06

# Bee speaks at a child's pace: the plan's target is 130 to 145 words a minute, counted the way the chosen sample was: with the pause
# between sentences. A clip of PACE_MIN_WORDS words or more must land inside PACE_BAND; one to three words are too brief to judge.
# render.py slows each clip toward PACE_TARGET to no less than MIN_TEMPO of its speed (a deeper stretch smears speech) and check.py rejects one outside the band.
PACE_TARGET = 140
# The upper bound is the plan's 115-165 around its 130-145 target. The lower bound is looser for one sentence on its own, because the
# pause weighs more against a short sentence than against a whole line, and a sentence cannot be sped up without hurrying speech.
PACE_BAND = (90, 165)
PACE_MIN_WORDS = 4
MIN_TEMPO = 0.8
# The silence Speaker leaves after a recorded sentence (SpokenClips.sentencePause); keep the two the same.
SENTENCE_PAUSE = 0.45

_ONES = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
         "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
_TENS = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]


def number_words(n: int) -> str:
    if n < 20:
        return _ONES[n]
    if n < 100:
        return _TENS[n // 10] + ("" if n % 10 == 0 else " " + _ONES[n % 10])
    return _ONES[n // 100] + " hundred" + ("" if n % 100 == 0 else " " + number_words(n % 100))


def normalise(text: str) -> str:
    """Lower case, digits as words, no punctuation: what a listener would write down."""
    text = text.lower().replace("\u2019", "'").replace("-", " ")
    # "10's" and "10s" are how the recogniser writes "tens"; apostrophes go so "ten's" and "tens" agree.
    text = re.sub(r"(\d+)'?s\b", lambda m: " " + number_words(int(m.group(1))) + "s ", text)
    text = re.sub(r"\d+", lambda m: " " + number_words(int(m.group())) + " ", text)
    text = re.sub(r"[^a-z ]", "", text.replace("'", ""))
    # The recogniser writes "a hundred" as 100, which reads back as "one hundred".
    text = re.sub(r"\b(a|one) hundred\b", "hundred", " ".join(text.split()))
    # The recogniser writes "take away" as one word.
    return re.sub(r"\btakeaway\b", "take away", text)


def clip_id(text: str) -> str:
    """A stable file name for a line: the same words always give the same name, a reworded line gets a new one."""
    return hashlib.sha1(" ".join(text.split()).encode("utf-8")).hexdigest()[:12]


def word_count(text: str) -> int:
    return len(normalise(text).split())


def pace_wpm(text: str, clip_seconds: float) -> float:
    """Words a minute for a sentence as Speaker plays it: its clip, then the pause before the next sentence."""
    return 60.0 * word_count(text) / (clip_seconds + SENTENCE_PAUSE)


def tempo_for(text: str, raw_seconds: float) -> float:
    """How much to slow a raw take so the sentence and its pause run at PACE_TARGET, never deeper than MIN_TEMPO, never faster than raw."""
    wanted = 60.0 * word_count(text) / PACE_TARGET - SENTENCE_PAUSE
    return 1.0 if wanted <= 0 else max(MIN_TEMPO, min(1.0, raw_seconds / wanted))


def in_band(text: str, wpm: float) -> bool:
    return word_count(text) < PACE_MIN_WORDS or PACE_BAND[0] <= wpm <= PACE_BAND[1]


def number_text(n: int, tone: str) -> str:
    """What the voice is asked to say for a number: its words, then the mark that sets the tone ("forty seven," keeps going, "forty seven." ends)."""
    return number_words(n) + ("," if tone == "still" else ".")


def number_clip_name(n: int, tone: str) -> str:
    return clip_id(f"number {tone} {n}")


def ends_lower(samples, sr: int) -> float:
    """Semitones the pitch falls between the middle and the last part of a clip (positive is falling). Rough: a sanity check on the tone, not a judge."""
    import numpy as np

    def f0(x):
        x = x - x.mean()
        if len(x) < 400 or np.abs(x).max() < 1e-3:
            return None
        ac = np.correlate(x, x, "full")[len(x) - 1:]
        lo, hi = int(sr / 400), int(sr / 70)
        lag = lo + int(np.argmax(ac[lo:hi]))
        return sr / lag if ac[lag] > 0.3 * ac[0] else None

    idx = np.where(np.abs(samples) > 0.01)[0]
    if not len(idx):
        return 0.0
    voiced = samples[idx[0]: idx[-1]]
    third = max(len(voiced) // 3, 1)
    mid = [f0(voiced[a: a + int(sr * 0.04)]) for a in range(third, 2 * third, int(sr * 0.02))]
    end = [f0(voiced[a: a + int(sr * 0.04)]) for a in range(2 * third, len(voiced) - int(sr * 0.04), int(sr * 0.02))]
    mid, end = [v for v in mid if v], [v for v in end if v]
    if not mid or not end:
        return 0.0
    return float(12 * np.log2(np.median(mid) / np.median(end)))


def sentence_breaks(text: str) -> int:
    """Marks that end a sentence before the text's own last character, plus colons and semicolons: where a listener heard it pause and stop."""
    body = text.strip()[:-1]
    return sum(body.count(c) for c in ".?!:;")


def piece_text(text: str) -> str:
    """What the voice is asked to say for a template piece. A piece that has a number after it (no mark closing it) ends in a comma, so the voice keeps going into the number,
    as number_text does for a number with more words after it; one that closes a sentence keeps its own mark."""
    return text if text[-1] in ".?!:," else text + ","


# Words a recogniser may spell another way for the same sound. Each spelling on the left is replaced by the word on the right, on both sides of a comparison.
SAME_SOUND = {"for": "four", "to": "two", "too": "two", "once": "ones", "ate": "eight", "won": "one"}


def same_sound(text: str) -> str:
    """normalise(text) with same-sound spellings folded, so "ones" heard as "once" or "four" as "for" match while "hundredths" for "hundreds" does not."""
    return " ".join(SAME_SOUND.get(w, w) for w in normalise(text).split())


def name_text(name: str) -> str:
    """What the voice is asked to say for a name: the hand-off greeting, as the app shows it (FixedLines.greetingPrefix)."""
    return f"Hi, {name}!"


def name_key(name: str) -> str:
    """How the app looks a nickname up (SpokenClips.nameKey): ASCII letters only, lower case, accents folded."""
    import unicodedata
    folded = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()
    return re.sub(r"[^a-z]", "", folded.lower())


def spelling_key(name: str) -> str:
    """A name by its sound, roughly: the recogniser writes "Aliyah" for "Aaliyah" and "Jaxon" for "Jackson" and nobody can say which is right.
    Doubled letters, h, j and the common spellings of one sound are folded, so two spellings of one name agree. It is
    a check on the clip's name, not a proof of its pronunciation."""
    k = name_key(name)
    for a, b in (("ph", "f"), ("ck", "k"), ("ch", "k"), ("sh", "s"), ("th", "t"), ("c", "k"), ("q", "k"), ("x", "ks"), ("z", "s"), ("w", "v"), ("y", "i")):
        k = k.replace(a, b)
    k = re.sub(r"(.)\1+", r"\1", k)
    return re.sub(r"[hj]", "", k)


def name_clip_matches(heard: str, name: str) -> bool:
    """Whether the recogniser heard "Hi, <name>!": the greeting word for word, the name by its spelling_key (names have no single spelling)."""
    words = normalise(heard).split()
    return len(words) >= 2 and words[0] == "hi" and spelling_key("".join(words[1:])) == spelling_key(name)
