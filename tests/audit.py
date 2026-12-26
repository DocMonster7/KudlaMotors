# /// script
# dependencies = ["numpy", "pillow", "scipy", "shapely"]
# ///
"""Measures what the game drew at random places (tests/audit.gd) against data/rules.json.   uv run tests/audit.py [folder, or build/audit]
Writes report.json and sheet-*.jpg there: every place from the eye and from above, red where a rule is broken."""
import glob, json, math, os, sys, numpy as np, shapely
from collections import defaultdict
from PIL import Image, ImageDraw
from scipy import ndimage as ni
from shapely.geometry import Point, LineString, Polygon
from shapely.ops import unary_union, nearest_points
H = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); A = sys.argv[1] if len(sys.argv) > 1 else H + '/build/audit'; C = json.load(open(H + '/data/city/city.json')); X0, Y0 = C['x0'], C['y0']; Y1 = Y0 + C['chunks'][1] * C['chunk_m']
RULES = [r for r in json.load(open(H + '/data/rules.json'))['rules'] if r['on']]
E = (np.asarray(Image.open(H + '/data/city/ground.bin').convert('RGB')).astype(float)[..., 0] - 128) / 127 * 5 # the picture that the ground shader draws the street from: metres to its edge, minus is on it
G = np.fromfile(H + '/data/city/heights.bin', 'i2').reshape(-1, C['grid'][0]) / 100
road = lambda p: ni.map_coordinates(E, [Y1 - p[:, 1] - .5, p[:, 0] - X0 - .5], order=1, mode='nearest')
soil = lambda p: ni.map_coordinates(G, [(p[:, 1] - Y0) / 4, (p[:, 0] - X0) / 4], order=1, mode='nearest')
def flat(l): # triangles seen from above
    t = np.array(l, float).reshape(-1, 3, 3)[:, :, :2]; u, v = t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]; a = abs(u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0]) / 2; return unary_union(shapely.polygons(t[a > 1e-4])) if (a > 1e-4).any() else Polygon()
def rim(g, step=.5): # places along its outline
    if g.is_empty: return np.zeros((0, 2))
    return shapely.get_coordinates(shapely.segmentize(g.boundary, step))
bad = defaultdict(list); seen = defaultdict(int); sheet = []
for f in sorted(glob.glob(A + '/[0-9]*.json')):
    d = json.load(open(f)); n, at, W = d['n'], np.array(d['at']), d['drawn']; near = Point(at).buffer(40)
    K = {k: [flat(l) for l in W.get(k, [])] for k in ('kerb', 'footpath', 'divider', 'house', 'front', 'wall', 'drain')}; K['house'] = [g.buffer(0) for g in K['house'] + K.pop('front')]
    U = {k: unary_union([g.buffer(.004) for g in v]) for k, v in K.items()}; T = {k: np.array(W.get(k, [])).reshape(-1, 3)[:, :2] for k in ('tree', 'lamp')}; wrong = []
    U |= {k: shapely.multipoints(v) for k, v in T.items()}; U |= {k: Polygon() for k, v in T.items() if not len(v)}
    def tell(r, much, p): bad[r['id']].append([n, round(float(much), 2), round(float(p[0]), 1), round(float(p[1]), 1)]); wrong.append((r['id'], p))
    for r in RULES:
        w, to, lo, hi = r['what'], r['to'], r.get('min'), r.get('max')
        things = [Point(p) for p in T[w]] if w in T else [g for g in K.get(w, []) if not g.is_empty and g.intersects(near)]
        if w in K and w != 'house': things = [g for q in things for g in (q.geoms if hasattr(q, 'geoms') else [q])]
        if w == 'footpath' and to == 'kerb': # walk along the kerb: is there a footpath beside it, and how far away does it begin?
            P = rim(U['kerb'], 1.); STONE = U['kerb'].buffer(-.03)
            if U['footpath'].is_empty or not len(P): continue
            for i in range(1, len(P) - 1):
                p = Point(P[i]); u = P[i + 1] - P[i - 1]
                if not near.contains(p) or np.hypot(*u) < .5: continue
                q = nearest_points(p, U['footpath'])[1]; g = p.distance(q)
                if g > 4: continue
                v = np.array([q.x - p.x, q.y - p.y]); seen[r['id']] += 1
                if g > hi + .02 and abs(v @ u) / g / np.hypot(*u) < .3 and not LineString([p, q]).intersects(STONE) and road((P[i] + v * [[.5]]))[0] > .1 and road(P[i][None] + v)[0] - road(P[i][None])[0] > .7 * g: tell(r, g, P[i]) # behind the kerb, not further along it
            continue
        if w == 'kerb' and to == 'drain': # behind every kerb: a drain, or a footpath with the drain under it
            P = rim(U['kerb'], 1.); P = P[(np.hypot(*(P - at).T) < 40)]; P = P[road(P) > .12] if len(P) else P
            if not len(P): continue
            v = shapely.distance(shapely.points(P), unary_union([U['drain'], U['footpath']])); seen[r['id']] += len(P); k = v > hi + .12
            if k.mean() > .06 and k.sum() > 4: tell(r, k.mean(), P[k][0]) # here and there one metre at a corner or a crossing is open
            continue
        for g in things:
            P = np.array([[g.x, g.y]]) if w in T else rim(g); P = P[np.hypot(*(P - at).T) < 40]
            if not len(P): continue
            if r.get('except') and not U[r['except']].is_empty and g.distance(U[r['except']]) < .4: seen[r['id']] += 1; continue
            if to == 'road': v = road(P)
            elif to == 'ground': v = None
            else:
                if to not in U or U[to].is_empty: seen[r['id']] += 1; continue
                v = shapely.distance(shapely.points(P), U[to])
            seen[r['id']] += 1
            if v is None: continue
            tol = .25 if to == 'road' else min(.03, (lo or 1) / 2) # the picture of the street is good to a quarter of a metre
            if lo is not None and v.min() < lo - tol: tell(r, v.min(), P[v.argmin()])
            if hi is not None and w == 'kerb' and to == 'road': # its inner side lies on the edge, its outer side one kerb further out
                k = np.abs(v - .1).max()
                if k > .1 + hi + tol: tell(r, k - .1, P[np.abs(v - .1).argmax()])
    for l in W.get('house', []): # does it stand on the ground?
        t = np.array(l, float).reshape(-1, 3); low = t[t[:, 2] < t[:, 2].min() + .5]; g = (low[:, 2] - soil(low[:, :2])).max() if len(low) else 0; r = next((r for r in RULES if r['what'] == 'house' and r['to'] == 'ground'), None)
        if r and np.hypot(*(t[0, :2] - at)) < 40: seen[r['id']] += 1; (g > r['max'] and t[:, 2].min() > soil(t[:, :2]).min() + r['max']) and tell(r, g, t[0, :2])
    a, b = [Image.open(f'{A}/{n:03d}-{k}.jpg').convert('RGB') for k in ('eye', 'top')]; s = b.height / 80; D = ImageDraw.Draw(b)
    for i, p in wrong: x, y = b.width / 2 + (p[0] - at[0]) * s, b.height / 2 - (p[1] - at[1]) * s; D.ellipse([x - 9, y - 9, x + 9, y + 9], outline='red', width=3)
    o = b.width // 2 - 300; pic = Image.new('RGB', (1070, 400), 'white'); k = a.width / a.height; a = a.resize((int(400 * k), 400)); pic.paste(a.crop(((a.width - 660) // 2, 0, (a.width + 660) // 2, 400)), (0, 0)); pic.paste(b.crop((o, 0, o + 600, 600)).resize((400, 400)), (668, 0))
    q = ImageDraw.Draw(pic); q.rectangle([0, 0, 660, 22], fill='#a00' if wrong else '#064'); q.text((6, 3), f'{n}  x {at[0]:.0f} y {at[1]:.0f}  ' + ('  '.join(sorted({i for i, _ in wrong})) or 'all rules kept'), fill='white', font_size=14); sheet.append((n, pic, bool(wrong)))
for i in range(0, len(sheet), 12):
    big = Image.new('RGB', (2150, 6 * 406), 'white'); [big.paste(p, ((k % 2) * 1078, k // 2 * 406)) for k, (_, p, _) in enumerate(sheet[i:i + 12])]; big.save(f'{A}/sheet-{i // 12 + 1:02d}.jpg', quality=82)
json.dump({'places': len(sheet), 'rules': {r['id']: {'says': r['says'], 'measured': seen[r['id']], 'broken': bad[r['id']]} for r in RULES}}, open(A + '/report.json', 'w'), indent=1)
print(f'{len(sheet)} places, {sum(w for *_, w in sheet)} with a broken rule')
for r in RULES: b = bad[r['id']]; print('  ok  ' if not b else '  FAIL', f"{r['id']:14} {r['says']}: measured {seen[r['id']]}, broken {len(b)}" + (f' at {len({q[0] for q in b})} places, worst {max(b, key=lambda q: abs(q[1])) if r.get("max") is not None else min(b, key=lambda q: q[1])}' if b else ''))
none = [r['id'] for r in RULES if not seen[r['id']]]; print('not measured anywhere:', none) if none else None
sys.exit(any(bad.values()))
