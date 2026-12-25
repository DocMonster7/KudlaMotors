extends SceneTree
## Presses the keys and buttons of the menus and the map, like a player.
var bad := 0
func _initialize() -> void: _run.call_deferred()
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)
func key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e); await process_frame
	for i in 4: await process_frame
func press(m: Node, say: String) -> bool:
	for b: Button in m.menu.find_children("*", "Button", true, false):
		if b.text == say and not b.is_queued_for_deletion() and b.is_visible_in_tree(): b.pressed.emit(); for i in 4: await process_frame; return true
	return false
func _run() -> void:
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); current_scene = m
	for i in 30: await process_frame
	print("Menus")
	ok(m.running and m.menu.at == "", "a check starts without the start screen")
	m.run(false); m.menu.open("start"); var p: Vector3 = m.player.where(); Input.action_press("gas"); for i in 60: await process_frame
	Input.action_release("gas"); ok(m.player.where().distance_to(p) < 0.1, "nobody walks while the start screen shows")
	await key(KEY_ESCAPE); ok(m.menu.at == "start", "Esc does not close the start screen")
	await press(m, "Settings"); ok(m.menu.at == "settings", "settings open"); await key(KEY_ESCAPE); ok(m.menu.at == "start", "Esc goes back to the start screen")
	await press(m, "Play in the city"); ok(m.running and m.menu.at == "" and not paused, "play")
	await key(KEY_ESCAPE); ok(paused and m.menu.at == "pause", "Esc: pause")
	var t: float = m.day.sky.current_time; for i in 60: await process_frame
	ok(is_equal_approx(t, m.day.sky.current_time), "the clock stands still")
	await press(m, "Credits"); ok(m.menu.at == "credits" and m.menu._plain(FileAccess.get_file_as_string("res://CREDITS.md")).length() > 3000, "credits"); await press(m, "Back"); ok(m.menu.at == "pause", "back to the pause")
	await key(KEY_ESCAPE); ok(not paused and m.menu.at == "", "Esc again: go on")
	await key(KEY_M); ok(m.map.big and paused, "M: map"); await key(KEY_M); ok(not m.map.big and not paused, "M again: back")
	await key(KEY_ESCAPE); await press(m, "Map"); ok(m.map.big, "map from the pause menu"); await key(KEY_ESCAPE); ok(not m.map.big and not paused and m.menu.at == "", "Esc closes the map")
	await key(KEY_B); ok(m.builder.on, "B: build"); await key(KEY_ESCAPE); ok(not m.builder.on and m.menu.at == "", "Esc ends building")
	var w := Vector2(100, -50); ok(m.map._world(m.map._screen(w)).distance_to(w) < 0.01, "places on the map and back"); ok(m.map._names.size() > 60, "%d street names" % m.map._names.size())
	var real: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/names.json")).streets; ok(not m.map._names.any(func(n: Array) -> bool: return real.has(n[0])), "no real street name in the game")
	for q: Array in [["people", 10], ["people", 50], ["people", 34]]: Settings.now[q[0]] = q[1]; Settings.apply(q[0]); await process_frame; var want := mini(q[1], roundi(m.crowd.real)); ok(absi(m.crowd.all.size() - want) <= 2, "%d people, %d wanted: %d belong here at this hour, the setting allows %d" % [m.crowd.all.size(), want, roundi(m.crowd.real), q[1]])
	Settings.now.traffic = 10; Settings.apply("traffic"); for i in 30: await process_frame
	ok(m.traffic.cars.size() <= 12, "%d vehicles, 10 wanted" % m.traffic.cars.size())
	Settings.now.shadows = 0; Settings.apply("shadows"); for i in 4: await process_frame
	ok(not m.day.sky.sun.shadow_enabled, "shadows off")
	print("MENU failed ", bad); quit(bad)
