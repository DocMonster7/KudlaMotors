shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
#include "res://scripts/city_light.gdshaderinc"
// Every wall of the city: windows, doors, shops and signs are drawn here, not modelled. UV: metres along the wall and above its ground floor. UV2: width of the wall, height of the house.
// COLOR.rgb: the wall. COLOR.a: 0 to 4 tiled house, house, flats, office, hall; 5 tiled roof; 6 plain | +8 looks at the street | +16 shops | +32 x a number from 0 to 7
uniform sampler2D signs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// night, from the file above: some windows and all open shops are lit
varying flat float code;
varying flat vec2 size; // the same for every pixel of a wall, or its random colours turn into speckles
varying vec3 tint;
varying vec3 world;
float hash(vec2 p) { p = fract(p * vec2(0.1031, 0.1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; size = floor(UV2 * 20.0 + 0.5) / 20.0; code = COLOR.a * 255.0; tint = pow(COLOR.rgb, vec3(2.2)); }
float area(vec2 p, vec2 c, vec2 h, vec2 a) { vec2 k = clamp(0.5 - (abs(p - c) - h) / a, 0.0, 1.0); return k.x * k.y; }
void fragment() {
	int c = int(code + 0.5), style = c & 7; bool front = (c & 8) != 0, shop = (c & 16) != 0; float seed = float(c >> 5);
	vec3 glow = vec3(0.0); vec3 col = tint; vec2 p = UV, a = max(fwidth(UV), vec2(0.002)); float w = size.x, h = size.y;
	if (style == 5) col *= 0.86 + 0.14 * mix(0.5, step(0.5, fract(p.y * 3.0)), clamp(1.2 - a.y * 4.0, 0.0, 1.0)) + 0.05 * hash(floor(p * vec2(2.0, 3.0)));
	else if (style < 5 && p.y > 0.0 && p.y < h && w > 1.5) {
		float floors = max(1.0, round(h / 3.2)), fh = h / floors, n = max(1.0, round(w / (style == 3 ? 2.4 : 3.0))), bw = w / n, f = floor(p.y / fh), b = floor(p.x / bw);
		vec2 q = vec2(p.x - (b + 0.5) * bw, p.y - f * fh); float r = hash(vec2(b + seed * 13.0 + w, f * 7.0 + h)); float lit = night * step(0.55, hash(vec2(r * 31.0 + b, seed + f))); vec3 lamp = mix(vec3(1.0, 0.72, 0.38), vec3(0.85, 0.92, 1.0), step(0.8, r)) * 0.75; vec3 glass = mix(vec3(0.09, 0.19, 0.27), vec3(0.20, 0.38, 0.48), step(0.0, q.x * 0.9 - q.y + 1.6)); vec3 white = vec3(0.82, 0.80, 0.74);
		if (style != 4) col *= 1.0 - 0.35 * area(p, vec2(w * 0.5, 0.0), vec2(w, 0.45), a); // plinth
		if (f == 0.0 && shop && front) {
			float s = floor(hash(vec2(b + w, seed + h)) * 64.0); vec2 half_ = vec2(bw * 0.5 - 0.12, 0.0); half_.y = half_.x * 0.25; vec2 m = vec2(0.0, fh - half_.y - 0.05);
			float open = step(0.28, r), y1 = m.y - half_.y - 0.12;
			vec3 inside = mix(vec3(0.16, 0.10, 0.07), vec3(0.35, 0.24, 0.13), clamp(q.y / 2.5, 0.0, 1.0)); vec2 g = floor(vec2(q.x / 0.32, q.y / 0.42)); vec3 goods = 0.12 + 0.6 * vec3(hash(g + r * 9.0), hash(g + 4.0 + r), hash(g + 9.0 - r));
			float close = clamp(1.6 - max(a.x / 0.32, a.y / 0.42) * 3.0, 0.0, 1.0); // far away the goods melt into one colour, or they would flicker
			inside = mix(inside, mix(vec3(0.42), goods, close), mix(0.5, area(fract(vec2(q.x / 0.32, q.y / 0.42)), vec2(0.5, 0.4), vec2(0.36, 0.33), max(vec2(0.1), a * 3.0)), close) * step(abs(q.x), bw * 0.34));
			vec3 shut = mix(vec3(0.42, 0.45, 0.48), vec3(0.18, 0.36, 0.45), step(0.6, fract(r * 7.0))) * (0.85 + 0.15 * mix(0.5, step(0.5, fract(q.y * 6.0)), clamp(1.5 - a.y * 12.0, 0.0, 1.0)));
			col = mix(col, mix(shut, inside, open), area(q, vec2(0.0, y1 * 0.5 + 0.08), vec2(half_.x - 0.08, y1 * 0.5 - 0.06), a));
			glow += night * open * inside * 1.6 * area(q, vec2(0.0, y1 * 0.5 + 0.08), vec2(half_.x - 0.08, y1 * 0.5 - 0.06), a);
			if (style < 4 || w < 40.0) { vec2 k = (q - m) / half_ * vec2(0.5, -0.5) + 0.5; vec3 sign_ = texture(signs, (clamp(k, 0.01, 0.99) + vec2(mod(s, 4.0), floor(s / 4.0))) / vec2(4.0, 16.0)).rgb; float on = area(q, m, half_, a); col = mix(col, sign_, on); glow += night * sign_ * on * 0.8; }
		} else if (style == 4) { col *= 0.90 + 0.10 * mix(0.5, step(0.5, fract(p.x * 2.5)), clamp(1.0 - a.x * 3.0, 0.0, 1.0)); if (front) col = mix(col, vec3(0.18, 0.24, 0.30), area(p, vec2(w * 0.5, 1.8), vec2(min(2.2, w * 0.3), 1.8), a)); col = mix(col, vec3(0.30, 0.42, 0.48), area(q, vec2(0.0, fh - 0.7), vec2(bw * 0.36, 0.3), a)); }
		else if (style == 3) { // bands of glass
			glow += lit * lamp * 0.8 * area(q, vec2(0.0, fh * 0.55), vec2(bw * 0.5 - 0.05, fh * 0.29), a);
			col = mix(col, glass * (0.85 + 0.3 * step(0.7, r)), area(q, vec2(0.0, fh * 0.55), vec2(bw * 0.5 - 0.05, fh * 0.29), a)); if (f == 0.0 && front && b == floor(n * 0.5)) col = mix(col, vec3(0.07, 0.12, 0.17), area(q, vec2(0.0, 1.25), vec2(bw * 0.4, 1.25), a));
		} else {
			bool door = f == 0.0 && front && b == floor(n * 0.5), tall = style == 2 && !door && mod(b + seed, 2.0) < 1.0; vec2 m = door ? vec2(0.0, 1.12) : tall ? vec2(0.0, 1.25) : vec2(0.0, 1.62), k = door ? vec2(0.52, 1.07) : tall ? vec2(0.8, 1.05) : vec2(style == 0 ? 0.48 : 0.66, 0.6);
			if (bw < 1.7) k.x *= 0.7;
			float hide = !door && !tall && r < 0.10 ? 0.0 : 1.0;
			if (style == 0 && !door) col = mix(col, seed < 4.0 ? vec3(0.28, 0.13, 0.07) : vec3(0.08, 0.27, 0.22), hide * area(q, m, k * vec2(1.75, 1.0), a));
			col = mix(col, style == 0 ? vec3(0.40, 0.22, 0.12) : white, hide * area(q, m, k + 0.09, a));
			vec3 pane = door ? vec3(0.27, 0.13, 0.07) : glass; if (!door && r > 0.72) pane = mix(pane, 0.25 + 0.5 * vec3(hash(vec2(r, 1.0)), hash(vec2(r, 2.0)), hash(vec2(r, 3.0))), step(q.x * sign(r - 0.86), -0.05)); // curtains
			glow += door ? vec3(0.0) : lit * lamp * hide * area(q, m, k, a) * (r > 0.72 ? pane * 1.6 : vec3(1.0));
			col = mix(col, pane, hide * area(q, m, k, a)); col = mix(col, white * 0.9, door ? 0.0 : hide * area(q, m, vec2(0.035, k.y), a) + hide * area(q, m + vec2(0.0, k.y * 0.3), vec2(k.x, 0.03), a));
		}
		col *= 1.0 - 0.18 * area(q, vec2(0.0, 0.0), vec2(bw, 0.07), a) * step(0.5, f); // a line at every floor
	}
	ALBEDO = col; EMISSION = glow + col * lamp_light(world, vec3(0.0), max(p.y, 0.0)) * 1.5;
}
