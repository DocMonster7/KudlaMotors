extends SceneTree
## Finds a flat place for the number plates of every vehicle, in front and behind, and writes it into its file in data/vehicles ("plates"), and the same for its lamps ("lamps").
## Run it again after a model has changed: godot --headless --path . --script res://tools/place_plates.gd
const TWO := ["bike", "scooter"]
const ROWS := ["auto", "lorry", "truck", "van", "bus", "bus-express", "bus-state"] # behind in two rows
## Head lamp and tail lamp of each: metres from the middle, height, width, how high it is. Read off pictures taken straight from in front and from behind. Not 0 from the middle: one on each side.
const LAMPS := { "ambulance": [[0.64, 0.84, 0.2, 0.2], [0.7, 0.6, 0.1, 0.16]], "auto": [[0, 0.6, 0.15, 0.15], [0.45, 0.64, 0.09, 0.1]], "bike": [[0, 0.88, 0.2, 0.16], [0, 0.65, 0.12, 0.1]], "scooter": [[0.1, 0.66, 0.14, 0.06], [0, 0.72, 0.18, 0.05]],
	"bus": [[0.75, 0.87, 0.19, 0.19], [0.98, 1.13, 0.11, 0.2]], "bus-express": [[0.78, 0.87, 0.19, 0.19], [1.03, 1.13, 0.11, 0.22]], "bus-state": [[0.79, 0.87, 0.19, 0.19], [1.05, 1.13, 0.11, 0.22]], "car": [[0.6, 0.87, 0.26, 0.15], [0.68, 1.04, 0.13, 0.14]],
	"compact": [[0.6, 0.87, 0.2, 0.09], [0.63, 1.09, 0.1, 0.2]], "hatchback": [[0.67, 0.83, 0.17, 0.19], [0.64, 0.9, 0.16, 0.16]], "lorry": [[0.6, 0.7, 0.26, 0.12], [0.66, 0.48, 0.16, 0.07]], "minivan": [[0.52, 0.76, 0.18, 0.18], [0.65, 0.69, 0.07, 0.2]],
	"mpv": [[0.68, 0.88, 0.34, 0.13], [0.62, 1.17, 0.42, 0.13]], "police": [[0.58, 0.86, 0.32, 0.15], [0.7, 1.12, 0.13, 0.13]], "saloon": [[0.55, 0.63, 0.36, 0.1], [0.56, 0.68, 0.38, 0.1]], "sedan": [[0.62, 0.71, 0.2, 0.07], [0.57, 0.86, 0.28, 0.12]], "taxi": [[0.62, 0.71, 0.2, 0.07], [0.57, 0.86, 0.28, 0.12]],
	"truck": [[0.53, 0.83, 0.26, 0.18], [0.57, 0.61, 0.24, 0.08]], "van": [[0.6, 0.89, 0.25, 0.15], [0.75, 0.62, 0.1, 0.14]], "wagon": [[0.55, 0.63, 0.36, 0.1], [0.69, 0.72, 0.1, 0.18]] }
func _init() -> void: _go.call_deferred()
func _go() -> void:
	for f in DirAccess.get_files_at("res://data/vehicles"):
		if not f.ends_with(".json"): continue
		var id := f.get_basename(); var v := Vehicle.make(id); root.add_child(v); var tris := PackedVector3Array()
		for m: MeshInstance3D in v._look.find_children("*", "MeshInstance3D", true, false):
			if m in v._plates: continue
			var t := m.transform; var up := m.get_parent(); while up != v._look: t = up.transform * t; up = up.get_parent()
			for p in m.mesh.get_faces(): tris.append(t * p)
		var out := []
		for end: float in [-1.0, 1.0]:
			var top := 0.86 if id == "auto" and end < 0 else 1.25 # under the windscreen
			if id in TWO and end < 0: continue
			var two: bool = id in TWO or (id in ROWS and end > 0); var size := Vector2(0.2, 0.1) if id in TWO else Vector2(0.34, 0.2) if two else Vector2(0.5, 0.12)
			var best := INF; var at: Array = []; var y := 0.32
			while y < minf(top, v.half().y * 0.75):
				var z: Array = []
				for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2.ZERO]: z.append(_hit(tris, c.x * size.x * 0.46, y + c.y * size.y * 0.46, end))
				if z.max() < INF:
					var low: float = (z[0] + z[1]) / 2; var high: float = (z[2] + z[3]) / 2; var tip := atan2(high - low, size.y * 0.92); var mid: float = z.max()
					var bad := absf(z[0] - z[1]) + absf(z[2] - z[3]) + absf(z[4] - (low + high) / 2) * 2; var goal := 0.62 if id in TWO else 0.5 if end < 0 else 0.62
					var cost := bad * 12 + absf(y - goal) * 0.9 + absf(tip) * 0.6 + (v.half().z - mid) * 1.5
					if cost < best: best = cost; at = [0.0, snappedf(y, 0.001), snappedf(end * (mid + 0.012), 0.001), snappedf(size.x, 0.01), snappedf(size.y, 0.01), 0.0 if end > 0 else 180.0, snappedf(clampf(rad_to_deg(tip), -35, 35), 0.1), two]
				y += 0.02
			if at: out.append(at)
		var lamps := []
		for side in 2: # [x, y, z, width, height, 1 in front or 0 behind]
			var l: Array = LAMPS[id][side]; var far := _hit(tris, l[0], l[1], -1.0 if side == 0 else 1.0)
			if far == INF: push_error("%s: nothing where lamp %d should be" % [id, side]); continue
			for x: float in ([0.0] if float(l[0]) == 0.0 else [-l[0], l[0]]): lamps.append([x, l[1], snappedf((far + 0.03) * (-1.0 if side == 0 else 1.0), 0.001), l[2], l[3], 1 - side])
		var s := FileAccess.get_file_as_string("res://data/vehicles/" + f).strip_edges(); var a := s.find(",\n \"plates\"")
		s = (s.substr(0, a) if a >= 0 else s.trim_suffix("}").strip_edges(false)) + ",\n \"plates\": %s,\n \"lamps\": %s\n}\n" % [JSON.stringify(out), JSON.stringify(lamps)]; var w := FileAccess.open("res://data/vehicles/" + f, FileAccess.WRITE); w.store_string(s); w.close(); print(id, " ", out, " ", lamps); v.free()
	quit()
## How far out is the outside of it, seen from in front (-1) or from behind (1)?
func _hit(t: PackedVector3Array, x: float, y: float, end: float) -> float:
	var far := -INF
	for i in range(0, t.size(), 3):
		var a := t[i]; var b := t[i + 1]; var c := t[i + 2]
		if maxf(a.x, maxf(b.x, c.x)) < x or minf(a.x, minf(b.x, c.x)) > x or maxf(a.y, maxf(b.y, c.y)) < y or minf(a.y, minf(b.y, c.y)) > y: continue
		var d := (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
		if absf(d) < 1e-9: continue
		var u := ((x - a.x) * (c.y - a.y) - (c.x - a.x) * (y - a.y)) / d; var w := ((b.x - a.x) * (y - a.y) - (x - a.x) * (b.y - a.y)) / d
		if u >= 0 and w >= 0 and u + w <= 1: far = maxf(far, end * (a.z + u * (b.z - a.z) + w * (c.z - a.z)))
	return far if far > -INF else INF
