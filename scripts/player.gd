class_name Player
extends Person
## The person you play: walks and runs where you point, gets in and out of vehicles, and falls like everybody else.
const WALKS := 1.9
const RUNS := 4.8
var go := Vector3.ZERO ## where to, over the ground; length 0 to 1
var run := false
var vehicle: Vehicle ## what they sit in, or nothing
var away := false ## follows somebody else with their eyes, see scripts/follow.gd: nobody sees them, nothing stops them
var _v := Vector3.ZERO
var _drop := 0.0
var _before := Transform3D.IDENTITY
var _body := CharacterBody3D.new()

static func enter(at: Vector3, number: int) -> Player:
	var p := Player.new()
	var line_: Array[Vector3] = [at, at + Vector3.FORWARD]
	Person.make(line_, number, p)
	return p

func _ready() -> void:
	super()
	Person.player = self
	_before = _base
	# from the knee up: what is lower (a kerb, a hump) is stepped on, not walked into
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.26; s.height = 1.2
	c.shape = s; c.position.y = 1.02
	_body.add_child(c)
	_body.top_level = true
	_body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_body.collision_layer = 0; _body.collision_mask = Vehicle.LAYER_WORLD | Vehicle.LAYER_VEHICLE | Vehicle.LAYER_LOOSE
	add_child(_body)

func _turn_to(_p: Vector3) -> void: pass # you turn them yourself

func put(at: Vector3) -> void: _base.origin = at; _before = _base; _v = Vector3.ZERO; _drop = 0.0

func _walk(dt: float) -> void:
	if away: return
	_before = _base
	if vehicle: return
	for v: Vehicle in get_tree().get_nodes_in_group("vehicles"):
		if absf(v.speed) > 1.2 and v.visible and v.about_to_hit(_base.origin + Vector3(0, 0.6, 0)): pace = _v.length(); _v = Vector3.ZERO; fall(); return
	_v = _v.move_toward(go.limit_length() * (RUNS if run else WALKS), 16.0 * dt)
	_body.global_position = _base.origin
	_body.velocity = _v
	_body.move_and_slide()
	for i in _body.get_slide_collision_count(): # crates give way a little
		var h := _body.get_slide_collision(i)
		if h.get_collider() is RigidBody3D and not h.get_collider() is Vehicle: h.get_collider().apply_impulse(-h.get_normal().slide(Vector3.UP) * 60.0 * dt, h.get_position() - h.get_collider().global_position)
	var at := _body.global_position
	for p: Person in get_tree().get_nodes_in_group("people"): # and people are not walked through
		var away := at - p.where()
		away.y = 0
		if p != self and away.length() < 0.5 and away.length() > 0.01 and p.state != FALL: at += away.normalized() * (0.5 - away.length()) * 0.3
	at.y = _base.origin.y
	var way := at - _base.origin
	_v = _v.limit_length(way.length() / dt + 0.3) # stopped by a wall: the legs stop too
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.7, 0), at + Vector3(0, -60, 0), Vehicle.LAYER_WORLD))
	if not hit.is_empty():
		if at.y - hit.position.y < 0.3: at.y = lerpf(at.y, hit.position.y, 1.0 - exp(-dt * 20.0)); _drop = 0.0
		else: _drop += 9.81 * dt; at.y = maxf(hit.position.y, at.y - _drop * dt)
	_base.origin = at
	if _v.length() > 0.25: _base.basis = Basis(_base.basis.get_rotation_quaternion().slerp(Basis.looking_at(_v.normalized()).get_rotation_quaternion(), 1.0 - exp(-dt * 12.0)))
	var was := _phase
	_phase += _v.length() * dt / lerpf(MOVES.walk.way, MOVES.run.way, _running())
	if floori(was * 2.0) != floori(_phase * 2.0): _step()

func _step() -> void:
	if not has_node("feet"): var a := AudioStreamPlayer.new(); a.name = "feet"; a.volume_db = -20.0; add_child(a)
	$feet.stream = load("res://sounds/step-%d.ogg" % (randi() % 3)); $feet.pitch_scale = randf_range(0.9, 1.1); $feet.play()

func _running() -> float: return smoothstep(2.0, 3.4, _v.length())

func _process(_dt: float) -> void:
	if state != WALK: return
	if vehicle:
		if visible:
			var t_ := pose(Transform3D.IDENTITY, "drive", _clock / MOVES.drive.seconds); var g := grips_of(vehicle.spec); if g != Vector3.ZERO: hold(t_, g)
			var on := vehicle.seat(); for i in t_.size(): t_[i] = on * t_[i]
			_show(t_)
		return
	var b := seen()
	var t := pose(b, "stand", _clock / MOVES.stand.seconds)
	var k := clampf(_v.length() / 0.9, 0.0, 1.0)
	if k > 0:
		var w := pose(b, "walk", _phase)
		var r := pose(b, "run", _phase)
		for i in t.size(): t[i] = t[i].interpolate_with(w[i].interpolate_with(r[i], _running()), k)
	_show(t)

## Where they stand in this picture, between two steps of the physics.
func seen() -> Transform3D:
	if state == WALK: return _before.interpolate_with(_base, Engine.get_physics_interpolation_fraction())
	return Transform3D(_base.basis, _now[0].origin - Vector3(0, 0.5, 0))

## The nearest vehicle one can get into from here, or nothing.
func near() -> Vehicle:
	var best: Vehicle = null
	if vehicle or state != WALK: return best
	for v: Vehicle in get_tree().get_nodes_in_group("vehicles"):
		if v.gap(_base.origin) < (best.gap(_base.origin) if best else 1.3) and absf(v.global_position.y - _base.origin.y) < 1.5 and v.linear_velocity.length() < 1.5 and absf(v.speed) < 1.5 and v.visible: best = v
	return best

func get_in(v: Vehicle) -> void:
	if vehicle: _leave()
	if state != WALK: return
	vehicle = v; v.driven = true; v.handbrake = false
	_v = Vector3.ZERO
	visible = v.spec.has("seat") # in an open one; in a car they sit behind the windows
	if v.spec.has("cabin") or v.spec.has("deck"): var m: MeshInstance3D = _skeleton.get_child(0); _sitters[YOU] = [m.mesh, m.skin, size]; v.ridden_by(YOU)

func _leave() -> void:
	if vehicle.spec.has("cabin") or vehicle.spec.has("deck"): vehicle.ridden_by(-1)
	vehicle.gas = 0.0; vehicle.turn = 0.0; vehicle.handbrake = true; vehicle.driven = false; vehicle.lit(false, false); vehicle = null; visible = true

## Steps out beside the vehicle where there is room. Not while it moves.
func get_out() -> bool:
	if not vehicle or vehicle.linear_velocity.length() > 1.5: return false
	var space := get_world_3d().direct_space_state
	for p in vehicle.beside():
		var from := Vector3(p.x, vehicle.global_position.y + 1.2, p.z)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.0, Vehicle.LAYER_WORLD))
		if hit.is_empty(): continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = _body.get_child(0).shape
		q.transform = Transform3D(Basis(), hit.position + Vector3(0, 1.1, 0))
		q.collision_mask = _body.collision_mask
		if not space.intersect_shape(q, 1).is_empty(): continue
		var wall := PhysicsRayQueryParameters3D.create(vehicle.global_position + Vector3(0, 1.2, 0), from, Vehicle.LAYER_WORLD) # not through a wall
		if not space.intersect_ray(wall).is_empty(): continue
		var ahead := (-vehicle.global_basis.z).slide(Vector3.UP)
		_leave()
		if ahead.length() > 0.1: _base.basis = Basis.looking_at(ahead.normalized())
		put(hit.position)
		return true
	return false
