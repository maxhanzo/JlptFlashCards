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

## Reproducible Docker Compose service

The repository includes a project-relative Fujie source copy at
`tools/fujie_prototype/fujielab-asr-main`. The model remains outside git and is
mounted read-only from the persistent Hugging Face cache. The temporary
`/private/tmp/fujie-asr` path used for the Mac virtualenv is not required.

The current Mac cache can be used directly:

```sh
export FUJIE_HF_HUB_DIR="$HOME/.cache/huggingface/hub"
export FUJIE_MODEL_REPO="models--fujielab--icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond"
export FUJIE_MODEL_SNAPSHOT="90674f6e6d626fc8bad8f26ad01ccf74118f0c6f"
docker compose build fujie-asr
docker compose up -d fujie-asr
```

The container uses port `8766` so the existing Mac service on `8765` remains
available. Stop and restart it with:

```sh
docker compose stop fujie-asr
docker compose start fujie-asr
```

For iPhone testing, set `FUJIE_ASR_URL` to the Mac's LAN address:
`http://<mac-lan-ip>:8766/recognize`. The current non-Docker command is run
from the repository root:

```sh
/private/tmp/fujie-asr/venv312/bin/python \
  tools/fujie_prototype/server.py \
  --host 0.0.0.0 \
  --port 8765
```
