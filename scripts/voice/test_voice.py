"""Tests for the pieces of the voice scripts that need no model: python3 -m unittest scripts/voice/test_voice.py"""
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
import hearing as hearing_module  # noqa: E402
import recipes  # noqa: E402
import render  # noqa: E402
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
        self.jobs = recipes.make_jobs(["Count the dots.", "Plus"], ["Plus"], ["Count the dots.", "Plus"], [(7, "still")])

    def tearDown(self):
        self.dir.cleanup()

    def made(self, reference="r1", seed=100):
        """The state after a full run: each job has its take, its finished file and a manifest entry with its recipe."""
        clips, numbers, files = {}, {"still": {}, "ending": {}}, {}
        for j in self.jobs:
            key = recipes.clone_key(j["spoken"], seed, reference)
            (self.store / f"{key}.wav").write_bytes(b"take")
            (self.clips / f"{j['name']}.m4a").write_bytes(j["name"].encode())
            entry = {"file": f"{j['name']}.m4a", "take": 0, "recipe": recipes.finish_key(j, key)}
            if j["kind"] == "line":
                clips[j["key"]] = entry
            else:
                numbers[j["key"][1]][str(j["key"][0])] = entry
            files[hearing_module.file_sha256(self.clips / entry["file"])] = {"words": "x", "seconds": 1.0}
        return clips, numbers, files

    def plan(self, state, reference="r1", jobs=None):
        clips, numbers, files = state
        return recipes.plan(jobs or self.jobs, clips, numbers, self.clips, self.store, files, 100, reference)

    def test_a_run_with_nothing_changed_has_no_work(self):
        self.assertEqual(self.plan(self.made()), {"clone": 0, "finish": 0, "hear": 0, "current": 3})

    def test_only_forces_the_finish_and_hear_of_a_current_clip_but_not_a_new_take(self):
        clips, numbers, files = self.made()
        todo = recipes.plan(self.jobs[:1], clips, numbers, self.clips, self.store, files, 100, "r1", force=True)
        self.assertEqual(todo, {"clone": 0, "finish": 1, "hear": 1, "current": 0})

    def test_a_reworded_line_clones_finishes_and_hears_only_itself(self):
        state = self.made()
        jobs = recipes.make_jobs(["Count the dots.", "Plus"], ["Plus"], ["Count the dots now.", "Plus"], [(7, "still")])
        self.assertEqual(self.plan(state, jobs=jobs), {"clone": 1, "finish": 1, "hear": 1, "current": 2})

    def test_a_new_finish_recipe_refinishes_every_clip_from_its_take_without_the_voice_model(self):
        state = self.made()
        old = recipes.FINISH_VERSION
        recipes.FINISH_VERSION = old + 1
        try:
            todo = self.plan(state)
        finally:
            recipes.FINISH_VERSION = old
        self.assertEqual(todo, {"clone": 0, "finish": 3, "hear": 3, "current": 0})
        self.assertEqual(recipes.estimate(todo)["memory_mib"], 3584)  # only Whisper is loaded

    def test_a_new_clone_recipe_or_reference_clones_again(self):
        state = self.made()
        self.assertEqual(self.plan(state, reference="r2")["clone"], 3)
        old = recipes.CLONE_VERSION
        recipes.CLONE_VERSION = old + 1
        try:
            self.assertEqual(self.plan(state)["clone"], 3)
        finally:
            recipes.CLONE_VERSION = old

    def test_a_finished_file_the_record_lacks_is_heard_and_a_take_missing_from_the_store_is_cloned(self):
        clips, numbers, files = self.made()
        files.clear()
        self.assertEqual(self.plan((clips, numbers, files)), {"clone": 0, "finish": 0, "hear": 3, "current": 3})
        (self.clips / f"{self.jobs[0]['name']}.m4a").unlink()
        todo = self.plan((clips, numbers, files))
        self.assertEqual((todo["clone"], todo["finish"]), (0, 1))  # the take is still in the store: finish it again, no cloning
        for take in self.store.glob("*.wav"):
            take.unlink()
        self.assertEqual(self.plan((clips, numbers, files))["clone"], 1)  # clips that are current need their takes no more; the one with no file needs its take

    def test_a_clip_finished_before_recipes_is_current_and_a_plan_that_clones_declares_the_voice_model_memory(self):
        clips, numbers, files = self.made()
        for entry in clips.values():
            del entry["recipe"]
        self.assertEqual(self.plan((clips, numbers, files))["current"], 3)
        self.assertEqual(recipes.estimate({"clone": 1, "finish": 1, "hear": 1})["memory_mib"], 8192)
        self.assertIn("declare 8192 MiB", recipes.format_plan({"clone": 1, "finish": 1, "hear": 1, "current": 2}, 3))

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
        out = subprocess.run([sys.executable, "-c", "import sys; sys.path.insert(0, %r); import render; print(any(m.split('.')[0] in ('mlx', 'mlx_audio') for m in sys.modules))"
                              % str(Path(__file__).resolve().parent)], capture_output=True, text=True)
        self.assertEqual(out.stdout.strip(), "False", out.stderr)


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
