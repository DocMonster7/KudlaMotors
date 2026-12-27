class_name Flow
extends RefCounted
## The traffic of the whole city, every road of it, all the time: the same model as tools/traffic.py, which fits it to counts and runs it through a whole year.
## Every road section holds, sends and receives vehicles in steps of 5 seconds. scripts/traffic.gd shows only those near the player, as many as this says.
## What it follows stands in data/traffic/rules.json, with the source of every number.
var d: Dictionary ## data/city/flow.json
var hour := -1.0 ## of the year, 0 = 1 January 0:00
var n := PackedFloat32Array() ## vehicles in each section
var through := PackedFloat32Array() ## vehicles that left it, since somebody last set this to 0
var of := PackedInt32Array() ## lane -> section
var lanes_in := PackedInt32Array() ## how many lanes lie side by side in it
var size := 0
var ms := 0.0 ## what a step takes
var _first := PackedInt32Array(); var _to := PackedInt32Array(); var _turn := {}
var _wait := PackedFloat32Array(); var _share := PackedFloat32Array(); var _quit := PackedFloat32Array(); var _for := -1
var _s0: PackedFloat32Array; var _s1: PackedFloat32Array; var _e0: PackedFloat32Array; var _e1: PackedFloat32Array; var _u0: PackedFloat32Array; var _u1: PackedFloat32Array
var _cap: PackedFloat32Array; var _hold: PackedFloat32Array; var _long: PackedFloat32Array; var _v: PackedFloat32Array
var _went := PackedFloat32Array(); var _ask := PackedFloat32Array(); var _send := PackedFloat32Array()
var _task := -1

func _init(lanes: int) -> void:
	d = JSON.parse_string(FileAccess.get_file_as_string("res://data/city/flow.json"))
	_s0 = d.start; _s1 = d.start_tide; _e0 = d.end; _e1 = d.end_tide; _u0 = d.turn; _u1 = d.turn_tide; _cap = d.cap; _hold = d.hold; _long = d.long; _v = d.speed
	size = _cap.size(); of.resize(lanes)
	for i in d.lanes.size(): lanes_in.append(d.lanes[i].size()); for l: float in d.lanes[i]: of[int(l)] = i
	var f := 0
	for i in size:
		_first.append(f)
		while f < _u0.size() and int(d.from_to[f * 2]) == i: _to.append(int(d.from_to[f * 2 + 1])); _turn[Vector2i(i, _to[f])] = f; f += 1
	_first.append(f)
	for a: PackedFloat32Array in [n, through, _wait, _quit, _ask, _send]: a.resize(size)
	_share.resize(f); _went.resize(f)

## 2025-03-04 -> which day of the year, from 0
func day_of(date: String) -> int: return int((Time.get_unix_time_from_datetime_string(date) - Time.get_unix_time_from_datetime_string(d["from"])) / 86400)
func date_of(h: float) -> Dictionary: return Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_datetime_string(d["from"]) + h * 3600.0))
func _at(h: float) -> int: return posmod(int(h), d.level.size())
func level(h: float) -> float: return d.level[_at(h)] * 1e-5
func rain(h: float) -> float: return d.rain[_at(h)] / 10.0 ## mm in this hour

## The city at this moment, without letting it run up to it: every road as full as its traffic of the hour makes it.
func start(h: float) -> void:
	wait(); hour = h; _hour(_at(h)); var lv := level(h)
	for i in size:
		var q := maxf(0.0, _e0[i] + d.lean[_at(h)] * _e1[i])
		for t in range(_first[i], _first[i + 1]): q += maxf(0.0, _u0[t] + d.lean[_at(h)] * _u1[t])
		n[i] = minf(q * lv / 3600.0 * maxf(_long[i] / _v[i], d.step), _hold[i] * 0.6); _wait[i] = 0.0

## The city as it was left. false: it does not fit.
func again(h: float, full: PackedFloat32Array, waits: PackedFloat32Array) -> bool:
	if full.size() != size or waits.size() != size or not is_finite(h) or h < 0.0: return false
	for i in size: if not (full[i] >= 0.0 and full[i] <= _hold[i] * 2.0 + 1.0 and waits[i] >= 0.0 and is_finite(waits[i])): return false
	wait(); hour = h; _hour(_at(h)); n = full.duplicate(); _wait = waits.duplicate(); return true

## Lets the city run until this hour, beside the game on another processor core.
func run_to(h: float) -> void:
	if hour < 0 or absf(h - hour) > 1.0: start(h); return
	if h - hour < d.step / 3600.0 or (_task >= 0 and not WorkerThreadPool.is_task_completed(_task)): return
	wait(); var steps := mini(int((h - hour) * 3600.0 / d.step), 60); var from := hour; hour += steps * d.step / 3600.0
	_task = WorkerThreadPool.add_task(func() -> void: for k in steps: step(from + k * d.step / 3600.0))
func wait() -> void: if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task); _task = -1

func _hour(h: int) -> void: # the shares at the junctions change with the hour: in the morning more drive towards the middle
	if _for == h: return
	_for = h; var le: float = d.lean[h]
	for l in size:
		var e := maxf(0.0, _e0[l] + le * _e1[l]); var s := e
		for t in range(_first[l], _first[l + 1]): _share[t] = maxf(0.0, _u0[t] + le * _u1[t]); s += _share[t]
		for t in range(_first[l], _first[l + 1]): _share[t] /= s
		_quit[l] = e / s

func step(at: float) -> void:
	var t0 := Time.get_ticks_usec(); var h := _at(at); _hour(h); var le: float = d.lean[h]; var lv: float = d.level[h] * 1e-5 * d.step / 3600.0; var c: float = d.less[h] * d.step / 3600.0; var v: float = d.slow[h] * d.step; var dt: float = d.step
	_ask.fill(0.0)
	for l in size:
		var s := minf(n[l] * minf(1.0, _v[l] * v / _long[l]), _cap[l] * c); _send[l] = s
		for t in range(_first[l], _first[l + 1]): var w := s * _share[t]; _went[t] = w; _ask[_to[t]] += w
	for l in size: _ask[l] = minf(1.0, minf(_cap[l] * c * 1.3, maxf(0.0, _hold[l] - n[l]) * minf(1.0, 5.0 * dt / _long[l])) / _ask[l]) if _ask[l] > 0.0 else 1.0
	for l in size:
		var g := _send[l] * _quit[l]
		for t in range(_first[l], _first[l + 1]): var w := _went[t] * _ask[_to[t]]; _went[t] = w; g += w
		_send[l] = g
	for l in size: n[l] -= _send[l]; through[l] += _send[l]
	for t in _went.size(): n[_to[t]] += _went[t]
	for l in size: var w := _wait[l] + maxf(0.0, _s0[l] + le * _s1[l]) * lv; var x := minf(w, maxf(0.0, _hold[l] * 0.85 - n[l])); _wait[l] = w - x; n[l] += x
	ms = lerpf(ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.1)

## Vehicles on one metre of this lane.
## (A section that one drives through in less than a step holds its vehicles for the whole step: so many are not there at one time.)
func thick(lane: int) -> float: var s := of[lane]; return n[s] / lanes_in[s] / maxf(_long[s], _v[s] * d.step)
## Vehicles that come along this lane in one second.
func coming(lane: int) -> float: var s := of[lane]; return minf(thick(lane) * _v[s], _cap[s] / 3600.0 / lanes_in[s]) # more than fit through do not come
## How many of those on this lane go on into that one.
func share(lane: int, next: int) -> float: var t: int = _turn.get(Vector2i(of[lane], of[next]), -1); return _share[t] / lanes_in[of[next]] if t >= 0 else 0.0
func total() -> int:
	var s := 0.0
	for x in n: s += x
	return int(s)
