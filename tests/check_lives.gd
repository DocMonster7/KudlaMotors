extends SceneTree
## Do people grow older, die and have children as often as the numbers say, and does the city go on working for 40 years?   godot --headless --path . --script res://tests/check_lives.gd -- --years=40
var bad := 0
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)
func _initialize() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var k := s.trim_prefix("--").split("="); a[k[0]] = k[1]
	print("Lives"); var f := Inhabitants.new(Traffic.new(City.new())); var n := f.size; var sum := func() -> int: return hash([f.role, f.work, f.how, f.own, f.born, f.home, f.house, f.since])
	f.live(364); ok(absf(f.births * 1000.0 / n - 13.2) < 1.6 and absf(f.deaths * 1000.0 / n - 6.8) < 1.0, "first year: %d born, %d died, for 1000 people %.1f and %.1f; Karnataka 13 to 15 and 6.8" % [f.births, f.deaths, f.births * 1000.0 / n, f.deaths * 1000.0 / n])
	ok(f.alive == n + f.births - f.deaths + f.came_in - f.moved_out and f.size == n + f.births + f.came_in and absf(f.came_in * 1000.0 / n - 38.9) < 1.0, "%d moved in, census 39 for 1000 people; %d moved out; %d people live here now" % [f.came_in, f.moved_out, f.alive])
	f.live(500); var x: int = sum.call(); f.live(100); var y: int = sum.call(); f.live(500); ok(x == sum.call() and x != y, "back to the first spring and forward again: the same city")
	# lived through and started there: the same, also over nights on which something happens
	var one := 151 * 1440; f.start(one - 600); f.wait(); for h in range(1, 69): f.run_to(one / 60.0 - 10.0 + h, 1 << 30)
	f.run_to((one + 1440 * 2 + 600) / 60.0, 1 << 30); var at := f.at.duplicate(); var on := f.trips.size(); f.start(one + 1440 * 2 + 600); f.wait()
	ok(at == f.at and on == f.trips.size(), "1 June, new school year, lived through and started later: the same, %d on the way" % on)
	var pupils := func() -> int: return range(f.size).filter(func(p: int) -> bool: return f.role[p] == Inhabitants.PUPIL).size()
	var years := int(a.get("years", 40)); var t0 := Time.get_ticks_msec(); var line := []
	for i in range(1, years + 1):
		f.live(floori(i * 365.25) - 1)
		if i % 10 == 0 or i == 1: line.append("%d: %d people, %d born, %d died, %d came, %d left, %d pupils, %d at work" % [2024 + i, f.alive, f.births, f.deaths, f.came_in, f.moved_out, pupils.call(), range(f.size).filter(func(p: int) -> bool: return f.role[p] >= Inhabitants.DAY and f.role[p] < Inhabitants.GONE).size()])
	print("       ", "\n        ".join(line)); ok((Time.get_ticks_msec() - t0) / years < 1500, "a year of lives takes %d ms" % ((Time.get_ticks_msec() - t0) / years))
	f.now = floori(years * 365.25) * 1440.0; var odd := 0; var most := 0.0; var out := 0; var drives := 0; var papers := 0; var numbers := {}; var twice := 0; var day := floori(years * 365.25) - 1; var kids := 0; var wrong := 0; var now := Papers.today(f); var each := [0, 0, 0]
	for p in f.size:
		if f.role[p] >= Inhabitants.GONE: out += int(not f.plan(p, day).is_empty()); continue
		var g := f.age(p); most = maxf(most, g); var r := f.role[p]; each[0 if g < 18 else 1 if g < 60 else 2] += 1
		odd += int(r == Inhabitants.SMALL and g > 7.1 or r == Inhabitants.PUPIL and (g < 5.9 or g > 19.4) or r == Inhabitants.COLLEGE and (g < 18 or g > 24.1) or r >= Inhabitants.DAY and (g < 18.2 or g > 70.1)); wrong += int(f.work[p] != Inhabitants.NOWHERE and f.work[p] >= f.kind.size() or r >= Inhabitants.PUPIL and r != Inhabitants.AT_HOME and f.work[p] == Inhabitants.NOWHERE)
		if f.own[p] or f.how[p] in [3, 4]:
			drives += 1; kids += int(g < 18.2); var l := Register.own(p, f.own[p] == 2 or f.how[p] == 4); var q: String = Register.row(l)[0]; twice += int(numbers.has(q)); numbers[q] = true
			if p % 20 == 0: var v := Papers.vehicle(f, l, "x", now); papers += int(v.from > now or v.till < now or v.insured < now - 1.01 * Papers.YEAR or v.insured > now + 1.01 * Papers.YEAR); var c := Papers.licence(f, p, now); papers += int(not c.is_empty() and (c.given - Papers.born(f, p) < 18.0 * Papers.YEAR or c.till < now - 2.1 * Papers.YEAR))
	ok(odd == 0 and wrong == 0, "after %d years: %d children, %d adults, %d over 60, the oldest %d; in the wrong place for their age %d, without school or work %d" % [years, each[0], each[1], each[2], most, odd, wrong]); ok(out == 0 and most < 112, "nobody who has died goes out")
	ok(twice == 0 and kids == 0 and drives > 20000, "%d drive, every one with a number of their own; too young %d" % [drives, kids]); ok(papers == 0, "wrong papers among every 20th: %d" % papers)
	var trips := 0; var none := 0; for p in range(0, f.size, 97):
		var l := f.plan(p, day); var from := f.home[p]; for i in range(0, l.size(), 4): var q := Inhabitants.Trip.new(); q.a = from; q.b = l[i + 1]; q.t = l[i]; q.how = l[i + 2]; q.long = l[i + 3]; from = q.b; trips += 1; none += int(f.legs(p, q).any(func(g: Array) -> bool: return g[2] is Array and g[2].is_empty()))
	ok(trips > 1000 and none == 0, "%d trips on that day, without a way %d" % [trips, none]); print("LIVES failed ", bad); quit(int(bad > 0))
