class_name Person
extends Node3D
## A person: walks along a line, is knocked over by a vehicle, tumbles as eleven loose parts held by joints, gets up and walks on. Nobody gets hurt.
## Body, clothes and movements come from models/people/people.json (made by tools/make_people.py). One skin over eleven parts, whether they walk or tumble.
enum { WALK, FALL, RISE }
const P := ["pelvis", "torso", "head", "arm_l", "fore_l", "arm_r", "fore_r", "thigh_l", "shin_l", "thigh_r", "shin_r"]
const KG := [11.0, 24.0, 5.0, 2.2, 1.6, 2.2, 1.6, 7.0, 4.0, 7.0, 4.0]
static var DATA: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://models/people/people.json"))
const TALL := 1.61 / 1.67 ## the model stands 1.67 m high in the game, legs a little apart. Made 1.61 m (1.65 upright, in shoes): between the average man, 1.665, and woman, 1.552, of 19 years in India (NCD-RisC 2020, read at second hand)
static var SIZE: Array = DATA.size.map(func(s: Array) -> Vector2: return Vector2(s[0], s[1]) * TALL) ## radius, length
static var REST: Array[Transform3D] = _transforms(DATA.rest)
static var MOVES := { "walk": _move("walk"), "stand": _move("stand"), "run": _move("run"), "drive": _move("drive") }
## who holds on to whom: part, its holder, limits. swing for ball joints, [least, most] for hinges (Godot counts a hinge the other way round than a turn about the same axis)
const JOINTS := [[1, 0, 0.35], [2, 1, 0.55], [3, 1, 1.4], [5, 1, 1.4], [7, 0, 0.9], [9, 0, 0.9], [4, 3, [-2.3, 0.0]], [6, 5, [-2.3, 0.0]], [8, 7, [0.0, 2.3]], [10, 9, [0.0, 2.3]]]
static var player: Person ## the one somebody plays; the others do not walk through them
static var falling := 0 ## how many tumble at the moment: each costs eleven bodies

var state := WALK
var line: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0, -5)]
var pace := 1.25
var size := 1.0 ## a child is smaller
var falls := 0
var _goal := 1
var _phase := 0.0 ## rounds of the movement, one is two steps
var _now: Array[Transform3D] = []
var _skeleton: Skeleton3D
var _bodies: Array[RigidBody3D] = []
var _joints: Array[Joint3D] = []
var _from: Array[Transform3D] = []
var _clock := 0.0
var _still := 0.0
var _base := Transform3D.IDENTITY
var ask := Callable() ## who says where to go next; without it they walk round their line
var on_road := false ## crosses a street: the traffic waits
var waits := false ## told to stand still
var _round: Array[Vector3] = [] ## the way round a vehicle that stands on the crossing
var through: Vehicle ## the bus they get on or off: not in the way
var _near: Array[Vehicle] = [] ## vehicles close enough to matter, looked up a few times a second
var _in_way := false
var _tick := randi() % 30 ## not all of them work in the same step
var _held := 0.0 ## how long something has been in the way
var hemmed := 0.0 ## the same on a crossing, also over turning round
var back := Callable() ## who says what to do if it does not go away
var _floor := NAN

static func _transforms(a: Array) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in a.size() / 7: out.append(Transform3D(Basis(Quaternion(a[i * 7 + 3], a[i * 7 + 4], a[i * 7 + 5], a[i * 7 + 6]).normalized()), Vector3(a[i * 7], a[i * 7 + 1], a[i * 7 + 2]) * TALL))
	return out

static func _move(id: String) -> Dictionary:
	var m: Dictionary = DATA.moves[id]
	return { "way": m.way * TALL, "seconds": m.seconds, "frames": m.frames.map(func(f: Array) -> Array[Transform3D]: return _transforms(f)) }

const SKIN := ["f0c9a4", "d9a07a", "b57a55", "9a6544", "7d4f33", "5c3a26"]
const HAIR := ["15100d", "2b1b12", "5a3420", "8a5a2b", "8b8680", "b5472f"]
const CLOTH := ["e4572e", "2a9d8f", "f4f1e8", "e9c46a", "6d597a", "3f7fbf", "d1495b", "8ab17d", "2b2d42", "f2a65a"]
const LEGS := ["3d5a80", "2b2d42", "8d7b68", "264653", "4a4e69", "1f1f24", "a9b4c2"]

static var ages := Callable() ## how old somebody with this number is, from scripts/inhabitants.gd
const GREY := ["8b8680", "b9b5ae", "dcd9d2"]
## The same number gives the same person every time.
## who: student and hospital wear what one wears there.
static func make(points: Array[Vector3], number: int, p: Person = null, who := "") -> Person:
	if not p: p = Person.new()
	p.line = points
	var r := RandomNumberGenerator.new()
	r.seed = number * 7919 + 13
	var pick := func(a: Array) -> Variant: return a[r.randi() % a.size()]
	p.pace = r.randf_range(0.9, 1.45); var old: float = ages.call(number) if number >= 1000 and ages.is_valid() else 6.0 + number * 37 % 12 if who == "student" else 60.0 + number % 20 if number % 9 == 4 and not p is Player else 30.0
	if old < 18.0: p.size = lerpf(0.7, 1.0, clampf((old - 6.0) / 11.0, 0.0, 1.0)); p.pace = minf(p.pace, 1.2) # 1.13 m at six
	elif old >= 60.0: p.size = 0.97; p.pace = lerpf(1.1, 0.75, clampf((old - 60.0) / 25.0, 0.0, 1.0))
	var skin: String = pick.call(SKIN)
	var hair: String = pick.call(HAIR); if old >= 55.0: hair = GREY[0 if old < 64.0 else 1 if old < 73.0 else 2]
	elif hair == GREY[0] and old < 45.0: hair = HAIR[0]
	var top: String = pick.call(["T Shirt", "T Shirt", "Dress Shirt", "Long Sleeve", "Sweater", "Tank Top"] if who == "" else ["Dress Shirt"] if who == "student" else ["T Shirt", "Long Sleeve"])
	var legs: String = pick.call(["Long", "Long", "Long", "Shorts", "Short Skirt", "Long Skirt"] if who == "" else ["Long", "Long", "Long Skirt"] if who == "student" else ["Long"])
	var skirt := legs.contains("Skirt")
	var wear := { "Shirt_" + top: "f7f7f2" if who == "student" or (who and top == "Long Sleeve") else "3a9a94" if who else pick.call(CLOTH), "Pants_" + legs: "26304f" if who == "student" else "3a9a94" if who else pick.call(LEGS), "Shoes_" + pick.call(["Boots", "Loafers", "Loafers"]): pick.call(["3a2a20", "1f1f24", "e8e4da", "7a3b2e"]),
		"Base_Head": skin, "Base_Ears": skin, "Base_Nose": skin, "body_rest": skin, "eye_white": "ffffff", "eye_dark": "1a1412", "brow": hair, "mouth": "7a3030",
		"Hair_" + pick.call(["Bob", "Bun", "Ponytail", "Wavy", "Layered", "Locs"] if skirt else ["Bob", "Crew", "Crew", "Curly", "Fringe", "Shag", "Spiked", "Wavy", "Locs", "Ponytail"]): hair }
	# skin that no cloth covers
	if top == "Tank Top": wear["body_torso"] = skin
	if top in ["Tank Top", "T Shirt"]: wear["body_uarm"] = skin; wear["body_farm"] = skin
	if legs != "Long": wear["body_leg"] = skin
	if skirt: wear["body_hip"] = skin
	if not skirt and r.randf() < 0.3 and old > 19.0: wear["Facial Hair_" + pick.call(["Beard", "Goatee", "Chevron Mustache"])] = hair
	if r.randf() < 0.25: wear["Accessories_" + pick.call(["Round Glasses", "Square Glasses"])] = "1f1f24"
	p._dress(wear)
	return p

## All pieces in one mesh with the colours in its points: one person is one draw.
func _dress(wear: Dictionary) -> void:
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var b := PackedInt32Array(); var w := PackedFloat32Array(); var t := PackedInt32Array()
	for id in wear:
		var q: Dictionary = DATA.pieces[id]
		var o := v.size()
		var k := Color(wear[id])
		for i in q.v.size() / 3:
			v.append(Vector3(q.v[i * 3], q.v[i * 3 + 1], q.v[i * 3 + 2]) * TALL); n.append(Vector3(q.n[i * 3], q.n[i * 3 + 1], q.n[i * 3 + 2])); c.append(k)
			b.append_array([int(q.b[i * 2]), int(q.b[i * 2 + 1]), 0, 0]); w.append_array([q.w[i * 2], q.w[i * 2 + 1], 0.0, 0.0])
		for i in q.t: t.append(int(i) + o)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_BONES] = b; a[Mesh.ARRAY_WEIGHTS] = w; a[Mesh.ARRAY_INDEX] = t
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_skeleton = Skeleton3D.new()
	_skeleton.top_level = true
	var skin := Skin.new()
	for i in REST.size(): # the eleven parts and the two feet
		_skeleton.add_bone(P[i] if i < P.size() else "foot_%d" % i); _skeleton.set_bone_rest(i, REST[i]); skin.add_bind(i, REST[i].affine_inverse())
	add_child(_skeleton)
	var m := MeshInstance3D.new()
	m.mesh = mesh; m.skin = skin; m.material_override = _cloth()
	_skeleton.add_child(m)
	m.skeleton = m.get_path_to(_skeleton)

static var _mat: StandardMaterial3D
static func _cloth() -> StandardMaterial3D:
	if not _mat:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true; _mat.vertex_color_is_srgb = true
		_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT; _mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED # skirts and sleeves are open below
	return _mat

func _ready() -> void:
	add_to_group("people")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_base = Transform3D(Basis(), line[0])
	_turn_to(line[1]); _tick = randi() % 60
	_show(pose(_base, "stand", _clock / MOVES.stand.seconds))

func _turn_to(p: Vector3) -> void:
	var d := p - _base.origin
	d.y = 0
	if d.length() > 0.05: _base.basis = Basis.looking_at(d.normalized())

## Where the eleven parts are, round: how far through the movement. base: on the ground, looking along -z.
static func pose(base: Transform3D, move: String, round_: float) -> Array[Transform3D]:
	var f: Array = MOVES[move].frames
	var x := fposmod(round_, 1.0) * f.size()
	var i := int(x) % f.size()
	var a: Array[Transform3D] = f[i]
	var b: Array[Transform3D] = f[(i + 1) % f.size()]
	var out: Array[Transform3D] = []
	for k in a.size(): out.append(base * a[k].interpolate_with(b[k], x - floorf(x)))
	return out

func _show(t: Array[Transform3D]) -> void:
	if t.size() == 11: for i in 2: t.append(t[8 + i * 2] * REST[8 + i * 2].affine_inverse() * REST[11 + i]) # while tumbling the feet stay straight
	_now = t
	var o := t[0].origin
	_skeleton.global_transform = Transform3D(Basis(), o) if size == 1.0 else Transform3D(Basis.from_scale(Vector3.ONE * size), _base.origin + (o - _base.origin) * size if state == WALK else o)
	for i in t.size():
		_skeleton.set_bone_pose_position(i, t[i].origin - o)
		_skeleton.set_bone_pose_rotation(i, t[i].basis.get_rotation_quaternion())

func _physics_process(dt: float) -> void:
	_clock += dt
	match state:
		WALK: _walk(dt)
		FALL: _tumble(dt)
		RISE:
			var k := smoothstep(0.0, 1.0, _clock / 1.1)
			var to := pose(_base, "stand", 0.0)
			for i in to.size(): to[i] = _from[i].interpolate_with(to[i], k)
			_show(to)
			if _clock > 1.1: state = WALK; _turn_to(line[_goal])

## Looks round eight times a second: what is near, is something in the way, how high is the ground.
## Would the next step lead in front of a vehicle that is still moving? Whoever is already in front of it walks on.
func _comes(v: Vehicle, now: Vector3, then: Vector3) -> bool:
	if v.speed < 1.2: return false
	var a := v.to_local(now); var b := v.to_local(then); var h := v.half(); var ahead := -b.z - h.z
	return absf(a.x) > h.x + 0.25 and absf(b.x) < h.x + 0.45 and absf(b.x) < absf(a.x) and ahead > -h.z * 2 and ahead < 0.5 + v.speed * 0.9

func _look_round(dir: Vector3) -> void:
	_near.clear(); _in_way = waits
	var at := _base.origin
	for v: Vehicle in get_tree().get_nodes_in_group("vehicles"): if v.visible and v.global_position.distance_squared_to(at) < 196.0: _near.append(v)
	for v in _near: if v != through and (v.about_to_hit(at + dir * 0.5 + Vector3(0, 0.6, 0), 0.0) or on_road and _comes(v, at, at + dir * 0.6)): _in_way = true
	if is_instance_valid(player) and player.visible and player.state == WALK and player.where().distance_to(where() + dir * 0.5) < 0.55: _in_way = true
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.9, 0), at + Vector3(0, -3, 0), Vehicle.LAYER_WORLD))
	_floor = hit.position.y if not hit.is_empty() else NAN

## Has stopped for a vehicle that drives past: keeps an arm's length away. The tail of a long bus swings out in a bend.
func _step_back(dt: float) -> void:
	for v in _near:
		if not is_instance_valid(v) or v == through or absf(v.speed) < 0.4: continue
		var q := v.to_local(_base.origin); var h := v.half()
		if absf(q.x) > h.x + 0.9 or absf(q.x) < h.x * 0.6 or absf(q.z) > h.z + 1.5: continue
		var away := v.global_basis.x * signf(q.x); away.y = 0; away = away.normalized(); var to := _base.origin + away * 0.6 + Vector3(0, 0.6, 0)
		if _near.any(func(o: Vehicle) -> bool: return is_instance_valid(o) and o != v and o.about_to_hit(to, 0.3)): return # no room there
		_base.origin += away * pace * 1.2 * dt; return

## Somebody stands on the crossing: walks round the nearer end of that vehicle.
func _go_round() -> void:
	for v in _near:
		if not is_instance_valid(v) or absf(v.speed) > 0.4 or not v.about_to_hit(_base.origin + (line[_goal] - _base.origin).normalized() * 0.5 + Vector3(0, 0.6, 0), 0.0): continue
		var q := v.to_local(_base.origin); var goal := v.to_local(line[_goal]); var h := v.half(); var z := (h.z + 0.75) * (1.0 if q.z > 0 else -1.0)
		if absf(q.x) < h.x: return # already in front of it or behind it
		_round = [v.to_global(Vector3(signf(q.x) * maxf(absf(q.x), h.x + 0.6), q.y, z)), v.to_global(Vector3(signf(goal.x) * (h.x + 0.6), q.y, z))]; return

func _walk(dt: float) -> void:
	_tick += 1
	var to := (line[_goal] if _round.is_empty() else _round[0]) - _base.origin
	to.y = 0
	if _tick % 15 == 0: _look_round(to.normalized())
	for v in _near: if is_instance_valid(v) and absf(v.speed) > 1.2 and (on_road or not v.towed) and v.about_to_hit(_base.origin + Vector3(0, 0.6, 0)): fall(); return
	if to.length() < 0.15 and not _round.is_empty(): _round.pop_front(); return
	if to.length() < 0.15:
		if ask.is_valid(): ask.call(self)
		else: _goal = (_goal + 1) % line.size()
		if (waits or _in_way) and visible and _tick % (4 if not _far() else 12) == 0: _show(pose(_base, "stand", _clock / MOVES.stand.seconds)) # not with one foot in the air
		return
	_held = _held + dt if _in_way and not waits else 0.0
	hemmed = 0.0 if not on_road else minf(hemmed + dt, 9.0) if _in_way else maxf(0.0, hemmed - dt * 0.5)
	if on_road and _in_way and not waits: _step_back(dt)
	if on_road and _held > 1.0 and _held < 1.0 + dt * 1.5: _go_round()
	if _held > 4.0 and back.is_valid(): _held = 0.0; _round.clear(); back.call(self)
	if not _in_way:
		var dir := to.normalized()
		_base.origin += dir * pace * dt
		_phase += pace * dt / MOVES.walk.way
		_base.basis = Basis(_base.basis.get_rotation_quaternion().slerp(Basis.looking_at(dir).get_rotation_quaternion(), 1.0 - exp(-dt * 7.0)))
	if not is_nan(_floor): _base.origin.y = lerpf(_base.origin.y, _floor, 1.0 - exp(-dt * 12.0))
	if _tick % (2 if not _far() else 6) == 0: _show(pose(_base, "stand", _clock / MOVES.stand.seconds) if _in_way else pose(_base, "walk", _phase))

func _far() -> bool: return is_instance_valid(player) and player._base.origin.distance_squared_to(_base.origin) > 1600.0

## Somewhere else, at once, on their feet.
func move_to(at: Vector3) -> void: _round.clear(); _base.origin = at; _near.clear(); _in_way = false; waits = false; on_road = false; _floor = NAN; _show(pose(_base, "walk", _phase))

static var _sitters := {}
## The arms down and the hands on the knees, for somebody who sits like a driver.
static func _hands(t: Array[Transform3D]) -> void:
	for i: int in [3, 5]:
		var out := signf(t[i].origin.x); var shoulder: Vector3 = t[i].origin + t[i].basis.y * (SIZE[i].y / 2 - SIZE[i].x); var up := Vector3(-0.12 * out, 0.95, 0.28).normalized(); var fore := Vector3(0.02 * out, 0.16, 0.98).normalized()
		var elbow: Vector3 = shoulder - up * (SIZE[i].y - SIZE[i].x * 1.4)
		t[i] = Transform3D(Basis(Quaternion(t[i].basis.y.normalized(), up)) * t[i].basis, shoulder - up * (SIZE[i].y / 2 - SIZE[i].x))
		t[i + 1] = Transform3D(Basis(Quaternion(t[i + 1].basis.y.normalized(), fore)) * t[i + 1].basis, elbow - fore * (SIZE[i + 1].y / 2 - SIZE[i + 1].x))
## Somebody who only sits: in an auto or on a bike of the traffic. Eight looks, no thinking.
## The lower legs forward by this angle: in a car the seat is low.
static func _legs(t: Array[Transform3D], ahead: float) -> void:
	for i: int in [8, 10]:
		var knee: Vector3 = t[i].origin + t[i].basis.y * (SIZE[i].y / 2 - SIZE[i].x); var turn := Basis(Vector3.RIGHT, ahead)
		for k: int in [i, 11 if i == 8 else 12]: t[k] = Transform3D(turn * t[k].basis, knee + turn * (t[k].origin - knee))
## grips: where the right end of the handlebar is, seen from the seat. The hands hold it; whoever cannot reach it leans forward.
static func hold(t: Array[Transform3D], grips: Vector3) -> void:
	var hip := t[0].origin; var l1: float = SIZE[3].y - SIZE[3].x * 1.4; var l2: float = SIZE[4].y - SIZE[4].x * 2.4
	for go in 12:
		var s: Vector3 = t[5].origin + t[5].basis.y * (SIZE[5].y / 2 - SIZE[5].x); if s.distance_to(grips) < (l1 + l2) * 0.985: break
		var lean := Basis(Vector3.RIGHT, -0.05); for i: int in [1, 2, 3, 5]: t[i] = Transform3D(t[i].basis if i == 2 else lean * t[i].basis, hip + lean * (t[i].origin - hip))
	for i: int in [3, 5]: reach(t, i, Vector3(grips.x * signf(t[i].origin.x), grips.y, grips.z))
## One arm (3 left, 5 right) to a place, bent at the elbow.
static func reach(t: Array[Transform3D], i: int, hand: Vector3) -> void:
		var l1: float = SIZE[3].y - SIZE[3].x * 1.4; var l2: float = SIZE[4].y - SIZE[4].x * 2.4
		var out := signf(t[i].origin.x); var s: Vector3 = t[i].origin + t[i].basis.y * (SIZE[i].y / 2 - SIZE[i].x); var to := hand - s; var far := minf(to.length(), (l1 + l2) * 0.999); var dir := to.normalized()
		var along := (l1 * l1 - l2 * l2 + far * far) / (2.0 * far); var aside := Vector3(0.7 * out, -1.0, 0.1); aside = (aside - dir * aside.dot(dir)).normalized(); var elbow := s + dir * along + aside * sqrt(maxf(0.0, l1 * l1 - along * along))
		var up := (s - elbow).normalized(); var fore := (elbow - (s + dir * far)).normalized()
		t[i] = Transform3D(Basis(Quaternion(t[i].basis.y.normalized(), up)) * t[i].basis, s - up * (SIZE[i].y / 2 - SIZE[i].x))
		t[i + 1] = Transform3D(Basis(Quaternion(t[i + 1].basis.y.normalized(), fore)) * t[i + 1].basis, elbow - fore * (SIZE[i + 1].y / 2 - SIZE[i + 1].x))
## Of a vehicle's data: the hands, seen from the seat, or nothing.
static func grips_of(spec: Dictionary) -> Vector3: return Vector3(spec.grips[0] - spec.seat[0], spec.grips[1] - spec.seat[1], spec.grips[2] - spec.seat[2]) if spec.has("grips") else Vector3.ZERO
const YOU := 1 << 30 ## the one somebody plays, sitting in a car
static func sitting(number: int, rides := false, grips := Vector3.ZERO, ahead := 0.0) -> Node3D: # rides: a passenger, hands on the knees
	if number < 1000: number %= 8
	if not _sitters.has(number):
		var l: Array[Vector3] = [Vector3.ZERO, Vector3.FORWARD]
		var p := make(l, number if number >= 1000 else 900 + number); var m: MeshInstance3D = p._skeleton.get_child(0)
		if _sitters.size() > 200: _sitters.erase(_sitters.keys()[0]) # nobody remembers a whole city
		_sitters[number] = [m.mesh, m.skin, p.size]; p.free()
	var k := Skeleton3D.new(); k.scale = Vector3.ONE * _sitters[number][2]; var t := pose(Transform3D.IDENTITY, "drive", 0.0)
	if ahead > 0.0: _legs(t, ahead)
	if rides: _hands(t)
	elif grips != Vector3.ZERO: hold(t, grips)
	for i in REST.size(): k.add_bone(P[i] if i < P.size() else "foot_%d" % i); k.set_bone_rest(i, REST[i]); k.set_bone_pose_position(i, t[i].origin); k.set_bone_pose_rotation(i, t[i].basis.get_rotation_quaternion())
	var m := MeshInstance3D.new()
	m.mesh = _sitters[number][0]; m.skin = _sitters[number][1]; m.material_override = _cloth()
	k.add_child(m); m.skeleton = NodePath("..")
	return k

func fall() -> void:
	state = FALL; _clock = 0.0; _still = 0.0; falls += 1; falling += 1
	var speed := -_base.basis.z * pace
	for i in 11:
		var b := RigidBody3D.new()
		b.mass = KG[i]
		b.collision_layer = Vehicle.LAYER_PERSON
		b.collision_mask = Vehicle.LAYER_WORLD | Vehicle.LAYER_VEHICLE | Vehicle.LAYER_LOOSE
		b.linear_damp = 0.15; b.angular_damp = 1.2
		b.continuous_cd = true
		var skin := PhysicsMaterial.new()
		skin.friction = 0.7; skin.bounce = 0.1
		b.physics_material_override = skin
		var c := CollisionShape3D.new()
		var s := CapsuleShape3D.new()
		s.radius = SIZE[i].x; s.height = SIZE[i].y
		c.shape = s
		b.add_child(c)
		add_child(b)
		b.global_transform = _now[i].orthonormalized()
		b.linear_velocity = speed
		_bodies.append(b)
	for j in JOINTS:
		var a: RigidBody3D = _bodies[j[0]]
		var h: RigidBody3D = _bodies[j[1]]
		var top: Vector3 = a.to_global(Vector3(0, SIZE[j[0]].y / 2 - (0.02 if j[0] > 2 else 0.0), 0)) if j[0] > 2 else a.to_global(Vector3(0, -SIZE[j[0]].y / 2, 0))
		var frame := a.global_basis
		var q: Joint3D
		if j[2] is Array:
			q = HingeJoint3D.new() # turns round its z: here the line from left to right through the knee
			q.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
			var d: Vector3 = h.global_basis.inverse() * a.global_basis.y
			var bent := atan2(d.z, d.y) # a joint counts from the pose it is made in, and a walking knee is already bent
			q.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, j[2][0] + bent); q.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, j[2][1] + bent)
			frame = h.global_basis * Basis(Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT)
		else:
			q = ConeTwistJoint3D.new() # its x runs along the limb
			q.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, j[2]); q.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, 0.4)
			frame = frame * Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK)
		add_child(q)
		q.global_transform = Transform3D(frame, top)
		q.node_a = q.get_path_to(h); q.node_b = q.get_path_to(a)
		_joints.append(q)

func _tumble(dt: float) -> void:
	var t: Array[Transform3D] = []
	for b in _bodies: t.append(b.global_transform)
	_show(t)
	_still = _still + dt if _bodies[0].linear_velocity.length() < 0.35 and _bodies[1].linear_velocity.length() < 0.35 else 0.0
	if (_still < 1.0 and _clock < 9.0) or _clock < 1.5: return
	var at := _bodies[0].global_position
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN * 60, Vehicle.LAYER_WORLD))
	var ahead := -_bodies[1].global_basis.y
	_from.clear()
	for t2 in _now: _from.append(t2.orthonormalized())
	for q in _joints: q.queue_free()
	for b in _bodies: b.queue_free()
	_joints.clear(); _bodies.clear(); falling -= 1
	ahead.y = 0
	_base = Transform3D(Basis.looking_at(ahead.normalized()) if ahead.length() > 0.1 else Basis(), hit.position if not hit.is_empty() else line[0])
	state = RISE; _clock = 0.0

## for the checks
func parts() -> Array[RigidBody3D]: return _bodies
func where() -> Vector3: return _now[0].origin
