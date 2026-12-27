class_name Settings
## What the player has chosen. Kept in user://settings.cfg; anything not chosen yet has the value below.
const FILE := "user://settings.cfg"
const START := { "quality": 1, "far": 1, "shadows": 2, "traffic": 80, "people": 34, "full": false, "vsync": true, "limit": 0, "sound": 80, "mouse": 100, "upside": false, "view": 62, "minimap": true, "grading": true }
const SHADOWS := [[0, 0], [1024, 60], [2048, 120], [4096, 170]] ## size of the shadow picture, metres
const FAR := [4, 7, 9] ## squares of 128 m
static var now := START.duplicate()
static var main: Node ## the running game, for what can change at once

static func read() -> void:
	var f := ConfigFile.new()
	if f.load(FILE) != OK: return
	for k: String in START: var v: Variant = f.get_value("game", k, START[k]); if typeof(v) == typeof(START[k]): now[k] = v

static func write() -> void:
	var f := ConfigFile.new()
	for k: String in now: f.set_value("game", k, now[k])
	f.save(FILE)

static func choose(k: String, v: Variant) -> void: now[k] = v; apply(k); write()

static func apply(k := "") -> void:
	var all := k == ""; var w := main.get_viewport() as Viewport
	if all or k == "quality": w.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][now.quality]; w.scaling_3d_scale = [0.75, 1.0, 1.0][now.quality]
	if all or k == "far": City.see = FAR[now.far]
	if (all or k == "shadows") and main.day:
		var s: Array = SHADOWS[now.shadows]; var l: DirectionalLight3D = main.day.sky.sun
		main.day.shadows = s[0] > 0
		if s[0]: RenderingServer.directional_shadow_atlas_set_size(s[0], true); l.directional_shadow_max_distance = s[1]
	if (all or k == "traffic") and main.traffic: var n: int = 0 if "traffic" in main.city.hidden else now.traffic; if n != main.traffic.many: main.traffic.many = n; main.traffic.fit()
	if (all or k == "people") and main.crowd: var n: int = 0 if main.city.bare else now.people; if n != main.crowd.many: main.crowd.many = n; main.crowd.fit()
	if all or k == "full": DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if now.full else DisplayServer.WINDOW_MODE_WINDOWED)
	if all or k == "vsync": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if now.vsync else DisplayServer.VSYNC_DISABLED)
	if all or k == "limit": Engine.max_fps = now.limit
	if all or k == "sound": AudioServer.set_bus_volume_linear(0, now.sound / 100.0); AudioServer.set_bus_mute(0, now.sound == 0)
	if all or k == "grading": if main.picture: main.picture.visible = now.grading
	if (all or k == "minimap") and main.map: main.map.small_on = now.minimap
