"""Tests for the pieces of the voice scripts that need no model: python3 -m unittest scripts/voice/test_voice.py"""
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check  # noqa: E402
import check_joins  # noqa: E402
import render  # noqa: E402
from voice_common import name_clip_matches, name_key, name_text, spelling_key, clip_id, normalise, number_clip_name, number_text, piece_text, same_sound, sentence_breaks, tempo_for  # noqa: E402


class Normalise(unittest.TestCase):
    def test_recogniser_spellings_match_the_written_line(self):
        self.assertEqual(normalise("10's next"), normalise("Tens next."))
        self.assertEqual(normalise("Trade 100 for 10 tens first."), normalise("Trade a hundred for ten tens first."))
        self.assertEqual(normalise("Trade 10 10s for a new 100."), normalise("Trade ten tens for a new hundred."))
        self.assertEqual(normalise("Making 10"), "making ten")

    def test_hyphenated_numbers_and_takeaway_match_the_written_words(self):
        self.assertEqual(normalise("Forty-two plus thirteen."), normalise("42 plus 13."))
        self.assertEqual(normalise("38 Takeaway 12"), normalise("38 take away 12."))
        self.assertNotEqual(normalise("Forty-two plus thirteen."), normalise("42 plus 30."))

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


class Numbers(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        check.CLIPS = Path(self.dir.name)

    def tearDown(self):
        self.dir.cleanup()

    def test_the_mark_sets_the_tone_and_the_words_are_the_number(self):
        self.assertEqual(number_text(47, "still"), "forty seven,")
        self.assertEqual(number_text(100, "ending"), "one hundred.")
        self.assertEqual(number_text(0, "ending"), "zero.")
        self.assertEqual(number_text(519, "still"), "five hundred nineteen,")

    def test_each_number_and_tone_has_its_own_file_name(self):
        names = {number_clip_name(n, t) for n in range(1000) for t in ("still", "ending")}
        self.assertEqual(len(names), 2000)

    def heard_all(self, wrong=None):
        names = {}
        numbers = {"still": {}, "ending": {}}
        for tone in numbers:
            for n in range(1000):
                name = f"{tone}{n}.m4a"
                (Path(self.dir.name) / name).write_bytes(b"x")
                numbers[tone][str(n)] = {"file": name}
                names[name] = number_text(n, tone) if (n, tone) != wrong else "fifty."
        return numbers, names

    def test_all_two_thousand_numbers_heard_as_themselves_is_clean(self):
        numbers, names = self.heard_all()
        self.assertEqual(check.compare_numbers(numbers, lambda p: names[p.name]), [])

    def test_a_number_heard_as_another_and_a_missing_number_are_reported(self):
        numbers, names = self.heard_all(wrong=(15, "ending"))
        del numbers["still"]["999"]
        problems = check.compare_numbers(numbers, lambda p: names[p.name])
        self.assertEqual(problems, ["no number clip: 999 still", "number differs: wanted 15 ending, heard 'fifty.'"])

    def test_a_number_written_with_another_spelling_of_its_sound_is_clean_but_another_number_is_not(self):
        numbers, names = self.heard_all()
        names["still2.m4a"] = "Too."
        names["still4.m4a"] = "For,"
        self.assertEqual(check.compare_numbers(numbers, lambda p: names[p.name]), [])
        names["ending2.m4a"] = "Four."
        self.assertEqual(len(check.compare_numbers(numbers, lambda p: names[p.name])), 1)

    def test_a_join_heard_as_two_sentences_is_a_break_but_the_written_colon_is_not(self):
        self.assertEqual(sentence_breaks("Forty-two plus thirteen."), 0)
        self.assertEqual(sentence_breaks("How many tens are in? Three hundred sixty-nine."), 1)
        self.assertEqual(sentence_breaks("Put the places together. One hundred twenty-four is left."), 1)
        self.assertEqual(sentence_breaks("Put the places together: 124 is left."), 1)  # the written line has its own, so a heard one is not more

    def test_spellings_of_one_sound_match_but_another_word_does_not(self):
        self.assertEqual(same_sound("Once. Ten. Take away. Seven."), same_sound("Ones: 10 take away 7"))
        self.assertEqual(same_sound("700 for!"), same_sound("704."))
        self.assertEqual(same_sound("Fill it up too."), same_sound("fill it up to"))
        self.assertNotEqual(same_sound("How many hundredths are in 41?"), same_sound("How many hundreds are in 41?"))
        self.assertNotEqual(same_sound("Forty two"), same_sound("Forty four"))

    def test_a_piece_before_a_number_keeps_the_voice_going_and_one_that_closes_a_sentence_does_not(self):
        self.assertEqual(piece_text("How many tens are in"), "How many tens are in,")
        self.assertEqual(piece_text("plus"), "plus,")
        self.assertEqual(piece_text("Add the ones:"), "Add the ones:")
        self.assertEqual(piece_text("make how many?"), "make how many?")
        self.assertEqual(piece_text("are left."), "are left.")

    def test_a_clip_for_joining_keeps_a_hair_of_silence_not_the_line_pads(self):
        import numpy as np
        import soundfile as sf
        pad = np.zeros(1920, np.float32)  # 0.08 s, what trim() leaves at each end of a line
        speech = np.full(4800, 0.3, np.float32)
        src, dst = Path(self.dir.name) / "p.wav", Path(self.dir.name) / "t.wav"
        sf.write(src, np.concatenate([pad, speech, pad]), 24000)
        render.tighten(src, dst)
        x, _ = sf.read(dst)
        self.assertEqual(len(x), 4800 + 360 + 719)  # 0.015 s before the speech, about 0.03 s after

    def test_a_join_is_the_clips_in_order_with_the_gap_between(self):
        import numpy as np
        import soundfile as sf
        for name, level in (("a.wav", 0.5), ("b.wav", -0.5)):
            sf.write(Path(self.dir.name) / name, np.full(2400, level, np.float32), 24000)
        joined = check_joins.join(["a.wav", "b.wav"], Path(self.dir.name))
        self.assertEqual(len(joined), 2400 + 1440 + 2400)  # 0.1 s, the 0.06 s gap, 0.1 s
        self.assertGreater(joined[100], 0.4); self.assertLess(joined[-100], -0.4); self.assertEqual(float(joined[2400 + 100]), 0.0)

    # MDW-109: names are greeted from "Hi, <name>!" clips, judged by the greeting word for word and the name by sound.
    def test_a_name_is_looked_up_the_way_the_app_does_and_greeted_with_hi(self):
        self.assertEqual(name_key(" Zo\u00eb-Rose "), "zoerose")
        self.assertEqual(name_text("Maya"), "Hi, Maya!")

    def test_a_clip_heard_with_another_spelling_of_the_same_name_is_clean_but_another_name_or_greeting_is_not(self):
        self.assertTrue(name_clip_matches("Hi, Aliyah!", "Aaliyah"))
        self.assertTrue(name_clip_matches("Hi Jackson.", "Jaxon"))
        self.assertFalse(name_clip_matches("Hi, Mia!", "Maya"))
        self.assertFalse(name_clip_matches("Hey, Maya!", "Maya"))
        self.assertFalse(name_clip_matches("Hi!", "Maya"))
        self.assertNotEqual(spelling_key("Liam"), spelling_key("Leo"))

    def test_distinct_names_never_share_a_sound_key(self):
        for a, b in (("Hayden", "Aiden"), ("Jada", "Ada"), ("Jayla", "Ayla"), ("Harry", "Ari"), ("Helen", "Ellen"), ("Hannah", "Anna"), ("Kenji", "Kenny"),
                     ("Ewan", "Evan"), ("Zara", "Sara"), ("Shay", "Sai"), ("Alisha", "Alyssa"), ("Elisha", "Eliza")):
            self.assertNotEqual(spelling_key(a), spelling_key(b), f"{a} and {b}")

    def test_name_clips_are_checked_against_the_list_and_a_listed_name_without_a_clip_is_fine(self):
        (Path(self.dir.name) / "m.m4a").write_bytes(b"x"); (Path(self.dir.name) / "z.m4a").write_bytes(b"x")
        heard = {"m.m4a": "Hi, Maya!", "z.m4a": "Hi, Zoe!"}
        names = {"maya": {"file": "m.m4a"}}
        self.assertEqual(check.compare_names(names, ["Maya", "Zuri"], lambda p: heard[p.name]), [])
        heard["m.m4a"] = "Hi, Mia!"
        names["old"] = {"file": "z.m4a"}
        self.assertEqual(check.compare_names(names, ["Maya", "Zuri"], lambda p: heard[p.name]),
                         ["name differs: wanted 'Hi, Maya!', heard 'Hi, Mia!'", "no name: old"])


if __name__ == "__main__":
    unittest.main()
