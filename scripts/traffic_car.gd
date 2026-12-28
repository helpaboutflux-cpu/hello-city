extends Node3D
# Kinematic ambient traffic with lightweight, mobile-safe collision avoidance (v0.2):
#  - forward cone braking / spacing behind other traffic, parked or driven vehicles & the player
#  - hard overlap separation so traffic cars can NEVER ghost through each other
#  - intersection yield rule by car_index (lower index has priority) -> no deadlocks
#  - the player's vehicle / player on foot also collide instead of ghosting through (handled in
#    vehicle.gd / player.gd against main.traffic)

const CarMaterials := preload("res://scripts/car_materials.gd")

var main
var car_index: int = 0
var axis: String = "x"
var lane: float = 8.4
var direction: float = 1.0
var speed: float = 9.0
var cur_speed: float = 9.0
var limit_lo: float = -185.0
var limit_hi: float = 185.0
var wheels: Array = []
var wheel_spin: float = 0.0
var length: float = 4.6
var width: float = 2.2
var height: float = 1.2
var overlap_count: int = 0


func setup(main_node, model_path: String, p_axis: String, p_lane: float, p_dir: float, p_speed: float, start_t: float = 0.0, p_index: int = 0, p_limit_lo: float = 0.0, p_limit_hi: float = 0.0) -> void:
	main = main_node
	car_index = p_index
	axis = p_axis
	lane = p_lane
	direction = p_dir
	speed = p_speed
	cur_speed = p_speed
	var scn: PackedScene = load(model_path)
	if scn == null:
		push_error("TrafficCar missing " + model_path)
		return
	var inst: Node3D = scn.instantiate()
	var ab := _model_aabb(inst)
	var s: float = 1.0
	if ab.size.z > 1.0 and (ab.size.z < 3.2 or ab.size.z > 5.4):
		s = 4.6 / ab.size.z
	inst.scale = Vector3(s, s, s)
	inst.position = Vector3(-ab.get_center().x * s, -ab.position.y * s, -ab.get_center().z * s)
	CarMaterials.apply(inst)
	add_child(inst)
	length = ab.size.z * s
	width = ab.size.x * s
	height = ab.size.y * s

	var spin_names := ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]
	for n in inst.find_children("*", "Node3D", true, false):
		if spin_names.has(String(n.name).to_lower()):
			wheels.append({"node": n, "base": (n as Node3D).quaternion})

	# head / tail lamp glows
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.95, 0.82)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.92, 0.75)
	head_mat.emission_energy_multiplier = 2.0
	var tail_mat := StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.8, 0.08, 0.06)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(0.9, 0.08, 0.05)
	tail_mat.emission_energy_multiplier = 1.6
	for sx in [-1.0, 1.0]:
		var hl := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(width * 0.2, height * 0.1, 0.04)
		hl.mesh = hb
		hl.material_override = head_mat
		hl.position = Vector3(sx * width * 0.3, height * 0.42, length * 0.5 + 0.005)
		add_child(hl)
		var tl := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(width * 0.2, height * 0.09, 0.04)
		tl.mesh = tb
		tl.material_override = tail_mat
		tl.position = Vector3(sx * width * 0.3, height * 0.5, -length * 0.5 - 0.005)
		add_child(tl)

	# orientation: model forward is +Z
	if axis == "x":
		rotation.y = PI * 0.5 if direction > 0.0 else -PI * 0.5
		limit_lo = -182.0
		limit_hi = 182.0
		if p_limit_hi > p_limit_lo:
			limit_lo = p_limit_lo
			limit_hi = p_limit_hi
		var x := lerpf(limit_lo, limit_hi, fmod(start_t + 1.0, 1.0))
		global_position = Vector3(x, 0.05, lane)
	else:
		rotation.y = 0.0 if direction > 0.0 else PI
		limit_lo = -128.0
		limit_hi = 128.0
		if p_limit_hi > p_limit_lo:
			limit_lo = p_limit_lo
			limit_hi = p_limit_hi
		var z := lerpf(limit_lo, limit_hi, fmod(start_t + 1.0, 1.0))
		global_position = Vector3(lane, 0.05, z)


func _fwd() -> Vector3:
	return global_transform.basis.z.normalized()


func _right() -> Vector3:
	return global_transform.basis.x.normalized()


func _obstacle_target(pos: Vector3, fwd: Vector3, right: Vector3, other_pos: Vector3, other_half_fwd: float, other_half_side: float, gap: float = 2.6) -> float:
	var d: Vector3 = other_pos - pos
	d.y = 0.0
	var df: float = d.dot(fwd)
	var dr: float = absf(d.dot(right))
	if df <= 0.05 or df > 12.0:
		return -1.0
	if dr > other_half_side + width * 0.5 + 0.35:
		return -1.0
	var stop_dist: float = length * 0.5 + other_half_fwd + gap
	if df <= stop_dist:
		return 0.0
	return clampf((df - stop_dist) / 3.5, 0.0, 1.0) * speed


func _physics_process(delta: float) -> void:
	if main == null:
		return
	var pos := global_position
	var fwd := _fwd()
	var right := _right()
	var target: float = speed

	# --- 1) brake / keep spacing behind traffic cars ahead ---
	for other in main.traffic:
		if other == self or not is_instance_valid(other):
			continue
		# intersection yield: crossing axes -> higher car_index yields before the junction
		if other.axis != axis:
			var rear_priority: bool = car_index > other.car_index
			if rear_priority:
				var cross_dist: float = 0.0
				if axis == "x":
					cross_dist = (float(other.lane) - pos.x) * direction
				else:
					cross_dist = (float(other.lane) - pos.z) * direction
				var other_to_cross: float = 0.0
				if other.axis == "x":
					other_to_cross = (lane - other.global_position.x) * other.direction
				else:
					other_to_cross = (lane - other.global_position.z) * other.direction
				if cross_dist > 0.0 and cross_dist < 9.0 and other_to_cross > -2.5 and other_to_cross < 16.0:
					target = minf(target, 0.0)
			continue
		var t: float = _obstacle_target(pos, fwd, right, other.global_position, 2.4, 1.35, 2.4)
		if t >= 0.0:
			target = minf(target, t)

	# --- 2) brake behind parked / driven vehicles & the player on foot ---
	for v in main.vehicles:
		if not is_instance_valid(v):
			continue
		var t2: float = _obstacle_target(pos, fwd, right, v.global_position, 2.5, 1.5, 2.2)
		if t2 >= 0.0:
			target = minf(target, t2)
	if main.player != null and not main.player.dead and main.player.piloting == null:
		var t3: float = _obstacle_target(pos, fwd, right, main.player.global_position, 0.6, 0.8, 2.0)
		if t3 >= 0.0:
			target = minf(target, t3)

	# --- smooth speed + move ---
	var accel: float = 11.0 if target < cur_speed else 5.5
	cur_speed = move_toward(cur_speed, target, accel * delta)
	var new_pos := pos + fwd * cur_speed * delta

	# wrap at city edge (only when the opposite end is clear)
	if axis == "x":
		if direction > 0.0 and new_pos.x > limit_hi:
			new_pos.x = limit_lo if _wrap_clear(Vector3(limit_lo, pos.y, pos.z)) else limit_hi
			if new_pos.x == limit_hi:
				cur_speed = 0.0
		elif direction < 0.0 and new_pos.x < limit_lo:
			new_pos.x = limit_hi if _wrap_clear(Vector3(limit_hi, pos.y, pos.z)) else limit_lo
			if new_pos.x == limit_lo:
				cur_speed = 0.0
	else:
		if direction > 0.0 and new_pos.z > limit_hi:
			new_pos.z = limit_lo if _wrap_clear(Vector3(pos.x, pos.y, limit_lo)) else limit_hi
			if new_pos.z == limit_hi:
				cur_speed = 0.0
		elif direction < 0.0 and new_pos.z < limit_lo:
			new_pos.z = limit_hi if _wrap_clear(Vector3(pos.x, pos.y, limit_hi)) else limit_lo
			if new_pos.z == limit_lo:
				cur_speed = 0.0
	global_position = new_pos

	# --- 3) hard overlap separation: never pass through another car ---
	var sep_pos := global_position
	for other in main.traffic:
		if other == self or not is_instance_valid(other):
			continue
		var d: Vector3 = other.global_position - sep_pos
		d.y = 0.0
		var df: float = d.dot(fwd)
		var dr: float = absf(d.dot(right))
		if absf(df) < 4.55 and dr < 2.15:
			overlap_count += 1
			cur_speed = 0.0
			if df >= 0.0:
				var push: float = 4.6 - absf(df)
				sep_pos -= fwd * minf(push, 0.55)
			else:
				# something is behind us — stop, let the follower back off
				cur_speed = 0.0
	for v in main.vehicles:
		if not is_instance_valid(v):
			continue
		var d2: Vector3 = v.global_position - sep_pos
		d2.y = 0.0
		var df2: float = d2.dot(fwd)
		var dr2: float = absf(d2.dot(right))
		if absf(df2) < 4.9 and dr2 < 2.3:
			cur_speed = 0.0
			if df2 >= 0.0:
				sep_pos -= fwd * minf(4.95 - absf(df2), 0.55)
	global_position = sep_pos

	wheel_spin += (cur_speed / 0.34) * delta
	for w in wheels:
		var wn: Node3D = w["node"]
		if is_instance_valid(wn):
			wn.quaternion = (w["base"] as Quaternion) * Quaternion(Vector3.RIGHT, wheel_spin)


func _wrap_clear(p: Vector3) -> bool:
	for other in main.traffic:
		if other == self or not is_instance_valid(other):
			continue
		var d: Vector3 = other.global_position - p
		d.y = 0.0
		if d.length() < 11.0:
			return false
	for v in main.vehicles:
		if is_instance_valid(v):
			var d2: Vector3 = v.global_position - p
			d2.y = 0.0
			if d2.length() < 9.0:
				return false
	return true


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
