# Bee's recorded voice

Bee's fixed lines are made ahead of time on a Mac with an open voice model and shipped as AAC clips in
`Packages/MeadowEngine/Sources/MeadowEngine/Clips`. The app plays a line's clips only when every sentence has one and the recorded voice is live
(`SpokenClips.recordedVoiceIsLive`, off until numbers and nicknames are recorded); otherwise the phone's own voice reads the whole line. No model, network call or permission enters the app.

- `lines.txt`: every fixed sentence, one per line. Regenerate it when lines change: a test fails while it is out of date, and the engine
  test `testRenderScriptListMatchesTheFixedLines` prints the expected list.
- `make_reference.py`: cuts the short reference clip (`reference/`) the voice is cloned from, slowed a little because the clone speaks about as fast as its reference.
- `render.py`: renders each missing line, transcribes it back with Whisper, keeps it only when the words match exactly and its pace is in the band (it slows each take with a pitch-preserving stretch; a timed clip that would need less than 0.8 of its speed is made again, up to eight takes, and the last take may go down to 0.45; a clip under four words is slowed a fixed 0.72),
  encodes it, and writes `Clips/manifest.json`. A re-run renders only new or reworded lines and drops clips for lines no longer spoken.
- `check.py`: transcribes every shipped clip again and compares it to its line.
- `test_voice.py`: `python3 -m unittest scripts/voice/test_voice.py`, no model needed.

Setup: a Python 3.12 environment with `mlx-audio`, `soundfile`, `numpy` on Apple silicon. Run the model steps through the heavy-run line
(about 2 GB). Models stay on the build Mac.
