class_name Crowd
extends Node3D
## People on the footpaths near the player. They walk along the lines of data/city, and some cross where there is a zebra crossing.
const REACH := 115.0
var city: City
var traffic: Traffic
var who: Player
var many := 34
var crossed := 0
var all: Array[Person] = []
var _way := {} ## person -> line, corner, direction, side
var _zebra := {} ## line -> where one can cross: [corner, from, to, line there, corner there]
var _lines: Array[PackedVector2Array] = []
var _r := RandomNumberGenerator.new()

func _init(c: City) -> void:
	city = c; _r.seed = 9
	for l: Array in c.walks:
		var q := PackedVector2Array()
		for i in range(0, l.size(), 2): q.append(Vector2(l[i], -l[i + 1]))
		_lines.append(q)
	for z: Array in c.zebra:
		var a := _near(Vector2(z[0], -z[1])); var b := _near(Vector2(z[2], -z[3]))
		if a[2] < 6 and b[2] < 6 and (a[0] != b[0] or a[1] != b[1]):
			_zebra.get_or_add(a[0], []).append([a[1], Vector2(z[0], -z[1]), Vector2(z[2], -z[3]), b[0], b[1]]); _zebra.get_or_add(b[0], []).append([b[1], Vector2(z[2], -z[3]), Vector2(z[0], -z[1]), a[0], a[1]])

func _near(p: Vector2) -> Array: # line, corner before it, distance
	var best := [-1, 0, INF]
	for i in _lines.size():
		var l := _lines[i]
		for k in range(1, l.size()):
			var d := Geometry2D.get_closest_point_to_segment(p, l[k - 1], l[k]).distance_to(p)
			if d < best[2]: best = [i, k - 1, d]
	return best

func fill() -> void: fit()

## As many people as wanted: more come, or the last ones go.
func fit() -> void:
	var fewer := all.size() > many
	while all.size() > many:
		var p: Person = all.pop_back(); _way.erase(p); p.remove_from_group("people"); p.queue_free()
		if p.state == Person.FALL: Person.falling -= 1
	if fewer and traffic: traffic._gather() # it must not look at those who are gone
	for i in range(all.size(), many):
		var l: Array[Vector3] = [Vector3(0, -50, 0), Vector3(0, -50, -1)]
		var p := Person.make(l, 100 + i); add_child(p); all.append(p); p.ask = _next; p.back = _back; _place(p, true)

func _place(p: Person, first := false) -> void:
	var at := who.where() if not who.vehicle else who.vehicle.global_position; var o := Vector2(at.x, at.z); var cam := get_viewport().get_camera_3d()
	for go in 60:
		var i := _r.randi() % _lines.size(); var l := _lines[i]
		if go < 55 and l[l.size() / 2].distance_to(o) > REACH + 60: continue
		var k := _r.randi() % (l.size() - 1); var q := l[k].lerp(l[k + 1], _r.randf()); var d := q.distance_to(o)
		if d > REACH or d < (6.0 if first else 30.0) or not city.solid_at(Vector3(q.x, 0, q.y)): continue
		if not first and d < 80 and cam and cam.is_position_in_frustum(city.on_ground(q.x, q.y) + Vector3.UP): continue
		var dir := 1 if _r.randf() < 0.5 else -1
		_way[p] = [i, k if dir < 0 else k + 1, dir, _r.randf_range(0.05, 0.42), []]
		p.show(); p.move_to(city.on_ground(q.x, q.y) + Vector3(0, City.KERB, 0)); _aim(p); return
	p.hide(); p.move_to(Vector3(0, -50, 0)); p.waits = true

func _aim(p: Person) -> void: # keeps to the left of the line, so that those who meet pass each other
	var w: Array = _way[p]; var l: PackedVector2Array = _lines[w[0]]; var k: int = w[1]; var a: Vector2 = l[clampi(k - w[2], 0, l.size() - 1)]; var d := (l[k] - a).normalized(); var q: Vector2 = l[k] + Vector2(d.y, -d.x) * float(w[3])
	p.line[1] = Vector3(q.x, 0, q.y); p._goal = 1

func _back(p: Person) -> void: # something stands in the way and stays there: they turn round
	if not _way.has(p): return
	var w: Array = _way[p]
	if not w[4].is_empty() and w[4][0] == 1: var z: Array = w[4][1]; var a: Vector3 = z[1]; z[1] = z[2]; z[2] = a; p.line[1] = z[2]; z[3] = w[0]; z[4] = w[1]
	elif w[4].is_empty(): w[2] = -w[2]; w[1] = clampi(w[1] + w[2], 0, _lines[w[0]].size() - 1); _aim(p)
	p._in_way = false

func _next(p: Person) -> void: # has come to a corner of its line
	if not _way.has(p): return
	var w: Array = _way[p]
	if not w[4].is_empty(): # on a crossing
		var q: Array = w[4]
		if q[0] == 0: # at the kerb: looks first
			q[2] += 1
			if not traffic.clear(q[1][1], q[1][2]) and q[2] < 1200: p._in_way = true; return
			p.on_road = true; q[0] = 1; p.line[1] = q[1][2]; crossed += 1; return
		p.on_road = false; w[4] = []; w[0] = q[1][3]; w[1] = q[1][4]; w[2] = 1 if _r.randf() < 0.5 else -1; _aim(p); return
	for z: Array in _zebra.get(w[0], []):
		if absi(z[0] - w[1]) <= 1 and _lines[w[0]][w[1]].distance_to(z[1]) < 14 and _r.randf() < 0.6:
			var a: Vector2 = z[1].move_toward(z[2], -0.7); var b: Vector2 = z[2].move_toward(z[1], -0.9)
			w[4] = [0, [0, Vector3(a.x, city.height(a.x, a.y), a.y), Vector3(b.x, city.height(b.x, b.y), b.y), z[3], z[4]], 0]; p.line[1] = w[4][1][1]; return
	var l := _lines[w[0]]; w[1] += w[2]
	if w[1] < 0 or w[1] >= l.size():
		if l[0].distance_to(l[-1]) < 1.0: w[1] = 1 if w[2] > 0 else l.size() - 2
		else: w[2] = -w[2]; w[1] += 2 * w[2]
	w[1] = clampi(w[1], 0, l.size() - 1); _aim(p)

func _physics_process(_dt: float) -> void: # one each step: is it too far away?
	if all.is_empty(): return
	var p := all[Engine.get_physics_frames() % all.size()]; var at := who.where() if not who.vehicle else who.vehicle.global_position
	if p.state == Person.WALK and (not p.visible or p.where().distance_to(at) > REACH + 25): _place(p)
