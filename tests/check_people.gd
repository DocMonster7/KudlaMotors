extends SceneTree
## Runs people over (nobody is hurt) and looks whether the joints hold and they get up. godot --headless --fixed-fps 120 --path . --script res://tests/check_people.gd -- car 30
var bad := 0
func _initialize() -> void: _run.call_deferred()
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var id: String = a[0] if a.size() else "car"
	var kmh := float(a[1]) if a.size() > 1 else 30.0
	root.add_child(Track.new())
	var v := Vehicle.make(id)
	v.add_to_group("vehicles"); root.add_child(v)
	v.put(Transform3D(Basis(), Vector3(-2.2, 0.05, 30)))
	var line: Array[Vector3] = [Vector3(-2.3, 0, 8), Vector3(-2.0, 0, 8)]
	var p := Person.make(line, { "top": "c2185b", "legs": "c2185b", "skirt": 0.86 })
	root.add_child(p)
	print(v.spec.name, " at ", kmh, " km/h")
	for i in 60: await physics_frame
	v.linear_velocity = Vector3(0, 0, -kmh / 3.6)
	var t := 0.0
	while p.state == Person.WALK and t < 12: v.gas = 1.0 if v.speed * 3.6 < kmh else 0.0; await physics_frame; t += 1 / 120.0
	ok(p.state == Person.FALL, "falls when hit, at %.0f km/h" % (v.speed * 3.6))
	var before := v.speed
	var fastest := 0.0; var gap := 0.0; var low := 9.0; var knee := 0.0; var elbow := 0.0; var knee_wrong := 0.0; var elbow_wrong := 0.0
	var start := p.where()
	t = 0.0
	v.gas = -1
	while p.state == Person.FALL and t < 15:
		await physics_frame
		t += 1 / 120.0
		if v.speed < 0.5: v.gas = 0
		var b := p.parts()
		if b.is_empty(): break
		for q in b: fastest = maxf(fastest, q.linear_velocity.length()); low = minf(low, q.global_position.y)
		for j in [[8, 7], [10, 9], [4, 3], [6, 5]]:
			var e: Vector3 = b[j[1]].to_global(Vector3(0, -Person.SIZE[j[1]].y / 2, 0)); var f: Vector3 = b[j[0]].to_global(Vector3(0, Person.SIZE[j[0]].y / 2, 0))
			gap = maxf(gap, e.distance_to(f))
			var d: Vector3 = b[j[1]].global_basis.inverse() * b[j[0]].global_basis.y
			var bend := atan2(d.z, d.y)
			if j[0] in [8, 10]: knee = minf(knee, bend); knee_wrong = maxf(knee_wrong, bend)
			else: elbow = maxf(elbow, bend); elbow_wrong = minf(elbow_wrong, bend)
	ok(fastest < before * 2.2 + 5, "nothing flies off: fastest part %.1f m/s, vehicle %.1f m/s" % [fastest, before])
	ok(gap < 0.16, "the joints hold: widest gap at knee or elbow %.2f m" % gap)
	ok(low > -0.1, "nothing sinks into the ground: lowest %.2f m" % low)
	ok(knee_wrong < 0.45, "knees bend backwards only: %.0f back, %.0f the wrong way" % [rad_to_deg(-knee), rad_to_deg(knee_wrong)])
	ok(elbow_wrong > -0.45, "elbows bend forwards only: %.0f forward, %.0f the wrong way" % [rad_to_deg(elbow), rad_to_deg(-elbow_wrong)])
	ok(t < 12, "lies still after %.1f s, %.1f m further on" % [t, p.where().distance_to(start)])
	t = 0.0
	while p.state != Person.WALK and t < 5: await physics_frame; t += 1 / 120.0
	ok(p.state == Person.WALK and Person.falling == 0 and p.parts().is_empty(), "gets up and walks on")
	print("PEOPLE ", id, " failed ", bad)
	quit(bad)
