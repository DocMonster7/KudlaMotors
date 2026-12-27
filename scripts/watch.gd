class_name Watch
extends Node
## Nobody plays: the game goes from one inhabitant to the next by itself, from morning to evening, and writes down how fast the pictures come.
##   godot -- --watch=10 --speed=2      ten minutes, everything twice as fast; then the game closes. Results: --out=/folder/watch.json
## --evening: from seven in the evening on, those who go out; best with --date=2025-03-07, a Friday.
## --inside: looks from the side into autos and cars in which several people ride; best with --date=2025-03-09, a Sunday, when families go out for lunch.
const IN := [["in an auto", 5, 0, 99], ["in a car", 4, 0, 99]]
const OUT := [["a child out to eat with the family", 8, 0, 17], ["an adult out to eat", 8, 19, 59], ["to the club", 9, 21, 40], ["an old person out to eat", 8, 60, 99], ["home from the restaurant", -8, 0, 17], ["to the club", 9, 21, 40], ["home from the restaurant", -8, 19, 99], ["home from the club", -9, 21, 40]] ## what one calls it, to which kind of place (from there: -), youngest, oldest
const WHO := [["a child on foot", 1, 0, 14], ["an adult on a two-wheeler", 3, 19, 59], ["an old person on foot", 1, 60, 99], ["an adult by car", 4, 19, 59], ["a pupil or student by bus", 2, 6, 23], ["an old person driving", 3, 60, 99], ["somebody in an auto", 5, 6, 99], ["an adult on foot", 1, 19, 59], ["a child in an auto", 5, 6, 14], ["an old person by car", 4, 60, 99], ["an adult by bus", 2, 24, 99]] ## what one calls it, how they go, youngest, oldest
var LOOKS := 38.0 ## seconds with each; by bus twice that; --each=8 for a quick try, --pictures=/folder for one picture of each, which costs time
var main: Node
var rows := [] ## of each: who, hour, pictures
var _all := PackedFloat32Array(); var _ms := PackedFloat32Array(); var _jumps := []
var _left := 0.0; var _t := 0.0; var _i := 0; var _ready_ := false; var _last := 0
var _minutes := 10.0; var _hours := 0.0

func _init(m: Node) -> void:
	main = m; _out = m.args.has("evening"); _in = m.args.has("inside"); LOOKS = float(m.args.get("each", LOOKS)); _minutes = float(m.args.watch) if float(m.args.watch) > 0.0 else 10.0; process_priority = 200
	Engine.time_scale = clampf(float(m.args.get("speed", 1)), 0.25, 4.0) # the steps of the physics get longer, not more
func _ready() -> void: DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0; _next.call_deferred() # as fast as the computer can: that is what is measured

func _next() -> void:
	_row(); var f: Inhabitants = main.folk; var h: float = main.day.sky.current_time
	_hours = 12.5 / maxf(1.0, _minutes * 60.0 / (LOOKS * 1.25)); main.day.sky.current_time = (19.3 if _out else 12.2 if _in else 7.6) if _i == 0 else minf(h + (2.6 / maxf(1.0, _minutes * 60.0 / (LOOKS * 1.25)) if _in else 4.4 / maxf(1.0, _minutes * 60.0 / (LOOKS * 1.25)) if _out else _hours), 23.7 if _out else 14.9 if _in else 21.5); _ready_ = false; _left = 3.0
	await get_tree().process_frame; await get_tree().process_frame; f.start(int(main.traffic.now * 60.0)); _ready_ = true
## One who is on the way like this, with a good part of it before them.
func _pick() -> int:
	var f: Inhabitants = main.folk
	var list := OUT if _out else IN if _in else WHO; main.cam.beside = _in
	for go in list.size():
		var w: Array = list[_i % list.size()]; _i += 1; var l := []
		for p: int in f.trips:
			var t: Inhabitants.Trip = f.trips[p]; if (f.kind[t.b if w[1] > 0 else t.a] != absi(w[1]) if _out else t.how != w[1]) or f.drawn.has(p) or (f.now - t.t) / t.long > 0.35 or t.long < 5: continue
			var a := int(f.age(p)); if a < w[2] or a > w[3] or rows.any(func(r: Dictionary) -> bool: return r.p == p): continue
			if _in and f.along(p).filter(func(q: Array) -> bool: return q[2] == p).is_empty(): continue
			if not _out and w[1] == 2 and f.leg(p, t)[0] != 0 and f.legs(p, t).size() > 1 and f.legs(p, t)[0][0] == 1: continue
			l.append(p)
		if l: _kind = w[0]; return l[randi() % l.size()]
	_kind = "anybody"; return main.follow.anybody()
var _kind := ""; var _out := false; var _in := false

func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec(); var dt := (now - _last) / 1e6 if _last else 0.0; _last = now; if get_tree().paused: return
	_t += dt; _left -= dt
	if _ready_ and main.folk.ready():
		_ready_ = false; var t0 := Time.get_ticks_usec(); var p := _pick(); main.follow.start(p); var f: Inhabitants = main.folk; _jumps.append((Time.get_ticks_usec() - t0) / 1000.0); _left = LOOKS * (2.0 if f.trips.has(p) and f.trips[p].how == 2 else 1.0); _ms.clear()
		rows.append({ "p": p, "kind": _kind, "name": f.title(p), "age": int(f.age(p)), "at": main.day.clock(), "jump_ms": roundi(_jumps[-1]), "script_ms": 0.0, "physics_ms": 0.0, "n": 0 }); print("WATCH ", main.day.clock(), "  ", _kind, ": ", f.title(p), ", ", rows[-1].age); _settle = 1.5; return
	if rows.is_empty() or rows[-1].has("fps"): return
	_settle -= dt; if _settle > 0: return # the leap across the city itself is counted apart
	_ms.append(dt * 1000.0); _all.append(dt * 1000.0); var r: Dictionary = rows[-1]; r.script_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0; r.physics_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0; r.n += 1; r.cars = main.traffic.cars.size(); r.people = main.crowd.all.size(); r.stage = main.follow.stage; r.ended = main.follow.ended
	if main.args.has("pictures") and not r.has("shot") and _left < LOOKS * 0.35: r.shot = true; get_viewport().get_texture().get_image().save_jpg("%s/%02d.jpg" % [main.args.pictures, rows.size()], 0.85)
	if _t > _minutes * 60.0: _finish()
	elif _left < 0.0 or main.follow.who < 0 or (main.follow.stage == Follow.STAYS and main.follow._enters <= 0.0 and _left < LOOKS * 0.8): _next()
var _settle := 0.0

static func fps(ms: PackedFloat32Array) -> Array: # average, 1 % low, 0.1 % low
	var a := ms.duplicate(); a.sort(); var out := []
	for n: int in [a.size(), maxi(1, a.size() / 100), maxi(1, a.size() / 1000)]:
		var s := 0.0; for i in n: s += a[a.size() - 1 - i]
		out.append(snappedf(1000.0 * n / maxf(s, 0.001), 0.1))
	return out
func _row() -> void:
	if rows.is_empty() or rows[-1].has("fps") or _ms.is_empty(): return
	var r: Dictionary = rows[-1]; r.fps = fps(_ms); var a := _ms.duplicate(); a.sort(); r.most_ms = snappedf(a[-1], 0.1); r.script_ms = snappedf(r.script_ms / r.n, 0.01); r.physics_ms = snappedf(r.physics_ms / r.n, 0.01)
func _finish() -> void:
	set_process(false); _row(); var a := _all.duplicate(); a.sort(); var R := RenderingServer
	var d := { "speed": Engine.time_scale, "minutes": snappedf(_t / 60.0, 0.1), "pictures": _all.size(), "fps": fps(_all), "median_ms": a[a.size() / 2], "over_16_7_ms": snappedf(100.0 * Array(a).filter(func(x: float) -> bool: return x > 16.7).size() / a.size(), 0.01), "over_33_ms": Array(a).filter(func(x: float) -> bool: return x > 33.3).size(), "most_ms": a[-1], "jump_ms_most": _jumps.max(), "chip": R.get_video_adapter_name(), "size": str(DisplayServer.window_get_size()), "video_mb": R.get_rendering_info(R.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, "settings": Settings.now, "people": rows }
	print("RESULT ", JSON.stringify(d.merged({ "people": rows.size() }, true)))
	if main.args.has("out"): var f := FileAccess.open(main.args.out, FileAccess.WRITE); f.store_string(JSON.stringify(d, " ")); f.close()
	get_tree().quit()
