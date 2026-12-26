shader_type spatial;
// One number plate. The letters come from a table: one line for each vehicle in data/vehicles/register.csv, one field for each letter.
uniform sampler2D numbers : filter_nearest, repeat_disable; // 10 fields wide, which letter: 0-9, A-Z
uniform sampler2D letters : filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform int line = 0;
instance uniform int style = 0; // 0 private, 1 hire, 2 electric private, 3 electric hire
instance uniform bool two_rows = false; // in two rows, as on the back of a scooter or a lorry
varying flat ivec3 what;
void vertex() { vec4 c = INSTANCE_CUSTOM; what = c.a > 0.5 ? ivec3(int(c.r + 0.5) * 64 + int(c.g + 0.5), int(c.b + 0.5), c.a > 1.5 ? 1 : 0) : ivec3(line, style, two_rows ? 1 : 0); } // many parked ones are drawn as one
void fragment() {
	bool two = what.z == 1; int kind = what.y;
	vec3 paper = kind == 0 ? vec3(0.9) : kind == 1 ? vec3(0.95, 0.62, 0.02) : vec3(0.02, 0.27, 0.09);
	vec3 ink = kind == 2 ? vec3(0.95) : kind == 3 ? vec3(0.95, 0.7, 0.05) : vec3(0.015);
	vec2 p = UV; float n = two ? 6.6 : 12.4; int k = -1; float x;
	float row = two ? floor(p.y * 2.0) : 0.0; float y = two ? fract(p.y * 2.0) : p.y;
	x = p.x * n - 0.45;
	// KA 19 MO 1234
	if (two && row < 0.5) { x -= 0.75; k = x < 2.0 ? 0 : x < 2.5 ? -1 : 2; x = x < 2.5 ? x : x - 2.5; if (x >= 2.0) k = -1; }
	else if (two) { k = x < 2.0 ? 4 : x < 2.2 ? -1 : 6; bool four = k == 6; x = x < 2.2 ? x : x - 2.2; if (x >= (four ? 4.0 : 2.0)) k = -1; }
	else { k = x < 2.0 ? 0 : x < 2.5 ? -1 : x < 4.5 ? 2 : x < 5.0 ? -1 : x < 7.0 ? 4 : x < 7.5 ? -1 : x < 11.5 ? 6 : -1; x -= k == 2 ? 2.5 : k == 4 ? 5.0 : k == 6 ? 7.5 : 0.0; }
	if (k >= 0) k += int(floor(x)); // the first letter of the group, and which one in it
	float a = 0.0; vec2 f = vec2(fract(x), clamp((y - 0.1) / 0.8, 0.0, 1.0));
	vec2 dx = dFdx(UV) * vec2(n / 8.0, (two ? 2.0 : 1.0) / 5.0 / 0.8), dy = dFdy(UV) * vec2(n / 8.0, (two ? 2.0 : 1.0) / 5.0 / 0.8);
	if (k >= 0 && x >= 0.0) { int c = int(texelFetch(numbers, ivec2(k, what.x), 0).r * 255.0 + 0.5); a = textureGrad(letters, (vec2(float(c % 8), float(c / 8)) + f) / vec2(8.0, 5.0), dx, dy).r; }
	vec2 e = min(p, 1.0 - p) * vec2(two ? 0.34 : 0.5, two ? 0.2 : 0.12);
	if (min(e.x, e.y) < 0.004) a = 1.0;
	ALBEDO = mix(paper, ink, a); ROUGHNESS = 0.6; SPECULAR = 0.3;
}
