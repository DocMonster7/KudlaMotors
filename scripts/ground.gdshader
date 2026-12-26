shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://scripts/city_light.gdshaderinc"
// The painted ground. map holds distances in metres (5 each way): r to the edge of the street, g to houses and bare earth, b to water.
uniform sampler2D map : filter_linear, repeat_disable;
uniform vec4 area; // west, north, width, depth in metres
varying vec2 at;
varying vec3 world;
float hash(vec2 p) { p = fract(p * vec2(0.1031, 0.1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; at = world.xz; }
void fragment() {
	vec4 all = texture(map, (at - area.xy) / area.zw);
	float park = (all.a * 255.0 - 128.0) / 127.0 * 5.0; // paved places in front of the houses, minus is on them
	vec3 d = (all.rgb * 255.0 - 128.0) / 127.0 * 5.0;
	float blur = max(fwidth(d.r), 0.03);
	float big = noise(at * 0.07), mid = noise(at * 0.6);
	vec3 grass = mix(vec3(0.20, 0.42, 0.10), vec3(0.33, 0.50, 0.13), step(0.52, big * 0.7 + mid * 0.3));
	vec3 earth = mix(vec3(0.47, 0.27, 0.14), vec3(0.55, 0.34, 0.18), step(0.5, mid));
	vec3 tar = mix(vec3(0.085, 0.088, 0.10), vec3(0.105, 0.108, 0.12), step(0.55, big * 0.6 + mid * 0.4));
	vec3 col = mix(earth, grass, smoothstep(0.0, 0.25, d.g - 2.0 - mid * 1.6));
	col = mix(earth, col, smoothstep(0.0, 0.2, d.r - 0.35 - mid * 0.25)); // a narrow strip of earth beside the street
	tar = mix(tar, vec3(0.24, 0.17, 0.12), 0.28 * smoothstep(-0.7, 0.0, d.r + mid * 0.5 - 0.25));
	vec2 slab = abs(fract(world.xz * 2.0) - 0.5);
	vec3 paved = mix(vec3(0.40, 0.37, 0.32), vec3(0.46, 0.42, 0.36), step(0.5, hash(floor(world.xz * 2.0)))) * (1.0 - 0.25 * smoothstep(0.46, 0.49, max(slab.x, slab.y)) * (1.0 - smoothstep(0.02, 0.12, fwidth(world.x))));
	col = mix(col, paved, 1.0 - smoothstep(-blur, blur, park));
	col = mix(col, tar, 1.0 - smoothstep(-blur, blur, d.r)); // exactly where the edge is
	float line = smoothstep(-0.36 - blur, -0.36 + blur, d.r) * (1.0 - smoothstep(-0.22 - blur, -0.22 + blur, d.r)); // white line along every edge
	col = mix(col, vec3(0.62, 0.62, 0.60), line * 0.9);
	col = mix(vec3(0.10, 0.36, 0.45), col, smoothstep(-0.1, 0.1, d.b));
	ALBEDO = col; EMISSION = (col + 0.02) * lamp_light(world, vec3(0.0, 1.0, 0.0), 0.0) * 2.6;
}
