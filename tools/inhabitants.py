# /// script
# dependencies = ["numpy", "scipy", "shapely"]
# ///
"""The people who live in the city, all made up.   uv run tools/inhabitants.py    after tools/buses.py
In:  data/traffic/people.json (numbers and where they are from) | data/traffic/buses.json (schools, hospitals) | data/city/net.json, buildings.json, buses.json, places.json
Out: data/city/people.json, people.bin (for the game: scripts/inhabitants.gd)
1. Doors: every house gets a place at the street.   2. Households in the houses, by floor.   3. Work, school and the way there, as in the census: so many on foot, by bus ..., so far away. What is too far for the map lies behind a gate at its edge.
4. The way from every street to every other one, so that the game never has to look for it."""
import json, math, os, gzip
from collections import defaultdict
import numpy as np
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import connected_components, dijkstra
from scipy.spatial import cKDTree
import shapely
HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); F = lambda *p: os.path.join(HERE, *p); J = lambda *p: json.load(open(F(*p)))
P, B, R, NET, BUS, AREAS = J('data/traffic/people.json'), J('data/traffic/buses.json'), J('data/traffic/rules.json'), J('data/city/net.json')['lanes'], J('data/city/buses.json'), J('data/city/places.json')['places']; rnd = np.random.default_rng(11); N = len(NET)
KIND = ['home', 'work', 'shop', 'learn', 'hospital', 'worship', 'green', 'gate', 'eat', 'bar', 'film']; ROLE = ['small', 'pupil', 'college', 'home', 'day', 'shop', 'early', 'late']; MODE = ['', 'foot', 'bus', 'two', 'car', 'auto']; NONE = 65535
pts = [np.array(l[8]).reshape(-1, 2) for l in NET]; seg = [np.hypot(*np.diff(p, axis=0).T) for p in pts]; long = np.array([s.sum() for s in seg]); rank = np.array([l[2] for l in NET]); shut = np.array([l[9] for l in NET], bool)
_, part_ = connected_components(csr_matrix((np.ones(sum(len(l[7]) for l in NET)), ([i for i, l in enumerate(NET) for _ in l[7]], [t[0] for l in NET for t in l[7]])), shape=(N, N)), connection='strong'); round_ = part_ == np.bincount(part_).argmax() # from each of these lanes one can drive to each other one; the rest are closed, or only lead in from the edge of the map

# ---------- 1. doors: the lane that passes with the house on its left, and how far along
own, at, dirs, along = [], [], [], []
for i in range(N):
    if shut[i] or not round_[i] or long[i] < 9: continue
    n = max(1, int(long[i] / 6)); f = np.r_[0, np.cumsum(seg[i])]
    for s in np.linspace(4, long[i] - 4, n + 1): q = [np.interp(s, f, pts[i][:, c]) for c in (0, 1)]; k = min(int(np.searchsorted(f, s, 'right')) - 1, len(seg[i]) - 1); own.append(i); at.append(q); dirs.append((pts[i][k + 1] - pts[i][k]) / max(seg[i][k], 1e-9)); along.append(s)
own, at, dirs, along = map(np.array, (own, at, dirs, along)); tree = cKDTree(at)
def door(x, y):
    d, k = tree.query((x, y), 24); v = np.array([x, y]) - at[k]; left = dirs[k][:, 0] * v[:, 1] - dirs[k][:, 1] * v[:, 0] > 0; j = k[np.argmin(d + np.where(left, 0, 14))]; return int(own[j]), float(along[j])
place = []; index = {} # [kind, x, y, lane, s]
def put(kind, x, y): place.append((KIND.index(kind), x, y, *door(x, y))); return len(place) - 1
poly = [(k, shapely.Polygon(np.array(q).reshape(-1, 2)).buffer(0)) for k, _, q in AREAS if len(q) > 5]; busy = shapely.STRtree([g for _, g in poly]); homes, hw, works, ww, shops, sw = [], [], [], [], [], []; floor_all = 0
for key, rows in J('data/city/buildings.json').items():
    cx, cy = (int(v) for v in key.split(','))
    for b in rows:
        q = np.array(b[5:]).reshape(-1, 2) / 10.; a = abs(np.dot(q[:, 0], np.roll(q[:, 1], 1)) - np.dot(q[:, 1], np.roll(q[:, 0], 1))) / 2
        if a < 22: continue
        x, y = q.mean(0) + (-1408 + cx * 128, -2240 + cy * 128); f = a * b[1] ** .8; kinds = {poly[i][0] for i in busy.query(shapely.Point(x, y), predicate='within')}; lane, _ = door(x, y); part = P['work']['at_rank'][rank[lane]]
        if kinds & {'learn', 'hospital', 'worship', 'public', 'trade'}: part = 1.
        if part < 1: homes.append(put('home', x, y)); hw.append(f * (1 - part))
        if part > .2: k = put('work', x, y); works.append(k); ww.append(f * part)
        if part > .2 and not kinds & {'learn', 'hospital', 'worship'}: shops.append(put('shop', x, y)); sw.append(min(a, 600) * part)
hw, ww, sw = (np.array(v) / sum(v) for v in (hw, ww, sw)); S = B['groups']['student']; learn = [(put('learn', s[0], s[1]), s[2], s[3], s[4]) for s in S['schools']]; college = [put('learn', *c) for c in S['colleges']]
beds = [(put('hospital', h[0], h[1]), h[3] or B['groups']['hospital']['beds_else']) for h in B['groups']['hospital']['at']]; mid = lambda q: np.array(q).reshape(-1, 2).mean(0)
other = {k: [put(k, *mid(q)) for a, _, q in AREAS if a == k] for k in ('worship', 'green')}; gates = [put('gate', *g[:2]) for g in R['gates']['at']]; gw = np.array([g[2] for g in R['gates']['at']], float)
for k in ('eat', 'bar', 'film'):
    for q in J('data/city/evening.json')[k]:
        if tree.query(q)[0] < 120: put(k, *q)
XY = np.array([p[1:3] for p in place])
print('doors', len(place), {k: sum(p[0] == i for p in place) for i, k in enumerate(KIND)})

# ---------- 2. households
people = P['number']['people']; H = round(people / P['number']['household']); lives = rnd.choice(homes, H, p=hw); size = 1 + rnd.binomial(9, (P['number']['household'] - 1) / 9, H); hh = np.repeat(np.arange(H), size)[:people]; people = len(hh); home = lives[hh]; r = P['roles']
role = np.full(people, 3); u = rnd.random(people); first = np.r_[True, hh[1:] != hh[:-1]]; cut = np.cumsum([r['small'], r['pupil'], r['college'], r['worker']]) / (1 - .5 * first.mean()) # the first of each household is grown up
for k, a, b in ((0, 0, cut[0]), (1, cut[0], cut[1]), (2, cut[1], cut[2])): role[~first & (u >= a) & (u < b)] = k
grown = np.nonzero(role == 3)[0]; w = rnd.choice(grown, min(len(grown), round(people * r['worker'])), replace=False); T = P['work']['times']; kind = rnd.choice(4, len(w), p=np.array([t[1] for t in T]) / sum(t[1] for t in T)); role[w] = 4 + kind
begin, hours = np.zeros(people), np.zeros(people); t = np.array([t[2:] for t in T], float)[kind]; begin[w] = rnd.uniform(t[:, 0], t[:, 1]); hours[w] = rnd.uniform(t[:, 2], t[:, 3])
car = rnd.random(H) < P['own']['car']; two = rnd.random(H) < P['own']['two']; own_ = np.where(car, 2, np.where(two, 1, 0))[hh]; own_[role < 3] = 0

# ---------- 3. where to, and how
mode, work, bus = np.zeros(people, int), np.full(people, NONE), np.full(people, NONE); W = P['way']; M = np.array([np.array(W['people'][m], float) * P['since'][m] for m in MODE[1:]]); travel = 1 - W['no_travel'] / 362958; stops = np.array([s[2:4] for s in BUS['stops']], float); ways = {}
def line(a, b, out): # [line, gets on, gets off] with the shortest walk at both ends; out: gets off beyond the edge of the map
    best = None
    for k, l in enumerate(BUS['runs']):
        z = [int(v) for v in l['stops']]
        if not z: continue
        i = int(np.argmin(np.hypot(*(stops[z] - a).T))); d = float(np.hypot(*(stops[z[i]] - a)))
        if d > 1100: continue
        if out:
            e = pts[int(l['lanes'][-1])][-1]; c = d + .5 * float(np.hypot(*(e - b))); j = -1
            if np.hypot(*(e - b)) > 900: continue
        else:
            if i + 1 >= len(z): continue
            j = z[i + 1 + int(np.argmin(np.hypot(*(stops[z[i + 1:]] - b).T)))]; e = float(np.hypot(*(stops[j] - b)))
            if e > 1100: continue
            c = d + e
            if c > P['speed']['worth'] * float(np.hypot(*(a - b))): continue # walks nearly as far as without a bus
        if best is None or c < best[0]: best = (c, k, z[i], j)
    return best and best[1:]
def into(b, a): # the same from beyond the edge: gets on out there, gets off near a
    best = None
    for k, l in enumerate(BUS['runs']):
        z = [int(v) for v in l['stops']]; e = float(np.hypot(*(pts[int(l['lanes'][0])][0] - b)))
        if not z or e > 900: continue
        i = int(np.argmin(np.hypot(*(stops[z] - a).T))); d = float(np.hypot(*(stops[z[i]] - a)))
        if d < 1100 and (best is None or d + .5 * e < best[0]): best = (d + .5 * e, k, -1, z[i])
    return best and best[1:]
known = {}
def by_bus(h, w): # there and back
    a, b = XY[h], XY[w]; out = place[w][0] == 7; key = (tuple((a // 60).astype(int)), w)
    if key not in known: x = line(a, b, out); y = (into(b, a) if out else line(b, a, False)) if x else None; known[key] = ways.setdefault((*x, *y), len(ways)) if x and y else NONE
    return known[key]
far_gate = lambda a: gates[rnd.choice(len(gates), p=(lambda q: q / q.sum())(gw * np.exp(-np.hypot(*(XY[gates] - a).T) / 1500)))]; WX = XY[works]; bigbeds = np.array([b for _, b in beds], float); staff = sum(b for _, b in beds) * B['groups']['hospital']['staff_per_bed'] * .25
for p in w:
    a = XY[home[p]]
    if rnd.random() > travel: work[p] = home[p]; continue
    c = rnd.choice(M.size, p=(M / M.sum()).ravel()); m, k = divmod(int(c), M.shape[1]); lo, hi = ((60, 1000), (1000, 5000))[k] if k < 2 else (9e9, 9e9); d = np.hypot(*(WX - a).T); q = ww * ((d > lo) & (d < hi)); share = 1. if k == 0 else min(1., q.sum() * 2) # what lies in the map of the ring from 1 to 5 km, the rest is outside
    if k < 2 and q.sum() > 0 and rnd.random() < share: work[p] = works[rnd.choice(len(works), p=q / q.sum())]
    else: work[p] = far_gate(a)
    mode[p] = m + 1
hosp = rnd.choice(w[(mode[w] > 0)], round(min(staff, len(w) * .06)), replace=False); work[hosp] = rnd.choice([b for b, _ in beds], len(hosp), p=bigbeds / bigbeds.sum()); shift = rnd.choice(3, len(hosp), p=[.45, .3, .25]); begin[hosp] = np.array([7, 13, 19])[shift]; hours[hosp] = 7
hour = lambda v, e: int(v[:2]) + int(v[3:]) / 60 if v else e
for p in np.nonzero(role == 1)[0]:
    d = np.hypot(*(XY[[l[0] for l in learn]] - XY[home[p]]).T); q = np.array([l[1] for l in learn]) * np.exp(-d / 500); l = learn[rnd.choice(len(learn), p=q / q.sum())]; work[p] = l[0]; begin[p] = hour(l[2], 8.75) - .1; hours[p] = hour(l[3], 15.5) - begin[p]
for p in np.nonzero(role == 2)[0]:
    d = np.hypot(*(XY[college] - XY[home[p]]).T); q = np.exp(-d / 900); work[p] = college[rnd.choice(len(college), p=q / q.sum())]; begin[p] = P['school']['college'][0] + rnd.choice([-.5, 0, .5]); hours[p] = P['school']['college'][1] + rnd.choice([-1, 0, 1])
for p in np.nonzero((role == 1) | (role == 2))[0]: mode[p] = 1 if np.hypot(*(XY[work[p]] - XY[home[p]])) < P['school']['walk'] * 1000 else 2
no = 0
for p in np.nonzero(mode == 2)[0]:
    bus[p] = by_bus(home[p], work[p])
    if bus[p] == NONE: mode[p] = 1 if np.hypot(*(XY[work[p]] - XY[home[p]])) < 1500 else 5; no += 1
for p in np.nonzero((mode == 1) & (work != NONE))[0]:
    if np.hypot(*(XY[work[p]] - XY[home[p]])) > 3000: mode[p] = 5
print('people', people, 'households', H, {k: int((role == i).sum()) for i, k in enumerate(ROLE)}); print('to work and school', {k: int((mode == i).sum()) for i, k in enumerate(MODE)}, 'no fitting bus', no, 'out of the map', int(np.isin(work, gates).sum()), 'bus ways', len(ways))

# ---------- 4. ways: from every lane to every lane, and from every junction to every junction on foot
ta, tb, tk = (np.array(x) for x in zip(*[(i, t[0], t[1]) for i, l in enumerate(NET) for t in l[7]])); v = np.array(R['road']['speed'])[rank]; cost = long / v + np.where(tk == 0, 1., np.where(tk == 1, 3., 8.)).mean(); back = csr_matrix(((long / v)[tb] + np.where(tk == 0, 1., np.where(tk == 1, 3., 8.)) + 1e5 * shut[tb], (tb, ta)), shape=(N, N))
d, pre = dijkstra(back, return_predecessors=True); drive = np.full((N, N), 255, np.uint8) # row: from, column: to
for a in range(N):
    for k, t in enumerate(NET[a][7]): drive[a, pre[:, a] == t[0]] = k
assert (drive[round_][:, round_] == 255).sum() == round_.sum(), 'some streets cannot be reached'
nJ = max(max(l[0], l[1]) for l in NET) + 1; edge = {}
for i, l in enumerate(NET):
    if l[0] != l[1] and (l[0], l[1]) not in edge: edge[(l[0], l[1])] = i
near = [[] for _ in range(nJ)]
for a, b in sorted({(min(e), max(e)) for e in edge}): near[a].append([b, edge.get((a, b), -1), edge.get((b, a), -1)]); near[b].append([a, edge.get((b, a), -1), edge.get((a, b), -1)])
fr = [a for a in range(nJ) for _ in near[a]]; to = [n[0] for a in near for n in a]; ln = [long[n[1] if n[1] >= 0 else n[2]] + 4 for a in near for n in a]; g = csr_matrix((ln, (fr, to)), shape=(nJ, nJ)); _, pre = dijkstra(g, return_predecessors=True); foot = np.full((nJ, nJ), 255, np.uint8)
for a in range(nJ):
    for k, n in enumerate(near[a]): foot[a, pre[:, a] == n[0]] = k
# ---------- 5. how old everybody is on 1 January 2025, and how a life goes on
L, G = P['life'], P['ages']; r2 = np.random.default_rng(23); die = np.zeros(111); end = [a for a, _ in L['dies'][1:]] + [85]; die[0] = L['baby'] # in each year of a life
for (a, q), b in zip(L['dies'], end): die[a:b] = 1 - (1 - q) ** (1 / (b - a))
lo, hi = .02, .3 # after 85 it rises by 9 % a year, from where those years come out that are left
for _ in range(50): m = (lo + hi) / 2; die[85:] = np.minimum(1, m * 1.09 ** np.arange(26)); lo, hi = (m, hi) if np.cumprod(1 - die[85:]).sum() + .5 > L['left_at_85'] else (lo, m)
die[110] = 1; lives_ = np.r_[1, np.cumprod(1 - die[:-1])]; old = lives_[60:100] / lives_[60:100].sum(); drives = (own_ > 0) | np.isin(mode, (3, 4)); u = r2.random(people); age = np.select([role == 0, role == 1, role == 2], [u * 6, 6 + u * 12, 18 + u * 5], 20 + u * 40)
wk = role > 3; age[wk] = 19 + u[wk] * 41; late = wk & (r2.random(people) < G['old_at_work']); age[late] = 60 + u[late] * 10; far_ = (role == 3) & (r2.random(people) < G['old_at_home']); age[far_] = 60 + r2.choice(40, far_.sum(), p=old) + u[far_]
young = old[:G['drives_until'] - 60]; k = far_ & drives; age[k] = 60 + r2.choice(len(young), k.sum(), p=young / young.sum()) + u[k]; born = np.round(age * 365.25); give = np.zeros(111)
for (a, q), (b, _) in zip(L['born'], L['born'][1:]): give[a:b] = q / 2
year = (role == 1).sum() / 12; job = (wk & ~late).sum() / ((wk & ~late).sum() + ((role == 3) & ~far_).sum())
life = {'die': [round(float(v), 6) for v in die], 'give': give.tolist(), 'college': round(float((role == 2).sum() / 5 / year), 3), 'job': round(float(job), 3)}; print('ages', np.histogram(age, [0, 6, 18, 60, 75, 110])[0], 'deaths a year for 1000', round(float(die[np.minimum(age.astype(int), 110)].mean() * 1000), 1), 'births', round(float(give[np.minimum(age.astype(int), 110)].mean() * 1000), 1), life['college'], life['job'])
A = np.array([p[0] for p in place]); cols = [A.astype('u1'), np.round(XY[:, 0] * 10).astype('<i2'), np.round(XY[:, 1] * 10).astype('<i2'), np.array([p[3] for p in place], '<u2'), np.array([p[4] * 10 for p in place]).astype('<u2'),
    home.astype('<u2'), work.astype('<u2'), bus.astype('<u2'), role.astype('u1'), mode.astype('u1'), np.round(begin * 10).astype('u1'), np.round(hours * 10).astype('u1'), own_.astype('u1'), born.astype('<u2'), drive, foot]
assert len(place) < NONE; raw = b''.join(c.tobytes() for c in cols); open(F('data/city/people.bin'), 'wb').write(gzip.compress(raw, 9, mtime=0)); D = P['day']
json.dump({'about': 'Made by tools/inhabitants.py from data/traffic/people.json. Everybody is made up. people.bin: places (kind, x, y, lane, metres), people (home, work, bus way, role, mode, begins, hours, own vehicle, days lived before 2025), ways of vehicles, ways on foot.', 'raw': len(raw), 'places': len(place), 'people': people, 'lanes': N, 'junctions': nJ, 'near': near, 'kinds': KIND, 'roles': ROLE, 'modes': MODE, 'bus': [list(map(int, k)) for k in ways], 'gates': gates, 'day': {k: v for k, v in D.items() if not k.endswith('_is') and k != 'how'}, 'speed': {k: v for k, v in P['speed'].items() if isinstance(v, (int, float))}, 'names': P['names']['first'], 'ages': {k: v for k, v in P['ages'].items() if not isinstance(v, str)}, 'life': life, 'moves': {k: v for k, v in P['moves'].items() if not isinstance(v, str)}, 'out': {k: v for k, v in P['out'].items() if not isinstance(v, str)}}, open(F('data/city/people.json'), 'w'), separators=(',', ':'))
print('people.bin', os.path.getsize(F('data/city/people.bin')) // 1024, 'kB, open', len(raw) // 1024, 'kB; people.json', os.path.getsize(F('data/city/people.json')) // 1024, 'kB')
