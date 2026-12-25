extends SceneTree
## Do buses follow their lines and stop at the stops, do people wait, get on and off?   godot --headless --fixed-fps 30 --path . --script res://tests/check_buses.gd -- --hour=8 --people=40
var bad := 0
func ok(yes: bool, what: String) -> void: bad += int(not yes); print("  ", "ok   " if yes else "FAIL ", what)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); current_scene = m
	for i in 5: await physics_frame
	var b: Buses = m.traffic.buses; var t: Traffic = m.traffic; var h: float = t.now
	for r: Dictionary in b.runs: for k in r.lanes.size() - 1: if not t.info[int(r.lanes[k])][7].any(func(o: Array) -> bool: return int(o[0]) == int(r.lanes[k + 1])): ok(false, "line %s: no way from its lane %d to %d" % [r.id, r.lanes[k], r.lanes[k + 1]])
	for s in m.find_children("*", "Node3D", true, false): if s is Street: # barricades: not on a crossing, not in a lane
		for q: Vector2 in s.barricades:
			var z0 := INF; for z: Array in m.city.zebra: z0 = minf(z0, Geometry2D.get_closest_point_to_segment(q, Vector2(z[0], -z[1]), Vector2(z[2], -z[3])).distance_to(q) - z[4] / 2)
			var l: float = t.nearest(Vector3(q.x, 0, q.y))[1]; ok(z0 > 0.5 and l > 1.5, "barricade at %.0f, %.0f: %.1f m beside a crossing, %.1f m from the middle of a lane" % [q.x, -q.y, z0, l])
	ok(b.stops.size() > 25, "%d stops, %d lines, %.0f buses a day" % [b.stops.size(), b.runs.size(), b.runs.reduce(func(a: float, r: Dictionary) -> float: return a + r.day, 0.0)])
	for z in b.stops.size(): if b.serve[z] and m.crowd._spots[z].size() < 4: print("  note: only %d places to wait at stop %d" % [m.crowd._spots[z].size(), z])
	var order := range(b.stops.size()); order.sort_custom(func(x: int, y: int) -> bool: return b._buses_at(x, h, t.kind) > b._buses_at(y, h, t.kind))
	for z: int in [order[0], order[4]]: # the busiest stop and another busy one, two minutes each
		var s: Vector3 = m.crowd._spots[z][0]; var p := t.lanes[int(b.stops[z][0])]; var q := t._point(p, float(b.stops[z][1])); var n := (Vector2(s.x, s.z) - q).normalized() * 9.0
		m.player.move_to(m.city.on_ground(s.x + n.x, s.z + n.y)); m.player.show(); t.fill(); m.crowd.fit(); var on: int = m.crowd.boarded; var off: int = m.crowd.left_bus; var halts: int = t.halts; var most := 0; var stood := 0.0; var worst := 0.0
		for i in 120 * 30:
			await physics_frame
			if i % 15: continue
			most = maxi(most, m.crowd._wait.size())
			for c in t.cars: if c.run >= 0 and c.dwell > 0: stood += 0.5; var at: Array = b.stops[c.done] if false else b.stops[z]; var d: float = absf(c.s + c.long / 2 - at[1]) if c.path.lane == int(at[0]) else 0.0; worst = maxf(worst, d)
		var per := b._buses_at(z, h, t.kind)
		ok(t.halts > halts, "stop %d: %d halts of a bus near here in 2 minutes; %.0f buses an hour belong to this stop" % [z, t.halts - halts, per])
		ok(most > 0 or b.waiting(z, h, t.kind) < 0.5, "up to %d people waited, %.1f belong here at one time" % [most, b.waiting(z, h, t.kind)]); print("  %d got on, %d got off, buses stood %.0f s, at most %.1f m from their place" % [m.crowd.boarded - on, m.crowd.left_bus - off, stood, worst])
		ok(worst < 1.5, "buses stand at the stop"); ok(t.knocked < 3, "%d vehicles knocked" % t.knocked)
	ok(m.crowd.boarded + m.crowd.left_bus > 0, "people got on or off")
	print("BUSES failed ", bad); quit(bad)
