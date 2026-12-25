extends SceneTree
## Every lane and every turn of the whole net: does it lie on the road?   godot --headless --path . --script res://tests/check_lanes.gd
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); for i in 5: await process_frame
	var t: Traffic = m.traffic; var bad := 0; var n := 0; var worst := []
	for i in t.lanes.size():
		if t.info[i][9]: continue
		var most := -INF; var at := Vector2()
		for k in int(t.lanes[i].long) + 1: var q := t._point(t.lanes[i], k); var e: float = t.city.edge(q.x, q.y); if e > most: most = e; at = q
		n += 1
		if most > -0.4: bad += 1; worst.append([most, i, t.street(i), Vector2(at.x, -at.y).round(), t.info[i][2], t.info[i][3]])
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for w: Array in worst.slice(0, 25): print("       %.1f m over the edge: lane %d %s at %s, rank %d, %.1f m wide" % w)
	print("  %s   %d of %d lanes leave the road" % ["ok" if bad == 0 else "FAIL", bad, n]); print("LANES failed ", int(bad > 0)); quit()
