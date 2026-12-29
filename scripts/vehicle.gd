extends Node3D
# Arcade car: 4-wheel ground ray sampling (handles the curved overpass & ramps), steering,
# slope gravity, wheel spin, headlights. Forward is local +Z.
# Steering sign: input steer +1 = LEFT (heading increases -> +Z turns toward +X = driver's left).

const CarMaterials := preload("res://scripts/car_materials.gd")
const EmissiveGuard := preload("res://scripts/emissive_guard.gd")

const FxMaterials = preload("res://scripts/fx_materials.gd")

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
var beacon_mats: Array = []    # v1.0.1 — leftover GLB beacons (blue / beacon / bar_blue / bar_white / strobe / nav), capped <= 1.3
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
const HEAD_BASE_ENERGY := 1.6        # v1.0.1 — capped (was 2.6): Mobile Vulkan glow threshold is 1.65
const TAIL_BASE_ENERGY := 1.0
const BRAKE_TAIL_ENERGY := 1.5
const LIGHTBAR_ON_ENERGY := 1.6      # v1.0.1 — capped (was 3.2): no HDR blowout on Vulkan
const LIGHTBAR_OFF_ENERGY := 0.06
const BEACON_DAY_ENERGY := 0.30
const BEACON_NIGHT_ENERGY := 1.30
const LIGHTBAR_PERIOD := 0.7

const MAX_SPEED := 27.0
const MAX_REV := 8.5
const ACCEL := 12.0
const BRAKE := 26.0
const WHEELBASE := 2.7

# ---------------------------------------------------------------------------
# v0.7.0 — damage, glass, smoke/fire/explosion, knock-back, rollover & recovery
# ---------------------------------------------------------------------------
const HP_MAX := 100.0
const HP_SMOKE := 55.0          # <= 55 : grey-white smoke
const HP_FIRE := 25.0           # <= 25 : black smoke + flames
const FUSE_SEC := 3.0           # 0 HP -> 3 s warning -> explosion
const GLASS_BREAK_SPEED := 8.5  # m/s closing speed that shatters the glass
const ROLL_RECOVER_SEC := 4.0   # flipped car auto-recovers after 4 s (or E)
var hp: float = HP_MAX
var max_hp: float = HP_MAX
var destroyed: bool = false
var fuse_t: float = -1.0
var damage_level: int = 0
var explosion_count: int = 0
var fuse_count: int = 0
var glass_broken: bool = false
var glass_break_count: int = 0
var glass_entries: Array = []
var crash_count: int = 0
var last_impact_speed: float = 0.0
var knock_vel: Vector3 = Vector3.ZERO
var knock_spin: float = 0.0
var roll_angle: float = 0.0
var roll_vel: float = 0.0
var is_flipped: bool = false
var recovering: bool = false
var roll_recover_t: float = -1.0
var roll_count: int = 0
var recover_count: int = 0
var hit_ped_count: int = 0
var _crash_cd: float = 0.0
var smoke_particles: CPUParticles3D
var fire_particles: CPUParticles3D
var shard_particles: CPUParticles3D
var blast_particles: CPUParticles3D
var _flash_light: OmniLight3D
var _smoke_grad_light: Gradient
var _smoke_grad_dark: Gradient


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
	# v0.7.0: glass surfaces (shatter target) + smoke / fire / shard / blast particles + explosion flash light
	_setup_glass(inst)
	_setup_damage_fx()

	# Police light bar (alternating red / blue emissive bars on the roof)
	if is_police:
		_build_lightbar()

	set_meta("model_path", model_path_in)


func _setup_lamps(inst: Node3D) -> void:
	head_mats.clear()
	tail_mats.clear()
	beacon_mats.clear()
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
				# v1.0.1 — leftover GLB emergency lamps (ambulance blue/beacon, police bar_blue/bar_white, strobe/nav):
				# the GLB ships them at KHR emissive strength 2-8 ALWAYS ON -> the Vulkan bloom blowout (5639 s05).
				# Drive them ourselves as subtle beacons: 0.30 by day, 1.30 at night (<= 1.6 cap, below the glow threshold).
				var is_emg: bool = nm.contains("beacon") or nm == "blue" or nm.begins_with("bar_blue") or nm.begins_with("bar_white") or nm.contains("strobe") or nm.begins_with("nav_")
				if is_emg and not nm.contains("lens") and not nm.contains("livery") and not nm.contains("paint"):
					seen[id] = true
					var bsm: StandardMaterial3D = mat as StandardMaterial3D
					bsm.emission_enabled = true
					bsm.emission_energy_multiplier = BEACON_DAY_ENERGY
					beacon_mats.append({"mat": bsm, "name": nm})
					lamp_mat_names.append(nm + "(B)")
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
	# v1.0.1 — safety cap for any other emissive material left on the model (never above 1.6)
	EmissiveGuard.clamp_tree(inst, EmissiveGuard.EMISSION_CAP)
	_update_lamp_emission()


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
	if _flash_light != null and _flash_light.visible:
		_flash_light.light_energy = maxf(0.0, _flash_light.light_energy - delta * 30.0)
		if _flash_light.light_energy <= 0.05:
			_flash_light.visible = false
	if lightbar_red_mat == null:
		return
	_lightbar_t += delta
	_apply_lightbar_raw(_lightbar_t / LIGHTBAR_PERIOD + lightbar_offset)


func _apply_lightbar_raw(phase01: float) -> void:
	if lightbar_red_mat == null or lightbar_blue_mat == null:
		return
	var red_on: bool = fposmod(phase01, 1.0) < 0.5
	lightbar_red_mat.emission_energy_multiplier = LIGHTBAR_ON_ENERGY if red_on else LIGHTBAR_OFF_ENERGY
	lightbar_blue_mat.emission_energy_multiplier = LIGHTBAR_OFF_ENERGY if red_on else LIGHTBAR_ON_ENERGY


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
	var be: float = lerpf(BEACON_DAY_ENERGY, BEACON_NIGHT_ENERGY, on)
	for r in beacon_mats:
		var bm2: StandardMaterial3D = (r as Dictionary)["mat"]
		bm2.emission_energy_multiplier = be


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
	_crash_cd = maxf(0.0, _crash_cd - delta)
	_tick_damage_fx(delta)
	_tick_knock(delta)
	_tick_roll(delta)
	if destroyed:
		vel_fwd = move_toward(vel_fwd, 0.0, 30.0 * delta)
		_ground_follow(delta)
		return
	if driver == null or driver.dead:
		vel_fwd = move_toward(vel_fwd, 0.0, 4.0 * delta)
		if braking:
			braking = false
			_update_lamp_emission()
		if knock_vel.length() > 0.02 or absf(knock_spin) > 0.01 or absf(roll_angle) > 0.001 or recovering:
			_ground_follow(delta)
		return
	if is_flipped and not recovering:
		# v0.7.0 flipped upside-down: throttle ignored until auto-recovery / E
		vel_fwd = move_toward(vel_fwd, 0.0, 14.0 * delta)
		_ground_follow(delta)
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
	heading += knock_spin * delta

	var yaw_basis := Basis(Vector3.UP, heading)
	var new_pos := global_position + yaw_basis.z * vel_fwd * delta + Vector3(knock_vel.x, 0.0, knock_vel.z) * delta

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
		var hit_speed: float = absf(vel_fwd)
		vel_fwd = -vel_fwd * 0.22
		new_pos = global_position
		heading = rotation.y
		if hit_speed > 9.0:
			# v0.7.0: high-speed wall hit -> damage, possible glass break, hard side hits can flip the car
			last_impact_speed = hit_speed
			damage(clampf((hit_speed - 6.0) * 1.9, 0.0, 55.0))
			_play_crash_sound(-3.0)
			if hit_speed >= GLASS_BREAK_SPEED + 2.0:
				break_glass()
			if hit_speed > 16.0:
				var roll_dir: float = signf(steer) if absf(steer) > 0.06 else 1.0
				roll_vel += roll_dir * clampf((hit_speed - 13.0) * 0.30, 0.35, 2.4)

	# --- Ground sample ---
	var g := _sample_ground(Vector3(new_pos.x, maxf(new_pos.y, global_position.y), new_pos.z), yaw_basis)
	if g.is_empty():
		# no usable ground ahead (ramp edge / steep wall): stop at edge
		vel_fwd = -vel_fwd * 0.15
		new_pos = global_position
		heading = rotation.y
		global_transform.basis = Basis(Vector3.UP, heading)
	else:
		# --- v0.7.0 vehicle <-> vehicle collisions (NPC traffic + parked / driven vehicles) ---
		if main != null:
			var col := _resolve_vehicle_collisions(new_pos, yaw_basis)
			if bool(col["hit"]):
				new_pos = col["pos"]
				heading = rotation.y
		new_pos.y = float(g["h"])
		global_position = new_pos
		_align_basis(yaw_basis, g["normal"], clampf(delta * 9.0, 0.0, 1.0))
		_apply_roll_visual()
		# v0.7.0 run over citizens / officers
		if absf(vel_fwd) > 3.2:
			_check_ped_hits()

	# --- Visual wheels ---
	wheel_spin += (vel_fwd / 0.34) * delta
	for w in wheels:
		var wn: Node3D = w["node"]
		if is_instance_valid(wn):
			wn.quaternion = (w["base"] as Quaternion) * Quaternion(Vector3.RIGHT, wheel_spin)
	for st in steers:
		var sn: Node3D = st["node"]
		if is_instance_valid(sn):
			sn.quaternion = (st["base"] as Quaternion) * Quaternion(Vector3.RIGHT, 0.0) * Quaternion(Vector3.UP, steer)


# ---------------------------------------------------------------------------
# v0.7.0 damage / glass / explosion / rollover / collision helpers
# ---------------------------------------------------------------------------

func _setup_glass(inst: Node3D) -> void:
	glass_entries.clear()
	glass_broken = false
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
			var nm: String = String((mat as StandardMaterial3D).resource_name).to_lower()
			if nm.contains("glass") and not nm.contains("mirror"):
				glass_entries.append({"mi": mi, "si": si, "mat": mat})


func _setup_damage_fx() -> void:
	# --- smoke (white/grey at <=55 hp, black at <=25 hp) ---
	smoke_particles = CPUParticles3D.new()
	smoke_particles.name = "Smoke"
	smoke_particles.amount = 14
	smoke_particles.lifetime = 2.0
	smoke_particles.emitting = false
	smoke_particles.local_coords = false
	smoke_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke_particles.emission_sphere_radius = 0.45
	smoke_particles.direction = Vector3(0.0, 1.0, 0.0)
	smoke_particles.spread = 28.0
	smoke_particles.initial_velocity_min = 1.4
	smoke_particles.initial_velocity_max = 3.0
	smoke_particles.gravity = Vector3(0.0, 1.4, 0.0)
	smoke_particles.scale_amount_min = 1.0
	smoke_particles.scale_amount_max = 2.2
	smoke_particles.angle_min = -180.0
	smoke_particles.angle_max = 180.0
	smoke_particles.angular_velocity_min = -22.0
	smoke_particles.angular_velocity_max = 22.0
	var sq := QuadMesh.new()
	sq.size = Vector2(1.25, 1.25)
	var smat := FxMaterials.smoke_material()
	sq.material = smat
	smoke_particles.mesh = sq
	_smoke_grad_light = Gradient.new()
	_smoke_grad_light.set_color(0, Color(0.86, 0.86, 0.84, 0.72))
	_smoke_grad_light.set_color(1, Color(0.72, 0.72, 0.72, 0.0))
	_smoke_grad_dark = Gradient.new()
	_smoke_grad_dark.set_color(0, Color(0.10, 0.10, 0.11, 0.85))
	_smoke_grad_dark.set_color(1, Color(0.05, 0.05, 0.06, 0.0))
	smoke_particles.color_ramp = _smoke_grad_light
	smoke_particles.position = Vector3(0.0, height * 0.78, length * 0.30)
	smoke_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke_particles.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 12, 12))
	add_child(smoke_particles)
	# --- flames (<=25 hp) ---
	fire_particles = CPUParticles3D.new()
	fire_particles.name = "Fire"
	fire_particles.amount = 18
	fire_particles.lifetime = 0.55
	fire_particles.emitting = false
	fire_particles.local_coords = false
	fire_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire_particles.emission_sphere_radius = 0.32
	fire_particles.direction = Vector3(0.0, 1.0, 0.0)
	fire_particles.spread = 22.0
	fire_particles.initial_velocity_min = 0.9
	fire_particles.initial_velocity_max = 2.2
	fire_particles.gravity = Vector3(0.0, 3.2, 0.0)
	fire_particles.scale_amount_min = 0.5
	fire_particles.scale_amount_max = 1.15
	fire_particles.angle_min = -180.0
	fire_particles.angle_max = 180.0
	var fq := QuadMesh.new()
	fq.size = Vector2(0.72, 0.72)
	var fmat := FxMaterials.glow_material(true)
	fq.material = fmat
	fire_particles.mesh = fq
	var fg := Gradient.new()
	fg.set_color(0, Color(1.0, 0.86, 0.30, 0.95))
	fg.set_color(1, Color(0.95, 0.22, 0.04, 0.0))
	fire_particles.color_ramp = fg
	fire_particles.position = Vector3(0.0, height * 0.62, length * 0.28)
	fire_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire_particles.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 8, 8))
	add_child(fire_particles)
	# --- glass shards (one-shot burst) ---
	shard_particles = CPUParticles3D.new()
	shard_particles.name = "GlassShards"
	shard_particles.amount = 18
	shard_particles.lifetime = 0.75
	shard_particles.one_shot = true
	shard_particles.explosiveness = 0.95
	shard_particles.emitting = false
	shard_particles.local_coords = false
	shard_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	shard_particles.emission_sphere_radius = 0.5
	shard_particles.direction = Vector3(0.0, 1.0, 0.0)
	shard_particles.spread = 80.0
	shard_particles.initial_velocity_min = 3.0
	shard_particles.initial_velocity_max = 7.0
	shard_particles.gravity = Vector3(0.0, -9.8, 0.0)
	shard_particles.scale_amount_min = 0.6
	shard_particles.scale_amount_max = 1.4
	var gq := QuadMesh.new()
	gq.size = Vector2(0.09, 0.09)
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.albedo_color = Color(0.80, 0.90, 0.96, 0.95)
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gq.material = gmat
	shard_particles.mesh = gq
	shard_particles.position = Vector3(0.0, height * 0.60, 0.0)
	shard_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shard_particles.visibility_aabb = AABB(Vector3(-8, -6, -8), Vector3(16, 12, 16))
	add_child(shard_particles)
	# --- explosion blast burst (one-shot) ---
	blast_particles = CPUParticles3D.new()
	blast_particles.name = "ExplosionBlast"
	blast_particles.amount = 36
	blast_particles.lifetime = 0.9
	blast_particles.one_shot = true
	blast_particles.explosiveness = 1.0
	blast_particles.emitting = false
	blast_particles.local_coords = false
	blast_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	blast_particles.emission_sphere_radius = 0.6
	blast_particles.direction = Vector3(0.0, 1.0, 0.0)
	blast_particles.spread = 180.0
	blast_particles.initial_velocity_min = 4.0
	blast_particles.initial_velocity_max = 11.0
	blast_particles.gravity = Vector3(0.0, 1.5, 0.0)
	blast_particles.scale_amount_min = 0.6
	blast_particles.scale_amount_max = 1.6
	var bq := QuadMesh.new()
	bq.size = Vector2(1.25, 1.25)
	var bmat := FxMaterials.glow_material(true)
	bq.material = bmat
	blast_particles.mesh = bq
	var bg := Gradient.new()
	bg.set_color(0, Color(1.0, 0.92, 0.55, 1.0))
	bg.set_color(1, Color(0.45, 0.10, 0.03, 0.0))
	blast_particles.color_ramp = bg
	blast_particles.position = Vector3(0.0, height * 0.65, 0.0)
	blast_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blast_particles.visibility_aabb = AABB(Vector3(-14, -8, -14), Vector3(28, 20, 28))
	add_child(blast_particles)
	# --- explosion flash light (pre-placed OmniLight3D, only lit for ~0.4 s) ---
	_flash_light = OmniLight3D.new()
	_flash_light.name = "ExplosionFlash"
	_flash_light.light_color = Color(1.0, 0.72, 0.36)
	_flash_light.light_energy = 0.0
	_flash_light.omni_range = 26.0
	_flash_light.omni_attenuation = 1.1
	_flash_light.shadow_enabled = false
	_flash_light.visible = false
	_flash_light.position = Vector3(0.0, height * 0.9, 0.0)
	add_child(_flash_light)


func _tick_damage_fx(delta: float) -> void:
	if fuse_t >= 0.0 and not destroyed:
		fuse_t -= delta
		if fuse_t <= 0.0:
			explode()


func _tick_knock(delta: float) -> void:
	if knock_vel.length() > 0.001:
		knock_vel = knock_vel.move_toward(Vector3.ZERO, 8.5 * delta)
	if absf(knock_spin) > 0.001:
		knock_spin = move_toward(knock_spin, 0.0, 2.8 * delta)


func _tick_roll(delta: float) -> void:
	if recovering:
		roll_angle = move_toward(roll_angle, 0.0, 4.2 * delta)
		if absf(roll_angle) < 0.01:
			roll_angle = 0.0
			recovering = false
			roll_vel = 0.0
			roll_recover_t = -1.0
		return
	if absf(roll_vel) > 0.0001 or absf(roll_angle) > 0.0001 or is_flipped:
		roll_vel = move_toward(roll_vel, 0.0, 0.9 * delta)
		roll_angle += roll_vel * delta
		var tip := deg_to_rad(58.0)
		if roll_angle > tip:
			roll_vel += 2.6 * delta
		elif roll_angle < -tip:
			roll_vel -= 2.6 * delta
		if absf(roll_vel) < 0.05 and not is_flipped and absf(roll_angle) < tip:
			roll_angle = move_toward(roll_angle, 0.0, 1.8 * delta)
		if absf(roll_angle) >= PI * 0.985:
			roll_angle = signf(roll_angle) * PI
			roll_vel = 0.0
			if not is_flipped:
				is_flipped = true
				roll_count += 1
				roll_recover_t = ROLL_RECOVER_SEC
				if main != null and main.hud != null and main.player != null and main.player.driving == self:
					main.hud.show_toast("차량 전복! 4초 후 자동 복구 · E 복구", 2.8)
		if is_flipped and roll_recover_t >= 0.0:
			roll_recover_t -= delta
			if roll_recover_t <= 0.0:
				recover_upright()


func recover_upright() -> void:
	# v0.7.0 roll recovery: button (E while driving) or automatic after ROLL_RECOVER_SEC
	if destroyed:
		return
	if recovering and not is_flipped:
		return
	recovering = true
	is_flipped = false
	roll_recover_t = -1.0
	roll_vel = 0.0
	recover_count += 1
	if main != null and main.hud != null and main.player != null and main.player.driving == self:
		main.hud.show_toast("차량 복구", 1.2)


func _apply_roll_visual() -> void:
	if absf(roll_angle) < 0.0005:
		return
	var flip01: float = clampf(absf(roll_angle) / PI, 0.0, 1.0)
	global_transform.basis = global_transform.basis.orthonormalized() * Basis(Vector3(0.0, 0.0, 1.0), roll_angle)
	global_position.y += sin(flip01 * PI) * width * 0.30


func _ground_follow(delta: float) -> void:
	# keep a driverless / destroyed car on the road while it slides from knock-back and rolls over
	var yaw_basis := Basis(Vector3.UP, heading)
	var np := global_position + Vector3(knock_vel.x * delta, 0.0, knock_vel.z * delta)
	heading += knock_spin * delta
	var g := _sample_ground(np, yaw_basis)
	if g.is_empty():
		np = global_position
		g = _sample_ground(np, yaw_basis)
	if not g.is_empty():
		np.y = float(g["h"])
		global_position = np
		_align_basis(yaw_basis, g["normal"], clampf(delta * 9.0, 0.0, 1.0))
		_apply_roll_visual()
	else:
		global_position = np


func damage(amount: float, _hit_pos: Vector3 = Vector3.ZERO) -> void:
	if destroyed or amount <= 0.0:
		return
	hp = maxf(0.0, hp - amount)
	_update_damage_stage()
	if hp <= 0.0 and fuse_t < 0.0:
		fuse_t = FUSE_SEC
		fuse_count += 1
		if main != null and main.hud != null and main.player != null and main.player.driving == self:
			main.hud.show_toast("차량 폭발 위험! 3초 안에 하차!", 2.6)


func _update_damage_stage() -> void:
	var lvl := 0
	if destroyed:
		lvl = 3
	elif fuse_t >= 0.0 or hp <= HP_FIRE:
		lvl = 2
	elif hp <= HP_SMOKE:
		lvl = 1
	if lvl == damage_level:
		return
	damage_level = lvl
	if smoke_particles != null:
		smoke_particles.emitting = lvl >= 1
		if lvl == 1:
			smoke_particles.color_ramp = _smoke_grad_light
			smoke_particles.amount = 12
		elif lvl >= 2:
			smoke_particles.color_ramp = _smoke_grad_dark
			smoke_particles.amount = 18
	if fire_particles != null:
		fire_particles.emitting = lvl == 2


func break_glass() -> void:
	if glass_broken or destroyed:
		return
	glass_broken = true
	glass_break_count += 1
	var crack: Texture2D = null
	if ResourceLoader.exists("res://assets/textures/glass_crack.png"):
		crack = load("res://assets/textures/glass_crack.png")
	for e in glass_entries:
		var mat: StandardMaterial3D = (e as Dictionary)["mat"]
		if not is_instance_valid(mat):
			continue
		mat.albedo_texture = crack
		mat.albedo_color = Color(1.0, 1.0, 1.0, 0.97) if crack != null else Color(0.72, 0.78, 0.82, 0.95)
		mat.roughness = 0.55
		mat.metallic = 0.05
		mat.metallic_specular = 0.35
		mat.emission_enabled = false
		var mi: MeshInstance3D = (e as Dictionary)["mi"]
		if is_instance_valid(mi):
			mi.set_surface_override_material(int((e as Dictionary)["si"]), mat)
	if shard_particles != null:
		shard_particles.restart()
		shard_particles.emitting = true
	if main != null and main.sound != null and main.sound.has_method("play_glass_break"):
		main.sound.play_glass_break(-4.0)


func apply_impact(world_impulse: Vector3, spin: float, impact_speed: float) -> void:
	# single entry point for vehicle-vehicle collisions, explosion shockwaves and the selftest:
	#   world_impulse = delta-v applied to this car (m/s, world space), spin = yaw rate (rad/s), impact_speed (m/s)
	if destroyed:
		return
	knock_vel += Vector3(world_impulse.x, 0.0, world_impulse.z)
	knock_spin += spin
	if impact_speed > 3.0:
		last_impact_speed = maxf(last_impact_speed, impact_speed)
		_play_crash_sound(-3.0)
		damage(clampf((impact_speed - 3.6) * 2.4, 0.0, 60.0))
		if impact_speed >= GLASS_BREAK_SPEED:
			break_glass()
	var lat: float = world_impulse.dot(global_transform.basis.x)
	if absf(lat) > 4.5:
		roll_vel += -signf(lat) * clampf((absf(lat) - 3.5) * 0.26, 0.0, 3.0)


func explode() -> void:
	if destroyed:
		return
	destroyed = true
	explosion_count += 1
	fuse_t = -1.0
	vel_fwd = 0.0
	recovering = false
	is_flipped = false
	roll_angle = 0.0
	roll_vel = 0.0
	if main != null and main.sound != null and main.sound.has_method("play_explosion"):
		main.sound.play_explosion(0.0)
	if _flash_light != null:
		_flash_light.visible = true
		_flash_light.light_energy = 4.0
	if blast_particles != null:
		blast_particles.restart()
		blast_particles.emitting = true
	if shard_particles != null:
		shard_particles.restart()
		shard_particles.emitting = true
	break_glass()
	_char_body()
	_update_damage_stage()
	if main != null and main.has_method("on_vehicle_exploded"):
		main.on_vehicle_exploded(self)
	# player inside -> forced exit + burn damage (may knock out -> respawn handles the rest)
	if main != null and main.player != null and main.player.driving == self:
		main.player._exit_vehicle(true)
		main.player.take_damage(35.0)


func _char_body() -> void:
	# scorched wreck: every surface turns matte charcoal
	if model_root == null:
		return
	var char_col := Color(0.045, 0.045, 0.050)
	for m in model_root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var mat: Material = mi.get_surface_override_material(si)
			if mat == null:
				mat = mi.mesh.surface_get_material(si)
			if mat is StandardMaterial3D:
				var sm: StandardMaterial3D = mat as StandardMaterial3D
				sm.albedo_texture = null
				sm.albedo_color = char_col
				sm.roughness = 0.94
				sm.metallic = 0.0
				sm.emission_enabled = false
				mi.set_surface_override_material(si, sm)


func _play_crash_sound(vol_db: float) -> void:
	crash_count += 1
	if _crash_cd > 0.0:
		return
	_crash_cd = 0.22
	if main != null and main.sound != null and main.sound.has_method("play_crash"):
		main.sound.play_crash(vol_db)


func _obb_overlap(d: Vector3, af: Vector3, ar: Vector3, ahf: float, ahr: float, bf: Vector3, br: Vector3, bhf: float, bhr: float) -> Dictionary:
	# SAT on the 4 horizontal yaw axes -> {hit, depth, normal (from me to other)}
	var axes := [af, ar, bf, br]
	var min_pen := 1e9
	var best: Vector3 = af
	for ax in axes:
		var la: float = ahf * absf(af.dot(ax)) + ahr * absf(ar.dot(ax))
		var lb: float = bhf * absf(bf.dot(ax)) + bhr * absf(br.dot(ax))
		var pen: float = la + lb - absf(d.dot(ax))
		if pen <= 0.0:
			return {"hit": false}
		if pen < min_pen:
			min_pen = pen
			best = ax
	var n: Vector3 = best if d.dot(best) >= 0.0 else -best
	return {"hit": true, "depth": min_pen, "normal": n.normalized()}


func _resolve_vehicle_collisions(new_pos: Vector3, yaw_basis: Basis) -> Dictionary:
	var out_pos := new_pos
	var any_hit := false
	if main == null:
		return {"hit": false, "pos": out_pos}
	var my_fwd: Vector3 = yaw_basis.z
	var my_right: Vector3 = yaw_basis.x
	var others: Array = []
	for tc in main.traffic:
		if is_instance_valid(tc):
			others.append(tc)
	for v in main.vehicles:
		if is_instance_valid(v) and v != self:
			others.append(v)
	for o in others:
		var d: Vector3 = o.global_position - out_pos
		d.y = 0.0
		var o_fwd: Vector3 = o.global_transform.basis.z
		o_fwd.y = 0.0
		if o_fwd.length() < 0.01:
			o_fwd = Vector3(0.0, 0.0, 1.0)
		o_fwd = o_fwd.normalized()
		var o_right: Vector3 = o.global_transform.basis.x
		o_right.y = 0.0
		o_right = o_right.normalized() if o_right.length() > 0.01 else Vector3(1.0, 0.0, 0.0)
		if d.length() > length + o.length + 2.0:
			continue
		var ov := _obb_overlap(d, my_fwd, my_right, length * 0.5, width * 0.5, o_fwd, o_right, o.length * 0.5, o.width * 0.5)
		if not bool(ov["hit"]):
			continue
		var n: Vector3 = ov["normal"]
		var pen: float = float(ov["depth"])
		out_pos -= n * pen * 0.6
		any_hit = true
		# velocities
		var my_vel: Vector3 = my_fwd * vel_fwd + knock_vel
		var o_vel := Vector3.ZERO
		if o.get("cur_speed") != null:
			o_vel = o_fwd * float(o.get("cur_speed"))
			var okn = o.get("knock_vel")
			if okn != null:
				o_vel += okn
		elif o.get("vel_fwd") != null:
			o_vel = o_fwd * float(o.get("vel_fwd"))
			var vkn = o.get("knock_vel")
			if vkn != null:
				o_vel += vkn
		var rel: Vector3 = my_vel - o_vel
		var closing: float = rel.dot(n)   # n points me -> other: positive = approaching
		if closing > 0.4:
			var m1: float = clampf(length * width * 0.22, 1.0, 4.5)
			var m2: float = clampf(o.length * o.width * 0.22, 1.0, 4.5)
			var j: float = closing * 1.25 * (m1 * m2 / (m1 + m2))
			var dv_me: Vector3 = -n * (j / m1)
			var dv_o: Vector3 = n * (j / m2)
			var spin_o: float = clampf(dv_o.dot(o_right) * 0.32 + (dv_o.dot(n) * 0.05), -3.0, 3.0)
			var spin_me: float = -clampf(dv_me.dot(my_right) * 0.24, -2.5, 2.5)
			if o.has_method("apply_impact"):
				o.apply_impact(dv_o, spin_o, closing)
			# the longitudinal part of my own impulse slows the car directly; the lateral part becomes knock-back
			var dv_long: float = dv_me.dot(my_fwd)
			vel_fwd += dv_long
			var dv_lat: Vector3 = dv_me - my_fwd * dv_long
			apply_impact(dv_lat, spin_me, closing)
	return {"hit": any_hit, "pos": out_pos}


func _check_ped_hits() -> void:
	if main == null:
		return
	var fwd: Vector3 = global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right: Vector3 = global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var spd: float = absf(vel_fwd)
	if spd < 3.2:
		return
	for p in main.pedestrians:
		if not is_instance_valid(p) or p.down:
			continue
		var d: Vector3 = p.global_position - global_position
		if absf(d.y) > 2.6:
			continue
		var d0: Vector3 = d
		d.y = 0.0
		var df: float = d.dot(fwd)
		var dr: float = absf(d.dot(right))
		if absf(df) < length * 0.5 + 0.75 and dr < width * 0.5 + 0.55:
			p.take_damage(999.0, global_position, self)
			p.hit_by_car_count += 1
			var dir_away: Vector3 = fwd * signf(vel_fwd)
			if d.length() > 0.05:
				dir_away = (dir_away * 0.7 + d.normalized() * 0.6).normalized()
			p.knock_vel = dir_away * clampf(spd * 0.85, 3.0, 14.0)
			hit_ped_count += 1
			_play_crash_sound(-2.5)
			main.add_wanted(1)
	for o in main.officers:
		if not is_instance_valid(o) or o.state == 3:
			continue
		var d2: Vector3 = o.global_position - global_position
		if absf(d2.y) > 2.6:
			continue
		d2.y = 0.0
		var df2: float = d2.dot(fwd)
		var dr2: float = absf(d2.dot(right))
		if absf(df2) < length * 0.5 + 0.75 and dr2 < width * 0.5 + 0.6:
			o.take_damage(220.0, global_position, self)
			o.velocity = fwd * signf(vel_fwd) * clampf(spd * 0.7, 3.0, 9.0)
			if o.state == 3:
				hit_ped_count += 1
				_play_crash_sound(-2.5)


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
