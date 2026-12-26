extends SceneTree
## The side of a main road: kerb, covered drain, parking places, wall. Is each as high and as solid as it should be, can one take a parked vehicle, and drive out over the low kerb?
var bad := 0
func ok(good: bool, what: String) -> void: print("  ok   " if good else "  FAIL ", what); bad += int(not good)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	var c: City = m.city; m.traffic.many = 0; while m.traffic.cars: m.traffic._drop(m.traffic.cars[0])
	m.crowd.many = 0; m.running = true; var things: Dictionary = City._json("things"); var r := RandomNumberGenerator.new(); r.seed = 5
	ok(things.drains.size() > 500 and things.inlets.size() > 1000 and things.bays.size() > 1000, "%d drains, %d openings for the water, %d parking places" % [things.drains.size(), things.inlets.size(), things.bays.size()])
	var w := PhysicsRayQueryParameters3D.new(); w.collision_mask = Vehicle.LAYER_WORLD; var high := 0; var tried := 0; var wall := 0
	var hit := func(p: Vector2, up := 3.0) -> float: w.from = c.on_ground(p.x, p.y) + Vector3(0, up, 0); w.to = w.from - Vector3(0, up + 2, 0); var h: Dictionary = root.world_3d.direct_space_state.intersect_ray(w); return h.position.y - c.height(p.x, p.y) if h else -9.0
	for n in 12: # the cover of the drain can be walked on, at the height of the kerb; the wall stops everybody
		var l: Array = things.drains[r.randi() % things.drains.size()]; var a := Vector2(l[0], -l[1]); var b := Vector2(l[2], -l[3]); if a.distance_to(b) < 2: continue
		var d := (b - a).normalized(); var o := Vector2(-d.y, d.x); var p := a.lerp(b, 0.5); m.player.put(c.on_ground(p.x, p.y) + Vector3(-o.x * 3, 0.2, -o.y * 3)); for i in 2: await physics_frame
		c.fetch(c.on_ground(p.x, p.y)); for i in 4: await physics_frame
		if c._step(p) < 0.14: continue
		tried += 1; var y: float = hit.call(p + o * 0.7); high += int(y > 0.05 and y < 0.3); if y <= 0.05 or y >= 0.3: print("       %.2f m at %.1f,%.1f" % [y, p.x + o.x * 0.7, -p.y - o.y * 0.7])
		w.from = c.on_ground(p.x, p.y) + Vector3(0, 1.2, 0); w.to = w.from + Vector3(o.x, 0, o.y) * 14; w.to.y = c.height(w.to.x, w.to.z) + 1.2; wall += int(not root.world_3d.direct_space_state.intersect_ray(w).is_empty())
	ok(tried > 5 and high == tried, "the drain can be walked on: %d of %d places" % [high, tried]); ok(wall >= tried - 1, "behind it something stops: %d of %d" % [wall, tried])
	# a car out of its place in front of a house
	City.busy = 1.0; var spot: Array = []; var from := Vector2.ZERO
	for q: Array in things.bays: if q[3] == 0 and not spot:
		var p := Vector2(q[0], -q[1]); for z: Array in things.drops: if Vector2(z[0], -z[1]).distance_to(p) < 9 and Vector2(z[0], -z[1]).distance_to(p) > 5: spot = q; from = Vector2(z[0], -z[1])
	for sq: Vector2i in c._more.keys(): c._more[sq].free(); c._more.erase(sq); c._parked.erase(sq)
	var at := Vector2(spot[0], -spot[1]); m.player.put(c.on_ground(at.x, at.y) + Vector3(0, 3, 0)); c.fetch(c.on_ground(at.x, at.y)); for i in 5: await physics_frame
	var here: Array = c._parked[c._square(Vector3(at.x, 0, at.y))][2]; ok(here.size() > 3, "%d parked vehicles in this square" % here.size())
	var q0: Array = here.filter(func(q: Array) -> bool: return q[2].origin.distance_to(c.on_ground(at.x, at.y)) < 1.0)[0]; var t: Transform3D = q0[2]; var before := here.size(); var all := get_nodes_in_group("vehicles").size()
	m.player.put(t * Vector3(1.6, 0.2, 0)); for i in 20: await physics_frame
	m._take_parked(); for i in 30: await physics_frame
	ok(m.me and m.me.id == q0[0] and get_nodes_in_group("vehicles").size() == all + 1 and here.size() == before - 1, "one gets into the parked %s" % q0[0])
	if m.me:
		var v: Vehicle = m.me; ok(v.global_position.distance_to(t.origin) < 0.4 and v.global_basis.y.y > 0.98, "it stands where it was parked"); m.args["tour"] = "1"
		var out := (from - at); var d2 := Vector2(-t.basis.z.x, -t.basis.z.z).normalized(); var road := from + (from - at - d2 * (from - at).dot(d2)).normalized() * 3.0; var k := 0
		var reach := 99.0
		while k < 900 and reach > 1.5:
			k += 1; var g := v.to_local(c.on_ground(road.x, road.y)); reach = Vector2(g.x, g.z).length(); var back := g.z > 0; v.gas = clampf((2.5 - absf(v.speed)) * 0.6, 0.05, 0.6) * (-1.0 if back else 1.0); v.turn = clampf(atan2(g.x, absf(g.z)) * 2.0, -1, 1); await physics_frame
			if c.edge(v.global_position.x, v.global_position.z) < -1.0: break
		ok(c.edge(v.global_position.x, v.global_position.z) < 0.5, "and drives out over the low kerb onto the road (%.1f s)" % (k / 60.0))
	print("PARKING failed ", bad); quit(int(bad > 0))
