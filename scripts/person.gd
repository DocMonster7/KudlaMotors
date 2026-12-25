class_name Person
extends Node3D
## A person: walks along a line, is knocked over by a vehicle, tumbles as eleven loose parts held by joints, gets up and walks on. Nobody gets hurt.
## Now made of simple shapes. A model with bones can take their place later: it only has to follow the same eleven transforms.
enum { WALK, FALL, RISE }
const P := ["pelvis", "torso", "head", "arm_l", "fore_l", "arm_r", "fore_r", "thigh_l", "shin_l", "thigh_r", "shin_r"]
const KG := [11.0, 24.0, 5.0, 2.2, 1.6, 2.2, 1.6, 7.0, 4.0, 7.0, 4.0]
const SIZE := [Vector2(0.13, 0.28), Vector2(0.15, 0.5), Vector2(0.13, 0.3), Vector2(0.055, 0.3), Vector2(0.05, 0.3), Vector2(0.055, 0.3), Vector2(0.05, 0.3), Vector2(0.08, 0.44), Vector2(0.065, 0.46), Vector2(0.08, 0.44), Vector2(0.065, 0.46)] ## radius, length
## who holds on to whom: part, its holder, limits. swing for ball joints, [least, most] for hinges (Godot counts a hinge the other way round than a turn about the same axis)
const JOINTS := [[1, 0, 0.35], [2, 1, 0.55], [3, 1, 1.4], [5, 1, 1.4], [7, 0, 0.9], [9, 0, 0.9], [4, 3, [-2.3, 0.0]], [6, 5, [-2.3, 0.0]], [8, 7, [0.0, 2.3]], [10, 9, [0.0, 2.3]]]
static var falling := 0 ## how many tumble at the moment: each costs eleven bodies

var state := WALK
var line: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0, -5)]
var pace := 1.25
var falls := 0
var _goal := 1
var _phase := 0.0
var _parts: Array[MeshInstance3D] = []
var _bodies: Array[RigidBody3D] = []
var _joints: Array[Joint3D] = []
var _from: Array[Transform3D] = []
var _clock := 0.0
var _still := 0.0
var _base := Transform3D.IDENTITY

static func make(points: Array[Vector3], clothes: Dictionary) -> Person:
	var p := Person.new()
	p.line = points
	p.pace = clothes.get("pace", 1.25)
	var skin: String = clothes.get("skin", "9a6544")
	var top: String = clothes.top
	var legs: String = clothes.legs
	var colours := [legs, top, skin, top, skin, top, skin, legs, legs if clothes.get("long", true) else skin, legs, legs if clothes.get("long", true) else skin]
	for i in P.size():
		var m := Style.add(p, _shape(i), colours[i])
		m.top_level = true
		p._parts.append(m)
	var hair := SphereMesh.new()
	hair.radius = 0.142; hair.height = 0.2; hair.radial_segments = 10; hair.rings = 4
	Style.add(p._parts[2], hair, clothes.get("hair", "1d1713"), Vector3(0, 0.09, 0.02))
	for s in [-1, 1]:
		var eye := SphereMesh.new()
		eye.radius = 0.026; eye.height = 0.052; eye.radial_segments = 6; eye.rings = 3
		Style.add(p._parts[2], eye, "ffffff", Vector3(0.05 * s, 0.03, -0.118))
		Style.add(p._parts[2], Style.block(Vector3(0.018, 0.022, 0.012)), "111111", Vector3(0.05 * s, 0.03, -0.144))
		Style.add(p._parts[8 if s < 0 else 10], Style.block(Vector3(0.1, 0.07, 0.24)), "3a2a20", Vector3(0, -0.21, -0.05))
	if clothes.has("skirt"): # the lower half of a saree or a churidar, hung on the pelvis
		var c := CylinderMesh.new()
		c.top_radius = 0.16; c.bottom_radius = 0.25; c.height = clothes.skirt; c.radial_segments = 10; c.rings = 1
		Style.add(p._parts[0], c, clothes.get("skirt_colour", top), Vector3(0, 0.06 - clothes.skirt / 2.0, 0))
	return p

static var _meshes := {}
static func _shape(i: int) -> Mesh:
	if not _meshes.has(SIZE[i]):
		var c := CapsuleMesh.new()
		c.radius = SIZE[i].x; c.height = SIZE[i].y; c.radial_segments = 10; c.rings = 2
		_meshes[SIZE[i]] = c
	return _meshes[SIZE[i]]

func _ready() -> void:
	add_to_group("people")
	_base = Transform3D(Basis(), line[0])
	_turn_to(line[1])
	_show(pose(_base, 0.0, 0.0))

func _turn_to(p: Vector3) -> void:
	var d := p - _base.origin
	d.y = 0
	if d.length() > 0.05: _base.basis = Basis.looking_at(d.normalized())

## Where the eleven parts are while walking. base: on the ground, looking along -z.
static func pose(base: Transform3D, phase: float, swing: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	out.resize(11)
	var bob := absf(sin(phase)) * 0.025 * swing
	var hip := base * Transform3D(Basis(), Vector3(0, 0.93 + bob, 0))
	out[0] = hip
	out[1] = hip * Transform3D(Basis(Vector3.RIGHT, -0.04 * swing), Vector3(0, 0.33, 0))
	out[2] = out[1] * Transform3D(Basis(), Vector3(0, 0.4, 0))
	for s in [-1, 1]:
		var a: float = sin(phase) * s * 0.55 * swing
		var arm: Transform3D = out[1] * Transform3D(Basis(Vector3.BACK, s * 0.12) * Basis(Vector3.RIGHT, a), Vector3(0.21 * s, 0.19, 0))
		var i := 3 if s < 0 else 5
		out[i] = arm * Transform3D(Basis(), Vector3(0, -0.13, 0))
		out[i + 1] = arm * Transform3D(Basis(), Vector3(0, -0.26, 0)) * Transform3D(Basis(Vector3.RIGHT, 0.25 + 0.2 * swing), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, -0.13, 0))
		var leg := hip * Transform3D(Basis(Vector3.RIGHT, -a * 0.95), Vector3(0.095 * s, -0.05, 0))
		var j := 7 if s < 0 else 9
		out[j] = leg * Transform3D(Basis(), Vector3(0, -0.21, 0))
		out[j + 1] = leg * Transform3D(Basis(), Vector3(0, -0.42, 0)) * Transform3D(Basis(Vector3.RIGHT, -maxf(0.0, cos(phase) * s) * 0.8 * swing), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, -0.21, 0))
	return out

func _show(t: Array[Transform3D]) -> void:
	for i in 11: _parts[i].global_transform = t[i]

func _physics_process(dt: float) -> void:
	_clock += dt
	match state:
		WALK: _walk(dt)
		FALL: _tumble(dt)
		RISE:
			var k := smoothstep(0.0, 1.0, _clock / 1.1)
			var to := pose(_base, 0.0, 0.0)
			for i in 11: to[i] = _from[i].interpolate_with(to[i], k)
			_show(to)
			if _clock > 1.1: state = WALK; _turn_to(line[_goal])

func _walk(dt: float) -> void:
	for v: Vehicle in get_tree().get_nodes_in_group("vehicles"):
		if absf(v.speed) > 1.2 and v.about_to_hit(_base.origin + Vector3(0, 0.6, 0)): fall(); return
	var to := line[_goal] - _base.origin
	to.y = 0
	if to.length() < 0.15: _goal = (_goal + 1) % line.size(); _turn_to(line[_goal]); return
	for v: Vehicle in get_tree().get_nodes_in_group("vehicles"): # waits for something that stands in the way
		if v.about_to_hit(_base.origin + to.normalized() * 0.5 + Vector3(0, 0.6, 0), 0.0): _show(pose(_base, 0.0, 0.0)); return
	_base.origin += to.normalized() * pace * dt
	_phase += pace * dt * 4.4
	_show(pose(_base, _phase, 1.0))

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
		b.global_transform = _parts[i].global_transform.orthonormalized()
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
			q.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, j[2][0]); q.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, j[2][1])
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
	for i in 11: _parts[i].global_transform = _bodies[i].global_transform
	_still = _still + dt if _bodies[0].linear_velocity.length() < 0.35 and _bodies[1].linear_velocity.length() < 0.35 else 0.0
	if (_still < 1.0 and _clock < 9.0) or _clock < 1.5: return
	var at := _bodies[0].global_position
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN * 60, Vehicle.LAYER_WORLD))
	var ahead := -_bodies[1].global_basis.y
	_from.clear()
	for p in _parts: _from.append(p.global_transform.orthonormalized())
	for q in _joints: q.queue_free()
	for b in _bodies: b.queue_free()
	_joints.clear(); _bodies.clear(); falling -= 1
	ahead.y = 0
	_base = Transform3D(Basis.looking_at(ahead.normalized()) if ahead.length() > 0.1 else Basis(), hit.position if not hit.is_empty() else line[0])
	state = RISE; _clock = 0.0

## for the checks
func parts() -> Array[RigidBody3D]: return _bodies
func where() -> Vector3: return _parts[0].global_position
