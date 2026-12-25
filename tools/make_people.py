"""Makes models/people/people.json: body, clothes and hair of Configura (MIT) and movements of the Universal Animation Library (CC0),
both cut down to the eleven parts a person of the game is made of, and two feet that only follow. Run with Blender:
  blender -b --disable-autoexec example_model.blend --python tools/make_people.py -- AnimationLibrary_Godot_Standard.glb models/people/people.json
Game axes: x right, y up, the person looks along -z. Blender's (x, y, z) becomes (-x, z, y)."""
import bpy, json, math, sys
from mathutils import Matrix, Vector, Quaternion
LIB, OUT = sys.argv[-2:]
P = ['pelvis', 'torso', 'head', 'arm_l', 'fore_l', 'arm_r', 'fore_r', 'thigh_l', 'shin_l', 'thigh_r', 'shin_r']
C = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))
g = lambda v: C @ Vector(v)
part = {}
for b in ['spine', 'spine.001', 'pelvis.L', 'pelvis.R']: part[b] = 0
for b in ['spine.002', 'spine.003', 'spine.004', 'shoulder.L', 'shoulder.R', 'breast.L', 'breast.R']: part[b] = 1
for b in ['spine.005', 'spine.006']: part[b] = 2
for s, k in (('.L', 0), ('.R', 2)):
    part['upper_arm' + s] = 3 + k; part['forearm' + s] = part['hand' + s] = 4 + k; part['thigh' + s] = 7 + k
    part['shin' + s] = 8 + k
    for b in ['foot', 'toe', 'heel.02']: part[b + s] = 11 + k // 2
arm = bpy.data.objects['metarig']; J = {b.name: g(arm.matrix_world @ b.head_local) for b in arm.data.bones}

def frame(d, z=Vector((0, 0, 1))):
    """A limb that points along d hangs along its own -y."""
    y = -d.normalized(); x = y.cross(z).normalized(); return Matrix((x, y, x.cross(y))).transposed()
def at(m, o): return m.to_4x4().copy() if o is None else Matrix.Translation(o) @ m.to_4x4()
hip = (J['thigh.L'] + J['thigh.R']) / 2; I = Matrix.Identity(3)
WAIST, NECK, TOP = 0.945, 1.32, 1.72
rest = [at(I, Vector((0, hip.y + 0.05, hip.z))), at(I, Vector((0, (WAIST + NECK) / 2, 0.0))), at(I, Vector((0, (NECK + TOP) / 2, 0.0)))] + [None] * 8
size = [[0.13, 0.28], [0.14, NECK - WAIST], [0.15, TOP - NECK]] + [None] * 8; L = {}
for i, a, b, r, ln in [(3, 'upper_arm.L', 'forearm.L', .05, 0), (4, 'forearm.L', 'hand.L', .045, .42), (5, 'upper_arm.R', 'forearm.R', .05, 0), (6, 'forearm.R', 'hand.R', .045, .42),
                       (7, 'thigh.L', 'shin.L', .075, 0), (8, 'shin.L', 'foot.L', .06, J['shin.L'].y), (9, 'thigh.R', 'shin.R', .075, 0), (10, 'shin.R', 'foot.R', .06, J['shin.R'].y)]:
    d = J[b] - J[a]; L[i] = ln or d.length; rest[i] = at(frame(d), J[a] + d.normalized() * L[i] / 2); size[i] = [r, L[i] + 0.04]

rest += [at(I, J['foot.L']), at(I, J['foot.R'])]

# ---- the pieces: points, normals, two strongest parts with their weights, triangles
pieces = {}
def piece(name, verts, norms, w, tris): 
    used = sorted({i for t in tris for i in t}); n = {o: k for k, o in enumerate(used)}
    pieces[name] = {'v': [round(c, 4) for i in used for c in verts[i]], 'n': [round(c, 2) for i in used for c in norms[i]], 'b': [w[i][0][k] for i in used for k in (0, 1)], 'w': [round(w[i][1][k], 2) for i in used for k in (0, 1)], 't': [n[i] for t in tris for i in t]}
def read(o):
    me = o.data; me.calc_loop_triangles(); m = o.matrix_world; nm = m.to_3x3().inverted().transposed()
    v = [g(m @ p.co) for p in me.vertices]; n = [g((nm @ p.normal).normalized()) for p in me.vertices]; w = []
    for p in me.vertices:
        q = {}
        for x in p.groups:
            b = part.get(o.vertex_groups[x.group].name.replace('DEF-', ''))
            if b is not None and x.weight > 0: q[b] = q.get(b, 0) + x.weight
        e = sorted(q.items(), key=lambda k: -k[1])[:2] or [(2, 1.0)]; e += [(e[0][0], 0.0)] * (2 - len(e)); s = sum(k[1] for k in e); w.append(([k[0] for k in e], [k[1] / s for k in e]))
    flip = m.determinant() * C.determinant() < 0
    return v, n, w, [tuple(t.vertices) if flip else tuple(reversed(t.vertices)) for t in me.loop_triangles] # Godot wants its front faces clockwise
REGION = {'torso': lambda p: .9 < p.y < 1.235 and abs(p.x) < .16, 'uarm': lambda p: .2 < abs(p.x) < .37, 'farm': lambda p: .36 < abs(p.x) < .63, 'hip': lambda p: .62 < p.y < .9 and abs(p.x) < .25, 'leg': lambda p: .17 < p.y < .63, 'foot': lambda p: p.y < .1}
for o in [o for o in bpy.data.objects if o.type == 'MESH' and '_' in o.name]:
    if o.name in ('Base_Eyes', 'Base_Mouth', 'Base_Eyebrows', 'Accessories_Cochlear Implant', 'Accessories_Necklace', 'Accessories_Earings'): continue
    v, n, w, t = read(o)
    if o.name != 'Base_Body': piece(o.name, v, n, w, t); continue
    cut = {k: [] for k in [*REGION, 'rest']} # the body in pieces, so that skin under clothes can be left out
    for f in t: cut[next((k for k, q in REGION.items() if all(q(v[i]) for i in f)), 'rest')].append(f)
    for k, f in cut.items(): f and piece('body_' + k, v, n, w, f)
def blob(name, places, r, seg=10, ring=6):
    v, n, t = [], [], []
    for c in places:
        o = len(v)
        for i in range(ring + 1):
            for j in range(seg):
                a, b = math.pi * i / ring, 2 * math.pi * j / seg; q = Vector((math.sin(a) * math.cos(b), math.cos(a), math.sin(a) * math.sin(b))); v.append(Vector(c) + Vector([q[k] * r[k] for k in range(3)])); n.append(Vector([q[k] / r[k] for k in range(3)]).normalized())
        for i in range(ring):
            for j in range(seg):
                a, b, c2, d = o + i * seg + j, o + i * seg + (j + 1) % seg, o + (i + 1) * seg + (j + 1) % seg, o + (i + 1) * seg + j; t += [(a, b, c2), (a, c2, d)]
    k = t[seg * 2]; 
    if (v[k[1]] - v[k[0]]).cross(v[k[2]] - v[k[0]]).dot(n[k[0]]) > 0: t = [x[::-1] for x in t]
    piece(name, v, n, [([2, 2], [1, 0])] * len(v), t)
def face(x, y): # how far in front the skin lies there
    h, f = bpy.data.objects['Base_Eyes'] if y > 1.44 else bpy.data.objects['Base_Head'], []
    return min((g(h.matrix_world @ p.co) for p in h.data.vertices), key=lambda p: abs(abs(p.x) - x) + abs(p.y - y) + (9 if p.z > 0 else 0)).z
ez, mz = face(.06, 1.51), face(0.02, 1.385); print('FACE', ez, mz)
blob('eye_white', [(.062, 1.512, ez), (-.062, 1.512, ez)], (.034, .042, .016)); blob('eye_dark', [(.058, 1.51, ez - .012), (-.058, 1.51, ez - .012)], (.017, .023, .009))
blob('brow', [(.064, 1.575, ez), (-.064, 1.575, ez)], (.036, .008, .012), 8, 4); blob('mouth', [(0, 1.385, mz - .002)], (.034, .008, .01), 8, 4)

# ---- movements: direction and turn of every bone, put on our own lengths
before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=LIB); lib = next(o for o in set(bpy.data.objects) - before if o.type == 'ARMATURE')
M3 = lambda m: C @ m.to_3x3().normalized() @ C.transposed(); W = lib.matrix_world
R0 = {b.name: M3(W @ b.matrix_local) for b in lib.data.bones}; H0 = {b.name: g(W @ b.head_local) for b in lib.data.bones}
assert (H0['DEF-toe.L'] - H0['DEF-foot.L']).z < 0 and H0['DEF-thigh.L'].x < 0, 'the library looks the other way'
scale = J['thigh.L'].y / H0['DEF-thigh.L'].y; B = ['DEF-hips', 'DEF-spine.003', 'DEF-head']
LIMB = [(3, 'upper_arm.L', 'forearm.L'), (4, 'forearm.L', 'hand.L'), (5, 'upper_arm.R', 'forearm.R'), (6, 'forearm.R', 'hand.R'), (7, 'thigh.L', 'shin.L'), (8, 'shin.L', 'foot.L'), (9, 'thigh.R', 'shin.R'), (10, 'shin.R', 'foot.R')]
JOINT = {3: J['upper_arm.L'], 5: J['upper_arm.R'], 7: J['thigh.L'], 9: J['thigh.R']}
SOLE = [Vector((s * .155, 0, z)) for s in (-1, 1) for z in (.09, -.17)]
def bake(action, n):
    a = bpy.data.actions[action]; lib.animation_data_create(); lib.animation_data.action = a
    if a.slots: lib.animation_data.action_slot = a.slots[0]
    out, feet = [], []; lo, hi = a.frame_range
    for k in range(n):
        f = lo + (hi - lo) * k / n; bpy.context.scene.frame_set(int(f), subframe=f % 1); pb = lib.pose.bones; H = {b.name: g(W @ b.head) for b in pb}; D = {b.name: M3(W @ b.matrix) @ R0[b.name].transposed() for b in pb}
        T = [None] * 11; o = hip + (H['DEF-hips'] - H0['DEF-hips']) * scale; r = [D[b] for b in B]
        T[0] = at(r[0], o + r[0] @ Vector((0, .05, 0))); waist = T[0] @ rest[0].inverted() @ Vector((0, WAIST, 0)); T[1] = at(r[1], waist + r[1] @ Vector((0, (NECK - WAIST) / 2, 0))); neck = T[1] @ Vector((0, (NECK - WAIST) / 2, 0)); T[2] = at(r[2], neck + r[2] @ Vector((0, (TOP - NECK) / 2, 0)))
        for i, p, q in LIMB:
            d = (H['DEF-' + q] - H['DEF-' + p]).normalized(); m = D['DEF-' + p] @ rest[i].to_3x3(); m = (-(m @ Vector((0, 1, 0)))).rotation_difference(d).to_matrix() @ m
            s = (T[1] @ rest[1].inverted() @ JOINT[i] if i < 6 else T[0] @ rest[0].inverted() @ JOINT[i]) if i in JOINT else T[i - 1] @ Vector((0, -L[i - 1] / 2, 0))
            T[i] = at(m, s + d * L[i] / 2)
        for i, s in ((8, '.L'), (10, '.R')): T.append(at(D['DEF-foot' + s], T[i] @ rest[i].inverted() @ J['foot' + s]))
        z = [T[11 if p.x < 0 else 12] @ rest[11 if p.x < 0 else 12].inverted() @ p for p in SOLE]; low = min(p.y for p in z)
        for t in T: t.translation.y -= low
        feet.append([(z[0].y + z[1].y, (z[0].z + z[1].z) / 2), (z[2].y + z[3].y, (z[2].z + z[3].z) / 2)]); out.append([round(c, 4) for t in T for c in (*t.translation, *(lambda q: (q.x, q.y, q.z, q.w))(t.to_quaternion()))])
    way = 0
    for k in range(n): # the way the standing foot goes back is the way the person goes forward
        s = 0 if feet[k][0][0] < feet[k][1][0] else 1; way += feet[(k + 1) % n][s][1] - feet[k][s][1]
    print('MOVE', action, 'one round goes', round(way, 2), 'm in', round((hi - lo) / bpy.context.scene.render.fps, 2), 's'); return {'way': round(way, 3), 'seconds': round((hi - lo) / bpy.context.scene.render.fps, 3), 'frames': out}
moves = {'walk': bake('Walk_Loop', 24), 'stand': bake('Idle_Loop', 16), 'run': bake('Jog_Fwd_Loop', 20), 'drive': bake('Driving_Loop', 8)}
json.dump({'about': 'Made by tools/make_people.py from Configura (MIT, Configura Team) and Universal Animation Library (CC0, Quaternius)', 'size': [[round(c, 4) for c in s] for s in size],
           'rest': [round(c, 5) for t in rest for c in (*t.translation, *(lambda q: (q.x, q.y, q.z, q.w))(t.to_quaternion()))], 'pieces': pieces, 'moves': moves}, open(OUT, 'w'), separators=(',', ':'))
print('PIECES', {k: len(v['t']) // 3 for k, v in pieces.items()})
