extends Node3D
## The game: Mangaluru with traffic and people, or the test track (T, or --track). Walk, run, get in, drive, get out. 1 to 0 put you straight into a vehicle.
## For checks: godot -- --vehicle=car --drive --seconds=8 --shot=/path/picture.png --at=x,z --info
const FLEET := ["auto", "car", "bus", "lorry", "taxi", "mpv", "hatchback", "sedan", "police", "ambulance", "van", "truck", "bike", "scooter", "bus-express", "bus-state"] ## parked at the start
var fleet: Array = FLEET ## only one car while the game shows roads only: something of the right size to judge them by
static var track_next := false ## T changes between the city and the test track
var cars := {}
var me: Vehicle ## what you drive, nothing while you are on foot
var player: Player
var cam := Chase.new()
var label := Label.new()
var args := {}
var city: City
var traffic: Traffic
var crowd: Crowd
var folk: Inhabitants
var follow: Follow
var papers: Papers
var info: Info
var picture: Look
var map: CityMap
var menu: Menu
var running := true ## false while the start screen shows the city
static var straight := false ## no start screen after a change of place
var builder: Builder
var day: Day
var memory: Memory
var date := Day.FIRST ## when the game begins
var hour := 9.5
var look := Theme.new()
var start := Vector3(0.6, 0, 9.5)
var _seen := Vector3.ZERO ## what the start screen looks at
var track := false
var _homes: Array[Transform3D] = []
var _help := true
var _slow := 0.0
var _t := 0.0
var _frames: Array[float] = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args(): var k := a.trim_prefix("--").split("=", true, 1); args[k[0]] = k[1] if k.size() > 1 else "1"
	track = args.has("track") or track_next; Settings.main = self
	var plays := DisplayServer.get_name() != "headless" and not args.has("seconds") ## somebody sits there; otherwise it is a check or a picture
	if plays: Settings.read()
	Register.fresh() # after a change of place those of the old one are gone
	memory = Memory.new(self, plays); add_child(memory); var old := memory.old
	date = str(args.get("date", old.get("date", date))); hour = float(args.get("hour", old.get("hour", hour)))
	_keys(); _light()
	look.default_font = load("res://fonts/lilita-one.ttf")
	if track: add_child(Track.new())
	else:
		city = City.new(); add_child(city)
		traffic = Traffic.new(city)
		if city.bare and DisplayServer.get_name() != "headless" and not args.has("vehicle"): fleet = ["car"] ## the checks still try all of them
		City.busy = City.taken_at(hour); _park(); memory.vehicles()
		if args.has("at"): var q: PackedFloat64Array = args.at.split_floats(","); start = Vector3(q[0], 0, q[1])
		start.y = city.height(start.x, start.z) + 0.2; var was: Variant = memory.place(); _seen = was.origin if was != null else start; city.fetch(_seen)
	for i in fleet.size():
		var v := Vehicle.make(fleet[i])
		v.add_to_group("vehicles")
		add_child(v)
		cars[fleet[i]] = v
		v.put(home(i)); v.handbrake = true
	if track:
		for i in 16:
			var s := 1 if i % 2 else -1
			var z := -6.0 - i * 5.0
			var line: Array[Vector3] = [Vector3(6.2 * s, 0.15, z), Vector3(6.2 * s, 0.15, z - 14)]
			if i % 4 == 3: line = [Vector3(6.2, 0.15, z), Vector3(4.8, 0.15, z), Vector3(4.4, 0, z), Vector3(-4.4, 0, z), Vector3(-4.8, 0.15, z), Vector3(-6.2, 0.15, z), Vector3(-4.8, 0.15, z), Vector3(-4.4, 0, z), Vector3(4.4, 0, z), Vector3(4.8, 0.15, z)] # crosses the road
			add_child(Person.make(line, i))
	player = Player.enter(_seen if city else start, 21)
	add_child(player); add_child(cam)
	player._base.basis = Basis.looking_at(_ahead) if not city or memory.place() == null else Basis(Vector3.UP, memory.place().basis.get_euler().y); player._before = player._base
	label.position = Vector2(28, 22); label.theme = look; label.size.x = 760; label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_font_size_override("font_size", 23); label.add_theme_color_override("font_outline_color", Color("22252b")); label.add_theme_constant_override("outline_size", 8)
	var ui := CanvasLayer.new()
	ui.add_child(label); add_child(ui)
	if not args.has("raw"): picture = Look.new(); add_child(picture)
	info = Info.new(self); add_child(info); info.visible = args.has("info")
	builder = Builder.new(self); add_child(builder)
	if args.has("vehicle") or args.has("drive"):
		if city and args.has("drive"): city.who = player; traffic.who = player; _bring(cars[args.get("vehicle", "car")])
		take(args.get("vehicle", "car"))
	else: cam.who = player; cam.jump()
	if city: var mine := memory.parked(); if mine: get_in(mine)
	if city:
		city.who = player; traffic.who = player; add_child(traffic)
		var empty := city.bare and DisplayServer.get_name() != "headless" ## the checks still try the people
		if "traffic" in city.hidden: traffic.many = 0
		elif plays: traffic.many = Settings.now.traffic
		traffic.now = traffic.flow.day_of(date) * 24 + hour
		if args.has("cars"): traffic.many = int(args.cars)
		folk = Inhabitants.new(traffic); traffic.folk = folk; folk.start(int(traffic.now * 60.0)); folk.wait()
		crowd = Crowd.new(city); crowd.folk = folk; crowd.who = player; crowd.traffic = traffic; traffic.crowd = crowd; add_child(crowd); add_child(Street.new(city, traffic))
		if empty: crowd.many = 0
		elif plays: crowd.many = Settings.now.people
		if args.has("people"): crowd.many = int(args.people)
		if memory.same and traffic.flow.again(old.flow_hour, old.n, old.wait): traffic.signals.again(old.lights); if traffic.many > 0: traffic.again(old.cars)
		for i in 60: folk.look(Vector2(player.where().x, player.where().z), Traffic.REACH) # who passes here
		traffic.fill(traffic.cars.is_empty()); crowd.fill(old.get("people", []) if crowd.many > 0 else [])
	if city: map = CityMap.new(self); add_child(map); if not plays: map.small_on = args.has("minimap")
	menu = Menu.new(self); add_child(menu)
	if city: follow = Follow.new(self, folk); add_child(follow); papers = Papers.new(folk, look); ui.add_child(papers)
	if city and (args.has("tour") or args.has("shots")): add_child(Tour.new(self))
	if plays: Settings.apply(); if not args.has("watch"): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if city and args.has("watch"): add_child(Watch.new(self))
	if plays and not straight and args.is_empty(): run(false); menu.open("start")
	straight = false
	if args.has("menu"): _show.call_deferred(args.menu)

func _show(page: String) -> void: # for pictures: --menu=start, pause, settings, credits or map
	if page == "map":
		map.open(); map._scale = float(args.get("zoom", 1.6)); get_tree().paused = false; return
	if page == "start": run(false)
	menu.open(page)

func run(yes: bool) -> void:
	running = yes; label.visible = yes; cam.set_process(yes)
	if yes: cam.jump()
	_help_for = 30.0
func change_place() -> void: memory.save(); track_next = not track; straight = true; get_tree().reload_current_scene.call_deferred()
func restart() -> void: memory.save(); straight = false; get_tree().reload_current_scene.call_deferred()
func anew() -> void: memory.forget(); straight = true; get_tree().reload_current_scene.call_deferred()
func quit() -> void: memory.save(); get_tree().quit()
var _help_for := 30.0 ## seconds until the text about the keys goes by itself

## Places for the parked vehicles: at the left edge of the widest two-way street near the middle of the map.
func _park() -> void:
	var l: Array = []
	for i in traffic.lanes.size():
		var q: Array = traffic.info[i]; var p := traffic.lanes[i]
		if q[2] > 2 or p.long < 35: continue
		l.append([p.p[p.p.size() / 2].length(), i])
	l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for k: Array in l:
		var i: int = k[1]; var p := traffic.lanes[i]; var s := 12.0
		while s < p.long - 9 and _homes.size() < fleet.size():
			var long: float = 13.0 if fleet[_homes.size()].begins_with("bus") else 8.0 if fleet[_homes.size()] == "truck" else 6.0
			var q := traffic._point(p, s + long / 2); var d := (traffic._point(p, s + long / 2 + 1) - traffic._point(p, s + long / 2 - 1)).normalized(); var side := Vector2(d.y, -d.x); var out := 1.0
			while out < 11.0 and city.edge(q.x + side.x * out, q.y + side.y * out) < 2.65: out += 0.25
			var at := q + side * out
			if s + long < p.long - 9 and not _free_at(at, d, long): s += 3; continue
			if s + long < p.long - 9: _homes.append(Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y)), city.on_ground(at.x, at.y) + Vector3(0, 0.06, 0))); city.keep_free(at, long / 2 + 1.0)
			if _homes.size() == mini(2, fleet.size()): var w := at + side * 1.6; start = Vector3(w.x, 0, w.y); _ahead = Vector3(d.x, 0, d.y)
			s += long
		if _homes.size() >= fleet.size(): return

func _free_at(at: Vector2, d: Vector2, long: float) -> bool: ## beside the street: off the road, off the footpath, away from houses, on even ground
	if _homes.any(func(h: Transform3D) -> bool: return Vector2(h.origin.x, h.origin.z).distance_to(at) < long + 1.0): return false
	var y := city.height(at.x, at.y)
	for k: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
		var p := at + d * long * k; var h := city.height(p.x, p.y)
		if city.edge(p.x, p.y) < 2.4 or city.edge(p.x, p.y, 1) < 1.45 or absf(h - y) > 0.12 * long * absf(k) + 0.1 or _footpath_near(p): return false
	return true

func _footpath_near(at: Vector2) -> bool: ## people walk there: nothing is parked in their way
	for l: Array in city.walks.slice(0, city.footpaths): for i in range(0, l.size() - 3, 2):
		if Geometry2D.get_closest_point_to_segment(at, Vector2(l[i], -l[i + 1]), Vector2(l[i + 2], -l[i + 3])).distance_to(at) < 2.6: return true
	return false

func home(i: int) -> Transform3D:
	if city: return _homes[i]
	return Transform3D(Basis(), Vector3([-2.2, 3.0, 9.5][i], 0.05, 12.0)) if i < 3 else Transform3D(Basis(Vector3.UP, PI), Vector3(17 + (i - 4) * 4.6, 0.05, 20))

func take(id: String) -> void:
	if city and not cars[id].driven and cars[id].global_position.distance_to(player.where() if not me else me.global_position) > 60: _bring(cars[id])
	get_in(cars[id])

## A vehicle that stands far away is put on the nearest lane, so that nobody has to walk back.
func _bring(v: Vehicle) -> void:
	var at := player.where() if not me else me.global_position; var n := traffic.nearest(at); var p := traffic.lanes[n[0]]; var q := Vector2(at.x, at.z); var best := INF; var s := 0.0
	for i in int(p.long): var d := traffic._point(p, i).distance_squared_to(q) + (400.0 if traffic._on[n[0]].any(func(c: Traffic.Car) -> bool: return absf(c.s - i) < 9.0) else 0.0); if d < best: best = d; s = i
	var a := traffic._point(p, s); var d := (traffic._point(p, s + 1) - traffic._point(p, s - 1)).normalized()
	v.freeze = false; v.put(Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y)), city.on_ground(a.x, a.y) + Vector3(0, 0.1, 0)))

func get_in(v: Vehicle) -> void:
	if v.towed: traffic.give(v)
	v.freeze = false
	player.get_in(v)
	if player.vehicle: me = v; cam.who = v; cam.jump()

## One of the vehicles parked in front of the houses becomes a real one.
func _take_parked() -> void:
	var q := city.take_parked(player._base.origin)
	if q.is_empty(): return
	var v := Vehicle.make(q[0]); v.register(q[2]); v.add_to_group("vehicles"); add_child(v); v.put(q[1].translated(Vector3(0, 0.05, 0))); v.handbrake = true; get_in(v)

func get_out() -> void:
	if not player.get_out(): return
	me = null; cam.who = player; cam.jump()

func _light() -> void:
	if not track and not args.has("plain"): day = Day.new(self); add_child(day); return
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.95, 0.7, 0); sun.light_energy = 0.78; sun.light_color = Color("fff1d6"); sun.shadow_enabled = true
	sun.shadow_normal_bias = 2.5; sun.shadow_bias = 0.06; sun.shadow_blur = 1.4; sun.directional_shadow_max_distance = 90; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color("8fd0f0")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color("cfe3f5"); e.ambient_light_energy = 0.42
	e.fog_enabled = true; e.fog_light_color = Color("bfe2f2"); e.fog_density = 0.0016
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)

func _keys() -> void:
	if InputMap.has_action("gas"): return # known since the first scene
	var map := { "gas": [KEY_W], "back": [KEY_S], "left": [KEY_A], "right": [KEY_D], "hand": [KEY_SPACE], "run": [KEY_SHIFT], "door": [KEY_E, KEY_F], "reset": [KEY_R], "view": [KEY_C], "free": [KEY_ESCAPE], "info": [KEY_F3], "help": [KEY_F1, KEY_H], "build": [KEY_B], "map": [KEY_M], "track": [KEY_T], "horn": [KEY_G], "hour": [KEY_N], "people": [KEY_P], "papers": [KEY_I],
		"look_left": [KEY_LEFT], "look_right": [KEY_RIGHT], "look_up": [KEY_UP], "look_down": [KEY_DOWN] }
	for a in map:
		InputMap.add_action(a, 0.12)
		for k in map[a]: var e := InputEventKey.new(); e.physical_keycode = k; InputMap.action_add_event(a, e)
	for j in [["gas", JOY_AXIS_TRIGGER_RIGHT, 1], ["back", JOY_AXIS_TRIGGER_LEFT, 1], ["left", JOY_AXIS_LEFT_X, -1], ["right", JOY_AXIS_LEFT_X, 1], ["look_left", JOY_AXIS_RIGHT_X, -1], ["look_right", JOY_AXIS_RIGHT_X, 1], ["look_up", JOY_AXIS_RIGHT_Y, -1], ["look_down", JOY_AXIS_RIGHT_Y, 1], ["ahead", JOY_AXIS_LEFT_Y, -1], ["behind", JOY_AXIS_LEFT_Y, 1]]:
		if not InputMap.has_action(j[0]): InputMap.add_action(j[0], 0.12)
		var e := InputEventJoypadMotion.new()
		e.axis = j[1]; e.axis_value = j[2]; InputMap.action_add_event(j[0], e)
	for j in [["hand", JOY_BUTTON_A], ["run", JOY_BUTTON_B], ["door", JOY_BUTTON_Y], ["view", JOY_BUTTON_RIGHT_STICK], ["map", JOY_BUTTON_BACK], ["free", JOY_BUTTON_START], ["horn", JOY_BUTTON_LEFT_STICK]]:
		var b := InputEventJoypadButton.new()
		b.button_index = j[1]; InputMap.action_add_event(j[0], b)

func _unhandled_input(e: InputEvent) -> void:
	if not running: return
	if follow and e.is_action_pressed("people") and not builder.on: follow.start(follow.anybody()); return
	if follow and follow.who >= 0:
		if e.is_action_pressed("papers"): _papers = not _papers; return
		if e.is_action_pressed("door") or e.is_action_pressed("reset"): follow.stop(); return
		if e.is_action_pressed("hour"): follow.skip(); return
		if e.is_action_pressed("build") or e.is_action_pressed("horn") or e.is_action_pressed("track") or e is InputEventKey and e.physical_keycode >= KEY_0 and e.physical_keycode <= KEY_9: return
	if e.is_action_pressed("free") and builder.on: builder.toggle()
	elif e.is_action_pressed("free"): menu.pause()
	elif e.is_action_pressed("map") and map and not builder.on: map.open()
	elif e.is_action_pressed("info"): info.visible = not info.visible
	elif e.is_action_pressed("build"): builder.toggle()
	elif builder.on: return
	elif e.is_action_pressed("help"): _help = not _help; _help_for = INF
	elif e.is_action_pressed("horn") and me: me.honk()
	elif e.is_action_pressed("hour") and day: day.on_hour(24 if e is InputEventKey and e.shift_pressed else 1)
	elif e.is_action_pressed("track"): change_place()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e.is_action_pressed("door"):
		if me: get_out()
		elif player.near(): get_in(player.near())
		elif city and player.state == Person.WALK: _take_parked()
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode >= KEY_0 and e.physical_keycode <= KEY_9: if (e.physical_keycode - KEY_0 + 9) % 10 < fleet.size(): take(fleet[(e.physical_keycode - KEY_0 + 9) % 10])
	elif e.is_action_pressed("view"): cam.above = not cam.above
	elif e.is_action_pressed("reset") and not me: _to_start() # on foot: back to the start
	elif e.is_action_pressed("reset"): # upright again on the spot; held with the handbrake: back to the start
		var f := -me.global_basis.z
		f.y = 0
		me.put(home(fleet.find(me.id)) if Input.is_action_pressed("hand") else Transform3D(Basis.looking_at(f.normalized() if f.length() > 0.05 else Vector3.FORWARD), me.global_position + Vector3(0, 0.6, 0)))

func _to_start() -> void:
	if city: city.fetch(start)
	player.put(start)

func _physics_process(dt: float) -> void:
	if city: _far_ones(dt)
	if not running or player.away: player.go = Vector3.ZERO; return
	if me: me.listen(dt)
	if builder.on: player.go = Vector3.ZERO; if me: me.gas = 0.0; me.turn = 0.0; me.handbrake = true
	if builder.on: return
	if not me:
		var ahead := Input.get_action_strength("gas") + Input.get_action_strength("ahead") - Input.get_action_strength("back") - Input.get_action_strength("behind")
		player.go = (Basis(Vector3.UP, cam.yaw) * Vector3(Input.get_action_strength("right") - Input.get_action_strength("left"), 0, -ahead)).limit_length()
		player.run = Input.is_action_pressed("run")
		return
	if args.has("drive") and city: _steer(); return
	if args.has("tour"): return
	if args.has("drive"): me.gas = 0.8; me.turn = clampf((-2.2 - me.global_position.x) * 0.15 + me.global_basis.z.x * 1.5, -1, 1); return
	me.gas = Input.get_action_strength("gas") - Input.get_action_strength("back")
	me.turn = Input.get_action_strength("right") - Input.get_action_strength("left")
	me.handbrake = Input.is_action_pressed("hand")

## Vehicles far from the solid squares are held still, or they would fall through the ground that is not there.
func _far_ones(dt: float) -> void:
	_slow -= dt
	if _slow > 0: return
	_slow = 0.25
	for v: Vehicle in get_tree().get_nodes_in_group("vehicles"): if not v.towed and not v.driven: v.freeze = not city.solid_at(v.global_position)
	if me: city.who = me
	else: city.who = player._body

var _lane := -1
var _s := 0.0
var _stood := 0.0
var _push := 0.0
## For the checks and the pictures: drives by itself along the lanes, like somebody at the wheel.
func _steer() -> void:
	var at := Vector2(me.global_position.x, me.global_position.z)
	if _lane < 0: # the nearest lane that goes the way the vehicle looks
		var best := INF; var z := Vector2(-me.global_basis.z.x, -me.global_basis.z.z)
		for i in traffic.lanes.size():
			var l := traffic.lanes[i]; if l.p[0].distance_to(at) > l.long + 20: continue
			for s in range(0, int(l.long), 3): var d := traffic._point(l, s).distance_to(at) + (30.0 if (traffic._point(l, s + 1.0) - traffic._point(l, s)).dot(z) < 0 else 0.0); if d < best: best = d; _lane = i; _s = s
	var p := traffic.lanes[_lane]
	while _s < p.long and traffic._point(p, _s).distance_to(at) < 5.0 + absf(me.speed) * 0.45: _s += 0.5
	if _s >= p.long:
		var o: Array = traffic.info[_lane][7]; var best: Array = o[0]
		for q: Array in o: if traffic.info[int(q[0])][2] < traffic.info[int(best[0])][2] or (q[1] == 0 and best[1] != 0 and traffic.info[int(q[0])][2] == traffic.info[int(best[0])][2]): best = q
		_lane = int(best[0]); _s = 0.0; p = traffic.lanes[_lane]
	var g := traffic._point(p, _s); var d := me.to_local(Vector3(g.x, me.global_position.y, g.y))
	var bend := atan2(d.x, -d.z); var want := clampf(13.0 - absf(bend) * 14.0, 3.5, 13.0)
	for h: Array in traffic.cars.map(func(c: Traffic.Car) -> Array: return [c.v.global_position, c.v.speed]) + traffic._things.filter(func(h: Array) -> bool: return h[3] != me): var q := me.to_local(h[0]); if q.z < 0 and q.z > -22 and absf(q.x) < 2.0: want = minf(want, maxf(0.0, (-q.z - 6.5) * 0.6))
	_stood = _stood + get_physics_process_delta_time() if absf(me.speed) < 0.3 else 0.0
	if _stood > 4: _stood = 0.0; _push = 4.0 # everybody waits for everybody: goes first, and round it
	_push -= get_physics_process_delta_time()
	if _push > 0: want = 4.0; bend += 0.25
	me.turn = clampf(bend * 2.6, -1, 1); me.gas = clampf((want - me.speed) * 0.5, -1, 0.9)

func _where() -> String:
	if Engine.get_process_frames() % 40 == 0: var n := traffic.nearest(me.global_position if me else player.where()); _road = traffic.street(n[0]) if n[1] < 25 else ""
	return _road
var _road := ""
var _papers := true ## of whoever is followed
var _ahead := Vector3.FORWARD ## where one looks at the start

func _process(dt: float) -> void:
	if folk: folk.run_to(traffic.now)
	if folk and follow: follow.still_here()
	if folk: var at_ := player.where() if not me else me.global_position; folk.look(Vector2(at_.x, at_.z), Traffic.REACH)
	_t += dt; _help_for -= dt; if _help_for < 0: _help = false; _help_for = INF
	if not running: # the start screen: round the place, seen from above
		var c := (_seen if city else start) + Vector3(0, 7, 0); cam.fov = 55; cam.global_position = c + Vector3(sin(_t * 0.05) * 62, 24, cos(_t * 0.05) * 62); cam.look_at(c)
		cam.h_offset = -14
	else: cam.h_offset = 0.0
	var near := player.near()
	var say := "%s   %d km/h   gear %d" % [me.title(), roundi(absf(me.speed) * 3.6), me.gear + 1] if me else "On foot%s" % ("   E  get in: " + near.title() if near else "")
	if follow and follow.who >= 0: say = follow.says()
	if papers: papers.show_of(follow.who if _papers and not builder.on else -1, follow.line())
	if city: var w := _where(); say += "\n" + w + ("   " if w else "") + (day.clock() if day else "") + ("\n" + day.date(traffic.flow) if day else "")
	if _help and follow and follow.who >= 0: say += "\nP somebody else   E back to yourself   N on to when they leave   I papers   mouse look   wheel nearer   C from above   F1 hide this\nMap: Mangalore OSS, © OpenStreetMap contributors"
	elif _help: say += ("\nWASD drive   space handbrake   E get out   R upright   G horn" if me else "\nWASD walk   shift run   E get in") + "   mouse look   wheel nearer   C from above\n" + ("1 the car" if fleet.size() == 1 else "1 to 0 a vehicle") + "   B build   N an hour later   P follow somebody   T %s   F3 info   F1 hide this   M map   Esc menu\nMap: Mangalore OSS, © OpenStreetMap contributors" % ("test track" if city else "city")
	label.text = say
	if args.has("clean"): label.hide()
	if args.has("look"): # for pictures of people: godot -- --look=3 --seconds=2 --shot=...
		var p: Vector3 = get_tree().get_nodes_in_group("people")[int(args.look)].where()
		cam.set_process(false); cam.fov = 40; cam.global_position = p + Vector3(-1.4 * signf(p.x), 0.5, -3.4); cam.look_at(p + Vector3(0, 0.05, 0))
	if args.has("eye"): # any picture: --eye=x,y,z,to x,to y,to z
		var e: PackedFloat64Array = args.eye.split_floats(",")
		cam.set_process(false); cam.fov = 55; var y0 := city.height(e[0], e[2]) if city else 0.0; var y1 := city.height(e[3], e[5]) if city else 0.0; cam.global_position = Vector3(e[0], e[1] + y0, e[2]); cam.look_at(Vector3(e[3], e[4] + y1, e[5]))
	if args.has("seconds"):
		if _t > 2: _frames.append(dt)
		if _t > float(args.seconds): set_process(false); _end()

func _end() -> void:
	await RenderingServer.frame_post_draw
	if args.has("shot"): get_viewport().get_texture().get_image().save_png(args.shot)
	_frames.sort()
	var sum := 0.0
	for f in _frames: sum += f
	print("RESULT ", JSON.stringify({ "chip": RenderingServer.get_video_adapter_name(), "fps": snappedf(_frames.size() / maxf(sum, 0.001), 0.1), "slowest_1_in_100_ms": snappedf(_frames[int(_frames.size() * 0.99)] * 1000, 0.1), "draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), "video_mb": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, "size": str(get_viewport().get_visible_rect().size) }))
	get_tree().quit()
