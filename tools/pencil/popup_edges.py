#!/usr/bin/env python3
"""Die-cut edges and flat shadow masks for the scene strips (pop-up book redesign, package B1).

Needs Python 3 and Pillow (no numpy), same venv as compose_scenes.py:

    /private/tmp/claude-501/s/541945733703/scratchpad/venv/bin/python tools/pencil/popup_edges.py

Default: every scene in assets/scenes/scenes.json. For a scene folder that is not in the repo yet (new scenes with an
entry.json of the same form as one scenes.json item) pass the folder; its entry.json is rewritten in place:

    popup_edges.py --scene-dir <dir>/<id> [--scene-dir ...]

Paths in the json (`<id>/strip-1.webp`) are read from the parent of the folder, so the folder name must be the id.

Run it LAST, after compose_scenes.py and evening_scenes.py (both rebuild strips and the diorama blocks without edges).

For every strip of both blocks (`diorama` = day paper, `diorama_dark` = night paper):
  * the alpha is dilated by 6 px (at 720 px wide, about 3 dp). The new ring is cut-out paper `#FBF8F1` (night files:
    `#2E3448`) with a 1.5 px line at its outer edge, ink `#2E2A3A` (night: `#F1EAD8`) at 55 percent. Pencil scenes
    wobble the ring by 0.6 px (smooth seeded noise), ink scenes keep it clean.
  * the bottom edge stays straight: the strip stands on the crease. A side stays straight too when the strip reaches
    that page edge (x = 0 or x + w = 1), because the ring would be off screen. Every other side and the top grow by
    8 px, so the strip file gets bigger; `x` and `w` in the json are adjusted so the picture keeps its scale and place.
  * faint pixels (alpha up to 64 of 255: steam, haze) get no ring; the ring follows the solid parts only.
  * `shadow-<n>.webp` (n from `strip-<n>`): the dilated alpha as one flat ink colour, half resolution, same box as the
    strip. One mask serves the day and the night strip of the same n; if they differ (other alpha or size) the night strip
    gets `shadow-<n>-dark.webp`. The app draws it offset, at one fixed alpha, and
    upscales it bilinear, which gives a paper-soft edge without a blur.
  * `"shadow": "<id>/shadow-<n>.webp"` is added after `file` in every strip entry. Other fields stay as they are.

Idempotent: a scene whose strips all have a `shadow` entry is skipped (the strips already carry the edge). To redo a
scene, restore its strips and json from git (or run compose_scenes / evening_scenes again), then run this again.
Deterministic: the wobble is seeded per scene id and strip number.

Budgets: strips of one block under 200 KB (WebP quality starts at 85 and drops in steps of 5 until every block of the
scene fits), masks of one scene under 40 KB in total.

`--preview-dir DIR` writes `<id>-light.png` and `<id>-dark.png` (411x914 page: sky, flat shadows at BookTokens
offset (3, 4) and alpha 0.12 / 0.22, strips) and `<id>-zoom.png` (three strips, light left, dark right, 4x).
`--preview-only` writes previews and changes nothing else (also for scenes that are already done).
"""
import argparse
import json
import re
import sys
import zlib
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter

REPO = Path(__file__).resolve().parents[2]
SCENES = REPO / "assets" / "scenes"

RING = 6.0                  # dilation in px at 720 wide
LINE = 1.5                  # line width at the outer edge
LINE_ALPHA = 0.55
WOBBLE = 0.6                # pencil scenes: ring radius varies by +-this
FAINT, SOLID = 64, 128      # alpha below FAINT (steam, haze) gets no ring; from SOLID it counts fully
PAD = 8                     # growth of a free side (ring 6 + wobble 0.6 + blur margin)
PAPER_DAY, PAPER_NIGHT = (0xFB, 0xF8, 0xF1), (0x2E, 0x34, 0x48)
LINE_DAY, LINE_NIGHT = (0x2E, 0x2A, 0x3A), (0xF1, 0xEA, 0xD8)
SHADOW_INK = (0x2E, 0x2A, 0x3A)
STRIPS_BUDGET = 200_000     # per block, as in compose_scenes.py
MASKS_BUDGET = 40_000       # per scene
QUALITIES = (85, 80, 75, 70, 65, 60)
EDGE_TOL = 0.0005
PREVIEW_W, PREVIEW_H = 411, 914
SHADOW_OFFSET = (3, 4)      # dp per depth step (BookTokens.shadowOffset)
SHADOW_ALPHA = {"diorama": 0.12, "diorama_dark": 0.22}
BLOCKS = ("diorama", "diorama_dark")


# ---------------------------------------------------------------- dilation

def _shift(img, dx, dy):
    out = Image.new("L", img.size, 0)
    out.paste(img, (dx, dy))
    return out


def dilate(alpha, r):
    """Max of alpha over a disk of radius r (float), no wrap-around. Separable by rows: cheap."""
    n = int(r)
    rows = [alpha]                      # rows[k]: max over dx in [-k, k]
    for k in range(1, n + 1):
        rows.append(ImageChops.lighter(ImageChops.lighter(rows[-1], _shift(alpha, k, 0)), _shift(alpha, -k, 0)))
    out = rows[0]
    for dy in range(-n, n + 1):
        k = int((r * r - dy * dy + 0.25) ** 0.5)
        k = min(k, n)
        out = ImageChops.lighter(out, _shift(rows[k], 0, dy))
    return out


def smooth(alpha, sigma):
    return alpha.filter(ImageFilter.GaussianBlur(sigma))


def noise_mask(size, seed, cell=12):
    """Smooth 0..255 field, features of about `cell` px."""
    import random
    rnd = random.Random(seed)
    sw, sh = size[0] // cell + 3, size[1] // cell + 3
    small = Image.new("L", (sw, sh))
    small.putdata([rnd.randrange(256) for _ in range(sw * sh)])
    big = small.resize((sw * cell, sh * cell), Image.BICUBIC).filter(ImageFilter.GaussianBlur(cell / 3))
    big = big.crop((0, 0, size[0], size[1]))
    lo, hi = big.getextrema()
    if hi <= lo:
        return Image.new("L", size, 128)
    return big.point(lambda v: int((v - lo) * 255 / (hi - lo)))


# ---------------------------------------------------------------- one strip

def _extend(img, left, top, right, bottom, replicate):
    """Grow `img` by margins. `replicate` is a set of sides ('l','r','b') filled by edge replication;
    other margins are transparent. Order: left and right first, then the bottom row across the whole width."""
    w, h = img.size
    out = Image.new("RGBA", (w + left + right, h + top + bottom), (0, 0, 0, 0))
    out.paste(img, (left, top))
    if left and "l" in replicate:
        out.paste(img.crop((0, 0, 1, h)).resize((left, h), Image.NEAREST), (0, top))
    if right and "r" in replicate:
        out.paste(img.crop((w - 1, 0, w, h)).resize((right, h), Image.NEAREST), (left + w, top))
    if bottom:
        row = out.crop((0, top + h - 1, out.width, top + h))
        out.paste(row.resize((out.width, bottom), Image.NEAREST), (0, top + h))
    return out


def die_cut(strip, flush_l, flush_r, night, wobble, seed):
    """Returns (strip with edge, outer alpha, growth of the file on the left in px).
    The outer alpha has the same size as the new file. The right side grows by the same amount unless it is flush."""
    strip = strip.convert("RGBA")
    w, h = strip.size
    # work canvas: PAD on every side; flush sides and the bottom replicate the edge so no ring forms there
    rep = {"b"} | ({"l"} if flush_l else set()) | ({"r"} if flush_r else set())
    big = _extend(strip, PAD, PAD, PAD, PAD, rep)
    # faint pixels (steam, haze) must not grow a paper halo: only solid parts are dilated
    alpha = big.getchannel("A").point(lambda v: 0 if v <= FAINT else min(255, (v - FAINT) * 255 // (SOLID - FAINT)))
    if wobble:
        n = noise_mask(alpha.size, seed)
        pieces = []
        for r in (RING - WOBBLE, RING + WOBBLE):
            pieces.append((dilate(alpha, r), dilate(alpha, r - LINE)))
        outer = Image.composite(pieces[1][0], pieces[0][0], n)
        inner = Image.composite(pieces[1][1], pieces[0][1], n)
    else:
        outer, inner = dilate(alpha, RING), dilate(alpha, RING - LINE)
    outer, inner = smooth(outer, 0.6), smooth(inner, 0.6)
    paper = PAPER_NIGHT if night else PAPER_DAY
    line = LINE_NIGHT if night else LINE_DAY
    ring = Image.new("RGBA", big.size, paper + (0,))
    ring.putalpha(outer)
    band = ImageChops.subtract(outer, inner).point(lambda v: int(v * LINE_ALPHA))
    ink = Image.new("RGBA", big.size, line + (0,))
    ink.putalpha(band)
    out = Image.alpha_composite(Image.alpha_composite(ring, ink), big)
    # crop: free sides keep the ring, flush sides and the bottom go back to the original edge
    l = 0 if not flush_l else PAD
    r = big.width if not flush_r else PAD + w
    box = (l, 0, r, PAD + h)
    return out.crop(box), outer.crop(box), PAD - l


def mask_from(outer):
    """Half resolution flat-ink mask from the outer alpha."""
    w, h = outer.size
    small = outer.resize(((w + 1) // 2, (h + 1) // 2), Image.BOX)
    m = Image.new("RGBA", small.size, SHADOW_INK + (0,))
    m.putalpha(small)
    return m


def encode(img, path, quality, **kw):
    img.save(path, "WEBP", quality=quality, method=6, alpha_quality=100, **kw)
    return Path(path).stat().st_size


# ---------------------------------------------------------------- entries

def strip_number(file):
    m = re.search(r"strip-(\d+)", file)
    if not m:
        raise SystemExit(f"cannot read the strip number from {file}")
    return int(m.group(1))


def is_done(entry):
    flags = [("shadow" in s) for b in BLOCKS for s in entry[b]["strips"]]
    if all(flags):
        return True
    if any(flags):
        raise SystemExit(f"{entry['id']}: only some strips have a shadow entry; restore the strips and json from git")
    return False


def process_entry(entry, root, only_check=False):
    """Edits `entry` in place; returns {relative file: image or bytes} plus stats. Writes nothing."""
    sid = entry["id"]
    wobble = entry.get("style") == "pencil"
    jobs = {}                                   # file -> (night, [strip dict, ...])
    for b in BLOCKS:
        for s in entry[b]["strips"]:
            night = b == "diorama_dark"
            if s["file"] in jobs and jobs[s["file"]][0] != night:
                raise SystemExit(f"{s['file']} is used by both the day and the night block")
            jobs.setdefault(s["file"], (night, []))[1].append(s)
    results = {}                                # file -> (image, outer alpha)
    for file, (night, dicts) in jobs.items():
        s = dicts[0]
        n = strip_number(file)
        flush_l = s["x"] <= EDGE_TOL
        flush_r = s["x"] + s["w"] >= 1 - EDGE_TOL
        src = Image.open(root / file)
        seed = zlib.crc32(f"{sid}/{n}".encode())
        img, outer, pl = die_cut(src, flush_l, flush_r, night, wobble, seed)
        scale = s["w"] / src.width              # page-width fraction per pixel
        new_x = round(s["x"] - pl * scale, 5)
        new_w = round(img.width * scale, 5)
        for d in dicts:
            d["x"], d["w"] = new_x, new_w
        results[file] = (img, outer, n, night)
    # masks: one per strip number, shared by day and night when both come out the same (usual: the night strip
    # is the day strip regraded). Otherwise (other alpha or size) the night block gets `shadow-<n>-dark.webp`.
    by_n = {}
    for file, (img, outer, n, night) in results.items():
        by_n.setdefault(n, {})[night] = mask_from(outer)
    masks = {}                                  # file name (without folder) -> mask
    names = {}                                  # (n, night) -> file name
    for n, pair in sorted(by_n.items()):
        same = len(pair) == 1 or (pair[False].size == pair[True].size and pair[False].tobytes() == pair[True].tobytes())
        for night, m in pair.items():
            name = f"shadow-{n}.webp" if (same or not night) else f"shadow-{n}-dark.webp"
            names[(n, night)] = name
            masks[name] = m
    for b in BLOCKS:
        for s in entry[b]["strips"]:
            n = strip_number(s["file"])
            new = {}
            for k, v in s.items():
                new[k] = v
                if k == "file":
                    new["shadow"] = f"{sid}/{names[(n, b == 'diorama_dark')]}"
            s.clear()
            s.update(new)
    return results, masks


def write_entry(entry, root, results, masks):
    sid = entry["id"]
    blocks = {b: [s["file"] for s in entry[b]["strips"]] for b in BLOCKS}
    chosen = None
    for q in QUALITIES:
        sizes = {}
        ok = True
        for b, files in blocks.items():
            total = 0
            for f in files:
                data = _encoded(results[f][0], q)
                sizes[f] = data
                total += len(data)
            if total > STRIPS_BUDGET:
                ok = False
        if ok:
            chosen = q
            break
    if chosen is None:
        raise SystemExit(f"{sid}: strips do not fit {STRIPS_BUDGET} bytes per block even at quality {QUALITIES[-1]}")
    mask_bytes = {name: _encoded(m, 80) for name, m in masks.items()}
    if sum(len(v) for v in mask_bytes.values()) > MASKS_BUDGET:
        raise SystemExit(f"{sid}: masks exceed {MASKS_BUDGET} bytes")
    for f, data in sizes.items():
        (root / f).write_bytes(data)
    for name, data in mask_bytes.items():
        (root / sid / name).write_bytes(data)
    return chosen


def _encoded(img, q):
    import io
    buf = io.BytesIO()
    img.save(buf, "WEBP", quality=q, method=6, alpha_quality=100)
    return buf.getvalue()


# ---------------------------------------------------------------- preview

def render(entry, root, block, W, H, shadow_scale=1.0):
    art = entry[block]
    sky = Image.open(root / art["sky"]).convert("RGB")
    k = max(W / sky.width, H / sky.height)
    sky = sky.resize((round(sky.width * k), round(sky.height * k)), Image.LANCZOS)
    left, top = (sky.width - W) // 2, (sky.height - H) // 2
    page = sky.crop((left, top, left + W, top + H)).convert("RGBA")
    for s in art["strips"]:
        pic = Image.open(root / s["file"]).convert("RGBA")
        sw = round(s["w"] * W)
        sh = round(pic.height * sw / pic.width)
        pic = pic.resize((sw, sh), Image.LANCZOS)
        px, py = round(s["x"] * W), round(H - s["y"] * H - sh)
        if "shadow" in s:
            m = Image.open(root / s["shadow"]).convert("RGBA").resize((sw, sh), Image.BILINEAR)
            a = m.getchannel("A").point(lambda v: int(v * SHADOW_ALPHA[block]))
            sh_layer = Image.new("RGBA", m.size, SHADOW_INK + (0,))
            sh_layer.putalpha(a)
            ox, oy = round(SHADOW_OFFSET[0] * shadow_scale), round(SHADOW_OFFSET[1] * shadow_scale)
            _paste_over(page, sh_layer, px + ox, py + oy)
        _paste_over(page, pic, px, py)
    return page.convert("RGB")


def _paste_over(page, layer, x, y):
    """alpha_composite that accepts any offset, also negative or partly outside the page."""
    if x >= page.width or y >= page.height:
        return
    page.alpha_composite(layer.crop((max(0, -x), max(0, -y), layer.width, layer.height)), (max(0, x), max(0, y)))


def zoom_sheet(entry, root):
    """Three strips (first, middle, last) at their top edge, 4x, light left and dark right, on the native 720x1560 page."""
    page_w, page_h = 720, 1560
    pages = {b: render(entry, root, b, page_w, page_h, shadow_scale=720 / 411) for b in BLOCKS}
    strips = entry["diorama"]["strips"]
    picks = sorted({0, len(strips) // 2, len(strips) - 1})
    cw, ch, z = 120, 80, 4
    sheet = Image.new("RGB", (2 * cw * z + 8, len(picks) * ch * z + 8 * (len(picks) - 1)), (255, 255, 255))
    for row, i in enumerate(picks):
        s = strips[i]
        src = Image.open(root / s["file"]).convert("RGBA")
        sw = s["w"] * page_w
        sh = src.height * sw / src.width
        x0, y0 = s["x"] * page_w, page_h - s["y"] * page_h - sh
        a = src.getchannel("A").point(lambda v: 255 if v > 128 else 0)
        # topmost opaque row, middle of the first run: the most visible edge of the strip
        bbox = a.getbbox()
        ty = bbox[1] if bbox else 0
        run = a.crop((0, ty + 10, src.width, ty + 11)).getbbox() or (0, 0, src.width, 1)
        cx = int(x0 + (run[0] + run[2]) / 2 * sw / src.width)
        cy = int(y0 + (ty + 25) * sw / src.width)
        for col, b in enumerate(BLOCKS):
            bx = min(max(cx - cw // 2, 0), page_w - cw)
            by = min(max(cy - ch // 2, 0), page_h - ch)
            crop = pages[b].crop((bx, by, bx + cw, by + ch)).resize((cw * z, ch * z), Image.NEAREST)
            sheet.paste(crop, (col * (cw * z + 8), row * (ch * z + 8)))
    return sheet


def write_previews(entry, root, out_dir):
    out_dir.mkdir(parents=True, exist_ok=True)
    sid = entry["id"]
    render(entry, root, "diorama", PREVIEW_W, PREVIEW_H).save(out_dir / f"{sid}-light.png")
    render(entry, root, "diorama_dark", PREVIEW_W, PREVIEW_H).save(out_dir / f"{sid}-dark.png")
    zoom_sheet(entry, root).save(out_dir / f"{sid}-zoom.png")


# ---------------------------------------------------------------- main

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--scene-dir", action="append", type=Path, default=[],
                    help="a scene folder with entry.json (repeat); default: all scenes in assets/scenes/scenes.json")
    ap.add_argument("--only", help="scene id (scenes.json mode)")
    ap.add_argument("--preview-dir", type=Path)
    ap.add_argument("--preview-only", action="store_true")
    args = ap.parse_args()

    targets = []                                # (json path, root, entries, is_list)
    if args.scene_dir:
        for d in args.scene_dir:
            d = d.resolve()
            targets.append((d / "entry.json", d.parent, [json.loads((d / "entry.json").read_text())], False))
    else:
        path = SCENES / "scenes.json"
        entries = json.loads(path.read_text())
        targets.append((path, SCENES, entries, True))

    for path, root, entries, is_list in targets:
        for entry in entries:
            if args.only and entry["id"] != args.only:
                continue
            sid = entry["id"]
            if args.preview_only:
                if args.preview_dir:
                    write_previews(entry, root, args.preview_dir)
                continue
            if is_done(entry):
                print(f"{sid}: already has die-cut edges, skipped")
            else:
                results, masks = process_entry(entry, root)
                q = write_entry(entry, root, results, masks)
                sizes = {b: sum((root / s["file"]).stat().st_size for s in entry[b]["strips"]) for b in BLOCKS}
                msize = sum((root / sid / name).stat().st_size for name in masks)
                print(f"{sid}: q{q}, strips day {sizes['diorama']} B, night {sizes['diorama_dark']} B, masks {msize} B")
            if args.preview_dir:
                write_previews(entry, root, args.preview_dir)
        if not args.preview_only:
            data = entries if is_list else entries[0]
            path.write_text(json.dumps(data, indent=2) + "\n")


if __name__ == "__main__":
    sys.exit(main())
