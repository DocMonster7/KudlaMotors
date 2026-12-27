class_name Crowd
extends Node3D
## People near the player: as many as the hour, the day and the rain bring to these streets (scripts/buses.gd, from people counted at the junctions), never more than the setting allows.
## They walk on footpaths and beside the kerb, cross where there is a zebra crossing, and wait at the bus stops; when a bus stands there some get on and others get off.
const REACH := 115.0
var city: City
var traffic: Traffic
var who: Player
var many := 34 ## at most
var goal := 0 ## so many belong here now
var real := 0.0 ## so many there would be without a limit
var boarded := 0
var left_bus := 0
var crossed := 0
var all: Array[Person] = []
var _way := {} ## person -> line, corner, direction, side
var _zebra := {} ## line -> where one can cross: [corner, from, to, line there, corner there]
var _lines: Array[PackedVector2Array] = []
var on_zebra := {} ## crossing -> who walks on it
var given := {} ## crossing -> when a driver last stood there for somebody
var _since := {} ## crossing -> since when drivers have stood there without a gap
var _wait := {} ## person -> [stop, seconds until they come out of the bus, the bus]
var _spots := [] ## stop -> places where one waits, from the sign backwards
var _own := {} ## inhabitants with a way of their own: person -> [number, pieces of the way, on which, points left: [place, how one gets there], steps waited, who wants to know when they are there]
var folk: Inhabitants
var arrived := 0 ## inhabitants who have come to their door, for the checks
var _pool: Array[Person] = []
var _due := 0.0
var _made := 0
var _r := RandomNumberGenerator.new()

func _init(c: City) -> void:
	city = c; _r.seed = 9
	for l: Array in c.walks:
		var q := PackedVector2Array()
		for i in range(0, l.size(), 2): q.append(Vector2(l[i], -l[i + 1]))
		_open(q)
	for n: int in c.zebra.size():
		var z: Array = c.zebra[n]
		var a := _near(Vector2(z[0], -z[1])); var b := _near(Vector2(z[2], -z[3]))
		if a[2] < 6 and b[2] < 6 and (a[0] != b[0] or a[1] != b[1]):
			_zebra.get_or_add(a[0], []).append([a[1], Vector2(z[0], -z[1]), Vector2(z[2], -z[3]), b[0], b[1], n]); _zebra.get_or_add(b[0], []).append([b[1], Vector2(z[2], -z[3]), Vector2(z[0], -z[1]), a[0], a[1], n])

## Only where there is room: some houses reach over a recorded footpath. Each free stretch is a line of its own.
func _open(l: PackedVector2Array) -> void:
	var run := PackedVector2Array()
	for i in l.size() - 1:
		var n := maxi(1, ceili(l[i].distance_to(l[i + 1])))
		for k in n + int(i == l.size() - 2):
			var p := l[i].lerp(l[i + 1], float(k) / n)
			if city.edge(p.x, p.y, 1) > 0.45:
				if k == 0 or k == n or run.is_empty() or city.edge(l[i].x, l[i].y, 1) <= 0.45: run.append(p)
				elif run.size() > 1 and _straight(run[-2], run[-1], p): run[-1] = p
				else: run.append(p)
			else: _keep(run); run = PackedVector2Array()
	_keep(run)
func _straight(a: Vector2, b: Vector2, c: Vector2) -> bool: return absf((b - a).angle_to(c - b)) < 0.01
func _keep(run: PackedVector2Array) -> void:
	var long := 0.0
	for i in run.size() - 1: long += run[i].distance_to(run[i + 1])
	if long > 5.0: _lines.append(run)

func _near(p: Vector2) -> Array: # line, corner before it, distance
	var best := [-1, 0, INF]
	for i in _lines.size():
		var l := _lines[i]
		for k in range(1, l.size()):
			var d := Geometry2D.get_closest_point_to_segment(p, l[k - 1], l[k]).distance_to(p)
			if d < best[2]: best = [i, k - 1, d]
	return best

func fill(before: Array = []) -> void:
	for z: Array in traffic.buses.stops: # they wait in a row behind the sign, beside the road
		var p := traffic.lanes[int(z[0])]; var l: Array[Vector3] = []
		for i in 60: # where the shops stand at the road there is no room beside it: then at the very edge, but never where the bus drives
			if l.size() >= 16: break
			var s := maxf(float(z[1]) - 0.8 - (i / 2) * 0.75, 1.0); var q := traffic._point(p, s); var way := (q - traffic._point(p, s - 0.8)).normalized(); var left := Vector2(way.y, -way.x); var f := q
			for k in 60:
				if city.edge(f.x, f.y) > 0.55 + (i % 2) * 0.6: break
				var next := f + left * 0.2
				if city.edge(next.x, next.y, 1) < 0.27: break
				f = next
			if city.edge(f.x, f.y) > -0.45 and city.edge(f.x, f.y, 1) > 0.2 and f.distance_to(q) > 1.7 and l.all(func(o: Vector3) -> bool: return Vector2(o.x, o.z).distance_to(f) > 0.5): l.append(Vector3(f.x, city.height(f.x, f.y) + City.KERB, f.y))
		_spots.append(l)
	again(before); _plan(); if all.is_empty(): fit() # those who were here stay

## Everybody who is here, for scripts/memory.gd: who they are, where they are and where they go. Who gets on a bus at this moment waits for the next one.
func keep() -> Array:
	return all.filter(func(p: Person) -> bool: return p.visible and (_wait.has(p) or _way.has(p) or _own.has(p))).map(func(p: Person) -> Array:
		var o := p._base.origin if p.state == Person.WALK else city.on_ground(p.where().x, p.where().z)
		return [p.get_meta("number"), p.get_meta("role"), o, _wait[p][0] if _wait.has(p) else -1, [_own[p][0], _own[p][1], _own[p][2]] if _own.has(p) else _way.get(p, []).duplicate(true)])
func again(l: Array) -> void:
	for q: Variant in l:
		if not q is Array or q.size() != 5 or not q[0] is int or not q[1] is String or not q[2] is Vector3 or not q[3] is int or not q[4] is Array: continue
		var w: Array = q[4]
		if q[3] < 0 and w.size() == 3:
			if folk and w[0] is int and w[0] >= 0 and w[0] < folk.size and w[1] is Array and w[2] is int and w[2] >= 0 and w[2] < w[1].size() and q[2].is_finite() and w[1].all(func(e: Variant) -> bool: return e is Array and e.size() == 3 and e[0] is int and e[0] >= 0 and e[0] < traffic.lanes.size() and e[1] is float and e[2] is float): _inhabitant(w[0], w[1], w[2], q[2])
			continue
		var ok: bool = q[3] < _spots.size() and not _spots[q[3]].is_empty() if q[3] >= 0 else w.size() == 5 and w[0] is int and w[0] >= 0 and w[0] < _lines.size() and w[1] is int and w[1] >= 0 and w[1] < _lines[w[0]].size() and w[4] is Array
		if not ok or not q[2].is_finite(): continue
		var p := _new(q[1], q[0]); p.show(); p.move_to(q[2])
		if q[3] >= 0: _stand(p, q[3], _free_spot(q[3])); continue
		_way[p] = w
		if w[4].size() < 4 or not w[4][3] is int or w[4][3] >= city.zebra.size(): w[4] = []; _aim(p); continue
		p._goal = 1; p.line[1] = w[4][1][1 + int(w[4][0])]; p.on_road = w[4][0] == 1; if p.on_road: on_zebra.get_or_add(w[4][3], []).append(p)

## How many people belong here now, and how many of them wait for a bus.
func _plan() -> void:
	var at := _at(); var h := traffic.now; var kind := traffic.buses.day_kind(traffic.flow, h); var rain := traffic.flow.rain(h); real = 0.0; _need.clear()
	for i in range(-1, 2): for j in range(-1, 2): # streets within reach, by squares of 128 m
		var q := Vector2i(floori((at.x + i * 100.0 - city._x0) / 128.0), floori((-at.z + j * 100.0 - city._y0) / 128.0)); real += traffic.buses.walkers(q, h, kind, rain) * _length(at) / 9.0
	for z in _spots.size():
		if _spots[z].is_empty() or _spots[z][0].distance_to(at) > REACH: continue
		var n := mini(roundi(traffic.buses.waiting(z, h, kind)), _spots[z].size()); _need[z] = n; real += n
	goal = mini(many, roundi(real))
var _need := {}
func _at() -> Vector3: return who.where() if not who.vehicle else who.vehicle.global_position
var _len := 0.0; var _len_at := Vector3.INF
func _length(at: Vector3) -> float: # metres of street within reach, from the lanes: a street has one or two each way
	if at.distance_to(_len_at) > 30.0:
		_len_at = at; _len = 0.0; var seen := {}
		for i: int in traffic.lanes.size():
			var l: Array = traffic.info[i]; var p := traffic.lanes[i]; var key := Vector2i(mini(int(l[0]), int(l[1])), maxi(int(l[0]), int(l[1])))
			if not seen.has(key) and p.p[p.p.size() / 2].distance_to(Vector2(at.x, at.z)) < REACH: seen[key] = true; _len += p.long
	return _len

## As many people as wanted: more come, or the last ones go.
func fit() -> void:
	var was := goal; if traffic and not _spots.is_empty(): _plan()
	var at := _at(); var were := all.size()
	for p: Person in all.duplicate(): if p.where().distance_to(at) > REACH: _gone(p) # after a jump to another place those of the old one do not count
	while all.size() > goal: _gone(all[-1])
	if was > goal or all.size() < were: traffic._gather() # it must not look at those who are gone
	for go in goal: if all.size() < goal: _come(true)

func _gone(p: Person) -> void:
	for z in on_zebra: on_zebra[z].erase(p)
	if _own.has(p): folk.release(_own[p][0]); _own.erase(p)
	all.erase(p); _way.erase(p); _wait.erase(p); p.hide(); p.remove_from_group("people"); traffic.forget(p)
	if p.get_meta("number") >= Inhabitants.LOOKS: Person.falling -= int(p.state == Person.FALL); p.queue_free(); return # looks like nobody else
	if p.state != Person.WALK: Person.falling -= int(p.state == Person.FALL); p.queue_free(); return
	p.process_mode = Node.PROCESS_MODE_DISABLED; _pool.append(p)
func _new(role := "", number := -1) -> Person: # number: this one and nobody else
	for p in _pool: if p.get_meta("role") == role and number < 0: _pool.erase(p); p.process_mode = Node.PROCESS_MODE_INHERIT; p.add_to_group("people"); p.state = Person.WALK; p.waits = false; p.on_road = false; p.through = null; all.append(p); return p
	if _pool.size() > 12: _pool.pop_front().queue_free()
	var l: Array[Vector3] = [Vector3(0, -50, 0), Vector3(0, -50, -1)]
	if number < 0: number = 100 + _made % 900; _made += 1
	elif number < Inhabitants.LOOKS: _made = maxi(_made, number - 99)
	var p := Person.make(l, number, null, role); p.set_meta("role", role); p.set_meta("number", number); add_child(p); all.append(p); p.ask = _next; p.back = _back; return p

## One more: at a stop where somebody is missing, else on the way.
func _come(first := false) -> void:
	var at := _at(); var cam := get_viewport().get_camera_3d()
	for z: int in _need:
		var here := _wait.values().filter(func(w: Array) -> bool: return w[0] == z and w[2] == null).size()
		if here >= _need[z]: continue
		var kind := traffic.buses.day_kind(traffic.flow, traffic.now); var p := _new(traffic.buses.who(z, traffic.now, kind, _r.randf())); var s := _free_spot(z)
		if first or not cam or not cam.is_position_in_frustum(s + Vector3.UP) or s.distance_to(at) > 70: p.show(); p.move_to(s); _stand(p, z, s); return
		_gone(p)
	if not _somebody(first): _place(_new(), first)
func _free_spot(z: int) -> Vector3:
	var l: Array = _spots[z]
	for s: Vector3 in l: if not _wait.keys().any(func(p: Person) -> bool: return _wait[p][0] == z and Vector2(p.line[1].x, p.line[1].z).distance_to(Vector2(s.x, s.z)) < 0.4): return s
	return l[_r.randi() % l.size()]
func _stand(p: Person, z: int, s: Vector3) -> void: # looks at the road, waits
	_way.erase(p); _wait[p] = [z, 0.0, null]; p.line[1] = s; p._goal = 1; p.waits = p._base.origin.distance_to(s) < 0.5
	if p.waits: var q := traffic._point(traffic.lanes[int(traffic.buses.stops[z][0])], traffic.buses.stops[z][1]); p._turn_to(Vector3(q.x, 0, q.y))

## A bus stands at this stop: some get on, some get off.
func bus(z: int, c: Traffic.Car, on: float, off: float) -> void:
	var door := c.v.global_transform * Vector3(-c.half - 0.5, 0, -c.v.half().z + 1.1); door.y = city.height(door.x, door.z) + City.KERB
	var n := _whole(on); for p: Person in _wait.keys(): if n > 0 and _wait[p][0] == z and _wait[p][2] == null and p.state == Person.WALK: n -= 1; _wait[p][2] = c; p.waits = false; p.through = c.v; p.line[1] = door
	n = mini(_whole(off), many - all.size() + 2)
	for i in n: _out.append([z, 1.0 + i * 1.6, door, c])
var _out := []
func _whole(x: float) -> int: return int(x) + int(_r.randf() < x - int(x)) # 2.3 people are two, and in three of ten cases three

func _place(p: Person, first := false) -> void:
	var at := _at(); var o := Vector2(at.x, at.z); var cam := get_viewport().get_camera_3d()
	for z in on_zebra: on_zebra[z].erase(p)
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
	if _own.has(p): p._go_round(); return # or go round it, if they want to get somewhere
	if not _way.has(p): return
	var w: Array = _way[p]
	if not w[4].is_empty() and w[4][0] == 1: var z: Array = w[4][1]; var a: Vector3 = z[1]; z[1] = z[2]; z[2] = a; p.line[1] = z[2]; var from: int = w[0]; var corner: int = w[1]; w[0] = z[3]; w[1] = z[4]; z[3] = from; z[4] = corner # both sides change places, or whoever turns round twice walks back over the road
	elif w[4].is_empty(): w[2] = -w[2]; w[1] = clampi(w[1] + w[2], 0, _lines[w[0]].size() - 1); _aim(p)
	p._in_way = false

## [metres from the first end of the crossing, 1 if they walk away from it and -1 if towards it]
func along(p: Person, z: int) -> Array:
	var q: Array = city.zebra[z]; var a := Vector2(q[0], -q[1]); var d := (Vector2(q[2], -q[3]) - a).normalized(); var w := p.where(); var to: Vector3 = p.line[1]
	return [(Vector2(w.x, w.z) - a).dot(d), 1.0 if (Vector2(to.x, to.z) - Vector2(w.x, w.z)).dot(d) > 0 else -1.0]
## Somebody has stood there for people long enough: those who come now let them go.
func _their_turn(z: int) -> bool:
	if traffic._t - given.get(z, -99.0) > 1.0: _since.erase(z); return false
	if not _since.has(z): _since[z] = traffic._t
	return traffic._t - _since[z] > 4.0

func _kerb(p: Vector2, from: Vector2) -> Vector2: # one waits beside the road, not on it, wherever the crossing was recorded to end
	var d := (p - from).normalized() * 0.3
	for i in 12: if city.edge(p.x, p.y) > 0.3: break; p += d
	return p

func _next(p: Person) -> void: # has come to a corner of its line
	if _wait.has(p):
		var b: Array = _wait[p]
		if b[2] != null: boarded += 1; _gone(p) # through the door
		else: p.on_road = false; _stand(p, b[0], p.line[1])
		return
	if _own.has(p): _goes_on(p); return
	if not _way.has(p): return
	var w: Array = _way[p]
	if not w[4].is_empty(): # on a crossing
		var q: Array = w[4]
		if q[0] == 0: # at the kerb: looks first
			q[2] += 1
			if (_their_turn(q[3]) or not traffic.may_walk(q[3])) and q[2] < 7200: p._in_way = true; return
			if not traffic.clear(q[1][1], q[1][2], 6.2 if q[2] < 240 else 3.0) and q[2] < 1200: p._in_way = true; return # after a while a shorter gap will do, and the drivers must stop
			p.on_road = true; q[0] = 1; p.line[1] = q[1][2]; crossed += 1; on_zebra.get_or_add(q[3], []).append(p); return
		p.on_road = false; on_zebra[q[3]].erase(p); w[4] = []; w[0] = q[1][3]; w[1] = q[1][4]; w[2] = 1 if _r.randf() < 0.5 else -1; _aim(p); return
	for z: Array in _zebra.get(w[0], []):
		if absi(z[0] - w[1]) <= 1 and _lines[w[0]][w[1]].distance_to(z[1]) < 14 and _r.randf() < 0.6:
			var a := _kerb(z[1].move_toward(z[2], -0.7), z[2]); var b := _kerb(z[2].move_toward(z[1], -0.9), z[1])
			w[4] = [0, [0, Vector3(a.x, city.height(a.x, a.y), a.y), Vector3(b.x, city.height(b.x, b.y), b.y), z[3], z[4]], 0, z[5]]; p.line[1] = w[4][1][1]; return
	var l := _lines[w[0]]; w[1] += w[2]
	if w[1] < 0 or w[1] >= l.size():
		if l[0].distance_to(l[-1]) < 1.0: w[1] = 1 if w[2] > 0 else l.size() - 2
		else: w[2] = -w[2]; w[1] += 2 * w[2]
	w[1] = clampi(w[1], 0, l.size() - 1); _aim(p)

func _physics_process(_dt: float) -> void: # one each step: is it too far away?
	_due -= _dt; var at := _at()
	for o: Array in _out.duplicate():
		o[1] -= _dt
		if o[1] > 0: continue
		_out.erase(o); if not is_instance_valid(o[3].v) or o[3].dwell <= 0 or all.size() >= many + 2: continue
		var q := _new(traffic.buses.who(o[0], traffic.now, traffic.kind, _r.randf())); var w := _near(Vector2(o[2].x, o[2].z)); left_bus += 1; if w[0] < 0 or w[2] > 7: _gone(q); continue # no footpath and no way beside the kerb here
		q.show(); q.move_to(o[2]); _way[q] = [w[0], w[1] + 1, 1 if _r.randf() < 0.5 else -1, _r.randf_range(0.05, 0.42), []]; _aim(q); q.through = o[3].v
	for p: Person in _wait.keys(): if _wait[p][2] != null and (_wait[p][2].dwell <= 0 or _wait[p][2].state != Traffic.DRIVE): p.through = null; _stand(p, _wait[p][0], _free_spot(_wait[p][0])); p.on_road = city.edge(p.where().x, p.where().z) < -0.3; p.waits = p._base.origin.distance_to(p.line[1]) < 0.5 # it has gone without them
	if _due < 0:
		_due = 0.5; _plan()
		if all.size() < goal: _come()
		elif all.size() > goal + 1: for p in all: if p.state == Person.WALK and p.where().distance_to(at) > 45 and not (get_viewport().get_camera_3d() and get_viewport().get_camera_3d().is_position_in_frustum(p.where())): _gone(p); break
	if all.is_empty(): return
	var p := all[Engine.get_physics_frames() % all.size()]
	if _wait.has(p):
		if p.where().distance_to(at) > REACH + 25: _gone(p)
		return
	if _own.has(p):
		if p.where().distance_to(at) > REACH + 25: _gone(p)
		return
	if p.state == Person.WALK and (not p.visible or p.where().distance_to(at) > REACH + 25): _place(p)

# ---- inhabitants on their way, see scripts/inhabitants.gd
## One of those who really pass here now, where nobody sees them come.
func _somebody(first: bool) -> bool:
	if not folk or not folk.ready(): return false
	var at := _at(); var cam := get_viewport().get_camera_3d(); var flat := Vector2(at.x, at.z)
	for p: int in folk.near:
		var n: Array = folk.near[p]; if n[0] != Inhabitants.FOOT or folk.drawn.has(p) or not folk.trips.has(p): continue
		var l: Array = folk.trips[p].legs[n[3]][2]; var i: int = l[n[1]][0]
		var e := traffic._point(traffic.lanes[i], n[2]).distance_to(flat); if e > REACH or e < (6.0 if first else 26.0): continue # looking for the kerb costs more than this
		var q: Vector2 = folk.side(i, n[2])[0]; var o := city.on_ground(q.x, q.y); var d := o.distance_to(at)
		if d > REACH or d < (6.0 if first else 30.0) or not city.solid_at(o) or not first and d < 80 and cam and cam.is_position_in_frustum(o + Vector3.UP): continue
		var w := l.slice(n[1]); w[0] = [i, n[2], w[0][2]]; _inhabitant(p, w, 0, o); return true
	return false
func _inhabitant(p: int, pieces: Array, k: int, at: Vector3) -> void:
	var b := _new(folk.wears(p), Inhabitants.LOOKS + p); b.show(); b.move_to(at + Vector3(0, City.KERB, 0)); folk.draw(p); leads(b, p, pieces, k, Callable())
## Somebody walks along these pieces of lanes, beside the kerb. there: is called at the end; without it they go in at the door, or wait for the bus if there is a stop.
func leads(b: Person, p: int, pieces: Array, k: int, there: Callable) -> void: # until the way is free they stay here, and do not go on to where they went before
	_own[b] = [p, pieces, k, [], 0, there]; b.waits = false; b.line[1] = b._base.origin; b._goal = 1; b._round.clear(); _piece(b, Vector2(b._base.origin.x, b._base.origin.z)); _goes_on(b)
func _piece(b: Person, from: Vector2) -> void: # the corners of the next piece
	var o: Array = _own[b]; var q: Array = o[1][o[2]]; var l := folk.kerb(q[0], q[1], q[2])
	if from.distance_to(l[0]) > 5.0 and l.size() > 1: # round the corner: along both kerbs, not across the middle of the junction
		var before: Vector2 = o[6] if o.size() > 6 else Vector2.ZERO; var x: Variant = Geometry2D.line_intersects_line(from, before, l[0], l[1] - l[0]) if before != Vector2.ZERO else null
		if x != null and x.distance_to(from) < 24 and x.distance_to(l[0]) < 24 and x.distance_to(from) > 2 and city.edge(x.x, x.y, 1) > 0.3 and city.edge(x.x, x.y) > -1.0: _leg(o[3], from, x); from = x
	for c in l: _leg(o[3], from, c); from = c
	if o.size() < 7: o.append(Vector2.ZERO)
	o[6] = (l[-1] - l[-2]).normalized() if l.size() > 1 else Vector2.ZERO
const WALKS := -2
const OVER := -1 ## crosses the road where there is no zebra crossing; 0 and more: the crossing with this number
func _leg(out: Array, a: Vector2, b: Vector2) -> void:
	var n := ceili(a.distance_to(b) / 0.6); var road := 0; for i in n: var q := a.lerp(b, (i + 0.5) / n); road += int(city.edge(q.x, q.y) < -0.7)
	if road < 4: out.append([b, WALKS]); return
	var best := a.distance_to(b) + 14.0; var z := -1; var turn := false
	for i in city.zebra.size():
		var q: Array = city.zebra[i]; var c := Vector2(q[0], -q[1]); var d := Vector2(q[2], -q[3]); if c.distance_squared_to(a) > 1600: continue
		for t: bool in [false, true]: var m := (a.distance_to(d) + b.distance_to(c) if t else a.distance_to(c) + b.distance_to(d)) + c.distance_to(d); if m < best: best = m; z = i; turn = t
	if z < 0: out.append([b, OVER]); return
	var q: Array = city.zebra[z]; var c := Vector2(q[0], -q[1]); var d := Vector2(q[2], -q[3]); if turn: var e := c; c = d; d = e
	out.append([_kerb(c.move_toward(d, -0.7), d), WALKS]); out.append([_kerb(d.move_toward(c, -0.9), c), z]); out.append([b, WALKS])
func _goes_on(b: Person) -> void: # is at a corner of the way
	var o: Array = _own[b]
	if b.on_road: b.on_road = false; for z in on_zebra: on_zebra[z].erase(b)
	while o[3].is_empty():
		o[2] += 1
		if o[2] >= o[1].size(): _is_there(b); return
		_piece(b, Vector2(b._base.origin.x, b._base.origin.z))
	var q: Array = o[3][0]; var how: int = q[1]; var here := b._base.origin; var to := Vector3(q[0].x, city.height(q[0].x, q[0].y), q[0].y)
	if how != WALKS: # looks first, like everybody
		o[4] += 1
		if how >= 0 and (_their_turn(how) or not traffic.may_walk(how)) and o[4] < 7200: b._in_way = true; return
		if not traffic.clear(here, to, 6.2 if o[4] < 240 else 3.0) and o[4] < 1200: b._in_way = true; return
		b.on_road = true; crossed += 1; if how >= 0: on_zebra.get_or_add(how, []).append(b)
	o[4] = 0; o[3].pop_front(); b._in_way = false; b.line[1] = to; b._goal = 1
func _is_there(b: Person) -> void:
	var o: Array = _own[b]; var there: Callable = o[5]
	if there.is_valid(): _own.erase(b); there.call(); return
	var t: Inhabitants.Trip = folk.trips.get(o[0]); var last: Array = o[1][-1]; arrived += 1
	if t and t.how == Inhabitants.BUS and t.legs.size() > 1 and t.legs[0][0] == Inhabitants.FOOT and t.legs[0][2][-1][0] == last[0]: # one of those who wait here now
		var z: int = t.legs[1][3]; if z >= 0 and z < _spots.size() and not _spots[z].is_empty(): folk.release(o[0]); _own.erase(b); _stand(b, z, _free_spot(z)); return
	if o.size() < 8: o.append(true); o[2] -= 1; o[3] = [[folk.side(last[0], last[2])[1], WALKS]]; arrived -= 1; _goes_on(b); return
	_gone(b)
