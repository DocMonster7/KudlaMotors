extends SceneTree
## Lets the traffic and the people run by themselves at one place and counts jams, crashes and falls.
## godot --headless --fixed-fps 60 --path . --script res://tests/check_traffic.gd -- --at=-290,690 [minutes]
var bad := 0
func _initialize() -> void: _run.call_deferred()
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)
func _run() -> void:
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m)
	var a := OS.get_cmdline_user_args(); var mins := float(a[-1]) if a[-1].is_valid_float() else 2.0
	for i in 60: await process_frame
	var me: Player = m.player; var w: Array = m.crowd._near(Vector2(me._base.origin.x, me._base.origin.z)); var q: Vector2 = m.crowd._lines[w[0]][w[1]] # on the footpath, not in the way
	me.put(m.city.on_ground(q.x, q.y) + Vector3(0, 0.15, 0))
	var t: Traffic = m.traffic; var most := 0.0; var worst := {}; var hits := {}; var sum := 0.0; var n := 0; var why := {}; var fell := 0; var few := 99; var still := 0
	for s in int(mins * 60 * 2):
		for i in 30: await process_frame
		few = mini(few, t.cars.size())
		for c in t.cars:
			sum += c.v.speed; n += 1; still += int(c.v.speed < 0.3)
			if c.stuck > worst.get(c, 0.0): worst[c] = c.stuck; why[c] = "%s %s lane %d at %.0f of %.0f, %s" % [c.v.id, t.street(c.path.lane) if c.path.lane >= 0 else "junction", c.path.lane, c.s, c.path.long, c.why + ": " + t._why.get(c, "")]
			for o in t.cars: if o != c and o.v.get_instance_id() > c.v.get_instance_id() and c.state == Traffic.DRIVE and o.state == Traffic.DRIVE and c.v.touches(o.v, -0.25): var k := "%s in %s" % [c.v.id, o.v.id]; hits[[c, o]] = "%s (%s / %s) %.0f %.0f" % [k, c.path.lane, o.path.lane, c.v.global_position.x, c.v.global_position.z]
	for c in worst: most = maxf(most, worst[c])
	var who := ""
	for p: Person in get_nodes_in_group("people"):
		if p != m.player: fell += p.falls
		if p.falls: who += " %d at %.0f %.0f" % [p.falls, p.where().x, p.where().z]
	var long := worst.keys().filter(func(c: Traffic.Car) -> bool: return worst[c] > 120); # IRC:93-1985, 22.2: 120 s is the longest delay drivers accept
	var name_ := a[0] if a else "start"
	print("Traffic at ", name_)
	ok(few > 0.6 * t.goal, "at least %d vehicles on the road, %d belong there on %s" % [few, t.goal, m.day.date(t.flow) if m.day else "this day"])
	var full := 0.0; var here := Vector2(me._base.origin.x, me._base.origin.z) # near lights that get more than they can let through a queue is right: then it only has to keep moving
	for s: Dictionary in t.signals.all: if s.works and s.arms[0].end.distance_to(here) < 150: full = maxf(full, t.signals.load_of(s))
	if full > 0.9: print("       the lights here get %.0f %% of what they can let through" % (full * 100.0))
	ok(sum / n > (3.0 if full < 0.9 else 1.1), "average %.0f km/h, %.0f %% of the time standing" % [sum / n * 3.6, 100.0 * still / n])
	ok(t.passed > mins * t.goal * 0.5, "%d junctions crossed" % t.passed)
	ok(long.is_empty(), "longest wait %.0f s" % most)
	for c in long.slice(0, 5): print("       ", why[c])
	ok(hits.size() <= mins, "%d times two vehicles touched" % hits.size())
	for h in hits.values().slice(0, 14): print("       ", h)
	var off := {} # tyres that are not where they belong
	for c in t.cars: for wh in c.v.wheels: if wh.hub.position.distance_to(wh.at) > 0.3 or not wh.hub.is_visible_in_tree(): off[c.v.id] = off.get(c.v.id, 0) + 1
	ok(off.is_empty(), "all tyres in their place" if off.is_empty() else "tyres out of place: %s" % off)
	ok(fell <= mins / 2, "%d people were knocked over, %d crossed a street%s" % [fell, m.crowd.crossed, who.left(200)])
	print("TRAFFIC failed ", bad)
	quit(bad)
