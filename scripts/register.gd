class_name Register
extends RefCounted
## The list of all vehicles in the city: data/vehicles/register.csv, made by tools/make_register.py. Whoever comes onto the road is one of them, with its number and its paint.
static var rows: Array = [] ## [number, kind, make, type, colour, paint or "", which plate]
static var _of := {} ## kind: the lines of the list
static var _next := {}
static var _out := {} ## lines that are on the road now
static var _look: ShaderMaterial
const STYLE := { "private": 0, "hire": 1, "electric-private": 2, "electric-hire": 3 }

static func _read() -> void:
	var f := FileAccess.open("res://data/vehicles/register.csv", FileAccess.READ); f.get_csv_line()
	while not f.eof_reached():
		var l := f.get_csv_line()
		if l.size() > 6: _of.get_or_add(l[1], []).append(rows.size()); rows.append(l)
	var im := Image.create_empty(10, rows.size(), false, Image.FORMAT_R8)
	for i in rows.size(): for k in 10: im.set_pixel(k, i, Color8("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ".find(rows[i][0][k]), 0, 0))
	_look = ShaderMaterial.new(); _look.shader = load("res://scripts/plate.gdshader"); _look.set_shader_parameter("numbers", ImageTexture.create_from_image(im)); _look.set_shader_parameter("letters", load("res://textures/plate_letters.png"))

## The next one of this kind that is not on the road. -1: this kind is not in the list.
static func take(kind: String, from := -1) -> int:
	if rows.is_empty(): _read()
	var l: Array = _of.get(kind, [])
	if from >= 0 and l: _next[kind] = from % l.size() # so that the same one stands at the same place
	for i in l.size():
		var k: int = _next.get(kind, 0); _next[kind] = (k + 1) % l.size()
		if not _out.has(l[k]): _out[l[k]] = true; return l[k]
	return l[0] if l else -1
static func style(line: int) -> int: return STYLE[rows[line][6]]
static func paint(line: int) -> Color: return Color(rows[line][5]) if rows[line][5] else Color.WHITE
## What the game shows: Toyola Kalya, silver, KA 19 IO 1234.
static func say(line: int) -> String: return "%s %s%s   %s" % [rows[line][2], rows[line][3], ", " + rows[line][4].to_lower() if rows[line][5] else "", number(line)]
static func hold(line: int) -> void: _out[line] = true
static func give_back(line: int) -> void: _out.erase(line)
static func number(line: int) -> String: var n: String = rows[line][0]; return "%s %s %s %s" % [n.substr(0, 2), n.substr(2, 2), n.substr(4, 2), n.substr(6)]

## A plate: metres wide and high, in two rows or in one.
static func plate(size: Vector2, two: bool) -> MeshInstance3D:
	if rows.is_empty(): _read()
	var m := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = size; m.mesh = q; m.material_override = _look; m.set_instance_shader_parameter("two_rows", two); m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.visibility_range_end = 45.0; return m
static func plate_look() -> ShaderMaterial:
	if rows.is_empty(): _read()
	return _look
static func write(m: MeshInstance3D, line: int) -> void: m.set_instance_shader_parameter("line", line); m.set_instance_shader_parameter("style", style(line))
