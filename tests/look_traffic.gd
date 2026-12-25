extends SceneTree
## Pictures and frame times of the traffic at given places:  -- --people=0 --at=x,y,hour,look x,look y;...  --cars=N --out=build/look
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); var a: Dictionary = m.args; var k := 0
	for i in 20: await process_frame
	m.traffic.many = int(a.get("cars", 42)); m.running = true
	for w: String in str(a.get("poses", "-33,0,11,60,5")).split(";"):
		var p := w.split_floats(","); m.day.sky.current_time = p[2]; await process_frame; await process_frame
		m.player.put(m.city.on_ground(p[0], -p[1]) + Vector3(0, 0.2, 0)); for i in 3: await process_frame
		var t: Traffic = m.traffic; while t.cars: t._drop(t.cars[0])
		t.flow.start(t.now); t.fill(); while m.crowd.all: m.crowd._gone(m.crowd.all[0])
		m.crowd.fit(); var c := Camera3D.new(); root.add_child(c); c.far = 900; c.fov = 60; var e: Vector3 = m.city.on_ground(p[0], -p[1]) + Vector3(0, p[5] if p.size() > 5 else 4.5, 0); c.global_position = e; c.look_at(m.city.on_ground(p[3], -p[4]) + Vector3(0, 1.0, 0)); c.make_current()
		var t0 := Time.get_ticks_msec(); while Time.get_ticks_msec() - t0 < 5000: await process_frame; c.make_current()
		var n := 0; var worst := 0; t0 = Time.get_ticks_msec(); var last := Time.get_ticks_usec()
		while Time.get_ticks_msec() - t0 < 4000: await process_frame; n += 1; worst = maxi(worst, Time.get_ticks_usec() - last); last = Time.get_ticks_usec()
		print("LOOK %s  cars %d of %d  %.1f ms a picture, slowest %.0f ms, draw calls %d, %s" % [w, t.here, t.real, 4000.0 / n, worst / 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), m.day.date(t.flow)])
		root.get_texture().get_image().save_jpg("res://%s/%s%d.jpg" % [a.get("out", "build/look"), a.get("name", "p"), k], 0.85); k += 1; c.queue_free()
	quit()
