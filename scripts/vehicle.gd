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
var _half := Vector3.ONE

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
	collision_layer = LAYER_VEHICLE
	collision_mask = LAYER_WORLD | LAYER_VEHICLE | LAYER_PERSON | LAYER_LOOSE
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
	for l in spec.look:
		Style.add(self, Style.block(Vector3(l[0], l[1], l[2]), l[6], l[7], l[8]), l[9], Vector3(l[3], l[4], l[5]))
	_build_wheels()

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
		add_child(hub)
		var roll := Node3D.new()
		hub.add_child(roll)
		var tyre := CylinderMesh.new()
		tyre.top_radius = w.radius; tyre.bottom_radius = w.radius; tyre.height = w.width; tyre.radial_segments = 14; tyre.rings = 1
		Style.add(roll, tyre, "26262a", Vector3.ZERO, Vector3(0, 0, PI / 2))
		var cap := CylinderMesh.new()
		cap.top_radius = w.radius * 0.55; cap.bottom_radius = cap.top_radius; cap.height = w.width + 0.02; cap.radial_segments = 5; cap.rings = 1
		Style.add(roll, cap, "c9c9c9", Vector3.ZERO, Vector3(0, 0, PI / 2))
		wheels.append({ "at": Vector3(w.at[0], w.radius, w.at[1]), "r": float(w.radius), "steers": w.get("steers", false), "pull": (1.0 / driven if w.get("drives", false) else 0.0), "hand": w.get("handbrake", false),
			"rest": load, "k": load / sag, "c": 2.0 * spec.damping * omega * load / G, "sag": sag, "up": minf(sag * 1.1, 0.24), "hub": hub, "roll": roll, "load": 0.0, "on": false, "slip": 0.0, "hold": 0.0 })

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
	w.load = 0.0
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
	apply_force(fwd * fx, at - global_position)
	# roll_help lifts the point where the side force acts a little towards the centre of mass: fewer tips than in life
	apply_force(side * fy, at + up * (center_of_mass.y * spec.roll_help) - global_position)
	if not locked: w.roll.rotate_x(-vf / w.r * dt)

## Is a point so near that it is about to be hit? For people: they fall before the metal is inside them.
func about_to_hit(p: Vector3, soon := 0.05) -> bool:
	var q := to_local(p)
	var m := 0.28 + absf(speed) * soon
	return absf(q.x) < _half.x + 0.28 and absf(q.z) < _half.z + m and q.y < _half.y and q.y > -1.5

func put(where: Transform3D) -> void:
	global_transform = where
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	gear = 0; _turn = 0.0; _gas = 0.0
	for w in wheels: w.hold = 0.0
	reset_physics_interpolation()
