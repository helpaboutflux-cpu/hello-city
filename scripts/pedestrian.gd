extends Node3D
# Sidewalk pedestrian walking a loop of waypoints (visual only, no physics).
# v0.6.0: bullet hitbox (layer 16) + take_damage → flinch → fall down (85° rotation) → respawn ~13 s.

const RigScript = preload("res://scripts/rig_character.gd")
const LAYER_CITIZEN := 16

var rig
var points: Array = []
var idx: int = 1
var speed: float = 1.35
var wait: float = 0.0
var _rng := RandomNumberGenerator.new()

var hp: float = 40.0
var max_hp: float = 40.0
var down: bool = false
var down_count: int = 0
var down_timer: float = 0.0
var hit_count: int = 0
var hit_body: StaticBody3D
var flinch_t: float = 0.0
var _home: Vector3 = Vector3.ZERO
var _home_yaw: float = 0.0
var _respawn_sec: float = 13.0
# v0.7.0 — hit by a car: knocked back / slides away, counts car hits
var knock_vel: Vector3 = Vector3.ZERO
var hit_by_car_count: int = 0


func setup(model_path: String, route: Array, walk_speed: float = 1.35, seed_val: int = 1) -> void:
	points = route
	speed = walk_speed
	_rng.seed = seed_val
	rig = RigScript.new()
	add_child(rig)
	rig.setup(model_path, {})
	if points.size() > 0:
		global_position = points[0]
		_home = points[0]
		idx = 1 % points.size()
		if points.size() > 1:
			var d: Vector3 = points[idx] - points[0]
			rig.rotation.y = atan2(d.x, d.z)
			_home_yaw = rig.rotation.y
	rig.update_locomotion(speed, false)
	# bullet hitbox (StaticBody3D layer 16) — the player's ray fills in through its meta
	hit_body = StaticBody3D.new()
	hit_body.name = "HitBody"
	hit_body.collision_layer = LAYER_CITIZEN
	hit_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0.0, 0.9, 0.0)
	hit_body.add_child(cs)
	hit_body.set_meta("pedestrian", self)
	add_child(hit_body)
	add_to_group("citizen")


func take_damage(amount: float, pos: Vector3 = Vector3.ZERO, _from = null) -> void:
	if down:
		return
	hp -= amount
	hit_count += 1
	# short backward flinch away from the shooter
	var away: Vector3 = global_position - pos
	away.y = 0.0
	if away.length() < 0.01:
		away = Vector3(0.0, 0.0, 1.0)
	away = away.normalized()
	flinch_t = 0.26
	if hp <= 0.0:
		_go_down(away)


func _go_down(away: Vector3) -> void:
	down = true
	down_count += 1
	knock_vel = Vector3.ZERO
	hp = 0.0
	down_timer = _respawn_sec
	flinch_t = 0.0
	if hit_body != null:
		hit_body.collision_layer = 0
	rig.aim_target = false
	rig.rotation_order = EULER_ORDER_YXZ
	# fall away from the hit: local +Z of the rig points where the model faces
	rig.rotation = Vector3(-PI * 0.47, atan2(away.x, away.z), 0.0)
	rig.position = Vector3(0.0, 0.30, 0.0)
	rig.update_locomotion(0.0, false)


func _respawn() -> void:
	down = false
	hp = max_hp
	flinch_t = 0.0
	knock_vel = Vector3.ZERO
	rig.rotation = Vector3(0.0, _home_yaw, 0.0)
	rig.position = Vector3.ZERO
	if hit_body != null:
		hit_body.collision_layer = LAYER_CITIZEN
	global_position = _home
	idx = 1 % maxi(points.size(), 1)
	wait = 0.4


func is_fallen() -> bool:
	# body lying flat? (rig tilt > 70°)
	return down and absf(rig.rotation.x) > deg_to_rad(70.0)


func _process(delta: float) -> void:
	if down:
		down_timer -= delta
		# v0.7.0: knocked-back body slides along the road, decelerating to rest
		if knock_vel.length() > 0.05:
			global_position += Vector3(knock_vel.x, 0.0, knock_vel.z) * delta
			knock_vel = knock_vel.move_toward(Vector3.ZERO, 16.0 * delta)
		if down_timer <= 0.0:
			_respawn()
		return
	if flinch_t > 0.0:
		flinch_t = maxf(0.0, flinch_t - delta)
		rig.rotation.x = -sin((flinch_t / 0.26) * PI) * 0.34
	if points.size() < 2:
		return
	if wait > 0.0:
		wait -= delta
		rig.update_locomotion(0.0, false)
		return
	var tp: Vector3 = points[idx]
	var d: Vector3 = tp - global_position
	d.y = 0.0
	if d.length() < 0.6:
		idx = (idx + 1) % points.size()
		if _rng.randf() < 0.3:
			wait = _rng.randf_range(1.2, 3.5)
		return
	var dir := d.normalized()
	var step_dt: float = delta
	global_position += dir * speed * step_dt
	global_position.y = tp.y
	var ty := atan2(dir.x, dir.z)
	rig.rotation.y = lerp_angle(rig.rotation.y, ty, clampf(delta * 6.0, 0.0, 1.0))
	rig.update_locomotion(speed, false)
