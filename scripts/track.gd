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
	street()
	things()
	palms()
	trees()
	green()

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
	s.radius = 0.16; s.height = 0.76
	loose(3, s, at + Vector3(0, 0.39, 0)).add_child(model("props/cone", Vector3(0, -0.38, 0)))

func crate(at: Vector3) -> void:
	var s := BoxShape3D.new()
	s.size = Vector3.ONE * 0.65
	loose(9, s, at).add_child(model("props/crate", Vector3(0, -0.33, 0)))

func drum(at: Vector3, id: String) -> void:
	var s := CylinderShape3D.new()
	s.radius = 0.31; s.height = 0.92
	loose(18, s, at + Vector3(0, 0.47, 0)).add_child(model("props/" + id, Vector3(0, -0.465, 0)))

## A model from the folder models, standing on the ground, its front along +z.
static func model(id: String, at: Vector3, turn := 0.0) -> Node3D:
	var n: Node3D = load("res://models/%s.gltf" % id if ResourceLoader.exists("res://models/%s.gltf" % id) else "res://models/%s.glb" % id).instantiate()
	Style.toon(n)
	n.position = at; n.rotation.y = turn
	return n

static func first_mesh(id: String) -> Mesh:
	var n := model(id, Vector3.ZERO)
	var m: Mesh = (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	if id.begins_with("nature"): for i in m.get_surface_count(): (m.surface_get_material(i) as BaseMaterial3D).normal_enabled = false
	n.free()
	return m

## Houses, shops and offices in a row on both sides, wall to wall with a small gap.
const LEFT := ["restaurant", "flats-yellow", "house-teal", "bus-stop", "hotel-red", "bank", "tower-lilac", "bungalow-yellow", "gym", "house-pale", "tower-green"]
const RIGHT := ["bakery", "tower-red", "flats-orange", "police-station", "house-yellow", "petrol-station", "hotel-yellow", "flats-red", "hospital", "house-green", "tower-purple"]
const OPEN := ["bus-stop", "petrol-station"] ## one can stand under their roof
func street() -> void:
	for side in [-1, 1]:
		var z := -13.0
		for id: String in (LEFT if side < 0 else RIGHT):
			var n := model("city/" + id, Vector3.ZERO, -PI / 2 * side)
			var b := (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).get_aabb()
			n.position = Vector3(side * (8.4 + b.size.z / 2), 0, z - b.size.x / 2)
			z -= b.size.x + 1.4
			add_child(n)
			if id in OPEN: exact(n)
			else: solid_of(n)
	for k in [["supermarket", Vector3(40, 0, 78), PI], ["train-station", Vector3(66, 0, 77), PI], ["hotel-white", Vector3(82, 0, 40), -PI / 2]]: # round the open square
		var n := model("city/" + k[0], k[1], k[2])
		add_child(n); solid_of(n)

func things() -> void:
	for i in 12: # street lamps, the arm over the road
		var side := 1 if i % 2 else -1
		var n := model("props/lamp-arm", Vector3(side * 5.0, 0.15, -4 - i * 11.5), -PI / 2 * side)
		add_child(n); post(n.position, 0.1)
	for i in 4: var n := model("props/lamp-double", Vector3([14, 66, 14, 66][i], 0, [14, 14, 66, 66][i])); add_child(n); post(n.position, 0.1)
	for i in 4: var n := model("props/container-" + ["blue", "red", "yellow", "green"][i], Vector3(72.5, 0 if i < 3 else 2.37, [20, 22.6, 25.2, 21.4][i]), PI / 2); add_child(n); solid_of(n)
	for i in 6: drum(Vector3(64 + i % 3 * 0.8, 0, 29 + i / 3 * 0.9), ["drum-green", "drum-yellow", "drum-blue"][i % 3])
	for i in 4: var n := model("props/barrier-block" + ("-stop" if i % 3 == 0 else ""), Vector3(-4.2 + i * 2.8, 0, -137)); add_child(n); solid_of(n)
	for k in [["props/barrier-stand", Vector3(16, 0, 3)], ["props/warning-panel", Vector3(14, 0, 3)], ["props/barrier-boards", Vector3(-10.5, 0, 0)], ["props/bin", Vector3(-7.2, 0.15, -9)], ["props/dog", Vector3(-6.6, 0.15, -3.5)], ["props/crow", Vector3(-5.4, 0.15, -2)], ["props/crow", Vector3(5.2, 0.15, -1.2)], ["props/crow", Vector3(6.1, 0.15, -0.8)]]:
		var n := model(k[0], k[1], k[1].x * 2.0 + k[1].z)
		add_child(n)
		if not k[0].contains("crow"): solid_of(n)

func post(at: Vector3, r: float) -> void:
	var c := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = r; s.height = 4
	c.shape = s; c.position = at + Vector3(0, 2, 0)
	_solid.add_child(c)

## A box round a model, as big as the model.
func solid_of(n: Node3D) -> void:
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var t := global_transform.affine_inverse() * m.global_transform
		var b := m.get_aabb()
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = b.size * t.basis.get_scale()
		c.shape = s
		c.transform = Transform3D(t.basis.orthonormalized(), t * b.get_center())
		_solid.add_child(c)

## The shape itself, for things one can walk or drive into.
func exact(n: Node3D) -> void:
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var c := CollisionShape3D.new()
		var s := m.mesh.create_trimesh_shape()
		s.backface_collision = true
		c.shape = s; c.transform = global_transform.affine_inverse() * m.global_transform
		_solid.add_child(c)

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

## Coconut palms in eleven shapes (Jesiel Ternero, CC BY): each shape is drawn once for all its trees, and all sway a little.
const PALMS := ["adult-03", "adult-04", "adult-05", "adult-06", "adult-07", "adult-08", "adult-09", "adult-10", "young-02", "young-05", "young-09"]
func palms() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var places := {}
	for i in 90:
		var side := 1 if i % 2 else -1
		var at := Vector3(side * r.randf_range(27, 64), 0, r.randf_range(-140, 5))
		if not places.has(PALMS[i % 11]): places[PALMS[i % 11]] = [] as Array[Transform3D]
		places[PALMS[i % 11]].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.85, 1.15)), at))
		post(at, 0.2)
	var s := Shader.new()
	s.code = "shader_type spatial; render_mode cull_disabled, diffuse_lambert, specular_disabled; void vertex(){ vec3 w=(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xyz; float t=TIME*1.3+w.x*.3+w.z*.2; float k=VERTEX.y*VERTEX.y*.0012; VERTEX.x+=sin(t)*k; VERTEX.z+=sin(t*.8+1.)*k*.6; VERTEX.y+=sin(t*1.9+VERTEX.x*1.5)*.02*length(VERTEX.xz)*step(2.,VERTEX.y); } void fragment(){ ALBEDO=COLOR.rgb; }"
	var m := ShaderMaterial.new()
	m.shader = s
	for id in places:
		var n := model("palms/" + id, Vector3.ZERO)
		many((n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh, m, places[id])
		n.free()

## The first mesh of a model, with its size on the street in it.
func mesh_of(id: String) -> Mesh:
	var n: Node3D = load("res://models/nature/%s.gltf" % id).instantiate()
	var m: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
	var out := m.mesh
	for i in out.get_surface_count(): # flat cartoon light, like everything else
		var k: BaseMaterial3D = out.surface_get_material(i)
		k.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		k.normal_enabled = false
	n.free()
	return out

## Street trees and a few behind the houses (Quaternius, CC0). Single nodes, so that far ones use their lighter version.
func trees() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var kinds: Array[Mesh] = []
	for i in 5: kinds.append(mesh_of("CommonTree_%d" % (i + 1)))
	for i in 46:
		var side := 1 if i % 2 else -1
		var at := Vector3(side * 7.3, 0.15, -11 - (i / 2) * 13.5) if i < 14 else Vector3(side * r.randf_range(29, 60), 0, r.randf_range(-140, 0))
		var m := MeshInstance3D.new()
		m.mesh = kinds[i % 5]
		m.position = at
		m.rotation.y = r.randf() * TAU
		m.scale = Vector3.ONE * r.randf_range(0.75, 1.1)
		add_child(m)
		var c := CollisionShape3D.new()
		var s := CylinderShape3D.new()
		s.radius = 0.3; s.height = 4
		c.shape = s; c.position = at + Vector3(0, 2, 0)
		_solid.add_child(c)

func green() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for k in [["Grass_Common_Short", 700, 0.5], ["Grass_Wispy_Short", 350, 0.5], ["Bush_Common", 60, 0.8], ["Bush_Common_Flowers", 40, 0.8], ["Fern_1", 50, 0.5], ["Flower_3_Group", 60, 0.7]]:
		var places: Array[Transform3D] = []
		for i in k[1]:
			var side := 1 if i % 2 else -1
			places.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * k[2] * r.randf_range(0.7, 1.3)), Vector3(side * r.randf_range(26, 62), 0, r.randf_range(-145, 8))))
		many(mesh_of(k[0]), null, places)
