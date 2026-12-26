extends SceneTree
## The city as a player meets it: ground, houses, driving over long ways, taking a car out of the traffic, two-wheelers, build mode, info display, clock.
## godot --headless --fixed-fps 120 --path . --script res://tests/check_city.gd
var bad := 0
var m: Node
var _div := []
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
func on_divider(c: City, p: Vector3) -> bool:
	if _div.is_empty(): for d: Dictionary in c._in.values(): _div.append_array(d.get("dividers", []))
	for q: Array in _div: for i in range(0, q[3].size() - 2, 2):
		if Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(q[3][i], -q[3][i + 1]), Vector2(q[3][i + 2], -q[3][i + 3])).distance_to(Vector2(p.x, p.z)) < q[0] / 2 + 0.1: return true
	return false
func feet() -> Vector3: return m.player._base.origin
func _run() -> void:
	m = load("res://main.tscn").instantiate(); root.add_child(m); m.builder.file = "user://check-built.json"
	for c in m.builder._built.keys(): m.builder.demolish(c)
	await wait(1.5)
	print("City")
	var c: City = m.city
	ok(absf(feet().y - c.height(feet().x, feet().z)) < 0.25, "starts on the ground")
	ok(m.FLEET.all(func(id: String) -> bool: var v: Vehicle = m.cars[id]; return absf(v.global_position.y - c.height(v.global_position.x, v.global_position.z)) < 0.25), "%d vehicles are parked on the street" % m.FLEET.size())
	var r := RandomNumberGenerator.new(); r.seed = 5; var worst := 0.0; var n := 0; var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	for i in 60: # solid ground and drawn ground are the same, in ten far places
		if i % 6 == 0: var l: Traffic.Path = m.traffic.lanes[r.randi() % m.traffic.lanes.size()]; var q := l.p[l.p.size() / 2]; m.player.put(Vector3(q.x, 0, q.y)); c.fetch(Vector3(q.x, 0, q.y)); m.player.put(c.on_ground(q.x, q.y)); await wait(0.1)
		var f := feet() + Vector3(r.randf_range(-3, 3), 0, r.randf_range(-3, 3)); var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(f + Vector3(0, 2.5, 0), f - Vector3(0, 4, 0), Vehicle.LAYER_WORLD))
		if hit and on_divider(c, hit.position): n += 1; continue # its top is not the ground
		if hit: n += 1; worst = maxf(worst, absf(hit.position.y - c.height(hit.position.x, hit.position.z)) if hit.normal.y > 0.7 and hit.position.y < c.height(f.x, f.z) + 0.4 else 0.0)
	ok(n == 60 and worst < 0.35, "ground is solid at %d of 60 spots, at most %.2f m off" % [n, worst])
	# vehicles that come new into the traffic must not touch anybody on their way to their place
	var coach: Vehicle = m.cars["bus"]; m.player.put(m.start); c.fetch(m.start); await wait(0.3); coach.freeze = false; coach.put(Transform3D(Basis.IDENTITY, c.on_ground(0.3, 0.7) + Vector3(0, 0.1, 0))); await wait(0.5); var kick := 0.0
	for i in 12:
		if i < 6: m.traffic._pool.clear() # half of them newly built, half of them used again
		var many: int = m.traffic.cars.size(); m.traffic._drop(m.traffic.cars[-1]); m.traffic._was_at = Vector2(1e9, 1e9); for q in 40: if m.traffic.cars.size() < many: m.traffic._spawn(false)
		for q in 5: await physics_frame; kick = maxf(kick, coach.linear_velocity.length())
	ok(kick < 1.0, "nobody is hit by a vehicle that is only being built (%.1f m/s)" % kick); coach.put(m.home(m.FLEET.find("bus"))); coach.handbrake = true
	# long drives, by itself
	for id in ["car", "bike", "scooter", "bus"]:
		for k: Traffic.Car in m.traffic.cars.duplicate(): if k.v.global_position.distance_to(m.start) < 70: m.traffic._drop(k) # no queue left over from the drive before
		m.player.put(m.start); c.fetch(m.start); m.me = null; m.args["drive"] = true; m._lane = -1; await wait(0.2); m._bring(m.cars[id]); m.take(id); var v: Vehicle = m.me; var way := 0.0; var was := v.global_position; var low := 0.0; var fell := 0; var fast := 0.0
		for i in 140: await wait(0.25); way += v.global_position.distance_to(was); was = v.global_position; low = maxf(low, absf(was.y - c.height(was.x, was.z))); fell += int(v.global_basis.y.y < 0.5); fast = maxf(fast, v.speed)
		ok(way > 60 and low < 0.6 and fell == 0, "%s: %.0f m in 35 s through the city, up to %.0f km/h, %d bangs" % [v.spec.name, way, fast * 3.6, v.crashes])
		m.args.erase("drive"); v.gas = 0; v.linear_velocity = Vector3.ZERO; v.angular_velocity = Vector3.ZERO; await hold(["hand"], 1.0); v.linear_velocity = Vector3.ZERO; m.get_out(); await wait(0.2)
		ok(m.me == null and m.player.visible, "gets out of it again"); v.put(m.home(m.FLEET.find(id))); v.handbrake = true
	# one of the traffic
	for i in 80: if not m.traffic.cars.any(func(k: Traffic.Car) -> bool: return k.near and k.state == Traffic.DRIVE): await wait(0.25) # until one comes by
	print("       %d vehicles on the road, %d belong here" % [m.traffic.here, m.traffic.goal]); ok(m.traffic.here >= m.traffic.goal * 0.8, "as many vehicles as belong here")
	if not m.traffic.cars.any(func(k: Traffic.Car) -> bool: return k.near and k.state == Traffic.DRIVE): # a quiet street: go to where one drives
		var some: Array = m.traffic.cars.filter(func(k: Traffic.Car) -> bool: return k.state == Traffic.DRIVE); ok(not some.is_empty(), "somebody drives here")
		if some: var q: Vector3 = some[0].v.global_position; m.player.move_to(c.on_ground(q.x + 6, q.z)); await wait(0.3)
	var l: Array = m.traffic.cars.filter(func(k: Traffic.Car) -> bool: return k.near and k.state == Traffic.DRIVE); var every: Array = m.traffic.cars.map(func(k: Traffic.Car) -> Vehicle: return k.v) + m.cars.values()
	var free := func(v: Vehicle) -> float: # metres of free road ahead: one in the middle of a queue cannot drive off, whoever sits in it
		var f := 60.0
		for o: Vehicle in every: var d := v.to_local(o.global_position); if o != v and d.z < 0 and absf(d.x) < 3.0: f = minf(f, -d.z)
		return f
	l.sort_custom(func(a: Traffic.Car, b: Traffic.Car) -> bool: return free.call(a.v) > free.call(b.v)); var t: Traffic.Car = l[0]; var tv := t.v
	m.get_in(tv); ok(m.me == tv and not tv.towed and tv.driven and not m.traffic.cars.any(func(k: Traffic.Car) -> bool: return k.v == tv), "takes over a %s from the traffic" % tv.spec.name)
	var a := tv.global_position; await hold(["gas"], 3.0); ok(tv.global_position.distance_to(a) > 2.0, "and drives it"); await hold(["back"], 1.0); tv.linear_velocity = Vector3.ZERO; await wait(0.1); m.get_out()
	# build mode
	await tap(KEY_B); var b: Builder = m.builder; ok(b.on, "B opens build mode"); var at := b.cell(feet()) + Vector2i(3, 0); var first := at
	var over := func(c: Vector2i) -> Dictionary: var q := b._place(c); return space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3(0, 40, 0), q - Vector3(0, 2, 0), Vehicle.LAYER_WORLD))
	for k in 80: # the taxi stops anywhere: take a cell where nothing stands yet
		var spot := first + Vector2i(k % 9, k / 9); var o: Dictionary = over.call(spot)
		if not o or absf(o.position.y - b._place(spot).y) < 0.6: at = spot; break
	if at != first: print("       cell %s is taken, builds at %s" % [first, at])
	b.build(at, 0, 1); await wait(0.2); var p := b._place(at); var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 40, 0), p - Vector3(0, 2, 0), Vehicle.LAYER_WORLD))
	if not hit or hit.collider.get_parent() != b: print("       count %d, cell %s, ray meets %s" % [b.count(), at, hit.collider.get_path() if hit else "nothing"])
	ok(b.count() == 1 and hit and hit.collider.get_parent() == b, "a house is built and solid"); b.save_all(); b.demolish(at); ok(b.count() == 0, "taken away"); b.load_all(); ok(b.count() == 1, "and comes back from the file")
	for i in b.pieces().size(): b.build(at + Vector2i(i % 6, i / 6 + 20), i, i % 4)
	ok(b.count() == b.pieces().size() + 1, "all %d pieces can be built" % b.pieces().size()); await tap(KEY_B); ok(not b.on and m.cam.current, "B closes it"); DirAccess.remove_absolute(ProjectSettings.globalize_path(b.file))
	await tap(KEY_F3); await wait(0.4); ok(m.info.visible and m.info._text.text.contains("1% low"), "F3 shows the numbers"); await tap(KEY_F3); ok(not m.info.visible, "and hides them")
	var h: String = m.day.clock(); await tap(KEY_N); ok(m.day.clock() != h, "N: %s becomes %s" % [h, m.day.clock()])
	for i in 11: m.day.on_hour()
	await wait(0.6); ok(m.day.night > 0.9, "at %s it is night" % m.day.clock())
	print("CITY failed ", bad)
	quit(bad)
