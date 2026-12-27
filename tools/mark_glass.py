# /// script
# dependencies = ["numpy", "pillow"]
# ///
"""Four models have their windows in the picture and not as a part of their own. This marks those points as glass, as tools/import_vehicles.py does it for the others: COLOR = 0.12, 0.1, 0.   uv run tools/mark_glass.py
Glass is grey, darker above than below, on the big pieces of the picture. Running it twice changes nothing."""
import json, struct
import numpy as np
from pathlib import Path
from PIL import Image
ROOT = Path(__file__).resolve().parent.parent
for id in ("mpv", "police", "van", "lorry"):
    f = ROOT / f"models/vehicles/{id}.glb"; b = bytearray(f.read_bytes()); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20 + n]); at = 28 + n
    p = j["meshes"][next(x for x in j["nodes"] if x["name"] == "body")["mesh"]]["primitives"][0]; im = np.asarray(Image.open(ROOT / f"models/vehicles/{id}.png").convert("RGBA")).astype(int); h, w = im.shape[:2]
    def view(k, t, m): a = j["accessors"][k]; v = j["bufferViews"][a["bufferView"]]; return np.frombuffer(b, t, a["count"] * m, at + v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, m)
    pos = view(p["attributes"]["POSITION"], "<f4", 3); uv = view(p["attributes"]["TEXCOORD_0"], "<f4", 2); col = view(p["attributes"]["COLOR_0"], "<u2", 4); i = view(p["indices"], {5123: "<u2", 5125: "<u4"}[j["accessors"][p["indices"]]["componentType"]], 1).reshape(-1, 3)
    c = uv[i].mean(1); x = np.clip((c[:, 0] * w).astype(int), 6, w - 7); y = np.clip((c[:, 1] * h).astype(int), 6, h - 7); q = im[y, x]
    flat = np.array([np.ptp(im[b_ - 5:b_ + 6, a_ - 5:a_ + 6, 0]) for a_, b_ in zip(x, y)]) # a small piece of one colour has others beside it
    glass = (np.ptp(q[:, :3], axis=1) < 6) & (q[:, 0] > 60) & (q[:, 0] < 135) & (q[:, 3] == 255) & (flat < 40) & (pos[i][:, :, 1].mean(1) > .7); mine = np.unique(i[glass]); other = np.unique(i[~glass]); both = np.intersect1d(mine, other)
    col[np.setdiff1d(mine, both)] = np.round(np.array([.12, .1, 0, 1]) * 65535).astype(int) if col.flags.writeable else col; f.write_bytes(b); g = pos[i[glass]].reshape(-1, 3)
    print(id, glass.sum(), "of", len(i), "triangles are glass; points that others use too", len(both), "box", (g.min(0) * [1, 1, 1]).round(2), g.max(0).round(2))
