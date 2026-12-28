shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Hello City — lightweight GPU tree wind shader (Godot 4.3 / GL Compatibility friendly).
// World-space sway weighted by height (trunk base pinned, crown/fronds bend) with a
// per-tree phase taken from the instance world position so trees never sway in unison.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float use_texture = 1.0;
uniform float alpha_scissor = 0.0;

group_uniforms wind;
uniform vec3 wind_dir = vec3(0.86, 0.0, 0.51);
uniform float wind_speed = 1.0;
// World-space metres the top of the tree can travel at full height weight.
uniform float sway_amp = 0.24;
// Extra high-frequency leaf flutter (world-space metres).
uniform float flutter_amp = 0.06;
// World-space Y where sway starts / reaches full weight (trunk base stays pinned).
uniform float height_start = 3.2;
uniform float height_full = 10.2;
uniform float gust_speed = 0.55;

group_uniforms surface;
uniform float roughness = 0.88;
uniform float specular = 0.22;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = clamp((wp.y - height_start) / max(height_full - height_start, 0.01), 0.0, 1.0);
	float w = h * h * (3.0 - 2.0 * h);
	// Per-instance world seed (depends on tree position, not on vertex position)
	float ph = dot(MODEL_MATRIX[3].xyz, vec3(0.413, 0.071, 0.587));
	float t = TIME * wind_speed;
	float s1 = sin(t * 0.95 + ph + wp.x * 0.085 + wp.z * 0.06);
	float s2 = sin(t * 1.90 + ph * 1.7 + wp.z * 0.16 + 1.3);
	float s3 = sin(TIME * gust_speed + ph * 0.6 + wp.x * 0.03 + 0.4);
	float gust = 0.58 + 0.28 * s3;
	float sway = (s1 * 0.62 + s2 * 0.22) * gust;
	vec3 wdir = normalize(wind_dir);
	vec3 off_w = wdir * (sway * sway_amp * w);
	off_w.y -= abs(sway) * sway_amp * 0.16 * w;

	// subtle per-vertex leaf flutter
	float f1 = sin(t * 5.7 + wp.x * 2.9 + wp.z * 2.3 + wp.y * 1.7);
	float f2 = sin(t * 8.3 + wp.y * 3.1 + wp.x * 1.9 + ph);
	vec3 flutter = vec3(f1 * 0.60, f2 * 0.45, -f1 * 0.35 + f2 * 0.30);
	off_w += flutter * flutter_amp * w * (0.55 + 0.45 * s1);

	// World-space offset -> mesh local space (handles node rotation & scale)
	mat3 m3 = mat3(MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, MODEL_MATRIX[2].xyz);
	VERTEX += inverse(m3) * off_w;
}

void fragment() {
	vec4 alb = albedo_tint;
	if (use_texture > 0.5) {
		alb *= texture(albedo_tex, UV);
	}
	ALBEDO = alb.rgb;
	if (alpha_scissor > 0.01) {
		ALPHA = alb.a;
		ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	}
	ROUGHNESS = roughness;
	SPECULAR = specular;
	BACKLIGHT = alb.rgb * 0.16;
}
