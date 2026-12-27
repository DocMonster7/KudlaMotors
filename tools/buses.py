# /// script
# dependencies = ["numpy", "pillow", "scipy"]
# ///
"""Buses, their passengers and the people on foot, for every hour of a year.   uv run tools/buses.py    after tools/traffic.py
In:  data/traffic/buses.json, rules.json, rain-2025.json | data/city/net.json, buildings.json      Out: data/city/buses.json (for the game) | data/traffic/buses-report.json
1. Every line is laid on the lanes: the quickest way through its places.   2. How often it runs is changed as little as possible until the counted buses fit.
3. Passengers: students and hospital workers from the places where they learn and work, everybody else so that the buses are as full as assumed.   4. The year, hour by hour."""
import json, math, os, sys, datetime as dt
from collections import defaultdict
import numpy as np
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra
HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); F = lambda *p: os.path.join(HERE, *p); J = lambda *p: json.load(open(F(*p)))
B, R = J('data/traffic/buses.json'), J('data/traffic/rules.json'); NET = J('data/city/net.json'); NAMES, NET = NET['names'], NET['lanes']; N = len(NET); say = lambda *a: print(*a, flush=True)
pts = [np.array(l[8]).reshape(-1, 2) for l in NET]; seg = [np.hypot(*np.diff(p, axis=0).T) for p in pts]; long = np.array([s.sum() for s in seg]); rank = np.array([l[2] for l in NET]); shut = np.array([l[9] for l in NET], bool)
def near(i, q): # metres from a lane to a place, and how far along that is
    p = pts[i]; e = np.diff(p, axis=0); t = np.clip(((q - p[:-1]) * e).sum(1) / (e ** 2).sum(1).clip(1e-9), 0, 1); d = np.hypot(*(p[:-1] + t[:, None] * e - q).T); k = int(d.argmin()); return float(d[k]), float(seg[k][:0].sum() + seg[i][:k].sum() + t[k] * seg[i][k])
def lanes_at(x, y, way, r=11):
    o = []
    for i in range(N):
        d, s = near(i, np.array([x, y], float))
        if d > r: continue
        k = min(int(np.searchsorted(np.cumsum(seg[i]), s)), len(seg[i]) - 1); e = pts[i][k + 1] - pts[i][k]
        if abs((math.degrees(math.atan2(e[0], e[1])) - way + 180) % 360 - 180) < 40: o.append(i)
    return o
# ---------- 1. the ways
ta, tb, tk = (np.array(x) for x in zip(*[(i, t[0], t[1]) for i, l in enumerate(NET) for t in l[7]])); wide = np.array([l[3] for l in NET]) # a bus stays on the big streets
cost = long * np.array([1, 1.1, 2.2, 9.])[rank] * np.where(wide < 5.5, 3, 1) + 1e6 * shut; C = {c['id']: sorted({i for a in c['at'] for i in lanes_at(*a)}) for c in R['counts']['roads']}
mid = np.array([p[len(p) // 2] for p in pts])
for x0, y0, x1, y1 in B['avoid']['boxes']: cost[(mid[:, 0] > x0) & (mid[:, 0] < x1) & (mid[:, 1] > y0) & (mid[:, 1] < y1)] *= B['avoid']['times']
pair_ = {}
for i, l in enumerate(NET): cost[i] += 40 * ((l[6], l[0], l[1]) in pair_); pair_.setdefault((l[6], l[0], l[1]), i) # of two lanes side by side the first is the left one: there the stops are
LEFT = set(pair_.values())
T = csr_matrix((cost[tb] + np.where(tk == 0, 2, 25), (ta, tb)), shape=(N, N))
D, PRE = {}, {}
def way(a, b): # the cheapest way from any lane of a to any lane of b
    best = None
    for i, w in a:
        if i not in D: D[i], PRE[i] = dijkstra(T, indices=i, return_predecessors=True)
        for j, v in b:
            c = D[i][j] + w + v
            if np.isfinite(c) and (best is None or c < best[0]): best = (c, i, j)
    if best is None: return None
    _, i, j = best; p = [j]
    while p[-1] != i: p.append(int(PRE[i][p[-1]]))
    return p[::-1]
big = np.nonzero(~shut & (rank <= 2) & (long > 9))[0]
def at(name, r=70): q = np.array(B['points'][name], float); d = sorted((near(i, q)[0], int(i)) for i in big); return [(i, x * 4) for x, i in d if x < max(r, d[0][0] + 30)][:14]
def lay(via):
    full = [i for i in at(via[0])]; p = []
    # dynamic: keep every lane of each place, then the cheapest chain
    state = {i: (w, [i]) for i, w in full}
    for v in via[1:]:
        new = {}
        for j, w in at(v):
            for i, (c, q) in state.items():
                r = way([(i, 0)], [(j, 0)])
                if r and (j not in new or c + D[i][j] + w < new[j][0]): new[j] = (c + D[i][j] + w, q + r[1:])
        state = new
    return min(state.values(), key=lambda s: s[0])[1] if state else None
runs = []
for l in B['lines']['list']:
    for back in (0, 1):
        p = lay(l['via'][::-1] if back else l['via']); assert p, l['id']
        runs.append({'id': l['id'] + ('b' if back else 'a'), 'line': l, 'kind': l['kind'], 'lanes': p, 'km': float(long[p].sum()) / 1000, 'crow': float(np.hypot(*(pts[p[0]][0] - pts[p[-1]][-1]))) / 1000, 'day': float(l['day'])})
        say(runs[-1]['id'], l['dest'], round(runs[-1]['km'], 1), 'km, straight', round(runs[-1]['crow'], 1), 'twice on a lane:', len(p) - len(set(p))); '--show' in sys.argv and say('    ', ' > '.join(dict.fromkeys(f'{NAMES[NET[i][5]]}' for i in p)))
# ---------- 2. how often
hit = {}
for k, ls in C.items():
    s = set(ls) | {i for i in range(N) for j in ls if NET[i][6] == NET[j][6] and NET[i][0] == NET[j][0]}; hit[k] = [n for n, r in enumerate(runs) if s & set(r['lanes'])]
day = np.array([r['day'] for r in runs]); first = day.copy(); want = B['counts']['day']; left = [k for k in want if not hit[k]]
for _ in range(400):
    for k, n in want.items():
        if hit[k]: day[hit[k]] *= (n / day[hit[k]].sum()) ** .3
    day = np.clip(day, first * .2, first * 3)
    for i in range(0, len(day), 2): day[i:i + 2] = day[i:i + 2].mean() # as many back as there
fit = {k: [n, round(float(day[hit[k]].sum())) if hit[k] else 0] for k, n in want.items()}; say('buses a day, counted and here', fit, '| no line there:', left)
for r, d in zip(runs, day): r['day'] = float(d)
# ---------- stops: on the lane beside the recorded place, not in the mouth of a junction (parking there is forbidden up to 50 m, Regulation 22; stops keep 20 m)
from PIL import Image
C_ = json.load(open(F('data/city/city.json'))); E_ = (np.asarray(Image.open(F('data/city/ground.bin')).convert('RGB')).astype(float)[..., 0] - 128) / 127 * 5
def kerb_(k, s): # metres from the lane to the edge of the road on its left, 12 at most: people have to be able to stand there
    f = np.r_[0, np.cumsum(seg[k])]; p, q = (np.array([np.interp(v, f, pts[k][:, c]) for c in (0, 1)]) for v in (max(0, s - .5), min(f[-1], s + .5))); d = (q - p) / (np.hypot(*(q - p)) + 1e-9)
    for t in np.arange(0, 12, .5):
        x, y = p + np.array([-d[1], d[0]]) * t; r, c = int(C_['y0'] + C_['chunks'][1] * C_['chunk_m'] - y), int(x - C_['x0'])
        if not (0 <= r < E_.shape[0] and 0 <= c < E_.shape[1]) or E_[r, c] > 0: return t
    return 12.
used = sorted({i for r in runs for i in r['lanes']}); S, on = [], {}; far = []
for x, y in B['stops']['at']:
    q = np.array([x, y], float); o = sorted((near(i, q)[0], i) for i in used if i in LEFT and near(i, q)[0] < 45 and long[i] > 38)
    if not o: far.append([x, y]); continue
    done = set()
    for d, i in o:
        way_ = (NET[i][6], NET[i][0]) # each direction of a street once, in its left lane
        if way_ in done or d > o[0][0] + 14: continue
        k = i; side = near(k, q)[1]; s = float(np.clip(side, min(18, long[k] / 2), max(long[k] - 22, long[k] / 2)))
        s = min((v for v in np.arange(8., long[k] - 4, 2.) if max(kerb_(k, v - b) for b in (0, 3, 6)) < 5), key=lambda v: abs(v - s), default=s) # where the lane runs beside the kerb, not beside the open mouth of a junction
        if any(a['lane'] == k and abs(a['s'] - s) < 60 for a in S): done.add(way_); continue
        done.add(way_); S.append({'lane': int(k), 's': round(s, 1), 'edge': way_, 'at': [round(float(np.interp(s, np.r_[0, np.cumsum(seg[k])], pts[k][:, c])), 1) for c in (0, 1)]})
for r in runs:
    r['stops'] = []; n = 0
    for i in r['lanes']:
        for z, a in enumerate(S):
            if a['edge'] == (NET[i][6], NET[i][0]) and z not in r['stops']: r['stops'].append(z)
    step = B['kinds'][r['kind']]['stops']; r['stops'] = r['stops'][::step] if step > 1 else r['stops']
say('stops', len(S), 'recorded places without a line near them', len(far), far); say('stops of each line', {r['id']: len(r['stops']) for r in runs})
# ---------- 3. passengers: from or to a stop, the other end somewhere on the same line
nS = len(S); sp = np.array([a['at'] for a in S], float); f = np.array([r['day'] for r in runs]); serve = [[k for k, r in enumerate(runs) if z in r['stops']] for z in range(nS)]; ok = np.array([bool(s) for s in serve])
legs = []; first_leg = []
for k, r in enumerate(runs): first_leg.append(len(legs)); legs += [(k, j) for j in range(len(r['stops']) + 1)]
nL = len(legs); TO, FROM = np.zeros((nS, nL)), np.zeros((nS, nL)); ON, OFF = np.zeros((2, nS, nS)), np.zeros((2, nS, nS)); wo = B['groups']['other']['outside'] # load on every leg for one passenger to / from a stop
for z in range(nS):
    if not ok[z]: continue
    w = f[serve[z]] / f[serve[z]].sum()
    for k, wk in zip(serve[z], w):
        s = runs[k]['stops']; j = s.index(z); g = first_leg[k]
        up = np.r_[wo, np.full(j, .3)]; up /= up.sum() # where those who get off here got on: before the first stop, or at one of the stops before
        for a, u in enumerate(up): TO[z, g + a: g + j + 1] += wk * u; ON[0, z, s[a - 1]] += wk * u * (a > 0)
        m = len(s) - 1 - j; dn = np.r_[np.full(m, .3), wo]; dn /= dn.sum()
        for a, u in enumerate(dn): FROM[z, g + j + 1: g + j + 2 + a] += wk * u; (OFF[1, z].__setitem__(s[j + 1 + a], OFF[1, z, s[j + 1 + a]] + wk * u) if a < m else None)
    OFF[0, z, z] = 1; ON[1, z, z] = 1
def spread(x, y, n, r=700): # to the stops near by, the nearer the more
    d = np.hypot(*(sp - (x, y)).T); w = np.where(ok, np.exp(-d / 220), 0) * (d < r); return n * w / w.sum() if w.sum() > 0 else np.zeros(nS)
G = B['groups']; H = 24; dem = {g: np.zeros((2, H, nS)) for g in ('student', 'hospital', 'visitor', 'other')}; lost = 0; hh = lambda t: int(t[:2]) + int(t[3:]) / 60 if t else None
g = G['student']
for x, y, n, a, b, _ in g['schools'] + [[*c, g['college'], '', '', ''] for c in g['colleges']]:
    college = [x, y] in g['colleges']; k = n * (g['college_bus'] if college else g['bus'] * g['public']); v = spread(x, y, k); lost += k - v.sum(); a = hh(a) or (9.0 if college else 8.75); b = hh(b) or (15.75 if college else 15.5)
    for t, d, m in ((a - .55, 0, 1), (b + .2, 1, .75), (b + 1.5, 1, .25)): h = int(t); u = t - h; dem['student'][d, h] += v * m * (1 - u); dem['student'][d, h + 1] += v * m * u
g = G['hospital']
for x, y, _, beds in g['at']:
    beds = beds or g['beds_else']; v = spread(x, y, beds * g['staff_per_bed'] * g['bus'] * .72) # of the staff 72 % work on a given day
    for h, m in g['shifts']: dem['hospital'][0, h] += v * m; dem['hospital'][1, (h + g['long_h']) % 24] += v * m
    v = spread(x, y, beds * g['visitors_per_bed'] * g['visitors_bus'])
    for h, m in zip(range(8, 19), [.1, .17, .17, .13, .08, .04, .04, .06, .09, .08, .04]): dem['visitor'][0, h] += v * m; dem['visitor'][1, h + 1] += v * m
floor = np.zeros(nS); land = []
for key, rows in J('data/city/buildings.json').items():
    cx, cy = (int(v) for v in key.split(','))
    for b in rows: q = np.array(b[5:]).reshape(-1, 2) / 10.; a = abs(np.dot(q[:, 0], np.roll(q[:, 1], 1)) - np.dot(q[:, 1], np.roll(q[:, 0], 1))) / 2; land.append([*(q.mean(0) + (-1408 + cx * 128, -2240 + cy * 128)), a * b[1] / 1000])
land = np.array(land); O_ = np.zeros(nS)
for z in range(nS): O_[z] = land[np.hypot(*(land[:, :2] - sp[z]).T) < 250, 2].sum() ** .7 * sum(f[serve[z]]) ** .5 if ok[z] else 0
O_ /= O_.sum(); g = G['other']; to, fr = np.array(g['to']) / sum(g['to']), np.array(g['from']) / sum(g['from'])
share = np.array(B['by_hour']['share']) / 100; share /= share.sum(); legkm = np.array([runs[k]['km'] / (len(runs[k]['stops']) + 1) for k, _ in legs]); trips = np.array([f[k] for k, _ in legs]); cap = np.array([B['kinds'][runs[k]['kind']]['full'] for k, _ in legs])
load = lambda d: d[0] @ TO + d[1] @ FROM
known = sum(load(dem[k]) for k in ('student', 'hospital', 'visitor')); unit = load(np.stack([to[:, None] * O_, fr[:, None] * O_])); need = ((g['average_load'] - g['through']) * trips * legkm).sum(); n = max(0., (need - (known.sum(0) * legkm).sum()) / (unit.sum(0) * legkm).sum()); dem['other'] = np.stack([to[:, None] * O_, fr[:, None] * O_]) * n
THROUGH = float(g['through'] * f.sum()); say('a school day: passengers', {k: round(float(v.sum())) for k, v in dem.items()}, 'riding through', round(THROUGH), 'students who find no stop near by', round(lost), '| buses', round(float(f.sum())))
# ---------- 4. the year
Y = R['growth']['to_year']; d0 = dt.date(Y, 1, 1); nd = (dt.date(Y + 1, 1, 1) - d0).days; holi = set(R['holidays']['days']); rain = np.array(J(f'data/traffic/rain-{Y}.json')['rain']) / 10; closed = lambda s: any(a <= s <= b for a, b, _ in R['school']['closed'])
month = 1 + (np.array(R['month']['factor']) - 1) * R['month']['strength']; rnd = np.random.default_rng(5); kinds = []; tot = {g: 0. for g in [*dem, 'through']}; bykind = defaultdict(lambda: np.zeros(3)); full = np.zeros((nd, 24)); carried = np.zeros(nd); L_ = {g: load(v) for g, v in dem.items()}; week = {}; mean_load = []
for i in range(nd):
    d = d0 + dt.timedelta(i); s = d.isoformat(); k = 'holiday' if s in holi else 'Sunday' if d.weekday() == 6 else 'Saturday' if d.weekday() == 5 else 'weekday'; kinds.append(k); noschool = closed(s) or k in ('holiday', 'Sunday'); wet = np.interp(rain[i * 24:i * 24 + 24], [0, .3, 2.5, 7.5], [1, .97, .88, .75])
    m = {'student': 0 if noschool else .5 if k == 'Saturday' else .93, 'hospital': 1. if k in ('weekday', 'Saturday') else .75, 'visitor': 1. if k in ('weekday', 'Saturday') else .45, 'other': {'weekday': 1., 'Saturday': .88, 'Sunday': .6, 'holiday': .62}[k] * month[d.month - 1] * (1 + .04 * np.clip(rnd.standard_normal(), -2, 2))}
    thr = G['other']['through'] * m['other']; run = share[:, None] * trips * (1 if k == 'weekday' else B['by_hour'][k]); l = (sum(L_[g] * m[g] for g in dem) + thr * run) * wet[:, None]; tot['through'] += (x := float((wet * share).sum() * THROUGH * m['other'])); carried[i] += x; per = l / run.clip(.05); full[i] = ((per > cap) * run * legkm).sum(1) / (run * legkm).sum(1).clip(1e-6)
    for g in dem: x = float((dem[g].sum(2) * wet).sum() * m[g]); tot[g] += x; carried[i] += x
    bykind[k] += [1, carried[i], (l * legkm).sum() / (run * legkm).sum()]
kinds = np.array(kinds); say('the year: passengers', {k: f'{v / 1e6:.2f} million' for k, v in tot.items()}, 'together', f'{carried.sum() / 1e6:.1f} million'); say({k: ['days', int(v[0]), 'a day', round(v[1] / v[0]), 'average load', round(v[2] / v[0], 1)] for k, v in bykind.items()})
wd = kinds == 'weekday'; say('part of the way driven overfull, weekdays, by hour, %', (full[wd].mean(0) * 100).round().astype(int).tolist())
# ---------- people on foot
W = B['walk']; day_in = defaultdict(float)
for c in R['counts']['turns']: day_in[c['from']] += c['day']; day_in[c['to']] += c['day']
hr = np.array(R['hours']['share']) / 100; P = []; q = {k: v[:2] for k, v in R['counts']['legs'].items()}
for j, a, b, pv in W['pv2']: V = (day_in[a] + (day_in[b] if b else 0)) * hr[12]; P.append([j, a, round(V), round(pv * 1e8 / V ** 2), q[a]])
say('people who cross in the busiest hour', [p[:4] for p in P])
dense = lambda x: land[np.hypot(*(land[:, :2] - x).T) < 200, 2].sum(); att = np.array([dense(np.array(p[4], float)) for p in P]); per_m = np.mean([min(p[3], 1500) for p in P]) / (W['speed'] * 3600); say('people for each metre of street at noon', round(per_m, 3), 'floor around the counted places', att.round().tolist())
cells = {}
for cx in range(21):
    for cy in range(33): x = dense(np.array([-1408 + cx * 128 + 64, -2240 + cy * 128 + 64])); cells[f'{cx},{cy}'] = round(float(per_m * min(3., x / att.mean())), 4)
# ---------- for the game
onb, offb = {}, {}
base = sum(dem[g] for g in dem)
def boards(d): return d[0] @ ON[0] + d[1] @ ON[1], d[0] @ OFF[0] + d[1] @ OFF[1]
tab = {}; aboard = {} # how many people sit and stand in a bus: line, part between two stops, hour
for k, sc in (('school', 1), ('none', 0), ('Saturday', .5), ('Sunday', 0)):
    m = {'student': sc, 'hospital': .75 if k == 'Sunday' else 1, 'visitor': .45 if k == 'Sunday' else 1, 'other': {'Saturday': .88, 'Sunday': .6}.get(k, 1.)}; a, b = zip(*[boards(dem[g] * m[g]) for g in dem]); a_, b_ = sum(a), sum(b); st = [x / a_.clip(1e-6) for x in a]
    run = share[:, None] * trips * B['by_hour'].get(k, 1.); l = np.minimum((sum(load(dem[g] * m[g]) for g in dem) + G['other']['through'] * m['other'] * run) / run.clip(.05), cap); aboard[k] = [l[:, first_leg[i]:first_leg[i] + len(r['stops']) + 1].T.round().astype(int).tolist() for i, r in enumerate(runs)]
    tab[k] = {'on': a_.round(1).tolist(), 'off': b_.round(1).tolist(), 'student': st[0].round(2).tolist(), 'hospital': st[1].round(2).tolist()}
json.dump({'about': 'Made by tools/buses.py. Lines, stops, passengers and people on foot. Stops: © OpenStreetMap contributors (ODbL), Mangalore OSS.', 'kinds': {k: v for k, v in B['kinds'].items() if k != 'how'}, 'share': [round(float(v), 4) for v in share], 'less': {k: B['by_hour'][k] for k in ('Saturday', 'Sunday', 'holiday')}, 'dwell': B['dwell'], 'closed': [c[:2] for c in R['school']['closed']],
  'runs': [{'id': r['id'], 'kind': r['kind'], 'to': r['line']['dest'] if r['id'][-1] == 'a' else {'state': 'Bejaai Stand' if r['line']['id'] != 'S3' else 'Bejaai Stand'}.get(r['kind'], 'State Bank'), 'day': round(r['day'], 1), 'aboard': {k: v[i] for k, v in aboard.items()}, 'lanes': [int(i) for i in r['lanes']], 'stops': r['stops']} for i, r in enumerate(runs)],
  'stops': [[a['lane'], a['s'], *a['at']] for a in S], 'people': tab, 'walk': {'per_m': cells, 'by_hour': W['by_hour'], **{k: W[k] for k in ('Saturday', 'Sunday', 'holiday', 'rain', 'speed', 'gap_s')}}}, open(F('data/city/buses.json'), 'w'), separators=(',', ':'))
json.dump({'about': 'Made by tools/buses.py', 'buses_a_day_counted_and_here': fit, 'lines': {r['id']: [r['line']['dest'], round(r['day']), round(r['km'], 1)] for r in runs}, 'stops': nS, 'passengers_on_a_school_day': {**{k: round(float(v.sum())) for k, v in dem.items()}, 'through': round(THROUGH)}, 'year': {'passengers': {k: round(v) for k, v in tot.items()}, 'day_kinds': {k: {'days': int(v[0]), 'passengers': round(v[1] / v[0]), 'average_load': round(v[2] / v[0], 1)} for k, v in bykind.items()}, 'overfull_percent_by_hour_weekday': (full[wd].mean(0) * 100).round(1).tolist()}, 'people_crossing_12_to_13': [p[:4] for p in P]}, open(F('data/traffic/buses-report.json'), 'w'), indent=1)
