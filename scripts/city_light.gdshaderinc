// Light of all street lamps of the city, from one small picture seen from above (made in city.gd). Costs one look into a picture, however many lamps there are.
uniform sampler2D lamp_map : filter_linear, repeat_disable, hint_default_black;
uniform vec4 lamp_area = vec4(0.0, 0.0, 1.0, 1.0); // west, north, width, depth in metres
uniform float night = 0.0; // 0 day, 1 night
vec3 lamp_light(vec3 world, vec3 normal, float above) { // above: metres over the ground
	float l = texture(lamp_map, (world.xz - lamp_area.xy) / lamp_area.zw).r;
	return vec3(1.0, 0.76, 0.46) * l * night * mix(0.55, 1.0, clamp(normal.y, 0.0, 1.0)) * clamp(1.25 - above / 7.0, 0.0, 1.0);
}
