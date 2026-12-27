class_name Traffic
extends Node3D
## The traffic around the player, on the lanes of data/city/net.json. It keeps left, keeps its distance, slows down for bends, lets others pass at junctions
## and stops for people. Vehicles are pulled along their lane without physics (cheap); one that is about to be hit gets its real physics back.
const REACH := 230.0 ## metres round the player
const SPEED := [11.5, 10.5, 9.0, 6.5] ## m/s on main, larger, middle and small streets
const KINDS := { "auto": [6, 6, 7, 9], "hatchback": [5, 5, 5, 4], "sedan": [4, 4, 4, 3], "compact": [4, 4, 4, 3], "saloon": [4, 4, 4, 3], "wagon": [3, 3, 2, 0], "minivan": [3, 3, 2, 0], "mpv": [3, 3, 3, 3], "car": [4, 4, 4, 4], "taxi": [3, 3, 2, 1], "bike": [6, 6, 7, 9], "scooter": [6, 6, 7, 9], "bus": [3, 2, 0, 0], "bus-express": [3, 2, 0, 0], "bus-state": [3, 2, 0, 0], "van": [2, 2, 1, 0], "lorry": [2, 2, 2, 2], "truck": [1, 0, 0, 0], "ambulance": [0.4, 0.3, 0, 0], "police": [0.6, 0.5, 0.3, 0] }
const GROUP := { "bike": "two", "scooter": "two", "auto": "three", "bus": "bus", "bus-express": "bus", "bus-state": "bus", "van": "truck", "lorry": "truck", "truck": "truck" } ## all others are cars
enum { DRIVE, LOOSE, BACK, OUT }

class Path: ## a lane, or the turn from one lane into another
	var over: Variant = null ## the zebra crossings it goes over: [metres along it, which one, metres along the crossing]
	var p: PackedVector2Array
	var at := PackedFloat32Array([0.0])
	var long := 0.0
	var lane := -1
	var turn := 0
	var from := -1 ## the lane it comes from
	var wide := PackedFloat32Array() ## see _clear()
	func _init(q: PackedVector2Array) -> void:
		p = q
		for i in range(1, p.size()): long += p[i - 1].distance_to(p[i]); at.append(long)

class Car:
	var fresh := 0 ## steps until it is solid
	var v: Vehicle
	var path: Path
	var next := -1 ## the lane it will go to
	var link: Path
	var was: Path ## the turn it came out of
	var missed := false ## wanted to turn right and did not get over while it had green
	var s := 0.0
	var k := 0
	var want := 0.0
	var pace := 1.0
	var long := 4.0
	var half := 1.0
	var go := false ## may cross the junction
	var since := 0.0 ## how long it has waited at the line
	var asked := -9.0 ## when it last looked whether it may drive, and might not
	var stuck := 0.0
	var honked := 0.0
	var side := 0.0 ## how far it swings out to pass something that stands
	var aside := 0.0
	var rides := 0.0
	var lat := 0.0 ## two-wheelers ride left or right in the lane, so that two fit beside each other
	var tail := 0.0 ## the same for its back, which follows
	var group := "car"
	func off() -> float: return aside + lat
	func beside(o: Car) -> bool: return absf(off() - o.off()) > half + o.half + 0.1 ## of two on the same lane: is there room for both side by side?
	var state := DRIVE
	var clock := 0.0
	var from := Transform3D.IDENTITY
	var tick := 0
	var rest := 0.0 ## seconds since it last thought
	var near := true
	var why := ""
	var held: Car ## by whom, if by somebody
	var by: Array[Car] = [] ## who is so near that the next step could touch them
	var folk: Array[Person] = [] ## the same for people
	var ring: Array = [] ## these wait for each other, and this one squeezes through between them
	var brave := 0.0 ## until when
	var force := false ## even if there is no room
	var back := 0.0 ## metres it still backs up to let the others out
	var rest_ := 0.0 ## until when it waits after that
	var stand := 1.8 ## metres to the one in front when standing
	var gap := 1.0 ## seconds to the one in front
	var faster := 2.2 ## m/s2
	var plan := Callable() ## says which lane comes after this one, for whoever has a way of its own (scripts/tour.gd)
	var load := -1 ## a bus out of a saved city: how many people were in it
	var gets_on := 0 ## at this stop
	var run := -1 ## the bus line, see scripts/buses.gd
	var leg := 0 ## on which of its lanes
	var done := -1 ## the last stop it served
	var dwell := 0.0 ## seconds it still stands at a stop
	var folk_ := -1 ## which inhabitant drives it, see scripts/inhabitants.gd
	var way := PackedInt32Array() ## the lanes to where they want to go
	var leg_ := 0 ## on which of these
	var ends := 0.0 ## and how far along the last one
	var to := Transform3D.IDENTITY ## in there it goes at the end
	var there := Callable() ## who wants to know when it is there

var city: City
var who: Player
var many := 80 ## at most so many, for slow computers
var goal := 0 ## so many should be here now, says the traffic of the whole city
var here := 0 ## so many are here
var real := 0.0 ## and so many, if the computer could show them all
var flow: Flow
var signals: Signals
var buses: Buses
var crowd: Crowd ## people who wait for a bus
var folk: Inhabitants ## who sits in the vehicles, as far as they live here
var kind := "school" ## what day it is for the buses
var halts := 0 ## how often a bus stood at a stop, for the checks
var now := 0.0 ## hour of the year
var _due := 0.0
var _want := PackedFloat32Array()
var cars: Array[Car] = []
var lanes: Array[Path] = []
var info: Array = [] ## of each lane: from, to, rank, width, one way, name, street, turns
var passed := 0 ## junctions crossed, for the checks
var knocked := 0
var backed := 0 ## how often somebody backed up, for the checks
var stopped := 0 ## steps not taken because they would have touched somebody, for the checks
var untied := 0 ## rings undone, for the checks
var sound := true
var _links := {}
var _hit := {} ## do two turns cross each other?
var _in := {} ## junction -> cars on it
var _on: Array = [] ## lane -> cars
var _other := {} ## street -> its lanes
var _pool := {}
var _things: Array = [] ## what stands or walks on the road: [place, radius, moves, who]
var _t := 0.0
var _look := 0.0
var _r := RandomNumberGenerator.new()

func _init(c: City) -> void:
	city = c; _r.seed = 3; flow = Flow.new(c.net.lanes.size()); buses = Buses.new(c.net.lanes)
	for l: Array in c.net.lanes:
		var q := PackedVector2Array()
		for i in range(0, l[8].size(), 2): q.append(Vector2(l[8][i], -l[8][i + 1]))
		var p := Path.new(q); p.lane = lanes.size(); lanes.append(p); info.append(l); _on.append([]); _other.get_or_add(int(l[6]), []).append(p.lane)

func _ready() -> void: signals = Signals.new(self); add_child(signals); Deck.warm()

func street(i: int) -> String: return city.net.names[int(info[i][5])]
## The lane nearest to a place, and how far it is.
func nearest(p: Vector3) -> Array:
	var best := [-1, INF]; var q := Vector2(p.x, p.z); var near_ := _ids if q.distance_squared_to(_was_at) < 10000.0 and not _ids.is_empty() else PackedInt32Array(range(lanes.size()))
	for k in near_:
		var l := lanes[k]
		if l.p[0].distance_to(q) - l.long > sqrt(best[1]): continue
		for i in range(1, l.p.size()):
			var d := Geometry2D.get_closest_point_to_segment(q, l.p[i - 1], l.p[i]).distance_squared_to(q)
			if d < best[1]: best = [l.lane, d]
	return [best[0], sqrt(best[1])]

func link(a: int, b: int, turn: int) -> Path:
	var key := a * 10000 + b
	if not _links.has(key):
		var p := lanes[a].p; var q := lanes[b].p; var e := p[-1]; var f := q[0]; var d := e.distance_to(f) * (0.42 if turn else 0.33)
		var x := e + (p[-1] - p[-2]).normalized() * d; var y := f - (q[1] - q[0]).normalized() * d; var pts := PackedVector2Array()
		var own: Array = [] # a turn that the builder had to lay round a divider or a kerb
		for o: Array in info[a][7]: if int(o[0]) == b and o.size() > 2: own = o[2]
		if own: for i in range(0, own.size(), 2): pts.append(Vector2(own[i], -own[i + 1]))
		else: for i in 11: pts.append(e.bezier_interpolate(x, y, f, i / 10.0))
		_links[key] = Path.new(pts); _links[key].turn = turn; _links[key].from = a
	return _links[key]

var _back := {}; var _into := {}
## So many metres before its end one waits on this lane, so that nobody who turns there has to go through whoever waits.
func line(lane: int) -> float:
	if not _back.has(lane):
		if _into.is_empty(): for i in lanes.size(): _into.get_or_add(int(info[i][1]), []).append(i)
		var others: Array[Path] = []; var me: Array = info[lane]; var b := 0.0; var l := lanes[lane]
		for i: int in _into[int(me[1])]: if info[i][0] != me[0] or info[i][6] != me[6] or (i != lane and info[i][7].any(func(o: Array) -> bool: return me[7].any(func(q: Array) -> bool: return int(q[0]) == int(o[0])))): for o: Array in info[i][7]: others.append(link(i, int(o[0]), int(o[1]))) # also the lane beside it, where both lead into one
		for s in 13:
			var p := _point(l, l.long - s)
			if others.any(func(o: Path) -> bool: return o.p[0].distance_to(p) < o.long + 3.0 and _off(o, p) < 2.5): b = s + 1.0
		_back[lane] = minf(b, l.long * 0.5)
	return _back[lane]
func _off(o: Path, p: Vector2) -> float:
	var d := INF
	for i in range(1, o.p.size()): d = minf(d, Geometry2D.get_closest_point_to_segment(p, o.p[i - 1], o.p[i]).distance_to(p))
	return d
func _way_of(l: Path) -> PackedVector2Array: # from the stop line to the other side
	var o := l.p.duplicate(); if l.from >= 0: for s in int(line(l.from)): o.append(_point(lanes[l.from], lanes[l.from].long - s))
	return o

func _cross(a: Path, b: Path) -> bool:
	var key := [a, b]
	if not _hit.has(key):
		var near := false
		var there := _way_of(b)
		for p in _way_of(a): for q in there: if p.distance_squared_to(q) < 7.3: near = true
		_hit[key] = near; _hit[[b, a]] = near
	return _hit[key]

## The last metre of turn a at which somebody on it is still in the way of turn b.
func _clear_after(a: Path, b: Path) -> float:
	var key := Vector4i(a.from, a.lane if a.lane >= 0 else a.get_instance_id(), b.from, b.get_instance_id())
	if not _past.has(key):
		var far := 0.0; var s := 0.0
		while s <= a.long:
			if _off(b, _point(a, s)) < 2.7: far = s
			s += 0.5
		_past[key] = far
	return _past[key]
var _past := {}

func _choose(c: Car) -> void:
	var l: Array = info[c.path.lane]; var opts: Array = l[7]; var w := PackedFloat32Array()
	if c.plan.is_valid(): var n: int = c.plan.call(c.path.lane); for o: Array in opts: if int(o[0]) == n: c.next = n; c.link = link(c.path.lane, n, int(o[1])); c.go = false; c.since = 0.0; return
	if c.way: # an inhabitant knows where to go; whoever was knocked onto another lane looks for the way again
		if c.way[c.leg_] != c.path.lane: c.way = folk.road(c.path.lane, c.way[-1]); c.leg_ = 0
		if c.leg_ + 1 < c.way.size(): for o: Array in opts: if int(o[0]) == c.way[c.leg_ + 1]: c.next = int(o[0]); c.link = link(c.path.lane, c.next, int(o[1])); c.go = false; c.since = 0.0; return
	if c.run >= 0: # a bus follows its line
		var way: Array = buses.runs[c.run].lanes
		if c.leg + 1 < way.size(): for o: Array in opts: if int(o[0]) == int(way[c.leg + 1]): c.next = int(o[0]); c.link = link(c.path.lane, c.next, int(o[1])); c.go = false; c.since = 0.0; return
		c.run = -1 # the end of the line
	for o: Array in opts: var r: int = info[int(o[0])][2]; w.append((flow.share(c.path.lane, int(o[0])) + 1e-6) * (1.0 if KINDS[c.v.id][r] > 0 else 0.02))
	var o: Array = opts[_r.rand_weighted(w)]
	c.next = int(o[0]); c.link = link(c.path.lane, c.next, int(o[1])); c.go = false; c.since = 0.0

func _spawn(first: bool) -> void:
	var at := Vector2(who._base.origin.x, who._base.origin.z) if not who.vehicle else Vector2(who.vehicle.global_position.x, who.vehicle.global_position.z)
	var cam := get_viewport().get_camera_3d()
	for go in 60 if first else 5:
		var i := _r.rand_weighted(_odds) if _ids and real > 0.0 else -1
		if i < 0: return
		i = _ids[i]; var p := lanes[i]
		if p.long < 9 or info[i][9]: continue
		var s := _r.randf_range(4, p.long - 4); var q := _point(p, s); var d := q.distance_to(at)
		if d > REACH or d < (18.0 if first else 70.0): continue
		if not first and cam and d < 170 and cam.is_position_in_frustum(city.on_ground(q.x, q.y) + Vector3.UP): continue
		if _on[i].any(func(c: Car) -> bool: return absf(c.s - s) < 11.0): continue
		if _others(i) < 2.2 and _against(i).any(func(o: int) -> bool: return not _on[o].is_empty()): continue # they would meet where nobody can pass
		var id := _kind(int(info[i][2])); var c := Car.new(); var lines := buses.wanted(i, p.long, now, kind)
		if lines and _buses < _due_buses: # is it a bus? As many as the lines bring here
			var x := _r.randf() * maxf(flow.thick(i) * p.long, 0.01)
			for q0: Array in lines: x -= q0[2]; if x < 0: c.run = q0[0]; c.leg = q0[1]; id = buses.vehicle(c.run); break
		if c.run >= 0 and not first: # it comes from where its line comes from, or it would never pass the stops before this place
			var from := _comes_in(c, at, cam); if from < 0: continue
			i = from; p = lanes[i]; s = minf(_r.randf_range(7.0, 12.0), p.long - 4); q = _point(p, s)
			if _on[i].any(func(o: Car) -> bool: return absf(o.s - s) < 14.0): continue
		if c.run >= 0 and p.long < 14: continue
		if c.run >= 0: for q1: Array in buses.here.get(i, []): if s > q1[1] - 9.0: c.done = q1[0]
		if c.run < 0 and folk: c.folk_ = folk.driver(i, s, GROUP.get(id, "car"))
		if c.folk_ >= 0: var t: Inhabitants.Trip = folk.trips[c.folk_]; id = folk.vehicle(c.folk_, t.how); c.way = t.legs[0][2]; c.leg_ = c.way.rfind(i); c.ends = t.legs[0][4]
		_dress(c, id, _r.randi() % 8 if c.folk_ < 0 or id == "auto" else Inhabitants.LOOKS + c.folk_); _number(c)
		c.rides = (0.6 if _r.randf() < 0.5 else -0.6) if GROUP.get(id, "") == "two" else 0.0; c.lat = c.rides
		c.path = p; c.s = s; c.pace = _r.randf_range(0.85, 1.12); c.tick = _r.randi() % 8; c.rest = _r.randf() * 0.17; c.v.speed = 4.0
		if _comes_out(i, c.v.half().x, c.group): _back_to_pool(c.v); continue
		var way := (_point(p, minf(s + 1.0, p.long)) - _point(p, s - 1.0)).normalized(); var room := true # nobody is put into somebody on the lane beside it or on the junction
		for o in cars:
			if o.v.global_position.y < -400: continue
			var e := Vector2(o.v.global_position.x, o.v.global_position.z)
			if e.distance_squared_to(q) < 300.0 and _meet(q, way, c.long / 2 + 1.0, c.half + 0.25, e, Vector2(-o.v.global_basis.z.x, -o.v.global_basis.z.z), o.long / 2, o.half): room = false; break
		if not room: _back_to_pool(c.v); continue
		if c.folk_ >= 0: folk.draw(c.folk_)
		_pillion(c)
		_on[i].append(c); cars.append(c); here += 1; _buses += int(c.run >= 0); _choose(c); _pose(c, 0.0)
		return

## Who sits beside or behind the driver of a vehicle that belongs to none of the inhabitants: always the same for the same number plate. Never the look of the driver.
func fares(line: int, driver: int, id := "auto") -> Array:
	var r := RandomNumberGenerator.new(); r.seed = hash(line * 7919 + 13); var f: Dictionary = flow.d.fares; var n := 0; if line < 0 or id in ["van", "lorry", "truck"]: return []
	if id in ["auto", "taxi"]: n = 0 if r.randf() >= f.busy else _pick(f.one_two_three, r.randf()) + 1
	elif id in ["police", "ambulance"]: n = 1
	else: n = _pick(f.car, r.randf())
	var first := r.randi() % 7; return range(n).map(func(i: int) -> int: return (driver + 1 + (first + i * 2) % 7) % 8)
func _pick(l: Array, x: float) -> int:
	for i in l.size(): x -= l[i]; if x < 0.0: return i
	return l.size() - 1
func _pillion(c: Car) -> void: # those who are taken along
	if not c.v.spec.has("seat") and not c.v.spec.has("cabin"): return
	var l := []
	if c.folk_ < 0: if c.v.id in ["bike", "scooter"]: return
	if c.folk_ < 0: l = fares(c.v.line, c.v.rider, c.v.id)
	else:
		if c.v.spec.has("bench"): l.append(Inhabitants.LOOKS + c.folk_) # an auto: somebody else drives
		for q: Array in folk.along(c.folk_): if q[2] == c.folk_: l.append(Inhabitants.LOOKS + q[0])
	if l: c.v.ridden_by(c.v.rider, l)
func _number(c: Car) -> void: # one's own vehicle has the same number every day
	if c.folk_ < 0 or c.v.id == "auto": c.v.register(); return
	c.v.signed_off(); var own := Register.own(c.folk_, not c.v.id in ["bike", "scooter"]); c.v.register(Register.take(c.v.id) if Register._out.has(own) else own) # the player may have taken it

## An inhabitant drives off from here, out of the gate at `from`. Nothing if there is no room on the road.
func drives(p: int, id: String, way: PackedInt32Array, s: float, ends: float, from: Variant) -> Car:
	s = clampf(s, 3.0, lanes[way[0]].long - 1.0)
	if _on[way[0]].any(func(o: Car) -> bool: return absf(o.s - s) < 8.0): return null
	var c := Car.new(); c.folk_ = p; c.way = way; c.ends = ends; c.path = lanes[way[0]]; c.s = s; _dress(c, id, _r.randi() % 8 if id == "auto" else Inhabitants.LOOKS + p); _number(c); _pillion(c)
	c.rides = -0.6 if c.group == "two" else 0.0; c.lat = c.rides; _on[way[0]].append(c); cars.append(c); _choose(c); folk.draw(p)
	if from is Transform3D: c.state = BACK; c.from = from
	_pose(c, 0.0); c.v.reset_physics_interpolation(); return c
## A bus of this line comes to this stop, from where one does not see it. Nothing if it cannot.
func bring(r: int, z: int, first := false, seen := false) -> Car: # first: at the beginning of its line; seen: from the farthest place near here if there is none out of sight
	var l: Array = buses.runs[r].lanes; var at := who.where(); var c := Car.new(); c.run = r; c.leg = 0
	if not first: for k in l.size(): if buses.here.get(int(l[k]), []).any(func(q: Array) -> bool: return q[0] == z): c.leg = k; break
	var i := int(l[0]) if first else _comes_in(c, Vector2(at.x, at.z), get_viewport().get_camera_3d())
	if i < 0 and seen:
		var here_ := c.leg
		for k in range(here_, -1, -1):
			var p := lanes[int(l[k])]; if p.p[0].distance_to(Vector2(at.x, at.z)) > REACH: break
			if p.long >= 14.0 and not info[int(l[k])][9]: i = int(l[k]); c.leg = k
	if i < 0: return null
	c.s = minf(9.0, lanes[i].long * 0.7); if _on[i].any(func(o: Car) -> bool: return absf(o.s - c.s) < 14.0): return null
	_dress(c, buses.vehicle(r), _r.randi() % 8); c.v.register(); c.path = lanes[i]; c.v.speed = 4.0; _on[i].append(c); cars.append(c); _choose(c); _pose(c, 0.0); return c

## A vehicle of this kind for it, one that was put aside or a new one.
func _dress(c: Car, id: String, rider: int) -> void:
	c.group = GROUP.get(id, "car"); var how: Dictionary = flow.d.driving[c.group]; c.stand = maxf(how.stand, 0.9); c.gap = how.gap; c.faster = how.faster; var spare: Array = _pool.get(id, [])
	if spare.is_empty(): c.v = Vehicle.make(id); c.v.add_to_group("vehicles"); add_child(c.v)
	else: c.v = spare.pop_back(); c.v.show()
	c.v.solid(false); c.fresh = 3; c.v.tow(); c.v.ridden_by(rider); if c.run >= 0: c.v.aboard(c.load if c.load >= 0 else roundi(buses.aboard(c.run, buses.behind(c.run, c.leg, c.s), now, kind) * _r.randf_range(0.7, 1.3))); c.long = c.v.half().z * 2; c.half = c.v.half().x

const KEPT := ["next", "s", "pace", "aside", "side", "tail", "rides", "lat", "run", "leg", "done", "dwell", "since", "go", "missed", "clock"] ## of each car, for scripts/memory.gd
func keep() -> Array:
	return cars.map(func(c: Car) -> Dictionary:
		var q := { "id": c.v.id, "line": c.v.line, "rider": c.v.rider, "speed": c.v.speed, "at": c.v.global_transform, "loose": c.state == LOOSE, "lane": c.path.lane, "from": c.path.from, "was": c.was.from if c.was else -1 }
		for k: String in KEPT: q[k] = c.get(k)
		if c.run >= 0: q.load = c.v.on_board()
		if c.folk_ >= 0: q.folk = [c.folk_, c.way, c.leg_, c.ends]
		return q)
## The vehicles that were here, each on its way again.
func again(l: Array) -> void:
	for q: Dictionary in l:
		var c := Car.new(); var on: bool = q.get("lane", -1) is int and q.get("lane", -1) >= 0; var from: Variant = q.lane if on else q.get("from")
		if not KEPT.all(func(k: String) -> bool: return typeof(q.get(k)) == typeof(c.get(k))) or not from is int or from < 0 or from >= lanes.size() or not KINDS.has(q.id): continue
		for k: String in KEPT: c.set(k, q[k])
		var turn := _turn(from, c.next); if turn < 0 or not is_finite(c.s) or c.run >= buses.runs.size(): continue
		c.link = link(from, c.next, turn); c.path = lanes[from] if on else c.link; c.s = clampf(c.s, 0.0, c.path.long)
		var was: Variant = q.get("was"); if was is int and was >= 0 and was < lanes.size() and _turn(was, from) >= 0: c.was = link(was, from, _turn(was, from))
		var f: Variant = q.get("folk"); if folk and f is Array and f.size() == 4 and f[0] is int and f[0] >= 0 and f[0] < folk.size and f[1] is PackedInt32Array and f[1].size() > 0 and Array(f[1]).all(func(n: int) -> bool: return n >= 0 and n < lanes.size()) and f[2] is int and f[2] >= 0 and f[2] < f[1].size() and f[3] is float: c.folk_ = f[0]; c.way = f[1]; c.leg_ = f[2]; c.ends = f[3]; folk.draw(c.folk_)
		if q.get("load") is int: c.load = clampi(q.load, 0, 90)
		_dress(c, q.id, int(q.get("rider", 0)))
		c.v.register(q.line); _pillion(c); c.tick = cars.size() % 8; cars.append(c)
		if q.get("loose") == true: c.state = LOOSE; c.go = false; c.v.global_transform = q.at; c.v.speed = 0.0; c.v.let_go(); c.v.freeze = not city.solid_at(q.at.origin); continue
		c.v.speed = float(q.get("speed", 0.0)); if on: _on[from].append(c)
		if c.go or not on: _in.get_or_add(int(info[c.next][0]), []).append(c)
		_pose(c, 0.0)
func _turn(a: int, b: int) -> int: ## which turn leads from one lane into the other, -1 if none does
	for o: Array in info[a][7]: if int(o[0]) == b: return int(o[1])
	return -1

func _back_to_pool(v: Vehicle) -> void: v.signed_off(); v.tow(); v.hide(); v.solid(false); v.speed = 0.0; v.position.y = -500; _pool.get_or_add(v.id, []).append(v)

## The first lane of its line that is near enough and out of sight, or -1.
func _comes_in(c: Car, at: Vector2, cam: Camera3D) -> int:
	var l: Array = buses.runs[c.run].lanes; var best := -1; var leg := c.leg
	for k in range(c.leg, -1, -1):
		var i := int(l[k]); var p := lanes[i]; var q := p.p[0]
		if q.distance_to(at) > REACH: break
		if p.long < 14 or info[i][9] or q.distance_to(at) < 70.0 or (cam and q.distance_to(at) < 170 and cam.is_position_in_frustum(city.on_ground(q.x, q.y) + Vector3.UP)): continue
		best = i; leg = k
	c.leg = leg; return best

## This vehicle drives with the others from now on, by the same rules, from here.
func join(v: Vehicle, lane: int, s: float, plan: Callable) -> Car:
	var c := of(v)
	if c: _leave(c)
	else: c = Car.new(); c.v = v; v.solid(false); c.fresh = 3; v.tow(); c.long = v.half().z * 2; c.half = v.half().x; c.pace = 1.15; var how: Dictionary = flow.d.driving.car; c.stand = maxf(how.stand, 0.9); c.gap = how.gap; c.faster = how.faster; cars.append(c)
	for o: Car in _on[lane].duplicate(): if o != c and absf(o.s - s) < (o.long + c.long) / 2 + 1.0: _drop(o) # nobody stands where it is put
	c.plan = plan; c.path = lanes[lane]; c.was = null; c.s = s; c.k = 0; c.state = DRIVE; c.stuck = 0.0; _on[lane].append(c); _choose(c); _pose(c, 0.0); return c

## How many vehicles belong on each lane near the player now, and where some are missing.
func _plan(at: Vector3) -> void:
	_seen = at; kind = buses.day_kind(flow, now); var q := Vector2(at.x, at.z)
	if q.distance_squared_to(_was_at) > 1600.0 or _ids.is_empty(): # which lanes are near: worked out again only every 40 m, there are 2,000
		_was_at = q; _ids.clear()
		for i in lanes.size(): if not info[i][9] and lanes[i].p[lanes[i].p.size() / 2].distance_squared_to(q) < REACH * REACH: _ids.append(i)
	_want.resize(_ids.size()); _odds.resize(_ids.size()); real = 0.0
	for k in _ids.size(): var w := maxf(0.0, flow.thick(_ids[k])) * lanes[_ids[k]].long; _want[k] = w; real += w
	here = 0; for c in cars: here += int(Vector2(c.v.global_position.x, c.v.global_position.z).distance_squared_to(q) < REACH * REACH)
	goal = mini(many, roundi(real)); var part := goal / maxf(real, 0.01)
	_buses = 0; for c in cars: _buses += int(c.run >= 0)
	_due_buses = 0.0
	for i in _ids: for q0: Array in buses.wanted(i, lanes[i].long, now, kind) if buses.on.has(i) else []: _due_buses += q0[2] * part
	for k in _ids.size(): _odds[k] = maxf(0.0, _want[k] * part - _on[_ids[k]].size()) + 1e-5 * _want[k]
var _seen := Vector3.ZERO
var _buses := 0
var _due_buses := 0.0

func _kind(rank: int) -> String: # as many of each kind as were counted on such streets
	var mix: Dictionary = flow.d.kinds["main" if rank == 0 else "other"]; var ids := KINDS.keys(); var w := PackedFloat32Array(); var sum := {}
	for id: String in ids: var g: String = GROUP.get(id, "car"); sum[g] = sum.get(g, 0.0) + KINDS[id][rank]
	for id: String in ids: var g: String = GROUP.get(id, "car"); w.append((0.0 if g == "bus" else float(mix[g])) * KINDS[id][rank] / sum[g] if sum[g] > 0 else 0.0)
	return ids[_r.rand_weighted(w)]
var _was_at := Vector2(1e9, 1e9)
var _ids := PackedInt32Array()
var _odds := PackedFloat32Array()

func _drop(c: Car, keep := false) -> void: # keep: it is no longer ours, but stays where it is
	_why.erase(c)
	cars.erase(c); _leave(c); if c.folk_ >= 0 and not c.there.is_valid(): folk.release(c.folk_)
	if keep: return
	_back_to_pool(c.v)
func _leave(c: Car) -> void:
	if c.path and c.path.lane >= 0: _on[c.path.lane].erase(c)
	for j in _in: _in[j].erase(c)

func of(v: Vehicle) -> Car:
	for c in cars: if c.v == v: return c
	return null

## The player takes this one.
func give(v: Vehicle) -> void: var c := of(v); if c: v.let_go(); v.ridden_by(-1); _drop(c, true)

func _knock(c: Car) -> void:
	knocked += 1; c.state = LOOSE; c.clock = 0.0; _leave(c); c.v.let_go()

func _physics_process(_dt: float) -> void: # just before something with real physics touches one of ours, that one becomes real too
	for c in cars:
		if c.fresh > 0: # solid only once it stands in its place: on the way there it would throw whatever it touches through the air
			c.fresh -= 1
			if c.fresh == 0: c.v.solid(true)
		if c.state in [LOOSE, OUT] or not c.near: continue
		for t: Array in _things: if t[3] is Vehicle and t[3] != c.v and t[2] > 0.5 and t[3].touches(c.v, 0.06 + (t[2] + c.v.speed) * 0.017): _knock(c); break

func forget(what: Node) -> void: _things = _things.filter(func(t: Array) -> bool: return t[3] != what)
func _gather() -> void:
	_things.clear()
	var at := who.where()
	if who.away: pass # looks on, is not there
	elif not who.vehicle and who.state == Person.WALK: _things.append([who._base.origin, 0.35, who._v.length(), who])
	elif not who.vehicle: _things.append([at, 0.8, 0.0, who])
	for v: Vehicle in get_tree().get_nodes_in_group("vehicles"): if not v.towed and v.global_position.distance_squared_to(at) < REACH * REACH: _things.append([v.global_position, v.half().x, v.linear_velocity.length(), v])
	for p: Person in get_tree().get_nodes_in_group("people"): if p != who and p.visible: _things.append([p.where(), 0.45 if p.on_road or p.state != Person.WALK else 0.2, p.pace, p])

func _process(dt: float) -> void:
	dt = minf(dt, 0.1); _t += dt; _look -= dt
	if _look <= 0: _look = 0.1; _gather()
	var at := who.where() if not who.vehicle else who.vehicle.global_position
	var cam := get_viewport().get_camera_3d(); var out: Array[Car] = []; var in_: Array[Car] = []; var thought := 0 # not all of them think in the same picture
	for c in cars:
		var d := c.v.global_position.distance_to(at); c.near = d < 60; c.tick += 1
		if c.plan.is_valid() or c.fresh > 0: d = 0.0 # just put here: for one step of the physics it is still where it was before, far below the ground
		if d > REACH + 40 or (c.state == LOOSE and d > 90 and c.clock > 6): out.append(c); continue
		if c.stuck > 30 and d > 30 and cam and not cam.is_position_in_frustum(c.v.global_position + Vector3.UP): out.append(c); continue # a knot that does not come undone is taken away where nobody looks
		c.clock += dt
		if c.state == LOOSE: _loose(c); continue
		if c.state == OUT: _goes_in(c, dt); if c.clock > 3.2: in_.append(c)
		if c.state == OUT: continue
		c.rest += dt
		if c.rest > (0.12 if c.near else 0.17) and (thought < 5 or c.rest > 0.3): thought += 1; _think(c, c.rest); c.rest = 0.0; c.v.lit(true, c.want < c.v.speed - 0.4 or c.want < 0.3)
		c.v.speed = move_toward(c.v.speed, c.want, (c.faster if c.want > c.v.speed else 7.5 if c.want < c.v.speed - 2 else 4.0) * dt)
		if c.rides != 0: c.lat = move_toward(c.lat, -0.35 if c.path.lane >= 0 and _others(c.path.lane) < 2.2 else c.rides, dt * 0.5)
		if c.back > 0.0:
			var by_ := minf(0.9 * dt, c.back); c.v.speed = -0.9; c.back -= by_
			if c.s - by_ < 0.1 or c.state != DRIVE or _bumps(c, -by_) or _nudges(c, -by_) < INF: c.back = 0.0
			else: c.s -= by_; _pose(c, dt)
			if c.back <= 0.0: c.back = 0.0; c.v.speed = 0.0; c.want = 0.0; c.rest_ = _t + 3.0
			continue
		var x0 := c.aside; var x1 := c.tail
		c.aside = move_toward(c.aside, c.side, dt * minf(1.5, c.v.speed * 0.6)); c.tail += (c.aside - c.tail) * minf(1.0, c.v.speed * dt / (c.long * 0.5))
		if c.by and c.v.speed > 0.0 and c.fresh <= 0 and c.state == DRIVE and _bumps(c, c.v.speed * dt): # not sideways, then; or not at all
			c.aside = x0; c.tail = x1
			var o := _bumps(c, c.v.speed * dt); if o: c.v.speed = 0.0; c.held = o; stopped += 1
		if c.folk and c.v.speed > 0.0 and c.state == DRIVE:
			var most := _nudges(c, c.v.speed * dt)
			if most < c.v.speed: c.aside = x0; c.tail = x1; c.v.speed = minf(c.v.speed, maxf(most, _nudges(c, c.v.speed * dt)))
		c.s += c.v.speed * dt
		if c.way and c.leg_ == c.way.size() - 1 and c.state == DRIVE and c.path.lane == c.way[-1] and c.s >= c.ends: _turns_in(c); continue
		if c.s >= c.path.long: _on_to(c)
		if c.near or c.fresh > 0 or c.tick % 3 == 0: _pose(c, dt * (1 if c.near else 3))
	for c in out: _drop(c)
	for c in in_: arrived += 1; if c.there.is_valid(): c.there.call()
	for c in in_: _drop(c)
	flow.run_to(now); _due -= dt
	if _due < 0:
		_due = 0.5; _plan(at)
		if here > goal + 2: # it gets quieter: one goes where nobody looks
			for c in cars: if c.v.global_position.distance_to(at) > 60 and (not cam or not cam.is_position_in_frustum(c.v.global_position + Vector3.UP)): _drop(c); break
	if here < goal and cars.size() < many + 12 and Engine.get_process_frames() % 3 == 0: _spawn(false) # looking for a place costs time
	if sound and Engine.get_process_frames() % 30 == 0: _sounds(at)

## Not more vehicles than wanted: the farthest go first.
func fit() -> void:
	var at := who.where(); cars.sort_custom(func(a: Car, b: Car) -> bool: return a.v.global_position.distance_squared_to(at) < b.v.global_position.distance_squared_to(at))
	_plan(at); while cars.size() > goal: _drop(cars[-1])
	_gather()

func fill(more := true) -> void: # more: new ones too, also where one sees them come
	_gather(); flow.run_to(now); _plan(who.where() if not who.vehicle else who.vehicle.global_position)
	for i in goal * 3 if more else 0: if cars.size() < goal: _spawn(true); if i % 10 == 9: _plan(_seen)

func _sounds(at: Vector3) -> void: # only the five nearest are heard
	var l := cars.filter(func(c: Car) -> bool: return c.state != LOOSE); l.sort_custom(func(a: Car, b: Car) -> bool: return a.v.global_position.distance_squared_to(at) < b.v.global_position.distance_squared_to(at))
	for i in l.size(): var v: Vehicle = l[i].v; v.hum = clampf(0.3 + v.speed / 12.0, 0, 1) if i < 5 and v.global_position.distance_squared_to(at) < 2500 else 0.0; v.set_process(v.hum > 0 or v._engine.playing)

func _on_to(c: Car) -> void:
	c.s -= c.path.long; c.k = 0
	if c.path.lane >= 0:
		_on[c.path.lane].erase(c); c.path = c.link; passed += 1
	else:
		var j := int(info[c.next][0])
		if _in.has(j): _in[j].erase(c)
		c.was = c.path; c.missed = false; c.path = lanes[c.next]; _on[c.next].append(c); c.leg += 1; c.leg_ = mini(c.leg_ + 1, maxi(c.way.size() - 1, 0)); _choose(c)

## Is there: turns in at the house, through the wall as long as there are no gates.
func _turns_in(c: Car) -> void:
	var q: Array = folk.side(c.path.lane, c.s); var a := _point(c.path, c.s); var d: Vector2 = (q[1] - a).normalized(); var e: Vector2 = q[1] + d * c.long * 0.6
	c.state = OUT; c.clock = 0.0; c.from = c.v.global_transform; c.to = Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y)), city.on_ground(e.x, e.y)); c.v.solid(false); c.v.lit(true, true)
func _goes_in(c: Car, dt: float) -> void: # a bend from the lane to the gate, at the pace of somebody who turns off
	var k := smoothstep(0.0, 3.2, c.clock); var a := c.from.origin; var z := -c.from.basis.z; var m := a + z * minf(a.distance_to(c.to.origin) * 0.6, 5.0); var b := c.to.origin
	var p := a.lerp(m, k).lerp(m.lerp(b, k), k); var d := (m - a).lerp(b - m, k); d.y = 0; p.y = city.height(p.x, p.z); c.v.speed = d.length() * 2.0 / 3.2
	if d.length() > 0.05: c.v.global_transform = Transform3D(Basis.looking_at(d), p)
	for w in c.v.wheels: w.roll.rotate_x(-c.v.speed / w.r * dt)
	if c.clock > 1.6: _leave(c)
var arrived := 0 ## inhabitants who have turned in somewhere, for the checks

func _point(p: Path, s: float) -> Vector2:
	s = clampf(s, 0, p.long); var i := clampi(p.at.bsearch(s), 1, p.p.size() - 1)
	return p.p[i - 1].lerp(p.p[i], (s - p.at[i - 1]) / maxf(p.at[i] - p.at[i - 1], 0.001))
func _along(c: Car, d: float) -> Vector2: # a place so far ahead or behind, over the end of its path
	var s := c.s + d
	if s > c.path.long:
		s -= c.path.long
		if c.path.lane < 0: return _point(lanes[c.next], s)
		return _point(c.link, s) if s <= c.link.long else _point(lanes[c.next], s - c.link.long) # some turns are shorter than a bus
	var p := c.path
	while s < 0: # its back is still where it came from
		var o: Path = lanes[p.from] if p.lane < 0 else c.was if p == c.path else null
		if not o: return p.p[0] + (p.p[0] - p.p[1]).normalized() * -s
		s += o.long; p = o
	return _point(p, s)

## Where will it be after so many metres, and which way will it point? As in _pose, but on the flat.
func _there(c: Car, d: float, more := 0.0) -> Array:
	var b := c.long * 0.32; var f := _along(c, d + b); var r := _along(c, d - b); var t := (f - r).normalized(); var x := t.orthogonal()
	f -= x * (c.off() + more); r -= x * (c.tail + c.lat + more * minf(1.0, d / c.long)); return [(f + r) / 2, (f - r).normalized()]

## Do two boxes on the ground touch? Middle, direction, half the length, half the width of each.
static func _meet(p: Vector2, d: Vector2, l: float, w: float, q: Vector2, e: Vector2, m: float, n: float) -> bool:
	var g := q - p; var c := absf(d.dot(e)); var s := absf(d.cross(e))
	return absf(g.dot(d)) < l + m * c + n * s and absf(g.dot(d.orthogonal())) < w + m * s + n * c and absf(g.dot(e)) < m + l * c + w * s and absf(g.dot(e.orthogonal())) < n + l * s + w * c

## Would its next step touch somebody on foot? How fast may it go then: not at all, or at a crawl, which nobody falls from, if they stand against it already or cannot get away.
func _nudges(c: Car, d: float) -> float:
	var a := _there(c, d); var t: Vector2 = a[1]
	for p in c.folk:
		if not is_instance_valid(p) or p.state != Person.WALK or p.through == c.v: continue
		var w := p.where(); var q: Vector2 = Vector2(w.x, w.z) - a[0]
		if absf(q.dot(t)) > c.long / 2 + 0.33 + absf(c.v.speed) * 0.06 or absf(q.dot(t.orthogonal())) > c.half + 0.33: continue
		var l := c.v.to_local(w); return 1.0 if c.stuck > 8.0 or (absf(l.z) < c.long / 2 + 0.33 and absf(l.x) < c.half + 0.33) else 0.0
	return INF

## Whom would it touch with its next step? Not those it touches already: it has to get away from them.
func _bumps(c: Car, d: float) -> Car:
	var a := _there(c, d); var z := c.v.global_basis.z; var p := Vector2(c.v.global_position.x, c.v.global_position.z); var e := Vector2(-z.x, -z.z).normalized()
	for o in c.by:
		if not is_instance_valid(o.v) or o.state != DRIVE or o.fresh > 0 or (c.force and o in c.ring): continue
		var y := o.v.global_basis.z; var q := Vector2(o.v.global_position.x, o.v.global_position.z); var u := Vector2(-y.x, -y.z).normalized()
		if _meet(a[0], a[1], c.long / 2, c.half, q, u, o.long / 2, o.half) and not _meet(p, e, c.long / 2, c.half, q, u, o.long / 2, o.half) and (q - a[0]).dot(a[0] - p) > -0.5 * absf(d) * (c.long + o.long): return o
	return null

## Would it touch somebody within the next moments? Then the one who is farther behind gives way. 0: stop, 0.5: slower, 1: go on.
func _yields(c: Car, l: Array) -> float:
	var here := c.v.global_position; var z := -c.v.global_basis.z; var v := maxf(c.v.speed, 1.5); var tight := _narrow(c); var out := 1.0
	for q: Array in l:
		var o: Car = q[5]
		if not o or o.state != DRIVE or (c.force and o in c.ring): continue
		var g := o.v.global_position - here; var u := -o.v.global_basis.z; var slim := 0.2 if o in c.ring else 0.0
		if g.length() > (c.long + o.long) / 2 + (v + o.v.speed) * 1.4 + 1.0 or (tight and z.dot(u) < -0.7 and _narrow(o)): continue
		if o.v.speed > 0.3:
			var mine := g.dot(z); var its := -g.dot(u)
			if mine < its - 0.05 or (absf(mine - its) <= 0.05 and c.get_instance_id() < o.get_instance_id()): continue # the other one gives way
		elif g.dot(z) < 0.0: continue
		for t: float in [0.35, 0.8, 1.4]:
			if t > 1.0 and out < 1.0: break
			var a := _there(c, v * t, clampf(c.side - c.aside, -t, t)); var b := _there(o, o.v.speed * t, clampf(o.side - o.aside, -t, t))
			if _meet(a[0], a[1], c.long / 2, c.half + 0.06 - slim, b[0], b[1], o.long / 2, o.half + 0.06):
				if t < 1.0: c.held = o; return 0.0
				out = 0.5
	return out

func _pose(c: Car, dt: float) -> void:
	var b := c.long * 0.32; var f := _along(c, b); var r := _along(c, -b); var d := (f - r).normalized()
	if c.aside + c.lat != 0 or c.tail != 0: f -= d.orthogonal() * (c.aside + c.lat); r -= d.orthogonal() * (c.tail + c.lat)
	var y0 := city.height(f.x, f.y); var y1 := city.height(r.x, r.y); var x := Vector3(f.x, y0, f.y); var z := Vector3(r.x, y1, r.y)
	var t := Transform3D(Basis.looking_at(x - z), (x + z) / 2)
	if c.state == BACK: t = c.from.interpolate_with(t, smoothstep(0.0, 2.0, c.clock)); if c.clock > 2: c.state = DRIVE
	if c.v.spec.has("leans") and dt > 0: var w := angle_difference(c.v.global_rotation.y, t.basis.get_euler().y) / dt; c.v._look.rotation.z = lerpf(c.v._look.rotation.z, clampf(atan(c.v.speed * w / 9.81), -0.6, 0.6), 1.0 - exp(-dt * 6.0))
	c.v.global_transform = t
	if c.near:
		var bend := angle_difference(c.v.global_rotation.y, atan2(-(_along(c, b + 2.0) - f).x, -(_along(c, b + 2.0) - f).y))
		for w in c.v.wheels: w.roll.rotate_x(-c.v.speed / w.r * dt); if w.steers: w.hub.rotation.y = lerpf(w.hub.rotation.y, clampf(bend, -0.5, 0.5), 0.2)

func _loose(c: Car) -> void: # after a knock: stands, waits a little, drives on
	var v := c.v
	v.handbrake = c.clock > 0.4
	if v.driven: _drop(c, true); return
	if c.clock < 5 or v.linear_velocity.length() > 0.3 and v.sleeping == false: return
	if v.global_basis.y.y < 0.85: return
	var n := nearest(v.global_position)
	if n[1] > 7: return
	var p := lanes[n[0]]; var q := Vector2(v.global_position.x, v.global_position.z); var best := INF; var s := 0.0
	for i in int(p.long): var d := _point(p, i).distance_squared_to(q); if d < best: best = d; s = i
	s = minf(s + 2.0, p.long - 1.0)
	if _on[n[0]].any(func(o: Car) -> bool: return absf(o.s - s) < (o.long + c.long) / 2 + 2): return
	c.path = p; c.was = null; c.s = s; c.k = 0; c.state = BACK; c.clock = 0; c.from = v.global_transform; c.aside = 0; c.side = 0; v.tow(); v.speed = 0; c.want = 0; _on[n[0]].append(c); _choose(c)

## How fast may it go, so that it can still stop after so many metres?
func _stop(d: float, v := 0.0) -> float: return sqrt(v * v + 2.0 * 2.4 * maxf(0.0, d))

## Some wait for each other in a ring, and none of them would ever drive again. Whoever has nearly room goes first, a hand's breadth from the others. If nobody has, the smallest goes after a while in any case.
func _squeeze(c: Car, l: Array) -> void:
	if c.stuck > 3.0 and c.held and not c.ring:
		var r: Array = []; var o := c
		while o.held and o.held.stuck > 2.0 and not o.held in r and r.size() < 9: o = o.held; r.append(o)
		if not c in r or r.any(func(q: Car) -> bool: return not q.ring.is_empty()): return
		var least: Car = c
		for q: Car in r: if q.half < least.half - 0.01 or (absf(q.half - least.half) <= 0.01 and q.get_instance_id() < least.get_instance_id()): least = q
		r.erase(c); c.ring = r
		if c.stuck > 6.0 and _t > c.rest_ + 5.0: # whoever has room behind it backs up a little
			var d := _behind(c)
			if d > 0.9: c.back = d; c.ring = []; c.stuck = 0.0; backed += 1; return
		if (c.stuck < 18.0 or least != c) and (_open(_thin(c, l), c.off(), c.half, 0.0)[0] < 1.5 or _yields(c, l) == 0.0): c.ring = []; return
		c.brave = _t + 4.0; c.force = c.stuck >= 18.0; untied += 1
	if not c.ring: return
	if c.stuck > 18.0: c.force = true # it looked like room, but was not
	if c.stuck > 0.5 and c.stuck < 24.0: c.brave = _t + 2.0
	elif _t > c.brave: c.ring = []; c.force = false; return
	var thin := _thin(c, l); l.clear(); l.append_array(thin)
## How many metres can it back up, 3 at most?
func _behind(c: Car) -> float:
	if c.run >= 0 and c.dwell > 0: return 0.0
	var l: Array = cars.filter(func(o: Car) -> bool: return o != c and o.state != LOOSE and o.v.global_position.distance_squared_to(c.v.global_position) < 324.0); var out := 0.0
	while out < 3.0 and c.s - out - 0.4 > 0.1:
		var a := _there(c, -out - 0.4)
		for o: Car in l:
			var y := o.v.global_basis.z
			if (o.v.global_position - c.v.global_position).dot(c.v.global_basis.z) > 0.0 and _meet(a[0], a[1], c.long / 2 + 0.3, c.half + 0.05, Vector2(o.v.global_position.x, o.v.global_position.z), Vector2(-y.x, -y.z).normalized(), o.long / 2, o.half): return out
		for t: Array in _things: if t[3] != c.v and absf((Vector2(t[0].x, t[0].z) - a[0]).dot(a[1])) < c.long / 2 + 0.6 + t[1] and absf((Vector2(t[0].x, t[0].z) - a[0]).dot(a[1].orthogonal())) < c.half + 0.3 + t[1]: return out
		out += 0.4
	return out
func _thin(c: Car, l: Array) -> Array: # as it sees those of its ring: narrower than they are, or not at all
	var out := []
	for q: Array in l:
		if not q[5] in c.ring or q[3] > 0.5: out.append(q); continue
		if c.force: continue
		var e := q.duplicate(); e[2] -= 0.2; e[0] += 0.2; out.append(e)
	return out

func _think(c: Car, dt: float) -> void:
	var on_lane := c.path.lane >= 0; var l: Array = info[c.path.lane if on_lane else c.next]; var v := c.v.speed; c.why = ""
	var w: float = SPEED[int(l[2])] * c.pace * flow.d.slow[flow._at(now)] * (0.8 if c.v.mass > 2500 else 1.0)
	if not on_lane: w = minf(w, 7.5 if c.link.turn == 0 else 4.6)
	var f := _along(c, 1); var ahead := _along(c, 5.0 + v * 0.9) # bends
	var d0 := (f - _along(c, -1)).normalized(); var bend := absf(d0.angle_to((ahead - f).normalized())) if ahead.distance_to(f) > 0.5 else 0.0
	w = minf(w, lerpf(w, 4.0, clampf(bend / 0.9, 0, 1)))
	var left := c.path.long - c.s; var own: Array = SPARE[c.group]; var spare: float = own[0] + own[1] * v
	var l_ := _around(c); _squeeze(c, l_); c.held = null; var o_ := _open(l_, c.off(), c.half, own[0] * 0.5); var room: float = o_[0]; var lead: float = o_[1] # whoever is in front, wherever it comes from
	if room > LOOK - 8.0: # farther away: whoever drives on this path or the next
		if on_lane: for o: Car in _on[c.path.lane]: if o != c and o.s > c.s + LOOK * 0.7 and not c.beside(o) and o.s - c.s - (o.long + c.long) / 2 < room: room = o.s - c.s - (o.long + c.long) / 2; lead = o.v.speed
		for o: Car in _on[c.next]: if o != c and not c.beside(o): var g := left + (c.link.long if on_lane else 0.0) + o.s - (o.long + c.long) / 2; if g > LOOK * 0.6 and g < room: room = g; lead = o.v.speed
	var free := _gap(c, l_, room, spare)
	var on_road := _road(c); var to := clampf(c.side + c.lat, on_road.x, on_road.y)
	if absf(to - c.side - c.lat) > 0.02: # back onto the road, but not into whoever drives beside it: then it falls behind
		var b := _beside(c, l_, 0.12)
		if to < b.x - 0.02 or to > b.y + 0.02: to = clampf(to, b.x, b.y); w = minf(w, maxf(1.0, v * 0.6) if to > on_road.x - 0.15 and to < on_road.y + 0.15 or c.stuck > 12.0 else 0.0)
		c.side = to - c.lat
	if room < INF: # not faster than one can stop, and so many seconds behind the one in front
		var q := minf(_stop(room - c.stand, lead * 0.9), maxf(0.0, lead + (room - c.stand - lead * c.gap) / 1.2)); 
		if free > room + 1.0 and room > 0.35 and absf(c.side - c.aside) > 0.1: q = maxf(q, 1.3) # there is a gap beside: noses its way out
		if q < w: w = q; c.why = "behind"; c.held = o_[2]
	c.by.clear()
	for o: Car in cars: if o != c and o.state != LOOSE and o.v.global_position.distance_squared_to(c.v.global_position) < pow((c.long + o.long) / 2 + 1.0 + (v + absf(o.v.speed)) * 0.35, 2): c.by.append(o)
	c.folk.clear()
	for q: Array in _things: if q[3] is Person and (q[3].on_road or q[3] == who) and q[0].distance_squared_to(c.v.global_position) < pow(c.long / 2 + 2.0 + v * 0.4, 2): c.folk.append(q[3])
	var y := _yields(c, l_)
	var slow := maxf(v * y, 1.2) if y > 0.0 else 0.0 # half of standing would be standing for ever
	if y < 1.0 and slow < w: w = slow; c.why = "lets somebody through"
	if on_lane: # the line before the junction
		var d := left - line(c.path.lane) - c.long / 2 - 0.3
		if not c.go and d < 6 + v * v / 4.0 and room > d and _free(c, d): c.go = true; _in.get_or_add(int(l[1]), []).append(c)
		if not c.go: var q := _stop(d - 0.2); if q < w: w = q; c.why = "line"
		if not c.go and d < 2.5: c.since += dt
		if not c.go and c.since > 9 and _why.get(c, "") == "no room behind it": var w0 := c.since; _choose(c); c.since = w0 - 4 # another way, then
	var seen := _in_front(c, c.side) # people, the player, things that stand
	if seen[0] < INF: var q := _stop(seen[0] - 1.4); if q < w: w = q; c.why = "obstacle"
	if city.zebra: var q := _crossing(c, room, lead); if q < w: w = q
	if c.run >= 0 and on_lane: var q := _halt(c, dt); if q < w: w = q; c.why = "stop"
	if _t < c.rest_: w = 0.0; c.why = "has backed up"
	if c.way and on_lane and c.leg_ == c.way.size() - 1 and c.path.lane == c.way[-1]: w = minf(w, 2.6 + _stop(c.ends - c.s) * 0.8) # looks for the house
	c.want = w if w > 0.35 else 0.0
	c.stuck = 0.0 if c.dwell > 0 or (on_lane and signals.red(c.path.lane)) else c.stuck + dt if v < 0.3 else 0.0
	if c.stuck > 4 and seen[1] != null and _t - c.honked > 7 and c.near and sound: c.honked = _t + _r.randf() * 5; c.v.honk()

## The zebra crossings this path goes over.
func _over(p: Path) -> Array:
	if p.over == null:
		p.over = []
		for z in city.zebra.size():
			var q: Array = city.zebra[z]; var a := Vector2(q[0], -q[1]); var b := Vector2(q[2], -q[3])
			for i in range(1, p.p.size()): var x: Variant = Geometry2D.segment_intersects_segment(a, b, p.p[i - 1], p.p[i]); if x != null: p.over.append([p.at[i - 1] + p.p[i - 1].distance_to(x), z, a.distance_to(x)]); break
	return p.over
## Does somebody walk there who has not yet passed this lane?
func _walked(q: Array) -> bool:
	for p: Person in crowd.on_zebra.get(q[1], []) if crowd else []:
		if p.hemmed > 6.0: continue # cannot go on for vehicles: those must drive first; nobody drives at them, see _in_front
		var t: Array = crowd.along(p, q[1]); var to: float = (q[2] - t[0]) * t[1]
		if to > -1.3 and to < 4.5: return true
	return false
var _light := {} ## crossing -> the lanes with a traffic light that go over it
## With working lights people go while the vehicles have red (IRC:93-1985), else whenever there is a gap.
func may_walk(z: int) -> bool:
	if _light.is_empty():
		for i in lanes.size(): if signals._arm.has(i): for q: Array in _over(lanes[i]): _light.get_or_add(q[1], []).append(i)
		for i: int in signals._arm: for o: Array in info[i][7]: for q: Array in _over(link(i, int(o[0]), int(o[1]))): if q[0] < 9.0: _light.get_or_add(q[1], []).append(i)
		_light[-1] = []
	var q: Array = city.zebra[z]; var far := Vector2(q[0], q[1]).distance_to(Vector2(q[2], q[3]))
	return not signals.by_day or _light.get(z, []).all(func(i: int) -> bool: return signals.walk(i, far))
## Nobody here keeps to a lane when it is full: whoever fits through a gap goes through it, small ones first, buses too.
## Metres kept on each side when standing, and how many more for each m/s. ESTIMATED: that the gap grows with speed was measured in six Indian cities (https://doi.org/10.1007/s40534-017-0130-1), but these numbers are ours.
const SPARE := { "two": [0.10, 0.012], "three": [0.14, 0.015], "car": [0.18, 0.018], "truck": [0.22, 0.02], "bus": [0.22, 0.02] }
## Seconds until one drives into a full junction all the same. ESTIMATED.
const PATIENCE := { "two": 1.5, "three": 3.0, "car": 4.0, "truck": 7.0, "bus": 5.0 }
const LOOK := 24.0
var squeezed := 0 ## how often somebody went for a gap, for the checks
var _mid := {}
## How far is the lane of those who come the other way? 99: nobody does.
func _others(lane: int) -> float:
	if not _mid.has(lane):
		var d := 99.0; var l := lanes[lane]
		if not info[lane][4]: for i: int in _other[int(info[lane][6])]: if info[i][0] != info[lane][0]: for k: float in [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]: d = minf(d, _off(lanes[i], _point(l, l.long * k)))
		_mid[lane] = d
	return _mid[lane]

## Everybody near, as seen along the way of this one: [free metres in front of it, metres to the right of the way, half its width, how fast it goes the same way, vehicle].
func _around(c: Car) -> Array:
	var out := []; var on := c.path.lane >= 0; var left := c.path.long - c.s; var after: Path = lanes[c.next]; var p0 := _along(c, 0.0); var t := (_along(c, 3.0) - p0).normalized(); var h := c.long / 2; var tight := _narrow(c); var here := c.v.global_position
	var add := func(v: Vehicle, long: float, half: float, o: Car) -> void:
		if v.global_position.distance_squared_to(here) > LOOK * LOOK or absf(v.global_position.y - here.y) > 4.0: return
		var a := INF
		if o and o.state == DRIVE:
			if o.path == c.path: a = o.s - c.s
			elif on and o.path == c.link: a = left + o.s
			elif o.path == after: a = left + o.s + (c.link.long if on else 0.0)
		var more := absf(o.side - o.aside) if o and o.state == DRIVE else 0.0; var turn := signf(o.side - o.aside) if more > 0.0 else 0.0 # where it is going to counts as taken too
		if a < INF and a > 9.0:
			out.append([a - long / 2 - h, o.off() + turn * more / 2, half + more / 2, v.speed, v, o])
			return
		var q := Vector2(v.global_position.x, v.global_position.z); a = (q - p0).dot(t); var u := t; var w := p0 + t * a
		if a > 1.0: w = _along(c, a); u = (_along(c, a + 1.0) - _along(c, a - 1.0)).normalized()
		var x := Vector2(-u.y, u.x); var z := Vector2(-v.global_basis.z.x, -v.global_basis.z.z); var cs := z.dot(u); var sn := absf(z.dot(x)); var ez := absf(cs) * long / 2 + sn * half; var ex := sn * long / 2 + absf(cs) * half
		if a + ez < -h - maxf(0.4, (cs * v.speed - c.v.speed) * 1.5) or (tight and o and cs < -0.7 and _narrow(o)): return # in a street for one they pass each other as they did before
		if cs < 0.7: more = 0.0
		out.append([a - ez - h, (q - w).dot(x) + turn * more / 2, ex + more / 2, cs * v.speed, v, o])
	for o in cars: if o != c and o.state != LOOSE: add.call(o.v, o.long, o.half, o)
	for q: Array in _things: if q[3] is Vehicle and q[3] != c.v: add.call(q[3], q[3].half().z * 2, q[3].half().x, null)
	return out

## If it drove so far to the right of its way: how many metres are free in front of it, and how fast is whoever comes then?
func _open(l: Array, x: float, half: float, spare: float) -> Array:
	var g := INF; var v := 0.0; var who_: Car = null
	for q: Array in l:
		if q[0] < -0.2 or absf(q[1] - x) >= q[2] + half + (spare if q[3] > -0.5 else -0.15): continue # beside it already; whoever comes towards it only counts when they would touch
		var d: float = q[0] + minf(0.0, q[3]) * 1.5
		if d < g: g = d; v = maxf(0.0, q[3]); who_ = q[5]
	return [g, v, who_]

## How far may it go to the left and to the right of its way without leaving the road?
func _limits(c: Car, l: Array, spare: float) -> Vector2:
	var cur := c.off(); var on := c.path.lane >= 0; var lo := -4.0; var hi := 7.0
	if not on and c.stuck < 3.0: lo = minf(cur, -0.8 if c.half < 0.8 else 0.0); hi = maxf(cur, 0.8 if c.half < 0.8 else 0.0)
	elif not on: lo = -2.2; hi = 2.2
	else:
		var o := _others(c.path.lane)
		if o < 90.0: # over the middle of the road: small ones a little, others only round something that stands, when nobody comes
			hi = o / 2 - c.half
			if c.half < 0.8: hi += 1.0
			elif c.stuck > 2.0:
				var comes := false
				for i: int in _other[int(info[c.path.lane][6])]: if info[i][0] != info[c.path.lane][0]: for w: Car in _on[i]: var d := w.v.global_position - c.v.global_position; comes = comes or (d.length_squared() < 1600.0 and d.dot(-c.v.global_basis.z) > -6.0)
				if not comes: hi += 2.6
	for d: float in [1.0, 5.0 + c.v.speed]:
		var p := c.path; var at := c.s + d
		if at > p.long: at -= p.long; p = c.link if on else lanes[c.next]
		lo = maxf(lo, -maxf(0.0, _clear(p, at, 0) - c.half)); hi = minf(hi, maxf(0.0, _clear(p, at, 1) - c.half))
	var r := _road(c); lo = clampf(lo, r.x, r.y); hi = clampf(hi, r.x, r.y)
	var b := _beside(c, l, spare); return Vector2(clampf(lo, b.x, b.y), clampf(hi, b.x, b.y))

## Between which offsets from its way does it stay on the road, here and in the next moments? Where the road is too narrow for it: the middle.
func _road(c: Car) -> Vector2:
	var lo := -9.0; var hi := 9.0; var v := c.v.speed
	for d: float in [0.0, c.long * 0.4, c.long * 0.4 + v * 0.45, c.long * 0.4 + v * 0.9]:
		var p := c.path; var at := c.s + d
		if at > p.long: at -= p.long; p = c.link if p.lane >= 0 else lanes[c.next]
		if at > p.long: at -= p.long; p = lanes[c.next]
		lo = maxf(lo, c.half + 0.1 - _clear(p, at, 0)); hi = minf(hi, _clear(p, at, 1) - c.half - 0.1)
	return Vector2(lo, hi) if lo <= hi else Vector2((lo + hi) / 2, (lo + hi) / 2)

## Metres of road to the left (0) or to the right (1) of the way, up to its edge or a divider. The road does not change: each metre is measured once, when somebody comes there first.
func _clear(p: Path, s: float, side: int) -> float:
	if p.wide.is_empty(): p.wide.resize((int(p.long) + 2) * 2); p.wide.fill(-1.0)
	var i := clampi(roundi(s), 0, int(p.long) + 1); var k := i * 2 + side
	if p.wide[k] < 0.0:
		var w := _point(p, i); var u := (_point(p, i + 1.0) - _point(p, i - 1.0)).normalized(); var x := Vector2(-u.y, u.x) * (1.0 if side else -1.0); var f := 0.0; var step := 0.6
		while f < 9.0 and step > 0.1:
			var q := w + x * (f + step)
			if city.edge(q.x, q.y) > -0.12 or city.divider(q.x, q.y) < 0.15: step /= 2 # not so far: look closer
			else: f += step
		p.wide[k] = f
	return p.wide[k]

## How far to the left and to the right until it would touch somebody right beside it?
func _beside(c: Car, l: Array, spare: float) -> Vector2:
	var cur := c.off(); var lo := -99.0; var hi := 99.0
	for q: Array in l:
		if q[0] >= 0.3: continue
		if q[1] > cur: hi = minf(hi, q[1] - q[2] - c.half - spare)
		else: lo = maxf(lo, q[1] + q[2] + c.half + spare)
	return Vector2(minf(lo, cur), maxf(hi, cur))

## Where is the most room? Gives back the free metres there, and lets it steer to it.
func _gap(c: Car, l: Array, room: float, spare: float) -> float:
	var cur := c.off(); var stop := false
	if c.run >= 0 and c.path.lane >= 0: for h: Array in buses.here.get(c.path.lane, []): if h[0] != c.done and float(h[0]) in buses.runs[c.run].stops and h[1] - c.s > -3.0 and h[1] - c.s < 30.0: stop = true
	var home := _open(l, c.lat, c.half, spare)
	if stop or (room > 16.0 and home[0] > 16.0): var b := _beside(c, l, spare); c.side = clampf(0.0, b.x - c.lat, b.y - c.lat); return room # a free road: back to the lane. And a bus goes to the kerb at its stop
	var m := _limits(c, l, spare); var best := cur; var most := -INF; var free := room; var x := m.x
	while x <= m.y + 0.01:
		var o := _open(l, x, c.half, spare); var g: float = minf(o[0] + o[1] * 2.0, 22.0) - absf(x - cur) * 1.6 - absf(x - c.lat) * 0.5
		if g > most: most = g; best = x; free = o[0]
		x += 0.35
	var stay := minf(room + (0.0 if c.v.speed < 1.0 else c.v.speed), 22.0) - absf(cur - c.lat) * 0.5
	if most < stay + 1.2: c.side = clampf(c.side, m.x - c.lat, m.y - c.lat); return room
	if absf(best - c.lat - c.side) > 0.3: squeezed += 1
	c.side = best - c.lat; return free

const BEFORE := 2.0 ## metres before the crossing: there is the stop line (IRC:35-2015, 6.1: 2 to 3 m)
## Driving Regulations 2017, 39: stop for people on a crossing, before the line, and never stand on it. How fast may it still go? room, lead: to whoever drives in front, and how fast that one is.
func _crossing(c: Car, room: float, lead: float) -> float:
	var w := INF; var next: Path = c.link if c.path.lane >= 0 else lanes[c.next]
	for part: Array in [[c.path, -c.s], [next, c.path.long - c.s]]:
		for q: Array in _over(part[0]):
			var wide: float = city.zebra[q[1]][4] / 2; var d: float = q[0] + part[1] - c.long / 2 - wide - BEFORE - 0.2
			if d < -1.0 or d > 35.0: continue
			if _walked(q): w = minf(w, _stop(d)); c.why = "people"; crowd.given[q[1]] = _t if c.v.speed < 0.5 else crowd.given.get(q[1], -99.0)
			elif lead < 1.0 and c.stuck < PATIENCE[c.group] and room < d + BEFORE + wide * 2 + c.long + 1.0: w = minf(w, _stop(d)); c.why = "keeps the crossing free"
	return w

func _some(x: float) -> int: return int(x) + int(_r.randf() < x - int(x)) # 2.3 people are two, and in three of ten cases three
## A bus at its stops: how fast may it still go?
func _halt(c: Car, dt: float) -> float:
	for h: Array in buses.here.get(c.path.lane, []):
		var z: int = h[0]
		if z == c.done or not float(z) in buses.runs[c.run].stops: continue
		var d: float = h[1] - c.s - c.long / 2
		if d < -3.0: continue
		if c.dwell > 0:
			c.dwell -= dt
			if c.dwell <= 0: c.dwell = 0.0; c.done = z; c.v.aboard(c.v.on_board() + c.gets_on); c.gets_on = 0; return INF
			return 0.0
		var second: bool = d < 28.0 and c.v.speed < 0.3 and _on[c.path.lane].any(func(o: Car) -> bool: return o.dwell > 0 and o.s > c.s and o.s - c.s < (o.long + c.long) / 2 + 4.0) # right behind one that stands there: people get on and off here too
		if (d < 0.9 and c.v.speed < 0.4) or second:
			var q := buses.change(z, now, kind); c.dwell = q[2]; halts += 1
			var off := mini(_some(q[1]), c.v.on_board()); c.gets_on = _some(q[0]); c.v.aboard(c.v.on_board() - off) # those who get on are seen inside when it drives off
			if crowd: crowd.bus(z, c, c.gets_on, off)
			return 0.0
		return maxf(_stop(d - 0.3), 0.6 if d > 0.5 else 0.0)
	return INF

func _in_front(c: Car, side: float) -> Array: # [metres to it, what, how fast it is]
	var best := [INF, null, 0.0]
	if not (c.near or c.state != DRIVE or _things.size() < 60) and _things.is_empty(): return best
	var t := c.v.global_transform; var o := t.origin; var z := -t.basis.z; var x := t.basis.x; var reach := 7.0 + c.v.speed * c.v.speed / 3.5 + c.long / 2
	for h: Array in _things:
		var d: Vector3 = h[0] - o
		if d.length_squared() > (reach + 7) * (reach + 7) or absf(d.y) > 4 or h[3] == c.v: continue
		var pts := [d]
		if h[3] is Vehicle: var e: Vector3 = h[3].global_basis.z * maxf(0.0, h[3].half().z - h[1]); pts = [d - e, d, d + e]
		for p: Vector3 in pts:
			var a := p.dot(z); var q := p.dot(x)
			if a <= 0 or a > reach: continue
			var way := _along(c, a); var m := Vector2(o.x, o.z) + Vector2(p.x, p.z) - way; var dir := Vector2(z.x, z.z)
			q = m.dot(Vector2(-dir.y, dir.x)) - side - c.lat if a > c.long / 2 + 1 else q - (side - c.aside)
			var soft := 0.2 if not h[3] is Person else 0.75 if h[1] > 0.3 else 0.12
			if absf(q) < c.half + h[1] + soft: var g: float = a - c.long / 2 - h[1]; if g < best[0]: best = [g, h[3], h[2]]
	return best

func _no(c: Car, because: String) -> bool: c.asked = _t; _why[c] = because; return false
var _why := {} ## for the checks: why somebody waits at the line

## The lanes that come towards this one, in a street for one: as far as there is no place to pass, over several pieces of street.
func _against(lane: int) -> Array:
	if not _towards.has(lane):
		var out := []; var at := lane; var far := 0.0
		while true:
			for i: int in _other[int(info[at][6])]: if info[i][0] != info[at][0]: out.append(i)
			far += lanes[at].long; var on := []
			for q: Array in info[at][7]: if int(info[int(q[0])][6]) != int(info[at][6]) and int(q[1]) == 0 and _others(int(q[0])) < 2.2: on.append(int(q[0])) # straight on, past the side streets
			if on.size() != 1 or far > 300.0 or out.has(on[0]) or lanes[on[0]] == lanes[lane]: break
			at = on[0]
		_towards[lane] = out
	return _towards[lane]
var _towards := {}
func _narrow(c: Car) -> bool: return _others(c.path.lane) < 2.2 if c.path.lane >= 0 else c.path.from >= 0 and _others(c.path.from) < 2.2 and _others(c.next) < 2.2
## At the other end of a street for one somebody has waited longer.
func _their_turn(c: Car) -> bool:
	if _others(c.next) >= 2.2 or _others(c.path.lane) < 2.2: return false
	var l := _against(c.next)
	for o in cars: if o.since > 12 and o.since > c.since and _t - o.asked < 0.6 and _why.get(o, "") == "somebody comes out of the narrow street" and o.next in l: return true
	return false

## A street for one: is somebody in it, or just driving in at the other end, whom this one could not pass there?
func _comes_out(lane: int, half: float, group: String) -> bool:
	var wide := _others(lane)
	if wide >= 2.2: return false
	wide += 0.35 if group == "two" else 0.0 # two-wheelers keep to the edge there
	for i: int in _against(lane):
		for o in cars: if (o.path.lane == i or (o.next == i and (o.path.lane < 0 or o.go))) and o.state == DRIVE and o.half + half + 0.15 > wide + (0.35 if o.group == "two" else 0.0): return true
	return false

## May it cross? Only if nobody crosses its way, nobody more important comes, and there is room behind the junction.
func _free(c: Car, d: float) -> bool:
	var j := int(info[c.path.lane][1]); var red := signals.red(c.path.lane)
	if red: # Driving Regulations 2017, 12: on red one may turn left, after giving way
		if c.since > 8 and c.link.turn == 2: c.missed = true
		c.since = 0.0
		if c.link.turn != 1 or c.v.speed > 3.0: return _no(c, "red")
		for o in cars: if o != c and o.path.lane >= 0 and int(info[o.path.lane][1]) == j and not signals.red(o.path.lane) and o.path.long - o.s < 8 + o.v.speed * 3.0 and _cross(o.link, c.link): return _no(c, "red")
	if c.since < 20: for part: Path in [c.link, lanes[c.next]]: for q: Array in _over(part): if (part == c.link or q[0] < 12) and _walked(q): crowd.given[q[1]] = _t; return _no(c, "people cross")
	if c.force: return true
	if c.since < 60 and _comes_out(c.next, c.half, c.group): return _no(c, "somebody comes out of the narrow street")
	if c.since < 60 and _their_turn(c): return _no(c, "the other side of the narrow street goes first")
	var ring: bool = info[c.path.lane][10] > 0; var rank := int(info[c.path.lane][2]); var room := lanes[c.next].long; var busy := c.long + 1.5
	for o: Car in _on[c.next]: if not c.beside(o): room = minf(room, o.s - o.long / 2 + (3.0 if o.v.speed > 3 else 0.0))
	for o: Car in _in.get(j, []):
		if o == c: continue
		if o.next == c.next and not c.beside(o): busy += o.long + 1.8
		if o.link != c.link and _cross(o.link, c.link) and not (o.path == o.link and o.s - o.long / 2 > _clear_after(o.link, c.link) + 0.3) and not (c.since > PATIENCE[c.group] and o.v.speed < 0.6): c.held = o; return _no(c, "%s crosses, stuck %d, %s" % [o.v.id, o.stuck, o.why])
	if room < busy and c.since < PATIENCE[c.group] and not (_on[c.next].is_empty() and busy < c.long + 2): return _no(c, "no room behind it") # then drives in all the same, as far as it gets
	if lanes[c.next].long < c.long + 1 and c.since < PATIENCE[c.group] * 2: # a short piece between two junctions: only if one can leave it again
		for o: Car in _in.get(int(info[c.next][1]), []): if o != c and o.path.lane != c.next: return _no(c, "next junction")
	for o in cars: # who is on the way to the same junction and has the right to go first
		if o == c or o.state != DRIVE or o.go or o.path.lane < 0 or int(info[o.path.lane][1]) != j or signals.red(o.path.lane) or not _cross(o.link, c.link): continue
		var od := o.path.long - o.s - o.long / 2; var r := int(info[o.path.lane][2])
		if signals.by_day and signals._arm.has(c.path.lane) and signals._arm.has(o.path.lane): # both have green: whoever turns right lets those pass who come towards it
			if o.missed and not c.missed and od < 4 and signals.age(c.path.lane) < 5.0: return _no(c, "whoever missed the last green goes first")
			if c.link.turn != 2 or o.link.turn == 2 or c.missed or c.since > 14: continue
			if od < 4 + o.v.speed * 2.2 and o.since < 3: return _no(c, "turns right, lets those pass who come towards it")
			continue
		var turning: bool = info[o.path.lane][10] > 0
		if turning and not ring and od < 4 + o.v.speed * 2.2 and c.since < 12: return _no(c, "roundabout") # 10: whoever is in the roundabout goes first
		if ring and not turning: continue
		if r < rank and od < 4 + o.v.speed * 2.2 and c.since < 9 and o.since < 1.0: return _no(c, "main street") # 15: the bigger road goes first
		if r == rank and od < 3 + o.v.speed * 1.6 and c.since < 5 and o.since < 1.0: # 9 and 15: roads alike, whoever comes from the right goes first
			var mine := c.path.p[-1] - c.path.p[-2]; var his := o.path.p[-1] - o.path.p[-2]; if mine.normalized().cross(his.normalized()) < -0.5: return _no(c, "from the right")
		if _t - o.asked > 0.6: continue # it stands behind somebody and could not drive anyway
		if o.since > 8 and o.since > c.since + 0.5 and not _why.get(o, "") in ["no room behind it", "next junction"]: c.held = o; return _no(c, "has waited longer")
		if r <= rank and o.since > c.since + 0.5 and od < 3 and o.since < 12 and o.since < c.since + 12: return _no(c, "was here first")
	return true

## Is it safe to step onto the road here?
## gap: seconds until the next vehicle is there. People in India start at about 6.2; when they have waited, as soon as a driver can still stop, who must do so (Driving Regulations 2017, 39)
func clear(a: Vector3, b: Vector3, gap := 6.2) -> bool:
	for c in cars:
		if c.state != DRIVE: continue
		var d := (a + b) / 2 - c.v.global_position; var f := d.dot(-c.v.global_basis.z)
		if f > 0 and f < c.long / 2 + 2 + c.v.speed * gap and c.v.speed > 0.8 and absf(d.dot(c.v.global_basis.x)) < 9: return false
	return true
