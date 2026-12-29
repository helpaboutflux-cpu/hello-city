shader_type sky;
// Hello City v0.6.0 — dynamic atmospheric sky (no external HDRI, GL Compatibility friendly).
// Gradient atmosphere + layered drifting cumulus (fbm) + sun disc & halo + night stars.
// All colours/energies are driven per time-of-day preset from environment_controller.gd.

uniform vec3 top_color : source_color = vec3(0.16, 0.44, 0.82);
uniform vec3 horizon_color : source_color = vec3(0.74, 0.87, 0.96);
uniform vec3 ground_color : source_color = vec3(0.62, 0.70, 0.78);
uniform vec3 sun_dir = vec3(0.3, 0.75, 0.6);
uniform vec3 sun_color : source_color = vec3(1.0, 0.96, 0.9);
uniform float sun_energy = 1.0;
uniform float sun_disc = 1.0;
uniform vec3 cloud_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 cloud_shadow : source_color = vec3(0.62, 0.68, 0.78);
uniform float cloud_cover = 0.46;
uniform float cloud_scale = 0.85;
uniform float cloud_speed = 0.012;
uniform float star_intensity = 0.0;
uniform float haze = 0.35;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		v += amp * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		amp *= 0.5;
	}
	return v;
}

float star_field(vec3 d) {
	// sparse point stars on a virtual sphere grid
	vec2 uv = vec2(atan(d.z, d.x) * 46.0, d.y * 92.0);
	vec2 g = floor(uv);
	vec2 f = fract(uv) - 0.5;
	float h = hash21(g);
	if (h < 0.965) {
		return 0.0;
	}
	float tw = 0.65 + 0.35 * sin(TIME * 1.7 + h * 91.0);
	float r = length(f + (vec2(hash21(g + 3.1), hash21(g + 7.7)) - 0.5) * 0.5);
	return smoothstep(0.11, 0.0, r) * tw;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;
	float up = clamp(y, 0.0, 1.0);
	// atmosphere gradient (deep zenith -> pale horizon)
	float t = pow(1.0 - up, 2.2);
	vec3 col = mix(top_color, horizon_color, t);
	// warm horizon haze band toward the sun side
	vec3 sd = normalize(sun_dir);
	float sun_dot = dot(dir, sd);
	float toward_sun = max(sun_dot, 0.0);
	float horizon_band = exp(-abs(y) * 5.5);
	col = mix(col, mix(horizon_color, sun_color, 0.55), horizon_band * haze * 0.55 * (0.35 + 0.65 * toward_sun));
	// sun halo + disc
	float halo = pow(toward_sun, 6.0) * 0.22 + pow(toward_sun, 48.0) * 0.55;
	col += sun_color * halo * sun_energy * (0.35 + 0.65 * horizon_band + 0.35 * up);
	float disc = smoothstep(0.99935, 0.99985, sun_dot);
	col = mix(col, sun_color * (3.2 + 1.2 * sun_energy), disc * sun_disc);
	// layered clouds (planar projection, fades toward the horizon)
	if (y > 0.005 && cloud_cover > 0.001) {
		vec2 uv = dir.xz / (y + 0.16) * cloud_scale;
		uv += vec2(TIME * cloud_speed, TIME * cloud_speed * 0.4);
		float n = fbm(uv);
		float n2 = fbm(uv * 2.2 + 5.0);
		float density = n * 0.72 + n2 * 0.28;
		float cov = smoothstep(1.0 - cloud_cover, 1.02 - cloud_cover + 0.22, density);
		float lit = clamp((density - (1.0 - cloud_cover)) * 2.4, 0.0, 1.0);
		// silver lining near the sun
		float rim = pow(toward_sun, 8.0) * 0.55;
		vec3 cc = mix(cloud_shadow, cloud_color, lit);
		cc += sun_color * rim * sun_energy * (1.0 - cov * 0.4);
		float fade = smoothstep(0.0, 0.16, y);
		col = mix(col, cc, cov * fade * 0.92);
	}
	// night stars
	if (star_intensity > 0.001 && y > 0.03) {
		float s = star_field(dir);
		col += vec3(0.86, 0.92, 1.0) * s * star_intensity * smoothstep(0.03, 0.22, y);
	}
	// below horizon: soft ground bounce
	if (y < 0.0) {
		col = mix(col, ground_color, smoothstep(0.0, -0.18, y));
	}
	COLOR = col;
}
