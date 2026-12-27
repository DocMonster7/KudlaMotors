class_name Signals
extends Node3D
## Traffic lights, only where they really work (data/traffic/rules.json says which and where that is known from). Arms that lie opposite each other have green together (IRC:93-1985: as few phases as possible), then the next,
## the longer the more vehicles the traffic of the city sends there. At night amber blinks and the usual rules hold.
const COLORS := [Color("ff2a1f"), Color("ffb000"), Color("28e070")]
var all: Array[Dictionary] = [] ## of each junction: name, works, arms, now (whose turn), left (seconds), state (0 green, 1 amber, 2 all red)
var by_day := true
var _arm := {} ## lane -> [junction, arm]
var _t: Traffic
var _lit: Array[StandardMaterial3D] = []
var _dark := StandardMaterial3D.new()
var _blink := 0.0
var _rule: Dictionary

func _init(t: Traffic) -> void:
	_t = t; _rule = t.flow.d.signals; _dark.albedo_color = Color("2b2b2e")
	for c: Color in COLORS: var m := StandardMaterial3D.new(); m.albedo_color = c; m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = 1.6; _lit.append(m)

func _ready() -> void:
	for q: Array in _rule.at:
		var mid := Vector2(q[0], -q[1]); var inside := {}; var arms: Array[Dictionary] = []
		for i in _t.lanes.size():
			if _t.lanes[i].p[-1].distance_to(mid) < q[2]: inside[int(_t.info[i][1])] = true
			if _t.lanes[i].p[0].distance_to(mid) < q[2]: inside[int(_t.info[i][0])] = true
		for i in _t.lanes.size(): # the lanes that come in from outside, those from one side together
			if not inside.has(int(_t.info[i][1])) or inside.has(int(_t.info[i][0])): continue
			var p := _t.lanes[i].p; var way := (p[-1] - p[-2]).normalized(); var at := -1
			for k in arms.size(): if absf(arms[k].way.angle_to(way)) < 0.6 and arms[k].end.distance_to(p[-1]) < 22: at = k
			if at < 0: at = arms.size(); arms.append({ "way": way, "end": p[-1], "lanes": [], "lamps": [], "post": p[-1] })
			arms[at].lanes.append(i)
			if q[4]: _arm[i] = [all.size(), at]
		var phase := PackedInt32Array(); var phases := 0
		for k in arms.size():
			var with := -1
			for o in k: if absf(absf(arms[o].way.angle_to(arms[k].way)) - PI) < 0.7 and phase.count(phase[o]) == 1: with = phase[o]
			if arms.size() < 3: with = -1
			if with < 0: with = phases; phases += 1
			phase.append(with)
		all.append({ "name": q[3], "works": bool(q[4]), "arms": arms, "phase": phase, "phases": phases, "now": 0, "left": 5.0, "age": 0.0, "state": 0 })
		for a in arms: _post(a)
	for s in all: _show(s)

func _post(a: Dictionary) -> void: # on the left, behind the edge of the street
	var p: Vector2 = a.end; var best := INF
	for i: int in a.lanes: for back in range(0, 24, 2): # where the junction is wide the edge is far: then a little before it
		var l: Traffic.Path = _t.lanes[i]; var s := maxf(l.long - back, 1.0); var at := _t._point(l, s); var way := (at - _t._point(l, s - 1.0)).normalized(); var side := Vector2(way.y, -way.x); var q := at
		for k in 60: # behind the kerb, in front of the houses
			var next := q + side * 0.2
			if _t.city.edge(q.x, q.y) > 0.7 or _t.city.edge(next.x, next.y, 1) < 0.12: break
			q = next
		var far := q.distance_to(at) + back * 0.6 + (0.0 if _t.city.edge(q.x, q.y) > 0.1 else 50.0)
		if far < best: best = far; p = q
	a.post = p
	var n := Node3D.new(); add_child(n); n.position = _t.city.on_ground(p.x, p.y); n.rotation.y = atan2(a.way.x, a.way.y) + PI # its face looks at those who come
	var grey := StandardMaterial3D.new(); grey.albedo_color = Color("5b6168")
	var add := func(mesh: Mesh, at: Vector3, m: Material) -> MeshInstance3D: var o := MeshInstance3D.new(); o.mesh = mesh; o.position = at; o.material_override = m; o.visibility_range_end = 260; n.add_child(o); return o
	var pole := CylinderMesh.new(); pole.top_radius = 0.06; pole.bottom_radius = 0.08; pole.height = 3.4; pole.radial_segments = 8; add.call(pole, Vector3(0, 1.7, 0), grey)
	var box := BoxMesh.new(); box.size = Vector3(0.36, 1.05, 0.24); add.call(box, Vector3(0, 3.6, 0), _dark)
	for i: int in a.lanes: # the stop line: 0.2 m wide in towns (IRC:35-2015, 6.1)
		var l := _t.lanes[i]; var far := l.long - _t.line(i); var at := _t._point(l, far); var w := (at - _t._point(l, far - 1.0)).normalized(); var s := Soup.new(); var o := _t.city.on_ground(at.x, at.y); _t.city._strip(s, at - w.orthogonal() * 1.6, at + w.orthogonal() * 1.6, 0.1, o)
		var m := MeshInstance3D.new(); var q := ArrayMesh.new(); q.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.arrays()); m.mesh = q; m.material_override = _t.city._mats["paint"]; m.position = o; m.visibility_range_end = 200; add_child(m)
	for k in 3: var b := SphereMesh.new(); b.radius = 0.13; b.height = 0.2; b.radial_segments = 12; b.rings = 6; a.lamps.append(add.call(b, Vector3(0, 3.92 - k * 0.32, 0.12), _dark))

func keep() -> Array: return all.map(func(s: Dictionary) -> Array: return [s.now, s.left, s.age, s.state])
func again(l: Array) -> void:
	if l.size() != all.size(): return
	for i in l.size(): var s := all[i]; if s.works and l[i] is Array and l[i].size() == 4 and int(l[i][0]) < s.phases: s.now = maxi(0, int(l[i][0])); s.left = float(l[i][1]); s.age = float(l[i][2]); s.state = clampi(int(l[i][3]), 0, 2); _show(s)

## Must whoever comes along this lane stop at its end?
func red(lane: int) -> bool:
	if not by_day or not _arm.has(lane): return false
	var q: Array = _arm[lane]; var s := all[q[0]]; return s.now != s.phase[q[1]] or s.state > 0

## Seconds since the light of this lane last changed.
func age(lane: int) -> float: return all[_arm[lane][0]].age

func _shares(s: Dictionary) -> PackedFloat32Array:
	var y := PackedFloat32Array(); y.resize(s.phases)
	for k in s.arms.size():
		var v := 0.0
		for i: int in s.arms[k].lanes: v += _t.flow.coming(i) / s.arms[k].lanes.size() / _rule.saturation
		y[s.phase[k]] = maxf(y[s.phase[k]], v) # of two arms that have green together the busier one counts
	return y
## How full the junction is: vehicles that come / vehicles that can pass (IRC:93-1985). Above about 0.9 queues grow, whatever the lights do.
func load_of(s: Dictionary) -> float:
	var sum := 0.0
	for v in _shares(s): sum += v
	return sum
func _green(s: Dictionary) -> float: # IRC:93-1985, the formula of Webster: the more comes, the longer the round, 120 s at most
	var y := _shares(s); var sum := 0.0; var lost: float = s.phases * (_rule.amber + _rule.all_red)
	for v in y: sum += v
	var round_ := minf(ceilf((1.5 * lost + 5.0) / maxf(1.0 - sum, 0.05) / 5.0) * 5.0, _rule.cycle)
	return clampf((round_ - lost) * y[s.now] / maxf(sum, 0.001), _rule.least, _rule.cycle - lost - _rule.least * (s.phases - 1))
## May people step onto a crossing over this lane? In the first 7 seconds after the others have got green; the rest of the time is for walking to the other side and for those who turn (IRC:93-1985, 22.1).
## long: metres to walk. They have to be over before the vehicles get green.
func walk(lane: int, long: float) -> bool: var s := all[_arm[lane][0]]; return red(lane) and s.state == 0 and s.age < 7.0 and waits(lane) > minf(long / 1.2, 25.0)
## Seconds until this lane may drive.
func waits(lane: int) -> float:
	if not red(lane): return 0.0
	var s := all[_arm[lane][0]]; var n := posmod(s.phase[_arm[lane][1]] - s.now, s.phases); if n == 0: return s.left + 1.0 if s.state == 2 else _rule.cycle / 2.0
	return s.left + (n - 1) * 20.0 + (_rule.amber + _rule.all_red if s.state == 0 else 0.0)

func _process(dt: float) -> void:
	var h := fmod(_t.now, 24.0); var day: bool = h >= _rule.by_day[0] and h < _rule.by_day[1]; _blink += dt
	if day != by_day: by_day = day; for s in all: _show(s)
	for s in all:
		if not s.works or s.arms.is_empty(): continue
		if not by_day: for a: Dictionary in s.arms: a.lamps[1].material_override = _lit[1] if fmod(_blink, 1.0) < 0.5 else _dark; continue
		s.left -= dt; s.age += dt
		if s.left > 0: continue
		s.state = (s.state + 1) % 3
		if s.state == 0: s.now = (s.now + 1) % s.phases; s.age = 0.0
		s.left = _green(s) if s.state == 0 else _rule.amber if s.state == 1 else _rule.all_red; _show(s)

func _show(s: Dictionary) -> void:
	for k in s.arms.size():
		var on := -1 if not s.works or not by_day else 0 if s.phase[k] != s.now or s.state == 2 else 1 if s.state == 1 else 2
		for i in 3: s.arms[k].lamps[i].material_override = _lit[i] if i == on else _dark
