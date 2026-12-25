class_name Chase
extends Camera3D
## Follows a vehicle from behind, a little late, and never goes through a wall.
var who: Vehicle
var above := false
var _back := Vector3.BACK

func _init() -> void:
	fov = 62; far = 700; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func jump() -> void: _back = who.global_basis.z; _place(1.0)
func _process(dt: float) -> void: if who: _place(1.0 - exp(-dt * 5.0))

func _place(k: float) -> void:
	var t := who.get_global_transform_interpolated()
	var want := t.basis.z
	if who.linear_velocity.length() > 4 and who.speed > 0: want = (want * 0.6 - who.linear_velocity.normalized() * 0.4)
	want.y = 0
	_back = _back.slerp(want.normalized(), k).normalized() if _back.angle_to(want) < 3.1 else want.normalized()
	var look := t.origin + Vector3(0, who.spec.camera[1] * 0.55, 0)
	if above: global_position = t.origin + Vector3(0, 26, 0.1); look_at(t.origin, -t.basis.z.slide(Vector3.UP).normalized()); return
	var to: Vector3 = t.origin + _back * who.spec.camera[0] + Vector3(0, who.spec.camera[1], 0)
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(look, to, Vehicle.LAYER_WORLD))
	global_position = to if h.is_empty() else h.position + h.normal * 0.2
	look_at(look)
	fov = lerpf(fov, 62 + clampf(absf(who.speed) - 6, 0, 22) * 0.7, k)
