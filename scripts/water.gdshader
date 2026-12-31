shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back;

// Physically-plausible river water: the channel shape comes from the CPU
// (River1982/RiverShape) via a 1-D half-width lookup texture, but the
// surface itself is rendered with perturbed normals, Fresnel sky reflection
// and a directional sun glint — the same specular path the rest of the
// scene uses, so water and terrain light consistently.
// Semi-transparent: alpha falls with depth (shallow banks show the bed
// beneath), and depth_prepass_alpha keeps entities sorted correctly.
// The river is mirrored-playfield centred: centre_x == 0.

uniform sampler2D u_hw;      // R8: half_width / 64.0, one texel per slice
uniform float u_zmin = 0.0;  // world Z of texel 0
uniform float u_zspan = 2560.0;
uniform float u_hw_max = 64.0;
uniform vec3 u_sun_dir = vec3(0.551, 0.752, -0.361); // toward sun (unit length)
uniform vec3 u_sky_color : source_color = vec3(0.42, 0.58, 0.78);

uniform vec4 deep_color : source_color = vec4(0.04, 0.19, 0.26, 1.0);
uniform vec4 mid_color : source_color = vec4(0.07, 0.34, 0.40, 1.0);
uniform vec4 foam_color : source_color = vec4(0.85, 0.93, 0.94, 1.0);

varying vec3 v_world;

float river_half_width(float z) {
	float u = clamp((z - u_zmin) / u_zspan, 0.0, 1.0);
	return texture(u_hw, vec2(u, 0.5)).r * u_hw_max;
}

// Cheap value noise (2 octaves) for foam breakup and normal detail.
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
	return vnoise(p) * 0.65 + vnoise(p * 2.13) * 0.35;
}

// Surface normal from two travelling sine waves plus fbm micro-detail.
// Returns a unit up-perturbed normal in world space.
vec3 water_normal(vec2 p) {
	float t = TIME;
	float amp = 0.03;
	vec2 grad = vec2(
		sin(p.y * 0.55 + t * 2.1 + sin(p.x * 0.35) * 1.5) * 0.55
		+ sin(p.y * 1.7 - t * 3.4 + sin(p.x * 0.9) * 2.0) * 0.30
		+ (fbm(p * 0.45 + vec2(0.0, -t * 0.25)) - 0.5) * 0.6,
		sin(p.x * 0.5 + t * 1.7 + sin(p.y * 0.4) * 1.2) * 0.55
		+ sin(p.x * 1.9 + t * 2.9) * 0.30
		+ (fbm(p * 0.45 + vec2(-t * 0.2, 0.0)) - 0.5) * 0.6);
	return normalize(vec3(-grad.x * amp, 1.0, -grad.y * amp));
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float hw = river_half_width(v_world.z);
	float band = abs(v_world.x);
	vec2 p = vec2(v_world.x * 0.6, v_world.z * 0.6);

	// Depth: darker mid-channel, shallower / greener near the banks.
	float depth_f = smoothstep(hw, hw - 16.0, band);
	vec3 col = mix(deep_color.rgb, mid_color.rgb, depth_f * 0.75);
	// Subsurface scatter: shallow water glows green-gold where sun
	// light passes through to the bed.
	float shore = 1.0 - smoothstep(0.0, 10.0, hw - band);
	col = mix(col, vec3(0.25, 0.55, 0.42), shore * 0.35);
	// Caustic-like sparkle in the shallows: fast, fine noise gated by shore.
	float caustic = fbm(vec2(v_world.x * 1.4, v_world.z * 1.4 - TIME * 1.1));
	col += vec3(0.35, 0.45, 0.4) * shore * smoothstep(0.72, 0.95, caustic) * 0.35;

	// (No global streak term — broad sine bands read as ribbons, not
	// water. Motion comes from the normal perturbation + shore caustics.)

	// water_normal() returns a WORLD-space normal; Godot's NORMAL
	// built-in is view-space, so convert before use.
	vec3 wn = water_normal(p);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	vec3 view_dir = normalize(VIEW);

	// Fresnel: grazing angles see the sky, head-on angles see the water body.
	float fresnel = pow(1.0 - max(dot(view_dir, n), 0.0), 5.0);
	fresnel = mix(0.04, 1.0, fresnel);
	vec3 sky_reflect = u_sky_color * (0.85 + 0.3 * n.x);
	col = mix(col, sky_reflect, clamp(fresnel * 0.75 + 0.12, 0.0, 1.0));

	// Directional sun glint on the perturbed surface (Blinn-Phong).
	vec3 half_vec = normalize(view_dir + u_sun_dir);
	float spec = pow(max(dot(n, half_vec), 0.0), 220.0);
	col += vec3(1.0, 0.95, 0.8) * spec * 2.2;
	float broad = pow(max(dot(n, half_vec), 0.0), 24.0);
	col += vec3(0.5, 0.55, 0.6) * broad * 0.12;

	// Bank foam: a thin noise-broken line hugging both shores. The
	// sigma must stay well under the channel half-width (~12 m) or
	// narrow sections foam over their whole surface.
	float edge = (band - hw) / 0.7;
	float foam = exp(-edge * edge);
	float break_ = fbm(vec2(v_world.x * 0.7, v_world.z * 0.35 - TIME * 0.6));
	float foam_amt = clamp(foam * (0.45 + 0.55 * break_) * 0.3, 0.0, 0.3);
	col = mix(col, foam_color.rgb, foam_amt);

	ALBEDO = col;
	NORMAL = n;
	ROUGHNESS = 0.22;
	SPECULAR = 0.65;
	METALLIC = 0.0;
	// Water stays essentially opaque (0.92 near the banks, 1.0 deep) so
	// the ground under it never reads as translucent glass; the depth
	// tint above already sells shallows without see-through.
	ALPHA = mix(0.92, 1.0, depth_f);
}
