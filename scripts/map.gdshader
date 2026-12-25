shader_type canvas_item;
// The map, drawn from the same pictures as the ground of the city: distances to streets (r), houses and yards (g) and water (b), and the heights.
uniform sampler2D ground : filter_linear, repeat_disable;
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec4 area; // west, north, width, depth in metres
uniform vec2 middle; // metres
uniform vec2 size; // of this piece of the screen, in points
uniform float scale = 1.0; // metres for one point
uniform float turn = 0.0;
uniform bool round_ = false;
uniform float sea = 0.0; // metres from the sea to height 0
uniform float lines = 1.0; // contour lines
void fragment() {
	vec2 p = (UV - 0.5) * size; float r = length(p) / (min(size.x, size.y) * 0.5);
	float c = cos(turn), s = sin(turn); vec2 w = middle + vec2(p.x * c - p.y * s, p.x * s + p.y * c) * scale;
	vec2 at = (w - area.xy) / area.zw; bool inside = all(greaterThan(at, vec2(0.0))) && all(lessThan(at, vec2(1.0)));
	vec3 d = (texture(ground, at).rgb * 255.0 - 128.0) / 127.0 * 5.0;
	float e = clamp(scale * 0.6, 0.05, 0.7), wide = clamp((scale - 0.8) * 0.9, 0.0, 2.4); // far away the streets are drawn a little wider
	float h = texture(heights, at).r + sea;
	vec3 col = mix(vec3(0.60, 0.74, 0.47), vec3(0.80, 0.77, 0.58), clamp(h / 70.0, 0.0, 1.0));
	col = mix(vec3(0.70, 0.63, 0.55), col, smoothstep(-e, e, d.g));
	float k = h / 5.0, a = max(fwidth(k), 0.0001), l = abs(fract(k + 0.5) - 0.5) / a, big = abs(fract(k * 0.2 + 0.5) - 0.5) / (a * 0.2);
	col = mix(col, vec3(0.45, 0.30, 0.16), lines * clamp(1.4 - a * 2.5, 0.0, 1.0) * max(0.35 * (1.0 - smoothstep(0.4, 1.3, l)), 0.75 * (1.0 - smoothstep(0.6, 1.7, big))));
	col = mix(col, vec3(0.30, 0.27, 0.25), 1.0 - smoothstep(-e, e, d.r - min(wide + max(0.7, scale * 1.2), 4.1)));
	col = mix(col, vec3(1.0, 0.97, 0.88), 1.0 - smoothstep(-e, e, d.r - wide));
	col = mix(vec3(0.33, 0.62, 0.78), col, smoothstep(-e, e, d.b));
	if (!inside) col = vec3(0.20, 0.23, 0.28);
	float alpha = 1.0;
	if (round_) { float f = fwidth(r); alpha = 1.0 - smoothstep(1.0 - f, 1.0, r); col = mix(col, vec3(0.13, 0.145, 0.17), smoothstep(0.955 - f, 0.955, r)); }
	COLOR = vec4(col, alpha);
}
