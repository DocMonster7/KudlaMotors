class_name Deck
## The inside of a bus and the people in it. Measures in data/vehicles/<id>.json, "deck":
##   floor, seat: heights | top: how high the ceiling is | driver: [x, hips along the bus] | rows: hips of every row of two and two | back: hips of the last row of five, 0 if there is none | doors: [[from, to], ...] along the left side | x: [seat at the aisle, seat at the window] | ends: [front, back] of the inside | wide: half the width | arches: [[from, to], ...] where the wheels are under the floor
## All people of a bus are one piece: everybody who could sit or stand there is in it, and scripts/passengers.gdshader leaves out those who are not on board. So a full bus is one thing to draw, and nothing is built anew when somebody gets on.
const WAYS := 2 ## so many different sets of people for each kind of bus
const LOOKS := 12
const FAR := 60.0
const TRIANGLES := [2200, 1000, 420] ## of one person: near by, from about 11 m and from about 27 m
const ARCH := 1.09 ## so high are the boxes over the wheels
const COLOURS := { "bus": ["2f4f7a", "8d9296"], "bus-express": ["7a3030", "6f7377"], "bus-state": ["35584a", "8d9296"] } ## seats, floor
static var _made := {}
static var _people := {}
static var _pieces := {}
static var _mats := {}

static func of(id: String, spec: Dictionary, body: Mesh) -> Dictionary:
	if not _made.has(id):
		var a := body.surface_get_arrays(0); var look: PackedColorArray = a[Mesh.ARRAY_COLOR]; var l: PackedInt32Array = a[Mesh.ARRAY_INDEX]; var rest := PackedInt32Array(); var glass := PackedInt32Array(); var open := PackedInt32Array()
		for i in range(0, l.size(), 3):
			var k := look[l[i]]; var one := [l[i], l[i + 1], l[i + 2]]
			if absf(k.r - 0.12) > 0.02 or k.g < 0.05: rest.append_array(one)
			elif k.g < 0.2: glass.append_array(one)
			else: open.append_array(one)
		var all := glass.duplicate(); all.append_array(open)
		_made[id] = { "shell": Cabin._mesh(a, rest), "glass": Cabin._mesh(a, glass), "far": Cabin._mesh(a, all), "inside": _inside(spec.deck, COLOURS.get(id, COLOURS.bus)) }
	return _made[id]

## Every place in a bus: first the seats [where the hips are, 0], then where one can stand [where the feet are, which way one looks]. The driver is not among them.
static func places(d: Dictionary) -> Array:
	var l := []; var in_door := func(z: float) -> bool: return d.doors.any(func(q: Array) -> bool: return z > q[0] - 0.35 and z < q[1] + 0.45)
	for z: float in d.rows: for x: float in [d.x[1], -d.x[1], d.x[0], -d.x[0]]: if x > 0.0 or not in_door.call(z): l.append([Vector3(x, d.seat, z), NAN])
	if d.back: for k in 5: l.append([Vector3((k - 2) * d.x[1] / 2.0, d.seat, d.back), NAN])
	var z: float = d.rows[0] - 0.75; var i := 0
	while z < (d.back if d.back else d.rows[-1]) - 0.75: l.append([Vector3(0.1 if i % 2 else -0.1, d.floor, z), [0.0, PI / 2, -PI / 2, 0.0, PI / 2][i % 5]]); z += 0.4; i += 1
	return l
static func seats(d: Dictionary) -> int: return places(d).filter(func(q: Array) -> bool: return is_nan(q[1])).size()

static func _inside(d: Dictionary, col: Array) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var a: float = d.ends[0]; var b: float = d.ends[1]; var w: float = d.wide; var pole := "d9b13a"
	# the floor, with a hole for the steps at each door
	var cuts: Array = d.doors.duplicate(); var from := a
	for q: Array in cuts + [[b, b]]:
		var z := from
		for h: Array in d.arches + [[INF, INF]]: # narrower between the wheels
			if h[1] < from or h[0] > q[0]: h = [q[0], q[0]]
			var e: float = clampf(h[0], z, q[0]); var e2: float = clampf(h[1], e, q[0])
			if e - z > 0.02: Cabin._box(st, Vector3(w * 2, 0.05, e - z), Vector3(0, d.floor - 0.025, (e + z) / 2), col[1])
			if e2 - e > 0.02: Cabin._box(st, Vector3(w * 2 - 1.0, 0.05, e2 - e), Vector3(0, d.floor - 0.025, (e + e2) / 2), col[1])
			z = maxf(z, e2)
		if q[1] > q[0]: Cabin._box(st, Vector3(w * 2 - 0.5, 0.05, q[1] - q[0]), Vector3(0.25, d.floor - 0.025, (q[0] + q[1]) / 2), col[1]); Cabin._box(st, Vector3(0.04, d.floor - 0.42, q[1] - q[0]), Vector3(-w + 0.5, (d.floor + 0.42) / 2, (q[0] + q[1]) / 2), "5a5e62"); Cabin._box(st, Vector3(0.28, 0.04, q[1] - q[0]), Vector3(-w + 0.36, d.floor - 0.22, (q[0] + q[1]) / 2), col[1])
		from = q[1]
	var one := func(x: float, z: float, wide: float) -> void:
		Cabin._box(st, Vector3(wide, 0.09, 0.44), Vector3(x, d.seat - 0.045, z - 0.12), col[0], 0.96, 0.96); Cabin._box(st, Vector3(wide, 0.62, 0.07), Vector3(x, d.seat + 0.3, z + 0.17), col[0], 0.94, 0.7, 0.0, Basis(Vector3.RIGHT, 0.12))
		Cabin._box(st, Vector3(wide * 0.8, d.seat - d.floor - 0.09, 0.05), Vector3(x, (d.seat - 0.09 + d.floor) / 2, z - 0.1), "4a4d50"); Cabin._box(st, Vector3(wide * 0.9, 0.025, 0.025), Vector3(x, d.seat + 0.66, z + 0.22), "b9bdc0")
	var pair: float = (d.x[0] + d.x[1]) / 2.0; var wide: float = d.x[1] - d.x[0] + 0.4; var l := places(d)
	for z: float in d.rows: for s: float in [1.0, -1.0]: if l.any(func(q: Array) -> bool: return is_nan(q[1]) and q[0].z == z and signf(q[0].x) == s): one.call(s * pair, z, wide)
	if d.back: one.call(0.0, d.back, d.x[1] * 2 + 0.4)
	for s: float in [-0.27, 0.27]: Cabin._box(st, Vector3(0.025, 0.025, b - d.rows[0] + 0.3), Vector3(s, d.floor + 1.78, (b + d.rows[0] - 0.9) / 2), "b9bdc0") # to hold on to
	for k in range(0, d.rows.size(), 2): for s: float in [-0.27, 0.27]: Cabin._box(st, Vector3(0.03, d.top - d.floor, 0.03), Vector3(s, (d.top + d.floor) / 2, d.rows[k] + 0.24), pole)
	# where the driver sits
	var base := _wheel(d); var rim := base + Cabin.WHEEL; var t := TorusMesh.new(); t.inner_radius = 0.2; t.outer_radius = 0.23; t.rings = 20; t.ring_segments = 6; var turn := Basis(Vector3.RIGHT, deg_to_rad(40.0)); Cabin._add(st, t, Transform3D(turn, rim), Color("17181a")); Cabin._box(st, Vector3(0.4, 0.02, 0.05), rim, "17181a", 1.0, 1.0, 0.0, turn); Cabin._box(st, Vector3(0.06, 0.5, 0.06), rim - turn.y * 0.26, "17181a", 1.0, 1.0, 0.0, turn)
	one.call(d.driver[0], d.driver[1], 0.5); Cabin._box(st, Vector3(w * 2, 0.34, 0.3), Vector3(0, 1.3, a + 0.2), "2b2b2e", 1.0, 0.8); Cabin._box(st, Vector3(0.62, 0.34, 1.0), Vector3(0.0, d.floor + 0.17, a + 0.75), "3a3d40", 0.9, 0.9) # dashboard, and the engine beside the driver
	Cabin._box(st, Vector3(w - 0.32, 0.75, 0.03), Vector3((w + 0.32) / 2.0, d.floor + 0.4, d.driver[1] + 0.42), "8d9296"); Cabin._box(st, Vector3(0.03, d.top - d.floor, 0.03), Vector3(0.32, (d.top + d.floor) / 2, d.driver[1] + 0.42), pole)
	return st.commit()
static func _wheel(d: Dictionary) -> Vector3: return Vector3(d.driver[0], d.seat - 0.38, d.driver[1] - 0.256)

## One person as a still piece, sitting or standing with a hand on the rail: [points, normals, colours, triangles near by, farther, far away, size]. Who sits keeps the knees and elbows together.
static func _piece(look: int, stands: bool) -> Array:
	var key := look * 2 + int(stands); if _pieces.has(key): return _pieces[key]
	var line: Array[Vector3] = [Vector3.ZERO, Vector3.FORWARD]; var p := Person.make(line, 900 + look); var m: MeshInstance3D = p._skeleton.get_child(0); var a := m.mesh.surface_get_arrays(0); var im := ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a); im.generate_lods(25.0, 60.0, [])
	var pick := []; for most: int in TRIANGLES:
		var l: PackedInt32Array = a[Mesh.ARRAY_INDEX]; for k in im.get_surface_lod_count(0): l = im.get_surface_lod_indices(0, k); if l.size() <= most * 3: break
		pick.append(l)
	var t := Person.pose(Transform3D.IDENTITY, "stand" if stands else "drive", 0.0)
	if stands: Person.reach(t, 5, Vector3(0.2, 1.74 / p.size, -0.12))
	else: Person._hands(t)
	var bone := []; for i in m.skin.get_bind_count(): var b := maxi(m.skin.get_bind_bone(i), 0) if m.skin.get_bind_bone(i) >= 0 else i; bone.append(t[b] * m.skin.get_bind_pose(i))
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var c: PackedColorArray = a[Mesh.ARRAY_COLOR]; var bi: PackedInt32Array = a[Mesh.ARRAY_BONES]; var bw: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]; var per := bi.size() / v.size()
	var to := {}; var vs := PackedVector3Array(); var ns := PackedVector3Array(); var cs := PackedColorArray(); var out := []
	for l: PackedInt32Array in pick:
		var q := PackedInt32Array()
		for i in l:
			if not to.has(i):
				to[i] = vs.size(); var o := Vector3.ZERO; var d := Vector3.ZERO
				for j in per: var w := bw[i * per + j]; if w > 0.0: var b: Transform3D = bone[bi[i * per + j]]; o += w * (b * v[i]); d += w * (b.basis * n[i])
				if not stands and absf(o.x) > 0.16: o.x = signf(o.x) * (0.16 + (absf(o.x) - 0.16) * 0.3)
				vs.append(o * p.size); ns.append(d.normalized()); cs.append(c[i])
			q.append(to[i])
		out.append(q)
	_pieces[key] = [vs, ns, cs, out[0], out[1], out[2], p.size]; p.free(); return _pieces[key]

## Everybody who could be in this bus.
static func people(id: String, d: Dictionary, way: int) -> ArrayMesh:
	var key := "%s%d" % [id, way]; if _people.has(key): return _people[key]
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var u := PackedVector2Array(); var near := PackedInt32Array(); var middle := PackedInt32Array(); var far := PackedInt32Array(); var l := places(d); var r := RandomNumberGenerator.new(); r.seed = way * 31 + 7; var last := -1
	for i in l.size():
		var look := r.randi() % LOOKS; if look == last: look = (look + 5) % LOOKS
		last = look; var stands := not is_nan(l[i][1]); var q := _piece(look, stands); var k: float = q[6]; var at: Vector3 = l[i][0]; var t := Transform3D(Basis(Vector3.UP, l[i][1]), at) if stands else Transform3D(Basis(), Vector3(at.x, at.y - 0.02 - 0.38 * k, at.z - 0.256 * k)); var from := v.size()
		var body: PackedVector3Array = t * (q[0] as PackedVector3Array); if absf(at.x) > 0.6 and d.arches.any(func(h: Array) -> bool: return at.z - 0.25 > h[0] and at.z - 0.65 < h[1]): for j in body.size(): body[j].y = maxf(body[j].y, ARCH) # the feet stand on the box over the wheel
		v.append_array(body); n.append_array(Transform3D(t.basis, Vector3.ZERO) * (q[1] as PackedVector3Array)); c.append_array(q[2]); var w := PackedVector2Array(); w.resize(q[0].size()); w.fill(Vector2(i, 0)); u.append_array(w)
		for x: int in q[3]: near.append(from + x)
		for x: int in q[4]: middle.append(from + x)
		for x: int in q[5]: far.append(from + x)
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_TEX_UV2] = u; a[Mesh.ARRAY_INDEX] = near
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], { 0.012: middle, 0.03: far }); _people[key] = m; return m
## All of it at once, while the city is loaded: later it would be a stutter.
static func warm() -> void:
	for id: String in COLOURS:
		var v := Vehicle.make(id); v.signed_off(); v.free() # gives its number back
		for way in WAYS: people(id, JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles/%s.json" % id)).deck, way)
static func look() -> ShaderMaterial:
	if not _mats.has("people"): var k := ShaderMaterial.new(); k.shader = load("res://scripts/passengers.gdshader"); _mats["people"] = k
	return _mats["people"]
