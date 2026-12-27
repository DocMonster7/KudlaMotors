class_name Chase
extends Camera3D
## Looks at a vehicle or at the player from behind. You turn it with the mouse, the arrow keys or the right stick; the wheel brings it nearer.
## While you drive and leave it alone for two seconds, it goes back behind the vehicle. It never goes through a wall.
var who: Node3D ## a Vehicle or a Player
var above := false
var yaw := 0.0
var pitch := 0.2
var zoom := 1.0
var beside := false ## looks into the vehicle from its right side, going slowly from the front to the back (scripts/watch.gd)
var _own := false ## you have turned it yourself
var _idle := 0.0

func _init() -> void:
	fov = 62; far = 1100; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; process_priority = 10

func jump() -> void: # to a new vehicle or person: straight behind
	_own = false; pitch = _usual()
	var b := who.global_basis.z if who is Vehicle else (who as Player).seen().basis.z
	yaw = atan2(b.x, b.z); _place(1.0)

## By so many radians, right and down.
func turn(by: Vector2) -> void: yaw = wrapf(yaw - by.x, -PI, PI); pitch = clampf(pitch + by.y, -0.35, 1.35); _own = true; _idle = 0.0

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: turn(e.screen_relative * 0.003 * Settings.now.mouse / 100.0 * Vector2(1, -1 if Settings.now.upside else 1))
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom = maxf(0.5, zoom * 0.9)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom = minf(2.5, zoom / 0.9)

func _usual() -> float: return atan(0.45 * who.spec.camera[1] / who.spec.camera[0]) if who is Vehicle else 0.16

func _process(dt: float) -> void:
	if not who: return
	var s := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if s != Vector2.ZERO: turn(s * dt * Vector2(2.4, 1.5))
	_idle += dt
	if who is Vehicle and _own and not beside and _idle > 2.0 and absf(who.speed) > 2.0: _own = false
	if who is Player and who.away and _own and _idle > 4.0: _own = false
	if who is Player and who.away and not _own: var b: Vector3 = who._base.basis.z; yaw = lerp_angle(yaw, atan2(b.x, b.z), 1.0 - exp(-dt * 1.5)) # goes with the one who is followed
	if beside and who is Vehicle and not (_own and _idle < 4.0): _own = true; _idle = 9.0; var b: Vector3 = who.global_basis.z; yaw = atan2(b.x, b.z) + deg_to_rad(95.0 + 38.0 * cos(Time.get_ticks_msec() / 2600.0)); pitch = 0.13; zoom = 0.62
	_place(1.0 - exp(-dt * 5.0))

var _near := 0.0
## Somebody stands where the camera would be: then it looks from higher up. 1: a bus or lorry, from above and close by. 0.4: something low.
func _behind(v: Vehicle, a: Vector3, b: Vector3) -> float:
	var out := 0.0
	for o: Vehicle in get_tree().get_nodes_in_group("vehicles"):
		if o == v or o.global_position.distance_squared_to(a) > 400: continue
		var h := o.half(); h.y = maxf(h.y, 1.75); var t := o.global_transform.affine_inverse(); if AABB(Vector3(-h.x, 0, -h.z), Vector3(h.x * 2, h.y, h.z * 2)).grow(0.3).intersects_segment(t * a, t * b): out = maxf(out, 1.0 if h.y >= 1.9 else 0.4)
	return out
## Never inside a vehicle: then it stays just in front of it.
func _outside(v: Vehicle, look: Vector3, back: Vector3, far_off: float) -> float:
	for o: Vehicle in get_tree().get_nodes_in_group("vehicles"):
		if o == v or o.global_position.distance_squared_to(look) > 400: continue
		var h := o.half(); var t := o.global_transform.affine_inverse(); var box := AABB(Vector3(-h.x, 0, -h.z), Vector3(h.x * 2, h.y * 2 + 0.2, h.z * 2)).grow(0.25)
		if not box.has_point(t * (look + back * far_off)): continue
		var hit: Variant = box.intersects_segment(t * look, t * (look + back * far_off))
		if hit != null: far_off = maxf(1.2, (t * look).distance_to(hit) - 0.05)
	return far_off
func _place(k: float) -> void:
	var v := who as Vehicle
	var t := v.get_global_transform_interpolated() if v else (who as Player).seen()
	if above:
		var at := Vector3(sin(yaw), 0, cos(yaw))
		global_position = t.origin + Vector3(0, 26 * zoom, 0); look_at(t.origin, -at); 
		if v and not _own: yaw = lerp_angle(yaw, atan2(t.basis.z.x, t.basis.z.z), k)
		return
	var look := t.origin + Vector3(0, 1.45, 0)
	var far_off := 3.4 * zoom
	if v:
		look = t.origin + Vector3(0, v.spec.camera[1] * 0.55, 0)
		far_off = Vector2(v.spec.camera[0], 0.45 * v.spec.camera[1]).length() * zoom
		if not _own:
			var want := t.basis.z
			if v.linear_velocity.length() > 4 and v.speed > 0: want = want * 0.6 - v.linear_velocity.normalized() * 0.4
			yaw = lerp_angle(yaw, atan2(want.x, want.z), k); pitch = lerpf(pitch, _usual(), k)
	_near = lerpf(_near, _behind(v, look, look + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * (far_off + 0.6)) if v else 0.0, 1.0 if k >= 1.0 else minf(1.0, k * 1.6))
	var pitch := lerpf(pitch, maxf(pitch, 0.95), _near); far_off = lerpf(far_off, minf(far_off, 3.9 + (v.half().z - 1.8 if v else 0.0)), _near)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(look, look + back * (far_off + 0.3), Vehicle.LAYER_WORLD))
	if not h.is_empty(): far_off = maxf(0.4, look.distance_to(h.position) - 0.3)
	if v: far_off = _outside(v, look, back, far_off)
	global_position = look + back * far_off
	look_at(look)
	fov = lerpf(fov, Settings.now.view + (clampf(absf(v.speed) - 6, 0, 22) * 0.7 if v else 0.0), k)
