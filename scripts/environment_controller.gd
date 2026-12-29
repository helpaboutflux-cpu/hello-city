extends Node3D
# Hello City v0.6.0 — time-of-day controller: crisp daylight / clean golden sunset / deep calm night.
# Cycles with T or the HUD toggle: day -> sunset -> night.
#  - Sky: custom atmospheric sky shader (scripts/sky_shader.gdshader): gradient + fbm cumulus + sun disc/halo + stars
#  - Sun: 4-split PSSM directional shadow, 220 m range, low bias / normal bias (real building shadows)
#  - Grade: ACES tonemap + contrast / saturation adjustments (crisp, non-blown-out colours) + subtle glow
#  - Fog: depth fog starting far from the camera so buildings keep their colour and stay sharp

signal time_changed(preset: String)

const ORDER := ["day", "sunset", "night"]
const SKY_SHADER := "res://scripts/sky_shader.gdshader"

# shadow + grade constants (v0.6.0)
const SHADOW_MAX_DISTANCE := 220.0
const SHADOW_SPLIT_1 := 0.08
const SHADOW_SPLIT_2 := 0.22
const SHADOW_SPLIT_3 := 0.48
const SHADOW_BIAS := 0.04
const SHADOW_NORMAL_BIAS := 0.8

const PRESETS := {
	"day": {
		"sun_pitch": -52.0, "sun_yaw": 28.0,
		"sun_color": Color(1.0, 0.965, 0.91), "sun_energy": 1.08,
		"sky_top": Color(0.13, 0.42, 0.84), "sky_horizon": Color(0.70, 0.86, 0.97),
		"ground_horizon": Color(0.58, 0.68, 0.78), "ground_bottom": Color(0.22, 0.26, 0.30),
		"ambient_color": Color(0.56, 0.68, 0.88), "ambient_energy": 0.42,
		"fog_color": Color(0.70, 0.83, 0.94), "fog_density": 0.55, "fog_begin": 80.0, "fog_end": 720.0,
		"exposure": 0.84, "contrast": 1.12, "saturation": 1.18,
		"night": 0.0, "sky_energy": 1.0,
		"cloud_color": Color(1.0, 0.99, 0.97), "cloud_shadow": Color(0.60, 0.67, 0.79),
		"cloud_cover": 0.46, "cloud_scale": 0.85, "cloud_speed": 0.012,
		"sun_disc": 1.0, "star_intensity": 0.0, "haze": 0.35, "glow": 0.22,
	},
	"sunset": {
		"sun_pitch": -13.0, "sun_yaw": 72.0,
		"sun_color": Color(1.0, 0.66, 0.44), "sun_energy": 1.02,
		"sky_top": Color(0.14, 0.22, 0.50), "sky_horizon": Color(1.0, 0.62, 0.52),
		"ground_horizon": Color(0.90, 0.62, 0.50), "ground_bottom": Color(0.17, 0.17, 0.27),
		"ambient_color": Color(0.76, 0.62, 0.64), "ambient_energy": 0.40,
		"fog_color": Color(0.93, 0.69, 0.60), "fog_density": 0.48, "fog_begin": 90.0, "fog_end": 640.0,
		"exposure": 0.92, "contrast": 1.12, "saturation": 1.18,
		"night": 0.35, "sky_energy": 1.0,
		"cloud_color": Color(1.0, 0.76, 0.60), "cloud_shadow": Color(0.36, 0.28, 0.44),
		"cloud_cover": 0.52, "cloud_scale": 0.9, "cloud_speed": 0.014,
		"sun_disc": 1.0, "star_intensity": 0.06, "haze": 0.55, "glow": 0.42,
	},
	"night": {
		"sun_pitch": -52.0, "sun_yaw": -38.0,
		"sun_color": Color(0.62, 0.72, 1.0), "sun_energy": 0.32,
		"sky_top": Color(0.018, 0.032, 0.085), "sky_horizon": Color(0.07, 0.11, 0.22),
		"ground_horizon": Color(0.06, 0.09, 0.16), "ground_bottom": Color(0.02, 0.03, 0.05),
		"ambient_color": Color(0.30, 0.40, 0.64), "ambient_energy": 0.40,
		"fog_color": Color(0.06, 0.09, 0.17), "fog_density": 0.5, "fog_begin": 70.0, "fog_end": 470.0,
		"exposure": 1.02, "contrast": 1.12, "saturation": 1.18,
		"night": 1.0, "sky_energy": 1.0,
		"cloud_color": Color(0.22, 0.27, 0.40), "cloud_shadow": Color(0.05, 0.07, 0.14),
		"cloud_cover": 0.28, "cloud_scale": 0.8, "cloud_speed": 0.008,
		"sun_disc": 0.0, "star_intensity": 1.0, "haze": 0.25, "glow": 0.5,
	},
}

var current: String = "day"
var sun: DirectionalLight3D
var env: Environment
var sky: Sky
var sky_mat: ShaderMaterial
var night_lights: Array = []
var world_ref: Node = null      # v0.3.1: WorldBuilder (lamp bulb / window materials / lamp pool)
var night_factor: float = 0.0
var _pool_timer: float = 0.0

var _from: Dictionary = {}
var _to: Dictionary = {}
var _t: float = 1.0
var _dur: float = 1.4


func setup(lights: Array, world_node: Node = null) -> void:
	night_lights = lights
	world_ref = world_node
	env = Environment.new()
	sky = Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load(SKY_SHADER)
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.68, 0.88)
	env.ambient_light_energy = 0.42
	# ACES tonemapping (supported by Godot 4.3 GL Compatibility) — crisp highlights, no white clipping.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.84
	# sky reflections for glossy glass / vehicle paint (Compatibility-safe; no SSR/SDFGI)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# colour grade: sharper contrast + richer but natural saturation (v0.6.0 "crisp colours")
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.18
	env.adjustment_brightness = 1.0
	# depth fog: clear near field, gentle haze only far away (buildings stay sharp & saturated)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.70, 0.83, 0.94)
	env.fog_density = 0.55
	env.fog_depth_begin = 80.0
	env.fog_depth_end = 720.0
	env.fog_depth_curve = 1.3
	env.fog_sky_affect = 0.12
	env.fog_sun_scatter = 0.08
	# subtle glow — only the hottest emissive lamps / headlights bloom a little
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_strength = 0.85
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	# v0.6.0 building shadows: 4-split PSSM out to 220 m, tight biases (no peter-panning)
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
	var day: Dictionary = PRESETS["day"]
	_apply_state(day)
	_set_night_factor(0.0)


func select(preset: String) -> void:
	if not PRESETS.has(preset) or preset == current:
		return
	_from = _capture_current()
	_to = PRESETS[preset]
	current = preset
	_t = 0.0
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


func _apply_state(s: Dictionary) -> void:
	sun.rotation_degrees = Vector3(float(s["sun_pitch"]), float(s["sun_yaw"]), 0.0)
	sun.light_color = s["sun_color"]
	sun.light_energy = float(s["sun_energy"])
	# --- sky shader uniforms ---
	if sky_mat != null:
		var sp := sun.get_global_transform().basis.z
		# DirectionalLight3D shines along -Z; the sun sits toward +Z (the direction light comes from)
		var sun_dir: Vector3 = sp.normalized()
		sky_mat.set_shader_parameter("top_color", s["sky_top"])
		sky_mat.set_shader_parameter("horizon_color", s["sky_horizon"])
		sky_mat.set_shader_parameter("ground_color", s["ground_horizon"].lerp(s["ground_bottom"], 0.5))
		sky_mat.set_shader_parameter("sun_dir", sun_dir)
		sky_mat.set_shader_parameter("sun_color", s["sun_color"])
		sky_mat.set_shader_parameter("sun_energy", float(s["sky_energy"]) * (0.45 + 0.55 * (1.0 - float(s["night"]))))
		sky_mat.set_shader_parameter("sun_disc", float(s.get("sun_disc", 1.0)))
		sky_mat.set_shader_parameter("cloud_color", s.get("cloud_color", Color(1, 1, 1)))
		sky_mat.set_shader_parameter("cloud_shadow", s.get("cloud_shadow", Color(0.6, 0.67, 0.79)))
		sky_mat.set_shader_parameter("cloud_cover", float(s.get("cloud_cover", 0.45)))
		sky_mat.set_shader_parameter("cloud_scale", float(s.get("cloud_scale", 0.85)))
		sky_mat.set_shader_parameter("cloud_speed", float(s.get("cloud_speed", 0.012)))
		sky_mat.set_shader_parameter("star_intensity", float(s.get("star_intensity", 0.0)))
		sky_mat.set_shader_parameter("haze", float(s.get("haze", 0.35)))
	env.ambient_light_color = s["ambient_color"]
	env.ambient_light_energy = float(s["ambient_energy"])
	env.fog_light_color = s["fog_color"]
	env.fog_density = float(s["fog_density"])
	env.fog_depth_begin = float(s["fog_begin"])
	env.fog_depth_end = float(s["fog_end"])
	env.tonemap_exposure = float(s["exposure"])
	env.adjustment_contrast = float(s["contrast"])
	env.adjustment_saturation = float(s["saturation"])
	env.glow_intensity = float(s.get("glow", 0.22))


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
