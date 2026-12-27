shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// All people of a bus in one piece. UV2.x says which place somebody has; who is not on board shrinks to nothing. See scripts/deck.gd.
instance uniform ivec4 aboard = ivec4(0); // 24 places in each number
void vertex() { int i = int(UV2.x + 0.5); int part = i < 24 ? aboard.x : i < 48 ? aboard.y : i < 72 ? aboard.z : aboard.w; if (((part >> (i % 24)) & 1) == 0) VERTEX = vec3(0.0); }
void fragment() { ALBEDO = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045))); }
