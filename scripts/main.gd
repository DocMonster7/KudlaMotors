extends Node3D
## The test drive. 1, 2, 3: auto, car, bus. For checks: godot -- --vehicle=car --drive --seconds=8 --shot=/path/picture.png
const FLEET := ["auto", "car", "bus"]
const CLOTHES := [
	{ "top": "b9975b", "legs": "b9975b" }, { "top": "c2185b", "legs": "c2185b", "skirt": 0.86, "skirt_colour": "c2185b", "pace": 1.05 }, { "top": "f4f1e8", "legs": "2f3e66" },
	{ "top": "2a9d8f", "legs": "f4f1e8", "skirt": 0.5, "pace": 1.15 }, { "top": "e76f51", "legs": "3b3b3b", "pace": 1.4 }, { "top": "f4f1e8", "legs": "f4f1e8", "skirt": 0.84, "skirt_colour": "f4f1e8", "hair": "8b8680", "pace": 0.9 },
	{ "top": "8e44ad", "legs": "8e44ad", "skirt": 0.86, "skirt_colour": "e2b13c", "pace": 1.1 }, { "top": "3f7fbf", "legs": "4a3a2c", "skin": "7d4f33" } ]
var cars := {}
var me: Vehicle
var cam := Chase.new()
var label := Label.new()
var args := {}
var _t := 0.0
var _frames: Array[float] = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args(): var k := a.trim_prefix("--").split("=", true, 1); args[k[0]] = k[1] if k.size() > 1 else "1"
	_keys(); _light()
	add_child(Track.new())
	for i in FLEET.size():
		var v := Vehicle.make(FLEET[i])
		v.add_to_group("vehicles")
		add_child(v)
		cars[FLEET[i]] = v
		v.put(home(i))
	for i in 16:
		var s := 1 if i % 2 else -1
		var z := -6.0 - i * 5.0
		var line: Array[Vector3] = [Vector3(6.2 * s, 0.15, z), Vector3(6.2 * s, 0.15, z - 14)]
		if i % 4 == 3: line = [Vector3(6.2, 0.15, z), Vector3(4.8, 0.15, z), Vector3(4.4, 0, z), Vector3(-4.4, 0, z), Vector3(-4.8, 0.15, z), Vector3(-6.2, 0.15, z), Vector3(-4.8, 0.15, z), Vector3(-4.4, 0, z), Vector3(4.4, 0, z), Vector3(4.8, 0.15, z)] # crosses the road
		add_child(Person.make(line, CLOTHES[i % CLOTHES.size()]))
	add_child(cam)
	label.position = Vector2(28, 22)
	label.add_theme_font_size_override("font_size", 26); label.add_theme_color_override("font_outline_color", Color("22252b")); label.add_theme_constant_override("outline_size", 9)
	var ui := CanvasLayer.new()
	ui.add_child(label); add_child(ui)
	take(args.get("vehicle", "auto"))

func home(i: int) -> Transform3D: return Transform3D(Basis(), Vector3(-2.2 + i * 5.2 if i < 2 else 9.5, 0.05, 12.0))

func take(id: String) -> void:
	if me: me.gas = 0; me.turn = 0; me.handbrake = true
	me = cars[id]; me.handbrake = false; cam.who = me; cam.jump()

func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.95, 0.7, 0); sun.light_energy = 0.78; sun.light_color = Color("fff1d6"); sun.shadow_enabled = true
	sun.shadow_normal_bias = 2.5; sun.shadow_bias = 0.06; sun.shadow_blur = 1.4; sun.directional_shadow_max_distance = 80; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color("8fd0f0")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color("cfe3f5"); e.ambient_light_energy = 0.42
	e.fog_enabled = true; e.fog_light_color = Color("bfe2f2"); e.fog_density = 0.0016
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)

func _keys() -> void:
	var map := { "gas": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "hand": [KEY_SPACE], "reset": [KEY_R], "view": [KEY_C], "one": [KEY_1], "two": [KEY_2], "three": [KEY_3] }
	for a in map:
		InputMap.add_action(a, 0.12)
		for k in map[a]: var e := InputEventKey.new(); e.physical_keycode = k; InputMap.action_add_event(a, e)
	for j in [["gas", JOY_AXIS_TRIGGER_RIGHT, 1], ["back", JOY_AXIS_TRIGGER_LEFT, 1], ["left", JOY_AXIS_LEFT_X, -1], ["right", JOY_AXIS_LEFT_X, 1]]:
		var e := InputEventJoypadMotion.new()
		e.axis = j[1]; e.axis_value = j[2]; InputMap.action_add_event(j[0], e)
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_A; InputMap.action_add_event("hand", b)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("one"): take("auto")
	elif e.is_action_pressed("two"): take("car")
	elif e.is_action_pressed("three"): take("bus")
	elif e.is_action_pressed("view"): cam.above = not cam.above
	elif e.is_action_pressed("reset"): # upright again on the spot; held with the handbrake: back to the start
		var f := -me.global_basis.z
		f.y = 0
		me.put(home(FLEET.find(me.id)) if Input.is_action_pressed("hand") else Transform3D(Basis.looking_at(f.normalized() if f.length() > 0.05 else Vector3.FORWARD), me.global_position + Vector3(0, 0.6, 0)))

func _physics_process(_dt: float) -> void:
	if args.has("drive"): me.gas = 0.8; me.turn = clampf((-2.2 - me.global_position.x) * 0.15 + me.global_basis.z.x * 1.5, -1, 1); return
	me.gas = Input.get_action_strength("gas") - Input.get_action_strength("back")
	me.turn = Input.get_action_strength("right") - Input.get_action_strength("left")
	me.handbrake = Input.is_action_pressed("hand")

func _process(dt: float) -> void:
	_t += dt
	label.text = "%s   %d km/h   gear %d\n%d pictures a second\n1 auto  2 car  3 bus   WASD or arrows   space handbrake   C view   R upright" % [me.spec.name, roundi(absf(me.speed) * 3.6), me.gear + 1, Engine.get_frames_per_second()]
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
