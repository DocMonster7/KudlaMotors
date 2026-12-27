class_name Inhabitants
extends RefCounted
## The people who live in the city: 100,000, all made up by tools/inhabitants.py from the numbers in data/traffic/people.json. Each has a home, work or school, a way to get there and a plan for the day.
## Far away somebody is only two numbers: when they leave and when they arrive. What a person does follows from who they are and which day it is, so it need not be saved, and starting at any hour gives the same city as waiting for it.
## Near the player scripts/crowd.gd and scripts/traffic.gd draw those who pass there. Whoever is drawn takes as long as it really takes; out of sight they are again where their plan says.
enum { HOME, WORK, SHOP, LEARN, HOSPITAL, WORSHIP, GREEN, GATE, EAT, BAR, FILM } ## kinds of places
enum { SMALL, PUPIL, COLLEGE, AT_HOME, DAY, SHOPS, EARLY, LATE, GONE, AWAY } ## who somebody is; GONE: has died, AWAY: has moved away
enum { NONE, FOOT, BUS, TWO, CAR, AUTO, WITH } ## how they go; WITH: somebody of the family takes them along, see lead()
const DAWN := 240 ## minutes: a day of the city goes from 4 in the morning to 4 in the morning, when everybody is at home
const HOW := ["", "on foot", "by bus", "on a two-wheeler", "by car", "in an auto", "with the family"]

class Trip:
	var a := 0; var b := 0 ## places
	var t := 0; var long := 0 ## minutes
	var how := FOOT
	var legs: Array = [] ## [FOOT, metres, [[lane, from, to], ...]], [BUS, metres, run, stop, stop] or [how, metres, lanes, from, to]; worked out only when somebody may see it

var d: Dictionary
var size := 0
var kind: PackedByteArray; var x: PackedInt32Array; var y: PackedInt32Array; var lane: PackedInt32Array; var s: PackedInt32Array ## of each place; tenths of a metre
var home: PackedInt32Array; var work: PackedInt32Array; var bus: PackedInt32Array; var role: PackedByteArray; var how: PackedByteArray; var begins: PackedByteArray; var hours: PackedByteArray; var own: PackedByteArray ## of each person
var born: PackedInt32Array ## the day of it, counted from 1 January 2025
var house: PackedInt32Array ## which household; those of one live in the same place
var since: PackedInt32Array ## of each household: the day it came to the city, or LONG
var members: Array[PackedInt32Array] = [] ## of each household, the dead and those who left too
var inside := [0, 0, 0] ## how many are in a restaurant, in a club, at the cinema now
var at := PackedInt32Array() ## the place where they are, or where they go
var trips := {} ## who is on the way now
var drawn := {} ## who is drawn near the player: they take their time
var now := -1.0 ## minutes since 1 January 0:00
var left := 0; var came := 0 ## trips begun and ended, for the checks
var ms := 0.0 ## for a picture
var _drive: PackedByteArray; var _foot: PackedByteArray; var _n := 0; var _j := 0
var _due := {} ## minute -> who has something to do then
var _m := 0; var _k := 0 ## the minute it works on, and how far it has come in it
var _cells := {} ## kind and square of 200 m -> places
var _days := {} ## what sort of day it is
var _r := RandomNumberGenerator.new()
var _t: Traffic
var _task := -1
var _in: PackedByteArray ## of each person: in which of these they are, from 1
var _then: PackedInt32Array ## the minute at which each has something to do again
var _goes: Array[PackedFloat32Array] = []; var _goes_to := PackedInt32Array()

func _init(t: Traffic) -> void:
	_t = t; d = JSON.parse_string(FileAccess.get_file_as_string("res://data/city/people.json")); size = int(d.people); _n = int(d.lanes); _j = int(d.junctions)
	var raw := FileAccess.get_file_as_bytes("res://data/city/people.bin").decompress(int(d.raw), FileAccess.COMPRESSION_GZIP); var o := [0]; var many := int(d.places)
	var u1 := func(n: int) -> PackedByteArray: o[0] += n; return raw.slice(o[0] - n, o[0])
	var two := func(n: int, minus: bool) -> PackedInt32Array:
		var l := PackedInt32Array(); l.resize(n); var from: int = o[0]; o[0] += n * 2
		for i in n: l[i] = raw.decode_s16(from + i * 2) if minus else raw.decode_u16(from + i * 2)
		return l
	kind = u1.call(many); x = two.call(many, true); y = two.call(many, true); lane = two.call(many, false); s = two.call(many, false)
	home = two.call(size, false); work = two.call(size, false); bus = two.call(size, false); role = u1.call(size); how = u1.call(size); begins = u1.call(size); hours = u1.call(size); own = u1.call(size); born = two.call(size, false); _drive = u1.call(_n * _n); _foot = u1.call(_j * _j)
	for i in many: _cells.get_or_add(Vector3i(kind[i], floori(x[i] / 2000.0), floori(y[i] / 2000.0)), PackedInt32Array()).append(i)
	for i in 3: _goes.append(PackedFloat32Array(d.day.goes.values().map(func(l: Array) -> float: return l[i])))
	for k: String in d.day.goes: _goes_to.append({ "shop": SHOP, "visit": HOME, "worship": WORSHIP, "green": GREEN }[k])
	for k: int in [EAT, BAR, FILM, GATE]: _all[k] = PackedInt32Array(range(many).filter(func(i: int) -> bool: return kind[i] == k))
	for i in size: born[i] = -born[i]
	house.resize(size); var h := -1 # the table goes from household to household
	for p in size:
		if p == 0 or home[p] != home[p - 1]: h += 1
		house[p] = h
	for i in h + 1: since.append(LONG)
	var r := RandomNumberGenerator.new(); r.seed = 41; var new: Array = d.moves.new
	for i in h + 1: if r.randf() < new[0]: var band := r.rand_weighted(PackedFloat32Array(new[1])); since[i] = -roundi(r.randf_range([0.0, 1.0, 5.0][band], [1.0, 5.0, 10.0][band]) * YEAR)
	alive = size; _first = { "size": size }; for k: String in PER: _first[k] = get(k).duplicate()
	_households()
	_die = d.life.die; _give = d.life.give; at = home.duplicate(); _then.resize(size); Person.ages = func(number: int) -> float: return age(clampi(number - LOOKS, 0, size - 1))

# ---- places
## Of a place, on the plan: x east, y towards the south like everything in the game.
func spot(p: int) -> Vector2: return Vector2(x[p], -y[p]) / 10.0
func far(a: int, b: int) -> float: return Vector2(x[a] - x[b], y[a] - y[b]).length() / 10.0
## Minutes from door to door.
func takes(a: int, b: int, by: int) -> int: return maxi(1, roundi(far(a, b) * d.speed.detour / d.speed[["foot", "foot", "bus", "two", "car", "auto", "car"][by]] / 60.0 + (d.speed.wait_bus + 6.0 if by == BUS else 0.0 if by == FOOT else 1.0)))
## A place of this kind not far away, or -1.
func _some(k: int, from: int) -> int:
	for go in 6:
		var w := _r.randf() * TAU; var f: float = -log(maxf(_r.randf(), 0.01)) * d.day.near * 0.7 * (1.0 + go * 0.4); var l: PackedInt32Array = _cells.get(Vector3i(k, floori((x[from] + cos(w) * f * 10.0) / 2000.0), floori((y[from] + sin(w) * f * 10.0) / 2000.0)), PackedInt32Array())
		if not l.is_empty(): var p := l[_r.randi() % l.size()]; if p != from: return p
	return -1

# ---- a life
## Everybody grows older, dies one day, and children are born, as often as the numbers in data/traffic/people.json say for each age. All of it follows from the first day, so it need not be saved: the same date is always the same city.
## Somebody who dies keeps their number; a child gets the next one. It happens at 4 in the morning, when everybody is at home.
const YEAR := 365.25
enum { DIES, BORN, GROWS, STOPS_WORK, STOPS_DRIVING, LEAVES, COMES }
enum { STUDENT, MARRIES, ALONE, FAMILY } ## who comes to live here
const PER := ["home", "work", "bus", "role", "how", "begins", "hours", "own", "born", "house", "since"]
const LONG := -1000000
var alive := 0; var births := 0; var deaths := 0; var came_in := 0; var moved_out := 0 ## the last four since 1 January
var _first: Dictionary; var _die: PackedFloat32Array; var _give: PackedFloat32Array
var _will := {} ## day -> [[what, who], ...]
var _soon := {} ## babies who will not live a year
var _lived := -1; var _till := 0 ## up to which day it has happened, and from which one on nothing is known yet
var _l := RandomNumberGenerator.new(); var _alike := {}
func age(p: int) -> float: return age_on(p, floori(maxf(now, 0.0) / 1440.0))
func age_on(p: int, n: int) -> float: return (n - born[p]) / YEAR
func _households() -> void:
	members.clear(); members.resize(since.size()); for p in size: members[house[p]].append(p)
static func days_in(first: int) -> int: return 366 if (2025 + roundi(first / YEAR)) % 4 == 0 else 365
func _on(n: int, what: int, p: int) -> void: _will.get_or_add(n, []).append([what, p])
func _year(from: int) -> void:
	_l.seed = 2025 + from; births = 0; deaths = 0; came_in = 0; moved_out = 0; _index(); var seen := PackedByteArray(); seen.resize(since.size()); var m: Dictionary = d.moves; var long := days_in(from); var june := from + long - 214 # the school year begins on 1 June
	for p in size:
		var r := role[p]; if r >= GONE: continue
		var a := (from - born[p]) / YEAR; var k := mini(int(a), 109); var chance := _l.randf()
		if chance < lerpf(_die[maxi(k, 1)], _die[k + 1], a - k) and not _soon.has(p): _on(from + _l.randi() % long, DIES, p)
		if a >= 17.5 and a < 45.0 and _l.randf() < _give[int(a + 0.5)]: _on(from + _l.randi() % long, BORN, p)
		if r <= COLLEGE and (june - born[p]) / YEAR >= [6.0, 18.3, 23.0][mini(r, COLLEGE)]: _on(june, GROWS, p)
		elif r >= DAY: var stop := 60 if born[p] > -60 * YEAR else 70; if a + 1.0 >= stop: _on(maxi(from, born[p] + ceili(stop * YEAR)), STOPS_WORK, p)
		if own[p] and a + 1.0 >= d.ages.drives_until: _on(maxi(from, born[p] + ceili(d.ages.drives_until * YEAR)), STOPS_DRIVING, p)
		if not seen[house[p]]: seen[house[p]] = 1; if _l.randf() < (m.leave_new if since[house[p]] > from - 3650 else m.leave_old): _on(from + _l.randi() % long, LEAVES, p)
	var come: float = alive * m["in"] / 1000.0; var why: Dictionary = m.why; var each := PackedFloat32Array([why.student, why.marriage, why.work_alone, why.work_family])
	while come > 0.0: # one party after the other
		var k := _l.rand_weighted(each); var with := 1 + _l.randi() % 3 + int(_l.randf() < m.brings - 2.0) if k == FAMILY else 0; come -= 1 + with
		_on(june + _l.randi() % 75 if k == STUDENT else from + _l.randi() % long, COMES, k + with * 10)
	_till = from + long
## Everything up to this day happens. Gives back whose life has changed.
func live(n: int) -> PackedInt32Array:
	var l := PackedInt32Array()
	if n < _lived: # back in time: once more from the first day
		size = _first.size; for k: String in PER: set(k, _first[k].duplicate())
		_households()
		at = home.duplicate(); _then.resize(size); alive = size; _will.clear(); _soon.clear(); _lived = -1; _till = 0
	if _lived < n: _fam.clear()
	while _lived < n:
		_lived += 1; if _lived == _till: _year(_till)
		for e: Array in _will.get(_lived, []):
			if e[0] == COMES: l.append_array(_comes(e[1] % 10, e[1] / 10)); continue
			var p: int = e[1]; if role[p] >= GONE: continue
			match e[0]:
				DIES: _ends(p, GONE); deaths += 1
				BORN: p = _child(p)
				GROWS: _grows(p)
				STOPS_WORK: role[p] = AT_HOME; how[p] = NONE; work[p] = NOWHERE
				STOPS_DRIVING: own[p] = 0
				LEAVES: for q in members[house[p]]: if role[q] < GONE: _ends(q, AWAY); moved_out += 1
			l.append_array(members[house[p]]) # what one does can change what the others do
		_will.erase(_lived)
	return l
const NOWHERE := 65535
func _ends(p: int, as_: int) -> void: role[p] = as_; how[p] = NONE; own[p] = 0; alive -= 1
func _new(place_: int, h: int, birth: int, r: int) -> int:
	var p := size; size += 1; home.append(place_); work.append(NOWHERE); bus.append(NOWHERE); role.append(r); how.append(NONE); begins.append(0); hours.append(0); own.append(0); born.append(birth); house.append(h); members[h].append(p); at.append(place_); _in.append(0); _then.append(0); alive += 1; return p
func _child(of_: int) -> int:
	var p := _new(home[of_], house[of_], _lived, SMALL); births += 1
	if _l.randf() < _die[0]: _on(_lived + 1 + int(364.0 * pow(_l.randf(), 3.0)), DIES, p); _soon[p] = true # most of them in the first weeks
	return p
## Somebody comes to live here, alone or with so many others. They find a home where others live too, and work, school and the way there like the neighbours.
func _comes(what: int, with: int) -> PackedInt32Array:
	var old := func(from: float, to: float) -> int: return _lived - roundi(_l.randf_range(from, to) * YEAR)
	var q := 0; for go in 200: q = _l.randi() % size; if role[q] < GONE and (what != MARRIES or age_on(q, _lived) > 21.0 and age_on(q, _lived) < 36.0): break
	var h := house[q]; if what != MARRIES: h = since.size(); since.append(_lived); members.append(PackedInt32Array())
	var p := _new(home[q], h, old.call(18.4, 21.5) if what == STUDENT else old.call(21.0, 32.0) if what == MARRIES else old.call(20.0, 35.0) if what == ALONE else old.call(25.0, 45.0), AT_HOME); came_in += 1 + with
	_like(p, COLLEGE if what == STUDENT else DAY if what != MARRIES or _l.randf() < d.life.job else AT_HOME)
	for i in with:
		var c := _new(home[q], h, 0, AT_HOME); if i == 0: born[c] = born[p] + _l.randi_range(-1500, 1500); born[c] = mini(born[c], _lived - 7700); _like(c, DAY if _l.randf() < d.life.job else AT_HOME); own[c] = own[p]; continue
		born[c] = old.call(0.1, 17.0); role[c] = SMALL; if age_on(c, _lived) >= 6.0: _like(c, PUPIL)
	return members[h]
## To school, from school to college or to work. Which school or work, and the way there, is that of somebody who lives nearby.
func _grows(p: int) -> void:
	if role[p] == SMALL: _like(p, PUPIL)
	elif role[p] == PUPIL and _l.randf() < d.life.college: _like(p, COLLEGE)
	else: _like(p, DAY if _l.randf() < d.life.job else AT_HOME)
func _cell(p: int, r: int) -> Vector3i: return Vector3i(x[home[p]] / 2000, y[home[p]] / 2000, mini(r, DAY))
func _index() -> void: _alike.clear(); for q in size: if role[q] < GONE and role[q] != SMALL: _alike.get_or_add(_cell(q, role[q]), PackedInt32Array()).append(q)
func _like(p: int, want: int) -> void:
	var c := _cell(p, want)
	for ring in 6:
		var l := PackedInt32Array()
		for i in range(-ring, ring + 1): for j in range(-ring, ring + 1): if maxi(absi(i), absi(j)) == ring: l.append_array(_alike.get(c + Vector3i(i, j, 0), PackedInt32Array()))
		for go in mini(l.size(), 8):
			var q := l[_l.randi() % l.size()]; if q == p or mini(role[q], DAY) != want: continue # does something else by now
			role[p] = role[q]; work[p] = home[p] if work[q] == home[q] else work[q]; bus[p] = bus[q]; how[p] = how[q]; begins[p] = begins[q]; hours[p] = hours[q]; own[p] = own[q]; _alike.get_or_add(c, PackedInt32Array()).append(p); return
	if role[p] != SMALL: role[p] = AT_HOME; how[p] = NONE; work[p] = NOWHERE

# ---- a day
func _day(n: int) -> Array: # [0 working day, 1 Saturday, 2 Sunday or holiday; is there school; rain of each hour]
	if not _days.has(n):
		var k := _t.buses.day_kind(_t.flow, n * 24.0 + 12.0); var rain := PackedFloat32Array(); for h in 30: rain.append(_t.flow.rain(n * 24.0 + h))
		_days[n] = [2 if k == "Sunday" else 1 if k == "Saturday" else 0, 1.0 if k == "school" else 0.5 if k == "Saturday" else 0.0, rain]
	return _days[n]

## Work or school on this day: [leaves at, goes to, how, minutes it takes, ...], or nothing. _free: from when on they have time.
var _free := 0; var _who := ""
func _job(p: int, n: int) -> PackedInt32Array:
	var l := PackedInt32Array(); var r := role[p]; var q := _day(n); var rule: Dictionary = d.day; var zero := n * 1440; _r.seed = p * 1000003 + n * 7919; var h := home[p]; _free = zero + DAWN + 30; _who = "home"
	var goes := false
	if r == PUPIL or r == COLLEGE: goes = _r.randf() < q[1] * (1.0 - rule.ill); _who = "pupil" if goes else "free"
	elif r >= DAY: goes = _r.randf() < rule.at_work[d.roles[r]][q[0]] * (1.0 - rule.ill); _who = "worker" if goes else "free"
	if goes and how[p] != NONE and work[p] != h:
		var w := work[p]; var by := how[p]; var one := takes(h, w, by); var off := zero + roundi(begins[p] * 6.0) - one - _r.randi() % 9; var back := zero + roundi((begins[p] + hours[p]) * 6.0) + _r.randi() % 20; off = maxi(off, _free)
		l.append_array([off, w, by, one])
		if r >= DAY and kind[w] != GATE and hours[p] >= 70 and _r.randf() < rule.lunch: var e := _one_of(EAT, w, 400.0, _r); if e >= 0 and far(w, e) < 900: var z := zero + roundi((begins[p] + hours[p] * 0.45) * 6.0); var f := takes(w, e, FOOT); if z > off + one + 30: l.append_array([z, e, FOOT, f, z + f + 25, w, FOOT, f])
		back = mini(maxi(back, l[-4] + l[-1] + 20), zero + 1440 + DAWN - one - 5); l.append_array([back, h, by, one]); _free = back + one + 15
	elif goes: _who = "home"
	return l

## What somebody does on this day, always the same: [leaves at, goes to, how, minutes it takes, ...], ends at home.
func plan(p: int, n: int) -> PackedInt32Array:
	_alone()
	var l := PackedInt32Array(); var r := role[p] if p < size else AWAY # back in time, before they came
	if r >= GONE: return l
	var e := evening(p, n); var zero := n * 1440; var h := home[p]; var trip := PackedInt32Array([e[0], e[1], e[2], e[3], e[4], h, e[2], e[3]]) if e else l
	if r == SMALL: return trip # goes out only with the family
	l = _job(p, n); var free := _free; var q := _day(n); var rule: Dictionary = d.day; var until := zero + 1440 + DAWN
	if e and l.is_empty() and e[0] < zero + 900: l = trip; free = e[4] + e[3] + 20; trip = PackedInt32Array()
	elif e: until = e[0] - 10
	var often: Array = rule.errands[_who]
	for k in 2:
		if _r.randf() > often[k]: break
		var z := zero + roundi((_r.randf_range(7.5, 12.0) if k == 0 and _r.randf() < 0.5 else _r.randf_range(16.0, 20.0)) * 60.0) if free < zero + 600 else free + _r.randi() % 75
		z = maxi(z, free); if z > zero + 21 * 60: break
		if _wet(q, z, zero, _r): break
		var to := _some(_goes_to[_r.rand_weighted(_goes[q[0]])], h); if to < 0: break
		var by := FOOT if far(h, to) < 900 else TWO if own[p] == 1 else CAR if own[p] == 2 else AUTO; var one := takes(h, to, by); var stay := roundi(_r.randf_range(rule.stay[0], rule.stay[1]) * 60.0)
		if z + one * 2 + stay > until: break
		l.append_array([z, to, by, one, z + one + stay, h, by, one]); free = z + one * 2 + stay + 15
	l.append_array(trip); return l
func _wet(q: Array, z: int, zero: int, r: RandomNumberGenerator) -> bool: # does the rain keep somebody at home?
	var wet: float = q[2][mini((z - zero) / 60, 29)]; var dry := r.randf(); for m: Array in d.day.rain: if wet >= m[0] and dry > m[1]: return true
	return false

# ---- going out: to eat, to a club, to the cinema, out of the city for a day; other on a Friday than on a Tuesday
## A household decides together: all who are free go, those who drive take the others along, and small children never go without a grown-up. The numbers stand in data/traffic/people.json, "out".
var _all := {} ## kind -> places
var _fam := {} ## household and day -> { person: [leaves at, place, how, minutes, goes home at, with whom or -1] }
var _e := RandomNumberGenerator.new()
static func week(n: int) -> int: return posmod(n + 2, 7) ## 0 Monday, 6 Sunday; 1 January 2025 was a Wednesday
func _week(n: int) -> int: return 6 if _day(n)[0] == 2 else week(n)
static func _mix(a: int, b: int) -> float: # a dice that costs nothing: always the same for the same two numbers
	var v := (a * 0x9E3779B1 ^ b * 0x85EBCA77) & 0xFFFFFFFF; v ^= v >> 15; v = v * 0x2C1B3C6D & 0xFFFFFFFF; v ^= v >> 12; v = v * 0x297A2D39 & 0xFFFFFFFF; v ^= v >> 15; return v / 4294967296.0
func _one_of(k: int, from: int, reach: float, r: RandomNumberGenerator) -> int:
	var l: PackedInt32Array = _all[k]; if l.is_empty(): return -1
	var w := PackedFloat32Array(); w.resize(l.size()); for i in l.size(): w[i] = exp(-far(from, l[i]) / reach) + 1e-9
	return l[r.rand_weighted(w)]
func evening(p: int, n: int) -> Array:
	_alone()
	if p >= size or role[p] >= GONE: return []
	var h := house[p]; var key := h << 20 | n; var o: Dictionary = d.out; var w := _week(n)
	var f: Dictionary = _fam.get(key, {}); if f.is_empty() and not _fam.has(key):
		var dice := _mix(h, n * 3 + 1); var eats: float = o.family * o.week[w]; var film: float = eats + o.film * o.week[w]; var trip: float = film + o.trip[w]
		if dice < trip: f = _family(h, n, EAT if dice < eats else FILM if dice < film else GATE); if _fam.size() > 30000: _fam.clear()
		if dice < trip: _fam[key] = f
	return f[p] if f.has(p) else _friends(p, n, w) if role[p] >= COLLEGE else []
func _family(h: int, n: int, what: int) -> Dictionary:
	var out := {}; var zero := n * 1440; var q := _day(n); _e.seed = h * 7368787 + n * 104729; var noon: bool = q[0] > 0 and _e.randf() < 0.3
	var z := zero + roundi(60.0 * (_e.randf_range(9.0, 11.0) if what == GATE else _e.randf_range(17.5, 19.0) if what == FILM else _e.randf_range(12.4, 13.4) if noon else _e.randf_range(19.3, 21.0))); var stay := roundi(60.0 * (_e.randf_range(5.0, 8.0) if what == GATE else _e.randf_range(2.6, 3.0) if what == FILM else _e.randf_range(0.8, 1.7)))
	if _wet(q, z, zero, _e): return out
	var adults := PackedInt32Array(); var kids := PackedInt32Array(); var place_ := -1
	for p in members[h]:
		var r := role[p]; if r >= GONE: continue
		if r != SMALL: var l := _job(p, n); if not l.is_empty() and (_free > z or z < zero + 900): continue # at work, or not back yet
		if age_on(p, n) >= 18.3: adults.append(p)
		else: kids.append(p)
	if adults.is_empty() or what == GATE and own[adults[0]] == 0: return out
	place_ = _one_of(what, home[adults[0]], 1100.0 if what == EAT else 2500.0, _e); if place_ < 0: return out
	var from := home[adults[0]]; var near_: bool = far(from, place_) < 900.0; var cars := range(adults.size()).filter(func(i: int) -> bool: return own[adults[i]] == 2); var auto := false
	var two := range(adults.size()).filter(func(i: int) -> bool: return own[adults[i]] == 1); if cars.is_empty(): auto = two.size() < kids.size() or two.size() * 2 < adults.size() + kids.size() # not everybody has a seat
	if what == GATE and auto: return out
	if auto and kids.size() > adults.size() * 2: near_ = true
	var lead_ := -1; var seats := 0; var line := PackedInt32Array(); var i := 0; var j := 0 # one who drives, then the children, then the others
	if near_: line = adults + kids
	else:
		while i < adults.size() or j < kids.size():
			if i < adults.size(): line.append(adults[i]); i += 1
			for k in 1 if cars.is_empty() and not auto else 2: if j < kids.size(): line.append(kids[j]); j += 1
	for p in line:
		var by := FOOT
		if near_: by = WITH if role[p] == SMALL else FOOT; lead_ = adults[0]
		elif seats > 0: by = WITH; seats -= 1
		elif age_on(p, n) < 18.3: return {} # a child without a seat: they stay at home
		else: by = AUTO if auto else CAR if own[p] == 2 else TWO if own[p] == 1 else AUTO; seats = 4 if by == CAR else 1 if by == TWO else 2; lead_ = p
		var one := takes(from, place_, by if by != WITH else out[lead_][2]); out[p] = [z, place_, by, one, mini(z + one + stay, zero + 1440 + DAWN - one - 5), lead_ if by == WITH else -1]
	return out
## A grown-up goes out with friends, who come from elsewhere. Nobody who has been in a club drives.
func _friends(p: int, n: int, w: int) -> Array:
	var dice := _mix(p, n * 3 + 2); var o: Dictionary = d.out; var c: Dictionary = o.club; if dice > 0.5: return [] # most days for most people
	var goer: bool = _mix(p, 77) < c.goers; var a := age_on(p, n); if a < 18.3 or a > 75.0: return []
	var club: float = c.week[w] if goer and a >= c["from"] and a < c.to + 1.0 else 0.0; var eats: float = club + o.friends * o.week[w] * (1.6 if a < 35.0 else 0.75); if dice > eats: return []
	for k in members[house[p]]: if role[k] == SMALL and not Array(members[house[p]]).any(func(g: int) -> bool: return g != p and role[g] > COLLEGE and role[g] < GONE): return [] # nobody else is there for the child
	var l := _job(p, n); var free := _free; var zero := n * 1440; var what := BAR if dice < club else EAT; _e.seed = p * 9176263 + n * 31337
	var z := zero + roundi(60.0 * (_e.randf_range(20.4, 22.0) if what == BAR else _e.randf_range(19.2, 21.0))); if not l.is_empty() and free > z or _wet(_day(n), z, zero, _e): return []
	var to := _one_of(what, home[p], 2500.0 if what == BAR else 1500.0, _e); if to < 0: return []
	var by := FOOT if far(home[p], to) < (600.0 if what == BAR else 900.0) else AUTO if what == BAR or own[p] == 0 else CAR if own[p] == 2 else TWO; var one := takes(home[p], to, by); var last: float = c.until[1 if w in [4, 5] else 0]
	return [z, to, by, one, maxi(z + one + 45, zero + roundi(60.0 * _e.randf_range(last - 1.6, last))) if what == BAR else z + one + roundi(60.0 * _e.randf_range(0.8, 1.9)), -1]
## Who takes this person along on a trip of this day. -1: nobody
## Those who are with this person now on the way to a place or home, without p: [[who, how], ...]
func along(p: int) -> Array:
	var n := floori((now - DAWN) / 1440.0); var e := evening(p, n); var l := []; if e.is_empty() or now < e[0] - 5 or now > e[4] + e[3] + 60 or now > e[0] + e[3] + 30 and now < e[4] - 5: return l
	for q in members[house[p]]: if q != p: var g := evening(q, n); if g and g[0] == e[0] and g[1] == e[1] and _fam.get(house[p] << 20 | n, {}).has(q): l.append([q, g[2], g[5]])
	return l
func lead(p: int, minute: int) -> int: var e := evening(p, floori((minute - DAWN) / 1440.0)); return e[5] if e else -1

## Where they are at this minute, and when they have something to do again.
func _be(p: int, m: int) -> void:
	near.erase(p) # that was the trip before
	if _in[p]: inside[_in[p] - 1] -= 1; _in[p] = 0
	var n := floori((m - DAWN) / 1440.0); var l := plan(p, n); var from := home[p]
	for i in range(0, l.size(), 4):
		if m < l[i]:
			at[p] = from; trips.erase(p); _later(p, l[i]); if kind[from] >= EAT: _in[p] = kind[from] - EAT + 1; inside[_in[p] - 1] += 1
			return
		if m < l[i] + l[i + 3]: var t := Trip.new(); t.a = from; t.b = l[i + 1]; t.t = l[i]; t.how = l[i + 2]; t.long = l[i + 3]; left += int(not trips.has(p)); trips[p] = t; at[p] = t.b; _later(p, t.t + t.long); return
		from = l[i + 1]
	came += int(trips.has(p)); at[p] = home[p]; trips.erase(p); l = plan(p, n + 1); _later(p, l[0] if l else (n + 2) * 1440 + DAWN)
func _later(p: int, m: int) -> void:
	if not _due.has(m): _due[m] = PackedInt32Array()
	_due[m].append(p); _then[p] = m
## When does this one leave next?
func next(p: int, m: int) -> int:
	for n in range(floori((m - DAWN) / 1440.0), floori((m - DAWN) / 1440.0) + 8): var l := plan(p, n); for i in range(0, l.size(), 4): if l[i] >= m: return l[i]
	return m + 1440

## The whole city at this minute, beside the game on another processor core.
func start(m: int) -> void:
	wait(); live(floori((m - DAWN) / 1440.0)); for p: int in drawn.keys(): if p >= size: drawn.erase(p)
	_in.resize(size); _in.fill(0); inside = [0, 0, 0]; _due.clear(); trips.clear(); near.clear(); _keys.clear(); _m = m; _k = 0; now = m
	_task = WorkerThreadPool.add_task(func() -> void: for p in size: _be(p, m); _m = m + 1)
func ready() -> bool:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task): wait()
	return _task < 0 and now >= 0.0
## Plans are made with things there is only one of (_r, _who, _fam). While the other core makes them, nobody else may: the game waits until it is ready.
func _alone() -> void: if _task >= 0 and OS.get_thread_caller_id() == OS.get_main_thread_id(): wait()
func wait() -> void: if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task); _task = -1

## The city lives on until this hour of the year. most: microseconds it may take now; what is left is done in the next pictures.
func run_to(hour: float, most := 1500) -> void:
	var to := hour * 60.0
	if now >= 0.0 and not ready(): return
	if now < 0.0 or to < now - 2.0 or to - _m > 1500.0: start(int(to)); return
	now = to; var t0 := Time.get_ticks_usec(); var end := int(to)
	while _m <= end:
		if _k == 0 and posmod(_m, 1440) == DAWN: for p in live(_m / 1440): if not drawn.has(p): _be(p, _m)
		var l: PackedInt32Array = _due.get(_m, PackedInt32Array())
		while _k < l.size():
			var p := l[_k]; _k += 1
			if _then[p] != _m or drawn.has(p): continue # has been drawn in the meantime; or is drawn now and gets its turn when that ends
			_be(p, _m)
			if _k % 16 == 0 and Time.get_ticks_usec() - t0 > most: ms = lerpf(ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.05); return
		_due.erase(_m); _m += 1; _k = 0
	ms = lerpf(ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.05)

func draw(p: int) -> void: drawn[p] = true
## Nobody sees them any more, or they are there: from here on their plan holds again.
func release(p: int) -> void: if drawn.erase(p) and p < size and ready(): _be(p, int(now))

# ---- ways
## The lanes from one place to another for a vehicle.
func road(i: int, to: int, round_ := false) -> PackedInt32Array: # round_: it is the same lane, but the place lies behind
	var l := PackedInt32Array([i])
	if i == to and not round_: return l
	for go in 400:
		var k := _drive[i * _n + to]
		if i == to or k == 255: k = 0 # round the block
		i = int(_t.info[i][7][k][0]); l.append(i)
		if i == to: return l
	return PackedInt32Array()
## The way on foot between two points on lanes: [[lane, from, to], ...], along the left kerb of each.
func path(la: int, sa: float, lb: int, sb: float) -> Array:
	if la == lb: return [[la, sa, sb]]
	var best := []; var least := INF
	for e in 2: for f in 2: # over which end of the first street, and into which end of the last
		var i := int(_t.info[la][1 - e]); var to := int(_t.info[lb][f]); var w := [[la, sa, _t.lanes[la].long if e == 0 else 0.0]]; var far_ := absf(w[0][1] - w[0][2]); var go := 0
		while i != to and go < 300 and far_ < least:
			var k := _foot[i * _j + to]; if k == 255: break
			var o: Array = d.near[i][k]; var on := int(o[1]) if o[1] >= 0 else int(o[2]); var long := _t.lanes[on].long; w.append([on, 0.0, long] if o[1] >= 0 else [on, long, 0.0]); far_ += long; i = int(o[0]); go += 1
		var from := 0.0 if f == 0 else _t.lanes[lb].long; w.append([lb, from, sb]); far_ += absf(from - sb)
		if i == to and far_ < least: least = far_; best = w
	return best
func _walk(la: int, sa: float, lb: int, sb: float) -> Array:
	var w := path(la, sa, lb, sb); var m := 0.0; for q: Array in w: m += absf(q[2] - q[1])
	return [FOOT, maxf(m, 1.0), w]
func _metres(l: PackedInt32Array) -> float:
	var m := 0.0
	for i in l: m += _t.lanes[i].long
	return m
func legs(p: int, t: Trip) -> Array:
	if not t.legs.is_empty(): return t.legs
	var sa := s[t.a] / 10.0; var sb := s[t.b] / 10.0
	if t.how == BUS and bus[p] < d.bus.size():
		var w: Array = d.bus[bus[p]]; var back := t.b == home[p]; var run := int(w[3 if back else 0]); var on := int(w[4 if back else 1]); var off := int(w[5 if back else 2]); var z: Array = _t.buses.stops
		if on >= 0: t.legs.append(_walk(lane[t.a], sa, int(z[on][0]), z[on][1]))
		t.legs.append([BUS, 1500.0, run, on, off])
		if off >= 0: t.legs.append(_walk(int(z[off][0]), z[off][1], lane[t.b], sb))
	elif t.how == FOOT: t.legs = [_walk(lane[t.a], sa, lane[t.b], sb)]
	else: var l := road(lane[t.a], lane[t.b], s[t.b] < s[t.a] + 80); t.legs = [[t.how, maxf(_metres(l), 1.0), l, sa, sb]] if l or t.how == WITH else [_walk(lane[t.a], sa, lane[t.b], sb)]
	return t.legs
## On which leg somebody is by now, and which part of it is done: [leg, 0 to 1]
func leg(p: int, t: Trip) -> Array:
	var l := legs(p, t); var all := 0.0; var each := []
	for q: Array in l: var c: float = q[1] / (d.speed.foot if q[0] == FOOT else 6.0) + (300.0 if q[0] == BUS else 0.0); each.append(c); all += c
	var x_ := clampf((now - t.t) / maxf(t.long, 1), 0.0, 1.0) * all
	for i in l.size():
		if x_ <= each[i] or i == l.size() - 1: return [i, clampf(x_ / each[i], 0.0, 1.0)]
		x_ -= each[i]
	return [0, 0.0]

# ---- who passes near the player
var near := {} ## person -> [FOOT, which piece of the way, metres along that lane] or [how, lanes]
var _keys := []; var _i := 0
## Looks at some of those who are on the way, all of them about once a second.
func look(who: Vector2, reach: float) -> void:
	if not ready(): return
	if _i >= _keys.size():
		_keys = trips.keys(); _i = 0; for p: int in near.keys(): if not trips.has(p) or drawn.has(p): near.erase(p)
	var made := 0
	for go in maxi(20, _keys.size() / 50):
		if _i >= _keys.size() or made > 2: return
		var p: int = _keys[_i]; _i += 1; var t: Trip = trips.get(p)
		if t == null or drawn.has(p): continue
		var a := spot(t.a); var b := spot(t.b)
		if who.distance_to(a) + who.distance_to(b) > a.distance_to(b) * 1.5 + reach * 2.0: near.erase(p); continue
		made += int(t.legs.is_empty()); var l := legs(p, t); var q := leg(p, t); var g: Array = l[q[0]]; near.erase(p)
		if g[0] == FOOT:
			var m: float = maxf(g[1] * q[1] - p % 6 * 0.9, 0.0) # a family walks one behind the other
			for i in g[2].size():
				var w: Array = g[2][i]; var long := absf(w[2] - w[1])
				if m > long and i < g[2].size() - 1: m -= long; continue
				var f: float = move_toward(w[1], w[2], m); if _t._point(_t.lanes[w[0]], f).distance_to(who) < reach: near[p] = [FOOT, i, f, q[0]]
				break
		elif g[0] != BUS and g[0] != WITH: near[p] = [g[0], g[2]]
## Somebody who drives along here at about this time, with a vehicle of this group. -1: nobody
func driver(i: int, m: float, group: String) -> int:
	var by := TWO if group == "two" else AUTO if group == "three" else CAR if group == "car" else NONE; var l := PackedInt32Array()
	if by == NONE or not ready(): return -1
	for p: int in near:
		if near[p][0] != by or not trips.has(p) or drawn.has(p): continue
		var w: PackedInt32Array = near[p][1]; var k := w.rfind(i); if k < 0: continue
		var t: Trip = trips[p]; if (k > 0 or m > s[t.a] / 10.0 + 5.0) and (k < w.size() - 1 or m < s[t.b] / 10.0 - 12.0): l.append(p)
	return l[_t._r.randi() % l.size()] if l else -1
## What they drive: always the same one, with the same number.
static func vehicle(p: int, by: int) -> String: return "auto" if by == AUTO else ["bike", "scooter"][p % 2] if by == TWO else ["hatchback", "sedan", "compact", "saloon", "wagon", "minivan", "mpv"][p % 7]
const LOOKS := 1000 ## the person with this number looks like number 1000 + p of scripts/person.gd, wherever one sees them
func wears(p: int) -> String: return "student" if role[p] == PUPIL else "hospital" if work[p] < kind.size() and kind[work[p]] == HOSPITAL else ""

# ---- beside the road
var _sides := {}
## To the left of a lane: [beside the kerb, where one walks; behind the wall, where the houses will stand]
func side(i: int, m: float) -> Array:
	var p := _t.lanes[i]; m = clampf(m, 0.5, p.long - 0.5); var q := _t._point(p, m); var d := (_t._point(p, m + 0.5) - _t._point(p, m - 0.5)).normalized(); var left := Vector2(d.y, -d.x); var f := q + left * 1.2; var kerb := f; var found := false; var c := _t.city
	for k in 56:
		if c.edge(f.x, f.y, 1) < 0.3: return [kerb, f + left * 1.3]
		if not found: kerb = f; found = c.edge(f.x, f.y) > 0.55
		f += left * 0.25
	return [kerb, kerb + left * 2.5]
## Metres from the lane to where one walks, every 5 m. Where a side street comes in, as far as beside it.
func _off(i: int) -> PackedFloat32Array:
	if not _sides.has(i):
		var l := PackedFloat32Array(); var p := _t.lanes[i]; var n := maxi(1, roundi(p.long / 5.0))
		for k in n + 1: var m := clampf(p.long * k / n, 0.5, p.long - 0.5); l.append(_t._point(p, m).distance_to(side(i, m)[0]))
		var o := l.duplicate(); o.sort(); var most := o[o.size() / 2] + 1.2; for k in l.size(): l[k] = minf(l[k], most)
		_sides[i] = l
	return _sides[i]
## Where one walks along this piece of a lane, against its direction too.
func kerb(i: int, from: float, to: float) -> PackedVector2Array:
	var out := PackedVector2Array(); var l := _off(i); var p := _t.lanes[i]; var n := l.size() - 1; var at_ := [from]; var step := p.long / n
	for k in n + 1: var m := step * (k if to > from else n - k); if (m - from) * (m - to) < 0 and absf(m - from) > 1.5 and absf(m - to) > 1.5: at_.append(m)
	at_.append(to)
	for m: float in at_:
		m = clampf(m, 0.5, p.long - 0.5); var x_ := m / step; var k := clampi(int(x_), 0, n - 1); var d := (_t._point(p, m + 0.5) - _t._point(p, m - 0.5)).normalized(); var q := _t._point(p, m) + Vector2(d.y, -d.x) * lerpf(l[k], l[k + 1], x_ - k)
		if out.size() > 0 and m != to and _t.city.edge(q.x, q.y) < -0.7: continue # in the mouth of a side street: straight over it
		out.append(q)
	return out

# ---- words
func title(p: int) -> String: return "%s %s." % [d.names[p % d.names.size()], "ABCDEFGHJKLMNPRSTUV"[p / 31 % 19]]
func does(p: int) -> String: # who somebody is
	var w: int = kind[work[p]] if work[p] < kind.size() else HOME
	return "has died" if role[p] == GONE else "has moved away" if role[p] == AWAY else "too small to go out alone" if role[p] == SMALL else "goes to school" if role[p] == PUPIL else "goes to college" if role[p] == COLLEGE else "has no work to go to" if role[p] == AT_HOME else "works at home" if how[p] == NONE else "works at a hospital" if w == HOSPITAL else "works outside the city" if w == GATE else "works in " + _t.street(lane[work[p]]) if _t.street(lane[work[p]]) else "works in the city"
func place(p: int, q: int) -> String: # a place, as this person calls it
	if q == home[p]: return "home"
	if q == work[p]: return "school" if role[p] == PUPIL else "college" if role[p] == COLLEGE else "work"
	return ["friends", "work", "the shops", "school", "the hospital", "prayer", "the park", "a place outside the city", "a restaurant", "a club", "the cinema"][kind[q]]
static func clock(m: int) -> String: return "%02d:%02d" % [posmod(m, 1440) / 60, posmod(m, 1440) % 60]
