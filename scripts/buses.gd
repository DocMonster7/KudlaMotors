class_name Buses
extends RefCounted
## Which bus drives where, how often, and how many people wait. Made by tools/buses.py from counted buses, recorded stops, schools and hospitals: data/city/buses.json.
var d: Dictionary
var runs: Array ## each: id, kind (city, express, state), to, day (buses a day), lanes, stops
var stops: Array ## each: lane, metres along it, x, y
var on := {} ## lane -> [[run, which of its lanes this is], ...]
var here := {} ## lane -> [[stop, metres along the lane], ...], also for the lane beside it
var serve := [] ## stop -> runs that stop there

func _init(lanes: Array) -> void:
	d = JSON.parse_string(FileAccess.get_file_as_string("res://data/city/buses.json")); runs = d.runs; stops = d.stops
	for i in stops.size(): serve.append([])
	for r in runs.size():
		for k in runs[r].lanes.size(): on.get_or_add(int(runs[r].lanes[k]), []).append([r, k])
		for z: float in runs[r].stops: serve[int(z)].append(r)
	var side := {}
	for i in lanes.size(): side.get_or_add(Vector3i(int(lanes[i][6]), int(lanes[i][0]), int(lanes[i][1])), []).append(i)
	for z in stops.size():
		var l: Array = lanes[int(stops[z][0])]
		for i: int in side[Vector3i(int(l[6]), int(l[0]), int(l[1]))]: here.get_or_add(i, []).append([z, float(stops[z][1])])

## school, none (a working day without school), Saturday or Sunday (and holidays)
func day_kind(f: Flow, h: float) -> String:
	var q := f.date_of(h); var s := "%d-%02d-%02d" % [q.year, q.month, q.day]
	if q.weekday == 0 or s in f.d.holidays: return "Sunday"
	if d.closed.any(func(c: Array) -> bool: return c[0] <= s and s <= c[1]): return "none"
	return "Saturday" if q.weekday == 6 else "school"
func less(kind: String) -> float: return d.less[kind] if d.less.has(kind) else 1.0
## Buses of this line in this hour.
func per_hour(r: int, h: float, kind: String) -> float: return runs[r].day * d.share[int(fposmod(h, 24.0))] * less(kind)
## Buses on this lane at any moment, by line: [[run, which lane, how many], ...]
func wanted(lane: int, long: float, h: float, kind: String) -> Array:
	var o := []
	for q: Array in on.get(lane, []): o.append([q[0], q[1], per_hour(q[0], h, kind) * long / (d.kinds[runs[q[0]].kind].speed * 1000.0)])
	return o
func vehicle(r: int) -> String: return d.kinds[runs[r].kind].vehicle
func _buses_at(z: int, h: float, kind: String) -> float:
	var n := 0.0
	for r: int in serve[z]: n += per_hour(r, h, kind)
	return maxf(n, 0.2)
## People who wait here: as many as come in the time between two buses, half of it on average, twice that for whoever needs one certain line.
func aboard(r: int, stops_done: int, h: float, kind: String) -> int: return int(runs[r].aboard[kind][mini(stops_done, runs[r].stops.size())][int(fposmod(h, 24.0))])
## How many of its stops a bus of this line has behind it, on its lane number `leg`, `s` metres along.
func behind(r: int, leg: int, s: float) -> int:
	var n := {}; for k in mini(leg + 1, runs[r].lanes.size()): for h: Array in here.get(int(runs[r].lanes[k]), []): if float(h[0]) in runs[r].stops and (k < leg or h[1] < s): n[h[0]] = true
	return n.size()
func waiting(z: int, h: float, kind: String) -> float: var i := int(fposmod(h, 24.0)); return d.people[kind].on[i][z] / _buses_at(z, h, kind) if d.people[kind].on[i][z] > 0 else 0.0
## [how many get on, how many get off, seconds it stands]
func change(z: int, h: float, kind: String) -> Array:
	var i := int(fposmod(h, 24.0)); var n := _buses_at(z, h, kind); var a: float = d.people[kind].on[i][z] / n; var b: float = d.people[kind].off[i][z] / n
	return [a, b, clampf(d.dwell.fixed + maxf(a * d.dwell.on, b * d.dwell.off), 6.0, d.dwell.most)]
func who(z: int, h: float, kind: String, x: float) -> String: # who one of those who wait is. x: 0 to 1
	var i := int(fposmod(h, 24.0)); var a: float = d.people[kind].student[i][z]; var b: float = d.people[kind].hospital[i][z]
	return "student" if x < a else "hospital" if x < a + b else ""
## People on one metre of street, both sides together.
func walkers(square: Vector2i, h: float, kind: String, rain: float) -> float:
	var w: Dictionary = d.walk; var f: float = w.by_hour[int(fposmod(h, 24.0))] / 100.0 * (w[kind] if kind in ["Saturday", "Sunday"] else 1.0)
	for r: Array in w.rain: if rain >= r[0]: f *= r[1] / (1.0 if r == w.rain[0] else maxf(w.rain[w.rain.find(r) - 1][1], 0.01))
	return w.per_m.get("%d,%d" % [square.x, square.y], 0.0) * f
