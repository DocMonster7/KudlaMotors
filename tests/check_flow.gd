extends SceneTree
## Is the traffic model in the game the same as the one of tools/traffic.py, and is it quick enough?   godot --headless --path . --script res://tests/check_flow.gd
var bad := 0
func ok(what: bool, say: String) -> void:
	if not what: bad += 1
	print("  ", "ok   " if what else "FAIL ", say)
func _initialize() -> void:
	var net: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/city/net.json")).lanes; var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/traffic/report.json")).sample
	print("Flow"); var f := Flow.new(net.size()); ok(f.of.size() == net.size() and f.d.level.size() == 8760, "%d sections, %d hours" % [f.size, f.d.level.size()])
	var pairs := 0; for i in net.size(): for t: Array in net[i][7]: pairs += int(f._turn.has(Vector2i(f.of[i], f.of[int(t[0])])))
	ok(pairs == net.reduce(func(a: int, l: Array) -> int: return a + l[7].size(), 0), "every turn of the lanes is known")
	var h0 := f.day_of(s.date) * 24 + int(s.hours[0]); f.start(h0 - 1); f.n.fill(0.0); var per := int(3600 / f.d.step)
	for k in 3 * per: f.step(h0 - 3 + float(k) / per) # like there, from empty streets, three hours before
	f.through.fill(0.0); for k in (int(s.hours[1]) - int(s.hours[0])) * per: f.step(h0 + float(k) / per)
	var off := 0.0; var sum := 0.0
	for i in s.section.size(): off = maxf(off, absf(f.through[int(s.section[i])] - s.through[i]) / maxf(s.through[i], 100.0)); sum += s.through[i]
	ok(sum > 1000 and off < 0.02, "%d roads as in the year run, most difference %.1f %%" % [s.section.size(), off * 100])
	ok(f.ms < 12.0, "a step takes %.1f ms, on another core; six of them a second" % f.ms)
	var a := f.n.duplicate(); f.start(h0 + 3); var x := 0.0; var y := 0.0; for i in f.size: x += a[i]; y += f.n[i]
	ok(absf(x - y) / x < 0.25, "starting at once gives %d vehicles, running up to it %d" % [y, x])
	print("failed ", bad); quit(bad)
