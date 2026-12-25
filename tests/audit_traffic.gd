extends SceneTree
## Goes to random places at random hours of the year and writes down what drives there and what the traffic of the whole city says should drive there.
## godot --headless --fixed-fps 30 --path . --script res://tests/audit_traffic.gd -- --people=0 --seed=1 --count=30 --out=build/traffic   then: python3 tests/audit_traffic.py
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); var a: Dictionary = m.args
	for i in 30: await process_frame
	var t: Traffic = m.traffic; var f := t.flow; var r := RandomNumberGenerator.new(); r.seed = int(a.get("seed", 1)); var out := []; var most := int(a.get("cars", 42)); t.many = most
	for s in int(a.get("count", 30)):
		var i := r.randi() % t.lanes.size(); while t.info[i][9] or t.lanes[i].long < 15 or (s % 2 == 0 and t.info[i][2] > 1): i = r.randi() % t.lanes.size()
		var day := r.randi() % 365; var h := r.randi_range(6, 22) if s % 5 else r.randi_range(0, 5); var date := Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_datetime_string(f.d["from"])) + day * 86400).left(10)
		if m.day: var p: PackedStringArray = date.split("-"); m.day.sky.tod.year = int(p[0]); m.day.sky.tod.month = int(p[1]); m.day.sky.tod.day = int(p[2]); m.day.sky.current_time = h + 0.1
		t.now = day * 24 + h + 0.1; var q := t._point(t.lanes[i], t.lanes[i].long / 2); var up: Vector3 = m.city.on_ground(q.x, q.y) + Vector3(0, 40, 0); m.player.put(up) # out of the way, above the street
		for k in 3: await process_frame
		m.player.put(up)
		while t.cars: t._drop(t.cars[0])
		f.start(t.now); t.fill()
		for k in 150: await process_frame; if k % 10 == 0: m.player.put(up) # 5 seconds to find their places
		var went := 0.0; var should := 0.0; var kinds := {}; var n := 0; var goal := 0.0; var real := 0.0; var slow := 0; var wrong := 0; var worst := 0.0; var who_ := ""; var stuck := 0.0
		for k in 12:
			for j in 30: await process_frame; if j % 10 == 0: m.player.put(up)
			goal += t.goal / 12.0; real += t.real / 12.0
			for id: int in t._ids: should += f.thick(id) * t.lanes[id].long * minf(f._v[f.of[id]] * f.d.slow[f._at(t.now)], 99.0)
			for c in t.cars:
				if Vector2(c.v.global_position.x, c.v.global_position.z).distance_to(q) > Traffic.REACH: continue
				went += c.v.speed; n += 1; stuck = maxf(stuck, c.stuck)
				if c.v.speed < 0.3: slow += 1
				if c.near and t.city.edge(c.v.global_position.x, c.v.global_position.z) > 0.3 - c.half: wrong += 1; worst = maxf(worst, t.city.edge(c.v.global_position.x, c.v.global_position.z) + c.half); who_ = "%s lane %d" % [c.v.id, c.path.lane]
		for c in t.cars: var g: String = Traffic.GROUP.get(c.v.id, "car"); kinds[g] = kinds.get(g, 0) + 1
		out.append({ "at": [q.x, -q.y], "street": t.street(i), "rank": t.info[i][2], "date": date, "hour": h, "goal": goal, "real": real, "seen": n / 12.0, "went": went / 12.0, "should": should / 12.0, "kinds": kinds, "standing": slow / maxf(n, 1.0), "off_road": wrong, "over": worst, "who": who_, "stuck": stuck, "rain": f.rain(t.now) })
	DirAccess.make_dir_recursive_absolute("res://" + str(a.get("out", "build/traffic"))); var o := FileAccess.open("res://%s/%d.json" % [a.get("out", "build/traffic"), int(a.get("seed", 1))], FileAccess.WRITE); o.store_string(JSON.stringify(out)); o.close(); print("wrote ", out.size()); quit()
