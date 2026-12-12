#!/usr/bin/env python3
"""Export Yakimask/kikimimi-hiragana-9m to Core ML.

The audio mode includes the model's fixed 16 kHz log-mel front end. The
features mode is useful for isolating converter failures.
"""

import argparse
import sys
from pathlib import Path

import coremltools as ct
import numpy as np
import torch
import hira
from model import HiraASR
from safetensors.torch import load_file


class FeatureModel(torch.nn.Module):
    def __init__(self, model: HiraASR) -> None:
        super().__init__()
        self.sub = model.sub
        self.blocks = model.blocks
        self.head = model.head

    def forward(self, features: torch.Tensor) -> torch.Tensor:
        features = (features + 6.0) / 4.0
        lengths = torch.tensor([400], dtype=torch.long)
        features, _ = self.sub(features, lengths)
        mask = torch.ones((1, 100), dtype=torch.bool)
        for block in self.blocks:
            features = block(features, mask, 0)
        return self.head(features)


class AudioModel(torch.nn.Module):
    def __init__(self, model: HiraASR, samples: int) -> None:
        super().__init__()
        self.model = model
        self.samples = samples

    def forward(self, audio: torch.Tensor) -> torch.Tensor:
        return self.model(audio, torch.tensor([self.samples], dtype=torch.long))[0]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--model-dir", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--input-kind", choices=("audio", "features"), default="audio")
    parser.add_argument("--samples", type=int, default=16000)
    args = parser.parse_args()

    print("python", sys.version)
    print("numpy", np.__version__)
    print("torch", torch.__version__)
    print("coremltools", ct.__version__)

    model = HiraASR(hira.VOCAB).eval()
    model.load_state_dict(load_file(str(args.model_dir / "model.safetensors"), device="cpu"))
    if args.input_kind == "audio":
        wrapped = AudioModel(model, args.samples).eval()
        example = torch.zeros((1, args.samples), dtype=torch.float32)
        input_name = "audio"
    else:
        wrapped = FeatureModel(model).eval()
        example = torch.zeros((1, 400, 80), dtype=torch.float32)
        input_name = "features"
    traced = torch.jit.trace(wrapped, example)
    print("pytorch_output_shape", tuple(wrapped(example).shape))

    converted = ct.convert(
        traced,
        inputs=[ct.TensorType(name=input_name, shape=example.shape)],
        convert_to="mlprogram",
        minimum_deployment_target=ct.target.iOS17,
    )
    converted.save(str(args.output))
    print("artifact", args.output)


if __name__ == "__main__":
    main()
