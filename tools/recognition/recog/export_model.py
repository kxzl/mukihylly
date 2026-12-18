"""DINOv2-small -> TFLite. Input (1, 3, 224, 224) float32, output (1, 384): the CLS token after the final LayerNorm.

    fp32   litert-torch conversion, no quantisation (88 MB)
    int8w  weight-only int8: weights stored as int8 and widened to float at load, activations stay float (25 MB).
           Same results on every runtime (cosine 0.9985 to fp32, and 1.0000 between Python and the phone's runtime).

Dynamic-range int8 (int8 weights AND int8 activations, 24 MB) was tried and dropped: its activation rounding differs
between LiteRT builds (Python and flutter_litert gave cosine 0.98 on the same picture), so vectors made on the Mac
would not match the ones made on the phone.
"""
from __future__ import annotations

import warnings
from pathlib import Path

HF_ID = "facebook/dinov2-small"


def export_fp32(dst: str | Path, source: str = HF_ID) -> None:
    import litert_torch
    import torch
    from transformers import AutoModel

    class Cls(torch.nn.Module):
        def __init__(self):
            super().__init__()
            self.m = AutoModel.from_pretrained(source).eval()

        def forward(self, x):
            return self.m(pixel_values=x).last_hidden_state[:, 0]

    model = Cls().eval()
    litert_torch.convert(model, (torch.randn(1, 3, 224, 224),)).export(str(dst))


def quantize(src: str | Path, dst: str | Path, precision: str) -> None:
    if precision == "fp32":
        Path(dst).write_bytes(Path(src).read_bytes())
        return
    if precision != "int8w":
        raise ValueError(f"precision {precision}: use fp32 or int8w")
    with warnings.catch_warnings():
        warnings.simplefilter("ignore")
        from ai_edge_quantizer import quantizer, recipe

        q = quantizer.Quantizer(str(src))
        q.load_quantization_recipe(recipe.weight_only_wi8_afp32())
        q.quantize().export_model(str(dst), overwrite=True)


def make(dst: str | Path, precision: str, source: str = HF_ID) -> None:
    """Export and quantise in one go (the fp32 file is a temporary next to [dst])."""
    dst = Path(dst)
    tmp = dst.with_suffix(".fp32.tflite")
    export_fp32(tmp, source)
    try:
        quantize(tmp, dst, precision)
    finally:
        tmp.unlink(missing_ok=True)
