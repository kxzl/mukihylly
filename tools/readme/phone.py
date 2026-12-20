#!/usr/bin/env python3
"""Puts app screenshots in a plain phone frame (transparent outside, so it works on
light and dark pages) and builds the README pictures.

    python3 tools/readme/phone.py still IN.png OUT.png [width]
    python3 tools/readme/phone.py row OUT.png IN.png [IN.png ...]
    python3 tools/readme/phone.py frames IN_DIR OUT_DIR [width]

Needs Pillow. Inputs are shots of the invented sample catalog only (see README.md here).
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

BODY = (38, 36, 44, 255)
EDGE = (88, 84, 98, 255)


def phone(shot: Image.Image, width: int) -> Image.Image:
    """The shot scaled to `width` px, in a dark bezel."""
    bezel = max(6, round(width * 0.03))
    r_out = round(width * 0.13)
    r_in = r_out - bezel
    shot = shot.convert("RGB")
    h = round(shot.height * width / shot.width)
    screen = shot.resize((width, h), Image.LANCZOS)
    k = 3  # draw the shapes at 3x and shrink: smooth corners
    W, H = width + 2 * bezel, h + 2 * bezel
    body = Image.new("RGBA", (W * k, H * k), (0, 0, 0, 0))
    d = ImageDraw.Draw(body)
    d.rounded_rectangle((0, 0, W * k - 1, H * k - 1), r_out * k, fill=EDGE)
    d.rounded_rectangle(
        (k, k, W * k - 1 - k, H * k - 1 - k), r_out * k - k, fill=BODY
    )
    body = body.resize((W, H), Image.LANCZOS)
    mask = Image.new("L", (width * k, h * k), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, width * k - 1, h * k - 1), r_in * k, fill=255
    )
    mask = mask.resize((width, h), Image.LANCZOS)
    body.paste(screen, (bezel, bezel), mask)
    return body


def main(argv: list[str]) -> None:
    cmd = argv[1]
    if cmd == "still":
        phone(Image.open(argv[2]), int(argv[4]) if len(argv) > 4 else 360).save(argv[3])
    elif cmd == "row":
        phones = [phone(Image.open(p), 330) for p in argv[3:]]
        gap = 36
        W = sum(p.width for p in phones) + gap * (len(phones) - 1)
        H = max(p.height for p in phones)
        out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        x = 0
        for p in phones:
            out.paste(p, (x, 0), p)
            x += p.width + gap
        out.save(argv[2])
    elif cmd == "frames":
        src, dst = Path(argv[2]), Path(argv[3])
        dst.mkdir(parents=True, exist_ok=True)
        for f in sorted(src.glob("*.png")):
            phone(Image.open(f), int(argv[4]) if len(argv) > 4 else 270).save(dst / f.name)
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
