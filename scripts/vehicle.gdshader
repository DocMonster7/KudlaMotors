shader_type spatial;
render_mode cull_disabled; // seen through a window: the inner side of roof and doors
// Every vehicle: one picture with all its colours. Where the picture is half transparent there is paint, and each vehicle has its own.
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform vec3 paint : source_color = vec3(0.9);
varying vec3 coat;
void vertex() { coat = INSTANCE_CUSTOM.a > 0.5 ? INSTANCE_CUSTOM.rgb : paint; } // many parked ones are drawn as one
void fragment() {
	if (!FRONT_FACING) { ALBEDO = vec3(0.075, 0.072, 0.068); ROUGHNESS = 0.9; SPECULAR = 0.1; EMISSION = vec3(0.004); }
	else {
	vec4 t = texture(picture, UV); float p = clamp((1.0 - t.a) * 2.0, 0.0, 1.0);
	ALBEDO = mix(t.rgb, coat * t.rgb, p); // COLOR: how rough, how much like metal, a lamp (1 in front, 0.5 behind)
	ROUGHNESS = mix(COLOR.r, 0.3, p); METALLIC = COLOR.g; SPECULAR = 0.5; CLEARCOAT = p * 0.6; CLEARCOAT_ROUGHNESS = 0.15;
	}
}
