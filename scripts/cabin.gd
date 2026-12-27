class_name Cabin
## The inside of a car: floor, dashboard, steering wheel on the right, seats, and windows one can look through. Made from a few measures in data/vehicles/<id>.json, "cabin":
##   rows: where the hips are, along the car | seat: how high the seat is | x: how far from the middle | size: how big people may be to fit under the roof | floor | belt: lower edge of the windows | front, back: ends of the inside
## The windows are the triangles that the model calls glass (tools/import_vehicles.py, tools/mark_glass.py). Far away they are as dark as before, and nobody and nothing is drawn behind them.
const FAR := 50.0 ## from here on one cannot look in
const WHEEL := Vector3(0.0, 0.8, -0.3) ## the steering wheel, seen from the seat of the driver
const RIM := 0.165
const KINDS := [["8a7d6b", "4a4640", "2c2b2b"], ["55585c", "35373a", "242628"], ["3a3a3d", "2b2b2e", "1f1f22"]] ## seats, floor and doors, dashboard
static var _made := {}
static var _mats := {}

static func of(id: String, spec: Dictionary, body: Mesh) -> Dictionary:
	if not _made.has(id): _made[id] = _cut(spec.cabin, body, spec.size_m[1] / 2.0); _made[id].inside = _fit(_inside(spec.cabin, KINDS[absi(hash(id)) % 3], _made[id].half), _made[id])
	return _made[id]

## The model without its windows, and the windows.
static func _cut(c: Dictionary, body: Mesh, side: float) -> Dictionary:
	var a := body.surface_get_arrays(0); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var look: PackedColorArray = a[Mesh.ARRAY_COLOR]; var l: PackedInt32Array = a[Mesh.ARRAY_INDEX]; var rest := PackedInt32Array(); var glass := PackedInt32Array(); var half := 0.0
	for i in range(0, l.size(), 3):
		var m := (v[l[i]] + v[l[i + 1]] + v[l[i + 2]]) / 3.0; var k := look[l[i]] # the model looks along +z
		if absf(k.r - 0.12) < 0.02 and absf(k.g - 0.1) < 0.02 and m.y > c.get("glass", c.belt - 0.12) and -m.z > c.front - 0.25 and -m.z < c.back + 0.1 and absf(m.x) < side - 0.03: glass.append_array([l[i], l[i + 1], l[i + 2]]); half = clampf(absf(m.x), half, side - 0.1)
		else: rest.append_array([l[i], l[i + 1], l[i + 2]])
	return { "shell": _mesh(a, rest), "glass": _mesh(a, glass), "half": half }
static func _mesh(a: Array, l: PackedInt32Array) -> ArrayMesh:
	var to := {}; var n := PackedInt32Array(); var out := []; out.resize(Mesh.ARRAY_MAX); var from := PackedInt32Array()
	for i in l: if not to.has(i): to[i] = from.size(); from.append(i)
	for i in l: n.append(to[i])
	var v := PackedVector3Array(); var nn := PackedVector3Array(); var u := PackedVector2Array(); var c := PackedColorArray()
	for i in from: v.append(a[Mesh.ARRAY_VERTEX][i]); nn.append(a[Mesh.ARRAY_NORMAL][i]); u.append(a[Mesh.ARRAY_TEX_UV][i]); c.append(a[Mesh.ARRAY_COLOR][i])
	out[Mesh.ARRAY_VERTEX] = v; out[Mesh.ARRAY_NORMAL] = nn; out[Mesh.ARRAY_TEX_UV] = u; out[Mesh.ARRAY_COLOR] = c; out[Mesh.ARRAY_INDEX] = n
	var im := ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, out); im.generate_lods(25.0, 60.0, []); return im.get_mesh()

## Where people sit: the driver, beside them, then the back rows: right, left, middle. Each is [x, height of the seat, hips].
static func seats(spec: Dictionary) -> Array:
	var c: Dictionary = spec.cabin; var l := []
	for r in c.rows.size(): for x: float in ([1.0, -1.0] if r == 0 or r == 2 else [1.0, -1.0, 0.0]): l.append(Vector3(x * c.x, c.seat, c.rows[r]))
	return l
## How far the lower legs are stretched out in front, so that the feet stand on the floor.
static func stretch(spec: Dictionary) -> float: var c: Dictionary = spec.cabin; return acos(clampf(1.0 - (0.38 - (c.seat - c.floor) / c.size) / 0.45, 0.3, 1.0))

static func _inside(c: Dictionary, col: Array, half: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var w := half * 2.0 - 0.06; var long: float = c.back - c.front; var mid: float = (c.back + c.front) / 2.0; var one: bool = c.rows.size() == 1
	_box(st, Vector3(w, 0.04, long), Vector3(0, c.floor - 0.02, mid), col[1])
	for s: float in [-1.0, 1.0]: for part in 4: _box(st, Vector3(0.05, 0.36, (long - 0.1) / 4.0), Vector3(s * (w / 2.0 - 0.02), c.belt - 0.2, c.front + 0.05 + (part + 0.5) * (long - 0.1) / 4.0), col[1]) # doors
	var hip: float = c.rows[0]; var size: float = c.size; var base := Vector3(c.x, c.seat - 0.38 * size, hip - 0.256 * size); var rim := base + WHEEL * size; var face := rim.z - 0.1 # the dashboard
	var deep := maxf(0.2, face - c.front); _box(st, Vector3(w, 0.26, deep), Vector3(0, c.belt - 0.15, face - deep / 2.0), col[2], 1.0, 0.8, -0.03)
	_box(st, Vector3(0.36, 0.09, 0.2), Vector3(c.x, c.belt + 0.0, face - 0.1), col[2], 0.85, 0.6, -0.03) # the hood over the clocks
	_box(st, Vector3(0.24, 0.2, 0.03), Vector3(0, c.belt - 0.16, face + 0.01), "111214"); _box(st, Vector3(0.2, 0.09, 0.02), Vector3(0, c.belt - 0.12, face + 0.03), "3b5563")
	_box(st, Vector3(w, c.belt - c.floor - 0.2, 0.05), Vector3(0, (c.belt + c.floor) / 2.0 - 0.1, minf(face - 0.32, c.front + deep * 0.5)), col[1])
	var t := TorusMesh.new(); t.inner_radius = RIM * size - 0.014; t.outer_radius = RIM * size + 0.014; t.rings = 18; t.ring_segments = 6; var turn := Basis(Vector3.RIGHT, deg_to_rad(65.0))
	_add(st, t, Transform3D(turn, rim), Color("17181a")); _box(st, Vector3(RIM * 1.9 * size, 0.02, 0.05), rim, "17181a", 1.0, 1.0, 0.0, turn); _box(st, Vector3(0.09, 0.05, 0.09), rim, "232528", 0.8, 0.8, 0.0, turn); _box(st, Vector3(0.05, 0.24, 0.05), rim - turn.y * 0.13, "17181a", 1.0, 1.0, 0.0, turn)
	_box(st, Vector3(0.17, 0.2, 0.6), Vector3(0, c.floor + 0.1, hip - 0.3), col[2]); _box(st, Vector3(0.025, 0.16, 0.025), Vector3(0, c.floor + 0.27, hip - 0.42), "17181a"); _box(st, Vector3(0.05, 0.05, 0.05), Vector3(0, c.floor + 0.36, hip - 0.42), "17181a") # between the seats, with the gear stick
	var top: float = c.seat + 0.62 * size
	for r in c.rows.size():
		var z: float = c.rows[r]; var behind := z + 0.1 * size
		for x: float in ([-c.x, c.x] if r != 1 else [0.0]):
			var wide: float = 0.48 * size if r != 1 else w - 0.12
			_box(st, Vector3(wide, 0.15, 0.52 * size), Vector3(x, c.seat - 0.075, z - 0.14 * size), col[0], 0.92, 0.95)
			_box(st, Vector3(wide * 0.9, maxf(0.05, c.seat - 0.15 - c.floor), 0.4 * size), Vector3(x, (c.seat - 0.15 + c.floor) / 2.0, z - 0.1 * size), col[1])
			_box(st, Vector3(wide, top - c.seat + 0.08, 0.12), Vector3(x, (top + c.seat) / 2.0 - 0.04, behind + 0.1), col[0], 0.86, 0.7, 0.02, Basis(Vector3.RIGHT, 0.13))
			for h: float in ([x] if r != 1 else [-c.x, c.x]): _box(st, Vector3(0.24 * size, 0.15, 0.08), Vector3(h, top + 0.09, behind + 0.17), col[0], 0.85, 0.8, 0.0, Basis(Vector3.RIGHT, 0.13))
	var last: float = c.rows[-1] + 0.1 * size + 0.2
	if one: _box(st, Vector3(w, c.get("roof", c.belt + 0.5) - c.floor, 0.04), Vector3(0, (c.get("roof", c.belt + 0.5) + c.floor) / 2.0, c.back), col[1])
	elif c.back - last > 0.1: _box(st, Vector3(w, 0.03, c.back - last), Vector3(0, minf(c.belt - 0.04, top - 0.02), (c.back + last) / 2.0), col[2]) # over the luggage
	return st.commit()

## Nothing sticks out: every point is pulled in behind the doors and under the roof, 2 cm away from them.
static func _fit(m: ArrayMesh, made: Dictionary) -> ArrayMesh:
	var f := PackedVector3Array(); var turn := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO); for q: Mesh in [made.shell, made.glass]: f.append_array(turn * q.get_faces())
	var body := TriangleMesh.new(); body.create_from_faces(f); var a := m.surface_get_arrays(0); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var known := {}
	for i in v.size():
		if not known.has(v[i]):
			var p := v[i]; var s := signf(p.x)
			if absf(p.x) > 0.3: var h := body.intersect_segment(Vector3(3.0 * s, p.y, p.z), Vector3(0, p.y, p.z)); if h: p.x = s * minf(absf(p.x), maxf(absf(h.position.x) - 0.02, 0.3))
			var h2 := body.intersect_segment(Vector3(p.x, 4, p.z), Vector3(p.x, 0, p.z)); if h2 and h2.position.y > 0.6: p.y = minf(p.y, h2.position.y - 0.02)
			known[v[i]] = p
		v[i] = known[v[i]]
	a[Mesh.ARRAY_VERTEX] = v; var out := ArrayMesh.new(); out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return out
static func _box(st: SurfaceTool, size: Vector3, at: Vector3, hex: String, tw := 1.0, tl := 1.0, shift := 0.0, turn := Basis()) -> void: _add(st, Style.block(size, tw, tl, shift), Transform3D(turn, at), Color(hex))
static func _add(st: SurfaceTool, m: Mesh, t: Transform3D, c: Color) -> void:
	var a := m.surface_get_arrays(0) if m is ArrayMesh else (m as PrimitiveMesh).get_mesh_arrays(); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var l := PackedInt32Array(); if a[Mesh.ARRAY_INDEX] != null: l = a[Mesh.ARRAY_INDEX]
	for i in (l.size() if l else v.size()): var k := l[i] if l else i; st.set_color(c.srgb_to_linear()); st.set_normal(t.basis * n[k]); st.add_vertex(t * v[k])

static func look(which: String) -> ShaderMaterial: # "glass" or "inside"
	if not _mats.has(which): var k := ShaderMaterial.new(); k.shader = load("res://scripts/%s.gdshader" % which); _mats[which] = k
	return _mats[which]
