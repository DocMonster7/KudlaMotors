class_name City
extends Node3D
## Mangaluru from the map data in data/city (made by tools/make_city.py), in squares of 128 m that come and go around whoever is watching.
## Near squares are solid and have everything; far ones have ground, houses and simple trees. The meshes are made on side threads.
const SEA := 19.9 ## so many metres above the sea lies height 0: GEM-15 against the measured road, 2,534 places, most within 2 m
static var see := 7 ## squares drawn each way
const NEAR := 2 ## squares with collisions, ledges, awnings, walls, wires
const SHRUBS := ["Bush_Common", "Bush_Common_Flowers", "Fern_1", "Plant_1", "Grass_Common_Short", "Flower_3_Group"]
const SHRUB_SIZE := [0.75, 0.7, 0.16, 0.8, 0.5, 0.5]
const TREES := 1 ## squares with the full tree models
const KERB := 0.15
const WALLS := ["f3e6c8", "f2c6a0", "bfe0c4", "b4d7ea", "f4e19a", "efb8b5", "cfc0e4", "f1f0ea", "ddc59a", "a9dcd8", "ef9c80", "7fb9ae"]
const TILES := ["b5472f", "a53f2c", "c45a38", "8f3a2b"]
const PALMS := ["adult-04", "adult-06", "adult-08", "adult-10", "young-05"]
const LEAFY := ["CommonTree_1", "CommonTree_3", "CommonTree_5", "CommonTree_2"]
static var it: City

var who: Node3D ## the squares are chosen around this
var info: Dictionary
var net: Dictionary
var walks: Array ## lines along which people walk: first the recorded footpaths, then the ways beside the kerb of big streets
var footpaths := 0 ## so many of them are footpaths
var barricades: Array
var zebra: Array
var hidden: Array = [] ## what the game does not show yet, see HIDDEN in tools/make_city.py. godot -- --everything shows it all
var bare := false ## nobody walks yet, and only one car to take
var at_start := {} ## how long loading took, for the info display
var _h: PackedFloat32Array
var _gw := 0
var _tree_at := {} ## the trees by squares of 8 m
var _img: Image
var _paint: PackedByteArray ## the picture that the ground is painted from
var _pw := 0
var _x0 := 0.0
var _y0 := 0.0
var _ch := 128.0
var _n := Vector2i.ZERO
var _houses: Dictionary
var _foot: Dictionary
var _in := {} ## square -> what stands in it
var _base := {}
var _more := {}
var _tasks := {} ## [square, stage] -> task number
var _done: Array = []
var _lock := Mutex.new()
var _at := Vector2i(999, 999)
var _wanted: Array = []
var _mats := {}
var _meshes := {}

func _init() -> void:
	it = self
	info = _json("city"); _x0 = info.x0; _y0 = info.y0; _ch = info.chunk_m; _n = Vector2i(info.chunks[0], info.chunks[1]); _gw = info.grid[0]
	var raw := FileAccess.get_file_as_bytes("res://data/city/heights.bin")
	_h.resize(raw.size() / 2)
	for i in _h.size(): _h[i] = raw.decode_s16(i * 2) * 0.01
	hidden = [] if "--everything" in OS.get_cmdline_user_args() else info.get("hidden", [])
	bare = "people" in hidden
	var img := Image.new(); img.load_webp_from_buffer(FileAccess.get_file_as_bytes("res://data/city/ground.bin")); img.convert(Image.FORMAT_RGB8); _paint = img.get_data(); _pw = img.get_width(); _img = img
	_houses = {} if "houses" in hidden else _json("buildings"); _foot = _json("footpaths"); net = _json("net")
	var t := _json("things")
	walks = t.walk + t.side; footpaths = t.walk.size(); zebra = t.zebra; barricades = t.barricades
	for k in ["trees", "lamps", "poles", "kit", "stops", "zebra", "dash", "walls", "dividers", "kerbs"]:
		if k in hidden or (k == "kit" and "houses" in hidden): continue
		for q: Array in t[k]:
			var p := Vector2(q[1], q[2]) if k in ["trees", "kit"] else Vector2(q[3][0], q[3][1]) if k in ["walls", "dividers"] else Vector2(q[0], q[1])
			_put(_square(Vector3(p.x, 0, -p.y)), k, q)
			if k == "trees": _tree_at.get_or_add(Vector2i(floori(p.x / 8), floori(-p.y / 8)), []).append(Vector2(p.x, -p.y))
	if not "poles" in hidden: for w: Array in t.wires: var a: Array = t.poles[w[0]]; _put(_square(Vector3(a[0], 0, -a[1])), "wires", [a, t.poles[w[1]]])

static func _json(id: String) -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string("res://data/city/%s.json" % id))
func _put(sq: Vector2i, kind: String, what: Variant) -> void: _in.get_or_add(sq, {}).get_or_add(kind, []).append(what)
func _square(p: Vector3) -> Vector2i: return Vector2i(floori((p.x - _x0) / _ch), floori((-p.z - _y0) / _ch))
func _corner(sq: Vector2i) -> Vector3: return Vector3(_x0 + sq.x * _ch, 0, -(_y0 + sq.y * _ch)) ## south-west corner
func _inside(sq: Vector2i) -> bool: return sq.x >= 0 and sq.y >= 0 and sq.x < _n.x and sq.y < _n.y

## Height of the ground (without kerbs) at a place, the same as the ground one drives on.
func height(x: float, z: float) -> float:
	var u := clampf((x - _x0) * 0.25, 0.0, _gw - 1.001); var w := clampf((-z - _y0) * 0.25, 0.0, _h.size() / _gw - 1.001)
	var i := int(u); var j := int(w); u -= i; w -= j
	var k := j * _gw + i
	if u >= w: return _h[k] + u * (_h[k + 1] - _h[k]) + w * (_h[k + _gw + 1] - _h[k + 1])
	return _h[k] + w * (_h[k + _gw] - _h[k]) + u * (_h[k + _gw + 1] - _h[k + _gw])
## How far away is the street? 5 m at most, minus is on it. The same numbers from which the street is painted.
func edge(x: float, z: float, what := 0) -> float: # what: 0 street, 1 house (up to 2 m)
	var u := x - _x0 - 0.5; var w := z + _y0 + _n.y * _ch - 0.5; var i := floori(u); var j := floori(w); u -= i; w -= j
	var g := func(a: int, b: int) -> float: var k := (clampi(b, 0, _paint.size() / _pw / 3 - 1) * _pw + clampi(a, 0, _pw - 1)) * 3 + what; return (_paint[k] - 128) / 127.0 * (2.0 if what == 1 else 5.0)
	return lerpf(lerpf(g.call(i, j), g.call(i + 1, j), u), lerpf(g.call(i, j + 1), g.call(i + 1, j + 1), u), w)
## So much may stick out from a wall before it hangs over the kerb: roofs, awnings, balconies.
func _room(a: Vector3, c: Vector3, o: Vector3) -> float:
	var n := maxi(1, ceili(a.distance_to(c))); var e := 5.0
	for i in n + 1: var q := a.lerp(c, float(i) / n) + o; e = minf(e, edge(q.x, q.z))
	e -= 0.45; var a2 := Vector2(a.x + o.x, a.z + o.z); var c2 := Vector2(c.x + o.x, c.z + o.z); var box := Rect2(a2, Vector2.ZERO).expand(c2).grow(2)
	for i in range(floori(box.position.x / 8), floori(box.end.x / 8) + 1): for j in range(floori(box.position.y / 8), floori(box.end.y / 8) + 1): # a tree close to the wall
		for t: Vector2 in _tree_at.get(Vector2i(i, j), []): e = minf(e, t.distance_to(Geometry2D.get_closest_point_to_segment(t, a2, c2)) - 0.35)
	return maxf(0, e)
func night(k: float) -> void: for m: String in LIT: _mats[m].set_shader_parameter("night", k)

const LIT := ["ground", "house", "plain", "paint"]
## The light of all street lamps on the ground, one point for every 2 m, for city_light.gdshaderinc.
func _light_map() -> void:
	var w := int(_n.x * _ch / 2); var h := int(_n.y * _ch / 2); var top := _y0 + _n.y * _ch; var b := PackedByteArray(); b.resize(w * h)
	for sq: Vector2i in _in: for q: Array in _in[sq].get("lamps", []):
		var turn := deg_to_rad(q[2]); var reach := 1.6 if int(q[3]) == 0 else 0.0
		var x: float = (q[0] + sin(turn) * reach - _x0) / 2.0 - 0.5; var y: float = (top - q[1] - cos(turn) * reach) / 2.0 - 0.5
		for j in range(maxi(0, int(y) - 7), mini(h, int(y) + 9)): for i in range(maxi(0, int(x) - 7), mini(w, int(x) + 9)):
			var d: float = ((i - x) * (i - x) + (j - y) * (j - y)) / 64.0
			if d < 1.0: b[j * w + i] = mini(255, b[j * w + i] + int(190.0 * (1.0 - d) * (1.0 - d)))
	var t := ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_R8, b))
	for m: String in LIT: _mats[m].set_shader_parameter("lamp_map", t); _mats[m].set_shader_parameter("lamp_area", Vector4(_x0, -top, w * 2, h * 2))
## Street lamps not farther than this, the nearest first.
func lamps_near(p: Vector3, far: float) -> Array:
	var l := []; var sq := _square(p)
	for i in range(-1, 2): for j in range(-1, 2): for q: Array in _in.get(sq + Vector2i(i, j), {}).get("lamps", []): if Vector2(q[0] - p.x, -q[1] - p.z).length() < far: l.append(on_ground(q[0], -q[1]))
	l.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(p) < b.distance_squared_to(p))
	return l
func on_ground(x: float, z: float) -> Vector3: return Vector3(x, height(x, z), z)

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var g := ShaderMaterial.new()
	g.shader = load("res://scripts/ground.gdshader")
	g.set_shader_parameter("map", ImageTexture.create_from_image(_img)); _img = null
	g.set_shader_parameter("area", Vector4(_x0, -(_y0 + _n.y * _ch), _n.x * _ch, _n.y * _ch))
	var f := ShaderMaterial.new()
	f.shader = load("res://scripts/facade.gdshader"); f.set_shader_parameter("signs", load("res://models/city/signs.png"))
	var paint := ShaderMaterial.new() # lines on the road: drawn a hair nearer to the eye, so that they never flicker
	paint.shader = Shader.new(); paint.shader.code = "shader_type spatial; render_mode diffuse_lambert, specular_disabled, shadows_disabled;\n#include \"res://scripts/city_light.gdshaderinc\"\nvarying vec3 world; void vertex(){ world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.997, 1.0); } void fragment(){ ALBEDO = vec3(0.80, 0.78, 0.70); EMISSION = ALBEDO * lamp_light(world, vec3(0.0, 1.0, 0.0), 0.0); }"
	var street := ShaderMaterial.new(); street.shader = load("res://scripts/street.gdshader")
	var wire := StandardMaterial3D.new()
	wire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; wire.albedo_color = Color("26262a")
	_mats = { "ground": g, "house": f, "paint": paint, "wire": wire, "plain": street, "leaf": Style.sways() }
	_light_map()
	_meshes = { "far_palm": _far_palm(), "far_tree": _far_tree() }
	for id in PALMS: _meshes[id] = Track.first_mesh("palms/" + id)
	for id in LEAFY: _meshes[id] = Track.first_mesh("nature/" + id)
	for id in SHRUBS: _meshes[id] = Track.first_mesh("nature/" + id)
	for id in ["arm", "double", "ball"]: _meshes["lamp-" + id] = Track.first_mesh("props/lamp-" + id)
	var skin := PhysicsMaterial.new()
	skin.friction = 0.8; _mats.skin = skin
	var end := StaticBody3D.new() # nobody falls off the edge of the map
	end.collision_layer = Vehicle.LAYER_WORLD
	for k in [[Vector3(1, 0, 0), _x0 + 3], [Vector3(-1, 0, 0), -(_x0 + _n.x * _ch - 3)], [Vector3(0, 0, -1), _y0 + 3], [Vector3(0, 0, 1), -(_y0 + _n.y * _ch - 3)]]:
		var c := CollisionShape3D.new(); var s := WorldBoundaryShape3D.new()
		s.plane = Plane(k[0], k[1]); c.shape = s; end.add_child(c)
	add_child(end)
	at_start.ms = Time.get_ticks_msec() - t0

## Everything near a place, now, before the game goes on. For the start and for the checks.
func fetch(p: Vector3) -> void:
	_choose(_square(p))
	for w: Array in _wanted.duplicate():
		if maxi(absi(w[0].x - _at.x), absi(w[0].y - _at.y)) <= NEAR and not _tasks.has(w): _start(w)
	for k in _tasks.keys(): WorkerThreadPool.wait_for_task_completion(_tasks[k])
	while not _done.is_empty(): _finish(_done.pop_front())
	_choose(_at)

func _process(_dt: float) -> void:
	if not is_instance_valid(who): return
	var sq := _square(who.global_position)
	if sq != _at: _choose(sq)
	while _tasks.size() < 5 and not _wanted.is_empty(): _start(_wanted.pop_front())
	_lock.lock()
	var d: Array = _done.pop_front() if not _done.is_empty() else []
	_lock.unlock()
	if not d.is_empty(): WorkerThreadPool.wait_for_task_completion(_tasks[d[0]]); _finish(d)

func waiting() -> int: return _wanted.size() + _tasks.size()
func squares() -> Vector2i: return Vector2i(_base.size(), _more.size())
func solid_at(p: Vector3) -> bool: return _more.has(_square(p))

func _choose(sq: Vector2i) -> void:
	_at = sq
	var far := func(q: Vector2i) -> int: return maxi(absi(q.x - sq.x), absi(q.y - sq.y))
	for q: Vector2i in _base.keys(): if far.call(q) > see + 1: _base[q].queue_free(); _base.erase(q)
	for q: Vector2i in _more.keys(): if far.call(q) > NEAR + 1: _more[q].queue_free(); _more.erase(q)
	_wanted.clear()
	for r in see + 1:
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var q := sq + Vector2i(x, y)
				if maxi(absi(x), absi(y)) != r or not _inside(q): continue
				if not _base.has(q) and not _tasks.has([q, 0]): _wanted.append([q, 0])
				if r <= NEAR and not _more.has(q) and not _tasks.has([q, 1]): _wanted.append([q, 1])
	_trees()

func _trees() -> void: # full models near, simple ones far
	for q: Vector2i in _base.keys(): if _base[q].has_node("far"): _base[q].get_node("far").visible = not (_more.has(q) and maxi(absi(q.x - _at.x), absi(q.y - _at.y)) <= TREES)
	for q: Vector2i in _more.keys(): if _more[q].has_node("near"): _more[q].get_node("near").visible = maxi(absi(q.x - _at.x), absi(q.y - _at.y)) <= TREES

func _start(k: Array) -> void: _tasks[k] = WorkerThreadPool.add_task(_work.bind(k))

func _work(k: Array) -> void: # on a side thread
	var r: Dictionary = _make_base(k[0]) if k[1] == 0 else _make_more(k[0])
	_lock.lock(); _done.append([k, r]); _lock.unlock()

func _exit_tree() -> void: for k in _tasks: WorkerThreadPool.wait_for_task_completion(_tasks[k])

func _finish(d: Array) -> void: # on the main thread: meshes go to the graphics card, shapes to the physics
	var k: Array = d[0]; var r: Dictionary = d[1]; var q: Vector2i = k[0]
	_tasks.erase(k)
	var n := Node3D.new()
	n.position = _corner(q)
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for part: Array in r.meshes: # material, triangles, how far it is seen, casts a shadow
		if part[1].is_empty(): continue
		var m := MeshInstance3D.new()
		m.mesh = Soup.mesh(part[1], Mesh.PRIMITIVE_LINES if part[0] == "wire" else Mesh.PRIMITIVE_TRIANGLES); m.material_override = _mats[part[0]]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part[3] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part[2] > 0: m.visibility_range_end = part[2]
		if part.size() > 4: m.set_meta("kinds", part[4])
		n.add_child(m)
	var woods := Node3D.new()
	woods.name = "far" if k[1] == 0 else "near"
	for id: String in r.many:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = _meshes[id]; mm.instance_count = r.many[id].size() / 12; mm.buffer = r.many[id]
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm
		if id in PALMS or id.begins_with("far"): m.material_override = _mats.leaf
		if id.begins_with("lamp"): n.add_child(m)
		else: woods.add_child(m)
		if k[1] == 0: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(woods)
	if k[1] == 0:
		for h: Array in _in.get(q, {}).get("kit", []): n.add_child(_kit(h, n.position))
		for h: Array in _in.get(q, {}).get("stops", []): n.add_child(_shelter(h, n.position))
	else:
		for h: Array in _in.get(q, {}).get("kit", []): var m := _kit(h, n.position); var b: AABB = _kit_box(h[0]); var x := m.basis.x * b.size.x / 2; var z := m.basis.z * b.size.z / 2; var s := Soup.new(); s.box(m.position + m.basis * Vector3(b.get_center().x, 0, b.get_center().z), x, z, b.size.y * m.basis.y.y, Color.WHITE, true); r.solid.append_array(s.solid); m.free()
		for h: Array in _in.get(q, {}).get("stops", []): var m := _shelter(h, n.position); for p in (m.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.get_faces(): r.solid.append(m.transform * p)
		var body := StaticBody3D.new()
		body.collision_layer = Vehicle.LAYER_WORLD; body.collision_mask = 0; body.physics_material_override = _mats.skin
		var c := CollisionShape3D.new(); var s := ConcavePolygonShape3D.new()
		s.set_faces(r.solid); c.shape = s
		body.add_child(c); n.add_child(body)
	var into: Dictionary = _more if k[1] else _base
	if into.has(q): into[q].queue_free()
	into[q] = n
	add_child(n)
	_trees()

static var _boxes := {}
static func _kit_file(id: String) -> String: return "builder/building-" + id.substr(2) if id.begins_with("k-") else "city/" + id
static func _kit_box(id: String) -> AABB:
	if not _boxes.has(id): _boxes[id] = Track.first_mesh(_kit_file(id)).get_aabb()
	return _boxes[id]
func _kit(h: Array, o: Vector3) -> Node3D:
	var at := Vector3(h[1], 0, -h[2])
	var b := Basis(Vector3.UP, deg_to_rad(h[3])).scaled_local(Vector3(h[4], h[6], h[5]) * (Builder.CELL if h[0].begins_with("k-") else 1.0))
	var half := _kit_box(h[0]).size / 2
	var low := INF
	for c in [[1, 1], [1, -1], [-1, 1], [-1, -1]]: var p := at + b * Vector3(half.x * c[0], 0, half.z * c[1]); low = minf(low, height(p.x, p.z) - 0.1)
	var n := Track.model(_kit_file(h[0]), Vector3.ZERO)
	n.transform = Transform3D(b, Vector3(at.x, low, at.z) - o)
	return n
func _shelter(h: Array, o: Vector3) -> Node3D: return Track.model("city/bus-stop", on_ground(h[0], -h[1]) - o, deg_to_rad(h[2]))

# ---- what one square holds, worked out on a side thread. All places are counted from the square's corner.
func _make_base(sq: Vector2i) -> Dictionary:
	var o := _corner(sq)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array(); var nn := PackedVector3Array(); var t := PackedInt32Array()
	var i0 := sq.x * 32; var j0 := sq.y * 32
	var rows := _h.size() / _gw
	for j in 33:
		for i in 33:
			var k := (j0 + j) * _gw + i0 + i
			v.append(Vector3(i * 4, _h[k], -j * 4))
			var l := _h[k - 1] if i0 + i > 0 else _h[k]; var r := _h[k + 1] if i0 + i < _gw - 1 else _h[k]; var d := _h[k - _gw] if j0 + j > 0 else _h[k]; var u := _h[k + _gw] if j0 + j < rows - 1 else _h[k]
			nn.append(Vector3(l - r, 8, u - d).normalized())
	for j in 32: for i in 32: var k := j * 33 + i; t.append_array([k, k + 34, k + 1, k, k + 33, k + 34])
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = nn; a[Mesh.ARRAY_INDEX] = t
	var house := Soup.new()
	for b: Array in _houses.get("%d,%d" % [sq.x, sq.y], []): house.now("house"); _house(house, b, o)
	var foot := Soup.new()
	foot.now("footpath"); _footpath(foot, sq, o, false); foot.now("kerb"); _kerbs(foot, sq, o); foot.now("divider"); _dividers(foot, sq, o)
	var paint := Soup.new()
	for q: Array in _in.get(sq, {}).get("dash", []): _strip(paint, Vector2(q[0], -q[1]), Vector2(q[2], -q[3]), q[4] if q.size() > 4 else 0.06, o)
	for q: Array in _in.get(sq, {}).get("zebra", []):
		var p0 := Vector2(q[0], -q[1]); var p1 := Vector2(q[2], -q[3]); var d := (p1 - p0).normalized(); var s: Vector2 = d.orthogonal() * float(q[4]) * 0.5
		for i in int(p0.distance_to(p1) / 1.0): var m := p0 + d * (i + 0.5); _strip(paint, m - s, m + s, 0.26, o)
	var many := {}
	for q: Array in _in.get(sq, {}).get("trees", []):
		var palm: bool = q[0] in [0.0, 5.0]
		var s: float = q[3] * (1.0 if q[0] != 3.0 else 1.5)
		_place(many, "far_palm" if palm else "far_tree", on_ground(q[1], -q[2]) - o, q[1] * 7.0 + q[2], Vector3(s, s, s))
	return { "meshes": [["ground", a, 0, false], ["house", house.arrays(), 0, true, house.kinds], ["plain", foot.arrays(), 0, false, foot.kinds], ["paint", paint.arrays(), 420, false]], "many": many, "solid": PackedVector3Array() }

func _place(many: Dictionary, id: String, at: Vector3, turn: float, s: Vector3) -> void:
	var b := Basis(Vector3.UP, turn).scaled_local(s)
	if not many.has(id): many[id] = PackedFloat32Array()
	many[id].append_array([b.x.x, b.y.x, b.z.x, at.x, b.x.y, b.y.y, b.z.y, at.y, b.x.z, b.y.z, b.z.z, at.z])

func _strip(s: Soup, a: Vector2, b: Vector2, half: float, o: Vector3) -> void: # a line on the ground, every 2 m laid on it again
	var d := (b - a).normalized().orthogonal() * half
	var n := maxi(1, ceili(a.distance_to(b) / 2.0))
	var g := func(p: Vector2) -> Vector3: return Vector3(p.x, height(p.x, p.y) + 0.02, p.y) - o
	for i in n:
		var p := a.lerp(b, float(i) / n); var q := a.lerp(b, float(i + 1) / n)
		s.quad(g.call(p + d), g.call(p - d), g.call(q - d), g.call(q + d), Color.WHITE)
		if s.n[-1].y < 0: for k in range(s.n.size() - 4, s.n.size()): s.n[k] = -s.n[k]
		if s.n[-1].y > 0 and (s.v[-2] - s.v[-4]).cross(s.v[-3] - s.v[-4]).y < 0: var e := s.t.size(); s.t[e - 5] = s.t[e - 4]; s.t[e - 4] = s.v.size() - 3; s.t[e - 2] = s.v.size() - 1; s.t[e - 1] = s.v.size() - 2

func _footpath(s: Soup, sq: Vector2i, o: Vector3, hard: bool) -> void:
	var f: Array = _foot.get("%d,%d" % [sq.x, sq.y], [])
	if f.is_empty(): return
	var top := Color("c9b79a"); var side := Color("a8987f")
	var p := PackedVector3Array()
	for i in f[0].size() / 2: var x: float = o.x + f[0][i * 2] * 0.01; var z: float = o.z - f[0][i * 2 + 1] * 0.01; p.append(Vector3(x, height(x, z) + KERB, z) - o)
	for part: Array in f[1]:
		var k := int(part[0]); var t: Array = part[1]; var w: Array = part[2]
		for i in range(0, t.size(), 3):
			var a := p[k + int(t[i])]; var b := p[k + int(t[i + 1])]; var c := p[k + int(t[i + 2])]
			if (c - a).cross(b - a).y < 0: var x := b; b = c; c = x
			if hard: s.solid.append_array([a, b, c])
			else: s.tri(a, b, c, top)
		for i in range(0, w.size(), 2):
			var a := p[k + int(w[i])]; var b := p[k + int(w[i + 1])]; var d := Vector3(0, KERB + 0.25, 0)
			if hard: for x in [a - d, a, b, a - d, b, b - d]: s.solid.append(x)
			else: s.quad(a - d, a, b, b - d, side)

func _corners(b: Array, o: Vector3) -> PackedVector3Array: # of a house, against the clock as seen from above; heights are those of the ground
	var p := PackedVector3Array()
	for i in range(5, b.size(), 2): var x: float = b[i] * 0.1; var z: float = -b[i + 1] * 0.1; p.append(Vector3(x, height(x + o.x, z + o.z), z))
	return p

func _house(s: Soup, b: Array, o: Vector3) -> void:
	var p := _corners(b, o)
	var h: float = b[2] * 0.1; var style := int(b[0]); var front := int(b[3]); var low := INF; var y := 0.0; var n := p.size()
	for q in p: low = minf(low, q.y); y += q.y / n
	if front >= 0: y = (p[front].y + p[(front + 1) % n].y) / 2 # the door is level with the street side
	var seed_ := (int(b[1]) * 5 + int(b[2]) + n) % 8
	var wall := Color(WALLS[int(b[1])]) if style != 4 else Color(["b9c2c6", "9fb3ba", "c9b79a", "8fa8a0"][seed_ % 4])
	var edge := 0.0 if style == 0 or style == 4 else 0.75 # a low wall round a flat roof
	var add := func(a: Vector3, c: Vector3, d: Vector3, e: Vector3, col: Color, code: int, uv: Array, size: Vector2) -> void:
		s.quad(a, c, d, e, Color(col, code / 255.0))
		for q: Vector2 in uv: s.uv.append(q); s.uv2.append(size)
	for i in n:
		var a := p[i]; var c := p[(i + 1) % n]
		var w := Vector2(a.x, a.z).distance_to(Vector2(c.x, c.z)); var y0 := low - 0.5; var y1 := y + h + edge
		add.call(Vector3(a.x, y0, a.z), Vector3(a.x, y1, a.z), Vector3(c.x, y1, c.z), Vector3(c.x, y0, c.z), wall, style + (8 if i == front else 0) + (16 if b[4] else 0) + 32 * seed_, [Vector2(0, y0 - y), Vector2(0, h + edge), Vector2(w, h + edge), Vector2(w, y0 - y)], Vector2(w, h))
	if style == 0: # tiled roof with four slopes
		var k := 0 if p[0].distance_squared_to(p[1]) >= p[1].distance_squared_to(p[2]) else 1
		var a := p[k]; var c := p[(k + 1) % 4]; var d := p[(k + 2) % 4]; var e := p[(k + 3) % 4]
		for q in 4: p[q].y = 0
		a = p[k]; c = p[(k + 1) % 4]; d = p[(k + 2) % 4]; e = p[(k + 3) % 4]
		var x := (c - a).normalized(); var z := (e - a).normalized(); var long := a.distance_to(c); var deep := a.distance_to(e); var over := 0.55
		var by := [minf(over, _room(a, c, o)), minf(over, _room(c, d, o)), minf(over, _room(d, e, o)), minf(over, _room(e, a, o))]
		var eave := Vector3(0, y + h - 0.12, 0); var up := (deep / 2 + over) * 0.52
		var in_ := minf(deep / 2, long / 2 - 0.1) + over
		var r0 := (a + e) / 2 + x * (in_ - over) + eave + Vector3(0, up, 0); var r1 := (c + d) / 2 - x * (in_ - over) + eave + Vector3(0, up, 0)
		a += -x * by[3] - z * by[0] + eave; c += x * by[1] - z * by[0] + eave; d += x * by[1] + z * by[2] + eave; e += -x * by[3] + z * by[2] + eave; var col := Color(TILES[seed_ % 4]); var l := deep / 2 + over
		add.call(a, r0, r1, c, col, 5, [Vector2(0, 0), Vector2(in_, l), Vector2(long - in_, l), Vector2(long, 0)], Vector2.ONE)
		add.call(d, r1, r0, e, col, 5, [Vector2(0, 0), Vector2(in_, l), Vector2(long - in_, l), Vector2(long, 0)], Vector2.ONE)
		add.call(e, r0, r0, a, col.darkened(0.08), 5, [Vector2(0, 0), Vector2(l, l), Vector2(l, l), Vector2(2 * l, 0)], Vector2.ONE)
		add.call(c, r1, r1, d, col.darkened(0.08), 5, [Vector2(0, 0), Vector2(l, l), Vector2(l, l), Vector2(2 * l, 0)], Vector2.ONE)
		return
	var flat := PackedVector2Array()
	for q in p: flat.append(Vector2(q.x, q.z))
	var t := Geometry2D.triangulate_polygon(flat); var col := Color(["a9a49a", "b8b0a0", "9c9a94", "b5a58f"][seed_ % 4]) if style != 4 else Color(["7f9aa6", "a86a50", "8a9aa0", "6f8f86"][seed_ % 4]); var m := s.v.size()
	for q in flat: s.v.append(Vector3(q.x, y + h, q.y)); s.n.append(Vector3.UP); s.c.append(Color(col, 6 / 255.0)); s.uv.append(Vector2.ZERO); s.uv2.append(Vector2.ONE)
	for i in range(0, t.size(), 3): s.t.append_array([m + t[i], m + t[i + 1], m + t[i + 2]])

func _make_more(sq: Vector2i) -> Dictionary:
	var o := _corner(sq)
	var s := Soup.new(); var here: Dictionary = _in.get(sq, {}); var many := {}
	var i0 := sq.x * 32; var j0 := sq.y * 32
	var g := func(i: int, j: int) -> Vector3: return Vector3(i * 4, _h[(j0 + j) * _gw + i0 + i], -j * 4)
	for j in 32: for i in 32: s.solid.append_array([g.call(i, j), g.call(i + 1, j + 1), g.call(i + 1, j), g.call(i, j), g.call(i, j + 1), g.call(i + 1, j + 1)])
	_footpath(s, sq, o, true)
	for b: Array in _houses.get("%d,%d" % [sq.x, sq.y], []): s.now("front"); _outside(s, b, o)
	s.now("pole")
	var r := RandomNumberGenerator.new()
	for q: Array in here.get("trees", []):
		var at := on_ground(q[1], -q[2]) - o; var kind := int(q[0]); r.seed = int(q[1] * 31 + q[2] * 17); var k: float = q[3]
		s.stake(at, 0.16 if kind in [0, 5] else 0.26, 4.0)
		if kind == 0: _place(many, PALMS[r.randi() % 5], at, r.randf() * TAU, Vector3.ONE * k * 1.05)
		elif kind == 5: _place(many, "young-05", at, r.randf() * TAU, Vector3.ONE * 0.7)
		else: var wide := 1.7 if kind == 3 else 1.15; _place(many, LEAFY[3 if kind == 3 else r.randi() % 3], at, r.randf() * TAU, Vector3(k * wide, k * (1.25 if kind == 3 else 1.05), k * wide))
	for q: Array in here.get("plants", []): r.seed = int(q[1] * 13 + q[2] * 29); _place(many, SHRUBS[int(q[0])], on_ground(q[1], -q[2]) - o, r.randf() * TAU, Vector3.ONE * q[3] * SHRUB_SIZE[int(q[0])])
	for q: Array in here.get("lamps", []): # the arm reaches out along +z of the model
		var at := on_ground(q[0], -q[1]) - o + Vector3(0, 0.05, 0)
		_place(many, ["lamp-arm", "lamp-double", "lamp-ball"][int(q[3])], at, PI - deg_to_rad(q[2]), Vector3.ONE); s.stake(at, 0.09, 5.0)
	for q: Array in here.get("poles", []):
		var at := on_ground(q[0], -q[1]) - o - Vector3(0, 0.2, 0); var grey := Color("9a968c")
		s.post(at, 0.13, 8.4, grey, 5, 0.09); s.stake(at, 0.13, 6.0); s.box(at + Vector3(0, 7.5, 0), Vector3(0.75, 0, 0), Vector3(0, 0, 0.05), 0.1, grey)
		if q[2]: s.box(at + Vector3(0, 4.2, 0), Vector3(0.7, 0, 0), Vector3(0, 0, 0.45), 1.2, Color("6f8a8f")); s.post(at + Vector3(1.2, 0, 0), 0.13, 7.0, grey, 5)
	s.now("wall")
	for q: Array in here.get("walls", []):
		var kind := int(q[2]); var col: Color = [Color("d8c8a8"), Color("5b6b73"), Color("3f5a63"), Color("8a6a45")][kind]; var l: Array = q[3]
		for i in range(0, l.size() - 2, 2):
			var a := on_ground(l[i], -l[i + 1]) - o; var b := on_ground(l[i + 2], -l[i + 3]) - o; var n := maxi(1, ceili(a.distance_to(b) / 6.0))
			for k in n: _fence(s, a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), q[0], q[1], col, kind != 0, o)
	var hard := Soup.new(); _kerbs(hard, sq, o); _dividers(hard, sq, o); s.solid.append_array(hard.solid) # they are drawn with the ground, so that one sees them from afar
	for q: Array in here.get("dividers", []): # plants in the wide ones
		if int(q[2]) == 1 and q[0] >= 0.9:
			for i in range(0, q[3].size() - 2, 2):
				var a := Vector2(q[3][i], -q[3][i + 1]); var b := Vector2(q[3][i + 2], -q[3][i + 3]); var n := maxi(1, roundi(a.distance_to(b) / 1.8))
				for k in n: var c := a.lerp(b, (k + 0.5) / n); r.seed = int(c.x * 13 + c.y * 29); _place(many, SHRUBS[r.randi() % 3], on_ground(c.x, c.y) + Vector3(0, q[1] - 0.05, 0) - o, r.randf() * TAU, Vector3.ONE * 0.7 * SHRUB_SIZE[0])
	var wires := PackedVector3Array()
	for w: Array in here.get("wires", []):
		var a := on_ground(w[0][0], -w[0][1]) - o; var b := on_ground(w[1][0], -w[1][1]) - o; var sag := a.distance_to(b) * 0.03
		for x in [-0.65, 0.0, 0.65]:
			for i in 6: for e in [i, i + 1]: var u: float = e / 6.0; wires.append(a.lerp(b, u) + Vector3(x, 7.45 - sag * 4 * u * (1 - u), 0))
	var lines := []
	if not wires.is_empty(): lines.resize(Mesh.ARRAY_MAX); lines[Mesh.ARRAY_VERTEX] = wires
	return { "meshes": [["plain", s.arrays(), 0, true, s.kinds], ["wire", lines, 160, false]], "many": many, "solid": s.solid }

## The stone along the big streets: 0.2 m wide, outside the edge. The street lies to the left of its line.
func _kerbs(s: Soup, sq: Vector2i, o: Vector3) -> void:
	var top := Color("bdb8ab"); var side := Color("a39e92"); var up := Vector3(0, 0.15, 0); var low := Vector3(0, -0.15, 0)
	for l: Array in _in.get(sq, {}).get("kerbs", []):
		var p := PackedVector2Array()
		for i in range(0, l.size(), 2):
			var c := Vector2(l[i], -l[i + 1])
			if p.size(): var a := p[-1]; var n := ceili(a.distance_to(c) / 5.0); for k in range(1, n): p.append(a.lerp(c, float(k) / n))
			p.append(c)
		var n := p.size(); var ins := PackedVector3Array(); var out := PackedVector3Array()
		for i in n:
			var d := (p[mini(i + 1, n - 1)] - p[maxi(i - 1, 0)]).normalized(); var q := p[i] + Vector2(-d.y, d.x) * float(info.get("kerb_m", 0.2))
			ins.append(on_ground(p[i].x, p[i].y) - o); out.append(on_ground(q.x, q.y) - o)
		for i in n - 1:
			var j := i + 1; var y0 := Vector3(0, maxf(0, ins[i].y - out[i].y), 0); var y1 := Vector3(0, maxf(0, ins[j].y - out[j].y), 0)
			s.quad(ins[j] + low, ins[j] + up, ins[i] + up, ins[i] + low, side, true); s.quad(ins[j] + up, out[j] + up + y1, out[i] + up + y0, ins[i] + up, top, true); s.quad(out[i] + low, out[i] + up + y0, out[j] + up + y1, out[j] + low, side, true)

func _dividers(s: Soup, sq: Vector2i, o: Vector3) -> void:
	for q: Array in _in.get(sq, {}).get("dividers", []):
		var l: Array = q[3]; var far := 0.0; var plain := Color("c4beb0")
		for i in range(0, l.size() - 2, 2):
			var a := on_ground(l[i], -l[i + 1]) - o; var b := on_ground(l[i + 2], -l[i + 3]) - o; var n := maxi(1, roundi(a.distance_to(b) / 1.5))
			for k in n:
				var col := plain if not int(q[4]) else Color("e8c547") if int(far / 1.5 + 0.5) % 2 else Color("2f2f33"); far += a.distance_to(b) / n
				_fence(s, a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), q[1], q[0], Color("8f979c") if int(q[2]) == 2 else col, int(q[2]) == 2, o)

func _fence(s: Soup, a: Vector3, b: Vector3, high: float, thick: float, col: Color, open: bool, o: Vector3) -> void:
	a.y = height(a.x + o.x, a.z + o.z) - 0.1; b.y = height(b.x + o.x, b.z + o.z) - 0.1
	var d := b - a
	if d.length() < 0.05: return
	var side := Vector3(-d.z, 0, d.x).normalized() * thick / 2; var u := Vector3(0, high + 0.1, 0)
	if open: # posts and two rails
		s.box(a, Vector3(0.05, 0, 0), Vector3(0, 0, 0.05), high + 0.1, col)
		for y in [0.45, 0.95]: var k := Vector3(0, high * y, 0); s.quad(a + k, a + k + Vector3(0, 0.09, 0), b + k + Vector3(0, 0.09, 0), b + k, col); s.quad(b + k, b + k + Vector3(0, 0.09, 0), a + k + Vector3(0, 0.09, 0), a + k, col)
		for p in [a - side, a - side + u, b - side + u, a - side, b - side + u, b - side, b + side, b + side + u, a + side + u, b + side, a + side + u, a + side]: s.solid.append(p)
		return
	s.quad(a + side, a + side + u, b + side + u, b + side, col, true); s.quad(b - side, b - side + u, a - side + u, a - side, col, true)
	s.quad(a + side + u, a - side + u, b - side + u, b + side + u, col.lightened(0.15), true)
	s.quad(a - side, a - side + u, a + side + u, a + side, col, true); s.quad(b + side, b + side + u, b - side + u, b - side, col, true)

## What sticks out of a house: sun shades, balconies, awnings, water tanks. And its walls for the physics.
func _outside(s: Soup, b: Array, o: Vector3) -> void:
	var p := _corners(b, o); var n := p.size(); var h: float = b[2] * 0.1; var style := int(b[0]); var front := int(b[3]); var low := INF; var y := 0.0
	for q in p: low = minf(low, q.y); y += q.y / n
	if front >= 0: y = (p[front].y + p[(front + 1) % n].y) / 2
	var seed_ := (int(b[1]) * 5 + int(b[2]) + n) % 8; var wall := Color(WALLS[int(b[1])]); var pale := wall.lightened(0.35)
	var floors := maxi(1, roundi(h / 3.2)); var fh := h / floors; var mid := Vector3.ZERO
	for i in n:
		var a := p[i]; var c := p[(i + 1) % n]; a.y = 0; c.y = 0; mid += a / n
		var d := c - a; var w := d.length()
		for q in [Vector3(a.x, low - 0.5, a.z), Vector3(a.x, y + h, a.z), Vector3(c.x, y + h, c.z), Vector3(a.x, low - 0.5, a.z), Vector3(c.x, y + h, c.z), Vector3(c.x, low - 0.5, c.z)]: s.solid.append(q)
		if w < 1.5 or style == 4: continue
		d /= w
		var out := Vector3(-d.z, 0, d.x) # to the outside
		var room := _room(a, c, o); var ledge := minf(0.22, room / 2); var deep_ := minf(0.5, room / 2); var awning := minf(1.15, room)
		var shop: bool = b[4] and i == front
		if shop and awning > 0.3: # awnings over the pavement
			var bays := maxi(1, roundi(w / (2.4 if style == 3 else 3.0))); var bw := w / bays; var top := y + fh - (bw * 0.5 - 0.12) * 0.5 - 0.1
			for k in bays:
				if (k * 7 + seed_) % 3 == 0: continue
				var l := a + d * (k * bw + 0.1); var r := a + d * ((k + 1) * bw - 0.1); var u := Vector3(0, top, 0); var f := out * awning + Vector3(0, top - 0.42, 0); var stripes := 6
				for q in stripes:
					var x0 := l.lerp(r, float(q) / stripes); var x1 := l.lerp(r, float(q + 1) / stripes); var col := Color(["d1495b", "2a7f9e", "2f8f5b", "e4872e"][(k + seed_) % 4]) if q % 2 else Color("f7f1e3")
					s.quad(x0 + f, x0 + u, x1 + u, x1 + f, col); s.quad(x1 + f, x1 + u, x0 + u, x0 + f, col.darkened(0.3)); s.quad(x0 + f - Vector3(0, 0.18, 0), x0 + f, x1 + f, x1 + f - Vector3(0, 0.18, 0), col)
		if style in [1, 2]:
			for f in range(1 if shop else 0, floors):
				var at := (a + c) / 2 + Vector3(0, y + f * fh + 2.42, 0)
				if f * fh + 2.5 < h and ledge > 0.04: s.box(at + out * ledge, d * (w / 2 - 0.15), out * ledge, 0.09, pale)
				if style == 2 and f > 0 and w > 5 and deep_ > 0.25 and (i == front or (front < 0 and i == 0)): # balconies in front of the tall windows
					var bays := maxi(1, roundi(w / 3.0)); var bw := w / bays
					for k in bays:
						if (k + seed_) % 2: continue
						var m := a + d * (k + 0.5) * bw + Vector3(0, y + f * fh, 0); s.box(m + out * deep_, d * (bw / 2 - 0.12), out * deep_, 0.12, pale)
						s.box(m + out * (deep_ * 2 - 0.04) + Vector3(0, 0.12, 0), d * (bw / 2 - 0.12), out * 0.04, 0.85, wall.darkened(0.12)); for e in [-1, 1]: s.box(m + out * deep_ + d * e * (bw / 2 - 0.16) + Vector3(0, 0.12, 0), d * 0.04, out * (deep_ - 0.04), 0.85, wall.darkened(0.12))
		elif style == 3 and front >= 0 and w > 6 and room > 0.4: # air conditioners
			for f in range(1, floors): if (f * 3 + i + seed_) % 3 == 0: s.box(a + d * fmod(f * 2.4 + 1.2, w - 1) + out * 0.2 + Vector3(0, y + f * fh + 0.1, 0), d * 0.42, out * 0.2, 0.55, Color("e6e4dc"))
	var flat := PackedVector2Array()
	for q in p: flat.append(Vector2(q.x, q.z))
	var roof := y + h
	for q in Geometry2D.triangulate_polygon(flat): s.solid.append(Vector3(flat[q].x, roof, flat[q].y))
	if style in [1, 2, 3] and Geometry2D.is_point_in_polygon(Vector2(mid.x, mid.z), flat):
		var d := (p[1] - p[0]) * Vector3(1, 0, 1); var w := d.length(); var deep := Vector2(p[1].x, p[1].z).distance_to(Vector2(p[2].x, p[2].z)); d /= maxf(w, 0.1); var z := Vector3(-d.z, 0, d.x)
		var fits := func(at: Vector3, x: float, y_: float) -> bool: # nothing on the roof may stick out over the wall
			for k in [[1, 1], [1, -1], [-1, 1], [-1, -1]]: var q: Vector3 = at + d * x * k[0] + z * y_ * k[1]; if not Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), flat): return false
			return true
		if minf(w, deep) > 6 and fits.call(mid, 1.45, 1.65): s.box(mid + Vector3(0, roof, 0), d * 1.4, z * 1.6, 2.4, wall, false, pale); mid += d * 2.3
		if minf(w, deep) > 3 and fits.call(mid, 0.65, 0.65): s.post(mid + Vector3(0, roof + 0.35, 0), 0.62, 1.15, Color("26272c") if seed_ % 3 else Color("e9e6dc"), 8, 0.55); s.box(mid + Vector3(0, roof, 0), d * 0.6, z * 0.6, 0.35, Color("9a968c"))

# ---- simple trees for far away, leaves from the ground up about as large as the full ones
func _far_palm() -> ArrayMesh:
	var s := Soup.new()
	s.post(Vector3.ZERO, 0.22, 8.6, Color("8a7355"), 4, 0.13)
	for i in 8:
		var a := TAU * i / 8.0; var d := Vector3(cos(a), 0, sin(a)); var e := Vector3(-d.z, 0, d.x) * 0.55; var o := Vector3(0, 8.6, 0); var m := o + d * 2.4 + Vector3(0, 0.75 if i % 2 else 0.2, 0); var z := o + d * 4.3 - Vector3(0, 0.9 if i % 2 else 1.7, 0); var col := Color("4f8f3a") if i % 2 else Color("3f7a33")
		s.tri(o, m - e, m + e, col); s.tri(m - e, z, m + e, col.darkened(0.08))
	return Soup.mesh(s.arrays())
func _far_tree() -> ArrayMesh:
	var s := Soup.new()
	s.post(Vector3.ZERO, 0.25, 3.2, Color("6b5138"), 4)
	for k in [[Vector3(0, 5.2, 0), 2.6, 2.4, "4c8a34"], [Vector3(0.7, 7.0, 0.4), 1.8, 1.7, "5e9c3c"]]:
		var o: Vector3 = k[0]; var ring := []
		for i in 7: ring.append([o + Vector3(cos(TAU * i / 7) * k[1], -k[2] * 0.35, sin(TAU * i / 7) * k[1]), o + Vector3(cos(TAU * i / 7) * k[1] * 0.75, k[2] * 0.45, sin(TAU * i / 7) * k[1] * 0.75)])
		for i in 7: var a: Array = ring[i]; var b: Array = ring[(i + 1) % 7]; var c := Color(k[3]); s.quad(b[0], b[1], a[1], a[0], c); s.tri(a[1], b[1], o + Vector3(0, k[2], 0), c.lightened(0.1)); s.tri(b[0], a[0], o - Vector3(0, k[2], 0), c.darkened(0.2))
	return Soup.mesh(s.arrays())
