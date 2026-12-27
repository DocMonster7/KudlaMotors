shader_type spatial;
// The windows of cars, seen from near: dark, a little green, and more like a mirror the flatter one looks at them. From outside and from inside.
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
void fragment() {
	float flat_ = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
	ALBEDO = vec3(0.03, 0.045, 0.045); ROUGHNESS = 0.08; METALLIC = 0.0; SPECULAR = 0.6; ALPHA = mix(0.28, 0.75, flat_);
}
