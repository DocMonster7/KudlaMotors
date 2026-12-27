class_name Follow
extends Node
## Goes with one inhabitant through the day (key P): out of the door, on foot, by bus, on their two-wheeler, in a car or an auto, to work and home again.
## The player steps aside for it and is put back afterwards; traffic, people and streets gather round the one who is followed.
## A day of the game is 48 minutes, but who walks takes as long as walking takes. So while they are on the way the clock goes as fast as a real one, and while they stay somewhere it goes as fast as always.
enum { STAYS, WALKS, WAITS, BOARDS, RIDES, DRIVES }
const PATIENCE := 40.0 ## seconds at a stop; then the next bus of the line comes, whatever the timetable says
var main: Node
var folk: Inhabitants
var who := -1 ## nobody
var stage := STAYS
var trip: Inhabitants.Trip
var with := -1 ## who takes them along on this trip; else it is who themselves
var body: Person
var car: Traffic.Car
var done := [] ## [minute, what happened], for the checks and the diary
var ended := 0 ## trips made to the end
var last := "" ## what became of the one before
var _leg := 0
var _wait := 0.0
var _here := Vector3.ZERO
var _from := Transform3D.IDENTITY ## where the player was
var _day := 0; var _plan: PackedInt32Array; var _k := 0 ## which day, what they do on it, which trip comes next

func _init(m: Node, f: Inhabitants) -> void: main = m; folk = f; process_physics_priority = 5 # after the people have walked

## Somebody the player sees, else somebody who soon leaves home.
func anybody() -> int:
	var at: Vector3 = main.player.where(); var best := -1; var near := 60.0
	for b: Person in main.crowd._own: var d := b.where().distance_to(at); if d < near and main.crowd._own[b][0] != who: near = d; best = main.crowd._own[b][0]
	for c: Traffic.Car in main.traffic.cars: if c.folk_ >= 0 and c.folk_ != who: var d := c.v.global_position.distance_to(at); if d < near: near = d; best = c.folk_
	if best >= 0 and who < 0: return best
	var m := int(folk.now)
	for go in 4000: var p := randi() % folk.size; if not folk.trips.has(p) and folk.role[p] in [1, 2, 4, 5, 6, 7] and folk.how[p] != 0: var n := folk.next(p, m); if n - m < 90: return p
	for go in 1000: var p := randi() % folk.size; if folk.role[p] < Inhabitants.GONE: return p
	return 0

## The date went back to before they came, or before the one came who takes them along: somebody else.
func still_here() -> void:
	if who >= folk.size or who >= 0 and trip and with >= folk.size: if not start(anybody()): stop()
func start(p: int) -> bool:
	if not main.city or not main.day or main.builder.on: return false
	folk.wait(); if main.me: main.get_out(); if main.me: return false # drives: stop first
	var old := who >= 0; if old: _let_go()
	else: _from = main.player._base
	who = p; done.clear(); folk.draw(p); var pl: Player = main.player; pl.away = true; pl.hide(); pl._v = Vector3.ZERO
	var m := int(folk.now); _day = floori((m - Inhabitants.DAWN) / 1440.0); _plan = folk.plan(p, _day); _k = 0; while _k < _plan.size() and _plan[_k] + _plan[_k + 3] <= m: _k += 4
	trip = null; stage = STAYS; var stay: int = folk.at[p] if not folk.trips.has(p) else folk.trips[p].a
	if _k < _plan.size() and _plan[_k] <= m: # on the way already
		trip = _trip(stay); var q := folk.leg(p, trip); _leg = q[0]; var g: Array = trip.legs[_leg]; var seen := _take_over()
		if seen: _jump(_here)
		elif g[0] == Inhabitants.FOOT:
			var rest: float = g[1] * q[1]; var w: Array = g[2].duplicate(true); while w.size() > 1 and rest > absf(w[0][2] - w[0][1]): rest -= absf(w[0][2] - w[0][1]); w.pop_front()
			w[0][1] = move_toward(w[0][1], w[0][2], rest); var o: Vector2 = folk.side(w[0][0], w[0][1])[0]; _jump(main.city.on_ground(o.x, o.y)); _walks(w)
		elif g[0] == Inhabitants.BUS: _to_bus(true)
		else:
			var i := clampi(int(g[2].size() * q[1]), 0, g[2].size() - 1); var s0: float = g[3] if i == 0 else main.traffic.lanes[g[2][i]].long * 0.4; if i == g[2].size() - 1: s0 = minf(s0, maxf(g[4] - 5.0, 3.0))
			var o: Vector2 = main.traffic._point(main.traffic.lanes[g[2][i]], s0); _jump(main.city.on_ground(o.x, o.y)); _drives(g[2].slice(i), s0, false)
	else: var q := _door(stay, 0); _jump(q); _note("is %s" % _at(stay))
	return true

## Somebody who is drawn already goes on from where they are.
func _take_over() -> bool:
	for b: Person in main.crowd._own: if main.crowd._own[b][0] == with:
		var o: Array = main.crowd._own[b]; var w: Array = o[1].slice(mini(o[2], o[1].size() - 1)); var at := b._base; w[0] = w[0].duplicate(); w[0][1] = _along(w[0][0], at.origin); main.crowd._gone(b); folk.draw(with); _here = at.origin; _walks(w, at); return true
	for c: Traffic.Car in main.traffic.cars: if c.folk_ == with: car = c; c.there = _arrived; stage = DRIVES; _here = c.v.global_position; main.cam.who = c.v; return true
	return false
func _along(i: int, p: Vector3) -> float:
	var l: Traffic.Path = main.traffic.lanes[i]; var q := Vector2(p.x, p.z); var best := INF; var s := 0.0
	for k in range(1, l.p.size()): var c := Geometry2D.get_closest_point_to_segment(q, l.p[k - 1], l.p[k]); if c.distance_to(q) < best: best = c.distance_to(q); s = l.at[k - 1] + l.p[k - 1].distance_to(c)
	return s

func stop() -> void:
	if who < 0: return
	_let_go(); who = -1; var pl: Player = main.player; pl.away = false; pl.show(); pl._base = _from; pl.put(_from.origin); main.cam.who = pl; _jump(_from.origin); pl.put(_from.origin); main.cam.jump(); _clock(48.0)
func _let_go() -> void:
	if body: main.crowd._own.erase(body); for z: int in main.crowd.on_zebra: main.crowd.on_zebra[z].erase(body)
	_gone()
	if car: car.there = Callable(); car = null
	main.cam.who = main.player; folk.release(who); if trip and with != who: folk.release(with)
	trip = null; with = who

func _gone() -> void: if body: main.crowd._own.erase(body); main.traffic.forget(body); body.remove_from_group("people"); body.queue_free(); body = null

## Everything that is near is there at once, also after a leap across the city.
func _jump(to: Vector3) -> void:
	var far: bool = to.distance_to(main.city.who.global_position if main.city.who else Vector3.INF) > 90.0 or not main.city.solid_at(to); _place(to, true)
	if not far: main.cam.jump(); return
	if main.menu: main.menu.wipe()
	main.city.fetch(to); main.traffic.fill(); main.crowd.fit(); main.cam.jump()
func _place(to: Vector3, leap := false) -> void:
	_here = to; var pl: Player = main.player; pl._before = pl._base; pl._base.origin = to; if body and stage != RIDES: pl._base.basis = body._base.basis
	pl._body.global_position = to; if leap: pl._before = pl._base; pl._now = Person.pose(pl._base, "stand", 0.0)

func _clock(minutes: float) -> void: if main.day: main.day.sky.minutes_per_day = minutes / Engine.time_scale # the sky looks at the real clock
## Of the vehicle they sit in, in the register.
func line() -> int: return car.v.line if car and stage in [RIDES, DRIVES] and is_instance_valid(car.v) else -1
func _door(place: int, what: int) -> Vector3: var q: Vector2 = folk.side(folk.lane[place], folk.s[place] / 10.0)[what]; return main.city.on_ground(q.x, q.y) # 0 at the kerb, 1 behind the wall
func _at(place: int) -> String: var s := folk.place(who, place); return "at " + s if not s.begins_with("a place") else "outside the city"
func _to(place: int) -> String: var s := folk.place(who, place); return s if s in ["home"] else "to " + s if not s.begins_with("a place") else "out of the city"
func _in(i: int) -> String: return " in " + main.traffic.street(i) if main.traffic.street(i) else ""
func _note(s: String) -> void: done.append([int(folk.now), s])

func _trip(from: int) -> Inhabitants.Trip:
	with = who; if _plan[_k + 2] == Inhabitants.WITH: with = folk.lead(who, _plan[_k]); folk.draw(with)
	var t := Inhabitants.Trip.new(); t.a = from; t.b = _plan[_k + 1]; t.t = _plan[_k]; t.how = _plan[_k + 2] if with == who else folk.evening(with, _day)[2]; t.long = _plan[_k + 3]; folk.legs(who, t); return t

# ---- on the way
func _leaves() -> void:
	trip = _trip(folk.at[who]); _leg = 0; _note("leaves %s, goes %s %s" % [folk.place(who, trip.a), _to(trip.b), _how()]); _next_leg(true)
func _next_leg(first := false) -> void:
	if _leg >= trip.legs.size(): _arrived(); return
	var g: Array = trip.legs[_leg]
	match g[0]:
		Inhabitants.FOOT: _walks(g[2], Transform3D(Basis(), _door(trip.a, 1)) if first else null)
		Inhabitants.BUS: _to_bus()
		_: _drives(g[2], g[3], true)
func _how() -> String: return folk.HOW[trip.how] + (" with " + folk.title(with) if with != who else "")
func _walks(pieces: Array, from: Variant = null) -> void:
	var at: Transform3D = from if from != null else body._base if body else Transform3D(Basis(), _here)
	if not body: var l: Array[Vector3] = [at.origin, at.origin + Vector3.FORWARD]; body = Person.make(l, Inhabitants.LOOKS + with, null, folk.wears(with)); body.set_meta("number", Inhabitants.LOOKS + with); body.set_meta("role", folk.wears(with)); main.crowd.add_child(body); body.ask = main.crowd._next; body.back = main.crowd._back; body.move_to(at.origin + Vector3(0, City.KERB, 0)); body._base.basis = at.basis
	if from != null: _place(body._base.origin, true) # not one picture later
	stage = WALKS; body.show(); main.cam.who = main.player; main.crowd.leads(body, with, pieces, 0, _walked); _family(pieces)
## Those who walk with them: one behind the other, all as fast as the slowest.
func _family(pieces: Array) -> void:
	var k := 0; var l: Array[Person] = [body]
	for q: Array in folk.along(with):
		if q[1] != Inhabitants.FOOT or q[0] == with: continue
		if folk.drawn.has(q[0]): for b: Person in main.crowd._own.keys(): if main.crowd._own[b][0] == q[0]: main.crowd._gone(b); break
		k += 1; var w := pieces.duplicate(true); var a := body._base; var on: float = w[0][1]; w[0][1] = clampf(on - signf(w[0][2] - on) * 0.95 * k, 0.5, main.traffic.lanes[w[0][0]].long - 0.5); var o: Vector2 = folk.side(w[0][0], w[0][1])[0]
		if Vector2(a.origin.x, a.origin.z).distance_to(o) < 0.9 * k: o = Vector2(a.origin.x, a.origin.z) + Vector2(a.basis.z.x, a.basis.z.z) * 0.95 * k
		main.crowd._inhabitant(q[0], w, 0, main.city.on_ground(o.x, o.y)); l.append(main.crowd.all[-1])
	var slow := 9.0; for b in l: slow = minf(slow, b.pace)
	for b in l: b.pace = slow
func _walked() -> void:
	_leg += 1
	if _leg < trip.legs.size(): _next_leg(); return
	_arrived()

func _to_bus(jump := false) -> void:
	var g: Array = trip.legs[_leg]; stage = WAITS; _wait = 0.0
	if g[3] < 0: # comes from outside the city: gets on at the beginning of the line
		if body: body.hide()
		var p: Traffic.Path = main.traffic.lanes[int(main.traffic.buses.runs[g[2]].lanes[0])]; _jump(main.city.on_ground(p.p[0].x, p.p[0].y)); return
	var spots: Array = main.crowd._spots[g[3]]; var z: Array = main.traffic.buses.stops[g[3]]; var o: Vector3 = main.crowd._free_spot(g[3]) if spots else _kerb_at(int(z[0]), z[1])
	if jump: _jump(o); _walks([[int(z[0]), maxf(float(z[1]) - 3.0, 1.0), float(z[1])]], Transform3D(Basis(), o)); main.crowd._own.erase(body); stage = WAITS
	_note("waits for the bus" + _in(int(z[0]))); body.line[1] = o; body._goal = 1; body.waits = false; body.on_road = false; body.ask = _stands
func _kerb_at(i: int, s: float) -> Vector3: var q: Vector2 = folk.side(i, s)[0]; return main.city.on_ground(q.x, q.y)
func _stands(b: Person) -> void:
	if stage == BOARDS: _in_bus(); return
	b.waits = true; b._in_way = true; var z: Array = main.traffic.buses.stops[trip.legs[_leg][3]]; var q: Vector2 = main.traffic._point(main.traffic.lanes[int(z[0])], z[1]); b._turn_to(Vector3(q.x, 0, q.y))
func _fits(c: Traffic.Car) -> bool: # does this bus go there, and has it not been at the stop yet?
	var g: Array = trip.legs[_leg]; if c.run < 0 or c.state != Traffic.DRIVE: return false
	if g[4] < 0 or g[3] < 0: if c.run != g[2]: return false
	var l: Array = main.traffic.buses.runs[c.run].stops; var a := l.find(float(g[3])); return a >= 0 and (g[4] < 0 or l.find(float(g[4])) > a) and c.done != g[3]
func _waits(dt: float) -> void:
	_wait += dt; var g: Array = trip.legs[_leg]; var t: Traffic = main.traffic
	if g[3] < 0: # the bus that brings them into the city
		if _wait > 1.0: car = t.bring(g[2], -1, true); _wait = 0.0; if car: _in_bus()
		return
	for c in t.cars:
		if c.dwell <= 0.0 or not _fits(c) or not _stops_at(c, g[3]): continue
		car = c; stage = BOARDS; _wait = 0.0; body.waits = false; body._in_way = false; body.through = c.v; body.line[1] = _bus_door(c); return
	if _wait > PATIENCE and not t.cars.any(func(c: Traffic.Car) -> bool: return _fits(c) and _before(c, g[3])): if t.bring(g[2], g[3], false, _wait > PATIENCE + 20.0): _wait = 0.0
func _before(c: Traffic.Car, z: int) -> bool: return main.traffic.buses.runs[c.run].lanes.slice(c.leg).any(func(i: float) -> bool: return main.traffic.buses.here.get(int(i), []).any(func(h: Array) -> bool: return h[0] == z))
func _stops_at(c: Traffic.Car, z: int) -> bool: return main.traffic.buses.here.get(c.path.lane, []).any(func(h: Array) -> bool: return h[0] == z and absf(h[1] - c.s) < c.long + 12.0)
func _bus_door(c: Traffic.Car) -> Vector3: var o := c.v.global_transform * Vector3(-c.half - 0.5, 0, -c.v.half().z + 1.1); o.y = main.city.height(o.x, o.z) + City.KERB; return o
func _in_bus() -> void:
	if body: main.crowd._own.erase(body); body.hide(); body.through = null; body.waits = true
	car.v.guest(Inhabitants.LOOKS + who); stage = RIDES; _wait = 0.0; main.cam.who = car.v; main.cam.jump(); _note("gets on the bus" if trip.legs[_leg][3] >= 0 else "sits in the bus that comes into the city")
func _rides(dt: float) -> void:
	_wait += dt; var g: Array = trip.legs[_leg]; var lost: bool = not car in main.traffic.cars; if not lost: _place(car.v.global_position)
	var z: int = g[4]
	if z < 0: # out of the city: to the end of the line
		var l: Array = main.traffic.buses.runs[g[2]].lanes
		if lost or car.run < 0 or car.leg >= l.size() - 1 and car.path.lane >= 0 and car.s > car.path.long - 22.0 or _wait > 1500: car = null; _leg += 1; _next_leg()
		return
	if not lost and car.run >= 0 and _wait < 1500 and not (car.dwell > 0.0 and _stops_at(car, z)): return
	if not lost and car.run >= 0 and _wait < 1500 and car.dwell > 4.0 and car.v.speed > 0.1: return
	var o := _bus_door(car) if not lost and car.dwell > 0.0 else _kerb_at(int(main.traffic.buses.stops[z][0]), main.traffic.buses.stops[z][1]); _note("gets off" + _in(int(main.traffic.buses.stops[z][0])))
	var v: Vehicle = null if lost else car.v; if v: v.guest(-1)
	car = null; if o.distance_to(_here) > 60: _jump(o)
	_place(o, true); if body: body.move_to(o); body.ask = main.crowd._next
	_leg += 1; main.cam.who = main.player; _next_leg(); if body: body.through = v

func _drives(way: PackedInt32Array, s: float, out: bool) -> void:
	stage = DRIVES; car = null; _wait = 0.0; _want = [way, s, out]; if out: _place(_door(trip.a, 0))
var _want := []
func _gets_going(dt: float) -> void:
	_wait += dt; var t: Traffic = main.traffic; var way: PackedInt32Array = _want[0]; var s := clampf(_want[1], 3.0, t.lanes[way[0]].long - 1.0); var from: Variant = null; var g: Array = trip.legs[_leg]
	if _want[2]: var q := folk.side(way[0], s); var a: Vector2 = t._point(t.lanes[way[0]], s); var d: Vector2 = (a - q[1]).normalized(); var e: Vector2 = q[1] - d * 1.5; from = Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y)), main.city.on_ground(e.x, e.y))
	if _wait > 20.0: for o: Traffic.Car in t._on[way[0]].duplicate(): if absf(o.s - s) < 8.0: t._drop(o) # nobody lets them in
	car = t.drives(with, folk.vehicle(with, trip.how), way, s, g[4], from); if not car: return
	car.there = _arrived; _gone()
	_place(car.v.global_position, true); main.cam.who = car.v; main.cam.jump()

func _arrived() -> void:
	if with != who: folk.release(with)
	ended += 1; var to := trip.b; folk.at[who] = to; folk.trips.erase(who); _note("is %s" % _at(to)); car = null; main.cam.who = main.player; stage = STAYS; _k += 4; _enters = 6.0; if not body: _place(_door(to, 0), true); return
	if folk.kind[to] == Inhabitants.GATE: _gone(); return
	body.ask = func(b: Person) -> void: b.waits = true; b.hide() # through the wall, as long as there are no doors
	body.line[1] = _door(to, 1); body._goal = 1; body.waits = false
var _enters := 0.0

## The minute at which they leave the place where they are.
func leaves_at() -> int:
	while _k >= _plan.size(): _day += 1; _plan = folk.plan(who, _day); _k = 0; if _day > int(folk.now) / 1440 + 9: return -1
	return _plan[_k]
## The clock goes on to where they leave.
func skip() -> void:
	if stage != STAYS or who < 0: return
	var m := leaves_at() - 1; if m <= int(folk.now): return
	while (m - folk.now) > 60.0 and floori(m / 1440.0) > floori(folk.now / 1440.0): main.day.on_hour(1); folk.now = main.day.now(main.traffic.flow) * 60.0
	if m > folk.now: main.day.sky.current_time = fposmod(m / 60.0, 24.0)
	if main.menu: main.menu.wipe()

func _physics_process(dt: float) -> void:
	if who < 0 or not folk.ready(): return
	if folk.role[who] >= Inhabitants.GONE: last = "%s has died, %d years old" % [folk.title(who), folk.age(who)] if folk.role[who] == Inhabitants.GONE else folk.title(who) + " has moved away"; start(anybody()); return
	_clock(48.0 if stage == STAYS else 1440.0)
	match stage:
		STAYS:
			if _enters > 0.0:
				_enters -= dt; if _enters <= 0.0: _gone()
				return
			var m := leaves_at(); if m >= 0 and folk.now >= m: _leaves()
		WALKS, WAITS: if body: _place(body._base.origin if body.state == Person.WALK else body.where())
		BOARDS:
			_wait += dt; _place(body._base.origin)
			if not car in main.traffic.cars or car.dwell <= 0.0 or _wait > 25.0: stage = WAITS; car = null; _to_bus()
			else: car.dwell = maxf(car.dwell, 1.5) # the driver has seen them
		RIDES: _rides(dt)
		DRIVES:
			if not car: _gets_going(dt)
			elif car in main.traffic.cars: _place(car.v.global_position)
			else: _arrived() # somebody took it away
	if stage == WAITS: _waits(dt)

# ---- words
func says() -> String:
	var t: Traffic = main.traffic; var s := folk.title(who) + "  " + folk.does(who) + "\n"
	var today := floori((folk.now - Inhabitants.DAWN) / 1440.0)
	match stage:
		STAYS: var m := leaves_at(); s += "Is %s" % _at(folk.at[who]) + (", leaves %sat %s" % ["" if _day == today else "tomorrow " if _day == today + 1 else "in %d days " % (_day - today), Inhabitants.clock(m)] if m >= 0 else "")
		WALKS: s += ("Walks to the bus stop" if _leg + 1 < trip.legs.size() else "Walks") + ", goes " + _to(trip.b)
		WAITS, BOARDS: s += "Waits for the bus, goes " + _to(trip.b)
		RIDES: s += "Rides in the bus, goes " + _to(trip.b)
		DRIVES: s += "Goes %s %s" % [_to(trip.b), _how()]
	var l := PackedStringArray(); for i in range(0, _plan.size(), 4): l.append("%s %s" % [Inhabitants.clock(_plan[i]), _to(_plan[i + 1])])
	return s + ("\nThis day: " if _day == today else "\nThen: ") + (", ".join(l) if l else "stays at home") + "\n%d people live here; this year %d were born, %d died, %d moved in, %d moved out\nNow %d are in restaurants, %d in clubs, %d at the cinema" % [folk.alive, folk.births, folk.deaths, folk.came_in, folk.moved_out, folk.inside[0], folk.inside[1], folk.inside[2]] + ("\n" + last if last else "")
