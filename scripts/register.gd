class_name Register
extends RefCounted
## The list of all vehicles in the city: data/vehicles/register.csv, made by tools/make_register.py. Whoever comes onto the road is one of them, with its number and its paint.
static var rows: Array = [] ## [number, kind, make, type, colour, paint or "", which plate]
static var _of := {} ## kind: the lines of the list
static var _next := {}
static var _out := {} ## lines that are on the road now
static var _look: ShaderMaterial
static var _table: Image; static var _letters: ImageTexture
static var _slot := {} ## own vehicles of inhabitants that are on the road: their line in the table of letters
static var _free := []
const PEOPLE := 100000 ## lines from here on are the own vehicles of the inhabitants: two for each, a two-wheeler and a car
const SLOTS := 512
const HOME := [["KA19", 74], ["KA70", 7], ["KA21", 5], ["KA20", 7], ["KA05", 4], ["KL14", 3]] ## as in tools/make_register.py
const MANY := 96 * 8571 ## numbers there are for them
const STYLE := { "private": 0, "hire": 1, "electric-private": 2, "electric-hire": 3 }

static func _read() -> void:
	var f := FileAccess.open("res://data/vehicles/register.csv", FileAccess.READ); f.get_csv_line()
	while not f.eof_reached():
		var l := f.get_csv_line()
		if l.size() > 6: _of.get_or_add(l[1], []).append(rows.size()); rows.append(l)
	_table = Image.create_empty(10, rows.size() + SLOTS, false, Image.FORMAT_R8); _free = range(rows.size(), rows.size() + SLOTS)
	for i in rows.size(): _spell(i, rows[i][0])
	_letters = ImageTexture.create_from_image(_table)
	_look = ShaderMaterial.new(); _look.shader = load("res://scripts/plate.gdshader"); _look.set_shader_parameter("numbers", _letters); _look.set_shader_parameter("letters", load("res://textures/plate_letters.png"))

static func _spell(i: int, number_: String) -> void: for k in 10: _table.set_pixel(k, i, Color8("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ".find(number_[k]), 0, 0))
## Nothing is on the road.
static func fresh() -> void:
	_out.clear(); _next.clear(); _slot.clear(); _free = range(rows.size(), rows.size() + SLOTS)
## The line of somebody's own vehicle.
static func own(p: int, car: bool) -> int: return PEOPLE + p * 2 + int(car)
## What the list says of a vehicle. Those of the inhabitants stand in no file: everything follows from who it belongs to.
static func row(line: int) -> Array:
	if line < PEOPLE: return rows[line]
	if rows.is_empty(): _read()
	var i := line - PEOPLE; var kind := Inhabitants.vehicle(i / 2, Inhabitants.CAR if i % 2 else Inhabitants.TWO); var l: Array = _of[kind]; var like: Array = rows[l[i * 31 % l.size()]]
	var q := (i * 500009 + 77) % MANY; var n := q / 96; var s := q % 96; var a := "ABCDEFGHJKLMNPQRSTUVWXYZ"[s / 4]; var b := "IO"[s % 2]; var w := absi(hash(line)) % 100; var k := 0 # no two get the same: 500009 and MANY have no common divisor
	while w >= HOME[k][1]: w -= HOME[k][1]; k += 1
	return ["%s%s%04d" % [HOME[k][0], a + b if s % 4 < 2 else b + a, n + n / 6 + 1], kind] + like.slice(2)
static func known(line: int, kind: String) -> bool: return line >= 0 and (line < rows.size() or line >= PEOPLE and line < PEOPLE + MANY) and row(line)[1] == kind

## The next one of this kind that is not on the road. -1: this kind is not in the list.
static func take(kind: String, from := -1) -> int:
	if rows.is_empty(): _read()
	var l: Array = _of.get(kind, [])
	if from >= 0 and l: _next[kind] = from % l.size() # so that the same one stands at the same place
	for i in l.size():
		var k: int = _next.get(kind, 0); _next[kind] = (k + 1) % l.size()
		if not _out.has(l[k]): _out[l[k]] = true; return l[k]
	return l[0] if l else -1
static func style(line: int) -> int: return STYLE[row(line)[6]]
static func paint(line: int) -> Color: var c: String = row(line)[5]; return Color(c) if c else Color.WHITE
## What the game shows: Toyola Kalya, silver, KA 19 IO 1234.
static func say(line: int) -> String: var q := row(line); return "%s %s%s   %s" % [q[2], q[3], ", " + q[4].to_lower() if q[5] else "", number(line)]
static func hold(line: int) -> void:
	_out[line] = true
	if line >= PEOPLE and not _slot.has(line) and _free: _slot[line] = _free.pop_back(); _spell(_slot[line], row(line)[0]); _letters.update(_table)
static func give_back(line: int) -> void: _out.erase(line); if _slot.has(line): _free.append(_slot[line]); _slot.erase(line)
static func number(line: int) -> String: var n: String = row(line)[0]; return "%s %s %s %s" % [n.substr(0, 2), n.substr(2, 2), n.substr(4, 2), n.substr(6)]

## A plate: metres wide and high, in two rows or in one.
static func plate(size: Vector2, two: bool) -> MeshInstance3D:
	if rows.is_empty(): _read()
	var m := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = size; m.mesh = q; m.material_override = _look; m.set_instance_shader_parameter("two_rows", two); m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.visibility_range_end = 45.0; return m
static func plate_look() -> ShaderMaterial:
	if rows.is_empty(): _read()
	return _look
static func write(m: MeshInstance3D, line: int) -> void: m.set_instance_shader_parameter("line", _slot.get(line, line)); m.set_instance_shader_parameter("style", style(line))
