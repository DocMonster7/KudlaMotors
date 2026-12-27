extends SceneTree
## Every vehicle has make, model, colour and a number plate of its own: in the list, on the road and parked. -- --at=x,y another place
var bad := 0
func ok(good: bool, what: String) -> void: print("  ok   " if good else "  FAIL ", what); bad += int(not good)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	Register.take("car"); Register.give_back(0); Register.fresh()
	var numbers := {}; var wrong := 0; var real := 0; var bare := 0; var hire := 0; var kinds := {}
	var form := RegEx.create_from_string("^[A-Z]{2}[0-9]{2}[A-Z]{2}[0-9]{4}$")
	for l: Array in Register.rows:
		numbers[l[0]] = true; kinds[l[1]] = kinds.get(l[1], 0) + 1
		if form.search(l[0]) == null: wrong += 1
		var s: String = l[0].substr(4, 2)
		if not ("I" in s or "O" in s): real += 1
		if not l[2] or not l[3] or not l[4] or not Register.STYLE.has(l[6]): bare += 1
		if l[1] in ["taxi", "auto", "bus", "bus-express", "bus-state", "truck"] and not l[6].ends_with("hire"): hire += 1
	ok(numbers.size() == Register.rows.size() and numbers.size() > 1000, "%d vehicles in the list, no number twice" % numbers.size())
	var most := 0; for p in 150000: for c in 2: var l := Register.row(Register.own(p, c == 1)); most += 1; numbers[l[0]] = true; wrong += int(form.search(l[0]) == null); real += int(not ("I" in l[0].substr(4, 2) or "O" in l[0].substr(4, 2))); hire += int(l[6].ends_with("hire"))
	ok(numbers.size() == Register.rows.size() + most, "150000 people with a two-wheeler and a car each: %d different numbers, none of them in the list" % (numbers.size() - Register.rows.size()))
	ok(wrong == 0, "numbers that are not written as they should be: %d" % wrong)
	ok(real == 0, "numbers that could belong to a real vehicle (no I or O in the letters): %d" % real)
	ok(bare == 0, "vehicles without make, model, colour or sort of plate: %d" % bare)
	ok(hire == 0, "taxis, autos, buses and lorries without a yellow or green plate: %d" % hire)
	for f in DirAccess.get_files_at("res://data/vehicles"):
		if not f.ends_with(".json"): continue
		var id := f.get_basename(); var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles/" + f))
		if not kinds.has(id) or not spec.get("plates") or not spec.get("make") or not spec.get("type"): ok(false, "%s: in the list %d times, %d plates" % [id, kinds.get(id, 0), spec.get("plates", []).size()])
		var l: Array = spec.get("lamps", []); var front := l.filter(func(q: Array) -> bool: return q[5] == 1).size()
		if front == 0 or front == l.size(): ok(false, "%s: %d lamps in front, %d behind" % [id, front, l.size() - front])
	# in the running city
	var m: Node = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.running = true; City.busy = 1.0
	for i in 600: await physics_frame
	var seen := {}; var twice := 0; var none := 0; var other := 0; var n := 0; var parked := 0; var paint := {}
	for v: Vehicle in get_nodes_in_group("vehicles"):
		n += 1
		if v.line < 0: none += 1; print("       no line: ", v.id); continue
		if seen.has(v.line): twice += 1; print("       twice: ", v.title())
		seen[v.line] = true; paint[Register.row(v.line)[4]] = true
		if Register.row(v.line)[1] != v.id: other += 1
		if v._plates.is_empty(): none += 1; print("       no plate: ", v.id)
	for q: Array in m.city._parked.values():
		for l: Array in q[2]:
			parked += 1
			if l[5] < 0: none += 1; continue
			if seen.has(l[5]): twice += 1; print("       twice, parked: ", Register.say(l[5]))
			seen[l[5]] = true; paint[Register.rows[l[5]][4]] = true
			if Register.rows[l[5]][1] != l[0]: other += 1
	var t: Traffic = m.traffic; var l: Array = Register._of.auto; var sat := [0, 0, 0, 0]; var twin := 0 # autos that nobody of the inhabitants has taken
	for line: int in l: var g := t.fares(line, line % 8); sat[g.size()] += 1; for i in g.size(): twin += int(g[i] == line % 8 or g.find(g[i]) != i)
	ok(absf(sat[0] / float(l.size()) - 0.5) < 0.07 and twin == 0, "of %d autos %d are empty, %d with one passenger, %d with two, %d with three; two who look the same %d" % [l.size(), sat[0], sat[1], sat[2], sat[3], twin])
	var autos := 0; var amiss := 0; var busy := 0
	for c: Traffic.Car in t.cars: if c.v.id == "auto" and c.folk_ < 0: autos += 1; busy += int(not c.v._behind.is_empty()); amiss += int(c.v._behind.size() != t.fares(c.v.line, c.v.rider).size())
	ok(autos > 0 and amiss == 0, "%d of %d such autos on the road here carry somebody, wrong %d" % [busy, autos, amiss])
	ok(n > 10 and parked > 10, "%d vehicles on the road and %d parked" % [n, parked])
	ok(none == 0, "without a number: %d" % none); ok(twice == 0, "with a number that another one has too: %d" % twice); ok(other == 0, "with the number of another kind: %d" % other)
	ok(paint.size() >= 6, "%d colours at this place" % paint.size())
	ok(Register._out.size() == seen.size(), "taken in the list %d, really there %d" % [Register._out.size(), seen.size()])
	print("REGISTER failed ", bad); quit(int(bad > 0))
