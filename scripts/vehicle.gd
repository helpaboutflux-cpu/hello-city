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

# v0.4.0 lighting: lens emission follows day 0 -> sunset/night on, tail brightens when braking,
# police light bars alternate red/blue. Headlight SpotLight3D beams live in main's shared 8-light pool.
var model_path: String = ""
# v0.6.0: NO added lens boxes — the GLB's own lamp materials (head / tail / brake) are driven directly.
var head_mats: Array = []      # [{mat, base}]
var tail_mats: Array = []      # [{mat, base}]
var lamp_mat_names: Array = []
var night_level: float = 0.0
# v0.6.0 driver-door (GLB door_* pivot): smooth hinge open/close tween + sound hooks
var door_driver: Node3D = null
var door_name: String = ""
var door_rest_quat: Quaternion = Quaternion.IDENTITY
var door_angle_sign: float = 1.0
var door_angle_deg: float = 0.0
var door_max_angle_deg: float = 0.0
var door_open_count: int = 0
var door_close_count: int = 0
var _door_tween: Tween
const DOOR_OPEN_DEG := 58.0
const DOOR_OPEN_SEC := 0.30
const DOOR_CLOSE_SEC := 0.28
var braking: bool = false
var is_police: bool = false
var lightbar_red_mat: StandardMaterial3D
var lightbar_blue_mat: StandardMaterial3D
var lightbar_offset: float = 0.0
var _lightbar_t: float = 0.0
const HEAD_BASE_ENERGY := 2.6
const TAIL_BASE_ENERGY := 1.3
const BRAKE_TAIL_ENERGY := 2.1
const LIGHTBAR_PERIOD := 0.7

const MAX_SPEED := 27.0
const MAX_REV := 8.5
const ACCEL := 12.0
const BRAKE := 26.0
const WHEELBASE := 2.7


func setup(main_node, model_path_in: String, opts: Dictionary = {}) -> void:
	main = main_node
	model_path = model_path_in
	var tint: Color = opts.get("tint", Color(0.0, 0.0, 0.0, 0.0))
	is_police = bool(opts.get("police", false)) or model_path_in.to_lower().contains("police")
	var scn: PackedScene = load(model_path_in)
	if scn == null:
		push_error("Vehicle: missing " + model_path_in)
		return
	var inst: Node3D = scn.instantiate()
	var ab := _model_aabb(inst)
	if ab.size.y < 0.0001:
		ab = AABB(ab.position, Vector3(2.0, 1.5, 4.5))
	# Tiny unit models (Mint ~1.9 units long) get normalized to 4.7 m. Metric tevy.dev models
	# (sedan 4.9 m … city bus 12.4 m) keep their real-world size so the city has genuine variety.
	var s: float = 1.0
	if ab.size.z < 3.0 or ab.size.z > 22.0:
		s = 4.7 / ab.size.z
	if s != 1.0:
		inst.scale = Vector3(s, s, s)
	# Tire-contact lift: keeps the lowest tire rim cleanly ON TOP of the pavement (no clipping).
	var contact_lift := 0.04
	inst.position = Vector3(-ab.get_center().x * s, -ab.position.y * s + contact_lift, -ab.get_center().z * s)
	CarMaterials.apply(inst, tint)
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

	# v0.6.0: drive the vehicle's OWN headlight / tail / brake lamp materials (no added fake lens boxes)
	_setup_lamps(inst)
	# v0.6.0: find the driver-door pivot node (door_FL / door_L / door_cab / door) for the open-close animation
	_find_driver_door(inst)

	# Police light bar (alternating red / blue emissive bars on the roof)
	if is_police:
		_build_lightbar()

	set_meta("model_path", model_path_in)


func _setup_lamps(inst: Node3D) -> void:
	head_mats.clear()
	tail_mats.clear()
	lamp_mat_names.clear()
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
			# heavy trucks / vans carry one generic "lamp" lens material (headlamp cluster)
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
			lamp_mat_names.append(nm + ("(H)" if is_head else "(T)"))


func _rel_xf(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D()
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _find_driver_door(inst: Node3D) -> void:
	door_driver = null
	door_name = ""
	var cands := ["door_fl", "door_l", "door_cab", "door"]
	var all_nodes: Array = inst.find_children("*", "Node3D", true, false)
	for want in cands:
		for n in all_nodes:
			var nn: Node3D = n
			if String(nn.name).to_lower() == want and nn.get_child_count() > 0:
				door_driver = nn
				door_name = String(nn.name)
				break
		if door_driver != null:
			break
	if door_driver == null:
		return
	door_rest_quat = door_driver.quaternion
	# hinge side: +X (left, driver side) or -X (right)
	var hinge: Vector3 = _rel_xf(door_driver, inst).origin
	var side: float = 1.0 if hinge.x >= 0.0 else -1.0
	# where does the door panel extend from the hinge? (z<0 → front-hinged, z>0 → rear-hinged)
	var z_sum := 0.0
	var cnt := 0
	for m in door_driver.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		var ab: AABB = mi.get_aabb()
		var xf: Transform3D = _rel_xf(mi, door_driver)
		var c: Vector3 = (xf * ab).get_center()
		z_sum += c.z
		cnt += 1
	var cz: float = z_sum / float(maxi(cnt, 1))
	# front-hinged door (panel extends -Z): left door opens with a NEGATIVE yaw; rear-hinged the opposite
	door_angle_sign = -side if cz < 0.0 else side
	door_angle_deg = 0.0
	door_max_angle_deg = 0.0


func has_driver_door() -> bool:
	return door_driver != null


func _set_door_angle(deg: float) -> void:
	door_angle_deg = deg
	if door_driver == null or not is_instance_valid(door_driver):
		return
	door_driver.quaternion = door_rest_quat * Quaternion(Vector3.UP, deg_to_rad(deg * door_angle_sign))
	door_max_angle_deg = maxf(door_max_angle_deg, absf(deg))


func open_driver_door(duration: float = -1.0) -> void:
	if door_driver == null:
		return
	var dur: float = duration if duration > 0.0 else DOOR_OPEN_SEC
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	door_open_count += 1
	_door_tween = create_tween()
	_door_tween.tween_method(_set_door_angle, door_angle_deg, DOOR_OPEN_DEG, maxf(0.02, dur))


func close_driver_door(duration: float = -1.0) -> void:
	if door_driver == null:
		return
	var dur: float = duration if duration > 0.0 else DOOR_CLOSE_SEC
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	door_close_count += 1
	_door_tween = create_tween()
	_door_tween.tween_method(_set_door_angle, door_angle_deg, 0.0, maxf(0.02, dur))


func door_open_ratio() -> float:
	return clampf(absf(door_angle_deg) / DOOR_OPEN_DEG, 0.0, 1.0)


func _build_lightbar() -> void:
	lightbar_red_mat = StandardMaterial3D.new()
	lightbar_red_mat.albedo_color = Color(0.50, 0.05, 0.05)
	lightbar_red_mat.emission_enabled = true
	lightbar_red_mat.emission = Color(1.0, 0.10, 0.08)
	lightbar_red_mat.emission_energy_multiplier = 0.08
	lightbar_blue_mat = StandardMaterial3D.new()
	lightbar_blue_mat.albedo_color = Color(0.05, 0.10, 0.48)
	lightbar_blue_mat.emission_enabled = true
	lightbar_blue_mat.emission = Color(0.12, 0.32, 1.0)
	lightbar_blue_mat.emission_energy_multiplier = 0.08
	var bar_y: float = maxf(height * 0.98, height - 0.05) + 0.055
	for sx in [-1.0, 1.0]:
		var bar := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(width * 0.20, 0.075, 0.26)
		bar.mesh = bb
		bar.material_override = lightbar_red_mat if sx < 0.0 else lightbar_blue_mat
		bar.position = Vector3(sx * width * 0.17, bar_y, -0.15)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model_root.add_child(bar)
	_apply_lightbar_raw(0.0)


func _process(delta: float) -> void:
	if lightbar_red_mat == null:
		return
	_lightbar_t += delta
	_apply_lightbar_raw(_lightbar_t / LIGHTBAR_PERIOD + lightbar_offset)


func _apply_lightbar_raw(phase01: float) -> void:
	if lightbar_red_mat == null or lightbar_blue_mat == null:
		return
	var red_on: bool = fposmod(phase01, 1.0) < 0.5
	lightbar_red_mat.emission_energy_multiplier = 3.2 if red_on else 0.08
	lightbar_blue_mat.emission_energy_multiplier = 0.08 if red_on else 3.2


func set_lightbar_time(t: float) -> void:
	# deterministic phase for self-test: t in seconds, phase = t / LIGHTBAR_PERIOD
	_lightbar_t = t
	_apply_lightbar_raw(t / LIGHTBAR_PERIOD)


func lightbar_energies() -> Array:
	if lightbar_red_mat == null or lightbar_blue_mat == null:
		return [0.0, 0.0]
	return [lightbar_red_mat.emission_energy_multiplier, lightbar_blue_mat.emission_energy_multiplier]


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
		var hm: StandardMaterial3D = (r as Dictionary)["mat"]
		hm.emission_energy_multiplier = he * float((r as Dictionary).get("base", 1.0))
	for r in tail_mats:
		var tm: StandardMaterial3D = (r as Dictionary)["mat"]
		tm.emission_energy_multiplier = te * float((r as Dictionary).get("base", 1.0))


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
	set_light_night(1.0 if on else 0.0)


func headlight_local_xform(side: float) -> Transform3D:
	# world-space transform for a pooled SpotLight3D placed at this car's headlamp (side = -1 / +1)
	var local := Transform3D(Basis(Vector3.UP, PI), Vector3(side * width * 0.3, height * 0.5, length * 0.5 - 0.1))
	var tilt := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-6.0)), Vector3.ZERO)
	return global_transform * local * tilt


func headlights_on() -> bool:
	return night_level > 0.25 or braking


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
		if braking:
			braking = false
			_update_lamp_emission()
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

	# brake lights: on while braking, reversing against forward motion, coasting down or stopped
	var brake_now: bool = handbrake or throttle < -0.05 or (vel_fwd > 0.5 and throttle < 0.05) or absf(vel_fwd) <= 0.6
	if brake_now != braking:
		braking = brake_now
		_update_lamp_emission()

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
