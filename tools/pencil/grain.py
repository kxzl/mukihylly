#!/usr/bin/env python3
"""Make assets/ui/grain.png: a 256x256 seamless pencil-paper grain tile.

Grey on transparent, meant to be drawn over paper at 6 to 10 percent opacity.
Standard library only. The PNG is 4-bit indexed with a tRNS alpha ramp, written by hand
with zlib + struct, so it stays small. Every stroke wraps around the tile edges, so the
tile repeats without seams.

Run:  python3 tools/pencil/grain.py [out.png]
"""
import math
import os
import random
import struct
import sys
import zlib

N = 256
GREY = 72  # one grey; the alpha carries the pattern
LEVELS = 16  # 4-bit palette: alpha = level * 17


def splat(a, x, y, v):
    """Add v at float position (x, y), bilinear, wrapping at the tile edges."""
    x0, y0 = math.floor(x), math.floor(y)
    fx, fy = x - x0, y - y0
    for dx, dy, wgt in ((0, 0, (1 - fx) * (1 - fy)), (1, 0, fx * (1 - fy)),
                        (0, 1, (1 - fx) * fy), (1, 1, fx * fy)):
        a[((y0 + dy) % N) * N + (x0 + dx) % N] += v * wgt


def stroke(a, rng, x, y, ang, length, bend, v):
    """A short pencil stroke or fibre: slightly curved, fading at both ends."""
    steps = max(2, int(length * 1.5))
    for i in range(steps):
        t = i / (steps - 1)
        fade = math.sin(math.pi * t) ** 0.6
        splat(a, x, y, v * fade)
        ang += bend / steps
        x += math.cos(ang) * length / steps
        y += math.sin(ang) * length / steps


def make(seed=7):
    rng = random.Random(seed)
    a = [0.0] * (N * N)
    base = math.radians(-20)
    # tooth: fine speckle
    for _ in range(9000):
        splat(a, rng.uniform(0, N), rng.uniform(0, N), rng.uniform(0.25, 0.8))
    # short pencil strokes, close to the scenes' direction
    for _ in range(2600):
        stroke(a, rng, rng.uniform(0, N), rng.uniform(0, N),
               base + rng.gauss(0, 0.28), rng.uniform(3, 9), rng.gauss(0, 0.15),
               rng.uniform(0.5, 1.0))
    # paper fibres: longer, thin, curved, any direction
    for _ in range(260):
        stroke(a, rng, rng.uniform(0, N), rng.uniform(0, N),
               rng.uniform(0, math.tau), rng.uniform(12, 30), rng.gauss(0, 1.1),
               rng.uniform(0.35, 0.7))
    # a few darker flecks
    for _ in range(150):
        splat(a, rng.uniform(0, N), rng.uniform(0, N), rng.uniform(0.9, 1.4))
    return [min(LEVELS - 1, int(v * (LEVELS - 1) + 0.5)) for v in a]


def chunk(tag, data):
    c = struct.pack('>I', len(data)) + tag + data
    return c + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)


def png(levels):
    raw = bytearray()
    for y in range(N):
        raw.append(0)  # filter none
        row = levels[y * N:(y + 1) * N]
        for i in range(0, N, 2):
            raw.append((row[i] << 4) | row[i + 1])
    plte = bytes(GREY for _ in range(LEVELS * 3))
    trns = bytes(l * 17 for l in range(LEVELS))
    return (b'\x89PNG\r\n\x1a\n'
            + chunk(b'IHDR', struct.pack('>IIBBBBB', N, N, 4, 3, 0, 0, 0))
            + chunk(b'PLTE', plte) + chunk(b'tRNS', trns)
            + chunk(b'IDAT', zlib.compress(bytes(raw), 9)) + chunk(b'IEND', b''))


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'ui', 'grain.png')
    os.makedirs(os.path.dirname(out), exist_ok=True)
    data = png(make())
    with open(out, 'wb') as f:
        f.write(data)
    print('%s: %d bytes' % (out, len(data)))


if __name__ == '__main__':
    main()
