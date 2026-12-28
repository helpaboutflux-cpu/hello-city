extends CharacterBody3D
# Patrol / chase / combat police officer using the rigged tevy-based cop (navy uniform + cap).
# Aiming & shooting reuse RigCharacter's procedural arm raise + recoil.

const RigScript = preload("res://scripts/rig_character.gd")
const LAYER_WORLD := 1
const LAYER_PLAYER := 8
const LAYER_POLICE := 4

enum State { PATROL, CHASE, COMBAT, DOWN }

var main
var rig
var state: int = State.PATROL
var hp: float = 100.0
var patrol_points: Array = []
var patrol_idx: int = 0
var patrol_wait: float = 0.0
var fire_cd: float = 0.0
var down_timer: float = 0.0
var home_pos: Vector3 = Vector3.ZERO
var _los_t: float = 0.0
var _has_los: bool = false
var down_count: int = 0
var shots_fired: int = 0

const WALK_SPEED := 1.8
const RUN_SPEED := 5.4


func setup(main_node, points: Array) -> void:
	main = main_node
	patrol_points = points
	if points.size() > 0:
		home_pos = points[0]
	collision_layer = LAYER_POLICE
	collision_mask = LAYER_WORLD
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = 0.4
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.78
	shape.shape = cap
	shape.position = Vector3(0.0, 0.89, 0.0)
	add_child(shape)
	rig = RigScript.new()
	rig.name = "Rig"
	add_child(rig)
	rig.rotation.y = PI
	rig.setup("res://assets/models/characters/citizen_dog_walker.glb", {"cop": true, "has_gun": true})
	add_to_group("police")


func _physics_process(delta: float) -> void:
	if state == State.DOWN:
		down_timer -= delta
		if down_timer <= 0.0:
			_revive()
		return
	fire_cd = maxf(0.0, fire_cd - delta)
	var player = main.player if main != null else null
	var wanted: int = main.wanted if main != null else 0
	var to_player := Vector3.ZERO
	var dist := 9999.0
	if player != null and not player.dead:
		to_player = player.global_position - global_position
		dist = to_player.length()
	var engaged: bool = wanted > 0 and dist < 70.0

	if not is_on_floor():
		velocity.y -= 20.0 * delta
	else:
		velocity.y = -0.5

	match state:
		State.PATROL:
			if engaged and dist < 42.0:
				state = State.CHASE
			else:
				_patrol(delta)
		State.CHASE:
			if not engaged:
				state = State.PATROL
			elif dist < 16.0:
				state = State.COMBAT
			else:
				_move_toward_point(player.global_position, RUN_SPEED, delta)
				_face_dir(to_player, delta)
		State.COMBAT:
			if not engaged:
				state = State.PATROL
			elif dist > 25.0:
				state = State.CHASE
			else:
				velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
				_face_dir(to_player, delta)
				_los_t -= delta
				if _los_t <= 0.0:
					_los_t = 0.22
					_has_los = _check_los(player)
				if _has_los and fire_cd <= 0.0 and not player.dead:
					_shoot(player)

	rig.aim_target = (state == State.COMBAT)
	var hs := Vector2(velocity.x, velocity.z).length()
	rig.update_locomotion(hs, state == State.CHASE and hs > 3.0)
	move_and_slide()


func _patrol(delta: float) -> void:
	if patrol_points.size() == 0:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		return
	if patrol_wait > 0.0:
		patrol_wait -= delta
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		return
	var tp: Vector3 = patrol_points[patrol_idx]
	var d: Vector3 = tp - global_position
	d.y = 0.0
	if d.length() < 1.0:
		patrol_idx = (patrol_idx + 1) % patrol_points.size()
		patrol_wait = 2.2
	else:
		_move_toward_point(tp, WALK_SPEED, delta)
		_face_dir(d, delta)


func _move_toward_point(tp: Vector3, speed: float, delta: float) -> void:
	var d: Vector3 = tp - global_position
	d.y = 0.0
	var dir := Vector3.ZERO
	if d.length() > 0.05:
		dir = d.normalized()
	velocity.x = move_toward(velocity.x, dir.x * speed, 26.0 * delta)
	velocity.z = move_toward(velocity.z, dir.z * speed, 26.0 * delta)


func _face_dir(d: Vector3, delta: float) -> void:
	if d.length() < 0.01:
		return
	var ty := atan2(-d.x, -d.z)
	rotation.y = lerp_angle(rotation.y, ty, clampf(delta * 11.0, 0.0, 1.0))


func _check_los(player) -> bool:
	if player == null:
		return false
	var from: Vector3 = global_position + Vector3(0.0, 1.4, 0.0)
	var to: Vector3 = player.global_position + Vector3(0.0, 1.2, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, LAYER_WORLD, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty()


func _shoot(player) -> void:
	fire_cd = 0.85 + randf() * 0.35
	shots_fired += 1
	rig.fire()
	var from: Vector3 = rig.muzzle_world()
	var target: Vector3 = player.global_position + Vector3(0.0, 1.15, 0.0)
	var dir := (target - from).normalized()
	dir = dir.rotated(Vector3.UP, randf_range(-0.055, 0.055)).rotated(Vector3.RIGHT, randf_range(-0.03, 0.03))
	var to := from + dir * 60.0
	var q := PhysicsRayQueryParameters3D.create(from, to, LAYER_WORLD | LAYER_PLAYER, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end := to
	if not hit.is_empty():
		end = hit["position"]
		var col = hit["collider"]
		if col != null and col.has_method("take_damage"):
			col.take_damage(randf_range(4.5, 7.5), end, self)
	if main != null:
		main.spawn_tracer(from, end, Color(0.78, 0.9, 1.0))


func take_damage(amount: float, _pos: Vector3 = Vector3.ZERO, _from = null) -> void:
	if state == State.DOWN:
		return
	hp -= amount
	if main != null:
		main.add_wanted(1)
	if hp <= 0.0:
		_go_down()
	elif state == State.PATROL:
		state = State.CHASE


func _go_down() -> void:
	state = State.DOWN
	down_timer = 9.0
	down_count += 1
	hp = 0.0
	collision_layer = 0
	rig.aim_target = false
	rig.aim_weight = 0.0
	velocity = Vector3.ZERO
	rig.rotation_order = EULER_ORDER_YXZ
	rig.rotation = Vector3(-PI * 0.48, PI, 0.0)
	rig.position = Vector3(0.0, 0.32, 0.0)


func _revive() -> void:
	state = State.PATROL
	hp = 100.0
	collision_layer = LAYER_POLICE
	rig.rotation = Vector3(0.0, PI, 0.0)
	rig.position = Vector3.ZERO
	global_position = home_pos + Vector3(0.4, 0.3, 0.4)
	velocity = Vector3.ZERO
	patrol_idx = 0
	patrol_wait = 0.5


func reset_to_home() -> void:
	state = State.PATROL
	hp = 100.0
	collision_layer = LAYER_POLICE
	rig.rotation = Vector3(0.0, PI, 0.0)
	rig.position = Vector3.ZERO
	global_position = home_pos + Vector3(0.4, 0.3, 0.4)
	velocity = Vector3.ZERO
	patrol_idx = 0
