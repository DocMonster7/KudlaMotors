extends SceneTree
## Plays the whole test drive with pressed keys: walk, run, kerb, wall, get in, drive, get out, look round, be knocked over. godot --headless --fixed-fps 120 --path . --script res://tests/check_player.gd
var bad := 0
var m: Node
func _initialize() -> void: _run.call_deferred()
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)
func wait(s: float) -> void: for i in int(s * 120): await physics_frame
func hold(keys: Array, s: float) -> void:
	for k in keys: Input.action_press(k)
	await wait(s)
	for k in keys: Input.action_release(k)
func tap(key: Key) -> void:
	for down in [true, false]: var e := InputEventKey.new(); e.physical_keycode = key; e.pressed = down; Input.parse_input_event(e); await wait(0.05)
func stop(v: Vehicle) -> void:
	Input.action_press("back"); var t := 0.0
	while v.speed > 0.3 and t < 9: await physics_frame; t += 1 / 120.0
	Input.action_release("back"); await wait(0.3)
func feet() -> Vector3: return m.player._base.origin

func _run() -> void:
	m = load("res://main.tscn").instantiate()
	root.add_child(m)
	await wait(1)
	var p: Player = m.player
	print("Player")
	ok(m.me == null and p.visible and absf(feet().y) < 0.02, "starts on foot, on the ground")
	var a := feet(); await hold(["gas"], 2.0); var w := feet().distance_to(a)
	ok(feet().z < a.z and w > 3.0 and w < 4.2, "walks ahead %.1f m in 2 s" % w)
	await wait(0.5); a = feet(); await wait(0.5); ok(feet().distance_to(a) < 0.01, "stands still when no key is held")
	await hold(["gas", "run"], 2.0); w = feet().distance_to(a); ok(w > 7.5, "runs %.1f m in 2 s" % w)
	await wait(0.5); m.cam.yaw = PI / 2; a = feet(); await hold(["gas"], 1.0); ok(feet().x < a.x - 1.2 and absf(feet().z - a.z) < 0.4, "walks where the camera looks")
	# the kerb and a house
	p.put(Vector3(3.5, 0, -14)); m.cam.yaw = -PI / 2; await hold(["gas"], 1.5); ok(absf(feet().y - 0.15) < 0.02, "steps on the footpath: %.2f m" % feet().y)
	p.put(Vector3(0, 0, -137)); m.cam.yaw = 0; await hold(["gas", "run"], 2.0); ok(feet().z > -139.8 and feet().z < -139.2, "a wall stops them at %.2f m" % feet().z)
	p.put(Vector3(-30, 0, 60)); m.cam.yaw = 0; await hold(["gas"], 8.0); ok(feet().y > 1.2, "walks up the steep hill: height %.2f m" % feet().y)
	# in and out of every vehicle
	for id in m.FLEET:
		var v: Vehicle = m.cars[id]
		p.put(v.beside()[1] - v.global_basis.x * 0.3); await wait(0.3)
		ok(p.near() == v, "%s: stands beside it" % v.spec.name)
		await tap(KEY_E); ok(m.me == v and v.driven and m.cam.who == v and p.visible == v.spec.has("seat"), "gets in")
		a = v.global_position; await hold(["gas"], 4.0); ok(v.global_position.distance_to(a) > 4 and v.speed > 1.6, "drives off, %.0f km/h" % (v.speed * 3.6))
		await tap(KEY_E); ok(m.me == v, "stays in while it moves")
		await stop(v)
		await tap(KEY_E); ok(m.me == null and p.visible and m.cam.who == p and v.handbrake and not v.driven, "gets out")
		var g := v.gap(feet()); ok(g > 0.25 and g < 1.0 and v.to_local(feet()).x > 0, "stands on the driver's side, %.2f m from it" % g)
		a = v.global_position; await wait(1.5); ok(v.global_position.distance_to(a) < 0.15, "it stays where it was left")
	# walls on the right: out on the other side
	var c: Vehicle = m.cars.car; m.get_in(c); c.put(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 0.05, -138.75))); await wait(1); await tap(KEY_E)
	ok(m.me == null and feet().z > -139.7 and c.gap(feet()) > 0.2, "a wall at the door: steps out where there is room")
	# the camera
	m.take("car"); await wait(0.5); var y: float = m.cam.yaw
	m.cam.turn(Vector2(1.0, 0.2)); await wait(1.5); ok(absf(angle_difference(m.cam.yaw, y)) > 0.95, "the camera stays where you turn it")
	c.put(Transform3D(Basis(), Vector3(-2.2, 0.05, 140))); await hold(["gas"], 6.0); ok(absf(m.cam.yaw) < 0.15, "goes back behind the car while driving")
	await hold(["look_left"], 0.5); ok(absf(m.cam.yaw) > 0.8, "turns with the arrow keys")
	var z: float = m.cam.zoom; var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_WHEEL_DOWN; e.pressed = true; Input.parse_input_event(e); await wait(0.1); ok(m.cam.zoom > z, "the wheel moves it away")
	# knocked over, and in control again
	await stop(c); m.get_out(); await wait(0.2); ok(m.me == null, "out again")
	p.put(Vector3(-2.2, 0, 60)); c.put(Transform3D(Basis(), Vector3(-2.2, 0.05, 75))); c.handbrake = false; await wait(0.3); c.linear_velocity = Vector3(0, 0, -8); await wait(2.5)
	ok(p.falls == 1, "falls when a car hits them")
	var n := 0.0
	while p.state != Person.WALK and n < 14: await physics_frame; n += 1 / 120.0
	c.put(Transform3D(Basis(), Vector3(30, 0.05, 30)))
	a = feet(); await hold(["gas"], 1.5); ok(p.state == Person.WALK and feet().distance_to(a) > 1.5, "gets up and walks again")
	print("PLAYER failed ", bad)
	quit(bad)
