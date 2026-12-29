// Hello City v1.0.1 — beach ocean water (Forward Mobile / Vulkan friendly: pure arithmetic, no textures,
// no loops). Replaces the four flat single-colour strips (mat_ocean / mat_ocean_mid / mat_ocean_shallow /
// mat_foam) with one animated surface:
//   ・ gentle analytic swell (vertex height wave) + ripple normal (fragment, drives the PBR sun specular)
//   ・ deep-ocean navy <-> turquoise shallow gradient along world Z (shore -> open sea)
//   ・ rolling white shore-foam swash line at the waterline + drifting foam flecks offshore
//   ・ fresnel sky lift so the horizon picks up the HDRI sky colour
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform float shore_z = 360.0;
uniform float deep_span = 520.0;
uniform vec3 shallow_col : source_color = vec3(0.16, 0.72, 0.74);
uniform vec3 mid_col : source_color = vec3(0.04, 0.44, 0.62);
uniform vec3 deep_col : source_color = vec3(0.015, 0.13, 0.32);
uniform vec3 foam_col : source_color = vec3(0.94, 0.98, 1.0);
uniform vec3 sky_tint : source_color = vec3(0.62, 0.78, 0.92);
uniform float wave_height = 0.10;
uniform float foam_width = 7.0;

varying vec3 wpos;

float wave_h(vec2 p, float t) {
	float h = sin(p.x * 0.11 + t * 0.9) * 0.50;
	h += sin(p.y * 0.15 - t * 1.1) * 0.35;
	h += sin((p.x + p.y) * 0.07 + t * 0.6) * 0.40;
	h += sin(p.x * 0.37 - p.y * 0.21 + t * 1.7) * 0.18;
	return h;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float edge = clamp((wpos.z - shore_z) / 18.0, 0.0, 1.0);
	VERTEX.y += wave_h(wpos.xz, TIME) * wave_height * edge;
}

void fragment() {
	float t = TIME;
	float d = max(wpos.z - shore_z, 0.0);
	// ---- depth colour gradient: turquoise shallow -> teal mid -> deep navy ----
	float k1 = smoothstep(0.0, deep_span * 0.28, d);
	float k2 = smoothstep(deep_span * 0.22, deep_span, d);
	vec3 base = mix(shallow_col, mid_col, k1);
	base = mix(base, deep_col, k2);
	// ---- ripple normal from the analytic wave gradient (PBR specular glints follow the sun) ----
	float e = 0.35;
	float hx = wave_h(wpos.xz + vec2(e, 0.0), t) - wave_h(wpos.xz - vec2(e, 0.0), t);
	float hz = wave_h(wpos.xz + vec2(0.0, e), t) - wave_h(wpos.xz - vec2(0.0, e), t);
	float amp = mix(0.60, 0.22, k2);
	vec3 wn = normalize(vec3(-hx * amp, 1.0, -hz * amp));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	// ---- shore foam: rolling swash bands that run up to the waterline ----
	float swash = sin(d * 0.55 + t * 1.5) * 0.5 + 0.5;
	float band1 = smoothstep(foam_width, 0.0, d) * smoothstep(0.0, 0.5, d);
	float band2 = smoothstep(foam_width * 1.8, foam_width * 0.5, d) * (1.0 - smoothstep(foam_width * 0.5, foam_width * 0.95, d));
	float foam = clamp(band1 * (0.42 + 0.58 * swash) + band2 * swash * 0.38 + smoothstep(0.34, 0.02, d) * 0.80, 0.0, 1.0);
	// drifting foam flecks offshore
	float fleck = sin(wpos.x * 0.21 + t * 0.8) * sin(wpos.z * 0.33 - t * 0.6) * 0.5 + 0.5;
	foam += smoothstep(0.86, 1.0, fleck) * 0.22 * smoothstep(36.0, 90.0, d) * (1.0 - smoothstep(150.0, 260.0, d));
	foam = clamp(foam, 0.0, 1.0);
	// ---- fresnel sky lift ----
	float ndv = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	vec3 col = mix(base, sky_tint, pow(1.0 - ndv, 4.0) * 0.38);
	ALBEDO = mix(col, foam_col, foam);
	ROUGHNESS = mix(0.06, 0.55, foam);
	METALLIC = 0.0;
	SPECULAR = mix(0.65, 0.25, foam);
}
