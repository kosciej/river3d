shader_type spatial;
render_mode blend_mix, cull_disabled, depth_prepass_alpha;

// High-altitude procedural cloud layer: a horizontal plane far above the
// valley, sampled in world space so clouds drift slowly past. Coverage is
// fbm noise; soft edges keep it from looking like a cutout.
varying vec3 v_world;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.13) * 0.30 + vnoise(p * 4.71) * 0.15;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz * 0.0035 + vec2(TIME * 0.004, TIME * 0.0015);
	float cov = fbm(p) * 0.65 + fbm(p * 2.7 + 7.3) * 0.35;
	float cover = smoothstep(0.52, 0.72, cov);
	// Sun-warmed tops, grey undersides: a soft vertical gradient in
	// coverage space reads as puffs, not flat blobs.
	vec3 col = mix(vec3(0.62, 0.68, 0.74), vec3(1.02, 1.0, 0.96),
			clamp(cov * 1.4 - 0.3, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = cover * 0.55;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
