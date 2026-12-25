"""Models the small car, the city bus and the mini lorry (our own, MIT). Run: blender -b --python tools/make_vehicles.py -- models/vehicles
Metres. In Blender the front looks along -y; the left side is +x. Wheels are parts of their own, the game takes them off and turns them."""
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

# ================= the city bus: 10.4 x 2.46 x 3.05 m
fresh(); BLUE, CREAM = '2b7fc4', 'f6efdc'; W, L = 2.46, 10.4; FW, BW = -3.25, 2.15
def shape(c):
    k = max(0, (c.z - 1.3) / 1.75); return Vector((c.x * (1 - .045 * k), c.y + (.2 * k if c.y < -3 else -.06 * k if c.y > 3 else 0), c.z))
P = [shell((W, L, 2.7), .36, .3, .22, [(.36, BLUE), (1.12, CREAM), (1.24, FRAME), (2.62, CREAM)], shape, [(FW, .62, .48), (BW, .62, .48)])]
for y in (FW, BW): # dark wells and a lip round them
    P.append(box((W - .5, 1.3, .95), (0, y, .62), FRAME, .02))
tilt = math.atan(.045 * W / 2 / 1.75); side = lambda z: W / 2 * (1 - .045 * max(0, z - 1.3) / 1.75)
def pane(s, y, w, h, z, c=GLASS, t=.05, r=.09, out=.0): return plate(w, h, t, (s * (side(z) + out), y, z), c, r, Matrix.Rotation(-s * tilt, 4, 'Y') @ SIDE)
for s in (1, -1):
    for k in range(6):
        y = -2.45 + k * 1.23
        if s > 0 and k == 5: continue
        P += [pane(s, y, 1.16, .98, 1.98, FRAME, .045), pane(s, y, 1.04, .86, 1.98, GLASS, .062)]
        P.append(pane(s, y, 1.04, .035, 2.16, FRAME, .075, .01)) # the bar where the upper part slides
    P += [pane(s, -4.55, .62, .98, 1.98, FRAME, .045), pane(s, -4.55, .5, .86, 1.98, GLASS, .062)] if s < 0 else []
    P.append(box((.05, L - 1.0, .06), (s * W / 2, .1, .62), CREAM, .02))
    P.append(plate(.1, .1, .03, (s * (W / 2 + .005), -4.6, .85), 'f08a24', .05, SIDE)); P.append(plate(.1, .1, .03, (s * (W / 2 + .005), 4.7, .85), 'd62828', .05, SIDE))
for y in (-4.4, 3.7): # doors on the left, two leaves each
    P.append(plate(1.12, 2.12, .05, (side(1.6) + .005, y, 1.53), FRAME, .08, Matrix.Rotation(-tilt * .6, 4, 'Y') @ SIDE))
    for d in (-.27, .27): P += [plate(.5, 1.98, .06, (side(1.6) + .012, y + d, 1.53), 'e9c446', .06, Matrix.Rotation(-tilt * .6, 4, 'Y') @ SIDE), plate(.36, 1.2, .07, (side(1.7) + .014, y + d, 1.8), GLASS, .06, Matrix.Rotation(-tilt * .6, 4, 'Y') @ SIDE), plate(.36, .42, .07, (side(1.2) + .012, y + d, .86), GLASS, .06, SIDE)]
f = Matrix.Rotation(-math.atan(.2 / 1.75), 4, 'X'); fy = lambda z: -L / 2 + .2 * max(0, z - 1.3) / 1.75
P += [plate(2.12, 1.16, .05, (0, fy(1.9), 1.9), FRAME, .16, f), plate(2.0, 1.04, .07, (0, fy(1.9), 1.9), GLASS, .13, f), plate(1.66, .3, .07, (0, fy(2.64) - .01, 2.64), FRAME, .08, f), plate(1.54, .2, .09, (0, fy(2.64) - .01, 2.64), 'f2a33a', .05, f)]
for s in (-1, 1):
    w = Matrix.Rotation(-math.atan(.2 / 1.75), 4, 'X') @ Matrix.Rotation(s * .9, 4, 'Y'); P.append(box((.02, .025, .72), (s * .45, fy(1.62) - .06, 1.6), FRAME, .008, 1, w))
    P += [tube(.15, .06, (s * .86, -L / 2 - .01, .92), STEEL, 'Y'), tube(.115, .09, (s * .86, -L / 2 - .01, .92), 'fff6d0', 'Y'), tube(.07, .07, (s * .86, -L / 2 - .01, 1.13), 'f08a24', 'Y', 14)]
    P += [box((.06, .3, .05), (s * 1.2, -L / 2 - .02, 2.42), FRAME, .015), box((.2, .1, .4), (s * 1.27, -L / 2 - .16, 2.2), FRAME, .05, 3)] # mirrors
    P += [plate(.17, .5, .05, (s * .98, L / 2 + .005, .98), 'c92a2a', .05), plate(.17, .14, .06, (s * .98, L / 2 + .008, .8), 'f08a24', .05)]
P += [plate(1.1, .26, .05, (0, -L / 2 - .005, .92), FRAME, .06)] + [box((1.0, .03, .025), (0, -L / 2 - .035, .84 + k * .08), STEEL, .01, 1) for k in range(3)]
P += [box((2.5, .26, .26), (0, -L / 2 + .02, .47), 'e6e2d6', .08, 3), box((2.5, .22, .26), (0, L / 2 - .02, .47), 'e6e2d6', .08, 3), plate(.5, .13, .03, (0, -L / 2 - .12, .47), 'f2f2f2', .02), plate(.5, .13, .03, (0, L / 2 + .1, .47), 'f2f2f2', .02)]
P += [plate(1.8, .78, .05, (0, L / 2 - .03, 2.05), FRAME, .12), plate(1.68, .66, .07, (0, L / 2 - .03, 2.05), GLASS, .1)] + [box((1.2, .03, .03), (0, L / 2 + .01, .82 + k * .09), '1f5f95', .01, 1) for k in range(5)]
P += [box((1.5, 2.2, .2), (0, 1.4, 3.1), 'e6e2d6', .08, 3), box((1.2, .8, .1), (0, -2.4, 3.08), 'd9d3c2', .04)]
join(P, 'body')
for s, n in ((1, 'left'), (-1, 'right')): wheel('wheel-front-' + n, .48, .28, (s * 1.02, FW, .48)); wheel('wheel-back-' + n, .48, .5, (s * .93, BW, .48))
save('bus')

# ================= the mini lorry: 3.8 x 1.5 x 1.85 m, with boxes on it
fresh(); RED = 'e2583e'; CL = 1.3; C0 = -1.88
def cab(c):
    k = max(0, (c.z - .95) / .85); return Vector((c.x * (1 - .1 * k), c.y + (.3 * k if c.y < C0 + .5 else 0), c.z))
def moved(o, y): o.data.transform(Matrix.Translation((0, y, 0))); return o
FW, BW, R = -1.22, .88, .27
o = shell((1.5, CL, 1.52), .3, .16, .12, [(.3, RED), (1.72, 'f6efdc')], lambda c: cab(c + Vector((0, C0 + CL / 2, 0))), [(FW, .36, .27)]); P = [o]
P += [box((1.1, .8, .5), (0, FW, .5), FRAME, .02), box((.75, 3.3, .14), (0, .1, .42), FRAME, .03), box((1.12, .5, .34), (0, BW, .42), FRAME, .03)]
f = Matrix.Rotation(-math.atan(.3 / .85), 4, 'X'); P += [plate(1.24, .62, .05, (0, C0 + .16, 1.34), FRAME, .1, f), plate(1.14, .52, .07, (0, C0 + .16, 1.34), GLASS, .08, f)]
t = math.atan(.075 / .85)
for s in (-1, 1):
    a = Matrix.Rotation(-s * t, 4, 'Y') @ SIDE; P += [plate(.66, .52, .05, (s * .712, C0 + .72, 1.32), FRAME, .1, a), plate(.56, .42, .065, (s * .712, C0 + .72, 1.32), GLASS, .08, a), box((.03, .16, .035), (s * .76, C0 + 1.0, .98), FRAME, .01)]
    P += [tube(.12, .05, (s * .5, C0 - .005, .78), STEEL, 'Y'), tube(.092, .075, (s * .5, C0 - .005, .78), 'fff6d0', 'Y'), plate(.1, .07, .05, (s * .68, C0 + .02, .78), 'f08a24', .03), box((.05, .2, .04), (s * .77, C0 + .3, 1.2), FRAME, .01), box((.13, .07, .22), (s * .86, C0 + .22, 1.24), FRAME, .03, 3)]
    P += [box((.05, 2.42, .34), (s * .74, .68, .88), RED, .02)] + [box((.07, .07, .4), (s * .75, y, .87), 'b8402c', .015) for y in (-.48, .1, .68, 1.26, 1.85)]
    P += [plate(.12, .2, .05, (s * .62, 1.92, .55), 'c92a2a', .03), box((.3, .03, .28), (s * .6, BW + .42, .36), FRAME, .01)]
P += [plate(.5, .1, .04, (0, C0 - .01, .78), FRAME, .04), box((1.52, .16, .2), (0, C0 - .01, .42), 'e6e2d6', .06, 3), plate(.42, .11, .03, (0, C0 - .1, .42), 'f2f2f2', .02), box((1.5, 2.46, .07), (0, .68, .7), '8a6a48', .02), box((1.5, .05, .34), (0, 1.89, .88), RED, .02), box((1.5, .06, .8), (0, -.52, 1.12), 'b8402c', .02), box((1.44, .1, .14), (0, 1.9, .42), 'e6e2d6', .04)]
for x, y, z, w, l, h, c in [(-.36, -.1, .74, .6, .6, .5, 'c98f4e'), (.33, -.12, .74, .62, .55, .42, 'd9a566'), (-.34, .62, .74, .56, .66, .4, 'd9a566'), (.32, .58, .74, .6, .6, .55, 'c98f4e'), (-.3, -.06, 1.24, .5, .48, .36, 'd9a566'), (0, 1.35, .74, 1.1, .6, .34, 'c98f4e')]:
    P += [box((w, l, h), (x, y, z + h / 2), c, .025), box((w + .01, .08, h + .01), (x, y, z + h / 2), 'efd9ae', .01, 1)]
join(P, 'body')
for s, n in ((1, 'left'), (-1, 'right')): wheel('wheel-front-' + n, R, .17, (s * .65, FW, R)); wheel('wheel-back-' + n, R, .19, (s * .65, BW, R))
save('lorry')

# ================= the small car: 3.75 x 1.66 x 1.5 m
fresh(); TEAL = '2a9d8f'; FW, BW, R = -1.17, 1.15, .31; Z0, HC = .9, .6; YF, YR, WC = -.78, 1.62, 1.48
def hull(c):
    k = max(0, min(1, (c.z - .55) / .4)); y = max(0, min(1, (-c.y - .7) / 1.1)); b = max(0, min(1, (c.y - 1.5) / .4)); return Vector((c.x * (1 - .05 * k), c.y - .04 * k * b, c.z - k * (.2 * y * y + .04 * b)))
def glass(c, w=0):
    k = (c.z - Z0) / HC; t = (c.y - YF) / (YR - YF); return Vector((c.x * (1 - .17 * k), c.y + k * (.72 * (1 - t) - .34 * t), c.z))
P = [shell((1.66, 3.72, .74), .21, .12, .26, [(.21, BLACK), (.33, TEAL)], hull, [(FW, .38, .35), (BW, .38, .35)], (-.7, -1.0, -1.3, -1.55, 1.5)),
     moved(shell((WC, YR - YF, HC), Z0, .13, .14, [(Z0, FRAME), (Z0 + .47, TEAL)], lambda c: glass(c + Vector((0, (YF + YR) / 2, 0))), []), 0)]
P += [box((1.12, .86, .55), (0, y, .52), FRAME, .02) for y in (FW, BW)]
def on(s, y, z, out=.004): # a point on the side of the cabin, y as if it stood upright
    c = glass(Vector((WC / 2, y, z))); return (s * (c.x + out), c.y, z)
z0, z1 = Z0 + .09, Z0 + .43
for s in (-1, 1):
    P += [pane4([on(s, a, z0), on(s, b, z0), on(s, b, z1), on(s, a, z1)], GLASS, .05) for a, b in ((YF + .16, .32), (.4, YR - .2))]
    P.append(pane4([on(s, .325, Z0 + .03, .003), on(s, .395, Z0 + .03, .003), on(s, .395, Z0 + .5, .003), on(s, .325, Z0 + .5, .003)], TEAL, .005, .02)) # the post between the doors
    for y in (-.68, .34): P.append(box((.012, .014, .42), (s * .824, y, .64), '1f776c', .003, 1))
    for y in (.16, .62): P.append(box((.03, .15, .03), (s * .822, y, .8), STEEL, .012))
    P += [box((.13, .05, .04), (s * .77, -.5, .98), FRAME, .015), box((.1, .1, .15), (s * .87, -.5, 1.02), TEAL, .04, 3), box((.03, 1.5, .07), (s * .832, 0, .44), FRAME, .012)]
    P += [tube(.15, .07, (s * .56, -1.835, .64), STEEL, 'Y'), tube(.118, .1, (s * .56, -1.835, .64), 'fff6d0', 'Y'), tube(.05, .06, (s * .56, -1.85, .435), 'f08a24', 'Y', 14)]
    P += [plate(.17, .26, .05, (s * .62, 1.835, .7), 'c92a2a', .05), plate(.17, .08, .06, (s * .62, 1.838, .62), 'f08a24', .03)]
def across(w, y, z, front):
    c = glass(Vector((w / 2, y, z))); return [(-c.x, c.y + (-.006 if front else .006), z), (c.x, c.y + (-.006 if front else .006), z)]
for y, front, lo, hi, w in ((YF, True, Z0 + .07, Z0 + .45, WC - .2), (YR, False, Z0 + .1, Z0 + .42, WC - .26)): a, b = across(w, y, lo, front), across(w, y, hi, front); P.append(pane4([a[0], a[1], b[1], b[0]], GLASS, .07))
P += [box((1.6, .16, .17), (0, -1.86, .36), 'e6e2d6', .06, 3), box((1.6, .16, .17), (0, 1.86, .38), 'e6e2d6', .06, 3), plate(.62, .13, .05, (0, -1.85, .64), FRAME, .06), plate(.42, .1, .03, (0, -1.945, .36), 'f2f2f2', .02), plate(.42, .1, .03, (0, 1.88, .62), 'f2f2f2', .02)]
P += [box((.5, .015, .018), (0, -1.88, .61 + k * .05), STEEL, .005, 1) for k in range(2)]
join(P, 'body')
for s, n in ((1, 'left'), (-1, 'right')): wheel('wheel-front-' + n, R, .19, (s * .71, FW, R)); wheel('wheel-back-' + n, R, .19, (s * .71, BW, R))
save('car')
