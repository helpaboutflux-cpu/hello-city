extends Node3D
# Sidewalk pedestrian walking a loop of waypoints (visual only, no physics).

const RigScript = preload("res://scripts/rig_character.gd")

var rig
var points: Array = []
var idx: int = 1
var speed: float = 1.35
var wait: float = 0.0
var _rng := RandomNumberGenerator.new()


func setup(model_path: String, route: Array, walk_speed: float = 1.35, seed_val: int = 1) -> void:
	points = route
	speed = walk_speed
	_rng.seed = seed_val
	rig = RigScript.new()
	add_child(rig)
	rig.setup(model_path, {})
	if points.size() > 0:
		global_position = points[0]
		idx = 1 % points.size()
		if points.size() > 1:
			var d: Vector3 = points[idx] - points[0]
			rig.rotation.y = atan2(d.x, d.z)
	rig.update_locomotion(speed, false)


func _process(delta: float) -> void:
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
	global_position += dir * speed * delta
	global_position.y = tp.y
	var ty := atan2(dir.x, dir.z)
	rig.rotation.y = lerp_angle(rig.rotation.y, ty, clampf(delta * 6.0, 0.0, 1.0))
	rig.update_locomotion(speed, false)
