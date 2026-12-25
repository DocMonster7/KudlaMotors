"""Cuts the packs from Sketchfab (all CC BY 4.0, see CREDITS.md) into single models for the game. One pack in one run:
  blender -b --python tools/take_apart.py -- <folder with the .glb files> models <pack>      packs: city toon set tanker auto palms lamps cones small
Changes: placed on the ground at the origin, turned to face the same way, brought to real size, pictures made smaller, glow layers, texts on number plates and the diamond on the front of the toon cars left out."""
import bpy, json, math, os, sys
from mathutils import Matrix, Vector
SRC, OUT, PACK = sys.argv[-3:]; COLOURS = {}; SCOOTER_TURN = -math.pi / 2; SCOOTER_WHEELS = [(-.648, .228, .228)] # y, height, radius; only half of the back wheel is there, so it stays on the body
def lin(h): return tuple((lambda c: ((c + .055) / 1.055) ** 2.4 if c > .04 else c / 12.92)(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)) + (1,)
def load(file):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f'{SRC}/{file}.glb'); bpy.context.view_layer.update(); parts = {}
    for i, im in enumerate(bpy.data.images): im.name = f'{PACK}_{i}'
    for m in bpy.data.materials: simple(m)
    for o in [o for o in bpy.data.objects if o.type == 'MESH']: # everything in world places, sorted by the name of its node
        w = o.matrix_world.copy(); name = o.parent.name if o.parent and o.parent.name not in ('RootNode', 'Root') else o.name; o.data = o.data.copy(); o.parent = None; o.matrix_world = Matrix(); o.data.transform(w); parts.setdefault(name, []).append(o)
    return parts
def simple(m):
    """Only the colour of a material is kept, as a picture or as one plain colour."""
    if not m.node_tree: return
    n = m.node_tree.nodes; b = next((x for x in n if x.type == 'BSDF_PRINCIPLED'), None); im = [x for x in n if x.type == 'TEX_IMAGE' and x.image]; c = (.8, .8, .8, 1)
    if b:
        c = tuple(b.inputs['Base Color'].default_value); q = [b]; seen = []
        if b.inputs['Base Color'].links: # the picture that leads to the colour, not the one for glow or bumps
            q = [b.inputs['Base Color'].links[0].from_node]
            while q: x = q.pop(); seen.append(x); q += [l.from_node for i in x.inputs for l in i.links]
            im = [x for x in seen if x.type == 'TEX_IMAGE' and x.image]
        else: im = []
    pic = im[0].image if im else None; glass = 'glass' in m.name.lower(); n.clear(); o = n.new('ShaderNodeOutputMaterial'); b = n.new('ShaderNodeBsdfPrincipled'); m.node_tree.links.new(b.outputs[0], o.inputs[0]); b.inputs['Roughness'].default_value = .8
    b.inputs['Base Color'].default_value = c
    if glass:
        b.inputs['Base Color'].default_value = lin('35505e' if PACK != 'auto' else 'bfe0ea')
        if PACK == 'auto': b.inputs['Alpha'].default_value = .3; m.surface_render_method = 'BLENDED'
    elif pic and max(pic.size) <= 8: m['palette'] = pic.name
    elif pic:
        big = 1024 if PACK == 'city' else 512; w, h = pic.size
        if max(w, h) > big: pic.scale(w * big // max(w, h), h * big // max(w, h)); pic.pack()
        t = n.new('ShaderNodeTexImage'); t.image = pic; m.node_tree.links.new(t.outputs[0], b.inputs['Base Color'])
def flat(o):
    """A picture of four or sixteen colours becomes plain materials."""
    me = o.data; uv = me.uv_layers[0].data if me.uv_layers else None; want = []
    if not any(m and 'palette' in m for m in me.materials): return
    for p in me.polygons:
        m = me.materials[p.material_index]
        if 'palette' not in m: want.append(m); continue
        im = bpy.data.images[m['palette']]; w, h = im.size; u = sum((uv[l].uv for l in p.loop_indices), Vector((0, 0))) / len(p.loop_indices); k = (int(u.y % 1 * h) * w + int(u.x % 1 * w)) * 4
        px = COLOURS.setdefault(im.name, im.pixels[:]); x = ''.join('%02x' % round(max(0, min(1, c)) * 255) for c in px[k:k + 3]); q = bpy.data.materials.get('flat ' + x)
        if not q: q = bpy.data.materials.new('flat ' + x); q.use_nodes = True; b = q.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = lin(x); b.inputs['Roughness'].default_value = .7
        want.append(q)
    kinds = list(dict.fromkeys(want)); me.materials.clear()
    for q in kinds: me.materials.append(q)
    for p, q in zip(me.polygons, want): p.material_index = kinds.index(q)
def box(objs): P = [v.co for o in objs for v in o.data.vertices]; return Vector([min(p[i] for p in P) for i in range(3)]), Vector([max(p[i] for p in P) for i in range(3)])
def join(objs, name):
    for o in objs: flat(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1: bpy.ops.object.join()
    objs[0].name = objs[0].data.name = name
    while len(objs[0].data.uv_layers) > 1: objs[0].data.uv_layers.remove(objs[0].data.uv_layers[-1])
    return objs[0]
def save(objs, folder, name):
    os.makedirs(f'{OUT}/{folder}', exist_ok=True); bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    pics = any(n.type == 'TEX_IMAGE' for o in objs for m in o.data.materials if m for n in m.node_tree.nodes)
    kw = dict(use_selection=True, export_yup=True, export_apply=True, export_vertex_color='ACTIVE' if PACK == 'palms' else 'NONE')
    if pics: bpy.ops.export_scene.gltf(filepath=f'{OUT}/{folder}/{name}.gltf', export_format='GLTF_SEPARATE', export_image_format='JPEG', export_image_quality=88, export_jpeg_quality=88, **kw)
    else: bpy.ops.export_scene.gltf(filepath=f'{OUT}/{folder}/{name}.glb', export_format='GLB', **kw)
def prop(objs, folder, name, scale=1.0, turn=0.0, mirror=False, foot=1.0, thin=1.0):
    """foot: only the lowest part (0.1 = a tenth) decides where the middle is, so that a lamp stands on its pole."""
    o = join(objs, name); m = Matrix.Rotation(turn, 4, 'Z') @ Matrix.Scale(scale, 4)
    if mirror: m = Matrix.Scale(-1, 4, (1, 0, 0)) @ m
    o.data.transform(m)
    if mirror: o.data.flip_normals()
    if thin < 1: d = o.modifiers.new('d', 'DECIMATE'); d.ratio = thin; bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier='d')
    lo, hi = box([o]); P = [v.co for v in o.data.vertices if v.co.z <= lo.z + (hi.z - lo.z) * foot]; x = (min(p.x for p in P) + max(p.x for p in P)) / 2; y = (min(p.y for p in P) + max(p.y for p in P)) / 2
    o.data.transform(Matrix.Translation((-x, -y, -lo.z))); save([o], folder, name); print('PROP', name, [round(v, 2) for v in hi - lo], len(o.data.polygons))
def no_badge(o):
    """The little diamond on the front looks like the sign of a real maker: pieces in the middle, under 20 cm, of 10 or 12 triangles go."""
    import bmesh; bm = bmesh.new(); bm.from_mesh(o.data); up = {}; key = lambda v: tuple(round(c, 3) for c in v.co)
    def top(k):
        while up.setdefault(k, k) != k: k = up[k]
        return k
    for f in bm.faces:
        for v in f.verts[1:]: up[top(key(f.verts[0]))] = top(key(v))
    parts = {}
    for f in bm.faces: parts.setdefault(top(key(f.verts[0])), []).append(f)
    for q in parts.values():
        P = [v.co for f in q for v in f.verts]; lo = [min(c[i] for c in P) for i in range(3)]; hi = [max(c[i] for c in P) for i in range(3)]
        if len(q) in (10, 12) and max(b - a for a, b in zip(lo, hi)) < .2 and abs(lo[0] + hi[0]) < .1: print('BADGE off', len(q)); bmesh.ops.delete(bm, geom=q, context='FACES')
    bm.to_mesh(o.data); bm.free()
def vehicle(body, wheels, name, length):
    c = [sum(box(w), Vector()) / 2 for w in wheels]; ys = sorted(c, key=lambda p: p.y)
    if name in FRONT: f, b = FRONT[name](c)
    else: raise KeyError(name)
    d = f - b; turn = Matrix.Rotation(-math.pi / 2 - math.atan2(d.y, d.x), 4, 'Z'); every = body + [o for w in wheels for o in w]
    for o in every: o.data.transform(turn)
    lo, hi = box(every); s = length / (hi.y - lo.y); wlo = min(box(w)[0].z for w in wheels)
    for o in every: o.data.transform(Matrix.Scale(s, 4) @ Matrix.Translation((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -wlo)))
    if PACK == 'toon': [no_badge(o) for o in body]
    out, spec = [join(body, 'body')], []
    for w in wheels:
        lo, hi = box(w); m = (lo + hi) / 2; n = 'wheel-' + ('front' if m.y < 0 else 'back') + ('' if abs(m.x) < .1 else '-left' if m.x > 0 else '-right'); o = join(w, n); o.data.transform(Matrix.Translation(-m)); o.location = m; out.append(o)
        spec.append({'part': n, 'at': [round(-m.x, 3), round(m.y, 3)], 'radius': round((hi.z - lo.z) / 2, 3), 'width': round(hi.x - lo.x, 3)})
    lo, hi = box([out[0]]); save(out, 'vehicles', name); print('VEHICLE', json.dumps({'id': name, 'size': [round(v, 2) for v in hi - lo], 'low': round(lo.z, 2), 'wheels': spec}))
two = lambda f, b: lambda c: ((c[f[0]] + c[f[-1]]) / 2, (c[b[0]] + c[b[-1]]) / 2); FRONT = {}

if PACK == 'city':
    p = load('low_poly_city__cartocity_pack__cartoonsih_city')
    for n, k in {'bungalow-orange': 1, 'bungalow-yellow': 2, 'house-teal': 3, 'tower-lilac': 4, 'house-blue': 5, 'flats-yellow': 6, 'flats-red': 7, 'flats-blue': 8, 'flats-orange': 9, 'train-station': 10, 'hotel-white': 11, 'bakery': 12, 'hospital': 13, 'hotel-sand': 14, 'bank': 15, 'hotel-yellow': 16, 'restaurant': 17, 'supermarket': 18, 'gym': 19, 'police-station': 20, 'petrol-station': 21, 'bus-stop': 22, 'tower-red': 23, 'hotel-red': 24, 'tower-green': 25, 'tower-purple': 26, 'house-dark': 27, 'house-pale': 28, 'house-green': 29, 'house-yellow': 30}.items():
        prop(p[f'Cube.{k:03d}'], 'city', n, mirror=n == 'restaurant') # its sign was written the wrong way round
    for n, k, s in (('barrier-boards', 'Cube.033', 1), ('barrier-block', 'Cube.047', 1), ('barrier-block-stop', 'Cube.046', 1), ('barrier-stand', 'kw_barriers_stand_white__1_', .6), ('bin', 'Cube.041', .8), ('container-blue', 'Cube.042', 1), ('container-green', 'Cube.043', 1), ('container-red', 'Cube.044', 1), ('container-yellow', 'Cube.045', 1), ('crate', 'Cube', .846), ('cone', 'Cylinder.001', .8), ('drum-green', 'Cylinder.002', .55), ('drum-yellow', 'Cylinder.003', .55), ('drum-blue', 'Cylinder.005', .55), ('barrel', 'Cylinder.006', 1)): prop(p[k], 'props', n, s)
if PACK == 'toon':
    for n, k, l in (('ambulance', 'Ambulance', 5.0), ('hatchback', 'Hatchback', 3.8), ('police', 'Police', 4.3), ('sedan', 'Sedan', 4.2)):
        p = load('4_low_poly_toon_city_cars'); FRONT[n] = two((0, 1), (2, 3)); vehicle(p['SHTV_Model_Car_' + k], [p[f'SHTV_Model_Wheel_{k}_{w}'] for w in ('FL', 'FR', 'BL', 'BR')], n, l)
if PACK == 'set':
    for n, k, l in (('taxi', 'Car01_2_Taxi', 3.4), ('van', 'Car02_3', 4.1), ('coupe', 'Car03_1_Racing', 3.9)):
        p = load('low_poly_car_set'); stem = '_'.join(k.split('_')[:2]); end = {'taxi': '.002', 'van': '', 'coupe': '.002'}[n]
        W = [p.get(f'{stem}_Wh{w}{end}') for w in ('FL', 'FR', 'BL', 'BR')]; B = [o for q, os_ in p.items() if q == k or (q.startswith(stem + '_') and q.endswith(end) and '_Wh' not in q and (end or '.' not in q) and not any(t in q for t in ('Police', 'Taxi', 'Ambulance', 'Racing', 'Carbon'))) or q == k + '_AdT' for o in os_]
        FRONT[n] = two((0, 1), (2, 3)); vehicle(B, W, n, l)
if PACK == 'tanker':
    p = load('tanker_truck_bowser'); back = p.pop('Gear.001'); sides = [[], []]
    for o in back: # both back wheels are one piece: taken apart in the middle, the axle goes with the left one
        for s in (0, 1):
            q = o.copy(); q.data = o.data.copy(); bpy.context.collection.objects.link(q); import bmesh; bm = bmesh.new(); bm.from_mesh(q.data); bmesh.ops.delete(bm, geom=[f for f in bm.faces if (f.calc_center_median().x > 0) == bool(s)], context='FACES'); bm.to_mesh(q.data); bm.free(); sides[s].append(q)
        bpy.data.objects.remove(o)
    FRONT['tanker'] = two((0, 1), (2, 3)); W = [p.pop('Gear'), p.pop('Gear.003'), *sides]; vehicle([o for os_ in p.values() for o in os_], W, 'tanker', 6.6)
if PACK == 'auto':
    p = load('chennai_auto'); W = [p.pop('Front_3'), p.pop('Rear Left_8'), p.pop('Rear Right_9')]
    for t in ('Text_10', 'Text.001_11'): [bpy.data.objects.remove(o) for o in p.pop(t)] # a number plate
    FRONT['auto'] = two((0,), (1, 2)); vehicle([o for os_ in p.values() for o in os_], W, 'auto', 2.75)
if PACK == 'palms':
    p = load('low_poly_coconut_palm_pack_25_variations')
    for k, os_ in p.items():
        n = k.lower().split('_')[0].split()
        if len(n) == 4 and (n[2] == 'adult' and int(n[3]) > 2 or n[2] == 'young' and int(n[3]) in (2, 5, 9)): prop(os_, 'palms', f'{n[2]}-{n[3]}', foot=.05)
if PACK == 'lamps':
    p = load('various_low-poly_street_lights')
    for n, k in (('lamp-arm', '102'), ('lamp-double', '109'), ('lamp-ball', '59'), ('lamp-modern', '88')): prop(p['polySurface' + k], 'props', n, 1.35 if n != 'lamp-ball' else .85, foot=.04)
if PACK == 'cones':
    p = load('traffic_cones'); prop(p['Vertical_Panel_1.002'] + p['Collar_1.001'], 'props', 'warning-panel', .85)
if PACK == 'set2': # four more cars for the traffic
    for n, k, l in (('compact', 'Car01_1', 3.4), ('wagon', 'Car02_1', 4.0), ('minivan', 'Car02_2', 4.1), ('saloon', 'Car03_2', 4.1)):
        p = load('low_poly_car_set'); W = [p[f'{k}_Wh{w}'] for w in ('FL', 'FR', 'BL', 'BR')]; FRONT[n] = two((0, 1), (2, 3)); vehicle([o for q, os_ in p.items() if (q == k or q.startswith(k + '_')) and '_Wh' not in q and '.' not in q and not any(t in q for t in ('Police', 'Taxi', 'Ambulance', 'Racing', 'Carbon')) for o in os_], W, n, l)
if PACK == 'two': # bike and scooter to ride: the wheels are cut off, so that they turn. Needs the models of the pack small
    for name, file in (('bike', 'props/bike.glb'), ('scooter', 'props/scooter.gltf')):
        bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f'{OUT}/{file}'); O = [o for o in bpy.data.objects if o.type == 'MESH']; bpy.ops.object.select_all(action='DESELECT')
        for i, im in enumerate(bpy.data.images): im.name = f'{name}_{i}'
        for o in O: w = o.matrix_world.copy(); o.parent = None; o.matrix_world = Matrix(); o.data.transform(w); o.select_set(True)
        bpy.context.view_layer.objects.active = O[0]; W = [[], []]; body = []
        if name == 'bike':
            bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=1e-5); bpy.ops.mesh.separate(type='LOOSE'); bpy.ops.object.mode_set(mode='OBJECT')
            for o in [o for o in bpy.data.objects if o.type == 'MESH']: lo, hi = box([o]); m = (lo + hi) / 2; (W[int(m.y > 0)] if abs(m.z - .32) < .03 and abs(abs(m.y) - .655) < .03 and hi.z - lo.z < .66 else body).append(o)
        else:
            import bmesh
            O[0].data.transform(Matrix.Rotation(SCOOTER_TURN, 4, 'Z'))
            for k in (0, 2):
                q = O[0].copy(); q.data = O[0].data.copy(); bpy.context.collection.objects.link(q); bm = bmesh.new(); bm.from_mesh(q.data)
                def part(f): c = f.calc_center_median(); return next((i for i, (y, z, r) in enumerate(SCOOTER_WHEELS) if math.hypot(c.y - y, c.z - z) < r and abs(c.x) < .075), 2)
                bmesh.ops.delete(bm, geom=[f for f in bm.faces if part(f) != k], context='FACES'); bm.to_mesh(q.data); bm.free(); (body if k == 2 else W[k]).append(q)
            bpy.data.objects.remove(O[0])
        out = [join(body, 'body')]
        for w, n in zip(W, ('wheel-front', 'wheel-back')):
            if not w: continue
            lo, hi = box(w); m = (lo + hi) / 2; o = join(w, n); o.data.transform(Matrix.Translation(-m)); o.location = m; out.append(o); print('WHEEL', name, n, [round(v, 3) for v in (-m.x, m.y, m.z)], 'radius', round((hi.z - lo.z) / 2, 3))
        PACK = name; save(out, 'vehicles', name)
if PACK == 'small':
    for n, f, s, t in (('bike', 'lowpoly-bike', 1.15, -math.pi / 2), ('scooter', 'vintage_pink_retro_scooter__classic_3d_model', 1.75, 0), ('dog', 'low_poly_doggy', .062, 0), ('crow', 'low_poly_crow', .055, 0)):
        PACK = n; p = load(f)
        if n == 'dog': p.pop('Cylinder')
        prop([o for os_ in p.values() for o in os_], 'props', n, s, t, thin=.45 if n == 'scooter' else 1)
