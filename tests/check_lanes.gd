extends SceneTree
## Every lane and every turn of the whole net, driven once with a car and once with a bus where buses go: does any corner of the body leave the road or touch a divider?
## godot --headless --path . --script res://tests/check_lanes.gd [-- --all]
## Sharp bends in which a bus of 11 m does not get round, and tips of recorded dividers. This list may get shorter, not longer.
const KNOWN := { "bus lane in a divider": [2, 0.3], "bus turn in a divider": [2, 0.3], "bus lane over the edge of the road": [4, 0.9], "bus turn over the edge of the road": [1, 0.6] }
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); for i in 5: await process_frame
	var t: Traffic = m.traffic; var c: City = t.city; var bus := {}; var turns := {}
	for r: Dictionary in t.buses.runs: for i in r.lanes.size(): bus[int(r.lanes[i])] = true; if i: turns[[int(r.lanes[i - 1]), int(r.lanes[i])]] = true
	var all := []
	for i in t.lanes.size():
		if t.info[i][9]: continue
		all.append(["lane", t.lanes[i], i, bus.has(i)])
		for o: Array in t.info[i][7]: all.append(["turn", t.link(i, int(o[0]), int(o[1])), i, turns.has([i, int(o[0])])])
	var bad := {}; var worst := []
	for q: Array in all:
		for size: Array in ([[4.2, 0.85, "car"], [11.0, 1.25, "bus"]] if q[3] else [[4.2, 0.85, "car"]]):
			var car := Traffic.Car.new(); car.path = q[1]; car.long = size[0]; car.half = size[1]; var w := [0.0, 0.0]; var at := [Vector2(), Vector2()]
			if q[0] == "turn": car.next = _to(t, q[2], q[1])
			else: car.next = int(t.info[q[2]][7][0][0]) if t.info[q[2]][7] else -1; car.link = t.link(q[2], car.next, int(t.info[q[2]][7][0][1])) if car.next >= 0 else null
			if car.next < 0: continue
			var last := Vector2.INF
			for k in range(0, ceili(q[1].long) + 1, 1):
				car.s = minf(k, q[1].long); var f := t._along(car, car.long * 0.32); var r := t._along(car, -car.long * 0.32); if q[0] == "turn" and car.s - car.long * 0.32 < 0: r = t._point(t.lanes[q[2]], t.lanes[q[2]].long + car.s - car.long * 0.32)
				var d := (f - r).normalized(); var mid := (f + r) / 2; var x := d.orthogonal() * car.half
				for a: float in [-0.5, -0.25, 0.0, 0.25, 0.5]: for g: float in [-1.0, 1.0]:
					var p := mid + d * car.long * a + x * g; var e := c.edge(p.x, p.y); var v := -c.divider(p.x, p.y); if e > w[0]: w[0] = e; at[0] = p
					if v > w[1]: w[1] = v; at[1] = p
				if -c.divider(mid.x, mid.y) > w[1]: w[1] = -c.divider(mid.x, mid.y); at[1] = mid
				if last != Vector2.INF and w[1] < 1.0: # right through a thin one is as bad
					for g: Array in c._split.get(Vector2i(floori(mid.x / 8), floori(mid.y / 8)), []): if Geometry2D.segment_intersects_segment(last, mid, g[0], g[1]) != null: w[1] = 1.0; at[1] = mid
				last = mid
			for k in 2: if w[k] > [0.15, 0.03][k]: var key := "%s %s %s" % [size[2], q[0], ["over the edge of the road", "in a divider"][k]]; bad[key] = bad.get(key, 0) + 1; worst.append([w[k], key, q[2], car.next, Vector2(at[k].x, -at[k].y).round()])
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for w: Array in worst.slice(0, 200 if "--all" in OS.get_cmdline_user_args() else 24): print("       %.2f m %s: lane %d to %d at %s" % w)
	var sum := 0
	for k: String in ["car lane in a divider", "bus lane in a divider", "car turn in a divider", "bus turn in a divider", "car lane over the edge of the road", "bus lane over the edge of the road", "car turn over the edge of the road", "bus turn over the edge of the road"]: 
		var most := 0.0; for w: Array in worst: if w[1] == k: most = maxf(most, w[0])
		var known: Array = KNOWN.get(k, [0, 0.0]); var good: bool = bad.get(k, 0) <= known[0] and most <= known[1]; sum += int(not good)
		print("  %s   %s: %d%s" % ["ok" if good else "FAIL", k, bad.get(k, 0), "  (known and not solved: up to %d, %.1f m at most)" % known if bad.has(k) else ""])
	var wrong := 0; var beside := 0 # we keep left: a divider belongs on the right of every lane beside it
	c.divider(0, 0)
	for i in t.lanes.size(): if int(t.info[i][2]) < 2 and not int(t.info[i][9]):
		for k in range(1, int(t.lanes[i].long) - 1, 2):
			var p := t._point(t.lanes[i], k); var d := (t._point(t.lanes[i], k + 1.0) - t._point(t.lanes[i], k - 1.0)).normalized(); var best := 6.0; var left := false
			for q: Array in c._split.get(Vector2i(floori(p.x / 8), floori(p.y / 8)), []):
				var e := Geometry2D.get_closest_point_to_segment(p, q[0], q[1]); if e.distance_to(p) < best and absf((q[1] - q[0]).normalized().dot(d)) > 0.9: best = e.distance_to(p); left = d.cross(e - p) < 0
			if best < 6.0: beside += 2; wrong += 2 * int(left)
	sum += int(wrong > 20); print("  %s   a divider stands on the right of the lanes beside it: %d m, on the left (wrong side of the road) %d m" % ["ok" if wrong <= 20 else "FAIL", beside - wrong, wrong])
	print("  looked at %d lanes and turns" % all.size()); print("LANES failed ", int(sum > 0)); quit(int(sum > 0))
func _to(t: Traffic, from: int, l: Traffic.Path) -> int:
	for o: Array in t.info[from][7]: if t.link(from, int(o[0]), int(o[1])) == l: return int(o[0])
	return -1
