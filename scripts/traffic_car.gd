extends Node3D
# Kinematic ambient traffic: a CC0 sports car cruising a straight lane and wrapping at the city edge.
# No physics — purely visual traffic flow.

var axis: String = "x"
var lane: float = 8.4
var direction: float = 1.0
var speed: float = 9.0
var limit_lo: float = -185.0
var limit_hi: float = 185.0
var wheels: Array = []
var wheel_spin: float = 0.0
var length: float = 4.6
var width: float = 2.2
var height: float = 1.2


func setup(model_path: String, p_axis: String, p_lane: float, p_dir: float, p_speed: float, start_t: float = 0.0) -> void:
	axis = p_axis
	lane = p_lane
	direction = p_dir
	speed = p_speed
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
		var x := lerpf(limit_lo, limit_hi, fmod(start_t + 1.0, 1.0))
		global_position = Vector3(x, 0.05, lane)
	else:
		rotation.y = 0.0 if direction > 0.0 else PI
		limit_lo = -128.0
		limit_hi = 128.0
		var z := lerpf(limit_lo, limit_hi, fmod(start_t + 1.0, 1.0))
		global_position = Vector3(lane, 0.05, z)


func _process(delta: float) -> void:
	if axis == "x":
		global_position.x += direction * speed * delta
		if direction > 0.0 and global_position.x > limit_hi:
			global_position.x = limit_lo
		elif direction < 0.0 and global_position.x < limit_lo:
			global_position.x = limit_hi
	else:
		global_position.z += direction * speed * delta
		if direction > 0.0 and global_position.z > limit_hi:
			global_position.z = limit_lo
		elif direction < 0.0 and global_position.z < limit_lo:
			global_position.z = limit_hi
	wheel_spin += (speed / 0.34) * delta
	for w in wheels:
		var wn: Node3D = w["node"]
		if is_instance_valid(wn):
			wn.quaternion = (w["base"] as Quaternion) * Quaternion(Vector3.RIGHT, wheel_spin)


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
