extends SceneTree
## Follows many people at random hours, for a few seconds each, in the running game: do they walk where one walks, does anything stand in them, does anybody get stuck? One picture each.
##   -- --memory=user://audit.cfg --from=0 --n=30 --out=/folder      the same numbers give the same people
var m: Node
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	m = load("res://main.tscn").instantiate(); root.add_child(m); m.traffic.sound = false; var f: Inhabitants = m.folk; var t: Traffic = m.traffic; var fo: Follow = m.follow; var a: Dictionary = m.args; DirAccess.make_dir_recursive_absolute(a.out); m._help = false
	for i in range(int(a.from), int(a.from) + int(a.n)):
		var r := RandomNumberGenerator.new(); r.seed = 500 + i; var h := r.randf_range(6.5, 21.0); m.day.sky.current_time = h
		if a.has("year"): var q := t.flow.date_of(r.randi_range(0, 364) * 24.0 + 12.0); m.day.sky.tod.year = q.year; m.day.sky.tod.month = q.month; m.day.sky.tod.day = q.day # --year: another day for each
		for k in 3: await process_frame
		f.start(int(t.now * 60.0)); f.wait(); var going := f.trips.keys().filter(func(p: int) -> bool: return not f.drawn.has(p)); var want: int = [1, 1, 2, 3, 1, 4, 5, 0][i % 8]; going = going.filter(func(p: int) -> bool: return f.trips[p].how == want)
		going.sort(); var p: int = going[r.randi() % going.size()] if going else r.randi() % f.size; var t0 := Time.get_ticks_msec(); fo.start(p); var jump := Time.get_ticks_msec() - t0
		var bad := {}; var walked := 0.0; var last := fo._here; var waits := 0; var most := 0.0
		for k in 120: # 4 s, 30 pictures a second
			await process_frame
			var b := fo.body; var o := fo._here
			if fo.stage == Follow.WALKS and b and b.state == Person.WALK:
				o = b._base.origin; var own: Array = m.crowd._own.get(b, []); var door: bool = own.is_empty() or own[2] == 0 and k < 100 and o.distance_to(fo._door(fo.trip.a, 1)) < 6.0 or fo._enters > 0.0
				if m.city.edge(o.x, o.z, 1) < 0.1 and not door: bad["in the wall"] = m.city.edge(o.x, o.z, 1)
				if not b.on_road and m.city.edge(o.x, o.z) < -0.9: bad["on the road without crossing"] = m.city.edge(o.x, o.z)
				if b._in_way: waits += 1
				if k % 8 == 0: for sq: Vector2i in m.city._parked: for z: Array in m.city._parked[sq][2]: if z[2].origin.distance_squared_to(o) < 30.0: var e: Vector3 = z[2].affine_inverse() * o; var half: Vector3 = Vehicle.still(z[0])[1]; if absf(e.x) < half.x - 0.1 and absf(e.z) < half.z - 0.1: bad["through a parked vehicle"] = z[0]
			walked += Vector2(o.x - last.x, o.z - last.z).length(); most = maxf(most, Vector2(o.x - last.x, o.z - last.z).length()); last = o
		if fo.stage in [Follow.WALKS, Follow.DRIVES, Follow.RIDES] and walked < 1.0 and waits < 30: bad["does not get on"] = walked
		if most > 1.2: bad["leaps"] = most
		await RenderingServer.frame_post_draw; root.get_texture().get_image().save_jpg("%s/%03d.jpg" % [a.out, i], 0.85)
		print("RESULT ", JSON.stringify({ "i": i, "p": p, "hour": snappedf(h, 0.01), "date": m.day.date(t.flow), "how": want, "stage": fo.stage, "m": snappedf(walked, 0.1), "waits": waits, "jump_ms": jump, "bad": bad, "at": [snappedf(last.x, 0.1), snappedf(last.z, 0.1)], "cars": t.cars.size(), "folk_cars": t.cars.filter(func(c: Traffic.Car) -> bool: return c.folk_ >= 0).size(), "people": m.crowd.all.size(), "folk_people": m.crowd._own.size(), "near": f.near.size() }))
	quit()
