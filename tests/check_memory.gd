extends SceneTree
## Is the city as it was, when one stops and goes on? And does a broken file, or one from another map, never stop the game?   -- --memory=user://check-city.cfg --people=30
var bad := 0
var m: Node
var file := "user://check-city.cfg"
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)
func wait(s: float) -> void: for i in int(s * 60): await process_frame
func begin() -> void:
	if m: m.free()
	m = load("res://main.tscn").instantiate(); root.add_child(m)
func clear() -> void: for e: String in ["", ".new", ".bad", ".before"]: if FileAccess.file_exists(file + e): DirAccess.remove_absolute(file + e)
func _initialize() -> void: _run.call_deferred()
## What one would see and count: day, roads, vehicles, people, lights, the player.
func look() -> Dictionary:
	var t: Traffic = m.traffic; var own := []
	for v: Vehicle in get_nodes_in_group("vehicles"): if not v.towed and not t.of(v): own.append([v.id, v.line, v.global_transform.origin, v.global_basis.z])
	return { "date": m.day.date(t.flow), "hour": m.day.sky.current_time, "flow_hour": t.flow.hour, "n": t.flow.n.duplicate(), "wait": t.flow._wait.duplicate(), "own": own, "in": m.me.line if m.me else -1, "player": m.me.global_position if m.me else m.player._base.origin, "gone": m.city.gone.size(),
		"cars": t.cars.map(func(c: Traffic.Car) -> Array: return [c.v.id, c.v.line, c.v.global_position, c.next, c.state == Traffic.LOOSE, c.run]), "people": m.crowd.keep(), "lights": t.signals.keep() }
func button(say: String) -> Button:
	for b: Button in m.menu.find_children("*", "Button", true, false): if b.text.begins_with(say) and not b.is_queued_for_deletion(): return b
	return null
func far(a: Array, b: Array, k: int) -> float: # the longest way between the same ones in both lists
	var d := 0.0
	for i in mini(a.size(), b.size()): d = maxf(d, a[i][k].distance_to(b[i][k]) if a[i][0] == b[i][0] and a[i][1] == b[i][1] else INF)
	return d if a.size() <= b.size() else INF
func same(a: Dictionary, b: Dictionary, when: String) -> void:
	ok(a.date == b.date and absf(a.hour - b.hour) < 0.001, "%s: %s, %.2f h, as before (%s, %.2f h)" % [when, b.date, b.hour, a.date, a.hour])
	var off := 0.0; for i in a.n.size(): off = maxf(off, maxf(absf(a.n[i] - b.n[i]), absf(a.wait[i] - b.wait[i])))
	ok(off < 0.001 and absf(a.flow_hour - b.flow_hour) < 0.0001, "%s: the traffic of all %d roads, most difference %.4f vehicles" % [when, a.n.size(), off])
	ok(a.own.size() == b.own.size() and far(a.own, b.own, 2) < 0.05 and far(a.own, b.own, 3) < 0.05, "%s: %d vehicles of the player where they stood, with their numbers; farthest %.3f m" % [when, b.own.size(), far(a.own, b.own, 2)])
	ok(a.gone == b.gone, "%s: %d parking places kept empty" % [when, b.gone])
	for i in mini(a.cars.size(), b.cars.size()): if a.cars[i][2].distance_to(b.cars[i][2]) > 0.5 or a.cars[i].slice(3) != b.cars[i].slice(3): print("       MOVED ", a.cars[i], " -> ", b.cars[i])
	ok(far(a.cars, b.cars, 2) < 0.6 and range(a.cars.size()).all(func(i: int) -> bool: return a.cars[i].slice(3) == b.cars[i].slice(3)), "%s: %d vehicles in the traffic, each at its place, with its number and its way; farthest %.3f m" % [when, a.cars.size(), far(a.cars, b.cars, 2)])
	ok(a.people.size() > 0 and a.people.size() <= b.people.size(), "%s: %d people were here, %d now" % [when, a.people.size(), b.people.size()])
	var lost: Array = a.people.filter(func(p: Array) -> bool: return not b.people.any(func(q: Array) -> bool: return q[0] == p[0] and q[1] == p[1] and q[3] == p[3] and (p[3] >= 0 or Vector2(q[2].x - p[2].x, q[2].z - p[2].z).length() < 0.05)))
	ok(lost.is_empty(), "%s: people who are somebody else or elsewhere: %d" % [when, lost.size()])
	ok(str(a.lights) == str(b.lights), "%s: the traffic lights" % when)
	ok(a["in"] == b["in"] and a.player.distance_to(b.player) < 0.1, "%s: the player, %s" % [when, "at the wheel of the same vehicle" if b["in"] >= 0 else "on foot, %.2f m away" % a.player.distance_to(b.player)])

func _run() -> void:
	print("Memory"); clear(); await begin(); ok(m.memory.old.is_empty() and m.memory.file == file, "no city yet: it begins on the first day, %s" % m.day.date(m.traffic.flow))
	await wait(2); m.day.on_hour(28); await wait(6) # the next day, at 13
	# drives somewhere, leaves the car there, takes a parked one, knocks one of the traffic
	m.take("car"); await wait(0.2); var c: Vehicle = m.me; var i := 0; var most := 0.0
	for k: int in m.traffic.lanes.size(): # where most buses come
		if m.traffic.lanes[k].long < 60 or not m.traffic.buses.on.has(k): continue
		var x := 0.0; for w: Array in m.traffic.buses.wanted(k, 60.0, m.traffic.now, m.traffic.kind): x += w[2]
		if x > most: most = x; i = k
	var p: Traffic.Path = m.traffic.lanes[i]; var q: Vector2 = m.traffic._point(p, p.long / 2)
	m.city.fetch(Vector3(q.x, 0, q.y)); c.put(Transform3D(Basis(), m.city.on_ground(q.x, q.y) + Vector3(0, 0.3, 0))); await wait(3); m.get_out(); await wait(0.3); ok(m.me == null, "got out at another place")
	var taken := false
	for sq: Vector2i in m.city._parked: for z: Array in m.city._parked[sq][2]: if not taken and z[2].origin.distance_to(c.global_position) < 200: m.player.put(z[2].origin + z[2].basis.x * (Vehicle.still(z[0])[1].x + 0.5)); m._take_parked(); taken = m.me != null
	ok(taken, "took a parked vehicle"); await wait(25)
	for o: Traffic.Car in m.traffic.cars: if o.state == Traffic.DRIVE and o.v.global_position.distance_to(m.me.global_position) < 80 and o.fresh <= 0: m.traffic._knock(o); break
	await wait(1); m.memory.save(false); var ms: float = m.memory.ms; m.memory._written(); var a := look(); ok(a.cars.size() > 5, "%d vehicles in the traffic, %d people, %d buses" % [a.cars.size(), a.people.size(), a.cars.filter(func(x: Array) -> bool: return x[5] >= 0).size()])
	ok(ms < 8, "the game stood still for %.1f ms, the file is %d kB" % [ms, FileAccess.get_file_as_bytes(file).size() / 1024])
	var folk := func() -> Array: var l: Array = m.crowd._own.values().map(func(o: Array) -> int: return o[0]) + m.traffic.cars.map(func(c: Traffic.Car) -> int: return c.folk_).filter(func(p: int) -> bool: return p >= 0); l.sort(); return l
	var f0: Array = folk.call(); await begin(); var f1: Array = folk.call(); ok(f0.size() > 0 and f0.all(func(p: int) -> bool: return p in f1), "%d inhabitants were on their way here, all of them still are" % f0.size()); same(a, look(), "at the wheel"); var k0: int = m.traffic.knocked
	var lines := {}; var twice := 0; for v: Vehicle in get_nodes_in_group("vehicles"): if v.line >= 0: twice += int(lines.has(v.line)); lines[v.line] = true
	for sq: Vector2i in m.city._parked: for z: Array in m.city._parked[sq][2]: twice += int(lines.has(z[5])); lines[z[5]] = true
	ok(twice == 0, "numbers that are there twice: %d of %d" % [twice, lines.size()])
	var h: float = m.traffic.flow.hour; var s0: int = m.traffic.passed; await wait(8); ok(m.traffic.flow.hour > h and m.traffic.knocked == k0, "it goes on: %.0f s in the city later, nobody was knocked, %d junctions crossed" % [(m.traffic.flow.hour - h) * 3600, m.traffic.passed - s0])
	var stands: Vector3 = m.me.global_position; ok(absf(stands.y - m.city.height(stands.x, stands.z)) < 0.6 and m.me.global_basis.y.y > 0.9, "the vehicle stands on the road")
	m.get_out(); await wait(1); m.memory.save(); a = look(); await begin(); same(a, look(), "on foot")
	# files that are no good
	var text := FileAccess.get_file_as_string(file); var put := func(s: String) -> void: clear(); var f := FileAccess.open(file, FileAccess.WRITE); f.store_string(s); f.close()
	for z: Array in [["cut off", text.left(text.length() / 2)], ["empty", ""], ["not a city at all", "hello [ = { 3"], ["of a newer game", text.replace("form=1", "form=99")], ["with a day that does not exist", text.replace("date=\"2025-", "date=\"x")]]:
		put.call(z[1]); await begin(); await wait(0.5); ok(m.memory.old.is_empty() and m.day.date(m.traffic.flow).begins_with("Tuesday 4 March") and FileAccess.file_exists(file + ".bad"), "a file %s: a new city, and the file is put aside" % z[0])
	put.call(text.left(text.length() / 2)); var f := FileAccess.open(file + ".new", FileAccess.WRITE); f.store_string(text); f.close(); await begin(); ok(not m.memory.old.is_empty(), "stopped while it was written: the other file is used")
	put.call(text.replace("map=\"", "map=\"other")); await begin(); await wait(1); var b := look(); ok(b.date == a.date and b.own.size() == a.own.size() and b.player.distance_to(a.player) < 1.0 and b.cars.size() > 0, "a file from another map: day, player and %d vehicles are taken over, the traffic is new" % b.own.size())
	# the start screen, and the window that is closed
	put.call(text); await begin(); current_scene = m; m.run(false); m.menu.open("start"); await wait(0.2); ok(button("Go on: 5 March, 13:") != null, "the start screen says where one goes on: %s" % (button("Go on").text if button("Go on") else "nothing"))
	m.day.on_hour(3); await wait(0.5); m.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST); ok(Memory._read(file).hour >= 16.0, "closing the window keeps the city")
	var b0 := button("Begin a new city"); b0.pressed.emit(); await wait(0.2); ok(m.memory.file == file and b0.text.begins_with("Really?"), "a new city: asks once more"); b0.pressed.emit(); await wait(2); m = current_scene
	ok(m.memory.old.is_empty() and m.running and m.day.date(m.traffic.flow).begins_with("Tuesday 4 March") and FileAccess.file_exists(file + ".before"), "a new city begins on the first day, the old file is put aside")
	m.day.on_hour(2); await wait(0.5); m.restart(); await wait(2); m = current_scene; ok(not m.memory.old.is_empty() and m.day.sky.current_time >= 11.0, "to the start screen and back: the city goes on at %s" % m.day.clock())
	# saved while one follows somebody at the other end of the city
	m.free(); m = null; await begin(); if m.me: m.get_out()
	await wait(0.3); var mine: Vector3 = m.player._base.origin; var other := -1
	for n: int in m.folk.size: if Vector2(mine.x, mine.z).distance_to(m.folk.spot(m.folk.home[n])) > 900 and not m.folk.trips.has(n): other = n; break
	ok(m.follow.start(other) and m.player.where().distance_to(mine) > 500, "follows somebody far away"); m.memory.save(); await begin()
	ok(m.player._base.origin.distance_to(mine) < 0.5 and not m.player.away and m.traffic.cars.size() > 0, "saved meanwhile: the player stands where they stood, %d vehicles around" % m.traffic.cars.size())
	m.free(); m = null; clear(); print("failed ", bad); quit(bad)
