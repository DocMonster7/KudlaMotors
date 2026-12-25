"""The shape of the roads. Used by make_city.py.

One street is one road, not a row of pieces. After Wilkie, Sewall and Lin 2012 (join the pieces first, then build),
Cura and others 2018, StreetGen (soft changes of width, arcs at the corners) and Wang and others 2021 (smooth the middle first, then go out to the edges).

  1 strokes   pieces that go on from each other become one long line
  2 pairs     the two halves of a divided road become one road with one middle
  3 fit       the middle and the width are one soft curve each. What was recorded pulls on the curve, measured more than estimated
  4 dividers  where one was recorded, or where the map has two halves. The road gets wider by half the divider on each side
  5 ends      a side street ends on the middle of the road it meets
  6 surface   the curve and its width make the asphalt, corners get an arc
  7 lines     painted along the same curve, so they cannot jump
"""
import math
from collections import Counter, defaultdict
import numpy as np, shapely
from scipy import ndimage as ni, sparse
from scipy.sparse.linalg import spsolve
from scipy.spatial import cKDTree
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

MAIN = {'trunk', 'primary', 'secondary', 'tertiary', 'trunk_link', 'primary_link', 'secondary_link', 'tertiary_link'}
STEP = 3.0 # metres from place to place along a street
LANE = 3.4
WIDENS = 1. # a divider makes the street wider by so much of its width: half on each side
DIVIDER = .55 # metres, as wide as most of the recorded ones
EACH = ('w', 'own', 'pair', 'div', 'off', 'open', 'seen') # one value for each place along a street


def ways_of(c): d = np.gradient(c, axis=0); d /= np.hypot(*d.T)[:, None] + 1e-9; return d
def left(d): return np.stack([-d[:, 1], d[:, 0]], 1)
def runs(ok): e = np.flatnonzero(np.diff(np.r_[0, np.asarray(ok, int), 0])); return list(zip(e[::2], e[1::2]))


def soft(t, w, stiff):
    """The softest curve near the targets t with weights w (Whittaker 1923). stiff: larger is softer."""
    n = len(w); t = np.asarray(t, float)
    if n < 4: return t.copy()
    D = sparse.diags([1., -2., 1.], [0, 1, 2], shape=(n - 2, n)); A = (sparse.diags(w + 1e-6) + D.T @ sparse.diags(np.broadcast_to(stiff, n)[1:-1]) @ D).tocsc()
    return spsolve(A, (w + 1e-6)[:, None] * t if t.ndim > 1 else (w + 1e-6) * t).reshape(t.shape)


def stiff_for(wave, w): return w * (wave / (2 * math.pi * STEP)) ** 4 # waves shorter than this many metres are taken out


def strokes(ways):
    """Chains of ways: at each node the two ends that go straightest into each other are joined."""
    at = defaultdict(list)
    for i, w in enumerate(ways):
        g = w['g']
        if len(g) < 2 or w['ids'][0] == w['ids'][-1]: continue
        for e in (0, 1):
            p = np.array(g[0] if e == 0 else g[-1]); l = LineString(g); q = np.array(l.interpolate(min(12, l.length) if e == 0 else max(0, l.length - 12)).coords[0]); d = p - q
            at[w['ids'][0 if e == 0 else -1]].append((i, e, d / (np.hypot(*d) + 1e-9)))
    mate = {}
    for n, a in at.items():
        cost = []
        for x in range(len(a)):
            for y in range(x):
                (i, e, u), (j, f, v) = a[x], a[y]; A, B = ways[i], ways[j]
                if i == j or (A['one'] and B['one'] and e == f): continue # one-way streets go on only in their direction
                turn = math.degrees(math.acos(np.clip(-u @ v, -1, 1)))
                if turn < 50: cost.append((turn + 25 * (A['n'] != B['n']) + 25 * (A['k'] != B['k']) + 10 * (A['one'] != B['one']), (i, e), (j, f)))
        for _, x, y in sorted(cost):
            if x not in mate and y not in mate: mate[x] = y; mate[y] = x
    done, out = set(), []
    for i, w in enumerate(ways):
        if i in done or len(w['g']) < 2: continue
        k, e, seen = i, 0, {i} # back to the first piece
        while (k, e) in mate and mate[k, e][0] not in seen: k, f = mate[k, e]; seen.add(k); e = 1 - f
        chain = []; e = 1 - e if False else e; first = e # the free end of piece k is e
        while True:
            chain.append((k, first == 0)); done.add(k); o = 1 - first
            if (k, o) not in mate or mate[k, o][0] in done: break
            k, first = mate[k, o]
        if any(ways[k]['one'] and not fwd for k, fwd in chain) and not any(ways[k]['one'] and fwd for k, fwd in chain): chain = [(k, not f) for k, f in reversed(chain)]
        g, own, ids = [], [], []
        for k, fwd in chain:
            c = ways[k]['g'] if fwd else ways[k]['g'][::-1]; n = ways[k]['ids'] if fwd else ways[k]['ids'][::-1]; g += c if not g else c[1:]; own += [k] * (len(c) - (1 if own else 0)); ids += n if not ids else n[1:]
        l = LineString(g)
        if l.length < 1: continue
        m = max(3, int(round(l.length / STEP)) + 1); S = np.linspace(0, l.length, m); c = shapely.get_coordinates(shapely.line_interpolate_point(l, S)); far = np.r_[0, np.cumsum(np.hypot(*np.diff(np.array(g), axis=0).T))]
        out.append({'c': c, 'own': np.array(own)[np.clip(np.searchsorted(far, S - 1e-6), 0, len(own) - 1)], 'nodes': set(ids), 'ends': [ids[0], ids[-1]], 'ring': ids[0] == ids[-1] or any(ways[k]['ring'] for k, _ in chain), 'tied': [None, None]})
    return out


def pairs(S, ways):
    """The halves of a divided road become one road. The longer half stays and moves to the middle, the other one goes."""
    half = lambda s: np.array([ways[k]['one'] and ways[k]['k'] in MAIN and '_link' not in ways[k]['k'] for k in s['own']]) & (not s['ring'])
    seg, who = [], []
    for i, s in enumerate(S):
        s['half'] = half(s); s['pair'] = np.zeros(len(s['c'])); s['gone'] = np.zeros(len(s['c']), bool); s['d'] = ways_of(s['c'])
        for k in np.flatnonzero(s['half'][:-1]): seg.append([s['c'][k], s['c'][k + 1]]); who.append((i, k))
    if not seg: return S
    seg = shapely.linestrings(np.array(seg)); T = STRtree(seg); wi = np.array(who)
    for i in sorted(range(len(S)), key=lambda i: -S[i]['half'].sum()):
        s = S[i]; ok = s['half'] & ~s['gone']
        if ok.sum() < 6: continue
        r = -left(s['d']); a, b = T.query(shapely.linestrings(np.stack([s['c'] + r * .5, s['c'] + r * 24], 1)), predicate='intersects'); p = np.full(len(ok), np.nan)
        for x, y in zip(a, b): # traffic keeps to the left, so the other half lies on the right
            j, k = wi[y]
            if j != i and ok[x] and not S[j]['gone'][k] and S[j]['d'][k] @ s['d'][x] < -.75: v = shapely.distance(seg[y], Point(s['c'][x])); p[x] = np.nanmin([p[x], v])
        has = ~np.isnan(p)
        for u, v in runs(~has): # short holes, at junctions
            if u > 0 and v < len(p) and v - u <= 14: has[u:v] = True
        for u, v in runs(has):
            if v - u < 7: has[u:v] = False
        if not has.any(): continue
        x = np.arange(len(p)); f = ~np.isnan(p); q = np.interp(x, x[f], p[f]); q = ni.median_filter(q, 9, mode='nearest'); s['pair'] = np.where(has, q, 0); T2 = cKDTree((s['c'] + r * q[:, None])[has]); dd = s['d'][has]
        for j, t in enumerate(S):
            if j == i or not t['half'].any(): continue
            e, k = T2.query(t['c']); g = t['half'] & ~t['gone'] & (e < 6) & ((t['d'] * dd[np.minimum(k, len(dd) - 1)]).sum(1) < -.6)
            if g.any(): t['gone'] |= g; t['host'] = i; s['nodes'] |= t['nodes'] # what met the other half meets this road now
    out = []; new = {}
    for i, s in enumerate(S):
        if not s['gone'].any(): new[i] = s; out.append(s); continue
        for u, v in runs(~s['gone']):
            if v - u < 9: continue
            t = {k: (x[u:v] if isinstance(x, np.ndarray) else x) for k, x in s.items()}; t['nodes'] = set(s['nodes']); t['ends'] = [s['ends'][0] if u == 0 else None, s['ends'][1] if v == len(s['c']) else None]; t['tied'] = [None if u == 0 else s['host'], None if v == len(s['c']) else s['host']]; out.append(t)
    for t in out: t['tied'] = [new.get(k) if isinstance(k, int) else None for k in t['tied']]
    return out


def fit(S, ways, up, used):
    """Middle and width of each street as one soft curve."""
    L = [LineString(u[0]) for u in up]; T = STRtree(L)
    for s in S:
        c, d = s['c'], s['d'] if len(s.get('d', [])) == len(s['c']) else ways_of(s['c']); n = left(d); m = len(c); two = s['pair'] > 0; main = np.mean([ways[k]['k'] in MAIN for k in s['own']]) > .5; s['main'] = main = bool(main)
        base = c - n * (s['pair'] / 2)[:, None]; wide = np.array([ways[k]['w'] for k in s['own']]) + s['pair']; wc = np.full(m, .15); ww = np.full(m, .02)
        for u, v in runs(two): # where a divided road begins the middle goes over softly
            for x in (u, v):
                if 0 < x < m: wc[max(0, x - 7):x + 7] = .002; ww[max(0, x - 7):x + 7] = .004
        s['base'] = base; tc, tw = base.copy(), wide.copy(); s['rec'] = np.zeros(m, bool)
        for i in range(m):
            best = None; q = base[i]
            for k in T.query(Point(q).buffer(16)):
                a, b, p = up[k][1:]; l = L[k]; r = l.project(Point(q))
                if not .2 < r < l.length - .2 or p['kind'] == 'drive' and main: continue
                x, y = np.array(l.interpolate(max(0, r - 1)).coords[0]), np.array(l.interpolate(min(l.length, r + 1)).coords[0]); v = (y - x) / (math.dist(x, y) + 1e-9); f = v @ d[i]
                if abs(f) < .85: continue
                if f < 0: a, b = b, a
                o = (np.array(l.interpolate(r).coords[0]) - q) @ n[i]; lo, hi = o - b, o + a; out = max(lo, -hi, 0)
                if out > 3 or (two[i] and a + b < s['pair'][i] + 3.5): continue
                if best is None or abs(lo + hi) < best[0]: best = (abs(lo + hi), (lo + hi) / 2, a + b, 1. if p['basis_width'] == 'measured' else .6, k, r)
            if best: tc[i] = q + n[i] * best[1]; tw[i] = best[2]; wc[i] = ww[i] = best[3]; s['rec'][i] = True; used[best[4]].append(best[5])
        s['target'] = (tc.copy(), tw.copy()); turn = np.zeros(m) # a street in a housing area may turn sharply, a big road may not
        s['c'] = soft(tc, wc, stiff_for(85, .5) if main else stiff_for(20, .15)); s['w'] = np.maximum(3., soft(tw, ww, stiff_for(100, 1.) if main else stiff_for(50, .6)))


def divide(S, ways, known):
    """Dividers. known: [(corners, width, ...)], what somebody saw: it stands exactly there. Elsewhere between the two halves of a divided road, open where the map has a way across."""
    K = [LineString(k[0]) for k in known]; T = STRtree(K) if K else None; G = [LineString(w['g']) for w in ways]; TG = STRtree(G); told = Counter()
    for s in S:
        m = len(s['c']); n = left(ways_of(s['c'])); s['seen'] = np.full(m, -1); s['off'] = np.zeros(m); s['open'] = np.zeros(m, bool); s['div'] = np.zeros(m); pair = s['pair'] > 0
        if m < 4: continue
        if T is not None and (s['main'] or s['w'].max() > 7):
            d = ways_of(s['c'])
            for k in {int(k) for k in T.query(LineString(s['c']).buffer(8))}:
                for i in np.flatnonzero(shapely.distance(shapely.points(s['c']), K[k]) < s['w'] / 2 - 2):
                    r = K[k].project(Point(s['c'][i])); a, b = [np.array(K[k].interpolate(np.clip(r + e, 0, K[k].length)).coords[0]) for e in (-1, 1)]; v = b - a; q = np.array(K[k].interpolate(r).coords[0]) - s['c'][i]
                    if abs(v @ d[i]) < .9 * np.hypot(*v) or abs(q @ d[i]) > STEP / 2 + .1: continue # beside its end, or across
                    s['seen'][i] = k; s['div'][i] = known[k][1]; s['off'][i] = q @ n[i]
        near = ni.binary_dilation(s['seen'] >= 0, iterations=12) # where somebody recorded dividers, the gaps between them are real
        rule = pair & ~near; s['div'][rule] = DIVIDER; told['recorded'] += int((s['seen'] >= 0).sum()) * 3; told['two halves'] += int(rule.sum()) * 3; told['two halves, road recorded, no divider recorded'] += int((rule & s['rec']).sum()) * 3 if len(s['rec']) == m else 0
        if rule.any():
            mid = LineString(s['base'] if len(s.get('base', [])) == m else s['c']); far = np.r_[0, np.cumsum(np.hypot(*np.diff(shapely.get_coordinates(mid), axis=0).T))]; mine = set(s['own'].tolist())
            for k in TG.query(mid, predicate='crosses'):
                if int(k) in mine: continue
                x = mid.intersection(G[k])
                for q in getattr(x, 'geoms', [x]): s['open'] |= rule & (abs(far - mid.project(q.centroid)) < ways[k]['w'] / 2 + 5)
        if (s['div'] > 0).any():
            o = np.flatnonzero(s['seen'] >= 0)
            if len(o): s['off'] = np.interp(np.arange(m), o, s['off'][o]) * np.exp(-(ni.distance_transform_edt(s['seen'] < 0) / 6) ** 2)
            s['off'] = ni.gaussian_filter1d(s['off'], 2, mode='nearest'); has = ni.binary_closing(np.pad(s['div'] > 0, 20), iterations=10)[20:-20]; x = np.flatnonzero(s['div'] > 0) # short gaps do not make the road narrower
            full = np.where(has, np.interp(np.arange(m), x, s['div'][x]), 0); s['w'] = s['w'] + WIDENS * np.maximum(ni.gaussian_filter1d(ni.maximum_filter1d(full, 9, mode='nearest'), 2, mode='nearest'), s['div'])
    return dict(told)


def dividers(S, X, known):
    """The dividers as lines: [corners, width, number of the record or -1]. Open where a big street or a street that goes across meets."""
    out = []; cut = defaultdict(list)
    for i, j, q, s, h, sin, t in X:
        a, b = S[i], S[j]; there = min(t, b['line'].length - t) < 4
        if (a['main'] and b['main']) or not there: cut[i].append((s, h / max(sin, .45) + 2.5))
    for i, s in enumerate(S):
        far = np.r_[0, np.cumsum(np.hypot(*np.diff(s['c'], axis=0).T))]; ok = (s['div'] > 0) & ~s['open']
        for x, r in cut[i]: ok &= abs(far - x) > r
        c = s['c'] + left(ways_of(s['c'])) * s['off'][:, None]
        for u, v in runs(ok):
            for k in np.unique(s['seen'][u:v]):
                for a, b in runs(s['seen'][u:v] == k):
                    e = min(v, u + b + 1) if k >= 0 or u + b < v else u + b # goes on to the next piece without a hole
                    if e - (u + a) >= 3: out.append([c[u + a:e], float(np.median(s['div'][u + a:u + b])), int(k), i])
                    else: s['open'][u + a:u + b] = True
        s['div'] = np.where(ok & ~s['open'], s['div'], 0)
    return out


def tie(S, ways):
    """An end that belongs to a node with other streets goes on to the middle of the nearest of them."""
    at = defaultdict(list)
    for i, s in enumerate(S):
        s['line'] = LineString(s['c'])
        for n in s['nodes']: at[n].append(i)
    every = STRtree([s['line'] for s in S])
    for i, s in enumerate(S):
        s['meets'] = []
        if s['ring'] and s['ends'][0] == s['ends'][1]: s.update({f: np.r_[s[f], s[f][:1]] for f in ('c', *EACH)}); continue
        for e in (0, 1):
            q = Point(s['c'][0 if e == 0 else -1]); host = [j for j in at.get(s['ends'][e], []) if j != i]; t = s['tied'][e]
            if t is not None: host += [j for j, x in enumerate(S) if x is t]
            if s.get('loose'): host = [int(j) for j in every.query(q.buffer(16)) if j != i]
            host = [j for j in host if S[j]['line'].distance(q) < 32]
            if not host: continue
            j = min(host, key=lambda j: S[j]['line'].distance(q) - 3 * S[j]['main']); l = S[j]['line']
            if S[j]['main'] or not s['main']: # what already lies inside the other road is cut off
                far = shapely.distance(shapely.points(s['c']), l); T2 = cKDTree(S[j]['c']); inside = far < S[j]['w'][T2.query(s['c'])[1]] / 2; k = int(np.argmin(inside if e == 0 else inside[::-1]))
                if inside.all(): s['drop'] = True; break
                if k:
                    for f in ('c', *EACH): s[f] = s[f][k:] if e == 0 else s[f][:-k]
                    q = Point(s['c'][0 if e == 0 else -1])
            h = np.array(l.interpolate(l.project(q)).coords[0]); s['meets'].append((e, j))
            ins = 0 if e == 0 else len(s['c']); k = 0 if e == 0 else -1
            for f in EACH: s[f] = np.insert(s[f], ins, s[f][k])
            s['c'] = np.insert(s['c'], ins, h, axis=0); m = float(S[j]['w'][int(np.argmin(np.hypot(*(S[j]['c'] - h).T)))]); s['w'][0 if e == 0 else -1] = max(3., min(s['w'][k], m * .9)) # does not look out on the far side
    S[:] = [s for s in S if not s.get('drop') and len(s['c']) > 1]
    for s in S: s['line'] = LineString(s['c'])


def ribbon(c, w):
    disc = shapely.buffer(shapely.points(c), w / 2, quad_segs=10); return unary_union(shapely.convex_hull(shapely.union(disc[:-1], disc[1:])))


def close(g, r): return g.buffer(r, quad_segs=8).buffer(-r, quad_segs=8)
def polys(g): return [p for p in (g.geoms if hasattr(g, 'geoms') else [g]) if p.geom_type == 'Polygon' and p.area > .5]


def crossings(S):
    """Where streets meet: (street, other street, place, how far along, half width of the other, angle)."""
    T = STRtree([s['line'] for s in S]); a, b = T.query([s['line'].buffer(.3) for s in S], predicate='intersects'); out = []
    for i, j in zip(a, b):
        if i == j: continue
        x = S[i]['line'].buffer(.3).intersection(S[j]['line'])
        for g in getattr(x, 'geoms', [x]):
            if g.is_empty: continue
            q = g.interpolate(.5, normalized=True) if g.geom_type == 'LineString' else g.centroid; s, t = S[i]['line'].project(q), S[j]['line'].project(q)
            u, v = [np.subtract(l.interpolate(min(l.length, r + 2)).coords[0], l.interpolate(max(0, r - 2)).coords[0]) for l, r in ((S[i]['line'], s), (S[j]['line'], t))]; sin = abs(u[0] * v[1] - u[1] * v[0]) / (np.hypot(*u) * np.hypot(*v) + 1e-9)
            k = int(np.clip(round(t / max(S[j]['line'].length, 1e-6) * (len(S[j]['w']) - 1)), 0, len(S[j]['w']) - 1)); out.append((int(i), int(j), (q.x, q.y), s, S[j]['w'][k] / 2, sin, t))
    return out


def surface(S, X):
    for s in S: s['road'] = ribbon(s['c'], s['w'])
    big, every = unary_union([s['road'] for s in S if s['main']]), unary_union([s['road'] for s in S]); more = []; two = [x for x in X if S[x[0]]['main'] and S[x[1]]['main']]
    for r, some, g, most in ((2.5, X, every, 60), (6, X, every, 110), (10, two, big, 260)): # the arc at a corner: 6 m, between two big roads 10 m (IRC:SP:41). Where that would fill too much, as between two roads side by side, a smaller one
        if not some: continue
        zone = unary_union([Point(x[2]).buffer(x[4] + float(np.median(S[x[0]]['w'])) / 2 + r + 5) for x in some]); shapely.prepare(zone); more += [p for p in polys(close(g.intersection(zone.buffer(30)), r).difference(g)) if p.area < most and zone.intersects(p)]
    g = unary_union([every] + [p.buffer(.03) for p in more]); g = unary_union([Polygon(p.exterior, [h for h in p.interiors if Polygon(h).buffer(-2).area > 12]) for p in polys(close(g, 1.5))]) # no slivers of grass
    return g.buffer(-1.4, quad_segs=6).buffer(1.4, quad_segs=6), big # 1.4, not 1.5: streets are 3 m wide at least and would be gone


def calm(k, short=14):
    """The number of lanes changes seldom: not for less than about 40 m."""
    k = ni.median_filter(k, 15, mode='nearest')
    while True:
        r = [0, *np.flatnonzero(np.diff(k)) + 1, len(k)]; s = [(b - a, a, b) for a, b in zip(r, r[1:])]
        if len(s) < 2 or min(s)[0] >= short: return k
        _, a, b = min(s); near = [k[a - 1]] if a else []; near += [k[b]] if b < len(k) else []; k[a:b] = min(near)


def lines(S, X, road):
    """The marks of IRC:35-2015 (Code of practice for road markings), Tables 4.3 and 6: a centre line on streets of 5.5 m and more, 3 m and 6 m apart; 30 m before a junction 6 m and 3 m apart, the last 15 m through, because nobody
    may overtake at a junction (Driving Regulations 2017, 14); a double line through between two lanes each way; lane lines 3 m and 6 m, near a junction 3 m and 3 m; give way lines where a small street comes to a big one."""
    out = []; made = Counter(); stop = defaultdict(list); shapely.prepare(road)
    for i, j, q, s, h, sin, t in X:
        a, b = S[i], S[j]; ends_here = min(t, b['line'].length - t) < 4; mine = min(s, a['line'].length - s) < 4
        if (a['main'] and b['main']) or (not a['main'] and (b['main'] or mine or not ends_here)): stop[i].append((s, h / max(sin, .45) + 2.5))
    order = sorted(range(len(S)), key=lambda i: (-S[i]['main'], -float(np.median(S[i]['w'])))); rank = {i: k for k, i in enumerate(order)}; T = STRtree([s['road'] for s in S])
    def paint(l, full, u, v, mid=False):
        if full: at = np.arange(u, v - .5, 4.); e = np.minimum(at + 4, v)
        else:
            far, near_ = (6., 15.) if mid else (3., 0.); at, e = [], []; x = u # m is how long the mark is, g the gap
            while x < v - 1:
                d = min(x - u, v - x); m, g = (4., 0.) if mid and d < 15 and v - u > 45 else ((6., 3.) if mid else (3., 3.)) if d < 45 and v - u > 45 else (3., 6.)
                at.append(x); e.append(min(x + m, v)); x += m + g
            at, e = np.array(at), np.array(e)
        if not len(at): return
        p, q = shapely.get_coordinates(shapely.line_interpolate_point(l, at)), shapely.get_coordinates(shapely.line_interpolate_point(l, e)); ok = shapely.contains_xy(road, p[:, 0], p[:, 1]) & shapely.contains_xy(road, q[:, 0], q[:, 1])
        out.extend(np.round(np.c_[p, q][ok], 2).tolist()); made['through' if full else 'broken'] += int((e - at)[ok].sum())
    for i, s in enumerate(S):
        c, w, l = s['c'], s['w'], s['line']; far = np.r_[0, np.cumsum(np.hypot(*np.diff(c, axis=0).T))]
        if far[-1] < 14: continue
        ok = w >= 5.4
        for x, r in stop[i]: ok &= abs(far - x) > r
        for j in T.query(l, predicate='intersects'):
            if rank[int(j)] < rank[i]: ok &= ~shapely.contains_xy(S[j]['road'].buffer(-.4), c[:, 0], c[:, 1]) # there the lines of the bigger road are painted
        one = np.array([s['one'][k] for k in range(len(c))]) & (s['pair'] <= 0); n = left(ways_of(c)); k = calm(np.where(one, np.maximum(1, np.round(w / LANE)), 100 + np.maximum(1, np.round(w / 2 / LANE))).astype(int))
        for u, v in [(a, b) for v_ in np.unique(k) for a, b in runs(ok & (k == v_))]:
            if v - u < 4: continue
            m = int(k[u])
            if (s['div'][u:v] > 0).any(): # beside a divider: a line along it on both sides, and the lanes of each half
                for a, b in runs(s['div'][u:v] > 0):
                    if b - a < 3: continue
                    a, b = u + a, u + b
                    for g in (1, -1):
                        lo = s['off'][a:b] * g + s['div'][a:b] / 2; hi = w[a:b] / 2; lanes = max(1, round(float(np.median(hi - lo)) / LANE))
                        for t in range(lanes): f = lo + .25 if t == 0 else lo + (hi - lo) * t / lanes; q = LineString(c[a:b] + n[a:b] * (g * f)[:, None]); paint(q, t == 0, 0, q.length)
            free = s['div'][u:v] <= 0
            if not free.all():
                for a, b in runs(free):
                    if b - a < 4: continue
                    for f, full, x in rows_(m): q = LineString(c[u + a:u + b] + n[u + a:u + b] * (w[u + a:u + b] * f / 2 + x)[:, None]); paint(q, full, 0, q.length, f == 0 and m >= 100)
                continue
            for f, full, x in rows_(m): q = LineString(c[u:v] + n[u:v] * (w[u:v] * f / 2 + x)[:, None]); paint(q, full, 0, q.length, f == 0 and m >= 100)
    for i, j, q, s, h, sin, t in X: # give way: two broken lines, 0.2 m wide, 0.3 m apart, across the half on which one comes
        a, b = S[i], S[j]
        if a['main'] or not b['main'] or sin < .5: continue
        l = a['line']; far = np.linspace(0, l.length, len(a['w']))
        for g in (1, -1): # comes along the line, or against it
            x = s - g * (h / sin + 1.0)
            if not 3 < x < l.length - 3 or abs(x - (0 if g > 0 else l.length)) < 12: continue
            k = int(np.clip(round(x / l.length * (len(a['w']) - 1)), 0, len(a['w']) - 1)); wide = a['w'][k]
            if wide < 5.4 or (a['one'][k] and g < 0): continue
            for r in (0, .5):
                p0, p1 = (np.array(l.interpolate(np.clip(x - g * r + o, 0, l.length)).coords[0]) for o in (-.5, .5)); d = (p1 - p0) / max(np.hypot(*(p1 - p0)), 1e-6) * g; side = np.array([-d[1], d[0]]); p = (p0 + p1) / 2; f0, f1 = (-wide / 2 + .25 if a['one'][k] else .15), wide / 2 - .25
                for f in np.arange(f0, f1 - .3, .9):
                    u, v = p + side * f, p + side * min(f + .6, f1)
                    if road.contains(LineString([u, v])): out.append([*np.round([*u, *v], 2).tolist(), .1]); made['give way'] += 1
    return out, dict(made)


def rows_(m): # where the lines go: part of the half width, through or broken, metres beside that
    if m < 100: return [(2 * t / m - 1, False, 0) for t in range(1, m)]
    return ([(0, True, .13), (0, True, -.13)] if m > 101 else [(0, False, 0)]) + [(g * t / (m - 100), False, 0) for t in range(1, m - 100) for g in (1, -1)]


def build(ways, up, say=print, known=()):
    S = pairs(strokes(ways), ways); used = defaultdict(list)
    fit(S, ways, up, used)
    have = unary_union([ribbon(s['c'], s['w']) for s in S]); shapely.prepare(have); extra = 0
    for l, a, b, p in up: # recorded roads that are on no other map
        g = LineString(l); m = max(3, int(g.length / STEP) + 1); c = shapely.get_coordinates(shapely.line_interpolate_point(g, np.linspace(0, g.length, m))); c = c + left(ways_of(c)) * (a - b) / 2; free = ~shapely.contains_xy(have, c[:, 0], c[:, 1])
        for u, v in runs(free):
            if v - u < 4: continue
            u, v = max(0, u - 1), min(m, v + 1); q = c[u:v]; extra += LineString(q).length; S.append({'c': soft(q, np.full(len(q), .3), stiff_for(18, .3)), 'w': np.full(len(q), a + b), 'own': np.full(len(q), -1), 'pair': np.zeros(len(q)), 'nodes': set(), 'ends': [None, None], 'tied': [None, None], 'ring': False, 'main': False, 'loose': True, 'rec': np.ones(len(q), bool), 'target': (q, np.full(len(q), a + b))})
    err = np.concatenate([abs(s['w'] - s['target'][1])[s['rec']] for s in S]); mid = np.concatenate([np.hypot(*(s['c'] - s['target'][0])[s['rec']].T) for s in S])
    told = divide(S, ways, known); tie(S, ways); X = crossings(S); D = dividers(S, X, known); say('dividers, metres', told, '| made', len(D), 'pieces,', round(sum(LineString(d[0]).length for d in D)), 'm, recorded', round(sum(LineString(d[0]).length for d in D if d[2] >= 0)), 'of', round(sum(LineString(k[0]).length for k in known)))
    for s in S: s['one'] = np.array([k >= 0 and bool(ways[k]['one']) for k in s['own']])
    road, big = surface(S, X); marks, made = lines(S, X, road); TB = [(j, s['road'].buffer(1.5)) for j, s in enumerate(S) if s['main']]; T = STRtree([r for _, r in TB]); clean = []
    for c, w, k, i in D: # not into the mouth of another big street
        l = LineString(c); o = [TB[q][1] for q in T.query(l, predicate='intersects') if TB[q][0] != i]; l = l.difference(unary_union(o)) if o else l
        clean += [[shapely.get_coordinates(q), w, k, i] for q in getattr(l, 'geoms', [l]) if q.length > 5]
    D = clean
    say('roads: streets', len(S), 'from', len(ways), 'pieces; divided road joined', round(sum((s['pair'] > 0).sum() for s in S) * STEP / 1000, 1), 'km; recorded but on no other map', round(extra), 'm; meetings', len(X) // 2)
    say('roads against the records: width median', round(float(np.median(err)), 2), 'p90', round(float(np.percentile(err, 90)), 2), 'm, middle median', round(float(np.median(mid)), 2), 'p90', round(float(np.percentile(mid, 90)), 2), 'm'); say('lines by rule, metres', made, 'pieces', len(marks))
    return road, big, marks, S, D


def kinks(road, most=65):
    """How jagged are the edges? Places where the edge turns more than this many degrees within 3 m. An arc of 6 m turns 29, the round end of a lane 50."""
    at = []; long = 0
    for p in polys(road):
        for ring in (p.exterior, *p.interiors):
            g = np.asarray(ring.coords); far = np.r_[0, np.cumsum(np.hypot(*np.diff(g, axis=0).T))]; m = int(far[-1]); long += m
            if m < 12: continue
            x = np.linspace(0, far[-1], m, endpoint=False); c = np.stack([np.interp(x, far, g[:, 0]), np.interp(x, far, g[:, 1])], 1); v = np.roll(c, -1, 0) - c; a = np.arctan2(v[:, 1], v[:, 0]); t = abs(np.angle(np.exp(1j * (np.roll(a, -3) - a)))) > math.radians(most)
            at += [tuple(np.round(c[(u + v) // 2]).astype(int).tolist()) for u, v in runs(t)]
    return len(at), long / 1000, at
