class_name Street
extends Node3D
## What the road needs besides its lines: bus stops with their sign and the box on the road (IRC:35-2015, 12.2: 15 m long, 0.1 m lines, the words BUS STOP), and police barricades where somebody saw one.
const LETTERS := { "B": [[0, 0, 0, 2], [0, 2, 0.8, 2], [0.8, 2, 0.8, 1.1], [0, 1, 0.9, 1], [0.9, 1, 0.9, 0], [0.9, 0, 0, 0]], "U": [[0, 2, 0, 0], [0, 0, 0.9, 0], [0.9, 0, 0.9, 2]], "S": [[0.9, 2, 0, 2], [0, 2, 0, 1], [0, 1, 0.9, 1], [0.9, 1, 0.9, 0], [0.9, 0, 0, 0]], "T": [[0, 2, 0.9, 2], [0.45, 2, 0.45, 0]], "O": [[0, 0, 0, 2], [0, 2, 0.9, 2], [0.9, 2, 0.9, 0], [0.9, 0, 0, 0]], "P": [[0, 0, 0, 2], [0, 2, 0.9, 2], [0.9, 2, 0.9, 1], [0.9, 1, 0, 1]] }
var city: City
var traffic: Traffic
var barricades: Array[Vector2] = [] ## where they stand
var signs: Array[Vector3] = [] ## of each stop, for the checks

func _init(c: City, t: Traffic) -> void: city = c; traffic = t

func _ready() -> void:
	var blue := _plain("1f56a8"); var white := _plain("f4f4f0"); var black := _plain("202226"); var grey := _plain("5b6168"); var yellow := _plain("e0ab22"); var red := _plain("c8352b")
	for z: Array in traffic.buses.stops:
		var p := traffic.lanes[int(z[0])]; var s: float = z[1]; var at := traffic._point(p, s); var way := (traffic._point(p, s) - traffic._point(p, s - 2.0)).normalized(); var left := Vector2(way.y, -way.x)
		var soup := Soup.new(); var o := city.on_ground(at.x, at.y); var line := func(a: Vector2, b: Vector2, half: float) -> void: city._strip(soup, a, b, half, o)
		var back := maxf(s - 15.0, 2.0); var n := maxi(1, int((s - back) / 3.0)); var half := 1.35
		for k in n: # along the bend of the road
			var a := traffic._point(p, lerpf(back, s, float(k) / n)); var b := traffic._point(p, lerpf(back, s, float(k + 1) / n)); for g: float in [-half, half]: line.call(a + left * g, b + left * g, 0.05)
		var q := traffic._point(p, back)
		for e: Vector2 in [at, q]: line.call(e - left * half, e + left * half, 0.05)
		if s - back > 12.0:
			for w: Array in [["BUS", 9.0], ["STOP", 4.5]]: # to be read by whoever comes along: the first word lies nearer
				var word: String = w[0]; var wide := 2.0 / word.length(); var foot := traffic._point(p, s - float(w[1])); var x0 := -1.0
				for i in word.length(): for l: Array in LETTERS[word[i]]: line.call(foot - left * (x0 + (i + l[0] * 0.75) * wide) + way * l[1], foot - left * (x0 + (i + l[2] * 0.75) * wide) + way * l[3], 0.06)
		var m := MeshInstance3D.new(); var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, soup.arrays()); m.mesh = mesh; m.material_override = city._mats["paint"]; m.position = o; m.visibility_range_end = 260; add_child(m)
		var f := at
		for i in 60: # beside the road, in front of the houses
			var next := f + left * 0.2
			if city.edge(f.x, f.y) > 0.6 or city.edge(next.x, next.y, 1) < 0.12: break
			f = next
		var post := Node3D.new(); post.position = city.on_ground(f.x, f.y); post.rotation.y = atan2(-way.x, -way.y); add_child(post); signs.append(post.position)
		_box(post, Vector3(0.07, 2.9, 0.07), Vector3(0, 1.45, 0), grey); _box(post, Vector3(0.6, 0.8, 0.04), Vector3(0, 2.55, 0.05), blue); _box(post, Vector3(0.46, 0.46, 0.05), Vector3(0, 2.62, 0.055), white)
		_box(post, Vector3(0.3, 0.24, 0.06), Vector3(0, 2.66, 0.06), black); _box(post, Vector3(0.24, 0.1, 0.07), Vector3(0, 2.69, 0.06), white); for x: float in [-0.1, 0.1]: _box(post, Vector3(0.06, 0.05, 0.06), Vector3(x, 2.52, 0.06), black)
	var soup := {} # the stop line before each crossing, 0.2 m wide
	for i in traffic.lanes.size():
		var p := traffic.lanes[i]
		for q: Array in traffic._over(p):
			var s: float = q[0] - city.zebra[q[1]][4] / 2 - Traffic.BEFORE
			if s < 1.0: continue
			var at := traffic._point(p, s); var way := (at - traffic._point(p, s - 0.8)).normalized(); var side := way.orthogonal() * minf(1.6, -city.edge(at.x, at.y) - 0.1); var o: Vector3 = soup[q[1]][1] if soup.has(q[1]) else city.on_ground(at.x, at.y)
			if not soup.has(q[1]): soup[q[1]] = [Soup.new(), o]
			city._strip(soup[q[1]][0], at - side, at + side, 0.1, o)
	for z in soup: var m := MeshInstance3D.new(); var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, soup[z][0].arrays()); m.mesh = mesh; m.material_override = city._mats["paint"]; m.position = soup[z][1]; m.visibility_range_end = 200; add_child(m)
	for b0: Array in city.barricades:
		var b := b0.duplicate(); var here := Vector2(b[0], -b[1])
		for z: Array in city.zebra: # not on a crossing: beside it, on the side with more room to the lanes
			var a := Vector2(z[0], -z[1]); var e := Vector2(z[2], -z[3]); var on := Geometry2D.get_closest_point_to_segment(here, a, e); var need: float = z[4] / 2 + 1.0
			if on.distance_to(here) > need: continue
			var best := -1.0; var way := (e - a).normalized().orthogonal()
			for g: float in [-1.0, 1.0]: var q := on + way * need * g; var room: float = traffic.nearest(Vector3(q.x, 0, q.y))[1]; if room > best: best = room; b[0] = q.x; b[1] = -q.y
		barricades.append(Vector2(b[0], -b[1]))
		var n := StaticBody3D.new(); n.collision_layer = Vehicle.LAYER_WORLD; n.position = city.on_ground(b[0], -b[1]); n.rotation.y = -deg_to_rad(b[2]); add_child(n)
		var c := CollisionShape3D.new(); var h := BoxShape3D.new(); h.size = Vector3(1.6, 1.3, 0.5); c.shape = h; c.position.y = 0.65; n.add_child(c)
		for x: float in [-0.78, 0.78]: _box(n, Vector3(0.06, 1.3, 0.06), Vector3(x, 0.65, 0), yellow); _box(n, Vector3(0.06, 0.06, 0.6), Vector3(x, 0.05, 0), yellow)
		for y: float in [0.2, 0.75, 1.27]: _box(n, Vector3(1.6, 0.05, 0.05), Vector3(0, y, 0), yellow)
		for i in 5: _box(n, Vector3(0.3, 0.42, 0.04), Vector3(-0.6 + i * 0.3, 1.0, 0), red if i % 2 == 0 else white)

func _plain(c: String) -> StandardMaterial3D: var m := StandardMaterial3D.new(); m.albedo_color = Color(c); return m
func _box(to: Node3D, size: Vector3, at: Vector3, m: Material) -> void: var o := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; o.mesh = b; o.position = at; o.material_override = m; o.visibility_range_end = 200; to.add_child(o)
