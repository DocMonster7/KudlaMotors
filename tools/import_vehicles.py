"""Turns ready-made models into vehicles of the game: models/vehicles/<id>.glb (a body and its wheels), <id>.png (colours; half transparent = paint, which every vehicle gets in its own colour),
and the measures in data/vehicles/<id>.json. Metres. Run it with Blender's Python package:
    uv venv --python 3.11 build/bpy-env && uv pip install --python build/bpy-env/bin/python bpy numpy pillow
    build/bpy-env/bin/python tools/import_vehicles.py FOLDER_WITH_THE_DOWNLOADS [id ...]
Where the models come from, by whom and under which licence: CREDITS.md. Badges, brand names and number plates of the makers are left out."""
import bpy, sys, json, math, re
import numpy as np
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
ROOT = Path(__file__).resolve().parent.parent; SRC = Path(sys.argv[1]).expanduser(); ONLY = sys.argv[2:]
# size: length, width without mirrors, height of the real thing it stands for. front: where the front of the file looks. pick: which one, when there are two in the file
S = {
 "hatchback": dict(file="small_hatchback_1", front="-y", pick=0, size=(3.61, 1.68, 1.50), like="small hatchback of about 2012"),
 "compact":   dict(file="urban_10_-_low_poly_model", front="+x", size=(4.315, 1.822, 1.695), like="compact SUV of about 2012"),
 "sedan":     dict(file="kiri_10_-_low_poly_model", front="+x", size=(4.40, 1.695, 1.495), like="small sedan of about 2010"),
 "taxi":      dict(file="kiri_10_-_low_poly_model", front="+x", size=(4.265, 1.695, 1.51), like="small sedan of about 2012"),
 "saloon":    dict(file="lowpoly_sedan__wagon", front="-y", pick=1, size=(4.27, 1.685, 1.38), like="sedan of the 1990s"),
 "wagon":     dict(file="lowpoly_sedan__wagon", front="-y", pick=0, size=(4.26, 1.685, 1.43), like="estate car of the 1990s"),
 "minivan":   dict(file="small_van", front="+y", size=(3.37, 1.41, 1.64), like="small van of the 1990s"),
 "car":       dict(file="indonesian_lmpv_2", front="-y", size=(4.07, 1.655, 1.60), like="small family car with seven seats"),
 "mpv":       dict(file="mpv_2", front="-y", size=(4.735, 1.83, 1.795), like="large family car with seven seats, 2016"),
 "auto":      dict(file="low_poly_autorickshaw_aka_tuktuk", front="-y", size=(2.635, 1.30, 1.70), like="auto-rickshaw"),
 "scooter":   dict(file="vario_psx_style_-_han66st", front="-y", size=(1.833, 0.697, 1.22), like="scooter of 110 cc"),
 "bike":      dict(file="simson_s51_low-poly", front="+x", size=(2.0, 0.72, 1.18), like="motorbike of 100 cc"),
 "lorry":     dict(file="han66st_-_pickup_car_free", front="-x", pick=0, size=(4.17, 1.69, 1.88), like="mini lorry"),
 "van":       dict(file="han66st_-_pickup_car_free", front="-x", pick=1, size=(4.40, 1.69, 2.15), like="mini lorry with a box"),
 "truck":     dict(file="lct_3000_95_-_low_poly_model", front="+x", size=(5.99, 2.10, 2.86), like="box lorry of 7 tonnes"),
 "ambulance": dict(file="japanese_ambulance_van", front="-y", size=(5.38, 1.88, 2.49), like="ambulance with a high roof"),
 "police":    dict(file="han66st_-_indonesian_police_car_free", front="-y", pick=1, size=(4.30, 1.81, 1.70), like="SUV of about 2010"),
 "bus": dict(own="bus", front="-y", size=(9.2, 2.34, 3.0), like="city bus with the engine in front"), "bus-express": dict(own="bus-express", front="-y", size=(10.8, 2.45, 3.3), like="express bus"), "bus-state": dict(own="bus-state", front="-y", size=(11.0, 2.5, 3.2), like="bus of the state")} # made by tools/make_vehicles.py
PAINT = re.compile(r"^(body|body_paint|color|Kiri10_bodymat|Urban10_bodymat|lct3000_Bodymat|Body)(\.\d+)?$") # flat materials that are paint
OTHER = {("hatchback", "grill"): (.004, .004, .005)} # a badge that is part of the grille: made dark
DROP = re.compile(r"Numberplates|Carbadges|numplate")
GLASS = re.compile(r"window|glass", re.I); METAL = re.compile(r"rims|Steel|Mirror", re.I); LAMP = re.compile(r"headlight|White_Lights", re.I); TAIL = re.compile(r"tail|Flashlights|Rear_Glass", re.I)
def srgb(c): c = np.clip(np.asarray(c, float), 0, 1); return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)

def read(f):
    """All triangles: corners (n,3,3), uv (n,3,2), normals (n,3,3), material number."""
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=str(f)); bpy.context.view_layer.update()
    P, U, N, M, mats = [], [], [], [], []
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        me = o.data; me.calc_loop_triangles(); w = np.array(o.matrix_world); v = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", v); v = v.reshape(-1, 3) @ w[:3, :3].T + w[:3, 3]
        t = np.empty(len(me.loop_triangles) * 3, int); me.loop_triangles.foreach_get("vertices", t); l = np.empty(len(me.loop_triangles) * 3, int); me.loop_triangles.foreach_get("loops", l)
        n = np.empty(len(me.corner_normals) * 3); me.corner_normals.foreach_get("vector", n); n = n.reshape(-1, 3) @ np.linalg.inv(w[:3, :3]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
        if me.uv_layers: u = np.empty(len(me.loops) * 2); me.uv_layers[0].data.foreach_get("uv", u); u = u.reshape(-1, 2)
        else: u = np.zeros((len(me.loops), 2))
        k = np.empty(len(me.loop_triangles), int); me.loop_triangles.foreach_get("material_index", k); ids = []
        for m in me.materials:
            if m not in mats: mats.append(m)
            ids.append(mats.index(m))
        T = t.reshape(-1, 3)
        if np.linalg.det(w[:3, :3]) < 0: T = T[:, ::-1]; l = l.reshape(-1, 3)[:, ::-1].reshape(-1)
        P.append(v[T]); U.append(u[l].reshape(-1, 3, 2)); N.append(n[l].reshape(-1, 3, 3)); M.append(np.array(ids)[k])
    out = []
    for m in mats:
        colour, pic = (.8, .8, .8, 1), None
        b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if b: colour = tuple(b.inputs["Base Color"].default_value)
        im = next((n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image and any(l.to_node.type in ("BSDF_PRINCIPLED", "MIX") and l.to_socket.name in ("Base Color", "A", "B") for l in n.outputs["Color"].links)), None)
        if im: pic = np.array(im.pixels[:], np.float32).reshape(im.size[1], im.size[0], -1)[::-1, :, :3] # as in the file, 0 to 1
        out.append((m.name, colour, pic))
    return np.concatenate(P), np.concatenate(U), np.concatenate(N), np.concatenate(M), out

def islands(P):
    """Which triangles hang together: a number for each."""
    q = np.unique(np.round(P.reshape(-1, 3) * 2000).astype(int), axis=0, return_inverse=True)[1].reshape(-1, 3); up = np.arange(q.max() + 1)
    while True:
        low = up[q].min(1); new = up.copy(); np.minimum.at(new, q.reshape(-1), np.repeat(low, 3)); new = new[new]
        if (new == up).all(): break
        up = new
    return np.unique(up[q[:, 0]], return_inverse=True)[1]

def paint_of(name, id):
    """For textures that hold paint and other things: which points are paint, and how light is it there compared with the paint? None: nothing."""
    def van(c): r, g, b = c[..., 0], c[..., 1], c[..., 2]; return (r > .35) & (g < r * .42) & (b < r * .5), r / .66
    def bike(c): r, g, b = c[..., 0], c[..., 1], c[..., 2]; return (g > r * 1.6) & (g > b * 1.15) & (g > .12), np.ones_like(g)
    def grey(c): l = c.mean(-1); return (l > .09) & (l < .14), np.ones_like(l)
    def scooter(c):
        l = c.mean(-1); h, w = l.shape; y, x = np.mgrid[:h, :w] / [[[h]], [[w]]]; return (x < .5) & (y < .5) & (l > .13) & (l < .62) & (np.ptp(c, axis=-1) < .08), l / .38
    return {"scooter": scooter, "minivan": van if name == "body" else None, "bike": bike, "lorry": grey, "van": grey}.get(id)

def clean(id, name, pic):
    """Names and badges of makers, painted over."""
    im = Image.fromarray((np.clip(pic, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(im); w, h = im.size; f = lambda *b: tuple(int(x * (w if i % 2 == 0 else h)) for i, x in enumerate(b))
    # [picture part to paint over, where its new colour is taken from]
    for box, at in {"minivan": [((.165, .12, .303, .172), (.15, .115)), ((.012, .442, .128, .466), (.2, .5)), ((.305, .818, .352, .84), (.33, .80)), ((.503, .869, .546, .894), (.53, .86)), ((.66, .869, .715, .894), (.69, .86))],
                    "auto": [((.443, .518, .496, .55), (.46, .58)), ((.485, .708, .545, .76), (.6, .74)), ((.93, .9, .972, .945), (.85, .95))], "scooter": [((.908, .23, .95, .322), (.9, .36)), ((.2, .853, .242, .95), (.6, .15))]}.get(id, []):
        d.rectangle(f(*box), im.getpixel(f(*at)))
    if id == "bike":
        d.rectangle(f(0, .775, .62, 1), im.getpixel(f(.3, .8))); g = im.getpixel(f(.24, .7)); d.ellipse(f(.26, .575, .42, .76), g)
        d.rectangle(f(0, .42, .105, .56), (225, 225, 220))
    if id == "police":
        a = np.array(im); a = Image.fromarray(a)
        for b, turn in (((.36, .17, .54, .255), 0), ((.51, .39, .69, .465), 0), ((.62, .69, .80, .75), 0)):
            x = f(*b); d.rectangle(x, (0, 10, 160)); t = Image.new("RGB", (x[2] - x[0], x[3] - x[1]), (0, 10, 160)); q = ImageDraw.Draw(t); q.text((t.width / 2, t.height / 2), "POLICE", "white", ImageFont.truetype("LiberationSans-Bold.ttf", int(t.height * .72)), anchor="mm"); im.paste(t.transpose(Image.FLIP_TOP_BOTTOM), x[:2])
    return np.asarray(im, np.float32) / 255

class Atlas:
    """Little pictures side by side in one big one."""
    def __init__(s): s.tiles, s.known = [], {}
    def add(s, key, a):
        if key not in s.known: s.known[key] = len(s.tiles); s.tiles.append(a)
        return s.known[key]
    def pack(s):
        order = sorted(range(len(s.tiles)), key=lambda i: -s.tiles[i].shape[0]); area = sum((t.shape[0] + 4) * (t.shape[1] + 4) for t in s.tiles); w = 64
        while True:
            x = y = row = 0; at = {}
            for i in order:
                h, b = s.tiles[i].shape[:2]
                if x + b + 4 > w: x, y, row = 0, y + row, 0
                if b + 4 > w: y = 99999; break
                at[i] = (x + 2, y + 2); x += b + 4; row = max(row, h + 4)
            if y + row <= w: break
            w *= 2
        out = np.zeros((w, w, 4), np.uint8); out[..., 3] = 255
        for i, (x, y) in at.items(): t = s.tiles[i]; h, b = t.shape[:2]; out[y - 2:y + h + 2, x - 2:x + b + 2] = np.pad(t, ((2, 2), (2, 2), (0, 0)), "edge")
        return out, at, w

def measure(id, q, P):
    """Stands it on the ground in the middle; how much it must be stretched; the wheels: round things that stand on the ground."""
    P = P - [0, 0, P[..., 2].min()]; H = P[..., 2].max(); two = id in ("bike", "scooter"); low = P[..., 2].reshape(-1) < (H * .5 if not two else 9); x = P[..., 0].reshape(-1)[low]
    L = np.ptp(P[..., 1]); W = np.ptp(x); P = P - [(x.min() + x.max()) / 2, (P[..., 1].min() + P[..., 1].max()) / 2, 0]
    tall = H if id != "police" else H - .09; k = np.array([q["size"][1] / W, q["size"][0] / L, q["size"][2] / tall]); 
    # the wheels: round things that stand on the ground, and all that is inside them
    isl = islands(P); found = []
    box = [(P[isl == i].reshape(-1, 3).min(0), P[isl == i].reshape(-1, 3).max(0)) for i in range(isl.max() + 1)]
    for i, (lo, hi) in enumerate(box):
        d = hi - lo
        if lo[2] < .06 * H and .24 * H < d[2] < .62 * H and abs(d[1] / d[2] - 1) < .12 and d[0] < d[2] * .75: found.append((lo, hi))
    groups = []
    for lo, hi in found:
        m = (lo + hi) / 2
        for g in groups:
            if abs(g[2][1] - m[1]) < .2 * H and (abs(g[2][0] - m[0]) < .2 * H): g[0], g[1] = np.minimum(g[0], lo), np.maximum(g[1], hi); break
        else: groups.append([lo.copy(), hi.copy(), m])
    return P, H, k, isl, box, groups

WHEELS = {"car": "five", "mpv": "ten", "hatchback": "five", "saloon": "ten", "wagon": "ten", "police": "five", "ambulance": "ten", "minivan": "steel", "lorry": "steel", "van": "steel"} # whose own wheels are black discs or have corners: they get this kind of ours
def round_wheel(style, r, w, side, n=28):
    """A round tyre with a rim, about its own middle, the outer side towards x * side: triangles, normals, and what each is made of."""
    T, N, K = [], [], []; a = np.linspace(0, 2 * math.pi, n + 1)
    def quad(p, normal, k): # four corners; turned so that it is seen from the side of its normal
        p = np.array(p); m = np.broadcast_to(np.array(normal, float), (4, 3)); f = np.cross(p[1] - p[0], p[2] - p[0]); o = (0, 1, 2, 3) if f @ m.mean(0) > 0 else (0, 3, 2, 1)
        for t in ((0, 1, 2), (0, 2, 3)): i = [o[j] for j in t]; T.append(p[i]); N.append(m[i]); K.append(k)
    def ring(line, k): # a line of (part of the radius, part of the width) turned round the axle; normals smooth along the line
        q = np.array([(x * w, y * r) for y, x in line]); d = np.diff(q, axis=0); e = np.stack([-d[:, 1], d[:, 0]], 1); e /= np.linalg.norm(e, axis=1, keepdims=True); c = q - [0, r * .8]
        e *= np.where((e * (q[1:] + q[:-1]) / 2 * [1, 1] - e * [0, r * .8]).sum(1) > 0, 1, -1)[:, None]; v = np.vstack([e[:1], e[1:] + e[:-1], e[-1:]]); v /= np.linalg.norm(v, axis=1, keepdims=True)
        for i in range(len(q) - 1):
            for j in range(n):
                P4, N4 = [], []
                for u, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)): P4.append((q[u][0], q[u][1] * math.cos(a[b]), q[u][1] * math.sin(a[b]))); N4.append((v[u][0], v[u][1] * math.cos(a[b]), v[u][1] * math.sin(a[b])))
                quad(P4, N4, k)
    lip = .64 if style != "steel" else .60
    ring([(lip, .40), (lip + .10, .49), (.86, .50), (.95, .46), (1, .36), (1, -.36), (.95, -.46), (.80, -.49), (lip, -.40)], "own_tyre")
    ring([(lip + .015, .43), (lip - .03, .42), (lip - .05, .12)], "own_rims")
    def disc(r0, r1, x0, x1, k, face=1): # flat, or a cone, seen from outside (or from under the vehicle)
        for j in range(n):
            c0, s0, c1, s1 = math.cos(a[j]), math.sin(a[j]), math.cos(a[j + 1]), math.sin(a[j + 1]); p = [(x0 * w, r0 * r * c0, r0 * r * s0), (x1 * w, r1 * r * c0, r1 * r * s0), (x1 * w, r1 * r * c1, r1 * r * s1), (x0 * w, r0 * r * c1, r0 * r * s1)]; quad(p, (face, 0, 0), k)
    disc(0, lip - .04, .12, .12, "own_dark"); disc(0, lip, -.40, -.40, "own_dark", -1)
    if style == "steel": # a pressed disc with a ring of holes
        disc(.13, .30, .27, .30, "own_steel"); disc(.30, lip - .04, .30, .20, "own_steel"); disc(0, .13, .36, .36, "own_cap")
        for j in range(8):
            t = (j + .5) * math.pi / 4; u, v = np.array([math.cos(t), math.sin(t)]), np.array([-math.sin(t), math.cos(t)]); quad([(.29 * w, *(r * (u * y + v * x))) for y, x in ((.37, -.05), (.37, .05), (.48, .06), (.48, -.06))], (1, 0, 0), "own_dark")
    else:
        m = 5 if style == "five" else 10; wide = .105 if m == 5 else .055; disc(0, .17, .36, .34, "own_rims"); disc(0, .075, .375, .375, "own_dark")
        for j in range(m):
            t = j * 2 * math.pi / m; u, v = np.array([math.cos(t), math.sin(t)]), np.array([-math.sin(t), math.cos(t)]); at = lambda y, x, z: (z * w, *(r * (u * y + v * x))); y1 = lip - .02
            quad([at(.12, -wide * .8, .345), at(.12, wide * .8, .345), at(y1, wide, .39), at(y1, -wide, .39)], (1, 0, 0), "own_rims")
            for s in (-1, 1): quad([at(.12, s * wide * .8, .345), at(y1, s * wide, .39), at(y1, s * wide, .15), at(.12, s * wide * .8, .15)], (0, *(v * s)), "own_rims")
    T, N = np.array(T), np.array(N)
    if side < 0: T = T * [-1, 1, 1]; N = N * [-1, 1, 1]; T, N = T[:, ::-1], N[:, ::-1]
    return T, N, K
OWN = {"own_tyre": (.017, .017, .019, 1), "own_rims": (.56, .58, .60, 1), "own_steel": (.42, .43, .45, 1), "own_dark": (.006, .006, .007, 1), "own_cap": (.10, .10, .11, 1)}

def make(id, q):
    P, U, N, M, mats = read(ROOT / "build/own" / (q["own"] + ".glb") if "own" in q else SRC / (q["file"] + ".glb")); turn = {"-y": 0, "+x": -90, "+y": 180, "-x": 90}[q["front"]]; a = math.radians(turn); R = np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1]]); P = P @ R.T; N = N @ R.T
    keep = np.array([not DROP.search(mats[m][0]) for m in M]); P, U, N, M = P[keep], U[keep], N[keep], M[keep]
    if "pick" in q: # two side by side: cut where the widest gap is
        isl = islands(P); c = np.array([P[isl == i][..., 0].mean() for i in range(isl.max() + 1)]); lo = P[..., 0].min(1); hi = P[..., 0].max(1); best = None
        for x in np.linspace(lo.min() + .5, hi.max() - .5, 400):
            n = ((lo < x) & (hi > x)).sum()
            if best is None or n < best[0] or (n == best[0] and abs(x - (lo.min() + hi.max()) / 2) < abs(best[1] - (lo.min() + hi.max()) / 2)): best = (n, x)
        k = (c[isl] > best[1]) == bool(q["pick"]); P, U, N, M = P[k], U[k], N[k], M[k]
    for turn in range(3): # some stand a little askew in their file: turned until the left wheels are in line
        P, H, k, isl, box, groups = measure(id, q, P); left = sorted([np.array([g[1][0], (g[0][1] + g[1][1]) / 2]) for g in groups if (g[0] + g[1])[0] > .2], key=lambda m: m[1]) # their outer sides: double wheels are wider
        a = math.atan2(left[-1][0] - left[0][0], left[-1][1] - left[0][1]) if len(left) > 1 and id != "auto" else 0
        if abs(a) < .003: break
        R = np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1]]); P = P @ R.T; N = N @ R.T
    print(id, "scaled by", k.round(3), len(P), "triangles"); wheel = np.full(len(P), -1)
    parts = {}
    for n, (lo, hi, _) in enumerate(groups):
        m = (lo + hi) / 2; r = (hi[2] - lo[2]) / 2
        for i, (a0, b0) in enumerate(box):
            if (a0 > lo - .03).all() and (b0 < hi + .03).all(): wheel[isl == i] = n
        name = ("wheel-" + ("front" if m[1] < 0 else "back") + ("" if abs(m[0]) < .1 else "-left" if m[0] > 0 else "-right")); parts[n] = dict(name=name, m=m, r=r, w=hi[0] - lo[0])
    print("   wheels", [(p["name"], [round(float(v), 2) for v in p["m"]], round(float(p["r"]), 3), round(float(p["w"]), 2), int((wheel == n).sum())) for n, p in parts.items()])
    if id in WHEELS: # ours instead of theirs, at the same place and of the same size
        sel = wheel < 0; P, U, N, M, wheel = [P[sel]], [U[sel]], [N[sel]], [M[sel]], [wheel[sel]]; first = len(mats); mats = mats + [(n, c, None) for n, c in OWN.items()]; kw = (k[1] * k[2]) ** .5
        for i, p in parts.items():
            t, nn, kk = round_wheel(WHEELS[id], p["r"] * kw, p["w"] * k[0], 1 if p["m"][0] > 0 else -1); g = np.array([k[0], kw, kw]); P.append(t / g + p["m"]); N.append(nn * g); U.append(np.zeros((len(t), 3, 2))); M.append(np.array([first + list(OWN).index(x) for x in kk])); wheel.append(np.full(len(t), i))
        P, U, N, M, wheel = (np.concatenate(x) for x in (P, U, N, M, wheel))
    # colours: every piece of a texture that is used goes into one picture
    at = Atlas(); tile = np.zeros(len(P), int); uv = np.zeros((len(P), 3, 2)); look = np.zeros((len(P), 4)); look[:, 0] = .6; look[:, 3] = 1; pics = {}
    for m in range(len(mats)):
        sel = np.where(M == m)[0]
        if not len(sel): continue
        name, colour, pic = mats[m]; colour = OTHER.get((id, name), colour); paint = PAINT.match(name) and pic is None
        look[sel] = (.32, 0, 0, 1) if paint else (.12, .3, 0, 1) if name.startswith("window_open") else (.12, .1, 0, 1) if GLASS.search(name) else (.35, .6, 0, 1) if METAL.search(name) else (.2, 0, 1, 1) if LAMP.search(name) else (.25, 0, .5, 1) if TAIL.search(name) else (.7, 0, 0, 1)
        if pic is None:
            c = srgb(colour[:3]); c = np.array([.05, .06, .07]) if GLASS.search(name) and not TAIL.search(name) else np.maximum(c, .035); t = np.zeros((4, 4, 4), np.uint8); t[..., :3] = 255 if paint else c * 255; t[..., 3] = 128 if paint else 255
            tile[sel] = at.add(("flat", tuple(t[0, 0])), t); uv[sel] = .5; continue
        if name not in pics:
            c = clean(id, name, pic); f = paint_of(name, id); rgba = np.dstack([c, np.ones(c.shape[:2])])
            if f:
                is_, shade = f(c); rgba[is_, :3] = np.clip(shade[is_], .35, 1)[:, None]; rgba[is_, 3] = 128 / 255
            pics[name] = (rgba * 255).astype(np.uint8)
        a0 = pics[name]; h, w = a0.shape[:2]; u = U[sel]; ui = islands(np.dstack([u, np.zeros(u.shape[:2])]) * [1, 1, 0] + np.zeros(3))
        for i in range(ui.max() + 1):
            s = sel[ui == i]; v = U[s]; v = v - np.floor(v.reshape(-1, 2).min(0) + 1e-5); lo = np.clip(v.reshape(-1, 2).min(0), 0, 1); hi = np.clip(v.reshape(-1, 2).max(0), 0, 1); hi = np.maximum(hi, lo + 1.5 / np.array([w, h]))
            x0, x1, y0, y1 = int(lo[0] * w), min(w, math.ceil(hi[0] * w)), int((1 - hi[1]) * h), min(h, math.ceil((1 - lo[1]) * h)); x0, y0 = min(x0, w - 1), min(y0, h - 1); crop = a0[y0:max(y1, y0 + 1), x0:max(x1, x0 + 1)]
            e = np.linalg.norm(P[s] - np.roll(P[s], 1, 1), axis=2).max(1); eu = np.linalg.norm((v - np.roll(v, 1, 1)) * [w, h], axis=2).max(1); dense = np.median(eu / np.maximum(e, 1e-6)); f = min(1, q.get("fine", 110) / max(dense, 1e-6))
            if crop.reshape(-1, 4).std(0).max() < 4: crop = np.tile(np.median(crop.reshape(-1, 4), 0).astype(np.uint8), (4, 4, 1)); key = ("flat", tuple(crop[0, 0])); g = np.full_like(v, .5)
            else:
                size = (max(4, round(crop.shape[1] * f)), max(4, round(crop.shape[0] * f))); size = tuple(min(z, 500) for z in size); key = (name, x0, x1, y0, y1); crop = np.asarray(Image.fromarray(crop, "RGBA").resize(size, Image.BOX)) if key not in at.known else at.tiles[at.known[key]]
                g = np.stack([(v[..., 0] * w - x0) / max(1, x1 - x0), ((1 - v[..., 1]) * h - y0) / max(1, y1 - y0)], -1)
            tile[s] = at.add(key, crop); uv[s] = np.clip(g, 0, 1)
    big, where, w = at.pack(); xy = np.array([where[i] for i in range(len(at.tiles))]); wh = np.array([(t.shape[1], t.shape[0]) for t in at.tiles]); uv = (xy[tile][:, None] + uv * wh[tile][:, None]) / w; uv[..., 1] = 1 - uv[..., 1]
    Image.fromarray(big, "RGBA").save(ROOT / f"models/vehicles/{id}.png", optimize=True)
    # out: the body and the wheels, each round its own middle
    bpy.ops.wm.read_factory_settings(use_empty=True); kw = (k[1] * k[2]) ** .5; wheels = []
    def out(name, sel, mid, scale):
        p = (P[sel] - mid) * scale; n = N[sel] / scale; n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-9
        key = np.round(np.concatenate([p.reshape(-1, 3) * 1e4, n.reshape(-1, 3) * 200, uv[sel].reshape(-1, 2) * 8192, np.repeat(look[sel], 3, 0) * 100], 1)).astype(int); _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.reshape(-1, 3)
        good = (inv[:, 0] != inv[:, 1]) & (inv[:, 1] != inv[:, 2]) & (inv[:, 0] != inv[:, 2]); inv = inv[good]
        me = bpy.data.meshes.new(name); me.from_pydata(p.reshape(-1, 3)[first].tolist(), [], inv.tolist()); u = me.uv_layers.new(name="uv"); vi = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", vi); u.data.foreach_set("uv", uv[sel].reshape(-1, 2)[first][vi].reshape(-1))
        c = me.color_attributes.new("look", "FLOAT_COLOR", "POINT"); c.data.foreach_set("color", np.repeat(look[sel], 3, 0)[first].reshape(-1)); me.color_attributes.render_color_index = 0; me.color_attributes.active_color_index = 0
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); me.normals_split_custom_set_from_vertices(n.reshape(-1, 3)[first].tolist()); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); return o
    out("body", wheel < 0, np.zeros(3), k)
    for n, p in parts.items():
        r = p["r"] * kw; o = out(p["name"], wheel == n, p["m"], np.array([k[0], kw, kw])); mid = p["m"] * k; o.location = (mid[0], mid[1], r); wheels.append({"at": [round(-float(mid[0]), 3), round(float(mid[1]), 3)], "radius": round(float(r), 3), "width": round(float(p["w"] * k[0]), 3), "part": p["name"]})
    bpy.ops.export_scene.gltf(filepath=str(ROOT / f"models/vehicles/{id}.glb"), export_format="GLB", export_yup=True, export_materials="NONE", export_vertex_color="ACTIVE", export_all_vertex_colors=True)
    B = P[wheel < 0].reshape(-1, 3) * k; zs = [B[:, 2].min(), q["size"][2]]; cab = B[(B[:, 2] > zs[1] * .72) & (B[:, 2] < zs[1] * .97)]
    return dict(size=q["size"], like=q["like"], wheels=sorted(wheels, key=lambda w: (w["at"][1], w["at"][0])), low=round(float(zs[0]), 3), cab=[round(float(cab[:, 1].min()), 3), round(float(cab[:, 1].max()), 3), round(float(np.ptp(cab[:, 0][np.abs(cab[:, 0]) < q["size"][1] / 2])), 3)], picture=w)
info = {}
for id, q in S.items():
    if ONLY and id not in ONLY: continue
    info[id] = make(id, q)
f = ROOT / "build/vehicles.json"; old = json.loads(f.read_text()) if f.exists() else {}; old.update(info); f.write_text(json.dumps(old, indent=1))
