extends CharacterBody3D
# Third-person player: WASD/virtual stick movement, jump, orbit camera, arm-raised aiming +
# recoil shooting with raycast hits, enter/exit vehicles, helicopters & rooftop elevators.
# v0.2: skyfall feel (FOV widen + wind streaks), landing shake/dust + cushioned fall damage,
#       clean stop (no creeping legs), helicopter piloting, elevator teleport support.

const RigScript = preload("res://scripts/rig_character.gd")
const LAYER_WORLD := 1
const LAYER_POLICE := 4
const LAYER_PLAYER := 8
const LAYER_CITIZEN := 16

var main
var rig
var cam_pivot: Node3D
var spring: SpringArm3D
var cam: Camera3D

var yaw: float = 0.0
var pitch: float = -0.22
var mouse_aim: bool = false
var aiming: bool = false
var driving = null
var piloting = null
var enter_pending = null
var exit_pending: bool = false
var _enter_seq: int = 0
var _exit_seq: int = 0
var _heli_seq: int = 0
var last_shot_target: Vector3 = Vector3.ZERO
var last_shot_dir: Vector3 = Vector3.ZERO
var last_shot_collider: String = ""
var sprinting: bool = false

var hp: float = 100.0
var max_hp: float = 100.0
var dead: bool = false
var respawn_timer: float = 0.0
var fire_cd: float = 0.0
var fire_aim_t: float = 0.0
var look_timer: float = 0.0
var shots_fired: int = 0
var _step_t: float = 0.0
var hits_landed: int = 0
var spawn_pos: Vector3 = Vector3(-8.0, 0.4, 23.5)
var spawn_yaw: float = PI
var in_vehicle_cooldown: float = 0.0
var respawn_override = null    # optional Vector3 one-shot respawn point (helicopter crash)

# skyfall / landing feel
var cam_shake: float = 0.0
var _shake_t: float = 0.0
var _falling_fast: bool = false
var _fall_fov_target: float = 0.0
var _drive_fov_cur: float = 0.0
var _fov_cur: float = 68.0
var _was_airborne: bool = false
var _prev_vy: float = 0.0
var _land_count: int = 0
var indoor: bool = false          # v0.8.0 — shorter third-person camera arm inside interiors
var look_sensitivity: float = 1.0  # v1.0.0 — camera sensitivity multiplier set from the settings panel (0.4x .. 2.0x)
var wind_streaks: CPUParticles3D
var landing_dust: CPUParticles3D

const WALK_SPEED := 4.2
const RUN_SPEED := 7.6
const GRAVITY := 22.0
const STEP_HEIGHT := 0.36
const BASE_FOV := 68.0
const SAFETY_BOUND := 470.0     # v0.3: expanded 840 m city + bay
const SHORE_BLOCK_Z := 353.0    # stay on the beach; the ocean starts at z = 360


func setup(main_node) -> void:
	main = main_node
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.45
	floor_stop_on_slope = true
	safe_margin = 0.02
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	add_child(shape)

	rig = RigScript.new()
	rig.name = "Rig"
	add_child(rig)
	rig.rotation.y = PI      # glTF models face +Z; CharacterBody forward is -Z
	rig.setup("res://assets/models/characters/player_casual_man.glb", {"has_gun": true, "flash_light": true})

	cam_pivot = Node3D.new()
	cam_pivot.name = "CamPivot"
	main.add_child(cam_pivot)
	spring = SpringArm3D.new()
	spring.spring_length = 5.2
	spring.margin = 0.35
	spring.collision_mask = LAYER_WORLD
	var sph := SphereShape3D.new()
	sph.radius = 0.22
	spring.shape = sph
	cam_pivot.add_child(spring)
	cam = Camera3D.new()
	cam.fov = BASE_FOV
	cam.near = 0.08
	cam.far = 700.0
	spring.add_child(cam)
	cam.make_current()

	spawn_pos = global_position
	spawn_yaw = rotation.y
	yaw = spawn_yaw
	cam_pivot.global_position = global_position + Vector3(0.0, 1.55, 0.0)

	# Skyfall wind streaks (world-space vertical streaks rushing upward while falling fast)
	wind_streaks = _make_wind_streaks()
	# v0.6.0 fix — the mystery white rod at screen centre: the streak particle node lives on cam_pivot
	# and stayed visible (Godot CPUParticles3D still draws a rest quad) even with emitting=false.
	# Keep the whole node hidden unless the player is actually falling fast.
	wind_streaks.visible = false
	cam_pivot.add_child(wind_streaks)

	# Landing dust puff (one-shot, pre-created — no runtime allocation on landing)
	landing_dust = _make_dust_puff()
	landing_dust.visible = false
	add_child(landing_dust)


func _make_streak_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.92, 0.96, 1.0, 0.42)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


func _make_wind_streaks() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "WindStreaks"
	p.amount = 26
	p.lifetime = 0.30
	p.emitting = false
	p.one_shot = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(6.5, 4.0, 6.5)
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 5.0
	p.initial_velocity_min = 22.0
	p.initial_velocity_max = 34.0
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 1.7)
	q.material = _make_streak_material()
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-16, -22, -16), Vector3(32, 44, 32))
	return p


func _make_dust_puff() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "LandingDust"
	p.amount = 16
	p.lifetime = 0.75
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.92
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.4
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 78.0
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 3.8
	p.gravity = Vector3(0.0, -2.2, 0.0)
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.0
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.55)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(0.86, 0.84, 0.78, 0.5)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dm.vertex_color_use_as_albedo = true
	q.material = dm
	p.mesh = q
	var grad := Gradient.new()
	grad.set_color(0, Color(0.86, 0.84, 0.78, 0.7))
	grad.set_color(1, Color(0.86, 0.84, 0.78, 0.0))
	p.color_ramp = grad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 8, 12))
	return p


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_add_look((event as InputEventMouseMotion).relative * 0.0024 * look_sensitivity)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			mouse_aim = mb.pressed


func set_look_sensitivity(v: float) -> void:
	# v1.0.0 settings panel: camera look/touch-look sensitivity multiplier
	look_sensitivity = clampf(v, 0.2, 3.0)


func _add_look(d: Vector2) -> void:
	yaw -= d.x
	pitch = clampf(pitch - d.y, -1.05, 0.30)
	look_timer = 0.5


func _process(delta: float) -> void:
	if main == null or cam_pivot == null:
		return
	if piloting != null:
		# helicopter camera takes over while piloting
		return
	# touch look from HUD
	if main.hud != null:
		var ld: Vector2 = main.hud.look_delta
		if ld != Vector2.ZERO:
			main.hud.look_delta = Vector2.ZERO
			_add_look(ld * 0.0052 * look_sensitivity)
	look_timer = maxf(0.0, look_timer - delta)
	if driving != null:
		var target_pos: Vector3 = driving.global_position + Vector3(0.0, 2.4, 0.0)
		var behind_yaw: float = driving.rotation.y + PI
		if look_timer <= 0.0:
			yaw = lerp_angle(yaw, behind_yaw, clampf(delta * 2.6, 0.0, 1.0))
			pitch = lerpf(pitch, -0.20, clampf(delta * 1.5, 0.0, 1.0))
		cam_pivot.global_position = cam_pivot.global_position.lerp(target_pos, clampf(delta * 14.0, 0.0, 1.0))
	else:
		cam_pivot.global_position = cam_pivot.global_position.lerp(global_position + Vector3(0.0, 1.55, 0.0), clampf(delta * 16.0, 0.0, 1.0))
	cam_pivot.rotation.y = yaw
	# v0.8.0 interiors: pull the camera arm closer indoors (SpringArm3D still collides with walls / ceiling)
	var arm_target: float = 2.45 if indoor else 5.2
	spring.spring_length = lerpf(spring.spring_length, arm_target, clampf(delta * 4.5, 0.0, 1.0))

	# skyfall FOV widen + slight downward camera tilt while falling fast
	var fall_w: float = clampf(_fall_fov_target / 12.0, 0.0, 1.0)
	spring.rotation.x = pitch - 0.10 * fall_w
	# v0.7.0 high-speed driving sensation: FOV opens up to +10 deg from 50 km/h (full at 100 km/h)
	var drive_target := 0.0
	if driving != null:
		drive_target = clampf((driving.speed_kmh() - 50.0) / 50.0, 0.0, 1.0) * 10.0
	_drive_fov_cur = lerpf(_drive_fov_cur, drive_target, clampf(delta * 3.2, 0.0, 1.0))
	_fov_cur = lerpf(_fov_cur, BASE_FOV + _fall_fov_target + _drive_fov_cur, clampf(delta * 4.5, 0.0, 1.0))
	if absf(cam.fov - _fov_cur) > 0.01:
		cam.fov = _fov_cur

	# landing camera shake
	if cam_shake > 0.001:
		_shake_t += delta * 46.0
		cam_shake = maxf(0.0, cam_shake - delta * 1.9)
		cam.h_offset = sin(_shake_t) * cam_shake * 0.30
		cam.v_offset = sin(_shake_t * 1.37 + 1.0) * cam_shake * 0.26
	elif cam.h_offset != 0.0 or cam.v_offset != 0.0:
		cam.h_offset = 0.0
		cam.v_offset = 0.0
		cam_shake = 0.0


func shake_camera(amount: float) -> void:
	cam_shake = maxf(cam_shake, amount)


func set_indoor(v: bool) -> void:
	# v0.8.0 — called by main when the player walks into / out of an enterable interior
	indoor = v
	if not v:
		# never leave a weird clipped pitch behind when stepping back outside
		pitch = clampf(pitch, -1.15, 0.55)


func _physics_process(delta: float) -> void:
	fire_cd = maxf(0.0, fire_cd - delta)
	fire_aim_t = maxf(0.0, fire_aim_t - delta)
	in_vehicle_cooldown = maxf(0.0, in_vehicle_cooldown - delta)

	if dead:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			_respawn()
		return

	var hud = main.hud if main != null else null
	# enter / exit vehicle, helicopter, elevators — dispatched by main
	var want_interact: bool = Input.is_action_just_pressed("interact")
	if hud != null and hud.consume_interact():
		want_interact = true
	if want_interact and in_vehicle_cooldown <= 0.0 and main != null and enter_pending == null and not exit_pending:
		main.handle_interact(self)

	if piloting != null:
		global_position = piloting.global_position
		velocity = Vector3.ZERO
		return

	if driving != null:
		global_position = driving.global_position
		return

	# --- Input direction relative to camera ---
	var ix := 0.0
	var iz := 0.0
	if Input.is_action_pressed("move_forward"):
		iz += 1.0
	if Input.is_action_pressed("move_back"):
		iz -= 1.0
	if Input.is_action_pressed("move_right"):
		ix += 1.0
	if Input.is_action_pressed("move_left"):
		ix -= 1.0
	if hud != null:
		ix += hud.move_vec.x
		iz += hud.move_vec.y
	var vin := Vector2(ix, iz)
	if vin.length() > 1.0:
		vin = vin.normalized()
	if vin.length() < 0.01:
		vin = Vector2.ZERO
	var cam_fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var cam_right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var dir := cam_right * vin.x + cam_fwd * vin.y
	if dir.length() > 1.0:
		dir = dir.normalized()

	# --- Aim / sprint ---
	var want_aim := mouse_aim or Input.is_action_pressed("aim")
	if hud != null and hud.btn_aim_held:
		want_aim = true
	aiming = want_aim or fire_aim_t > 0.0
	rig.aim_target = aiming
	sprinting = Input.is_action_pressed("sprint") or (hud != null and hud.sprint_held)
	if aiming:
		sprinting = false

	# --- Body facing ---
	if aiming:
		rotation.y = lerp_angle(rotation.y, yaw, clampf(delta * 15.0, 0.0, 1.0))
	elif dir.length() > 0.1:
		var ty := atan2(-dir.x, -dir.z)
		rotation.y = lerp_angle(rotation.y, ty, clampf(delta * 12.0, 0.0, 1.0))

	# --- Velocity ---
	var target_speed := RUN_SPEED if sprinting else WALK_SPEED
	if aiming:
		target_speed = minf(target_speed, 3.4)
	var hv := Vector3(dir.x, 0.0, dir.z) * target_speed
	var acc := 30.0 if is_on_floor() else 9.0
	velocity.x = move_toward(velocity.x, hv.x, acc * delta)
	velocity.z = move_toward(velocity.z, hv.z, acc * delta)
	if vin == Vector2.ZERO and is_on_floor():
		# hard-stop any micro-residual so the character stands truly still (no creeping legs)
		if absf(velocity.x) < 0.06:
			velocity.x = 0.0
		if absf(velocity.z) < 0.06:
			velocity.z = 0.0

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		if velocity.y < 0.0:
			velocity.y = -0.5
		var want_jump: bool = Input.is_action_just_pressed("jump")
		if hud != null and hud.consume_jump():
			want_jump = true
		if want_jump:
			velocity.y = 7.8

	# --- Curb / sidewalk step-up ---
	if is_on_floor() and Vector2(dir.x, dir.z).length() > 0.1:
		_try_step(Vector3(dir.x, 0.0, dir.z).normalized())
	_was_airborne = not is_on_floor()
	_prev_vy = velocity.y
	move_and_slide()
	if _was_airborne and is_on_floor():
		_on_landed(absf(_prev_vy))

	# --- On-foot collision with traffic cars: gentle push out instead of ghosting through ---
	if main != null:
		for tc in main.traffic:
			if not is_instance_valid(tc):
				continue
			var dd: Vector3 = global_position - tc.global_position
			dd.y = 0.0
			if dd.length() > 5.0:
				continue
			var tf: Vector3 = tc.global_transform.basis.z
			var tr: Vector3 = tc.global_transform.basis.x
			var df: float = dd.dot(tf)
			var dr: float = dd.dot(tr)
			if absf(df) < tc.length * 0.5 + 0.45 and absf(dr) < tc.width * 0.5 + 0.38:
				var push_side: float = signf(dr) if absf(dr) > 0.01 else 1.0
				var out_d: float = tc.width * 0.5 + 0.42 - absf(dr)
				global_position += tr * push_side * maxf(out_d, 0.05)
				velocity += tr * push_side * 2.5

	# --- Falling feel (high above ground, dropping fast) ---
	var falling := (not is_on_floor()) and velocity.y < -9.0 and global_position.y > 5.0
	_falling_fast = falling
	if falling:
		_fall_fov_target = clampf((-velocity.y - 9.0) * 0.55, 0.0, 12.0)
	else:
		_fall_fov_target = 0.0
	if wind_streaks != null:
		wind_streaks.visible = falling
		wind_streaks.emitting = falling

	# --- Animation ---
	var hs := Vector2(velocity.x, velocity.z).length()
	if hs < 0.08:
		hs = 0.0
	rig.update_locomotion(hs, sprinting and hs > 5.0)

	# --- v0.4.0 footstep sound (walk / run cadence) ---
	if hs > 0.6 and is_on_floor():
		_step_t -= delta
		if _step_t <= 0.0:
			var running: bool = sprinting and hs > 5.0
			_step_t = 0.30 if running else 0.46
			if main != null and main.sound != null:
				main.sound.play_footstep(running)
	else:
		_step_t = 0.0

	# --- Fire ---
	var want_fire: bool = Input.is_action_pressed("fire") or (hud != null and bool(hud.btn_fire))
	# v0.3.1 unified touch attack button: queued single shot (tap, or release after aiming)
	if hud != null and fire_cd <= 0.0 and not aiming_disabled() and hud.consume_fire():
		want_fire = true
	if want_fire and fire_cd <= 0.0 and not aiming_disabled():
		_fire()

	# v0.3: keep the walking player on the beach (no walking on the ocean) — the pier is walkable
	if driving == null and piloting == null and global_position.y < 2.0 and global_position.z > SHORE_BLOCK_Z and absf(global_position.x) > 5.2:
		global_position.z = SHORE_BLOCK_Z
		if velocity.z > 0.0:
			velocity.z = 0.0

	# safety bounds / fell off world
	if global_position.y < -6.0 or absf(global_position.x) > SAFETY_BOUND or absf(global_position.z) > SAFETY_BOUND:
		global_position = spawn_pos
		velocity = Vector3.ZERO


func aiming_disabled() -> bool:
	return piloting != null


func _on_landed(impact_speed: float) -> void:
	_land_count += 1
	if impact_speed > 7.0:
		# camera shake + dust puff scaled with impact speed
		var strength: float = clampf((impact_speed - 6.0) / 26.0, 0.18, 1.0)
		shake_camera(maxf(0.35, strength * 1.1))
		if landing_dust != null:
			landing_dust.global_position = global_position + Vector3(0.0, 0.12, 0.0)
			landing_dust.visible = true
			landing_dust.restart()
			landing_dust.emitting = true
	if impact_speed > 15.0:
		# cushioned fall damage: hurts and shakes the screen, but a fall from full health leaves at least 1 HP
		var dmg: float = (impact_speed - 15.0) * 3.0
		var new_hp: float = maxf(hp - dmg, 1.0)
		if new_hp < hp:
			hp = new_hp
			if main != null and main.hud != null:
				main.hud.set_health(hp, max_hp)
				main.hud.flash_damage()
			if main != null and hp <= 12.0:
				main.hud.show_toast("쿠션 착지! HP %d" % int(round(hp)), 1.8)


func _try_step(dir: Vector3) -> void:
	var fwd := dir * 0.42
	if not test_move(global_transform, fwd):
		return    # nothing blocking at foot level
	if test_move(global_transform, Vector3.UP * STEP_HEIGHT):
		return    # no headroom
	var t_up := global_transform.translated(Vector3.UP * STEP_HEIGHT)
	if test_move(t_up, fwd):
		return    # still blocked after stepping up
	var t_fwd := t_up.translated(fwd)
	var col := KinematicCollision3D.new()
	if not test_move(t_fwd, Vector3.DOWN * (STEP_HEIGHT + 0.12), col):
		return
	var n: Vector3 = col.get_normal()
	if n.y < 0.6:
		return
	var travel: Vector3 = col.get_travel()
	var new_y: float = global_transform.origin.y + STEP_HEIGHT + travel.y
	if new_y > global_transform.origin.y + 0.02 and new_y < global_transform.origin.y + STEP_HEIGHT + 0.05:
		global_position.y = new_y
		global_position += dir * 0.10


func _fire() -> void:
	# v0.6.0 proper third-person shooting:
	#  1) camera-centre raycast (120 m) → what the crosshair points at = target_point
	#  2) body snaps to face target_point (never fires sideways/backwards)
	#  3) muzzle → target_point ballistic raycast (walls block; never shoots through cover)
	#  4) tracer from the muzzle to the impact point
	fire_cd = 0.17
	fire_aim_t = 0.55
	shots_fired += 1
	if main != null and main.sound != null:
		main.sound.play_gunshot()
	rig.fire()
	var space := get_world_3d().direct_space_state
	var cam_origin: Vector3 = cam.global_position
	var cam_dir: Vector3 = -cam.global_transform.basis.z
	var cam_q := PhysicsRayQueryParameters3D.create(cam_origin, cam_origin + cam_dir * 120.0, LAYER_WORLD | LAYER_POLICE | LAYER_CITIZEN, [get_rid()])
	var cam_hit: Dictionary = space.intersect_ray(cam_q)
	var target_point: Vector3 = (cam_hit["position"] as Vector3) if not cam_hit.is_empty() else (cam_origin + cam_dir * 120.0)
	last_shot_target = target_point
	# --- 2) face the target (horizontal) ---
	var flat: Vector3 = target_point - global_position
	flat.y = 0.0
	if flat.length() > 0.25:
		var face_yaw: float = atan2(-flat.x, -flat.z)
		rotation.y = face_yaw
		if not aiming:
			yaw = face_yaw
	# --- 3) muzzle → target ballistic ray ---
	var muzzle: Vector3 = rig.muzzle_world()
	# when the camera-centre target is very close to the shoulder line, aim slightly past it
	var aim_dir: Vector3 = (target_point - muzzle)
	if aim_dir.length() < 0.3:
		aim_dir = cam_dir
	aim_dir = aim_dir.normalized()
	last_shot_dir = aim_dir
	var far: Vector3 = muzzle + aim_dir * 130.0
	var q := PhysicsRayQueryParameters3D.create(muzzle, far, LAYER_WORLD | LAYER_POLICE | LAYER_CITIZEN, [get_rid()])
	var hit: Dictionary = space.intersect_ray(q)
	var end: Vector3 = far
	last_shot_collider = ""
	if not hit.is_empty():
		end = hit["position"]
		var col = hit["collider"]
		if col != null:
			last_shot_collider = String(col.name)
			if col.has_method("take_damage"):
				col.take_damage(34.0, end, self)
				hits_landed += 1
				if main != null and main.hud != null and main.hud.has_method("show_hitmarker"):
					main.hud.show_hitmarker(false)
			elif col.has_meta("pedestrian"):
				var ped = col.get_meta("pedestrian")
				if ped != null and is_instance_valid(ped) and ped.has_method("take_damage"):
					ped.take_damage(34.0, end, self)
					hits_landed += 1
					if main != null:
						main.add_wanted(1)
						if main.hud != null and main.hud.has_method("show_hitmarker"):
							main.hud.show_hitmarker(true)
		if main != null:
			main.spawn_tracer(muzzle, end, Color(1.0, 0.85, 0.5))


func _enter_vehicle(veh) -> void:
	# v0.6.0 — driver door swings open → character hops in → door slams shut
	if veh == null or driving != null or piloting != null or enter_pending != null:
		return
	_enter_seq += 1
	var seq: int = _enter_seq
	enter_pending = veh
	var has_door: bool = veh.has_method("has_driver_door") and veh.has_driver_door()
	if has_door:
		veh.open_driver_door()
		if main != null and main.sound != null:
			main.sound.play_door_open()
		await get_tree().create_timer(veh.DOOR_OPEN_SEC * 0.85).timeout
		if seq != _enter_seq or enter_pending != veh or not is_instance_valid(veh) or dead or driving != null:
			if enter_pending == veh:
				enter_pending = null
			return
	enter_pending = null
	_enter_vehicle_commit(veh)
	if has_door:
		veh.close_driver_door()
		if main != null and main.sound != null:
			main.sound.play_door_close()


func _enter_vehicle_commit(veh) -> void:
	driving = veh
	_step_t = 0.0
	veh.set_driver(self)
	rig.visible = false
	rig.aim_target = false
	rig.aim_weight = 0.0
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	yaw = veh.rotation.y + PI
	pitch = -0.18
	in_vehicle_cooldown = 0.45
	if main != null:
		main.on_player_entered_vehicle(veh)


func _exit_vehicle(instant: bool = false) -> void:
	# v0.6.0 — door opens → character steps out → door shuts (instant=true for teleports / death)
	var veh = driving
	if veh == null or exit_pending:
		return
	if instant or dead or not (veh.has_method("has_driver_door") and veh.has_driver_door()):
		_exit_vehicle_commit(veh)
		return
	_exit_seq += 1
	var seq: int = _exit_seq
	exit_pending = true
	veh.open_driver_door()
	if main != null and main.sound != null:
		main.sound.play_door_open()
	await get_tree().create_timer(veh.DOOR_OPEN_SEC * 0.85).timeout
	exit_pending = false
	if seq != _exit_seq or driving != veh or not is_instance_valid(veh):
		return
	_exit_vehicle_commit(veh)
	veh.close_driver_door()
	if main != null and main.sound != null:
		main.sound.play_door_close()


func _exit_vehicle_commit(veh) -> void:
	var exit_pos: Vector3 = veh.get_exit_position()
	driving = null
	veh.clear_driver()
	global_position = exit_pos
	rotation.y = veh.rotation.y + PI
	velocity = Vector3.ZERO
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD
	rig.visible = true
	yaw = veh.rotation.y + PI
	pitch = -0.22
	in_vehicle_cooldown = 0.45
	if main != null:
		main.on_player_exited_vehicle(veh)


func _enter_helicopter(heli) -> void:
	if heli == null or piloting != null or driving != null or enter_pending != null:
		return
	_heli_seq += 1
	var seq: int = _heli_seq
	enter_pending = heli
	var has_door: bool = heli.has_method("has_driver_door") and heli.has_driver_door()
	if has_door:
		heli.open_driver_door()
		if main != null and main.sound != null:
			main.sound.play_door_open()
		await get_tree().create_timer(0.26).timeout
		if seq != _heli_seq or enter_pending != heli or not is_instance_valid(heli) or dead or piloting != null:
			if enter_pending == heli:
				enter_pending = null
			return
	enter_pending = null
	_enter_helicopter_commit(heli)
	if has_door:
		heli.close_driver_door()
		if main != null and main.sound != null:
			main.sound.play_door_close()


func _enter_helicopter_commit(heli) -> void:
	piloting = heli
	rig.visible = false
	rig.aim_target = false
	rig.aim_weight = 0.0
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	mouse_aim = false
	in_vehicle_cooldown = 0.45
	if cam != null:
		cam.clear_current()
	heli.set_pilot(self)
	if main != null:
		main.on_player_entered_helicopter(heli)


func _exit_helicopter(heli, instant: bool = false) -> void:
	if heli == null or not piloting:
		return
	if not instant:
		_heli_seq += 1
		var seq: int = _heli_seq
		var has_door: bool = heli.has_method("has_driver_door") and heli.has_driver_door()
		if has_door:
			heli.open_driver_door()
			if main != null and main.sound != null:
				main.sound.play_door_open()
			await get_tree().create_timer(0.26).timeout
			if seq != _heli_seq or piloting != heli or not is_instance_valid(heli):
				return
		_exit_helicopter_commit(heli)
		if has_door:
			heli.close_driver_door()
			if main != null and main.sound != null:
				main.sound.play_door_close()
		return
	_exit_helicopter_commit(heli)


func _exit_helicopter_commit(heli) -> void:
	var exit_pos: Vector3 = heli.get_exit_position()
	piloting = null
	heli.clear_pilot()
	global_position = exit_pos
	rotation.y = heli.yaw + PI
	velocity = Vector3.ZERO
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD
	rig.visible = true
	yaw = heli.yaw + PI
	pitch = -0.22
	in_vehicle_cooldown = 0.5
	if cam != null:
		cam.make_current()
	if main != null:
		main.on_player_exited_helicopter(heli)


func on_heli_crashed(crash_pos: Vector3, respawn_pt: Vector3) -> void:
	piloting = null
	dead = true
	respawn_timer = 3.0
	hp = 0.0
	respawn_override = respawn_pt
	rig.visible = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	global_position = crash_pos
	if cam_pivot != null:
		cam_pivot.global_position = global_position + Vector3(0.0, 1.55, 0.0)
	if cam != null:
		cam.make_current()
	if main != null:
		if main.hud != null:
			main.hud.set_health(0.0, max_hp)
			main.hud.show_toast("헬기 폭발! 잠시 후 부활", 2.4)
		main.on_player_died()


func get_vehicle_input() -> Dictionary:
	# Steering semantics: joystick/A LEFT -> steer +1 -> heading increases -> car turns LEFT
	# (model forward is +Z, positive yaw rotates +Z toward +X which is the driver's left).
	var throttle := 0.0
	var steer_in := 0.0
	var handbrake := false
	if Input.is_action_pressed("move_forward"):
		throttle += 1.0
	if Input.is_action_pressed("move_back"):
		throttle -= 1.0
	if Input.is_action_pressed("move_left"):
		steer_in += 1.0
	if Input.is_action_pressed("move_right"):
		steer_in -= 1.0
	if main != null and main.hud != null:
		throttle += main.hud.move_vec.y
		steer_in += -main.hud.move_vec.x
		# v1.0.0 touch driving: steering wheel (-1 LEFT .. +1 RIGHT -> steer +1 LEFT) + gas/brake pedals
		if main.hud.drive_mode:
			throttle += main.hud.drive_throttle
			steer_in += -main.hud.drive_steer
		if main.hud.consume_handbrake():
			handbrake = true
	if Input.is_action_pressed("jump"):
		handbrake = true
	return {"throttle": clampf(throttle, -1.0, 1.0), "steer": clampf(steer_in, -1.0, 1.0), "handbrake": handbrake}


func take_damage(amount: float, _from_pos: Vector3 = Vector3.ZERO, _from = null) -> void:
	if dead or piloting != null:
		return
	var dmg := amount
	if driving != null:
		dmg *= 0.55
	hp -= dmg
	if main != null and main.hud != null:
		main.hud.set_health(hp, max_hp)
		main.hud.flash_damage()
	if hp <= 0.0:
		_die()


func _die() -> void:
	dead = true
	respawn_timer = 1.8
	hp = 0.0
	_enter_seq += 1
	_heli_seq += 1
	enter_pending = null
	exit_pending = false
	if driving != null:
		_exit_vehicle(true)
	rig.visible = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	if main != null:
		main.on_player_died()


func _respawn() -> void:
	dead = false
	hp = max_hp
	if respawn_override != null:
		global_position = respawn_override
		rotation.y = 0.0
		yaw = 0.0
		respawn_override = null
	else:
		global_position = spawn_pos
		rotation.y = spawn_yaw
		yaw = spawn_yaw
	velocity = Vector3.ZERO
	pitch = -0.22
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD
	rig.visible = true
	if cam != null:
		cam.make_current()
	if main != null and main.hud != null:
		main.hud.set_health(hp, max_hp)


func revive_full() -> void:
	dead = false
	hp = max_hp
	_enter_seq += 1
	_heli_seq += 1
	enter_pending = null
	exit_pending = false
	if piloting != null:
		return
	if driving != null:
		_exit_vehicle(true)
	global_position = spawn_pos
	velocity = Vector3.ZERO
	rotation.y = spawn_yaw
	yaw = spawn_yaw
	pitch = -0.22
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD
	rig.visible = true
	_fall_fov_target = 0.0
	_drive_fov_cur = 0.0
	if cam != null:
		cam.make_current()
		cam.fov = BASE_FOV
	_fov_cur = BASE_FOV
	if main != null and main.hud != null:
		main.hud.set_health(hp, max_hp)
