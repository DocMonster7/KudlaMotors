class_name Signals
extends Node3D
## Traffic lights, only where they really work (data/traffic/rules.json says which and where that is known from). One arm of the junction after the other has green,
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
			if at < 0: at = arms.size(); arms.append({ "way": way, "end": p[-1], "lanes": [], "lamps": [] })
			arms[at].lanes.append(i)
			if q[4]: _arm[i] = [all.size(), at]
		all.append({ "name": q[3], "works": bool(q[4]), "arms": arms, "now": 0, "left": 5.0, "state": 0 })
		for a in arms: _post(a)
	for s in all: _show(s)

func _post(a: Dictionary) -> void: # on the left, behind the edge of the street
	var side: Vector2 = Vector2(a.way.y, -a.way.x); var p: Vector2 = a.end
	for k in 40: if _t.city.edge(p.x, p.y) > 0.7: break; p += side * 0.4
	var n := Node3D.new(); add_child(n); n.position = _t.city.on_ground(p.x, p.y); n.rotation.y = atan2(a.way.x, a.way.y) + PI # its face looks at those who come
	var grey := StandardMaterial3D.new(); grey.albedo_color = Color("5b6168")
	var add := func(mesh: Mesh, at: Vector3, m: Material) -> MeshInstance3D: var o := MeshInstance3D.new(); o.mesh = mesh; o.position = at; o.material_override = m; o.visibility_range_end = 260; n.add_child(o); return o
	var pole := CylinderMesh.new(); pole.top_radius = 0.06; pole.bottom_radius = 0.08; pole.height = 3.4; pole.radial_segments = 8; add.call(pole, Vector3(0, 1.7, 0), grey)
	var box := BoxMesh.new(); box.size = Vector3(0.36, 1.05, 0.24); add.call(box, Vector3(0, 3.6, 0), _dark)
	for k in 3: var b := SphereMesh.new(); b.radius = 0.13; b.height = 0.2; b.radial_segments = 12; b.rings = 6; a.lamps.append(add.call(b, Vector3(0, 3.92 - k * 0.32, 0.12).rotated(Vector3.UP, PI), _dark))

## Must whoever comes along this lane stop at its end?
func red(lane: int) -> bool:
	if not by_day or not _arm.has(lane): return false
	var q: Array = _arm[lane]; var s := all[q[0]]; return s.now != q[1] or s.state > 0

func _green(s: Dictionary) -> float: # by the vehicles that come from there now
	var sum := 0.0; var mine := 0.0
	for k in s.arms.size(): var v := 0.0; for i: int in s.arms[k].lanes: v += _t.flow.coming(i); sum += v; if k == s.now: mine = v
	return clampf(_rule.green * s.arms.size() * mine / maxf(sum, 0.001), _rule.least, _rule.most)

func _process(dt: float) -> void:
	var h := fmod(_t.now, 24.0); var day: bool = h >= _rule.by_day[0] and h < _rule.by_day[1]; _blink += dt
	if day != by_day: by_day = day; for s in all: _show(s)
	for s in all:
		if not s.works or s.arms.is_empty(): continue
		if not by_day: for a: Dictionary in s.arms: a.lamps[1].material_override = _lit[1] if fmod(_blink, 1.0) < 0.5 else _dark; continue
		s.left -= dt
		if s.left > 0: continue
		s.state = (s.state + 1) % 3
		if s.state == 0: s.now = (s.now + 1) % s.arms.size()
		s.left = _green(s) if s.state == 0 else _rule.amber if s.state == 1 else _rule.all_red; _show(s)

func _show(s: Dictionary) -> void:
	for k in s.arms.size():
		var on := -1 if not s.works or not by_day else 0 if k != s.now or s.state == 2 else 1 if s.state == 1 else 2
		for i in 3: s.arms[k].lamps[i].material_override = _lit[i] if i == on else _dark
