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
near = np.array([kt.query(along(np.r_[h, h[:1]], .5))[0].min() for h in H]); ok((near < .1).sum() == 0, f'no house on a kerb: {(near < .1).sum()}')
P = np.array([t[1:3] for t in T['trees']], float); d = at(P); k = kt.query(P)[0]; ok((d < .75).sum() == 0 and (k < 1.0).sum() == 0, f'trees 1 m clear: nearest to a street {d.min():.2f} m, to a kerb {k.min():.2f} m, of {len(P)}') # the picture of distances is good to 0.25 m
D = np.concatenate([along(q[3]) for q in T['dividers']]); d = at(D); ok((d > -2).mean() < .01, f'dividers stand inside the street: {(d > -2).mean():.1%} nearer than 2 m to its edge ({len(D) / 2000:.1f} km)')
L = np.array([q[:2] for q in T['lamps']], float); on = cKDTree(D).query(L)[0] < .8; d = at(L); lost = ~on & (d < 0); ok(lost.sum() == 0, f'lamps on a divider {on.sum()}, beside the street {(~on).sum()}, in the middle of a lane {lost.sum()}')
print('RULES failed', bad); sys.exit(bad > 0)
