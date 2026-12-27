extends SceneTree
## The inside of the buses and the people in them: nobody sticks out, seats first, and at every stop some get off and others get on.   godot --headless --fixed-fps 60 --path . --script res://tests/check_deck.gd -- --hour=8 --cars=60 --people=20
var bad := 0
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	print("Deck")
	for id: String in Deck.COLOURS:
		var v := Vehicle.make(id); root.add_child(v); v.tow(); v.ridden_by(2); var d: Dictionary = v.spec.deck; var l := Deck.places(d); var seats := Deck.seats(d); var c := Deck.of(id, v.spec, null); var turn := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO); var f := PackedVector3Array()
		for m: Mesh in [c.shell, c.far]: f.append_array(turn * m.get_faces())
		var tm := TriangleMesh.new(); tm.create_from_faces(f); var over := 0.0; var wide := 0.0; var under := 0.0; var out := {}
		for way in Deck.WAYS:
			var a := Deck.people(id, d, way).surface_get_arrays(0); var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
			for i in range(0, p.size(), 2):
				under = maxf(under, d.floor - 0.03 - p[i].y); over = maxf(over, p[i].y - d.top); if p[i].y < 1.1: continue
				var h := tm.intersect_segment(Vector3(3.0 * signf(p[i].x), p[i].y, p[i].z), Vector3(0, p[i].y, p[i].z)); if h and absf(p[i].x) > absf(h.position.x) + 0.005: wide = maxf(wide, absf(p[i].x) - absf(h.position.x)); out[int(u[i].x)] = true
		ok(over <= 0.0 and wide <= 0.0 and under <= 0.0, "%s: %d seats, %d more can stand; through the roof %.0f mm, through the walls %.0f mm %s, through the floor %.0f mm" % [id, seats, l.size() - seats, over * 1000, wide * 1000, out.keys(), under * 1000])
		v.aboard(20); var stay := v._places.duplicate(); v.aboard(26); var moved := 0; for i in stay.size(): moved += int(stay[i] == 1 and v._places[i] == 0)
		ok(v.on_board() == 26 and moved == 0 and v._places.slice(seats).count(1) == 0, "%s: 26 on board, all sit, nobody changed the seat when six got on" % id)
		v.aboard(seats + 9); ok(v._places.slice(0, seats).count(1) == seats and v._places.slice(seats).count(1) == 9, "%s: %d on board, nine stand" % [id, seats + 9]); v.aboard(seats); ok(v._places.slice(seats).count(1) == 0, "%s: nine get off, nobody stands beside a free seat" % id)
		v.aboard(999); ok(v.on_board() == l.size(), "%s: never more than %d" % [id, l.size()]); v.aboard(12); v.guest(Inhabitants.LOOKS + 5); ok(v._behind.size() == 1 and v.on_board() in [12, 13], "%s: whoever is followed has a seat at the window" % id); v.guest(-1); ok(v._behind.is_empty() and v.on_board() in [11, 12], "%s: and gets off" % id)
		v.ridden_by(-1); ok(v._rider == null and v.on_board() == 0 and not v._crowd.visible, "%s: empty in the garage" % id); v.free()
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); m.traffic.sound = false; m.running = true; var t: Traffic = m.traffic; for i in 60: await process_frame
	var b := t.buses; var rush := 0; var night := 0; for r in b.runs.size(): rush = maxi(rush, b.aboard(r, 0, 8.5, "school")); night = maxi(night, b.aboard(r, 0, 21.5, "Sunday"))
	ok(rush > 45 and night < rush * 0.6, "the fullest line carries %d in the morning and %d on Sunday night" % [rush, night])
	var order := range(b.stops.size()); order.sort_custom(func(x: int, y: int) -> bool: return b._buses_at(x, t.now, t.kind) > b._buses_at(y, t.now, t.kind))
	var s: Vector3 = m.crowd._spots[order[0]][0]; m.player.move_to(m.city.on_ground(s.x, s.z) + Vector3(0, 0.1, 0)); m.player.show(); t.fill(); m.crowd.fit() # the busiest stop
	var seen := {}; var got_on := 0; var got_off := 0; var wrong := 0; var halts := {}; var sum := 0.0; var want := 0.0
	for i in 60 * 150:
		await process_frame
		for c: Traffic.Car in t.cars:
			if c.run < 0 or not c.v.spec.has("deck"): continue
			var n := c.v.on_board(); var k := c.get_instance_id()
			if not seen.has(k): sum += n; want += b.aboard(c.run, b.behind(c.run, c.leg, c.s), t.now, t.kind)
			elif n != seen[k]: got_on += maxi(0, n - seen[k]); got_off += maxi(0, seen[k] - n); wrong += int(c.v.speed > 1.5); halts[k] = true
			seen[k] = n
		if halts.size() >= 4 and i > 1800: break
	ok(seen.size() >= 3 and absf(sum / maxf(want, 1.0) - 1.0) < 0.35, "%d buses here with %.1f people each, the timetable says %.1f" % [seen.size(), sum / maxi(seen.size(), 1), want / maxi(seen.size(), 1)])
	ok(halts.size() > 0 and got_on > 0 and got_off > 0 and wrong == 0, "at the stops %d got on and %d off, in %d buses; while driving %d" % [got_on, got_off, halts.size(), wrong])
	var kept: Array = t.keep().filter(func(q: Dictionary) -> bool: return q.has("load")); ok(not kept.is_empty() and kept.all(func(q: Dictionary) -> bool: return q.load >= 0), "%d buses are saved with their people" % kept.size())
	print("DECK failed ", bad); quit(int(bad > 0))
