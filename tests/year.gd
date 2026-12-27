extends SceneTree
## A whole year of all inhabitants: every trip of every day, with the weekday, the holidays, the school year and the rain, with everybody who is born and dies. Does everybody come home every night? Nothing is drawn.
##   godot --headless --path . --script res://tests/year.gd -- --from=0 --to=365 --out=/file.json      days from 1 January 2025; two halves can run beside each other
func _initialize() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var k := s.trim_prefix("--").split("="); a[k[0]] = k[1]
	var t := Traffic.new(City.new()); var f := Inhabitants.new(t); var days := []; var t0 := Time.get_ticks_msec(); var by_hour := []; for i in 24: by_hour.append([0, 0, 0, 0, 0, 0, 0])
	for d in range(int(a.from), int(a.to)):
		f.live(d); var home := f.home; var n := f.size; var alive := f.alive; var born := f.births; var died := f.deaths; var came := f.came_in; var moved := f.moved_out
		var by := PackedInt32Array([0, 0, 0, 0, 0, 0, 0]); var km := PackedFloat64Array([0, 0, 0, 0, 0, 0, 0]); var goes := PackedInt32Array(); goes.resize(11); var out := 0; var late := 0; var mixed := 0; var lost := 0; var work := 0; var school := 0; var dawn := d * 1440 + Inhabitants.DAWN
		for p in n:
			var l := f.plan(p, d); if l.is_empty(): continue
			out += 1; var from := home[p]; var end := dawn
			for i in range(0, l.size(), 4):
				var w := l[i + 2]; goes[f.kind[l[i + 1]]] += 1; by[w] += 1; km[w] += f.far(from, l[i + 1]) * 0.0013; by_hour[posmod(l[i], 1440) / 60][w] += 1
				if l[i] < end: mixed += 1
				end = l[i] + l[i + 3]; from = l[i + 1]
				if from == f.work[p] and i == 0:
					if f.role[p] <= Inhabitants.COLLEGE: school += 1
					else: work += 1
			late += int(end > dawn + 1440); lost += int(from != home[p])
		var q := f._day(d); var rain := 0.0; for h in 24: rain += t.flow.rain(d * 24.0 + h)
		var row := { "day": d, "date": Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_datetime_string(t.flow.d["from"])) + d * 86400), "kind": t.buses.day_kind(t.flow, d * 24.0 + 12.0), "rain": snappedf(rain, 0.1), "out": out, "work": work, "school": school, "trips": Array(by), "km": Array(km).map(func(x: float) -> int: return int(x)), "late": late, "mixed": mixed, "lost": lost, "school_day": q[1], "alive": alive, "born": born, "died": died, "came": came, "moved": moved, "goes": Array(goes) }
		if d % 30 == 10: # the same day as the game lives it, minute by minute
			f.start(dawn); f.wait(); var was := f.left; f.run_to(d * 24.0 + 28.0 - 0.02, 1 << 30); f.run_to(d * 24.0 + 28.0, 1 << 30); var away := 0; for p in f.size: away += int(f.at[p] != f.home[p])
			row.lived = f.left - was; row.away = away; row.on_way = f.trips.size()
		days.append(row)
	var o := FileAccess.open(a.out, FileAccess.WRITE); o.store_string(JSON.stringify({ "seconds": (Time.get_ticks_msec() - t0) / 1000.0, "days": days, "by_hour": by_hour })); o.close(); print("YEAR ", a.from, " to ", a.to, " in ", (Time.get_ticks_msec() - t0) / 1000.0, " s"); quit()
