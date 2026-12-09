# Bee's recorded voice

Bee's fixed lines are made ahead of time on a Mac with an open voice model and shipped as AAC clips in
`Packages/MeadowEngine/Sources/MeadowEngine/Clips`. The app plays a clip for any sentence that has one and reads every other
sentence with the phone's own voice. No model, network call or permission enters the app.

- `lines.txt`: every fixed sentence, one per line. Regenerate it when lines change: a test fails while it is out of date, and the engine
  test `testRenderScriptListMatchesTheFixedLines` prints the expected list.
- `make_reference.py`: cuts the short reference clip (`reference/`) the voice is cloned from.
- `render.py`: renders each missing line, transcribes it back with Whisper, keeps it only when the words match exactly (up to four takes),
  encodes it, and writes `Clips/manifest.json`. A re-run renders only new or reworded lines and drops clips for lines no longer spoken.
- `check.py`: transcribes every shipped clip again and compares it to its line.
- `test_voice.py`: `python3 -m unittest scripts/voice/test_voice.py`, no model needed.

Setup: a Python 3.12 environment with `mlx-audio`, `soundfile`, `numpy` on Apple silicon. Run the model steps through the heavy-run line
(about 2 GB). Models stay on the build Mac.
