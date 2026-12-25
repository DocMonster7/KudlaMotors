class_name Info
extends CanvasLayer
## What the game is doing, as in other games: F3 switches it on and off. Off, it costs nothing.
var main: Node
var _text := Label.new()
var _graph := Control.new()
var _ms := PackedFloat32Array() ## the last 1000 pictures
var _i := 0
var _t := 0.0
var _low := [0.0, 0.0, 0.0]

func _init(m: Node) -> void:
	main = m; layer = 5; visible = false
	var back := PanelContainer.new(); var s := StyleBoxFlat.new()
	s.bg_color = Color(0.06, 0.07, 0.09, 0.72); s.set_corner_radius_all(8); s.set_content_margin_all(12); back.add_theme_stylebox_override("panel", s)
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT); back.grow_horizontal = Control.GROW_DIRECTION_BEGIN; back.position += Vector2(-16, 16)
	var box := VBoxContainer.new(); _text.add_theme_font_size_override("font_size", 17); _text.add_theme_font_override("font", SystemFont.new()); (_text.get_theme_font("font") as SystemFont).font_names = ["monospace"]
	_graph.custom_minimum_size = Vector2(330, 60); _graph.draw.connect(_draw_graph); box.add_child(_text); box.add_child(_graph); back.add_child(box); add_child(back)

func note(dt: float) -> void: # every picture, also while hidden, so that the numbers are there at once
	if _ms.size() < 1000: _ms.append(dt * 1000)
	else: _ms[_i % 1000] = dt * 1000
	_i += 1

## Average, 1 % low and 0.1 % low, in pictures a second, over the last 1000 pictures. 1 % low: the average of the slowest hundredth.
func lows() -> Array:
	var a := _ms.duplicate(); a.sort()
	var mean := func(n: int) -> float:
		var s := 0.0
		for i in n: s += a[a.size() - 1 - i]
		return 1000.0 * n / maxf(s, 0.001)
	return [mean.call(a.size()), mean.call(maxi(1, a.size() / 100)), mean.call(maxi(1, a.size() / 1000))] if a.size() else [0.0, 0.0, 0.0]

func _process(dt: float) -> void:
	note(dt)
	if not visible: return
	_graph.queue_redraw(); _t -= dt
	if _t > 0: return
	_t = 0.25; _low = lows()
	var R := RenderingServer; var P := Performance; var v: Vehicle = main.me; var p: Vector3 = v.global_position if v else main.player.where()
	var l := ["FPS %d   average %d   1%% low %d   0.1%% low %d" % [Engine.get_frames_per_second(), _low[0], _low[1], _low[2]],
		"picture %.1f ms   game code %.1f ms   physics %.1f ms" % [dt * 1000, P.get_monitor(P.TIME_PROCESS) * 1000, P.get_monitor(P.TIME_PHYSICS_PROCESS) * 1000],
		"draws %d   triangles %dk" % [R.get_rendering_info(R.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), R.get_rendering_info(R.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000],
		"video memory %d MB%s" % [R.get_rendering_info(R.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, "   memory %d MB" % (OS.get_static_memory_usage() / 1048576) if OS.get_static_memory_usage() else ""],
		"%s" % R.get_video_adapter_name(), "%s   %s   %s" % [str(get_viewport().get_visible_rect().size), R.get_current_rendering_method(), "vsync on" if DisplayServer.window_get_vsync_mode() else "vsync off"]]
	if main.traffic:
		var loose: int = main.traffic.cars.filter(func(c: Traffic.Car) -> bool: return c.state == Traffic.LOOSE).size(); var still: int = main.traffic.cars.filter(func(c: Traffic.Car) -> bool: return c.v.speed < 0.3).size()
		l.append("traffic %d   standing %d   knocked %d" % [main.traffic.cars.size(), still, loose]); l.append("people %d   falling %d" % [get_tree().get_nodes_in_group("people").size(), Person.falling])
		l.append("squares %d far, %d near, %d to come" % [main.city.squares().x, main.city.squares().y, main.city.waiting()])
		l.append("%.5f N  %.5f E   %.1f m above the sea" % [main.city.info.zero[1] - p.z / 110620.0, main.city.info.zero[0] + p.x / 108530.0, p.y + City.SEA]) 
	l.append("x %.1f  y %.1f  z %.1f" % [p.x, p.y, p.z])
	if v: l.append("%s  %.1f km/h  gear %d  gas %.1f  steer %.2f  wheels on road %d of %d" % [v.id, v.speed * 3.6, v.gear + 1, v.gas, v.steer, v.wheels.filter(func(w: Dictionary) -> bool: return w.on).size(), v.wheels.size()])
	l.append("version %s   Godot %s" % [ProjectSettings.get_setting("application/config/version", "-"), Engine.get_version_info().string])
	_text.text = "\n".join(l)

func _draw_graph() -> void: # the last 330 pictures, 33 ms high; the line is 60 pictures a second
	var n := mini(330, _ms.size())
	for i in n: var m := _ms[posmod(_i - n + i, _ms.size())]; _graph.draw_line(Vector2(i, 60), Vector2(i, 60 - minf(m / 33.3, 1.0) * 60), Color("7fd77f") if m < 17.5 else Color("f2c14e") if m < 34 else Color("e4572e"))
	_graph.draw_line(Vector2(0, 30), Vector2(330, 30), Color(1, 1, 1, 0.5))
