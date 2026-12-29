extends Node3D
# Hello City v0.7.0 — time-of-day controller driven by REAL Poly Haven CC0 HDRI skies (day / sunset / night).
#
# v0.7.0 (real-device feedback 6058 / 6061 / 6064):
#  - The v0.6.0 procedural sky shader rendered as a pure-white sky on the Galaxy S26 (gl_compatibility), and
#    its glow/fog/exposure pushed the whole day + night sky to #FFFFFF. Replaced by three 1024x512 Radiance
#    HDR panoramas on a PanoramaSkyMaterial (the gl_compatibility-safe path):
#       day    = kloofendal_48d_partly_cloudy_puresky.hdr  (blue sky + cumulus + sun)
#       sunset = qwantani_sunset_puresky.hdr               (deep blue zenith + golden-orange horizon)
#       night  = kloppenheim_02_puresky.hdr                (dark blue night, stars, moon glow)
#  - environment.background_mode = BG_SKY, ambient_light_source = AMBIENT_SOURCE_SKY,
#    reflected_light_source = REFLECTION_SOURCE_SKY: car paint / glass / windows now mirror the real HDRI sky.
#  - exposure, glow threshold (>= 1.2), fog colour / density / start distance are re-tuned per preset so the
#    day sky stays blue (never white), whites stay crisp against the sky, and the night sky stays deep navy.
#  - DirectionalLight3D sun/moon direction matches the HDRI sun position measured offline with
#    tools/hdr_tool.py (day: elevation 49° az 35.5°; sunset: 3° az 3.7° -> light clamped to 8°; night: 11.5° az 35.8°).
#  - The old procedural sky shader (scripts/sky_shader.gdshader) is kept only as an automatic fallback if an
#    HDRI texture fails to load.
# v0.9.0 — day preset is now a golden-hour afternoon: low warm sun (pitch -24°, colour (1.0, 0.84, 0.62),
# energy 1.42) + opposite shadowless cool sky fill (46, 64, 100 % blue at 0.34) + softer, calmer depth fog.
# The day HDRI panorama (light sky-blue, dark_navy 0 %) is NOT changed.
# Cycles with T or the HUD toggle: day -> sunset -> night (sky texture swaps instantly, light/grade/fog blend 1.4 s).

signal time_changed(preset: String)

const ORDER := ["day", "sunset", "night"]
const SKY_SHADER := "res://scripts/sky_shader.gdshader"
const HDRI_FILES := {
	"day": "res://assets/textures/hdri/sky_day.hdr",
	"sunset": "res://assets/textures/hdri/sky_sunset.hdr",
	"night": "res://assets/textures/hdri/sky_night.hdr",
}
const HDRI_MIN_WIDTH := 1024
const HDRI_MAX_WIDTH := 2048

# shadow + grade constants (v0.7.0: 160 m 4-split PSSM — tighter range = crisper near shadows + cheaper)
const SHADOW_MAX_DISTANCE := 160.0
const SHADOW_SPLIT_1 := 0.09
const SHADOW_SPLIT_2 := 0.25
const SHADOW_SPLIT_3 := 0.52
const SHADOW_BIAS := 0.04
const SHADOW_NORMAL_BIAS := 0.8

# v1.0.1 — conservative Forward Mobile (Vulkan) glow limits (real-device 5639 s05/s42: a single bright
# emissive lamp flooded ~70% of the screen with a cyan/white bloom cloud). Hard safety rails, enforced in
# _create_environment() and again in _apply_state() so no preset can ever exceed them.
const GLOW_INTENSITY_MAX := 0.35
const GLOW_HDR_THRESHOLD_MIN := 1.65
const GLOW_HDR_LUMINANCE_CAP := 2.2
const GLOW_BLOOM_MAX := 0.04

# v0.7.0 presets — sun_pitch / sun_yaw derived from the HDRI sun pixel (see header).
#  sky_energy       : PanoramaSkyMaterial.energy_multiplier (keeps the HDR sky from blowing out to white)
#  ambient_energy   : ambient_light_energy with AMBIENT_SOURCE_SKY (sky radiance average × this)
#  glow / glow_threshold : only the sun disc / lamps bloom; whites (walls, signs) never do (threshold >= 1.15)
const PRESETS := {
	"day": {
		# v0.9.0 — GOLDEN HOUR afternoon light: low warm sun (~24° elevation) vs cool sky-blue fill in the
		# shaded faces (reference photo 6071). The HDRI day sky itself is untouched (light sky-blue, no navy)
		# so sky_energy / exposure stay at the v0.8.0 values proven by T53.
		"sun_pitch": -24.0, "sun_yaw": 150.0,
		"sun_color": Color(1.0, 0.84, 0.62), "sun_energy": 1.42,
		"fill_color": Color(0.46, 0.64, 1.0), "fill_energy": 0.34,
		"sky_top": Color(0.13, 0.42, 0.84), "sky_horizon": Color(0.70, 0.86, 0.97),
		"ground_horizon": Color(0.58, 0.68, 0.78), "ground_bottom": Color(0.22, 0.26, 0.30),
		"ambient_color": Color(0.52, 0.66, 0.92), "ambient_energy": 0.64,
		"fog_color": Color(0.80, 0.86, 0.94), "fog_density": 0.24, "fog_begin": 95.0, "fog_end": 860.0,
		"exposure": 0.80, "contrast": 1.10, "saturation": 1.18,
		"night": 0.0, "sky_energy": 1.05, "sky_haze_affect": 0.04,
		"cloud_color": Color(1.0, 0.99, 0.97), "cloud_shadow": Color(0.60, 0.67, 0.79),
		"cloud_cover": 0.46, "cloud_scale": 0.85, "cloud_speed": 0.012,
		"sun_disc": 1.0, "star_intensity": 0.0, "haze": 0.35,
		"glow": 0.22, "glow_threshold": 1.85, "glow_bloom": 0.0,
	},
	"sunset": {
		"sun_pitch": -8.0, "sun_yaw": 176.4,
		"sun_color": Color(1.0, 0.62, 0.40), "sun_energy": 1.02,
		"fill_color": Color(0.66, 0.58, 0.86), "fill_energy": 0.14,
		"sky_top": Color(0.14, 0.22, 0.50), "sky_horizon": Color(1.0, 0.62, 0.52),
		"ground_horizon": Color(0.90, 0.62, 0.50), "ground_bottom": Color(0.17, 0.17, 0.27),
		"ambient_color": Color(0.76, 0.62, 0.64), "ambient_energy": 1.05,
		"fog_color": Color(0.88, 0.64, 0.56), "fog_density": 0.30, "fog_begin": 130.0, "fog_end": 720.0,
		"exposure": 0.95, "contrast": 1.10, "saturation": 1.18,
		"night": 0.35, "sky_energy": 0.30, "sky_haze_affect": 0.05,
		"cloud_color": Color(1.0, 0.76, 0.60), "cloud_shadow": Color(0.36, 0.28, 0.44),
		"cloud_cover": 0.52, "cloud_scale": 0.9, "cloud_speed": 0.014,
		"sun_disc": 1.0, "star_intensity": 0.06, "haze": 0.55,
		"glow": 0.26, "glow_threshold": 1.75, "glow_bloom": 0.0,
	},
	"night": {
		"sun_pitch": -11.5, "sun_yaw": 144.3,
		"sun_color": Color(0.58, 0.70, 1.0), "sun_energy": 0.34,
		"fill_color": Color(0.40, 0.52, 0.86), "fill_energy": 0.0,
		"sky_top": Color(0.018, 0.032, 0.085), "sky_horizon": Color(0.07, 0.11, 0.22),
		"ground_horizon": Color(0.06, 0.09, 0.16), "ground_bottom": Color(0.02, 0.03, 0.05),
		"ambient_color": Color(0.30, 0.40, 0.64), "ambient_energy": 2.1,
		"fog_color": Color(0.05, 0.08, 0.16), "fog_density": 0.40, "fog_begin": 90.0, "fog_end": 500.0,
		"exposure": 1.05, "contrast": 1.10, "saturation": 1.18,
		"night": 1.0, "sky_energy": 0.50, "sky_haze_affect": 0.04,
		"cloud_color": Color(0.22, 0.27, 0.40), "cloud_shadow": Color(0.05, 0.07, 0.14),
		"cloud_cover": 0.28, "cloud_scale": 0.8, "cloud_speed": 0.008,
		"sun_disc": 0.0, "star_intensity": 1.0, "haze": 0.25,
		"glow": 0.30, "glow_threshold": 1.65, "glow_bloom": 0.02,
	},
}

var current: String = "day"
var sun: DirectionalLight3D
# v0.9.0 — cool sky-blue fill light (no shadows): the shaded side of every car / wall / road picks up a
# cool blue-violet bounce against the warm golden key, giving the warm-vs-cool colour temperature split.
var fill: DirectionalLight3D
var env: Environment
var sky: Sky
var sky_mat                 # PanoramaSkyMaterial (v0.7.0 HDRI) or ShaderMaterial (fallback)
var sky_fallback_mat: ShaderMaterial
var hdri_textures: Dictionary = {}     # preset -> Texture2D (loaded .hdr panorama)
var hdri_ok: bool = false
var hdri_info: Dictionary = {}         # preset -> {width, height, path, bytes}
var night_lights: Array = []
var world_ref: Node = null      # v0.3.1: WorldBuilder (lamp bulb / window materials / lamp pool)
var night_factor: float = 0.0
var _pool_timer: float = 0.0

var _from: Dictionary = {}
var _to: Dictionary = {}
var _t: float = 1.0
var _dur: float = 1.4


func _load_hdri() -> void:
	hdri_textures.clear()
	hdri_info.clear()
	for k in ORDER:
		var path: String = HDRI_FILES[k]
		if not ResourceLoader.exists(path):
			continue
		var tex = load(path)
		if tex == null or not (tex is Texture2D):
			continue
		var t: Texture2D = tex
		var w: int = t.get_width()
		var h: int = t.get_height()
		hdri_textures[k] = t
		hdri_info[k] = {"width": w, "height": h, "path": path, "bytes": FileAccess.get_file_as_bytes(path).size() if FileAccess.file_exists(path) else 0}
	hdri_ok = hdri_textures.size() == ORDER.size() and hdri_textures.has("day") and hdri_textures.has("sunset") and hdri_textures.has("night")


func setup(lights: Array, world_node: Node = null) -> void:
	night_lights = lights
	world_ref = world_node
	env = Environment.new()
	sky = Sky.new()
	_load_hdri()
	if hdri_ok:
		# --- v0.7.0: real HDRI panorama sky (gl_compatibility-safe) ---
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = hdri_textures["day"]
		pm.energy_multiplier = float(PRESETS["day"]["sky_energy"])
		pm.filter = true
		sky_mat = pm
		sky_fallback_mat = null
	else:
		# --- fallback only: v0.6.0 procedural shader (never used when the 3 HDRI files load) ---
		sky_fallback_mat = ShaderMaterial.new()
		sky_fallback_mat.shader = load(SKY_SHADER)
		sky_mat = sky_fallback_mat
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	# static HDRI panorama: Godot's recommended automatic radiance update (Compatibility-safe)
	sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# v0.7.0 — ambient + reflections come from the HDRI sky (real sky light, sky reflections on paint / glass)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_color = Color(0.56, 0.68, 0.88)
	env.ambient_light_energy = float(PRESETS["day"]["ambient_energy"])
	# ACES tonemapping (supported by Godot 4.3 GL Compatibility) — crisp highlights, no white clipping.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(PRESETS["day"]["exposure"])
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# colour grade: sharper contrast + richer but natural saturation
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.12
	env.adjustment_brightness = 1.0
	# depth fog: clear near field, gentle haze only far away (buildings stay sharp & saturated)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.64, 0.80, 0.95)
	env.fog_density = 0.32
	env.fog_depth_begin = 120.0
	env.fog_depth_end = 780.0
	env.fog_depth_curve = 1.3
	env.fog_sky_affect = 0.04
	env.fog_sun_scatter = 0.05
	# v1.0.1 — conservative glow: high threshold (1.65-1.85), luminance cap 2.2, bloom 0, and ONLY the
	# two tightest glow mips (levels 2-3) so a bright lamp / sun disc gets a small soft halo instead of the
	# v0.9.0 wide-mip additive cloud that filled the Vulkan screen (5639 s05/s42).
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_strength = 0.80
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.85
	env.glow_hdr_scale = 1.0
	env.glow_hdr_luminance_cap = GLOW_HDR_LUMINANCE_CAP
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for g_lv in range(7):
		env.set_glow_level(g_lv, 0.0)
	env.set_glow_level(1, 0.55)   # glow level 2 (tight halo)
	env.set_glow_level(2, 0.35)   # glow level 3
	env.set_glow_level(3, 0.00)   # wide mips (levels 4-7) stay OFF — these produced the screen-filling cloud
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	# v0.7.0 building shadows: 4-split PSSM out to 160 m (tighter range = crisper + cheaper than 220 m)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = SHADOW_MAX_DISTANCE
	sun.directional_shadow_split_1 = SHADOW_SPLIT_1
	sun.directional_shadow_split_2 = SHADOW_SPLIT_2
	sun.directional_shadow_split_3 = SHADOW_SPLIT_3
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = SHADOW_BIAS
	sun.shadow_normal_bias = SHADOW_NORMAL_BIAS
	sun.shadow_blur = 1.0
	add_child(sun)
	# v0.9.0 — opposite-side cool sky fill (shadowless): cool blue shaded faces vs warm golden sunlit faces
	fill = DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.shadow_enabled = false
	fill.light_specular = 0.15
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(fill)
	var day: Dictionary = PRESETS["day"]
	_apply_state(day)
	_apply_sky("day", day)
	_set_night_factor(0.0)


func select(preset: String) -> void:
	if not PRESETS.has(preset) or preset == current:
		return
	_from = _capture_current()
	_to = PRESETS[preset]
	current = preset
	_t = 0.0
	# instant HDRI swap (PanoramaSkyMaterial cannot cross-fade); light / grade / fog blend over 1.4 s
	_apply_sky(preset, _to)
	time_changed.emit(current)


func cycle() -> void:
	var i := ORDER.find(current)
	select(ORDER[(i + 1) % ORDER.size()])


func _capture_current() -> Dictionary:
	# current interpolated state between _from and _to at _t
	if _to.is_empty() or _t >= 1.0:
		return PRESETS[current].duplicate()
	return _blend(_from, _to, _t)


func _process(delta: float) -> void:
	if _t < 1.0 and not _to.is_empty():
		_t = minf(1.0, _t + delta / _dur)
		var e := _t * _t * (3.0 - 2.0 * _t)
		var st := _blend(_from, _to, e)
		_apply_state(st)
		_set_night_factor(st["night"])
	_update_lamp_pool(delta)


func _blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k in b.keys():
		if b[k] is Color:
			out[k] = (a[k] as Color).lerp(b[k] as Color, t)
		else:
			out[k] = lerpf(float(a[k]), float(b[k]), t)
	return out


func _apply_sky(key: String, s: Dictionary) -> void:
	# the HDRI panorama itself + its exposure (energy_multiplier keeps the HDR sky in range) and, for the
	# fallback shader, the v0.6.0 procedural uniforms.
	if hdri_ok and sky_mat is PanoramaSkyMaterial:
		var tex: Texture2D = hdri_textures.get(key, hdri_textures["day"])
		if sky_mat.panorama != tex:
			sky_mat.panorama = tex
		sky_mat.energy_multiplier = float(s.get("sky_energy", 1.0))
		return
	if sky_fallback_mat != null:
		var sp := sun.get_global_transform().basis.z
		var sun_dir: Vector3 = sp.normalized()
		sky_fallback_mat.set_shader_parameter("top_color", s["sky_top"])
		sky_fallback_mat.set_shader_parameter("horizon_color", s["sky_horizon"])
		sky_fallback_mat.set_shader_parameter("ground_color", s["ground_horizon"].lerp(s["ground_bottom"], 0.5))
		sky_fallback_mat.set_shader_parameter("sun_dir", sun_dir)
		sky_fallback_mat.set_shader_parameter("sun_color", s["sun_color"])
		sky_fallback_mat.set_shader_parameter("sun_energy", 0.45 + 0.55 * (1.0 - float(s["night"])))
		sky_fallback_mat.set_shader_parameter("sun_disc", float(s.get("sun_disc", 1.0)))
		sky_fallback_mat.set_shader_parameter("cloud_color", s.get("cloud_color", Color(1, 1, 1)))
		sky_fallback_mat.set_shader_parameter("cloud_shadow", s.get("cloud_shadow", Color(0.6, 0.67, 0.79)))
		sky_fallback_mat.set_shader_parameter("cloud_cover", float(s.get("cloud_cover", 0.45)))
		sky_fallback_mat.set_shader_parameter("cloud_scale", float(s.get("cloud_scale", 0.85)))
		sky_fallback_mat.set_shader_parameter("cloud_speed", float(s.get("cloud_speed", 0.012)))
		sky_fallback_mat.set_shader_parameter("star_intensity", float(s.get("star_intensity", 0.0)))
		sky_fallback_mat.set_shader_parameter("haze", float(s.get("haze", 0.35)))


func _apply_state(s: Dictionary) -> void:
	sun.rotation_degrees = Vector3(float(s["sun_pitch"]), float(s["sun_yaw"]), 0.0)
	sun.light_color = s["sun_color"]
	sun.light_energy = float(s["sun_energy"])
	if fill != null:
		# cool bounce from the sky on the side opposite the sun (elevation ~58°, no shadows)
		var fe: float = float(s.get("fill_energy", 0.0))
		fill.visible = fe > 0.005
		fill.light_color = s.get("fill_color", Color(0.46, 0.64, 1.0))
		fill.light_energy = fe
		fill.rotation_degrees = Vector3(-58.0, float(s["sun_yaw"]) + 178.0, 0.0)
	env.ambient_light_color = s["ambient_color"]
	env.ambient_light_energy = float(s["ambient_energy"])
	env.fog_light_color = s["fog_color"]
	env.fog_density = float(s["fog_density"])
	env.fog_depth_begin = float(s["fog_begin"])
	env.fog_depth_end = float(s["fog_end"])
	env.fog_sky_affect = float(s.get("sky_haze_affect", 0.05))
	env.tonemap_exposure = float(s["exposure"])
	env.adjustment_contrast = float(s["contrast"])
	env.adjustment_saturation = float(s["saturation"])
	# v1.0.1 — hard safety clamp (Vulkan bloom runaway guard): threshold >= 1.65, intensity <= 0.35,
	# bloom <= 0.04, luminance cap 2.2, tight glow mips only.
	env.glow_intensity = clampf(float(s.get("glow", 0.10)), 0.0, GLOW_INTENSITY_MAX)
	env.glow_hdr_threshold = clampf(float(s.get("glow_threshold", 1.85)), GLOW_HDR_THRESHOLD_MIN, 4.0)
	env.glow_bloom = clampf(float(s.get("glow_bloom", 0.0)), 0.0, GLOW_BLOOM_MAX)
	env.glow_hdr_scale = 1.0
	env.glow_hdr_luminance_cap = GLOW_HDR_LUMINANCE_CAP
	env.glow_strength = 0.80


func _set_night_factor(f: float) -> void:
	# 0 = day (off), 0.35 = sunset (lamps dim + early windows), 1 = night (full)
	night_factor = f
	var on := f > 0.18
	for l in night_lights:
		if is_instance_valid(l):
			l.visible = on
	if world_ref != null and world_ref.has_method("apply_night_factor"):
		world_ref.apply_night_factor(f)
	if on:
		_pool_timer = 0.0   # snap the 12-light pool to the nearest lamps right away


func _update_lamp_pool(delta: float) -> void:
	# Reposition the 12 OmniLight3D pool to the lamps nearest the player (mobile 60 fps safe:
	# every other lamp head is just emissive, no real lights).
	if world_ref == null or night_factor <= 0.04:
		return
	_pool_timer -= delta
	if _pool_timer > 0.0:
		return
	_pool_timer = 0.2
	var pool: Array = world_ref.lamp_pool
	var pts: Array = world_ref.lamp_points
	if pool.is_empty() or pts.is_empty():
		return
	var par = get_parent()
	var focus := Vector3.ZERO
	if par != null and par.player != null:
		focus = par.player.global_position
	else:
		return
	var n: int = pool.size()
	var best_idx: Array = []
	var best_d: Array = []
	for i in pts.size():
		var p: Vector3 = pts[i]
		var d2: float = (p.x - focus.x) * (p.x - focus.x) + (p.z - focus.z) * (p.z - focus.z)
		if best_idx.size() < n:
			best_idx.append(i)
			best_d.append(d2)
		else:
			var w: int = 0
			for k in range(1, n):
				if best_d[k] > best_d[w]:
					w = k
			if d2 < best_d[w]:
				best_idx[w] = i
				best_d[w] = d2
	for j in n:
		var ol: OmniLight3D = pool[j]
		if j < best_idx.size():
			ol.global_position = pts[best_idx[j]]
		else:
			ol.global_position = Vector3(0.0, -40.0, 0.0)
