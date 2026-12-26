class_name Day
extends Node3D
## Sun, moon, clouds and stars: Sky3D by Cory Petkovsek and contributors (addons/sky_3d, MIT). A day lasts 48 minutes; N moves the clock one hour on.
## At night windows and shops glow, the nearest street lamps and the headlights of your vehicle give light. --hour=21 starts at that hour, --plain leaves the sky out.
var main: Node
var sky: Sky3D
var night := 0.0
var shadows := true
var _lamps: Array[OmniLight3D] = []
var _head := SpotLight3D.new()
var _t := 0.0
var _haze := Color.BLACK
const FIRST := "2025-03-04" ## the first day, a Tuesday. The rain, the holidays and the counted traffic are those of 2025
const DAYS := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const DAY_FOG := Color("bfe2f2")
const NIGHT_FOG := Color("1c2744")
const DUSK_FOG := Color("d9a9a0")

func _init(m: Node) -> void: main = m

func _ready() -> void:
	process_priority = 100 # after Sky3D, which writes its own brown ambient light ten times a second
	sky = Sky3D.new(); add_child(sky)
	sky.fog_enabled = false; sky.minutes_per_day = 48.0; sky.current_time = float(main.args.get("hour", 9.5)); sky.update_interval = 0.1
	var first: PackedStringArray = str(main.args.get("date", FIRST)).split("-"); sky.tod.year = int(first[0]); sky.tod.month = int(first[1]); sky.tod.day = int(first[2])
	sky.tod.latitude = deg_to_rad(12.88); sky.tod.longitude = deg_to_rad(74.85); sky.tod.utc = 5.5
	sky.sun_energy = 1.0; sky.ambient_energy = 0.6; sky.sky.cirrus_visible = false; sky.sky.sun_horizon_light_color = Color(1.0, 0.74, 0.5); sky.sky.horizon_offset = 0.03; sky.sky.cumulus_coverage = 0.5
	var e := sky.environment
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR; e.fog_enabled = true; e.fog_density = 0.0016; e.fog_sky_affect = 0.0; e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.sky.radiance_size = Sky.RADIANCE_SIZE_32
	for l: DirectionalLight3D in [sky.sun, sky.moon]:
		l.shadow_normal_bias = 2.5; l.shadow_bias = 0.06; l.shadow_blur = 1.2; l.directional_shadow_max_distance = 120; l.directional_shadow_split_1 = 0.16; l.directional_shadow_fade_start = 0.7; l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sky.moon.shadow_enabled = false
	for i in 6:
		var o := OmniLight3D.new(); o.light_color = Color("ffd9a0"); o.omni_range = 15; o.light_energy = 0; o.visible = false; o.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(o); _lamps.append(o)
	_head.light_color = Color("fff0cc"); _head.spot_range = 45; _head.spot_angle = 38; _head.spot_angle_attenuation = 0.6; _head.light_energy = 0; _head.visible = false; add_child(_head)

func on_hour(hours := 1) -> void: # the calendar goes on too
	for i in hours: sky.current_time = floorf(sky.current_time) + 1.0
## Hour of the year, as the traffic wants it.
func now(f: Flow) -> float: return f.day_of("%d-%02d-%02d" % [sky.tod.year, sky.tod.month, sky.tod.day]) * 24 + sky.current_time
func date(f: Flow) -> String:
	var h := now(f); var q := f.date_of(h); var free: bool = "%d-%02d-%02d" % [q.year, q.month, q.day] in f.d.holidays; var mm := f.rain(h)
	return "%s %d %s%s%s" % [DAYS[q.weekday], q.day, MONTHS[q.month - 1], ", holiday" if free else "", ", rain" if mm >= 0.3 else ""]
func clock() -> String: return "%02d:%02d" % [int(sky.current_time), int(fmod(sky.current_time, 1.0) * 60)]

func _process(dt: float) -> void:
	var up := sin(sky.sun.rotation.x) * -1.0 # 1: the sun stands overhead, below 0: it is down
	night = clampf(0.5 - up * 4.0, 0.0, 1.0); var dusk := clampf(1.0 - absf(up - 0.03) * 6.0, 0.0, 1.0); var e := sky.environment
	var haze := DAY_FOG.lerp(NIGHT_FOG, night).lerp(DUSK_FOG, dusk * 0.55); e.fog_light_color = haze
	if not _haze.is_equal_approx(haze): _haze = haze; sky.sky.ground_color = haze # the sky under the horizon, behind the last houses
	sky.sun.light_color = Color.WHITE.lerp(Color("ffcba0"), clampf(1.0 - up * 2.2, 0.0, 1.0)); sky.sun.light_energy = clampf(up * 9.0, 0.0, 1.15) # softer when it stands low
	e.ambient_light_color = Color("cfe3f5").lerp(Color("6f88c8"), night).lerp(Color("c3a9c9"), dusk * 0.5); e.ambient_light_energy = lerpf(0.55, 0.42, night)
	if main.traffic: main.traffic.now = now(main.traffic.flow)
	var v: Vehicle = main.me
	_head.visible = night > 0.3 and v != null
	if _head.visible: _head.light_energy = night * 14.0; _head.global_transform = v.get_global_transform_interpolated().translated_local(Vector3(0, 1.7, -v._half.z + 0.6)).rotated_local(Vector3.RIGHT, -0.2)
	if sky.sun.shadow_enabled != (shadows and up > 0): sky.sun.shadow_enabled = shadows and up > 0
	_t -= dt
	if _t > 0 or not main.city: return
	_t = 0.4; main.city.night(night); Vehicle.night(night); if main.picture: main.picture.night = night
	var at: Vector3 = v.global_position if v else main.player.where(); var l: Array = main.city.lamps_near(at, 60.0) if night > 0.3 else []
	for i in _lamps.size(): _lamps[i].visible = i < l.size(); if i < l.size(): _lamps[i].position = l[i] + Vector3(0, 5.6, 0); _lamps[i].light_energy = night * 1.6
