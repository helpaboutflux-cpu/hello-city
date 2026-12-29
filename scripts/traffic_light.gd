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
const ACTIVE_ENERGY := 1.6   # v1.0.1 — capped (was 3.4): below the 1.65 Vulkan glow threshold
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
var lamp_mat: StandardMaterial3D


func setup(p_center: Vector2, x_min: float, x_max: float, z_min: float, z_max: float, masts: Array) -> void:
	center = p_center
	box = Rect2(x_min, z_min, x_max - x_min, z_max - z_min)
	name = "TrafficSignal_%d_%d" % [int(round(center.x)), int(round(center.y))]
	if lamp_mat == null:
		lamp_mat = StandardMaterial3D.new()
		lamp_mat.albedo_color = Color(0.93, 0.92, 0.86)
		lamp_mat.emission_enabled = true
		lamp_mat.emission = Color(1.0, 0.87, 0.66)
		lamp_mat.emission_energy_multiplier = 0.0
		lamp_mat.roughness = 0.35
	# masts: [{pos: Vector3 (pole base on sidewalk), axis: "x"|"z", arm: Vector3 (horizontal, toward the road), face: Vector3 (which way the lamps look)}]
	for m in masts:
		_build_mast(m["pos"], String(m["axis"]), m.get("arm", Vector3(0.0, 0.0, 1.0)), m.get("face", Vector3(0.0, 0.0, 1.0)))
	_apply_lamps(true)


func set_night(f: float) -> void:
	# integrated LED street lamp on the same pole: off by day, warm at sunset / night
	if lamp_mat != null:
		lamp_mat.emission_energy_multiplier = 1.5 * clampf((f - 0.08) / 0.92, 0.0, 1.0)


func _build_mast(pos: Vector3, axis: String, arm: Vector3, face: Vector3) -> void:
	# v0.6.0 Korean integrated signal + street-light pole:
	#   sidewalk pole (6.4 m) -> horizontal cantilever arm over the carriageway (5.4 m) ->
	#   horizontal black housing with RED · YELLOW · GREEN lenses (visors) facing approaching traffic ->
	#   shorter street-lamp arm at 7.5 m with a warm LED head (night-linked).
	var A: Vector3 = arm.normalized()
	var zaxis: Vector3 = A.cross(Vector3.UP).normalized()
	var fsign: float = 1.0 if face.normalized().dot(zaxis) >= 0.0 else -1.0
	var root := Node3D.new()
	root.name = "Mast_" + axis
	root.transform = Transform3D(Basis(A, Vector3.UP, zaxis), pos)
	add_child(root)
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.13, 0.15, 0.18)
	pole_mat.roughness = 0.55
	pole_mat.metallic = 0.45
	var housing_mat := StandardMaterial3D.new()
	housing_mat.albedo_color = Color(0.08, 0.09, 0.11)
	housing_mat.roughness = 0.6
	var ARM_LEN := 5.4
	# v0.6.0 perf: all rigid dark parts of one mast are merged into 2 ArrayMesh surfaces (body + housing)
	var st_body := SurfaceTool.new()
	st_body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_house := SurfaceTool.new()
	st_house.begin(Mesh.PRIMITIVE_TRIANGLES)
	# --- vertical pole + base collar (stands on the sidewalk) ---
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.11
	cyl.bottom_radius = 0.16
	cyl.height = 6.4
	cyl.radial_segments = 12
	st_body.append_from(cyl, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.2, 0.0)))
	var ccyl := CylinderMesh.new()
	ccyl.top_radius = 0.21
	ccyl.bottom_radius = 0.26
	ccyl.height = 0.30
	ccyl.radial_segments = 12
	st_body.append_from(ccyl, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.15, 0.0)))
	# --- horizontal cantilever arm over the road at 5.5 m + brace ---
	var abox := BoxMesh.new()
	abox.size = Vector3(ARM_LEN, 0.15, 0.15)
	st_body.append_from(abox, 0, Transform3D(Basis.IDENTITY, Vector3(ARM_LEN * 0.5, 5.5, 0.0)))
	var bbox := BoxMesh.new()
	bbox.size = Vector3(2.3, 0.08, 0.08)
	st_body.append_from(bbox, 0, Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(27.0)), Vector3(0.95, 6.03, 0.0)))
	# --- horizontal 3-lamp housing hanging at the arm tip ---
	var hx: float = ARM_LEN - 0.35
	var hy := 5.02
	var gb := BoxMesh.new()
	gb.size = Vector3(0.14, 0.46, 0.14)
	st_house.append_from(gb, 0, Transform3D(Basis.IDENTITY, Vector3(hx, 5.28, 0.0)))
	var hb := BoxMesh.new()
	hb.size = Vector3(1.56, 0.48, 0.26)
	st_house.append_from(hb, 0, Transform3D(Basis.IDENTITY, Vector3(hx, hy, 0.0)))
	var mats := {}
	var lens := CylinderMesh.new()
	lens.top_radius = 0.165
	lens.bottom_radius = 0.165
	lens.height = 0.05
	lens.radial_segments = 14
	var visor := BoxMesh.new()
	visor.size = Vector3(0.38, 0.035, 0.24)
	var order := [["red", -0.50], ["yellow", 0.0], ["green", 0.50]]
	for pair in order:
		var cname: String = String(pair[0])
		var lx: float = hx + float(pair[1])
		var km: StandardMaterial3D = StandardMaterial3D.new()
		km.albedo_color = LAMP_COLORS[cname].darkened(0.25)
		km.emission_enabled = true
		km.emission = LAMP_COLORS[cname]
		km.emission_energy_multiplier = DIM_ENERGY
		km.roughness = 0.35
		var mi := MeshInstance3D.new()
		mi.mesh = lens
		mi.material_override = km
		mi.position = Vector3(lx, hy, fsign * 0.135)
		mi.rotation.x = PI * 0.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		st_house.append_from(visor, 0, Transform3D(Basis.IDENTITY, Vector3(lx, hy + 0.205, fsign * 0.175)))
		mats[cname] = km
	heads.append({"axis": axis, "mats": mats})
	# --- integrated street-lamp arm ---
	var lbox := BoxMesh.new()
	lbox.size = Vector3(2.6, 0.11, 0.11)
	st_body.append_from(lbox, 0, Transform3D(Basis.IDENTITY, Vector3(1.3, 7.5, 0.0)))
	# vertical finial
	var tcyl := CylinderMesh.new()
	tcyl.top_radius = 0.02
	tcyl.bottom_radius = 0.11
	tcyl.height = 0.55
	tcyl.radial_segments = 8
	st_body.append_from(tcyl, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 6.75, 0.0)))
	var body_mi := MeshInstance3D.new()
	body_mi.mesh = st_body.commit()
	body_mi.material_override = pole_mat
	root.add_child(body_mi)
	var house_mi := MeshInstance3D.new()
	house_mi.mesh = st_house.commit()
	house_mi.material_override = housing_mat
	root.add_child(house_mi)
	# --- warm LED head at 7.5 m ---
	var head := MeshInstance3D.new()
	var hdbox := BoxMesh.new()
	hdbox.size = Vector3(0.95, 0.11, 0.36)
	head.mesh = hdbox
	head.material_override = lamp_mat
	head.position = Vector3(2.5, 7.47, 0.0)
	root.add_child(head)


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
