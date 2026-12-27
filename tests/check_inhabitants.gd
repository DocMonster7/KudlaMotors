extends SceneTree
## The people who live here: are they as many as the census says, does everybody have a way, is a day the same however one gets there, and can one person be followed through a whole day?   -- --people=12 --cars=10 --way=foot (or bus, two, auto) --trip=0 --riding
var bad := 0
var m: Node
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)
func wait(s: float) -> void: for i in int(s * 60): await process_frame
func _initialize() -> void: _run.call_deferred()
func _way(f: Inhabitants, p: int, back: bool) -> Inhabitants.Trip:
	var q := Inhabitants.Trip.new(); q.a = f.work[p] if back else f.home[p]; q.b = f.home[p] if back else f.work[p]; q.how = f.how[p]; return q
func _run() -> void:
	print("Inhabitants"); m = load("res://main.tscn").instantiate(); root.add_child(m); var f: Inhabitants = m.folk; var t: Traffic = m.traffic; var day := t.flow.day_of("2025-03-04")
	var far := {}; var ways := 0; var foot := 0; for p in f.size: if f.role[p] >= Inhabitants.DAY and f.role[p] < Inhabitants.GONE and f.how[p] > 0: ways += 1; far[f.how[p]] = far.get(f.how[p], 0) + 1
	ok(absf(f.alive - 100000) < 1500 and absf(ways / 100000.0 - 0.305) < 0.02, "%d people, %d of them travel to work: census 36.4 %% work, 16 %% of them do not travel" % [f.alive, ways])
	ok(float(far[Inhabitants.BUS] + far[Inhabitants.AUTO]) / ways > 0.3 and far[Inhabitants.FOOT] / float(ways) > 0.15, "to work: on foot %d, by bus %d, on two wheels %d, by car %d, by auto %d" % [far[1], far[2], far[3], far[4], far[5]])
	var none := 0; var wrong := 0; var home := 0; var n := 0
	for p in range(0, f.size, 211): # some of them, their whole day
		var l := f.plan(p, day); var from := f.home[p]; var end := -1
		if l != f.plan(p, day): wrong += 1
		for i in range(0, l.size(), 4):
			var q := Inhabitants.Trip.new(); q.a = from; q.b = l[i + 1]; q.t = l[i]; q.how = l[i + 2]; q.long = l[i + 3]; n += 1; if l[i] < end: wrong += 1
			end = l[i] + l[i + 3]; from = l[i + 1]
			for g: Array in f.legs(p, q):
				if g[0] == Inhabitants.FOOT: none += int(g[2].is_empty())
				elif g[0] != Inhabitants.BUS: var w: PackedInt32Array = g[2]; none += int(w.is_empty() or w[0] != f.lane[q.a] or w[-1] != f.lane[q.b] or not range(w.size() - 1).all(func(k: int) -> bool: return t._turn(w[k], w[k + 1]) >= 0))
		home += int(from == f.home[p])
	ok(none == 0 and wrong == 0, "%d trips, without a way %d, out of order %d" % [n, none, wrong]); ok(home == ceili(f.size / 211.0), "everybody is at home in the end")
	f.start((day * 24 + 7) * 60); f.wait(); f.run_to(day * 24 + 9.0, 1 << 30); var a := f.at.duplicate(); var on := f.trips.keys(); f.start((day * 24 + 9) * 60); f.wait(); on.sort(); var on2 := f.trips.keys(); on2.sort()
	ok(a == f.at and on == on2 and on.size() > 500, "two hours lived through and started two hours later: the same city, %d on the way" % on.size())
	var seen := {}; var ages := [0, 0, 0]; var young := 0; var drivers := 0; var without := 0; var out := 0; var long := 0.0; var now := Papers.today(f)
	for p in f.size:
		var y := f.age(p); if f.role[p] >= Inhabitants.GONE: continue
		ages[0 if y < 18 else 1 if y < 60 else 2] += 1; var l := Papers.licence(f, p, now); var drives: bool = f.own[p] > 0 or f.how[p] in [3, 4]
		if drives: drivers += 1; young += int(y < 18.2); without += int(l.is_empty()); out += int(not l.is_empty() and l.till < now)
		if l: if seen.has(l.number) or not l.number.contains(" O") or l.given - Papers.born(f, p) < 18.0 * Papers.YEAR or l.till <= l.given: long += 1.0
		if l: seen[l.number] = true
	ok(ages[0] > 15000 and ages[2] > 5000 and young == 0, "%d children, %d adults, %d over 60; %d drivers, too young %d" % [ages[0], ages[1], ages[2], drivers, young])
	ok(without > 0 and without < drivers * 0.06 and out < drivers * 0.08 and long == 0.0, "drivers without a licence %d, run out %d; numbers twice, or given too early: %d" % [without, out, long])
	Register.take("car"); var odd := 0; for i in Register.rows.size(): var v := Papers.vehicle(f, i, "x", now); odd += int(v.from >= Papers.FIRST or v.till <= v.from or not (v.number.contains("I") or v.number.contains("O")))
	ok(odd == 0, "papers of %d vehicles, wrong ones %d" % [Register.rows.size(), odd])
	# one person, a whole day
	m.traffic.sound = false; var ids := { "foot": -1, "bus": -1, "two": -1, "auto": -1 }; var by := { "foot": 1, "bus": 2, "two": 3, "auto": 5 }; var only: String = m.args.get("way", "foot")
	var least := INF; var walks := { "foot": 120.0, "bus": 60.0, "two": 250.0, "auto": 250.0 } # whoever has the shortest way of those who go like this, or the check takes an hour
	for p in f.size:
		if f.how[p] != by[only] or f.role[p] != Inhabitants.DAY or f.kind[f.work[p]] == Inhabitants.GATE or f.far(f.home[p], f.work[p]) > (2500 if only == "bus" else 500): continue
		if only == "bus": var z: Array = f.d.bus[f.bus[p]]; if z[1] < 0 or z[2] < 0 or z[5] < 0: continue
		var d := 0.0
		for back in 2:
			var q := Inhabitants.Trip.new(); q.a = f.work[p] if back else f.home[p]; q.b = f.home[p] if back else f.work[p]; q.how = by[only]
			for g: Array in f.legs(p, q): d += g[1] if g[0] != Inhabitants.BUS else f.far(q.a, q.b)
		if m.args.has("riding"): d = f.legs(p, _way(f, p, int(m.args.get("trip", 0)) == 1))[-1][1] + walks[only] * 2.0 + f.far(f.home[p], f.work[p]) * 0.3 # the walk after getting off counts, and the ride a little
		if d < least and d > walks[only] * 2.0 and f.plan(p, day).size() == 8 and (not m.args.has("riding") or f.plan(p, day)[int(m.args.get("trip", 0)) * 4 + 2] == by[only]): least = d; ids[only] = p
	var one := int(m.args.get("trip", -1)); var at := 420 if one < 0 else f.plan(ids[only], day)[one * 4] - day * 1440 - 5 # --trip=0: only the first trip of the day, --trip=1: only the second
	if m.args.has("riding"): # --riding: begins when they stand at the stop
		var l := f.plan(ids[only], day); var q := Inhabitants.Trip.new(); q.a = f.home[ids[only]] if one == 0 else l[one * 4 - 3]; q.b = l[one * 4 + 1]; q.t = l[one * 4]; q.how = l[one * 4 + 2]; q.long = l[one * 4 + 3]
		for k in q.long: f.now = q.t + k; if f.leg(ids[only], q)[0] == 1: at = q.t + k + 1 - day * 1440; break
	m.day.sky.current_time = at / 60.0; await wait(0.2); at += int(m.args.get("late", 0)); m.day.sky.current_time = at / 60.0; for i in 2: await process_frame # the sky looks at the real clock: on a busy computer minutes have gone by; --late=5: on purpose
	f.start(int(m.traffic.now * 60.0)); f.wait(); var fo: Follow = m.follow; var before: Vector3 = m.player._base.origin; ok(fo.start(ids[only]), "follows %s, who %s, %s" % [f.title(ids[only]), f.does(ids[only]), f.HOW[by[only]]])
	var told := 0; var t0 := Time.get_ticks_msec(); var trips := 1 if one >= 0 else fo._plan.size() / 4; var leap := 0.0; var last := fo._here; var stage := fo.stage; var far_ := 0.0; var spent := 0.0; var most := float(m.args.get("most", 2400))
	var since := 0.0; var steps := 0.0
	while fo.ended < trips and spent < most:
		if fo.stage == Follow.STAYS and fo._enters <= 0.0: fo.skip()
		await process_frame; spent += 1.0 / 60.0
		if m.args.has("trace") and fo.stage == Follow.RIDES and int(spent * 60) % 600 == 0: var c := fo.car; print("       bus %s lane %d of %d, to stop %s of %s, at %.0f of %.0f m, %.1f m/s, %s, served %d, dwell %.1f, stuck %.0f" % [t.buses.runs[c.run].id, c.leg, t.buses.runs[c.run].lanes.size(), fo.trip.legs[fo._leg][4], t.buses.runs[c.run].stops, c.s, c.path.long, c.v.speed, c.why, c.done, c.dwell, c.stuck])
		if m.args.has("trace") and fo.stage == Follow.WALKS and fo.body and int(spent * 60) % 300 == 0: var b := fo.body; print("       on foot at %s, goes to %s, state %d, waits %s, in the way %s, on the road %s, held %.1f, pace %.2f, near %s" % [b._base.origin.snappedf(0.1), b.line[b._goal].snappedf(0.1), b.state, b.waits, b._in_way, b.on_road, b._held, b.pace, b._near.map(func(v: Vehicle) -> String: return "%s %.1f m %.1f m/s" % [v.id, v.global_position.distance_to(b._base.origin), v.speed])])
		if fo.done.size() > told or fo.stage != Follow.WALKS: since = spent; steps = 0.0
		steps += Vector2(fo._here.x - last.x, fo._here.z - last.z).length()
		if spent - since > 60.0 and steps < 3.0 * int((spent - since) / 60.0) or spent - since > 1200.0: # says where they stand, and does not wait for the end of the time
			var b := fo.body; ok(false, "gets on: %d s after the last news, %.0f m walked, at %s, line %s, goal %d, state %d, waits %s, in the way %s, on the road %s, visible %s, through %s, round %s, own %s, near %s" % [spent - since, steps, b._base.origin.snappedf(0.1), b.line, b._goal, b.state, b.waits, b._in_way, b.on_road, b.visible, b.through, b._round, m.crowd._own.get(b, []).slice(1, 5), b._near.map(func(v: Vehicle) -> String: return "%s %.1f m %.1f m/s" % [v.id, v.global_position.distance_to(b._base.origin), v.speed])]); break
		if fo.done.size() > told: told += 1; print("       %4d s, %d ms  %s  %s" % [spent, Time.get_ticks_msec() - t0, Inhabitants.clock(fo.done[told - 1][0]), fo.done[told - 1][1]])
		if fo.stage == stage and stage != Follow.STAYS: leap = maxf(leap, Vector2(fo._here.x - last.x, fo._here.z - last.z).length())
		if m.args.has("trace") and fo.stage == stage and stage != Follow.STAYS and Vector2(fo._here.x - last.x, fo._here.z - last.z).length() > 0.9: print("       LEAP %.2f m at %.1f s, stage %d, from %s to %s, body %s, car %s" % [Vector2(fo._here.x - last.x, fo._here.z - last.z).length(), spent, stage, last.snappedf(0.1), fo._here.snappedf(0.1), [fo.body.state, fo.body._base.origin.snappedf(0.1), fo.body.line[1].snappedf(0.1), fo.body.on_road] if fo.body else null, [fo.car.v.id, fo.car.state, fo.car.v.speed, fo.car.path.lane, fo.car.s, fo.car.dwell, fo.car.side] if fo.car else null])
		last = fo._here; stage = fo.stage
	ok(fo.ended == trips, "%d of %d trips made to the end, in %d s" % [fo.ended, trips, spent]); ok(leap < 1.0, "never leaps: at most %.2f m from one picture to the next" % leap)
	if one != 0: ok(f.at[ids[only]] == f.home[ids[only]], "is at home again")
	else: ok(f.at[ids[only]] == f.work[ids[only]], "is at work")
	fo.stop(); await wait(0.3); ok(m.player.visible and m.player._base.origin.distance_to(before) < 0.5 and is_equal_approx(m.day.sky.minutes_per_day, 48.0), "the player stands where they stood, the clock goes as before")
	print("failed ", bad); quit(bad)
