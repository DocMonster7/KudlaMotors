shader_type spatial;
// The lamps of a vehicle when they shine: a bright spot with a glow round it. One small mesh for all of them (scripts/vehicle.gd).
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_back;
uniform float night = 0.0;
instance uniform vec2 lamps = vec2(0.0); // are the lights on, and does it brake?
void fragment() { // UV: 0 to 1 over the glow. UV2: which part of it the lamp itself is. COLOR.r: 1 in front, 0 behind
	vec2 p = (UV - 0.5) * 2.0; float lamp = 1.0 - smoothstep(0.75, 1.05, length(p / UV2)); float glow = pow(max(0.0, 1.0 - length(p)), 2.0);
	vec3 front = vec3(1.0, 0.9, 0.7) * (lamp * 1.1 + glow * 0.55) * lamps.x * night;
	vec3 back = vec3(1.0, 0.06, 0.03) * (lamp + glow * 0.5) * (lamps.x * night * 0.55 + lamps.y * mix(0.7, 1.0, night));
	ALBEDO = mix(back, front, COLOR.r) * smoothstep(0.05, 0.5, abs(dot(NORMAL, VIEW)));
}
