class_name CityMap
extends CanvasLayer
## Minimap in the corner and the big map on M: both drawn from data/city by map.gdshader, so they are as new as the city itself.
signal closed
const YELLOW := Color("ffc21a")
const DARK := Color("22252b")
var main: Node
var big := false
var small_on := true
var mark := Vector2.INF ## a place you have marked, x and z
var _mat: Array[ShaderMaterial] = []
var _small := ColorRect.new()
var _large := ColorRect.new()
var _over := Control.new() ## names, arrow and mark on the big map
var _dot := Control.new() ## the same on the small one
var _say := Label.new()
var _middle := Vector2.ZERO
var _scale := 1.6
var _names: Array = [] ## [name, place, angle, length of the street]

func _init(m: Node) -> void: main = m; layer = 8; process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	var c: City = main.city
	var img := Image.create_from_data(c._gw, c._h.size() / c._gw, false, Image.FORMAT_RF, c._h.to_byte_array()); img.flip_y()
	for i in 2:
		var k := ShaderMaterial.new(); k.shader = load("res://scripts/map.gdshader"); _mat.append(k)
		k.set_shader_parameter("ground", c._mats.ground.get_shader_parameter("map")); k.set_shader_parameter("area", c._mats.ground.get_shader_parameter("area"))
		k.set_shader_parameter("heights", ImageTexture.create_from_image(img)); k.set_shader_parameter("sea", City.SEA); k.set_shader_parameter("round_", i == 0); k.set_shader_parameter("lines", float(i))
	_small.material = _mat[0]; _small.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT); _small.offset_left = 26; _small.offset_right = 246; _small.offset_top = -246; _small.offset_bottom = -26
	_dot.set_anchors_preset(Control.PRESET_FULL_RECT); _dot.draw.connect(_draw_small); _small.add_child(_dot); _small.mouse_filter = Control.MOUSE_FILTER_IGNORE; _dot.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_small)
	_large.material = _mat[1]; _large.set_anchors_preset(Control.PRESET_FULL_RECT); _large.hide(); add_child(_large)
	_over.set_anchors_preset(Control.PRESET_FULL_RECT); _over.draw.connect(_draw_large); _over.mouse_filter = Control.MOUSE_FILTER_IGNORE; _large.add_child(_over); _large.gui_input.connect(_mouse)
	_say.theme = main.look; _say.add_theme_font_size_override("font_size", 22); _say.add_theme_color_override("font_outline_color", DARK); _say.add_theme_constant_override("outline_size", 8); _say.position = Vector2(28, 22); _large.add_child(_say)
	var seen := {} # every street once: its longest piece carries the name
	for l: Array in c.net.lanes:
		var name_: String = c.net.names[int(l[5])]; var p: Array = l[8]
		if name_ == "": continue
		var long := 0.0; for i in range(2, p.size(), 2): long += Vector2(p[i] - p[i - 2], p[i + 1] - p[i - 1]).length()
		var i := int(p.size() / 4) * 2; var j := maxi(i - 2, 0); var d := Vector2(p[i] - p[j], -(p[i + 1] - p[j + 1]))
		if i == j: d = Vector2(p[2] - p[0], -(p[3] - p[1]))
		var at := Vector2((p[i] + p[j]) / 2, -(p[i + 1] + p[j + 1]) / 2); var sum: float = long + (seen[name_][3] if seen.has(name_) else 0.0)
		if not seen.has(name_) or long > seen[name_][4]: seen[name_] = [name_, at, d.angle(), sum, long]
		else: seen[name_][3] = sum
	_names = seen.values(); _names.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])

func _me() -> Transform3D: return main.me.get_global_transform_interpolated() if main.me else (main.player as Player).seen()

func open() -> void:
	big = true; _large.show(); main.label.hide(); var p := _me().origin; _middle = Vector2(p.x, p.z); _scale = 1.6; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; get_tree().paused = true
func close() -> void:
	if not big: return
	big = false; _large.hide(); main.label.show(); get_tree().paused = false; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; closed.emit()

func _process(dt: float) -> void:
	_small.visible = small_on and not big and main.running
	if _small.visible:
		var t := _me(); var fast: float = absf(main.me.speed) if main.me else 0.0
		_mat[0].set_shader_parameter("middle", Vector2(t.origin.x, t.origin.z)); _mat[0].set_shader_parameter("size", _small.size); _mat[0].set_shader_parameter("scale", _near(fast, dt)); _mat[0].set_shader_parameter("turn", -main.cam.yaw); _dot.queue_redraw()
	if not big: return
	var go := Input.get_vector("left", "right", "gas", "back") + Input.get_vector("look_left", "look_right", "look_up", "look_down")
	_middle += go * _scale * 700 * dt; _zoom(1.0 + dt * 1.5 * (Input.get_action_strength("hand") - Input.get_action_strength("run")), _large.size / 2)
	var a: Vector4 = _mat[1].get_shader_parameter("area"); _middle = _middle.clamp(Vector2(a.x, a.y), Vector2(a.x + a.z, a.y + a.w))
	_mat[1].set_shader_parameter("middle", _middle); _mat[1].set_shader_parameter("size", _large.size); _mat[1].set_shader_parameter("scale", _scale); _over.queue_redraw()
	var w := _world(_large.get_local_mouse_position()); _say.text = "Mangalooru     %.0f m above the sea\ndrag or WASD: move    wheel: zoom    right click: mark a place    M or Esc: back" % (main.city.height(w.x, w.y) + City.SEA)
var _is := 0.8
func _near(fast: float, dt: float) -> float: _is = lerpf(_is, 0.8 + clampf(fast / 25.0, 0.0, 1.0) * 0.75, 1.0 - exp(-dt * 1.5)); return _is

func _world(p: Vector2) -> Vector2: return _middle + (p - _large.size / 2) * _scale
func _screen(p: Vector2) -> Vector2: return (p - _middle) / _scale + _large.size / 2
func _zoom(by: float, at: Vector2) -> void: var w := _world(at); _scale = clampf(_scale * by, 0.12, 5.5); _middle += w - _world(at)

func _mouse(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT: _middle -= e.relative * _scale
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: _zoom(0.85, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _zoom(1 / 0.85, e.position)
		elif e.button_index == MOUSE_BUTTON_RIGHT: var w := _world(e.position); mark = Vector2.INF if mark != Vector2.INF and _screen(mark).distance_to(e.position) < 16 else w

func _unhandled_input(e: InputEvent) -> void:
	if big and (e.is_action_pressed("map") or e.is_action_pressed("free") or e.is_action_pressed("ui_cancel")): close(); get_viewport().set_input_as_handled()

func _arrow(on: Control, at: Vector2, angle: float, size: float) -> void:
	for q: Array in [[size + 3.5, DARK], [size, YELLOW]]:
		var p := PackedVector2Array(); for v: Vector2 in [Vector2(0, -1.0), Vector2(0.72, 0.8), Vector2(0, 0.42), Vector2(-0.72, 0.8)]: p.append(at + (v * float(q[0])).rotated(angle))
		on.draw_colored_polygon(p, q[1])
func _pin(on: Control, at: Vector2) -> void: on.draw_circle(at, 9, DARK); on.draw_circle(at, 6.5, Color("ff5a3c"))

func _draw_small() -> void:
	var t := _me(); var m := _dot.size / 2; _arrow(_dot, m, main.cam.yaw - atan2(t.basis.z.x, t.basis.z.z), 13)
	var n := Vector2(0, -1).rotated(main.cam.yaw) * (m.x - 13); _dot.draw_circle(m + n, 12, DARK); _dot.draw_string(main.look.default_font, m + n + Vector2(-6, 6), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
	if mark != Vector2.INF: _pin(_dot, m + ((mark - Vector2(t.origin.x, t.origin.z)).rotated(main.cam.yaw) / _is).limit_length(m.x - 12))

func _draw_large() -> void:
	var f: Font = main.look.default_font; var used: Array[Rect2] = []; var view := Rect2(Vector2.ZERO, _large.size).grow(60)
	for q: Array in _names:
		var at := _screen(q[1]); if q[3] / _scale < 130 or not view.has_point(at): continue
		var px := 19 if q[3] > 900 else 16; var w := f.get_string_size(q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x; var a: float = q[2]
		if absf(a) > PI / 2: a -= PI * signf(a)
		var b := Vector2(absf(cos(a)) * w + 20, absf(sin(a)) * w + 20); var r := Rect2(at - b / 2, b)
		if used.any(func(o: Rect2) -> bool: return o.intersects(r)): continue
		used.append(r); _over.draw_set_transform(at, a)
		_over.draw_string_outline(f, Vector2(-w / 2, 6), q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, 7, Color(1, 0.98, 0.92)); _over.draw_string(f, Vector2(-w / 2, 6), q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, DARK)
	_over.draw_set_transform(Vector2.ZERO, 0)
	if mark != Vector2.INF: _pin(_over, _screen(mark))
	var t := _me(); _arrow(_over, _screen(Vector2(t.origin.x, t.origin.z)), -atan2(t.basis.z.x, t.basis.z.z), 15)
	var bar := 100.0; for m: float in [20.0, 50.0, 100.0, 200.0, 500.0, 1000.0]: if m / _scale < 260: bar = m
	var o := Vector2(_large.size.x - 40 - bar / _scale, _large.size.y - 36); _over.draw_rect(Rect2(o - Vector2(4, 4), Vector2(bar / _scale + 8, 14)), DARK); _over.draw_rect(Rect2(o, Vector2(bar / _scale, 6)), Color.WHITE)
	_over.draw_string_outline(f, o - Vector2(0, 12), "%d m" % int(bar), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 7, DARK); _over.draw_string(f, o - Vector2(0, 12), "%d m" % int(bar), HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
	var c := "Map: Mangalore OSS, © OpenStreetMap contributors"; _over.draw_string_outline(f, Vector2(28, _large.size.y - 28), c, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 7, DARK); _over.draw_string(f, Vector2(28, _large.size.y - 28), c, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
