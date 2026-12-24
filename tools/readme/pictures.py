#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow>=11"]
# ///
"""Makes the README pictures from the raw app pictures of
test/ui/readme_frames_test.dart: a plain phone round each (transparent outside, so
it works on light and dark pages), rows of phones and animated WebP files.

    uv run tools/readme/pictures.py RAW_DIR OUT_DIR
"""
import sys
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw

BODY = (38, 36, 44, 255)
EDGE = (120, 114, 134, 255)
GAP = 36
STILL = 520  # px; shown about 250 wide
MOVING = 380
BLEND = 12  # frames of one picture melting into the next
BLEND_MS = 50


@lru_cache
def frame(width: int, height: int):
    """The phone round a screen of this size, the mask of the screen, the bezel."""
    bezel = max(6, round(width * 0.03))
    outer = round(width * 0.13)
    k = 3  # drawn at 3x and shrunk: smooth corners
    w, h = width + 2 * bezel, height + 2 * bezel
    body = Image.new("RGBA", (w * k, h * k), (0, 0, 0, 0))
    draw = ImageDraw.Draw(body)
    draw.rounded_rectangle((0, 0, w * k - 1, h * k - 1), outer * k, fill=EDGE)
    draw.rounded_rectangle((k, k, w * k - 1 - k, h * k - 1 - k), (outer - 1) * k, fill=BODY)
    mask = Image.new("L", (width * k, height * k), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, width * k - 1, height * k - 1), (outer - bezel) * k, fill=255
    )
    small = Image.Resampling.LANCZOS
    return body.resize((w, h), small), mask.resize((width, height), small), bezel


def screen(path: Path, width: int) -> Image.Image:
    shot = Image.open(path).convert("RGB")
    height = round(shot.height * width / shot.width)
    return shot.resize((width, height), Image.Resampling.LANCZOS)


def phone(shot: Image.Image) -> Image.Image:
    body, mask, bezel = frame(*shot.size)
    body = body.copy()
    body.paste(shot, (bezel, bezel), mask)
    return body


def save(image: Image.Image, path: Path) -> None:
    image.save(path, quality=86, method=6)


def row(paths: list[Path], out: Path, width: int) -> None:
    phones = [phone(screen(p, width)) for p in paths]
    size = (sum(p.width for p in phones) + GAP * (len(phones) - 1), phones[0].height)
    sheet = Image.new("RGBA", size, (0, 0, 0, 0))
    x = 0
    for p in phones:
        sheet.paste(p, (x, 0))
        x += p.width + GAP
    save(sheet, out)


def melt(a: Image.Image, b: Image.Image) -> list[tuple[Image.Image, int]]:
    """The frames between two pictures, slow at both ends."""
    steps = [i / (BLEND + 1) for i in range(1, BLEND + 1)]
    return [(Image.blend(a, b, t * t * (3 - 2 * t)), BLEND_MS) for t in steps]


def moving(shots: list[tuple[Image.Image, int]], out: Path) -> None:
    frames = [phone(shot) for shot, _ in shots]
    frames[0].save(
        out,
        save_all=True,
        append_images=frames[1:],
        duration=[ms for _, ms in shots],
        loop=0,
        quality=72,
        method=4,
        allow_mixed=True,
    )


def main(raw: Path, out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    stills = raw / "stills"

    def shots(*names: str) -> list[Path]:
        return [stills / f"{name}.png" for name in names]

    row(shots("shelf", "series", "mug", "night"), out / "hero.webp", 400)
    row(shots("shelf", "night"), out / "hero-small.webp", 400)
    row(shots("shelf-nb", "shelf-sv", "shelf-fi"), out / "languages.webp", 400)
    for name in ["shelf", "series", "mug", "overview", "missing", "settings", "settings-large", "camera"]:
        save(phone(screen(stills / f"{name}.png", STILL)), out / f"{name}.webp")

    for name in ["turn", "add", "fill"]:
        frames = [
            (screen(p, MOVING), int(p.stem.split("-")[1]))
            for p in sorted((raw / name).glob("*.png"))
        ]
        # The end melts into the start, so the loop has no jump.
        if frames[0][0].tobytes() != frames[-1][0].tobytes():
            frames += melt(frames[-1][0], frames[0][0])
        moving(frames, out / f"{name}.webp")

    scenes = [screen(p, MOVING) for p in sorted(stills.glob("scene-*.png"))]
    # Not first the harbour, which the moving picture beside it starts with.
    scenes = scenes[1:] + scenes[:1]
    frames = []
    for here, after in zip(scenes, scenes[1:] + scenes[:1]):
        frames += [(here, 1900), *melt(here, after)]
    moving(frames, out / "scenes.webp")

    # For people who asked their computer for less motion (the other three have
    # a still that says the same).
    save(phone(screen(stills / "scene-1.png", STILL)), out / "scenes-still.webp")

    for name in ["sponsor", "sponsor-dark"]:
        button = Image.open(stills / f"{name}.png")
        save(button.crop(button.getbbox()), out / f"{name}.webp")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(Path(sys.argv[1]), Path(sys.argv[2]))
