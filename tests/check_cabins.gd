extends SceneTree
## The inside of every car: windows found, nothing sticks out through roof or doors, heads fit, as many seats as said; and who sits in cars that belong to nobody.   godot --headless --path . --script res://tests/check_cabins.gd
var bad := 0
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)
func _initialize() -> void: _run.call_deferred()
## Where the skin of somebody who sits is.
func skin(k: Skeleton3D) -> PackedVector3Array:
	var m: MeshInstance3D = k.get_child(0); var a := m.mesh.surface_get_arrays(0); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var b: PackedInt32Array = a[Mesh.ARRAY_BONES]; var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]; var c := b.size() / v.size(); var out := PackedVector3Array()
	for i in v.size():
		var o := Vector3.ZERO
		for j in c: if w[i * c + j] > 0.0: var q := maxi(m.skin.get_bind_bone(b[i * c + j]), 0) if m.skin.get_bind_bone(b[i * c + j]) >= 0 else b[i * c + j]; o += w[i * c + j] * (k.get_bone_global_pose(q) * m.skin.get_bind_pose(b[i * c + j]) * v[i])
		out.append(k.transform * o)
	return out
func _run() -> void:
	print("Cabins"); var n := 0
	for f in DirAccess.get_files_at("res://data/vehicles"):
		if not f.ends_with(".json"): continue
		var id := f.get_basename(); var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles/" + f)); if not spec.has("cabin"): continue
		n += 1; var v := Vehicle.make(id); root.add_child(v); v.tow(); var c: Dictionary = Cabin._made[id]; var seats := Cabin.seats(spec); var turn := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO); var roof := PackedVector3Array()
		for m: Mesh in [c.shell, c.glass]: for p in m.get_faces(): roof.append(turn * p)
		var body := ConcavePolygonShape3D.new(); body.backface_collision = true; body.set_faces(roof); var tm := TriangleMesh.new(); tm.create_from_faces(roof)
		var over := 0.0; var hair := 0.0; var under := 0.0; var wide := 0.0; var heads := []
		for look in 4:
			v.ridden_by(look, range(seats.size() - 1).map(func(i: int) -> int: return (look + i + 1) % 8))
			if v._behind.size() != seats.size() - (2 if id == "taxi" else 1): heads.append(v._behind.size())
			for k: Skeleton3D in [v._rider] + v._behind:
				var l := skin(k); var top := -9.0; for p in l: top = maxf(top, p.y)
				for i in range(0, l.size(), 3):
					var p := l[i]; under = maxf(under, spec.cabin.floor - 0.12 - p.y); if p.y < top - 0.12: continue
					var h := tm.intersect_segment(Vector3(p.x, 4, p.z), Vector3(p.x, 0, p.z)); if h: hair = maxf(hair, p.y - h.position.y)
					else: hair = 9.0
		for p in c.inside.get_faces(): # seats, doors, dashboard
			var h := tm.intersect_segment(Vector3(p.x, 4, p.z), Vector3(p.x, 0, p.z)); over = maxf(over, p.y - h.position.y if h and h.position.y > 0.6 else 0.0)
			var g := tm.intersect_segment(Vector3(3.0 * signf(p.x), p.y, p.z), Vector3(0, p.y, p.z)); if g and absf(p.x) > 0.31: wide = maxf(wide, absf(p.x) - absf(g.position.x))
		var panes: int = c.glass.get_faces().size() / 3; ok(panes >= 10 and over < 0.01 and hair < 0.01 and under <= 0.0 and wide < 0.01 and heads.is_empty(), "%s: %d seats, %d triangles of glass; through the roof: heads %.0f mm, seats %.0f mm; through the doors %.0f mm, feet under the floor %.0f mm%s" % [id, seats.size(), panes, maxf(hair, 0) * 1000, maxf(over, 0) * 1000, maxf(wide, 0) * 1000, maxf(under, 0) * 1000, "" if heads.is_empty() else ", seats filled %s" % [heads]])
		v.ridden_by(-1); ok(v._rider == null and v._behind.is_empty(), "%s: empty again" % id) if v._rider or v._behind else null; v.free()
	ok(n == 14, "%d kinds of cars have an inside" % n)
	var t := Traffic.new(City.new()); var count := [0, 0, 0, 0]; var all := 0; var twin := 0
	for id: String in ["hatchback", "sedan", "compact", "saloon", "wagon", "minivan", "mpv", "car"]: for line: int in Register._of[id]: var g := t.fares(line, line % 8, id); count[g.size()] += 1; all += 1; for i in g.size(): twin += int(g[i] == line % 8 or g.find(g[i]) != i)
	var want: Array = t.flow.d.fares.car; var off := 0.0; for i in 4: off = maxf(off, absf(count[i] / float(all) - want[i]))
	ok(off < 0.03 and twin == 0, "of %d cars that belong to nobody: driver alone %d, one more %d, two %d, three %d; two who look the same %d" % [all, count[0], count[1], count[2], count[3], twin])
	# in the running city
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); m.traffic.sound = false; m.running = true; for i in 200: await physics_frame
	var best := []; var home := Vector2i.ZERO; for sq: Vector2i in m.city._parked: for q: Array in m.city._parked[sq][2]: if m.city._parked[sq][4].has(q[0]) and (best.is_empty() or q[2].origin.distance_to(m.player.where()) < best[2].origin.distance_to(m.player.where())): best = q; home = sq
	m.city.peep(best[2].origin + Vector3(0, 2, 5)); ok(m.city._open.has(best[4]), "a parked %s near by has windows and seats" % best[0]); m.city.peep(best[2].origin + Vector3(0, 2, 90)); ok(not m.city._open.has(best[4]), "and dark panes from 90 m")
	m.city.peep(best[2].origin); m.player.put(best[2] * Vector3(best[2].basis.x.length() * (Vehicle.still(best[0])[1].x + 0.5), 0, 0)); m._take_parked(); await process_frame
	ok(m.me != null and m.me._rider != null and not m.player.visible and not best in m.city._parked[home][2], "whoever gets in sits at the wheel"); var mine: Vehicle = m.me
	mine.speed = 0.0; mine.linear_velocity = Vector3.ZERO; m.get_out(); ok(m.me == null and mine._rider == null and m.player.visible, "gets out again: the seat is empty")
	print("CABINS failed ", bad); quit(int(bad > 0))
