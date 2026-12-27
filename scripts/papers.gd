class_name Papers
extends PanelContainer
## Who somebody is: city card, driving licence and the papers of the vehicle. All of it made up, and always the same for the same person.
## No number can belong to anybody real: a licence has the letter O where India has a digit, the plates see scripts/register.gd, and the city card exists only in this game (it is no Aadhaar).
const YEAR := 31557600.0 ## seconds
const PHOTO := Vector2i(150, 190)
static var FIRST := Time.get_unix_time_from_datetime_string("2025-01-01") ## the first day of the city
var folk: Inhabitants
var _text := RichTextLabel.new()
var _photo := TextureRect.new()
var _studio: SubViewport
var _who := -1

# ---- what stands in them
static func _dice(p: int, what: int) -> RandomNumberGenerator: var r := RandomNumberGenerator.new(); r.seed = p * 7907 + what; return r
static func born(f: Inhabitants, p: int) -> float: return FIRST + f.born[p] * 86400.0
static func today(f: Inhabitants) -> float: return FIRST + f.now * 60.0
static func day(t: float) -> String: var q := Time.get_datetime_dict_from_unix_time(int(t)); return "%02d.%02d.%d" % [q.day, q.month, q.year]
static func till(t: float, now: float) -> String: return "until " + day(t) if t >= now else "[color=#d1301f]ran out %s[/color]" % day(t)
## Until which age a licence is good that is given at this age (Motor Vehicles Act, section 14, as changed in 2019).
static func good_until(a: float) -> float: return 40.0 if a < 30 else a + 10.0 if a < 50 else 60.0 if a < 55 else a + 5.0

## { number, given, till, classes }, or nothing.
static func licence(f: Inhabitants, p: int, now: float) -> Dictionary:
	var y := f.age(p); var r := _dice(p, 2); var car: bool = f.own[p] == 2 or f.how[p] == Inhabitants.CAR; var two: bool = f.own[p] == 1 or f.how[p] == Inhabitants.TWO
	if y < 18.2 or f.role[p] >= Inhabitants.GONE or r.randf() > (1.0 - f.d.ages.no_licence if car or two else 0.15): return {}
	var first := r.randf_range(18.1, clampf(-f.born[p] / 365.25, 18.2, 30.0)); var from := first; var to := good_until(from); var lazy: bool = r.randf() < f.d.ages.forgets
	while to < y and not (lazy and to > y - 2.0): from = to; to = good_until(from)
	var b := born(f, p); return { "number": "KA19 %s O%06d" % [Time.get_datetime_dict_from_unix_time(int(b + first * YEAR)).year, p], "given": b + from * YEAR, "till": b + to * YEAR, "classes": "MCWG, LMV" if car else "MCWG" if two else ["MCWG", "LMV"][p % 2] }

const CLASS := { "bike": "motorcycle", "scooter": "scooter", "auto": "three-wheeler for passengers", "bus": "bus", "bus-express": "bus", "bus-state": "bus" }
## The registration of a vehicle. line: which one of the register. now: insurance and tests are renewed again and again, by most in time.
static func vehicle(f: Inhabitants, line: int, owner: String, now: float) -> Dictionary:
	var q := Register.row(line); var r := _dice(line, 3); var hire: bool = q[6].ends_with("hire"); var two: bool = q[1] in ["bike", "scooter"]; var a: Dictionary = f.d.ages; var from := FIRST - r.randf_range(0.2, 13.0) * YEAR
	if line >= Register.PEOPLE: var grown := born(f, (line - Register.PEOPLE) / 2) + 18.25 * YEAR; from = maxf(from, grown) if grown < FIRST else grown
	var till_ := from + 15.0 * YEAR; while till_ < now: till_ += 5.0 * YEAR
	var next := func(what: int, late: float, every: float) -> float:
		var t0 := FIRST - r.randf() * every * YEAR; var k := floori((now - t0) / (every * YEAR)); return t0 + (k if _dice(line * 40 + k, 5 + what).randf() < late else k + 1) * every * YEAR
	return { "number": Register.number(line), "class": CLASS.get(q[1], "car"), "make": "%s %s" % [q[2], q[3]] + (", " + q[4].to_lower() if q[5] else ""), "fuel": "electric" if q[6].begins_with("electric") else "gas" if q[1] == "auto" else "diesel" if q[1].begins_with("bus") else "petrol", "from": from, "till": till_, "owner": owner, "hire": hire,
		"insured": next.call(0, a.no_insurance[0 if two else 1] if not hire else 0.03, 1.0), "smoke": next.call(1, a.no_smoke_test, 0.5), "fit": next.call(2, 0.03, 1.0) }
## Whoever drives an auto or a bus does not live here: a name and a licence for passengers, from the number of the vehicle.
static func driver(f: Inhabitants, line: int, now: float) -> String:
	var r := _dice(line, 4); var year: int = Time.get_datetime_dict_from_unix_time(int(now)).year; var a := 24 + (r.randi() % 36 + year - 2025) % 36; var who := r.randi() + (year - a) * 7 # at 60 somebody younger takes over
	return "%s %s., %d years\nLicence KA19 %d O9%05d for passengers" % [f.d.names[who % f.d.names.size()], "ABCDEFGHJKLMNPRSTUV"[who / 7 % 19], a, year - a + 19 + line % 4, line]

static func work(f: Inhabitants, p: int, a: int) -> String:
	match f.role[p]:
		Inhabitants.SMALL: return "small child"
		Inhabitants.PUPIL: return "pupil, class %d" % clampi(a - 5, 1, 12)
		Inhabitants.COLLEGE: return "student"
		Inhabitants.AT_HOME: return "retired" if a >= 60 else "at home"
	return f.does(p)
static func card(f: Inhabitants, p: int, line := -1) -> String:
	var now := today(f); var a := int(f.age(p)); var s := "[b]CITY CARD[/b]   KM-%06d\n%s\nborn %s, %s\n%s\nlives %s" % [p, f.title(p), day(born(f, p)), "%d years" % a if a else "%d months" % int(f.age(p) * 12.0), work(f, p, a), "in " + f._t.street(f.lane[f.home[p]]) if f._t.street(f.lane[f.home[p]]) else "in a lane without a name"]
	if f.since[f.house[p]] != Inhabitants.LONG and f.born[p] < f.since[f.house[p]]: s += "\nin the city since %d" % Time.get_datetime_dict_from_unix_time(int(FIRST + f.since[f.house[p]] * 86400.0)).year
	var l := licence(f, p, now); var q := (line - Register.PEOPLE) / 2 if line >= Register.PEOPLE else p # q: whose vehicle it is
	if l: s += "\n\n[b]DRIVING LICENCE[/b]   %s\nfor %s, good %s" % [l.number, l.classes, till(l.till, now)]
	else: s += "\n\n[b]DRIVING LICENCE[/b]   " + ("too young" if a < 18 else "[color=#d1301f]none[/color]" if q == p and line >= 0 and (Register.row(line)[1] in ["bike", "scooter"] or not Register.row(line)[6].ends_with("hire")) else "none")
	if line < 0: return s
	var hire: bool = Register.row(line)[6].ends_with("hire") and Register.row(line)[1] != "bike" and Register.row(line)[1] != "scooter"; var v := vehicle(f, line, driver(f, line, now).get_slice(",", 0) if Register.row(line)[1] == "auto" else "a bus company" if hire else f.title(q), now); var auto: bool = Register.row(line)[1] == "auto"
	if hire or q != p: s += "\n\n[b]PASSENGER[/b]   %s" % ("in the auto of " + v.owner if auto and hire else "in this bus" if hire else "with " + f.title(q))
	s += "\n\n[b]REGISTRATION (RC)[/b]   %s\n%s, %s\n%s\nregistered %s, good %s\nowner: %s\ninsurance: %s\n%s: %s" % [v.number, v["class"], v.fuel, v.make, day(v.from), till(v.till, now), v.owner, till(v.insured, now), "fitness" if hire else "smoke test", till(v.fit if hire else v.smoke, now)]
	if hire: s += "\n\n[b]%s DRIVER[/b]   " % ("AUTO" if auto else "BUS") + driver(f, line, now)
	elif q != p: # taken along by the family
		var k := licence(f, q, now); s += "\n\n[b]DRIVER[/b]   %s, %d years\n%s" % [f.title(q), f.age(q), "Licence %s\nfor %s, good %s" % [k.number, k.classes, till(k.till, now)] if k else "[color=#d1301f]no licence[/color]"]
	return s

# ---- the panel
func _init(f: Inhabitants, look: Theme) -> void:
	folk = f; theme = Theme.new(); mouse_filter = MOUSE_FILTER_IGNORE; hide()
	var b := StyleBoxFlat.new(); b.bg_color = Color("f7f1dfee"); b.set_corner_radius_all(12); b.set_content_margin_all(14); b.border_color = Color("ffc21a"); b.border_width_top = 8; add_theme_stylebox_override("panel", b)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 14); h.mouse_filter = MOUSE_FILTER_IGNORE; add_child(h)
	_photo.custom_minimum_size = Vector2(PHOTO) * 0.7; _photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; _photo.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; h.add_child(_photo)
	_text.bbcode_enabled = true; _text.fit_content = true; _text.custom_minimum_size.x = 340; _text.scroll_active = false; _text.mouse_filter = MOUSE_FILTER_IGNORE; _text.add_theme_color_override("default_color", Color("22252b")); _text.add_theme_font_override("normal_font", ThemeDB.fallback_font); _text.add_theme_font_override("bold_font", look.default_font); _text.add_theme_font_size_override("normal_font_size", 15); _text.add_theme_font_size_override("bold_font_size", 17); h.add_child(_text)
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT); grow_horizontal = Control.GROW_DIRECTION_BEGIN; grow_vertical = Control.GROW_DIRECTION_BEGIN; offset_left = -16; offset_right = -16; offset_top = -16; offset_bottom = -16
var _said := ""; var _next := 0
## line: of the vehicle they sit in, or -1.
func show_of(p: int, line: int) -> void:
	if p < 0: hide(); _who = -1; return
	if p == _who and Time.get_ticks_msec() < _next: return
	_next = Time.get_ticks_msec() + 300; show(); var s := card(folk, p, line); if s != _said: _said = s; _text.text = s; reset_size.call_deferred()
	if p != _who: _who = p; _take_photo(p)
## Taken once for each, in a room of its own.
func _take_photo(p: int) -> void:
	if DisplayServer.get_name() == "headless": return
	if not _studio:
		_studio = SubViewport.new(); _studio.size = PHOTO; _studio.own_world_3d = true; _studio.render_target_update_mode = SubViewport.UPDATE_DISABLED; _studio.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(_studio) # else the camera still stands where the one before needed it
		var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color("a9cfe6"); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color.WHITE; e.ambient_light_energy = 0.55
		var c := Camera3D.new(); c.name = "eye"; c.environment = e; c.fov = 24; _studio.add_child(c); var sun := DirectionalLight3D.new(); sun.rotation = Vector3(-0.6, 2.6, 0); sun.light_energy = 0.7; _studio.add_child(sun); _photo.texture = _studio.get_texture()
	if _studio.has_node("sitter"): var old := _studio.get_node("sitter"); _studio.remove_child(old); old.queue_free()
	var l: Array[Vector3] = [Vector3.ZERO, Vector3.FORWARD]; var b := Person.make(l, Inhabitants.LOOKS + p, null, folk.wears(p)); b.name = "sitter"; _studio.add_child(b); b.remove_from_group("people"); b.process_mode = Node.PROCESS_MODE_DISABLED
	var c: Camera3D = _studio.get_node("eye"); var y := 1.42 * b.size; c.position = Vector3(0.12, y + 0.02, -1.75 * b.size); c.look_at(Vector3(0, y, 0)); _studio.render_target_update_mode = SubViewport.UPDATE_ONCE
