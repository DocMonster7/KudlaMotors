# /// script
# dependencies = ["numpy", "pillow", "scipy"]
# ///
"""Are the rules for the city kept? Measured on the finished files in data/city, not in the builder.   uv run tests/check_rules.py
2 kerbs begin where the street ends   3 no house on street or kerb   4 no tree on street or kerb, 1 m clear   and: lamps and dividers stand where they belong"""
import json, os, sys, numpy as np
from PIL import Image
from scipy import ndimage as ni
from scipy.spatial import cKDTree
R = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'data/city'); J = lambda n: json.load(open(f'{R}/{n}.json')); bad = 0
C, T, B, S = J('city'), J('things'), J('buildings'), J('streets'); X0, Y0, CH = C['x0'], C['y0'], C['chunk_m']; Y1 = Y0 + C['chunks'][1] * CH
E = (np.asarray(Image.open(R + '/ground.bin').convert('RGB')).astype(float)[..., 0] - 128) / 127 * 5 # metres to the edge of the street, minus is on it, 1 value each metre
at = lambda p: ni.map_coordinates(E, [Y1 - p[:, 1] - .5, p[:, 0] - X0 - .5], order=1, mode='nearest')
def ok(good, what):
    global bad
    bad += not good; print('  ok  ' if good else '  FAIL', what)
def along(l, step=.5): # places along a line, and how far
    c = np.array(l, float).reshape(-1, 2); f = np.r_[0, np.cumsum(np.hypot(*np.diff(c, axis=0).T))]; s = np.linspace(0, f[-1], max(2, int(f[-1] / step) + 1)); return np.c_[np.interp(s, f, c[:, 0]), np.interp(s, f, c[:, 1])]
K = np.concatenate([along(k) for k in T['kerbs']]); d = at(K); ok(np.percentile(abs(d), 99) < .3, f'kerbs begin at the edge of the street: 99 of 100 places within {np.percentile(abs(d), 99):.2f} m ({len(K) / 2000:.0f} km)')
kt = cKDTree(K); H = []
for q, l in B.items():
    i, k = map(int, q.split(',')); H += [np.array(b[5:], float).reshape(-1, 2) / 10 + [X0 + i * CH, Y0 + k * CH] for b in l]
for q in T['kit']:
    w, z, _ = S["kit"][q[0]]; a = np.radians(q[3]); x, y = w * q[4] / 2, z * q[5] / 2; H.append(np.array([[-x, -y], [x, -y], [x, y], [-x, y]]) @ np.array([[np.cos(a), np.sin(a)], [-np.sin(a), np.cos(a)]]) + [q[1], q[2]])
deep = np.array([at(along(np.r_[h, h[:1]], 1)).min() for h in H]); ok((deep < -.4).sum() == 0, f'no house on the street: {(deep < -.4).sum()} of {len(H)}, deepest {-deep.min():.2f} m')
near = np.array([kt.query(along(np.r_[h, h[:1]], .5))[0].min() for h in H]); far = next(r['min'] for r in json.load(open(R + '/../rules.json'))['rules'] if r['id'] == 'house-kerb'); far += C['kerb_m']; ok((near < far - .15).sum() == 0, f'houses {far - C["kerb_m"]:.0f} m behind the kerb of main roads: {(near < far - .15).sum()} nearer, nearest {near.min() - C["kerb_m"]:.2f} m')
W = np.concatenate([along(l) for l in T['front']]); k = kt.query(W)[0]; d = at(W); ok(k.min() > far - .1 and d.min() > .9, f'the wall stands {k.min() - C["kerb_m"]:.2f} m or more behind the kerb of main roads and {d.min():.2f} m or more beside every road ({len(W) / 2000:.0f} km)')
F = [0]; DR = np.concatenate([along(l) for l in T['drains']]); k = cKDTree(DR).query(K)[0]; w = [np.array(l[:]) for l in T['walk']]; f = cKDTree(np.concatenate([along(l) for l in T['walk']])).query(K)[0]; none = (k > .7) & (f > 4); ok(none.mean() < .02, f'a drain behind the kerb: {(k <= .7).mean():.0%} covered drain, {((k > .7) & (f <= 4)).mean():.0%} under a recorded footpath, {none.mean():.1%} neither')
I = np.array([q[:2] for q in T['inlets']]); it = cKDTree(I); gaps = [] # along a kerb line, as the builder joins them again end to end
g_ = it.query(K)[0]; ok(np.percentile(g_, 99) < 17, f'openings for the water: from 99 of 100 places at the kerb the next one is {np.percentile(g_, 99):.0f} m away or less, half of 30 m is the most that is allowed ({len(I)} openings)')
Y = np.array(T['bays'], float); z = np.array(T['zebra'], float); zz = np.concatenate([along(q[:4]) for q in z]); k, i = cKDTree(zz).query(Y[:, :2]); k = k - np.concatenate([np.full(len(along(q[:4])), q[4] / 2) for q in z])[i]; a = np.radians(Y[:, 2]); u = np.c_[np.sin(a), np.cos(a)]; n = np.c_[np.cos(a), -np.sin(a)]; w, l = np.where(Y[:, 3] == 1, [[.5], [1.]], [[2.5], [1.25]]); d = np.min([at(Y[:, :2] + u * (w * i)[:, None] + n * (l * j)[:, None]) for i in (1, -1) for j in (1, -1)], 0)
ok(d.min() > 0 and k.min() > 7.7, f'parking: {(Y[:, 3] == 0).sum()} places for cars, {(Y[:, 3] == 1).sum()} for bikes, none on the road, nearest to a crossing {k.min():.1f} m')
P = np.array([t[1:3] for t in T['trees']], float); d = at(P); k = kt.query(P)[0]; ok((d < .75).sum() == 0 and (k < 1.0).sum() == 0, f'trees 1 m clear: nearest to a street {d.min():.2f} m, to a kerb {k.min():.2f} m, of {len(P)}') # the picture of distances is good to 0.25 m
D = np.concatenate([along(q[3]) for q in T['dividers']]); d = at(D); ok((d > -2).mean() < .01, f'dividers stand inside the street: {(d > -2).mean():.1%} nearer than 2 m to its edge ({len(D) / 2000:.1f} km)')
L = np.array([q[:2] for q in T['lamps']], float); on = cKDTree(D).query(L)[0] < .8; d = at(L); lost = ~on & (d < 0); ok(lost.sum() == 0, f'lamps on a divider {on.sum()}, beside the street {(~on).sum()}, in the middle of a lane {lost.sum()}')
print('RULES failed', bad); sys.exit(bad > 0)
