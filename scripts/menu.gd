class_name Menu
extends CanvasLayer
## Start screen, pause menu on Esc, settings and credits. Works with mouse, keyboard and gamepad.
## The wipe is the Universal Transition Shader by Cashew OldDew (addons/transition, CC0).
const YELLOW := Color("ffc21a")
const DARK := Color("22252b")
var main: Node
var at := "" ## which page is open: start, pause, settings, credits; nothing while one plays
var _back := ""
var _page: Control
var _wipe := ColorRect.new()
var _t := 0.0

func _init(m: Node) -> void: main = m; layer = 20; process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	for a: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B], ["ui_up", JOY_BUTTON_DPAD_UP], ["ui_down", JOY_BUTTON_DPAD_DOWN], ["ui_left", JOY_BUTTON_DPAD_LEFT], ["ui_right", JOY_BUTTON_DPAD_RIGHT]]:
		var e := InputEventJoypadButton.new(); e.button_index = a[1]; if not InputMap.action_has_event(a[0], e): InputMap.action_add_event(a[0], e)
	var s := ShaderMaterial.new(); s.shader = load("res://addons/transition/transition.gdshader")
	for k: Array in [["transition_type", 2], ["edges", 6], ["grid_size", Vector2(16, 9)], ["position", Vector2(0.5, 0.5)], ["shape_feather", 0.05], ["progress", 0.0], ["progress_bias", Vector2(0.4, 0.4)]]: s.set_shader_parameter(k[0], k[1])
	_wipe.color = YELLOW; _wipe.material = s; _wipe.set_anchors_preset(Control.PRESET_FULL_RECT); _wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE; _wipe.hide(); add_child(_wipe)

## Covers the picture, does something, and uncovers it.
func wipe() -> void:
	_wipe.show(); move_child(_wipe, -1)
	var t := create_tween(); t.tween_method(func(k: float) -> void: _wipe.material.set_shader_parameter("progress", k), 0.0, 2.6, 0.7); t.tween_callback(_wipe.hide)

func open(page: String) -> void:
	if _page: _page.queue_free(); _page = null
	at = page; main.label.visible = page == "" and main.running and not main.args.has("clean")
	if page == "": return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_page = Control.new(); _page.theme = _theme(); _page.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(_page)
	var shade := ColorRect.new(); shade.color = Color(DARK, 0.0 if page == "start" else 0.55); shade.set_anchors_preset(Control.PRESET_FULL_RECT); _page.add_child(shade)
	match page:
		"start": _start()
		"pause": _pause()
		"settings": _settings()
		"credits": _credits()

func pause() -> void: get_tree().paused = true; open("pause")
func play() -> void:
	if at == "start": wipe()
	open(""); get_tree().paused = false; main.run(true); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
func _to(page: String) -> void: _back = at; open(page)

func _unhandled_input(e: InputEvent) -> void:
	if at == "": return
	if e.is_action_pressed("free") or e.is_action_pressed("ui_cancel"):
		if at == "pause": play()
		elif at != "start": open(_back)
	if e is InputEventKey or e is InputEventJoypadButton: get_viewport().set_input_as_handled()

# ---- pages
func _start() -> void:
	var side := _panel(Control.PRESET_LEFT_WIDE, 470); side.add_theme_constant_override("separation", 14)
	var logo := TextureRect.new(); logo.texture = load("res://art/logo.png"); logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; logo.custom_minimum_size = Vector2(390, 150); side.add_child(logo)
	_gap(side, 24)
	var old: Dictionary = main.memory.old
	_button(side, "Test track" if main.track else "Play in the city" if old.is_empty() else "Go on: %d %s, %s" % [main.day.sky.tod.day, Day.MONTHS[main.day.sky.tod.month - 1], main.day.clock()] if main.day else "Go on", play).grab_focus.call_deferred()
	if not old.is_empty(): _new_city(side)
	_button(side, "Go to the city" if main.track else "Go to the test track", main.change_place)
	_button(side, "Settings", _to.bind("settings")); _button(side, "Credits", _to.bind("credits")); _button(side, "Quit", main.quit)
	_gap(side, 0, true)
	_text(side, "Version %s\nMap: Mangalore OSS,\n© OpenStreetMap contributors" % ProjectSettings.get_setting("application/config/version", ""), 16)

## Asks once more before the city begins on its first day again.
func _new_city(side: Node) -> void:
	var b := _button(side, "Begin a new city", Callable()); b.set_meta("sure", false)
	b.pressed.connect(func() -> void:
		if b.get_meta("sure"): main.anew()
		else: b.set_meta("sure", true); b.text = "Really? The old city ends")

func _pause() -> void:
	var side := _panel(Control.PRESET_LEFT_WIDE, 470); side.add_theme_constant_override("separation", 14)
	_text(side, "Pause", 54, YELLOW); _gap(side, 10)
	_button(side, "Go on", play).grab_focus.call_deferred()
	if main.map: _button(side, "Map", func() -> void: open(""); main.map.open())
	_button(side, "Settings", _to.bind("settings")); _button(side, "Credits", _to.bind("credits"))
	_button(side, "To the start screen", func() -> void: get_tree().paused = false; main.restart()); _button(side, "Quit", main.quit)
	var keys := PanelContainer.new(); keys.set_anchors_preset(Control.PRESET_CENTER_RIGHT); keys.grow_horizontal = Control.GROW_DIRECTION_BEGIN; keys.grow_vertical = Control.GROW_DIRECTION_BOTH; keys.offset_left = -60; keys.offset_right = -60; _page.add_child(keys)
	var g := GridContainer.new(); g.columns = 2; g.add_theme_constant_override("h_separation", 26); g.add_theme_constant_override("v_separation", 5); keys.add_child(g)
	for k: Array in [["W A S D", "drive or walk"], ["Space", "handbrake"], ["Shift", "run"], ["E", "get in, get out"], ["Mouse, wheel", "look, nearer"], ["C", "seen from above"], ["G", "horn"], ["R", "upright again"], ["1 to 0", "another vehicle"], ["M", "map"], ["P", "follow somebody"], ["B", "build"], ["N", "an hour later"], ["F3", "speed of the game"], ["F1", "hide the text"]]:
		_text(g, k[0], 20, YELLOW); _text(g, k[1], 20)

func _settings() -> void:
	var box := _panel(Control.PRESET_CENTER, 860); box.add_theme_constant_override("separation", 7); _text(box, "Settings", 44, YELLOW); var n := Settings.now
	var first := _choice(box, "Picture", "quality", ["low", "medium", "high"]); first.grab_focus.call_deferred()
	_choice(box, "How far one sees", "far", ["near", "medium", "far"]); _choice(box, "Shadows", "shadows", ["off", "low", "medium", "high"])
	_slide(box, "Vehicles on the road", "traffic", 0, 120, 4, ""); _slide(box, "People on the street", "people", 0, 60, 2, "")
	_switch(box, "Stronger colours", "grading"); _switch(box, "Minimap", "minimap"); _switch(box, "Full screen", "full"); _switch(box, "V-Sync", "vsync")
	_choice(box, "FPS limit", "limit", ["none", "30", "60", "90", "120", "144"], [0, 30, 60, 90, 120, 144])
	_slide(box, "Sound", "sound", 0, 100, 5, " %"); _slide(box, "Mouse speed", "mouse", 20, 300, 10, " %"); _switch(box, "Mouse up looks down", "upside"); _slide(box, "Width of view", "view", 50, 90, 1, "°")
	_gap(box, 6); var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 14); box.add_child(row)
	_button(row, "Back", func() -> void: open(_back)); _button(row, "As at the beginning", func() -> void: Settings.now = Settings.START.duplicate(); Settings.apply(); Settings.write(); open("settings"))
	assert(n == Settings.now)

func _credits() -> void:
	var box := _panel(Control.PRESET_CENTER, 1100); _text(box, "Credits", 44, YELLOW)
	var t := RichTextLabel.new(); t.bbcode_enabled = true; t.custom_minimum_size = Vector2(0, 620); t.add_theme_font_override("normal_font", ThemeDB.fallback_font); t.add_theme_font_size_override("normal_font_size", 18); t.focus_mode = Control.FOCUS_ALL
	t.text = _plain(FileAccess.get_file_as_string("res://CREDITS.md")); t.meta_clicked.connect(func(m: Variant) -> void: if str(m).begins_with("https://"): OS.shell_open(str(m))); box.add_child(t)
	_button(box, "Back", func() -> void: open(_back)).grab_focus.call_deferred()

## CREDITS.md as text for the screen, so that there is only one list to keep.
func _plain(s: String) -> String:
	var link := RegEx.create_from_string("\\[([^\\]]+)\\]\\((https?://[^)]+)\\)"); var out := PackedStringArray()
	for l in s.split("\n"):
		if l.begins_with("| ---") or l.begins_with("| Used for") or l.begins_with("| What"): continue
		var head := l.begins_with("#"); l = l.lstrip("# ").replace("`", "").replace("**", "")
		if l.begins_with("|"): l = "•  " + "   –   ".join(Array(l.trim_prefix("|").trim_suffix("|").split("|")).map(func(c: String) -> String: return c.strip_edges()))
		l = link.sub(l, "[url=$2][color=#9fd3ff]$1[/color][/url]", true)
		out.append("[font_size=26][color=#ffc21a]%s[/color][/font_size]" % l if head else l)
	return "\n".join(out)

# ---- pieces
func _theme() -> Theme:
	var t := Theme.new(); t.default_font = main.look.default_font; t.default_font_size = 23
	var box := func(c: Color, line := Color.TRANSPARENT) -> StyleBoxFlat: var s := StyleBoxFlat.new(); s.bg_color = c; s.set_corner_radius_all(10); s.set_content_margin_all(9); s.content_margin_left = 20; s.content_margin_right = 20; s.border_color = line; s.set_border_width_all(3 if line.a > 0 else 0); return s
	t.set_stylebox("normal", "Button", box.call(Color(1, 1, 1, 0.10))); t.set_stylebox("hover", "Button", box.call(YELLOW)); t.set_stylebox("pressed", "Button", box.call(Color("ff8f1f"))); t.set_stylebox("focus", "Button", box.call(Color.TRANSPARENT, YELLOW))
	t.set_color("font_hover_color", "Button", DARK); t.set_color("font_pressed_color", "Button", DARK); t.set_color("font_hover_pressed_color", "Button", DARK); t.set_color("font_focus_color", "Button", Color.WHITE)
	var p: StyleBoxFlat = box.call(Color(DARK, 0.90)); p.set_content_margin_all(26); p.set_corner_radius_all(16); t.set_stylebox("panel", "PanelContainer", p)
	return t

func _panel(where: Control.LayoutPreset, wide: float) -> VBoxContainer:
	var p := PanelContainer.new(); _page.add_child(p); p.custom_minimum_size.x = wide; p.set_anchors_and_offsets_preset(where)
	if where == Control.PRESET_CENTER: p.grow_horizontal = Control.GROW_DIRECTION_BOTH; p.grow_vertical = Control.GROW_DIRECTION_BOTH
	else: p.offset_left = 40; p.offset_top = 40; p.offset_bottom = -40; p.offset_right = 40 + wide
	var b := VBoxContainer.new(); p.add_child(b); return b

func _button(to: Node, say: String, does: Callable) -> Button:
	var b := Button.new(); b.text = say; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.mouse_entered.connect(b.grab_focus); to.add_child(b)
	if does.is_valid(): b.pressed.connect(does)
	return b
func _text(to: Node, say: String, px: int, c := Color.WHITE) -> void: var l := Label.new(); l.text = say; l.add_theme_font_size_override("font_size", px); l.add_theme_color_override("font_color", c); to.add_child(l)
func _gap(to: Node, high: float, grows := false) -> void:
	var c := Control.new(); c.custom_minimum_size.y = high; to.add_child(c)
	if grows: c.size_flags_vertical = Control.SIZE_EXPAND_FILL
func _row(to: Node, say: String) -> HBoxContainer:
	var h := HBoxContainer.new(); to.add_child(h); var l := Label.new(); l.text = say; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(l); return h

func _choice(to: Node, say: String, k: String, words: Array, values: Array = []) -> Button:
	if values.is_empty(): values = range(words.size())
	var b := _button(_row(to, say), "", Callable()) ; b.custom_minimum_size.x = 330; b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var show_ := func() -> void: b.text = "‹   %s   ›" % words[maxi(0, values.find(Settings.now[k]))]
	b.pressed.connect(func() -> void: Settings.choose(k, values[(values.find(Settings.now[k]) + 1) % values.size()]); show_.call())
	b.gui_input.connect(func(e: InputEvent) -> void:
		var d := int(e.is_action_pressed("ui_right")) - int(e.is_action_pressed("ui_left"))
		if d: Settings.choose(k, values[posmod(values.find(Settings.now[k]) + d, values.size())]); show_.call(); b.accept_event())
	show_.call(); return b

func _switch(to: Node, say: String, k: String) -> void:
	var b := _button(_row(to, say), "", Callable()); b.custom_minimum_size.x = 330; b.alignment = HORIZONTAL_ALIGNMENT_CENTER; b.text = "on" if Settings.now[k] else "off"
	b.pressed.connect(func() -> void: Settings.choose(k, not Settings.now[k]); b.text = "on" if Settings.now[k] else "off")

func _slide(to: Node, say: String, k: String, low: int, high: int, step: int, unit: String) -> void:
	var h := _row(to, say); var l := Label.new(); l.custom_minimum_size.x = 80; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; l.text = str(Settings.now[k]) + unit
	var s := HSlider.new(); s.min_value = low; s.max_value = high; s.step = step; s.value = Settings.now[k]; s.custom_minimum_size = Vector2(240, 30); s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(v: float) -> void: Settings.choose(k, int(v)); l.text = str(int(v)) + unit); h.add_child(s); h.add_child(l)
