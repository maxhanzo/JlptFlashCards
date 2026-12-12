#!/usr/bin/env python3
"""Evaluate labeled recordings with Fujie Lab's exact offline demo model."""
import argparse
import json
import os
import sys
import time
from math import gcd

import numpy as np
import soundfile as sf
from scipy.signal import resample_poly

MODEL = "fujielab/icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond"
SR = 16000


def normalize_hiragana(value: str) -> str:
    value = value.strip().replace(" ", "")
    return "".join(
        chr(ord(ch) - 0x60) if 0x30A1 <= ord(ch) <= 0x30F6 else ch
        for ch in value
    )


def read_audio(path: str) -> np.ndarray:
    audio, rate = sf.read(path, dtype="float32", always_2d=True)
    audio = audio.mean(axis=1)
    if rate != SR:
        factor = gcd(rate, SR)
        audio = resample_poly(audio, SR // factor, rate // factor).astype(np.float32)
    return audio


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--recording", action="append", required=True,
                        metavar="EXPECTED=PATH", help="label and WAV/FLAC path")
    parser.add_argument("--model", default=MODEL)
    parser.add_argument("--threads", type=int, default=4)
    parser.add_argument("--json", help="optional JSON report path")
    args = parser.parse_args()

    try:
        import torch
        from fujielab.asr.icefall_ext import Speech2TextCascadeOffline
        torch.set_num_threads(args.threads)
        recognizer = Speech2TextCascadeOffline.from_pretrained(args.model, num_threads=args.threads)
    except Exception as error:
        print(f"MODEL LOAD FAILED: {type(error).__name__}: {error}", file=sys.stderr)
        print("If this is a gated-model error, request access on the model page and run `hf auth login`.", file=sys.stderr)
        return 2

    rows = []
    for labeled in args.recording:
        expected, path = labeled.split("=", 1)
        started = time.perf_counter()
        result = recognizer(read_audio(path))[0]
        actual = result.kana
        normalized = normalize_hiragana(actual)
        accepted = [normalize_hiragana(item) for item in expected.split("、") if item]
        rows.append({
            "recording": os.path.basename(path),
            "expected": expected,
            "actualKana": actual,
            "normalizedHiragana": normalized,
            "match": normalized in accepted,
            "elapsedSeconds": round(time.perf_counter() - started, 3),
        })

    print(json.dumps(rows, ensure_ascii=False, indent=2))
    if args.json:
        with open(args.json, "w", encoding="utf-8") as output:
            json.dump(rows, output, ensure_ascii=False, indent=2)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
