extends SceneTree
## Finds a flat place for the number plates of every vehicle, in front and behind, and writes it into its file in data/vehicles ("plates").
## Run it again after a model has changed: godot --headless --path . --script res://tools/place_plates.gd
const TWO := ["bike", "scooter"]
const ROWS := ["auto", "lorry", "truck", "van", "bus", "bus-express", "bus-state"] # behind in two rows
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
		var s := FileAccess.get_file_as_string("res://data/vehicles/" + f).strip_edges(); var a := s.find(",\n \"plates\"")
		s = (s.substr(0, a) if a >= 0 else s.trim_suffix("}").strip_edges(false)) + ",\n \"plates\": %s\n}\n" % JSON.stringify(out); var w := FileAccess.open("res://data/vehicles/" + f, FileAccess.WRITE); w.store_string(s); w.close(); print(id, " ", out); v.free()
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
