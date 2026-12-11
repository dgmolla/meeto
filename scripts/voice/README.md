# Bee's recorded voice

Bee's fixed lines are made ahead of time on a Mac with an open voice model and shipped as AAC clips in
`Packages/MeadowEngine/Sources/MeadowEngine/Clips`. The app plays a line's clips only when every sentence has one and the recorded voice is live
(`SpokenClips.recordedVoiceIsLive`, on since names were recorded); otherwise the phone's own voice reads the whole line. No model, network call or permission enters the app.

- `lines.txt`: every fixed sentence, one per line. Regenerate it when lines change: a test fails while it is out of date, and the engine
  test `testRenderScriptListMatchesTheFixedLines` prints the expected list.
- `pieces.txt`: the template pieces, the runs of words between the numbers of a spoken sentence ("plus", "make how many?"). Regenerate with
  `MEADOW_WRITE_LINES=1 swift test --filter testRenderScriptPieceListMatchesTheTemplatePieces`.
- Numbers 0 to 999 are recorded twice, as the manifest's `numbers`: `still` (the voice keeps going, a number with more words after it) and `ending` (the last thing in a sentence). `SpeechText.parts` cuts a
  sentence at its digits, and `SpokenClips` joins a number clip for each number and a piece clip for each run of words, played back to back with a 0.06 s gap (`PIECE_GAP`, `SpokenClips.pieceGap`). A number above 999, a
  decimal or a number glued to a letter has no clip, so its line is read by the phone voice. Numbers are made at the clone's own pace and checked by their words alone; the manifest keeps each clip's `fall`, a rough count of semitones the pitch falls at its end.
- `names.txt`: about a thousand common first names, one per line. `render.py --names scripts/voice/names.txt` makes "Hi, Maya!" for each (names are rendered only when asked, so an ordinary re-run for a reworded line does not retry the names that failed, and `--names none` leaves name clips alone; after a change of voice settings it refuses to run without `--names`, because every clip is made again) as the manifest's `names`, keyed by `SpokenClips.nameKey` (letters only, lower case, accents folded). The hand-off greeting is the only sentence with a nickname; `SpokenClips` plays the listed name's clip, or the `Hi there!` line's clip for any other nickname. A name is judged by its greeting word for word and the name by sound (`voice_common.name_clip_matches`: "Jaxon" heard as "Jackson" counts, "Mia" for "Maya" or "Aiden" for "Hayden" does not), because a recogniser has no single spelling of a name; this checks the name's letters, not how it is pronounced, which only a listener can judge. A name with no clean take after its takes (`--max-takes`, eight unless set) is left out and greeted with "Hi there!"; `render.py` prints which.
- `make_reference.py`: cuts the short reference clip (`reference/`) the voice is cloned from, slowed a little because the clone speaks about as fast as its reference.
- `render.py`: renders each missing line, transcribes it back with Whisper, keeps it only when the words match exactly and its pace is in the band (pace is counted the way the chosen sample was, with the pause Speaker leaves after a sentence; each take is slowed with a pitch-preserving stretch to no less than 0.8 of its speed, and a take whose words differ or whose pace is still outside the band is made again, up to eight takes; a template piece with a number after it is said with a comma added so the voice keeps going, and takes are named by the words the voice is asked to say, so changing that rule makes new takes),
  encodes it, and writes `Clips/manifest.json`. A re-run renders only new or reworded lines and drops clips for lines no longer spoken.
- `check.py`: transcribes every shipped clip, every number clip and every name clip again and compares it to its line, and holds each clip of four or more words to the pace band with the pause Speaker leaves after a sentence (0.45 s after a clip, `SpokenClips.sentencePause`). Both scripts cap the MLX cache at 1 GB.
- `check_joins.py`: says a sample of real sentences the way Speaker does (their clips joined with the gap) and transcribes each, so a wrong number or piece shows (a word difference, which fails the check), and so does a join heard as a sentence break (counted apart, not a failure) (the tones are guarded by the engine sweep, not by listening). The engine writes the sample:
  `MEADOW_WRITE_JOINS=/tmp/joins.json swift test --filter testWriteJoinSampleWhenAsked`, then `python scripts/voice/check_joins.py /tmp/joins.json`.
- `test_voice.py`: `python -m unittest scripts/voice/test_voice.py` in the voice environment (it needs numpy but no model).

Memory: `render.py` clones a batch of 50 clips with the voice model, frees it, then listens to the batch with Whisper, so the two never share memory. It prints each phase's peak (the voice model near 6.4 GiB, Whisper near 2 GiB; the whole process measured 7.8 GB at most) and caps MLX at 7 GiB. Declare 10240 MiB for it in the heavy-run line.

Setup: a Python 3.12 environment with `mlx-audio`, `soundfile`, `numpy` on Apple silicon. Run the model steps through the heavy-run line
(declare 10240 MiB). Models stay on the build Mac.
