extends SceneTree
## Do people go out as often as the numbers say, more on a Friday than on a Tuesday, and does everybody keep the rules: no child alone, no one under 21 in a club, nobody drives home from one?   godot --headless --path . --script res://tests/check_evening.gd
var bad := 0
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)
func _initialize() -> void:
	print("Evening"); var f := Inhabitants.new(Traffic.new(City.new())); var DAYS := ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]; var eats := 0; var alone := 0; var young := 0; var drives := 0; var apart := 0; var full := 0; var order := 0; var late := 0; var seats := 0; var clubs := []; var tables := []; var with := 0
	var first := 62 + 6 # Monday, 10 March 2025
	for n in range(first, first + 7):
		f.live(n); var to := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]; var rides := {}; var trips := 0
		for p in f.size:
			var l := f.plan(p, n); var end := 0; trips += l.size() / 4
			for i in range(0, l.size(), 4):
				to[f.kind[l[i + 1]]] += 1; order += int(l[i] < end); end = l[i] + l[i + 3]
				if l[i + 2] == Inhabitants.WITH:
					with += 1; var q := f.lead(p, l[i]); var m := f.plan(q, n) if q >= 0 else PackedInt32Array(); var same := false; for k in range(0, m.size(), 4): same = same or m[k] == l[i] and m[k + 1] == l[i + 1] and m[k + 2] != Inhabitants.WITH
					apart += int(not same or f.house[q] != f.house[p] or f.age_on(q, n) < 18.0); if same and f.how.size() > 0: var by: int = f.evening(q, n)[2]; rides[Vector2i(q, l[i])] = rides.get(Vector2i(q, l[i]), 0) + 1; full = maxi(full, rides[Vector2i(q, l[i])]); seats += int(by == Inhabitants.TWO and rides[Vector2i(q, l[i])] > 1 or by == Inhabitants.AUTO and rides[Vector2i(q, l[i])] > 2)
				if f.kind[l[i + 1]] == Inhabitants.BAR: young += int(f.age_on(p, n) < 21.0); drives += int(l[i + 2] in [Inhabitants.TWO, Inhabitants.CAR])
			if l: late += int(end > (n + 1) * 1440 + Inhabitants.DAWN); if f.home[p] != l[-3]: late += 1
			var e := f.evening(p, n); if e and f.age_on(p, n) < 18.0: # is a grown-up of the family there too?
				alone += int(not Array(f.members[f.house[p]]).any(func(q: int) -> bool: var g := f.evening(q, n); return not g.is_empty() and g[1] == e[1] and g[0] == e[0] and f.age_on(q, n) >= 18.0))
		eats += to[Inhabitants.EAT]; tables.append(to[Inhabitants.EAT]); clubs.append(to[Inhabitants.BAR])
		print("       ", DAYS[n - first], ": trips ", trips, "; to work ", to[1] + to[7], ", school ", to[3], ", shops ", to[2], ", prayer ", to[5], ", park ", to[6], ", restaurants ", to[8], ", clubs ", to[9], ", cinema ", to[10])
	var month := eats / float(f.alive) * 365.25 / 84.0; ok(absf(month - 3.7) < 0.5, "everybody eats out %.1f times a month; counted elsewhere: 3.7" % month)
	ok(tables[5] > tables[1] * 2 and clubs[4] > clubs[1] * 4 and clubs[5] > clubs[1] * 4, "Saturday %d in restaurants, Tuesday %d; Friday %d in clubs, Tuesday %d" % [tables[5], tables[1], clubs[4], clubs[1]])
	ok(young == 0 and drives == 0, "under 21 in a club %d, drove there %d" % [young, drives]); ok(alone == 0, "children out without a grown-up of the family: %d" % alone)
	ok(apart == 0 and seats == 0 and with > 1000 and full <= 4, "%d times taken along; by somebody who goes elsewhere %d, too many in one vehicle %d" % [with, apart, seats]); ok(order == 0 and late == 0, "trips out of order %d, not home by 4 in the morning %d" % [order, late])
	# a Friday evening lived through is the same as one started late
	var fri := (first + 4) * 1440; f.start(fri + 1080); f.wait(); for m in range(1, 9): f.run_to((fri + 1080) / 60.0 + m * 0.5, 1 << 30)
	var at := f.at.duplicate(); var full_ := f.inside.duplicate(); f.start(fri + 1080 + 240); f.wait(); ok(at == f.at and full_ == f.inside and full_[0] > 100 and full_[1] > 50, "Friday 22:00: %d in restaurants, %d in clubs, %d at the cinema; lived through or started then: the same" % full_)
	var newest := f.size - 1; f.draw(newest); f.start(900); f.wait(); ok(f.size <= newest and f.plan(newest, 1).is_empty() and f.evening(newest, 1).is_empty() and not f.drawn.has(newest), "back in January: whoever came later is not here yet"); f.release(newest)
	print("EVENING failed ", bad); quit(int(bad > 0))
