class_name Builder
extends Node3D
## Build your own things into the city: B switches it on and off. After the Starter Kit City Builder by Kenney (MIT): grid, turning by 90 degrees, building, taking away, saving.
## Changed: it follows the hills, knows more pieces, and everything is solid. What you build is yours and invented; it is kept in user://built.json and never mixed with the map data.
const CELL := 8.0
const KENNEY := ["building-small-a", "building-small-b", "building-small-c", "building-small-d", "building-garage", "grass-trees", "grass-trees-tall", "grass", "pavement", "pavement-fountain", "road-straight", "road-straight-lightposts", "road-corner", "road-split", "road-intersection"]
const MORE := ["city/bungalow-orange", "city/house-teal", "city/flats-yellow", "city/flats-red", "city/hotel-white", "city/bakery", "city/restaurant", "city/supermarket", "city/gym", "city/petrol-station", "city/bus-stop", "city/train-station", "props/container-red", "props/barrier-block", "props/barrier-boards", "props/barrel", "props/bin", "props/lamp-double", "palms/adult-08", "nature/CommonTree_1", "nature/Bush_Common_Flowers"]
var main: Node
var on := false
var index := 0
var turn := 0
var file := "user://built.json"
var cam := Camera3D.new()
var _built := {} ## cell -> [piece, turn, node]
var _show_ := Node3D.new()
var _ring: MeshInstance3D
var _at := Vector3.ZERO
var _zoom := 60.0
var _label := Label.new()
var _ear := AudioStreamPlayer.new()

func _init(m: Node) -> void: main = m
func pieces() -> Array: return KENNEY + MORE

func _ready() -> void:
	cam.fov = 45; cam.far = 1200; cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(cam); add_child(_show_); add_child(_ear); _ear.volume_db = -14
	_show_.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var t := BoxMesh.new(); t.size = Vector3(CELL, 0.12, CELL); var k := StandardMaterial3D.new(); k.albedo_color = Color(1, 0.85, 0.2, 0.45); k.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; k.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring = MeshInstance3D.new(); _ring.mesh = t; _ring.material_override = k; add_child(_ring)
	var ui := CanvasLayer.new(); ui.add_child(_label); add_child(ui); _label.position = Vector2(28, 22); _label.theme = main.look; _label.add_theme_font_size_override("font_size", 24)
	_show_.hide(); _ring.hide(); _label.hide(); load_all()

func _switch(to: bool) -> void:
	on = to; visible = true; _show_.visible = to; _ring.visible = to; _label.visible = to; main.label.visible = not to
	if to: _at = main.player._base.origin if not main.me else main.me.global_position; cam.make_current(); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; _pick(0)
	else:
		main.cam.make_current(); save_all()
		if not main.args.has("seconds"): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func toggle() -> void: _switch(not on)
func _say(id: String) -> void: _ear.stream = load("res://sounds/%s.ogg" % id); _ear.pitch_scale = randf_range(0.9, 1.1); _ear.play()

## A piece as a node, standing on the ground, with something to bump into if it is real.
func make(i: int, solid: bool) -> Node3D:
	var id: String = pieces()[i]; var n := Track.model("builder/" + id if i < KENNEY.size() else id, Vector3.ZERO)
	if i < KENNEY.size(): n.scale = Vector3.ONE * CELL
	var out := StaticBody3D.new(); out.collision_layer = Vehicle.LAYER_WORLD if solid else 0; out.collision_mask = 0; out.add_child(n)
	if solid:
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var f := PackedVector3Array(); var t := n.transform * m.transform
			var c := CollisionShape3D.new()
			if id.begins_with("palms") or id.begins_with("nature"): var y := CylinderShape3D.new(); y.radius = 0.25; y.height = 4; c.shape = y; c.position.y = 2
			else:
				for p in m.mesh.get_faces(): f.append(t * p)
				var s := ConcavePolygonShape3D.new(); s.set_faces(f); s.backface_collision = true; c.shape = s
			out.add_child(c)
	return out

func _pick(by: int) -> void:
	index = wrapi(index + by, 0, pieces().size())
	for c in _show_.get_children(): c.queue_free()
	_show_.add_child(make(index, false))
	if by: _say("toggle")

func cell(p: Vector3) -> Vector2i: return Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))
func _place(c: Vector2i) -> Vector3: var p := Vector3(c.x * CELL, 0, c.y * CELL); p.y = main.city.height(p.x, p.z) if main.city else 0.0; return p

func build(c: Vector2i, i: int, t: int) -> void:
	demolish(c)
	var n := make(i, true); add_child(n); n.position = _place(c) + Vector3(0, 0.03, 0); n.rotation.y = t * PI / 2; _built[c] = [i, t, n]
func demolish(c: Vector2i) -> bool:
	if not _built.has(c): return false
	_built[c][2].queue_free(); _built.erase(c); return true

func save_all() -> void:
	if _built.is_empty() and not FileAccess.file_exists(file): return
	var l := []
	for c: Vector2i in _built: l.append([pieces()[_built[c][0]], c.x, c.y, _built[c][1]])
	FileAccess.open(file, FileAccess.WRITE).store_string(JSON.stringify(l))
func load_all() -> void:
	if not FileAccess.file_exists(file): return
	var l: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not l is Array: return
	for q: Variant in l: if q is Array and q.size() == 4 and pieces().has(q[0]): build(Vector2i(int(q[1]), int(q[2])), pieces().find(q[0]), int(q[3]))

func count() -> int: return _built.size()

func _unhandled_input(e: InputEvent) -> void:
	if not on: return
	if e is InputEventMouseButton and e.pressed:
		get_viewport().set_input_as_handled()
		if e.button_index == MOUSE_BUTTON_LEFT: build(cell(_ring.position), index, turn); _say("placement-" + ["a", "b"].pick_random())
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			if demolish(cell(_ring.position)): _say("removal-" + ["a", "b"].pick_random())
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP: _zoom = maxf(20, _zoom * 0.9)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _zoom = minf(220, _zoom / 0.9)
	elif e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_MIDDLE: main.cam.yaw -= e.screen_relative.x * 0.005
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_Q: _pick(-1)
		elif e.physical_keycode == KEY_E: _pick(1)
		elif e.physical_keycode == KEY_R: turn = (turn + 1) % 4; _say("rotate")
		else: return
		get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	if not on: return
	var yaw: float = main.cam.yaw; var d := Vector3(Input.get_axis("left", "right"), 0, Input.get_axis("gas", "back")).limit_length() * _zoom * dt * (2.0 if Input.is_action_pressed("run") else 1.0)
	_at += Basis(Vector3.UP, yaw) * d
	if main.city: _at.y = lerpf(_at.y, main.city.height(_at.x, _at.z), 1.0 - exp(-dt * 6))
	cam.position = _at + Basis(Vector3.UP, yaw) * Vector3(0, _zoom * 0.8, _zoom * 0.6); cam.look_at(_at)
	var m := get_viewport().get_mouse_position(); var from := cam.project_ray_origin(m); var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(m) * 900, Vehicle.LAYER_WORLD)); var p := _at
	if not hit.is_empty(): p = hit.position
	_ring.position = _place(cell(p)) + Vector3(0, 0.15, 0); _show_.position = _show_.position.lerp(_ring.position, minf(dt * 30, 1)); _show_.rotation.y = lerp_angle(_show_.rotation.y, turn * PI / 2, minf(dt * 20, 1))
	_label.text = "BUILD MODE   %s   (%d of %d)\nleft click build   right click take away   Q E other piece   R turn   WASD move   wheel zoom   B back to the game" % [pieces()[index].get_file().replace("-", " ").capitalize(), index + 1, pieces().size()]
