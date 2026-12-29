extends CharacterBody3D
# Hello City v0.2 — arcade flyable light helicopter (tevy.dev CC0 Light Helicopter LOD1).
#  - E / touch button: enter & exit (exit only when near the ground)
#  - W/S or joystick Y: forward / back, A/D or joystick X: yaw left / right
#  - Space / 상승: climb, Shift / 하강: descend, K / 엔진 고장: trigger engine failure test
#  - spinning main + tail rotors, body tilt, smooth chase camera, HUD altimeter/speed
#  - engine failure (manual test, too high, out of bounds) -> smoke/spark trail + wobble/pitch-down
#    -> hard impact = explosion VFX (charred wreck, flash light pre-existing at energy 0, camera shake)
#    -> respawns at its pad after a few seconds.

signal exploded(heli, pos)

enum State { PARKED, FLYING, ENGINE_FAIL, WRECK }

const LAYER_WORLD := 1
const MAX_ALT := 112.0
const BOUND_XZ := 460.0   # v0.3: expanded city + bay out-of-bounds engine-failure threshold

const FxMaterials = preload("res://scripts/fx_materials.gd")
const EmissiveGuard = preload("res://scripts/emissive_guard.gd")

var main
var state: int = State.PARKED
var pilot = null

var yaw: float = 0.0
var fwd_speed: float = 0.0
var vertical_vel: float = 0.0
var on_ground: bool = true
var ground_dist: float = 0.0
var _ground_y: float = 0.0

var pad_home: Vector3 = Vector3.ZERO
var pad_yaw: float = 0.0

var model_root: Node3D
var tilt_node: Node3D
var model: Node3D
var main_rotor: Node3D
var tail_rotor: Node3D
# v0.6.0 — pilot door (door_FL) open/close tween
var door_driver: Node3D = null
var door_name: String = ""
var door_rest_quat: Quaternion = Quaternion.IDENTITY
var door_angle_sign: float = 1.0
var door_angle_deg: float = 0.0
var _door_tween: Tween
const DOOR_OPEN_DEG := 55.0
const DOOR_OPEN_SEC := 0.26
const DOOR_CLOSE_SEC := 0.26
var _main_rotor_base: Quaternion = Quaternion.IDENTITY
var _tail_rotor_base: Quaternion = Quaternion.IDENTITY
var main_rotor_angle: float = 0.0
var tail_rotor_angle: float = 0.0
var rotor_speed: float = 0.0

var tilt_pitch: float = 0.0
var tilt_roll: float = 0.0
var tilt_pitch_target: float = 0.0
var tilt_roll_target: float = 0.0

var cam: Camera3D
var cam_shake: float = 0.0
var _shake_t: float = 0.0

var smoke_trail: CPUParticles3D
var sparks: CPUParticles3D
var fireball: CPUParticles3D
var smoke_plume: CPUParticles3D
var flash_light: OmniLight3D
var flash_energy: float = 0.0
var charred_mat: StandardMaterial3D
var _charred: bool = false

var engine_fail_timer: float = 0.0
var wreck_timer: float = 0.0
var explosion_count: int = 0          # explosions since last reset (selftest)
var total_explosions: int = 0
var _fail_requested: bool = false
var last_impact_speed: float = 0.0

# v0.9.0 — ★5 wanted-chase POLICE helicopter AI (no pilot): orbits above the player with a searchlight and
# blinking red/blue beacon, can be shot down (take_damage -> engine fail -> crash explosion) or escaped.
var ai_chase: bool = false
var ai_hp: float = 100.0
var ai_angle: float = 0.0
var ai_leave: bool = false
var ai_search_light: SpotLight3D = null
var ai_beacon_red: StandardMaterial3D = null
var ai_beacon_blue: StandardMaterial3D = null
var ai_beacon_t: float = 0.0
var ai_damage_taken: float = 0.0
const AI_ORBIT_R := 30.0
const AI_ALT := 40.0
const AI_MAX_ORBIT_SPEED := 22.5

const MAX_FWD_SPEED := 17.0
const MAX_REV_SPEED := 8.0
const CLIMB_SPEED := 8.5
const DESCEND_SPEED := -7.5
const TURN_RATE := 1.35


func setup(main_node, model_path: String, pad_pos: Vector3, p_yaw: float) -> void:
	main = main_node
	pad_home = pad_pos
	pad_yaw = p_yaw
	collision_layer = 0
	collision_mask = LAYER_WORLD
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	floor_max_angle = deg_to_rad(60.0)
	safe_margin = 0.04
	var shape := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.05
	shape.shape = sph
	shape.position = Vector3(0.0, 2.05, 0.0)
	add_child(shape)

	tilt_node = Node3D.new()
	tilt_node.name = "Tilt"
	add_child(tilt_node)

	var scn: PackedScene = load(model_path)
	if scn == null:
		push_error("Helicopter: missing " + model_path)
		return
	model_root = Node3D.new()
	model_root.name = "Model"
	tilt_node.add_child(model_root)
	model = scn.instantiate()
	var ab := _model_aabb(model)
	# model is real-world metres (9.9 m long): just normalise bottom to y=0 and centre x/z
	if ab.size.y > 0.01:
		model.position = Vector3(-ab.get_center().x, -ab.position.y, -ab.get_center().z)
	model_root.add_child(model)

	# Rotor nodes (tevy parts: main_rotor, tail_rotor)
	for n in model.find_children("*", "Node3D", true, false):
		var nm := String(n.name).to_lower()
		if nm == "main_rotor" and main_rotor == null:
			main_rotor = n
			_main_rotor_base = (n as Node3D).quaternion
		elif nm == "tail_rotor" and tail_rotor == null:
			tail_rotor = n
			_tail_rotor_base = (n as Node3D).quaternion
	_tune_model_materials()
	_find_driver_door(model)

	_build_vfx()
	_build_camera()

	state = State.PARKED
	global_position = pad_home
	yaw = pad_yaw
	rotation.y = pad_yaw
	_ground_y = pad_home.y
	ground_dist = 0.0
	on_ground = true
	explosion_count = 0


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


func _tune_model_materials() -> void:
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src = mi.mesh.surface_get_material(s)
			if src is StandardMaterial3D:
				var sm: StandardMaterial3D = src as StandardMaterial3D
				var mat: StandardMaterial3D = sm.duplicate()
				var nm := String(sm.resource_name).to_lower()
				if nm.contains("glass"):
					mat.albedo_color = Color(0.36, 0.46, 0.54, 0.62)
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mat.roughness = 0.06
					mat.metallic = 0.55
				elif nm.contains("paint") or nm.contains("skin"):
					mat.roughness = minf(mat.roughness, 0.22)
					mat.metallic = maxf(mat.metallic, 0.35)
				elif nm.contains("metal"):
					mat.roughness = minf(mat.roughness, 0.28)
				# v1.0.1 — Mobile-Vulkan glow guard: the GLB ships strobe_white / beacon_red / nav_red / nav_green at
				# KHR emissive strength 4 (always on). Cap them (0.9 for blinkers, 1.6 for anything else).
				if mat.emission_enabled:
					var cap_h: float = 0.9 if (nm.contains("strobe") or nm.contains("beacon") or nm.contains("nav_")) else EmissiveGuard.EMISSION_CAP
					mat.emission_energy_multiplier = minf(mat.emission_energy_multiplier, cap_h)
				mi.set_surface_override_material(s, mat)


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
	var xf := Transform3D()
	var cur: Node = door_driver
	while cur != null and cur != inst:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	var side: float = 1.0 if xf.origin.x >= 0.0 else -1.0
	var z_sum := 0.0
	var cnt := 0
	for m in door_driver.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		z_sum += (mi.get_aabb().get_center()).z
		cnt += 1
	var cz: float = z_sum / float(maxi(cnt, 1))
	door_angle_sign = -side if cz < 0.0 else side


func has_driver_door() -> bool:
	return door_driver != null


func _set_door_angle(deg: float) -> void:
	door_angle_deg = deg
	if door_driver == null or not is_instance_valid(door_driver):
		return
	door_driver.quaternion = door_rest_quat * Quaternion(Vector3.UP, deg_to_rad(deg * door_angle_sign))


func open_driver_door(duration: float = -1.0) -> void:
	if door_driver == null:
		return
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	_door_tween = create_tween()
	_door_tween.tween_method(_set_door_angle, door_angle_deg, DOOR_OPEN_DEG, duration if duration > 0.0 else DOOR_OPEN_SEC)


func close_driver_door(duration: float = -1.0) -> void:
	if door_driver == null:
		return
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	_door_tween = create_tween()
	_door_tween.tween_method(_set_door_angle, door_angle_deg, 0.0, duration if duration > 0.0 else DOOR_CLOSE_SEC)


func _billboard_mat(color: Color, additive: bool, lit: bool = false) -> StandardMaterial3D:
	# v0.8.0 — soft textured billboards (smoke puff / round glow) instead of flat colour squares (6068)
	var m: StandardMaterial3D = FxMaterials.glow_material(additive) if additive else FxMaterials.smoke_material()
	m.albedo_color = color
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	return m


func _ramp(a: Color, b: Color, c: Color = Color(0, 0, 0, 0)) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([a, b, c])
	return g


func _build_vfx() -> void:
	# Engine smoke trail (emitting during engine failure)
	smoke_trail = CPUParticles3D.new()
	smoke_trail.name = "EngineSmoke"
	smoke_trail.amount = 22
	smoke_trail.lifetime = 1.35
	smoke_trail.emitting = false
	smoke_trail.local_coords = false
	smoke_trail.position = Vector3(0.0, 2.75, -1.2)
	smoke_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke_trail.emission_sphere_radius = 0.28
	smoke_trail.direction = Vector3(0.0, 1.0, 0.0)
	smoke_trail.spread = 32.0
	smoke_trail.initial_velocity_min = 2.4
	smoke_trail.initial_velocity_max = 4.6
	smoke_trail.gravity = Vector3(0.0, 1.1, 0.0)
	smoke_trail.scale_amount_min = 0.7
	smoke_trail.scale_amount_max = 1.7
	var sq := QuadMesh.new()
	sq.size = Vector2(0.95, 0.95)
	sq.material = _billboard_mat(Color(1, 1, 1, 1), false)
	smoke_trail.mesh = sq
	smoke_trail.color_ramp = _ramp(Color(0.18, 0.18, 0.19, 0.82), Color(0.32, 0.32, 0.34, 0.5), Color(0.4, 0.4, 0.42, 0.0))
	smoke_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke_trail.visibility_aabb = AABB(Vector3(-16, -12, -16), Vector3(32, 30, 32))
	add_child(smoke_trail)

	# Engine spark trail
	sparks = CPUParticles3D.new()
	sparks.name = "EngineSparks"
	sparks.amount = 16
	sparks.lifetime = 0.48
	sparks.emitting = false
	sparks.local_coords = false
	sparks.position = Vector3(0.0, 2.7, -1.2)
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.18
	sparks.direction = Vector3(0.0, 1.0, 0.0)
	sparks.spread = 70.0
	sparks.initial_velocity_min = 4.0
	sparks.initial_velocity_max = 9.0
	sparks.gravity = Vector3(0.0, -8.0, 0.0)
	sparks.scale_amount_min = 0.6
	sparks.scale_amount_max = 1.2
	var pq := QuadMesh.new()
	pq.size = Vector2(0.22, 0.22)
	pq.material = _billboard_mat(Color(1, 1, 1, 1), true)
	sparks.mesh = pq
	sparks.color_ramp = _ramp(Color(1.0, 0.95, 0.65, 1.0), Color(1.0, 0.55, 0.15, 0.9), Color(0.8, 0.15, 0.05, 0.0))
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.visibility_aabb = AABB(Vector3(-12, -10, -12), Vector3(24, 24, 24))
	add_child(sparks)

	# Explosion fireball (one-shot burst, pre-warmed node — restart() on explosion)
	fireball = CPUParticles3D.new()
	fireball.name = "ExplosionFireball"
	fireball.amount = 30
	fireball.lifetime = 0.85
	fireball.one_shot = true
	fireball.explosiveness = 0.93
	fireball.emitting = false
	fireball.local_coords = false
	fireball.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fireball.emission_sphere_radius = 1.3
	fireball.direction = Vector3(0.0, 1.0, 0.0)
	fireball.spread = 180.0
	fireball.initial_velocity_min = 3.0
	fireball.initial_velocity_max = 10.0
	fireball.damping_min = 3.5
	fireball.damping_max = 5.5
	fireball.gravity = Vector3(0.0, 1.8, 0.0)
	fireball.scale_amount_min = 1.4
	fireball.scale_amount_max = 3.2
	var fq := QuadMesh.new()
	fq.size = Vector2(1.7, 1.7)
	fq.material = _billboard_mat(Color(1, 1, 1, 1), true)
	fireball.mesh = fq
	fireball.color_ramp = _ramp(Color(1.0, 0.97, 0.78, 1.0), Color(1.0, 0.52, 0.12, 0.95), Color(0.35, 0.10, 0.04, 0.0))
	fireball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fireball.visibility_aabb = AABB(Vector3(-22, -8, -22), Vector3(44, 40, 44))
	add_child(fireball)

	# Dark smoke plume after the blast
	smoke_plume = CPUParticles3D.new()
	smoke_plume.name = "ExplosionSmoke"
	smoke_plume.amount = 24
	smoke_plume.lifetime = 3.1
	smoke_plume.one_shot = true
	smoke_plume.explosiveness = 0.68
	smoke_plume.emitting = false
	smoke_plume.local_coords = false
	smoke_plume.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke_plume.emission_sphere_radius = 1.1
	smoke_plume.direction = Vector3(0.0, 1.0, 0.0)
	smoke_plume.spread = 30.0
	smoke_plume.initial_velocity_min = 2.2
	smoke_plume.initial_velocity_max = 4.8
	smoke_plume.gravity = Vector3(0.0, 0.9, 0.0)
	smoke_plume.scale_amount_min = 1.8
	smoke_plume.scale_amount_max = 3.6
	var mq := QuadMesh.new()
	mq.size = Vector2(2.2, 2.2)
	mq.material = _billboard_mat(Color(1, 1, 1, 1), false)
	smoke_plume.mesh = mq
	smoke_plume.color_ramp = _ramp(Color(0.10, 0.10, 0.11, 0.86), Color(0.22, 0.22, 0.24, 0.55), Color(0.34, 0.34, 0.36, 0.0))
	smoke_plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke_plume.visibility_aabb = AABB(Vector3(-22, -4, -22), Vector3(44, 40, 44))
	add_child(smoke_plume)

	# Explosion flash light — pre-existing in the tree at energy 0 (no runtime light add => no shader recompile hitches)
	flash_light = OmniLight3D.new()
	flash_light.name = "ExplosionFlash"
	flash_light.light_color = Color(1.0, 0.70, 0.36)
	flash_light.light_energy = 0.0
	flash_light.omni_range = 32.0
	flash_light.omni_attenuation = 1.3
	flash_light.shadow_enabled = false
	flash_light.position = Vector3(0.0, 2.6, 0.0)
	add_child(flash_light)

	charred_mat = StandardMaterial3D.new()
	charred_mat.albedo_color = Color(0.055, 0.05, 0.048)
	charred_mat.roughness = 0.96
	charred_mat.metallic = 0.0


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.name = "HeliCamera"
	cam.fov = 68.0
	cam.near = 0.1
	cam.far = 800.0
	if main != null:
		main.add_child(cam)


func set_pilot(p) -> void:
	pilot = p
	state = State.FLYING
	velocity = Vector3.ZERO
	fwd_speed = 0.0
	vertical_vel = 0.0
	_ground_y = _ray_ground_y()
	ground_dist = maxf(0.0, global_position.y - _ground_y)
	on_ground = ground_dist < 0.25
	rotor_speed = maxf(rotor_speed, 0.35)
	if cam != null:
		cam.make_current()
		_update_camera(0.0, true)


func clear_pilot() -> void:
	pilot = null
	state = State.PARKED
	velocity = Vector3.ZERO
	fwd_speed = 0.0
	vertical_vel = 0.0
	rotation.y = yaw
	tilt_pitch_target = 0.0
	tilt_roll_target = 0.0
	# settle skids cleanly on the ground below
	var gy := _ray_ground_y()
	if gy > -900.0:
		global_position.y = gy
	if cam != null:
		cam.clear_current()


func _ray_ground_y() -> float:
	if not is_inside_tree():
		return -9999.0
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 1.0, 0.0)
	var to := global_position + Vector3(0.0, -220.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, LAYER_WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return -9999.0
	return float((hit["position"] as Vector3).y)


func get_exit_position() -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	var side := b * Vector3(3.6, 0.0, 0.0)
	var p := global_position + side
	var gy := _ray_ground_y()
	if gy > -900.0:
		p.y = gy + 0.12
	else:
		p.y = global_position.y + 0.4
	return p


func altitude_m() -> float:
	return maxf(0.0, global_position.y - _ground_y)


func speed_kmh() -> float:
	return Vector2(velocity.x, velocity.z).length() * 3.6


func is_on_ground() -> bool:
	return on_ground


func _flight_input() -> Dictionary:
	var fwd := 0.0
	var yaw_in := 0.0
	var up := false
	var down := false
	if Input.is_action_pressed("move_forward"):
		fwd += 1.0
	if Input.is_action_pressed("move_back"):
		fwd -= 1.0
	if Input.is_action_pressed("move_left"):
		yaw_in += 1.0
	if Input.is_action_pressed("move_right"):
		yaw_in -= 1.0
	if Input.is_action_pressed("jump"):
		up = true
	if Input.is_action_pressed("sprint") or Input.is_action_pressed("descend"):
		down = true
	if main != null and main.hud != null:
		var mv: Vector2 = main.hud.move_vec
		if absf(mv.y) > 0.06:
			fwd += mv.y
		if absf(mv.x) > 0.06:
			yaw_in += -mv.x
		if main.hud.btn_heli_up:
			up = true
		if main.hud.btn_heli_down:
			down = true
		if main.hud.consume_heli_fail():
			_fail_requested = true
	if Input.is_action_just_pressed("engine_fail"):
		_fail_requested = true
	return {"fwd": clampf(fwd, -1.0, 1.0), "yaw": clampf(yaw_in, -1.0, 1.0), "up": up, "down": down}


func _ai_chase_input(delta: float) -> Dictionary:
	# ★5 police helicopter: circle 30 m around the player at ~40 m altitude; searchlight follows the player
	var target := global_position
	if main != null and main.player != null and not main.player.dead:
		target = main.player.global_position
	ai_angle += delta * 0.50
	var orbit := target + Vector3(cos(ai_angle) * AI_ORBIT_R, 0.0, sin(ai_angle) * AI_ORBIT_R)
	var want_y: float = target.y + AI_ALT
	if ai_leave:
		orbit = global_position + Vector3(sin(yaw) * 70.0, 0.0, cos(yaw) * 70.0)
		want_y = minf(global_position.y + 24.0, MAX_ALT - 8.0)
	var to := orbit - global_position
	var dist_h := Vector2(to.x, to.z).length()
	var desired_yaw := atan2(to.x, to.z)
	var yaw_err := wrapf(desired_yaw - yaw, -PI, PI)
	var yaw_in := clampf(yaw_err * 1.5, -1.0, 1.0)
	var fwd_in := clampf(dist_h / 16.0, 0.15, AI_MAX_ORBIT_SPEED / MAX_FWD_SPEED) if dist_h > 5.0 else 0.2
	if ai_leave:
		fwd_in = AI_MAX_ORBIT_SPEED / MAX_FWD_SPEED
	var y_err := want_y - global_position.y
	return {"fwd": fwd_in, "yaw": yaw_in, "up": y_err > 1.5 or ai_leave, "down": (not ai_leave) and y_err < -1.5}


func _physics_process(delta: float) -> void:
	if state != State.FLYING and state != State.ENGINE_FAIL:
		return
	if pilot == null and state == State.FLYING and not ai_chase:
		return

	# ground probe (altitude + landing detection)
	_ground_y = _ray_ground_y()
	ground_dist = maxf(0.0, global_position.y - _ground_y) if _ground_y > -900.0 else 0.0
	on_ground = ground_dist < 0.22

	if _fail_requested:
		_fail_requested = false
		trigger_engine_fail()

	if state == State.FLYING:
		if global_position.y > MAX_ALT or absf(global_position.x) > BOUND_XZ or absf(global_position.z) > BOUND_XZ:
			trigger_engine_fail()
			return
		var inp := _ai_chase_input(delta) if (ai_chase and pilot == null) else _flight_input()
		# Yaw: left input (+) increases heading -> +Z forward turns toward +X (driver's left)
		yaw += float(inp["yaw"]) * TURN_RATE * delta
		rotation.y = yaw
		var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
		var target_speed: float = float(inp["fwd"]) * MAX_FWD_SPEED if float(inp["fwd"]) >= 0.0 else float(inp["fwd"]) * MAX_REV_SPEED
		var acc: float = 13.5 if absf(target_speed) > absf(fwd_speed) else 9.0
		fwd_speed = move_toward(fwd_speed, target_speed, acc * delta)

		var target_vy := -0.55
		if bool(inp["up"]):
			target_vy = CLIMB_SPEED
		elif bool(inp["down"]):
			target_vy = DESCEND_SPEED
		if on_ground and not bool(inp["up"]):
			target_vy = 0.0
			vertical_vel = 0.0
		vertical_vel = move_toward(vertical_vel, target_vy, 15.0 * delta)

		velocity = Vector3(fwd.x * fwd_speed, vertical_vel, fwd.z * fwd_speed)

		# visual body tilt: nose dips with forward speed, banks into turns
		tilt_pitch_target = float(inp["fwd"]) * 0.15 + clampf(fwd_speed * 0.006, -0.05, 0.12)
		tilt_roll_target = -float(inp["yaw"]) * 0.30
	else:
		# ENGINE_FAIL: wobble + pitch-down uncontrolled descent
		engine_fail_timer += delta
		var wob := sin(engine_fail_timer * 9.0)
		yaw += (wob * 1.1 + 0.35) * delta
		rotation.y = yaw
		var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
		fwd_speed = move_toward(fwd_speed, 5.5, 2.5 * delta)
		vertical_vel = move_toward(vertical_vel, -17.0, 8.0 * delta)
		velocity = Vector3(fwd.x * fwd_speed, vertical_vel, fwd.z * fwd_speed)
		tilt_pitch_target = 0.30 + wob * 0.12
		tilt_roll_target = sin(engine_fail_timer * 6.3) * 0.34

	var pre_vel := velocity
	move_and_slide()

	# hard-impact crash detection from slide collisions
	var max_vn := 0.0
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var n := col.get_normal()
		var vn := -pre_vel.dot(n)
		if vn > max_vn:
			max_vn = vn
	last_impact_speed = max_vn
	if state == State.ENGINE_FAIL:
		if max_vn > 4.0 or (on_ground and vertical_vel <= -7.0):
			explode()
	elif max_vn > 13.0:
		explode()

	# landing: kill residual vertical speed so we rest on the ground cleanly
	if state == State.FLYING and on_ground and vertical_vel < 0.0:
		vertical_vel = 0.0


func trigger_engine_fail() -> void:
	if state != State.FLYING:
		return
	state = State.ENGINE_FAIL
	engine_fail_timer = 0.0
	if smoke_trail != null:
		smoke_trail.emitting = true
		smoke_trail.restart()
	if sparks != null:
		sparks.emitting = true
		sparks.restart()
	cam_shake = maxf(cam_shake, 0.55)
	if main != null and main.hud != null:
		main.hud.show_toast("엔진 고장! 추락 중", 2.2)


func explode() -> void:
	if state == State.WRECK:
		return
	state = State.WRECK
	if ai_search_light != null:
		ai_search_light.visible = false
	explosion_count += 1
	total_explosions += 1
	var ex_pos := global_position
	velocity = Vector3.ZERO
	fwd_speed = 0.0
	vertical_vel = 0.0
	rotor_speed = 0.0
	wreck_timer = 6.5
	cam_shake = 1.35
	_shake_t = 0.0

	if smoke_trail != null:
		smoke_trail.emitting = false
	if sparks != null:
		sparks.emitting = false
	if fireball != null:
		fireball.global_position = ex_pos + Vector3(0.0, 2.1, 0.0)
		fireball.restart()
		fireball.emitting = true
	if smoke_plume != null:
		smoke_plume.global_position = ex_pos + Vector3(0.0, 2.1, 0.0)
		smoke_plume.restart()
		smoke_plume.emitting = true
	flash_energy = 4.0
	if flash_light != null:
		flash_light.light_energy = flash_energy
	_set_charred(true)
	tilt_pitch_target = 0.0
	tilt_roll_target = 0.0
	tilt_node.rotation = Vector3(deg_to_rad(8.0), 0.0, deg_to_rad(-6.0))

	var p = pilot
	pilot = null
	if cam != null:
		cam.clear_current()
	if main != null:
		main.on_helicopter_exploded(self, ex_pos)
	exploded.emit(self, ex_pos)
	if p != null:
		var respawn_pt: Vector3 = ex_pos + Vector3(3.0, 0.4, 0.0)
		if main != null and main.ground_respawn_point != Vector3.ZERO:
			respawn_pt = main.ground_respawn_point
		p.on_heli_crashed(ex_pos, respawn_pt)


func _set_charred(on: bool) -> void:
	_charred = on
	if model == null:
		return
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		mi.material_override = charred_mat if on else null


func enable_ai_chase(spawn_pos: Vector3, p_yaw: float) -> void:
	# v0.9.0 — turn this helicopter into an airborne police pursuer (used by police_chase.gd at wanted ★5)
	state = State.FLYING
	pilot = null
	global_position = spawn_pos
	yaw = p_yaw
	rotation.y = p_yaw
	velocity = Vector3.ZERO
	fwd_speed = 0.0
	vertical_vel = 0.0
	on_ground = false
	ground_dist = 0.0
	ai_chase = true
	ai_leave = false
	ai_hp = 100.0
	ai_damage_taken = 0.0
	ai_angle = randf() * TAU
	collision_layer = 4   # police layer: the player's aiming raycast (WORLD|POLICE|CITIZEN) can hit it
	if ai_search_light == null:
		_build_ai_searchlight()
	ai_search_light.visible = true
	# spin the rotors up immediately so it reads as airborne right away
	rotor_speed = 1.0


func _build_ai_searchlight() -> void:
	ai_search_light = SpotLight3D.new()
	ai_search_light.name = "PoliceSearchLight"
	ai_search_light.light_color = Color(0.80, 0.90, 1.0)
	ai_search_light.light_energy = 3.0
	ai_search_light.spot_range = 85.0
	ai_search_light.spot_angle = 19.0
	ai_search_light.spot_angle_attenuation = 1.1
	ai_search_light.spot_attenuation = 0.85
	ai_search_light.shadow_enabled = false
	ai_search_light.position = Vector3(0.0, 1.9, 0.0)
	add_child(ai_search_light)
	# blinking red / blue police belly beacons (emissive boxes, no lights)
	ai_beacon_red = StandardMaterial3D.new()
	ai_beacon_red.albedo_color = Color(0.42, 0.05, 0.05)
	ai_beacon_red.emission_enabled = true
	ai_beacon_red.emission = Color(1.0, 0.10, 0.08)
	ai_beacon_red.emission_energy_multiplier = 0.08
	ai_beacon_blue = StandardMaterial3D.new()
	ai_beacon_blue.albedo_color = Color(0.05, 0.10, 0.44)
	ai_beacon_blue.emission_enabled = true
	ai_beacon_blue.emission = Color(0.14, 0.34, 1.0)
	ai_beacon_blue.emission_energy_multiplier = 0.08
	var holder := Node3D.new()
	holder.name = "PoliceBeacons"
	tilt_node.add_child(holder)
	for sx in [-1.0, 1.0]:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.34, 0.12, 0.52)
		b.mesh = bm
		b.material_override = ai_beacon_red if sx < 0.0 else ai_beacon_blue
		b.position = Vector3(sx * 0.55, 0.45, 1.0)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(b)


func take_damage(amount: float, _pos: Vector3 = Vector3.ZERO, _from = null) -> void:
	# v0.9.0 — the chase helicopter can be shot down (player bullets deal 34)
	if not ai_chase or state == State.WRECK or state == State.ENGINE_FAIL:
		return
	ai_damage_taken += amount
	ai_hp -= amount
	if ai_hp <= 0.0:
		ai_hp = 0.0
		if ai_search_light != null:
			ai_search_light.visible = false
		trigger_engine_fail()
		if main != null and main.hud != null:
			main.hud.show_toast("경찰 헬기 격추! 추락 중", 2.2)


func ai_aim_searchlight(target_pos: Vector3) -> void:
	if ai_search_light == null or not ai_search_light.visible:
		return
	var from: Vector3 = ai_search_light.global_position
	if from.distance_to(target_pos) > 0.5:
		ai_search_light.look_at(target_pos, Vector3.UP)


func reset_to_pad() -> void:
	state = State.PARKED
	pilot = null
	global_position = pad_home
	yaw = pad_yaw
	rotation.y = pad_yaw
	velocity = Vector3.ZERO
	fwd_speed = 0.0
	vertical_vel = 0.0
	rotor_speed = 0.0
	engine_fail_timer = 0.0
	wreck_timer = 0.0
	tilt_pitch_target = 0.0
	tilt_roll_target = 0.0
	tilt_node.rotation = Vector3.ZERO
	_ground_y = pad_home.y
	ground_dist = 0.0
	on_ground = true
	flash_energy = 0.0
	if flash_light != null:
		flash_light.light_energy = 0.0
	for pp in [smoke_trail, sparks, fireball, smoke_plume]:
		if pp != null:
			pp.emitting = false
	_set_charred(false)
	if cam != null:
		cam.clear_current()


func _process(delta: float) -> void:
	# rotors
	if main_rotor != null or tail_rotor != null:
		var rotor_target := 0.0
		if state == State.FLYING or state == State.ENGINE_FAIL:
			rotor_target = 1.0
		elif state == State.PARKED and pilot != null:
			rotor_target = 1.0
		rotor_speed = move_toward(rotor_speed, rotor_target, delta * 1.8)
		if rotor_speed > 0.001:
			main_rotor_angle += delta * 26.0 * rotor_speed
			tail_rotor_angle += delta * 48.0 * rotor_speed
			if main_rotor != null:
				main_rotor.quaternion = _main_rotor_base * Quaternion(Vector3.UP, main_rotor_angle)
			if tail_rotor != null:
				tail_rotor.quaternion = _tail_rotor_base * Quaternion(Vector3.RIGHT, tail_rotor_angle)

	# body tilt smoothing
	if state != State.WRECK:
		tilt_pitch = lerpf(tilt_pitch, tilt_pitch_target, clampf(delta * 4.5, 0.0, 1.0))
		tilt_roll = lerpf(tilt_roll, tilt_roll_target, clampf(delta * 4.5, 0.0, 1.0))
		tilt_node.rotation.x = tilt_pitch
		tilt_node.rotation.z = tilt_roll

	# v0.9.0 — police chase heli: searchlight tracks the player, red / blue belly beacons alternate
	if ai_chase:
		ai_beacon_t += delta
		var red_on: bool = fposmod(ai_beacon_t / 0.55, 1.0) < 0.5
		if ai_beacon_red != null and ai_beacon_blue != null:
			ai_beacon_red.emission_energy_multiplier = 1.5 if red_on else 0.06
			ai_beacon_blue.emission_energy_multiplier = 0.06 if red_on else 1.5
		if ai_search_light != null and ai_search_light.visible and state == State.FLYING and main != null and main.player != null:
			ai_aim_searchlight(main.player.global_position + Vector3(0.0, 0.8, 0.0))
	# explosion flash decay
	if flash_energy > 0.0:
		flash_energy = maxf(0.0, flash_energy - delta * 18.0)
		if flash_light != null:
			flash_light.light_energy = flash_energy
	if cam_shake > 0.001 and state != State.WRECK:
		_shake_t += delta * 50.0
		cam_shake = maxf(0.0, cam_shake - delta * 2.2)

	# chase camera while piloting
	if pilot != null and state != State.WRECK:
		_update_camera(delta, false)

	# wreck -> respawn at original pad after a few seconds
	if state == State.WRECK:
		wreck_timer -= delta
		if wreck_timer <= 0.0:
			reset_to_pad()


func _update_camera(delta: float, snap: bool) -> void:
	if cam == null:
		return
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var dist: float = 11.0 + clampf(absf(fwd_speed) * 0.16, 0.0, 3.5)
	var desired: Vector3 = global_position + Vector3(0.0, 4.4, 0.0) - fwd * dist
	if snap:
		cam.global_position = desired
	else:
		cam.global_position = cam.global_position.lerp(desired, clampf(delta * 5.0, 0.0, 1.0))
	var look: Vector3 = global_position + Vector3.UP * 2.1 + fwd * 4.0
	if cam_shake > 0.001:
		var sh := cam_shake * 0.9
		look += Vector3(sin(_shake_t) * sh, sin(_shake_t * 1.3 + 0.7) * sh * 0.8, cos(_shake_t * 1.1) * sh)
	if (look - cam.global_position).length() > 0.25:
		cam.look_at(look, Vector3.UP)
	var fov_target: float = 68.0 + clampf(absf(fwd_speed) * 0.25, 0.0, 8.0) + (6.0 if state == State.ENGINE_FAIL else 0.0)
	cam.fov = lerpf(cam.fov, fov_target, clampf(delta * 3.0 if not snap else 1.0, 0.0, 1.0))
