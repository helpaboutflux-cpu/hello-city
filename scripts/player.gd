extends CharacterBody3D
# Third-person player: WASD/virtual stick movement, jump, orbit camera, arm-raised aiming +
# recoil shooting with raycast hits, enter/exit vehicles.

const RigScript = preload("res://scripts/rig_character.gd")
const LAYER_WORLD := 1
const LAYER_POLICE := 4
const LAYER_PLAYER := 8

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
var sprinting: bool = false

var hp: float = 100.0
var max_hp: float = 100.0
var dead: bool = false
var respawn_timer: float = 0.0
var fire_cd: float = 0.0
var fire_aim_t: float = 0.0
var look_timer: float = 0.0
var shots_fired: int = 0
var hits_landed: int = 0
var spawn_pos: Vector3 = Vector3(-8.0, 0.4, 23.5)
var spawn_yaw: float = PI
var in_vehicle_cooldown: float = 0.0

const WALK_SPEED := 4.2
const RUN_SPEED := 7.6
const GRAVITY := 22.0
const STEP_HEIGHT := 0.36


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
	cam.fov = 68.0
	cam.near = 0.08
	cam.far = 700.0
	spring.add_child(cam)
	cam.make_current()

	spawn_pos = global_position
	spawn_yaw = rotation.y
	yaw = spawn_yaw
	cam_pivot.global_position = global_position + Vector3(0.0, 1.55, 0.0)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_add_look((event as InputEventMouseMotion).relative * 0.0024)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			mouse_aim = mb.pressed


func _add_look(d: Vector2) -> void:
	yaw -= d.x
	pitch = clampf(pitch - d.y, -1.05, 0.30)
	look_timer = 0.5


func _process(delta: float) -> void:
	if main == null or cam_pivot == null:
		return
	# touch look from HUD
	if main.hud != null:
		var ld: Vector2 = main.hud.look_delta
		if ld != Vector2.ZERO:
			main.hud.look_delta = Vector2.ZERO
			_add_look(ld * 0.0052)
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
	spring.rotation.x = pitch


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
	# enter / exit vehicle
	var want_interact: bool = Input.is_action_just_pressed("interact")
	if hud != null and hud.consume_interact():
		want_interact = true
	if want_interact and in_vehicle_cooldown <= 0.0:
		_toggle_vehicle()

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
	move_and_slide()

	# --- Animation ---
	var hs := Vector2(velocity.x, velocity.z).length()
	rig.update_locomotion(hs, sprinting and hs > 5.0)

	# --- Fire ---
	var want_fire: bool = Input.is_action_pressed("fire") or (hud != null and bool(hud.btn_fire))
	if want_fire and fire_cd <= 0.0:
		_fire()

	# safety bounds / fell off world
	if global_position.y < -6.0 or absf(global_position.x) > 320.0 or absf(global_position.z) > 320.0:
		global_position = spawn_pos
		velocity = Vector3.ZERO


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
	fire_cd = 0.17
	fire_aim_t = 0.55
	shots_fired += 1
	rig.fire()
	var dir: Vector3
	if aiming:
		dir = -cam.global_transform.basis.z
	else:
		dir = -global_transform.basis.z
		dir = (dir + Vector3(0.0, 0.015, 0.0)).normalized()
	var origin: Vector3 = global_position + Vector3(0.0, 1.42, 0.0) + dir * 0.4
	var to: Vector3 = origin + dir * 95.0
	var q := PhysicsRayQueryParameters3D.create(origin, to, LAYER_WORLD | LAYER_POLICE, [get_rid()])
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(q)
	var end := to
	if not hit.is_empty():
		end = hit["position"]
		var col = hit["collider"]
		if col != null:
			if col.has_method("take_damage"):
				col.take_damage(34.0, end, self)
				hits_landed += 1
			if col.is_in_group("police"):
				main.add_wanted(1)
	if main != null:
		main.spawn_tracer(rig.muzzle_world(), end, Color(1.0, 0.85, 0.5))


func _toggle_vehicle() -> void:
	if driving != null:
		_exit_vehicle()
	else:
		var veh = main.get_nearest_vehicle(global_position, 3.6)
		if veh != null:
			_enter_vehicle(veh)


func _enter_vehicle(veh) -> void:
	driving = veh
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


func _exit_vehicle() -> void:
	var veh = driving
	if veh == null:
		return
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


func get_vehicle_input() -> Dictionary:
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
		if main.hud.consume_handbrake():
			handbrake = true
	if Input.is_action_pressed("jump"):
		handbrake = true
	return {"throttle": clampf(throttle, -1.0, 1.0), "steer": clampf(steer_in, -1.0, 1.0), "handbrake": handbrake}


func take_damage(amount: float, _from_pos: Vector3 = Vector3.ZERO, _from = null) -> void:
	if dead:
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
	if driving != null:
		_exit_vehicle()
	rig.visible = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	if main != null:
		main.on_player_died()


func _respawn() -> void:
	dead = false
	hp = max_hp
	global_position = spawn_pos
	velocity = Vector3.ZERO
	rotation.y = spawn_yaw
	yaw = spawn_yaw
	pitch = -0.22
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD
	rig.visible = true
	if main != null and main.hud != null:
		main.hud.set_health(hp, max_hp)


func revive_full() -> void:
	dead = false
	hp = max_hp
	global_position = spawn_pos
	velocity = Vector3.ZERO
	rotation.y = spawn_yaw
	yaw = spawn_yaw
	pitch = -0.22
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD
	rig.visible = true
	if main != null and main.hud != null:
		main.hud.set_health(hp, max_hp)
