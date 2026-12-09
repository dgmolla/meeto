"""Shared pieces of the voice scripts: how a line is named and how spoken words are compared."""
import hashlib
import re

# The voice Bee has: the "bright friend" designed voice, cloned from a short reference so every clip sounds like one person.
VOICE_NAME = "bright-friend"
SETTINGS_VERSION = 1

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
    text = text.lower().replace("\u2019", "'")
    # "10's" and "10s" are how the recogniser writes "tens"; apostrophes go so "ten's" and "tens" agree.
    text = re.sub(r"(\d+)'?s\b", lambda m: " " + number_words(int(m.group(1))) + "s ", text)
    text = re.sub(r"\d+", lambda m: " " + number_words(int(m.group())) + " ", text)
    text = re.sub(r"[^a-z ]", "", text.replace("'", ""))
    # The recogniser writes "a hundred" as 100, which reads back as "one hundred".
    return re.sub(r"\b(a|one) hundred\b", "hundred", " ".join(text.split()))


def clip_id(text: str) -> str:
    """A stable file name for a line: the same words always give the same name, a reworded line gets a new one."""
    return hashlib.sha1(" ".join(text.split()).encode("utf-8")).hexdigest()[:12]
