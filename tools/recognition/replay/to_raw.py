"""PNG -> raw RGBA (8-byte header: uint32 LE width, height) for the Dart bake harness."""
import os, struct, sys
import numpy as np
from PIL import Image
T = os.environ["REPLAY_WORK"]
for sub in ["input"] + ["cut/" + d for d in sorted(os.listdir(f"{T}/cut"))]:
    os.makedirs(f"{T}/raw/{sub}", exist_ok=True)
    for f in os.listdir(f"{T}/{sub}"):
        if not f.endswith(".png"): continue
        a = np.asarray(Image.open(f"{T}/{sub}/{f}").convert("RGBA"))
        with open(f"{T}/raw/{sub}/{f[:-4]}.rgba", "wb") as o:
            o.write(struct.pack("<II", a.shape[1], a.shape[0])); o.write(a.tobytes())
print("ok")
