"""Tests for the pieces of the voice scripts that need no model: python3 -m unittest scripts/voice/test_voice.py"""
import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check  # noqa: E402
import check_joins  # noqa: E402
import clone  # noqa: E402
import hearing as hearing_module  # noqa: E402
import measure_clone  # noqa: E402
import recipes  # noqa: E402
import render  # noqa: E402
import render_whole  # noqa: E402
import save_takes  # noqa: E402
from voice_common import clip_id, normalise, number_clip_name, number_text, piece_text, same_sound, sentence_breaks, tempo_for  # noqa: E402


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


class FakeWhisper:
    """Stands in for the model: says what the file's bytes say, and keeps the settings and files it was asked for."""
    def __init__(self):
        self.calls = []

    def generate(self, path, **settings):
        self.calls.append((Path(path).name, settings))
        return type("R", (), {"text": " " + Path(path).read_bytes().decode() + " "})()


class FirstFiles:
    """Draws the first files in the list, so a draw that includes a given file is not left to luck."""
    sample = staticmethod(lambda xs, k: xs[:k])


class HearingRecord(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.root = Path(self.dir.name)
        self.model = FakeWhisper()

    def tearDown(self):
        self.dir.cleanup()

    def hearing(self, **kw):
        return hearing_module.Hearing(self.root / "hearing.json", loader=lambda: self.model, measure=lambda p: 1.5, **kw)

    def clip(self, name, words):
        (self.root / name).write_bytes(words.encode())
        return self.root / name

    def test_a_file_is_heard_greedily_once_and_its_words_come_from_the_record_after(self):
        a = self.clip("a.m4a", "Count the dots.")
        h = self.hearing()
        self.assertEqual(h.hear(a), "Count the dots."); h.save()
        again = self.hearing()
        self.assertEqual(again.hear(a), "Count the dots.")
        self.assertEqual(len(self.model.calls), 1)
        self.assertEqual(self.model.calls[0][1], {"language": "en", "temperature": 0.0})  # one temperature: no random fallback

    def test_a_changed_file_is_heard_again_even_under_the_same_name(self):
        a = self.clip("a.m4a", "Count the dots."); h = self.hearing(); h.hear(a); h.save()
        self.clip("a.m4a", "Count the stars.")
        again = self.hearing()
        self.assertEqual(again.hear(a), "Count the stars.")
        self.assertEqual(len(self.model.calls), 2)

    def test_a_record_made_by_another_recogniser_or_settings_is_not_used(self):
        a = self.clip("a.m4a", "Count the dots."); h = self.hearing(); h.hear(a); h.save()
        self.hearing(settings={"language": "en", "temperature": 0.2}).hear(a)
        self.hearing(recogniser="other/model").hear(a)
        self.assertEqual(len(self.model.calls), 3)

    def test_a_join_is_heard_once_per_clip_hashes_and_gap_and_its_audio_is_made_only_then(self):
        a, b = self.clip("a.m4a", "plus"), self.clip("b.m4a", "ten")
        ha, hb = hearing_module.file_sha256(a), hearing_module.file_sha256(b)
        key = hearing_module.join_key([ha, hb], 0.06, 24000)
        made = []
        h = self.hearing()
        wav = lambda: made.append(1) or self.clip("join.wav", "plus ten")
        self.assertEqual(h.hear_join(key, wav), "plus ten"); h.save()
        self.assertEqual(self.hearing().hear_join(key, wav), "plus ten")
        self.assertEqual(len(made), 1)
        self.assertNotEqual(key, hearing_module.join_key([ha, hearing_module.file_sha256(self.clip("b.m4a", "nine"))], 0.06, 24000))
        self.assertNotEqual(key, hearing_module.join_key([ha, hb], 0.1, 24000))
        self.assertNotEqual(key, hearing_module.join_key([ha, hb], 0.06, 16000))

    def test_the_check_hears_new_files_and_only_the_spot_count_of_old_ones(self):
        old = [self.clip(f"o{i}.m4a", f"old {i}") for i in range(10)]
        h = self.hearing()
        for p in old:
            h.hear(p)
        h.save(); self.model.calls.clear()
        h = self.hearing()
        new = self.clip("n.m4a", "new one")
        self.assertEqual(h.hear(new), "new one")
        problems = check.spot_check(h, [new] + old, 4, FirstFiles)
        self.assertEqual(problems, [])
        heard = [c[0] for c in self.model.calls]
        self.assertEqual(len(heard), 1 + 4)  # the new file and four of the ten old ones; the new file is not drawn again
        self.assertEqual(heard.count("n.m4a"), 1)
        self.assertEqual(len(set(heard)), 5)

    def test_a_spot_check_that_hears_other_words_than_the_record_is_reported(self):
        a = self.clip("a.m4a", "Count the dots."); h = self.hearing(); h.hear(a); h.save()
        h = self.hearing()
        h.files[hearing_module.file_sha256(a)]["words"] = "Count the stars."  # a record that no longer matches what the file sounds like
        problems = check.spot_check(h, [a], 100, FirstFiles)
        self.assertEqual(len(problems), 1); self.assertIn("recorded as 'Count the stars.'", problems[0])

    def test_a_sample_of_joins_reads_the_record_and_reports_a_wrong_word(self):
        import numpy as np
        import soundfile as sf
        for name in ("a.wav", "b.wav"):
            sf.write(self.root / name, np.full(2400, 0.3, np.float32), 24000)
        sample = [{"sentence": "Plus ten.", "files": ["a.wav", "b.wav"]}]
        key = hearing_module.join_key([hearing_module.file_sha256(self.root / n) for n in ("a.wav", "b.wav")], check_joins.PIECE_GAP, check_joins.RATE)
        h = self.hearing(); h.joins[key] = "Plus nine."; h.dirty = False
        differing, broken = check_joins.check_sample(sample, h, self.root, self.root)
        self.assertEqual(len(differing), 1); self.assertEqual(broken, []); self.assertEqual(self.model.calls, [])

    def test_a_spot_check_compares_as_a_line_is_judged_so_for_and_four_are_different(self):
        a = self.clip("a.m4a", "Four."); h = self.hearing(); h.hear(a); h.save()
        h = self.hearing()
        h.files[hearing_module.file_sha256(a)]["words"] = "For."  # same_sound would fold these; normalise (and so compare) keeps them apart
        self.assertEqual(len(check.spot_check(h, [a], 100, FirstFiles)), 1)

    def test_the_record_keeps_each_files_length_so_a_run_measures_only_new_files(self):
        a = self.clip("a.m4a", "Count the dots."); h = self.hearing(); h.hear(a); h.save()
        measured = []
        again = hearing_module.Hearing(self.root / "hearing.json", loader=lambda: self.model, measure=lambda p: measured.append(p) or 9.0)
        self.assertEqual(again.seconds(a), 1.5); self.assertEqual(measured, [])
        self.assertEqual(again.new, set())

    def test_the_record_is_written_only_after_something_was_heard(self):
        a = self.clip("a.m4a", "Count the dots."); h = self.hearing(); h.hear(a); h.save()
        stamp = (self.root / "hearing.json").stat().st_mtime_ns
        again = self.hearing(); again.hear(a); again.save()
        self.assertEqual((self.root / "hearing.json").stat().st_mtime_ns, stamp)
        again.hear(self.clip("b.m4a", "More dots.")); again.save()
        self.assertGreater((self.root / "hearing.json").stat().st_mtime_ns, stamp)

    def test_the_check_holds_mlx_to_its_declared_memory(self):
        class Mx:
            def __init__(self): self.set = {}
            def set_cache_limit(self, n): self.set["cache"] = n
            def set_memory_limit(self, n): self.set["memory"] = n
        mx = Mx(); hearing_module.limit_memory(mx)
        self.assertEqual(mx.set, {"cache": 1 << 30, "memory": 3584 * 2**20})  # 3.5 GiB, the memory README tells a check to declare


class LargeNumbers(unittest.TestCase):
    def test_a_heard_number_of_two_thousand_or_more_is_a_word_difference_not_an_error(self):
        self.assertEqual(normalise("The year 2024."), "the year two zero two four")
        self.assertNotEqual(normalise("The year 2024."), normalise("The year twenty twenty four."))
        self.assertEqual(normalise("Count 1,000 dots"), "count one zero dots")
        self.assertEqual(normalise("the 3000s"), "the three zero zero zeros")
        self.assertEqual(normalise("Making 999"), "making nine hundred ninety nine")


class Recipes(unittest.TestCase):
    """MDW-129 part 2: a run makes only the steps whose recipe changed."""
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.root = Path(self.dir.name)
        self.clips, self.store = self.root / "clips", self.root / "takes"
        self.clips.mkdir(); self.store.mkdir()
        self.jobs = recipes.make_jobs(["Plus"], ["Count the dots.", "Plus"], [(7, "still")])

    def tearDown(self):
        self.dir.cleanup()

    def made(self, reference="r1", seed=100, take=0, version=None):
        """The state after a full run: each job has its take, its finished file and a manifest entry with its recipe and the clone version of its take."""
        version = recipes.CLONE_VERSION if version is None else version
        clips, numbers = {}, {"still": {}, "ending": {}}
        for j in self.jobs:
            key = recipes.clone_key(j["spoken"], seed + take, reference, version)
            (self.store / f"{key}.wav").write_bytes(b"take")
            (self.clips / f"{j['name']}.m4a").write_bytes(j["name"].encode())
            entry = {"file": f"{j['name']}.m4a", "take": take, "seed": seed, "clone": version, "recipe": recipes.finish_key(j, key)}
            if j["kind"] == "line":
                clips[j["key"]] = entry
            else:
                numbers[j["key"][1]][str(j["key"][0])] = entry
        return clips, numbers

    def todo(self, state, reference="r1", jobs=None, force=False, seed=100, reseed=False):
        clips, numbers = state
        run = recipes.todo_jobs(jobs or self.jobs, clips, numbers, self.clips, reference, force)
        counts = recipes.plan(run, clips, numbers, self.store, seed, reference, reseed, self.clips)
        return {**counts, "current": len(jobs or self.jobs) - len(run)}

    def test_a_run_with_nothing_changed_has_no_work(self):
        self.assertEqual(self.todo(self.made()), {"clone": 0, "finish": 0, "hear": 0, "kept": 0, "new": 0, "current": 3})

    def test_a_reworded_line_clones_finishes_and_hears_only_itself(self):
        state = self.made()
        jobs = recipes.make_jobs(["Plus"], ["Count the dots now.", "Plus"], [(7, "still")])
        self.assertEqual(self.todo(state, jobs=jobs), {"clone": 1, "finish": 1, "hear": 1, "kept": 0, "new": 1, "current": 2})

    def test_a_new_finish_recipe_refinishes_every_clip_from_its_take_without_the_voice_model(self):
        state = self.made()
        old = recipes.FINISH_VERSION
        recipes.FINISH_VERSION = old + 1
        try:
            todo = self.todo(state)
        finally:
            recipes.FINISH_VERSION = old
        self.assertEqual(todo, {"clone": 0, "finish": 3, "hear": 3, "kept": 0, "new": 0, "current": 0})
        self.assertEqual(recipes.estimate(todo)["memory_mib"], 3584)  # a kept take is never replaced by a new one, so a re-finish loads no voice model, only Whisper's process

    def test_a_new_reference_or_clone_version_leaves_kept_clips_alone_and_only_seed_makes_new_readings(self):
        state = self.made()
        self.assertEqual(self.todo(state, reference="r2", reseed=True, seed=300)["clone"], 3)  # another reference is another voice: only --seed asks for new readings of kept clips
        self.assertEqual(self.todo(state, reference="r2")["kept"], 3)  # without it the kept clips stay as they are
        old = recipes.CLONE_VERSION
        recipes.CLONE_VERSION = old + 1
        try:
            self.assertEqual(self.todo(state)["current"], 3)  # each kept clip keeps the clone version of its own take (captain: keep the clips kids hear)
            self.assertEqual(self.todo(state, seed=300, reseed=True, force=True)["clone"], 3)  # a take asked for anew is made at the new version
            self.assertEqual(self.todo(state, jobs=recipes.make_jobs([], ["A new line."], []))["clone"], 1)
        finally:
            recipes.CLONE_VERSION = old

    def test_a_clip_made_at_the_current_version_is_kept_too_when_its_take_is_missing(self):
        state = self.made()  # made at the current clone version
        old = recipes.FINISH_VERSION
        recipes.FINISH_VERSION = old + 1
        try:
            for take in self.store.glob("*.wav"):
                take.unlink()
            self.assertEqual(self.todo(state), {"clone": 0, "finish": 0, "hear": 0, "kept": 3, "new": 0, "current": 0})
            self.assertEqual(recipes.estimate(self.todo(state))["memory_mib"], 512)  # nothing to finish or hear
        finally:
            recipes.FINISH_VERSION = old

    def test_a_clip_with_no_clone_version_is_one_of_the_shipped_ones_and_keeps_version_one_when_the_current_one_moves(self):
        state = self.made(version=recipes.LEGACY_CLONE_VERSION)
        for entry in state[0].values():
            del entry["clone"]
        old, old_finish = recipes.CLONE_VERSION, recipes.FINISH_VERSION
        recipes.CLONE_VERSION, recipes.FINISH_VERSION = old + 1, old_finish + 1
        try:
            self.assertEqual(self.todo(state), {"clone": 0, "finish": 3, "hear": 3, "kept": 0, "new": 0, "current": 0})  # its version-1 take is in the store: finished again from it
            for take in self.store.glob("*.wav"):
                take.unlink()
            self.assertEqual(self.todo(state), {"clone": 0, "finish": 0, "hear": 0, "kept": 3, "new": 0, "current": 0})  # the take is gone: no new reading takes the clip's place
        finally:
            recipes.CLONE_VERSION, recipes.FINISH_VERSION = old, old_finish

    def test_a_kept_clip_is_judged_by_its_own_seed_and_take_not_the_runs_seed(self):
        state = self.made(seed=100, take=2)
        self.assertEqual(self.todo(state, seed=300)["current"], 3)  # a run given another seed leaves kept clips as they are
        old = recipes.FINISH_VERSION
        recipes.FINISH_VERSION = old + 1
        try:
            self.assertEqual(self.todo(state, seed=300)["clone"], 0)  # its take 2 at seed 100 is in the store, so no cloning
            self.assertEqual(self.todo(state, seed=300, reseed=True)["clone"], 3)  # only --seed asks for another reading
        finally:
            recipes.FINISH_VERSION = old

    def test_a_clip_with_no_file_needs_its_take_and_one_that_is_current_does_not(self):
        state = self.made()
        (self.clips / f"{self.jobs[0]['name']}.m4a").unlink()
        self.assertEqual(self.todo(state)["finish"], 1)  # the take is in the store: finish it again, no cloning
        self.assertEqual(self.todo(state)["clone"], 0)
        for take in self.store.glob("*.wav"):
            take.unlink()
        self.assertEqual(self.todo(state)["clone"], 1)  # the clips that are current need their takes no more

    def test_only_forces_the_finish_of_a_current_clip_but_not_a_new_take(self):
        state = self.made()
        self.assertEqual(self.todo(state, jobs=self.jobs[:1], force=True), {"clone": 0, "finish": 1, "hear": 1, "kept": 0, "new": 0, "current": 0})

    def test_a_clip_finished_before_recipes_is_current_and_a_plan_that_clones_declares_the_voice_model_memory(self):
        clips, numbers = self.made()
        for entry in clips.values():
            del entry["recipe"]; del entry["seed"]
        self.assertEqual(self.todo((clips, numbers))["current"], 3)
        self.assertEqual(recipes.estimate({"clone": 1, "finish": 1, "hear": 1})["memory_mib"], 7168)
        self.assertEqual(recipes.estimate({"clone": 0, "finish": 1, "hear": 1, "new": 1})["memory_mib"], 7168)  # a new take the judge rejects makes the next one
        self.assertEqual(recipes.estimate({"clone": 0, "finish": 0, "hear": 0})["memory_mib"], 512)
        self.assertIn("declare 7168 MiB", recipes.format_plan({"clone": 1, "finish": 1, "hear": 1}, 3, 2))

    def test_a_bump_finishes_a_clip_made_before_recipes_again_from_its_take_or_leaves_it_as_it_is_without_one(self):
        """The bug fixed here: an entry with no recipe counted as current at any FINISH_VERSION, so a bump before the shipped clips were stamped never reached them."""
        clips, numbers = self.made(version=recipes.LEGACY_CLONE_VERSION)
        for entry in [*clips.values(), *numbers["still"].values()]:
            del entry["recipe"]; del entry["seed"]; del entry["clone"]
        old = recipes.FINISH_VERSION
        recipes.FINISH_VERSION = old + 1
        try:
            self.assertEqual(self.todo((clips, numbers)), {"clone": 0, "finish": 3, "hear": 3, "kept": 0, "new": 0, "current": 0})
            for take in self.store.glob("*.wav"):
                take.unlink()
            self.assertEqual(self.todo((clips, numbers)), {"clone": 0, "finish": 0, "hear": 0, "kept": 3, "new": 0, "current": 0})
        finally:
            recipes.FINISH_VERSION = old

    def test_takes_live_in_the_users_library_not_the_build_folder_and_one_variable_moves_them(self):
        old = os.environ.pop("MEADOW_VOICE_TAKES", None)
        try:
            self.assertEqual(recipes.take_store(), Path.home() / "Library/Application Support/Meadow Voice/takes")
            os.environ["MEADOW_VOICE_TAKES"] = str(self.store)
            self.assertEqual(recipes.take_store(), self.store)
        finally:
            os.environ.pop("MEADOW_VOICE_TAKES", None)
            if old is not None:
                os.environ["MEADOW_VOICE_TAKES"] = old

    def test_the_render_script_loads_no_model_itself_so_each_model_runs_in_its_own_process(self):
        stubs = self.root / "stubs"  # packages that import fine and say so, so a model import in render.py is seen rather than failing on a missing package
        for package in ("mlx", "mlx_audio"):
            (stubs / package).mkdir(parents=True)
            (stubs / package / "__init__.py").write_text(""); (stubs / package / "core.py").write_text("")
        out = subprocess.run([sys.executable, "-c", "import sys; sys.path[:0] = [%r, %r]; import render; print(any(m.split('.')[0] in ('mlx', 'mlx_audio') for m in sys.modules))"
                              % (str(stubs), str(Path(__file__).resolve().parent))], capture_output=True, text=True)
        self.assertEqual(out.stdout.strip(), "False", out.stderr)


class RenderRun(unittest.TestCase):
    """render.main end to end with the model steps and ffmpeg stood in for: what it clones, which take it finishes, and what it writes to the manifest."""
    LINE, OTHER = "Count the dots.", "Tens next."

    def setUp(self):
        import numpy as np
        import soundfile as sf
        self.sf, self.np = sf, np
        self.dir = tempfile.TemporaryDirectory()
        self.root = Path(self.dir.name)
        self.clips, self.store = self.root / "clips", self.root / "takes"
        self.clips.mkdir(); self.store.mkdir()
        (self.root / "lines.txt").write_text(f"{self.LINE}\n{self.OTHER}\n")
        self.heard_by_file = {clip_id(t) + ".m4a": t for t in (self.LINE, self.OTHER)}
        self.cloned, self.finished_from, self.heard = [], [], []
        self.saved = {name: getattr(render, name) for name in ("CLIPS", "REFERENCE", "run_stage", "stretch", "tighten", "encode", "Hearing")}
        render.CLIPS, render.REFERENCE = self.clips, self.root
        (self.root / "bright-friend.wav").write_bytes(b"ref"); (self.root / "bright-friend.txt").write_text("hi")
        render.run_stage = self.run_stage
        render.stretch = lambda src, dst, tempo: self.finished_from.append(Path(src).name) or Path(dst).write_bytes(b"x")
        render.tighten = lambda src, dst, thr=0.006: Path(dst).write_bytes(b"x")
        render.encode = lambda wav, out, bitrate="48k": Path(out).write_bytes(Path(out).stem.encode())
        self.record = self.root / "hearing.json"
        render.Hearing = lambda: hearing_module.Hearing(self.record, loader=lambda: self, measure=lambda p: 1.0)
        os.environ["MEADOW_VOICE_TAKES"] = str(self.store)

    def tearDown(self):
        for name, value in self.saved.items():
            setattr(render, name, value)
        os.environ.pop("MEADOW_VOICE_TAKES", None)
        self.dir.cleanup()

    def generate(self, path, **settings):  # the Whisper stand-in: it hears what the clip was made to say
        self.heard.append(Path(path).name)
        return type("R", (), {"text": self.heard_by_file[Path(path).name]})()

    def run_stage(self, name, payload, tmp):
        if name == "clone":
            for j in payload["jobs"]:
                self.cloned.append((j["spoken"], j["seed"]))
                self.sf.write(j["out"], self.np.zeros(2400, self.np.float32), 24000)
        else:
            hearing = hearing_module.Hearing(self.record, loader=lambda: self, measure=lambda p: 1.0)
            for path in payload["files"]:
                hearing.hear(path)
            hearing.save()

    def render(self, *argv):
        self.cloned.clear(); self.finished_from.clear()
        rc = render.main(["--lines", str(self.root / "lines.txt"), "--pieces", str(self.root / "none.txt"), "--numbers", "none", *argv])
        return rc, json.loads((self.clips / "manifest.json").read_text())["clips"]

    def seed_old_clips(self, take, seed=None):
        """Clips kept at a later take, as the real manifest has 35 of them, with takes in the store and no recipe yet."""
        reference = recipes.reference_key(self.root / "bright-friend.wav", "hi")
        clips = {}
        for text in (self.LINE, self.OTHER):
            (self.clips / f"{clip_id(text)}.m4a").write_bytes(clip_id(text).encode())
            clips[text] = {"file": f"{clip_id(text)}.m4a", "seconds": 1.0, "take": take, "tempo": 1.0, "wpm": 100}
            self.sf.write(self.store / f"{recipes.clone_key(text, 100 + take, reference, recipes.LEGACY_CLONE_VERSION)}.wav", self.np.zeros(2400, self.np.float32), 24000)
        (self.clips / "manifest.json").write_text(json.dumps({"voice": "bright-friend", "clips": clips, "numbers": {}}))

    def test_a_finish_bump_refinishes_the_kept_take_and_clones_nothing(self):
        self.seed_old_clips(take=2)
        self.assertEqual(self.render()[0], 0); self.assertEqual(self.cloned, [])  # stamps the old clips as current
        old = recipes.FINISH_VERSION
        recipes.FINISH_VERSION = old + 1
        try:
            rc, clips = self.render()
        finally:
            recipes.FINISH_VERSION = old
        self.assertEqual(rc, 0)
        self.assertEqual(self.cloned, [])
        reference = recipes.reference_key(self.root / "bright-friend.wav", "hi")
        self.assertEqual(sorted(self.finished_from), sorted(f"{recipes.clone_key(t, 102, reference, recipes.LEGACY_CLONE_VERSION)}.wav" for t in (self.LINE, self.OTHER)))
        self.assertEqual({e["take"] for e in clips.values()}, {2})

    def test_a_finish_bump_before_any_run_stamped_the_old_clips_finishes_them_again_from_their_takes(self):
        """The bug fixed here: the run found the unstamped clips current, stamped them with the new finish and finished none of them."""
        self.seed_old_clips(take=2)
        old = recipes.FINISH_VERSION
        recipes.FINISH_VERSION = old + 1
        try:
            rc, _ = self.render()
        finally:
            recipes.FINISH_VERSION = old
        reference = recipes.reference_key(self.root / "bright-friend.wav", "hi")
        self.assertEqual((rc, self.cloned), (0, []))
        self.assertEqual(sorted(self.finished_from), sorted(f"{recipes.clone_key(t, 102, reference, recipes.LEGACY_CLONE_VERSION)}.wav" for t in (self.LINE, self.OTHER)))

    def test_an_old_clip_a_bump_left_as_it_is_is_finished_again_once_its_take_is_in_the_store(self):
        """Its stamp records the finish it was made with: one at the new version would read as current, and no later run would finish it."""
        self.seed_old_clips(take=2)
        reference = recipes.reference_key(self.root / "bright-friend.wav", "hi")
        take = self.store / f"{recipes.clone_key(self.LINE, 102, reference, recipes.LEGACY_CLONE_VERSION)}.wav"
        aside = self.root / take.name
        take.rename(aside)
        old = recipes.FINISH_VERSION
        recipes.FINISH_VERSION = old + 1
        try:
            self.assertEqual(self.render()[0], 0)
            aside.rename(take)
            rc, _ = self.render()
        finally:
            recipes.FINISH_VERSION = old
        self.assertEqual((rc, self.cloned, self.finished_from), (0, [], [take.name]))

    def test_a_shipped_clip_whose_take_is_not_in_the_store_is_left_as_it_is_not_cloned_again(self):
        self.seed_old_clips(take=2)
        for take in self.store.glob("*.wav"):
            take.unlink()
        before = json.loads((self.clips / "manifest.json").read_text())["clips"][self.LINE]
        rc, clips = self.render("--only", self.LINE)
        self.assertEqual((rc, self.cloned), (0, []))
        self.assertEqual({k: clips[self.LINE][k] for k in ("file", "take")}, {k: before[k] for k in ("file", "take")})
        self.assertEqual(clips[self.LINE]["clone"], recipes.LEGACY_CLONE_VERSION)

    def test_a_clip_whose_file_is_gone_and_whose_take_is_missing_is_cloned_at_the_current_version_only(self):
        self.seed_old_clips(take=2)
        for take in self.store.glob("*.wav"):
            take.unlink()
        (self.clips / f"{clip_id(self.LINE)}.m4a").unlink()
        rc, clips = self.render("--only", self.LINE)
        reference = recipes.reference_key(self.root / "bright-friend.wav", "hi")
        self.assertEqual((rc, self.cloned), (0, [(self.LINE, 102)]))
        self.assertTrue((self.store / f"{recipes.clone_key(self.LINE, 102, reference)}.wav").exists())  # keyed at the current version
        self.assertFalse((self.store / f"{recipes.clone_key(self.LINE, 102, reference, recipes.LEGACY_CLONE_VERSION)}.wav").exists())  # never at the old way's key
        self.assertEqual(clips[self.LINE]["clone"], recipes.CLONE_VERSION)

    def test_a_kept_take_that_is_rejected_leaves_the_shipped_clip_and_its_entry_as_they_were(self):
        self.seed_old_clips(take=2)
        before_manifest = json.loads((self.clips / "manifest.json").read_text())["clips"][self.LINE]
        before_file = (self.clips / f"{clip_id(self.LINE)}.m4a").read_bytes()
        self.heard_by_file[clip_id(self.LINE) + ".m4a"] = "Count the cats."
        rc, clips = self.render("--only", self.LINE)
        self.assertEqual(rc, 1)  # named as a failure for the captain
        self.assertEqual(self.cloned, [])  # no new take is made for a kept clip
        self.assertEqual((self.clips / f"{clip_id(self.LINE)}.m4a").read_bytes(), before_file)
        self.assertEqual({k: clips[self.LINE][k] for k in ("file", "take", "seconds")}, {k: before_manifest[k] for k in ("file", "take", "seconds")})

    def test_a_clip_made_at_the_current_version_whose_take_is_missing_is_left_as_it_is_too(self):
        self.seed_old_clips(take=2)
        reference = recipes.reference_key(self.root / "bright-friend.wav", "hi")
        manifest = json.loads((self.clips / "manifest.json").read_text())
        for text, entry in manifest["clips"].items():
            entry["clone"] = recipes.CLONE_VERSION
        (self.clips / "manifest.json").write_text(json.dumps(manifest))
        for take in self.store.glob("*.wav"):
            take.unlink()
        rc, _ = self.render("--only", self.LINE)
        self.assertEqual((rc, self.cloned), (0, []))

    def test_a_kept_clip_whose_take_is_heard_wrong_by_every_hearing_is_a_failure_and_the_run_exits_one(self):
        self.seed_old_clips(take=2)
        self.heard_by_file[clip_id(self.LINE) + ".m4a"] = "Count the cats."
        rc, _ = self.render("--only", self.LINE)
        self.assertEqual(rc, 1)  # its kept take 2 is heard wrong and is its only try, so the run fails and names the clip

    def test_a_clip_kept_at_a_take_the_limit_does_not_allow_is_a_failure_not_a_skip(self):
        self.seed_old_clips(take=2)
        self.assertEqual(self.render("--only", self.LINE, "--max-takes", "2")[0], 1)

    def test_only_with_a_seed_makes_that_clip_again_and_leaves_the_others_on_their_own_seed(self):
        self.seed_old_clips(take=0)
        rc, clips = self.render("--only", self.LINE, "--seed", "300")
        self.assertEqual(rc, 0)
        self.assertEqual(self.cloned, [(self.LINE, 300)])
        self.assertEqual((clips[self.LINE]["seed"], clips[self.OTHER]["seed"]), (300, 100))
        self.render()
        self.assertEqual(self.cloned, [])  # the next plain run finds every clip current: no re-cloning, no put-back of the seed-100 reading

    def test_two_writers_of_one_take_use_different_temporary_files_and_leave_one_whole_take(self):
        names, real = [], tempfile.mkstemp
        def spy(**kw):
            fd, path = real(**kw); names.append(path); return fd, path
        out = self.store / "take.wav"
        tempfile.mkstemp = spy
        try:
            render.write_take(out, self.np.zeros(2400, self.np.float32), 24000)
            render.write_take(out, self.np.ones(2400, self.np.float32) * 0.1, 24000)
        finally:
            tempfile.mkstemp = real
        self.assertEqual(len(set(names)), 2)
        self.assertEqual(sorted(p.name for p in self.store.iterdir()), ["take.wav"])
        self.assertEqual(self.sf.info(out).frames, 2400)


class CloneBatching(unittest.TestCase):
    """MDW-129 Part 3: decode only the reference's tail and clone several clips in one call; clone.say must give each job its own audio back."""

    class Result:
        def __init__(self, idx, audio):
            self.sequence_idx, self.audio = idx, audio

    class Tts:
        def __init__(self):
            self.batches, self.singles, self.decoded_ref = [], [], None

        def generate(self, text, ref_audio, ref_text, language):
            self.singles.append(text)
            return [CloneBatching.Result(0, [len(text)] * 3)]

        def batch_generate(self, texts, ref_audio, ref_text, lang_code):
            self.batches.append(list(texts))
            return [CloneBatching.Result(i, [len(t)] * 3) for i, t in reversed(list(enumerate(texts)))]  # results may arrive in any order

        def _decode_icl_generated_codes(self, generated, ref_codes):
            self.decoded_ref = ref_codes
            return generated

    class Mx:
        def __init__(self):
            self.seeds = []
            self.random = self

        def seed(self, s):
            self.seeds.append(s)

        def clear_cache(self):
            pass

    def jobs(self, words):
        return [{"spoken": w, "seed": 100 + i} for i, w in enumerate(words)]

    def test_each_job_gets_its_own_audio_whatever_order_a_batch_returns_it(self):
        tts, mx = self.Tts(), self.Mx()
        out = dict((j["spoken"], list(a)) for j, a in clone.say(tts, mx, self.jobs(["one", "three", "forty seven", "ten"]), "r.wav", "ref", tail=None, batch=4))
        self.assertEqual(out, {"one": [3.0] * 3, "three": [5.0] * 3, "forty seven": [11.0] * 3, "ten": [3.0] * 3})
        self.assertEqual(len(tts.batches), 1)

    def test_jobs_are_grouped_by_batch_size_and_each_group_is_seeded_from_its_first_job(self):
        tts, mx = self.Tts(), self.Mx()
        list(clone.say(tts, mx, self.jobs(["aaaa", "b", "cc", "ddd", "eeeee"]), "r.wav", "ref", tail=None, batch=2))
        self.assertEqual(tts.batches, [["b", "cc"], ["ddd", "aaaa"], ["eeeee"]])  # shortest first, so a group does not wait on a long member
        self.assertEqual(mx.seeds, [101, 103, 104])

    def test_one_job_without_a_tail_is_said_by_the_models_own_generate(self):
        tts, mx = self.Tts(), self.Mx()
        list(clone.say(tts, mx, self.jobs(["one", "two"]), "r.wav", "ref", tail=None, batch=1))
        self.assertEqual((tts.singles, tts.batches), (["one", "two"], []))

    def test_only_the_last_frames_of_the_reference_are_decoded_with_a_take(self):
        tts = self.Tts()
        frames = [[list(range(300)) for _ in range(16)]]
        import numpy as np
        ref = np.array(frames)
        clone.use_tail(tts, 25)
        tts._decode_icl_generated_codes(["g"], ref)
        self.assertEqual(tts.decoded_ref.shape, (1, 16, 25))
        self.assertEqual(int(tts.decoded_ref[0, 0, 0]), 275)


class CloneGate(unittest.TestCase):
    """MDW-129 Part 3: a change to how takes are made is kept only when the same 40 numbers sound the same both ways."""
    base = {"count": 40, "right": 38, "seconds": 0.80}

    def test_a_variant_that_hears_as_well_at_the_same_pace_passes(self):
        self.assertEqual(measure_clone.verdict(self.base, {"count": 40, "right": 37, "seconds": 0.81}), [])

    def test_two_fewer_heard_right_first_time_is_dropped(self):
        self.assertEqual(len(measure_clone.verdict(self.base, {"count": 40, "right": 36, "seconds": 0.80})), 1)

    def test_a_slower_or_faster_pace_is_dropped(self):
        self.assertEqual(len(measure_clone.verdict(self.base, {"count": 40, "right": 38, "seconds": 0.90})), 1)
        self.assertEqual(len(measure_clone.verdict(self.base, {"count": 40, "right": 38, "seconds": 0.70})), 1)

    def test_a_tail_decode_must_sound_like_the_whole_decode_and_beat_another_reading_on_the_lines(self):
        ok = {"count": 40, "right": 38, "seconds": 0.80}
        verdict = lambda *a, **k: measure_clone.verdict(self.base, ok, *a, **k)
        self.assertEqual(verdict(0.999, tail=True, other=0.47, lines_match=0.98), [])
        self.assertEqual(len(verdict(0.90, tail=True, other=0.47, lines_match=0.98)), 1)  # below the threshold
        self.assertEqual(len(verdict(0.999, tail=True, other=0.99, lines_match=0.98)), 1)  # no closer than another reading
        self.assertEqual(len(verdict(None, tail=True, other=0.47, lines_match=0.98)), 1)  # the comparison was not measured
        self.assertEqual(len(verdict(0.999, tail=True)), 1)  # the lines were left out, so numbers cannot pass alone
        self.assertEqual(verdict(None, tail=False), [])

    def test_the_forty_numbers_are_forty_distinct_numbers_in_both_tones(self):
        nums = measure_clone.the_numbers()
        self.assertEqual(len({(n["number"], n["tone"]) for n in nums}), 40)
        self.assertEqual({n["tone"] for n in nums}, {"still", "ending"})

    def test_a_phase_shifted_copy_sounds_the_same_and_another_pitch_does_not(self):
        import numpy as np
        x = np.arange(24000) / 24000
        voice = (np.sin(2 * np.pi * 180 * x) + 0.5 * np.sin(2 * np.pi * 360 * x) + 0.3 * np.sin(2 * np.pi * 900 * x)).astype("float32")
        shifted = np.roll(voice, 37) * 0.9  # a vocoder with less lead-in shifts the phase, which a waveform comparison punishes and the ear does not hear
        other = (np.sin(2 * np.pi * 260 * x) + 0.5 * np.sin(2 * np.pi * 1400 * x)).astype("float32")
        self.assertGreater(measure_clone.correlation(voice, shifted), measure_clone.MATCH)
        self.assertLess(measure_clone.correlation(voice, other), measure_clone.MATCH)


class SaveShippedTakes(unittest.TestCase):
    """MDW-199: the take store is filled with each shipped clip's original take, made the old way, and only with a take that is the shipped clip again."""
    LINE, OTHER = "Count the dots.", "Tens next."

    def setUp(self):
        import numpy as np
        self.np = np
        self.dir = tempfile.TemporaryDirectory()
        self.root = Path(self.dir.name)
        self.clips, self.store = self.root / "clips", self.root / "takes"
        self.clips.mkdir(); self.store.mkdir()
        (self.root / "lines.txt").write_text(f"{self.LINE}\n{self.OTHER}\n")
        (self.root / "bright-friend.wav").write_bytes(b"ref"); (self.root / "bright-friend.txt").write_text("hi")
        self.reference = recipes.reference_key(self.root / "bright-friend.wav", "hi")
        self.payloads = []
        self.saved = {name: getattr(render, name) for name in ("CLIPS", "REFERENCE", "run_stage", "finish_take")}
        render.CLIPS, render.REFERENCE = self.clips, self.root
        render.run_stage, render.finish_take = self.run_stage, self.finish_take
        self.saved_decode = save_takes.decode
        save_takes.decode = lambda path: self.wave(Path(path).read_text())
        os.environ["MEADOW_VOICE_TAKES"] = str(self.store)

    def tearDown(self):
        for name, value in self.saved.items():
            setattr(render, name, value)
        save_takes.decode = self.saved_decode
        os.environ.pop("MEADOW_VOICE_TAKES", None)
        self.dir.cleanup()

    def wave(self, tag):  # a take's sound is fixed by the seed it was made at: the same seed is the same waveform, another seed is unrelated noise
        return self.np.random.default_rng(int(tag.split()[-1])).standard_normal(24000).astype(self.np.float32)

    def run_stage(self, name, payload, tmp):
        self.payloads.append(payload)
        for j in payload["jobs"]:
            Path(j["out"]).write_text(f"seed {j['seed']}")

    def finish_take(self, job, raw, tmp):
        (tmp / f"{job['name']}.m4a").write_text(Path(raw).read_text())
        return 1.0

    def ship(self, text, take, shipped_seed):
        """A shipped clip: its file is what the old base code made from `shipped_seed`; its manifest entry has no seed or clone version, as every shipped entry."""
        name = f"{clip_id(text)}.m4a"
        (self.clips / name).write_text(f"seed {shipped_seed}")
        return {"file": name, "seconds": 1.0, "take": take, "tempo": 1.0, "wpm": 100}

    def manifest(self, **entries):
        (self.clips / "manifest.json").write_text(json.dumps({"voice": "bright-friend", "clips": entries, "numbers": {}}))

    def save(self, *argv):
        return save_takes.main(["--lines", str(self.root / "lines.txt"), "--pieces", str(self.root / "none.txt"), "--numbers", "none", *argv])

    def key(self, text, seed):
        return self.store / f"{recipes.clone_key(text, seed, self.reference, recipes.LEGACY_CLONE_VERSION)}.wav"

    def test_a_take_is_made_the_old_way_at_its_own_seed_and_take_and_stored_at_the_shipped_version(self):
        self.manifest(**{self.LINE: self.ship(self.LINE, 0, 100), self.OTHER: self.ship(self.OTHER, 2, 102)})
        self.assertEqual(self.save(), 0)
        sent = self.payloads[0]
        self.assertEqual((sent["tail"], sent["batch"]), (None, 1))
        self.assertEqual(sorted((j["spoken"], j["seed"]) for j in sent["jobs"]), sorted([(self.LINE, 100), (self.OTHER, 102)]))
        self.assertTrue(self.key(self.LINE, 100).exists() and self.key(self.OTHER, 102).exists())

    def test_a_take_that_is_not_the_shipped_clip_again_is_never_stored_and_the_run_names_it(self):
        self.manifest(**{self.LINE: self.ship(self.LINE, 0, 100), self.OTHER: self.ship(self.OTHER, 2, 555)})
        self.assertEqual(self.save(), 1)
        self.assertTrue(self.key(self.LINE, 100).exists())
        self.assertFalse(self.key(self.OTHER, 102).exists())

    def test_a_run_changes_no_clip_and_not_the_manifest(self):
        self.manifest(**{self.LINE: self.ship(self.LINE, 0, 100), self.OTHER: self.ship(self.OTHER, 2, 555)})
        before = {p.name: p.read_bytes() for p in self.clips.iterdir()}
        self.save()
        self.assertEqual({p.name: p.read_bytes() for p in self.clips.iterdir()}, before)

    def test_a_rerun_makes_only_the_takes_still_missing(self):
        self.manifest(**{self.LINE: self.ship(self.LINE, 0, 100), self.OTHER: self.ship(self.OTHER, 2, 555)})
        self.save(); self.payloads.clear()
        self.save()
        self.assertEqual([j["spoken"] for j in self.payloads[0]["jobs"]], [self.OTHER])
        self.key(self.OTHER, 102).write_text("seed 102"); self.payloads.clear()
        self.assertEqual(self.save(), 0)
        self.assertEqual(self.payloads, [])

    def test_the_plan_loads_no_model_and_a_clip_whose_take_is_stored_is_not_listed(self):
        self.manifest(**{self.LINE: self.ship(self.LINE, 0, 100)})
        self.assertEqual(self.save("--plan"), 0)
        self.assertEqual(self.payloads, [])
        self.key(self.LINE, 100).write_text("seed 100")
        self.assertEqual(recipes.shipped_without_take(recipes.make_jobs([], [self.LINE], []), json.loads((self.clips / "manifest.json").read_text())["clips"], {}, self.store, self.reference, self.clips), [])

    def test_a_clip_whose_file_is_gone_is_not_a_shipped_clip_to_save(self):
        entry = self.ship(self.LINE, 0, 100)
        (self.clips / entry["file"]).unlink()
        found = recipes.shipped_without_take(recipes.make_jobs([], [self.LINE], []), {self.LINE: entry}, {}, self.store, self.reference, self.clips)
        self.assertEqual(found, [])

    def test_a_clip_made_at_a_later_clone_version_is_not_listed_because_a_batched_take_cannot_be_made_alone(self):
        entry = {**self.ship(self.LINE, 1, 101), "seed": 100, "clone": 2}
        found = recipes.shipped_without_take(recipes.make_jobs([], [self.LINE], []), {self.LINE: entry}, {}, self.store, self.reference, self.clips)
        self.assertEqual(found, [])

    def test_the_old_way_declares_and_holds_the_model_to_more_memory_than_the_batched_way(self):
        self.manifest(**{self.LINE: self.ship(self.LINE, 0, 100)})
        self.save()
        self.assertGreater(save_takes.SAVE_MEMORY_MIB, recipes.CLONE_MEMORY_MIB)
        self.assertEqual(self.payloads[0]["cap_mib"], save_takes.MODEL_CAP_MIB)
        self.assertLess(save_takes.MODEL_CAP_MIB, save_takes.SAVE_MEMORY_MIB)
        self.assertGreater(save_takes.MODEL_CAP_MIB, render.CLONE_CAP_MIB)

    def test_waveforms_of_one_take_are_the_same_and_another_take_or_a_longer_clip_is_not(self):
        a = self.wave("seed 1")
        self.assertTrue(save_takes.sounds_the_same(a, a * 0.9)[0])
        self.assertFalse(save_takes.sounds_the_same(a, self.wave("seed 2"))[0])
        self.assertFalse(save_takes.sounds_the_same(a, self.np.concatenate([a, self.np.zeros(2400, self.np.float32)]))[0])

    def test_a_sample_holds_lines_and_both_tones_of_numbers_as_the_real_list_is_ordered(self):
        jobs = recipes.make_jobs([], [f"line {i}" for i in range(320)], [(n, tone) for n in range(1000) for tone in ("still", "ending")])
        picked = save_takes.spread(jobs, 40, save_takes.kind_of)
        kinds = [save_takes.kind_of(j) for j in picked]
        self.assertEqual(len(picked), 40)
        self.assertEqual({k: kinds.count(k) for k in ("line", "still", "ending")}, {"line": 13, "still": 13, "ending": 14})
        self.assertEqual(save_takes.spread([1, 2], 5), [1, 2])

    def test_a_sample_run_saves_a_line_and_a_number_of_each_tone(self):
        entries = {}
        for tone in ("still", "ending"):
            entries[tone] = {}
            for n in (0, 1):
                name = number_clip_name(n, tone)
                (self.clips / name).write_text("seed 100")
                entries[tone][str(n)] = {"file": name, "seconds": 1.0, "take": 0, "fall": 0.0}
        (self.clips / "manifest.json").write_text(json.dumps({"voice": "bright-friend", "clips": {self.LINE: self.ship(self.LINE, 0, 100)}, "numbers": entries}))
        self.save("--numbers", "0-1", "--sample", "3")
        self.assertEqual(sorted(j["spoken"] for j in self.payloads[0]["jobs"]), sorted([self.LINE, number_text(0, "still"), number_text(0, "ending")]))

    def test_the_plan_declares_the_old_ways_memory_while_a_take_is_missing(self):
        self.manifest(**{self.LINE: self.ship(self.LINE, 0, 100)})
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.save("--plan")
        self.assertIn(f"declare {save_takes.SAVE_MEMORY_MIB} MiB", out.getvalue())


class WholeSentences(unittest.TestCase):
    """render_whole.main end to end with the model steps and ffmpeg stood in for: which take it keeps, what it writes to sentences.json and what a rerun or a new bitrate costs.
    Sentences are in the wording of the generators ("How many tens are in 47?", "38 plus 45.")."""
    OK, BREAKS, SLOW, NEVER = "How many tens are in 47?", "8 ones and 3 ones make how many?", "47 plus 17.", "4 and 6 make 10."

    def setUp(self):
        import numpy as np
        import soundfile as sf
        self.sf, self.np = sf, np
        self.dir = tempfile.TemporaryDirectory()
        self.root = Path(self.dir.name)
        self.clips, self.store = self.root / "clips", self.root / "takes"
        self.clips.mkdir(); self.store.mkdir()
        self.list = self.root / "sentences.txt"
        self.list.write_text("\n".join([self.OK, self.BREAKS, self.SLOW, self.NEVER]) + "\n")
        # What Whisper hears in take 0, 1, 2... of each sentence, and how long that take runs.
        words = {self.OK: [self.OK], self.BREAKS: ["Eight. Ones and three. Ones make how many?", self.BREAKS], self.SLOW: [self.SLOW],
                 self.NEVER: ["Four and six make 11."] * 8}
        seconds = {self.SLOW: [4.0] * 8, self.BREAKS: [3.0] * 8}  # 4 words in 4.45 s is 54 a minute, under the band's 90
        self.words, self.seconds = {k: v + [v[-1]] * (8 - len(v)) for k, v in words.items()}, seconds
        self.cloned, self.finished_to, self.heard, self.garbled = [], [], [], set()
        self.saved = {name: getattr(render_whole, name) for name in ("encode",)}
        self.saved_render = {name: getattr(render, name) for name in ("CLIPS", "REFERENCE", "run_stage")}
        render.REFERENCE = self.root
        (self.root / "bright-friend.wav").write_bytes(b"ref"); (self.root / "bright-friend.txt").write_text("hi")
        render.run_stage = self.run_stage
        render_whole.encode = self.encode
        self.record = self.root / "hearing-sentences.json"
        os.environ["MEADOW_VOICE_TAKES"] = str(self.store)

    def tearDown(self):
        render_whole.encode = self.saved["encode"]
        for name, value in self.saved_render.items():
            setattr(render, name, value)
        os.environ.pop("MEADOW_VOICE_TAKES", None)
        self.dir.cleanup()

    def encode(self, wav, out, bitrate):
        self.finished_to.append((Path(wav).name, bitrate))
        Path(out).write_text(f"{Path(wav).name}|{bitrate}")  # a take's file differs by take and bitrate, as encoded audio does

    def which(self, path):
        take_name, bitrate = Path(path).read_text().split("|")
        for s in self.words:
            for t in range(8):
                for seed in (render_whole.WHOLE_SEED, 900):
                    for version in range(1, recipes.CLONE_VERSION + 1):
                        if f"{recipes.clone_key(render_whole.spoken_whole(s), seed + t, self.reference, version)}.wav" == take_name:
                            return s, t, bitrate
        raise AssertionError(take_name)

    @property
    def reference(self):
        return recipes.reference_key(self.root / "bright-friend.wav", "hi")

    def generate(self, path, **settings):
        s, t, bitrate = self.which(path)
        self.heard.append((s, t))
        text = self.words[s][t]
        return type("R", (), {"text": "Eight. Ones. " + text if bitrate in self.garbled else text})()  # a bitrate the stand-in hears a break in

    def measure(self, path):
        s, t, _ = self.which(path)
        return (self.seconds.get(s) or [2.2] * 8)[t]

    def run_stage(self, name, payload, tmp):
        if name == "clone":
            for j in payload["jobs"]:
                self.cloned.append((j["spoken"], j["seed"]))
                self.sf.write(j["out"], self.np.zeros(2400, self.np.float32), 24000)
        else:
            hearing = hearing_module.Hearing(payload["record"], loader=lambda: self, measure=self.measure)
            for path in payload["files"]:
                hearing.hear(path)
            hearing.save()

    def render(self, *argv, bitrate="24k"):
        self.cloned.clear(); self.finished_to.clear(); self.heard.clear()
        rc = render_whole.main(["--sentences", str(self.list), "--out", str(self.clips), "--record", str(self.record), "--bitrate", bitrate, *argv])
        return rc, json.loads((self.clips / "sentences.json").read_text())

    def test_it_keeps_the_first_take_whose_words_pace_and_unbroken_sentence_pass(self):
        rc, body = self.render()
        self.assertEqual(rc, 0)
        self.assertEqual({s: e["take"] for s, e in body["sentences"].items()}, {self.OK: 0, self.BREAKS: 1})
        self.assertEqual(body["sentences"][self.OK]["file"], f"{clip_id(self.OK)}.m4a")
        self.assertEqual(body["unmade"], sorted([self.SLOW, self.NEVER]))

    def test_a_sentence_with_no_passing_take_has_no_clip_and_is_named_unmade_after_eight_takes(self):
        self.render()
        self.assertEqual(sorted(t for s, t in self.heard if s == self.NEVER), list(range(8)))
        self.assertFalse((self.clips / f"{clip_id(self.NEVER)}.m4a").exists())
        self.assertFalse((self.clips / f"{clip_id(self.SLOW)}.m4a").exists())

    def test_the_voice_is_asked_for_the_sentence_with_its_numbers_as_words(self):
        self.render()
        asked = {spoken for spoken, _ in self.cloned}
        self.assertIn("How many tens are in forty seven?", asked)
        self.assertIn("Eight ones and three ones make how many?", asked)
        self.assertEqual([seed for spoken, seed in self.cloned if spoken == "Eight ones and three ones make how many?"], [render_whole.WHOLE_SEED, render_whole.WHOLE_SEED + 1])

    def test_a_rerun_makes_nothing_and_a_new_bitrate_finishes_the_takes_again_without_the_voice_model(self):
        self.render()
        rc, _ = self.render()
        self.assertEqual((rc, self.cloned), (0, []))
        _, body = self.render(bitrate="48k")
        self.assertEqual(self.cloned, [])
        self.assertEqual({bitrate for _, bitrate in self.finished_to}, {"48k"})
        self.assertEqual(sorted(body["sentences"]), sorted([self.OK, self.BREAKS]))
        self.assertEqual(body["recipes"]["bitrate"], "48k")

    def test_a_clone_version_bump_leaves_every_shipped_whole_clip_as_it_is(self):
        self.render()
        before = {f.name: f.read_text() for f in self.clips.glob("*.m4a")}
        recipes.CLONE_VERSION += 1
        try:
            rc, body = self.render()
        finally:
            recipes.CLONE_VERSION -= 1
        self.assertEqual(rc, 0)
        self.assertEqual({f.name: f.read_text() for f in self.clips.glob("*.m4a")}, before)
        self.assertEqual({e["clone"] for e in body["sentences"].values()}, {recipes.CLONE_VERSION})
        self.assertEqual([s for s, _ in self.cloned if s in (render_whole.spoken_whole(self.OK), render_whole.spoken_whole(self.BREAKS))], [])

    def test_a_kept_clip_whose_new_finish_is_rejected_stays_as_it_was_and_is_named(self):
        _, first = self.render()
        before = {f.name: f.read_text() for f in self.clips.glob("*.m4a")}
        self.garbled.add("48k")
        rc, body = self.render(bitrate="48k")
        self.assertEqual((rc, self.cloned), (1, []))  # no other reading is made for a clip kept earlier
        self.assertEqual({f.name: f.read_text() for f in self.clips.glob("*.m4a")}, before)
        self.assertEqual(body["sentences"], first["sentences"])

    def test_a_kept_clip_whose_take_is_not_in_the_store_is_left_as_it_is(self):
        self.render()
        before = {f.name: f.read_text() for f in self.clips.glob("*.m4a")}
        for take in self.store.glob("*.wav"):
            take.unlink()
        rc, body = self.render(bitrate="48k")
        kept = {render_whole.spoken_whole(self.OK), render_whole.spoken_whole(self.BREAKS)}
        self.assertEqual((rc, [s for s, _ in self.cloned if s in kept]), (0, []))  # a sentence with no clip is still said
        self.assertEqual({f.name: f.read_text() for f in self.clips.glob("*.m4a")}, before)
        self.assertEqual(body["recipes"]["bitrate"], "48k")

    def test_only_seed_says_a_named_sentence_again_and_replaces_its_clip(self):
        self.render()
        rc, body = self.render("--seed", "900", "--only", self.OK)
        self.assertEqual(rc, 0)
        self.assertEqual([seed for spoken, seed in self.cloned if spoken == render_whole.spoken_whole(self.OK)], [900])
        self.assertEqual((body["sentences"][self.OK]["seed"], body["sentences"][self.BREAKS]["take"]), (900, 1))

    def test_a_listed_sentence_that_was_made_is_not_made_again(self):
        self.render()
        before = (self.clips / f"{clip_id(self.OK)}.m4a").read_text()
        self.render()
        self.assertEqual((self.clips / f"{clip_id(self.OK)}.m4a").read_text(), before)
        self.assertNotIn(self.OK, [s for s, _ in self.heard])

    def test_the_judge_names_why_a_take_fails(self):
        self.assertEqual(render_whole.judge("How many tens are in 47?", "How many tens are in 47?", 2.2), (True, ""))
        self.assertEqual(render_whole.judge("38 plus 45.", "38 plus 45.", 4.0)[1], "pace 67")
        self.assertIn("break", render_whole.judge("38 plus 45.", "38. Plus 45.", 2.0)[1])
        self.assertIn("words", render_whole.judge("1 ten is not enough to take away 6.", "110 is not enough to take away 6.", 3.0)[1])
        self.assertEqual(render_whole.judge("4 and 6 make 10.", "4 and 6 make ten.", 1.6)[0], True)  # five words, at pace; a ten written as words is the same sound as 10


class PinnedEnvironment(unittest.TestCase):
    def test_every_requirement_is_pinned_to_one_version(self):
        text = (Path(__file__).resolve().parent / "requirements.txt").read_text()
        lines = [l.split("#")[0].strip() for l in text.splitlines() if l.split("#")[0].strip()]
        self.assertTrue(lines)
        self.assertTrue(all("==" in l for l in lines), lines)
        self.assertIn("mlx-audio", recipes.pins())

    def test_a_different_or_missing_version_is_a_problem_and_the_pinned_one_is_not(self):
        pinned = {"mlx-audio": "0.6.10", "numpy": "2.5.5"}
        self.assertEqual(recipes.environment_problems(pinned, {"mlx-audio": "0.6.10", "numpy": "2.5.5"}.get), [])
        self.assertEqual(recipes.environment_problems(pinned, {"mlx-audio": "0.7.0"}.get),
                         ["mlx-audio: pinned 0.6.10, installed 0.7.0", "numpy: pinned 2.5.5, installed nothing"])


if __name__ == "__main__":
    unittest.main()
