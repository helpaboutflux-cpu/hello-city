// Hello City v1.0.1 — beach sand: wet-sand <-> dry-sand PBR gradient.
// Near the waterline (world z close to shore_z) the sand is dark, saturated and glossy (wet, low roughness);
// inland toward the boardwalk it fades to warm dry sand with a matte finish (high roughness). A gentle
// swash rhythm slowly pushes the wet edge in and out; a procedural grain + ripple normal adds PBR texture.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform float shore_z = 360.0;
uniform float wet_width = 15.0;
uniform vec3 wet_col : source_color = vec3(0.40, 0.32, 0.23);
uniform vec3 damp_col : source_color = vec3(0.68, 0.56, 0.40);
uniform vec3 dry_col : source_color = vec3(0.93, 0.82, 0.62);
uniform float grain_strength = 0.10;

varying vec3 wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// metres inland from the waterline (0 at the water, ~42 at the boardwalk)
	float d = max(shore_z - wpos.z, 0.0);
	// swash: the wet edge breathes ~1.6 m in and out with the wave rhythm
	float swash = (sin(TIME * 1.5 + wpos.x * 0.02) * 0.5 + 0.5) * 1.6;
	float d_eff = max(d - swash, 0.0);
	float k_wet = 1.0 - smoothstep(0.0, wet_width * 0.55, d_eff);
	float k_dry = smoothstep(wet_width * 0.40, wet_width * 2.5, d_eff);
	vec3 col = mix(damp_col, dry_col, k_dry);
	col = mix(col, wet_col, k_wet * 0.92);
	// grain: fine speckle + soft dune ripple bands
	float speck = hash21(floor(wpos.xz * 9.0));
	float bands = sin(wpos.x * 0.55 + sin(wpos.z * 0.45) * 2.0) * 0.5 + 0.5;
	col *= 1.0 - grain_strength * 0.5 + grain_strength * (speck * 0.65 + bands * 0.35);
	// ripple normal (gentle dunes + wet film smoothing)
	float r1 = sin(wpos.x * 0.55 + wpos.z * 0.35) * 0.030;
	float r2 = sin(wpos.z * 1.25 - wpos.x * 0.20) * 0.018;
	vec3 wn = normalize(vec3(r1, 1.0, r2));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = col;
	// wet sand: glossy (low roughness) · dry sand: matte
	float dry = clamp(smoothstep(wet_width * 0.15, wet_width * 1.15, d_eff), 0.0, 1.0);
	ROUGHNESS = mix(0.20, 0.90, dry);
	METALLIC = 0.0;
	SPECULAR = mix(0.55, 0.25, dry);
}
