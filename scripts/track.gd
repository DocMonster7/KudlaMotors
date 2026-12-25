class_name Track
extends Node3D
## The test track: everything the driving has to cope with later in the city. Invented, no real place. Metres; the start looks along -z.
const TAR := "55565c"
var _solid: StaticBody3D

func _ready() -> void:
	_solid = StaticBody3D.new()
	_solid.collision_layer = Vehicle.LAYER_WORLD
	_solid.collision_mask = 0
	var skin := PhysicsMaterial.new()
	skin.friction = 0.8
	_solid.physics_material_override = skin
	add_child(_solid)
	slab(Vector3(400, 1, 400), Vector3(0, -0.5, 0), "8fbf5a")
	paint(Vector2(9, 300), Vector3(0, 0.012, 0), TAR)      # the long road
	paint(Vector2(60, 60), Vector3(40, 0.008, 40), TAR)    # the open square for bends
	for i in 48: paint(Vector2(0.14, 2.4), Vector3(0, 0.02, -147 + i * 6.2), "f4f1e8")
	for i in 3: hump(Vector3(0, 0, -30 - i * 14), 9.0, 3.4, 0.1)
	hump(Vector3(0, 0, -76), 9.0, 0.9, 0.07)
	hill(Vector3(-16, 0, 20), 7.0, 0.09, 40.0, 3.6)   # about as steep as a hard town hill
	hill(Vector3(-30, 0, 20), 7.0, 0.18, 24.0, 4.3)   # twice that
	for s in [-1, 1]: slab(Vector3(3, 0.15, 90), Vector3(6.2 * s, 0.075, -45), "c9b79a")  # raised footpaths with a kerb
	slab(Vector3(12, 3, 0.4), Vector3(0, 1.5, -140), "d9775f")
	for i in 7: cone(Vector3(24 + i * 6.0, 0, 40 + (1.2 if i % 2 else -1.2)))
	for y in 4:
		for x in 4 - y: crate(Vector3(12 + x * 0.72 + y * 0.36, 0.33 + y * 0.66, -8))
	for i in 6: house(Vector3(13.2 * (1 if i % 2 else -1), 0, -22 - (i / 2) * 20), PI / 2 * (-1 if i % 2 else 1), i)
	palms()
	tufts()

func slab(size: Vector3, at: Vector3, colour: String, turn := Vector3.ZERO) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b; c.position = at; c.rotation = turn
	_solid.add_child(c)
	Style.add(self, Style.block(size), colour, at, turn)

func paint(size: Vector2, at: Vector3, colour: String) -> void:
	var m := PlaneMesh.new()
	m.size = size
	Style.add(self, m, colour, at)

## A round hump across the road: wide across, long the way one drives.
func hump(at: Vector3, wide: float, long: float, high: float) -> void:
	var n := 12
	var pts := PackedVector3Array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := func(i: int) -> float: return high * sin(PI * i / n)
	for i in n + 1:
		for s in [-1, 1]: pts.append(Vector3(s * wide / 2, y.call(i), (float(i) / n - 0.5) * long))
	for i in n + 1: for s in [-1, 1]: pts.append(Vector3(s * wide / 2, -0.2, (float(i) / n - 0.5) * long))
	for i in n:
		var q := i * 2
		for k in [q, q + 1, q + 2, q + 1, q + 3, q + 2]:
			st.set_normal(Vector3(0, 1, 0)); st.add_vertex(pts[k] + Vector3(0, 0.015, 0))
	var c := CollisionShape3D.new()
	var h := ConvexPolygonShape3D.new()
	h.points = pts
	c.shape = h; c.position = at
	_solid.add_child(c)
	Style.add(self, st.commit(), "e8c547", at)

## Up, flat, and down again.
func hill(at: Vector3, wide: float, slope: float, run: float, high: float) -> void:
	var a := atan(slope)
	var l := high / sin(a)
	var up := high / slope
	for s in [1, -1]:
		slab(Vector3(wide, 0.4, l), at + Vector3(0, high / 2 - 0.2 / cos(a), s * (run / 2 + up / 2)), TAR, Vector3(a * s, 0, 0))
	slab(Vector3(wide, 0.4, run), at + Vector3(0, high - 0.2, 0), TAR)

func loose(mass: float, shape: Shape3D, at: Vector3) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.mass = mass
	b.collision_layer = Vehicle.LAYER_LOOSE
	b.collision_mask = 15
	var c := CollisionShape3D.new()
	c.shape = shape
	b.add_child(c)
	b.position = at
	add_child(b)
	return b

func cone(at: Vector3) -> void:
	var s := CylinderShape3D.new()
	s.radius = 0.16; s.height = 0.7
	var b := loose(3, s, at + Vector3(0, 0.36, 0))
	var m := CylinderMesh.new()
	m.top_radius = 0.03; m.bottom_radius = 0.17; m.height = 0.7; m.radial_segments = 10; m.rings = 1
	Style.add(b, m, "f26a21")
	Style.add(b, Style.block(Vector3(0.42, 0.04, 0.42)), "f26a21", Vector3(0, -0.33, 0))

func crate(at: Vector3) -> void:
	var s := BoxShape3D.new()
	s.size = Vector3.ONE * 0.64
	var b := loose(9, s, at)
	Style.add(b, Style.block(s.size), "c98f4e")
	Style.add(b, Style.block(Vector3(0.66, 0.1, 0.66)), "a8713a", Vector3(0, 0.2, 0))
	Style.add(b, Style.block(Vector3(0.66, 0.1, 0.66)), "a8713a", Vector3(0, -0.2, 0))

## A town house from numbers: floors, shutters below, windows with a sunshade above, a tank on the roof. The city's buildings will come from data the same way.
func house(at: Vector3, turn: float, seed_: int) -> void:
	var walls := ["f3d9a4", "e9a58c", "a9cfd0", "f1efe4", "d6c1e0", "bcd69a"]
	var shutters := ["3f7fbf", "c94f4f", "4f9e6a"]
	var floors := 2 + seed_ % 3
	var w := 11.0; var d := 8.0; var h := 3.2 * floors
	var n := Node3D.new()
	n.position = at; n.rotation.y = turn
	add_child(n)
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(w, h, d)
	c.shape = b
	c.transform = n.transform * Transform3D(Basis(), Vector3(0, h / 2, 0))
	_solid.add_child(c)
	Style.add(n, Style.block(Vector3(w, h, d)), walls[seed_ % 6], Vector3(0, h / 2, 0))
	Style.add(n, Style.block(Vector3(w + 0.3, 0.35, d + 0.3)), "f7f3ea", Vector3(0, h + 0.15, 0))
	for i in 3:
		var x := (i - 1) * 3.5
		Style.add(n, Style.block(Vector3(2.8, 2.4, 0.1)), shutters[(seed_ + i) % 3], Vector3(x, 1.25, d / 2 + 0.03))
		Style.add(n, Style.block(Vector3(3.1, 0.55, 0.16)), ["f2b705", "f7f3ea", "e4572e"][(seed_ * 2 + i) % 3], Vector3(x, 2.8, d / 2 + 0.06))
		for f in range(1, floors):
			Style.add(n, Style.block(Vector3(1.5, 1.4, 0.1)), "5b7f95", Vector3(x, f * 3.2 + 1.6, d / 2 + 0.03))
			Style.add(n, Style.block(Vector3(1.9, 0.1, 0.6)), "f7f3ea", Vector3(x, f * 3.2 + 2.45, d / 2 + 0.3))
	var t := CylinderMesh.new()
	t.top_radius = 0.7; t.bottom_radius = 0.75; t.height = 1.3; t.radial_segments = 12; t.rings = 1
	Style.add(n, t, "26262a", Vector3(3, h + 0.95, -1.5))

func wind(colour: String, sway: float) -> ShaderMaterial:
	var s := Shader.new()
	s.code = "shader_type spatial; render_mode cull_disabled, diffuse_toon, specular_disabled; uniform vec3 c : source_color; uniform float sway; void vertex(){ vec3 w=(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xyz; float t=TIME*1.3+w.x*.3+w.z*.2; VERTEX.x+=sin(t+length(VERTEX.xz)*.5)*sway*length(VERTEX.xz); VERTEX.y+=sin(t*1.7+VERTEX.x)*sway*.6*length(VERTEX.xz); } void fragment(){ ALBEDO=c*(FRONT_FACING?1.:.82); }"
	var m := ShaderMaterial.new()
	m.shader = s
	var k := Color(colour)
	m.set_shader_parameter("c", Vector3(k.r, k.g, k.b)); m.set_shader_parameter("sway", sway)
	return m

func many(mesh: Mesh, material: Material, places: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = places.size()
	for i in places.size(): mm.set_instance_transform(i, places[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = material
	add_child(n)

## Coconut palms: one shape for all trunks and one for all crowns, so a hundred cost two draws.
func palms() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	for i in 90:
		var side := 1 if i % 2 else -1
		var at := Vector3(side * r.randf_range(21, 60), 0, r.randf_range(-140, 5))
		var h := r.randf_range(7, 11.5)
		var lean := Basis(Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized(), r.randf_range(0.02, 0.13))
		trunks.append(Transform3D(lean * Basis().scaled(Vector3(1, h, 1)), at))
		crowns.append(Transform3D(lean * Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.85, 1.15)), at + lean * Vector3(0, h, 0)))
		var c := CollisionShape3D.new()
		var s := CylinderShape3D.new()
		s.radius = 0.2; s.height = 4
		c.shape = s; c.position = at + Vector3(0, 2, 0)
		_solid.add_child(c)
	var t := CylinderMesh.new()
	t.top_radius = 0.12; t.bottom_radius = 0.22; t.height = 1.0; t.radial_segments = 7; t.rings = 1
	var st := SurfaceTool.new()
	st.create_from(t, 0)
	var moved := SurfaceTool.new()
	moved.begin(Mesh.PRIMITIVE_TRIANGLES)
	moved.append_from(t, 0, Transform3D(Basis(), Vector3(0, 0.5, 0)))
	many(moved.commit(), Style.mat("9b7a58"), trunks)
	var leaf := SurfaceTool.new()
	leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 11:
		var turn := Basis(Vector3.UP, TAU * k / 11.0)
		var up := 0.75 if k % 2 else 0.35
		var p := []
		for q in 6:
			var x := q / 5.0
			var w: float = [0.08, 0.42, 0.5, 0.42, 0.26, 0.02][q]
			var mid := Vector3(x * 3.3, up * sin(x * 2.0) * 1.1 - x * x * 1.7, 0)
			p.append([turn * (mid + Vector3(0, -w * 0.45, w)), turn * mid, turn * (mid + Vector3(0, -w * 0.45, -w))])
		for q in 5:
			for e in 2:
				var a: Vector3 = p[q][e]; var b: Vector3 = p[q + 1][e]; var c: Vector3 = p[q + 1][e + 1]; var d: Vector3 = p[q][e + 1]
				var nn := (b - a).cross(d - a).normalized()
				if nn.y < 0: nn = -nn
				leaf.set_normal(nn)
				for z in [a, b, c, a, c, d]: leaf.add_vertex(z)
	many(leaf.commit(), wind("4f9e3f", 0.025), crowns)

func tufts() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var places: Array[Transform3D] = []
	for i in 900:
		var side := 1 if i % 2 else -1
		places.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.6, 1.4)), Vector3(side * r.randf_range(19, 62), 0, r.randf_range(-145, 8))))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for k in 5:
		var a := TAU * k / 5.0
		var o := Vector3(cos(a), 0, sin(a))
		var s := Vector3(-o.z, 0, o.x) * 0.06
		for z in [o * 0.05 - s, o * 0.05 + s, o * 0.3 + Vector3(0, 0.42, 0)]: st.add_vertex(z)
	many(st.commit(), wind("6fae45", 0.1), places)
