"""Three small invented cut-outs for the Dart/Python parity test (no catalog art). Integer geometry only, so
`test/helpers/recognition_fixtures.dart` draws the very same pixels.

Each is a 512x512 RGBA picture shaped like a style C cut-out: a paper piece with a soft edge, a flat shadow, and a
"mug" (a striped, dotted or graded body with a handle) on it.
"""
from __future__ import annotations

import numpy as np

PAPER = (233, 225, 207)
SHADOW = (46, 40, 56)


def _grain(x: int, y: int) -> int:
    return (x * 7 + y * 13) % 5 - 2  # -2 .. 2, inside the paper tolerance


def fixture(k: int) -> np.ndarray:
    img = np.zeros((512, 512, 4), np.uint8)
    # flat shadow, then the paper piece on top
    for y in range(27, 477):
        for x in range(35, 485):
            img[y, x] = (*SHADOW, 97)
    for y in range(20, 470):
        for x in range(30, 480):
            edge = min(x - 30, 479 - x, y - 20, 469 - y)
            g = _grain(x, y)
            img[y, x] = (PAPER[0] + g, PAPER[1] + g, PAPER[2] + g, 255 if edge >= 2 else 128)
    for y in range(110, 420):  # the body
        for x in range(140, 370):
            img[y, x] = _body(k, x, y) + (255,)
    for y in range(160, 330):  # the handle: a ring to the right of the body
        for x in range(370, 430):
            r2 = (x - 370) ** 2 + (y - 245) ** 2
            if 55 ** 2 >= r2 >= 32 ** 2:
                img[y, x] = (200, 200, 205, 255) if k != 1 else (230, 80, 70, 255)
    return img


def _body(k: int, x: int, y: int) -> tuple[int, int, int]:
    if k == 0:  # teal with a yellow band
        return (240, 200, 40) if 200 <= y < 245 else (30, 140, 150)
    if k == 1:  # red with white dots
        dx, dy = (x - 140) % 46 - 23, (y - 110) % 46 - 23
        return (245, 245, 240) if dx * dx + dy * dy < 100 else (200, 50, 50)
    return (30 + (y - 110) // 3, 90 + (x - 140) // 4, 170 - (y - 110) // 4)  # blue-green grade
