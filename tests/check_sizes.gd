extends SceneTree
## Is every vehicle and person drawn as large as the real one?   godot --headless --path . --script res://tests/check_sizes.gd
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var bad := 0
	for f in DirAccess.get_files_at("res://data/vehicles"):
		if not f.ends_with(".json"): continue
		var v := Vehicle.make(f.get_basename()); root.add_child(v); v.freeze = true; await physics_frame
		var lo := Vector3.INF; var hi := -Vector3.INF
		for m: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
			if not m.is_visible_in_tree(): continue
			var t := v.global_transform.affine_inverse() * m.global_transform
			for s in m.mesh.get_surface_count(): for p: Vector3 in m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]: var q := t * p; lo = lo.min(q); hi = hi.max(q)
		var d := hi - lo; var w: Array = v.spec.size_m; var okay: bool = absf(d.z - w[0]) < 0.06 * w[0] and d.x > 0.94 * w[1] and d.x < 1.28 * w[1] and absf(d.y - w[2]) < 0.1 * w[2] # mirrors stand out at the sides
		bad += int(not okay); print("  %s   %-12s drawn %.2f long, %.2f wide with mirrors, %.2f high; real %.2f, %.2f, %.2f" % ["ok" if okay else "FAIL", f.get_basename(), d.z, d.x, d.y, w[0], w[1], w[2]]); v.queue_free()
	print("SIZES failed ", bad); quit()
