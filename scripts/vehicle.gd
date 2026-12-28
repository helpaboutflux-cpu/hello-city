extends Node3D
# Arcade car: 4-wheel ground ray sampling (handles the curved overpass & ramps), steering,
# slope gravity, wheel spin, headlights. Forward is local +Z.
# Steering sign: input steer +1 = LEFT (heading increases -> +Z turns toward +X = driver's left).

const CarMaterials := preload("res://scripts/car_materials.gd")

var main
var driver = null
var is_player_car: bool = false

var length: float = 4.6
var width: float = 1.9
var height: float = 1.5

var heading: float = 0.0
var vel_fwd: float = 0.0
var steer: float = 0.0
var grounded: bool = true
var wheel_spin: float = 0.0

var wheels: Array = []
var steers: Array = []
var spots: Array = []
var model_root: Node3D

const MAX_SPEED := 27.0
const MAX_REV := 8.5
const ACCEL := 12.0
const BRAKE := 26.0
const WHEELBASE := 2.7


func setup(main_node, model_path: String) -> void:
	main = main_node
	var scn: PackedScene = load(model_path)
	if scn == null:
		push_error("Vehicle: missing " + model_path)
		return
	var inst: Node3D = scn.instantiate()
	var ab := _model_aabb(inst)
	if ab.size.y < 0.0001:
		ab = AABB(ab.position, Vector3(2.0, 1.5, 4.5))
	# Mint cars come in a tiny unit (~1.9 units long) — normalize length along Z to 4.7 m.
	var s: float = 1.0
	if ab.size.z < 3.0 or ab.size.z > 5.6:
		s = 4.7 / ab.size.z
	if s != 1.0:
		inst.scale = Vector3(s, s, s)
	# Tire-contact lift: keeps the lowest tire rim cleanly ON TOP of the pavement (no clipping);
	# the Mint Police SUV sits noticeably low so it gets a slightly larger bump.
	var contact_lift := 0.02
	if model_path.contains("police_suv"):
		contact_lift = 0.05
	inst.position = Vector3(-ab.get_center().x * s, -ab.position.y * s + contact_lift, -ab.get_center().z * s)
	CarMaterials.apply(inst)
	model_root = Node3D.new()
	model_root.name = "Model"
	add_child(model_root)
	model_root.add_child(inst)
	length = ab.size.z * s
	width = ab.size.x * s
	height = ab.size.y * s

	# Wheels (spin + steer)
	var spin_names := ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]
	for n in inst.find_children("*", "Node3D", true, false):
		var nm := String(n.name).to_lower()
		if spin_names.has(nm):
			wheels.append({"node": n, "base": (n as Node3D).quaternion})
		elif nm.begins_with("steer_"):
			steers.append({"node": n, "base": (n as Node3D).quaternion})

	# Emissive head / tail lamps
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.95, 0.82)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.92, 0.75)
	head_mat.emission_energy_multiplier = 2.4
	var tail_mat := StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.8, 0.08, 0.06)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(0.9, 0.08, 0.05)
	tail_mat.emission_energy_multiplier = 1.6
	for sx in [-1.0, 1.0]:
		var hl := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(width * 0.2, height * 0.09, 0.04)
		hl.mesh = hb
		hl.material_override = head_mat
		hl.position = Vector3(sx * width * 0.3, height * 0.42, length * 0.5 + 0.005)
		model_root.add_child(hl)
		var tl := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(width * 0.2, height * 0.08, 0.04)
		tl.mesh = tb
		tl.material_override = tail_mat
		tl.position = Vector3(sx * width * 0.3, height * 0.5, -length * 0.5 - 0.005)
		model_root.add_child(tl)

	if is_player_car:
		for sx in [-1.0, 1.0]:
			var sp := SpotLight3D.new()
			sp.light_color = Color(1.0, 0.94, 0.82)
			sp.light_energy = 3.4
			sp.spot_range = 30.0
			sp.spot_angle = 34.0
			sp.spot_angle_attenuation = 1.2
			sp.shadow_enabled = false
			sp.position = Vector3(sx * width * 0.3, height * 0.5, length * 0.5 - 0.1)
			sp.rotation_degrees = Vector3(-6.0, 180.0, 0.0)
			sp.visible = false
			model_root.add_child(sp)
			spots.append(sp)

	set_meta("model_path", model_path)


func _model_aabb(inst: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		var ab: AABB = mi.get_aabb()
		var xf := Transform3D()
		var cur: Node = mi
		while cur != null and cur != inst:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		ab = xf * ab
		if first:
			out = ab
			first = false
		else:
			out = out.merge(ab)
	return out


func set_night(on: bool) -> void:
	for sp in spots:
		if is_instance_valid(sp):
			sp.visible = on


func snap_to_ground() -> void:
	heading = rotation.y
	var b := Basis(Vector3.UP, heading)
	var g := _sample_ground(global_position, b)
	if not g.is_empty():
		global_position.y = float(g["h"])
		_align_basis(b, g["normal"], 1.0)


func set_driver(p) -> void:
	driver = p
	heading = rotation.y


func clear_driver() -> void:
	driver = null


func get_exit_position() -> Vector3:
	# left-hand (driver) side of the car: facing +Z, left is +X
	var side: Vector3 = global_transform.basis.x
	side.y = 0.0
	if side.length() < 0.01:
		side = Vector3(1, 0, 0)
	return global_position + side.normalized() * (width * 0.5 + 1.05) + Vector3(0, 0.35, 0)


func speed_kmh() -> float:
	return absf(vel_fwd) * 3.6


func _physics_process(delta: float) -> void:
	if driver == null or driver.dead:
		vel_fwd = move_toward(vel_fwd, 0.0, 4.0 * delta)
		return
	var inp: Dictionary = driver.get_vehicle_input()
	var throttle := float(inp.get("throttle", 0.0))
	var steer_in := float(inp.get("steer", 0.0))
	var handbrake := bool(inp.get("handbrake", false))

	# --- Longitudinal ---
	if throttle > 0.05:
		if vel_fwd < -0.5:
			vel_fwd = move_toward(vel_fwd, 0.0, BRAKE * delta)
		else:
			var t := clampf(vel_fwd / MAX_SPEED, 0.0, 1.0)
			vel_fwd = minf(vel_fwd + ACCEL * throttle * delta * (1.0 - t * 0.65), MAX_SPEED)
	elif throttle < -0.05:
		if vel_fwd > 0.5:
			vel_fwd = move_toward(vel_fwd, 0.0, BRAKE * delta)
		else:
			vel_fwd = maxf(vel_fwd - ACCEL * 0.62 * absf(throttle) * delta, -MAX_REV)
	else:
		vel_fwd = move_toward(vel_fwd, 0.0, (2.8 + absf(vel_fwd) * 0.28) * delta)
	if handbrake:
		vel_fwd = move_toward(vel_fwd, 0.0, 16.0 * delta)

	var fwd3: Vector3 = global_transform.basis.z.normalized()
	# gravity along slope (only when moving on an incline)
	if absf(fwd3.y) > 0.01:
		vel_fwd -= 9.8 * fwd3.y * delta * (1.25 if absf(vel_fwd) < 3.0 else 0.6)

	# --- Steering ---
	var speed01 := clampf(absf(vel_fwd) / MAX_SPEED, 0.0, 1.0)
	var steer_limit := lerpf(0.56, 0.16, speed01)
	steer = move_toward(steer, steer_in * steer_limit, 3.2 * delta)
	if absf(vel_fwd) > 0.12:
		var yaw_rate: float = (vel_fwd / WHEELBASE) * tan(steer)
		heading += yaw_rate * delta

	var yaw_basis := Basis(Vector3.UP, heading)
	var new_pos := global_position + yaw_basis.z * vel_fwd * delta

	# v0.3: shoreline — cars stop at the water's edge instead of driving onto the bay (the pier stays drivable)
	if new_pos.z > 353.0 and new_pos.y < 2.0 and absf(new_pos.x) > 5.0:
		vel_fwd = -vel_fwd * 0.12
		new_pos = global_position

	# --- Obstacle probe ahead (buildings, pillars) ---
	var space := get_world_3d().direct_space_state
	var probe_from: Vector3 = Vector3(new_pos.x, new_pos.y + 0.65, new_pos.z) + yaw_basis.z * (length * 0.5 + 0.15)
	var probe_to: Vector3 = probe_from + yaw_basis.z * 1.0
	var q := PhysicsRayQueryParameters3D.create(probe_from, probe_to, 1)
	var wall_hit := space.intersect_ray(q)
	if not wall_hit.is_empty() and (wall_hit["normal"] as Vector3).y < 0.55:
		# real vertical obstacle (building, pillar) — ignore drivable slopes / ramp surfaces
		vel_fwd = -vel_fwd * 0.22
		new_pos = global_position
		heading = rotation.y

	# --- Ground sample ---
	var g := _sample_ground(Vector3(new_pos.x, maxf(new_pos.y, global_position.y), new_pos.z), yaw_basis)
	if g.is_empty():
		# no usable ground ahead (ramp edge / steep wall): stop at edge
		vel_fwd = -vel_fwd * 0.15
		new_pos = global_position
		heading = rotation.y
		global_transform.basis = Basis(Vector3.UP, heading)
	else:
		# --- Traffic car collision: never ghost through NPC traffic ---
		if main != null:
			for tc in main.traffic:
				if not is_instance_valid(tc):
					continue
				var dd: Vector3 = tc.global_position - new_pos
				dd.y = 0.0
				var df: float = dd.dot(yaw_basis.z)
				var dr: float = absf(dd.dot(yaw_basis.x))
				if absf(df) < length * 0.5 + 2.35 and dr < width * 0.5 + 1.25:
					vel_fwd = -vel_fwd * 0.12
					new_pos = global_position
					heading = rotation.y
					break
		new_pos.y = float(g["h"])
		global_position = new_pos
		_align_basis(yaw_basis, g["normal"], clampf(delta * 9.0, 0.0, 1.0))

	# --- Visual wheels ---
	wheel_spin += (vel_fwd / 0.34) * delta
	for w in wheels:
		var wn: Node3D = w["node"]
		if is_instance_valid(wn):
			wn.quaternion = (w["base"] as Quaternion) * Quaternion(Vector3.RIGHT, wheel_spin)
	for st in steers:
		var sn: Node3D = st["node"]
		if is_instance_valid(sn):
			sn.quaternion = (st["base"] as Quaternion) * Quaternion(Vector3.UP, steer)


func _align_basis(yaw_basis: Basis, normal: Vector3, w: float) -> void:
	if w >= 0.999:
		rotation.y = heading
	var fwd: Vector3 = yaw_basis.z
	var fwd_proj := fwd - normal * fwd.dot(normal)
	if fwd_proj.length() < 0.01:
		return
	fwd_proj = fwd_proj.normalized()
	var x_axis := normal.cross(fwd_proj).normalized()
	var target := Basis(x_axis, normal, fwd_proj).orthonormalized()
	var cur := global_transform.basis.orthonormalized()
	var blended := cur.slerp(target, clampf(w, 0.0, 1.0)).orthonormalized()
	global_transform.basis = blended


func _sample_ground(pos: Vector3, yaw_basis: Basis) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var hw: float = clampf(width * 0.42, 0.55, 1.15)
	var hl: float = clampf(length * 0.33, 1.0, 1.85)
	var offs := [Vector3(-hw, 0, hl), Vector3(hw, 0, hl), Vector3(-hw, 0, -hl), Vector3(hw, 0, -hl)]
	var pts: Array = []
	for off in offs:
		var wpos: Vector3 = pos + yaw_basis * off
		var from := Vector3(wpos.x, pos.y + 1.6, wpos.z)
		var to := Vector3(wpos.x, pos.y - 2.6, wpos.z)
		var q := PhysicsRayQueryParameters3D.create(from, to, 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		pts.append(hit["position"])
	if pts.size() < 3:
		return {}
	var sum := Vector3.ZERO
	for p in pts:
		sum += p
	var h: float = (sum / float(pts.size())).y
	# normal from 4 points (fallback: from 3)
	var a: Vector3 = pts[0]
	var b: Vector3 = pts[1]
	var c: Vector3 = pts[2]
	var n := (b - a).cross(c - a)
	if n.y < 0.0:
		n = -n
	if n.length() < 0.0001:
		return {"h": h, "normal": Vector3.UP}
	n = n.normalized()
	if n.y < 0.45:
		return {}
	return {"h": h, "normal": n}
