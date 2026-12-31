shader_type spatial;

// Terrain detail layer over the CPU-generated valley mesh.
// The mesh itself is flat-shaded with vertex colours encoding the macro
// biome (grass / sand / rock / mountain / riverbed). This shader keeps
// that macro mask and adds what vertex colours cannot: triplanar
// micro-relief, height- and slope-blended albedo, and normal
// perturbation — so banks and hills read as matter, not a colour wash.
// World-space sampling (no UVs needed on the generated mesh).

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
	vec3 base = COLOR.rgb;
	// Triplanar weights from the geometric normal: ground is Y-dominant,
	// steep faces use the XZ plane so rock grain follows the slope.
	// NORMAL is view-space; triplanar weights need the world normal.
	vec3 wn = normalize((VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 w = pow(abs(wn), vec3(3.0));
	w /= max(w.x + w.y + w.z, 0.001);
	vec2 p_xy = v_world.xy;
	vec2 p_yz = v_world.zy;
	vec2 p_xz = v_world.xz;
	// Two-scale detail: a broad mottling plus a fine grain.
	float d_xy = fbm(p_xy * 0.08) * 0.6 + fbm(p_xy * 0.55) * 0.4;
	float d_yz = fbm(p_yz * 0.08) * 0.6 + fbm(p_yz * 0.55) * 0.4;
	float d_xz = fbm(p_xz * 0.08) * 0.6 + fbm(p_xz * 0.55) * 0.4;
	float detail = d_xy * w.z + d_yz * w.x + d_xz * w.y;
	// Slope: steep faces are bare rock no matter what the biome mask says.
	float slope = 1.0 - abs(wn.y);
	float rock_mix = smoothstep(0.25, 0.6, slope);
	vec3 rock = vec3(0.42, 0.40, 0.36) * (0.85 + 0.3 * detail);
	// High ground tints towards grey mountain stone.
	float high = smoothstep(18.0, 45.0, v_world.y);
	vec3 col = mix(base, rock, rock_mix * 0.85);
	col = mix(col, vec3(0.38, 0.42, 0.44), high * 0.45);
	// Micro-relief: brighten ridges, darken hollows. Keep the range
	// modest — the sun + ACES already push highlights hard.
	col *= 0.88 + 0.22 * detail;
	// Normal perturbation from the fine-scale noise gradient.
	float eps = 0.35;
	vec2 g = vec2(
		fbm(p_xz * 0.55 + vec2(eps, 0.0)) - fbm(p_xz * 0.55 - vec2(eps, 0.0)),
		fbm(p_xz * 0.55 + vec2(0.0, eps)) - fbm(p_xz * 0.55 - vec2(0.0, eps)));
	vec3 perturbed_w = normalize(vec3(wn.x - g.x * 0.35, wn.y, wn.z - g.y * 0.35));
	ALBEDO = col;
	NORMAL = normalize((INV_VIEW_MATRIX * vec4(perturbed_w, 0.0)).xyz);
	ROUGHNESS = clamp(0.92 + (detail - 0.5) * 0.12, 0.85, 1.0);
	SPECULAR = 0.45;
	METALLIC = 0.0;
}
