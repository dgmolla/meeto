"""Tests for the pieces of the voice scripts that need no model: python3 -m unittest scripts/voice/test_voice.py"""
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check  # noqa: E402
from voice_common import clip_id, normalise, tempo_for  # noqa: E402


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

    def run_compare(self, lines, clips, heard, length):
        return check.compare(lines, clips, lambda p: heard[p.name], lambda p: length[p.name])

    def test_a_clip_that_says_another_word_is_reported(self):
        clips = {"Count the dots.": {"file": "a.m4a"}, "Your math grows.": {"file": "b.m4a"}}
        problems = self.run_compare(list(clips), clips, {"a.m4a": "Count the dots.", "b.m4a": "Your mouth grows."}, {"a.m4a": 2.0, "b.m4a": 2.0})
        self.assertEqual(problems, ["differs: wanted 'Your math grows.', heard 'Your mouth grows.'"])

    def test_a_clip_read_too_fast_is_reported_and_a_two_word_clip_is_not_timed(self):
        text = "Count the little dots again, one at a time."  # 9 words
        clips = {text: {"file": "a.m4a"}, "Tens next.": {"file": "b.m4a"}}
        heard = {"a.m4a": text, "b.m4a": "Tens next."}
        fast = self.run_compare(list(clips), clips, heard, {"a.m4a": 2.0, "b.m4a": 0.3})  # 9 words in a 2.0 s clip and a 0.45 s pause: 220 a minute
        self.assertEqual(len(fast), 1); self.assertIn("pace 220", fast[0])
        self.assertEqual(self.run_compare(list(clips), clips, heard, {"a.m4a": 3.4, "b.m4a": 0.3}), [])  # 140 a minute

    def test_a_take_is_slowed_to_the_target_but_never_below_the_floor(self):
        nine = "Count the little dots again, one at a time."
        self.assertAlmostEqual(tempo_for(nine, 3.0), 0.88, places=2)  # 9 words at 140 a minute take 3.86 s, less the 0.45 s pause: 3.41 s
        self.assertEqual(tempo_for(nine, 2.0), 0.8)  # would need 0.59: made again rather than stretched that far
        self.assertEqual(tempo_for(nine, 5.0), 1.0)  # already slow enough
        self.assertEqual(tempo_for("Ones first.", 0.5), 1.0)  # two words fit inside the pause

    def test_a_four_word_clip_is_timed(self):
        clips = {"Look at the tens.": {"file": "a.m4a"}}
        problems = self.run_compare(list(clips), clips, {"a.m4a": "Look at the tens."}, {"a.m4a": 0.55})  # 4 words in a 0.55 s clip and a 0.45 s pause: 240 a minute
        self.assertEqual(len(problems), 1)

    def test_missing_clip_missing_file_and_stray_clip_are_reported(self):
        clips = {"Old line.": {"file": "a.m4a"}, "Gone.": {"file": "nope.m4a"}}
        problems = self.run_compare(["New line.", "Gone."], clips, {"a.m4a": "Old line."}, {"a.m4a": 1.0})
        self.assertEqual(sorted(problems), ["missing file nope.m4a: Gone.", "no clip: New line.", "no line: Old line."])


if __name__ == "__main__":
    unittest.main()
