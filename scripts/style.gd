class_name Style
## The cartoon look: flat colours, toon light, a few shared materials and shapes. Nothing here uses a picture file.
static var _mats := {}
static var _shapes := {}

static func mat(hex: String, two_sided := false) -> StandardMaterial3D:
	var key := hex + str(two_sided)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.roughness = 0.9
		if two_sided: m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]

## A box whose top may be narrower (tw, tl) and moved along z.
static func block(size: Vector3, tw := 1.0, tl := 1.0, shift := 0.0) -> ArrayMesh:
	var key := [size, tw, tl, shift]
	if _shapes.has(key): return _shapes[key]
	var a := size * 0.5
	var p := []
	for y in [0, 1]:
		for c in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			p.append(Vector3(c[0] * a.x * (tw if y else 1.0), a.y * (1 if y else -1), c[1] * a.z * (tl if y else 1.0) + (shift if y else 0.0)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7], [3, 2, 1, 0]]:
		var n: Vector3 = (p[f[2]] - p[f[0]]).cross(p[f[1]] - p[f[0]]).normalized()
		if n.dot((p[f[0]] + p[f[2]]) * 0.5) < 0: n = -n; f = [f[3], f[2], f[1], f[0]]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.add_vertex(p[f[i]])
	_shapes[key] = st.commit()
	return _shapes[key]

static func add(parent: Node3D, mesh: Mesh, hex: String, at := Vector3.ZERO, turn := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat(hex)
	m.position = at
	m.rotation = turn
	parent.add_child(m)
	return m
