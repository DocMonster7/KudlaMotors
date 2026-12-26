# /// script
# dependencies = ["rasterio", "numpy", "shapely>=2.1", "scipy", "pillow", "mapbox-earcut"]
# ///
"""Map data -> the city of the game.   uv run tools/make_city.py <Mangalore-OSS repo> <map work folder>   writes data/city/
In:  Mangalore OSS layers (measured main road, MIT and ODbL) | OpenStreetMap streets and places (ODbL) | Google Open Buildings outlines and heights (used under ODbL)
     GEM-15 heights of the bare ground, made by Google (CC BY 4.0) | canopy heights by Meta and WRI (CC BY 4.0)
Metres: x east, y north of the zero point of Mangaluru in 3D (74.8450592, 12.87586), height 0 is the road there. In Godot: (x, height, -y)."""
import csv, gzip, json, math, os, sys, warnings
from collections import Counter, defaultdict
import numpy as np, rasterio, shapely, mapbox_earcut as earcut
from scipy import ndimage as ni
from scipy.spatial import cKDTree
from scipy import sparse
from scipy.sparse.linalg import splu
from shapely import STRtree, wkt
from shapely.geometry import LineString, MultiLineString, Point, Polygon, box
from shapely.ops import unary_union, linemerge, nearest_points, substring
from PIL import Image
from rasterio.warp import transform as warp
csv.field_size_limit(10 ** 8); warnings.filterwarnings('ignore'); REPO, WORK = sys.argv[1:3]; OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'data/city'); L = REPO + '/data/mangaluru-3d/layers/'
LO, LA, MX, MY = 74.8450592, 12.87586, 108530, 110620
HIDDEN = ['trees', 'poles', 'walls', 'houses'] # made and kept in the files, but not shown in the game yet. Also possible: 'houses', 'lamps', 'dividers', 'kerbs', 'dash'
X0, Y0, NX, NY, CH, GR = -1408, -2240, 21, 33, 128, 4 # corner, chunks, size of a chunk, step of the height grid
X1, Y1 = X0 + NX * CH, Y0 + NY * CH; AREA = box(X0, Y0, X1, Y1); rng = np.random.default_rng(7)
SH = {'osm': (1.5, 3.0), 'google': (-4.0, -0.5), 'gps': (2.33, 1.94), 'project': (0, 0), 'trees': (-4.7, -3.9)} # each source is moved onto the frame of Mangalore OSS (measured in the map work)
def P(c, s='project'): return ((c[0] - LO) * MX + SH[s][0], (c[1] - LA) * MY + SH[s][1])
def layer(n): return [f for f in json.load(open(L + n + '.geojson'))['features'] if f['properties'].get('status') != 'removed' and f['geometry']]
def line(f): return LineString([P(c) for c in f['geometry']['coordinates']])
def polys(g): return [p for p in (g.geoms if hasattr(g, 'geoms') else [g]) if p.geom_type == 'Polygon' and p.area > .5]
def lines(g): return [p for p in (g.geoms if hasattr(g, 'geoms') else [g]) if p.geom_type == 'LineString' and p.length > .5]
import time; T0 = time.time(); say = lambda *a: print('%5.1fs' % (time.time() - T0), *a, flush=True)
def tiles(g, m=48): # a large shape cut into squares, so that only the near part of it is looked at
    out = []
    for p in polys(g):
        x, y, X, Y = p.bounds
        if X - x <= m and Y - y <= m: out.append(p); continue
        shapely.prepare(p); B_ = shapely.box(*[v.ravel() for v in np.meshgrid(np.arange(x, X, m), np.arange(y, Y, m))], *[v.ravel() + m for v in np.meshgrid(np.arange(x, X, m), np.arange(y, Y, m))]); B_ = B_[shapely.intersects(p, B_)]; q = shapely.contains(p, B_); out += list(B_[q]); out += [k for c in shapely.intersection(shapely.clip_by_rect(p, -1e6, -1e6, 1e6, 1e6), B_[~q]) for k in polys(c)]
    return out
def sides(g): c = shapely.get_parts(shapely.boundary(g)); return [LineString(a) for l in c for k in [np.asarray(l.coords)] for a in zip(k[:-1], k[1:])]

# ================= corrections made by hand with tools/map_editor, kept apart from the map data: data/corrections.geojson
RULES = json.load(open(os.path.join(os.path.dirname(OUT), 'rules.json'))); V_ = {k: v['value'] for k, v in RULES['build'].items()}
def least(what, to): return max([r['min'] for r in RULES['rules'] if r['on'] and r['what'] == what and r['to'] == to and r.get('min') is not None], default=None) # metres that must be free between two things, or None
SEA = 19.9 # height 0 of the game above the sea
CF = os.path.join(os.path.dirname(OUT), 'corrections.geojson'); COR = json.load(open(CF))['features'] if os.path.exists(CF) else []; used_c = Counter()
def cor(kind, *acts):
    for f in COR:
        if f['properties']['kind'] == kind and (not acts or f['properties']['action'] in acts): used_c[f"{kind} {f['properties']['action']}"] += 1; yield f['properties'], f['geometry']
def gone(kind, x, y, r): return any(math.dist(P(g['coordinates']), (x, y)) < r for q, g in GONE[kind])
GONE = {k: list(cor(k, 'remove')) for k in ('tree', 'lamp', 'building')}
osm_at = lambda c: {'lon': c[0] - SH['osm'][0] / MX, 'lat': c[1] - SH['osm'][1] / MY} # corrections are drawn in the frame of Mangalore OSS, OpenStreetMap lies a little beside it
def correct_streets():
    for q, _ in cor('street', 'remove'): W.pop(q['osm'], None)
    pts = [c for e in W.values() for c in e['geometry']]; T = cKDTree([((c['lon'] - LO) * MX, (c['lat'] - LA) * MY) for c in pts])
    def snap(c): # a corner that was not moved keeps the exact place of its neighbours, or the streets would no longer be joined
        d, i = T.query(((c['lon'] - LO) * MX, (c['lat'] - LA) * MY)); return dict(pts[i]) if d < .15 else c
    new = []
    for q, g in cor('street', 'change', 'add'):
        e = W.setdefault(q['osm'], {'id': q['osm'], 'tags': {'highway': 'residential'}, 'geometry': []}) if q['action'] == 'add' else W.get(q['osm'])
        if not e: say('  a correction for a street that is gone:', q['id'], q['osm']); continue
        for a, b in (('class', 'highway'), ('name', 'name')):
            if q.get(a) is not None: e['tags'][b] = q[a]
        if q.get('oneway') is not None: e['tags']['oneway'] = 'yes' if q['oneway'] else 'no'
        if q.get('width_m'): e['wide'] = float(q['width_m'])
        if g and g['type'] == 'LineString': e['geometry'] = [snap(osm_at(c)) for c in g['coordinates']]; new.append(e)
    for e in new: # an end that lies on the middle of another street gets a corner there
        for c in (e['geometry'][0], e['geometry'][-1]):
            x = Point((c['lon'] - LO) * MX, (c['lat'] - LA) * MY); best = (1.0, None, 0)
            for o in W.values():
                if o is e: continue
                k = [((v['lon'] - LO) * MX, (v['lat'] - LA) * MY) for v in o['geometry']]
                if any(math.dist(v, x.coords[0]) < .02 for v in k): best = (0, None, 0); break
                for i in range(len(k) - 1):
                    d = LineString(k[i:i + 2]).distance(x)
                    if d < best[0]: best = (d, o, i + 1)
            if best[1]: best[1]['geometry'].insert(best[2], dict(c))

# ================= outlines of houses: a street is never wider than the room between them
raw = []
for f in json.load(open(f'{WORK}/3d/buildings.geojson'))['features']:
    q = f['properties']
    if q['confidence'] > .62: raw.append((Polygon([P(c, 'gps') for c in f['geometry']['coordinates'][0]]).buffer(0), q['height_m'] if q['basis_height'] == 'ml' else 0))
for r in csv.DictReader(gzip.open(f'{WORK}/google/3ba3_buildings.csv.gz', 'rt'), fieldnames=['latitude', 'longitude', 'area', 'confidence', 'geometry', 'plus']): # the strip in the south that the map work did not cover: no heights there
    la, lo = float(r['latitude']), float(r['longitude'])
    if 12.8545 < la < 12.8599 and 74.8315 < lo < 74.8575 and float(r['confidence']) > .65: g = wkt.loads(r['geometry']); raw += [(Polygon([P(c, 'google') for c in p.exterior.coords]).buffer(0), 0) for p in polys_] if (polys_ := (list(g.geoms) if hasattr(g, 'geoms') else [g])) else []
HOUSE = STRtree([p for p, _ in raw])

# ================= streets
WIDE = {'trunk': 14, 'primary': 13, 'secondary': 11, 'tertiary': 8.5, 'unclassified': 6.5, 'residential': 5.6, 'living_street': 5, 'service': 4.6, 'trunk_link': 7, 'primary_link': 7, 'secondary_link': 7, 'tertiary_link': 6.5}
MAIN = {'trunk', 'primary', 'secondary', 'tertiary', 'trunk_link', 'primary_link', 'secondary_link', 'tertiary_link'}
W = {}
for f in ('n', 's'):
    for e in json.load(open(f'{WORK}/osm/city-roads-{f}.json'))['elements']:
        if e['tags'].get('highway') in WIDE and e['tags'].get('covered') != 'yes' and len(e['geometry']) > 1: W[e['id']] = e
def wide(e): t = e['tags']; return e.get('wide') or WIDE[t['highway']] * (.62 if t.get('oneway') == 'yes' and t['highway'] in MAIN and 'link' not in t['highway'] else 1) # one half of a divided road
correct_streets(); RAW = [[e['id'], e['tags']['highway'], e['tags'].get('name', ''), round(wide(e), 2), 1 if e['tags'].get('oneway') in ('yes', '1', '-1') or e['tags'].get('junction') == 'roundabout' else 0, [round(v, 2) for c in e['geometry'] for v in P((c['lon'], c['lat']), 'osm')], 1 if 'wide' in e else 0] for e in W.values()] # for the editor
up = []; measured = []
for f in layer('roads'):
    p = f['properties']; l = line(f)
    if p['kind'] == 'apron' or l.length < 2: continue
    wl, wr = p.get('width_left_m') or p.get('width_m', 6) / 2, p.get('width_right_m') or p.get('width_m', 6) / 2
    up.append((l, wl, wr, p)); h = p.get('line_heights_m')
    if h and len(h) == len(l.coords): measured.append((l, h))
UP = unary_union([l.buffer(a, single_sided=True, join_style='mitre', mitre_limit=2).union(l.buffer(-b, single_sided=True, join_style='mitre', mitre_limit=2)).buffer(.05) for l, a, b, p in up]).buffer(0)
upT = STRtree([u[0] for u in up])
def onto_measured(xy, d): # a two-way street of OpenStreetMap that lies on a measured one is moved onto its middle
    p = Point(xy); best = None
    for i in upT.query(p.buffer(16)):
        l, a, b, _ = up[i]; r = p.distance(l)
        if r < max(7, (a + b) / 2 + 1): s = l.project(p); q, q2 = l.interpolate(max(0, s - 1)), l.interpolate(min(l.length, s + 1)); v = np.array([q2.x - q.x, q2.y - q.y]); v = v / (np.hypot(*v) + 1e-9); 
        else: continue
        if abs(v @ d) > .85 and (best is None or r < best[0]): m = l.interpolate(s); k = (a - b) / 2; sgn = 1; best = (r, (m.x - v[1] * k, m.y + v[0] * k), a + b)
    return best
nodes = {}; ways = []
def node(c): return nodes.setdefault((round(c['lat'], 7), round(c['lon'], 7)), len(nodes))
for e in W.values():
    t = e['tags']; g = [P((c['lon'], c['lat']), 'osm') for c in e['geometry']]; ids = [node(c) for c in e['geometry']]
    if t.get('oneway') == '-1': g.reverse(); ids.reverse()
    ways.append({'k': t['highway'], 'one': t.get('oneway') in ('yes', '1', '-1') or t.get('junction') == 'roundabout', 'w': wide(e), 'id': e['id'], 'n': t.get('name', ''), 'ids': ids, 'g': g})
# widths read with the tool Widths of the map editor: both edges at some places along a street. Between two places the width goes over evenly, and the street moves to the middle of its edges
READ = defaultdict(list); bend = defaultdict(list); n_read = 0
usual = {e['id']: wide(e) for e in W.values()}; asleep = 0
for q, g in cor('width', 'add'):
    if 'by' not in q and abs(q['width_m'] - usual.get(q['osm'], -9)) < .06: asleep += 1; continue # nobody read it, see real() in the map editor
    READ[str(q['osm'])].append([P(c) for c in g['coordinates']])
def beside_at(l, s): a, b = l.interpolate(max(0, s - .5)), l.interpolate(min(l.length, s + .5)); d = np.array([b.x - a.x, b.y - a.y]); d /= np.hypot(*d) + 1e-9; return np.array([-d[1], d[0]])
for w in ways:
    l = LineString(w['g']); r = []
    for a, b in READ.pop(str(w['id']), []):
        m = np.mean([a, b], 0); s = l.project(Point(m)); q = l.interpolate(s); d = math.dist(a, b); far = math.dist(m, (q.x, q.y))
        if far > 12 or not 2 <= d <= 60: say('  a width that does not fit its street:', w['id'], round(d, 1), 'm wide,', round(far, 1), 'm beside it'); continue
        r.append((s, float((m - (q.x, q.y)) @ beside_at(l, s)), d))
    if not r: continue
    r.sort(); S_, O_, D_ = map(np.array, zip(*r)); n_read += len(r); at_ = [l.project(Point(c)) for c in w['g']]
    if w['g'][0] == w['g'][-1]: at_[-1] = l.length
    v = list(zip(at_, w['ids'], w['g']))
    for k, s in enumerate(S_): # a corner where it was read, so that the width changes there and not elsewhere
        if min(abs(s - a) for a in at_) > 1: q = l.interpolate(s); n = nodes[('read', w['id'], k)] = len(nodes); v.append((s, n, (q.x, q.y)))
    v.sort(key=lambda t: t[0]); w['ids'], w['g'] = [t[1] for t in v], [t[2] for t in v]; w['prof'] = (S_ / l.length, D_); w['w'] = float(np.interp(np.linspace(0, 1, 50), *w['prof']).mean())
    for s, n, _ in v: bend[n].append((beside_at(l, s), np.interp(s, S_, O_)))
for n in READ: say('  widths for a street that is gone:', n)
move = {}
for n, c in bend.items(): d = np.linalg.lstsq(np.array([a for a, _ in c]), np.array([b for _, b in c]), rcond=.35)[0]; move[n] = d * min(1, 8 / (np.hypot(*d) + 1e-9)) # where two such streets meet, the place that suits both
for w in ways: w['g'] = [(c[0] + move[n][0], c[1] + move[n][1]) if n in move else c for n, c in zip(w['ids'], w['g'])]
ends = defaultdict(list)
for w in ways:
    if 'prof' in w: ends[w['ids'][0]].append((w['k'], w['n'], w['prof'][1][0])); ends[w['ids'][-1]].append((w['k'], w['n'], w['prof'][1][-1]))
same, kind = defaultdict(list), defaultdict(list)
for w in ways:
    if 'prof' in w: same[w['k'], w['n'], w['one']].append(w['w']); kind[w['k'], w['one']].append(w['w'])
learnt = {k: round(float(np.median(v)), 2) for k, v in kind.items() if len(v) >= 5}; spread = Counter()
for w in ways: # nobody read this one: like the same street elsewhere, else like others of its kind
    if 'prof' in w: continue
    if w['n'] and (w['k'], w['n'], w['one']) in same: w['w'] = float(np.median(same[w['k'], w['n'], w['one']])); spread['same street'] += 1
    elif (w['k'], w['one']) in learnt and 'wide' not in W[w['id']]: w['w'] = learnt[w['k'], w['one']]; spread['same kind'] += 1
if asleep: say('readings that nobody read, left out', asleep)
if learnt or spread: say('widths learnt', learnt, dict(spread))
for w in ways: # pieces too short to be asked for take the width of their neighbours
    if 'prof' not in w and LineString(w['g']).length < 25: q = [d for n in (w['ids'][0], w['ids'][-1]) for k, m, d in ends[n] if (k, m) == (w['k'], w['n'])]; w['w'] = float(np.mean(q)) if q else w['w']
if n_read: say('widths read from the picture', n_read, 'on streets', sum('prof' in w for w in ways), 'moved sideways: median', round(float(np.median([abs(o) for c in bend.values() for _, o in c])), 2), 'm')
def width_on(w, l, q): return float(np.interp(l.project(Point(q), normalized=True), *w['prof']))
def local(w, g): return w['w2'] if 'prof' not in w or w['w2'] != w['w'] else float(np.mean([width_on(w, LineString(w['g']), LineString(g).interpolate(t, True).coords[0]) for t in np.linspace(.05, .95, 9)]))

for w in ways: # more corners where a street lies on a recorded one, so that it follows it
    if w['one']: continue
    g, ids = [w['g'][0]], [w['ids'][0]]
    for a, b, n in zip(w['g'], w['g'][1:], w['ids'][1:]):
        far_ = math.dist(a, b); m = int(far_ // 10); d = np.array([b[0] - a[0], b[1] - a[1]]) / (far_ + 1e-9)
        for t in range(1, m + 1):
            q = (a[0] + (b[0] - a[0]) * t / (m + 1), a[1] + (b[1] - a[1]) * t / (m + 1))
            if onto_measured(q, d): k = nodes[('more', w['id'], len(g), t)] = len(nodes); g.append(q); ids.append(k)
        g.append(b); ids.append(n)
    w['g'], w['ids'] = g, ids
place = {}; wide_at = {}
for w in ways:
    for i, (n, c) in enumerate(zip(w['ids'], w['g'])):
        a, b = w['g'][max(0, i - 1)], w['g'][min(len(w['g']) - 1, i + 1)]; d = np.array([b[0] - a[0], b[1] - a[1]]); d = d / (np.hypot(*d) + 1e-9); m = None if w['one'] else onto_measured(c, d)
        if m: place.setdefault(n, []).append(m[1]); wide_at[(id(w), i)] = m[2]
        elif w['one']: place.setdefault(n, []).append(c)
        else: place.setdefault(n, place.get(n, []))
for w in ways: w['g'] = [tuple(np.mean(place[n], 0)) if place.get(n) else c for n, c in zip(w['ids'], w['g'])]; q = [wide_at[(id(w), i)] for i in range(len(w['g'])) if (id(w), i) in wide_at]; w['w2'] = float(np.median(q)) if len(q) > len(w['g']) / 2 else w['w']
shapely.prepare(UP)
def curve(g): # a road bends, it has no kinks: a soft curve through all its corners (Catmull-Rom). Sharp turns of more than 60 degrees stay. Gives the points and where the old corners are in them
    g = [np.array(c, float) for c in g]; n = len(g); out, at_ = [tuple(g[0])], [0]; shut = n > 3 and math.dist(g[0], g[-1]) < .01
    turn = lambda a, b, c: math.degrees(math.acos(np.clip((b - a) @ (c - b) / (math.dist(a, b) * math.dist(b, c) + 1e-9), -1, 1)))
    def way(i): # which way the curve runs at corner i
        a, b, c = g[i - 1] if i else g[-2] if shut else None, g[i], g[i + 1] if i < n - 1 else g[1] if shut else None
        if a is None or c is None or not 3 < turn(a, b, c) < 60: return None
        d = (b - a) / (math.dist(a, b) + 1e-9) / (math.dist(a, b) + 1e-9) + (c - b) / (math.dist(b, c) + 1e-9) / (math.dist(b, c) + 1e-9); return d / (np.hypot(*d) + 1e-9)
    for i in range(n - 1):
        a, b = g[i], g[i + 1]; L = math.dist(a, b); u, v = way(i), way(i + 1)
        if L > 2 and (u is not None or v is not None):
            e = (b - a) / L; u = e if u is None else u; v = e if v is None else v; m = min(L, 40); pts_ = []
            for t in np.linspace(0, 1, max(2, int(L / 2.5)) + 1)[1:-1]: pts_.append((2 * t ** 3 - 3 * t ** 2 + 1) * a + (t ** 3 - 2 * t ** 2 + t) * m * u + (3 * t ** 2 - 2 * t ** 3) * b + (t ** 3 - t ** 2) * m * v)
            off_ = max((abs((p - a)[0] * e[1] - (p - a)[1] * e[0]) for p in pts_), default=0); k = min(1, 1.5 / (off_ + 1e-9)) # never more than 1.5 m beside the map
            out += [tuple(a + (p - a) @ e * e + ((p - a) - (p - a) @ e * e) * k) for p in pts_]
        out.append(tuple(b)); at_.append(len(out) - 1)
    return out, at_
for w in ways: w['c'], w['at'] = curve(w['g'])
# how wide is a street that nobody recorded? tested in method/20: the nearest recorded piece of the same street is off by 1.6 m, the middle of its kind by 2.5 m
CL = [LineString(w['c']) for w in ways]; CT = STRtree(CL)
def ahead(l, s): a, b = l.interpolate(max(0, s - 1)), l.interpolate(min(l.length, s + 1)); d = np.array([b.x - a.x, b.y - a.y]); return d / (np.hypot(*d) + 1e-9)
def room(l, own=None): # metres between the houses, and how far away the other half of a divided road is
    gap, pair = [], []
    for s in np.arange(min(3, l.length / 2), max(4, l.length - 2), 8):
        q = l.interpolate(s); d = ahead(l, s); n = np.array([-d[1], d[0]]); tot = 0; best = np.nan
        for v in (n, -n):
            r = LineString([(q.x, q.y), (q.x + v[0] * 30, q.y + v[1] * 30)]); h = [r.intersection(HOUSE.geometries[k]).distance(q) for k in HOUSE.query(r, predicate='intersects')]; tot += min(h) if h else np.nan
            if own is None: continue
            r = LineString([(q.x + v[0] * 2, q.y + v[1] * 2), (q.x + v[0] * 26, q.y + v[1] * 26)])
            for k in CT.query(r, predicate='intersects'):
                if k == own or not ways[k]['one'] or ways[k]['k'] not in MAIN: continue
                x = r.intersection(CL[k]); x = x if x.geom_type == 'Point' else x.centroid
                if ahead(CL[k], CL[k].project(x)) @ d < -.85: best = np.nanmin([best, x.distance(q)])
        gap.append(tot); pair.append(best)
    gap = [v for v in gap if v == v]; two = [v for v in pair if v == v]; return float(np.percentile(gap, 25)) if len(gap) > 1 else None, float(np.median(two)) if len(two) > len(pair) / 2 else None
for i, w in enumerate(ways): w['room'], w['apart'] = room(CL[i], i if w['one'] and w['k'] in MAIN else None)
belongs = {}; rec = defaultdict(list); kinds_ = defaultdict(list); street = lambda w: w['n'] or w['id']
sort_ = lambda w: (w['k'], 'half' if w['apart'] else 'one' if w['one'] else 'two')
for l, a, b, p in up: # which street is it?
    if l.length < 8: continue
    v = Counter()
    for t in np.linspace(.1, .9, 7):
        q = l.interpolate(t, normalized=True); d = ahead(l, l.project(q))
        for k in CT.query(q.buffer(10)):
            e = CL[k].distance(q)
            if e < 10 and abs(ahead(CL[k], CL[k].project(q)) @ d) > .85: v[k] += 10 - e
    if v: w = ways[v.most_common(1)[0][0]]; rec[street(w)].append((l, a + b)); kinds_[sort_(w)].append(a + b); belongs[id(l)] = w
usual_ = {k: float(np.median(v)) for k, v in kinds_.items() if len(v) >= 5}; how = Counter()
for i, w in enumerate(ways):
    if 'prof' in w or 'wide' in W[w['id']] or 'link' in w['k']: how['read by hand or a link'] += 1; continue
    near_ = min(rec.get(street(w), []), key=lambda r: r[0].distance(CL[i]), default=None)
    if near_ and near_[0].distance(CL[i]) < 1500: t = near_[1]; how['same street'] += 1
    elif W[w['id']]['tags'].get('service') in ('driveway', 'parking_aisle', 'alley'): t = w['w']; how['driveway, alley'] += 1
    elif sort_(w) in usual_: t = usual_[sort_(w)]; how['its kind'] += 1
    else: t = w['w'] + (w['apart'] or 0); how['table'] += 1
    if w['apart']: t = float(np.clip(t - w['apart'], 5.5, 10.5)) # the record is as wide as both halves together
    if w['room'] and t > w['room'] * .95: t = max(3., w['room'] * .95); how['made narrower, houses'] += 1
    if w['w2'] == w['w']: w['w2'] = t
    w['w'] = t
say('widths', dict(how), {' '.join(k): round(v, 1) for k, v in usual_.items()})
# the roads themselves: tools/roads.py
import roads; roads.DIVIDER = V_['divider_width']; roads.WIDENS = 2 * V_['divider_widens']
for w in ways: w['ring'] = W[w['id']]['tags'].get('junction') == 'roundabout'
seen_ = [([P(c) for c in f['geometry']['coordinates']], f['properties'].get('width_m') or .5, f['properties']) for f in layer('crossings-and-dividers') if f['properties']['kind'].startswith('divider') and f['geometry']['type'] == 'LineString']
ROAD, ROADMAIN, marks, STREET, DIV = roads.build(ways, [(list(l.coords), a, b, {k: p.get(k) for k in ('id', 'kind', 'basis_width')}) for l, a, b, p in up], say, seen_)
ROAD = ROAD.intersection(AREA.buffer(60)).simplify(.03); ROADMAIN = ROADMAIN.intersection(ROAD).buffer(0); shapely.prepare(ROAD)
marks = [q for q in marks if X0 < q[0] < X1 and Y0 < q[1] < Y1]
if os.environ.get('ROADS'): open(os.environ['ROADS'], 'wb').write(shapely.to_wkb(ROAD)); json.dump(marks, open(os.environ['ROADS'] + '.json', 'w')); sys.exit() # only to try the roads
# kerbs: a stone of 0.2 m outside the edge of the big streets, round the corners too. Nothing else may stand on street or kerb
KERB = V_['kerb_width']; one_ = unary_union([t['road'] for t in STREET]); arcs = [p for p in polys(ROAD.difference(one_.buffer(.03))) if p.distance(ROADMAIN) < .3]; zone = unary_union([ROADMAIN] + arcs).buffer(.35)
kerbs = []
for p in polys(ROAD.intersection(AREA)):
    p = shapely.geometry.polygon.orient(p, 1) # the street is on the left
    for r in (p.exterior, *p.interiors):
        c = np.asarray(r.coords); s_ = shapely.linestrings(np.stack([c[:-1], c[1:]], 1)); m = shapely.get_coordinates(shapely.line_interpolate_point(s_, .5, normalized=True)); ok = shapely.contains_xy(zone, m[:, 0], m[:, 1]) & (abs(m[:, 0] - (X0 + X1) / 2) < (X1 - X0) / 2 - 1) & (abs(m[:, 1] - (Y0 + Y1) / 2) < (Y1 - Y0) / 2 - 1)
        kerbs += [LineString(c[a:b + 1]) for a, b in roads.runs(ok)]
kerbs = [k.simplify(.03) for k in kerbs if k.length > 3]; KS = unary_union([k.buffer(KERB, cap_style='flat', join_style='mitre') for k in kerbs]).difference(ROAD); KR = unary_union([ROAD, KS]).buffer(.01); shapely.prepare(KR); KP = tiles(KR); KT_ = STRtree(KP)
def deep_(o): return round(max(Point(c).distance(KRB[KRT.nearest(Point(c))]) for g in polys(o) or [o] if g.geom_type == 'Polygon' for c in g.simplify(.2).exterior.coords), 1) # metres that it reaches into the street
TREE = max(least('tree', 'road') or 0, least('tree', 'kerb') or 0); HOUSE = max(least('house', 'road') or 0, .05) # from data/rules.json
def pieces(l, m=36.): # a long line in pieces, so that each lies in the square of the map in which it is drawn
    n = int(l.length / m) + 1; return [l] if l.length < m * 1.2 else [q for i in range(n) for q in [substring(l, i * m, min(l.length, (i + 1) * m))] if q.length > .05]
def on_kerb(p): i = KT_.query(p, predicate='intersects'); return p.intersection(unary_union([KP[q] for q in i])) if len(i) else Polygon()
def out_of(x, y, r): # the nearest place that is r metres away from street and kerb
    q = Point(x, y)
    for _ in range(4):
        d = q.distance(KR); d = -q.distance(KR.boundary) if d == 0 else d
        if d >= r - .02: break
        e = KRB[KRT.nearest(q)]; e = e.interpolate(e.project(q)); v = np.array([q.x - e.x, q.y - e.y]) * (1 if d > 0 else -1); v /= np.hypot(*v) + 1e-9; q = Point(e.x + v[0] * r, e.y + v[1] * r)
    return q.x, q.y
# houses keep away from the kerb of a main road (data/rules.json, house-kerb): what stands nearer is cut off at the front. Too little left: the house goes. Both are listed for the editor
FRONT = (least('house', 'kerb') or 0) + KERB; KL = [q for k in kerbs for q in pieces(k)]; KLT = STRtree(KL); told_ = Counter()
def set_back(g, seen, whole=None):
    i = KLT.query(g, predicate='dwithin', distance=FRONT - .02)
    if not len(i) or FRONT < .5: return g
    K = unary_union([KL[q] for q in i]); r = g.minimum_rotated_rectangle; best = None; was = g.distance(K) - KERB
    if g.area / max(r.area, 1) > .9: # a house with four corners keeps four corners: one wall moves back, at a corner two
        c = np.array(r.exterior.coords)[:4]; u, v = c[1] - c[0], c[3] - c[0]; S_ = [np.hypot(*u), np.hypot(*v)] * 2; made = lambda a: Polygon([c[0] + u * a[3] / S_[0] + v * a[0] / S_[1], c[1] - u * a[1] / S_[0] + v * a[0] / S_[1], c[2] - u * a[1] / S_[0] - v * a[2] / S_[1], c[3] + u * a[3] / S_[0] - v * a[2] / S_[1]])
        deep = [S_[1], S_[0], S_[1], S_[0]] # wall 0 moves along v, 1 along u, ...
        def cut(k, a): # so far must wall k move, if the others have moved by a
            hi = deep[k] - a[(k + 2) % 4] - 3.
            if hi <= 0: return None
            t = list(a); t[k] = hi
            if made(t).distance(K) < FRONT: return None
            lo = 0.
            for _ in range(7): mid = (lo + hi) / 2; t[k] = mid; lo, hi = (lo, mid) if made(t).distance(K) >= FRONT else (mid, hi)
            t[k] = hi; return t
        all_ = [t for k in range(4) for t in [cut(k, [0, 0, 0, 0])] if t]
        if not all_ or max(made(t).area for t in all_) < .7 * r.area:
            for k in range(4):
                for x in np.linspace(.12, .8, 6) * deep[k]: a = [0, 0, 0, 0]; a[k] = x; all_ += [t for j in ((k + 1) % 4, (k + 3) % 4) for t in [cut(j, a)] if t]
        if all_: best = made(max(all_, key=lambda t: made(t).area)); best = best if best.intersection(g).area > .85 * best.area and best.within(g.buffer(.3)) else None
    if best is None: best = max(polys(g.difference(K.buffer(FRONT + .12, quad_segs=3)).simplify(.12)), key=lambda q: q.area, default=None)
    if best is not None: b = np.array(best.minimum_rotated_rectangle.exterior.coords); best = Polygon(best.exterior) if best.area >= 20 and min(math.dist(b[0], b[1]), math.dist(b[1], b[2])) >= 3 and best.distance(K) > FRONT - .1 else None
    told_['cut' if best is not None else 'gone', 'recorded' if seen else 'from pictures'] += 1; m = nearest_points(g, K)[0]
    clashes('house', m.x, m.y, area=round(g.area, 1), lost=round(g.area - (best.area if best is not None else 0), 1), deep=round(FRONT - KERB - was, 1), seen=seen, left=int(best is not None), near=round(max(0, was), 1), p=[round(v, 1) for c in g.exterior.coords[:-1] for v in c]); return best
KRB = sides(KR); KRT = STRtree(KRB); say('kerbs', len(kerbs), 'km', round(sum(k.length for k in kerbs) / 1000, 1))
WT_ = STRtree(CL); said = {(str(q.get('osm')), q.get('what')): q['action'] for q, _ in cor('conflict')}
clash = [] # what stood in the way and was taken away or cut. The editor lists it, a person decides
def clashes(kind, x, y, **q): w = ways[int(WT_.nearest(Point(x, y)))]; clash.append({'osm': w['id'], 'name': w['n'], 'id': f'{kind}{x:.0f},{y:.0f}', 'kind': kind, 'x': round(x, 2), 'y': round(y, 2), **q})
say('streets', len(ways), 'km', round(sum(LineString(w['g']).length for w in ways) / 1000, 1), 'measured km', round(sum(u[0].length for u in up) / 1000, 1), 'surface ha', round(ROAD.area / 1e4, 1))

# ================= the ground: heights on a grid of 4 m
gx, gy = np.arange(X0, X1 + 1, GR), np.arange(Y0, Y1 + 1, GR); GX, GY = np.meshgrid(gx, gy)
with rasterio.open(f'{WORK}/terrain/gem15_dtm_0.tif') as d: C = d.read(1).astype(float); tr = d.transform; hole = ~np.isfinite(C); C = C[tuple(ni.distance_transform_edt(hole, return_distances=False, return_indices=True))]; crs = d.crs
C = np.where(hole, ni.gaussian_filter(C, 2), C) # the few gaps: filled from around them
def sample(a, x, y): e, n = warp('EPSG:4326', crs, ((x - SH['gps'][0]) / MX + LO).ravel(), ((y - SH['gps'][1]) / MY + LA).ravel()); return ni.map_coordinates(a, [(np.array(n) - tr.f) / tr.e - .5, (np.array(e) - tr.c) / tr.a - .5], order=1, mode='nearest').reshape(np.shape(x))
base = ni.gaussian_filter(sample(C, GX, GY), 5) # 20 m: takes the steps of the 15 m squares away and keeps the hills. Smoothing and the 90 m below were chosen on parts of the measured road that were left out
mp = np.array([(q.x, q.y, np.interp(s, S, h)) for l, h in measured for S in [[l.project(Point(c)) for c in l.coords]] for s in np.arange(0, l.length, 4) for q in [l.interpolate(s)]]); mp = np.array(list(mp) + [(*P(g['coordinates']), q['height_m'] - SEA) for q, g in cor('height', 'add')]); mp = mp[(mp[:, 0] > X0) & (mp[:, 0] < X1) & (mp[:, 1] > Y0) & (mp[:, 1] < Y1)]
at = lambda F, x, y: ni.map_coordinates(F, [(np.asarray(y) - Y0) / GR, (np.asarray(x) - X0) / GR], order=1, mode='nearest')
off = np.median(at(base, mp[:, 0], mp[:, 1]) - mp[:, 2]); base -= off; say('height 0 lies', round(float(off), 2), 'm above the sea'); res = mp[:, 2] - at(base, mp[:, 0], mp[:, 1]); T = cKDTree(mp[:, :2]); G = np.c_[GX.ravel(), GY.ravel()]
dd, ii = T.query(G, k=24); w_ = 1 / (dd ** 2 + 60); R = (w_ * res[ii]).sum(1) / w_.sum(1); H = base + (R * np.exp(-(np.maximum(0, dd[:, 0] - 10) / 90) ** 2)).reshape(GX.shape)
# all streets together get one height for each place: near the ground, soft along the way, the same where they meet
cl = [t['line'] for t in STREET]; NP = {}; XY = []; wide_ = []; links = []; bends = []
def put_(q, half, key=None):
    if key is not None and key in NP: k = NP[key]; wide_[k] = max(wide_[k], half); return k
    XY.append(q); wide_.append(half); k = len(XY) - 1
    if key is not None: NP[key] = k
    return k
def chain(c, half, keys, most):
    ks = []
    for i, q in enumerate(c):
        if i:
            m = max(1, math.ceil(math.dist(c[i - 1], q) / 2.5))
            for t in range(1, m): ks.append(put_((c[i - 1][0] + (q[0] - c[i - 1][0]) * t / m, c[i - 1][1] + (q[1] - c[i - 1][1]) * t / m), half))
        ks.append(put_(q, half, keys.get(i)))
    links.extend((a, b, most) for a, b in zip(ks, ks[1:]) if a != b); bends.extend((a, b, c_) for a, b, c_ in zip(ks, ks[1:], ks[2:]) if len({a, b, c_}) == 3)
for t in STREET: # the very curves the asphalt was made of; a street that ends on another one shares its height there
    ks = []
    for q, h in zip(t['c'], t['w'] / 2): ks.append(put_(tuple(q), h))
    most = .12 if t['main'] else .17; links.extend((a, b, most) for a, b in zip(ks, ks[1:])); bends.extend(zip(ks, ks[1:], ks[2:])); t['ks'] = ks
XT = cKDTree(np.array(XY)); share = [(a, b) for t in STREET for a in (t['ks'][0], t['ks'][-1]) for b in XT.query_ball_point(XY[a], 2.2) if b != a and b not in t['ks'][:3] + t['ks'][-3:]]; links.extend((a, b, .02) for a, b in share)
XY = np.array(XY); wide_ = np.array(wide_); ia, ib, most_ = map(np.array, zip(*links)); most_ = most_.astype(float); dl = np.maximum(.3, np.hypot(*(XY[ia] - XY[ib]).T)); dd, ii = cKDTree(XY).query(G, k=6)
def lay(H, z, near): # the ground beside the streets goes over into the height of the streets
    w_ = 1 / (dd ** 2 + near); hr = (w_ * z[ii]).sum(1) / w_.sum(1); k = np.clip(1 - (dd[:, 0] - wide_[ii[:, 0]] - 3) / 14, 0, 1); k = k * k * (3 - 2 * k); return ni.gaussian_filter((H.ravel() * (1 - k) + hr * k).reshape(H.shape), .7)
for _ in range(3): H = lay(H, at(H, XY[:, 0], XY[:, 1]), 4) # level from side to side, streets beside each other too
h0 = at(H, XY[:, 0], XY[:, 1]); known = shapely.contains_xy(UP, XY[:, 0], XY[:, 1])
u, v, q_ = np.array(bends).T; d1, d2 = np.maximum(.3, np.hypot(*(XY[v] - XY[u]).T)), np.maximum(.3, np.hypot(*(XY[q_] - XY[v]).T)); n_, m_ = len(XY), len(u); r_ = np.arange(m_)
B2 = sparse.csr_matrix((np.r_[2.5 / d1, -2.5 / d1 - 2.5 / d2, 2.5 / d2], (np.r_[r_, r_, r_], np.r_[u, v, q_])), shape=(m_, n_)); trust = np.where(known, 12., 1.)
Z = splu((sparse.diags(trust) + 40 * B2.T @ B2).tocsc()).solve(trust * h0); deg_ = np.maximum(1, np.bincount(np.r_[ia, ib], minlength=n_))
for _ in range(6000): # no street is steeper than 12 % (big ones) or 17 %: the hill is cut and filled
    d = Z[ib] - Z[ia]; x = np.sign(d) * np.maximum(0, abs(d) - most_ * dl) * .5
    if abs(x).max() < .004: break
    Z += (np.bincount(ia, x, n_) - np.bincount(ib, x, n_)) / deg_
say('road heights', n_, 'places; moved from the ground: median', round(float(np.median(abs(Z - h0))), 2), 'p99', round(float(np.percentile(abs(Z - h0), 99)), 2), 'm; steepest', round(float((abs(Z[ib] - Z[ia]) / dl).max() * 100), 1), '%')
H = lay(H, Z, 4)
rest = abs(at(H, XY[:, 0], XY[:, 1]) - Z); o_ = np.argsort(-rest)[:400]; far_ = []
for q in o_: far_ += [q] if all(math.dist(XY[q], XY[p]) > 60 for p in far_) else []
say('ground against the planned road heights: median', round(float(np.median(rest)), 3), 'p99', round(float(np.percentile(rest, 99)), 2), 'm; worst places', [(round(float(rest[q]), 1), *map(round, XY[q].tolist())) for q in far_[:6]])
err = at(H, mp[:, 0], mp[:, 1]) - mp[:, 2]; say('ground', H.shape, 'from', round(H.min(), 1), 'to', round(H.max(), 1), 'm; against the measured road: median', round(float(np.median(abs(err))), 2), 'p95', round(float(np.percentile(abs(err), 95)), 2))
sl = [abs(np.diff(at(H, *np.array([l.interpolate(s).coords[0] for s in np.arange(0, l.length, 8)]).T))) / 8 for l in cl if l.length > 16]; sl = np.concatenate(sl); say('slope along streets: median %.1f%%, p99 %.1f%%, most %.1f%%' % tuple(100 * np.percentile(sl, [50, 99, 100])))
np.round(H * 100).astype('<i2').tofile((os.environ.get('GROUND') or OUT) + '/heights.bin')
if os.environ.get('GROUND'): sys.exit() # only to try the ground

# ================= buildings
RP = tiles(ROAD); RT = STRtree(RP); B = []; near_road = lambda p, r: unary_union([RP[i] for i in RT.query(p.buffer(r + 1), predicate='intersects')]).buffer(r)
for f in layer('buildings'):
    p = Polygon([P(c) for c in f['geometry']['coordinates'][0]]).buffer(0); q = f['properties']; o = on_kerb(p)
    if o.area > 1: m = o.representative_point(); clashes('house', m.x, m.y, area=round(p.area, 1), lost=round(o.area, 1), deep=deep_(o), seen=1, left=int(o.area < .55 * p.area), p=[round(v, 1) for c in p.exterior.coords[:-1] for v in c])
    for g in polys(p.difference(near_road(p, max(.4, HOUSE)))):
        if g.area > 5: B.append([g.simplify(.15), max(2.6, q.get('height_m') or 4), 1])
B = [b for b in B if not any(b[0].distance(Point(P(g['coordinates']))) < .5 for q, g in GONE['building'])]
for q, g in cor('building', 'add'): B += [[g_, max(2.6, float(q.get('height_m') or 6)), 1] for g_ in polys(Polygon([P(c) for c in g['coordinates'][0]]).buffer(0))]
higher = [(Point(P(g['coordinates'])), float(q['height_m'])) for q, g in cor('building', 'change')]
UB = [b[0].buffer(.4) for b in B]; UBT = STRtree(UB)
def clear(g): # simplifying an outline can push it over the edge again, and a house round a yard has a street in it: cut once more, without simplifying
    for _ in range(3):
        o = on_kerb(g)
        if o.area < .02: return g
        g = max(polys(g.difference(o.buffer(.15, join_style='mitre'))), key=lambda q: q.area, default=None)
        if g is None: return None
        g = Polygon(g.exterior)
    return None if on_kerb(g).area > .3 else g
B = [[d, b[1], b[2]] for b in B for c in [clear(b[0])] if c is not None and c.area > 5 for d in [set_back(c, 1)] if d is not None]
UB = [b[0].buffer(.4) for b in B]; UBT = STRtree(UB)
lost = 0
for p, h in raw:
    if p.is_empty or not AREA.contains(p) or any(p.distance(Point(P(g['coordinates']))) < .5 for q, g in GONE['building']): continue
    a0 = p.area; r = p.minimum_rotated_rectangle
    if p.area / max(r.area, 1) > .8: p = r
    else: p = p.simplify(.7)
    way_ = on_kerb(p); whole = p
    if len(RT.query(p, predicate='dwithin', distance=max(.5, HOUSE))): p = p.difference(near_road(p, max(.5, HOUSE)))
    o = UBT.query(p, predicate='intersects')
    if len(o): p = p.difference(unary_union([UB[i] for i in o]))
    g = max(polys(p), key=lambda g: g.area, default=None)
    stays = not (g is None or g.area < 14 or g.area < .45 * a0)
    if way_.area > 1 and (stays or not len(o)): m = way_.representative_point(); clashes('house', m.x, m.y, area=round(whole.area, 1), lost=round(way_.area, 1), deep=deep_(way_), seen=0, left=int(stays), p=[round(v, 1) for c in whole.exterior.coords[:-1] for v in c])
    if not stays: lost += 1; continue
    g = g.simplify(.3); g = clear(Polygon(g.exterior))
    if g is None or g.area < 12: lost += 1; continue
    g = set_back(g, 0)
    if g is None: lost += 1; continue
    if not h: h = float(np.clip(rng.gamma(4, 1.0) + 2.8 + min(g.area, 600) / 90, 3, 22))
    B.append([g, float(h), 0])
for q, h in higher:
    for b in B:
        if b[0].distance(q) < .3: b[1] = h
say('houses nearer to the kerb of a main road than', FRONT - KERB, 'm', dict(told_))
say('buildings', len(B), 'of them measured by Mangalore OSS', sum(b[2] for b in B), 'left out', lost)
MS, RS = sides(ROADMAIN), sides(ROAD); mainT, anyT = STRtree(MS), STRtree(RS); kinds = Counter(); rows = defaultdict(list)
KIT = {'bungalow-orange': (9.5, 3.99, 6.02), 'bungalow-yellow': (8.79, 2.97, 5.72), 'house-teal': (7.32, 5.03, 9.78), 'tower-lilac': (6.89, 3.73, 10.91), 'house-blue': (7.76, 5.46, 8.15), 'flats-yellow': (7.67, 4.9, 11.08), 'flats-red': (11.31, 5.17, 11.31), 'flats-blue': (7.2, 4.6, 10.41), 'flats-orange': (8.89, 5.68, 12.85), 'hotel-white': (13.57, 14.6, 18.04), 'bakery': (6.69, 4.69, 4.78), 'hospital': (16.83, 13.68, 14.31), 'hotel-sand': (10.44, 10.43, 15.71), 'bank': (16.11, 16.77, 16.11), 'hotel-yellow': (7.97, 7.95, 11.98), 'restaurant': (8.02, 6.02, 6.42), 'supermarket': (30.56, 9.15, 11.33), 'gym': (15.29, 8.62, 10.92), 'police-station': (10.87, 5.5, 9.14), 'tower-red': (7.89, 4.27, 12.48), 'hotel-red': (7.26, 7.25, 10.93), 'tower-green': (7.51, 4.06, 11.88), 'tower-purple': (8.83, 4.78, 13.97), 'house-dark': (6.16, 4.23, 8.23), 'house-pale': (7.54, 5.17, 10.07), 'house-green': (7.37, 5.06, 9.85), 'house-yellow': (8.99, 6.17, 12.01),
    'k-small-a': (8, 8, 7.6), 'k-small-b': (8, 8, 13), 'k-small-c': (8, 8, 14), 'k-small-d': (8, 8, 8), 'k-garage': (8, 8, 4.4)} # k-: Starter Kit City Builder, one tile is 8 m
used = Counter(); kit = []; fronts = []
def front(g): # the wall that looks at the nearest street: its number, how far, and whether it is a main street
    c = list(g.exterior.coords)[:-1]; best = (1e9, 0, 0)
    for T_, PP, m in ((mainT, MS, 1), (anyT, RS, 0)):
        i = T_.query(g, predicate='dwithin', distance=14)
        if len(i):
            e = shapely.multilinestrings([PP[q] for q in i]); s = [LineString([c[k], c[(k + 1) % len(c)]]) for k in range(len(c))]; d = shapely.distance(shapely.line_interpolate_point(s, .5, normalized=True), e)
            for k in range(len(c)):
                q = d[k] - .02 * min(s[k].length, 20) + (0 if s[k].length > 2.5 else 6)
                if q < best[0] - .01: best = (q, k, m)
        if best[0] < 12: break
    return best
PALE = len(['cream', 'peach', 'mint', 'sky', 'lemon', 'rose', 'lilac', 'white', 'sand', 'aqua', 'coral', 'teal'])
small = lambda g: g.minimum_rotated_rectangle
for g, h, m in B:
    g = shapely.geometry.polygon.orient(g, 1); d, k, main = front(g); c = list(g.exterior.coords)[:-1]; rect = len(c) == 4 and g.area / max(small(g).area, 1) > .93; near = d < 12
    a, b = np.array(c[k]), np.array(c[(k + 1) % len(c)]); wide = float(np.hypot(*(b - a))); deep = g.area / max(wide, .1); hit = None
    if rect and not m and near and main and d < 9: # a ready-made house where one fits
        fit = [(used[n] * .25 + abs(math.log(wide / w)) + abs(math.log(deep / q)) + .6 * abs(math.log(h / z)), n) for n, (w, q, z) in KIT.items() if abs(math.log(wide / w)) < .34 and abs(math.log(deep / q)) < .42 and abs(math.log(h / z)) < .5]
        if fit and min(fit)[0] < 3.2 and on_kerb(small(g)).area < .02 and not len(KLT.query(small(g), predicate='dwithin', distance=FRONT - .05)): hit = min(fit)[1]
    if hit:
        used[hit] += 1; w, q, z = KIT[hit]; mid = g.centroid; out = np.array([b[1] - a[1], a[0] - b[0]]) / wide; kit.append([hit, round(mid.x, 2), round(mid.y, 2), round(math.degrees(math.atan2(out[0], -out[1])), 1), round(wide / w, 3), round(deep / q, 3), round(float(np.clip(h / z, .8, 1.35)), 3)]); continue
    A = g.area
    if rect and A < 230 and h < 8.2: s = 'tile' if rng.random() < .72 else 'home'
    elif A > 420 and h < 8.5: s = 'shed'
    elif h > 13 and main and near: s = 'office' if rng.random() < .55 else 'flats'
    elif h > 10.5: s = 'flats'
    else: s = 'home'
    shop = int(near and d < 8 and (main or rng.random() < .16) and s != 'tile' and h > 3); kinds[s + ('+shop' if shop else '')] += 1
    mid = g.representative_point(); ch = (int((mid.x - X0) // CH), int((mid.y - Y0) // CH))
    if 0 <= ch[0] < NX and 0 <= ch[1] < NY: rows[ch].append([['tile', 'home', 'flats', 'office', 'shed'].index(s), int(rng.integers(PALE)), round(h * 10), k if near else -1, shop, *[int(round(v * 10)) for q in c for v in (q[0] - X0 - ch[0] * CH, q[1] - Y0 - ch[1] * CH)]])
say('kinds', dict(kinds), '| ready-made houses', len(kit), dict(used.most_common(6)))
ALLB = STRtree([b[0] for b in B]); BP = [b[0] for b in B]

# ================= footpaths, zebra crossings, lines on the road
mt = tiles(ROADMAIN); hold = unary_union([BP[i].buffer(.25) for i in set(ALLB.query(mt, predicate='dwithin', distance=4)[1])]).difference(KR.buffer(.5)) # right at the kerb the footpath has no gap
walked = [(line(f), f['properties'].get('width_m') or 1.5) for f in layer('footpaths') if f['properties']['kind'] in ('footpath', 'raised-walk')] # only footpaths that somebody saw: no record, no footpath
def outward(l, w): # a recorded footpath beside a street that got wider: moved out until it begins where the street ends
    s_ = np.linspace(0, l.length, max(3, int(l.length / 2) + 1)); c = shapely.get_coordinates(shapely.line_interpolate_point(l, s_)); d = c * 0
    for i, (x, y) in enumerate(c):
        q = Point(x, y); e = q.distance(ROAD); e = -q.distance(EDGE_[ET_.nearest(q)]) if e == 0 else e
        if -2.5 < e < w / 2 + 4: a = EDGE_[ET_.nearest(q)]; a = a.interpolate(a.project(q)); v = np.array([x - a.x, y - a.y]) * (1 if e > 0 else -1); d[i] = v / (np.hypot(*v) + 1e-9) * (w / 2 + .05 - e)
    return LineString(c + ni.gaussian_filter1d(d, 1, axis=0, mode='nearest')).simplify(.04)
def close_(f): # what is left between a footpath and the kerb belongs to the footpath
    n = tiles(f.buffer(.8)); i = sorted({int(b) for _, b in zip(*KT_.query(n, predicate='intersects'))}); g = unary_union([f, unary_union([KP[k] for k in i]).intersection(f.buffer(3))]); return g.buffer(.7, join_style='mitre').buffer(-.7, join_style='mitre')
EDGE_ = sides(ROAD); ET_ = STRtree(EDGE_); walked = [(outward(l, w), w) for l, w in walked]
off_ = [(l.interpolate(.5, True).distance(ROAD) - w / 2) for l, w in walked]; say('recorded footpaths', len(walked), 'km', round(sum(l.length for l, _ in walked) / 1000, 1), 'gap to the road: median', round(float(np.median(off_)), 2), 'p10, p90', np.percentile(off_, [10, 90]).round(2))
FP = unary_union([l.buffer(w / 2 + .1, cap_style='flat', join_style='mitre', mitre_limit=1.5) for l, w in walked]).buffer(.4, join_style='mitre').buffer(-.4, join_style='mitre').difference(hold).buffer(-.3).buffer(.3, join_style='mitre').intersection(AREA); FP = unary_union([FP, close_(FP)]); FP = unary_union([FP, FP.buffer(.6, join_style='mitre').intersection(KR.buffer(.6))]).difference(KR).difference(hold); foot = defaultdict(lambda: [[], []]); nt = 0
for p in polys(FP):
    if p.area < 4: continue
    x, y, X, Y = p.bounds; shapely.prepare(p); E_ = sides(p); ET = STRtree(E_)
    for i in range(int((x - X0) // 8), int((X - X0) // 8) + 1):
        for j in range(int((y - Y0) // 8), int((Y - Y0) // 8) + 1):
            cell = box(X0 + i * 8, Y0 + j * 8, X0 + i * 8 + 8, Y0 + j * 8 + 8)
            if not p.intersects(cell): continue
            for q in [cell] if p.contains(cell) else [g for g in shapely.get_parts(p.intersection(cell)) if g.geom_type == 'Polygon' and g.area > .003]: # the smallest piece too, or there is a hole at the kerb
                q = shapely.geometry.polygon.orient(q.simplify(.03).segmentize(4.01), 1); rings = [list(q.exterior.coords)[:-1]] + [list(r.coords)[:-1] for r in q.interiors]; v = np.array([c for r in rings for c in r]); t = earcut.triangulate_float64(v, np.cumsum([len(r) for r in rings]).astype('uint32')); ch = foot[(min(i // 16, NX - 1), min(j // 16, NY - 1))]; o = len(ch[0]) // 2 // 1; ox, oy = X0 + min(i // 16, NX - 1) * CH, Y0 + min(j // 16, NY - 1) * CH
                wall = [] # which sides are kerbs: those on the edge of the path, not those where it was cut into tiles
                n0 = 0
                for r in rings:
                    for a in range(len(r)): b = (a + 1) % len(r); m = Point((r[a][0] + r[b][0]) / 2, (r[a][1] + r[b][1]) / 2); (wall.append((n0 + a, n0 + b)) if len(ET.query(m, predicate='dwithin', distance=.06)) else None)
                    n0 += len(r)
                ch[0] += [int(round(k_ * 100)) for c in v for k_ in (c[0] - ox, c[1] - oy)]; ch[1].append([o, [int(k_) for k_ in t], [k_ for s in wall for k_ in s]]); nt += len(t) // 3
walk = [q for l, _ in walked for q in lines(l.intersection(FP.buffer(-.25))) if q.length > 12]; say('footpath ha', round(FP.area / 1e4, 2), 'triangles', nt, 'walking lines', len(walk), 'km', round(sum(l.length for l in walk) / 1000, 1))
zebra = [[round(v, 2) for c in (l.coords[0], l.coords[-1]) for v in c] + [f['properties'].get('width_m') or 3] for f in layer('crossings-and-dividers') if f['properties']['kind'] in ('zebra-crossing', 'raised-crossing') for l in [line(f)] if 4 < l.length < 30] + [[round(v, 2) for c in g['coordinates'] for v in P(c)] + [q.get('width_m') or 3] for q, g in cor('crossing', 'add')]

def across(z): # a recorded crossing goes from edge to edge of the street as it is now; a stripe every metre
    a, b = np.array(z[:2]), np.array(z[2:4]); long_ = np.hypot(*(b - a)); m, d = (a + b) / 2, (b - a) / max(long_, 1e-6); best = None
    for turn in (0, 6, -6, 12, -12, 18, -18, 25, -25, 32, -32, 40, -40, 48, -48): # where the street has got wider than the record a slanting one would lead along it: then it turns until the way over is short
        c_, s_ = math.cos(math.radians(turn)), math.sin(math.radians(turn)); u = np.array([d[0] * c_ - d[1] * s_, d[0] * s_ + d[1] * c_]); g = [q for q in lines(LineString([m - u * 24, m + u * 24]).intersection(ROAD)) if q.distance(Point(m)) < 2.5]
        if not g: continue
        c = min(g, key=lambda q: q.distance(Point(m))).coords; n = math.dist(c[0], c[-1])
        if turn == 0 and n < long_ * 1.25 + 1.5: best = (n, c, turn); break
        if best is None or n + .04 * abs(turn) < best[0] + .04 * abs(best[2]): best = (n, c, turn)
    if not best: return None
    n, c, turn = best; turned.append(turn); return [round(v, 2) for v in (*c[0], *c[-1])] + [z[4]] if 3.5 < n < 32 else None
turned = []
told = len(zebra); zebra = [z for z in map(across, zebra) if z]; same_ = []
for z in zebra: # the same crossing is in two lists
    if all(math.dist(((z[0] + z[2]) / 2, (z[1] + z[3]) / 2), ((q[0] + q[2]) / 2, (q[1] + q[3]) / 2)) > 6 for q in same_): same_.append(z)
zebra = same_; ZB = unary_union([LineString([z[:2], z[2:4]]).buffer(z[4] / 2 + .3, cap_style='flat') for z in zebra]); say('zebra crossings', len(zebra), 'recorded', told, 'turned', sum(t != 0 for t in turned), 'longest', round(max(math.dist(z[:2], z[2:4]) for z in zebra), 1), 'm')
MAINS = [t['road'].buffer(-.7) for t in STREET if t['main']]; MT_ = STRtree(MAINS); was_ = len(marks); marks = [q for q in marks if len(q) < 5 or not len(MT_.query(Point((q[0] + q[2]) / 2, (q[1] + q[3]) / 2), predicate='intersects'))]; say('give way lines that lay on a main road, taken out', was_ - len(marks)) # they belong before it
marks = [q for q in marks if not ZB.intersects(LineString([q[:2], q[2:4]]))]

# ================= the net the traffic drives on
deg = Counter(); 
for w in ways:
    for i, n in enumerate(w['ids']): deg[n] += 1 if i in (0, len(w['ids']) - 1) else 2
edges = []; at_node = {}
for w in ways:
    a = 0
    for i in range(1, len(w['ids'])):
        if deg[w['ids'][i]] > 2 or i == len(w['ids']) - 1:
            g = w['c'][w['at'][a]:w['at'][i] + 1]; ids = (w['ids'][a], w['ids'][i])
            if LineString(g).length > 1 and all(AREA.buffer(-12).contains(Point(c)) for c in g): edges.append({'a': ids[0], 'b': ids[1], 'g': g, 'w': local(w, g), 'one': w['one'], 'k': w['k'], 'n': w['n'], 'ring': bool(w['ring'])}); at_node[ids[0]] = g[0]; at_node[ids[1]] = g[-1]
            a = i
edges = [e for e in edges if e['k'] != 'service']
while True: # what one cannot get out of again is left out
    out, inn = Counter(), Counter(); nb = defaultdict(set)
    for e in edges: out[e['a']] += 1; inn[e['b']] += 1; nb[e['a']].add(id(e)); nb[e['b']].add(id(e)); (None if e['one'] else (out.update([e['b']]), inn.update([e['a']])))
    keep = [e for e in edges if len(nb[e['a']]) > 1 and len(nb[e['b']]) > 1 and inn[e['a']] and out[e['b']] and e['a'] != e['b']]
    if len(keep) == len(edges): break
    edges = keep
def reach(back): 
    N = defaultdict(list)
    for e in edges:
        for a, b in ([(e['a'], e['b'])] + ([] if e['one'] else [(e['b'], e['a'])])): N[b if back else a].append(a if back else b)
    best = set(); seen_all = set()
    for s in sorted(N, key=lambda k: -len(N[k]))[:1]:
        q = [s]; seen = {s}
        while q: x = q.pop(); new = [y for y in N[x] if y not in seen]; seen.update(new); q += new
        best = seen
    return best
ok = reach(False) & reach(True); edges = [e for e in edges if e['a'] in ok and e['b'] in ok]; ids = {n: i for i, n in enumerate(sorted({e['a'] for e in edges} | {e['b'] for e in edges}))}
RANK = {'trunk': 0, 'primary': 0, 'secondary': 1, 'tertiary': 2}
# junctions: corners less than 24 m apart are one
up_c = {n: n for n in ids}
def root(n):
    while up_c[n] != n: n = up_c[n]
    return n
mem = {n: [n] for n in ids}
for e in sorted(edges, key=lambda e: LineString(e['g']).length):
    a, b = root(e['a']), root(e['b'])
    if a == b or LineString(e['g']).length > 24: continue
    q = np.array([at_node[n] for n in mem[a] + mem[b]])
    if np.hypot(*(q.max(0) - q.min(0))) < 46: up_c[b] = a; mem[a] += mem.pop(b)
# and big streets that cross so close together that hardly a car fits between them: PVS is one junction, not three
wide_ = defaultdict(list)
for e in edges:
    for n in (e['a'], e['b']): wide_[n].append((e['w'] / 2, id(e)))
joined_ = 0
for e in sorted(edges, key=lambda e: LineString(e['g']).length):
    a, b = root(e['a']), root(e['b']); need = sum(max([w for w, i in wide_[n] if i != id(e)], default=0) + 1.2 for n in (e['a'], e['b'])) + 11; q = np.array([at_node[n] for n in mem[a] + mem[b]])
    if a != b and 24 < LineString(e['g']).length < min(need, 48) and np.hypot(*(q.max(0) - q.min(0))) < 72: up_c[b] = a; mem[a] += mem.pop(b); joined_ += 1
for x, y, far_, name_, _ in json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data', 'traffic', 'rules.json')))['signals']['at']: # one set of lights is one junction
    r_ = sorted({root(n) for n in ids if math.dist(at_node[n], (x, y)) < far_}, key=str)
    for b in r_[1:]: up_c[b] = r_[0]; mem[r_[0]] += mem.pop(b); joined_ += 1
say('junctions of big streets joined', joined_)
span = [e for e in edges if root(e['a']) != root(e['b']) or LineString(e['g']).length > 60]; J = {n: i for i, n in enumerate(sorted({root(e['a']) for e in span} | {root(e['b']) for e in span}))}; arms = defaultdict(list)
for i, e in enumerate(span): arms[root(e['a'])].append(i); arms[root(e['b'])].append(i)
def beside_line(g, off): # a line moved to the right by off
    c = np.array([p for i, p in enumerate(g) if i == 0 or math.dist(p, g[i - 1]) > .3]); d = np.diff(c, axis=0); d /= np.hypot(*d.T)[:, None]; n = np.c_[d[:, 1], -d[:, 0]]; m = np.vstack([n[:1], n[:-1] + n[1:], n[-1:]]); m /= np.maximum(np.hypot(*m.T), .3)[:, None]; k = np.r_[1, np.clip((m[1:-1] * n[1:]).sum(1), .5, 1), 1]; return LineString(c + m * (off / k)[:, None])
lane, dropped = [], 0
from rasterio.features import rasterize; from rasterio.transform import from_origin
def edge_of(g, k=4): # metres to the edge, minus is inside; worked out at 0.5 m, 1 value each metre, row 0 in the north
    m = rasterize([(p, 1) for p in polys(g)], ((Y1 - Y0) * k // 2, (X1 - X0) * k // 2), transform=from_origin(X0, Y1, 2 / k, 2 / k), dtype='uint8'); d = np.empty(m.shape, 'float32'); n = 1024; o = 40 * k // 2
    for r in range(0, len(m), n): a = max(0, r - o); q = m[a:r + n + o]; t = ni.distance_transform_edt(1 - q); t -= ni.distance_transform_edt(q); d[r:r + n] = t[r - a:r - a + n] # in strips that overlap by 40 m: a sixth of the memory
    return d.reshape(d.shape[0] // (k // 2), k // 2, d.shape[1] // (k // 2), k // 2).mean((1, 3)) * 2 / k
def exact(d, g, near_=2.2): # the raster knows the edge to 0.25 m; close to it the true distance is worked out, so that edges are straight and in their place
    r, c = np.nonzero(abs(d) < near_); x, y = X0 + c + .5, Y1 - r - .5; b = np.concatenate([np.stack([k[:-1], k[1:]], 1) for p in polys(g) for q in (p.exterior, *p.interiors) for k in [np.array(q.coords)]]); t = STRtree(shapely.linestrings(b)); out = d.copy()
    pt = shapely.points(x, y); (i, _), e = t.query_nearest(pt, return_distance=True, all_matches=False); f = np.empty(len(pt)); f[i] = e; out[r, c] = f * np.where(shapely.contains_xy(g, x, y), -1, 1)
    return out
ED = exact(edge_of(ROAD), ROAD); ed = lambda x, y: ni.map_coordinates(ED, [Y1 - np.asarray(y) - .5, np.asarray(x) - X0 - .5], order=1, mode='nearest')
shapely.prepare(FP)
# where nobody recorded a footpath people walk beside the kerb of the big streets, 0.7 m behind it, where there is room
side_ = []
for k in kerbs:
    if k.length < 12: continue
    s_ = np.linspace(0, k.length, max(3, int(k.length / 2) + 1)); c = shapely.get_coordinates(shapely.line_interpolate_point(k, s_)); d = np.gradient(c, axis=0); d /= np.hypot(*d.T)[:, None].clip(1e-6); c = c + np.c_[d[:, 1], -d[:, 0]] * (KERB + .7)
    pt = shapely.points(c); free = ed(*c.T) > KERB + .3; free[np.unique(ALLB.query(pt, predicate='dwithin', distance=.45)[0])] = False; free &= ~shapely.dwithin(FP, pt, .4) if not FP.is_empty else True
    for run in np.split(np.arange(len(c)), np.nonzero(np.diff(free.astype(int)))[0] + 1): # each stretch with room
        if free[run[0]] and len(run) > 7: side_.append(LineString(c[run]))
say('ways beside the kerb', len(side_), 'km', round(sum(q.length for q in side_) / 1000, 1))
# the same distances for vehicles: a divider is not road either
DL = [LineString(d[0]).buffer(d[1] / 2) for d in DIV]; DT = STRtree(DL); EDL = ED.copy()
def in_div(p): # metres that places lie in a divider, minus is outside it, -9 far away
    p = np.asarray(p, float).reshape(-1, 2); out = np.full(len(p), -9.); q = shapely.points(p); i, j = DT.query(q, predicate='dwithin', distance=7)
    if len(i): d = shapely.distance(q[i], np.array(DL)[j]); d = np.where(d == 0, -shapely.distance(q[i], shapely.boundary(np.array(DL)[j])), d); np.maximum.at(out, i, -d)
    return out
cell_ = np.unique(np.concatenate([np.array([(r, c) for r in range(max(0, int(Y1 - y1) - 7), min(ED.shape[0], int(Y1 - y0) + 8)) for c in range(max(0, int(x0 - X0) - 7), min(ED.shape[1], int(x1 - X0) + 8))]).reshape(-1, 2).astype(int) for d in DIV for q in pieces(LineString(d[0]), 20.) for x0, y0, x1, y1 in [q.bounds]]), axis=0).astype(int) # only the squares near dividers: the whole map would be 11 million places
EDL[cell_[:, 0], cell_[:, 1]] = np.maximum(EDL[cell_[:, 0], cell_[:, 1]], in_div(np.c_[X0 + cell_[:, 1] + .5, Y1 - cell_[:, 0] - .5]))
edl = lambda x, y: ni.map_coordinates(EDL, [Y1 - np.asarray(y) - .5, np.asarray(x) - X0 - .5], order=1, mode='nearest')
def halves(g, w, main, one=False): # a two-way street with a divider: its lanes lie in the middle between divider and kerb, wherever the divider stands. For each way: the lines of its lanes
    l = LineString(g); s = np.linspace(0, l.length, max(4, int(l.length / 3) + 1)); c = shapely.get_coordinates(shapely.line_interpolate_point(l, s)); d = np.gradient(c, axis=0); d /= np.hypot(*d.T)[:, None] + 1e-9; n = np.c_[-d[:, 1], d[:, 0]]; m, h = np.full(len(s), np.nan), np.zeros(len(s))
    for i, (p, v) in enumerate(zip(c, n)):
        ray = LineString([p - v * w * .55, p + v * w * .55]); q = [ray.intersection(DL[k]) for k in DT.query(ray, predicate='intersects')]; q = [k for k in q if not k.is_empty]
        if q: k = min(q, key=lambda k: abs(ray.project(k.centroid) - w * .55)); m[i] = ray.project(k.centroid) - w * .55; h[i] = min(k.length / 2, 1.5)
    has = ~np.isnan(m)
    if has.sum() * 3 < 9: return None
    far_ = np.abs(np.arange(len(s))[:, None] - np.nonzero(has)[0]).min(1); m = np.interp(s, s[has], m[has]) * np.clip(1.5 - far_ * .1, 0, 1); h = np.interp(s, s[has], h[has]) * (far_ < 8); m = ni.gaussian_filter1d(m, 1.5, mode='nearest'); out = []
    for sign in (1, -1): # the left half goes along the line, the right one comes back
        face = m * sign + h; t = np.arange(.6, w / 2 + 6, .4); P_ = c[:, None] + n[:, None] * sign * (face[:, None] + t[None])[..., None]; e = ed(P_[..., 0].ravel(), P_[..., 1].ravel()).reshape(len(s), -1) > 0; H_ = np.where(e.any(1), t[e.argmax(1)], t[-1]); H_ = np.minimum(H_, w if one else max(w / 2 + 1.5, 3)); H_ = ni.gaussian_filter1d(ni.median_filter(H_, 5, mode='nearest'), 1, mode='nearest')
        if one and (sign < 0 or np.percentile(H_, 30) < 2.6): return [out[0]] if out else None
        two = main and np.percentile(H_, 20) > 5.9; q = [LineString(c + n * (sign * (face + H_ * f))[:, None]) for f in ((.75, .25) if two else (.5,))]; out.append([k if sign > 0 else LineString(list(k.coords)[::-1]) for k in q])
    return out
DLT = STRtree(DLN := [LineString(d[0]) for d in DIV])
def wrong_side(l): # metres that a lane has a divider on its left. We keep left, so a divider belongs on the right
    s = np.arange(1, l.length - 1, 2.); n = 0
    if not len(s): return 0
    a, b = (shapely.get_coordinates(shapely.line_interpolate_point(l, s + z)) for z in (-1, 1)); d = b - a; d /= np.hypot(*d.T)[:, None] + 1e-9; m = (a + b) / 2
    for p, u in zip(m, d):
        ray = LineString([p, p + np.array([-u[1], u[0]]) * 7.5])
        for k in DLT.query(ray, predicate='intersects'):
            q = DLN[k]; t = q.project(Point(p)); v = np.subtract(q.interpolate(min(q.length, t + 1)).coords[0], q.interpolate(max(0, t - 1)).coords[0]); hit = q.intersection(ray)
            if abs(v @ u) > .85 * (np.hypot(*v) + 1e-9) and not ROADFREE(p, hit.centroid): n += 2; break
    return n
ROADFREE = lambda p, q: ed(*np.linspace(p, (q.x, q.y), 8)[:-2].T).max() > .2 # something else than road lies between: the divider belongs to another street
righted = Counter()
def on_street(l, room=1.55): # a lane is pushed back until there is street on both sides of it
    if l.length < 4: return l
    c = np.array([l.interpolate(s).coords[0] for s in np.linspace(0, l.length, max(3, int(l.length / 3)))])
    for _ in range(18):
        d = edl(*c.T); q = np.c_[edl(c[:, 0] + 1, c[:, 1]) - edl(c[:, 0] - 1, c[:, 1]), edl(c[:, 0], c[:, 1] + 1) - edl(c[:, 0], c[:, 1] - 1)]; c -= q / np.maximum(np.hypot(*q.T), .3)[:, None] * np.clip(d + room, 0, .6)[:, None]; c[1:-1] = c[1:-1] * .7 + (c[:-2] + c[2:]) * .15
    fine_ = lambda c: float(edl(*shapely.get_coordinates(LineString(c).segmentize(1.)).T).max())
    if fine_(c) > -.7: # an island or a divider lies in the middle of it: goes round it
        f = np.array(shapely.get_coordinates(LineString(c).segmentize(1.))); hit = np.nonzero(edl(*f.T) > -.9)[0]; i, j = max(0, hit[0] - 14), min(len(f), hit[-1] + 15) # only the part that is blocked: the rest stays on its side of the street
        for a in ([np.vstack([f[:i], around(f[i:j], room), f[j:]])] if j - i > 3 else []) + [around(c, room)]:
            if fine_(a) < min(fine_(c), -.7) or (a.shape == c.shape and fine_(a) < fine_(c)): c = a; break
        else:
            a = around(c, room); c = a if fine_(a) < fine_(c) else c
    return LineString(c).simplify(.05)
def around(c, room): # the shortest way over the road from the first to the last point, 1 m squares, dearer near the edge
    import heapq
    x0, y0 = np.floor(c.min(0)) - 25; nx, ny = (np.ceil(np.ptp(c, axis=0)) + 50).astype(int); gx_, gy_ = np.meshgrid(x0 + np.arange(nx), y0 + np.arange(ny), indexing='ij'); d = edl(gx_.ravel(), gy_.ravel()).reshape(nx, ny); cost = 1 + 6 * np.clip(d + room + .6, 0, 9) ** 2 + 200 * (d > -.8)
    near = lambda p: tuple(int(v) for v in np.unravel_index(np.argmin(np.hypot(gx_ - p[0], gy_ - p[1]) + 50 * (d > -room)), d.shape)); a, b = near(c[0]), near(c[-1]); best = {a: 0.}; came = {}; q = [(0., a)]
    while q:
        g, u = heapq.heappop(q)
        if u == b: break
        if g > best[u]: continue
        for i in (-1, 0, 1):
            for j in (-1, 0, 1):
                v = (u[0] + i, u[1] + j)
                if (i or j) and 0 <= v[0] < nx and 0 <= v[1] < ny and (w := g + math.hypot(i, j) * cost[v]) < best.get(v, 1e9): best[v] = w; came[v] = u; heapq.heappush(q, (w, v))
    p = [b]
    while p[-1] in came: p.append(came[p[-1]])
    p = np.array([(x0 + i, y0 + j) for i, j in p[::-1]], float)
    if len(p) < 4: return c
    for _ in range(4): p[1:-1] = p[1:-1] * .5 + (p[:-2] + p[2:]) * .25
    return p
for i, e in enumerate(span):
    g0 = LineString(e['g']); cut = []
    for n in (e['a'], e['b']): o = [span[j]['w'] / 2 for j in arms[root(n)] if j != i]; cut.append(min((max(o) + 1.2) if len(o) > 1 else 1.0, g0.length * .36))
    split = None if e['one'] else halves(e['g'], e['w'], e['k'] in MAIN)
    for back in ([0] if e['one'] else [0, 1]):
        g = list(LineString(e['g']).simplify(.06).coords); (g.reverse() if back else None); c0, c1 = (cut[1], cut[0]) if back else (cut[0], cut[1]); o = [-e['w'] / 4, e['w'] / 4] if e['one'] and e['w'] >= 7 else [0] if e['one'] else [-e['w'] * 3 / 8, -e['w'] / 8] if e['w'] >= 12.4 and e['k'] in MAIN else [-min(max(e['w'] / 4, 1.35), 3.4)] # a wide two-way road has two lanes each way
        if len(o) == 2: # too narrow in places for two lanes side by side: one
            two = [on_street(beside_line(g, off)) for off in o]
            if min(two[0].interpolate(t, True).distance(two[1]) for t in np.linspace(.1, .9, 25)) < 2.85: o = [0] if e['one'] else [-min(e['w'] / 4, 3.4)]
        ls_ = split[back] if split else [beside_line(g, off) for off in o]
        if split: o = ls_
        elif e['one'] and e['k'] in MAIN and e['w'] >= 5: # one half of a divided road: all its lanes lie to the left of the divider
            was = [wrong_side(on_street(l)) for l in ls_]
            if max(was) > 5:
                h = halves(e['g'], e['w'] * 1.5, True, one=True); new = [l for l in (h[0] if h else []) if wrong_side(on_street(l)) <= 5] or [l for l, n_ in zip(ls_, was) if n_ <= 5]
                righted['lanes on the wrong side of a divider, moved' if new else 'could not be moved'] += 1; ls_ = new or ls_; o = ls_
        for q, l_ in enumerate(ls_):
            lane.append({'g': on_street(l_), 'c': (c0, c1), 'e': i, 'back': back, 'q': q, 'n': len(o), 'a': J[root(e['b' if back else 'a'])], 'b': J[root(e['a' if back else 'b'])], 'r': RANK.get(e['k'].replace('_link', ''), 3), 'w': e['w'], 'one': int(e['one']), 'name': e['n'], 'ring': int(e.get('ring', False))})
def spread(ls): # the lanes of one street keep their distance, each on its own side: whoever comes towards one is on the right, the left lane of two is on the left
    P_ = [shapely.get_coordinates(l['g'].segmentize(3.)) for l in ls]; goal = 2.75 if ls[0]['w'] >= 6 else 2.3
    if goal > ls[0]['w'] - 2.2 or min(len(p) for p in P_) < 4: return 0
    lim = -1.4 if ls[0]['w'] >= 6 else -1.25; moved = 0
    for _ in range(30):
        G_ = [LineString(p) for p in P_]; any_ = False
        for i, l in enumerate(ls):
            p = P_[i]; d = np.gradient(p, axis=0); d /= np.hypot(*d.T)[:, None] + 1e-9; left = np.c_[-d[:, 1], d[:, 0]]; go = np.zeros(len(p)); pt = shapely.points(p)
            for k, o in enumerate(ls):
                if k == i: continue
                side = 1 if o['back'] != l['back'] or l['q'] < o['q'] else -1; u = shapely.line_locate_point(G_[k], pt); x = shapely.get_coordinates(shapely.line_interpolate_point(G_[k], u)) - p
                gap = -side * (x * left).sum(1); beside = (u > .5) & (u < G_[k].length - .5) & (np.hypot(*x.T) < 5); go += np.where(beside & (gap < goal), side * np.clip((goal - gap) / 2, .03, .25), 0) # the gap is less than nothing where they have changed sides
            if not go.any(): continue
            n = p + left * go[:, None]; ok_ = edl(*n.T) < np.maximum(lim, edl(*p.T) - .001); p = np.where(ok_[:, None], n, p); s_ = p.copy(); s_[1:-1] = p[1:-1] * .8 + (p[:-2] + p[2:]) * .1; P_[i] = np.where((edl(*s_.T) < lim)[:, None], s_, p); any_ = any_ or ok_[go != 0].any()
        if not any_: break
        moved = 1
    if moved:
        for l, p in zip(ls, P_): l['g'] = LineString(p).simplify(.05)
    return moved
by_e = defaultdict(list)
for l in lane: by_e[l['e']].append(l)
say('streets whose lanes were pushed apart', sum(spread(ls) for ls in by_e.values() if len(ls) > 1))
arm = defaultdict(list) # where two lanes of different streets come together, both end before they touch
for i, l in enumerate(lane): arm[l['a']].append(i); arm[l['b']].append(i)
for i, l in enumerate(lane):
    g = l['g']; ends = []
    for j, c, back in ((l['a'], l['c'][0], 0), (l['b'], l['c'][1], 1)):
        o = shapely.union_all([lane[k]['g'] for k in arm[j] if lane[k]['e'] != l['e']]); c = min(c, g.length * .4)
        while c < min(g.length * .42, 26) and not o.is_empty and g.interpolate(g.length - c if back else c).distance(o) < 2.9: c += 1
        ends.append(c)
    l['cut'] = shapely.ops.substring(g, ends[0], g.length - ends[1])
for l in lane: l['g'] = l['cut']
say('one-way halves', dict(righted), 'metres still on the wrong side', sum(wrong_side(l['g']) for l in lane if l['r'] < 2))
far = [] # two streets drawn so close together that their lanes lie on each other: the smaller one has no traffic
LT = STRtree([l['g'] for l in lane])
for i, l in enumerate(lane):
    for j in LT.query(l['g'].buffer(2), predicate='intersects'):
        if lane[j]['e'] == l['e'] or j <= i: continue
        n = [l['g'].interpolate(s).distance(lane[j]['g']) < 2.3 for s in np.arange(0, l['g'].length, 2)]
        if sum(n) > 3: far.append((sum(n) * 2, i, int(j)))
say('lanes on top of each other', len(far), [(m, i, j, lane[i]['name'], lane[j]['name'], [round(v) for v in lane[i]['g'].interpolate(.5, True).coords[0]]) for m, i, j in sorted(far, reverse=True)[:12]])
def way(l, end): c = np.array(l['g'].coords); d = c[-1] - c[-2] if end else c[1] - c[0]; return math.atan2(d[1], d[0])
leave = defaultdict(list)
for j, l in enumerate(lane): leave[l['a']].append(j)
for i, l in enumerate(lane):
    opt = []; byedge = defaultdict(list)
    for j in leave[l['b']]: byedge[(lane[j]['e'], lane[j]['back'])].append(j)
    for (e, bk), js in byedge.items():
        t = (way(lane[js[0]], 0) - way(l, 1) + math.pi) % (2 * math.pi) - math.pi; u = e == l['e'] or abs(t) > 2.7; k = 0 if abs(t) < .6 else 1 if t > 0 else 2
        if l['n'] == 2 and not u and ((k == 1 and l['q'] == 1) or (k == 2 and l['q'] == 0)): u = None # the left lane does not turn right, nor the right lane left
        # one goes straight on in the same lane; out of a single lane, and when turning, one may take either lane, or some turns could never be reached
        opt += [(3 if u else 2 if u is None else 0, j, k) for j in ([js[l['q']]] if len(js) == 2 and l['n'] == 2 and k == 0 else js if not u else js[-1:])]
    b = min((o[0] for o in opt), default=0); l['to'] = [[j, k] for q, j, k in opt if q == b]
shut = {max((lane[k]['r'], -lane[k]['g'].length, k) for k in (i, j))[2] for m, i, j in far}
for l in lane: l['to'] = [t for t in l['to'] if t[0] not in shut] or l['to']
# every turn is tried with a whole car, and between big streets with a bus of 11 m: a soft curve that stays on the road and off the dividers. The game makes the usual curve by itself; only where that one does not fit another is written down
def bez(a, x, y, b, n): t = np.linspace(0, 1, n)[:, None]; return a * (1 - t) ** 3 + 3 * x * t * (1 - t) ** 2 + 3 * y * t ** 2 * (1 - t) + b * t ** 3
def body(tail, turn, head, L, hw): # how far do its corners reach over the edge, and into a divider? The body lies on two points of its way, as in the game
    p = np.vstack([tail[:-1], turn, head[1:]]); keep = np.r_[True, np.hypot(*np.diff(p, axis=0).T) > 1e-3]; p = p[keep]; f = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; t0 = LineString(tail).length; s = np.arange(t0, t0 + LineString(turn).length + 1, 1.); at = lambda q: np.c_[np.interp(q, f, p[:, 0]), np.interp(q, f, p[:, 1])]
    a, b = at(s + .32 * L), at(s - .32 * L); d = a - b; d /= np.hypot(*d.T)[:, None] + 1e-9; m = (a + b) / 2; o = np.c_[-d[:, 1], d[:, 0]] * hw; q = np.concatenate([m + d * L * k + o * g for k in (-.5, -.25, 0, .25, .5) for g in (1, -1)] + [m]); through = len(m) > 1 and len(DLT.query(LineString(m), predicate='intersects')) > 0; return max(0, float(ed(*q.T).max())), max(1. if through else 0, float(in_div(q).max())), q # right through a thin one is as bad as standing in a thick one
def pushed(p, room): # moved away from what is no road, both ends stay
    p = shapely.get_coordinates(LineString(p).segmentize(2.)); a, b = p[0].copy(), p[-1].copy()
    for _ in range(24): d = edl(*p.T); q = np.c_[edl(p[:, 0] + 1, p[:, 1]) - edl(p[:, 0] - 1, p[:, 1]), edl(p[:, 0], p[:, 1] + 1) - edl(p[:, 0], p[:, 1] - 1)]; p = p - q / np.maximum(np.hypot(*q.T), .3)[:, None] * np.clip(d + room, 0, .5)[:, None]; p[1:-1] = p[1:-1] * .6 + (p[:-2] + p[2:]) * .2; p[0], p[-1] = a, b
    return p
def near_side(i, g): # how near does the lane beside it come, if it lay like this?
    return min((g.distance(lane[k]['g']) if g.length < 3 else min(g.interpolate(v, True).distance(lane[k]['g']) for v in np.linspace(0, 1, 15)) for k in range(max(0, i - 2), min(len(lane), i + 3)) if k != i and lane[k]['e'] == lane[i]['e']), default=9)
apart = lambda i, g: near_side(i, g) >= min(2.95, near_side(i, lane[i]['g']) - .02)
old_ = [os.path.join(OUT, n) for n in ('net.json', 'buses.json')]; BUSY = [] # small streets that a bus line used the last time: there too a whole bus has to fit
if all(map(os.path.exists, old_)): n_, b_ = (json.load(open(p)) for p in old_); BUSY = [LineString(np.array(n_['lanes'][int(k)][8]).reshape(-1, 2)).interpolate(.5, True) for k in {k for r in b_['runs'] for k in r['lanes']} if n_['lanes'][int(k)][2] > 2]
for l in lane: l['bus'] = l['r'] <= 2 or any(l['g'].distance(p) < 1. for p in BUSY)
fits = Counter(); SWEPT = []; wide_ = 0; into_ = Counter(t[0] for i, l in enumerate(lane) if i not in shut for t in l['to'])
for i, l in enumerate(lane): # where buses go, a whole bus has to fit through the bends of a lane too
    if i in shut or not l['bus'] or l['g'].length < 6: continue
    def off_(c): u, v = c[0] - c[1], c[-1] - c[-2]; e, w, _ = body(np.array([c[0] + u / (np.hypot(*u) + 1e-9) * 9, c[0]]), c, np.array([c[-1], c[-1] + v / (np.hypot(*v) + 1e-9) * 9]), 11., 1.25); return max(0, e - .1) + 2 * w
    c = np.array(l['g'].coords); was = off_(c)
    if was < .05: continue
    w, b = min(((off_(q), q) for q in (np.array(LineString(pushed(c, r_)).simplify(.05).coords) for r_ in (1.8, 2.2, 2.7, 3.3))), key=lambda q: q[0])
    if w < was - .05 and apart(i, LineString(b)): l['g'] = LineString(b); wide_ += 1
def tail_(l, m, end): return np.array(substring(l, max(0, l.length - m), l.length).coords if end else substring(l, 0, min(m, l.length)).coords)
joint_ = 0
for i, l in enumerate(lane): # a sharp bend where one lane goes over into the next: both ends move, so that a bus gets round
    if i in shut or not l['bus'] or l['g'].length < 5: continue
    for t in sorted(l['to'], key=lambda t: (t[1] != 0))[:1]:
        o = lane[t[0]]
        if not o['bus'] or o['g'].length < 5 or t[0] == i: continue
        ma, mb = min(16, l['g'].length * .6), min(16, o['g'].length * .6); a, b = tail_(l['g'], ma, 1), tail_(o['g'], mb, 0); D_ = math.dist(a[-1], b[0])
        if D_ < .3: continue
        ua, ub = a[-1] - a[-2], b[1] - b[0]; ua, ub = ua / (np.hypot(*ua) + 1e-9), ub / (np.hypot(*ub) + 1e-9); k = .42 if t[1] else .33; c = bez(a[-1], a[-1] + ua * D_ * k, b[0] - ub * D_ * k, b[0], 11)
        def off_(c): u, v = c[0] - c[1], c[-1] - c[-2]; e, w, _ = body(np.array([c[0] + u / (np.hypot(*u) + 1e-9) * 6, c[0]]), c, np.array([c[-1], c[-1] + v / (np.hypot(*v) + 1e-9) * 6]), 11., 1.25); return max(0, e - .1) + 2 * w
        whole = np.vstack([a[:-1], c, b[1:]]); was = off_(whole)
        if was < .06: continue
        new = [(off_(q), r_, q) for r_ in (1.8, 2.3, 2.8, 3.4, 4.) for q in [pushed(whole, r_)]]; w, _, q = min(new, key=lambda q: q[:2])
        if w > was - .06: continue
        q_ = LineString(q); sa, sb = q_.project(Point(a[-1])), q_.project(Point(b[0]))
        if sb - sa < .5 or sa < 1 or q_.length - sb < 1: continue
        na, nb = np.array(substring(q_, 0, sa).simplify(.04).coords), np.array(substring(q_, sb, q_.length).simplify(.04).coords)
        ra = np.array(substring(l['g'], 0, l['g'].length - ma).coords); rb = np.array(substring(o['g'], mb, o['g'].length).coords); la, lb = LineString(np.vstack([ra[:-1], na])), LineString(np.vstack([nb, rb[1:]]))
        if apart(i, la) and apart(t[0], lb): l['g'], o['g'] = la, lb; joint_ += 1
cut_ = defaultdict(float) # straight on, but the next lane lies to one side: not within a car's length. Both end earlier, so that one drives over in a soft bend
for i, l in enumerate(lane):
    if i in shut or l['g'].length < 7: continue
    for t in l['to']:
        o = lane[t[0]]
        if t[1] or t[0] == i or o['g'].length < 7: continue
        a, b = np.array(l['g'].coords[-1]), np.array(o['g'].coords[0]); u = way(l, 1); d = np.array([math.cos(u), math.sin(u)]); lon, lat = float((b - a) @ d), abs(float(d[0] * (b - a)[1] - d[1] * (b - a)[0])); need = min(4.5 * lat, 20)
        if abs((way(o, 0) - u + math.pi) % (2 * math.pi) - math.pi) < .5 and lat > .8 and lon < need: c = (need - lon) / 2; cut_[(i, 1)] = max(cut_[(i, 1)], min(c, l['g'].length - 6, 12)); cut_[(t[0], 0)] = max(cut_[(t[0], 0)], min(c, o['g'].length - 6, 12))
for i, l in enumerate(lane):
    a, b = cut_.get((i, 0), 0), cut_.get((i, 1), 0)
    if a + b > .3 and l['g'].length - a - b > 5: l['g'] = substring(l['g'], a, l['g'].length - b)
say('lane ends moved, where the next lane lies to one side', len(cut_))
ends_ = 0
for i, l in enumerate(lane): # a lane that begins or ends right at a corner leaves a bus no room to swing out: it begins later or ends earlier
    if i in shut or not l['bus']: continue
    for t in l['to']:
        o = lane[t[0]]
        if not o['bus'] or t[0] == i: continue
        def bus_(la, lb, ks):
            ca, cb = np.array(la.coords), np.array(lb.coords); ua, ub = ca[-1] - ca[-2], cb[1] - cb[0]; ua, ub = ua / (np.hypot(*ua) + 1e-9), ub / (np.hypot(*ub) + 1e-9); D_ = math.dist(ca[-1], cb[0]); r = 9.
            for x, y in ks: e, v, _ = body(tail_(la, 9, 1), bez(ca[-1], ca[-1] + ua * D_ * x, cb[0] - ub * D_ * y, cb[0], 13), tail_(lb, 9, 0), 11., 1.25); r = min(r, max(0, e - .1) + 2 * v)
            return r
        KS = [(x, y) for x in (.3, .45, .7) for y in (.3, .45, .7)]
        if l['g'].length < 3 or o['g'].length < 3 or bus_(l['g'], o['g'], [(.42, .42) if t[1] else (.33, .33)]) < .12: continue
        was = bus_(l['g'], o['g'], KS)
        if was < .12: continue
        new = [(bus_(la, lb, KS) + .012 * (da + db), da, db, la, lb) for da in (0, 3, 6, 9) for db in (0, 4, 8, 12) if da + db and l['g'].length - da > 6 and o['g'].length - db > 6 for la, lb in [(substring(l['g'], 0, l['g'].length - da), substring(o['g'], db, o['g'].length))]]
        if new and (b := min(new, key=lambda q: q[0]))[0] < was - .08: l['g'], o['g'] = b[3], b[4]; ends_ += 1
say('lanes that begin later or end earlier at a corner', ends_)
say('lanes with more room for buses in their bends', wide_, 'and where one goes over into the next', joint_)
for i, l in enumerate(lane):
    if i in shut: continue
    ca = np.array(l['g'].coords); tail = np.array(substring(l['g'], max(0, l['g'].length - 9), l['g'].length).coords) if l['g'].length > 9 else ca; ua = (ca[-1] - ca[-2]) / (np.hypot(*(ca[-1] - ca[-2])) + 1e-9)
    no_ = []
    for t in l['to']:
        g = lane[t[0]]['g']; cb = np.array(g.coords); head = np.array(substring(g, 0, min(9, g.length)).coords); ub = (cb[1] - cb[0]) / (np.hypot(*(cb[1] - cb[0])) + 1e-9); a, b = ca[-1], cb[0]; D_ = math.dist(a, b); big = l['bus'] and lane[t[0]]['bus']
        def car_(p): e, v, _ = body(tail, p, head, 4.2, .85); return 3 * (max(0, e - .1) + 2 * max(0, v))
        def bad_(p): e, v, _ = body(tail, p, head, 4.2, .85); r = 3 * (max(0, e - .1) + 2 * max(0, v)); return r + (lambda q: max(0, q[0] - .1) + 2 * max(0, q[1]))(body(tail, p, head, 11., 1.25)) if big and D_ > 4 else r
        k = .42 if t[1] else .33; p = bez(a, a + ua * D_ * k, b - ub * D_ * k, b, 11); w = bad_(p)
        if w < .02: fits['usual curve'] += 1; continue
        tries = [(w, 0, p)]
        for n_, (x, y) in enumerate(sorted(((x, y) for x in (.15, .3, .42, .6, .8, 1.05) for y in (.15, .3, .42, .6, .8, 1.05)), key=lambda q: abs(q[0] - k) + abs(q[1] - k))):
            c = bez(a, a + ua * D_ * x, b - ub * D_ * y, b, 15); tries.append((bad_(c), n_ + 1, c))
            if tries[-1][0] < .02: break
        if min(tries, key=lambda q: q[0])[0] > .02:
            for r_ in (1.3, 1.9, 2.6): c = pushed(min(tries, key=lambda q: q[0])[2], r_); tries.append((bad_(c), 50, c))
        if min(tries, key=lambda q: q[0])[0] > .3 and D_ > 3: c = around(np.array([a, b]), 1.5); c = np.vstack([a, c[1:-1], b]) if len(c) > 3 else c; tries.append((bad_(c), 60, c)); c = pushed(c, 1.6); tries.append((bad_(c), 61, c))
        w, how_, p = min(tries, key=lambda q: (round(q[0], 2), q[1]))
        beside_ = lambda k: [q for q in range(max(0, k - 2), min(len(lane), k + 3)) if q != k and lane[q]['e'] == lane[k]['e'] and lane[q]['back'] == lane[k]['back']]
        if car_(p) > .3 and len(l['to']) - len(no_) == 1: # its only way leads through a divider: it goes where the lane beside it goes
            other = []
            for q0, q1, *_ in [q for k in beside_(i) for q in lane[k]['to']]:
                gb = lane[q0]['g']; cb2 = np.array(gb.coords); ub2 = (cb2[1] - cb2[0]) / (np.hypot(*(cb2[1] - cb2[0])) + 1e-9); D2 = math.dist(a, cb2[0]); hb = np.array(substring(gb, 0, min(9, gb.length)).coords)
                for x in (.3, .45, .7): c = bez(a, a + ua * D2 * x, cb2[0] - ub2 * D2 * x, cb2[0], 13); e_, v_, _ = body(tail, c, hb, 4.2, .85); other.append((3 * (max(0, e_ - .1) + 2 * v_), q0, q1, c))
            if other and min(other, key=lambda q: q[0])[0] < .3: _, q0, q1, c = min(other, key=lambda q: q[0]); into_[t[0]] -= 1; into_[q0] += 1; t[:] = [q0, q1, [round(float(v), 2) for z in LineString(c).simplify(.04).coords for v in z]]; fits['goes with the lane beside it'] += 1; continue
        if car_(p) > .3 and len(l['to']) - len(no_) > 1 and (into_[t[0]] > 1 or any(into_[k] for k in beside_(t[0]))): no_.append(t); into_[t[0]] -= 1; fits['taken out, there is no room for it'] += 1; continue # one goes another way
        fits['another curve' if w < .02 else 'does not quite fit'] += 1
        if how_: t.append([round(float(v), 2) for c in LineString(p).simplify(.04).coords for v in c])
        if w >= .02: SWEPT.append((w, i, t[0], [round(v) for v in a])); q = body(tail, p, head, *((11., 1.25) if big else (4.2, .85)))[2]; l.setdefault('over', []).append(unary_union([shapely.convex_hull(shapely.multipoints(k)) for k in q.reshape(11, -1, 2).transpose(1, 0, 2)]).buffer(.2))
    l['to'] = [t for t in l['to'] if not any(t is q for q in no_)]
OVER = unary_union([g for l in lane for g in l.get('over', [])]) # a divider that nobody measured ends before a turn that needs the room
say('turns', dict(fits), 'worst', [(round(w, 1), *q) for w, *q in sorted(SWEPT, reverse=True)[:12]])
bad = [i for i, l in enumerate(lane) if not l['to']]; CALL = json.load(open(os.path.join(os.path.dirname(OUT), 'names.json')))['streets']; new = sorted({l['name'] for l in lane} - set(CALL) - {''}); new and say('NO NAME FOR THE GAME YET in data/names.json:', new)
for l in lane: l['name'] = CALL.get(l['name'], '')
NAMES = sorted({l['name'] for l in lane})
net = {'names': NAMES, 'lanes': [[l['a'], l['b'], l['r'], round(l['w'], 1), l['one'], NAMES.index(l['name']), l['e'], l['to'], [round(v, 2) for c in l['g'].coords for v in c], int(i in shut), l['ring']] for i, l in enumerate(lane)]}
say('traffic: lanes', len(lane), 'km', round(sum(l['g'].length for l in lane) / 1000, 1), 'junctions', len(J), 'turns', sum(len(l['to']) for l in lane), 'dead ends', len(bad), 'shortest lane', round(min(l['g'].length for l in lane), 1))
dash = []; left = [] # lines on the road: only those that somebody saw and wrote down
for f in layer('street-things'):
    q = f['properties']
    if q['kind'] != 'road-marking' or q.get('marking') not in ('lane-line', 'edge-line'): continue
    if 'both' in q['what'] or f['geometry']['type'] != 'LineString': left.append(q['id']); continue
    l = line(f); a, b = (3, 9) if q['marking'] == 'lane-line' else (3, 3) # broken lines after IRC:35, 3 m and 6 m between; edge lines go through
    dash += [[round(v, 2) for t in (s_, min(s_ + a, l.length)) for v in l.interpolate(t).coords[0]] for s_ in np.arange(0, l.length - .5, b)]
# lines through the junctions of the main roads, IRC:35-2015, 7.3: lane lines go on in their warning pattern (3 m, 3 m), a divider as 0.6 m and 0.3 m, a right turn over two or more lanes as 0.5 m and 0.5 m
def curve_(l, t):
    if len(t) > 2: return LineString(np.array(t[2]).reshape(-1, 2))
    a, b = np.array(l['g'].coords[-1]), np.array(lane[t[0]]['g'].coords[0]); u, v = way(l, 1), way(lane[t[0]], 0); D_ = math.dist(a, b); k = .42 if t[1] else .33; return LineString(bez(a, a + D_ * k * np.array([math.cos(u), math.sin(u)]), b - D_ * k * np.array([math.cos(v), math.sin(v)]), b, 15))
def beside_(c, off): c = c.segmentize(1.); p = shapely.get_coordinates(c); d = np.gradient(p, axis=0); d /= np.hypot(*d.T)[:, None] + 1e-9; return LineString(p + np.c_[d[:, 1], -d[:, 0]] * np.linspace(off[0], off[1], len(p))[:, None]) # metres to the right of a way
GT_ = STRtree([LineString([q[:2], q[2:4]]) for q in marks]); guide = []; told_g = Counter()
def lay(l, on, gap, what):
    for s in np.arange(gap, l.length - on, on + gap):
        q = substring(l, s, s + on)
        if ROAD.contains(q) and not ZB.intersects(q) and not len(DLT.query(q, predicate='dwithin', distance=.15)) and not len(GT_.query(q, predicate='dwithin', distance=.35)): guide.append([round(float(v), 2) for c in (q.coords[0], q.coords[-1]) for v in c]); told_g[what] += 1
def to_divider(l, end): p = Point(l['g'].coords[-1 if end else 0]); k = DLT.query_nearest(p, max_distance=4.5); return float(p.distance(DLT.geometries[k[0]])) if len(k) else None
for i, l in enumerate(lane):
    if i in shut or l['r']: continue
    for t in l['to']:
        o = lane[t[0]]
        if o['r'] or t[0] == i: continue
        c = curve_(l, t)
        if t[1] == 0 and c.length > 8 and l['n'] == 2 and o['n'] == 2 and l['q'] == 0: # the lane to its right goes straight on too: the line between the two
            for k in by_e[l['e']]:
                if k['back'] == l['back'] and k['q'] == 1: lay(beside_(c, (float(Point(c.coords[0]).distance(k['g'])) / 2, 1.5)), 3, 3, 'between lanes')
        if t[1] == 0 and c.length > 8 and (l['q'] == 1 or l['n'] == 1):
            a, b = to_divider(l, 1), to_divider(o, 0)
            if a and b: lay(beside_(c, (a - .2, b - .2)), .6, .3, 'for a divider')
        if t[1] == 2 and c.length > 14: lay(beside_(c, (-1.6, -1.6)), .5, .5, 'right turn')
say('lines through junctions', dict(told_g))
dash = marks + guide # every street has lines for now
say('lines on the road, pieces', len(dash), 'recorded but not drawn yet:', left)

# ================= trees, lamps, poles, walls
lanes = unary_union([LineString(e['g']).parallel_offset(o).buffer(1.3) for e in edges for o in (([0] if e['one'] else [e['w'] / 4, -e['w'] / 4])) if e['k'] in MAIN]) ; shapely.prepare(lanes)
free = lambda x, y, r: not len(ALLB.query(Point(x, y).buffer(r), predicate='intersects'))
def tree_clash(x, y, seen, h, kind): # returns the place 1 m beside the kerb if somebody chose that for this street
    u, v = out_of(x, y, TREE + .05); to = [round(u, 2), round(v, 2)] if Point(u, v).distance(KR) > TREE - .02 and free(u, v, .4) else None; clashes('tree', x, y, seen=seen, h=round(float(h), 1), sort=kind, to=to); w = str(clash[-1]['osm']); return to if said.get((w, 'tree'), said.get(('*', 'tree'))) == 'move' else None
def beside(x, y, r, far=3.): # the nearest place that is free of houses, and not nearer to a street than trees may be; None if there is none so near
    if free(x, y, r): return x, y
    for d in np.arange(.25, far + .01, .25):
        for a in np.arange(0, 2 * math.pi, .4):
            u, v = x + d * math.cos(a), y + d * math.sin(a)
            if free(u, v, r) and Point(u, v).distance(KR) >= TREE: return u, v
IN_HOUSE = least('tree', 'house') or 0; stood = Counter()
trees = []; KT = {'palm': 0, 'broad': 1, 'fine': 2, 'rain': 3, 'banyan': 3, 'mast': 2, 'mango': 1, 'flower': 4, 'banana': 5}
for f in layer('trees'):
    x, y = P(f['geometry']['coordinates']); s = f['properties'].get('drawn_size') or 1
    if not AREA.contains(Point(x, y)): continue
    if Point(x, y).distance(KR) < TREE:
        to = tree_clash(x, y, 1, float(s) * 11, f['properties']['kind'])
        if not to: continue
        x, y = to
    to = beside(x, y, IN_HOUSE + .05)
    if to is None: stood['tree left out, a house all round'] += 1; clashes('tree', x, y, seen=1, h=round(float(s) * 11, 1), sort=f['properties']['kind'], to=None, why='house'); continue
    if to != (x, y): stood['tree set beside the house'] += 1
    x, y = to
    trees.append([KT.get(f['properties']['kind'], 1), x, y, float(np.clip(s, .5, 1.8))])
for q, g in cor('tree', 'add'): trees.append([KT.get(q.get('species'), 1), *P(g['coordinates']), float(np.clip((q.get('height_m') or 9) / 11, .4, 1.8))])
n_up = len(trees); 
with rasterio.open(f'{WORK}/trees/canopy.tif') as d:
    can = d.read(1); cx, cy = np.meshgrid(np.arange(can.shape[1]), np.arange(can.shape[0])); peak = (can == ni.maximum_filter(can, 7)) & (can >= 4); r_, c_ = np.nonzero(peak); mx, my = d.transform.c + (c_ + .5) * d.transform.a, d.transform.f + (r_ + .5) * d.transform.e
lon = np.degrees(mx / 6378137); lat = np.degrees(2 * np.arctan(np.exp(my / 6378137)) - np.pi / 2); T = cKDTree(np.array([t[1:3] for t in trees])); last = []; cell = set()
for lo, la, h in sorted(zip(lon, lat, can[r_, c_]), key=lambda k: -k[2]):
    x, y = P((lo, la), 'trees'); x += rng.normal() * .4; y += rng.normal() * .4; key = (int(x // 5), int(y // 5))
    if key in cell or not AREA.contains(Point(x, y)) or T.query((x, y))[0] < 12: continue
    if not free(x, y, 1.2): continue
    if Point(x, y).distance(KR) < TREE:
        cell.add(key); to = tree_clash(x, y, 0, h, '')
        if not to: continue
        x, y = to
    cell.add(key); u = rng.random(); trees.append([0 if u < .42 else 1 if u < .72 else 2 if u < .84 else 3 if h > 14 else 1, x, y, float(np.clip(h / 11, .55, 1.6))])
for i in range(2600): # gardens in the southern strip, where nobody measured trees
    x, y = rng.uniform(X0, X1), rng.uniform(Y0, -1755)
    if free(x, y, 1.5) and Point(x, y).distance(KR) > TREE and T.query((x, y))[0] > 6 and len(RT.query(Point(x, y), predicate='dwithin', distance=60)): trees.append([0 if rng.random() < .5 else 1, x, y, float(rng.uniform(.6, 1.2))])
trees = [t for t in trees if not gone('tree', t[1], t[2], 1.5)]
say('recorded trees in houses', dict(stood)); say('trees', len(trees), 'of them from Mangalore OSS', n_up)
middle = [LineString(d[0]) for d in DIV]; MT = STRtree(middle); lamps = []; moved_ = Counter()
for f in layer('street-lights'):
    p = f['properties']; x, y = P(f['geometry']['coordinates'])
    q = Point(x, y); i = MT.nearest(q); high = p['kind'] in ('floodlight', 'mast-light', 'other-light') and (p.get('height_m') or 0) >= 6 and middle[i].distance(q) < 1.6 # MG Road is lit by floodlights on poles that stand on the divider
    if not (high or p['kind'] in ('street-light', 'ball-lamp')) or not AREA.contains(q): continue
    if high and any(math.dist((x, y), l[:2]) < 2.5 for l in lamps): continue # two lights on one pole
    if middle[i].distance(q) < (4 if q.distance(KR) == 0 and q.distance(KR.boundary) > 4 else 1.6): m = middle[i].interpolate(middle[i].project(q)); x, y = m.x, m.y; moved_['on a divider'] += 1
    elif q.distance(KR) < .3:
        if -q.distance(KR.boundary) < -4: moved_['left out, in the middle of the street'] += 1; continue
        x, y = out_of(x, y, .35); moved_['put behind the kerb'] += 1
    if not free(x, y, .15) and len(near_ := RT.query(Point(x, y), predicate='dwithin', distance=30)): # a lamp in a house: towards the street until it stands free
        e = nearest_points(KR, Point(x, y))[0]; way_m = max(.01, math.dist((x, y), (e.x, e.y))); w = next((k for k in np.arange(0, way_m, .1) if free(x + (e.x - x) * k / way_m, y + (e.y - y) * k / way_m, .15)), None)
        if w is None: moved_['left out, in a house'] += 1; continue
        x, y = x + (e.x - x) * w / way_m, y + (e.y - y) * w / way_m; moved_['set in front of the house'] += 1
    lamps.append([x, y, p.get('arm_deg') or 0, 2 if p['kind'] == 'ball-lamp' else 1 if high or p.get('heads', 1) > 1 else 0])
n_lamp = len(lamps); T = cKDTree(np.array([l[:2] for l in lamps])) # on dividers that nobody looked at: every 23.5 m, two arms, as on the recorded ones (113 lamps: 23.3 m in the median, 111 with two arms)
for (c, w, k, _), l in zip(DIV, middle):
    if k >= 0 or l.length < 12: continue
    n = max(1, round(l.length / V_['lamp_every']))
    for s_ in (np.arange(n) + .5) * l.length / n:
        q = l.interpolate(s_); a, b = l.interpolate(max(0, s_ - 1)), l.interpolate(min(l.length, s_ + 1))
        if AREA.contains(q) and T.query((q.x, q.y))[0] > 18 and not ZB.dwithin(q, .3): lamps.append([q.x, q.y, round(math.degrees(math.atan2(b.y - a.y, -(b.x - a.x)))) % 360, 1])
say('street lamps recorded', n_lamp, dict(moved_), 'by rule on dividers', len(lamps) - n_lamp)
T = cKDTree(np.array([l[:2] for l in lamps]))
poles = []; wires = []
for f in layer('poles'):
    if f['properties']['kind'] in ('line-pole', 'transformer'): x, y = P(f['geometry']['coordinates']); poles.append([x, y, int(f['properties']['kind'] == 'transformer')])
n_pole = len(poles); T = cKDTree(np.array([p[:2] for p in poles])); D, I = T.query(T.data, k=3)
for i in range(n_pole):
    for d, j in zip(D[i][1:], I[i][1:]):
        if i < j and 8 < d < 42: wires.append([i, int(j)])
walls = [[round((p := f['properties']).get('height_m') or 1.5, 2), max(.18, p.get('thickness_m') or .25), ['wall', 'rail', 'gate', 'fence'].index(p['kind']), [round(v, 2) for c in l.coords for v in c]] for f in layer('walls') for l in [line(f)] if AREA.contains(l) and l.length > 1]
divider = [] # [width, height, 0 kerb 1 planted 2 steel, corners, 1 painted black and yellow]
for (c, w, k, _), l in zip(DIV, middle):
    p = seen_[k][2] if k >= 0 else {}; l = l.intersection(AREA).difference(ZB) # open where people cross
    if k < 0 and not OVER.is_empty: l = l.difference(OVER)
    for l in [q for g in lines(l) for q in pieces(g.simplify(.04))]: divider.append([round(w, 2), p.get('height_m') or (.3 if p.get('kind') == 'divider-planted' else .4), {'divider-planted': 1, 'divider-steel': 2}.get(p.get('kind'), 0), [round(v, 2) for c in l.simplify(.04).coords for v in c], int(p.get('paint', 'black and yellow') != 'plain')])
_ends = [(LineString(list(zip(d[3][::2], d[3][1::2])))) for d in divider]; _tree = STRtree(_ends)
_stub = {i for i, l in enumerate(_ends) if l.length < 2 and len(_tree.query(l, predicate='dwithin', distance=.3)) < 2}; divider = [d for i, d in enumerate(divider) if i not in _stub]; say('stubs of a divider left out', len(_stub)) # what a crossing cut off and nothing goes on from
stops = []; taken = [] # bus shelters: beside the street, their open side to it
for x, y in [P((e['lon'], e['lat']), 'osm') for e in json.load(open(f'{WORK}/osm/things.json'))['elements'] if e['type'] == 'node' and e.get('tags', {}).get('highway') == 'bus_stop'] + [P(f['geometry']['coordinates']) for f in layer('stops-and-stands') if f['properties']['kind'] == 'bus-shelter']:
    q = Point(x, y); i = mainT.nearest(q); l = MS[i]; m = l.interpolate(l.project(q)); d = np.diff(np.array(l.coords), axis=0)[0]; d /= np.hypot(*d); n = np.array([-d[1], d[0]])
    if ROAD.contains(Point(m.x + n[0], m.y + n[1])): n = -n
    if q.distance(m) > 25 or any(math.dist((m.x, m.y), t) < 40 for t in taken): continue
    for s in range(0, 30, 3): # where there is room
        for z in (s, -s):
            c = np.array([m.x, m.y]) + d * z + n * 3.4; b_ = Polygon([c + d * a * 3.1 + n * b * 1.3 for a, b in ((1, 1), (1, -1), (-1, -1), (-1, 1))])
            if not ROAD.intersects(b_) and not len(ALLB.query(b_, predicate='intersects')) and AREA.contains(b_): break
        else: continue
        stops.append([round(c[0], 2), round(c[1], 2), round(math.degrees(math.atan2(-n[0], n[1])), 1)]); taken.append((m.x, m.y)); break
# ================= behind the kerb of the main roads: a covered drain, parking in front of the houses, and one wall without a gap where the houses begin
DRAIN = V_['drain_width']; BACK = KERB + DRAIN; shapely.prepare(FP)
def off_line(k, s, t): # places t metres to the right of a kerb line (away from the street), and the way it runs there
    s = np.atleast_1d(np.asarray(s, float)); L_ = k.length; a, b = (shapely.get_coordinates(shapely.line_interpolate_point(k, np.clip(s + z, 0, L_))) for z in (-.6, .6)); m = shapely.get_coordinates(shapely.line_interpolate_point(k, np.clip(s, 0, L_))); d = b - a; d /= np.hypot(*d.T)[:, None] + 1e-9; return m + np.c_[d[:, 1], -d[:, 0]] * t, d
DEEP = unary_union([k.buffer(FRONT + .2, quad_segs=8) for k in KL] + [ROAD.buffer(V_['wall_small_street'], quad_segs=4), FP.buffer(.3)]).buffer(1).buffer(-1).intersection(AREA.buffer(-3)) # all that is free up to the wall
NOWALL = unary_union([ROAD.buffer(V_['wall_small_street'] - .3)] + [k.buffer(FRONT) for k in KL]) # where the map ends the streets stay open
DEEP = unary_union([Polygon(p.exterior, [r for r in p.interiors if Polygon(r).area > 400]) for p in polys(DEEP) if p.area > 200]).simplify(.05); front_wall = [q for p in polys(DEEP) for r in (p.exterior, *p.interiors) for l in [LineString(r.coords).difference(NOWALL)] for w in getattr(l, 'geoms', [l]) if w.length > .3 for q in pieces(w)]; say('the wall, km', round(sum(q.length for q in front_wall) / 1000, 1))
bays, paved, drops, taken_, told_b = [], [], [], [], Counter(); LT_ = STRtree([Point(l[:2]) for l in lamps]); STT = [Point(t[:2]) for t in stops]; ROADB = ROAD.buffer(.25); shapely.prepare(ROADB); shapely.prepare(DEEP)
for k in kerbs:
    near_ = [int(i) for i in ALLB.query(k, predicate='dwithin', distance=FRONT + 4)]; runs_ = [] # so long is each house along the kerb
    for i in near_:
        s = [k.project(Point(c)) for c in BP[i].exterior.coords]; a, b = max(1.5, min(s)), min(k.length - 1.5, max(s))
        if b - a > 3.5: runs_.append([a, b])
    runs_.sort(); m_ = []
    for a, b in runs_: # houses side by side share one strip, up to 40 m
        if m_ and a < m_[-1][1] + 1 and b - m_[-1][0] < 40: m_[-1][1] = max(b, m_[-1][1])
        else: m_.append([max(a, m_[-1][1] if m_ else a), b])
    for a, b in m_:
        if b - a < 3.5: continue
        def bay(s, long, deep, kind): # one place: behind the drain, or behind the footpath where there is one
            for t in np.arange(BACK + .1, FRONT - deep - .1, .3):
                (p,), (d,) = off_line(k, s, t + deep / 2); n = np.array([d[1], -d[0]]); q = Polygon([p + d * x * long / 2 + n * y * deep / 2 for x, y in ((1, 1), (1, -1), (-1, -1), (-1, 1))])
                if not FP.is_empty and FP.intersects(q): continue
                if ROADB.intersects(q) or not DEEP.contains(q): return False
                if ZB.distance(q) < V_['parking_from_crossing'] or any(o.intersects(q) for o in taken_[-40:]) or len(LT_.query(q, predicate='dwithin', distance=.3)) or any(o.distance(q) < 3.5 for o in STT): return False
                taken_.append(q); bays.append([round(float(p[0]), 2), round(float(p[1]), 2), round(math.degrees(math.atan2(d[0], d[1])) % 360, 1), kind]); told_b[('cars', 'bikes')[kind]] += 1; return True
            return False
        n0 = len(bays); mid = (a + b) / 2; gap = 1.6 # the way in, in the middle
        half = b - mid - gap; bikes = [mid + gap + .5 + i for i in range(int(min(half, max(3, half * .7))))]; car_l = V_['car_bay'][1] + .5; cars = [mid - gap - car_l * (i + .5) for i in range(int((mid - gap - a) / car_l))]; rest = b - (bikes[-1] + .5 if bikes else mid + gap); cars += [b - car_l * (i + .5) for i in range(int((rest - .5) / car_l))]
        for s in cars: bay(s, V_['car_bay'][1], V_['car_bay'][0], 0)
        for s in bikes: bay(s, V_['bike_bay'][0], V_['bike_bay'][1], 1)
        if not cars and mid - gap - a > 2: [bay(mid - gap - .5 - i, V_['bike_bay'][0], V_['bike_bay'][1], 1) for i in range(int(mid - gap - a))]
        if len(bays) > n0:
            s = np.linspace(a, b, max(2, int((b - a) / 2) + 1)); paved.append(Polygon(np.vstack([off_line(k, s, BACK - .1)[0], off_line(k, s, FRONT + .3)[0][::-1]])).buffer(0)); (p,), (d,) = off_line(k, mid, 0)
            if not FP.dwithin(Point(p), 1.5) and not ZB.dwithin(Point(p), 3): drops.append([round(float(p[0]), 2), round(float(p[1]), 2)])
PAVED = unary_union([k.buffer(FRONT + .4, single_sided=False) for k in KL]).intersection(DEEP).difference(ROAD.buffer(.6)).difference(FP); DROPS = STRtree([Point(d) for d in drops]) if drops else STRtree([Point(1e6, 1e6)]); say('parking in front of houses on main roads', dict(told_b), 'low kerbs to drive in', len(drops), 'paved ha', round(PAVED.area / 1e4, 1))
def with_drops(k): # the kerb gets corners where it goes down and up again
    s = sorted({0., k.length, *[k.project(Point(c)) for c in k.coords], *[min(k.length, max(0., k.project(DROPS.geometries[i]) + z)) for i in DROPS.query(k, predicate='dwithin', distance=.6) for z in (-2.5, -1.7, 1.7, 2.5)]}); c = [k.interpolate(v).coords[0] for i, v in enumerate(s) if i == 0 or v - s[i - 1] > .02]; return LineString(c) if len(c) > 1 else k
kerb = [[round(v, 2) for c in q.coords for v in c] for k in kerbs for q in pieces(with_drops(k))]
drain, inlet = [], []; gl = [(P(f['geometry']['coordinates'] if f['geometry']['type'] == 'Point' else f['geometry']['coordinates'][0]), f['properties']) for f in layer('street-things') if f['properties']['kind'] == 'drain' and f['properties'].get('state') != 'gone']
lids = [[round(p[0], 2), round(p[1], 2), {'grate': 0, 'manhole': 1, 'covered': 2, 'open': 3}[q['form']], round(q.get('width_m') or .7, 2), round(q.get('length_m') or q.get('width_m') or .7, 2)] for p, q in gl if q.get('form') in ('grate', 'manhole', 'covered', 'open') and AREA.contains(Point(p))]
for l in lids: x, y = l[:2]; g_ = ed([x + 1, x - 1, x, x], [y, y, y + 1, y - 1]); l += [round(math.degrees(math.atan2(g_[2] - g_[3], g_[0] - g_[1]))), int(not ROAD.contains(Point(x, y)) and (FP.dwithin(Point(x, y), .1) or len(KLT.query(Point(x, y), predicate='dwithin', distance=BACK)) > 0))] # the way they lie, and whether they lie as high as the footpath
for k in kerbs:
    s = np.linspace(0, k.length, max(3, int(k.length / 1.) + 1)); mid = shapely.points(off_line(k, s, KERB + DRAIN / 2)[0]); ok = ~shapely.dwithin(ROAD, mid, DRAIN / 2 - .12) & (~shapely.intersects(FP, mid) if not FP.is_empty else True)
    for u, v in roads.runs(ok):
        if v - u > 1: drain += [[round(w, 2) for c in q.coords for w in c] for q in pieces(with_drops(substring(k, s[u], s[min(v, len(s)) - 1])))]
    # water goes in through an opening in the kerb with a grate before it: never more than so far apart, and one close to each junction (IRC:SP:50-2013, 5.5)
    if k.length < 5: continue
    ends = [2.5, k.length - 2.5] if k.length > 12 else [k.length / 2]; n = max(1, math.ceil((ends[-1] - ends[0]) / (V_['inlet_every'] - 8))) if len(ends) > 1 else 0
    for s in (np.linspace(*ends, n + 1) if n else ends):
        for z in (0, 1.5, -1.5, 3, -3, 3.9, -3.9): # not on a crossing, not where the kerb is low, not beside a recorded one
            t = min(max(s + z, 1), k.length - 1); (p,), (d,) = off_line(k, t, 0); q = Point(p)
            if not ZB.dwithin(q, .8) and not len(DROPS.query(q, predicate='dwithin', distance=3.2)): inlet.append([round(float(p[0]), 2), round(float(p[1]), 2), round(math.degrees(math.atan2(d[0], d[1])) % 360, 1)]); break
say('drains km', round(sum(LineString(np.reshape(q, (-1, 2))).length for q in drain) / 1000, 1), 'inlets', len(inlet), 'recorded lids and grates', Counter(l[2] for l in lids))
near_stop = lambda x, y, r: any(math.dist((x, y), t[:2]) < r for t in stops); trees = [t for t in trees if not near_stop(t[1], t[2], 4)]; lamps = [t for t in lamps if not near_stop(t[0], t[1], 3.6)]
lamps = [t for t in lamps if not gone('lamp', t[0], t[1], 1.5)] + [[*P(g['coordinates']), q.get('arm_deg') or 0, 1 if q.get('double') else 0] for q, g in cor('lamp', 'add')]
say('lamps', len(lamps), 'poles', len(poles), 'wires', len(wires), 'walls', len(walls), 'dividers', len(divider), 'crossings', len(zebra), 'bus stops', len(stops))

# ================= the painted ground: how far from the street edge, how far from a house, water (1 pixel = 1 m, row 0 in the north)
def sdf(d, r): return np.clip(128 + d * 127 / r, 0, 255).astype('uint8')
earth, water = [], []
for e in json.load(open(f'{WORK}/osm/things-city.json'))['elements']:
    t = e.get('tags', {}); g = e.get('geometry')
    if e['type'] != 'way' or not g or len(g) < 4: continue
    q = Polygon([P((c['lon'], c['lat']), 'osm') for c in g]).buffer(0)
    if t.get('natural') == 'water': water.append(q)
    elif t.get('leisure') in ('pitch', 'playground', 'stadium', 'track') or t.get('amenity') in ('parking', 'bus_station', 'marketplace'): earth.append(q)
earth += [Polygon([P(c) for c in f['geometry']['coordinates'][0]]).buffer(0) for f in layer('open-ground')]
img = np.stack([sdf(ED, 5), sdf(edge_of(unary_union([box(X0 - 9, Y0 - 9, X1 + 9, Y1 + 9).difference(DEEP)] if 'houses' in HIDDEN else [p.buffer(0) for p in BP] + earth + [FP]), 2), 5), sdf(edge_of(unary_union(water) if water else Point(1e6, 1e6).buffer(1), 2), 5), sdf(edge_of(PAVED if not PAVED.is_empty else Point(1e6, 1e6).buffer(1)), 5)], -1); Image.fromarray(img).save(OUT + '/ground.bin', 'WEBP', lossless=True, quality=20, method=2, exact=True) # the fourth: paved places in front of the houses

r1 = lambda v: round(float(v), 1); r2 = lambda v: round(float(v), 2); D = lambda n, o: json.dump(o, open(f'{OUT}/{n}.json', 'w'), separators=(',', ':'), ensure_ascii=False)
D('buildings', {f'{i},{j}': v for (i, j), v in sorted(rows.items())}); D('footpaths', {f'{i},{j}': v for (i, j), v in sorted(foot.items())}); D('net', net)
plants = [] # invented: bushes, ferns and grass round the trees, not on streets, footpaths or in houses. [kind, x, y, size]
pl_ = np.repeat(np.array([t[1:3] for t in trees], float), 3, 0); w_, d_ = rng.random(len(pl_)) * 6.283, rng.uniform(.7, 3.2, len(pl_)); pl_ += np.c_[np.cos(w_), np.sin(w_)] * d_[:, None]; ok_ = ed(*pl_.T) > 2.6; ok_[np.unique(ALLB.query(shapely.points(pl_), predicate='dwithin', distance=.7)[0])] = False; pl_ = pl_[ok_]
plants = [[int(k), r1(x), r1(y), r2(s)] for k, (x, y), s in zip(rng.choice(6, len(pl_), p=[.16, .08, .16, .24, .3, .06]), pl_, rng.uniform(.7, 1.25, len(pl_)))]
say('plants', len(plants))
signals = [[*map(r2, P(f['geometry']['coordinates'])), f['properties'].get('faces_deg') or -1, int(f['properties']['kind'] == 'blinker')] for f in layer('poles') if f['properties']['kind'] in ('traffic-signal', 'blinker')] + [[*map(r2, P(g['coordinates'])), q.get('faces_deg', -1), 0] for q, g in cor('signal', 'add')]; say('signals', len(signals))
# police barricades where somebody saw one (Mangalore OSS, drawing code of the places; pictures of 2025): x, y, degrees. One that would stand in a lane or in a house is left out
SEEN_ = [(309.5, 81.6, 83), (193.1, 64.1, 7), (195.2, 64.6, 119), (192.2, 64.9, 110), (-670.2, -1205.6, 262), (-246.6, -70.5, 118), (-256.1, -81.9, 100), (-353.6, -4, 54), (-337.8, -10.4, 86), (-340.6, -27, 29)]
LN_ = unary_union([l['g'].buffer(1.9) for l in lane]); bars_ = [[x, y, a] for x, y, a in SEEN_ if not LN_.contains(Point(x, y)) and not len(ALLB.query(Point(x, y), predicate='dwithin', distance=.5))]; say('barricades', len(bars_), 'recorded', len(SEEN_))
flat_ = lambda q: [round(v, 2) for c in q.coords for v in c]; line_ = lambda v: LineString(list(zip(v[::2], v[1::2])))
walls = [[*w[:3], flat_(q), *w[4:]] for w in walls for q in pieces(line_(w[3]))] # each piece in its own square, like the dividers
D('things', {'signals': signals, 'plants': plants, 'kit': kit, 'trees': [[k, r1(x), r1(y), r2(s)] for k, x, y, s in trees], 'lamps': [[r2(x), r2(y), int(a), k] for x, y, a, k in lamps], 'poles': [[r2(x), r2(y), k] for x, y, k in poles], 'wires': wires, 'walls': walls, 'dividers': divider, 'zebra': zebra, 'dash': dash, 'walk': [[r2(v) for c in l.simplify(.1).coords for v in c] for l in walk], 'side': [[r2(v) for c in l.simplify(.15).coords for v in c] for l in side_], 'barricades': bars_, 'drains': drain, 'inlets': inlet, 'lids': lids, 'drops': drops, 'bays': bays, 'front': [flat_(q) for q in front_wall], 'stops': stops, 'kerbs': kerb})
D('city', {'hidden': HIDDEN, 'kerb_m': KERB, 'drain_m': DRAIN, 'about': 'Made by tools/make_city.py. © OpenStreetMap contributors; Mangalore OSS contributors; outlines and heights: Google Open Buildings; ground: GEM-15 v1.1, made by Google, CC BY 4.0, joined with the measured road; tree heights: Meta and WRI. This folder is under the Open Database Licence 1.0', 'zero': [LO, LA], 'x0': X0, 'y0': Y0, 'chunks': [NX, NY], 'chunk_m': CH, 'grid_m': GR, 'grid': [len(gx), len(gy)]})
for f in sorted(os.listdir(OUT)): say('  ', f, os.path.getsize(f'{OUT}/{f}') // 1024, 'KB')
D('streets', {'about': 'For tools/map_editor: the streets before they are joined and moved onto the measured road. [id, class, name, width, one-way, corners, width corrected by hand]. main: the measured road [corners, metres to the left, to the right, 1 if the width is measured and not estimated]', 'streets': RAW, 'main': [[[r2(v) for c in l.coords for v in c], r2(a), r2(b), int(p.get('basis_width') == 'measured')] for l, a, b, p in up], 'kit': KIT})
D('conflicts', clash); say('in the way of street or kerb', dict(Counter((q['kind'], 'recorded' if q['seen'] else 'from pictures', 'cut' if q.get('left') else 'gone') for q in clash)), 'metres cut from houses', round(sum(q.get('lost', 0) for q in clash)), 'm2, trees that can be moved', sum(bool(q.get('to')) for q in clash))
if COR: say('corrections used:', dict(used_c), 'of', len(COR))
