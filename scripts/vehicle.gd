class_name Vehicle
extends RigidBody3D
## One vehicle with any number of wheels (three or more, not in one line). Everything that makes it an auto or a bus stands in data/vehicles/<id>.json.
## Pull, gears and drag follow handling.js of Mangaluru in 3D (MIT). Springs and tyres are worked out for each wheel by itself, so a three-wheeler can tip.
const G := 9.81
const LAYER_WORLD := 1
const LAYER_VEHICLE := 2
const LAYER_PERSON := 4
const LAYER_LOOSE := 8

var id := ""
var spec := {}
var wheels: Array[Dictionary] = []
# what the driver asks for
var gas := 0.0       ## -1 (brake, then back) to 1
var turn := 0.0      ## -1 left to 1 right
var handbrake := false
# what comes of it, for the display and the checks
var gear := 0
var speed := 0.0     ## along the vehicle, m/s
var steer := 0.0
var _turn := 0.0
var _gas := 0.0
var _shift := 0.0
var _quiet := 0.0 ## how long it has stood still
var _half := Vector3.ONE
var line := -1 ## which line of the list of all vehicles it is (scripts/register.gd): its make, its paint, its number
var _plates: Array[MeshInstance3D] = []
var _painted: Array[MeshInstance3D] = []
static var _looks := {} ## the material of each kind
var _parts := {} ## wheels of a ready-made model, by name
var _look := Node3D.new() ## everything one sees; on two wheels it leans
var rider := -1 ## which of the eight looks they have
var _rider: Node3D ## somebody of the traffic who sits in it
var _behind: Array[Node3D] = [] ## and whom they take along on the back seat
const HIPS := Vector2(0.38, 0.35) ## of somebody who sits: how far under them the seat is, how far behind them its back
var towed := false ## the traffic moves it along its lane, no physics of its own
var hum := 0.0 ## engine of a vehicle in the traffic, 0 to 1
static var _models := {} ## one mesh for each model, for all vehicles of its kind
var driven := false ## somebody sits in it: the engine is heard
var _engine: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D

static var _still := {}
## For those that only stand there: the whole vehicle as one mesh, half its size, and a box for the physics.
static func still(vehicle_id: String) -> Array:
	if not _still.has(vehicle_id):
		var v := make(vehicle_id); var by := {}
		for m: MeshInstance3D in v._look.find_children("*", "MeshInstance3D", true, false):
			if m in v._plates or m.name in [&"far", &"glass", &"inside"]: continue
			var t := m.transform; var up := m.get_parent(); while up != v._look: t = up.transform * t; up = up.get_parent()
			for i in m.mesh.get_surface_count(): var k: Material = m.material_override if m.material_override else m.mesh.surface_get_material(i); _tool(by, k).append_from(m.mesh, i, t)
		var out := ArrayMesh.new()
		for k: Material in by: by[k].commit(out); out.surface_set_material(out.get_surface_count() - 1, k)
		var more := []
		for g: MeshInstance3D in v._look.find_children("*", "MeshInstance3D", false, false): if g.name in [&"far", &"glass", &"inside"]: var st := SurfaceTool.new(); st.append_from(g.mesh, 0, g.transform); more.append([st.commit(), g.material_override, g.name]) # windows and what is behind them
		var b := BoxShape3D.new(); b.size = Vector3(v._half.x * 2, v._half.y - 0.1, v._half.z * 2); _still[vehicle_id] = [out, v._half, b.get_rid(), b, v.spec.get("plates", []), more]; v.signed_off(); v.free()
	return _still[vehicle_id]

static func plate_at(q: Array) -> Transform3D: return Transform3D(Basis.from_euler(Vector3(deg_to_rad(q[6]), deg_to_rad(q[5]), 0)), Vector3(q[0], q[1], q[2]))
## It becomes one of the vehicles in the list; which one can be said.
func register(which := -1) -> void:
	if which >= 0: signed_off(); line = which; Register.hold(line)
	if line < 0: line = Register.take(id)
	if line < 0: return
	for m in _plates: Register.write(m, line)
	var c := Register.paint(line); for m in _painted: m.set_instance_shader_parameter("paint", c)
func signed_off() -> void:
	if line >= 0: Register.give_back(line); line = -1
func title() -> String: return Register.say(line) if line >= 0 else spec.name
## The material with all colours of this kind.
static func look(which: String, picture: String) -> ShaderMaterial:
	if not _looks.has(which): var k := ShaderMaterial.new(); k.shader = load("res://scripts/vehicle.gdshader"); k.set_shader_parameter("picture", load(picture)); _looks[which] = k
	return _looks[which]

## How dark it is, for the lamps of all vehicles: 0 day, 1 night.
static func night(k: float) -> void:
	_dark = k > 0.02; if _glow_look: _glow_look.set_shader_parameter("night", k)
## Its own lamps: somebody drives it, it brakes.
func lit(on: bool, brakes: bool) -> void:
	var l := Vector2(float(on and _dark), float(brakes))
	if l == _lit: return
	_lit = l
	if _glow: _glow.set_instance_shader_parameter("lamps", l); _glow.visible = l != Vector2.ZERO
var _lit := Vector2.ZERO
var _glow: MeshInstance3D
static var _dark := false
static var _glow_look: ShaderMaterial
static var _glows := {}
func _build_lamps() -> void:
	if not spec.has("lamps"): return
	if not _glow_look: _glow_look = ShaderMaterial.new(); _glow_look.shader = load("res://scripts/lamps.gdshader")
	if not _glows.has(id):
		var t := SurfaceTool.new(); t.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q: Array in spec.lamps: # [x, y, z, width, height, 1 in front or 0 behind]
			var out := 1.0 if q[5] < 0.5 else -1.0; var w := Vector2(q[3], q[4]); var all := w + Vector2.ONE * 0.36
			for k: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				t.set_normal(Vector3(0, 0, out)); t.set_uv((k + Vector2.ONE) / 2); t.set_uv2(w / all); t.set_color(Color(q[5], 0, 0)); t.add_vertex(Vector3(q[0] + out * k.x * all.x / 2, q[1] + k.y * all.y / 2, q[2]))
		_glows[id] = t.commit()
	_glow = MeshInstance3D.new(); _glow.mesh = _glows[id]; _glow.material_override = _glow_look; _glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _glow.visibility_range_end = 260; _glow.visible = false; _look.add_child(_glow)

static func _tool(by: Dictionary, k: Material) -> SurfaceTool:
	if not by.has(k): by[k] = SurfaceTool.new(); by[k].begin(Mesh.PRIMITIVE_TRIANGLES)
	return by[k]

static func make(vehicle_id: String) -> Vehicle:
	var v := Vehicle.new()
	v.id = vehicle_id
	v.spec = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles/%s.json" % vehicle_id))
	v._build()
	return v

func _build() -> void:
	name = id
	mass = spec.mass_kg
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(spec.centre_of_mass[0], spec.centre_of_mass[1], spec.centre_of_mass[2])
	solid(true)
	continuous_cd = true
	can_sleep = false
	linear_damp_mode = DAMP_MODE_REPLACE; linear_damp = 0.0 # Godot adds a drag of its own if nobody says no
	angular_damp_mode = DAMP_MODE_REPLACE; angular_damp = 0.05
	var skin := PhysicsMaterial.new()
	skin.friction = 0.25
	skin.bounce = 0.05
	physics_material_override = skin
	var box := AABB()
	for s in spec.solid:
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(s[0], s[1], s[2])
		c.shape = b
		c.position = Vector3(s[3], s[4], s[5])
		add_child(c)
		box = box.merge(AABB(c.position - b.size / 2, b.size))
	_half = Vector3(box.size.x / 2, box.end.y, box.size.z / 2)
	add_child(_look)
	if spec.has("model"): _build_model()
	for l in spec.get("look", []):
		Style.add(_look, Style.block(Vector3(l[0], l[1], l[2]), l[6], l[7], l[8]), l[9], Vector3(l[3], l[4], l[5]))
	_build_wheels()
	for q: Array in spec.get("plates", []): # [x, y, z, width, height, turned round the upright axis, tipped back, in two rows]
		var m := Register.plate(Vector2(q[3], q[4]), q[7]); m.transform = plate_at(q); _look.add_child(m); _plates.append(m)
	_build_lamps()
	register()
	_engine = _sound(spec.sound.file)
	_skid = _sound("res://sounds/skid.ogg")

## A model from a kit: it looks along +z, so it is turned round. Its wheels are taken off and go on ours, which spring, steer and roll.
func _build_model() -> void:
	if not _models.has(id):
		var n: Node3D = load(spec.model.file).instantiate()
		var parts := {}
		for w in spec.wheels:
			if not w.has("part"): continue
			var q: MeshInstance3D = n.find_child(w.part, true, false)
			parts[w.part] = q.mesh if spec.model.has("picture") else Style.in_one([[q.mesh, Transform3D()]]); q.get_parent().remove_child(q); q.free()
		var all := []
		for q: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var t := q.transform; var up := q.get_parent()
			while up is Node3D and up != n: t = up.transform * t; up = up.get_parent()
			all.append([q.mesh, t])
		_models[id] = { "body": all[0][0] if spec.model.has("picture") else Style.in_one(all), "parts": parts }
		n.free()
	_parts = _models[id].parts
	var m := MeshInstance3D.new()
	m.mesh = _models[id].body
	m.transform = Transform3D(Basis(Vector3.UP, PI).scaled(_size("scale")), Vector3.ZERO)
	if spec.has("cabin"):
		var c := Cabin.of(id, spec, m.mesh); m.mesh = c.shell
		for q: Array in [["far", c.glass, look(id, spec.model.picture), m.transform], ["glass", c.glass, Cabin.look("glass"), m.transform], ["inside", c.inside, Cabin.look("inside"), Transform3D()]]:
			var g := MeshInstance3D.new(); g.name = q[0]; g.mesh = q[1]; g.material_override = q[2]; g.transform = q[3]; _look.add_child(g)
			if q[0] == "far": g.visibility_range_begin = Cabin.FAR
			else: g.visibility_range_end = Cabin.FAR; g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if spec.has("deck"):
		var c := Deck.of(id, spec, m.mesh); m.mesh = c.shell
		for q: Array in [["far", c.far, look(id, spec.model.picture), m.transform], ["glass", c.glass, Cabin.look("glass"), m.transform], ["inside", c.inside, Cabin.look("inside"), Transform3D()]]:
			var g := MeshInstance3D.new(); g.name = q[0]; g.mesh = q[1]; g.material_override = q[2]; g.transform = q[3]; _look.add_child(g)
			if q[0] == "far": g.visibility_range_begin = Deck.FAR
			else: g.visibility_range_end = Deck.FAR; g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if spec.model.has("picture"): m.material_override = look(id, spec.model.picture); _painted.append(m)
	_look.add_child(m)

## The model is stretched to the size of the real vehicle: size_m in its file. Wheels stay round.
func _size(which: String) -> Vector3:
	var k: Array = spec.model.get(which, [1, 1, 1])
	return Vector3(k[0], k[1], k[2])

func _sound(file: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var s: AudioStreamOggVorbis = load(file)
	s.loop = true
	p.stream = s
	p.unit_size = 6.0; p.max_distance = 80.0; p.volume_db = -60.0
	add_child(p)
	return p

func _process(dt: float) -> void:
	if spec.has("leans") and not towed: _look.rotation.z = lerpf(_look.rotation.z, clampf(atan(speed * angular_velocity.y / G), -0.75, 0.75), 1.0 - exp(-dt * 9.0))
	var on := driven or hum > 0.0
	if on and not _engine.playing: _engine.play(); _skid.play()
	if not on and _engine.playing and _engine.volume_db < -50.0: _engine.stop(); _skid.stop()
	var revs := clampf(absf(speed) / spec.gear_top_speeds_mps[gear], 0.0, 1.05)
	_engine.pitch_scale = lerpf(_engine.pitch_scale, spec.sound.pitch * (0.55 + 0.75 * revs + 0.15 * _gas), 1.0 - exp(-dt * 10.0))
	_engine.volume_db = move_toward(_engine.volume_db, (-14.0 + 8.0 * _gas) if driven else -24.0 + 6.0 * hum if on else -60.0, 90.0 * dt)
	var slide := 0.0
	for w in wheels: if w.on and w.load > 0.0: slide = maxf(slide, w.slide)
	_skid.volume_db = move_toward(_skid.volume_db, linear_to_db(clampf((slide - 1.2) / 4.0, 0.001, 0.4)) if driven and not towed else -60.0, 120.0 * dt)

## How the weight rests on the wheels: load = a + b x + c z, so that forces and moments round the centre of mass cancel out. Works for three wheels and for ten.
func _build_wheels() -> void:
	var n := 0.0; var sx := 0.0; var sz := 0.0; var sxx := 0.0; var szz := 0.0; var sxz := 0.0
	for w in spec.wheels:
		var x: float = w.at[0] - center_of_mass.x
		var z: float = w.at[1] - center_of_mass.z
		n += 1; sx += x; sz += z; sxx += x * x; szz += z * z; sxz += x * z
	var m := Basis(Vector3(n, sx, sz), Vector3(sx, sxx, sxz), Vector3(sz, sxz, szz))
	var k := m.inverse() * Vector3(mass * G, 0, 0)
	var omega: float = TAU * spec.spring_hz
	var sag := G / (omega * omega)
	var driven := 0
	for w in spec.wheels: driven += int(w.get("drives", false))
	for w in spec.wheels:
		var load: float = k.x + k.y * (w.at[0] - center_of_mass.x) + k.z * (w.at[1] - center_of_mass.z)
		assert(load > 0, "%s: a wheel carries no weight, move the centre of mass" % id)
		var hub := Node3D.new()
		hub.position = Vector3(w.at[0], w.radius, w.at[1]) # its place at rest; vehicles of the traffic have no springs that would put it there
		_look.add_child(hub)
		var roll := Node3D.new()
		hub.add_child(roll)
		if w.has("part"):
			var own := MeshInstance3D.new()
			own.mesh = _parts[w.part]
			own.transform = Transform3D(Basis(Vector3.UP, PI).scaled(_size("wheel_scale")), Vector3(-w.at[0] if w.has("middle") else 0.0, 0, 0))
			if spec.model.has("picture"): own.material_override = look(id, spec.model.picture)
			roll.add_child(own)
		elif not w.has("hidden"): _plain_wheel(roll, w)
		wheels.append({ "at": Vector3(w.at[0], w.radius, w.at[1]), "r": float(w.radius), "steers": w.get("steers", false), "pull": (1.0 / driven if w.get("drives", false) else 0.0), "hand": w.get("handbrake", false),
			"rest": load, "k": load / sag, "c": 2.0 * spec.damping * omega * load / G, "sag": sag, "up": minf(sag * 1.1, 0.24), "hub": hub, "roll": roll, "load": 0.0, "on": false, "slip": 0.0, "slide": 0.0, "hold": 0.0 })

func _plain_wheel(roll: Node3D, w: Dictionary) -> void:
	var tyre := CylinderMesh.new()
	tyre.top_radius = w.radius; tyre.bottom_radius = w.radius; tyre.height = w.width; tyre.radial_segments = 14; tyre.rings = 1
	Style.add(roll, tyre, "26262a", Vector3.ZERO, Vector3(0, 0, PI / 2))
	var cap := CylinderMesh.new()
	cap.top_radius = w.radius * 0.55; cap.bottom_radius = cap.top_radius; cap.height = w.width + 0.02; cap.radial_segments = 5; cap.rings = 1
	Style.add(roll, cap, "c9c9c9", Vector3.ZERO, Vector3(0, 0, PI / 2))

## Newtons at the wheels at full gas.
func pull(g: int, v: float) -> float:
	var top: float = spec.gear_top_speeds_mps[g]
	var x := maxf(0.3, v / top)
	return 0.0 if x > 1.04 else spec.power_w / 0.865 / top * (1.0 - 1.1 * pow(x - 0.65, 2))

func _gears(v: float, dt: float) -> void:
	_shift = maxf(0.0, _shift - dt)
	var tops: Array = spec.gear_top_speeds_mps
	if _shift > 0: return
	if gear + 1 < tops.size() and v > tops[gear] * 0.92: gear += 1; _shift = spec.gear_change_s
	elif gear > 0 and v < tops[gear - 1] * (0.8 if _gas > 0.5 else 0.6): gear -= 1; _shift = spec.gear_change_s * 0.6

func _physics_process(dt: float) -> void:
	if freeze: speed = 0.0; return # far away, held still by main.gd: the player may have left many
	if _rests(dt): return
	var up := global_basis.y
	var ahead := -global_basis.z
	speed = linear_velocity.dot(ahead)
	_gears(speed, dt)
	# the driver's hands and foot are quick, but not at once there
	var rate: float = spec.steering_turns_per_s * (1.7 if absf(turn) < 0.05 or signf(turn) != signf(_turn) else 1.0)
	_turn = move_toward(_turn, turn, rate * dt)
	_gas = move_toward(_gas, clampf(gas, 0, 1), (6.0 if gas <= 0 else 3.0) * dt)
	var base := absf(wheels[0].at.z - wheels[-1].at.z)
	steer = _turn * minf(spec.steering_lock_rad, atan(spec.side_pull_mps2 * 1.25 * base / maxf(1.0, speed * speed)))
	var push := 0.0
	var brake := 0.0
	if gas > 0:
		if speed < -0.4: brake = gas
		elif _shift <= 0: push = pull(gear, maxf(speed, 0)) * _gas
	elif gas < 0:
		if speed > 0.4: brake = -gas
		elif speed > -4.0: push = gas * pull(0, absf(speed)) * 0.7
	elif absf(speed) < 0.35: brake = 1.0 # a foot on the brake: it does not roll away by itself
	else: push = -signf(speed) * mass * (0.35 + 0.02 * absf(speed))
	if driven: lit(true, brake > 0.05)
	if spec.has("leans") and up.y > 0.35: # the rider keeps it upright, unless it is knocked over
		var tilt := up.cross(Vector3.UP).dot(ahead)
		apply_torque(ahead * (tilt * 90.0 - angular_velocity.dot(ahead) * 9.0) * mass * 0.1)
	apply_central_force(-linear_velocity * linear_velocity.length() * 0.6 * spec.front_area_m2)
	var space := get_world_3d().direct_space_state
	var com := to_global(center_of_mass)
	for w in wheels:
		_wheel(w, dt, up, com, space, push * w.pull, brake)

func _wheel(w: Dictionary, dt: float, up: Vector3, com: Vector3, space: PhysicsDirectSpaceState3D, push: float, brake: float) -> void:
	# three rays under each wheel, so that it climbs a kerb like something round
	var top := to_global(w.at + Vector3(0, w.up, 0))
	var reach: float = w.up + w.r + w.sag
	var along := (-global_basis.z).rotated(up, -steer if w.steers else 0.0)
	var best := reach
	var hit := {}
	for o in [0.0, 0.6, -0.6]:
		var from: Vector3 = top + along * (o * w.r)
		var q := PhysicsRayQueryParameters3D.create(from, from - up * reach, LAYER_WORLD, [get_rid()])
		var h := space.intersect_ray(q)
		if h.is_empty(): continue
		var d: float = from.distance_to(h.position) + w.r * (1.0 - sqrt(1.0 - o * o))
		if d < best: best = d; hit = h
	w.on = not hit.is_empty() and hit.normal.dot(up) > 0.3
	var squeeze := clampf(reach - best, 0.0, w.up + w.sag) if w.on else 0.0
	w.hub.position = w.at + Vector3(0, squeeze - w.sag, 0)
	w.hub.rotation.y = -steer if w.steers else 0.0
	w.load = 0.0; w.slide = 0.0
	if not w.on: return
	var at: Vector3 = top - up * best
	var arm := at - com
	var v := linear_velocity + angular_velocity.cross(arm)
	var n: Vector3 = hit.normal
	var stop: float = maxf(0.0, squeeze - (w.up + w.sag) * 0.85) * w.k * 6.0 # the rubber at the end of the spring
	w.load = clampf(w.k * squeeze + stop - w.c * v.dot(up), 0.0, w.rest * 6.0)
	apply_force(up * w.load, at - global_position)
	# ---- the tyre: what it is asked for along and across, and no more than the load on it can hold
	var fwd := along.slide(n).normalized()
	var side := fwd.cross(n).normalized()
	var vf := v.dot(fwd)
	var vs := v.dot(side)
	var share: float = w.rest / G
	var grip: float = spec.tyre_grip * w.load
	var locked: bool = handbrake and w.hand
	var fx: float = push - signf(vf) * 0.015 * w.load * minf(1.0, absf(vf))
	var stopping: float = brake * spec.braking_mps2 * share * (w.load / w.rest)
	if locked: stopping = grip * 0.75
	if stopping > 0:
		# a tyre that stands still holds like a stiff spring, so nothing creeps down a hill
		w.hold = clampf(w.hold + vf * dt, -0.03, 0.03) if absf(vf) < 0.5 else 0.0
		fx -= clampf(vf * share / dt * 0.5 + w.hold * share * 900.0, -stopping, stopping)
	else: w.hold = 0.0
	var slip := vs / maxf(absf(vf), 3.0)
	var x := absf(slip) / 0.13
	var bite := x * (2.0 - x) if x < 1.0 else 0.82 + 0.18 / (1.0 + pow((x - 1.0) * 0.6, 2))
	var fy: float = -signf(slip) * bite * grip * (0.5 if locked and absf(vf) > 2.0 else 1.0)
	fy = clampf(fy, -absf(vs) * share / dt * 0.6, absf(vs) * share / dt * 0.6)
	var ask := Vector2(fx, fy).length()
	if ask > grip and ask > 0: fx *= grip / ask; fy *= grip / ask
	w.slip = ask / maxf(grip, 1.0)
	w.slide = absf(vs) if not locked else Vector2(vs, vf).length() ## how fast the rubber rubs over the road, m/s
	apply_force(fwd * fx, at - global_position)
	# roll_help lifts the point where the side force acts a little towards the centre of mass: fewer tips than in life
	apply_force(side * fy, at + up * (center_of_mass.y * spec.roll_help) - global_position)
	if not locked: w.roll.rotate_x(-vf / w.r * dt)

## How far a point on the ground is from the outside of the vehicle.
func gap(p: Vector3) -> float:
	var q := to_local(p)
	return Vector2(maxf(0.0, absf(q.x) - _half.x), maxf(0.0, absf(q.z) - _half.z)).length()

## Places beside it to step out to, the driver's side (right) first.
func beside() -> Array[Vector3]:
	var x := _half.x + 0.55
	var z: float = wheels[0].at.z * 0.6
	return [to_global(Vector3(x, 0, z)), to_global(Vector3(-x, 0, z)), to_global(Vector3(x, 0, 0)), to_global(Vector3(-x, 0, 0)), to_global(Vector3(0, 0, _half.z + 0.7)), to_global(Vector3(0, 0, -_half.z - 0.7))]

## Is a point so near that it is about to be hit? For people: they fall before the metal is inside them.
func about_to_hit(p: Vector3, soon := 0.05) -> bool:
	var q := to_local(p)
	var m := 0.28 + absf(speed) * soon
	return absf(q.x) < _half.x + 0.28 and absf(q.z) < _half.z + m and q.y < _half.y and q.y > -1.5

## A vehicle that stands, with nobody in it and the handbrake on, sleeps and costs nothing until something touches it.
func _rests(dt: float) -> bool:
	if driven or not handbrake or gas != 0 or turn != 0: _quiet = 0.0; can_sleep = false; sleeping = false; return false
	if sleeping: return true
	_quiet = _quiet + dt if linear_velocity.length() < 0.03 and angular_velocity.length() < 0.03 and wheels.all(func(w: Dictionary) -> bool: return w.on) else 0.0
	if _quiet > 1.0: can_sleep = true; sleeping = true; _quiet = 0.0; speed = 0.0
	return sleeping


## Whether others can bump into it.
func solid(yes: bool) -> void:
	collision_layer = LAYER_VEHICLE if yes else 0
	collision_mask = LAYER_WORLD | LAYER_VEHICLE | LAYER_PERSON | LAYER_LOOSE if yes else 0

## In the traffic: no physics, somebody else says where it is.
func tow() -> void:
	towed = true; freeze_mode = FREEZE_MODE_KINEMATIC; freeze = true; handbrake = false; driven = false; gas = 0; turn = 0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	set_physics_process(false); set_process(false)

## Back to real physics, with the speed it has.
func let_go() -> void:
	if not towed: return
	towed = false; hum = 0.0; freeze = false; can_sleep = false; sleeping = false
	set_physics_process(true); set_process(true)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT; reset_physics_interpolation()
	linear_velocity = -global_basis.z * speed; angular_velocity = Vector3.ZERO; handbrake = false

## Is another vehicle nearer than this? Two boxes seen from above.
func touches(o: Vehicle, margin: float) -> bool:
	var d := o.global_position - global_position
	if absf(d.y) > 3.0: return false
	for q: Basis in [global_basis, o.global_basis]:
		for n: Vector3 in [q.x, q.z]:
			if absf(d.dot(n)) > _half.x * absf(global_basis.x.dot(n)) + _half.z * absf(global_basis.z.dot(n)) + o._half.x * absf(o.global_basis.x.dot(n)) + o._half.z * absf(o.global_basis.z.dot(n)) + margin: return false
	return true

func half() -> Vector3: return _half

## Where the one on the seat is, in this picture.
func seat() -> Transform3D:
	var s: Array = spec.seat
	return (global_transform if towed else get_global_transform_interpolated()) * _look.transform * Transform3D(Basis(), Vector3(s[0], s[1], s[2]))

func ridden_by(number: int, behind: Array = []) -> void: # -1: nobody; behind: up to three on the bench of an auto, one on a two-wheeler
	rider = number
	if _rider: _rider.queue_free(); _rider = null
	for b in _behind: b.queue_free()
	_behind.clear()
	if number >= 0 and spec.has("cabin"): _take_seats(number, behind); return
	if spec.has("deck"): aboard(0); if number >= 0: _rider = _sit(Vector3(spec.deck.driver[0], spec.deck.seat, spec.deck.driver[1]), Person.sitting(number, false, Cabin.WHEEL + Vector3(0.2, 0, 0)), 1.0, Deck.FAR)
	if number < 0 or not spec.has("seat"): return
	_rider = Person.sitting(number, false, Person.grips_of(spec))
	_look.add_child(_rider); _rider.position = Vector3(spec.seat[0], spec.seat[1], spec.seat[2])
	var low: float = spec.get("low_roof", 1.0); _rider.scale *= low; _rider.position.y += HIPS.x * (1.0 - _rider.scale.x) - (0.03 if low < 1.0 else 0.0) # the head stays under the roof, and they stay on the seat
	var most := mini(behind.size(), 3 if spec.has("bench") else 1)
	for i in most:
		var b := Person.sitting(behind[i], spec.has("bench")); _look.add_child(b); _behind.append(b)
		if not spec.has("bench"): b.position = Vector3(spec.seat[0], spec.seat[1] + 0.03 + HIPS.x * (1.0 - b.scale.x), spec.seat[2] + 0.36); continue
		var s: Array = spec.bench; b.scale *= low; var x: float = [[0.0], [-1.0, 1.0], [-1.3, 1.3, 0.0]][most - 1][i] * s[2] # s: height of the seat, where its back is, half the way between two
		b.position = Vector3(x, s[0] - 0.03 - HIPS.x * b.scale.x, s[1] - HIPS.y * b.scale.x - (0.1 if most == 3 and i == 2 else 0.0))

## In a car: the driver on the right, a grown-up beside them, the others behind, children always behind.
func _take_seats(number: int, others: Array) -> void:
	var l := Cabin.seats(spec); var ahead := Cabin.stretch(spec); var free := range(1, l.size()); _rider = _sit(l[0], Person.sitting(number, false, Cabin.WHEEL + Vector3(Cabin.RIM, 0, 0), ahead))
	var back := others.filter(func(n: int) -> bool: return id == "taxi" or n >= Inhabitants.LOOKS and Person.ages.is_valid() and Person.ages.call(n) < 13.0); var rest := others.filter(func(n: int) -> bool: return not n in back)
	if rest: _behind.append(_sit(l[1], Person.sitting(rest.pop_front(), true, Vector3.ZERO, ahead)))
	free.erase(1); for n: int in rest + back: if free: _behind.append(_sit(l[free.pop_front()], Person.sitting(n, true, Vector3.ZERO, ahead)))
## In a bus: so many people, on the seats first, then in the aisle. Whoever is already there stays where they are.
var _places := PackedByteArray(); var _crowd: MeshInstance3D; var _guest := -1
func aboard(n: int) -> void:
	if not spec.has("deck"): return
	if _places.is_empty(): _places.resize(Deck.places(spec.deck).size())
	var seats := Deck.seats(spec.deck); n = clampi(n, 0, _places.size()); if n == 0: _guest = -1
	while _places.count(1) > n: # somebody gets off, more often one who stands
		var l := []; for i in _places.size(): if _places[i] and i != _guest: l.append(i)
		if l.is_empty(): break
		_places[l.pick_random()] = 0
	while _places.count(1) < n: _places[_free_place(seats)] = 1
	for i in range(seats, _places.size()): if _places[i] and _places.slice(0, seats).has(0): _places[i] = 0; _places[_free_place(seats)] = 1 # one who stands takes a seat that is free
	_show_aboard()
func _free_place(seats: int) -> int: # a window first
	var l := []; for i in _places.size(): if not _places[i] and (l.is_empty() or i < seats or l[0] >= seats): l.append(i)
	var best: int = l.pick_random(); if best < seats: for go in 2: var o: int = l.pick_random(); if absf(Deck.places(spec.deck)[o][0].x) > absf(Deck.places(spec.deck)[best][0].x): best = o
	return best
func on_board() -> int: return _places.count(1)
func _show_aboard() -> void:
	if not _crowd:
		if on_board() == 0: return
		_crowd = MeshInstance3D.new(); _crowd.name = "people"; _crowd.mesh = Deck.people(id, spec.deck, get_instance_id() % Deck.WAYS); _crowd.material_override = Deck.look(); _crowd.visibility_range_end = Deck.FAR; _crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _look.add_child(_crowd)
	var bits := [0, 0, 0, 0]; for i in _places.size(): if _places[i] and i != _guest: bits[i / 24] |= 1 << (i % 24)
	_crowd.visible = bits != [0, 0, 0, 0]; _crowd.set_instance_shader_parameter("aboard", Vector4i(bits[0], bits[1], bits[2], bits[3]))
## Somebody one follows gets a seat at a window on the right, and whoever sat there moves. -1: gets off.
func guest(number: int) -> void:
	for b in _behind: b.queue_free()
	_behind.clear(); if _guest >= 0: _places[_guest] = 0
	_guest = -1
	if number >= 0 and spec.has("deck"):
		var l := Deck.places(spec.deck); if _places.is_empty(): _places.resize(l.size())
		_guest = 8; if _places[8]: _places[8] = 0; if _places.has(0) and on_board() < _places.size() - 1: _places[8] = 1; _places[_free_place(Deck.seats(spec.deck))] = 1
		_places[8] = 1; _behind.append(_sit(l[8][0], Person.sitting(number, true), 1.0, Deck.FAR))
	if _places: _show_aboard()
func _sit(at: Vector3, who: Node3D, size: float = spec.cabin.size if spec.has("cabin") else 1.0, far := Cabin.FAR) -> Node3D:
	who.scale *= size; var k := who.scale.x; who.position = Vector3(at.x, at.y - 0.02 - HIPS.x * k, at.z - 0.256 * k); _look.add_child(who)
	for m: GeometryInstance3D in who.get_children(): m.visibility_range_end = far; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return who

func honk() -> void:
	if not has_node("horn"): var p := AudioStreamPlayer3D.new(); p.name = "horn"; p.unit_size = 7.0; p.max_distance = 90.0; p.volume_db = -9.0; add_child(p)
	var h: AudioStreamPlayer3D = $horn
	if h.playing: return
	h.stream = load("res://sounds/honk_%d.wav" % (3 if mass < 700 else 1 if mass < 2500 else 2)); h.pitch_scale = 1.25 if mass < 300 else 1.0; h.play()

## A bang when the speed changes at once; called by the one who watches it.
var _was := Vector3.ZERO
var _bang := 0.0
var crashes := 0
func listen(dt: float) -> void:
	_bang -= dt; var j := (linear_velocity - _was).length(); _was = linear_velocity
	if j < 1.3 or _bang > 0: return
	_bang = 0.35; crashes += 1
	if not has_node("crash"): var p := AudioStreamPlayer3D.new(); p.name = "crash"; p.unit_size = 9.0; p.max_distance = 90.0; add_child(p)
	$crash.stream = load("res://sounds/impact_%d.wav" % (1 + randi() % 3)); $crash.volume_db = clampf(-16.0 + j * 2.0, -14.0, 0.0); $crash.pitch_scale = randf_range(0.85, 1.15); $crash.play()

func put(where: Transform3D) -> void:
	_was = Vector3.ZERO
	can_sleep = false; sleeping = false; _quiet = 0.0
	global_transform = where
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	gear = 0; _turn = 0.0; _gas = 0.0
	for w in wheels: w.hold = 0.0
	reset_physics_interpolation()
