# /// script
# dependencies = ["numpy", "scipy", "numba"]
# ///
"""The traffic of the city for a whole year.   uv run tools/traffic.py [--no-year]
In:  data/traffic/rules.json (counts, papers, guesses, each marked) | data/traffic/rain-2025.json | data/city/net.json, buildings.json
Out: data/city/flow.json (what the game needs to run the same model live) | data/traffic/report.json (how well it fits, and the year in numbers)
1. Trips between 200 m squares and the gates at the edge, more to near places than to far ones (gravity model).   2. Several routes for each pair, slower where it is full.
3. The trips are changed as little as possible until they fit the counts (multiplicative adjustment, as in matrix estimation from counts).
4. Every lane is a cell that holds, sends and receives vehicles, in steps of 5 seconds (cell transmission model, Daganzo 1994; see arXiv 2105.13907 for whole cities)."""
import json, math, os, sys, time, datetime as dt
from collections import defaultdict
import numpy as np, numba as nb
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra
HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); F = lambda *p: os.path.join(HERE, *p)
R = json.load(open(F('data/traffic/rules.json'))); NET = json.load(open(F('data/city/net.json')))['lanes']; rnd = np.random.default_rng(7); T0 = time.time()
def say(*a): print(f'{time.time() - T0:5.1f}s', *a, flush=True)
STEP = 5.0; L = len(NET); PCU = R['road']['units_per_vehicle']
pts = [np.array(l[8]).reshape(-1, 2) for l in NET]; seg = [np.hypot(*np.diff(p, axis=0).T) for p in pts]; long = np.array([s.sum() for s in seg]); rank = np.array([l[2] for l in NET]); shut = np.array([l[9] for l in NET], bool)
half = np.array([[np.interp(s.sum() / 2, np.r_[0, s.cumsum()], p[:, k]) for k in (0, 1)] for p, s in zip(pts, seg)])
same = defaultdict(list)
for i, l in enumerate(NET): same[(l[6], l[0], l[1])].append(i)
sec = np.zeros(L, int); M = len(same) # lanes side by side are one section: whoever drives takes the emptier one
for k, v in enumerate(same.values()): sec[v] = k
beside = np.array([len(same[(l[6], l[0], l[1])]) for l in NET])
v0 = np.array(R['road']['speed'])[rank]; cap = np.array([l[3] for l in NET]) * np.where([l[4] for l in NET], 1., .5) / beside * R['road']['per_metre'] / PCU # vehicles an hour in this lane

# ---------- where trips begin and end
ta, tb, tk = (np.array(x) for x in zip(*[(i, t[0], t[1]) for i, l in enumerate(NET) for t in l[7]])); T = len(ta)
floor = np.zeros(L); good = np.nonzero(~shut & (rank >= 1))[0]
from scipy.spatial import cKDTree
fine = [(i, p) for i in good for p in np.vstack([pts[i], half[i]])]; tree = cKDTree(np.array([p for _, p in fine])); own = np.array([i for i, _ in fine])
for key, rows in json.load(open(F('data/city/buildings.json'))).items():
    cx, cy = (int(v) for v in key.split(','))
    for b in rows:
        q = np.array(b[5:]).reshape(-1, 2) / 10.; a = abs(np.dot(q[:, 0], np.roll(q[:, 1], 1)) - np.dot(q[:, 1], np.roll(q[:, 0], 1))) / 2
        x, y = q.mean(0) + (-1408 + cx * 128, -2240 + cy * 128); floor[own[tree.query((x, y))[1]]] += a * b[1] / 1000
cell = defaultdict(list)
for i in good:
    if floor[i] > 0: cell[tuple((half[i] // 200).astype(int))].append(i)
gates = R['gates']['at']; begin = np.array([l[8][:2] for l in NET]); stop = np.array([l[8][-2:] for l in NET]); Z = []
for g in gates:
    d = np.hypot(*(begin - g[:2]).T); j = NET[int(np.argmin(np.where(shut, 1e9, d - 12 * (rank < 2))))][0]
    Z.append({'out': [i for i in range(L) if NET[i][0] == j and not shut[i]], 'in': [i for i in range(L) if NET[i][1] == j and not shut[i]], 'n': g[2] / 2, 'at': np.array(g[:2], float), 'gate': True, 'far': float(d.min())})
for c, ls in sorted(cell.items()): Z.append({'out': ls, 'in': ls, 'n': floor[ls].sum() * R['inside']['per_1000_m2'] / 2, 'at': np.average(half[ls], axis=0, weights=floor[ls]), 'gate': False, 'floor': floor[ls]})
nz = len(Z); at = np.array([z['at'] for z in Z]); size = np.array([z['n'] for z in Z]); isgate = np.array([z['gate'] for z in Z])
dense = np.array([sum(floor[i] for i in good if np.hypot(*(half[i] - z['at'])) < 350) for z in Z]); central = np.where(isgate, 0, dense / np.percentile(dense, 95)).clip(0, 1)
say('lanes', L, 'turns', T, 'squares and gates', nz, 'floor 1000 m2', round(floor.sum()), 'gates farther than 60 m from a street', [g[3] for g, z in zip(gates, Z) if z['far'] > 60])
far = np.hypot(*(at[:, None] - at[None]).transpose(2, 0, 1)); pull = np.exp(-far / 1800.); np.fill_diagonal(pull, 0); pull[np.ix_(isgate, isgate)] = np.where(far[np.ix_(isgate, isgate)] < 900, 0, .35)
q0 = pull * size[:, None] * size[None]
for _ in range(60): q0 *= (size / q0.sum(1).clip(1e-9))[:, None]; q0 *= size / q0.sum(0).clip(1e-9)

# ---------- counts -> lanes
def lanes_at(x, y, way, r=11):
    o = []
    for i in range(L):
        if np.hypot(*(half[i] - (x, y))) > long[i] / 2 + r + 5: continue
        for a, b in zip(pts[i], pts[i][1:]):
            e = b - a; n = e @ e; t = np.clip((np.array([x, y]) - a) @ e / max(n, 1e-9), 0, 1)
            if np.hypot(*(a + t * e - (x, y))) < r and abs((math.degrees(math.atan2(e[0], e[1])) - way + 180) % 360 - 180) < 40: o.append(i); break
    return o
legs = {k: lanes_at(*v) for k, v in R['counts']['legs'].items()}; none = [k for k, v in legs.items() if not v]; assert not none, none
want = [(c['id'], c['day'], legs[c['from']], legs[c['to']], c['id'].rsplit(' ', 1)[0]) for c in R['counts']['turns']] + [(c['id'], c['day'], [i for a in c['at'] for i in lanes_at(*a)], None, c['id']) for c in R['counts']['roads']]
assert all(w[2] for w in want), [w[0] for w in want if not w[2]]

# as many go through a road as were counted there, if that is more than its width says
peak = R['road']['busiest_hour'] # of the counted roads: this share of the day went through in one hour
for w in want:
    if w[3] is None: cap[w[2]] = np.maximum(cap[w[2]], w[1] * peak * cap[w[2]] / cap[w[2]].sum())
for k, ls in legs.items():
    n = sum(c['day'] for c in R['counts']['turns'] if k in (c['from'], c['to'])); cap[ls] = np.maximum(cap[ls], n * peak * cap[ls] / cap[ls].sum())

# ---------- routes
turn_s = np.where(tk == 0, 1., np.where(tk == 1, 3., 8.)) + 25. * (np.array([NET[a][6] == NET[b][6] for a, b in zip(ta, tb)])); flow = np.zeros(L); routes = {}; A0, B0 = L, L + nz
for go in range(9):
    load = flow * .075 / cap; t = long / v0 * (1 + .6 * load ** 4).clip(max=8) * rnd.uniform(.92, 1.08, L) + 1; r_, c_, w_ = [ta], [tb], [turn_s + t[tb]]
    for z, q in enumerate(Z):
        shy = lambda ls: np.zeros(len(ls)) if q['gate'] else rnd.exponential(35, len(ls)) / (q['floor'] / q['floor'].max()) ** .7
        r_ += [np.full(len(q['out']), A0 + z), q['in']]; c_ += [q['out'], np.full(len(q['in']), B0 + z)]; w_ += [t[q['out']] + shy(q['out']) + .01, shy(q['in']) + .01]
    d, pre = dijkstra(csr_matrix((np.concatenate(w_), (np.concatenate(r_), np.concatenate(c_))), shape=(L + 2 * nz,) * 2), indices=np.arange(A0, A0 + nz), return_predecessors=True)
    new = np.zeros(L); share = 1 / (go + 1)
    for o in range(nz):
        for e in np.nonzero(q0[o] > .3)[0]:
            if o == e or not np.isfinite(d[o, B0 + e]): continue
            p = []; x = pre[o, B0 + e]
            while x < L: p.append(x); x = pre[o, x]
            p = tuple(p[::-1]); routes.setdefault((o, int(e)), {}).setdefault(p, 0); routes[(o, int(e))][p] += 1; new[list(p)] += q0[o, e]
    flow += share * (new - flow)
say('trips a day before the fit', round(q0.sum()), 'routes', sum(map(len, routes.values())), 'no way', int((~np.isfinite(d[:, B0:])).sum()))
P, od = [], []; q = []
for (o, e), ps in routes.items():
    n = sum(ps.values())
    for p, k in ps.items(): P.append(np.array(p)); od.append((o, e)); q.append(q0[o, e] * k / n)
q = np.array(q); od = np.array(od); prior = q.copy(); wh = np.concatenate([np.full(len(p), i) for i, p in enumerate(P)]); on = csr_matrix((np.ones(len(wh)), (np.concatenate(P), wh)), shape=(L, len(P)))
hit = []
for id_, n, a, b, g in want:
    ia = np.unique(on[a].indices)
    if b is None: hit.append(ia); continue
    sb = set(b); sa = set(a); keep = []
    for i in np.intersect1d(ia, np.unique(on[b].indices)):
        p = P[i].tolist(); s = [k for k, x in enumerate(p) if x in sa]
        if any(x in sb for x in p[s[-1] + 1: s[-1] + 7]): keep.append(i)
    hit.append(np.array(keep, int))
bare = [w[0] for w, h in zip(want, hit) if not len(h)]
on_l = np.concatenate(P); on_at = np.r_[0, np.cumsum([len(p) for p in P])]; hit_at = np.r_[0, np.cumsum([len(h) for h in hit])]; hit_p = np.concatenate(hit); number = np.array([w[1] for w in want], float)
@nb.njit(cache=True, nogil=True)
def adjust(prior, number, use, most, on_s, on_at, hit_p, hit_at, rounds):
    q = prior.copy(); f = np.zeros(len(most))
    for r in range(rounds):
        if r % 8 == 0 and r < rounds - 20:
            for i in range(len(q)): q[i] = min(max(q[i], prior[i] * .08), prior[i] * 12)
        for c in range(len(number)):
            if not use[c] or hit_at[c] == hit_at[c + 1]: continue
            x = 0.
            for k in range(hit_at[c], hit_at[c + 1]): x += q[hit_p[k]]
            g = math.sqrt(min(5., max(.2, number[c] / max(x, 1e-9))))
            for k in range(hit_at[c], hit_at[c + 1]): q[hit_p[k]] *= g
        if r % 4 == 0 or r >= rounds - 3: # a full road takes no more
            f[:] = 0
            for i in range(len(q)):
                for k in range(on_at[i], on_at[i + 1]): f[on_s[k]] += q[i]
            for i in range(len(q)):
                g = 1.
                for k in range(on_at[i], on_at[i + 1]): g = min(g, most[on_s[k]] / max(f[on_s[k]], 1e-9))
                q[i] *= g if r >= rounds - 3 else math.sqrt(g)
    return q
def fit(skip=(), rounds=160, grow=1.): return adjust(prior, number * grow, np.array([w[4] not in skip for w in want]), np.bincount(sec, cap) * 12.5, sec[on_l], on_at, hit_p, hit_at, rounds) # a road is never full for more than 12.5 hours a day
q = fit(); fits = []
for (id_, n, a, b, g), h in zip(want, hit): fits.append([id_, n, round(q[h].sum())])
err = np.array([abs(m - n) / n for _, n, m in fits]); say('fit to the counts: median', f'{np.median(err):.0%}', 'worst', f'{err.max():.0%}', 'no route for', bare, 'trips a day', round(q.sum()))
road = np.array([w[3] is None for w in want]); held = [] # the fair test: leave the counts of one place out, and see what the model says there
from concurrent.futures import ThreadPoolExecutor
groups = list(dict.fromkeys(w[4] for w in want))
with ThreadPoolExecutor(5) as pool:
    for g, x in zip(groups, pool.map(lambda g: fit((g,)), groups)): held += [[w[0], w[1], round(x[h].sum()), round(prior[h].sum())] for w, h in zip(want, hit) if w[4] == g]
order_ = {w[0]: i for i, w in enumerate(want)}; held.sort(key=lambda h: order_[h[0]])
e1 = np.array([abs(m - n) / n for _, n, m, _ in held]); e0 = np.array([abs(m - n) / n for _, n, _, m in held]); '--show' in sys.argv and [print('   ', a, 'counted', n, 'fit', m, '| left out', h[2], '| no fit', h[3]) for (a, n, m), h in zip(fits, held)]
say('counts left out: median error of roads', f'{np.median(e1[road]):.0%}', 'of single turns', f'{np.median(e1[~road]):.0%}', '| without any fit', f'{np.median(e0[road]):.0%}', f'{np.median(e0[~road]):.0%}')

# ---------- shares at every junction, for sections
q18 = q; grow = (1 + R['growth']['passenger']) ** (R['growth']['to_year'] - R['counts']['year']); q = fit(grow=grow); say('trips a day in', R['counts']['year'], round(q18.sum()), 'in', R['growth']['to_year'], round(q.sum()))
pairs = sorted({(int(sec[a]), int(sec[b])) for a, b in zip(ta, tb)}); index = {p: k for k, p in enumerate(pairs)}; TA, TB = np.array(pairs).T; first = np.searchsorted(TA, np.arange(M + 1)); T = len(TA)
tide = R['tide']['strength'] * (central[od[:, 1]] - central[od[:, 0]]); ends = np.array([(sec[p[0]], sec[p[-1]]) for p in P]); steps = np.array([index[(int(sec[a]), int(sec[b]))] for p in P for a, b in zip(p[:-1].tolist(), p[1:].tolist())]); many = [len(p) - 1 for p in P]
def spread(w): return np.bincount(ends[:, 0], w, M), np.bincount(ends[:, 1], w, M), np.bincount(steps, np.repeat(w, many), T)
S0, E0, u0 = spread(q); S1, E1, u1 = spread(q * tide); u0 += 1e-3 / np.bincount(TA, minlength=M)[TA] # a road nobody uses still leads somewhere
mean = lambda v: np.bincount(sec, v, M) / np.bincount(sec, minlength=M); lcap, lv0, llong = cap, v0, long; cap = np.bincount(sec, cap, M); v0 = mean(v0); long = mean(long); big = mean(rank) <= 1

# ---------- the calendar: how full is each hour of the year
Y = R['growth']['to_year']; day0 = dt.date(Y, 1, 1); nd = (dt.date(Y + 1, 1, 1) - day0).days; hours = np.array(R['hours']['share']) / 100; level = np.zeros(nd * 24); lean = np.zeros(nd * 24); kind = []
names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']; holi = set(R['holidays']['days']); month = 1 + (np.array(R['month']['factor']) - 1) * R['month']['strength']
closed = lambda d: any(a <= d <= b for a, b, _ in R['school']['closed'])
for k in range(nd):
    d = day0 + dt.timedelta(k); s = d.isoformat(); w = names[d.weekday()]; f = R['weekday'][w]; free = w == 'Sun' or s in holi; f = min(f, R['weekday']['holiday']) if s in holi else f
    if w == 'Sat' and (d.day - 1) // 7 in (1, 3): f *= .94
    kind.append('holiday' if s in holi else 'Sunday' if w == 'Sun' else 'Saturday' if w == 'Sat' else 'weekday'); noise = 1 + R['chance']['day'] * np.clip(rnd.standard_normal(), -2, 2); h = hours.copy()
    if free: n = R['late_start']['hours']; m = np.interp(np.arange(24) - n * np.clip((13 - np.arange(24)) / 6, 0, 1), np.arange(24), hours); h = np.where(np.arange(24) < 4, hours * 1.3, m); h /= h.sum()
    x = h * f * month[d.month - 1] * noise
    for a, b, g in (R['day_of_month']['first'], R['day_of_month']['last']):
        if a <= d.day <= b: u = R['day_of_month']['hours']; x[u[0]:u[1]] *= g
    if closed(s) or free:
        if not free: # Sundays are counted without school already
            for hh, g in R['school']['share'].items(): x[int(hh)] *= 1 - g
    if s in R['busy']['days']: u = R['busy']['hours']; x[u[0]:u[1]] *= R['busy']['days'][s]
    level[k * 24:k * 24 + 24] = x; lean[k * 24:k * 24 + 24] = np.array(R['tide']['by_hour']) * (.4 if free else 1)
rain = np.array(json.load(open(F(f'data/traffic/rain-{Y}.json')))['rain']) / 10; less, slow = np.ones(nd * 24), np.ones(nd * 24)
for mm, c, s in R['rain']['steps']: less[rain >= mm] = c; slow[rain >= mm] = s

# ---------- the same steps run in the game: scripts/flow.gd
hold = np.maximum(long * mean(beside) / R['road']['room']['moving'], np.maximum(cap / 3600 * STEP * 3, 2.))
hold = np.maximum(hold, 1.1 * cap / 3600 * long * (1 / v0 + 1 / 5)) # room for as many as were counted there: a queue runs back at 5 m/s, and with less room fewer would get through than the road can carry
@nb.njit(cache=True, fastmath=True, nogil=True)
def run(n, wait, hrs, level, lean, less, slow, S0, S1, E0, E1, u0, u1, first, TB, v0, cap, hold, long, step, keep):
    L = len(n); T = len(TB); share = np.zeros(T); quit = np.zeros(L); send = np.zeros(L); ask = np.zeros(L); went = np.zeros(T); per = int(3600 / step); out = np.zeros((len(hrs), 3, L), np.float32)
    for hi in range(len(hrs)):
        h = hrs[hi]; le = lean[h]; lv = level[h]
        for l in range(L):
            e = max(0., E0[l] + le * E1[l]); s = e
            for t in range(first[l], first[l + 1]): share[t] = max(0., u0[t] + le * u1[t]); s += share[t]
            for t in range(first[l], first[l + 1]): share[t] /= s
            quit[l] = e / s
        for k in range(per):
            ask[:] = 0
            for l in range(L):
                send[l] = min(n[l] * min(1., v0[l] * slow[h] * step / long[l]), cap[l] * less[h] * step / 3600)
                for t in range(first[l], first[l + 1]): went[t] = send[l] * share[t]; ask[TB[t]] += went[t]
            for l in range(L): room = min(cap[l] * less[h] * step / 3600 * 1.3, max(0., hold[l] - n[l]) * min(1., 5. * step / long[l])); ask[l] = min(1., room / ask[l]) if ask[l] > 0 else 1.
            for l in range(L):
                g = send[l] * quit[l]
                for t in range(first[l], first[l + 1]): went[t] *= ask[TB[t]]; g += went[t]
                n[l] -= g; out[hi, 0, l] += g
            for t in range(T): n[TB[t]] += went[t]
            for l in range(L):
                wait[l] += max(0., S0[l] + le * S1[l]) * lv * step / 3600; x = min(wait[l], max(0., hold[l] * .85 - n[l])); wait[l] -= x; n[l] += x; out[hi, 1, l] += n[l] / per
        out[hi, 2] = wait
    return out
def sim(a, b, lv=level): # from hour a to hour b, with one hour before it to fill the streets
    n, w = np.zeros(M), np.zeros(M); z = max(0, a - 3); h = np.arange(z, b); return run(n, w, h, lv, lean, less, slow, S0, S1, E0, E1, u0, u1, first, TB, v0, cap, hold, long, STEP, True)[a - z:]
O = lambda a, k=4: [float(f'{v:.{k}g}') for v in a]
json.dump({'about': 'Made by tools/traffic.py. What scripts/flow.gd needs to let the traffic of the city run. Vehicles a day.', 'step': STEP, 'from': day0.isoformat(), 'start': O(S0), 'start_tide': O(S1), 'end': O(E0), 'end_tide': O(E1), 'from_to': [int(v) for p in pairs for v in p], 'lanes': [[int(i) for i in v] for v in same.values()], 'turn': O(u0), 'turn_tide': O(u1), 'long': O(long), 'speed': O(v0), 'cap': O(cap), 'hold': O(hold), 'level': [round(v * 1e5) for v in level], 'lean': [round(v, 2) for v in lean[:0]] or [round(float(v), 2) for v in lean], 'less': O(less, 3), 'slow': O(slow, 3), 'rain': [round(v * 10) for v in rain], 'kinds': {k: R['kinds'][k] for k in ('main', 'other')}, 'driving': {k: v for k, v in R['driving'].items() if isinstance(v, dict)}, 'fares': {k: R['fares'][k] for k in ('busy', 'one_two_three', 'car')}, 'holidays': R['holidays']['days'], 'signals': {k: v for k, v in R['signals'].items() if k not in ('how', 'source', 'why', 'at_is')}}, open(F('data/city/flow.json'), 'w'), separators=(',', ':'))
old = json.load(open(F('data/traffic/report.json'))) if os.path.exists(F('data/traffic/report.json')) else {}
rep = {'about': 'Made by tools/traffic.py', 'fit': fits, 'left_out': held, 'error_left_out': {'roads': round(float(np.median(e1[road])), 2), 'turns': round(float(np.median(e1[~road])), 2)}, 'error_no_fit': {'roads': round(float(np.median(e0[road])), 2), 'turns': round(float(np.median(e0[~road])), 2)}, 'trips_a_day': round(q.sum())}
W = lambda y, m, d: (dt.date(y, m, d) - day0).days * 24
for name, lv in ((str(Y), level),):
    o = sim(W(Y, 3, 4), W(Y, 3, 5), lv); g = o[:, 0].sum(0); m = [(w[0], w[1], round(float(sum(g[i] for i in {sec[k] for k in w[2]})))) for w in want if w[3] is None]
    say(f'one Tuesday with the traffic of {name}:', m, 'most waiting to enter', round(float(o[:, 2].sum(1).max())), 'vehicles on the streets, most', round(float(o[:, 1].sum(1).max())))
    km = (o[:, 0] * long)[:, big].sum(1) / 1000; vh = o[:, 1][:, big].sum(1); say('  km/h on the big streets by hour', (km / vh.clip(.1)).round().astype(int).tolist())
o = sim(W(Y, 3, 4) + 7, W(Y, 3, 4) + 10); top = np.argsort(-o[:, 0].sum(0))[::9][:60]
rep['sample'] = {'about': 'vehicles through some sections from 7 to 10 on 4 March; tests/check_flow.gd compares the game with it', 'date': f'{Y}-03-04', 'hours': [7, 10], 'section': top.tolist(), 'through': o[:, 0].sum(0)[top].round(1).tolist()}
if '--no-year' not in sys.argv:
    cuts = np.linspace(0, nd, 13).astype(int) * 24
    with ThreadPoolExecutor(12) as pool: out = np.concatenate(list(pool.map(lambda k: sim(cuts[k], cuts[k + 1]).astype(np.float32), range(12))))
    km = (out[:, 0] * long)[:, big].sum(1) / 1000; vh = out[:, 1][:, big].sum(1); kmh = km / vh.clip(.1); clock = np.arange(nd * 24) % 24; days = np.array(kind); D = out[:, 0].reshape(nd, 24, M); busy = (clock >= 8) & (clock < 20); allkm = out[:, 0] @ long / 1000
    say('the year', nd * 24, 'hours,', nd * 24 * 3600 // int(STEP), 'steps; vehicle kilometres', f'{allkm.sum() / 1e6:.0f} million'); place = {w[0]: sorted({int(sec[i]) for i in w[2]}) for w in want if w[3] is None}
    date = lambda k: (day0 + dt.timedelta(int(k))).isoformat(); perday = allkm.reshape(nd, 24).sum(1); slowest = np.argsort(np.where(busy, kmh, 99))[:12]
    rep['year'] = {'hours': nd * 24, 'steps': nd * 24 * 3600 // int(STEP), 'vehicle_km': round(float(allkm.sum())), 'most_vehicles_moving': round(float(out[:, 1].sum(1).max())), 'most_waiting_outside': round(float(out[:, 2].sum(1).max())),
        'day_kinds': {k: {'days': int((days == k).sum()), 'km_a_day': round(float(perday[days == k].mean())), 'busiest_hour': int(D[days == k].sum((0, 2)).argmax()), 'kmh_by_hour': [round(float(km.reshape(nd, 24)[days == k, h].sum() / vh.reshape(nd, 24)[days == k, h].sum()), 1) for h in range(24)]} for k in ('weekday', 'Saturday', 'Sunday', 'holiday')},
        'months_km_a_day': [round(float(perday[[(day0 + dt.timedelta(k)).month == m for k in range(nd)]].mean())) for m in range(1, 13)],
        'kmh_8_to_20': {'dry': round(float(km[busy & (rain < .3)].sum() / vh[busy & (rain < .3)].sum()), 1), 'light rain': round(float(km[busy & (rain >= .3) & (rain < 2.5)].sum() / vh[busy & (rain >= .3) & (rain < 2.5)].sum()), 1), 'strong rain': round(float(km[busy & (rain >= 2.5)].sum() / vh[busy & (rain >= 2.5)].sum()), 1)},
        'slowest_hours': [[date(k // 24), int(k % 24), round(float(kmh[k]), 1), 'rain %.1f mm' % rain[k]] for k in slowest], 'busiest_days': [[date(k), kind[k], round(float(perday[k]))] for k in np.argsort(-perday)[:6]], 'quietest_days': [[date(k), kind[k], round(float(perday[k]))] for k in np.argsort(perday)[:4]],
        'roads_on_a_weekday': {k: [n[1], round(float(D[days == 'weekday'][:, :, v].sum((1, 2)).mean()))] for (k, v), n in zip(place.items(), [w for w in want if w[3] is None])}}
    say(json.dumps(rep['year'])); assert np.isfinite(out).all()
if 'year' not in rep and 'year' in old: rep['year'] = old['year'] # --no-year keeps the last one
json.dump(rep, open(F('data/traffic/report.json'), 'w'), indent=1); say('written')
