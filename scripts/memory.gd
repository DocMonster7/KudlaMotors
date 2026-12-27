class_name Memory
extends Node
## The city goes on where it was: day and hour, the traffic of every road, the vehicles and people near the player, the traffic lights, what the player drove, took and left standing.
## Kept in user://city.cfg, once a minute and when one leaves. While the game is closed the city stands still. What is put up in build mode has a file of its own (scripts/builder.gd).
## A game with flags (--at, --hour, --tour, ...) neither reads nor writes it; --memory=user://other.cfg does, with that file.
const FILE := "user://city.cfg"
const FORM := 1 ## of the file; it goes up when an older game could not read it any more
const EVERY := 60.0 ## seconds
const MUST := { "date": TYPE_STRING, "hour": TYPE_FLOAT, "map": TYPE_STRING, "place": TYPE_TRANSFORM3D, "sits_in": TYPE_INT, "busy": TYPE_FLOAT, "vehicles": TYPE_ARRAY, "gone": TYPE_ARRAY } ## what every file has, and of which type
const NEAR := { "flow_hour": TYPE_FLOAT, "n": TYPE_PACKED_FLOAT32_ARRAY, "wait": TYPE_PACKED_FLOAT32_ARRAY, "cars": TYPE_ARRAY, "people": TYPE_ARRAY, "lights": TYPE_ARRAY } ## only good for the map it was written with
var main: Node
var file := "" ## nothing: this game is not kept
var old := {} ## the city as it was, nothing if there is none
var same := false ## it was kept with the map of this game
var ms := 0.0 ## how long the game stood still for it, for the checks
var _task := -1
var _due := EVERY
var _before := {} ## parking places that are empty in every game
static var _map := ""

func _init(m: Node, plays: bool) -> void:
	main = m; file = m.args.get("memory", FILE if plays and m.args.is_empty() else "")
	if file == "" or m.track: return
	for f: String in [file, file + ".new"]: if old.is_empty() and FileAccess.file_exists(f): old = _read(f)
	if old.is_empty() and FileAccess.file_exists(file): DirAccess.rename_absolute(file, file + ".bad") # broken, or from a newer game: never written over
	var here := map_mark(); same = not old.is_empty() and old.map == here
	if not same: for k: String in NEAR: old.erase(k)
	for q: Dictionary in old.get("vehicles", []) + old.get("cars", []): if q.line >= 0: Register.hold(q.line) # before anybody else takes their numbers

## Another map has other lanes: then only the day, the player and their vehicles are taken over.
static func map_mark() -> String:
	if _map == "": for f: String in ["city", "net", "flow", "buses", "footpaths", "things"]: _map += FileAccess.get_md5("res://data/city/%s.json" % f).left(8)
	return _map

static func _read(f: String) -> Dictionary:
	var c := ConfigFile.new(); var out := {}
	if c.load(f) != OK or not c.get_value("city", "form", 0) is int or c.get_value("city", "form", 0) != FORM: return {}
	for k: String in MUST: out[k] = c.get_value("city", k, null); if typeof(out[k]) != MUST[k]: return {}
	for k: String in NEAR: out[k] = c.get_value("near", k, null); if typeof(out[k]) != NEAR[k]: return {}
	if RegEx.create_from_string("^20[0-9]{2}-[01][0-9]-[0-3][0-9]$").search(out.date) == null or not (out.hour >= 0.0 and out.hour < 24.0) or not out.place.is_finite(): return {}
	if Register.rows.is_empty(): Register._read()
	for k: String in ["vehicles", "cars"]:
		out[k] = out[k].filter(func(q: Variant) -> bool: return q is Dictionary and q.get("id") is String and FileAccess.file_exists("res://data/vehicles/%s.json" % q.id) and q.get("line") is int and q.get("at") is Transform3D and q.at.is_finite())
		for q: Dictionary in out[k]: if q.line < 0 or q.line >= Register.rows.size() or Register.rows[q.line][1] != q.id: q.line = -1 # the list of vehicles is another one now
	return out

## Whoever follows an inhabitant while it is saved stands at their own place again afterwards; the streets there fill up anew.
## Everything but the traffic and the people, which take care of themselves: see keep() and again() in flow.gd, traffic.gd, signals.gd and crowd.gd.
func vehicles() -> void:
	_before = main.city.gone.duplicate()
	if old.is_empty(): return
	City.busy = clampf(old.busy, 0.0, 1.0)
	for k: Variant in old.gone: if k is Vector2i: main.city.gone[k] = true

## The vehicles of the player, where they left them. Gives back the one they sat in, or nothing.
func parked() -> Vehicle:
	var mine: Vehicle = null; var l: Array = old.get("vehicles", [])
	for i in l.size():
		var q: Dictionary = l[i]; var v: Vehicle = main.cars.get(q.id) if q.get("fleet") == true else null
		if not v: v = Vehicle.make(q.id); v.add_to_group("vehicles"); main.add_child(v)
		if q.line >= 0: v.register(q.line)
		v.put(_on_ground(q.at)); v.handbrake = true; v.freeze = not main.city.solid_at(v.global_position)
		if i == old.sits_in: mine = v
	return mine
## Not under the road, if its height is another one now.
func _on_ground(t: Transform3D) -> Transform3D:
	var y: float = main.city.height(t.origin.x, t.origin.z); if absf(t.origin.y - y) > 4.0: t = Transform3D(Basis(Vector3.UP, t.basis.get_euler().y), Vector3(t.origin.x, y + 0.3, t.origin.z))
	return t
## Where the player was. Where a wall stands now: nothing.
func place() -> Variant:
	if old.is_empty(): return null
	var p: Transform3D = _on_ground(old.place); return p if old.sits_in >= 0 or same or main.city.edge(p.origin.x, p.origin.z, 1) > 0.5 else null

## wait: the file is there when this comes back. Otherwise it is written beside the game, on another processor core.
func save(wait := true) -> void:
	if file == "" or not main.city or main.args.has("tour"): return
	_written(); var t0 := Time.get_ticks_usec(); var t: Traffic = main.traffic; var c := ConfigFile.new(); var l := []; var sits := -1; t.flow.wait()
	for v: Vehicle in get_tree().get_nodes_in_group("vehicles"):
		if v.towed or t.of(v): continue
		if v == main.me: sits = l.size()
		l.append({ "id": v.id, "line": v.line, "at": v.global_transform, "fleet": main.cars.get(v.id) == v })
	var date := "%04d-%02d-%02d" % [main.day.sky.tod.year, main.day.sky.tod.month, main.day.sky.tod.day] if main.day else str(main.date)
	var p: Transform3D = main.player._base if not main.player.away else main.follow._from; if main.player.state != Person.WALK: p.origin = _feet(main.player.where())
	var all := { "form": FORM, "date": date, "hour": main.day.sky.current_time if main.day else main.hour, "map": map_mark(), "place": main.me.global_transform if main.me else p, "sits_in": sits, "busy": City.busy, "vehicles": l, "gone": main.city.gone.keys().filter(func(k: Vector2i) -> bool: return not _before.has(k)) }
	for k: String in all: c.set_value("city", k, all[k])
	var near := { "flow_hour": t.flow.hour, "n": t.flow.n.duplicate(), "wait": t.flow._wait.duplicate(), "cars": [] if main.player.away else t.keep(), "people": [] if main.player.away else main.crowd.keep(), "lights": t.signals.keep() }
	for k: String in near: c.set_value("near", k, near[k])
	_task = WorkerThreadPool.add_task(_write.bind(c, file)); if wait: _written()
	_due = EVERY; ms = (Time.get_ticks_usec() - t0) / 1000.0
static func _write(c: ConfigFile, f: String) -> void: if c.save(f + ".new") == OK: DirAccess.rename_absolute(f + ".new", f) # so that there is a whole file at any time
func _written() -> void: if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task); _task = -1
func _exit_tree() -> void: _written()
func _feet(p: Vector3) -> Vector3: return Vector3(p.x, main.city.height(p.x, p.z) + 0.2, p.z)

## A new city, on the first day again. The old one is kept beside it as city.cfg.before.
func forget() -> void:
	_written()
	for f: String in [file + ".new", file]: if FileAccess.file_exists(f): DirAccess.rename_absolute(f, file + ".before")
	file = ""

func _process(dt: float) -> void:
	_due -= dt
	if _due < 0 and main.city and (main.traffic.flow._task < 0 or WorkerThreadPool.is_task_completed(main.traffic.flow._task)): save(false)
func _notification(what: int) -> void: if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree(): save()
