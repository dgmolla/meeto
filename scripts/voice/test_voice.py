"""Tests for the pieces of the voice scripts that need no model: python3 -m unittest scripts/voice/test_voice.py"""
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check  # noqa: E402
from voice_common import clip_id, normalise  # noqa: E402


class Normalise(unittest.TestCase):
    def test_recogniser_spellings_match_the_written_line(self):
        self.assertEqual(normalise("10's next"), normalise("Tens next."))
        self.assertEqual(normalise("Trade 100 for 10 tens first."), normalise("Trade a hundred for ten tens first."))
        self.assertEqual(normalise("Trade 10 10s for a new 100."), normalise("Trade ten tens for a new hundred."))
        self.assertEqual(normalise("Making 10"), "making ten")

    def test_a_different_word_is_not_equal(self):
        self.assertNotEqual(normalise("Meadow is where your mouth grows."), normalise("Meadow is where your math grows."))
        self.assertNotEqual(normalise("Tens next."), normalise("Ones next."))

    def test_clip_id_is_stable_and_follows_the_words(self):
        self.assertEqual(clip_id("Hi!  There"), clip_id("Hi! There"))
        self.assertNotEqual(clip_id("Hi!"), clip_id("Hi."))


class Compare(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        check.CLIPS = Path(self.dir.name)
        for name in ("a.m4a", "b.m4a"):
            (Path(self.dir.name) / name).write_bytes(b"x")

    def tearDown(self):
        self.dir.cleanup()

    def test_a_clip_that_says_another_word_is_reported(self):
        clips = {"Count the dots.": {"file": "a.m4a"}, "Your math grows.": {"file": "b.m4a"}}
        heard = {"a.m4a": "Count the dots.", "b.m4a": "Your mouth grows."}
        problems = check.compare(list(clips), clips, lambda p: heard[p.name])
        self.assertEqual(problems, ["differs: wanted 'Your math grows.', heard 'Your mouth grows.'"])

    def test_missing_clip_missing_file_and_stray_clip_are_reported(self):
        clips = {"Old line.": {"file": "a.m4a"}, "Gone.": {"file": "nope.m4a"}}
        problems = check.compare(["New line.", "Gone."], clips, lambda p: "Old line.")
        self.assertEqual(sorted(problems), ["missing file nope.m4a: Gone.", "no clip: New line.", "no line: Old line."])


if __name__ == "__main__":
    unittest.main()
