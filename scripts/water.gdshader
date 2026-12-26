shader_type spatial;

// Stylized opaque water: depth tint, moving current streaks, foam hugging
// the banks and a slow sun glint. All animation is fragment-side so a single
// huge quad is enough.
//
// The 1982 river's channel shape lives on the CPU (River1982/RiverShape),
// so the bank geometry is fed in as a 1-D lookup texture: one half-width
// sample per 10 m across the streamed window, refreshed every frame by
// RiverWorld. The river is mirrored-playfield centred: centre_x == 0.

uniform sampler2D u_hw;      // R8: half_width / 64.0, one texel per slice
uniform float u_zmin = 0.0;  // world Z of texel 0
uniform float u_zspan = 2560.0;
uniform float u_hw_max = 64.0;

uniform vec4 deep_color : source_color = vec4(0.04, 0.19, 0.26, 1.0);
uniform vec4 mid_color : source_color = vec4(0.07, 0.34, 0.40, 1.0);
uniform vec4 foam_color : source_color = vec4(0.78, 0.90, 0.92, 1.0);

varying vec3 v_world;

float river_center(float z) {
	return 0.0; // the Atari playfield was mirrored — the river never wanders
}

float river_half_width(float z) {
	float u = clamp((z - u_zmin) / u_zspan, 0.0, 1.0);
	return texture(u_hw, vec2(u, 0.5)).r * u_hw_max;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float cx = river_center(v_world.z);
	float hw = river_half_width(v_world.z);
	float band = abs(v_world.x - cx);

	// depth tint: darker mid-channel, lighter near the banks
	float depth_f = smoothstep(hw, hw - 16.0, band);
	float ripple = 0.5 + 0.5 * sin(v_world.z * 0.55 + TIME * 2.2 + sin(v_world.x * 0.35) * 1.5);
	vec3 col = mix(deep_color.rgb, mid_color.rgb, clamp(depth_f * 0.55 + ripple * 0.35, 0.0, 1.0));

	// drifting current streaks downstream (subtle — this is a river, not foam)
	float streak = smoothstep(0.82, 0.99,
			0.5 + 0.5 * sin(v_world.z * 0.9 - TIME * 3.2 + sin(v_world.x * 0.5 + TIME * 0.6) * 2.0));
	col = mix(col, foam_color.rgb, streak * 0.14);

	// thin foam line hugging both banks
	float edge = (band - hw) / 2.2;
	float foam = exp(-edge * edge);
	col = mix(col, foam_color.rgb, clamp(foam * (0.30 + 0.20 * ripple), 0.0, 0.45));

	// slow sun glint sweeping along the river
	float glint = pow(max(sin(v_world.z * 0.11 - TIME * 0.7), 0.0), 30.0);
	col += vec3(0.45, 0.5, 0.55) * glint * 0.12;

	ALBEDO = col;
	ROUGHNESS = 0.4;
	METALLIC = 0.0;
}