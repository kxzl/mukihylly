"""T1 step 1: raw source photo per catalog mug -> input (<=1024, RGB, as decodeScaled) + cutouts per segmenter.
Writes work/input/<id>.png, work/cut/<seg>/<id>.png (RGBA, alpha = mask), work/meta.json."""
import json, os, re, subprocess, sys, time
import cv2, numpy as np
from PIL import Image
sys.path.insert(0, os.environ["SEG_POC"] + "/scripts")
import seg

T = os.environ["REPLAY_WORK"]
H = os.environ["LOCAL_CATALOG"]
B = os.environ["LOCAL_MUGS"]
SRC = {"official": f"{B}/official", "older": f"{B}/older", "moominhouse": f"{B}/fan/moominhouse/img", "retail": f"{B}/retail"}
VSEG = os.environ["VSEG"]
sys.path.insert(0, H + "/tools")
from retail import RETAIL

stage = dict(json.load(open(H + "/mapping.json"))["meta"]["stage"]); stage.update(RETAIL)
for d in ["input", "cut/vision", "cut/magictouch", "vision_raw"]:
    os.makedirs(f"{T}/{d}", exist_ok=True)
meta = {}
for mid, k in sorted(stage.items()):
    s, n = k.split("/", 1)
    im = Image.open(f"{SRC[s]}/{n}")
    had_alpha = im.mode in ("RGBA", "LA", "P") and "A" in im.convert("RGBA").getbands() and np.asarray(im.convert("RGBA"))[..., 3].min() < 250
    im = im.convert("RGBA")
    bg = Image.new("RGBA", im.size, (255, 255, 255, 255)); bg.alpha_composite(im); rgb = np.asarray(bg.convert("RGB"))
    h, w = rgb.shape[:2]; sc = min(1.0, 1024 / max(h, w))
    if sc < 1: rgb = cv2.resize(rgb, (round(w * sc), round(h * sc)), interpolation=cv2.INTER_AREA)
    Image.fromarray(rgb).save(f"{T}/input/{mid}.png")
    meta[mid] = dict(source=s, file=n, w=int(w), h=int(h), had_alpha=bool(had_alpha), mini="mini" in mid)
json.dump(meta, open(f"{T}/meta.json", "w"), indent=1)
ids = sorted(meta)
# Apple Vision (stand-in for ML Kit subject segmentation)
times = {}
files = [f"{T}/input/{i}.png" for i in ids]
for j in range(0, len(files), 40):
    r = subprocess.run([VSEG, f"{T}/vision_raw"] + files[j:j + 40], capture_output=True, text=True)
    for line in r.stdout.splitlines():
        m = re.match(r"ok (\d+) ms instances (\d+) (.*)", line)
        if m: times[os.path.basename(m.group(3))[:-4]] = float(m.group(1))
        else: print("vision:", line)
for i in ids:
    rgb = np.asarray(Image.open(f"{T}/input/{i}.png").convert("RGB"))
    p = f"{T}/vision_raw/{i}.png"
    a = cv2.imread(p, cv2.IMREAD_UNCHANGED) if os.path.exists(p) else None
    m = a[..., 3] if a is not None and a.ndim == 3 and a.shape[2] == 4 else np.zeros(rgb.shape[:2], np.uint8)
    if m.shape != rgb.shape[:2]: m = cv2.resize(m, (rgb.shape[1], rgb.shape[0]))
    Image.fromarray(np.dstack([rgb * (m[..., None] > 0), m]).astype(np.uint8), "RGBA").save(f"{T}/cut/vision/{i}.png")
json.dump(times, open(f"{T}/cut/vision/times.json", "w"))
mt = seg.magic_touch(); mt(np.full((64, 64, 3), 255, np.uint8)); tt = {}
for i in ids:
    rgb = np.asarray(Image.open(f"{T}/input/{i}.png").convert("RGB"))
    t = time.process_time(); d = mt(rgb); tt[i] = (time.process_time() - t) * 1000
    m = (np.clip(d, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(np.dstack([rgb * (m[..., None] > 0), m]).astype(np.uint8), "RGBA").save(f"{T}/cut/magictouch/{i}.png")
json.dump(tt, open(f"{T}/cut/magictouch/times.json", "w"))
print(len(ids), "mugs; vision ok", len(times), "; minis", sum(m["mini"] for m in meta.values()), "; sources had alpha", sum(m["had_alpha"] for m in meta.values()))
