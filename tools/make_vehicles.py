"""Models our own buses (MIT). Run it before tools/import_vehicles.py: build/bpy-env/bin/python tools/make_vehicles.py build/own
Metres. In Blender the front looks along -y; the left side, where the doors are, is +x. Paint is the material body_paint; every bus gets its own."""
import bpy, bmesh, math, sys
from mathutils import Vector, Matrix
OUT = sys.argv[-1]; X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
def lin(h): return tuple((lambda c: ((c + .055) / 1.055) ** 2.4 if c > .04 else c / 12.92)(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)) + (1,)
def mat(h, rough=.75):
    m = bpy.data.materials.get(h) or bpy.data.materials.new(h); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = lin(h); b.inputs['Roughness'].default_value = rough; m.diffuse_color = lin(h); return m
def new(bm, colour=None, rot=None, at=(0, 0, 0)):
    me = bpy.data.meshes.new('m'); bm.normal_update(); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new('m', me); bpy.context.collection.objects.link(o)
    if colour: me.materials.append(mat(colour))
    me.transform(Matrix.Translation(at) @ (rot or Matrix()).to_4x4()); return o
def cube(size): bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bmesh.ops.scale(bm, vec=size, verts=bm.verts); return bm
def box(size, at, colour, r=.03, seg=2, rot=None):
    bm = cube(size); r = min(r, min(size) * .49); bmesh.ops.bevel(bm, geom=bm.edges[:], offset=r, segments=seg, affect='EDGES', profile=.5); return new(bm, colour, rot, at)
def plate(w, h, t, at, colour, r=.08, rot=None):
    """A thin plate in the x-z plane with round corners: windows, doors, lights."""
    bm = cube((w, t, h)); e = [e for e in bm.edges if abs((e.verts[0].co - e.verts[1].co).normalized().y) > .9]; bmesh.ops.bevel(bm, geom=e, offset=min(r, w * .49, h * .49), segments=4, affect='EDGES', profile=.5)
    return new(bm, colour, rot, at)
def tube(r, l, at, colour, axis='X', seg=20, bevel=.02):
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=l)
    if bevel: bmesh.ops.bevel(bm, geom=[e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-5], offset=bevel, segments=2, affect='EDGES', profile=.5)
    return new(bm, colour, {'X': Matrix.Rotation(math.pi / 2, 4, 'Y'), 'Y': Matrix.Rotation(math.pi / 2, 4, 'X'), 'Z': Matrix()}[axis], at)
SIDE = Matrix.Rotation(math.pi / 2, 4, 'Z')
def shell(size, z0, round_top, round_side, bands, shape, arches, cuts=()):
    """A body: rounded box, coloured in bands by height, pushed into shape, with holes for the wheels."""
    w, l, h = size; bm = cube(size); bmesh.ops.translate(bm, vec=(0, 0, z0 + h / 2), verts=bm.verts)
    up = [e for e in bm.edges if abs((e.verts[0].co - e.verts[1].co).normalized().z) > .9]; bmesh.ops.bevel(bm, geom=up, offset=round_side, segments=4, affect='EDGES', profile=.5)
    top = [e for e in bm.edges if min(v.co.z for v in e.verts) > z0 + h - .01 and len({round(f.normal.z) for f in e.link_faces}) > 1]; bmesh.ops.bevel(bm, geom=top, offset=round_top, segments=4, affect='EDGES', profile=.5)
    for z, _ in bands[1:]: bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, z), plane_no=(0, 0, 1))
    for y in cuts: bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, y, 0), plane_no=(0, 1, 0))
    o = new(bm)
    for _, c in bands: o.data.materials.append(mat(c))
    for f in o.data.polygons: f.material_index = max(i for i, (z, _) in enumerate(bands) if i == 0 or f.center.z > z)
    for v in o.data.vertices: v.co = shape(v.co)
    for y, r, wide in arches:
        c = tube(r, w * 2, (0, y, wide), '1d1d21', bevel=0, seg=28); m = o.modifiers.new('a', 'BOOLEAN'); m.object = c; m.operation = 'DIFFERENCE'; m.solver = 'EXACT'; bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier='a'); bpy.data.objects.remove(c)
    return o
def pane4(pts, colour, r=.06, t=.012):
    """A thin pane between four corners, with round corners."""
    bm = bmesh.new(); f = bm.faces.new([bm.verts.new(p) for p in pts]); f.normal_update(); n = f.normal.copy(); mid = sum((Vector(p) for p in pts), Vector()) / 4
    if n.dot(mid - Vector((0, mid.y * .5, .9))) < 0: n = -n
    bmesh.ops.bevel(bm, geom=bm.verts[:], offset=r, segments=4, affect='VERTICES', profile=.5)
    e = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:]); bmesh.ops.translate(bm, vec=n * t, verts=[v for v in e['geom'] if isinstance(v, bmesh.types.BMVert)]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return new(bm, colour)
def wheel(name, r, w, at, hub='d9dde2', out=1):
    p = [tube(r, w, (0, 0, 0), '26262a', seg=24, bevel=min(.05, w * .25)), tube(r * .62, w + .012, (0, 0, 0), hub, seg=20, bevel=.015), tube(r * .5, w + .02, (0, 0, 0), '8f959d', seg=20, bevel=0), tube(r * .2, w + .07, (0, 0, 0), hub, seg=10, bevel=.01)]
    for k in range(6): a = k * math.pi / 3; p.append(tube(r * .055, w + .04, (0, math.cos(a) * r * .36, math.sin(a) * r * .36), '3a3a40', seg=6, bevel=0))
    o = join(p, name); o.location = at; return o
def join(parts, name):
    bpy.ops.object.select_all(action='DESELECT')
    for p in parts: p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]; bpy.ops.object.join(); o = parts[0]; o.name = o.data.name = name
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38)); m = o.modifiers.new('n', 'WEIGHTED_NORMAL'); m.keep_sharp = True; bpy.ops.object.modifier_apply(modifier='n'); return o
def save(name):
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{name}.glb', export_format='GLB', export_apply=True, export_yup=True)
    print('MADE', name, sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == 'MESH' for p in o.data.polygons), 'triangles')
def fresh(): bpy.ops.wm.read_factory_settings(use_empty=True)
GLASS, FRAME, BLACK, STEEL = '35505e', '1d1d21', '26262a', 'c3c8ce'


def body(L, W, H, paint, band, axles, r):
    """A tall box with slightly round sides and roof, in bands: skirt, paint, a stripe, paint, light roof; with holes for the wheels."""
    half = [(.485, .36), (.5, .75), (.5, 1.5), (.487, H - .62), (.468, H - .28), (.40, H - .1), (.25, H - .02), (0, H)]; ring = [(x * W, z) for x, z in half] + [(-x * W, z) for x, z in half[-2::-1]]
    bm = bmesh.new(); rows = []
    for y, wide, lean in ((-L / 2, .955, .10), (-L / 2 + .10, .99, .06), (-L / 2 + .32, 1, 0), (L / 2 - .2, 1, 0), (L / 2 - .05, .99, 0), (L / 2, .965, 0)): rows.append([bm.verts.new((x * wide, y + lean * max(0, z - 1.3) / 1.6, z if z < H - .3 or 0 < abs(y) < L / 2 - .3 else z - .05 * (abs(y) > L / 2 - .15))) for x, z in ring])
    for a, b in zip(rows, rows[1:]):
        for k in range(len(ring) - 1): bm.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
        bm.faces.new((a[-1], a[0], b[0], b[-1]))
    bm.faces.new(rows[0][::-1]); bm.faces.new(rows[-1]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bands = [(0, '2b2c2f'), (.52, paint), (.98, band), (1.2, paint), (H - .3, 'e9e7df')]
    for z, _ in bands[1:]: bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, z), plane_no=(0, 0, 1))
    o = new(bm)
    for _, c in bands: o.data.materials.append(coat() if c == 'paint' else mat(c))
    for f in o.data.polygons: f.material_index = max(i for i, (z, _) in enumerate(bands) if i == 0 or f.center.z > z)
    for y in axles:
        for side in (-1, 1):
            c = tube(r * 1.22, .62, (side * (W / 2 - .2), y, r * 1.02), '141416', bevel=0, seg=24); m = o.modifiers.new('a', 'BOOLEAN'); m.object = c; m.operation = 'DIFFERENCE'; m.solver = 'EXACT'; bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier='a'); bpy.data.objects.remove(c)
    return o
def coat():
    m = bpy.data.materials.get('body_paint') or bpy.data.materials.new('body_paint'); m.use_nodes = True; return m
def painted(o): o.data.materials.clear(); o.data.materials.append(coat()); return o
def bar(a, b, r, colour, seg=6):
    a, b = Vector(a), Vector(b); d = b - a; o = tube(r, d.length, (0, 0, 0), colour, 'Z', seg, 0); o.data.transform(Matrix.Translation((a + b) / 2) @ d.to_track_quat('Z', 'Y').to_matrix().to_4x4()); return o
def pane(name): # window_glass: a pane; window_open: nothing there, only drawn as something dark when one is far away
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name); m.use_nodes = True; m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = lin('23323b' if name == 'window_glass' else '15181b'); return m
def glazed(o, name): o.data.materials.clear(); o.data.materials.append(pane(name)); return o
def ring(w, h, t, at, colour, wide, rot=None):
    """A frame of four bars, open in the middle."""
    bars = [box((w, t, wide), (0, 0, s * (h - wide) / 2), colour, .004, 1) for s in (-1, 1)] + [box((wide, t, h - 2 * wide), (s * (w - wide) / 2, 0, 0), colour, .004, 1) for s in (-1, 1)]; to = Matrix.Translation(at) @ (rot or Matrix())
    for b in bars: b.data.transform(to)
    return bars
def holes(o, axis, side, rects):
    """Cuts openings into one side of the body. axis 0: left or right side, rects are (y0, y1, z0, z1); axis 1: front or back, rects are (x0, x1, z0, z1)."""
    bm = bmesh.new(); bm.from_mesh(o.data); reach = max(abs(v.co[axis]) for v in bm.verts); other = 1 - axis
    there = lambda f: f.calc_center_median()[axis] * side > reach * .84 and abs(f.normal[axis]) > .8
    for a, b, z0, z1 in rects:
        for k, at in ((other, a), (other, b), (2, z0), (2, z1)):
            f = [f for f in bm.faces if there(f) and min(v.co[k] for v in f.verts) < at - 1e-4 and max(v.co[k] for v in f.verts) > at + 1e-4 and max(v.co[other] for v in f.verts) > a - 1e-4 and min(v.co[other] for v in f.verts) < b + 1e-4]; no = Vector((0, 0, 0)); no[k] = 1; co = no * at
            bmesh.ops.bisect_plane(bm, geom=list({v for x in f for v in x.verts}) + list({e for x in f for e in x.edges}) + f, plane_co=co, plane_no=no)
        out = [f for f in bm.faces if there(f) and a < f.calc_center_median()[other] < b and z0 < f.calc_center_median().z < z1]; assert out, ('no hole', axis, side, a, b); bmesh.ops.delete(bm, geom=out, context='FACES')
    bm.to_mesh(o.data); bm.free()
def bus(name, L, W, H, paint, band, carrier, glass_shut, doors):
    fresh(); r = .48; front = -L / 2 + .19 * L; back = front + .55 * L; p = [body(L, W, H, paint, band, (front, back), r)]; x = W / 2; top = H - .56; low = 1.52; dark = '15181b'; GL = '23323b'
    cut = {1: [], -1: []} # what is taken out of the walls, so that one can look in
    # the sides: windows with a frame, the lower half open with three bars in front of it
    ways = {1: [], -1: []}
    if 'front' in doors: ways[1].append((-L / 2 + .33, -L / 2 + 1.1))
    if 'back' in doors: ways[1].append((back + .72, back + 1.5))
    for s in (-1, 1):
        y = -L / 2 + (.5 if s < 0 else .5); stop = L / 2 - .35; step = .98
        while y + step <= stop + .01:
            if any(y < b + .06 and y + step > a - .06 for a, b in ways[s]): y += .1; continue
            m = y + step / 2; w = step - .13; h = top - low; at = x * .985
            p += ring(w + .05, h + .06, .03, (s * at, m, (low + top) / 2), '3a3d40', .045, SIDE); p.append(glazed(plate(w - .03, h * .49, .008, (s * at, m, top - h * .245), GL, .01, SIDE), 'window_glass')); p.append(glazed(plate(w - .03, h * .49, .008, (s * at, m, low + h * .245), GL, .01, SIDE), 'window_glass' if glass_shut else 'window_open')); cut[s].append((m - w / 2, m + w / 2, low, top))
            p.append(box((.03, w, .025), (s * (at + .012), m, (low + top) / 2), 'aeb3b7', .004, 1))
            if not glass_shut:
                for k in range(3): p.append(bar((s * (at + .025), y + .07, low + .08 + k * .11), (s * (at + .025), y + step - .07, low + .08 + k * .11), .008, 'b9bdc0'))
            y += step
        for z in (.98, 1.2, 1.42): p.append(box((.03, L - .7, .035), (s * x * .997, .05, z), 'c6c9cb', .006, 1) if z < 1.3 else box((.02, L - .9, .02), (s * x * .995, .05, z), 'c6c9cb', .004, 1))
    for a, b in ways[1]: # an open doorway with its steps and rails
        m = (a + b) / 2; w = b - a; p.append(glazed(plate(w, H - 1.0, .008, (x * .97, m, .42 + (H - 1.0) / 2), dark, .01, SIDE), 'window_open')); cut[1].append((a + .01, b - .01, .44, H - .6)); p.append(box((.05, .05, H - 1.0), (x, a - .02, .42 + (H - 1.0) / 2), 'c6c9cb', .01, 1)); p.append(box((.05, .05, H - 1.0), (x, b + .02, .42 + (H - 1.0) / 2), 'c6c9cb', .01, 1))
        for k in range(2): p.append(box((.12, w - .06, .03), (x - .04, m, .5 + k * .33), '8d9296', .006, 1))
        p.append(bar((x + .02, a + .1, 1.0), (x + .02, a + .1, 1.9), .016, 'd9b13a')); p.append(bar((x + .02, b - .1, 1.0), (x + .02, b - .1, 1.9), .016, 'd9b13a'))
    # the front: two panes, the board above, lamps and a steel bumper
    f = -L / 2; lean = Matrix.Rotation(-.0625, 4, 'X'); tilt = lambda z: f + .10 * max(0, z - 1.3) / 1.6
    z0, z1 = 1.42, H - .62
    for s in (-1, 1): p.append(glazed(plate(W * .43, z1 - z0, .012, (s * W * .222, tilt((z0 + z1) / 2) - .012, (z0 + z1) / 2), GL, .08, lean), 'window_glass')); p.append(bar((s * W * .1, tilt(z0) - .05, z0 + .02), (s * W * .3, tilt(z0 + .4) - .05, z0 + .42), .012, dark))
    p.append(plate(W * .80, .3, .03, (0, tilt(H - .42) - .012, H - .43), dark, .05, lean)); p.append(plate(W * .72, .2, .03, (0, tilt(H - .42) - .02, H - .43), 'e39a2c', .03, lean))
    p.append(plate(W * .5, .3, .04, (0, f - .004, 1.13), '2b2c2f', .05))
    for k in range(4): p.append(box((W * .46, .03, .02), (0, f - .03, 1.03 + k * .065), 'c6c9cb', .004, 1))
    for s in (-1, 1):
        p.append(plate(.44, .26, .05, (s * W * .36, f - .005, .87), '2b2c2f', .05)); lamp = tube(.095, .06, (s * W * .325, f - .025, .87), 'f4f1e4', 'Y', 18, .01); p.append(lamp); p.append(tube(.07, .06, (s * W * .405, f - .02, .87), 'e8842a', 'Y', 14, .01))
        p.append(bar((s * x * .93, f + .1, 2.32), (s * (x + .1), f - .22, 2.36), .014, dark)); p.append(box((.17, .05, .36), (s * (x + .1), f - .24, 2.16), dark, .03)); p.append(plate(.13, .3, .01, (s * (x + .1), f - .21, 2.16), 'aab4ba', .02))
    p.append(box((W * .97, .16, .24), (0, f + .0, .5), 'c6c9cb' if band != 'c6c9cb' else '6d7276', .04)); p.append(box((W * .5, .02, .06), (0, f - .085, .5), '2b2c2f', .008, 1))
    # behind: window, lamps, ladder, bumper
    b = L / 2; p += ring(W * .66, .62, .03, (0, b + .005, 2.05), '3a3d40', .05); p.append(glazed(plate(W * .61, .55, .012, (0, b + .014, 2.05), GL, .02), 'window_glass'))
    for s in (-1, 1): p.append(plate(.13, .5, .04, (s * W * .43, b + .005, 1.0), '2b2c2f', .03)); p.append(plate(.1, .2, .05, (s * W * .43, b + .012, 1.12), 'b3201c', .03)); p.append(plate(.1, .1, .05, (s * W * .43, b + .012, .95), 'e8842a', .03)); p.append(plate(.1, .08, .05, (s * W * .43, b + .012, .84), 'f4f1e4', .03))
    for s in (-1, 1): p.append(bar((-W * .28 + s * .17, b + .09, .75), (-W * .28 + s * .17, b + .09, H + .05), .014, 'b9bdc0'))
    for k in range(8): p.append(bar((-W * .28 - .17, b + .09, .85 + k * .29), (-W * .28 + .17, b + .09, .85 + k * .29), .011, 'b9bdc0'))
    p.append(box((W * .96, .12, .18), (0, b + .0, .5), '6d7276', .04)); p.append(box((W - .3, L - 1.2, .25), (0, .1, .42), '1b1c1e', .03, 1))
    if carrier: # luggage on the roof
        for s in (-1, 1):
            for z in (.08, .24): p.append(bar((s * W * .36, -L * .18, H + z), (s * W * .36, L * .40, H + z), .014, 'b9bdc0'))
        for k in range(9): y = -L * .18 + k * L * .0725; p.append(bar((-W * .36, y, H + .08), (W * .36, y, H + .08), .012, 'b9bdc0')); [p.append(bar((s * W * .36, y, H - .06), (s * W * .36, y, H + .24), .011, 'b9bdc0')) for s in (-1, 1)]
    else:
        for y in (-L * .2, L * .18): p.append(box((.8, .7, .09), (0, y, H + .02), 'd9d7cf', .03))
    holes(p[0], 0, 1, cut[1]); holes(p[0], 0, -1, cut[-1]); holes(p[0], 1, -1, [(s * W * .222 - W * .205, s * W * .222 + W * .205, z0 + .03, z1 - .03) for s in (-1, 1)]); holes(p[0], 1, 1, [(-W * .3, W * .3, 1.78, 2.32)])
    join(p, 'body')
    for n, y in (('front', front), ('back', back)):
        for s in (-1, 1): wheel(f'wheel-{n}-{"left" if s > 0 else "right"}', r, .27 if n == 'front' else .5, (s * (W / 2 - (.18 if n == 'front' else .3)), y, r), hub='a9adb0')
    save(name)
import os; os.makedirs(OUT, exist_ok=True)
bus('bus', 9.2, 2.34, 2.91, 'paint', 'e9e7df', False, False, ('front', 'back'))
bus('bus-express', 10.8, 2.45, 3.05, 'paint', 'd9b13a', True, True, ('front',))
bus('bus-state', 11.0, 2.5, 3.1, 'a32420', 'c6c9cb', False, False, ('front', 'back'))
