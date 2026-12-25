extends SceneTree
## Drives every vehicle without a picture and says what it can do. godot --headless --fixed-fps 120 --path . --script res://tests/check_drive.gd -- auto
const OUT := {}
var bad := 0
var v: Vehicle
var world: Node3D
var worst_tilt := 0.0

func _initialize() -> void: _run.call_deferred()

func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)

func wait(seconds: float) -> void:
	for i in int(seconds * 120):
		await physics_frame
		worst_tilt = maxf(worst_tilt, rad_to_deg(v.global_basis.y.angle_to(Vector3.UP)))

func reset(at: Vector3, turn := 0.0) -> void:
	v.gas = 0; v.turn = 0; v.handbrake = false
	v.put(Transform3D(Basis(Vector3.UP, turn), at)); await wait(1.5); worst_tilt = 0.0

func until(test: Callable, most: float) -> float:
	var t := 0.0
	while t < most and not test.call(): await physics_frame; t += 1 / 120.0; worst_tilt = maxf(worst_tilt, rad_to_deg(v.global_basis.y.angle_to(Vector3.UP)))
	return t

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var id: String = a[0] if a.size() else "auto"
	world = Track.new()
	root.add_child(world)
	v = Vehicle.make(id)
	root.add_child(v)
	print(v.spec.name)
	await reset(Vector3(-2.2, 0.05, 140)); await wait(2)
	ok(v.global_position.y > -0.06 and v.global_position.y < 0.06, "stands at its height: %.3f m" % v.global_position.y)
	ok(v.linear_velocity.length() < 0.03 and v.wheels.all(func(w): return w.on), "stands still on all %d wheels" % v.wheels.size())
	var carried := 0.0
	for w in v.wheels: carried += w.load
	ok(absf(carried / (v.mass * 9.81) - 1) < 0.03, "the wheels carry its weight: %.0f %%" % (100 * carried / (v.mass * 9.81)))
	# pulling away and stopping
	v.gas = 1
	var t30 := await until(func(): return v.speed > 30 / 3.6, 30)
	await until(func(): return v.speed > 40 / 3.6, 30)
	ok(t30 < 25, "0 to 30 km/h in %.1f s" % t30)
	var p := v.global_position
	var v0 := v.speed
	v.gas = -1; await until(func(): return v.speed < 0.45, 12)
	var way := v.global_position.distance_to(p)
	ok(way < v0 * v0 / 2 / v.spec.braking_mps2 * 1.5 + 1, "from %.0f km/h it stops in %.1f m" % [v0 * 3.6, way])
	ok(absf(v.global_position.x + 2.2) < 0.4, "keeps straight: %.2f m to the side" % absf(v.global_position.x + 2.2))
	# the smallest circle, slowly
	await reset(Vector3(-60, 0.05, 100)); v.turn = 1; v.gas = 0.35
	await until(func(): return v.speed > 2.2, 8); v.gas = 0.12; await wait(2)
	var lo := Vector3.INF; var hi := -Vector3.INF
	for i in 120 * 25:
		await physics_frame
		v.gas = 0.4 if v.speed < 2.4 else 0.0
		lo = lo.min(v.global_position); hi = hi.max(v.global_position)
	ok(hi.x - lo.x < (12.0 if absf(v.wheels[0].at.z - v.wheels[-1].at.z) < 3.2 else 24.0) and hi.x - lo.x > 3, "turning circle %.1f m" % (hi.x - lo.x))
	# full lock at town speed and a quick left-right
	await reset(Vector3(-60, 0.05, 150)); v.gas = 1; await until(func(): return v.speed > 36 / 3.6, 30)
	v.turn = 1; await wait(1.4); v.turn = -1; await wait(1.6); v.turn = 0; v.gas = 0; await wait(1.5)
	ok(worst_tilt < 25, "quick right and left at 36 km/h: leans %.0f degrees, stays up" % worst_tilt)
	# the three round humps at 25 km/h
	await reset(Vector3(-2.2, 0.05, 40)); var over := func(): v.gas = 1.0 if v.speed < 25 / 3.6 else 0.0; return v.global_position.z < -72
	await until(over, 40)
	ok(v.global_position.z < -71 and worst_tilt < 20, "three humps at 25 km/h: tips %.0f degrees" % worst_tilt)
	# hills
	await reset(Vector3(-16, 0.05, 98)); v.gas = 1
	await until(func(): return v.global_position.y > 3.4, 45)
	ok(v.global_position.y > 3.3, "climbs 9 in 100 (slowest gear %d, %.0f km/h at the top)" % [v.gear + 1, v.speed * 3.6])
	await reset(Vector3(-30, 1.9, 46.3)); v.handbrake = true; p = v.global_position; await wait(2) # it rolls back when the handbrake is pulled
	var slid := v.global_position.distance_to(p); p = v.global_position; await wait(10)
	ok(slid < 1.5 and v.global_position.distance_to(p) < 0.03, "handbrake on 18 in 100: stops it within %.2f m, then creeps %.3f m in 10 s" % [slid, v.global_position.distance_to(p)])
	v.handbrake = false; v.gas = 1; await until(func(): return v.global_position.y > 4.1, 30)
	print("  info climbs 18 in 100 from a stand: ", "yes" if v.global_position.y > 4.0 else "no, reaches %.1f of 4.3 m" % v.global_position.y)
	# into the wall
	await reset(Vector3(-2.2, 0.05, -100)); v.gas = 1; await wait(12)
	ok(v.global_position.z > -140 and v.global_position.y < 1.0 and v.linear_velocity.length() < 3, "the wall holds")
	print("DRIVE ", id, " failed ", bad)
	quit(bad)
