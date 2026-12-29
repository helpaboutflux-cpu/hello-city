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
var head_mat: StandardMaterial3D
var tail_mat: StandardMaterial3D
var head_lenses: Array = []
var tail_lenses: Array = []
var night_level: float = 0.0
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
	if ab.size.z < 3.0 or ab.size.z > 16.0:
		s = 4.7 / ab.size.z
	if s != 1.0:
		inst.scale = Vector3(s, s, s)
	# Tire-contact lift: keeps the lowest tire rim cleanly ON TOP of the pavement (no clipping);
	# the Mint Police SUV sits noticeably low so it gets a slightly larger bump.
	var contact_lift := 0.02
	if model_path_in.contains("police_suv"):
		contact_lift = 0.05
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

	# Emissive head / tail lenses — day: off (0), sunset/night: on (main pushes night_factor each frame)
	head_mat = StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.82, 0.80, 0.72)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.92, 0.75)
	head_mat.emission_energy_multiplier = 0.0
	tail_mat = StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.34, 0.05, 0.04)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(0.95, 0.08, 0.05)
	tail_mat.emission_energy_multiplier = 0.06
	# v0.5.0 lens fix: small thin lamps tucked INSIDE the model AABB (outer edge at 0.36·width = 72 % of the
	# half-width, flush with the bumper plane z = ±length/2). The old 0.2·width boxes at 0.3·width stuck
	# out past the tapered bumpers / mirrors (real-device screenshots s02·s04·s06).
	for sx in [-1.0, 1.0]:
		var hl := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(width * 0.12, height * 0.055, 0.03)
		hl.mesh = hb
		hl.material_override = head_mat
		hl.position = Vector3(sx * width * 0.30, height * 0.36, length * 0.5 - 0.022)
		hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model_root.add_child(hl)
		head_lenses.append(hl)
		var tl := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(width * 0.12, height * 0.05, 0.03)
		tl.mesh = tb
		tl.material_override = tail_mat
		tl.position = Vector3(sx * width * 0.30, height * 0.42, -length * 0.5 + 0.022)
		tl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model_root.add_child(tl)
		tail_lenses.append(tl)

	# Police light bar (alternating red / blue emissive bars on the roof)
	if is_police:
		_build_lightbar()

	set_meta("model_path", model_path_in)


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
	return head_mat.emission_energy_multiplier if head_mat != null else 0.0


func tail_emission() -> float:
	return tail_mat.emission_energy_multiplier if tail_mat != null else 0.0


func set_light_night(level: float) -> void:
	level = clampf(level, 0.0, 1.0)
	if absf(level - night_level) < 0.001:
		return
	night_level = level
	_update_lamp_emission()


func _update_lamp_emission() -> void:
	if head_mat == null or tail_mat == null:
		return
	var on: float = clampf((night_level - 0.08) / 0.92, 0.0, 1.0)
	head_mat.emission_energy_multiplier = HEAD_BASE_ENERGY * on
	var te: float = 0.06 + TAIL_BASE_ENERGY * on
	if braking:
		te = maxf(te, BRAKE_TAIL_ENERGY)
	tail_mat.emission_energy_multiplier = te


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
