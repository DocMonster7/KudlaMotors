shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
#include "res://scripts/city_light.gdshaderinc"
// Footpaths, kerbs, walls, dividers and poles of the city: their colours stand in their points. Flat tops get slabs and worn patches.
varying vec3 world;
varying vec3 up;
float hash(vec2 p) { p = fract(p * vec2(0.1031, 0.1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; up = NORMAL; }
void fragment() {
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	if (up.y > 0.7) col *= 0.90 + 0.10 * smoothstep(0.42, 0.50, noise(world.xz * 0.45)) + 0.04 * step(0.6, noise(world.xz * 1.7));
	ALBEDO = col; EMISSION = col * lamp_light(world, up, 0.0) * 1.7;
}
