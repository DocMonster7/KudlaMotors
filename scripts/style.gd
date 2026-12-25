class_name Style
## The cartoon look: flat colours, toon light, a few shared materials and shapes. Nothing here uses a picture file.
static var _mats := {}
static var _shapes := {}

static func mat(hex: String, two_sided := false) -> StandardMaterial3D:
	var key := hex + str(two_sided)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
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

## Models from elsewhere get the same flat cartoon light as everything else.
static func toon(n: Node) -> void:
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false): toon_mesh(m.mesh)
	if n is MeshInstance3D: toon_mesh(n.mesh)

static func toon_mesh(mesh: Mesh) -> void:
	for i in mesh.get_surface_count():
		var k := mesh.surface_get_material(i) as BaseMaterial3D
		if k: k.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT; k.specular_mode = BaseMaterial3D.SPECULAR_DISABLED; k.metallic = 0.0

## For meshes with their colours in their points.
static func painted() -> StandardMaterial3D:
	if not _mats.has("painted"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT; m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED; m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["painted"] = m
	return _mats["painted"]

## The same, for palms and simple trees: they sway a little, and no two have quite the same green.
static func sways() -> ShaderMaterial:
	if not _mats.has("sways"):
		var s := Shader.new()
		s.code = "shader_type spatial; render_mode cull_disabled, diffuse_lambert, specular_disabled; varying float hue; void vertex(){ vec3 w=(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xyz; hue=fract(w.x*.37+w.z*.73); float t=TIME*1.3+w.x*.3+w.z*.2; float k=VERTEX.y*VERTEX.y*.0012; VERTEX.x+=sin(t)*k; VERTEX.z+=sin(t*.8+1.)*k*.6; VERTEX.y+=sin(t*1.9+VERTEX.x*1.5)*.02*length(VERTEX.xz)*step(2.,VERTEX.y); } void fragment(){ vec3 c=pow(COLOR.rgb,vec3(2.2)); ALBEDO=c*mix(vec3(.82,.92,.8),vec3(1.2,1.08,.95),hue); }"
		var m := ShaderMaterial.new()
		m.shader = s
		_mats["sways"] = m
	return _mats["sways"]

## Many small pieces as one mesh: plain colours go into the points (one draw for all of them), pieces with a picture keep their own.
static func in_one(all: Array) -> ArrayMesh:
	var plain := SurfaceTool.new(); var pics := {}; var any := false
	plain.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Array in all:
		var m: Mesh = q[0]; var t: Transform3D = q[1]
		for i in m.get_surface_count():
			var k := m.surface_get_material(i) as BaseMaterial3D
			if k and k.albedo_texture:
				if not pics.has(k): pics[k] = SurfaceTool.new(); pics[k].begin(Mesh.PRIMITIVE_TRIANGLES)
				pics[k].append_from(m, i, t); continue
			var a := m.surface_get_arrays(i); var c := PackedColorArray(); c.resize(a[Mesh.ARRAY_VERTEX].size()); c.fill(k.albedo_color if k else Color.WHITE)
			var b := []; b.resize(Mesh.ARRAY_MAX); b[Mesh.ARRAY_VERTEX] = a[Mesh.ARRAY_VERTEX]; b[Mesh.ARRAY_NORMAL] = a[Mesh.ARRAY_NORMAL]; b[Mesh.ARRAY_COLOR] = c; b[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
			var one := ArrayMesh.new(); one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
			plain.append_from(one, 0, t); any = true
	var out := ArrayMesh.new()
	if any: plain.commit(out); out.surface_set_material(0, painted())
	for k in pics: pics[k].commit(out); out.surface_set_material(out.get_surface_count() - 1, k)
	toon_mesh(out)
	return out
