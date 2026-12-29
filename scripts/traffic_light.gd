extends Node3D
# Hello City v0.4.0 — working traffic signal at a downtown intersection.
# One 20 s cycle (all-green 8 s / yellow 2 s per axis):
#    0..8 s   E-W (axis "x") GREEN   | N-S (axis "z") RED
#    8..10 s  E-W YELLOW             | N-S RED
#    10..18 s E-W RED                | N-S GREEN
#    18..20 s E-W RED                | N-S YELLOW
# traffic_car.gd asks state_for_axis() / stop_distance() and brakes smoothly at the stop line
# on red, then leaves again on green. Lamps are emissive spheres (visible from every side).

const CYCLE := 20.0
const GREEN_T := 8.0
const YELLOW_T := 2.0
const ACTIVE_ENERGY := 3.4
const DIM_ENERGY := 0.06

const LAMP_COLORS := {
	"red": Color(0.86, 0.13, 0.10),
	"yellow": Color(0.95, 0.72, 0.16),
	"green": Color(0.16, 0.80, 0.44),
}

var center: Vector2 = Vector2.ZERO
var box: Rect2 = Rect2()          # intersection box (x_min, z_min, w, h)
var clock: float = 0.0
var paused: bool = false
var heads: Array = []             # [{axis, mats: {red/yellow/green: StandardMaterial3D}}]
var state_x: String = "green"
var state_z: String = "red"
var name_label: String = ""


func setup(p_center: Vector2, x_min: float, x_max: float, z_min: float, z_max: float, masts: Array) -> void:
	center = p_center
	box = Rect2(x_min, z_min, x_max - x_min, z_max - z_min)
	name = "TrafficSignal_%d_%d" % [int(round(center.x)), int(round(center.y))]
	# masts: [{pos: Vector3, axis: "x"|"z"}]
	for m in masts:
		_build_mast(m["pos"], String(m["axis"]))
	_apply_lamps(true)


func _build_mast(pos: Vector3, axis: String) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.09
	cyl.bottom_radius = 0.12
	cyl.height = 3.3
	cyl.radial_segments = 10
	pole.mesh = cyl
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.11, 0.13, 0.16)
	pole_mat.roughness = 0.55
	pole_mat.metallic = 0.5
	pole.material_override = pole_mat
	pole.position = Vector3(0.0, 1.65, 0.0)
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pole)

	var housing := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.46, 1.12, 0.18)
	housing.mesh = hb
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.10, 0.11, 0.13)
	hmat.roughness = 0.6
	housing.material_override = hmat
	housing.position = Vector3(0.0, 3.55, 0.0)
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(housing)

	var mats := {}
	var sphere := SphereMesh.new()
	sphere.radius = 0.135
	sphere.height = 0.27
	sphere.radial_segments = 10
	sphere.rings = 5
	var ys := {"red": 0.36, "yellow": 0.0, "green": -0.36}
	for cname in ["red", "yellow", "green"]:
		var km: StandardMaterial3D = StandardMaterial3D.new()
		km.albedo_color = LAMP_COLORS[cname].darkened(0.25)
		km.emission_enabled = true
		km.emission = LAMP_COLORS[cname]
		km.emission_energy_multiplier = DIM_ENERGY
		km.roughness = 0.35
		var mi := MeshInstance3D.new()
		mi.mesh = sphere
		mi.material_override = km
		mi.position = Vector3(0.0, 3.55 + float(ys[cname]), 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		mats[cname] = km
	heads.append({"axis": axis, "mats": mats})


func _process(delta: float) -> void:
	if paused:
		return
	clock += delta
	# state strings only change four times per cycle — cheap to re-evaluate, but skip material writes when unchanged
	var sx := _calc_state("x")
	var sz := _calc_state("z")
	if sx != state_x or sz != state_z:
		state_x = sx
		state_z = sz
		_apply_lamps(false)


func _calc_state(axis: String) -> String:
	var t: float = fposmod(clock, CYCLE)
	if axis == "x":
		if t < GREEN_T:
			return "green"
		if t < GREEN_T + YELLOW_T:
			return "yellow"
		return "red"
	if t < GREEN_T + YELLOW_T:
		return "red"
	if t < GREEN_T + YELLOW_T + GREEN_T:
		return "green"
	return "yellow"


func state_for_axis(axis: String) -> String:
	return _calc_state(axis)


func set_clock(t: float) -> void:
	clock = t
	state_x = _calc_state("x")
	state_z = _calc_state("z")
	_apply_lamps(true)


func set_paused(p: bool) -> void:
	paused = p


func _apply_lamps(force: bool) -> void:
	for h in heads:
		var st: String = _calc_state(String(h["axis"]))
		var mats: Dictionary = h["mats"]
		for cname in ["red", "yellow", "green"]:
			var km: StandardMaterial3D = mats[cname]
			var e: float = ACTIVE_ENERGY if cname == st else DIM_ENERGY
			if force or absf(km.emission_energy_multiplier - e) > 0.01:
				km.emission_energy_multiplier = e


func lamp_energy(axis: String, color: String) -> float:
	for h in heads:
		if String(h["axis"]) == axis:
			return (h["mats"][color] as StandardMaterial3D).emission_energy_multiplier
	return 0.0


func active_color(axis: String) -> String:
	return state_for_axis(axis)


func stop_distance(p_axis: String, p_lane: float, p_dir: float, pos: Vector3, car_len: float) -> float:
	# signed distance from the car's FRONT bumper to this signal's stop line for its approach
	# (-999 when the car's lane does not pass through this intersection)
	if p_axis == "x":
		if p_lane < box.position.y - 1.4 or p_lane > box.end.y + 1.4:
			return -999.0
		var line: float = (box.position.x - 0.9) if p_dir > 0.0 else (box.end.x + 0.9)
		return (line - (pos.x + p_dir * car_len * 0.5)) * p_dir
	if p_lane < box.position.x - 1.4 or p_lane > box.end.x + 1.4:
		return -999.0
	var line2: float = (box.position.y - 0.9) if p_dir > 0.0 else (box.end.y + 0.9)
	return (line2 - (pos.z + p_dir * car_len * 0.5)) * p_dir
