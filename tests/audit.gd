extends SceneTree
## What does the game really show? Goes to random places on the streets, takes two pictures at each, and writes down the triangles that are drawn there.
## tests/audit.py measures them against data/rules.json.   godot --path . --script res://tests/audit.gd -- --clean --everything --count=120 --seed=1 --out=build/audit
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for k in OS.get_cmdline_user_args(): var p := k.trim_prefix("--").split("=", true, 1); a[p[0]] = p[1] if p.size() > 1 else "1"
	var out: String = "res://" + a.get("out", "build/audit"); DirAccess.make_dir_recursive_absolute(out)
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	var c: City = m.city; var r := RandomNumberGenerator.new(); r.seed = int(a.get("seed", "1"))
	c.see = 2; m.player.hide(); m.cam.set_process(false); m.label.hide()
	for v: Node3D in get_nodes_in_group("vehicles"): v.hide()
	var lanes: Array = m.traffic.lanes; var far := []; var sum := 0.0
	for l: Traffic.Path in lanes: for i in l.p.size() - 1: sum += l.p[i].distance_to(l.p[i + 1])
	var from := int(a.get("from", "0")); var spots := []
	for i in int(a.get("count", "120")): far.append(r.randf() * sum)
	for f: float in far: # every metre of every lane is as likely as any other
		for l: Traffic.Path in lanes:
			var hit := false
			for i in l.p.size() - 1:
				var d := l.p[i].distance_to(l.p[i + 1])
				if f < d: spots.append([l.p[i].lerp(l.p[i + 1], f / d), (l.p[i + 1] - l.p[i]).normalized()]); hit = true; break
				f -= d
			if hit: break
	if a.has("poses"): # the view of given cameras: [[x, y north, metres above the ground, direction x, y, up, opening angle up and down], ...], to lay beside a photograph of the same place
		var l: Array = JSON.parse_string(FileAccess.get_file_as_string("res://" + a.poses))
		for n in l.size():
			var q: Array = l[n]; var p := c.on_ground(q[0], -q[1]); m.player.put(p); c.fetch(p); m.cam.fov = q[6]; m.cam.global_position = p + Vector3(0, q[2], 0); m.cam.look_at(m.cam.global_position + Vector3(q[3], q[5], -q[4]))
			for w in (30 if n == 0 else 3): await process_frame
			await RenderingServer.frame_post_draw; _save("%s/pose-%03d.jpg" % [out, n])
		print("AUDIT ", l.size(), " views"); quit(); return
	for n in range(from, mini(spots.size(), from + int(a.get("part", "999")))):
		var at: Vector2 = spots[n][0]; var to: Vector2 = spots[n][1]; var p := c.on_ground(at.x, at.y)
		m.player.put(p); c.fetch(p)
		var cam: Camera3D = m.cam
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE; cam.fov = 65
		var e := at - to * 7.0; cam.global_position = Vector3(e.x, maxf(c.height(e.x, e.y), p.y) + 3.2, e.y); cam.look_at(c.on_ground(at.x + to.x * 14, at.y + to.y * 14) + Vector3(0, 0.6, 0))
		for w in (30 if n == from else 2): await process_frame
		await RenderingServer.frame_post_draw
		_save("%s/%03d-eye.jpg" % [out, n])
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 80; cam.global_position = p + Vector3(0, 150, 0); cam.rotation = Vector3(-PI / 2, 0, 0)
		await process_frame; await RenderingServer.frame_post_draw
		_save("%s/%03d-top.jpg" % [out, n])
		var f := FileAccess.open("%s/%03d.json" % [out, n], FileAccess.WRITE); f.store_string(JSON.stringify({ "n": n, "at": [snappedf(at.x, 0.01), snappedf(-at.y, 0.01)], "to": [snappedf(to.x, 0.001), snappedf(-to.y, 0.001)], "drawn": _drawn(c, p) }))
	print("AUDIT ", spots.size(), " places"); quit()

func _save(path: String) -> void: var i := root.get_viewport().get_texture().get_image(); i.resize(i.get_width() * 600 / i.get_height(), 600); i.save_jpg(path, 0.85)

## Everything that is drawn nearer than 45 m, taken from the nodes and meshes themselves: kind -> list of things, each a list of x, y (north), height for the corners of its triangles.
func _drawn(c: City, p: Vector3) -> Dictionary:
	var d := {}
	for mi: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
		var inv := mi.global_transform; var box := inv * mi.get_aabb()
		if not mi.is_visible_in_tree() or not box.grow(45).has_point(Vector3(p.x, box.get_center().y, p.z)): continue
		if mi.has_meta("kinds"):
			var k: Array = mi.get_meta("kinds"); var s := mi.mesh.surface_get_arrays(0); var v: PackedVector3Array = s[Mesh.ARRAY_VERTEX]; var t: PackedInt32Array = s[Mesh.ARRAY_INDEX]
			for i in k.size():
				var l := PackedFloat32Array(); var end: int = k[i + 1][1] if i + 1 < k.size() else t.size()
				for j in range(k[i][1], end, 3):
					var q := inv * v[t[j]]
					if absf(q.x - p.x) > 45 or absf(q.z - p.z) > 45: continue
					for o in 3: q = inv * v[t[j + o]]; l.append_array([snappedf(q.x, 0.001), snappedf(-q.z, 0.001), snappedf(q.y, 0.01)])
				if l.size(): d.get_or_add(k[i][0], []).append(l)
		elif mi.mesh and mi.material_override == null: # a ready-made house or a shelter: its box
			var b := mi.get_aabb(); var l := PackedFloat32Array()
			for o in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]: var q := inv * (b.position + Vector3(b.size.x * o[0], 0, b.size.z * o[1])); l.append_array([q.x, -q.z, q.y])
			var mid := mi.global_transform * b.get_center(); var shelter: bool = c._in.values().any(func(h: Dictionary) -> bool: return h.get("stops", []).any(func(z: Array) -> bool: return Vector2(z[0], -z[1]).distance_to(Vector2(mid.x, mid.z)) < 3.0)) # a bus shelter belongs at the kerb
			if box.size.x < 80 and not shelter: d.get_or_add("house", []).append(l)
	for mm: MultiMeshInstance3D in c.find_children("*", "MultiMeshInstance3D", true, false):
		if not mm.is_visible_in_tree(): continue
		var kind := "lamp" if mm.multimesh.mesh in [c._meshes["lamp-arm"], c._meshes["lamp-double"], c._meshes["lamp-ball"]] else "tree" if String(mm.get_parent().name).begins_with("near") else ""
		if kind == "" or (kind == "tree" and mm.multimesh.mesh in City.SHRUBS.map(func(i: String) -> Mesh: return c._meshes[i])): continue
		for i in mm.multimesh.instance_count: var q := mm.global_transform * mm.multimesh.get_instance_transform(i).origin; if Vector2(q.x - p.x, q.z - p.z).length() < 45: d.get_or_add(kind, []).append([snappedf(q.x, 0.01), snappedf(-q.z, 0.01), snappedf(q.y, 0.01)])
	return d
