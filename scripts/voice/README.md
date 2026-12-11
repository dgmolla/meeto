# Bee's recorded voice

Bee's fixed lines are made ahead of time on a Mac with an open voice model and shipped as AAC clips in
`Packages/MeadowEngine/Sources/MeadowEngine/Clips`. The app plays a line's clips only when every sentence has one and the recorded voice is live
(`SpokenClips.recordedVoiceIsLive`, on since numbers and the hand-off greeting were recorded); otherwise the phone's own voice reads the whole line. No model, network call or permission enters the app.

- `lines.txt`: every fixed sentence, one per line. Regenerate it when lines change: a test fails while it is out of date, and the engine
  test `testRenderScriptListMatchesTheFixedLines` prints the expected list.
- `pieces.txt`: the template pieces, the runs of words between the numbers of a spoken sentence ("plus", "make how many?"). Regenerate with
  `MEADOW_WRITE_LINES=1 swift test --filter testRenderScriptPieceListMatchesTheTemplatePieces`.
- Numbers 0 to 999 are recorded twice, as the manifest's `numbers`: `still` (the voice keeps going, a number with more words after it) and `ending` (the last thing in a sentence). `SpeechText.parts` cuts a
  sentence at its digits, and `SpokenClips` joins a number clip for each number and a piece clip for each run of words, played back to back with a 0.06 s gap (`PIECE_GAP`, `SpokenClips.pieceGap`). A number above 999, a
  decimal or a number glued to a letter has no clip, so its line is read by the phone voice. Numbers are made at the clone's own pace and checked by their words alone; the manifest keeps each clip's `fall`, a rough count of semitones the pitch falls at its end.
- The hand-off greeting ("Hi, <nickname>!") is the only sentence with a nickname. No name clips ship for now (the captain chose "No names for now"), so `SpokenClips` plays the `Hi there!` line's clip for every nickname, and the hand-off screen speaks only that greeting line, never its on-screen title.
- `make_reference.py`: cuts the short reference clip (`reference/`) the voice is cloned from, slowed a little because the clone speaks about as fast as its reference.
- `render.py`: renders each missing line, transcribes it back with Whisper, keeps it only when the words match exactly and its pace is in the band (pace is counted the way the chosen sample was, with the pause Speaker leaves after a sentence; each take is slowed with a pitch-preserving stretch to no less than 0.8 of its speed, and a take whose words differ or whose pace is still outside the band is made again, up to eight takes; a template piece with a number after it is said with a comma added so the voice keeps going, and takes are named by the words the voice is asked to say, so changing that rule makes new takes),
  encodes it, and writes `Clips/manifest.json`. A re-run renders only new or reworded lines and drops clips for lines no longer spoken.
- `hearing.py` and `hearing.json`: the one place a clip is heard. Whisper decodes greedily (one temperature, no random retries), so a file's words are the same every time, and `hearing.json` (committed) records the words heard for each file's SHA-256 under one recogniser and its settings. `render.py`, `check.py` and `check_joins.py` hear a file only when its bytes are not in the record; a record from another recogniser or settings is ignored. It stores words, never a pass or fail, so changing `normalise` or the pace band needs no new hearing. Joined sentences are keyed by their clips' hashes, the gap and the sample rate.
- `check.py`: compares every shipped clip and every number clip to its line (words from the hearing record), and holds each clip of four or more words to the pace band with the pause Speaker leaves after a sentence (0.45 s after a clip, `SpokenClips.sentencePause`). It hears only new or changed files, plus a random spot check of 100 files the record already holds (`--spot N`; a number above the clip count hears all), and saves as it goes. A spot check that hears other words than the record reports them. It holds MLX to 3.5 GiB.
- `check_joins.py`: says a sample of real sentences the way Speaker does (their clips joined with the gap) and transcribes each, so a wrong number or piece shows (a word difference, which fails the check), and so does a join heard as a sentence break (counted apart, not a failure) (the tones are guarded by the engine sweep, not by listening). The engine writes the sample:
  `MEADOW_WRITE_JOINS=/tmp/joins.json swift test --filter testWriteJoinSampleWhenAsked`, then `python scripts/voice/check_joins.py /tmp/joins.json`.
- `test_voice.py`: `python -m unittest scripts/voice/test_voice.py` in the voice environment (it needs numpy but no model).

Memory: a check (`check.py`, `check_joins.py`) holds only Whisper, near 3 GB, and holds MLX to 3584 MiB: declare 3584 MiB for it in the heavy-run line. `render.py` clones a batch of 50 clips with the voice model, frees it, then listens to the batch with Whisper, so the two never share memory. It prints each phase's peak (the voice model near 6.4 GiB, Whisper near 2 GiB; the whole process measured 7.8 GB at most) and caps MLX at 7 GiB. Declare 10240 MiB for it in the heavy-run line.

Setup: a Python 3.12 environment with `mlx-audio`, `soundfile`, `numpy` on Apple silicon. Run the model steps through the heavy-run line
(declare 10240 MiB for `render.py`, 3584 MiB for a check). Models stay on the build Mac.
