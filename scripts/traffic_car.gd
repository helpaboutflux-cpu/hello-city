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

# v0.4.0: night head/tail lens emission + brake-light brightening (headlight beam pool lives in main)
# v0.6.0: uses the GLB's OWN lamp materials (no added lens boxes) + records the door pivot
var head_mats: Array = []
var tail_mats: Array = []
var door_pivot: Node3D = null
var door_name: String = ""
var night_level: float = 0.0
var model_path_s: String = ""
var tint_c: Color = Color(0.0, 0.0, 0.0, 0.0)
var braking: bool = false
const HEAD_BASE_ENERGY := 2.2
const TAIL_BASE_ENERGY := 1.25
const BRAKE_TAIL_ENERGY := 2.0

# v0.7.0 — knock-back (pushed / spun by a crashing player car or an explosion) + durability
var hp: float = 100.0
var destroyed: bool = false
var knock_vel: Vector3 = Vector3.ZERO
var knock_spin: float = 0.0
var hit_count: int = 0
var last_impact_speed: float = 0.0
var glass_broken: bool = false
var knock_dist: float = 0.0


func setup(main_node, model_path: String, p_axis: String, p_lane: float, p_dir: float, p_speed: float, start_t: float = 0.0, p_index: int = 0, p_limit_lo: float = 0.0, p_limit_hi: float = 0.0, p_tint: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	main = main_node
	car_index = p_index
	model_path_s = model_path
	tint_c = p_tint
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
	# Normalize only tiny/huge unit models to 4.6 m; metric tevy.dev models keep their real size
	# (sedan 4.9 m, van 5.9 m, ambulance 7.3 m, bus 12.4 m).
	var s: float = 1.0
	if ab.size.z < 3.0 or ab.size.z > 22.0:
		s = 4.6 / ab.size.z
	inst.scale = Vector3(s, s, s)
	inst.position = Vector3(-ab.get_center().x * s, -ab.position.y * s, -ab.get_center().z * s)
	CarMaterials.apply(inst, p_tint)
	add_child(inst)
	set_meta("model_path", model_path)
	length = ab.size.z * s
	width = ab.size.x * s
	height = ab.size.y * s

	var spin_names := ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]
	for n in inst.find_children("*", "Node3D", true, false):
		if spin_names.has(String(n.name).to_lower()):
			wheels.append({"node": n, "base": (n as Node3D).quaternion})

	# head / tail lamp glows from the model's own lamp materials (day off, sunset/night on)
	_setup_lamps(inst)
	_find_door_pivot(inst)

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


func _setup_lamps(inst: Node3D) -> void:
	head_mats.clear()
	tail_mats.clear()
	var seen := {}
	var head_keys := ["light_front", "headlamp", "head_lamp", "headlight", "head_light", "fog_lamp", "lens_clear", "lamp_white"]
	var tail_keys := ["light_rear", "tail_lamp", "taillight", "tail_light", "lamp_red", "rear_light", "brake_lamp", "brake_light", "lens_red", "stop_lamp"]
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var mat: Material = mi.get_surface_override_material(si)
			if mat == null:
				mat = mi.mesh.surface_get_material(si)
			if not (mat is StandardMaterial3D):
				continue
			var id: int = mat.get_instance_id()
			if seen.has(id):
				continue
			var nm: String = String((mat as StandardMaterial3D).resource_name).to_lower()
			var is_head := false
			var is_tail := false
			for k in head_keys:
				if nm.contains(k):
					is_head = true
			for k in tail_keys:
				if nm.contains(k):
					is_tail = true
			if not is_head and not is_tail and (nm == "lamp" or nm.begins_with("lamp_")) and not nm.contains("housing") and not nm.contains("amber") and not nm.contains("beacon") and not nm.contains("red") and not nm.contains("disc") and not nm.contains("reverse"):
				is_head = true
			if not is_head and not is_tail:
				continue
			seen[id] = true
			var sm: StandardMaterial3D = mat as StandardMaterial3D
			sm.emission_enabled = true
			if is_head:
				sm.emission = Color(1.0, 0.93, 0.78)
				sm.emission_energy_multiplier = 0.0
				head_mats.append({"mat": sm, "base": 1.0})
			else:
				sm.emission = Color(0.95, 0.10, 0.06)
				sm.emission_energy_multiplier = 0.05
				tail_mats.append({"mat": sm, "base": 1.0})


func _find_door_pivot(inst: Node3D) -> void:
	door_pivot = null
	door_name = ""
	var cands := ["door_fl", "door_l", "door_cab", "door"]
	var all_nodes: Array = inst.find_children("*", "Node3D", true, false)
	for want in cands:
		for n in all_nodes:
			var nn: Node3D = n
			if String(nn.name).to_lower() == want and nn.get_child_count() > 0:
				door_pivot = nn
				door_name = String(nn.name)
				break
		if door_pivot != null:
			break


func _fwd() -> Vector3:
	return global_transform.basis.z.normalized()


func _right() -> Vector3:
	return global_transform.basis.x.normalized()


func set_light_night(level: float) -> void:
	level = clampf(level, 0.0, 1.0)
	if absf(level - night_level) < 0.001:
		return
	night_level = level
	_update_lamp_emission()


func _update_lamp_emission() -> void:
	var on: float = clampf((night_level - 0.08) / 0.92, 0.0, 1.0)
	var he: float = HEAD_BASE_ENERGY * on
	var te: float = 0.05 + TAIL_BASE_ENERGY * on
	if braking:
		te = maxf(te, BRAKE_TAIL_ENERGY)
	for r in head_mats:
		((r as Dictionary)["mat"] as StandardMaterial3D).emission_energy_multiplier = he
	for r in tail_mats:
		((r as Dictionary)["mat"] as StandardMaterial3D).emission_energy_multiplier = te


func head_emission() -> float:
	var e := 0.0
	for r in head_mats:
		e = maxf(e, ((r as Dictionary)["mat"] as StandardMaterial3D).emission_energy_multiplier)
	return e


func tail_emission() -> float:
	var e := 0.0
	for r in tail_mats:
		e = maxf(e, ((r as Dictionary)["mat"] as StandardMaterial3D).emission_energy_multiplier)
	return e


func headlight_local_xform(side: float) -> Transform3D:
	var local := Transform3D(Basis(Vector3.UP, PI), Vector3(side * width * 0.3, height * 0.5, length * 0.5 - 0.1))
	var tilt := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-6.0)), Vector3.ZERO)
	return global_transform * local * tilt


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


func apply_impact(world_impulse: Vector3, spin: float, impact_speed: float) -> void:
	# v0.7.0: knocked away by the player car / another car / explosion shockwave
	if destroyed:
		return
	knock_vel += Vector3(world_impulse.x, 0.0, world_impulse.z)
	knock_spin += spin
	if impact_speed > 3.0:
		last_impact_speed = maxf(last_impact_speed, impact_speed)
		hit_count += 1
		hp = maxf(0.0, hp - clampf((impact_speed - 3.6) * 2.2, 0.0, 60.0))
		cur_speed = move_toward(cur_speed, 0.0, 8.0)
		if main != null and main.sound != null and main.sound.has_method("play_crash"):
			main.sound.play_crash(-5.0)
		if impact_speed >= 8.5:
			break_glass()
		if hp <= 0.0:
			destroyed = true
			cur_speed = 0.0


func break_glass() -> void:
	if glass_broken:
		return
	glass_broken = true
	var crack: Texture2D = null
	if ResourceLoader.exists("res://assets/textures/glass_crack.png"):
		crack = load("res://assets/textures/glass_crack.png")
	for m in find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var mat: Material = mi.get_surface_override_material(si)
			if mat == null:
				mat = mi.mesh.surface_get_material(si)
			if mat is StandardMaterial3D:
				var sm: StandardMaterial3D = mat as StandardMaterial3D
				if String(sm.resource_name).to_lower().contains("glass") and not String(sm.resource_name).to_lower().contains("mirror"):
					sm.albedo_texture = crack
					sm.albedo_color = Color(1.0, 1.0, 1.0, 0.97) if crack != null else Color(0.72, 0.78, 0.82, 0.95)
					sm.roughness = 0.55
					sm.metallic = 0.05
					mi.set_surface_override_material(si, sm)
	if main != null and main.sound != null and main.sound.has_method("play_glass_break"):
		main.sound.play_glass_break(-6.0)


func _physics_process(delta: float) -> void:
	if main == null:
		return
	if knock_vel.length() > 0.001:
		knock_vel = knock_vel.move_toward(Vector3.ZERO, 7.5 * delta)
	if absf(knock_spin) > 0.001:
		knock_spin = move_toward(knock_spin, 0.0, 2.4 * delta)
	if destroyed:
		cur_speed = move_toward(cur_speed, 0.0, 12.0 * delta)
		global_position += Vector3(knock_vel.x, 0.0, knock_vel.z) * delta
		rotation.y += knock_spin * delta
		return
	var pos := global_position
	var fwd := _fwd()
	var right := _right()
	var target: float = speed

	# --- 0) traffic signals: brake smoothly at the stop line on red (and on late yellow) ---
	if main.traffic_signals_enabled and main.traffic_signals != null:
		for sig in main.traffic_signals:
			if not is_instance_valid(sig):
				continue
			var sig_state: String = sig.state_for_axis(axis)
			if sig_state == "green":
				continue
			var sd: float = sig.stop_distance(axis, lane, direction, pos, length)
			if sd <= 0.0 or sd > 18.0:
				continue
			if sig_state == "yellow" and sd > 5.0:
				continue
			var sig_target: float = 0.0
			if sd > 2.2:
				sig_target = clampf((sd - 1.5) / 9.0, 0.0, 1.0) * speed
			target = minf(target, sig_target)
			break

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
		var t: float = _obstacle_target(pos, fwd, right, other.global_position, maxf(2.4, other.length * 0.5), maxf(1.35, other.width * 0.5), 2.4)
		if t >= 0.0:
			target = minf(target, t)

	# --- 2) brake behind parked / driven vehicles & the player on foot ---
	for v in main.vehicles:
		if not is_instance_valid(v):
			continue
		var t2: float = _obstacle_target(pos, fwd, right, v.global_position, maxf(2.5, v.length * 0.5), maxf(1.5, v.width * 0.5), 2.2)
		if t2 >= 0.0:
			target = minf(target, t2)
	if main.player != null and not main.player.dead and main.player.piloting == null:
		var t3: float = _obstacle_target(pos, fwd, right, main.player.global_position, 0.6, 0.8, 2.0)
		if t3 >= 0.0:
			target = minf(target, t3)

	# --- smooth speed + move ---
	var accel: float = 11.0 if target < cur_speed else 5.5
	cur_speed = move_toward(cur_speed, target, accel * delta)
	# brake lights: brighter when slowing / stopped (signal, traffic queue, obstacle)
	var brake_now: bool = cur_speed < speed * 0.82
	if brake_now != braking:
		braking = brake_now
		_update_lamp_emission()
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
		var min_df: float = length * 0.5 + other.length * 0.5 - 0.05
		var min_dr: float = width * 0.5 + other.width * 0.5 - 0.05
		if absf(df) < min_df and dr < min_dr:
			overlap_count += 1
			cur_speed = 0.0
			if df >= 0.0:
				var push: float = min_df - absf(df)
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
		var v_df: float = length * 0.5 + v.length * 0.5 + 0.1
		var v_dr: float = width * 0.5 + v.width * 0.5 + 0.1
		if absf(df2) < v_df and dr2 < v_dr:
			cur_speed = 0.0
			if df2 >= 0.0:
				sep_pos -= fwd * minf(v_df - absf(df2), 0.55)
	# v0.7.0 knock-back: pushed + spun by crashes / explosions
	if knock_vel.length() > 0.001:
		var kb: Vector3 = Vector3(knock_vel.x, 0.0, knock_vel.z) * delta
		sep_pos += kb
		knock_dist += kb.length()
	if absf(knock_spin) > 0.001:
		rotation.y += knock_spin * delta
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
