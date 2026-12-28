extends Node3D
# Time-of-day controller: clean daylight / golden sunset / calm night (no neon).
# Cycles with T or the HUD toggle: day -> sunset -> night.

signal time_changed(preset: String)

const ORDER := ["day", "sunset", "night"]

const PRESETS := {
	"day": {
		"sun_pitch": -52.0, "sun_yaw": 28.0,
		"sun_color": Color(1.0, 0.965, 0.90), "sun_energy": 1.12,
		"sky_top": Color(0.13, 0.35, 0.72), "sky_horizon": Color(0.60, 0.77, 0.93),
		"ground_horizon": Color(0.55, 0.66, 0.76), "ground_bottom": Color(0.22, 0.26, 0.30),
		"ambient_color": Color(0.54, 0.66, 0.84), "ambient_energy": 0.44,
		"fog_color": Color(0.68, 0.80, 0.92), "fog_density": 0.0009,
		"exposure": 0.95, "night": 0.0, "sky_energy": 1.0,
	},
	"sunset": {
		"sun_pitch": -13.0, "sun_yaw": 72.0,
		"sun_color": Color(1.0, 0.60, 0.34), "sun_energy": 1.0,
		"sky_top": Color(0.17, 0.24, 0.50), "sky_horizon": Color(1.0, 0.60, 0.40),
		"ground_horizon": Color(0.94, 0.62, 0.44), "ground_bottom": Color(0.18, 0.17, 0.24),
		"ambient_color": Color(0.70, 0.54, 0.54), "ambient_energy": 0.40,
		"fog_color": Color(0.92, 0.66, 0.50), "fog_density": 0.0020,
		"exposure": 1.0, "night": 0.35, "sky_energy": 1.0,
	},
	"night": {
		"sun_pitch": -52.0, "sun_yaw": -38.0,
		"sun_color": Color(0.62, 0.72, 1.0), "sun_energy": 0.30,
		"sky_top": Color(0.025, 0.045, 0.11), "sky_horizon": Color(0.09, 0.13, 0.24),
		"ground_horizon": Color(0.08, 0.10, 0.17), "ground_bottom": Color(0.02, 0.03, 0.05),
		"ambient_color": Color(0.30, 0.38, 0.60), "ambient_energy": 0.36,
		"fog_color": Color(0.07, 0.10, 0.18), "fog_density": 0.0028,
		"exposure": 1.18, "night": 1.0, "sky_energy": 0.85,
	},
}

var current: String = "day"
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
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
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 9.0
	sky_mat.sun_curve = 0.12
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.54, 0.66, 0.84)
	env.ambient_light_energy = 0.44
	# ACES tonemapping (supported by Godot 4.3 GL Compatibility) rolls off bright highlights instead of clipping white.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	# sky reflections for glossy glass / vehicle paint (Compatibility-safe; no SSR/SDFGI)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# subtle global contrast / saturation so daytime reads rich instead of washed out
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.04
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.76, 0.85, 0.94)
	env.fog_density = 0.001
	env.fog_sky_affect = 0.25
	env.fog_sun_scatter = 0.12
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 95.0
	sun.directional_shadow_split_1 = 0.22
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.6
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
	sky_mat.sky_top_color = s["sky_top"]
	sky_mat.sky_horizon_color = s["sky_horizon"]
	sky_mat.ground_horizon_color = s["ground_horizon"]
	sky_mat.ground_bottom_color = s["ground_bottom"]
	sky_mat.sky_energy_multiplier = float(s["sky_energy"])
	env.ambient_light_color = s["ambient_color"]
	env.ambient_light_energy = float(s["ambient_energy"])
	env.fog_light_color = s["fog_color"]
	env.fog_density = float(s["fog_density"])
	env.tonemap_exposure = float(s["exposure"])


func _set_night_factor(f: float) -> void:
	# 0 = day (off), 0.35 = sunset (lamps start glowing dimly), 1 = night (full)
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
