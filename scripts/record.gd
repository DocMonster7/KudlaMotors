class_name Record
extends Logger
## What the game knows while the tour drives (scripts/tour.gd), so that a fault can be traced to its cause and not only seen in a picture.
##   001.json      beside each picture: camera, own car, traffic lights, every vehicle, person and thing in it with its box on the screen, and which place of the map each part of the picture shows
##   events.jsonl  each fault at the moment it happens: which, where, how much, who takes part and what they were about to do; errors of the engine too
##   trace.csv     the own car and the speed of the game, twice a second
## Coordinates are those of data/city: metres to the east, metres to the north.
const NAMES := ["drives", "knocked loose", "goes back to its lane"]
const POINTS := { "trees": 1, "lamps": 0, "poles": 0, "stops": 0, "lids": 0, "inlets": 0, "barricades": 0, "zebra": 0, "bays": 0 }
var m: Node
var out := ""
var t := 0.0
var count := {} ## fault -> how often
var where := {} ## fault -> the first places
var _open := {} ## what is wrong just now: said once, and how long it lasted when it ends
var _csv: FileAccess
var _ev: FileAccess
var _lock := Mutex.new()
var _said: Array = [] ## from the engine, may come from another thread
var _was_h := {}

func _init(main: Node, folder: String) -> void:
	m = main; out = folder; _ev = FileAccess.open(out + "/events.jsonl", FileAccess.WRITE); _csv = FileAccess.open(out + "/trace.csv", FileAccess.WRITE)
	_csv.store_line("t,x,y,height,compass,lane,s,of,km_h,want_km_h,why,at_the_line,edge_m,divider_m,slope_deg,fps,slowest_ms,draw_calls,memory_mb,video_mb,vehicles,wanted,people,squares_loading"); OS.add_logger(self)
func close() -> void: OS.remove_logger(self); _ev.flush(); _csv.flush()

func _log_error(function: String, file: String, line: int, code: String, rationale: String, _edit: bool, type: int, back: Array[ScriptBacktrace]) -> void:
	_lock.lock()
	if _said.size() < 200: _said.append([["error", "warning", "script error", "shader error"][type], rationale if rationale else code, "%s:%d %s" % [file, line, function], back[0].format() if back and not back[0].is_empty() else ""])
	_lock.unlock()
func _log_message(_text: String, _error: bool) -> void: pass

static func r(x: float, step := 0.01) -> float: return snappedf(x, step)
static func at(p: Vector3) -> Array: return [r(p.x), r(-p.z), r(p.y)]
static func compass(b: Basis) -> float: return r(fposmod(rad_to_deg(atan2(-b.z.x, b.z.z)), 360.0), 0.1)

## How it stands: how far a corner is over the edge of the road (minus: on it), how far from a divider (minus: in it), how high over the ground.
func stands(v: Vehicle) -> Dictionary:
	var h := v.half(); var e := -9.0; var s := 9.0; var w := 9.0; var worst := Vector3.ZERO
	for x: float in [-h.x, h.x]: for z: float in [-h.z, 0.0, h.z]:
		var p := v.global_transform * Vector3(x, 0, z); var q: float = m.city.edge(p.x, p.z); if q > e: e = q; worst = p
		s = minf(s, m.city.divider(p.x, p.z)); w = minf(w, m.city.edge(p.x, p.z, 1))
	return { "edge_m": r(e), "divider_m": r(s), "house_line_m": r(w), "worst_corner": at(worst), "over_ground_m": r(v.global_position.y - m.city.height(v.global_position.x, v.global_position.z)), "tilt_deg": r(rad_to_deg(v.global_basis.y.angle_to(Vector3.UP)), 0.1) }

func vehicle(v: Vehicle, c: Traffic.Car = null) -> Dictionary:
	var d := { "id": v.get_instance_id(), "kind": v.id, "at": at(v.global_position), "compass": compass(v.global_basis), "km_h": r(v.speed * 3.6, 0.1), "size": [r(v.half().x * 2), r(v.half().z * 2)] }; d.merge(stands(v))
	if c:
		var t_: Traffic = m.traffic
		d.merge({ "lane": c.path.lane, "turn_from": c.path.from if c.path.lane < 0 else -1, "next_lane": c.next, "s": r(c.s), "of": r(c.path.long), "want_km_h": r(c.want * 3.6, 0.1), "why": c.why, "at_the_line": t_._why.get(c, ""), "may_cross": c.go, "waits_s": r(c.since, 0.1), "stuck_s": r(c.stuck, 0.1), "aside_m": r(c.aside + c.lat), "state": NAMES[c.state] })
		if c.path.lane >= 0: d["red"] = t_.signals.red(c.path.lane)
		if c.run >= 0: d["bus_line"] = t_.buses.runs[c.run].id; d["leg"] = c.leg; d["dwell_s"] = r(c.dwell, 0.1)
	return d

func person(p: Person) -> Dictionary: return { "id": p.get_instance_id(), "at": at(p.where()), "state": ["walks", "falls", "gets up"][p.state], "on_road": p.on_road, "waits": p.waits, "held_s": r(p._held, 0.1), "edge_m": r(m.city.edge(p.where().x, p.where().z)), "divider_m": r(m.city.divider(p.where().x, p.where().z)) }

## Box on the screen as shares of its width and height, or nothing if it is not in the picture. What stands behind something else counts too.
func box(cam: Camera3D, o: Transform3D, h: Vector3, up: float) -> Array:
	var a := Vector2.INF; var b := -Vector2.INF; var size := m.get_viewport().get_visible_rect().size
	for x: float in [-h.x, h.x]: for y: float in [0.0, up]: for z: float in [-h.z, h.z]:
		var p := o * Vector3(x, y, z); if cam.is_position_behind(p): return []
		var q := cam.unproject_position(p) / size; a = a.min(q); b = b.max(q)
	return [] if b.x < 0 or b.y < 0 or a.x > 1 or a.y > 1 else [r(a.x, 0.001), r(a.y, 0.001), r(b.x, 0.001), r(b.y, 0.001)]

## Everything about this moment.
func moment(n: int) -> Dictionary:
	var cam := m.get_viewport().get_camera_3d(); var c := cam.global_position; var size := m.get_viewport().get_visible_rect().size; var t_: Traffic = m.traffic; var city: City = m.city
	var d := { "picture": n, "t": r(t), "clock": m.day.clock() if m.day else "", "version": ProjectSettings.get_setting("application/config/version", ""), "camera": { "at": at(c), "looks": [r(-cam.global_basis.z.x, 0.001), r(cam.global_basis.z.z, 0.001), r(-cam.global_basis.z.y, 0.001)], "fov": cam.fov, "size": [size.x, size.y] }, "speed": speed() }
	var own: Vector3 = m.me.global_position if m.me else m.player.where(); var l: int = t_.nearest(own)[0]; var i: Array = t_.info[l]
	d["street"] = { "name": t_.street(l), "lane": l, "from": i[0], "to": i[1], "rank": i[2], "width_m": i[3], "one_way": i[4], "street_nr": i[6] }
	if m.me: d["own"] = vehicle(m.me, t_.of(m.me))
	d["vehicles"] = []; for v: Traffic.Car in t_.cars:
		if v.v == m.me or v.v.global_position.distance_to(c) > 160: continue
		var q := vehicle(v.v, v); q["box"] = box(cam, v.v.global_transform, v.v.half(), v.v.half().y * 2); d.vehicles.append(q)
	d["people"] = []; for p: Person in m.get_tree().get_nodes_in_group("people"):
		if p == m.player or not p.visible or p.where().distance_to(c) > 80: continue
		var q := person(p); q["box"] = box(cam, Transform3D(Basis.IDENTITY, p.where() - Vector3(0, 0.9, 0)), Vector3(0.3, 0, 0.3), 1.7); d.people.append(q)
	d["lights"] = []; for s: Dictionary in t_.signals.all: if s.works and s.arms[0].end.distance_to(Vector2(own.x, own.z)) < 90: d.lights.append({ "name": s.name, "turn": s.now, "state": ["green", "amber", "all red"][s.state], "left_s": r(s.left, 0.1) })
	d["things"] = {}; var sq := city._square(c)
	for a in range(-1, 2): for b in range(-1, 2): for k: String in POINTS: for q: Array in city._in.get(sq + Vector2i(a, b), {}).get(k, []):
		var g := city.on_ground(q[POINTS[k]], -q[POINTS[k] + 1]); if g.distance_to(c) > 70 or cam.is_position_behind(g): continue
		var u := cam.unproject_position(g) / size; if u.x > 0 and u.y > 0 and u.x < 1 and u.y < 1: d.things.get_or_add(k, []).append([r(g.x), r(-g.z), r(u.x, 0.001), r(u.y, 0.001)])
	d["ground"] = [] # 25 by 15 points of the picture: which place of the map is there, how far from the edge of the road. Walls are not looked at
	for y in 15: for x in 25:
		var o := Vector2(x / 24.0, y / 14.0); var ray := cam.project_ray_normal(o * size); var hit := []; var far := 0.5
		while far < 250.0:
			var p := c + ray * far; var over := p.y - city.height(p.x, p.z)
			if over < 0.03: hit = [r(p.x, 0.1), r(-p.z, 0.1), r(city.edge(p.x, p.z), 0.1)]; break
			far += maxf(0.05, over * 0.6)
		d.ground.append(hit)
	return d

var _slow := 0.0
func picture_drawn(dt: float) -> void: _slow = maxf(_slow, dt * 1000)
func speed() -> Dictionary: return { "fps": Engine.get_frames_per_second(), "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "memory_mb": r(OS.get_static_memory_usage() / 1048576.0, 0.1), "video_mb": r(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1), "vehicles": m.traffic.cars.size(), "vehicles_wanted": m.traffic.goal, "people": m.crowd.all.size() if m.crowd else 0, "squares_loading": m.city.waiting() }

## A fault. key: the same one is written only once as long as it lasts. Says whether it is new.
func fault(what: String, key: String, p: Vector3, more: Dictionary) -> bool:
	var k := what + key; var new := not _open.has(k)
	if new:
		var cam := m.get_viewport().get_camera_3d(); count[what] = count.get(what, 0) + 1; var l: Array = where.get_or_add(what, []); if l.size() < 40: l.append([r(p.x, 0.1), r(-p.z, 0.1)])
		var e := { "t": r(t), "what": what, "nr": count[what], "at": at(p), "street": m.traffic.street(m.traffic.nearest(p)[0]), "far_from_camera_m": r(p.distance_to(cam.global_position), 0.1), "in_the_picture": cam.is_position_in_frustum(p + Vector3.UP) }
		e.merge(more); _ev.store_line(JSON.stringify(e)); _ev.flush(); _open[k] = [t, t, what, at(p)]
	else: _open[k][1] = t
	return new

## It is put somewhere else on purpose: that is not a jump.
func moved(_v: Vehicle) -> void: _was_h.clear()

## Twice a second: is something wrong? Gives back the new faults near enough to be seen.
func look() -> Array:
	var found := []; var t_: Traffic = m.traffic; var cam := m.get_viewport().get_camera_3d(); var cars := t_.cars
	var say := func(what: String, key: String, p: Vector3, more: Dictionary) -> void:
		if fault(what, key, p, more) and p.distance_to(cam.global_position) < 60 and cam.is_position_in_frustum(p + Vector3.UP): found.append(what)
	for i in cars.size():
		var c: Traffic.Car = cars[i]; var v := c.v; if c.fresh > 0 or not v.visible: continue
		var who := "own car" if v == m.me else "traffic"; var id := str(c.get_instance_id()); var p := v.global_position; var s := stands(v); var full := func() -> Dictionary: return { "vehicle": vehicle(v, c) }
		if s.edge_m > 0.3: say.call(who + " over the edge of the road by more than 0.3 m", id, p, full.call())
		if s.divider_m < -0.1: say.call(who + " in a divider by more than 0.1 m", id, p, full.call())
		if c.state == Traffic.DRIVE and absf(s.over_ground_m) > 0.35: say.call(who + " floats or sinks by more than 0.35 m", id, p, full.call())
		if s.tilt_deg > 30: say.call(who + " lies on its side", id, p, full.call())
		if c.state == Traffic.LOOSE: say.call(who + " knocked out of its lane", id, p, full.call())
		if c.stuck > 60: say.call(who + " stands for more than a minute without a red light", id, p, full.call())
		var was: Variant = _was_h.get(id); if was != null and was[1].distance_to(p) > maxf(6.0, 25.0 * (t - was[0])) and t - was[0] < 1.0: say.call(who + " jumps", id + str(t), p, { "vehicle": vehicle(v, c), "from": at(was[1]) })
		_was_h[id] = [t, p]
		for j in range(i + 1, cars.size()):
			var o: Traffic.Car = cars[j]; if o.fresh > 0 or not o.v.visible or o.v.global_position.distance_squared_to(p) > 200.0 or not v.touches(o.v, -0.05): continue
			say.call("two vehicles in each other" + (", one is the own car" if m.me in [v, o.v] else ""), id + "/" + str(o.get_instance_id()), (p + o.v.global_position) / 2, { "vehicle": vehicle(v, c), "other": vehicle(o.v, o) })
	for p: Person in m.get_tree().get_nodes_in_group("people"):
		if p == m.player or not p.visible: continue
		var q := p.where(); var id := str(p.get_instance_id())
		if p.state == Person.FALL: say.call("somebody was knocked down", id, q, { "person": person(p) })
		elif p.state == Person.WALK and not p.on_road and p.through == null and m.city.edge(q.x, q.z) < -1.0 and m.city.solid_at(q): say.call("somebody walks on the road beside a crossing", id, q, { "person": person(p) })
	if not m.city.solid_at(cam.global_position): say.call("the street is not loaded where the camera is", "", cam.global_position, speed())
	var near := cars.filter(func(c: Traffic.Car) -> bool: var h := c.v.half(); var q := c.v.global_transform.affine_inverse() * cam.global_position; return absf(q.x) < h.x and absf(q.z) < h.z and q.y > 0 and q.y < h.y * 2)
	if near: say.call("the camera is inside a vehicle", "", cam.global_position, { "vehicle": vehicle(near[0].v, near[0]) })
	if cam.global_position.y < m.city.height(cam.global_position.x, cam.global_position.z) + 0.2: say.call("the camera is under the ground", "", cam.global_position, {})
	if _slow > 100: say.call("a picture took longer than 100 ms", str(t), cam.global_position, { "ms": r(_slow, 0.1), "speed": speed() })
	for k: String in _open.keys(): if _open[k][1] < t - 0.9: var e: Array = _open[k]; _ev.store_line(JSON.stringify({ "t": r(t), "over": e[2], "since": r(e[0]), "lasted_s": r(e[1] - e[0], 0.1), "began_at": e[3] })); _open.erase(k)
	_lock.lock(); var l := _said; _said = []; _lock.unlock()
	for q: Array in l: say.call("engine: " + str(q[0]), str(q[1]) + str(q[2]), cam.global_position, { "text": q[1], "code": q[2], "from": q[3] })
	_line(); return found

func _line() -> void:
	var v: Vehicle = m.me; if not v: return
	var c: Traffic.Car = m.traffic.of(v); var s := stands(v); var q := speed(); var f := -v.global_basis.z; var p := at(v.global_position)
	_csv.store_line(",".join([r(t), p[0], p[1], p[2], compass(v.global_basis), c.path.lane if c else -1, r(c.s) if c else 0, r(c.path.long) if c else 0, r(v.speed * 3.6, 0.1), r(c.want * 3.6, 0.1) if c else 0, c.why if c else "", str(m.traffic._why.get(c, "")).replace(",", ";") if c else "", s.edge_m, s.divider_m, r(rad_to_deg(asin(clampf(f.y, -1, 1))), 0.1), q.fps, r(_slow, 0.1), q.draw_calls, q.memory_mb, q.video_mb, q.vehicles, q.vehicles_wanted, q.people, q.squares_loading].map(func(x: Variant) -> String: return str(x))))
	_slow = 0.0
