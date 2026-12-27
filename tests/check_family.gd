extends SceneTree
## A child goes out to eat with the family on a Friday evening: followed to the restaurant, once on foot and once taken along.   godot --headless --fixed-fps 60 --path . --script res://tests/check_family.gd -- --date=2025-03-07 --hour=19 --people=12 --cars=10 --way=two (or foot, car, auto)
var bad := 0
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	print("Family"); var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); m.traffic.sound = false; for i in 5: await process_frame
	var f: Inhabitants = m.folk; var n := floori(f.now / 1440.0); var fo: Follow = m.follow; ok(Inhabitants.week(n) == 4, "it is Friday, %s" % m.day.clock())
	for by: int in [{ "foot": Inhabitants.FOOT, "two": Inhabitants.TWO, "car": Inhabitants.CAR, "auto": Inhabitants.AUTO }[m.args.get("way", "foot")]]:
		var who := -1; var least := INF
		for p in f.size:
			if f.role[p] != Inhabitants.PUPIL: continue
			var e := f.evening(p, n); if e.is_empty() or e[0] < n * 1440 + 1160 or f.kind[e[1]] != Inhabitants.EAT or (e[2] != by if by == Inhabitants.FOOT else e[2] != Inhabitants.WITH or f.evening(e[5], n)[2] != by): continue
			var d := f.far(f.home[p], e[1]); if d > 120 and d < least: least = d; who = p
		if who < 0: ok(false, "nobody goes out %s" % f.HOW[by]); continue
		var e := f.evening(who, n); m.day.sky.current_time = (e[0] - 2 - n * 1440) / 60.0; for i in 3: await process_frame
		f.start(e[0] - 2); f.wait(); fo.start(who); fo.ended = 0; var t := 0.0; var leap := 0.0; var last := fo._here; var stage := fo.stage; var together := 0; var pictures := 0; var far := 0.0; var pillion := false; var on_bench := 0
		while fo.ended < 1 and t < 900.0:
			await process_frame; t += 1.0 / 60.0
			if fo.stage == stage and stage in [Follow.WALKS, Follow.DRIVES] and (fo.car or by == Inhabitants.FOOT): leap = maxf(leap, Vector2(fo._here.x - last.x, fo._here.z - last.z).length())
			last = fo._here; stage = fo.stage
			if stage == Follow.DRIVES and fo.car and is_instance_valid(fo.car.v): pillion = pillion or not fo.car.v._behind.is_empty(); on_bench = maxi(on_bench, fo.car.v._behind.size())
			if stage == Follow.WALKS and int(t * 60) % 60 == 0:
				var at := fo._here; var mine: Array = m.crowd._own.keys().filter(func(b: Person) -> bool: return b != fo.body and f.house[m.crowd._own[b][0]] == f.house[who]); pictures += 1; together += int(not mine.is_empty()); for b: Person in mine: far = maxf(far, b.where().distance_to(at))
		var say := "%s, %d years, goes %s%s, %d s" % [f.title(who), f.age(who), f.HOW[by], " with " + f.title(e[5]) if e[5] >= 0 else "", t]
		ok(fo.ended == 1 and leap < 1.0 and f.at[who] == e[1], "%s: is there; never leaps, at most %.2f m" % [say, leap])
		if by == Inhabitants.FOOT: ok(pictures > 5 and together > pictures * 0.6 and far < 25.0, "the family walks along: seen in %d of %d seconds, farthest %.1f m" % [together, pictures, far])
		elif by == Inhabitants.CAR: ok(on_bench >= 1, "sits in the car, %d beside and behind the driver" % on_bench)
		elif by == Inhabitants.TWO: ok(pillion, "sits on the back seat")
		elif by == Inhabitants.AUTO: ok(on_bench >= 2, "sits on the bench of the auto, %d passengers there" % on_bench)
		var line := Register.own(e[5], by == Inhabitants.CAR) if e[5] >= 0 and by != Inhabitants.AUTO else -1; if line >= 0: ok(Papers.card(f, who, line).contains("PASSENGER[/b]   with " + f.title(e[5])) and Papers.card(f, who, line).contains("DRIVER") and not Papers.card(f, e[5], line).contains("PASSENGER"), "the papers say who is the passenger and who drives")
		fo.stop(); for i in 20: await process_frame
		ok(not f.drawn.has(who) and (e[5] < 0 or not f.drawn.has(e[5]) or m.traffic.cars.any(func(c: Traffic.Car) -> bool: return c.folk_ == e[5])), "their plan holds again")
	if m.args.get("way", "foot") == "foot": # whoever came last is followed when the date goes back to January
		var newest := f.size - 1; while f.role[newest] >= Inhabitants.GONE: newest -= 1
		fo.start(newest); for i in 5: await process_frame
		m.day.sky.tod.month = 1; m.day.sky.tod.day = 3; for i in 30: await process_frame
		ok(f.size <= newest and fo.who >= 0 and fo.who < f.size and fo.says() != "" and Papers.card(f, fo.who, -1) != "", "back in January, before they came: somebody else is followed")
	print("FAMILY failed ", bad); quit(int(bad > 0))
