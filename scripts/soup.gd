class_name Soup
## Triangles with colours in their points, gathered into one mesh, and the same triangles for the physics. Safe to use on a side thread.
var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var t := PackedInt32Array()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var solid := PackedVector3Array() ## three points for each triangle
var kinds := [] ## [what, from which index on]: the check in the running game (tests/audit.gd) asks a mesh what it shows

func now(what: String) -> void: kinds.append([what, t.size()])

## Corners clockwise as seen from the front, beginning at the lower left.
func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color, hard := false) -> void:
	var m := (d - a).cross(b - a).normalized()
	var o := v.size()
	v.append(a); v.append(b); v.append(d); v.append(e)
	for i in 4: n.append(m); c.append(col)
	for i in [0, 1, 2, 0, 2, 3]: t.append(o + i)
	if hard: for p in [a, b, d, a, d, e]: solid.append(p)

func tri(a: Vector3, b: Vector3, d: Vector3, col: Color, hard := false) -> void:
	var m := (d - a).cross(b - a).normalized()
	var o := v.size()
	v.append(a); v.append(b); v.append(d)
	for i in 3: n.append(m); c.append(col); t.append(o + i)
	if hard: solid.append(a); solid.append(b); solid.append(d)

## A box: middle of its floor, half its size along x and z (two directions), and its height. Without a bottom.
func box(at: Vector3, x: Vector3, z: Vector3, high: float, col: Color, hard := false, top := Color(0, 0, 0, 0)) -> void:
	var u := Vector3(0, high, 0)
	var p := [at - x + z, at + x + z, at + x - z, at - x - z]
	for i in 4: var q: Vector3 = p[(i + 1) % 4]; quad(p[i], p[i] + u, q + u, q, col, hard)
	quad(p[0] + u, p[3] + u, p[2] + u, p[1] + u, top if top.a > 0 else col, hard)

## A post with so many sides, narrower at the top if you like.
func post(at: Vector3, r: float, high: float, col: Color, sides := 6, top_r := -1.0, hard := false) -> void:
	var q := top_r if top_r >= 0 else r
	for i in sides:
		var a := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides)); var b := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		quad(at + b * r, at + b * q + Vector3(0, high, 0), at + a * q + Vector3(0, high, 0), at + a * r, col, hard)
		tri(at + Vector3(0, high, 0), at + a * q + Vector3(0, high, 0), at + b * q + Vector3(0, high, 0), col)

## Only for the physics: a thin post.
func stake(at: Vector3, r: float, high: float) -> void:
	var p := [Vector3(-r, 0, r), Vector3(r, 0, r), Vector3(r, 0, -r), Vector3(-r, 0, -r)]
	var u := Vector3(0, high, 0)
	for i in 4: var a: Vector3 = at + p[i]; var b: Vector3 = at + p[(i + 1) % 4]; for k in [a, a + u, b + u, a, b + u, b]: solid.append(k)

func arrays() -> Array:
	if v.is_empty(): return []
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_INDEX] = t
	if not uv.is_empty(): a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TEX_UV2] = uv2
	return a

static func mesh(a: Array, form := Mesh.PRIMITIVE_TRIANGLES) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(form, a)
	return m
