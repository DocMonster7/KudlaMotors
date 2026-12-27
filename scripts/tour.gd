class_name Tour
extends Node
## Drives along every main road by itself, as one of the traffic and by its rules, in the game as it is played, and takes a picture every 25 seconds:  tools/tour.sh
## godot -- --shots=25 only takes the pictures while you drive. They go to build/tour, with a page to look through them (index.html)
## and with what the game knew at that moment, see scripts/record.gd.
var m: Node ## main.gd
var every := 25.0
var drives := false
var out := "res://build/tour"
var _t := 0.0
var _shots: Array = []
var _seen := {} ## stretches of main road that it has been on
var _all := {}
var _way: Array = [] ## lanes to come
var _lane := -1
var _car: Traffic.Car
var _asked := {} ## lane -> the one after it, until it is there
var _look := 0.0
var rec: Record ## notes what the game knows
var _extra := 0.0 ## when the last picture of a fault was taken
var _faults := 0
var _fast := false ## no waiting in jams and no long ways: it is put on the next street instead
var _with: Array = [] ## folders of the parts whose faults belong on the same page
var _saving: Array = [] ## pictures on their way to the disk
var _hops := 0
var _done := false
var _still := 0.0
var _limit := 0.0
var _ends := false
var _label := Label.new()

func _init(main: Node) -> void:
	m = main; every = float(m.args.get("shots", 25)); drives = m.args.has("tour"); _limit = float(m.args.get("minutes", 0)) * 60; process_physics_priority = -5
	if m.args.has("out"): out = m.args.out
	_fast = m.args.has("fast"); if _fast: Engine.physics_ticks_per_second = 30 # half the work
	if m.args.has("with"): _with = Array(m.args.with.split(",")).filter(func(f: String) -> bool: return FileAccess.file_exists(f + "/tour.json"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	for f in DirAccess.get_files_at(out): if f.get_extension() in ["jpg", "json", "js", "jsonl", "csv", "html"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(out + "/" + f))
	rec = Record.new(main, out)

func _ready() -> void:
	_label.theme = m.look; _label.add_theme_font_size_override("font_size", 22); _label.add_theme_color_override("font_outline_color", Color("22252b")); _label.add_theme_constant_override("outline_size", 8)
	_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT); _label.position = Vector2(28, m.get_viewport().get_visible_rect().size.y - 60); var ui := CanvasLayer.new(); ui.add_child(_label); add_child(ui)
	if not drives: return
	if m.args.has("part"): DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); DisplayServer.window_set_title("Kudla Motors, part " + m.args.part) # several beside each other: as fast as they can, also when one is covered
	for i in m.traffic.info.size(): var q: Array = m.traffic.info[i]; if int(q[2]) < 2 and not _shut(i): _all[int(q[6])] = _all.get(int(q[6]), 0.0) + m.traffic.lanes[i].long
	for e: int in _all: var n: int = m.traffic.info.reduce(func(a: int, q: Array) -> int: return a + int(int(q[6]) == e and int(q[2]) < 2), 0); _all[e] /= maxi(1, n)
	if m.args.has("part"): _only(m.args.part)
	if m.args.has("stills"): _stills.call_deferred(float(m.args.stills))
	else: _begin.call_deferred()

func _shut(i: int) -> bool: return m.traffic.info[i].size() > 9 and int(m.traffic.info[i][9]) != 0
func _place_of(e: int) -> Vector2:
	for l in m.traffic.info.size(): if int(m.traffic.info[l][6]) == e: return m.traffic.lanes[l].p[m.traffic.lanes[l].p.size() / 2]
	return Vector2.ZERO
## --part=2/5: only the second of five parts of the city, about equally long. So that several games can drive at the same time.
func _only(which: String) -> void:
	var q := which.split("/"); var groups: Array = [_all.keys()]; var at := {}; for e: int in _all: at[e] = _place_of(e)
	var long := func(g: Array) -> float: return g.reduce(func(a: float, e: int) -> float: return a + _all[e], 0.0)
	while groups.size() < int(q[1]): # the longest part is cut in two across its longer side
		groups.sort_custom(func(a: Array, b: Array) -> bool: return long.call(a) > long.call(b)); var g: Array = groups.pop_front(); var box := Rect2(at[g[0]], Vector2.ZERO); for e: int in g: box = box.expand(at[e])
		var k := 0 if box.size.x > box.size.y else 1; g.sort_custom(func(a: int, b: int) -> bool: return at[a][k] < at[b][k]); var half: float = long.call(g) / 2; var n := 0; var sum := 0.0
		while sum < half and n < g.size() - 1: sum += _all[g[n]]; n += 1
		groups.append(g.slice(0, n)); groups.append(g.slice(n))
	groups.sort_custom(func(a: Array, b: Array) -> bool: return a.min() < b.min()); var mine: Array = groups[int(q[0]) - 1]
	for e: int in _all.keys(): if not e in mine: _all.erase(e); _seen[e] = true

func _first() -> int: # where a part begins
	for l in m.traffic.info.size(): var q: Array = m.traffic.info[l]; if int(q[2]) < 2 and not _seen.has(int(q[6])) and not _shut(l) and m.traffic.lanes[l].long > 9: return l
	return m.traffic.nearest(m.player.where())[0]

func _along(p: Traffic.Path, q: Vector2) -> float: # metres along a lane, at the point nearest to this one
	var best := INF; var s := 0.0
	for i in range(1, p.p.size()): var c := Geometry2D.get_closest_point_to_segment(q, p.p[i - 1], p.p[i]); if c.distance_to(q) < best: best = c.distance_to(q); s = p.at[i - 1] + p.p[i - 1].distance_to(c)
	return s
## No driving: the car is put on the road every so many metres and where the parts of the tour found something, and a picture is taken.
func _stills(step: float) -> void:
	var v: Vehicle = m.cars[m.args.get("vehicle", "car")]; var t: Traffic = m.traffic; var l: Array = []; var done := {}
	for i in t.info.size():
		var e := int(t.info[i][6]); if not _all.has(e) or int(t.info[i][2]) > 1 or done.has([e, t.info[i][0]]) or t.lanes[i].long < 12: continue
		done[[e, t.info[i][0]]] = true; var s := minf(step / 2, t.lanes[i].long / 2) # both ways of a street
		while s < t.lanes[i].long - 3:
			var q := t._point(t.lanes[i], s); var d := (t._point(t.lanes[i], s + 2.0) - q).normalized()
			if not l.any(func(o: Array) -> bool: return q.distance_to(o[3]) < step * 0.8 and d.dot(o[4]) > 0.5): l.append([i, s, "", q, d]) # one picture for each stretch and direction
			s += step
	for f: String in _with:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f + "/tour.json"))
		for w: String in d.bad: for q: Array in d.bad[w][1].slice(0, 4): var n := t.nearest(Vector3(q[0], 0, -q[1])); l.append([n[0], _along(t.lanes[n[0]], Vector2(q[0], -q[1])), "here: " + w])
	var first := true
	for q: Array in l:
		if _car: t._drop(_car, true); _car = null
		for c: Traffic.Car in t.cars.duplicate(): if c.path.lane == q[0] and absf(c.s - q[1]) < 9.0: t._drop(c)
		_lane = q[0]; _car = t.join(v, q[0], clampf(q[1], 2.0, t.lanes[q[0]].long - 2.0), func(_x: int) -> int: return -1); v.ridden_by(-1)
		if first: m.player.get_in(v); m.me = v; m.cam.who = v; first = false
		m.city.fetch(v.global_position); t.fill(); if m.crowd: m.crowd.fit()
		for i in 3: await get_tree().physics_frame
		while m.city.waiting() > 0: await get_tree().process_frame
		v.reset_physics_interpolation(); m.cam.jump(); for i in 6: await get_tree().process_frame
		m.cam.jump(); await get_tree().process_frame
		_mark(q[0]); rec.moved(v); rec.t = _t; rec.look(); await _shoot(q[2])
	_ends = true; _finish()

func _begin() -> void:
	var v: Vehicle = m.cars[m.args.get("vehicle", "car")]; _lane = _first() if m.args.has("part") else m.traffic.nearest(m.player.where())[0]; _mark(_lane)
	_car = m.traffic.join(v, _lane, minf(8.0, m.traffic.lanes[_lane].long / 2), _next); v.ridden_by(-1)
	m.player.get_in(v); m.me = v; m.cam.who = v; m.cam.jump() # somebody sits in it, but it drives with the traffic

func _mark(l: int) -> void:
	_seen[int(m.traffic.info[l][6])] = true
	if _fast and _car: # the recorder sees everybody around, so what is close by need not be driven as well
		var at := Vector2(_car.v.global_position.x, _car.v.global_position.z)
		for e: int in _all: if not _seen.has(e) and _mid(e).distance_to(at) + _all[e] / 2 < 45.0: _seen[e] = true
var _mids := {}
func _mid(e: int) -> Vector2: return _mids[e] if _mids.has(e) else _set_mid(e)
func _set_mid(e: int) -> Vector2: _mids[e] = _place_of(e); return _mids[e]
## The traffic asks where it goes after this lane.
func _next(lane: int) -> int:
	if _asked.has(lane) and lane == _lane: return _asked[lane]
	_lane = lane; _mark(lane); _asked.clear()
	if _way.is_empty() and not _plan(): return -1
	_asked[lane] = _way.pop_front(); return _asked[lane]

## The way to the nearest stretch of main road where it has not been yet.
func _plan() -> bool:
	var info: Array = m.traffic.info; var far := { _lane: 0.0 }; var came := {}; var open := [[0.0, _lane]]
	while open:
		var u: Array = open[0]; for q: Array in open: if q[0] < u[0]: u = q
		open.erase(u); var l: int = u[1]
		if u[0] > far[l]: continue
		if _fast and u[0] > 90.0: break
		if l != _lane and int(info[l][2]) < 2 and not _seen.has(int(info[l][6])): _way = [l]; while came[_way[0]] != _lane: _way.push_front(came[_way[0]])
		if _way: return true
		for o: Array in info[l][7]: var b := int(o[0]); var w: float = u[0] + m.traffic.lanes[b].long + (0.0 if not _seen.has(int(info[b][6])) else 5.0); if not _shut(b) and w < far.get(b, INF): far[b] = w; came[b] = l; open.append([w, b])
	_done = true; return false # nothing more can be reached from here

## Goes on somewhere else, or is it over?
func _jump() -> void:
	var info: Array = m.traffic.info; _done = false
	var wait := false
	for l in info.size(): if int(info[l][2]) < 2 and not _seen.has(int(info[l][6])) and not _shut(l) and m.traffic.lanes[l].long > 9:
		if not _fast and m.traffic._on[l].any(func(c: Traffic.Car) -> bool: return c.s < 14.0): wait = true; continue
		_hops += 1; var q: Vector2 = m.traffic.lanes[l].p[0]; _lane = -1; _way.clear(); rec.moved(_car.v); m.traffic.join(_car.v, l, 3.0, _next); m.city.fetch(Vector3(q.x, 0, q.y)); m.cam.jump(); return
	if wait: _done = true; return # somebody stands at each of them: in a moment
	_ends = true; _finish.call_deferred()

func _physics_process(dt: float) -> void:
	if not m.running: return
	_t += dt; if not m.args.has("stills"): _watch(dt)
	if not drives or _ends or not _car or m.args.has("stills"): return
	if _done: _jump()
	_still = _still + dt if absf(_car.v.speed) < 0.3 else 0.0
	if _fast and _still > 20.0 and not m.traffic.signals.red(_car.path.lane): _still = 0.0; _done = true # a jam: the others show how long it lasts
	if _still > 180.0: _note("stood for three minutes", Vector2(_car.v.global_position.x, _car.v.global_position.z)); _still = 0.0; _done = true
	if _limit > 0 and _t > _limit: _ends = true; _finish.call_deferred()

func _note(what: String, p: Vector2) -> void: rec.fault(what, str(_t), m.city.on_ground(p.x, p.y), { "vehicle": rec.vehicle(_car.v, _car) } if _car else {})

## Twice a second the recorder looks at everything around. A new fault in sight gets a picture of its own, one in 4 seconds, 150 at most.
func _watch(dt: float) -> void:
	_look -= dt; rec.t = _t
	if _look <= 0:
		_look = 0.5; var found := rec.look()
		if found and _t > _extra + 4.0 and _faults < 150: _extra = _t; _faults += 1; _shoot(", ".join(found))
	if _t > every * (_next_nr() + 1) or (_shots.is_empty() and _t > 3): _shoot()
func _next_nr() -> int: return _shots.size() - _faults

func _shoot(fault := "") -> void:
	var p: Vector3 = m.me.global_position if m.me else m.player.where(); var n := _shots.size() + 1; var road: String = m.traffic.street(m.traffic.nearest(p)[0]); var id := "%03d" % n
	_shots.append([id, p.x, -p.z, road, m.day.clock() if m.day else "", fault])
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw # the data are those of the very picture that was drawn
	var d := rec.moment(n); d["fault"] = fault
	var i: Image = get_viewport().get_texture().get_image() if DisplayServer.get_name() != "headless" else null; var folder := out
	for k: int in _saving.duplicate(): if WorkerThreadPool.is_task_completed(k): WorkerThreadPool.wait_for_task_completion(k); _saving.erase(k) # the engine keeps a finished task, and the picture in it, until somebody fetches it
	_saving.append(WorkerThreadPool.add_task(func() -> void:
		if i: i.save_jpg("%s/%s.jpg" % [folder, id], 0.85)
		var s := JSON.stringify(d); var f := FileAccess.open("%s/%s.json" % [folder, id], FileAccess.WRITE); f.store_string(s)
		f = FileAccess.open("%s/%s.js" % [folder, id], FileAccess.WRITE); f.store_string("got(" + s + ")"))) # a page on the disk may load .js, but not .json
	if n % 10 == 0: _page()

func _process(dt: float) -> void:
	rec.picture_drawn(dt)
	if Engine.get_process_frames() % 20: return
	var a := 0.0; var b := 0.0
	for e: int in _all: a += _all[e]; if _seen.has(e): b += _all[e]
	_label.text = "Tour of the main roads   %.1f of %.1f km   picture %d" % [b / 1000, a / 1000, _shots.size()] if drives else "A picture every %d seconds   %d so far" % [int(every), _shots.size()]

func _page() -> void:
	var a := 0.0; var b := 0.0
	for e: int in _all: a += _all[e]; if _seen.has(e): b += _all[e]
	var bad := {}; for w: String in rec.count: bad[w] = [rec.count[w], rec.where[w]]
	for f: String in _with: # what the parts found belongs here too
		var d0: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f + "/tour.json"))
		for w: String in d0.bad: var q: Array = bad.get_or_add(w, [0, []]); bad[w] = [q[0] + d0.bad[w][0], (q[1] + d0.bad[w][1]).slice(0, 40)]
	var d := JSON.stringify({ "km": b / 1000, "of": a / 1000, "minutes": _t / 60, "hops": _hops, "bad": bad, "shots": _shots })
	var f := FileAccess.open(out + "/index.html", FileAccess.WRITE); f.store_string(FileAccess.get_file_as_string("res://scripts/tour_page.html").replace("/*TOUR*/null", d.replace("</", "<\\/")))
	f = FileAccess.open(out + "/tour.json", FileAccess.WRITE); f.store_string(d)

func _exit_tree() -> void:
	for k: int in _saving: WorkerThreadPool.wait_for_task_completion(k)
	rec.close(); if _shots: _page()
func _finish() -> void:
	await _shoot(); for i in 30: await get_tree().process_frame
	_page(); print("TOUR ", JSON.stringify({ "minutes": snappedf(_t / 60, 0.1), "pictures": _shots.size(), "put_on": _hops, "bad": rec.count }))
	if m.args.has("quit"): get_tree().quit()
