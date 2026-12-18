# Fujie Lab DEBUG prototype

This directory contains the Mac-side prototype service and recorded-file harness. It is outside
the app target. Do not put Hugging Face tokens, credentials, or downloaded model files here or in git.

The optional private Cloudflare deployment is documented in
[cloudflare/fujie-asr/README.md](../../cloudflare/fujie-asr/README.md). It uses this same
Dockerfile and keeps the local Compose service available for comparison.

## Everyday Docker Compose operation

Run these commands from the repository root (`<REPO_ROOT>`). Docker Desktop must be running. If
it is not, the manual recovery step is `open -a Docker`; wait until `docker info` shows a
`Server` section before starting Compose.

```sh
cd <REPO_ROOT>
open -a Docker                         # only when Docker Desktop is not already running
docker info
export FUJIE_HF_HUB_DIR="<PERSISTENT_HUGGINGFACE_HUB_DIR>"
export FUJIE_MODEL_REPO="models--fujielab--icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond"
export FUJIE_MODEL_SNAPSHOT="<MODEL_SNAPSHOT_ID>"
docker compose up -d fujie-asr
docker compose ps
docker compose logs --tail=40 fujie-asr
```

The service listens on container port 8765 and is published on host port 8766. Readiness is
`Up` in `docker compose ps`, followed by `Application startup complete` and
`Uvicorn running` in the logs. There is no separate `/health` route; the API route is
`/recognize`.

For an iPhone on the same Wi-Fi, run `ipconfig getifaddr en0` and use its result as
`<MAC_LAN_IP>`. Manually update Product → Scheme → Edit Scheme → Run → Arguments → Environment
Variables in Xcode:

```text
FUJIE_ASR_RECOGNIZER=fujie
FUJIE_ASR_URL=http://<MAC_LAN_IP>:8766/recognize
```

The phone sends one completed WAV attempt; the service returns Fujie `result.kana` plus
normalized hiragana and latency, and the phone keeps expected readings and grades locally.

```sh
docker compose logs -f fujie-asr
docker compose stop fujie-asr
docker compose start fujie-asr
```

The normal restart command is `docker compose up -d fujie-asr`; it does not rebuild the image.

## First-time Docker setup

The image uses the project-relative source copy at `tools/fujie_prototype/fujielab-asr-main`.
The model is not copied into the image. Use the locally authenticated Hugging Face account to
obtain the gated files on the host, then set `FUJIE_HF_HUB_DIR` to the parent Hub directory,
not only the model directory: snapshot symlinks require the parent `blobs` directory too.
Mounting is read-only through `compose.yaml`; credentials and weights stay outside git and the image.

```sh
cd <REPO_ROOT>
hf auth login
# Download or verify the authorized model with the existing Fujie tooling.
export FUJIE_HF_HUB_DIR="<PERSISTENT_HUGGINGFACE_HUB_DIR>"
export FUJIE_MODEL_REPO="models--fujielab--icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond"
export FUJIE_MODEL_SNAPSHOT="<MODEL_SNAPSHOT_ID>"
docker compose build fujie-asr
docker compose up -d fujie-asr
```

The verified model ID is
`fujielab/icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond`.
The verified snapshot was `90674f6e6d626fc8bad8f26ad01ccf74118f0c6f`; use the snapshot present
in the persistent cache on another machine.

Test the local API with an existing WAV:

```sh
curl --fail --silent --show-error \
  -H 'Content-Type: audio/wav' \
  --data-binary @<WAV_PATH> \
  http://127.0.0.1:8766/recognize
```

## Legacy native Mac fallback

The current manual native setup uses a temporary path and is not required by Compose:

```sh
<TEMP_FUJIE_ROOT>/venv312/bin/python \
  tools/fujie_prototype/server.py \
  --host 0.0.0.0 \
  --port 8765
```

In the tested setup `<TEMP_FUJIE_ROOT>` was `/private/tmp/fujie-asr`. The earlier
`/private/tmp/fujie-asr.bDLcho` path is stale and no longer exists. Compose has no dependency
on either temporary path.

## Verified setup record

The native service and Docker service were run from `<REPO_ROOT>`. Docker was built, started,
stopped, started again, and queried after restart. The same `AKI.wav` returned
`kana: "ウ アキ"` and `hiragana: "うあき"` from both services. Measured warm HTTP time was
approximately 0.124 s native and 0.606 s in Docker; model-reported time was approximately
0.102 s native and 0.582 s in Docker. These are Mac-local measurements, not Linux-PC or
physical-iPhone Docker measurements.
