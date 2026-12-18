"""Runs the exported TFLite embedder (the same file the phone loads) on the Mac."""
from __future__ import annotations

from pathlib import Path

import numpy as np
from ai_edge_litert.interpreter import Interpreter

from . import preprocess as P


class Embedder:
    def __init__(self, model: str | Path, threads: int = 4):
        self._it = Interpreter(model_path=str(model), num_threads=threads)
        self._it.allocate_tensors()
        self._in = self._it.get_input_details()[0]["index"]
        self._out = self._it.get_output_details()[0]["index"]

    def cls(self, rgb: np.ndarray) -> np.ndarray:
        """The 384-d CLS vector of a 512x512 RGB picture."""
        self._it.set_tensor(self._in, P.to_tensor(rgb))
        self._it.invoke()
        return self._it.get_tensor(self._out)[0].copy()

    def vector(self, rgba: np.ndarray) -> np.ndarray:
        """The 576-d match vector of a 512x512 RGBA cut-out."""
        rgb = P.composite_white(rgba)
        return P.combine(self.cls(rgb), P.hsv_hist(rgb, P.mug_mask(rgba)))

    def vector_of_copy(self, rgb: np.ndarray, mask: np.ndarray) -> np.ndarray:
        """The match vector of an augmented copy (RGB already composited); the mug mask is the original's."""
        return P.combine(self.cls(rgb), P.hsv_hist(rgb, mask))
