extends SceneTree
## Stops and goes on at random places, days and hours, on foot and at the wheel: is the city as it was? With a picture before and after of each if there is a window.
## godot --path . --script res://tests/audit_memory.gd -- --memory=user://audit-city.cfg --seed=1 --count=120 --out=build/memory
var m: Node
func _initialize() -> void: _run.call_deferred()
func begin() -> void:
	if m: m.free()
	m = load("res://main.tscn").instantiate(); root.add_child(m)
func shot(to: String) -> void: if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw; root.get_texture().get_image().save_jpg(to, 0.8)
func look() -> Dictionary:
	var t: Traffic = m.traffic; var own := {}
	for v: Vehicle in get_nodes_in_group("vehicles"): if not v.towed and not t.of(v): own[v.line] = v.global_position
	var cars := {}; for c in t.cars: cars[c.v.line] = [c.v.global_position, c.next, c.run, c.dwell > 0]
	return { "flow_hour": t.flow.hour, "day": m.day.date(t.flow) + " " + m.day.clock(), "n": t.flow.n.duplicate(), "own": own, "cars": cars, "folk": m.crowd.keep(), "lights": str(t.signals.keep()), "me": m.me.line if m.me else -1, "at": m.me.global_position if m.me else m.player._base.origin }
func _run() -> void:
	var a := {}; for q in OS.get_cmdline_user_args(): var k := q.trim_prefix("--").split("="); a[k[0]] = k[1] if k.size() > 1 else "1"
	var out: String = "res://" + a.get("out", "build/memory"); DirAccess.make_dir_recursive_absolute(out); var file: String = a.memory; var r := RandomNumberGenerator.new(); r.seed = int(a.get("seed", 1)); var bad := 0; var sum := { "cars": 0, "folk": 0, "buses": 0, "halts": 0, "slowest": 0.0, "load": 0 }
	if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	begin(); for i in 10: await process_frame
	for s in int(a.get("count", 120)):
		var t: Traffic = m.traffic; var i := r.randi() % t.lanes.size(); while t.info[i][9] or t.lanes[i].long < 15 or (s % 2 == 0 and t.info[i][2] > 1): i = r.randi() % t.lanes.size()
		var d := Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_datetime_string("2025-01-01")) + r.randi() % 365 * 86400); m.day.sky.tod.year = d.year; m.day.sky.tod.month = d.month; m.day.sky.tod.day = d.day; m.day.sky.current_time = r.randf_range(0.0, 23.9)
		var p := t.lanes[i]; var q := t._point(p, p.long / 2); var w := (t._point(p, p.long / 2 + 1) - q).normalized(); var at: Vector3 = m.city.on_ground(q.x, q.y); m.city.fetch(at)
		if m.me: m.me.linear_velocity = Vector3.ZERO; m.player._leave(); m.me = null
		m.player.put(at + Vector3(w.y, 0, -w.x) * 2.5 + Vector3(0, 0.3, 0)); m.cam.who = m.player
		while t.cars: t._drop(t.cars[0])
		while m.crowd.all: m.crowd._gone(m.crowd.all[0])
		for k in 3: await process_frame # or it takes the vehicle where it was before
		if s % 3: m.take(m.fleet[r.randi() % m.fleet.size()]) # two of three times at the wheel
		m.cam.jump(); await process_frame; t.flow.start(t.now); t.fill(); m.crowd.fit()
		for k in 240: await process_frame
		if s % 3 == 1 and m.me: m.get_out() # and one of them left it there
		for k in 20: await process_frame
		await shot("%s/%03d-a.jpg" % [out, s]); m.memory.save(false); sum.slowest = maxf(sum.slowest, m.memory.ms); m.memory._written(); var x := look(); var t0 := Time.get_ticks_msec()
		begin(); sum.load = maxi(sum.load, Time.get_ticks_msec() - t0); var y := look(); var say := []
		if x.day != y.day: say.append("%s, was %s" % [y.day, x.day])
		for k in x.n.size(): if absf(x.n[k] - y.n[k]) > (0.001 if x.flow_hour == y.flow_hour else 1.5): say.append("road %d: %.3f, was %.3f" % [k, y.n[k], x.n[k]]); break
		if x.lights != y.lights: say.append("lights")
		if x.me != y.me or x.at.distance_to(y.at) > 0.1: say.append("player %d %s, was %d %s" % [y.me, y.at, x.me, x.at])
		if x.own.size() != y.own.size(): say.append("%d own vehicles, were %d" % [y.own.size(), x.own.size()])
		for k: int in x.own: if not y.own.has(k) or x.own[k].distance_to(y.own[k]) > 0.05: say.append("own vehicle %d at %s, was %s" % [k, y.own.get(k), x.own[k]])
		for k: int in x.cars: if not y.cars.has(k) or x.cars[k][0].distance_to(y.cars[k][0]) > 1.0 or x.cars[k].slice(1) != y.cars[k].slice(1): say.append("vehicle %d %s, was %s" % [k, y.cars.get(k), x.cars[k]])
		for f: Array in x.folk: if not y.folk.any(func(g: Array) -> bool: return g[0] == f[0] and g[1] == f[1] and g[3] == f[3] and (f[3] >= 0 or Vector2(g[2].x - f[2].x, g[2].z - f[2].z).length() < 0.05)): say.append("person %d" % f[0])
		if x.cars and y.cars.size() != x.cars.size(): say.append("%d vehicles in the traffic, were %d" % [y.cars.size(), x.cars.size()])
		if x.folk and y.folk.size() != x.folk.size(): say.append("%d people, were %d" % [y.folk.size(), x.folk.size()])
		sum.cars += x.cars.size(); sum.folk += x.folk.size(); for c: Array in x.cars.values(): sum.buses += int(c[2] >= 0); sum.halts += int(c[3])
		var k0: int = m.traffic.knocked; var falls: int = m.crowd.all.reduce(func(n: int, e: Person) -> int: return n + e.falls, 0)
		for k in 6: await process_frame
		await shot("%s/%03d-b.jpg" % [out, s]); for k in 180: await process_frame # does it go on without a bang?
		if m.traffic.knocked > k0: say.append("%d knocked in the first 3 seconds" % (m.traffic.knocked - k0))
		if m.crowd.all.reduce(func(n: int, e: Person) -> int: return n + e.falls, 0) > falls: say.append("somebody fell in the first 3 seconds")
		bad += int(not say.is_empty()); print("%03d %s %s, %s, %d vehicles, %d people: %s" % [s, x.day, t.street(i) if is_instance_valid(t) else str(at.round()), "at the wheel" if x.me >= 0 else "on foot", x.cars.size(), x.folk.size(), "as it was" if say.is_empty() else "; ".join(say.slice(0, 4))])
	print("places %s, not as it was %d, %s" % [a.get("count", 120), bad, sum]); m.free(); DirAccess.remove_absolute(file); quit(int(bad > 0))
