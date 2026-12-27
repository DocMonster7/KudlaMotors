class_name Papers
extends PanelContainer
## Who somebody is: city card, driving licence and the papers of the vehicle. All of it made up, and always the same for the same person.
## No number can belong to anybody real: a licence has the letter O where India has a digit, the plates see scripts/register.gd, and the city card exists only in this game (it is no Aadhaar).
const YEAR := 31557600.0 ## seconds
const PHOTO := Vector2i(150, 190)
static var FIRST := Time.get_unix_time_from_datetime_string("2025-03-04") ## ages are those of the first day of the city
var folk: Inhabitants
var _text := RichTextLabel.new()
var _photo := TextureRect.new()
var _studio: SubViewport
var _who := -1

# ---- what stands in them
static func _dice(p: int, what: int) -> RandomNumberGenerator: var r := RandomNumberGenerator.new(); r.seed = p * 7907 + what; return r
## Years on the first day.
static func years(f: Inhabitants, p: int) -> float:
	var r := _dice(p, 1); var a: Dictionary = f.d.ages; var drives: bool = f.own[p] > 0 or f.how[p] in [Inhabitants.TWO, Inhabitants.CAR]
	match f.role[p]:
		Inhabitants.SMALL: return r.randf_range(0.2, 6.0)
		Inhabitants.PUPIL: return r.randf_range(6.0, 18.0)
		Inhabitants.COLLEGE: return r.randf_range(18.0, 23.0)
		Inhabitants.AT_HOME: return r.randf_range(60.0, a.drives_until if drives else a.oldest) if r.randf() < a.old_at_home else r.randf_range(20.0, 60.0)
	return r.randf_range(19.0, 60.0) if r.randf() > a.old_at_work else r.randf_range(60.0, 70.0)
static func born(f: Inhabitants, p: int) -> float: return FIRST - years(f, p) * YEAR
static func age(f: Inhabitants, p: int, today: float) -> int: return int((today - born(f, p)) / YEAR)
static func today(f: Inhabitants) -> float: return Time.get_unix_time_from_datetime_string("2025-01-01") + f.now * 60.0
static func day(t: float) -> String: var q := Time.get_datetime_dict_from_unix_time(int(t)); return "%02d.%02d.%d" % [q.day, q.month, q.year]
static func till(t: float, now: float) -> String: return day(t) if t >= now else "[color=#d1301f]ran out %s[/color]" % day(t)
## Until which age a licence is good that is given at this age (Motor Vehicles Act, section 14, as changed in 2019).
static func good_until(a: float) -> float: return 40.0 if a < 30 else a + 10.0 if a < 50 else 60.0 if a < 55 else a + 5.0

## { number, given, till, classes }, or nothing.
static func licence(f: Inhabitants, p: int, now: float) -> Dictionary:
	var y := years(f, p); var r := _dice(p, 2); var car: bool = f.own[p] == 2 or f.how[p] == Inhabitants.CAR; var two: bool = f.own[p] == 1 or f.how[p] == Inhabitants.TWO
	if y < 18.2 or r.randf() > (1.0 - f.d.ages.no_licence if car or two else 0.15): return {}
	var first := r.randf_range(18.1, minf(y, 30.0)); var from := first; var to := good_until(from); var lazy: bool = r.randf() < f.d.ages.forgets
	while to < y and not (lazy and to > y - 2.0): from = to; to = good_until(from)
	var b := born(f, p); return { "number": "KA19 %s O%06d" % [Time.get_datetime_dict_from_unix_time(int(b + first * YEAR)).year, p], "given": b + from * YEAR, "till": b + to * YEAR, "classes": "MCWG, LMV" if car else "MCWG" if two else ["MCWG", "LMV"][p % 2] }

const CLASS := { "bike": "motorcycle", "scooter": "scooter", "auto": "three-wheeler for passengers", "bus": "bus", "bus-express": "bus", "bus-state": "bus" }
## The registration of a vehicle. line: which one of the register.
static func vehicle(f: Inhabitants, line: int, owner: String, oldest := 13.0) -> Dictionary:
	var q: Array = Register.rows[line]; var r := _dice(line, 3); var from := FIRST - r.randf_range(0.2, maxf(0.4, minf(13.0, oldest))) * YEAR; var hire: bool = q[6].ends_with("hire"); var two: bool = q[1] in ["bike", "scooter"]; var a: Dictionary = f.d.ages
	var next := func(share: float, every: float) -> float: return FIRST - r.randf_range(0.02, 0.8) * YEAR if r.randf() < share else FIRST + r.randf_range(0.1, every) * YEAR
	return { "number": Register.number(line), "class": CLASS.get(q[1], "car"), "make": "%s %s" % [q[2], q[3]] + (", " + q[4].to_lower() if q[5] else ""), "fuel": "electric" if q[6].begins_with("electric") else "gas" if q[1] == "auto" else "diesel" if q[1].begins_with("bus") else "petrol", "from": from, "till": from + 15.0 * YEAR, "owner": owner, "hire": hire,
		"insured": next.call(a.no_insurance[0 if two else 1] if not hire else 0.03, 1.0), "smoke": next.call(a.no_smoke_test, 0.5), "fit": next.call(0.03, 1.0) }
## Whoever drives an auto or a bus does not live here: a name and a licence for passengers, from the number of the vehicle.
static func driver(f: Inhabitants, line: int) -> String: var r := _dice(line, 4); return "%s %s., %d years\nLicence KA19 %d O9%05d for passengers" % [f.d.names[r.randi() % f.d.names.size()], "ABCDEFGHJKLMNPRSTUV"[r.randi() % 19], r.randi_range(24, 58), r.randi_range(2005, 2022), line]

static func work(f: Inhabitants, p: int, a: int) -> String:
	match f.role[p]:
		Inhabitants.SMALL: return "small child"
		Inhabitants.PUPIL: return "pupil, class %d" % clampi(a - 5, 1, 12)
		Inhabitants.COLLEGE: return "student"
		Inhabitants.AT_HOME: return "retired" if a >= 60 else "at home"
	return f.does(p)
static func card(f: Inhabitants, p: int, line := -1) -> String:
	var now := today(f); var a := age(f, p, now); var s := "[b]CITY CARD[/b]   KM-%06d\n%s\nborn %s, %d years\n%s\nlives %s" % [p, f.title(p), day(born(f, p)), a, work(f, p, a), "in " + f._t.street(f.lane[f.home[p]]) if f._t.street(f.lane[f.home[p]]) else "in a lane without a name"]
	var l := licence(f, p, now)
	if l: s += "\n\n[b]DRIVING LICENCE[/b]   %s\nfor %s, good until %s" % [l.number, l.classes, till(l.till, now)]
	else: s += "\n\n[b]DRIVING LICENCE[/b]   " + ("too young" if a < 18 else "[color=#d1301f]none[/color]" if line >= 0 and Register.rows[line][1] in ["bike", "scooter"] or line >= 0 and not Register.rows[line][6].ends_with("hire") else "none")
	if line < 0: return s
	var hire: bool = Register.rows[line][6].ends_with("hire") and Register.rows[line][1] != "bike" and Register.rows[line][1] != "scooter"; var v := vehicle(f, line, driver(f, line).get_slice(",", 0) if Register.rows[line][1] == "auto" else "a bus company" if hire else f.title(p), 13.0 if hire else years(f, p) - 18.0)
	s += "\n\n[b]REGISTRATION (RC)[/b]   %s\n%s, %s\n%s\nregistered %s, good until %s\nowner: %s\ninsured until %s\n%s until %s" % [v.number, v["class"], v.fuel, v.make, day(v.from), till(v.till, now), v.owner, till(v.insured, now), "fitness" if hire else "smoke test", till(v.fit if hire else v.smoke, now)]
	if hire: s += "\n\n[b]DRIVER[/b]   " + driver(f, line)
	return s

# ---- the panel
func _init(f: Inhabitants, look: Theme) -> void:
	folk = f; theme = Theme.new(); mouse_filter = MOUSE_FILTER_IGNORE; hide()
	var b := StyleBoxFlat.new(); b.bg_color = Color("f7f1dfee"); b.set_corner_radius_all(12); b.set_content_margin_all(14); b.border_color = Color("ffc21a"); b.border_width_top = 8; add_theme_stylebox_override("panel", b)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 14); h.mouse_filter = MOUSE_FILTER_IGNORE; add_child(h)
	_photo.custom_minimum_size = Vector2(PHOTO) * 0.7; _photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; _photo.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; h.add_child(_photo)
	_text.bbcode_enabled = true; _text.fit_content = true; _text.custom_minimum_size.x = 340; _text.scroll_active = false; _text.mouse_filter = MOUSE_FILTER_IGNORE; _text.add_theme_color_override("default_color", Color("22252b")); _text.add_theme_font_override("normal_font", ThemeDB.fallback_font); _text.add_theme_font_override("bold_font", look.default_font); _text.add_theme_font_size_override("normal_font_size", 15); _text.add_theme_font_size_override("bold_font_size", 17); h.add_child(_text)
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT); grow_horizontal = Control.GROW_DIRECTION_BEGIN; grow_vertical = Control.GROW_DIRECTION_BEGIN; offset_left = -16; offset_right = -16; offset_top = -16; offset_bottom = -16
var _said := ""
## line: of the vehicle they sit in, or -1.
func show_of(p: int, line: int) -> void:
	if p < 0: hide(); _who = -1; return
	show(); var s := card(folk, p, line); if s != _said: _said = s; _text.text = s; reset_size.call_deferred()
	if p != _who: _who = p; _take_photo(p)
## Taken once for each, in a room of its own.
func _take_photo(p: int) -> void:
	if DisplayServer.get_name() == "headless": return
	if not _studio:
		_studio = SubViewport.new(); _studio.size = PHOTO; _studio.own_world_3d = true; _studio.render_target_update_mode = SubViewport.UPDATE_DISABLED; add_child(_studio)
		var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color("a9cfe6"); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color.WHITE; e.ambient_light_energy = 0.55
		var c := Camera3D.new(); c.name = "eye"; c.environment = e; c.fov = 24; _studio.add_child(c); var sun := DirectionalLight3D.new(); sun.rotation = Vector3(-0.6, 2.6, 0); sun.light_energy = 0.7; _studio.add_child(sun); _photo.texture = _studio.get_texture()
	if _studio.has_node("sitter"): var old := _studio.get_node("sitter"); _studio.remove_child(old); old.queue_free()
	var l: Array[Vector3] = [Vector3.ZERO, Vector3.FORWARD]; var b := Person.make(l, Inhabitants.LOOKS + p, null, folk.wears(p)); b.name = "sitter"; _studio.add_child(b); b.remove_from_group("people"); b.process_mode = Node.PROCESS_MODE_DISABLED
	var c: Camera3D = _studio.get_node("eye"); var y := 1.42 * b.size; c.position = Vector3(0.12, y + 0.02, -1.75 * b.size); c.look_at(Vector3(0, y, 0)); _studio.render_target_update_mode = SubViewport.UPDATE_ONCE
