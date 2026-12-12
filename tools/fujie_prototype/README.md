# Fujie Lab DEBUG prototype

This directory is intentionally outside the app target. It contains the Mac-side
prototype service and the recorded-file evaluation harness. Do not put Hugging
Face tokens or downloaded model files here.

```sh
python3.12 -m venv .venv
.venv/bin/pip install -e /private/tmp/fujie-asr/fujielab-asr-main[cascade] fastapi uvicorn
hf auth login
.venv/bin/python Tools/fujie_prototype/recognize_recordings.py \
  --recording あき=/Users/maxueda/Downloads/AKI.wav
.venv/bin/python Tools/fujie_prototype/server.py --host 0.0.0.0 --port 8765
```

The server receives one WAV utterance per request and returns the model's
`result.kana`. The phone app keeps the expected card answer locally and sends
only completed utterances; the Mac never receives the expected answer.

Set `FUJIE_ASR_URL` in the DEBUG app environment to the Mac's LAN URL, for
example `http://192.168.1.10:8765/recognize`, and set the recognizer selector to
`fujie` with `FUJIE_ASR_RECOGNIZER=fujie`.
