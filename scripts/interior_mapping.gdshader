// Hello City v0.8.0 — cheap interior-mapping facade windows for outer towers / downtown buildings.
//
// v1.0.1 — calm daytime glass tone (real-device 5636/5638 s28·s40: white glowing sticker panels). The quad is
// unshaded, so the old 0.74 concrete wall + 0.52-0.86 day rooms read as pure white. Day wall is now a
// mid blue-grey concrete (0.46-0.50) and day rooms are dim glass (0.28-0.45); night lit rooms are capped below
// the 1.65 Vulkan glow threshold. Placement is now validated against the real model wall in interiors.gd.
//
// Each MultiMesh instance is one facade quad (UV 0..1 = the whole facade). INSTANCE_CUSTOM carries
// (seed, lit_ratio, cols, rows). Every grid cell is one window cell; clear sky-facing wall surround is
// painted in a concrete tone while the window opening ray-marches a tiny room box (back wall + side
// wall + floor / ceiling lamp) from the camera through the window — giving real parallax depth that
// moves as you drive past. Night factor 0 = day (dim blue-grey rooms behind glass), 0.35 = sunset,
// 1 = warm lit rooms (~half the windows) mixed with deep-blue dark ones.
//
// Written for Godot 4.3 gl_compatibility (GLES3): no loops, no derivatives, no texture reads —
// pure arithmetic (one procedural hash), unshaded single pass. Validated headless (parse/import).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform vec3 wall_day : source_color = vec3(0.46, 0.47, 0.50);
uniform vec3 wall_night : source_color = vec3(0.085, 0.095, 0.125);
uniform vec3 glass_tint : source_color = vec3(0.62, 0.78, 0.95);
uniform float room_depth = 1.75;

varying vec4 v_custom;
varying vec3 v_wpos;
varying vec3 v_wnormal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float seed = v_custom.x;
	float lit_ratio = clamp(v_custom.y, 0.0, 1.0);
	float cols = max(v_custom.z, 1.0);
	float rows = max(v_custom.w, 1.0);

	vec2 cell = vec2(UV.x * cols, UV.y * rows);
	vec2 id = floor(cell);
	vec2 f = fract(cell);

	float h_cell = hash21(id + vec2(seed * 91.7 + 3.1, seed * 37.3 + 7.7));
	float h_room = hash21(id * 1.37 + vec2(seed * 17.1 + 1.3, 5.3));
	float h_lit = hash21(id * 2.11 + vec2(seed * 5.7 + 0.4, 11.9));

	// window opening inside the cell (0..1 cell units)
	float wx0 = 0.17;
	float wx1 = 0.83;
	float wy0 = 0.25;
	float wy1 = 0.82;
	bool in_win = (f.x > wx0 && f.x < wx1 && f.y > wy0 && f.y < wy1);
	float is_win = in_win ? 1.0 : 0.0;

	// facade wall: concrete tone per cell + floor slab line + soft shading under the lintel
	vec3 wday = wall_day * (0.86 + 0.24 * h_cell);
	wday *= mix(0.80, 1.0, smoothstep(0.0, 0.08, f.y));
	float slab_line = step(0.50, f.y) * (1.0 - step(0.565, f.y));
	wday *= 1.0 - 0.11 * slab_line;
	vec3 wnight = wall_night * (0.62 + 0.55 * h_cell);
	vec3 wall_col = mix(wday, wnight, night_factor);

	// --- interior mapping room (ray from camera through the window into a box room) ---
	vec2 wuv = vec2((f.x - wx0) / (wx1 - wx0), (f.y - wy0) / (wy1 - wy0));
	vec3 p = vec3(clamp(wuv.x, 0.0, 1.0), clamp(wuv.y, 0.0, 1.0), 0.0);

	vec3 wn = normalize(v_wnormal);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), wn));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 inward = -wn;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 to_cam = normalize(cam - v_wpos);
	vec3 rd = vec3(-dot(to_cam, right), -dot(to_cam, up), -dot(to_cam, inward));
	float rdx = rd.x;
	if (abs(rdx) < 0.0001) {
		rdx = rd.x >= 0.0 ? 0.0001 : -0.0001;
	}
	float rdy = rd.y;
	if (abs(rdy) < 0.0001) {
		rdy = rd.y >= 0.0 ? 0.0001 : -0.0001;
	}
	float rdz = max(rd.z, 0.0001);

	float tx = rd.x > 0.0 ? (1.0 - p.x) / rdx : (0.0 - p.x) / rdx;
	float ty = rd.y > 0.0 ? (1.0 - p.y) / rdy : (0.0 - p.y) / rdy;
	float tz = room_depth / rdz;
	tx = max(tx, 0.0);
	ty = max(ty, 0.0);
	tz = max(tz, 0.0);
	float t = min(tx, min(ty, tz));
	vec3 q = p + rd * t;

	// four room styles per window
	vec3 wall_in = vec3(0.86, 0.80, 0.70);
	vec3 floor_in = vec3(0.45, 0.33, 0.24);
	vec3 furn_in = vec3(0.34, 0.24, 0.18);
	vec3 accent_in = vec3(0.72, 0.28, 0.22);
	if (h_room > 0.75) {
		wall_in = vec3(0.72, 0.80, 0.86);
		floor_in = vec3(0.30, 0.34, 0.40);
		furn_in = vec3(0.20, 0.24, 0.30);
		accent_in = vec3(0.85, 0.70, 0.30);
	} else if (h_room > 0.50) {
		wall_in = vec3(0.90, 0.88, 0.82);
		floor_in = vec3(0.52, 0.40, 0.26);
		furn_in = vec3(0.42, 0.30, 0.20);
		accent_in = vec3(0.30, 0.52, 0.44);
	} else if (h_room > 0.25) {
		wall_in = vec3(0.80, 0.74, 0.80);
		floor_in = vec3(0.38, 0.34, 0.34);
		furn_in = vec3(0.26, 0.26, 0.36);
		accent_in = vec3(0.86, 0.50, 0.26);
	}

	vec3 room_col = wall_in;
	float shade = 1.0;
	float lamp = 0.0;
	bool hit_back = (tz <= tx + 0.0002) && (tz <= ty + 0.0002);
	bool hit_side = (tx <= ty + 0.0002);
	if (hit_back) {
		// back wall: desk / shelf silhouette, picture frame, curtains at the edges
		room_col = wall_in * 0.94;
		shade = 0.92;
		if (q.y < 0.30) {
			room_col = mix(furn_in * 0.8, floor_in, smoothstep(0.18, 0.30, q.y));
		} else if (q.y < 0.46 && q.x > 0.12 && q.x < 0.88) {
			room_col = furn_in;
		}
		if (q.x > 0.34 && q.x < 0.60 && q.y > 0.55 && q.y < 0.79) {
			room_col = accent_in;
		}
		float cedge = min(q.x, 1.0 - q.x);
		room_col = mix(vec3(0.72, 0.70, 0.64), room_col, smoothstep(0.02, 0.13, cedge));
	} else if (hit_side) {
		// side wall with a door / shelf patch
		room_col = wall_in * 0.78;
		shade = 0.80;
		if (q.z > room_depth * 0.25 && q.z < room_depth * 0.75 && q.y > 0.25 && q.y < 0.72) {
			room_col = mix(wall_in * 0.78, furn_in * 0.7, 0.65);
		}
	} else if (rd.y > 0.0) {
		// floor
		room_col = floor_in * 0.88;
		shade = 0.78;
	} else {
		// ceiling with a round ceiling lamp
		room_col = vec3(0.93, 0.91, 0.86);
		shade = 1.0;
		float dl = distance(q.xz, vec2(0.5, room_depth * 0.42));
		if (dl < 0.14) {
			room_col = vec3(1.0, 0.90, 0.68);
			lamp = 1.0;
		}
	}

	float depth_fog = mix(0.52, 1.0, exp(-t * 0.55));
	float lit = step(1.0 - lit_ratio, h_lit);
	// day: daylight-dimmed room behind glass; night: lit rooms glow warm, dark rooms deep blue
	vec3 day_room = room_col * (0.26 + 0.18 * shade) + glass_tint * 0.07;
	vec3 night_lit = room_col * vec3(1.05, 0.92, 0.74) * (0.95 + 0.35 * lamp) * shade;
	vec3 night_dark = room_col * 0.13 + vec3(0.020, 0.030, 0.055);
	vec3 night_room = mix(night_dark, night_lit, lit);
	vec3 room = mix(day_room, night_room, night_factor) * depth_fog;
	// glass reflection of the sky (stronger by day and at glancing angles)
	float ndv = clamp(dot(to_cam, wn), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 3.0);
	room = mix(room, glass_tint * mix(0.95, 0.22, night_factor), fres * mix(0.34, 0.16, night_factor));
	// inner frame shadow
	float edge = min(min(wuv.x, 1.0 - wuv.x), min(wuv.y, 1.0 - wuv.y));
	room *= mix(0.70, 1.0, smoothstep(0.0, 0.05, edge));

	ALBEDO = mix(wall_col, room, is_win);
}
