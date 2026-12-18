#!/usr/bin/env python3
"""LAN-only DEBUG service for one completed utterance per HTTP request."""
import argparse
import io
import os
import time

import numpy as np
import soundfile as sf
from scipy.signal import resample_poly
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse

MODEL = "fujielab/icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond"
app = FastAPI(title="Fujie ASR DEBUG")
recognizer = None


def normalize_hiragana(value: str) -> str:
    return "".join(chr(ord(ch) - 0x60) if 0x30A1 <= ord(ch) <= 0x30F6 else ch for ch in value.strip().replace(" ", ""))


@app.post("/recognize")
async def recognize(request: Request):
    if recognizer is None:
        return JSONResponse({"error": "model is not loaded"}, status_code=503)
    body = await request.body()
    audio, rate = sf.read(io.BytesIO(body), dtype="float32", always_2d=True)
    audio = audio.mean(axis=1)
    if rate != 16000:
        audio = resample_poly(audio, 16000, rate).astype(np.float32)
    started = time.perf_counter()
    result = recognizer(audio)[0]
    kana = result.kana
    return {"kana": kana, "hiragana": normalize_hiragana(kana), "latencySeconds": time.perf_counter() - started}


@app.get("/health")
async def health():
    if recognizer is None:
        return JSONResponse({"status": "loading"}, status_code=503)
    return {"status": "ready"}


def main():
    global recognizer
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--threads", type=int, default=4)
    parser.add_argument("--model", default=os.environ.get("FUJIE_MODEL_ID", MODEL))
    parser.add_argument("--revision", default=os.environ.get("FUJIE_MODEL_REVISION"))
    parser.add_argument("--cache-dir", default=os.environ.get("FUJIE_MODEL_CACHE", "/models/huggingface/hub"))
    args = parser.parse_args()
    import torch
    from fujielab.asr.icefall_ext import Speech2TextCascadeOffline
    from huggingface_hub import snapshot_download

    torch.set_num_threads(args.threads)
    model_dir = args.model
    if not os.path.isdir(model_dir):
        model_dir = snapshot_download(
            args.model,
            revision=args.revision,
            token=os.environ.get("HF_TOKEN"),
            cache_dir=args.cache_dir,
        )
    recognizer = Speech2TextCascadeOffline.from_pretrained(model_dir, num_threads=args.threads)
    import uvicorn
    uvicorn.run(app, host=args.host, port=args.port)


if __name__ == "__main__":
    main()
