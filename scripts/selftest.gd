extends Node
# Headless self-test (run with:  godot --headless --path . -- --selftest)
# Exercises grounding, walking, aim pose, shooting, driving, the overpass ramp, time toggle
# and the officer AI, printing PASS/FAIL per check.

const EmissiveGuard := preload("res://scripts/emissive_guard.gd")

var main
var _passed := 0
var _total := 0
var _t74_base_veh: int = -1
var _t74_base_off: int = -1


func _ready() -> void:
	call_deferred("_run")


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _tap_ui(btn, idx: int) -> void:
	# real ScreenTouch tap at the centre of a Control (same delivery path as a finger)
	if btn == null:
		return
	var c: Vector2 = btn.get_global_rect().get_center()
	var d := InputEventScreenTouch.new()
	d.index = idx
	d.pressed = true
	d.position = c
	get_viewport().push_input(d, true)
	await _wait(0.07)
	var u := InputEventScreenTouch.new()
	u.index = idx
	u.pressed = false
	u.position = c
	get_viewport().push_input(u, true)
	await _wait(0.10)


func _tap_point(c: Vector2, idx: int) -> void:
	# real ScreenTouch tap at an arbitrary viewport point (same delivery path as a finger)
	var d := InputEventScreenTouch.new()
	d.index = idx
	d.pressed = true
	d.position = c
	get_viewport().push_input(d, true)
	await _wait(0.07)
	var u := InputEventScreenTouch.new()
	u.index = idx
	u.pressed = false
	u.position = c
	get_viewport().push_input(u, true)
	await _wait(0.10)


func _emu_tap_ui(btn) -> void:
	# emulated-mouse tap (what Android generates from a real finger for standard Buttons)
	if btn == null:
		return
	var c: Vector2 = btn.get_global_rect().get_center()
	var mm := InputEventMouseMotion.new()
	mm.position = c
	mm.global_position = c
	mm.device = InputEvent.DEVICE_ID_EMULATION
	get_viewport().push_input(mm, true)
	var d := InputEventMouseButton.new()
	d.button_index = MOUSE_BUTTON_LEFT
	d.pressed = true
	d.button_mask = MOUSE_BUTTON_MASK_LEFT
	d.position = c
	d.global_position = c
	d.device = InputEvent.DEVICE_ID_EMULATION
	get_viewport().push_input(d, true)
	await _wait(0.07)
	var u := InputEventMouseButton.new()
	u.button_index = MOUSE_BUTTON_LEFT
	u.pressed = false
	u.position = c
	u.global_position = c
	u.device = InputEvent.DEVICE_ID_EMULATION
	get_viewport().push_input(u, true)
	await _wait(0.12)


func _glb_size(path: String) -> Vector3:
	# model bounding size in metres exactly like Vehicle / TrafficCar compute it (node transforms included)
	var scn: PackedScene = load(path)
	if scn == null:
		return Vector3.ZERO
	var inst: Node3D = scn.instantiate()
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
	var size: Vector3 = out.size
	inst.free()
	return size


func _check(ok: bool, label: String, detail: String = "") -> void:
	_total += 1
	if ok:
		_passed += 1
		print("[SELFTEST] PASS ", label, "  ", detail)
	else:
		print("[SELFTEST] FAIL ", label, "  ", detail)


func _mesh_tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		var arrays = m.surface_get_arrays(s)
		if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null:
			t += int((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
		elif arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] != null:
			t += int((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3)
	return t


func _srgb_ch(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 12.92 * x if x <= 0.0031308 else 1.055 * pow(x, 1.0 / 2.4) - 0.055


func _aces_ch(v: float) -> float:
	v = maxf(v, 0.0)
	return clampf((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), 0.0, 1.0)


func _sky_display(lin: Color, energy: float, exposure: float) -> Color:
	# linear HDR pixel -> ACES tonemap -> sRGB (same chain as the renderer for the background sky)
	var k: float = energy * exposure
	return Color(_srgb_ch(_aces_ch(lin.r * k)), _srgb_ch(_aces_ch(lin.g * k)), _srgb_ch(_aces_ch(lin.b * k)))


func _sky_stats(img: Image, energy: float, exposure: float) -> Dictionary:
	# tone-mapped statistics of the upper sky dome (v 0..0.5) sampled on a sparse grid
	var w: int = img.get_width()
	var h: int = img.get_height()
	var n := 0
	var white := 0
	var sum := Color(0, 0, 0)
	var top_sum := Color(0, 0, 0)
	var top_n := 0
	for yy in range(0, int(h * 0.5), 8):
		for xx in range(0, w, 16):
			var c: Color = img.get_pixel(xx, yy)
			var d: Color = _sky_display(c, energy, exposure)
			sum.r += d.r; sum.g += d.g; sum.b += d.b
			n += 1
			if minf(d.r, minf(d.g, d.b)) > 0.92:
				white += 1
			if yy < int(h * 0.3):
				top_sum.r += d.r; top_sum.g += d.g; top_sum.b += d.b
				top_n += 1
	var mean := Color(sum.r / float(maxi(n, 1)), sum.g / float(maxi(n, 1)), sum.b / float(maxi(n, 1)))
	var topm := Color(top_sum.r / float(maxi(top_n, 1)), top_sum.g / float(maxi(top_n, 1)), top_sum.b / float(maxi(top_n, 1)))
	var lum: float = mean.r * 0.2126 + mean.g * 0.7152 + mean.b * 0.0722
	var top_lum: float = topm.r * 0.2126 + topm.g * 0.7152 + topm.b * 0.0722
	return {"mean": mean, "top": topm, "lum": lum, "top_lum": top_lum, "white_frac": float(white) / float(maxi(n, 1)), "n": n}


func _run() -> void:
	await _wait(0.6)
	print("[SELFTEST] buildings=", main.world.building_count, " props=", main.world.prop_count, " vehicles=", main.vehicles.size(), " officers=", main.officers.size(), " peds=", main.pedestrians.size(), " traffic=", main.traffic.size(), " pillars=", main.world.pillar_positions.size(), " pillars_skipped=", main.world.pillar_skipped, " building_rects=", main.world.building_rects.size())
	if OS.get_cmdline_user_args().has("--only-v101"):
		# local shortcut: only the v1.0.1 checks (T81–T85)
		main.player.revive_full()
		main.chase.test_active = true
		await _run_v101()
		main.chase.test_active = false
		print("[SELFTEST] RESULT ", _passed, "/", _total)
		await _wait(0.1)
		get_tree().quit(0 if _passed == _total else 1)
		return
	if OS.get_cmdline_user_args().has("--only-new"):
		# local shortcut: run only the v0.8.0 + v0.9.0 + v1.0.x checks — CI always runs the full suite
		main.player.revive_full()
		await _run_v08()
		await _run_v09()
		await _run_v10()
		await _run_v101()
		print("[SELFTEST] RESULT ", _passed, "/", _total)
		await _wait(0.1)
		get_tree().quit(0 if _passed == _total else 1)
		return

	# T1 player grounded on the block
	await _wait(0.8)
	var py: float = main.player.global_position.y
	_check(main.player.is_on_floor() and py > -0.5 and py < 1.0, "T1 player_grounded", "y=%.2f on_floor=%s" % [py, str(main.player.is_on_floor())])

	# T2 walk forward
	var p0: Vector3 = main.player.global_position
	Input.action_press("move_forward")
	await _wait(1.5)
	Input.action_release("move_forward")
	var walked: float = p0.distance_to(main.player.global_position)
	_check(walked > 2.5, "T2 walk", "dist=%.2f" % walked)

	# T3 aim pose raises the right arm forward (skeleton space +Z)
	await _wait(0.2)
	var rig = main.player.rig
	var before_dir: Vector3 = (rig.bone_global(rig.b_fore_r).origin - rig.bone_global(rig.b_upper_r).origin).normalized()
	rig.aim_target = true
	main.player.mouse_aim = true
	await _wait(0.35)
	var after_dir: Vector3 = (rig.bone_global(rig.b_fore_r).origin - rig.bone_global(rig.b_upper_r).origin).normalized()
	_check(after_dir.z > 0.7 and before_dir.z < 0.5, "T3 aim_pose", "before=%s after=%s" % [str(before_dir), str(after_dir)])

	# T4 shoot an officer in front (aiming ray through camera centre)
	var off = main.officers[0]
	for o in main.officers:
		o.reset_to_home()
	var ppos: Vector3 = main.player.global_position
	var target_pos: Vector3 = ppos + Vector3(0.0, 0.0, 6.0)   # player faces +Z at spawn (rotation PI)
	off.global_position = target_pos + Vector3(0.0, 0.3, 0.0)
	off.velocity = Vector3.ZERO
	off.patrol_wait = 4.0
	off.state = 0
	main.wanted = 0
	main.heat = 0.0
	var dvec: Vector3 = off.global_position - main.player.global_position
	main.player.yaw = atan2(-dvec.x, -dvec.z)
	main.player.pitch = -0.02
	await _wait(0.35)   # let body rotate to yaw
	var hp0: float = off.hp
	var shots0: int = main.player.shots_fired
	main.player.fire_cd = 0.0
	Input.action_press("fire")
	await _wait(0.1)
	Input.action_release("fire")
	await _wait(0.2)
	_check(main.player.shots_fired > shots0 and off.hp < hp0, "T4 shoot_hits_officer", "shots %d->%d officer_hp %.1f->%.1f" % [shots0, main.player.shots_fired, hp0, off.hp])
	main.wanted = 0
	main.heat = 0.0
	main.player.mouse_aim = false
	Input.action_release("fire")

	# T5 enter a vehicle and drive
	var veh = main.vehicles[0]
	for o in main.officers:
		o.reset_to_home()
	main.player.global_position = veh.global_position + veh.global_transform.basis.x * 2.2 + Vector3(0.0, 0.4, 0.0)
	main.player.mouse_aim = false
	await _wait(0.2)
	main.player._enter_vehicle(veh)
	await _wait(0.6)   # v0.6.0: driver door opens (0.26 s) before the player is seated
	Input.action_press("move_forward")
	await _wait(2.2)
	var spd: float = veh.speed_kmh()
	Input.action_release("move_forward")
	_check(main.player.driving == veh and spd > 15.0, "T5 drive", "kmh=%.1f" % spd)
	main.player._exit_vehicle()
	await _wait(0.6)

	# T6 climb the curved overpass ramp: place car at ramp start heading +X
	# (v0.3: the expressway was extended — its ramp now starts at x = -340)
	main.player._enter_vehicle(veh)
	await _wait(0.6)
	veh.vel_fwd = 0.0
	veh.heading = PI * 0.5
	veh.rotation.y = veh.heading
	var zx: float = main.world._ov_z(-338.0)
	veh.global_position = Vector3(-338.0, 0.6, zx)
	veh.snap_to_ground()
	await _wait(0.1)
	var y0: float = veh.global_position.y
	Input.action_press("move_forward")
	await _wait(4.2)
	var y1: float = veh.global_position.y
	var x1: float = veh.global_position.x
	Input.action_release("move_forward")
	_check(y1 > 6.0 and y1 < 9.5, "T6 overpass_ramp", "y %.2f -> %.2f at x=%.1f" % [y0, y1, x1])
	main.player._exit_vehicle()
	await _wait(0.6)

	# T7 time-of-day toggle
	main.env_ctrl.select("night")
	await _wait(1.8)
	var sun_e: float = main.env_ctrl.sun.light_energy
	var night_lit := false
	for l in main.world.night_lights:
		if is_instance_valid(l) and l.visible:
			night_lit = true
			break
	_check(main.env_ctrl.current == "night" and sun_e < 0.6 and night_lit, "T7 night_toggle", "sun_energy=%.2f street_lights=%s" % [sun_e, str(night_lit)])
	main.env_ctrl.select("day")
	await _wait(1.6)

	# T8 officer AI: combat + shooting at the player
	main.player.revive_full()
	main.player.global_position = Vector3(-8.0, 0.5, 27.0)
	main.player.velocity = Vector3.ZERO
	var off2 = main.officers[1]
	off2.reset_to_home()
	off2.global_position = main.player.global_position + Vector3(8.0, 0.3, 0.0)
	off2.state = 1
	main.wanted = 1
	main.heat = 40.0
	main.hud.set_wanted(1)
	var php0: float = main.player.hp
	await _wait(3.4)
	var ok8: bool = off2.state == 2 and off2.shots_fired > 0
	_check(ok8, "T8 officer_combat", "state=%d shots=%d player_hp %.1f->%.1f" % [off2.state, off2.shots_fired, php0, main.player.hp])

	# T9 officer down + revive (disengage first so the player cannot die mid-check)
	main.wanted = 0
	main.heat = 0.0
	main.player.revive_full()
	main.player.global_position = Vector3(-8.0, 0.5, 27.0)
	main.player.velocity = Vector3.ZERO
	await _wait(0.1)
	off2.take_damage(200.0)
	await _wait(0.2)
	var st9: int = off2.state
	var dc9: int = off2.down_count
	var down_ok: bool = st9 == 3 and dc9 == 1
	off2.reset_to_home()
	_check(down_ok, "T9 officer_down", "state=%d down_count=%d" % [st9, dc9])

	# T10 static extra checks: pillar placement validity
	var bad_pillars := 0
	for pp in main.world.pillar_positions:
		for rr in main.world.road_rects:
			if rr.has_point(Vector2(pp.x, pp.z)):
				bad_pillars += 1
				break
		for br in main.world.building_rects:
			if br.has_point(Vector2(pp.x, pp.z)):
				bad_pillars += 1
				break
	_check(main.world.pillar_positions.size() >= 6 and bad_pillars == 0, "T10 pillars_clean", "pillars=%d bad=%d skipped=%d" % [main.world.pillar_positions.size(), bad_pillars, main.world.pillar_skipped])

	# T11 buildings must not overlap each other (rects are grown by 0.4 m clearance already)
	var overlaps := 0
	var ov_detail := ""
	for i in main.world.building_rects.size():
		for j in range(i + 1, main.world.building_rects.size()):
			var inter: Rect2 = main.world.building_rects[i].intersection(main.world.building_rects[j])
			if inter.size.x > 1.0 and inter.size.y > 1.0:
				overlaps += 1
				ov_detail += " [%s x %s]" % [str(main.world.building_rects[i].get_center()), str(main.world.building_rects[j].get_center())]
	_check(overlaps == 0, "T11 buildings_no_overlap", "overlaps=%d%s" % [overlaps, ov_detail])

	# T12 police cars parked neatly in the forecourt, spaced apart and clear of the station wall
	var ok12 := true
	var detail12 := ""
	var spots: Array = main.world.parked_police_spots
	for i in spots.size():
		var p: Vector2 = spots[i]["pos"]
		if p.y > 37.5 or p.y < 24.5:
			ok12 = false
			detail12 += " z_out"
		for i2 in range(i + 1, spots.size()):
			var p2: Vector2 = spots[i2]["pos"]
			if p.distance_to(p2) < 4.2:
				ok12 = false
				detail12 += " tight"
	_check(ok12 and spots.size() == 4, "T12 police_parking", "spots=%d%s" % [spots.size(), detail12])

	# ================= v0.2 tests =================

	# T13 trees (tevy plane tree + Grab3D date palm) with GPU wind shader, clear of roads/forecourt/ramps
	var w = main.world
	var wind_ok: bool = w.tree_wind_material_count >= 3
	for k in w._tree_mat_cache.keys():
		var tm = w._tree_mat_cache[k]
		if not (tm is ShaderMaterial) or (tm as ShaderMaterial).shader == null or not String((tm as ShaderMaterial).shader.resource_path).contains("tree_wind"):
			wind_ok = false
	var tree_mesh_wind := 0
	for mi_o in w.find_children("*", "MeshInstance3D", true, false):
		var mi_t: MeshInstance3D = mi_o
		if mi_t.mesh == null:
			continue
		for s in mi_t.mesh.get_surface_count():
			var om = mi_t.get_surface_override_material(s)
			if om is ShaderMaterial and (om as ShaderMaterial).shader != null and String((om as ShaderMaterial).shader.resource_path).contains("tree_wind"):
				tree_mesh_wind += 1
	var bad_trees := 0
	for tp in w.tree_positions:
		for rr in w.road_rects:
			if (rr as Rect2).grow(0.4).has_point(Vector2(tp.x, tp.z)):
				bad_trees += 1
				break
		if tp.x > -15.0 and tp.x < 15.0 and tp.z > 18.8 and tp.z < 64.0:
			bad_trees += 1
		if absf(tp.x) < 168.0 and absf(tp.z - w._ov_z(tp.x)) < 6.0:
			bad_trees += 1
	_check(w.tree_count >= 30 and w.palm_count >= 18 and w.plane_count >= 20 and wind_ok and tree_mesh_wind >= w.tree_count and bad_trees == 0, "T13 trees_wind_shader", "trees=%d palms=%d planes=%d mats=%d wind_surfaces=%d bad_spots=%d" % [w.tree_count, w.palm_count, w.plane_count, w.tree_wind_material_count, tree_mesh_wind, bad_trees])

	# T14 dense skyline (core blocks + distant MultiMesh ring)
	_check(w.building_count >= 200 and w.ring_building_count >= 55, "T14 dense_skyline", "buildings=%d ring=%d ring_tris=%d" % [w.building_count, w.ring_building_count, w.ring_triangles])

	# T15 police cars grounded: lowest model vertex sits on top of the pavement (not sunk)
	var grounded_ok := true
	var gdetail := ""
	for i in mini(4, main.vehicles.size()):
		var pv = main.vehicles[i]
		# v0.6.0: v0 was driven up the ramp in T5/T6 — its wheel meshes are mid-spin (off-centre wheel pivots
		# dip the rotated AABB slightly), so reset the spin to the rest pose before measuring ground clearance
		pv.wheel_spin = 0.0
		for w15 in pv.wheels:
			(w15["node"] as Node3D).quaternion = w15["base"]
		var spot: Dictionary = main.world.parked_police_spots[i]
		var sp2: Vector2 = spot["pos"]
		pv.global_position = Vector3(sp2.x, 0.3, sp2.y)
		pv.heading = deg_to_rad(float(spot["yaw_deg"]))
		pv.rotation = Vector3(0.0, pv.heading, 0.0)
		pv.vel_fwd = 0.0
		await _wait(0.1)
		pv.snap_to_ground()
		await _wait(0.05)
		var min_y := 1e9
		for mm in pv.find_children("*", "MeshInstance3D", true, false):
			var mi_v: MeshInstance3D = mm
			if mi_v.mesh == null:
				continue
			var wab: AABB = mi_v.global_transform * mi_v.get_aabb()
			min_y = minf(min_y, wab.position.y)
		var gap: float = min_y - pv.global_position.y
		gdetail += " v%d:%.3f" % [i, gap]
		if gap < 0.005 or gap > 0.08:
			grounded_ok = false
	_check(grounded_ok, "T15 police_cars_grounded", gdetail)

	# T16 steering sign: LEFT input turns LEFT (+heading), RIGHT input turns RIGHT (-heading)
	main.player.revive_full()
	await _wait(0.15)
	var sveh = main.vehicles[5]
	main.player._enter_vehicle(sveh)
	await _wait(0.6)
	sveh.vel_fwd = 0.0
	sveh.steer = 0.0
	sveh.heading = PI * 0.5
	sveh.rotation.y = sveh.heading
	sveh.global_position = Vector3(-58.0, 0.4, 75.0)
	sveh.snap_to_ground()
	await _wait(0.15)
	var h0: float = sveh.heading
	var z0: float = sveh.global_position.z
	Input.action_press("move_forward")
	Input.action_press("move_left")
	await _wait(0.8)
	Input.action_release("move_left")
	var h_left: float = sveh.heading
	var z_left: float = sveh.global_position.z
	Input.action_release("move_forward")
	sveh.vel_fwd = 0.0
	sveh.steer = 0.0
	sveh.heading = PI * 0.5
	sveh.rotation.y = sveh.heading
	sveh.global_position = Vector3(-58.0, 0.4, 75.0)
	sveh.snap_to_ground()
	await _wait(0.15)
	var z0b: float = sveh.global_position.z
	Input.action_press("move_forward")
	Input.action_press("move_right")
	await _wait(0.8)
	Input.action_release("move_right")
	Input.action_release("move_forward")
	var h_right: float = sveh.heading
	var z_right: float = sveh.global_position.z
	main.player._exit_vehicle()
	await _wait(0.6)
	_check(h_left > h0 + 0.08 and z_left < z0 - 0.25 and h_right < h0 - 0.08 and z_right > z0b + 0.25, "T16 steering_left_right", "left: heading %.2f->%.2f z %.1f->%.1f | right: heading ->%.2f z %.1f->%.1f" % [h0, h_left, z0, z_left, h_right, z0b, z_right])

	# T17 touch fixes: emulate_mouse_from_touch on, standard Button responds to emulated tap,
	# custom TouchButton ignores emulated mouse (single fire) + takes a real ScreenTouch through
	# viewport _input, joystick deadzone returns exact zero, drag up maps to +Y (forward)
	var emulate_on: bool = bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch"))
	var tap_ok := false
	var tb = main.hud.time_btns["night"]
	if tb != null:
		var c: Vector2 = (tb as Button).get_global_rect().get_center()
		var ev0 := InputEventMouseMotion.new()
		ev0.position = c
		ev0.global_position = c
		ev0.device = InputEvent.DEVICE_ID_EMULATION
		get_viewport().push_input(ev0, true)
		var ev1 := InputEventMouseButton.new()
		ev1.button_index = MOUSE_BUTTON_LEFT
		ev1.pressed = true
		ev1.button_mask = MOUSE_BUTTON_MASK_LEFT
		ev1.position = c
		ev1.global_position = c
		ev1.device = InputEvent.DEVICE_ID_EMULATION
		get_viewport().push_input(ev1, true)
		await _wait(0.08)
		var ev2 := InputEventMouseButton.new()
		ev2.button_index = MOUSE_BUTTON_LEFT
		ev2.pressed = false
		ev2.position = c
		ev2.global_position = c
		ev2.device = InputEvent.DEVICE_ID_EMULATION
		get_viewport().push_input(ev2, true)
		await _wait(0.25)
		tap_ok = main.env_ctrl.current == "night"
	var TB = load("res://scripts/touch_button.gd")
	var tbtn = TB.new()
	tbtn.label = "T"
	tbtn.hold = false
	tbtn.position = Vector2(4, 4)
	tbtn.size = Vector2(96, 96)
	add_child(tbtn)
	await _wait(0.05)
	var tap_count := [0]
	tbtn.tapped.connect(func(): tap_count[0] += 1)
	# emulated mouse from touch is ignored by the custom button (no double fire)
	var em := InputEventMouseButton.new()
	em.button_index = MOUSE_BUTTON_LEFT
	em.pressed = true
	em.position = Vector2(52, 52)
	em.device = InputEvent.DEVICE_ID_EMULATION
	get_viewport().push_input(em, true)
	var em2 := InputEventMouseButton.new()
	em2.button_index = MOUSE_BUTTON_LEFT
	em2.pressed = false
	em2.position = Vector2(52, 52)
	em2.device = InputEvent.DEVICE_ID_EMULATION
	get_viewport().push_input(em2, true)
	await _wait(0.04)
	var emu_ignored: bool = tap_count[0] == 0
	# a real finger ScreenTouch press + release fires exactly once
	var st_t := InputEventScreenTouch.new()
	st_t.index = 5
	st_t.pressed = true
	st_t.position = Vector2(52, 52)
	get_viewport().push_input(st_t, true)
	await _wait(0.04)
	var st_t2 := InputEventScreenTouch.new()
	st_t2.index = 5
	st_t2.pressed = false
	st_t2.position = Vector2(52, 52)
	get_viewport().push_input(st_t2, true)
	await _wait(0.04)
	var no_double: bool = tap_count[0] == 1
	tbtn.queue_free()
	await _wait(0.04)
	var TJ = load("res://scripts/touch_joystick.gd")
	var tjoy = TJ.new()
	tjoy.position = Vector2(4, 4)
	tjoy.size = Vector2(220, 220)
	add_child(tjoy)
	await _wait(0.05)
	var jst := InputEventScreenTouch.new()
	jst.index = 6
	jst.pressed = true
	jst.position = Vector2(114, 114)
	get_viewport().push_input(jst, true)
	var jd := InputEventScreenDrag.new()
	jd.index = 6
	jd.position = Vector2(120, 117)
	jd.relative = Vector2(6, 3)
	get_viewport().push_input(jd, true)
	var dead_zero: bool = tjoy.value == Vector2.ZERO
	jd.position = Vector2(174, 114)
	jd.relative = Vector2(54, -3)
	get_viewport().push_input(jd, true)
	var alive_nonzero: bool = tjoy.value.x > 0.3
	jd.position = Vector2(114, 54)
	jd.relative = Vector2(-60, -60)
	get_viewport().push_input(jd, true)
	var y_up_ok: bool = tjoy.value.y > 0.3 and absf(tjoy.value.x) < 0.05
	var jrel := InputEventScreenTouch.new()
	jrel.index = 6
	jrel.pressed = false
	jrel.position = Vector2(114, 54)
	get_viewport().push_input(jrel, true)
	var rel_zero: bool = tjoy.value == Vector2.ZERO
	tjoy.queue_free()
	await _wait(0.04)
	_check(emulate_on and tap_ok and emu_ignored and no_double and dead_zero and alive_nonzero and y_up_ok and rel_zero, "T17 touch_buttons_deadzone", "emulate_mouse=%s night_btn_tap=%s emu_ignored=%s screen_tap_once=%s deadzone_zero=%s drag_nonzero=%s drag_up_plus_y=%s release_zero=%s" % [str(emulate_on), str(tap_ok), str(emu_ignored), str(no_double), str(dead_zero), str(alive_nonzero), str(y_up_ok), str(rel_zero)])
	main.env_ctrl.select("day")
	await _wait(1.6)

	# T18 stand-still legs: no idle clip -> walk freezes & blends to neutral standing pose (no creeping legs)
	main.player.revive_full()
	Input.action_release("move_forward")
	await _wait(0.5)
	var prig = main.player.rig
	var foot0: Vector3 = prig.skel.get_bone_global_pose(prig.b_foot_l).origin + prig.skel.get_bone_global_pose(prig.b_foot_r).origin
	await _wait(0.6)
	var foot1: Vector3 = prig.skel.get_bone_global_pose(prig.b_foot_l).origin + prig.skel.get_bone_global_pose(prig.b_foot_r).origin
	var still_dist: float = foot0.distance_to(foot1)
	var was_standing: bool = prig.standing
	Input.action_press("move_forward")
	await _wait(0.45)
	var foot2: Vector3 = prig.skel.get_bone_global_pose(prig.b_foot_l).origin
	await _wait(0.15)
	var foot3: Vector3 = prig.skel.get_bone_global_pose(prig.b_foot_l).origin
	Input.action_release("move_forward")
	var walk_feet_move: float = foot2.distance_to(foot3)
	await _wait(0.5)
	_check(still_dist < 0.004 and was_standing and walk_feet_move > 0.02 and prig.has_stand_pose, "T18 idle_legs_stop", "stand_foot_drift=%.4f standing=%s walk_foot_move=%.3f has_stand=%s" % [still_dist, str(was_standing), walk_feet_move, str(prig.has_stand_pose)])

	# T19 rooftop elevator teleport: ground door -> rooftop deck -> back to ground
	main.player.revive_full()
	await _wait(0.2)
	var rf: Dictionary = main.world.roof_info
	var elev_ok := false
	var elev_detail := ""
	if not rf.is_empty():
		main.player.global_position = (rf["elevator_ground"] as Vector3) + Vector3(0.0, 0.2, 0.0)
		main.player.velocity = Vector3.ZERO
		main.player.in_vehicle_cooldown = 0.0
		await _wait(0.15)
		var it19 = main._find_interact()
		var prompt_up: bool = String(it19["kind"]) == "elev_up"
		main.handle_interact(main.player)
		await _wait(0.95)
		var py_roof: float = main.player.global_position.y
		var on_floor_roof: bool = main.player.is_on_floor()
		var er: Vector3 = rf["elevator_roof"]
		var near_roof: bool = Vector2(main.player.global_position.x - er.x, main.player.global_position.z - er.z).length() < 2.2
		main.player.in_vehicle_cooldown = 0.0
		await _wait(0.15)
		var it19b = main._find_interact()
		var prompt_down: bool = String(it19b["kind"]) == "elev_down"
		main.handle_interact(main.player)
		await _wait(0.95)
		var py_ground: float = main.player.global_position.y
		elev_ok = prompt_up and prompt_down and py_roof > 59.0 and on_floor_roof and near_roof and py_ground < 1.5
		elev_detail = "prompt_up=%s prompt_down=%s roof_y=%.2f on_floor=%s near_roof=%s ground_y=%.2f uses=%d" % [str(prompt_up), str(prompt_down), py_roof, str(on_floor_roof), str(near_roof), py_ground, main.elevator_uses]
	_check(elev_ok, "T19 rooftop_elevator", elev_detail)

	# T20 helicopter: enter, lift, fly forward, spin main + tail rotors, flight HUD
	main.player.revive_full()
	await _wait(0.2)
	var heli = null
	for h in main.helicopters:
		if is_instance_valid(h) and h.pad_home.y < 5.0:
			heli = h
			break
	var heli_ok := false
	var heli_detail := ""
	if heli != null:
		main.player.global_position = heli.global_position + Vector3(3.6, 0.4, 0.0)
		main.player.velocity = Vector3.ZERO
		main.player.in_vehicle_cooldown = 0.0
		await _wait(0.2)
		var it20 = main._find_interact()
		var near_heli: bool = String(it20["kind"]) == "heli"
		main.handle_interact(main.player)
		await _wait(0.6)   # v0.6.0: helicopter door_FL opens before boarding
		var entered: bool = main.player.piloting == heli
		var main_angle0: float = heli.main_rotor_angle
		var tail_angle0: float = heli.tail_rotor_angle
		var start_pos: Vector3 = heli.global_position
		Input.action_press("jump")
		await _wait(1.4)
		Input.action_release("jump")
		var lift_alt: float = heli.altitude_m()
		await _wait(0.2)
		Input.action_press("move_forward")
		await _wait(1.4)
		Input.action_release("move_forward")
		var moved: float = Vector2(heli.global_position.x - start_pos.x, heli.global_position.z - start_pos.z).length()
		var main_ang_delta: float = absf(heli.main_rotor_angle - main_angle0)
		var tail_ang_delta: float = absf(heli.tail_rotor_angle - tail_angle0)
		await _wait(0.2)
		heli_ok = near_heli and entered and lift_alt > 2.0 and moved > 2.0 and main_ang_delta > 2.0 and tail_ang_delta > 3.0 and main.hud.flight_mode
		heli_detail = "near=%s entered=%s alt=%.1f moved=%.1f main_rotor=%.1f tail_rotor=%.1f flight_hud=%s" % [str(near_heli), str(entered), lift_alt, moved, main_ang_delta, tail_ang_delta, str(main.hud.flight_mode)]
	_check(heli_ok, "T20 helicopter_fly", heli_detail)

	# T21 engine failure -> smoke/spark -> explosion VFX state -> player respawn + helicopter pad recovery
	var fail_ok := false
	var fail_detail := ""
	if heli != null and heli.state == 1:
		var light_pre: bool = heli.flash_light != null and heli.flash_light.light_energy == 0.0
		heli.trigger_engine_fail()
		await _wait(0.1)
		var state_fail: int = heli.state
		var smoke_on: bool = heli.smoke_trail != null and heli.smoke_trail.emitting and heli.sparks != null and heli.sparks.emitting
		var exploded := false
		var t_ex := 0.0
		while t_ex < 6.0 and not exploded:
			await _wait(0.1)
			t_ex += 0.1
			if heli.explosion_count > 0:
				exploded = true
		var state_wreck: int = heli.state
		var flash_now: float = heli.flash_energy
		var player_dead_now: bool = main.player.dead
		var override_set: bool = main.player.respawn_override != null
		await _wait(3.4)
		var alive_after: bool = (not main.player.dead) and main.player.hp >= main.player.max_hp - 0.01
		var near_respawn: bool = main.player.global_position.distance_to(main.ground_respawn_point) < 2.5
		await _wait(3.6)
		var heli_back: bool = heli.state == 0 and heli.global_position.distance_to(heli.pad_home) < 0.5 and not heli._charred
		fail_ok = light_pre and state_fail == 2 and smoke_on and exploded and state_wreck == 3 and flash_now > 0.0 and player_dead_now and override_set and alive_after and near_respawn and heli_back
		fail_detail = "light_pre=%s state_fail=%d smoke_spark=%s exploded=%s wreck=%d flash=%.1f dead=%s override=%s alive=%s near_respawn=%s heli_back=%s t_explode=%.1f" % [str(light_pre), state_fail, str(smoke_on), str(exploded), state_wreck, flash_now, str(player_dead_now), str(override_set), str(alive_after), str(near_respawn), str(heli_back), t_ex]
	_check(fail_ok, "T21 engine_fail_explosion_recovery", fail_detail)

	# T22 traffic collision avoidance: crossing yield (no overlap, no deadlock) + braking behind a car
	var tr_ok := false
	var tr_detail := ""
	if main.traffic.size() >= 4:
		# v0.4.0: isolate this collision-avoidance check from the traffic lights (they are tested in T39)
		main.traffic_signals_enabled = false
		for sig22 in main.traffic_signals:
			sig22.set_clock(0.0)
			sig22.set_paused(false)
		var t0 = main.traffic[0]
		var t2 = main.traffic[2]
		t0.global_position = Vector3(-62.0, 0.05, 8.7)
		t0.cur_speed = t0.speed
		t2.global_position = Vector3(-43.2, 0.05, -12.0)
		t2.cur_speed = t2.speed
		t0.overlap_count = 0
		t2.overlap_count = 0
		await _wait(0.1)
		var min_d := 999.0
		var overlap_seen := 0
		var tt := 0.0
		while tt < 6.5:
			await _wait(0.05)
			tt += 0.05
			var d: Vector3 = t0.global_position - t2.global_position
			d.y = 0.0
			min_d = minf(min_d, d.length())
			overlap_seen += t0.overlap_count + t2.overlap_count
		var crossed_x: bool = t0.global_position.x > -43.2
		var crossed_z: bool = t2.global_position.z > 8.7
		# same-lane follow: put a parked car ahead of traffic car 0 and verify it brakes instead of passing through
		var suv = main.vehicles[1]
		suv.global_position = Vector3(40.0, 0.2, 8.7)
		suv.heading = PI * 0.5
		suv.rotation = Vector3(0.0, PI * 0.5, 0.0)
		t0.global_position = Vector3(22.0, 0.05, 8.7)
		t0.cur_speed = t0.speed
		t0.overlap_count = 0
		await _wait(3.2)
		var follow_gap: float = absf(t0.global_position.x - 40.0)
		var gap_ok: bool = t0.global_position.x < 40.0 and follow_gap > 3.6 and t0.overlap_count == 0
		tr_ok = min_d > 4.2 and overlap_seen == 0 and crossed_x and crossed_z and gap_ok
		tr_detail = "min_dist=%.1f overlaps=%d crossed(x=%s z=%s) follow_gap=%.1f stopped=%s" % [min_d, overlap_seen, str(crossed_x), str(crossed_z), follow_gap, str(gap_ok)]
		main.traffic_signals_enabled = true
	_check(tr_ok, "T22 traffic_collision_avoidance", tr_detail)

	# ================= v0.3 map expansion tests =================

	# T23 expanded bounds: ~840 m playable city + Hello Ring + widened heli / player limits
	var roads_max := 0.0
	for rr in main.world.road_rects:
		var rr2: Rect2 = rr
		roads_max = maxf(roads_max, maxf(maxf(absf(rr2.position.x), absf(rr2.end.x)), maxf(absf(rr2.position.y), absf(rr2.end.y))))
	var heli_bound: float = 0.0
	if main.helicopters.size() > 0:
		heli_bound = main.helicopters[0].BOUND_XZ
	var ok23: bool = main.world.PLAYABLE_HALF >= 420.0 and roads_max >= 415.0 and main.world.ring_road_rects.size() == 4 and heli_bound >= 450.0 and main.player.SAFETY_BOUND >= 460.0
	_check(ok23, "T23 expanded_bounds", "playable=%.0f road_extent=%.0f ring_rects=%d heli_bound=%.0f player_bound=%.0f" % [main.world.PLAYABLE_HALF, roads_max, main.world.ring_road_rects.size(), heli_bound, main.player.SAFETY_BOUND])

	# T24 districts (ocean / beach / boardwalk / park) + MultiMesh outer buildings, lamps, trees
	var w2 = main.world
	var d_ocean: Rect2 = w2.district_rects.get("ocean", Rect2())
	var d_park: Rect2 = w2.district_rects.get("park", Rect2())
	var d_beach: Rect2 = w2.district_rects.get("beach", Rect2())
	var d_board: Rect2 = w2.district_rects.get("boardwalk", Rect2())
	var outer_mm_nodes := 0
	for mm_o in w2.find_children("Outer_*", "MultiMeshInstance3D", true, false):
		outer_mm_nodes += 1
	var mm_tris := 0
	for mm_o2 in main.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi2: MultiMeshInstance3D = mm_o2
		if mmi2.multimesh != null and mmi2.multimesh.mesh != null:
			mm_tris += _mesh_tris(mmi2.multimesh.mesh) * mmi2.multimesh.instance_count
	var ok24: bool = d_ocean.position.y >= 350.0 and d_ocean.size.x >= 1800.0 and d_ocean.end.y >= 900.0 and d_park.size.x >= 500.0 and d_beach.size.y >= 30.0 and d_board.size.y >= 8.0 and w2.water_nodes.size() >= 1 and w2.water_shader_ok and w2.outer_building_count >= 300 and outer_mm_nodes >= 6 and w2.mm_tree_count >= 30 and w2.lamp_multimesh_count >= 60 and w2.park_tree_count >= 10 and w2.boardwalk_palm_count >= 28
	_check(ok24, "T24 districts_multimesh", "ocean=%s park=%.0fx%.0f beach_h=%.0f board_h=%.0f water=%d outer_bld=%d outer_mm=%d mm_trees=%d park_trees=%d bw_palms=%d lamps=%d mm_tris=%d" % [str(d_ocean), d_park.size.x, d_park.size.y, d_beach.size.y, d_board.size.y, w2.water_nodes.size(), w2.outer_building_count, outer_mm_nodes, w2.mm_tree_count, w2.park_tree_count, w2.boardwalk_palm_count, w2.lamp_multimesh_count, mm_tris])

	# T25 extended expressway + zero pillar / outer-building overlaps with roads or buildings
	var bad_pillars2 := 0
	for pp in w2.pillar_positions:
		for rr in w2.road_rects:
			if (rr as Rect2).has_point(Vector2(pp.x, pp.z)):
				bad_pillars2 += 1
				break
		for br in w2.building_rects:
			if (br as Rect2).has_point(Vector2(pp.x, pp.z)):
				bad_pillars2 += 1
				break
	var outer_on_road := 0
	for obr in w2.outer_building_rects:
		for rr in w2.road_rects:
			var inter: Rect2 = (obr as Rect2).intersection(rr as Rect2)
			if inter.size.x > 0.5 and inter.size.y > 0.5:
				outer_on_road += 1
				break
	var ov_ok: bool = w2.overpass_span_x >= 330.0 and absf(w2._ov_h(0.0) - 8.0) < 0.01 and w2._ov_h(300.0) > 0.5 and w2._ov_h(300.0) < 7.9 and w2.pillar_positions.size() >= 25
	_check(ov_ok and bad_pillars2 == 0 and outer_on_road == 0, "T25 overpass_extension_clean", "span=%.0f h(0)=%.2f h(300)=%.2f pillars=%d skipped=%d bad_pillars=%d outer_on_road=%d" % [w2.overpass_span_x, w2._ov_h(0.0), w2._ov_h(300.0), w2.pillar_positions.size(), w2.pillar_skipped, bad_pillars2, outer_on_road])

	# T26 mini-map HUD active: baked base map covers expanded bounds + live player / heli / police markers
	var mm = main.hud.minimap
	await _wait(0.25)
	var mm_ok := false
	var mm_detail := "null"
	if mm != null:
		mm._update_markers()
		var mw: Rect2 = mm.map_world
		var inside_all := true
		for hp in mm.heli_px:
			var hpv: Vector2 = hp
			if hpv.x < 0.0 or hpv.y < 0.0 or hpv.x > mm.VIEW_SIZE or hpv.y > mm.VIEW_SIZE:
				inside_all = false
		var st_ok: bool = mm.station_px.x > 0.0 and mm.station_px.y > 0.0 and mm.station_px.x < mm.VIEW_SIZE and mm.station_px.y < mm.VIEW_SIZE
		var pl_ok: bool = mm.player_px.x > 0.0 and mm.player_px.y > 0.0 and mm.player_px.x < mm.VIEW_SIZE and mm.player_px.y < mm.VIEW_SIZE
		mm_ok = mm.visible and mm.base_texture != null and mm.markers_updated and mw.position.x <= -420.0 and mw.end.x >= 420.0 and mw.position.y <= -420.0 and mw.end.y >= 420.0 and int(mm.marker_counts.get("player", 0)) == 1 and int(mm.marker_counts.get("heli", 0)) >= 2 and int(mm.marker_counts.get("police", 0)) == 1 and inside_all and st_ok and pl_ok
		mm_detail = "visible=%s base_tex=%s updated=%s world=%s player_px=%s station_px=%s helis=%d" % [str(mm.visible), str(mm.base_texture != null), str(mm.markers_updated), str(mw), str(mm.player_px), str(mm.station_px), mm.heli_px.size()]
	_check(mm_ok, "T26 minimap_active", mm_detail)

	# T27 expanded traffic: 7 cars incl. Coastal Blvd (long limits) + Hello Ring loop, moving without overlap
	var ok27 := false
	var d27 := ""
	if main.traffic.size() >= 7:
		var t4 = main.traffic[4]
		var t6 = main.traffic[6]
		var tp4: Vector3 = t4.global_position
		var tp6: Vector3 = t6.global_position
		t4.overlap_count = 0
		t6.overlap_count = 0
		await _wait(1.2)
		var mv4: float = Vector2(t4.global_position.x - tp4.x, t4.global_position.z - tp4.z).length()
		var mv6: float = Vector2(t6.global_position.x - tp6.x, t6.global_position.z - tp6.z).length()
		ok27 = t4.limit_hi >= 400.0 and t4.limit_lo <= -400.0 and t6.limit_hi <= 200.0 and mv4 > 3.0 and mv6 > 3.0 and t4.overlap_count == 0 and t6.overlap_count == 0
		d27 = "traffic=%d coastal_limits=[%.0f,%.0f] ring_limits=[%.0f,%.0f] moved_coastal=%.1f moved_ring=%.1f overlaps=%d" % [main.traffic.size(), t4.limit_lo, t4.limit_hi, t6.limit_lo, t6.limit_hi, mv4, mv6, t4.overlap_count + t6.overlap_count]
	_check(ok27, "T27 traffic_expanded", d27)

	# T28 district ground is walkable (park lawn / beach sand / boardwalk) + ocean shoreline keeps the player out
	main.player.revive_full()
	await _wait(0.15)
	var tele_ok := true
	var tele_detail := ""
	var spots_to_try := [
		["park", Vector3(30.0, 1.2, -210.0), 0.10, 0.40],
		["beach", Vector3(60.0, 1.2, 335.0), 0.08, 0.30],
		["boardwalk", Vector3(100.0, 1.5, 312.0), 0.30, 0.50],
	]
	for sd in spots_to_try:
		main.player.global_position = sd[1]
		main.player.velocity = Vector3.ZERO
		main.player.in_vehicle_cooldown = 0.0
		await _wait(0.55)
		var yy: float = main.player.global_position.y
		var onf: bool = main.player.is_on_floor()
		if not (onf and yy >= float(sd[2]) and yy <= float(sd[3])):
			tele_ok = false
		tele_detail += " %s(y=%.2f floor=%s)" % [sd[0], yy, str(onf)]
	main.player.global_position = Vector3(60.0, 1.2, 359.0)
	main.player.velocity = Vector3.ZERO
	await _wait(0.5)
	var shore_ok: bool = main.player.global_position.z <= 354.5
	tele_detail += " shore_z=%.1f" % main.player.global_position.z
	main.player.global_position = Vector3(-8.0, 0.5, 23.5)
	main.player.velocity = Vector3.ZERO
	await _wait(0.2)
	_check(tele_ok and shore_ok, "T28 district_ground_shore", tele_detail)

	# ================= v0.3.1 touch joystick / action button tests (real ScreenTouch via Viewport) =================

	# T29 joystick UP drag -> hud.move_vec.y > 0.5, player really walks camera-forward (no Y inversion),
	#     the drag never leaks into the camera look, release -> hud.move_vec == ZERO and the player stops
	main.player.revive_full()
	await _wait(0.35)
	var joy = main.hud.joystick
	var t29_ok := false
	var t29_detail := "joystick=null (run selftest with --touch-ui)"
	if joy != null:
		var jrect: Rect2 = joy.get_global_rect()
		var jc: Vector2 = jrect.get_center()
		var fyaw: float = main.player.yaw
		var fwd_v := Vector3(-sin(fyaw), 0.0, -cos(fyaw))
		var right_v := Vector3(cos(fyaw), 0.0, -sin(fyaw))
		var jp0: Vector3 = main.player.global_position
		var t_down := InputEventScreenTouch.new()
		t_down.index = 7
		t_down.pressed = true
		t_down.position = jc
		get_viewport().push_input(t_down, true)
		await _wait(0.08)
		var t_drag := InputEventScreenDrag.new()
		t_drag.index = 7
		t_drag.position = jc + Vector2(0.0, -72.0)
		t_drag.relative = Vector2(0.0, -72.0)
		get_viewport().push_input(t_drag, true)
		await _wait(0.55)
		var up_vec: Vector2 = main.hud.move_vec
		var yaw_after: float = main.player.yaw
		var dp_up: Vector3 = main.player.global_position - jp0
		var t_up := InputEventScreenTouch.new()
		t_up.index = 7
		t_up.pressed = false
		t_up.position = jc + Vector2(0.0, -72.0)
		get_viewport().push_input(t_up, true)
		await _wait(0.22)
		var rel_vec: Vector2 = main.hud.move_vec
		var jp_rel: Vector3 = main.player.global_position
		var rel_active: bool = joy.active
		await _wait(0.45)
		var stop_drift: float = jp_rel.distance_to(main.player.global_position)
		var up_fwd: float = dp_up.dot(fwd_v)
		var up_side: float = absf(dp_up.dot(right_v))
		var look_leak: float = absf(yaw_after - fyaw)
		t29_ok = up_vec.y > 0.5 and absf(up_vec.x) < 0.05 and up_fwd > 0.5 and up_side < 0.3 and look_leak < 0.01 and rel_vec == Vector2.ZERO and (not rel_active) and stop_drift < 0.08 and main.player.velocity.length() < 0.2
		t29_detail = "move_vec=(%.2f,%.2f) fwd=%.2f side=%.2f look_leak=%.3f released=%s active=%s stop_drift=%.3f joy_rect=%s" % [up_vec.x, up_vec.y, up_fwd, up_side, look_leak, str(rel_vec), str(rel_active), stop_drift, str(jrect)]
	_check(t29_ok, "T29 joystick_up_forward", t29_detail)

	# T30 joystick LEFT drag -> hud.move_vec.x < -0.5 and the player really strafes camera-left
	main.player.revive_full()
	await _wait(0.35)
	var t30_ok := false
	var t30_detail := "joystick=null"
	if joy != null:
		var jc2: Vector2 = joy.get_global_rect().get_center()
		var lyaw: float = main.player.yaw
		var right_v2 := Vector3(cos(lyaw), 0.0, -sin(lyaw))
		var fwd_v2 := Vector3(-sin(lyaw), 0.0, -cos(lyaw))
		var lp0: Vector3 = main.player.global_position
		var d1 := InputEventScreenTouch.new()
		d1.index = 8
		d1.pressed = true
		d1.position = jc2
		get_viewport().push_input(d1, true)
		await _wait(0.08)
		var d2 := InputEventScreenDrag.new()
		d2.index = 8
		d2.position = jc2 + Vector2(-72.0, 0.0)
		d2.relative = Vector2(-72.0, 0.0)
		get_viewport().push_input(d2, true)
		await _wait(0.55)
		var left_vec: Vector2 = main.hud.move_vec
		var dp_left: Vector3 = main.player.global_position - lp0
		var u1 := InputEventScreenTouch.new()
		u1.index = 8
		u1.pressed = false
		u1.position = jc2 + Vector2(-72.0, 0.0)
		get_viewport().push_input(u1, true)
		await _wait(0.25)
		var left_dist: float = dp_left.dot(right_v2)   # negative = camera-left
		var left_fwd_drift: float = absf(dp_left.dot(fwd_v2))
		var left_yaw_leak: float = absf(main.player.yaw - lyaw)
		t30_ok = left_vec.x < -0.5 and absf(left_vec.y) < 0.05 and left_dist < -0.5 and left_fwd_drift < 0.3 and left_yaw_leak < 0.01 and main.hud.move_vec == Vector2.ZERO and joy.value == Vector2.ZERO
		t30_detail = "move_vec=(%.2f,%.2f) left=%.2f fwd_drift=%.2f look_leak=%.3f released=%s" % [left_vec.x, left_vec.y, left_dist, left_fwd_drift, left_yaw_leak, str(main.hud.move_vec)]
	_check(t30_ok, "T30 joystick_left_strafe", t30_detail)

	# T31 touch 점프 button via ScreenTouch: tap -> real jump arc, release -> lands
	main.player.revive_full()
	await _wait(0.35)
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	var t31_ok := false
	var t31_detail := "jump_btn missing"
	if main.hud.jump_btn != null:
		var jc3: Vector2 = main.hud.jump_btn.get_global_rect().get_center()
		var py0: float = main.player.global_position.y
		var j_down := InputEventScreenTouch.new()
		j_down.index = 9
		j_down.pressed = true
		j_down.position = jc3
		get_viewport().push_input(j_down, true)
		await _wait(0.22)
		var py1: float = main.player.global_position.y
		var airborne: bool = not main.player.is_on_floor()
		var j_up := InputEventScreenTouch.new()
		j_up.index = 9
		j_up.pressed = false
		j_up.position = jc3
		get_viewport().push_input(j_up, true)
		await _wait(0.95)
		var landed: bool = main.player.is_on_floor()
		t31_ok = (py1 > py0 + 0.25) and airborne and landed
		t31_detail = "jump_y %.2f->%.2f airborne=%s landed=%s" % [py0, py1, str(airborne), str(landed)]
	_check(t31_ok, "T31 touch_button_jump", t31_detail)

	# T32 unified attack button — SHORT TAP (< 0.22 s): no shot while held, release fires exactly one shot
	main.player.revive_full()
	await _wait(0.35)
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	var t32_ok := false
	var t32_detail := "attack_btn missing"
	if main.hud.attack_btn != null:
		var ac: Vector2 = main.hud.attack_btn.get_global_rect().get_center()
		var s0: int = main.player.shots_fired
		var a_down := InputEventScreenTouch.new()
		a_down.index = 11
		a_down.pressed = true
		a_down.position = ac
		get_viewport().push_input(a_down, true)
		await _wait(0.08)
		var s_hold: int = main.player.shots_fired
		var aiming_short: bool = main.player.aiming
		var a_up := InputEventScreenTouch.new()
		a_up.index = 11
		a_up.pressed = false
		a_up.position = ac
		get_viewport().push_input(a_up, true)
		await _wait(0.30)
		var s1: int = main.player.shots_fired
		await _wait(0.30)
		var s2: int = main.player.shots_fired
		t32_ok = (s_hold == s0) and (not aiming_short) and s1 == s0 + 1 and s2 == s1
		t32_detail = "shots %d -> hold %d -> release %d -> after %d (aim_short=%s)" % [s0, s_hold, s1, s2, str(aiming_short)]
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	for o in main.officers:
		o.reset_to_home()
	_check(t32_ok, "T32 attack_tap_fires_once", t32_detail)

	# T33 unified attack button — LONG PRESS (>= 0.22 s): aim while held (no shot), release fires one shot + aim off
	main.player.revive_full()
	await _wait(0.35)
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	var t33_ok := false
	var t33_detail := "attack_btn missing"
	if main.hud.attack_btn != null:
		var ac2: Vector2 = main.hud.attack_btn.get_global_rect().get_center()
		var l0: int = main.player.shots_fired
		var b_down := InputEventScreenTouch.new()
		b_down.index = 12
		b_down.pressed = true
		b_down.position = ac2
		get_viewport().push_input(b_down, true)
		await _wait(0.34)
		var aiming_long: bool = main.player.aiming
		var aim_flag: bool = main.hud.btn_aim_held
		var label_aim: String = main.hud.attack_btn.label
		var btn_on: bool = main.hud.attack_btn.active_state
		var l_hold: int = main.player.shots_fired
		var b_up := InputEventScreenTouch.new()
		b_up.index = 12
		b_up.pressed = false
		b_up.position = ac2
		get_viewport().push_input(b_up, true)
		await _wait(0.30)
		var l1: int = main.player.shots_fired
		var aim_off: bool = (not main.hud.btn_aim_held) and main.hud.attack_btn.label == "발사" and (not main.hud.attack_btn.active_state)
		await _wait(0.25)
		var l2: int = main.player.shots_fired
		t33_ok = aiming_long and aim_flag and btn_on and label_aim == "조준" and l_hold == l0 and l1 == l0 + 1 and l2 == l1 and aim_off
		t33_detail = "aim_while_held=%s btn_aim_held=%s label=%s highlight=%s | shots hold %d -> release %d -> after %d | aim_off=%s" % [str(aiming_long), str(aim_flag), label_aim, str(btn_on), l_hold, l1, l2, str(aim_off)]
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	for o in main.officers:
		o.reset_to_home()
	_check(t33_ok, "T33 attack_hold_aim_release_fire", t33_detail)

	# T34 day / sunset / night lighting: street lamps (emissive bulbs + pooled OmniLight3D) and warm building windows
	main.env_ctrl.select("day")
	await _wait(1.7)
	var w31 = main.world
	var d_ok: bool = (w31.night_lamp_mat.emission_energy_multiplier == 0.0) and (not w31.lamp_glow_mmi.visible) and (w31.window_mmi_early.size() > 0 and w31.window_mmi_early[0].visible == false) and (w31.window_mmi_late.size() > 0 and w31.window_mmi_late[0].visible == false)
	for l in w31.lamp_pool:
		if l.visible or l.light_energy > 0.001:
			d_ok = false
	var day_lamp_e: float = w31.night_lamp_mat.emission_energy_multiplier
	main.env_ctrl.select("sunset")
	await _wait(1.7)
	var sun_lamp_e: float = w31.night_lamp_mat.emission_energy_multiplier
	var sun_early_vis: bool = w31.window_mmi_early.size() > 0 and w31.window_mmi_early[0].visible
	var sun_late_vis: bool = w31.window_mmi_late.size() > 0 and w31.window_mmi_late[0].visible
	var sun_win_e: float = (w31.window_mats["warm"] as StandardMaterial3D).emission_energy_multiplier
	var sun_pool_e: float = w31.lamp_pool[0].light_energy
	var sun_ok: bool = sun_lamp_e > 0.3 and sun_lamp_e < 2.0 and sun_early_vis and (not sun_late_vis) and sun_win_e > 0.2 and sun_win_e < 2.0 and sun_pool_e > 0.2 and sun_pool_e < 2.0 and w31.lamp_glow_mmi.visible
	main.env_ctrl.select("night")
	await _wait(1.8)
	var night_lamp_e: float = w31.night_lamp_mat.emission_energy_multiplier
	var night_win_e: float = (w31.window_mats["warm"] as StandardMaterial3D).emission_energy_multiplier
	var night_pool_e: float = w31.lamp_pool[0].light_energy
	var night_early_vis: bool = w31.window_mmi_early.size() > 0 and w31.window_mmi_early[0].visible
	var night_late_vis: bool = w31.window_mmi_late.size() > 0 and w31.window_mmi_late[0].visible
	var night_lights_on: bool = true
	for l in w31.lamp_pool:
		if not l.visible:
			night_lights_on = false
	var pool_max_d: float = 0.0
	for l in w31.lamp_pool:
		pool_max_d = maxf(pool_max_d, Vector2(l.global_position.x - main.player.global_position.x, l.global_position.z - main.player.global_position.z).length())
	# v0.5.0: most real tevy buildings carry self-emissive night window textures (emissive_mats), so the
	# procedural facade quads only cover the mint.gg models — require both to stay populated.
	var proc_win34: int = w31.window_early_count + w31.window_late_count
	var t34_ok: bool = d_ok and sun_ok and night_lamp_e > 1.2 and night_lamp_e <= 1.8 and night_lamp_e > sun_lamp_e + 0.5 and night_win_e > 1.0 and night_win_e <= 1.8 and night_win_e > sun_win_e + 0.4 and night_pool_e > 1.5 and night_pool_e > sun_pool_e + 0.8 and night_early_vis and night_late_vis and night_lights_on and pool_max_d < 150.0 and proc_win34 >= 400 and w31.emissive_mats.size() >= 60 and w31.lamp_point_count >= 100 and w31.lamp_pool.size() == 12
	_check(t34_ok, "T34 day_sunset_night_lighting", "day: lamp_e=%.2f | sunset: lamp_e=%.2f win_e=%.2f pool_e=%.2f early=%s late=%s | night: lamp_e=%.2f win_e=%.2f pool_e=%.2f early=%s late=%s pool_visible=%s pool_max_dist=%.1f | lamps=%d windows=%d+%d tevy_emissive_mats=%d" % [day_lamp_e, sun_lamp_e, sun_win_e, sun_pool_e, str(sun_early_vis), str(sun_late_vis), night_lamp_e, night_win_e, night_pool_e, str(night_early_vis), str(night_late_vis), str(night_lights_on), pool_max_d, w31.lamp_point_count, w31.window_early_count, w31.window_late_count, w31.emissive_mats.size()])
	main.env_ctrl.select("day")
	await _wait(1.7)

	# ================= v0.4.0 tests: smartphone · vehicle catalog · lights · sound · traffic signals =================

	# T35 in-game smartphone: 폰 toggle opens the panel; all 5 apps work through real ScreenTouch taps
	main.player.revive_full()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	main.player.global_position = Vector3(-8.0, 0.5, 23.5)
	main.player.velocity = Vector3.ZERO
	main.player.yaw = PI
	main.player.rotation.y = PI
	main.env_ctrl.select("day")
	await _wait(1.7)
	var ph = main.hud.phone
	var t35_ok := false
	var t35_detail := "phone missing"
	if ph != null:
		await _tap_ui(ph.toggle_btn, 21)
		await _wait(0.35)
		var opened: bool = ph.is_open and ph.panel.visible and ph.current_app == "home"
		var controls_hidden: bool = (not main.hud.joystick.visible) and (not main.hud.attack_btn.visible)
		# 1) 시간/날씨: night
		await _tap_ui(ph.app_buttons["weather"], 22)
		var on_weather: bool = ph.current_app == "weather"
		await _tap_ui(ph.weather_btns["night"], 23)
		await _wait(0.2)
		var weather_ok: bool = main.env_ctrl.current == "night" and ph.weather_btns["night"].active
		await _wait(1.6)
		await _tap_ui(ph.bar_home_btn, 24)
		var back_home1: bool = ph.current_app == "home"
		# 2) 빠른 이동: 경찰서 -> 해변 부두
		await _tap_ui(ph.app_buttons["travel"], 25)
		await _tap_ui(ph.travel_btns["police"], 26)
		await _wait(0.95)
		var d_police: float = main.player.global_position.distance_to(Vector3(0.0, 0.6, 21.0))
		var police_ok: bool = d_police < 4.0 and main.last_travel_key == "police" and not ph.is_open
		await _wait(0.4)
		await _tap_ui(ph.toggle_btn, 27)
		await _wait(0.35)
		await _tap_ui(ph.app_buttons["travel"], 28)
		await _tap_ui(ph.travel_btns["harbor"], 29)
		await _wait(0.95)
		var harbor_ok: bool = absf(main.player.global_position.z - 312.0) < 4.0 and absf(main.player.global_position.x) < 4.0 and main.last_travel_key == "harbor"
		await _wait(0.4)
		# 3) 차고: 4 summons via real taps -> capped at 3, oldest replaced, spaced & grounded
		await _tap_ui(ph.toggle_btn, 30)
		await _wait(0.35)
		await _tap_ui(ph.app_buttons["garage"], 31)
		var v_before: int = main.vehicles.size()
		for si in 4:
			await _tap_ui(ph.garage_slots[si], 32 + si)
			await _wait(0.15)
		await _wait(0.25)
		var summoned_n: int = main.summoned_vehicles.size()
		var summon_ok: bool = summoned_n == 3 and main.vehicles.size() == v_before + 3 and main.summon_count >= 4
		var sum_min_d := 999.0
		for a_i in main.summoned_vehicles.size():
			var va = main.summoned_vehicles[a_i]
			for b_i in range(a_i + 1, main.summoned_vehicles.size()):
				var vb = main.summoned_vehicles[b_i]
				if is_instance_valid(va) and is_instance_valid(vb):
					sum_min_d = minf(sum_min_d, Vector2(va.global_position.x - vb.global_position.x, va.global_position.z - vb.global_position.z).length())
		var summon_grounded := true
		for v_s in main.summoned_vehicles:
			if is_instance_valid(v_s) and (v_s.global_position.y < 0.0 or v_s.global_position.y > 1.2):
				summon_grounded = false
		summon_ok = summon_ok and sum_min_d > 3.0 and summon_grounded
		# 4) 카메라: shutter -> photos +1, shutter sound +1, HUD restored afterwards
		await _tap_ui(ph.bar_home_btn, 36)
		await _tap_ui(ph.app_buttons["camera"], 37)
		var ph0: int = ph.photos_taken
		var sh0: int = int(main.sound.play_count.get("shutter", 0))
		await _tap_ui(ph.shutter_btn, 38)
		await _wait(0.8)
		var camera_ok: bool = ph.photos_taken == ph0 + 1 and int(main.sound.play_count.get("shutter", 0)) == sh0 + 1 and main.hud.game_ui.visible and ph.is_open
		# 5) 설정: mute toggle + wanted clear
		await _tap_ui(ph.bar_home_btn, 39)
		await _tap_ui(ph.app_buttons["settings"], 40)
		var m0: bool = main.sound.muted
		await _tap_ui(ph.mute_toggle, 41)
		var m1: bool = main.sound.muted
		await _tap_ui(ph.mute_toggle, 42)
		var m2: bool = main.sound.muted
		main.add_wanted(2)
		await _wait(0.12)
		var wanted_before: int = main.wanted
		await _tap_ui(ph.wanted_btn, 43)
		await _wait(0.12)
		var settings_ok: bool = (m1 != m0) and (m2 == m0) and wanted_before >= 1 and main.wanted == 0
		# close via ✕
		await _tap_ui(ph.close_btn, 44)
		await _wait(0.4)
		var closed_ok: bool = (not ph.is_open) and (not ph.panel.visible) and ph.toggle_btn.visible and main.hud.joystick.visible
		t35_ok = opened and controls_hidden and on_weather and weather_ok and back_home1 and police_ok and harbor_ok and summon_ok and camera_ok and settings_ok and closed_ok
		t35_detail = "open=%s ctrls_hidden=%s weather=%s/%s travel(police=%.1fm/%s harbor=%s) garage=%s[summoned=%d min_d=%.1f grounded=%s] camera=%s settings=%s(mute %s→%s→%s wanted %d→%d) close=%s photo=%s" % [str(opened), str(controls_hidden), str(on_weather), str(weather_ok), d_police, str(police_ok), str(harbor_ok), str(summon_ok), summoned_n, sum_min_d, str(summon_grounded), str(camera_ok), str(settings_ok), str(m0), str(m1), str(m2), wanted_before, main.wanted, str(closed_ok), ("saved" if ph.last_photo_path != "" else "flash")]
		main.env_ctrl.select("day")
		await _wait(1.7)
	_check(t35_ok, "T35 smartphone_5apps", t35_detail)

	# T36 vehicle catalog: ≥ 20 distinct loaded GLB models incl. 10 new CC0 tevy.dev vehicles + 18-car traffic
	var t36_ok := false
	var t36_detail := ""
	var seen_models := {}
	var distinct_models := 0
	var new_tevy := 0
	var new_ok := 0
	var load_bad := ""
	var bus_len := 0.0
	var sedan_len := 0.0
	var pickup_len := 0.0
	var amb_len := 0.0
	for e in main.vehicle_catalog:
		var p36: String = "res://assets/models/" + String(e["model"])
		if seen_models.has(p36):
			continue
		seen_models[p36] = true
		distinct_models += 1
		if not ResourceLoader.exists(p36):
			load_bad += p36.get_file() + "(missing) "
			continue
		var sz36 := _glb_size(p36)
		# tiny unit models (Mint police cars ~1.9 m) are normalized to 4.7 m by Vehicle/TrafficCar
		# v0.6.0: real metric CC0 tevy models up to the 20 m semi truck (was 13.5 m when the bus existed)
		if sz36.z < 1.5 or sz36.z > 21.5 or sz36.y < 0.4:
			load_bad += "%s(%.1fx%.1fx%.1f) " % [p36.get_file(), sz36.x, sz36.y, sz36.z]
		if p36.contains("tevy_"):
			new_tevy += 1
			if sz36.z >= 3.3 and sz36.z <= 21.5:
				new_ok += 1
		if p36.contains("tevy_semi_truck"):
			bus_len = sz36.z
		if p36.contains("tevy_motorhome"):
			pickup_len = sz36.z
		if p36.contains("tevy_sedan"):
			sedan_len = sz36.z
		if p36.contains("tevy_fire_engine"):
			amb_len = sz36.z
	var tr_models := {}
	for t36 in main.traffic:
		tr_models[String(t36.get_meta("model_path", ""))] = true
		t36.overlap_count = 0
	await _wait(1.6)
	var ov36 := 0
	for t36 in main.traffic:
		ov36 += t36.overlap_count
	var traffic_ok36: bool = main.traffic.size() >= 28 and main.traffic.size() <= 34 and tr_models.size() >= 8 and ov36 == 0
	var t36_sizes: bool = bus_len > 16.0 and sedan_len > 4.0 and sedan_len < 5.6 and pickup_len > 9.0 and amb_len > 9.5
	var parking_ok36: bool = main.vehicles.size() >= 32
	t36_ok = main.vehicle_catalog.size() >= 30 and distinct_models >= 15 and new_tevy >= 14 and new_ok == new_tevy and load_bad == "" and traffic_ok36 and t36_sizes and parking_ok36 and main.vehicle_catalog.size() % 6 == 0
	t36_detail = "catalog=%d distinct_models=%d new_tevy=%d/%d traffic=%d traffic_types=%d overlaps=%d | sizes: bus=%.1f sedan=%.1f pickup=%.1f ambulance=%.1f | parked+summoned=%d bad=[%s]" % [main.vehicle_catalog.size(), distinct_models, new_ok, new_tevy, main.traffic.size(), tr_models.size(), ov36, bus_len, sedan_len, pickup_len, amb_len, main.vehicles.size(), load_bad]
	_check(t36_ok, "T36 vehicle_catalog_traffic", t36_detail)

	# T37 night vehicle lights: headlights off (day) -> on (night), brake lights brighten, pooled beams, police light bar alternates
	main.env_ctrl.select("day")
	await _wait(1.7)
	var t37_ok := false
	var t37_detail := ""
	var pv37 = main.vehicles[0]
	var tv37 = main.traffic[2]   # v0.6.0: kei van carries a real headlamp lens material (sedan LOD2 has tail only)
	var day_head37: float = pv37.head_emission()
	var day_tail37: float = pv37.tail_emission()
	var day_thead37: float = tv37.head_emission()
	var pool_day37 := 0
	for sp37 in main.headlight_pool:
		if sp37.visible:
			pool_day37 += 1
	main.env_ctrl.select("night")
	await _wait(1.8)
	var night_head37: float = pv37.head_emission()
	var night_tail37: float = pv37.tail_emission()
	var night_thead37: float = tv37.head_emission()
	var night_ttail37: float = tv37.tail_emission()
	var pool_night37 := 0
	var pool_energy37 := 0.0
	var pool_max_d37 := 0.0
	for sp37 in main.headlight_pool:
		if sp37.visible:
			pool_night37 += 1
			pool_energy37 = maxf(pool_energy37, sp37.light_energy)
			pool_max_d37 = maxf(pool_max_d37, Vector2(sp37.global_position.x - main.player.global_position.x, sp37.global_position.z - main.player.global_position.z).length())
	# brake light: enter the police SUV, roll at 8 m/s with no throttle -> coasting = braking, tail brightens
	main.player.revive_full()
	main.player.global_position = main.vehicles[1].global_position + main.vehicles[1].global_transform.basis.x * 2.2 + Vector3(0.0, 0.3, 0.0)
	main.player.velocity = Vector3.ZERO
	main.player.in_vehicle_cooldown = 0.0
	await _wait(0.15)
	main.player._enter_vehicle(main.vehicles[1])
	await _wait(0.6)
	var bv37 = main.player.driving
	bv37.vel_fwd = 8.0
	await _wait(0.22)
	var brake_on: bool = bv37.braking and bv37.tail_emission() > night_tail37 + 0.2
	var brake_tail_val: float = bv37.tail_emission()
	var brake_flag_val: bool = bv37.braking
	main.player._exit_vehicle()
	await _wait(0.6)
	# police light bar alternates red / blue
	pv37.set_lightbar_time(0.1)
	var lb_a: Array = pv37.lightbar_energies()
	pv37.set_lightbar_time(0.45)
	var lb_b: Array = pv37.lightbar_energies()
	var bar_ok: bool = float(lb_a[0]) > 1.2 and float(lb_a[0]) <= 1.8 and float(lb_a[1]) < 0.2 and float(lb_b[0]) < 0.2 and float(lb_b[1]) > 1.2 and float(lb_b[1]) <= 1.8
	t37_ok = day_head37 < 0.05 and day_tail37 < 0.15 and day_thead37 < 0.05 and pool_day37 == 0 and night_head37 > 1.5 and night_tail37 > 0.8 and night_thead37 > 1.2 and night_ttail37 > 0.8 and pool_night37 >= 2 and pool_energy37 > 1.0 and pool_max_d37 < 100.0 and brake_on and bar_ok
	t37_detail = "day: head=%.2f tail=%.2f traffic_head=%.2f beams=%d | night: head=%.2f tail=%.2f traffic_head=%.2f traffic_tail=%.2f beams=%d energy=%.1f max_d=%.1f | brake: braking=%s tail=%.2f | lightbar a=[%.1f,%.1f] b=[%.1f,%.1f]" % [day_head37, day_tail37, day_thead37, pool_day37, night_head37, night_tail37, night_thead37, night_ttail37, pool_night37, pool_energy37, pool_max_d37, str(brake_flag_val), brake_tail_val, float(lb_a[0]), float(lb_a[1]), float(lb_b[0]), float(lb_b[1])]
	_check(t37_ok, "T37 vehicle_lights_night", t37_detail)
	main.env_ctrl.select("day")
	await _wait(1.7)

	# T38 SoundManager: 7 procedural WAVs load & loop-configured, mute toggle drives the Master bus, triggers count
	var sm = main.sound
	var t38_ok := false
	var t38_detail := "sound missing"
	if sm != null:
		var lens := []
		for n38 in ["footstep", "gunshot", "shutter", "engine_loop", "heli_loop", "city_ambient", "ui_tap", "door_open", "door_close", "crash", "glass_break", "explosion", "siren"]:
			lens.append("%s=%.2fs" % [n38, sm.streams[n38].get_length() if sm.streams.has(n38) else 0.0])
		var all_ok38: bool = sm.all_valid() and sm.loaded_count == 13 and sm.missing.is_empty() and sm.one_shots.size() == 9 and sm.loops.size() == 4 and sm.ambient_started
		var bus_i: int = AudioServer.get_bus_index("Master")
		var before38: bool = sm.muted
		sm.set_muted(true)
		var muted_ok38: bool = sm.muted and bus_i >= 0 and AudioServer.is_bus_mute(bus_i)
		var c0_38: int = int(sm.play_count.get("gunshot", 0))
		var f0_38: int = int(sm.play_count.get("footstep", 0))
		var u0_38: int = int(sm.play_count.get("ui_tap", 0))
		sm.play_gunshot()
		sm.play_shutter()
		sm.play_ui()
		sm.play_footstep(true)
		var d0_38: int = int(sm.play_count.get("door_open", 0))
		var d1_38: int = int(sm.play_count.get("door_close", 0))
		sm.play_door_open()
		sm.play_door_close()
		var trig_ok38: bool = int(sm.play_count.get("gunshot", 0)) == c0_38 + 1 and int(sm.play_count.get("footstep", 0)) == f0_38 + 1 and int(sm.play_count.get("ui_tap", 0)) == u0_38 + 1 and int(sm.play_count.get("door_open", 0)) == d0_38 + 1 and int(sm.play_count.get("door_close", 0)) == d1_38 + 1
		sm.set_muted(before38)
		var unmuted_ok38: bool = (sm.muted == before38) and bus_i >= 0 and (AudioServer.is_bus_mute(bus_i) == before38)
		var loops_ok38: bool = sm.loops.has("engine_loop") and sm.loops.has("heli_loop") and sm.loops.has("city_ambient") and sm.loops.has("siren")
		# v0.9.0 — police siren wail loop: toggles on/off and reports its active flag
		sm.set_siren(true, 0.8)
		var siren_on38: bool = sm.siren_active == true and absf(sm.siren_level - 0.8) < 0.01
		sm.set_siren(false, 0.0)
		var siren_off38: bool = sm.siren_active == false
		var end_ok38: bool = sm.set_engine(true, 0.5) == null and sm.engine_active == true
		sm.set_engine(false, 0.0)
		var heli_ok38: bool = true
		sm.set_heli(true, 0.5)
		heli_ok38 = sm.heli_active == true
		sm.set_heli(false, 0.0)
		t38_ok = all_ok38 and muted_ok38 and trig_ok38 and unmuted_ok38 and loops_ok38 and end_ok38 and heli_ok38 and siren_on38 and siren_off38
		t38_detail = "loaded=%d/13 missing=%s loops=%d one_shots=%d mute=%s bus_mute_ok=%s restore=%s triggers_ok=%s engine_loop=%s heli_loop=%s siren_on=%s siren_off=%s | %s" % [sm.loaded_count, str(sm.missing), sm.loops.size(), sm.one_shots.size(), str(sm.muted), str(muted_ok38), str(unmuted_ok38), str(trig_ok38), str(end_ok38), str(heli_ok38), str(siren_on38), str(siren_off38), " ".join(lens)]
	_check(t38_ok, "T38 sound_manager_wavs", t38_detail)

	# T39 traffic signals: green→yellow→red cycle + NPC cars brake at the stop line on red and leave on green
	var t39_ok := false
	var t39_detail := "no signals"
	if main.traffic_signals.size() >= 2 and main.traffic.size() >= 11:
		var sig39 = main.traffic_signals[0]
		sig39.set_paused(true)
		sig39.set_clock(0.0)
		await _wait(0.12)
		var s_g: String = sig39.state_x
		var e_g: float = sig39.lamp_energy("x", "green")
		var e_r_dim: float = sig39.lamp_energy("x", "red")
		sig39.set_clock(7.9)
		sig39.set_paused(false)
		await _wait(0.35)
		var s_y: String = sig39.state_x
		var e_y: float = sig39.lamp_energy("x", "yellow")
		sig39.set_clock(9.9)
		await _wait(0.35)
		var s_r: String = sig39.state_x
		var sz_g: String = sig39.state_z
		var e_r: float = sig39.lamp_energy("x", "red")
		# hold E-W red: traffic car 0 brakes to the stop line; car 8 follows and keeps a gap (no overlap)
		var tc0 = main.traffic[0]
		var tc8 = main.traffic[8]
		sig39.set_clock(10.5)
		sig39.set_paused(true)
		tc0.global_position = Vector3(-62.0, 0.05, 8.7)
		tc0.cur_speed = tc0.speed
		tc0.overlap_count = 0
		tc8.global_position = Vector3(-72.0, 0.05, 8.7)
		tc8.cur_speed = tc8.speed
		tc8.overlap_count = 0
		await _wait(3.8)
		var stop_x: float = tc0.global_position.x
		var front_gap: float = (-46.9) - (stop_x + tc0.length * 0.5)
		var stop_speed: float = tc0.cur_speed
		var brake_tail39: float = tc0.tail_emission()
		var behind_d: float = tc0.global_position.x - tc8.global_position.x
		var ov39: int = tc0.overlap_count + tc8.overlap_count
		var stopped_ok: bool = stop_x < -46.0 and stop_speed < 0.12 and front_gap > 0.5 and front_gap < 2.9 and brake_tail39 >= 1.35 and brake_tail39 <= 1.6 and behind_d > 4.5 and ov39 == 0
		sig39.set_clock(0.0)
		sig39.set_paused(false)
		await _wait(1.8)
		var go_x: float = tc0.global_position.x
		var go_speed: float = tc0.cur_speed
		var go_ok: bool = go_x > stop_x + 2.0 and (go_x + tc0.length * 0.5) > -46.9 and go_speed > 2.0
		var cycle_ok: bool = s_g == "green" and s_y == "yellow" and s_r == "red" and sz_g == "green" and e_g > 1.2 and e_g <= 1.8 and e_y > 1.2 and e_y <= 1.8 and e_r > 1.2 and e_r <= 1.8 and e_r_dim < 0.2
		t39_ok = cycle_ok and stopped_ok and go_ok
		t39_detail = "signals=%d state x:%s→%s→%s (z=%s) lamps g=%.1f y=%.1f r=%.1f dim=%.2f | red: x=%.1f speed=%.1f front_gap=%.1f brake_tail=%.1f behind_gap=%.1f overlaps=%d | green: x=%.1f speed=%.1f" % [main.traffic_signals.size(), s_g, s_y, s_r, sz_g, e_g, e_y, e_r, e_r_dim, stop_x, stop_speed, front_gap, brake_tail39, behind_d, ov39, go_x, go_speed]
	_check(t39_ok, "T39 traffic_signals_stop_go", t39_detail)

	# ================= v0.5.0 tests: real landmark architecture · apartment complex · signs · budget =================

	# T40 — boxy Kenney filler buildings are gone (0 placements, 0 nodes); every landmark is a real CC0 model,
	# loaded, grounded on the sidewalk, clear of every road, and the Korean apartment complex is complete.
	main.player.global_position = Vector3(-8.0, 0.5, 23.5)
	main.player.velocity = Vector3.ZERO
	await _wait(0.3)
	var w40 = main.world
	var boxy_nodes := 0
	for mi40 in main.find_children("*", "MeshInstance3D", true, false):
		if String(mi40.name).to_lower().contains("kenney"):
			boxy_nodes += 1
	for mmi40 in main.find_children("*", "MultiMeshInstance3D", true, false):
		if String(mmi40.name).to_lower().contains("kenney"):
			boxy_nodes += 1
	var boxy_ok40: bool = int(w40.boxy_building_count) == 0 and boxy_nodes == 0
	var lm_keys := ["fire", "hospital", "townhall", "mall", "museum", "library", "hotel", "school", "cinema", "pencil", "community", "apt101", "apt102", "apt103", "apt104", "shop_convenience", "shop_cafe", "shop_small_retail", "shop_restaurant", "shop_supermarket"]
	var lm_missing := ""
	var lm_loaded := 0
	var lm_grounded := 0
	var lm_road := 0
	var lm_oob := 0
	var lm_files := {}
	for k40 in lm_keys:
		if not w40.landmark_info.has(k40):
			lm_missing += k40 + " "
			continue
		var rec40: Dictionary = w40.landmark_info[k40]
		var fp40: String = "res://assets/models/buildings/" + String(rec40["file"])
		lm_files[fp40] = true
		if String(rec40["file"]) == "hello_mall":
			# v0.6.0: procedural wide HELLO MALL (no GLB) — counts as loaded when its record is consistent
			if float(rec40.get("w", 0.0)) >= 44.0 and float(rec40.get("d", 0.0)) >= 28.0 and float(rec40.get("h", 0.0)) >= 14.0:
				lm_loaded += 1
		elif ResourceLoader.exists(fp40):
			lm_loaded += 1
		if absf(float(rec40["ground_y"]) - 0.16) < 0.02 and float(rec40["h"]) > 2.0:
			lm_grounded += 1
		var lr40: Rect2 = rec40["rect"]
		if lr40.position.x < -420.0 or lr40.position.y < -420.0 or lr40.end.x > 420.0 or lr40.end.y > 420.0:
			lm_oob += 1
		for rr40 in w40.road_rects:
			var it40: Rect2 = lr40.intersection(rr40 as Rect2)
			if it40.size.x > 0.3 and it40.size.y > 0.3:
				lm_road += 1
				break
	var apt = w40.apartment_info
	var apt_ok40 := false
	var apt_detail40 := "missing"
	if not apt.is_empty():
		var pg40: Dictionary = apt["playground"]
		var pk40: Dictionary = apt["park"]
		var towers_ok40: bool = (apt["towers"] as Array).size() == 4
		var shops_ok40: bool = (apt["shops"] as Array).size() == 5
		var gates_ok40: bool = (apt["gates"] as Array).size() == 2 and (apt["gate_south"] as Vector3).distance_to(Vector3(362.0, 0.16, -85.0)) < 0.1 and (apt["gate_north"] as Vector3).distance_to(Vector3(362.0, 0.16, -289.2)) < 0.1
		var play_ok40: bool = int(pg40.get("tiles", 0)) == 4 and pg40.has("slide") and pg40.has("swing") and pg40.has("seesaw") and pg40.has("leg_swing")
		var park_ok40: bool = pk40.has("pond") and pk40.has("pergola") and int(pk40.get("benches", 0)) >= 6 and int(pk40.get("trees", 0)) >= 8 and int(pk40.get("hedges", 0)) >= 20 and int(pk40.get("planters", 0)) >= 6
		var community_ok40: bool = w40.landmark_info.has("community") and absf(float((w40.landmark_info["community"] as Dictionary)["h"]) - 7.0) < 0.3
		var guard_ok40: bool = apt.has("guard_house")
		apt_ok40 = towers_ok40 and shops_ok40 and gates_ok40 and play_ok40 and park_ok40 and community_ok40 and guard_ok40
		apt_detail40 = "towers=%d shops=%d gates=%d tiles=%d slide=%s swing=%s seesaw=%s leg=%s | park: pond=%s pergola=%s benches=%d trees=%d hedges=%d planters=%d lamps=%d | community=%s guard=%s" % [
			(apt["towers"] as Array).size(), (apt["shops"] as Array).size(), (apt["gates"] as Array).size(), int(pg40.get("tiles", 0)), str(pg40.has("slide")), str(pg40.has("swing")), str(pg40.has("seesaw")), str(pg40.has("leg_swing")),
			str(pk40.has("pond")), str(pk40.has("pergola")), int(pk40.get("benches", 0)), int(pk40.get("trees", 0)), int(pk40.get("hedges", 0)), int(pk40.get("planters", 0)), int(pk40.get("lamps", 0)), str(community_ok40), str(guard_ok40)]
	# hospital rooftop helipad: a vertical physics ray over the hospital centre must hit the roof plane (~32.4 m)
	var space40: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var q40 := PhysicsRayQueryParameters3D.create(Vector3(0.0, 62.0, 111.0), Vector3(0.0, 0.0, 111.0), 1)
	var hit40: Dictionary = space40.intersect_ray(q40)
	var hosp_roof_y: float = -1.0
	if not hit40.is_empty():
		hosp_roof_y = (hit40["position"] as Vector3).y
	var hosp_roof_ok: bool = hosp_roof_y > 31.5 and hosp_roof_y < 33.0
	var t40_ok: bool = boxy_ok40 and lm_missing == "" and lm_loaded == lm_keys.size() and lm_grounded == lm_keys.size() and lm_road == 0 and lm_oob == 0 and apt_ok40 and hosp_roof_ok
	var t40_detail := "boxy_placements=%d boxy_nodes=%d landmarks=%d/%d loaded=%d grounded=%d road_hits=%d oob=%d distinct_models=%d hospital_roof_y=%.2f | apt: %s" % [int(w40.boxy_building_count), boxy_nodes, lm_keys.size() - lm_missing.split(" ", false).size(), lm_keys.size(), lm_loaded, lm_grounded, lm_road, lm_oob, lm_files.size(), hosp_roof_y, apt_detail40]
	_check(t40_ok, "T40 real_landmarks_apartment_no_boxy", t40_detail)

	# T41 — minimap landmark markers (P·F·H·C·S·M·L·A) + smartphone 빠른 이동 reaches all 6 new landmarks
	var mm41 = main.hud.minimap
	var mm_letters := {}
	var mm_mark_ok41 := false
	if mm41 != null:
		mm41._update_markers()
		for lm41 in mm41.landmark_px:
			mm_letters[String((lm41 as Dictionary)["letter"])] = true
		mm_mark_ok41 = int(mm41.marker_counts.get("landmarks", 0)) >= 6 and mm_letters.has("F") and mm_letters.has("H") and mm_letters.has("C") and mm_letters.has("S") and mm_letters.has("M") and mm_letters.has("A") and mm_letters.has("L")
	var ph41 = main.phone
	var travel_grid_ok: bool = ph41 != null and ph41.travel_btns.size() == 10 and ph41.travel_btns.has("fire") and ph41.travel_btns.has("hospital") and ph41.travel_btns.has("city") and ph41.travel_btns.has("mall") and ph41.travel_btns.has("museum") and ph41.travel_btns.has("apartment")
	var travel_keys41 := ["fire", "hospital", "city", "mall", "museum", "apartment"]
	var travel_ok41 := 0
	var travel_detail41 := ""
	for k41 in travel_keys41:
		var ok41: bool = main.quick_travel(k41)
		await _wait(0.72)
		var want41: Vector3 = main.QUICK_TRAVEL[k41]["pos"]
		var dd41: float = Vector2(main.player.global_position.x - want41.x, main.player.global_position.z - want41.z).length()
		var k_ok41: bool = ok41 and main.last_travel_key == k41 and dd41 < 3.0 and absf(main.player.global_position.y - want41.y) < 1.2
		# destination must not be inside any landmark building
		var inside41 := false
		for br41 in main.world.building_rects:
			if (br41 as Rect2).has_point(Vector2(main.player.global_position.x, main.player.global_position.z)):
				inside41 = true
				break
		if k_ok41 and not inside41:
			travel_ok41 += 1
		travel_detail41 += "%s:%.1fm/%s%s " % [k41, dd41, str(k_ok41), (" IN_BUILDING" if inside41 else "")]
		await _wait(0.25)
	var t41_ok: bool = mm_mark_ok41 and travel_grid_ok and travel_ok41 == travel_keys41.size()
	var t41_detail := "minimap_landmarks=%d letters=%s | travel_buttons=%d quick_travel %d/%d: %s" % [int(mm41.marker_counts.get("landmarks", 0)) if mm41 != null else 0, str(mm_letters.keys()), ph41.travel_btns.size() if ph41 != null else 0, travel_ok41, travel_keys41.size(), travel_detail41]
	_check(t41_ok, "T41 landmark_markers_quick_travel", t41_detail)

	# T42 — night emissive & sign backlight (day 0 → night > 0) + render budget guard
	main.env_ctrl.select("day")
	await _wait(1.7)
	var w42 = main.world
	var sign_day42 := 0.0
	var signs_loaded42 := 0
	for sr42 in w42.sign_mats:
		var sm42: StandardMaterial3D = (sr42 as Dictionary)["mat"]
		sign_day42 = maxf(sign_day42, sm42.emission_energy_multiplier)
		if bool((sr42 as Dictionary).get("tex_ok", false)):
			signs_loaded42 += 1
	var em_day42 := 0.0
	for em42 in w42.emissive_mats:
		em_day42 = maxf(em_day42, ((em42 as Dictionary)["mat"] as StandardMaterial3D).emission_energy_multiplier)
	main.env_ctrl.select("night")
	await _wait(1.8)
	var sign_night42 := 0.0
	for sr43 in w42.sign_mats:
		sign_night42 = maxf(sign_night42, ((sr43 as Dictionary)["mat"] as StandardMaterial3D).emission_energy_multiplier)
	var em_night42 := 0.0
	for em43 in w42.emissive_mats:
		em_night42 = maxf(em_night42, ((em43 as Dictionary)["mat"] as StandardMaterial3D).emission_energy_multiplier)
	main.env_ctrl.select("day")
	await _wait(1.7)
	var mesh_inst42 := 0
	var tris42 := 0
	for mi42 in main.find_children("*", "MeshInstance3D", true, false):
		var m42: Mesh = mi42.mesh
		if m42 == null:
			continue
		mesh_inst42 += 1
		tris42 += _mesh_tris(m42)
	var mm_tris42 := 0
	for mmi42 in main.find_children("*", "MultiMeshInstance3D", true, false):
		var mm42: MultiMeshInstance3D = mmi42
		if mm42.multimesh != null and mm42.multimesh.mesh != null:
			mm_tris42 += _mesh_tris(mm42.multimesh.mesh) * mm42.multimesh.instance_count
	var total_tris42 := tris42 + mm_tris42
	var budget_ok42: bool = total_tris42 <= 5200000 and mesh_inst42 <= 3200 and mm_tris42 <= 1900000
	var sign_stack_ok42: bool = int(w42.sign_count) >= 28 and w42.sign_mats.size() > 0 and signs_loaded42 == w42.sign_mats.size()
	var t42_ok: bool = sign_day42 == 0.0 and em_day42 == 0.0 and sign_night42 >= 0.9 and em_night42 > 0.2 and sign_stack_ok42 and budget_ok42
	var t42_detail := "signs=%d loaded=%d/%d energy day=%.2f→night=%.2f | tevy emissive mats=%d energy day=%.2f→night=%.2f | budget: mesh_instances=%d triangles=%d multimesh_triangles=%d total=%d (limit 5.2M / 3200 / 1.9M)" % [int(w42.sign_count), signs_loaded42, w42.sign_mats.size(), sign_day42, sign_night42, w42.emissive_mats.size(), em_day42, em_night42, mesh_inst42, tris42, mm_tris42, total_tris42]
	_check(t42_ok, "T42 signs_night_emissive_render_budget", t42_detail)

	# T43 — overpass deck & T-piers share ONE centerline (straight over the median z=0): every pier has deck above
	# (physics ray), piers + 10.4 m caps stay inside the median (|z|<=6), deck never overhangs the carriageways,
	# and the ring lamps are charcoal poles (no white needles).
	var w43 = main.world
	var pil_n43 := 0
	var pil_bad43 := 0
	var lane_block43 := 0
	var deck_above43 := 0
	var space43: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for pp43 in w43.pillar_positions:
		pil_n43 += 1
		var pv43: Vector3 = pp43
		if absf(pv43.z - w43._ov_z(pv43.x)) > 0.01:
			pil_bad43 += 1
		if absf(pv43.z) + 5.2 > 6.0 + 0.01:
			lane_block43 += 1
		var q43 := PhysicsRayQueryParameters3D.create(Vector3(pv43.x, 25.0, pv43.z), Vector3(pv43.x, 0.3, pv43.z), 1)
		var h43: Dictionary = space43.intersect_ray(q43)
		if not h43.is_empty():
			var hy43: float = (h43["position"] as Vector3).y
			var expect43: float = w43._ov_h(pv43.x) + 0.05
			if hy43 >= expect43 - 0.95 and hy43 <= expect43 + 0.15:
				deck_above43 += 1
	var deck_overhang43 := 0
	for target_x43 in [-250.0, -150.0, -60.0, 0.0, 60.0, 150.0, 250.0]:
		for mi43 in w43.overpass_root.find_children("*", "MeshInstance3D", true, false):
			var mm43: Mesh = (mi43 as MeshInstance3D).mesh
			if mm43 == null:
				continue
			for si43 in mm43.get_surface_count():
				var arrs43 = mm43.surface_get_arrays(si43)
				if arrs43.size() <= Mesh.ARRAY_VERTEX or arrs43[Mesh.ARRAY_VERTEX] == null:
					continue
				for v43 in (arrs43[Mesh.ARRAY_VERTEX] as PackedVector3Array):
					var gv43: Vector3 = (mi43 as MeshInstance3D).transform * v43
					if absf(gv43.x - target_x43) < 1.3 and gv43.y > 3.0 and absf(gv43.z) > 6.02:
						deck_overhang43 += 1
	var pillars_ok43: bool = pil_n43 >= 30 and pil_bad43 == 0 and lane_block43 == 0 and deck_above43 == pil_n43 and deck_overhang43 == 0
	var lamps_ok43: bool = int(w43.lamp_multimesh_count) >= 60 and w43.lamp_points.size() >= 120
	var t43_ok: bool = pillars_ok43 and lamps_ok43
	var t43_detail := "pillars=%d deck_above_pier=%d off_center=%d lane_blocking_caps=%d deck_overhang_verts=%d | lamps mm=%d anchors=%d poles=charcoal(%s)" % [pil_n43, deck_above43, pil_bad43, lane_block43, deck_overhang43, int(w43.lamp_multimesh_count), w43.lamp_points.size(), str(w43.LAMP_POLE_DARK)]
	_check(t43_ok, "T43 overpass_deck_pier_alignment", t43_detail)

	# T44 — v0.6.0 NO added fake lens boxes: every vehicle / traffic car drives its GLB's OWN lamp materials
	# (day 0 → night on → brake brighter already in T37) + HUD pill separation + street-detail pass coverage
	var lamp_models44 := 0
	var lamp_ok44 := 0
	var lamp_mats44 := 0
	for v44 in main.vehicles:
		lamp_mats44 += v44.head_mats.size() + v44.tail_mats.size()
		if v44.get("head_lenses") == null and v44.get("tail_lenses") == null and v44.head_mats.size() + v44.tail_mats.size() > 0:
			lamp_ok44 += 1
	for t44 in main.traffic:
		lamp_mats44 += t44.head_mats.size() + t44.tail_mats.size()
		if t44.get("head_mat") == null and t44.get("tail_mat") == null and t44.head_mats.size() + t44.tail_mats.size() > 0:
			lamp_ok44 += 1
	var lamp_total44: int = main.vehicles.size() + main.traffic.size()
	main.set_process(false)   # freeze main._process so its HUD push (set_speed(-1) on foot) cannot overwrite the probe
	main.hud.set_interact("하차 · E")
	main.hud.set_speed(23.0)
	await _wait(0.15)
	var sr44: Rect2 = main.hud.speed_label.get_global_rect()
	var pr44: Rect2 = main.hud.prompt_label.get_global_rect()
	var sb_s44: StyleBox = main.hud.speed_label.get_theme_stylebox("normal")
	var sb_p44: StyleBox = main.hud.prompt_label.get_theme_stylebox("normal")
	var hud_pill_ok44: bool = main.hud.speed_label.visible and main.hud.prompt_label.visible and main.hud.speed_label.text == "23 km/h" and sb_s44 is StyleBoxFlat and sb_p44 is StyleBoxFlat and (sb_s44 as StyleBoxFlat).bg_color.a >= 0.8 and pr44.end.y <= sr44.position.y - 4.0 and sr44.size.x <= 200.0
	main.hud.set_interact("")
	main.hud.set_speed(-1.0)
	await _wait(0.1)
	var hud_hide_ok44: bool = not main.hud.speed_label.visible and not main.hud.prompt_label.visible
	main.set_process(true)
	var detail_ok44: bool = int(w43.detail_tree_count) >= 20 and int(w43.bus_stop_count) == 5 and w43.lamp_points.size() >= 120
	var t44_ok: bool = lamp_ok44 == lamp_total44 and lamp_total44 >= 60 and lamp_mats44 >= 60 and hud_pill_ok44 and hud_hide_ok44 and detail_ok44
	var t44_detail := "own_lamp_material_models=%d/%d lamp_mats=%d fake_lens_props=0 | hud prompt_rect=%s speed_rect=%s gap=%.1f styled=%s hide_when_empty=%s | detail: extra_trees=%d bus_stops=%d" % [lamp_ok44, lamp_total44, lamp_mats44, str(pr44), str(sr44), sr44.position.y - pr44.end.y, str(hud_pill_ok44), str(hud_hide_ok44), int(w43.detail_tree_count), int(w43.bus_stop_count)]
	_check(t44_ok, "T44 own_lamp_materials_hud_pills_street_detail", t44_detail)

	# ================= v0.6.0 tests =================
	# T45 — every ground vehicle (player fleet, parked, catalog, traffic) and the helicopter has a real door_* pivot;
	# no retired door-less model remains; the two fire engines are drivable and boarding-capable
	var t45_ok := false
	var t45_detail := ""
	var v45_door := 0
	var v45_bad := ""
	for v45 in main.vehicles:
		if v45.has_method("has_driver_door") and v45.has_driver_door():
			v45_door += 1
		else:
			v45_bad += String(v45.model_path).get_file() + " "
	var t45_traffic_door := 0
	for t45 in main.traffic:
		if t45.door_pivot != null:
			t45_traffic_door += 1
	var h45_door := 0
	for h45 in main.helicopters:
		if is_instance_valid(h45) and h45.has_driver_door():
			h45_door += 1
	var retired := ["police_bw", "police_suv", "police_futuristic", "sports_bluehour", "sports_broadside", "sports_longnote", "sports_quickstep", "sports_skipjack", "sports_windshift", "tevy_hatchback", "tevy_suv", "tevy_pickup", "tevy_van", "tevy_bus.glb", "tevy_taxi_yellow", "storefront_module"]
	var retired_hits := 0
	for f45 in DirAccess.get_files_at("res://assets/models/vehicles"):
		for r45 in retired:
			if r45 != "storefront_module" and f45.begins_with(r45):
				retired_hits += 1
	var cat45_door := 0
	for e45 in main.vehicle_catalog:
		var e45p: String = "res://assets/models/" + String(e45["model"])
		var any45: bool = false
		for v45b in main.vehicles:
			if String(v45b.model_path) == e45p and v45b.has_driver_door():
				any45 = true
				break
		if any45:
			cat45_door += 1
	var fire45: Array = []
	for v45c in main.vehicles:
		if String(v45c.model_path).contains("tevy_fire_engine") and not main.summoned_vehicles.has(v45c):
			fire45.append(v45c)
	var fire45_ok: bool = fire45.size() == 2 and fire45[0].has_driver_door() and fire45[1].has_driver_door()
	var storefront45: int = main.find_children("*Storefront*", "Node3D", true, false).size()
	for mi45 in main.find_children("*", "MeshInstance3D", true, false):
		if String(mi45.name).to_lower().contains("storefront"):
			storefront45 += 1
	t45_ok = v45_door == main.vehicles.size() and t45_traffic_door == main.traffic.size() and h45_door == main.helicopters.size() and retired_hits == 0 and cat45_door == main.vehicle_catalog.size() and fire45_ok and storefront45 == 0
	t45_detail = "vehicles_with_door=%d/%d traffic_with_door=%d/%d helis_with_door=%d | catalog_door=%d/%d | retired_model_files=%d storefront_nodes=%d | fire_engines=%d drivable=%s bad=[%s]" % [v45_door, main.vehicles.size(), t45_traffic_door, main.traffic.size(), h45_door, cat45_door, main.vehicle_catalog.size(), retired_hits, storefront45, fire45.size(), str(fire45_ok), v45_bad]
	_check(t45_ok, "T45 all_vehicles_have_real_door_nodes", t45_detail)

	# T46 — driver door 0° → > 40° → 0° during enter & exit + door_open.wav / door_close.wav play counters
	main.player.revive_full()
	await _wait(0.2)
	var dv46 = null
	for v46 in main.vehicles:
		if String(v46.model_path).contains("tevy_sedan") and v46.has_driver_door():
			dv46 = v46
			break
	if dv46 == null:
		for v46 in main.vehicles:
			if v46.has_driver_door():
				dv46 = v46
				break
	var t46_ok := false
	var t46_detail := "no door vehicle"
	if dv46 != null:
		# keep officers / traffic away so the T46 tap cannot be hijacked by another interact target
		for o46 in main.officers:
			o46.reset_to_home()
		main.player.global_position = dv46.global_position + dv46.global_transform.basis.x * 2.4 + Vector3(0.0, 0.4, 0.0)
		main.player.velocity = Vector3.ZERO
		main.player.in_vehicle_cooldown = 0.0
		await _wait(0.25)
		var it46 = main._find_interact()
		var near_ok46: bool = String(it46["kind"]) == "vehicle" and it46["target"] == dv46
		var sm46 = main.sound
		var o0: int = int(sm46.play_count.get("door_open", 0))
		var c0: int = int(sm46.play_count.get("door_close", 0))
		var oc0: int = dv46.door_open_count
		var cc0: int = dv46.door_close_count
		var a0: float = absf(dv46.door_angle_deg)
		main.handle_interact(main.player)
		var max_in := 0.0
		var tt46 := 0.0
		while tt46 < 0.9 and main.player.driving != dv46:
			max_in = maxf(max_in, absf(dv46.door_angle_deg))
			await _wait(0.03)
			tt46 += 0.03
		# during the closing tween keep sampling, then wait for it to finish
		for k46 in 14:
			max_in = maxf(max_in, absf(dv46.door_angle_deg))
			await _wait(0.03)
		var seated46: bool = main.player.driving == dv46
		var closed_after_enter: float = absf(dv46.door_angle_deg)
		await _wait(0.2)
		main.handle_interact(main.player)
		var max_out := 0.0
		tt46 = 0.0
		while tt46 < 0.9 and main.player.driving == dv46:
			max_out = maxf(max_out, absf(dv46.door_angle_deg))
			await _wait(0.03)
			tt46 += 0.03
		for k46b in 14:
			max_out = maxf(max_out, absf(dv46.door_angle_deg))
			await _wait(0.03)
		var out46: bool = main.player.driving == null
		var closed_after_exit: float = absf(dv46.door_angle_deg)
		var so46: int = int(sm46.play_count.get("door_open", 0)) - o0
		var sc46: int = int(sm46.play_count.get("door_close", 0)) - c0
		t46_ok = near_ok46 and seated46 and out46 and max_in > 40.0 and max_in <= 62.0 and closed_after_enter < 2.0 and max_out > 40.0 and closed_after_exit < 2.0 and dv46.door_open_count == oc0 + 2 and dv46.door_close_count == cc0 + 2 and so46 == 2 and sc46 == 2 and dv46.door_name != ""
		t46_detail = "near=%s door=%s model=%s | enter: max_angle=%.1f closed=%.2f seated=%s | exit: max_angle=%.1f closed=%.2f out=%s | door_open.wav +%d door_close.wav +%d | open/close counts %d/%d" % [str(near_ok46), String(dv46.door_name), String(dv46.model_path).get_file(), max_in, closed_after_enter, str(seated46), max_out, closed_after_exit, str(out46), so46, sc46, dv46.door_open_count, dv46.door_close_count]
	_check(t46_ok, "T46 door_open_close_tween_and_sound", t46_detail)
	main.player.revive_full()
	await _wait(0.2)

	# T47 — real ScreenTouch on the HUD mini-map opens the large map overlay (game buttons hidden), Korean landmark labels
	# are listed, a landmark marker tap quick-travels there and closes the map; ✕ and backdrop tap also close
	main.env_ctrl.select("day")
	var mm47 = main.hud.minimap
	var bm47 = main.hud.big_map
	var t47_ok := false
	var t47_detail := "no big map"
	if mm47 != null and bm47 != null:
		main.player.revive_full()
		await _wait(0.2)
		var mc47: Vector2 = mm47.get_global_rect().get_center()
		await _tap_point(mc47, 31)
		await _wait(0.15)
		var opened47: bool = main.hud.map_open and bm47.is_open and bm47.visible
		var hidden47: bool = main.hud.joystick != null and (not main.hud.joystick.visible) and (not main.hud.crosshair.visible)
		var labels47 := ""
		for it47 in bm47._label_items:
			labels47 += String((it47 as Dictionary)["label"]) + "|"
		var want_labels := ["경찰서", "소방서", "병원", "시청", "쇼핑몰", "박물관", "도서관", "아파트 단지", "센트럴 파크", "해변 부두"]
		var lab_ok47 := true
		for wl47 in want_labels:
			if not labels47.contains(wl47 + "|"):
				lab_ok47 = false
		var letters47 := ""
		for it47b in bm47._label_items:
			letters47 += String((it47b as Dictionary)["letter"])
		var let_ok47: bool = true
		for wc47 in ["P", "F", "H", "C", "S", "M", "L", "A"]:
			if not letters47.contains(wc47):
				let_ok47 = false
		# traffic dots are drawn from main.traffic (>= 28) & officers (>= 2) & helis (>= 2) — verify live sources exist
		var live_ok47: bool = main.traffic.size() >= 28 and main.officers.size() >= 2 and main.helicopters.size() >= 2
		# tap the 소방서 marker → closes + quick-travels to "fire"
		var fire_rect47 := Rect2()
		for a47 in bm47.hit_areas:
			if String((a47 as Dictionary)["key"]) == "fire":
				fire_rect47 = (a47 as Dictionary)["rect"]
		var before47: int = main.quick_travel_count
		await _tap_point(fire_rect47.get_center(), 32)
		await _wait(1.0)
		var want47: Vector3 = main.QUICK_TRAVEL["fire"]["pos"]
		var dd47: float = Vector2(main.player.global_position.x - want47.x, main.player.global_position.z - want47.z).length()
		var travel_ok47: bool = main.last_travel_key == "fire" and main.quick_travel_count == before47 + 1 and dd47 < 3.0
		var closed47: bool = (not main.hud.map_open) and (not bm47.is_open)
		var restored47: bool = main.hud.joystick == null or main.hud.joystick.visible
		# reopen → ✕ button closes
		await _tap_point(mc47, 33)
		await _wait(0.15)
		var reopened47: bool = bm47.is_open
		await _tap_point(bm47.close_rect.get_center(), 34)
		await _wait(0.15)
		var x_closed47: bool = not bm47.is_open
		# reopen → backdrop (top-left corner) tap closes
		await _tap_point(mc47, 35)
		await _wait(0.15)
		await _tap_point(Vector2(6.0, 6.0), 36)
		await _wait(0.15)
		var bg_closed47: bool = (not bm47.is_open) and (not main.hud.map_open)
		t47_ok = opened47 and hidden47 and lab_ok47 and let_ok47 and live_ok47 and travel_ok47 and closed47 and restored47 and reopened47 and x_closed47 and bg_closed47
		t47_detail = "tap_open=%s buttons_hidden=%s | labels_ko=%s letters(P..A)=%s live_dots(traffic=%d officers=%d helis=%d)=%s | tap_marker_fire: travel=%s dist=%.1fm closed=%s controls_restored=%s | reopen=%s close_btn=%s backdrop=%s" % [str(opened47), str(hidden47), str(lab_ok47), str(let_ok47), main.traffic.size(), main.officers.size(), main.helicopters.size(), str(live_ok47), str(travel_ok47), dd47, str(closed47), str(restored47), str(reopened47), str(x_closed47), str(bg_closed47)]
	_check(t47_ok, "T47 minimap_tap_bigmap_marker_quick_travel", t47_detail)
	await _wait(0.2)

	# T48 — street detail: crosswalks / stop lines / lane arrows at the 4 junctions + both apartment gates, hydrants,
	# mailboxes, pedestrian signals, direction signs, glowing bollards; prop-vs-road+crosswalk intrusion == 0
	var w48 = main.world
	# junction asphalt: a slab under each junction centre with the asphalt material at ROAD_Y top
	var junc_ok48 := 0
	for xc48 in w48.CROSS_XS:
		for g48 in w48.geo_root.get_children():
			if not (g48 is MeshInstance3D):
				continue
			var mi48: MeshInstance3D = g48
			if not (mi48.mesh is BoxMesh) or mi48.material_override != w48.mat_asphalt:
				continue
			var sz48: Vector3 = (mi48.mesh as BoxMesh).size
			var lo48: Vector2 = Vector2(mi48.position.x - sz48.x * 0.5, mi48.position.z - sz48.z * 0.5)
			var hi48: Vector2 = lo48 + Vector2(sz48.x, sz48.z)
			var top48: float = mi48.position.y + sz48.y * 0.5
			if lo48.x <= xc48 - 5.9 and hi48.x >= xc48 + 5.9 and lo48.y <= -14.9 and hi48.y >= 14.9 and absf(top48 - 0.05) < 0.02:
				junc_ok48 += 1
				break
	var sd48: Dictionary = w48.street_detail
	var detail_counts_ok48: bool = int(sd48.get("hydrants", 0)) >= 6 and int(sd48.get("mailboxes", 0)) >= 3 and int(sd48.get("walk_signals", 0)) >= 8 and int(sd48.get("direction_signs", 0)) >= 6 and int(sd48.get("glow_bollards", 0)) >= 10 and int(sd48.get("gate_crosswalks", 0)) == 2 and int(sd48.get("lane_arrows", 0)) >= 24 and int(sd48.get("hedges", 0)) >= 40 and int(sd48.get("shrubs", 0)) >= 12
	var intr48: int = int(w48.road_prop_intrusion_count)
	var cw48: int = w48.crosswalk_rects.size()
	var t48_ok: bool = junc_ok48 == w48.CROSS_XS.size() and detail_counts_ok48 and intr48 == 0 and cw48 >= 16 and w48.prop_records.size() >= 60
	var t48_detail := "junction_asphalt=%d/%d | crosswalks=%d rects | hydrants=%d mailboxes=%d walk_signals=%d dir_signs=%d glow_bollards=%d gate_crosswalks=%d lane_arrows=%d hedges=%d shrubs=%d | prop_records=%d road_prop_intrusion=%d" % [junc_ok48, w48.CROSS_XS.size(), cw48, int(sd48.get("hydrants", 0)), int(sd48.get("mailboxes", 0)), int(sd48.get("walk_signals", 0)), int(sd48.get("direction_signs", 0)), int(sd48.get("glow_bollards", 0)), int(sd48.get("gate_crosswalks", 0)), int(sd48.get("lane_arrows", 0)), int(sd48.get("hedges", 0)), int(sd48.get("shrubs", 0)), w48.prop_records.size(), intr48]
	_check(t48_ok, "T48 street_detail_and_zero_road_intrusion", t48_detail)

	# T49 — crisp visuals: PBR ground textures (albedo+normal+rough), sky shader + grade, 220 m 4-split shadows, outer shadows
	var en49 = main.env_ctrl
	var pbr49: bool = w48.mat_asphalt.albedo_texture != null and w48.mat_asphalt.normal_texture != null and w48.mat_asphalt.roughness_texture != null and w48.mat_pavers.albedo_texture != null and w48.mat_pavers.normal_texture != null and w48.mat_pavers.roughness_texture != null and w48.mat_grass.albedo_texture != null and w48.mat_grass.normal_texture != null and w48.mat_grass.roughness_texture != null and w48.mat_grass.uv1_triplanar and w48.mat_asphalt.uv1_triplanar
	var sun49 = en49.sun
	# v0.7.0: shadow range re-balanced 220 m -> 160 m for frame rate (T56 checks the 150-170 m window)
	var shadow49: bool = sun49.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS and sun49.directional_shadow_max_distance >= 150.0 and sun49.directional_shadow_max_distance <= 170.0 and sun49.shadow_bias <= 0.05 and sun49.shadow_normal_bias >= 0.6 and sun49.shadow_normal_bias <= 1.0
	var proj_shadow_size: int = int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 0))
	var outer_cast49 := 0
	var outer_total49 := 0
	for mmi49 in main.find_children("Outer_*", "MultiMeshInstance3D", true, false):
		outer_total49 += 1
		if (mmi49 as MultiMeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			outer_cast49 += 1
	var env49 = en49.env
	var grade49: bool = env49.tonemap_mode == Environment.TONE_MAPPER_ACES and env49.adjustment_enabled and env49.adjustment_contrast >= 1.10 and env49.adjustment_contrast <= 1.15 and env49.adjustment_saturation >= 1.15 and env49.adjustment_saturation <= 1.22 and env49.fog_mode == Environment.FOG_MODE_DEPTH and env49.fog_depth_begin >= 70.0
	# v0.7.0: real Poly Haven HDRI panorama sky (PanoramaSkyMaterial) instead of the v0.6 procedural shader
	var sky49: bool = en49.sky_mat is PanoramaSkyMaterial and en49.sky != null and en49.sky.sky_material == en49.sky_mat and en49.env.background_mode == Environment.BG_SKY and (en49.sky_mat as PanoramaSkyMaterial).panorama != null
	# sky reacts to time of day (preset switch swaps the HDRI panorama)
	var day_top = (en49.sky_mat as PanoramaSkyMaterial).panorama
	main.env_ctrl.select("sunset")
	await _wait(1.65)
	var sun_top = (en49.sky_mat as PanoramaSkyMaterial).panorama
	main.env_ctrl.select("day")
	await _wait(1.65)
	var sky_anim49: bool = day_top != sun_top
	# wind streak node must stay hidden on foot (the old white rod at screen centre)
	var rod49: bool = main.player.wind_streaks != null and (not main.player.wind_streaks.visible) and (not main.player.wind_streaks.emitting)
	var t49_ok: bool = pbr49 and shadow49 and proj_shadow_size >= 2048 and outer_total49 > 0 and outer_cast49 == outer_total49 and grade49 and sky49 and sky_anim49 and rod49
	var t49_detail := "pbr(asphalt/pavers/grass albedo+normal+rough)=%s | sun: splits=%d max_dist=%.0f bias=%.3f normal_bias=%.2f proj_size=%d outer_cast=%d/%d | grade: ACES=%s contrast=%.2f saturation=%.2f fog=%s begin=%.0f | sky_hdri_pano=%s anim=%s | wind_streak_rod_hidden=%s" % [str(pbr49), sun49.directional_shadow_mode, sun49.directional_shadow_max_distance, sun49.shadow_bias, sun49.shadow_normal_bias, proj_shadow_size, outer_cast49, outer_total49, str(env49.tonemap_mode == Environment.TONE_MAPPER_ACES), env49.adjustment_contrast, env49.adjustment_saturation, str(env49.fog_mode == Environment.FOG_MODE_DEPTH), env49.fog_depth_begin, str(sky49), str(sky_anim49), str(rod49)]
	_check(t49_ok, "T49 pbr_textures_sky_grade_shadows", t49_detail)

	# T50 — HELLO MALL wide box store (47x30x15.5 m, no road overlap), Pretendard Black banners/signs loaded, bus stop signs
	var mall50: Dictionary = w48.mall_info
	var mall_ok50 := false
	var mall_detail50 := "missing"
	if not mall50.is_empty():
		var mr50: Rect2 = mall50["rect"]
		var road_hit50 := 0
		for rr50 in w48.road_rects:
			var it50: Rect2 = mr50.intersection(rr50 as Rect2)
			if it50.size.x > 0.05 and it50.size.y > 0.05:
				road_hit50 += 1
		var bkeys50: Array = mall50["banners"]
		var b_ok50 := 0
		for bm50 in w48.sign_mats:
			if bkeys50.has(String((bm50 as Dictionary)["key"])) and bool((bm50 as Dictionary).get("tex_ok", false)):
				b_ok50 += 1
		var dir_ok50 := 0
		for dm50 in ["dir_city", "dir_hospital", "dir_fire", "dir_beach", "dir_apt", "dir_police"]:
			for sr50 in w48.sign_mats:
				if String((sr50 as Dictionary)["key"]) == dm50 and bool((sr50 as Dictionary).get("tex_ok", false)):
					dir_ok50 += 1
		var glass_night50: bool = (mall50["glass_mat"] as StandardMaterial3D).emission_enabled
		var font50: bool = ResourceLoader.exists("res://assets/fonts/Pretendard-Black.otf") and ResourceLoader.exists("res://assets/fonts/Pretendard-ExtraBold.otf")
		# bus stop: open side faces the road (south shelters turned 180°, north shelters 0°) & labels are single-sided pairs
		var bus50: Object = w48.get_node_or_null("Furniture/BusStop")
		var bus_ok50: bool = int(w48.bus_stop_count) == 5
		mall_ok50 = float(mall50["w"]) >= 44.0 and float(mall50["w"]) <= 68.0 and float(mall50["d"]) >= 28.0 and float(mall50["d"]) <= 28.0 + 8.5 and float(mall50["h"]) >= 14.0 and float(mall50["h"]) <= 18.0 and road_hit50 == 0 and b_ok50 == bkeys50.size() and dir_ok50 == 6 and glass_night50 and font50 and bus_ok50
		mall_detail50 = "mall %.1fx%.1fx%.1f m road_overlap=%d | banners_loaded=%d/%d dir_signs_loaded=%d/6 night_glass=%s font(Black+ExtraBold)=%s bus_stops=%d" % [float(mall50["w"]), float(mall50["d"]), float(mall50["h"]), road_hit50, b_ok50, bkeys50.size(), dir_ok50, str(glass_night50), str(font50), int(w48.bus_stop_count)]
	_check(mall_ok50, "T50 hello_mall_wide_box_banners_typography", mall_detail50)

	# T51 — third-person camera-centre shooting + crosshair + citizen/police hit reactions (down 85°, wanted +1, respawn)
	var t51_ok := false
	var t51_detail := ""
	main.player.revive_full()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	for o51 in main.officers:
		o51.reset_to_home()
	await _wait(0.2)
	# crosshair visible on foot, hidden while phone open
	await _wait(0.12)
	var ch_vis51: bool = main.hud.crosshair != null and main.hud.crosshair.visible
	main.hud.set_phone_open(true)
	await _wait(0.12)
	var ch_hide_phone51: bool = not main.hud.crosshair.visible
	main.hud.set_phone_open(false)
	await _wait(0.12)
	# citizen placed 6 m in front of the spawn spot (same geometry as T4)
	var ped51 = null
	for p51 in main.pedestrians:
		if is_instance_valid(p51) and not p51.down:
			ped51 = p51
			break
	var ppos51: Vector3 = main.player.global_position
	var tgt51: Vector3 = ppos51 + Vector3(0.0, 0.0, 6.0)
	ped51.global_position = tgt51
	ped51.points = [tgt51, tgt51 + Vector3(0.0, 0.0, 0.05)]
	ped51.idx = 1
	ped51.wait = 5.0
	ped51._home = tgt51
	ped51.speed = 0.0
	var dvec51: Vector3 = tgt51 - ppos51
	main.player.yaw = atan2(-dvec51.x, -dvec51.z)
	main.player.pitch = 0.0
	await _wait(0.4)
	var cam51 = main.player.cam
	var cam_dir51: Vector3 = -cam51.global_transform.basis.z
	var cam_org51: Vector3 = cam51.global_position
	var hits0_51: int = main.player.hits_landed
	var want0_51: int = main.wanted
	var hc0_51: int = ped51.hit_count
	main.player.fire_cd = 0.0
	main.player._fire()
	var tgt_dir51: Vector3 = (main.player.last_shot_target - cam_org51).normalized()
	var tdir_dot51: float = tgt_dir51.dot(cam_dir51)
	var mdir51: Vector3 = main.player.last_shot_dir
	var to_tgt51: Vector3 = (main.player.last_shot_target - main.player.rig.muzzle_world()).normalized()
	var muzzle_dot51: float = mdir51.dot(to_tgt51)
	await _wait(0.12)
	var hit51: bool = ped51.hit_count == hc0_51 + 1 and main.player.hits_landed == hits0_51 + 1 and main.wanted == want0_51 + 1
	var hm_ok51: bool = main.hud.hitmarker_count >= 1
	# second hit → down (85° fall) and wanted +1 again
	var want1_51: int = main.wanted
	ped51.take_damage(34.0, ped51.global_position + Vector3(0.0, 1.0, 0.5), main.player)
	await _wait(0.1)
	var fall_deg51: float = rad_to_deg(absf(ped51.rig.rotation.x))
	var fallen51: bool = ped51.down and ped51.is_fallen() and absf(ped51.rig.rotation.x) > deg_to_rad(70.0)
	var down_ok51: bool = ped51.down_count == 1 and ped51.hit_body.collision_layer == 0
	# respawn cleanly (skip the 13 s timer for the test: call the respawn routine directly)
	ped51._respawn()
	await _wait(0.1)
	var respawn51: bool = (not ped51.down) and ped51.hp >= ped51.max_hp - 0.01 and ped51.hit_body.collision_layer == 16 and absf(ped51.rig.rotation.x) < 0.01
	# move the respawned citizen away so the officer shot below has a clear line
	ped51.global_position = Vector3(200.0, 0.18, 340.0)
	ped51.points = [ped51.global_position, ped51.global_position + Vector3(0.0, 0.0, 0.05)]
	ped51.wait = 5.0
	# police still react with take_damage (T4/T9 cover the down path) — verify officer hit via ray too
	var off51 = main.officers[0]
	off51.reset_to_home()
	off51.global_position = tgt51 + Vector3(0.0, 0.3, 0.0)
	off51.velocity = Vector3.ZERO
	off51.patrol_wait = 4.0
	off51.state = 0
	await _wait(0.25)
	var ohp0_51: float = off51.hp
	main.player.fire_cd = 0.0
	main.player._fire()
	await _wait(0.1)
	var police51: bool = off51.hp < ohp0_51
	t51_ok = ch_vis51 and ch_hide_phone51 and hit51 and tdir_dot51 > 0.998 and muzzle_dot51 > 0.995 and hm_ok51 and fallen51 and down_ok51 and respawn51 and police51
	t51_detail = "crosshair_on_foot=%s hidden_phone=%s | cam_centre_dot=%.4f muzzle_dot=%.4f | citizen hit=%s (hits_landed %d→%d wanted %d→%d) hitmarker=%d | down=%s angle=%.0fdeg layer0=%s respawn=%s | police ray hit=%s" % [str(ch_vis51), str(ch_hide_phone51), tdir_dot51, muzzle_dot51, str(hit51), hits0_51, main.player.hits_landed, want0_51, main.wanted, main.hud.hitmarker_count, str(fallen51), fall_deg51, str(down_ok51), str(respawn51), str(police51)]
	_check(t51_ok, "T51 third_person_shooting_crosshair_citizen_down", t51_detail)
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	for o51b in main.officers:
		o51b.reset_to_home()

	# T52 — NPC traffic car boarding (swap): near the car → 탑승 prompt → drivable Vehicle with same model/position,
	# door animation + sound, wanted +1, traffic density kept, exit works
	var t52_ok := false
	var t52_detail := ""
	main.player.revive_full()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	for o52 in main.officers:
		o52.reset_to_home()
	await _wait(0.2)
	var tc52 = main.traffic[0]
	var traffic_n0_52: int = main.traffic.size()
	var nvec0_52: int = main.vehicles.size()
	var pos52: Vector3 = tc52.global_position
	var rot52: float = tc52.rotation.y
	var model52: String = tc52.model_path_s
	# stand right beside the NPC car
	main.player.global_position = pos52 + tc52.global_transform.basis.x * 2.3 + Vector3(0.0, 0.35, 0.0)
	main.player.velocity = Vector3.ZERO
	main.player.in_vehicle_cooldown = 0.0
	await _wait(0.15)
	var it52 = main._find_interact()
	var prompt52: bool = String(it52["kind"]) == "traffic" and it52["target"] == tc52 and String(it52["prompt"]).contains("탑승")
	var sm52 = main.sound
	var so0_52: int = int(sm52.play_count.get("door_open", 0))
	var sc0_52: int = int(sm52.play_count.get("door_close", 0))
	main.handle_interact(main.player)
	var pv52 = main.player.enter_pending
	var max_in52 := 0.0
	var tt52 := 0.0
	while tt52 < 0.9 and main.player.driving == null:
		if pv52 != null and is_instance_valid(pv52):
			max_in52 = maxf(max_in52, absf(pv52.door_angle_deg))
		await _wait(0.03)
		tt52 += 0.03
	for k52 in 14:
		if main.player.driving != null and is_instance_valid(main.player.driving):
			max_in52 = maxf(max_in52, absf(main.player.driving.door_angle_deg))
		await _wait(0.03)
	var veh52 = main.player.driving
	var swapped52: bool = veh52 != null and veh52 != tc52 and is_instance_valid(veh52) and String(veh52.model_path) == model52
	var pos_ok52: bool = false
	if veh52 != null:
		var d52: Vector3 = veh52.global_position - pos52
		d52.y = 0.0
		pos_ok52 = d52.length() < 0.6 and absf(angle_difference(veh52.rotation.y, rot52)) < 0.05
	var wanted52: bool = main.wanted == 1
	var density52: bool = main.traffic.size() == traffic_n0_52 and main.vehicles.size() == nvec0_52 + 1 and (not is_instance_valid(tc52))
	var door52: bool = max_in52 > 40.0 and veh52 != null and veh52.door_open_count == 1 and veh52.door_close_count == 1 and int(sm52.play_count.get("door_open", 0)) == so0_52 + 1 and int(sm52.play_count.get("door_close", 0)) == sc0_52 + 1
	# exit again (door closes, becomes a normal parked drivable car)
	main.handle_interact(main.player)
	await _wait(0.9)
	var exit52: bool = main.player.driving == null and veh52 != null and absf(veh52.door_angle_deg) < 2.0
	var safe52: bool = veh52 != null and veh52.vel_fwd <= 5.0
	t52_ok = prompt52 and swapped52 and pos_ok52 and wanted52 and density52 and door52 and exit52 and safe52
	t52_detail = "prompt=%s swap=%s model=%s pos_ok=%s wanted=%d density(traffic=%d vehicles=%d)=%s | door max_angle=%.1f open=%d close=%d wav +%d/+%d | exit=%s" % [str(prompt52), str(swapped52), String(model52).get_file(), str(pos_ok52), main.wanted, main.traffic.size(), main.vehicles.size(), str(density52), max_in52, (veh52.door_open_count if veh52 != null else -1), (veh52.door_close_count if veh52 != null else -1), int(sm52.play_count.get("door_open", 0)) - so0_52, int(sm52.play_count.get("door_close", 0)) - sc0_52, str(exit52)]
	_check(t52_ok, "T52 npc_traffic_car_boarding_swap", t52_detail)

	# ================= v0.7.0 tests (T53–T63) =================

	# T53 — Poly Haven CC0 HDRI skies (day / sunset / night): 3 HDR panoramas on a PanoramaSkyMaterial,
	# environment driven by the sky (BG_SKY + ambient SKY + reflection SKY), and tone-mapped sky colours are
	# NOT blown-out white: day = blue sky with clouds, sunset = warm horizon + deep blue zenith, night = dark navy.
	var en53 = main.env_ctrl
	main.env_ctrl.select("day")
	await _wait(1.7)
	var hdri_ok53: bool = en53.hdri_ok and en53.hdri_textures.size() == 3 and en53.hdri_textures.has("day") and en53.hdri_textures.has("sunset") and en53.hdri_textures.has("night")
	var size_ok53 := true
	var fmt_ok53 := true
	var img53: Dictionary = {}
	for k53 in ["day", "sunset", "night"]:
		var t53: Texture2D = en53.hdri_textures.get(k53)
		if t53 == null:
			size_ok53 = false
			fmt_ok53 = false
			continue
		var im53: Image = t53.get_image()
		img53[k53] = im53
		var w53: int = t53.get_width()
		var h53: int = t53.get_height()
		if w53 < 1024 or w53 > 2048 or h53 * 2 != w53:
			size_ok53 = false
		var f53: int = im53.get_format() if im53 != null else -1
		if not (f53 == Image.FORMAT_RGBH or f53 == Image.FORMAT_RGBAH or f53 == Image.FORMAT_RGBE9995):
			fmt_ok53 = false
	var pano53: bool = en53.sky_mat is PanoramaSkyMaterial and en53.sky != null and en53.sky.sky_material == en53.sky_mat
	var env53: bool = en53.env.background_mode == Environment.BG_SKY and en53.env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY and en53.env.reflected_light_source == Environment.REFLECTION_SOURCE_SKY and float(en53.env.ambient_light_sky_contribution) >= 0.99
	var day_stats: Dictionary = _sky_stats(img53["day"], float(en53.PRESETS["day"]["sky_energy"]), float(en53.PRESETS["day"]["exposure"]))
	# v0.8.0 real-device 6068: day sky must have NO deep navy pixels in the upper half (bright sky-blue only)
	var navy_n53: int = 0
	var navy_d53: int = 0
	var im53d: Image = img53["day"]
	if im53d != null:
		for yy53 in range(0, int(im53d.get_height() * 0.5), 4):
			for xx53 in range(0, im53d.get_width(), 8):
				var c53: Color = im53d.get_pixel(xx53, yy53)
				navy_n53 += 1
				if c53.r * 0.2126 + c53.g * 0.7152 + c53.b * 0.0722 < 0.16 and c53.b > c53.r * 1.5 and c53.b > c53.g * 1.25:
					navy_d53 += 1
	var navy_frac53: float = float(navy_d53) / float(maxi(navy_n53, 1))
	var day_ok53: bool = float((day_stats["mean"] as Color).b) > float((day_stats["mean"] as Color).r) + 0.03 and float(day_stats["white_frac"]) < 0.12 and float(day_stats["lum"]) > 0.35 and float(day_stats["lum"]) < 0.85 and float(day_stats["top_lum"]) < 0.90 and navy_frac53 < 0.02
	# sunset: select and verify panorama swap + warm horizon pixel / deep blue zenith
	en53.select("sunset")
	await _wait(1.7)
	var pano_sun53: bool = (en53.sky_mat as PanoramaSkyMaterial).panorama == en53.hdri_textures["sunset"]
	var sun_stats: Dictionary = _sky_stats(img53["sunset"], float(en53.PRESETS["sunset"]["sky_energy"]), float(en53.PRESETS["sunset"]["exposure"]))
	var im_sun: Image = img53["sunset"]
	var sun_h_px: Color = im_sun.get_pixel(int(im_sun.get_width() * 0.60), int(im_sun.get_height() * 0.50))
	var sun_h_disp: Color = _sky_display(sun_h_px, float(en53.PRESETS["sunset"]["sky_energy"]), float(en53.PRESETS["sunset"]["exposure"]))
	var sunset_ok53: bool = float((sun_stats["white_frac"])) < 0.10 and float((sun_stats["top"] as Color).b) > float((sun_stats["top"] as Color).r) and float(sun_stats["top_lum"]) < 0.62 and sun_h_disp.r > sun_h_disp.b + 0.02
	# night: dark navy, not white
	en53.select("night")
	await _wait(1.7)
	var pano_ngt53: bool = (en53.sky_mat as PanoramaSkyMaterial).panorama == en53.hdri_textures["night"]
	var ngt_stats: Dictionary = _sky_stats(img53["night"], float(en53.PRESETS["night"]["sky_energy"]), float(en53.PRESETS["night"]["exposure"]))
	var night_ok53: bool = float(ngt_stats["lum"]) < 0.40 and float((ngt_stats["mean"] as Color).b) > float((ngt_stats["mean"] as Color).r) + 0.02 and float(ngt_stats["white_frac"]) < 0.02 and float(ngt_stats["top_lum"]) < 0.38
	# glow threshold >= 1.15 everywhere (whites must not bloom), low fog-on-sky, exposure sane
	var tune_ok53 := true
	for k53b in ["day", "sunset", "night"]:
		var pr53: Dictionary = en53.PRESETS[k53b]
		if float(pr53.get("glow_threshold", 0.0)) < 1.15 or float(pr53.get("sky_haze_affect", 1.0)) > 0.1 or float(pr53.get("exposure", 9.0)) > 1.10:
			tune_ok53 = false
	en53.select("day")
	await _wait(1.7)
	var pano_day53: bool = (en53.sky_mat as PanoramaSkyMaterial).panorama == en53.hdri_textures["day"]
	var t53_ok: bool = hdri_ok53 and size_ok53 and fmt_ok53 and pano53 and env53 and day_ok53 and pano_sun53 and sunset_ok53 and pano_ngt53 and night_ok53 and tune_ok53 and pano_day53
	var t53_detail := "hdri=%s 3x1024x512=%s hdr_fmt=%s panorama=%s bg/amb/refl=SKY(%s) | day: mean=%s top=%s lum=%.2f white=%.1f%% dark_navy=%.2f%% -> %s | sunset: swapped=%s horizon_px=%s top=%s white=%.1f%% -> %s | night: swapped=%s mean=%s top_lum=%.2f white=%.2f%% -> %s | glow_thr>=1.15 & fog_sky_affect<=0.1 & exposure<=1.10=%s" % [str(hdri_ok53), str(size_ok53), str(fmt_ok53), str(pano53), str(env53), str(day_stats["mean"]), str(day_stats["top"]), float(day_stats["lum"]), float(day_stats["white_frac"]) * 100.0, navy_frac53 * 100.0, str(day_ok53), str(pano_sun53), str(sun_h_disp), str(sun_stats["top"]), float(sun_stats["white_frac"]) * 100.0, str(sunset_ok53), str(pano_ngt53), str(ngt_stats["mean"]), float(ngt_stats["top_lum"]), float(ngt_stats["white_frac"]) * 100.0, str(night_ok53), str(tune_ok53)]
	_check(t53_ok, "T53 hdri_sky_day_sunset_night_environment", t53_detail)

	# T54 — anti-shimmer PBR pass: mipmaps on every world texture + 16x anisotropic filter + softened normal strength
	# (0.30-0.55) + fresh emerald grass albedo + MSAA off for frame rate
	var w54 = main.world
	var mats54 := [w54.mat_asphalt, w54.mat_pavers, w54.mat_grass, w54.mat_concrete]
	var aniso54 := true
	var norm54 := true
	var mip54 := true
	var mip_names := ""
	for mm54 in mats54:
		var m54: StandardMaterial3D = mm54
		if m54.texture_filter != BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC:
			aniso54 = false
		if m54.normal_texture != null and (m54.normal_scale < 0.30 or m54.normal_scale > 0.55):
			norm54 = false
		for tex54 in [m54.albedo_texture, m54.normal_texture]:
			if tex54 == null:
				continue
			var im54: Image = (tex54 as Texture2D).get_image()
			var has_mip: bool = im54 != null and im54.has_mipmaps()
			if not has_mip:
				mip54 = false
				mip_names += String((tex54 as Texture2D).resource_path).get_file() + " "
	var aniso_lvl54: int = int(ProjectSettings.get_setting("rendering/textures/default_filters/anisotropic_filtering_level", 0))
	var msaa54: int = int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0))
	# fresh emerald grass: texture mean is green-dominant (G > R + 0.15 and G > B + 0.15, G > 0.45)
	var gimg54: Image = w54.mat_grass.albedo_texture.get_image()
	var gsum54 := Color(0, 0, 0)
	var gn54 := 0
	for gy54 in range(0, gimg54.get_height(), 32):
		for gx54 in range(0, gimg54.get_width(), 32):
			gsum54 += gimg54.get_pixel(gx54, gy54)
			gn54 += 1
	var gmean54 := Color(gsum54.r / float(gn54), gsum54.g / float(gn54), gsum54.b / float(gn54))
	var grass_ok54: bool = gmean54.g > 0.45 and gmean54.g > gmean54.r + 0.15 and gmean54.g > gmean54.b + 0.15 and w54.mat_grass.albedo_color.g >= w54.mat_grass.albedo_color.r
	var t54_ok: bool = aniso54 and norm54 and mip54 and aniso_lvl54 == 4 and msaa54 == 0 and grass_ok54
	var t54_detail := "aniso_filter=%s normal_scale(%.2f/%.2f/%.2f/%.2f)=%s mipmaps=%s%s | project aniso_level=%d msaa_3d=%d | grass mean sRGB=(%d,%d,%d) -> green=%s" % [str(aniso54), w54.mat_asphalt.normal_scale, w54.mat_pavers.normal_scale, w54.mat_grass.normal_scale, w54.mat_concrete.normal_scale, str(norm54), str(mip54), mip_names, aniso_lvl54, msaa54, int(round(gmean54.r * 255.0)), int(round(gmean54.g * 255.0)), int(round(gmean54.b * 255.0)), str(grass_ok54)]
	_check(t54_ok, "T54 pbr_mipmap_aniso_normal_grass_green", t54_detail)

	# T55 — vehicle paint: no #000000 silhouettes — paint albedo minimum value, roughness 0.24-0.42, metallic <= 0.5
	# and sky reflections (REFLECTION_SOURCE_SKY) so the bodywork picks up the HDRI sky
	var paints55 := 0
	var paint_dark55 := 0
	var paint_rough_bad55 := 0
	var paint_metal_bad55 := 0
	var worst55 := 1.0
	var cars55: Array = []
	for v55 in main.vehicles:
		cars55.append(v55)
	for t55 in main.traffic:
		cars55.append(t55)
	for c55 in cars55:
		if not is_instance_valid(c55):
			continue
		for m55 in c55.find_children("*", "MeshInstance3D", true, false):
			var mi55: MeshInstance3D = m55
			if mi55.mesh == null:
				continue
			for si55 in mi55.mesh.get_surface_count():
				var mat55: Material = mi55.get_surface_override_material(si55)
				if mat55 == null:
					mat55 = mi55.mesh.surface_get_material(si55)
				if not (mat55 is StandardMaterial3D):
					continue
				var sm55: StandardMaterial3D = mat55
				var nm55: String = String(sm55.resource_name).to_lower()
				if nm55.contains("paint") and not nm55.contains("rim"):
					paints55 += 1
					var mx55: float = maxf(sm55.albedo_color.r, maxf(sm55.albedo_color.g, sm55.albedo_color.b))
					worst55 = minf(worst55, mx55)
					if mx55 < 0.10:
						paint_dark55 += 1
					if sm55.roughness < 0.24 or sm55.roughness > 0.42:
						paint_rough_bad55 += 1
					if sm55.metallic > 0.50:
						paint_metal_bad55 += 1
	var refl55: bool = en53.env.reflected_light_source == Environment.REFLECTION_SOURCE_SKY
	var t55_ok: bool = paints55 >= 40 and paint_dark55 == 0 and paint_rough_bad55 == 0 and paint_metal_bad55 == 0 and refl55
	var t55_detail := "paint materials=%d darkest_max_channel=%.3f too_dark=%d rough_out_of_0.24-0.42=%d metallic>0.5=%d | reflection_source_sky=%s" % [paints55, worst55, paint_dark55, paint_rough_bad55, paint_metal_bad55, str(refl55)]
	_check(t55_ok, "T55 vehicle_paint_brightness_sky_reflection", t55_detail)

	# T56 — frame-rate pass: OccluderInstance3D boxes (incl. HELLO MALL) + occlusion culling ON, distance culling on
	# props / furniture / outer districts / ring, small props cast no shadows, 160 m shadow range, overpass detail
	var occ_total56: int = 0
	var occ_mall56 := 0
	var occ_node56: Node = w54.get_node_or_null("Occluders")
	if occ_node56 != null:
		for oc56 in occ_node56.get_children():
			if oc56 is OccluderInstance3D and (oc56 as OccluderInstance3D).occluder is BoxOccluder3D:
				occ_total56 += 1
				if String(oc56.get_meta("occ_kind", "")) == "mall":
					occ_mall56 += 1
	var occ_setting56: bool = bool(ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling", false))
	var props_culled56 := 0
	var props_total56 := 0
	var props_shadow_on56 := 0
	for m56 in w54.props_root.find_children("*", "MeshInstance3D", true, false):
		var mi56: MeshInstance3D = m56
		if mi56.mesh == null:
			continue
		props_total56 += 1
		if mi56.visibility_range_end > 0.0 and mi56.visibility_range_end <= 120.0:
			props_culled56 += 1
		if mi56.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			props_shadow_on56 += 1
	var furniture_culled56 := 0
	var furniture_total56 := 0
	var furniture_shadow56 := 0
	for m56b in w54.furniture_root.find_children("*", "MeshInstance3D", true, false):
		var mi56b: MeshInstance3D = m56b
		if mi56b.mesh == null:
			continue
		furniture_total56 += 1
		if mi56b.visibility_range_end > 0.0 and mi56b.visibility_range_end <= 220.0:
			furniture_culled56 += 1
		if mi56b.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			furniture_shadow56 += 1
	var outer_vis_ok56 := true
	var outer_n56 := 0
	for mmi56 in main.find_children("Outer_*", "MultiMeshInstance3D", true, false):
		outer_n56 += 1
		if (mmi56 as MultiMeshInstance3D).visibility_range_end <= 0.0 or (mmi56 as MultiMeshInstance3D).visibility_range_end > 300.0:
			outer_vis_ok56 = false
	var ring_vis_ok56 := true
	for mmi56b in main.find_children("Ring_*", "MultiMeshInstance3D", true, false):
		if (mmi56b as MultiMeshInstance3D).visibility_range_end <= 0.0 or (mmi56b as MultiMeshInstance3D).visibility_range_end > 440.0:
			ring_vis_ok56 = false
	var shadow_dist56: float = en53.sun.directional_shadow_max_distance
	var mesh_count56: int = main.find_children("*", "MeshInstance3D", true, false).size()
	var od56: Dictionary = w54.overpass_detail
	var overpass_mi56: int = w54.overpass_root.find_children("*", "MeshInstance3D", true, false).size()
	var overpass_ok56: bool = int(od56.get("girder_tris", 0)) >= 3000 and int(od56.get("joints", 0)) >= 15 and int(od56.get("posts", 0)) >= 400 and int(od56.get("delineators", 0)) >= 80 and int(od56.get("lamps", 0)) >= 60 and int(od56.get("downlights", 0)) >= 20 and int(od56.get("piers", 0)) >= 30 and overpass_mi56 <= 30
	var t56_ok: bool = occ_total56 >= 100 and occ_mall56 == 1 and occ_setting56 and props_total56 > 100 and props_culled56 == props_total56 and props_shadow_on56 == 0 and furniture_culled56 == furniture_total56 and outer_n56 > 0 and outer_vis_ok56 and ring_vis_ok56 and shadow_dist56 <= 170.0 and int(w54.shadow_off_small_count) >= 500 and int(w54.culled_mesh_count) >= 400 and mesh_count56 <= 3200 and overpass_ok56
	var t56_detail := "occluders=%d (mall=%d) setting_on=%s | props cull=%d/%d cast_on=%d | furniture cull=%d/%d cast_on=%d | outer=%d vis<=300=%s ring vis<=440=%s | shadow_dist=%.0f m shadow_off=%d culled=%d mesh_instances=%d | overpass meshes=%d detail=%s -> %s" % [occ_total56, occ_mall56, str(occ_setting56), props_culled56, props_total56, props_shadow_on56, furniture_culled56, furniture_total56, furniture_shadow56, outer_n56, str(outer_vis_ok56), str(ring_vis_ok56), shadow_dist56, int(w54.shadow_off_small_count), int(w54.culled_mesh_count), mesh_count56, overpass_mi56, str(od56), str(overpass_ok56)]
	_check(t56_ok, "T56 occluders_culling_shadow_optimization_overpass_detail", t56_detail)

	# T57 — vehicle ↔ NPC-car collision: knock-back (pushed), both take damage, crash.wav plays, no ghosting
	main.player.revive_full()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	await _wait(0.2)
	var veh57 = main.vehicles[5]
	var tc57 = main.traffic[0]
	var tc57_pos0: Vector3 = tc57.global_position
	var tc57_rot0: float = tc57.rotation.y
	var tc57_speed0: float = tc57.speed
	var veh57_rot0: float = veh57.rotation.y
	var veh57_pos0: Vector3 = veh57.global_position
	var crash0_57: int = int(main.sound.play_count.get("crash", 0))
	veh57.global_position = Vector3(-110.0, 0.5, 346.0)
	veh57.heading = PI * 0.5
	veh57.rotation.y = PI * 0.5
	veh57.snap_to_ground()
	veh57.vel_fwd = 0.0
	tc57.global_position = Vector3(-102.5, 0.05, 346.0)
	tc57.rotation.y = PI * 0.5
	tc57.speed = 0.0
	tc57.cur_speed = 0.0
	tc57.knock_vel = Vector3.ZERO
	main.player._enter_vehicle_commit(veh57)
	await _wait(0.1)
	veh57.vel_fwd = 15.0
	var max_knock57 := 0.0
	var tt57 := 0.0
	while tt57 < 1.2 and (tc57.hit_count == 0 or tt57 < 0.5):
		max_knock57 = maxf(max_knock57, tc57.knock_vel.length())
		await _wait(0.04)
		tt57 += 0.04
	var knock57: bool = tc57.hit_count >= 1 and tc57.knock_dist > 0.15 and max_knock57 > 0.5
	var dmg57: bool = veh57.hp < 100.0 and tc57.hp < 100.0 and veh57.last_impact_speed > 4.0
	var sfx57: bool = int(main.sound.play_count.get("crash", 0)) > crash0_57
	var stop57: bool = veh57.vel_fwd < 12.0
	var t57_ok: bool = knock57 and dmg57 and sfx57 and stop57
	var t57_detail := "traffic hits=%d knock_dist=%.2f m max_knock_vel=%.1f m/s | hp car=%.0f traffic=%.0f impact=%.1f m/s | crash.wav +%d | car speed 15->%.1f km/h" % [tc57.hit_count, tc57.knock_dist, max_knock57, veh57.hp, tc57.hp, veh57.last_impact_speed, int(main.sound.play_count.get("crash", 0)) - crash0_57, veh57.speed_kmh()]
	_check(t57_ok, "T57 vehicle_collision_knockback_damage_crash_sfx", t57_detail)
	main.player.revive_full()
	# restore the traffic car to its lane & route
	tc57.speed = tc57_speed0
	tc57.global_position = tc57_pos0
	tc57.rotation.y = tc57_rot0
	tc57.cur_speed = 4.0
	tc57.knock_vel = Vector3.ZERO
	tc57.knock_spin = 0.0
	veh57.global_position = veh57_pos0
	veh57.rotation.y = veh57_rot0
	veh57.heading = veh57_rot0
	veh57.vel_fwd = 0.0
	veh57.snap_to_ground()
	await _wait(0.2)

	# T58 — glass shatter: impact >= 8.5 m/s swaps glass materials to the cracked-glass chart, shards burst, sound
	var veh58 = main.vehicles[13]
	veh58.glass_broken = false
	veh58.glass_break_count = 0
	veh58.hp = 100.0
	veh58.destroyed = false
	veh58.fuse_t = -1.0
	var gb0_58: int = int(main.sound.play_count.get("glass_break", 0))
	veh58.apply_impact(Vector3(0.0, 0.0, -6.0), 0.0, 10.0)
	await _wait(0.1)
	var crack58: Texture2D = load("res://assets/textures/glass_crack.png")
	var glass_tex_ok58 := false
	for e58 in veh58.glass_entries:
		var gm58: StandardMaterial3D = (e58 as Dictionary)["mat"]
		if gm58 != null and gm58.albedo_texture == crack58:
			glass_tex_ok58 = true
	var shards58: bool = veh58.shard_particles != null and (veh58.shard_particles.emitting or veh58.shard_particles.is_emitting())
	var t58_ok: bool = veh58.glass_broken and veh58.glass_break_count == 1 and glass_tex_ok58 and veh58.glass_entries.size() >= 1 and shards58 and int(main.sound.play_count.get("glass_break", 0)) == gb0_58 + 1 and veh58.hp < 100.0
	var t58_detail := "broken=%s count=%d glass_surfaces=%d cracked_texture_applied=%s shard_particles=%s glass_break.wav +%d hp=%.0f" % [str(veh58.glass_broken), veh58.glass_break_count, veh58.glass_entries.size(), str(glass_tex_ok58), str(shards58), int(main.sound.play_count.get("glass_break", 0)) - gb0_58, veh58.hp]
	_check(t58_ok, "T58 glass_break_crack_texture_shards_sfx", t58_detail)

	# T59 — staged damage: <=55 hp smoke (light) → <=25 hp black smoke + fire → 0 hp 3 s fuse → explosion
	# (flash light, blast particles, charred body, shockwave pushes/damages a neighbour car, knocks a citizen down,
	#  the driving player is thrown out, explosion.wav plays)
	main.player.revive_full()
	main.wanted = 0
	main.hud.set_wanted(0)
	await _wait(0.2)
	var veh59 = main.vehicles[11]
	var nb59 = main.vehicles[12]
	var veh59_pos0: Vector3 = veh59.global_position
	var nb59_pos0: Vector3 = nb59.global_position
	veh59.hp = 100.0
	veh59.destroyed = false
	veh59.fuse_t = -1.0
	veh59.damage_level = 0
	veh59.explosion_count = 0
	veh59.knock_vel = Vector3.ZERO
	nb59.hp = 100.0
	nb59.destroyed = false
	nb59.fuse_t = -1.0
	nb59.knock_vel = Vector3.ZERO
	veh59.rotation.y = PI * 0.5
	veh59.heading = PI * 0.5
	veh59.global_position = Vector3(26.0, 0.4, 40.0)
	veh59.snap_to_ground()
	nb59.rotation.y = PI * 0.5
	nb59.heading = PI * 0.5
	nb59.global_position = Vector3(29.2, 0.4, 40.0)
	nb59.snap_to_ground()
	var ped59 = null
	for p59 in main.pedestrians:
		if is_instance_valid(p59) and not p59.down:
			ped59 = p59
			break
	var ped59_pos0: Vector3 = ped59.global_position
	var ped59_pts0: Array = ped59.points
	var ped59_home0: Vector3 = ped59._home
	ped59.global_position = Vector3(22.8, 0.18, 40.0)
	ped59.points = [ped59.global_position, ped59.global_position + Vector3(0.05, 0.0, 0.0)]
	ped59.wait = 6.0
	ped59.speed = 0.0
	ped59.idx = 1
	main.player._enter_vehicle_commit(veh59)
	await _wait(0.1)
	# stage 1 — grey-white smoke
	veh59.damage(50.0)
	await _wait(0.1)
	var stage1_59: bool = veh59.damage_level == 1 and veh59.smoke_particles.emitting and not veh59.fire_particles.emitting and veh59.smoke_particles.color_ramp == veh59._smoke_grad_light
	# stage 2 — black smoke + flames
	veh59.damage(30.0)
	await _wait(0.1)
	var stage2_59: bool = veh59.damage_level == 2 and veh59.smoke_particles.emitting and veh59.fire_particles.emitting and veh59.smoke_particles.color_ramp == veh59._smoke_grad_dark
	var ex0_59: int = int(main.sound.play_count.get("explosion", 0))
	var ev0_59: int = main.vehicle_explosion_events
	# stage 3 — 0 hp → 3 s fuse → explosion
	veh59.damage(30.0)
	var fuse_ok59: bool = veh59.hp <= 0.0 and veh59.fuse_t > 2.5 and veh59.destroyed == false and veh59.explosion_count == 0
	var flash_energy59 := 0.0
	var flash_vis59 := false
	var blast_em59 := false
	var tt59 := 0.0
	while tt59 < 4.5 and veh59.explosion_count == 0:
		await _wait(0.04)
		tt59 += 0.04
	if veh59.explosion_count > 0:
		flash_energy59 = veh59._flash_light.light_energy
		flash_vis59 = veh59._flash_light.visible
		blast_em59 = veh59.blast_particles.emitting
	var explode_ok59: bool = veh59.destroyed and veh59.explosion_count == 1 and absf(tt59 - 3.0) < 0.6 and flash_vis59 and flash_energy59 > 2.0 and blast_em59 and int(main.sound.play_count.get("explosion", 0)) == ex0_59 + 1 and main.vehicle_explosion_events == ev0_59 + 1
	await _wait(0.3)
	var shock_ok59: bool = nb59.hp < 100.0 and nb59.last_impact_speed > 3.0 and nb59.knock_vel.length() > 0.5
	var ped_down59: bool = ped59.down and ped59.hit_by_car_count >= 1
	var ejected59: bool = main.player.driving != veh59
	# charred body: first body paint surface is charcoal
	var charred59 := false
	for m59 in veh59.find_children("*", "MeshInstance3D", true, false):
		var mi59: MeshInstance3D = m59
		if mi59.mesh == null:
			continue
		for si59 in mi59.mesh.get_surface_count():
			var mat59: Material = mi59.get_surface_override_material(si59)
			if mat59 is StandardMaterial3D:
				var cc59: Color = (mat59 as StandardMaterial3D).albedo_color
				if maxf(cc59.r, maxf(cc59.g, cc59.b)) < 0.09 and (mat59 as StandardMaterial3D).albedo_texture == null and (mat59 as StandardMaterial3D).roughness > 0.9:
					charred59 = true
					break
		if charred59:
			break
	var t59_ok: bool = stage1_59 and stage2_59 and fuse_ok59 and explode_ok59 and shock_ok59 and ped_down59 and ejected59 and charred59
	var t59_detail := "stage1 smoke_light=%s stage2 dark+fire=%s fuse3s=%s | explode t=%.2fs count=%d flash=%.1f visible=%s blast=%s explosion.wav +%d | shockwave neighbour hp=%.0f impact=%.1f knock=%.1f | ped down=%s | player ejected=%s | charred=%s" % [str(stage1_59), str(stage2_59), str(fuse_ok59), tt59, veh59.explosion_count, flash_energy59, str(flash_vis59), str(blast_em59), int(main.sound.play_count.get("explosion", 0)) - ex0_59, nb59.hp, nb59.last_impact_speed, nb59.knock_vel.length(), str(ped_down59), str(ejected59), str(charred59)]
	_check(t59_ok, "T59 damage_stages_smoke_fire_explosion_shockwave", t59_detail)
	main.player.revive_full()
	# restore props used by T59
	ped59._respawn()
	ped59.global_position = ped59_pos0
	ped59.points = ped59_pts0
	ped59._home = ped59_home0
	ped59.speed = 1.2
	ped59.wait = 0.0
	for v59b in [veh59, nb59]:
		v59b.destroyed = false
		v59b.hp = 100.0
		v59b.fuse_t = -1.0
		v59b.knock_vel = Vector3.ZERO
		v59b.knock_spin = 0.0
		v59b.roll_angle = 0.0
		v59b.roll_vel = 0.0
		v59b.is_flipped = false
		v59b.recovering = false
		v59b.damage_level = -1
		v59b._update_damage_stage()
		if v59b.smoke_particles != null:
			v59b.smoke_particles.emitting = false
		if v59b.fire_particles != null:
			v59b.fire_particles.emitting = false
	veh59.global_position = veh59_pos0
	veh59.rotation.y = 0.0
	veh59.heading = 0.0
	veh59.snap_to_ground()
	nb59.global_position = nb59_pos0
	nb59.rotation.y = 0.0
	nb59.heading = 0.0
	nb59.snap_to_ground()
	await _wait(0.2)

	# T60 — rollover on a strong lateral impact: car tips past 58°, flips (roll_angle ≈ 180°), E/auto recovery rights it
	var veh60 = main.vehicles[14]
	veh60.hp = 100.0
	veh60.destroyed = false
	veh60.roll_angle = 0.0
	veh60.roll_vel = 0.0
	veh60.is_flipped = false
	veh60.recovering = false
	veh60.roll_recover_t = -1.0
	veh60.roll_count = 0
	veh60.recover_count = 0
	veh60.knock_vel = Vector3.ZERO
	veh60.knock_spin = 0.0
	var lat60: Vector3 = veh60.global_transform.basis.x * 15.0
	veh60.apply_impact(lat60, 0.0, 15.0)
	var tt60 := 0.0
	while tt60 < 3.0 and not veh60.is_flipped:
		await _wait(0.05)
		tt60 += 0.05
	var flip60: bool = veh60.is_flipped and veh60.roll_count == 1 and absf(absf(veh60.roll_angle) - PI) < 0.05 and veh60.roll_recover_t > 0.0
	var flipped_deg60: float = rad_to_deg(veh60.roll_angle)
	# E-button recovery
	veh60.recover_upright()
	await _wait(1.3)
	var btn60: bool = (not veh60.is_flipped) and (not veh60.recovering) and absf(veh60.roll_angle) < 0.02 and veh60.recover_count == 1
	# auto recovery after ROLL_RECOVER_SEC
	veh60.apply_impact(veh60.global_transform.basis.x * 15.0, 0.0, 15.0)
	tt60 = 0.0
	while tt60 < 3.0 and not veh60.is_flipped:
		await _wait(0.05)
		tt60 += 0.05
	var tt60b := 0.0
	while tt60b < 6.5 and (veh60.is_flipped or veh60.recovering or absf(veh60.roll_angle) > 0.02):
		await _wait(0.05)
		tt60b += 0.05
	var auto60: bool = (not veh60.is_flipped) and (not veh60.recovering) and absf(veh60.roll_angle) < 0.02 and veh60.recover_count == 2 and veh60.roll_count >= 2
	var t60_ok: bool = flip60 and btn60 and auto60
	var t60_detail := "lateral 15 m/s -> flipped=%s in %.2fs roll=%.0f deg count=%d | E-recover=%s | auto-recover after %.2fs=%s (recover_count=%d roll_count=%d)" % [str(flip60), tt60, flipped_deg60, veh60.roll_count, str(btn60), tt60b, str(auto60), veh60.recover_count, veh60.roll_count]
	_check(t60_ok, "T60 rollover_lateral_impact_recovery", t60_detail)
	veh60.hp = 100.0

	# T61 — NPC person hit by car: citizen knocked down + thrown, wanted +1, crash sound, car hit counter
	main.player.revive_full()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	await _wait(0.2)
	var veh61 = main.vehicles[15]
	var veh61_pos0: Vector3 = veh61.global_position
	var veh61_rot0: float = veh61.rotation.y
	var ped61 = null
	for p61 in main.pedestrians:
		if is_instance_valid(p61) and not p61.down:
			ped61 = p61
			break
	var ped61_pos0: Vector3 = ped61.global_position
	var ped61_pts0: Array = ped61.points
	var ped61_home0: Vector3 = ped61._home
	var ped61_speed0: float = ped61.speed
	veh61.rotation.y = PI * 0.5
	veh61.heading = PI * 0.5
	veh61.global_position = Vector3(-40.0, 0.4, 40.0)
	veh61.snap_to_ground()
	veh61.vel_fwd = 0.0
	veh61.hit_ped_count = 0
	veh61.hp = 100.0
	veh61.destroyed = false
	veh61.fuse_t = -1.0
	ped61.global_position = Vector3(-33.2, 0.18, 40.0)
	ped61.points = [ped61.global_position, ped61.global_position + Vector3(0.05, 0.0, 0.0)]
	ped61.idx = 1
	ped61.wait = 6.0
	ped61.speed = 0.0
	ped61.hit_by_car_count = 0
	ped61.down_count = 0
	ped61._home = ped61.global_position
	var crash0_61: int = int(main.sound.play_count.get("crash", 0))
	main.player._enter_vehicle_commit(veh61)
	await _wait(0.1)
	veh61.vel_fwd = 13.0
	var tt61 := 0.0
	while tt61 < 1.6 and not ped61.down:
		await _wait(0.04)
		tt61 += 0.04
	await _wait(0.3)
	var ped_moved61: float = Vector2(ped61.global_position.x - (-33.2), ped61.global_position.z - 40.0).length()
	var t61_ok: bool = ped61.down and ped61.down_count >= 1 and ped61.hit_by_car_count == 1 and ped61.is_fallen() and ped_moved61 > 0.3 and main.wanted == 1 and veh61.hit_ped_count == 1 and int(main.sound.play_count.get("crash", 0)) > crash0_61
	var t61_detail := "down=%s fallen=%.0f deg hit_by_car=%d moved=%.2f m | wanted=%d | car hit_ped=%d | crash.wav +%d" % [str(ped61.down), rad_to_deg(absf(ped61.rig.rotation.x)), ped61.hit_by_car_count, ped_moved61, main.wanted, veh61.hit_ped_count, int(main.sound.play_count.get("crash", 0)) - crash0_61]
	_check(t61_ok, "T61 npc_hit_by_car_knockdown_wanted", t61_detail)
	main.player.revive_full()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	ped61._respawn()
	ped61.global_position = ped61_pos0
	ped61.points = ped61_pts0
	ped61._home = ped61_home0
	ped61.speed = ped61_speed0
	ped61.wait = 0.0
	veh61.global_position = veh61_pos0
	veh61.rotation.y = veh61_rot0
	veh61.heading = veh61_rot0
	veh61.vel_fwd = 0.0
	veh61.snap_to_ground()
	await _wait(0.2)

	# T62 — mobile-friendly graphics: additive headlight light cones (night only), vehicle blob shadows,
	# speed-sense FOV (+up to 10° at >= 50 km/h) and HUD speed lines
	var cone_ok62: bool = main.hcone_mmi != null and main.hcone_mat != null and main.hcone_mat.shader != null and main.hcone_mat.shader.code.contains("blend_add") and main.hcone_mmi.multimesh.instance_count >= (main.vehicles.size() + main.traffic.size()) * 2
	var blob_ok62: bool = w54.blob_shadow_count >= 100 and w54.blob_shadow_mmi != null and w54.blob_shadow_mmi.multimesh.instance_count == w54.blob_shadow_count and main.vblob_mmi != null and main.vblob_mmi.multimesh.instance_count >= (main.vehicles.size() + main.traffic.size())
	# headlight cones only at night/sunset
	en53.select("day")
	await _wait(1.7)
	var cone_off62: bool = not main.hcone_mmi.visible
	en53.select("night")
	await _wait(1.7)
	var cone_on62: bool = main.hcone_mmi.visible
	# check an actual cone instance is non-zero scale at night
	var nz_xf62 := false
	for i62 in mini(8, main.hcone_mmi.multimesh.instance_count):
		if main.hcone_mmi.multimesh.get_instance_transform(i62).basis.get_scale().length() > 0.1:
			nz_xf62 = true
			break
	en53.select("day")
	await _wait(1.7)
	# FOV + speed lines while driving fast along the beach straight
	var veh62 = main.vehicles[10]
	var veh62_pos0: Vector3 = veh62.global_position
	var veh62_rot0: float = veh62.rotation.y
	veh62.rotation.y = PI * 0.5
	veh62.heading = PI * 0.5
	veh62.global_position = Vector3(-70.0, 0.5, 344.0)
	veh62.snap_to_ground()
	veh62.vel_fwd = 0.0
	veh62.hp = 100.0
	veh62.destroyed = false
	veh62.fuse_t = -1.0
	main.player.revive_full()
	main.player._enter_vehicle_commit(veh62)
	await _wait(0.1)
	Input.action_press("move_forward")
	var tt62 := 0.0
	var max_kmh62 := 0.0
	while tt62 < 3.0:
		await _wait(0.05)
		tt62 += 0.05
		max_kmh62 = maxf(max_kmh62, veh62.speed_kmh())
		if veh62.speed_kmh() >= 85.0 and tt62 > 1.8:
			break
	await _wait(0.4)
	var kmh62: float = veh62.speed_kmh()
	var fov62: float = main.player.cam.fov
	var sl_int62: float = main.hud.speed_lines.intensity if main.hud.speed_lines != null else 0.0
	var sl_ok62: bool = main.hud.speed_lines != null and main.hud.speed_lines.visible and sl_int62 > 0.35
	var fov_widen62: bool = fov62 >= main.player.BASE_FOV + 4.0 and fov62 <= main.player.BASE_FOV + 12.5
	Input.action_release("move_forward")
	veh62.vel_fwd = 0.0
	await _wait(1.8)
	var fov_back62: bool = main.player.cam.fov <= main.player.BASE_FOV + 1.6
	var sl_off62: bool = (not main.hud.speed_lines.visible) and main.hud.speed_lines.intensity < 0.05
	var t62_ok: bool = cone_ok62 and blob_ok62 and cone_off62 and cone_on62 and nz_xf62 and sl_ok62 and fov_widen62 and fov_back62 and sl_off62
	var t62_detail := "cones=%s visible day/night=%s/%s live_xf=%s | blob static=%d + vehicle mm=%d=%s | drive %.0f km/h -> fov=%.1f (base %.0f) speed_lines=%.2f | released -> fov=%.1f lines_off=%s" % [str(cone_ok62), str(not cone_off62), str(cone_on62), str(nz_xf62), w54.blob_shadow_count, main.vblob_mmi.multimesh.instance_count, str(blob_ok62), kmh62, fov62, main.player.BASE_FOV, sl_int62, main.player.cam.fov, str(sl_off62)]
	_check(t62_ok, "T62 headlight_cones_blob_shadows_speed_fov_lines", t62_detail)
	main.player.revive_full()
	veh62.global_position = veh62_pos0
	veh62.rotation.y = veh62_rot0
	veh62.heading = veh62_rot0
	veh62.vel_fwd = 0.0
	veh62.snap_to_ground()
	await _wait(0.2)

	# T63 — night sign / white-crisp fixes: mall logo & posters use EMISSION_OP_MULTIPLY × their own PNG (never blank
	# white), legacy duplicate small HELLO MALL sign is gone, mall glass glows softly, HUD time buttons use dark pills
	var sign_mult_ok63 := 0
	var sign_total_ok63 := 0
	var mall_keys63 := ["mall_logo", "mall_ad1", "mall_ad2", "mall_ad3", "mall_ad4"]
	for sr63 in w54.sign_mats:
		var key63: String = String((sr63 as Dictionary)["key"])
		var sm63: StandardMaterial3D = (sr63 as Dictionary)["mat"]
		if key63 == "mall":
			continue
		if mall_keys63.has(key63):
			sign_total_ok63 += 1
			if sm63.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY and sm63.emission_texture != null and sm63.emission_enabled:
				sign_mult_ok63 += 1
	var legacy_mall63 := false
	for sr63b in w54.sign_mats:
		if String((sr63b as Dictionary)["key"]) == "mall":
			legacy_mall63 = true
	for rr63 in w54.sign_records:
		if String((rr63 as Dictionary)["key"]) == "mall":
			legacy_mall63 = true
	# night emission values: signs ~0.95 (own colours), mall glass soft (<= 0.8), glow threshold high
	en53.select("night")
	await _wait(1.8)
	var sign_e63 := 0.0
	for sr63c in w54.sign_mats:
		if mall_keys63.has(String((sr63c as Dictionary)["key"])):
			sign_e63 = maxf(sign_e63, ((sr63c as Dictionary)["mat"] as StandardMaterial3D).emission_energy_multiplier)
	var glass_e63: float = (w54.mall_info["glass_mat"] as StandardMaterial3D).emission_energy_multiplier
	var glow_thr63: float = en53.env.glow_hdr_threshold
	var night_sign_ok63: bool = sign_e63 >= 0.9 and sign_e63 <= 1.0 and glass_e63 > 0.05 and glass_e63 <= 0.8 and glow_thr63 >= 1.15
	en53.select("day")
	await _wait(1.7)
	var sign_day63: float = 0.0
	for sr63d in w54.sign_mats:
		sign_day63 = maxf(sign_day63, ((sr63d as Dictionary)["mat"] as StandardMaterial3D).emission_energy_multiplier)
	# HUD time buttons: always a translucent dark pill (active = emerald-dark), white text
	var pill_ok63 := true
	var pill_cols63 := ""
	for k63 in ["day", "sunset", "night"]:
		var btn63: Button = main.hud.time_btns[k63]
		var sb63 = btn63.get_theme_stylebox("normal")
		if not (sb63 is StyleBoxFlat):
			pill_ok63 = false
			continue
		var bg63: Color = (sb63 as StyleBoxFlat).bg_color
		var lum63: float = bg63.r * 0.2126 + bg63.g * 0.7152 + bg63.b * 0.0722
		pill_cols63 += "%s(a=%.2f lum=%.2f) " % [k63, bg63.a, lum63]
		if bg63.a < 0.6 or lum63 > 0.30:
			pill_ok63 = false
		var fc63: Color = btn63.get_theme_color("font_color")
		if fc63.r < 0.85 or fc63.g < 0.85 or fc63.b < 0.85:
			pill_ok63 = false
	var pause_btn63: Button = main.hud.get_node_or_null("Root/GameUI/PauseButton")
	var pause_ok63 := false
	if pause_btn63 != null and pause_btn63.get_theme_stylebox("normal") is StyleBoxFlat:
		var pbg63: Color = (pause_btn63.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
		var plum63: float = pbg63.r * 0.2126 + pbg63.g * 0.7152 + pbg63.b * 0.0722
		pause_ok63 = pbg63.a >= 0.6 and plum63 <= 0.30
	var t63_ok: bool = sign_total_ok63 == 5 and sign_mult_ok63 == 5 and (not legacy_mall63) and night_sign_ok63 and sign_day63 == 0.0 and pill_ok63 and pause_ok63
	var t63_detail := "mall posters multiply-PNG=%d/%d legacy_dup_sign=%s | night sign_e=%.2f glass_e=%.2f glow_thr=%.2f day_e=%.2f -> %s | HUD pills dark: %s pause_btn=%s" % [sign_mult_ok63, sign_total_ok63, str(legacy_mall63), sign_e63, glass_e63, glow_thr63, sign_day63, str(night_sign_ok63), pill_cols63, str(pause_ok63)]
	_check(t63_ok, "T63 night_signs_multiply_no_dup_mall_hud_pills", t63_detail)

	if OS.get_cmdline_user_args().has("--upto63"):
		print("[SELFTEST] RESULT ", _passed, "/", _total)
		await _wait(0.1)
		get_tree().quit(0 if _passed == _total else 1)
		return
	await _run_v08()
	await _run_v09()
	await _run_v10()
	await _run_v101()

	# render budget summary (instances counted as drawn, before culling)
	var tris := 0
	var mesh_instances := 0
	for mi in main.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = mi.mesh
		if m == null:
			continue
		mesh_instances += 1
		tris += _mesh_tris(m)
	var mm_tris_total := 0
	for mm_i in main.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi3: MultiMeshInstance3D = mm_i
		if mmi3.multimesh != null and mmi3.multimesh.mesh != null:
			mm_tris_total += _mesh_tris(mmi3.multimesh.mesh) * mmi3.multimesh.instance_count
	print("[SELFTEST] render_budget mesh_instances=", mesh_instances, " triangles=", tris, " multimesh_triangles=", mm_tris_total, " total_triangles=", tris + mm_tris_total)

	print("[SELFTEST] RESULT ", _passed, "/", _total)
	if main.hud != null:
		print("[SELFTEST] hud_time=", main.env_ctrl.current)
	await _wait(0.1)
	get_tree().quit(0 if _passed == _total else 1)

func _run_v08() -> void:
	# ================= v0.8.0 tests (T64–T70) =================

	# T64 — 5 enterable interiors exist: merged shell / furn / glass meshes, furniture, colliders, lamps, culled furniture
	var w64 = main.world
	var wi64: Dictionary = w64.interiors_info
	var keys64: Array = ["hospital", "mall", "museum", "apt_lobby", "model_house"]
	var missing64 := ""
	var ok64 := 0
	var vis_ok64 := 0
	var furn64 := 0
	var cols64 := 0
	var lights64 := 0
	var area64 := 0.0
	var d64 := ""
	for k64 in keys64:
		if not wi64.has(k64):
			missing64 += String(k64) + " "
			continue
		var r64: Dictionary = wi64[k64]
		var sh64: MeshInstance3D = r64["mesh_shell"]
		var fu64: MeshInstance3D = r64["mesh_furn"]
		var gl64: MeshInstance3D = r64["mesh_glass"]
		var nodes_ok64: bool = sh64 != null and fu64 != null and gl64 != null and is_instance_valid(sh64) and is_instance_valid(fu64) and is_instance_valid(gl64) and sh64.mesh != null and fu64.mesh != null and gl64.mesh != null
		var surf_ok64: bool = nodes_ok64 and sh64.mesh.get_surface_count() >= 2 and fu64.mesh.get_surface_count() >= 6 and gl64.mesh.get_surface_count() == 1
		var vis_ok: bool = nodes_ok64 and fu64.visibility_range_end >= 45.0 and fu64.visibility_range_end <= 75.0 and gl64.visibility_range_end >= 150.0 and sh64.visibility_range_end >= 200.0
		var counts_ok64: bool = int(r64["furniture"]) >= 12 and int(r64["colliders"]) >= 8 and int(r64["lights"]) >= 2 and float(r64["glass_area"]) >= 8.0 and float(r64["h"]) >= 3.0
		if nodes_ok64 and surf_ok64 and counts_ok64:
			ok64 += 1
		if vis_ok:
			vis_ok64 += 1
		furn64 += int(r64["furniture"])
		cols64 += int(r64["colliders"])
		lights64 += int(r64["lights"])
		area64 += float(r64["glass_area"])
		d64 += "%s:%d furn/%d col/%.0fm2 " % [String(k64), int(r64["furniture"]), int(r64["colliders"]), float(r64["glass_area"])]
	var int_root64: Node = w64.get_node_or_null("Interiors")
	var mi_int64: int = int(w64.interior_mapping.get("mesh_instances", 0))
	var t64_ok: bool = missing64 == "" and ok64 == keys64.size() and vis_ok64 == keys64.size() and int_root64 != null and mi_int64 == 15 and furn64 >= 100
	_check(t64_ok, "T64 interiors_exist_meshes_furniture_culling", "interiors=%d/%d cull_45_75=%d/%d missing=[%s] furn_total=%d colliders=%d lights=%d interior_mesh_instances=%d glass_area=%.0f m2 | %s" % [ok64, keys64.size(), vis_ok64, keys64.size(), missing64, furn64, cols64, lights64, mi_int64, area64, d64])

	# T65 — real walk-in: walk from outside through the open door (collider gap) onto the interior floor, keep walking
	# into the back wall (blocked, no pass-through), floor + ceiling + front-glass raycasts hit
	var space65: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	main.player.revive_full()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	Input.action_release("move_forward")
	var walked_ok65 := 0
	var blocked_ok65 := 0
	var ray_ok65 := 0
	var d65 := ""
	for k65 in keys64:
		if not wi64.has(k65):
			continue
		var r65: Dictionary = wi64[k65]
		var fw65: Vector3 = r65["fwd"]
		var inward65: Vector3 = -fw65
		var lat65: Vector3 = Vector3(fw65.z, 0.0, -fw65.x)
		var door_out65: Vector3 = r65["door_out"]
		var depth65: float = float(r65["d"])
		var fy65: float = float(r65["floor_y"])
		var h65: float = float(r65["h"])
		main.player.global_position = door_out65 + Vector3(0.0, 0.28, 0.0)
		main.player.velocity = Vector3.ZERO
		main.player.yaw = float(r65["spawn_in_yaw"])
		main.player.rotation.y = main.player.yaw
		main.player.pitch = -0.12
		await _wait(0.25)
		Input.action_press("move_forward")
		await _wait(1.3)
		Input.action_release("move_forward")
		await _wait(0.2)
		var pp65: Vector3 = main.player.global_position
		var along65: float = (pp65 - door_out65).dot(inward65)
		var lane65: float = (pp65 - door_out65).dot(lat65)
		var inside65: bool = w64.interior_at(pp65) == String(k65) and main.player.is_on_floor() and absf(pp65.y - fy65) < 0.24 and along65 > 1.5 and absf(lane65) < 0.9
		if inside65:
			walked_ok65 += 1
		# keep walking hard forward for 4 more seconds -> must be stopped inside (back wall, or the central exhibit
		# pedestal in the museum) — never pass through the building
		Input.action_press("move_forward")
		await _wait(4.0)
		Input.action_release("move_forward")
		await _wait(0.2)
		var pb65: Vector3 = main.player.global_position
		var along_b65: float = (pb65 - door_out65).dot(inward65)
		# one more push (1.0 s) — a blocked player must not advance any further
		Input.action_press("move_forward")
		await _wait(1.0)
		Input.action_release("move_forward")
		await _wait(0.15)
		var pc65: Vector3 = main.player.global_position
		var along_c65: float = (pc65 - door_out65).dot(inward65)
		var blocked65: bool = absf(along_c65 - along_b65) < 0.25 and along_c65 > 3.4 and along_c65 < depth65 + 1.7 and w64.interior_at(pc65) == String(k65)
		if blocked65:
			blocked_ok65 += 1
		# floor + ceiling rays right at the player's standing spot, front-glass ray 3 m sideways (clear of furniture)
		var stand65: Vector3 = pp65
		var qd65 := PhysicsRayQueryParameters3D.create(Vector3(stand65.x, stand65.y + 1.4, stand65.z), Vector3(stand65.x, stand65.y - 2.0, stand65.z), 1)
		var hd65: Dictionary = space65.intersect_ray(qd65)
		var qu65 := PhysicsRayQueryParameters3D.create(Vector3(stand65.x, fy65 + 1.0, stand65.z), Vector3(stand65.x, fy65 + h65 + 2.0, stand65.z), 1)
		var hu65: Dictionary = space65.intersect_ray(qu65)
		var floor_hit65: bool = not hd65.is_empty() and absf((hd65["position"] as Vector3).y - fy65) < 0.10 and hd65["collider"] is StaticBody3D
		var ceil_hit65: bool = not hu65.is_empty() and absf((hu65["position"] as Vector3).y - (fy65 + h65)) < 0.14
		var org65: Vector3 = Vector3(stand65.x, fy65 + 1.2, stand65.z) + lat65 * 3.0
		var qf65 := PhysicsRayQueryParameters3D.create(org65, org65 - inward65 * (depth65 * 0.5 + 2.2), 1)
		var hf65: Dictionary = space65.intersect_ray(qf65)
		var front_block65 := false
		if not hf65.is_empty():
			var hp65: Vector3 = hf65["position"]
			front_block65 = hf65["collider"] is StaticBody3D
			front_block65 = front_block65 and absf(hp65.y - (fy65 + 1.2)) < 0.7 and (hp65 - Vector3(stand65.x, fy65 + 1.2, stand65.z)).dot(inward65) < -1.2
		if floor_hit65 and ceil_hit65 and front_block65:
			ray_ok65 += 1
		d65 += "%s:in=%s along=%.1f stop=%.1f/%.1f blk=%s rays=%s(f=%s,c=%s,fr=%s) " % [String(k65), str(inside65), along65, along_b65, along_c65, str(blocked65), str(floor_hit65 and ceil_hit65 and front_block65), str(floor_hit65), str(ceil_hit65), str(front_block65)]
	main.player.global_position = Vector3(-8.0, 0.5, 23.5)
	main.player.velocity = Vector3.ZERO
	await _wait(0.3)
	var t65_ok: bool = walked_ok65 == keys64.size() and blocked_ok65 == keys64.size() and ray_ok65 == keys64.size()
	_check(t65_ok, "T65 interior_walk_in_door_floor_wall_ceiling_collision", "walked_in=%d/%d backwall_block=%d/%d floor_ceil_front_rays=%d/%d | %s" % [walked_ok65, keys64.size(), blocked_ok65, keys64.size(), ray_ok65, keys64.size(), d65])

	# T66 — transparent glass windows: alpha material (cull off, low alpha), one glass mesh per room, soft warm glow at night
	var gm66: StandardMaterial3D = w64.interiors.glass_mat
	var glass_alpha66: bool = gm66.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and gm66.albedo_color.a > 0.05 and gm66.albedo_color.a < 0.55 and gm66.cull_mode == BaseMaterial3D.CULL_DISABLED and gm66.emission_enabled
	var glass_nodes66 := 0
	var glass_tris66 := 0
	for k66 in keys64:
		if wi64.has(k66):
			var g66: MeshInstance3D = wi64[k66]["mesh_glass"]
			if g66 != null and is_instance_valid(g66) and g66.mesh != null and g66.mesh.get_surface_count() >= 1 and g66.mesh.surface_get_material(0) == gm66:
				glass_nodes66 += 1
				glass_tris66 += _mesh_tris(g66.mesh)
	var e_day66: float = gm66.emission_energy_multiplier
	main.env_ctrl.select("night")
	await _wait(1.7)
	var e_night66: float = gm66.emission_energy_multiplier
	main.env_ctrl.select("day")
	await _wait(1.7)
	var t66_ok: bool = glass_alpha66 and glass_nodes66 == keys64.size() and glass_tris66 >= 40 and area64 >= 120.0 and e_day66 < 0.05 and e_night66 > 0.15 and e_night66 < 0.9
	_check(t66_ok, "T66 transparent_glass_windows_alpha_night_glow", "alpha=%.2f transp_alpha=%s cull_disabled=%s emission_on=%s | glass_nodes=%d/%d glass_tris=%d glass_area=%.0f m2 | emission day=%.2f → night=%.2f" % [gm66.albedo_color.a, str(gm66.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA), str(gm66.cull_mode == BaseMaterial3D.CULL_DISABLED), str(gm66.emission_enabled), glass_nodes66, keys64.size(), glass_tris66, area64, e_day66, e_night66])

	# T67 — interior_mapping.gdshader (GLES3 arithmetic-only) applied on ONE MultiMesh of facade quads over the 4
	# apartment towers (front+back), tall outer-district buildings and downtown icons; night_factor uniform driven
	var sh67: Shader = null
	if ResourceLoader.exists("res://scripts/interior_mapping.gdshader"):
		sh67 = load("res://scripts/interior_mapping.gdshader") as Shader
	var im67: Dictionary = w64.interior_mapping
	var code67: String = sh67.code if sh67 != null else ""
	var code_ok67: bool = sh67 != null and code67.contains("INSTANCE_CUSTOM") and code67.contains("INV_VIEW_MATRIX") and code67.contains("night_factor") and code67.contains("void fragment()") and not code67.contains("texture(") and not code67.contains("for (") and not code67.contains("#include") and not code67.contains("#version")
	var mat67: ShaderMaterial = im67.get("mat", null)
	var mmi67: MultiMeshInstance3D = im67.get("mmi", null)
	var panels67: int = int(im67.get("panels", 0))
	var tower_p67: int = int(im67.get("tower", 0))
	var outer_p67: int = int(im67.get("outer", 0))
	var core_p67: int = int(im67.get("core", 0))
	var checked67: int = int(im67.get("checked", 0))
	var dropped67: int = int(im67.get("dropped", 0))
	# v1.0.1 — interior-mapping quads are kept ONLY when the height-sliced real facade is flat (variation <= 0.25 m)
	# and flush (0.03-0.15 m). No tevy/mint building passes -> 0 panels, MultiMesh removed (no floating white quads,
	# real-device 5636 / 5638 s28·s40 / 5639 s12·s49). If any panel is kept it must carry a valid flush record.
	var mm_ok67 := false
	if panels67 == 0:
		mm_ok67 = mmi67 == null or not is_instance_valid(mmi67)
	else:
		mm_ok67 = mmi67 != null and is_instance_valid(mmi67) and mmi67.multimesh != null and mmi67.multimesh.instance_count == panels67 and mmi67.multimesh.use_custom_data and mmi67.multimesh.mesh is QuadMesh
	var sample_ok67 := true
	var pdata67: Array = im67.get("panel_data", [])
	pdata67.size() == panels67
	for pd67 in pdata67:
		var q67: Dictionary = pd67
		var g67: float = float(q67.get("gap", 99.0))
		var v67: float = float(q67.get("var", 99.0))
		if g67 < 0.03 or g67 > 0.15 or v67 > 0.25:
			sample_ok67 = false
		var f67: String = String(q67.get("file", ""))
		if f67.contains("cinema") or f67.contains("hotel"):
			sample_ok67 = false
	var panels_ok67: bool = (panels67 == 0 and dropped67 >= 300 and checked67 >= 300) or (panels67 >= 30 and tower_p67 == 8 and outer_p67 >= 20 and core_p67 >= 0)
	var day_n67: float = float(mat67.get_shader_parameter("night_factor")) if mat67 != null else -1.0
	main.env_ctrl.select("night")
	await _wait(1.7)
	var night_n67: float = float(mat67.get_shader_parameter("night_factor")) if mat67 != null else -1.0
	main.env_ctrl.select("day")
	await _wait(1.7)
	var n_ok67: bool = absf(day_n67) < 0.05 and night_n67 > 0.9
	var t67_ok: bool = code_ok67 and mat67 != null and mat67.shader == sh67 and mm_ok67 and panels_ok67 and sample_ok67 and n_ok67
	_check(t67_ok, "T67 interior_mapping_shader_applied_towers_outer_customdata_night", "shader=%s code_ok=%s | flush panels=%d (checked=%d rejected=%d towers=%d outer=%d core=%d) mmi_ok=%s | night_factor day=%.2f→night=%.2f | sample_ok=%s" % [str(sh67 != null), str(code_ok67), panels67, checked67, dropped67, tower_p67, outer_p67, core_p67, str(mm_ok67), day_n67, night_n67, str(sample_ok67)])

	# T68 — doorway UX ("들어가기 / 나가기 · E") enter+exit for all 5 interiors, indoor camera arm, interior OmniLights,
	# cleared enterable occluders, mini-map + big-map interior icons
	main.player.revive_full()
	main.player.in_vehicle_cooldown = 0.0
	var door_ok68 := 0
	var exit_ok68 := 0
	var d68 := ""
	for k68 in keys64:
		if not wi64.has(k68):
			continue
		var r68: Dictionary = wi64[k68]
		main.player.global_position = (r68["door_out"] as Vector3) + Vector3(0.0, 0.30, 0.0)
		main.player.velocity = Vector3.ZERO
		await _wait(0.25)
		var it68: Dictionary = main._find_interact()
		var in_ux68: bool = String(it68["kind"]) == "interior_enter" and String(it68["target"]) == String(k68) and String(it68["prompt"]).contains("들어가기")
		if in_ux68:
			var ent0_68: int = int(main.interior_enter_count)
			main.handle_interact(main.player)
			await _wait(0.65)
			var landed68: bool = w64.interior_at(main.player.global_position) == String(k68) and main.current_interior == String(k68) and int(main.interior_enter_count) == ent0_68 + 1 and main.player.indoor
			if landed68:
				door_ok68 += 1
			main.player.global_position = (r68["door_in"] as Vector3) + Vector3(0.0, 0.22, 0.0)
			main.player.velocity = Vector3.ZERO
			await _wait(0.25)
			var it68b: Dictionary = main._find_interact()
			var out_ux68: bool = String(it68b["kind"]) == "interior_exit" and String(it68b["prompt"]).contains("나가기")
			if out_ux68:
				var ex0_68: int = int(main.interior_exit_count)
				main.handle_interact(main.player)
				await _wait(0.65)
				var out_side68: bool = w64.interior_at(main.player.global_position) == "" and main.current_interior == "" and int(main.interior_exit_count) == ex0_68 + 1 and not main.player.indoor
				if out_side68:
					exit_ok68 += 1
		d68 += "%s:%s " % [String(k68), str(in_ux68)]
	# indoor camera arm: inside the mall the SpringArm3D shortens (~2.45 m) and it still collides with layer 1 (walls)
	main.player.global_position = (wi64["mall"]["spawn_in"] as Vector3) + Vector3(0.0, 0.25, 0.0)
	main.player.velocity = Vector3.ZERO
	await _wait(1.5)
	var arm_in68: float = main.player.spring.spring_length
	var cam_in68: bool = main.player.spring.collision_mask == 1 and main.player.cam != null and main.player.cam.near >= 0.05 and main.player.indoor
	main.player.global_position = Vector3(-8.0, 0.5, 23.5)
	main.player.velocity = Vector3.ZERO
	await _wait(1.8)
	var arm_out68: float = main.player.spring.spring_length
	# interior lamps
	var lamp_nodes68 := 0
	for k68b in keys64:
		if wi64.has(k68b):
			var node68: Node = wi64[k68b]["node"]
			for ch68 in node68.get_children():
				if ch68 is OmniLight3D and (ch68 as OmniLight3D).light_energy > 0.5 and (ch68 as OmniLight3D).omni_range >= 6.0:
					lamp_nodes68 += 1
	# occluders: 5 cleared boxes; the 4 enterable buildings' occluder NODE (box*0.94) must not overlap their interior zone
	var occ_ok68 := 0
	var occ_nodes68 := 0
	var occ_mall_nodes68 := 0
	var occ_root68: Node = w64.get_node_or_null("Occluders")
	if occ_root68 != null:
		for oc68 in occ_root68.get_children():
			if oc68 is OccluderInstance3D and (oc68 as OccluderInstance3D).occluder is BoxOccluder3D:
				occ_nodes68 += 1
				if String(oc68.get_meta("occ_kind", "")) == "mall":
					occ_mall_nodes68 += 1
	var occ_pairs68: Array = [["mall", "mall", Vector2(-70.0, -47.0)], ["hospital", "hospital", Vector2(0.0, 112.0)], ["museum", "museum", Vector2(70.0, -109.0)], ["apt101", "apt_lobby", Vector2(336.0, -256.0)]]
	var d68o := ""
	for op68 in occ_pairs68:
		var ikey68: String = String(op68[1])
		var za68: AABB = wi64[ikey68]["zone"]
		var zr68 := Rect2(za68.position.x, za68.position.z, za68.size.x, za68.size.z)
		var cen68: Vector2 = op68[2]
		var clear_rec68 := false
		for b68 in w64.occluder_boxes:
			if bool(b68.get("cleared", false)) and absf(float(b68["cx"]) - cen68.x) < 0.6 and absf(float(b68["cz"]) - cen68.y) < 0.6:
				clear_rec68 = true
		var node_clear68 := false
		if occ_root68 != null:
			for oc68b in occ_root68.get_children():
				if oc68b is OccluderInstance3D and (oc68b as OccluderInstance3D).occluder is BoxOccluder3D:
					var tpos68: Vector3 = (oc68b as OccluderInstance3D).global_position
					if absf(tpos68.x - cen68.x) < 0.8 and absf(tpos68.z - cen68.y) < 0.8:
						var bsz68: Vector3 = ((oc68b as OccluderInstance3D).occluder as BoxOccluder3D).size
						var orect68 := Rect2(tpos68.x - bsz68.x * 0.5, tpos68.z - bsz68.z * 0.5, bsz68.x, bsz68.z)
						var itn68: Rect2 = orect68.intersection(zr68)
						if clear_rec68 and (itn68.size.x <= 0.01 or itn68.size.y <= 0.01):
							node_clear68 = true
		if node_clear68:
			occ_ok68 += 1
		d68o += "%s:%s " % [String(op68[0]), str(node_clear68)]
	# mini-map + big-map interior icons (5)
	var mm68 = main.hud.minimap
	mm68._update_markers()
	var mm_int68: int = int(mm68.marker_counts.get("interiors", 0))
	var bm68 = main.hud.big_map
	bm68._rebuild_items()
	var bm_int68: int = bm68._interior_items.size()
	var t68_ok: bool = door_ok68 == keys64.size() and exit_ok68 == keys64.size() and cam_in68 and arm_in68 < 3.2 and arm_out68 > 4.6 and lamp_nodes68 >= 10 and occ_mall_nodes68 == 1 and occ_ok68 == 4 and mm_int68 == 5 and bm_int68 == 5
	_check(t68_ok, "T68 interior_entry_exit_ux_camera_lamps_occluders_maps", "enter=%d/%d exit=%d/%d [%s] | spring in=%.2f out=%.2f cam_ok=%s | lamps=%d | occluders=%d mall=%d clear=%d/4 [%s] | icons mini=%d big=%d" % [door_ok68, keys64.size(), exit_ok68, keys64.size(), d68, arm_in68, arm_out68, str(cam_in68), lamp_nodes68, occ_nodes68, occ_mall_nodes68, occ_ok68, d68o, mm_int68, bm_int68])

	# T69 — interior triangle budget, interior lamp day→night energy, denser city-wide citizens (48-55) with 105 m
	# visibility culling + no shadows, global MeshInstance budget guard
	var tris_int69 := 0
	var int_mi69 := 0
	if int_root64 != null:
		for mi69 in int_root64.find_children("*", "MeshInstance3D", true, false):
			var m69: MeshInstance3D = mi69
			if m69.mesh != null:
				int_mi69 += 1
				tris_int69 += _mesh_tris(m69.mesh)
	var lamp_mat69: StandardMaterial3D = w64.interiors.mats["lamp_warm"]
	var ml_day69: float = lamp_mat69.emission_energy_multiplier
	main.env_ctrl.select("night")
	await _wait(1.7)
	var ml_night69: float = lamp_mat69.emission_energy_multiplier
	main.env_ctrl.select("day")
	await _wait(1.7)
	var peds69: Array = main.pedestrians
	var ped_total69: int = peds69.size()
	var ped_vis_ok69 := 0
	var ped_shadow_on69 := 0
	var ped_heavy69 := 0
	var zone_counts69: Dictionary = {"downtown": 0, "mall_museum": 0, "hospital": 0, "apartment": 0, "park": 0, "beach": 0, "outer": 0}
	var inside_peds69 := 0
	for p69 in peds69:
		if not is_instance_valid(p69):
			continue
		var all_ok69 := true
		for mi69b in p69.find_children("*", "MeshInstance3D", true, false):
			var pm69: MeshInstance3D = mi69b
			if pm69.mesh == null:
				continue
			if pm69.visibility_range_end >= 95.0 and pm69.visibility_range_end <= 115.0:
				pass
			else:
				all_ok69 = false
			if pm69.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				ped_shadow_on69 += 1
			if _mesh_tris(pm69.mesh) > 15000:
				ped_heavy69 += 1
		if all_ok69:
			ped_vis_ok69 += 1
		var ppos69: Vector3 = p69.global_position
		if w64.interior_at(ppos69) != "":
			inside_peds69 += 1
		var in_hosp69: bool = ppos69.x > -45.0 and ppos69.x < 45.0 and ppos69.z > 76.0 and ppos69.z < 100.0
		var in_mm69: bool = (ppos69.x > -95.0 and ppos69.x < -45.0 and ppos69.z < -15.0 and ppos69.z > -120.0) or (ppos69.x > 45.0 and ppos69.x < 95.0 and ppos69.z < -80.0 and ppos69.z > -120.0)
		if in_hosp69:
			zone_counts69["hospital"] += 1
		elif in_mm69:
			zone_counts69["mall_museum"] += 1
		elif ppos69.x > 300.0:
			zone_counts69["apartment"] += 1
		elif ppos69.z > 300.0:
			zone_counts69["beach"] += 1
		elif ppos69.z < -185.0 and absf(ppos69.x) < 190.0:
			zone_counts69["park"] += 1
		elif absf(ppos69.x) < 160.0 and absf(ppos69.z) < 100.0 and absf(ppos69.z) > 5.0:
			zone_counts69["downtown"] += 1
		else:
			zone_counts69["outer"] += 1
	var zones_ok69 := true
	for zk69 in zone_counts69.keys():
		if int(zone_counts69[zk69]) < 3:
			zones_ok69 = false
	var mesh_inst_total69: int = main.find_children("*", "MeshInstance3D", true, false).size()
	var t69_ok: bool = int_mi69 == 15 and tris_int69 <= 60000 and ml_day69 >= 1.0 and ml_night69 > ml_day69 + 0.4 and ped_total69 >= 48 and ped_total69 <= 55 and ped_vis_ok69 == ped_total69 and ped_shadow_on69 == 0 and ped_heavy69 <= 2 and inside_peds69 >= 5 and zones_ok69 and mesh_inst_total69 <= 3200
	_check(t69_ok, "T69 interior_budget_lamps_citizens_48_55_cull105_zones", "interior meshes=%d tris=%d | lamp warm day=%.2f→night=%.2f | peds=%d vis95_115=%d shadow_on=%d heavy(>15k)=%d inside=%d zones=%s | MeshInstances(total)=%d" % [int_mi69, tris_int69, ml_day69, ml_night69, ped_total69, ped_vis_ok69, ped_shadow_on69, ped_heavy69, inside_peds69, str(zone_counts69), mesh_inst_total69])

	# T70 — soft smoke / fire / explosion particle textures (real-device 6068 "연기가 사각형이네"): every vehicle and
	# helicopter CPUParticles3D quad material carries smoke_puff.png / fx_glow.png with alpha, unshaded, BILLBOARD_PARTICLES
	var smoke_tex70: Texture2D = load("res://assets/textures/fx/smoke_puff.png") as Texture2D
	var glow_tex70: Texture2D = load("res://assets/textures/fx/fx_glow.png") as Texture2D
	var tex_ok70: bool = smoke_tex70 != null and glow_tex70 != null and smoke_tex70.get_width() == 128 and smoke_tex70.get_height() == 128 and glow_tex70.get_width() == 128 and glow_tex70.get_height() == 128
	var corner_ok70 := false
	if tex_ok70:
		var si70: Image = smoke_tex70.get_image()
		var gi70: Image = glow_tex70.get_image()
		corner_ok70 = si70 != null and gi70 != null and si70.get_pixel(0, 0).a < 0.02 and si70.get_pixel(127, 127).a < 0.02 and si70.get_pixel(64, 64).a > 0.5 and gi70.get_pixel(0, 0).a < 0.02 and gi70.get_pixel(64, 64).a > 0.5
	var part_total70 := 0
	var part_ok70 := 0
	var part_detail70 := ""
	var parts70: Array = []
	for v70 in main.vehicles:
		if is_instance_valid(v70):
			parts70.append(["veh_smoke", v70.smoke_particles, smoke_tex70])
			parts70.append(["veh_fire", v70.fire_particles, glow_tex70])
			parts70.append(["veh_blast", v70.blast_particles, glow_tex70])
	for h70 in main.helicopters:
		if is_instance_valid(h70):
			parts70.append(["heli_smoke", h70.smoke_trail, smoke_tex70])
			parts70.append(["heli_sparks", h70.sparks, glow_tex70])
			parts70.append(["heli_fireball", h70.fireball, glow_tex70])
			parts70.append(["heli_plume", h70.smoke_plume, smoke_tex70])
	for pr70 in parts70:
		var pn70 = pr70[1]
		var want_tex70: Texture2D = pr70[2]
		if pn70 == null or not is_instance_valid(pn70):
			continue
		part_total70 += 1
		var qm70: QuadMesh = (pn70 as CPUParticles3D).mesh as QuadMesh
		var pm70: StandardMaterial3D = (qm70.material as StandardMaterial3D) if qm70 != null else null
		var okp70: bool = pm70 != null and pm70.albedo_texture != null and want_tex70 != null and pm70.albedo_texture == want_tex70 and pm70.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and pm70.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and pm70.billboard_mode == BaseMaterial3D.BILLBOARD_PARTICLES and pm70.vertex_color_use_as_albedo
		if okp70:
			part_ok70 += 1
		elif String(pr70[0]) in ["veh_smoke", "heli_plume"]:
			part_detail70 += "BAD_%s " % String(pr70[0])
	if part_detail70 == "":
		part_detail70 = "veh_smoke=smoke_puff.png heli_plume=smoke_puff.png"
	var t70_ok: bool = tex_ok70 and corner_ok70 and part_total70 >= 40 and part_ok70 == part_total70
	_check(t70_ok, "T70 smoke_fire_explosion_particles_soft_textures", "smoke_puff=%s fx_glow=%s 128x128=%s corner_alpha0=%s | textured_particle_materials=%d/%d | %s" % [str(smoke_tex70 != null), str(glow_tex70 != null), str(tex_ok70), str(corner_ok70), part_ok70, part_total70, part_detail70])


func _run_v09() -> void:
	# ================= v0.9.0 tests (T71–T75) =================

	# T71 — Forward Mobile (Vulkan) renderer switch: project.godot selects the "mobile" rendering method for
	# desktop + mobile, the "Mobile" feature tag replaces "GL Compatibility"; every custom shader and the
	# interior-mapping ShaderMaterial + HDRI panorama sky + FX StandardMaterial3D pipeline load/parse cleanly.
	# (Headless Godot parses shader source only — GPU driver compilation / Vulkan first boot / 60 fps on the
	# Galaxy S26 are NOT measurable in CI.)
	var method71: String = String(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))
	var method_m71: String = String(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", ""))
	var feats71: PackedStringArray = ProjectSettings.get_setting("application/config/features", PackedStringArray())
	var feat_mobile71 := false
	var feat_gl71 := false
	for f71 in feats71:
		if String(f71) == "Mobile":
			feat_mobile71 = true
		if String(f71).to_lower().contains("compat"):
			feat_gl71 = true
	var shaders71 := ["res://scripts/interior_mapping.gdshader", "res://scripts/tree_wind.gdshader", "res://scripts/sky_shader.gdshader", "res://scripts/water.gdshader", "res://scripts/sand.gdshader"]
	var sh_ok71 := 0
	var sh_bad71 := ""
	for sp71 in shaders71:
		var sh71 = load(sp71) if ResourceLoader.exists(sp71) else null
		if sh71 is Shader and (sh71 as Shader).code.length() > 80:
			sh_ok71 += 1
		else:
			sh_bad71 += String(sp71).get_file() + " "
	var im71: Dictionary = main.world.interior_mapping
	var mat71: ShaderMaterial = im71.get("mat", null)
	var mmi71: MultiMeshInstance3D = im71.get("mmi", null)
	var im_ok71: bool = mat71 != null and mat71.shader != null and int(im71.get("panels", 0)) == 0 and int(im71.get("dropped", 0)) >= 300 and (mmi71 == null or not is_instance_valid(mmi71))
	var sky71: bool = main.env_ctrl.hdri_ok and main.env_ctrl.sky_mat is PanoramaSkyMaterial and (main.env_ctrl.sky_mat as PanoramaSkyMaterial).panorama != null
	var fx71_ok: bool = ResourceLoader.exists("res://assets/textures/fx/smoke_puff.png") and ResourceLoader.exists("res://scripts/fx_materials.gd") and main.env_ctrl.sun != null and main.env_ctrl.fill != null
	var t71_ok: bool = method71 == "mobile" and method_m71 == "mobile" and feat_mobile71 and not feat_gl71 and sh_ok71 == shaders71.size() and im_ok71 and sky71 and fx71_ok
	var t71_detail := "rendering_method=%s .mobile=%s features=%s (Mobile=%s GL_Compatibility=%s) | custom shaders parsed=%d/%d [%s] | interior_mapping flush-panels ShaderMaterial=%s | HDRI PanoramaSkyMaterial=%s | FX + sun/fill lights=%s" % [method71, method_m71, str(feats71), str(feat_mobile71), str(feat_gl71), sh_ok71, shaders71.size(), sh_bad71, str(im_ok71), str(sky71), str(fx71_ok)]
	_check(t71_ok, "T71 forward_mobile_vulkan_renderer_shaders_parse", t71_detail)

	# T72 — golden-hour day lighting: LOW warm sun (pitch -18..-32°, warm ivory-gold colour, energy >= 1.25) against
	# a shadowless COOL sky-blue fill (b >= r + 0.3), softer depth fog, calmer desaturated asphalt — and the light
	# sky-blue HDRI day sky is UNTOUCHED (sky_energy 1.05 / exposure 0.80; T53 still enforces dark_navy < 2 %).
	var en72 = main.env_ctrl
	main.env_ctrl.select("day")
	await _wait(1.7)
	var dp72: Dictionary = en72.PRESETS["day"]
	var sun_pitch72: float = float(dp72["sun_pitch"])
	var sc72: Color = dp72["sun_color"]
	var fc72: Color = en72.fill.light_color
	var fill_e72: float = en72.fill.light_energy
	var warm_ok72: bool = sun_pitch72 <= -18.0 and sun_pitch72 >= -32.0 and sc72.r > sc72.g and sc72.g > sc72.b and (sc72.r - sc72.b) >= 0.25 and float(dp72["sun_energy"]) >= 1.25
	var cool_ok72: bool = en72.fill != null and en72.fill.visible and not en72.fill.shadow_enabled and fc72.b > fc72.r + 0.3 and fill_e72 >= 0.2 and fill_e72 < float(dp72["sun_energy"])
	var split_ok72: bool = float(dp72["sun_energy"]) / maxf(fill_e72, 0.001) >= 3.0
	var fogc72: Color = dp72["fog_color"]
	var fog_ok72: bool = float(dp72["fog_begin"]) >= 70.0 and float(dp72["fog_begin"]) <= 120.0 and float(dp72["fog_end"]) >= 700.0 and float(dp72["fog_density"]) <= 0.30 and fogc72.b >= fogc72.r
	var sky_keep72: bool = absf(float(dp72["sky_energy"]) - 1.05) < 0.001 and absf(float(dp72["exposure"]) - 0.80) < 0.001 and en72.sky_mat is PanoramaSkyMaterial and (en72.sky_mat as PanoramaSkyMaterial).panorama == en72.hdri_textures["day"]
	var asp72: Color = main.world.mat_asphalt.albedo_color
	var asp_max72: float = maxf(asp72.r, maxf(asp72.g, asp72.b))
	var asp_min72: float = minf(asp72.r, minf(asp72.g, asp72.b))
	var sat72: float = (asp_max72 - asp_min72) / maxf(asp_max72, 0.001)   # HSV saturation (calm, near-neutral grey)
	var asphalt_ok72: bool = sat72 <= 0.08 and asp_max72 >= 0.60 and asp_max72 <= 0.75 and asp72.b >= asp72.r
	var sun_rot72: Vector3 = en72.sun.rotation_degrees
	var state_ok72: bool = absf(sun_rot72.x - sun_pitch72) < 0.1 and absf(en72.sun.light_energy - float(dp72["sun_energy"])) < 0.01 and absf(en72.env.fog_depth_begin - float(dp72["fog_begin"])) < 0.1 and absf(en72.fill.light_energy - fill_e72) < 0.01
	var t72_ok: bool = warm_ok72 and cool_ok72 and split_ok72 and fog_ok72 and sky_keep72 and asphalt_ok72 and state_ok72
	var t72_detail := "day sun: pitch=%.0f° colour=(%.2f,%.2f,%.2f) energy=%.2f (warm=%s) | cool fill: visible=%s shadow=%s colour=(%.2f,%.2f,%.2f) energy=%.2f ratio=%.1f:1 (cool=%s) | fog begin=%.0f end=%.0f density=%.2f colour=%s (ok=%s) | asphalt HSV s=%.3f v=%.2f (ok=%s) | day sky untouched: sky_energy=%.2f exposure=%.2f dark_navy(T53)<2%%=%s | live state applied=%s" % [sun_pitch72, sc72.r, sc72.g, sc72.b, float(dp72["sun_energy"]), str(warm_ok72), str(en72.fill.visible), str(en72.fill.shadow_enabled), fc72.r, fc72.g, fc72.b, fill_e72, float(dp72["sun_energy"]) / maxf(fill_e72, 0.001), str(cool_ok72), float(dp72["fog_begin"]), float(dp72["fog_end"]), float(dp72["fog_density"]), str(fogc72), str(fog_ok72), sat72, asp_max72, str(asphalt_ok72), float(dp72["sky_energy"]), float(dp72["exposure"]), str(sky_keep72), str(state_ok72)]
	_check(t72_ok, "T72 golden_hour_warm_sun_cool_fill_soft_fog_calm_asphalt", t72_detail)

	# T73 — automotive CLEAR-COAT on every vehicle paint surface (clearcoat_enabled, clearcoat 0.85–1.00,
	# clearcoat_roughness 0.06–0.12, roughness 0.24–0.42, metallic <= 0.50) + 2–4 box-projected UPDATE_ONCE
	# ReflectionProbes placed over the downtown plaza / HELLO MALL front / beach road.
	var paints73 := 0
	var paint_cc_ok73 := 0
	var paint_bad73 := 0
	var cc_min73 := 9.0
	var ccr_max73 := 0.0
	var cc_sample73 := ""
	for v73 in main.vehicles:
		if not is_instance_valid(v73):
			continue
		for m73 in v73.find_children("*", "MeshInstance3D", true, false):
			var mi73: MeshInstance3D = m73
			if mi73.mesh == null:
				continue
			for si73 in mi73.mesh.get_surface_count():
				var mat73: Material = mi73.get_surface_override_material(si73)
				if mat73 == null:
					mat73 = mi73.mesh.surface_get_material(si73)
				if not (mat73 is StandardMaterial3D):
					continue
				var sm73: StandardMaterial3D = mat73
				var nm73: String = String(sm73.resource_name).to_lower()
				if nm73.contains("paint") and not nm73.contains("rim"):
					paints73 += 1
					if sm73.clearcoat_enabled and sm73.clearcoat >= 0.85 and sm73.clearcoat <= 1.0 and sm73.clearcoat_roughness >= 0.06 and sm73.clearcoat_roughness <= 0.12 and sm73.roughness >= 0.24 and sm73.roughness <= 0.42 and sm73.metallic <= 0.50:
						paint_cc_ok73 += 1
					else:
						paint_bad73 += 1
					cc_min73 = minf(cc_min73, sm73.clearcoat)
					ccr_max73 = maxf(ccr_max73, sm73.clearcoat_roughness)
					if cc_sample73 == "":
						cc_sample73 = "%s cc=%.2f ccr=%.2f rough=%.2f metal=%.2f" % [nm73, sm73.clearcoat, sm73.clearcoat_roughness, sm73.roughness, sm73.metallic]
	var probes73: Array = main.world.reflection_probes
	var probe_node73: Node = main.world.get_node_or_null("ReflectionProbes")
	var probes_ok73 := 0
	var probe_children73: Array = probe_node73.get_children() if probe_node73 != null else []
	var probe_detail73 := ""
	var kinds73 := {}
	for pr73 in probes73:
		var rp73: ReflectionProbe = pr73
		var ok73: bool = is_instance_valid(rp73) and rp73.box_projection and rp73.update_mode == ReflectionProbe.UPDATE_ONCE and not rp73.enable_shadows and rp73.size.x >= 60.0 and rp73.size.z >= 60.0 and probe_children73.has(rp73) and rp73.intensity > 0.0
		if ok73:
			probes_ok73 += 1
		kinds73[String(rp73.get_meta("probe_kind", ""))] = rp73.position
		probe_detail73 += "%s@%s " % [String(rp73.get_meta("probe_kind", "?")), str(rp73.position.snapped(Vector3.ONE * 1.0))]
	var near_ok73: bool = kinds73.has("downtown_plaza") and (kinds73["downtown_plaza"] as Vector3).distance_to(Vector3(0.0, 10.0, -26.0)) < 30.0 and kinds73.has("hello_mall_front") and (kinds73["hello_mall_front"] as Vector3).distance_to(Vector3(-70.0, 10.0, -22.0)) < 30.0 and kinds73.has("beach_road") and (kinds73["beach_road"] as Vector3).z > 250.0
	var t73_ok: bool = paints73 >= 40 and paint_cc_ok73 == paints73 and paint_bad73 == 0 and probes73.size() >= 2 and probes73.size() <= 4 and probes_ok73 == probes73.size() and near_ok73
	var t73_detail := "paint materials=%d clearcoat_ok=%d bad=%d clearcoat_min=%.2f clearcoat_rough_max=%.2f [%s] | reflection probes=%d ok=%d box_projection+UPDATE_ONCE+no_shadow+size>=60m [%s] near downtown/mall/beach=%s" % [paints73, paint_cc_ok73, paint_bad73, cc_min73, ccr_max73, cc_sample73, probes73.size(), probes_ok73, probe_detail73, str(near_ok73)]
	_check(t73_ok, "T73 car_clearcoat_paint_reflection_probes", t73_detail)

	# T74 — wanted-star chase escalation (GTA style): ★2 = 1–2 patrol cars + 2–3 officers (chasing, light bar ON);
	# ★4 = 4–6 cars incl. police SUV + 4–6 officers + roadblock across the road AHEAD on a real road;
	# ★5 = 6–8 cars + police HELICOPTER orbiting overhead with searchlight (police layer -> shootable).
	var ch74 = main.chase
	main.player.revive_full()
	main.player.hp = main.player.max_hp
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	main.chase.cleanup_all()
	ch74.test_active = true
	await _wait(0.3)
	_t74_base_veh = main.vehicles.size()
	_t74_base_off = main.officers.size()
	main.player.revive_full()
	main.player.hp = main.player.max_hp
	main.player.global_position = Vector3(0.0, 0.8, 10.5)
	main.player.velocity = Vector3.ZERO
	await _wait(0.25)
	var tgt_ok74: bool = int(ch74.wanted_targets(1)["cars"]) == 1 and int(ch74.wanted_targets(1)["officers"]) == 2 and int(ch74.wanted_targets(2)["cars"]) == 2 and int(ch74.wanted_targets(2)["officers"]) == 3 and int(ch74.wanted_targets(2)["roadblocks"]) == 0 and not bool(ch74.wanted_targets(2)["heli"]) and int(ch74.wanted_targets(3)["cars"]) == 4 and int(ch74.wanted_targets(4)["cars"]) == 6 and int(ch74.wanted_targets(4)["officers"]) == 6 and int(ch74.wanted_targets(4)["roadblocks"]) == 2 and int(ch74.wanted_targets(5)["cars"]) == 8 and bool(ch74.wanted_targets(5)["heli"])

	# ---- ★2 : patrol car(s) + officers ----
	main.wanted = 2
	main.heat = 28.0
	main.hud.set_wanted(2)
	ch74.on_wanted_changed()
	ch74.force_sync(30)
	var cars2: int = ch74.count_alive_cars()
	var off2: int = ch74.count_officers()
	var rb2: int = ch74.count_roadblocks()
	var heli2: bool = ch74.has_heli()
	var drive_ok74 := true
	var lightbar_ok74 := true
	var first_car74 = null
	for c74 in ch74.cars:
		if not is_instance_valid(c74) or bool(c74.get("destroyed")):
			continue
		if first_car74 == null:
			first_car74 = c74
		if c74.driver == null or not c74.driver.has_method("get_vehicle_input") or not bool(c74.driver.chasing) or not bool(c74.is_police):
			drive_ok74 = false
		if c74.lightbar_red_mat == null or c74.lightbar_blue_mat == null:
			lightbar_ok74 = false
	var lb_e74: Array = [0.0, 0.0]
	if first_car74 != null:
		first_car74.set_lightbar_time(0.10)
		lb_e74 = first_car74.lightbar_energies()
	var lb_on74: bool = maxf(float(lb_e74[0]), float(lb_e74[1])) >= 1.2 and maxf(float(lb_e74[0]), float(lb_e74[1])) <= 1.8
	var nearest_before74 := 9999.0
	var nearest_after74 := 9999.0
	if first_car74 != null and is_instance_valid(first_car74):
		nearest_before74 = Vector2(first_car74.global_position.x - main.player.global_position.x, first_car74.global_position.z - main.player.global_position.z).length()
		for i in 9:
			await _wait(0.2)
			main.player.hp = main.player.max_hp
		if is_instance_valid(first_car74):
			nearest_after74 = Vector2(first_car74.global_position.x - main.player.global_position.x, first_car74.global_position.z - main.player.global_position.z).length()
	var moved74: bool = first_car74 != null and is_instance_valid(first_car74) and (nearest_after74 < nearest_before74 - 8.0 or absf(float(first_car74.vel_fwd)) > 5.0)
	var s2_ok: bool = cars2 >= 1 and cars2 <= 2 and off2 == 0 and rb2 == 0 and not heli2 and drive_ok74 and lightbar_ok74 and lb_on74 and moved74

	# ---- ★4 : car swarm incl. SUV + officers + roadblock across the road ahead ----
	main.wanted = 4
	main.heat = 28.0
	main.hud.set_wanted(4)
	ch74.on_wanted_changed()
	ch74.force_sync(40)
	var cars4: int = ch74.count_alive_cars()
	var off4: int = ch74.count_officers()
	var rb4: int = ch74.count_roadblocks()
	var heli4: bool = ch74.has_heli()
	var suv4 := 0
	for c74b in ch74.cars:
		if is_instance_valid(c74b) and String(c74b.get_meta("chase_kind", "")) == "suv":
			suv4 += 1
	var rb_ahead_ok74 := false
	var rb_road_ok74 := false
	var rb_cars_ok74 := 0
	var rb_detail74 := ""
	if ch74.roadblocks.size() > 0:
		var rbrec74: Dictionary = ch74.roadblocks[0]
		var rbc74: Vector3 = rbrec74["center"]
		var py74: float = float(main.player.yaw)
		var fwd74 := Vector3(-sin(py74), 0.0, -cos(py74))
		var rel74: Vector3 = rbc74 - main.player.global_position
		rel74.y = 0.0
		rb_ahead_ok74 = rel74.dot(fwd74) >= 20.0 and rel74.length() <= 140.0
		for rr74 in main.world.road_rects:
			var r74: Rect2 = rr74
			if r74.grow(6.0).has_point(Vector2(rbc74.x, rbc74.z)):
				rb_road_ok74 = true
		for rbv74 in rbrec74["cars"]:
			if is_instance_valid(rbv74) and String(rbv74.get_meta("chase_role", "")) == "roadblock":
				rb_cars_ok74 += 1
		var barrier74 = rbrec74.get("barrier")
		rb_detail74 = "rb=%d center=(%.0f,%.0f) ahead=%.0f m on_road=%s blocker_cars=%d barrier=%d | " % [rb4, rbc74.x, rbc74.z, rel74.dot(fwd74), str(rb_road_ok74), rb_cars_ok74, barrier74.get_child_count() if is_instance_valid(barrier74) else 0]
	var s4_ok: bool = cars4 >= 4 and cars4 <= 6 and off4 == 0 and rb4 >= 1 and rb4 <= 2 and rb_ahead_ok74 and rb_road_ok74 and rb_cars_ok74 >= 3 and not heli4

	# ---- ★5 : 8 cars + airborne police helicopter (orbit + searchlight + shootable) ----
	main.wanted = 5
	main.heat = 28.0
	main.hud.set_wanted(5)
	ch74.on_wanted_changed()
	ch74.force_sync(40)
	var cars5: int = ch74.count_alive_cars()
	var heli5: bool = ch74.has_heli()
	var h74 = ch74.chase_heli if heli5 else null
	var heli_cfg_ok74: bool = heli5 and int(h74.state) == 1 and bool(h74.ai_chase) and h74.ai_search_light != null and h74.ai_search_light.visible and (int(h74.collision_layer) & 4) != 0 and h74.has_method("take_damage") and h74.has_method("enable_ai_chase")
	var heli_air_ok74 := false
	var heli_detail74 := "none"
	if heli5:
		for i in 8:
			await _wait(0.2)
			main.player.hp = main.player.max_hp
		if is_instance_valid(h74):
			var hrel74: Vector3 = h74.global_position - main.player.global_position
			var hdist74: float = Vector2(hrel74.x, hrel74.z).length()
			heli_air_ok74 = int(h74.state) == 1 and hrel74.y >= 15.0 and hdist74 <= 95.0 and h74.ai_search_light.visible
			heli_detail74 = "heli state=%d y=+%.0f m orbit=%.0f m searchlight=%s layer=%d hp=%.0f" % [int(h74.state), hrel74.y, hdist74, str(h74.ai_search_light.visible), int(h74.collision_layer), float(h74.ai_hp)]
	var s5_ok: bool = cars5 >= 6 and cars5 <= 8 and heli5 and heli_cfg_ok74 and heli_air_ok74
	var t74_ok: bool = tgt_ok74 and s2_ok and s4_ok and s5_ok
	var t74_detail := "★2: cars=%d(1-2) officers=%d(0 pop-in) rb=%d heli=%s driver_chase=%s lightbar_on=%s(%.1f) | moved %.0f->%.0f m -> %s || ★4: cars=%d(4-6) suv=%d officers=%d(0 pop-in) heli=%s %s -> %s || ★5: cars=%d(6-8) %s -> %s || targets=%s" % [cars2, off2, rb2, str(heli2), str(drive_ok74), str(lb_on74), maxf(float(lb_e74[0]), float(lb_e74[1])), nearest_before74, nearest_after74, str(s2_ok), cars4, suv4, off4, str(heli4), rb_detail74, str(s4_ok), cars5, heli_detail74, str(s5_ok), str(tgt_ok74)]
	_check(t74_ok, "T74 wanted_star_chase_cars_officers_roadblock_heli", t74_detail)

	# T75 — `v0.7.0 destruction reuse on chase cars (damage -> fuse -> explosion) + helicopter shoot-down
	# (take_damage -> engine fail -> crash explosion) + siren ON while wanted → wanted 0 stand-down:
	# drivers pull over (chasing=false), far spawned units are freed immediately, siren stops, baseline restored.
	var ch75 = main.chase
	var ev0_75: int = main.vehicle_explosion_events
	await _wait(0.2)
	main.player.hp = main.player.max_hp
	var siren_on75: bool = main.sound.siren_active and main.sound.streams.has("siren") and main.sound.loops.has("siren") and main.sound.streams["siren"].get_length() > 3.0
	# ---- helicopter shoot-down ----
	main.wanted = 5
	main.heat = 28.0
	main.hud.set_wanted(5)
	ch75.on_wanted_changed()
	ch75.force_sync(30)
	var down0_75: int = ch75.heli_down_count
	var h75 = ch75.chase_heli if ch75.has_heli() else null
	var heli_dmg_ok75 := false
	var heli_fall75 := false
	var heli_down75 := false
	if h75 != null and is_instance_valid(h75):
		h75.take_damage(34.0)
		var hp_a1: float = h75.ai_hp
		h75.take_damage(34.0)
		h75.take_damage(34.0)
		heli_dmg_ok75 = hp_a1 < 100.0 and h75.ai_hp <= 0.0 and h75.ai_damage_taken >= 100.0
		heli_fall75 = int(h75.state) == 2   # ENGINE_FAIL (falling)
		if is_instance_valid(h75) and h75.state == 2:
			var hp_now: Vector3 = h75.global_position
			h75.global_position = Vector3(hp_now.x, minf(hp_now.y, 8.0), hp_now.z)   # fast-forward the fall for the test
		for i in 45:
			await _wait(0.15)
			main.player.hp = main.player.max_hp
			if ch75.heli_down_count > down0_75:
				heli_down75 = true
				break
	# ---- chase car destroyed by the existing v0.7.0 damage -> fuse -> explosion pipeline ----
	ch75.force_sync(30)
	var target_car75 = null
	for c75 in ch75.cars:
		if is_instance_valid(c75) and not bool(c75.get("destroyed")):
			target_car75 = c75
			break
	var car_exploded75 := false
	var car_expl_ok75 := false
	if target_car75 != null:
		main.player.hp = main.player.max_hp
		target_car75.damage(250.0)
		for i in 34:
			await _wait(0.15)
			main.player.hp = main.player.max_hp
			if target_car75.destroyed:
				car_exploded75 = true
				break
		car_expl_ok75 = car_exploded75 and int(target_car75.explosion_count) >= 1 and main.vehicle_explosion_events > ev0_75
	var wrecks75: int = ch75.total_wrecks
	# ---- wanted 0 -> stand-down ----
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	ch75.on_wanted_changed()
	main.player.hp = main.player.max_hp
	await _wait(0.3)
	main.player.hp = main.player.max_hp
	var near_still75: int = ch75.cars.size()
	var stopped75 := near_still75 > 0
	for c75b in ch75.cars:
		if is_instance_valid(c75b) and c75b.driver != null and bool(c75b.driver.chasing):
			stopped75 = false
	# teleport far away: every remaining spawned unit is far -> reaped on the next ticks
	main.player.global_position = Vector3(300.0, 0.8, -250.0)
	main.player.velocity = Vector3.ZERO
	await _wait(0.7)
	main.player.hp = main.player.max_hp
	var units_after75: int = ch75.cars.size() + ch75.officers.size() + ch75.roadblocks.size() + (1 if ch75.has_heli() else 0)
	var siren_off75: bool = not main.sound.siren_active
	var base_ok75: bool = main.vehicles.size() == _t74_base_veh and main.officers.size() == _t74_base_off and not ch75.chase_running() and units_after75 == 0
	var t75_ok: bool = siren_on75 and heli_dmg_ok75 and heli_fall75 and heli_down75 and car_expl_ok75 and wrecks75 >= 1 and stopped75 and near_still75 > 0 and siren_off75 and base_ok75
	var t75_detail := "siren_on=%s | heli shootdown: dmg_ok=%s → ENGINE_FAIL=%s → crashed(down %d→%d)=%s | car explosion reuse: destroyed=%s expl=%s events %d→%d wrecks_stat=%d | wanted0: near_cars=%d drivers_stopped=%s | far cleanup: units_after=%d running=%s siren_off=%s | baseline vehicles=%d→%d officers=%d→%d -> %s" % [str(siren_on75), str(heli_dmg_ok75), str(heli_fall75), down0_75, ch75.heli_down_count, str(heli_down75), str(car_exploded75), str(car_expl_ok75), ev0_75, main.vehicle_explosion_events, wrecks75, near_still75, str(stopped75), units_after75, str(ch75.chase_running()), str(siren_off75), _t74_base_veh, main.vehicles.size(), _t74_base_off, main.officers.size(), str(base_ok75)]
	_check(t75_ok, "T75 wanted_clear_standdown_cleanup_siren_chase_car_heli_destroy", t75_detail)
	ch75.test_active = false
	ch75.cleanup_all()
	main.player.revive_full()



func _run_v10() -> void:
	# ================= v1.0.0 tests (T76–T80) =================
	# T76 — icon-based UI: every PNG in assets/icons loads (256x256 RGBA, transparent bg, mipmapped .import),
	#        the HUD / phone / settings slots actually use the PNG textures, and zero emoji codepoints exist in
	#        the UI sources or live UI strings.
	var ICONS_V10 := [
		"ui_jump", "ui_sprint", "ui_crosshair", "ui_enter_door", "ui_car_enter",
		"ui_steering_wheel", "ui_pedal_gas", "ui_pedal_brake", "ui_car_exit", "ui_horn", "ui_headlight",
		"ui_sun", "ui_sunset", "ui_moon", "ui_settings", "ui_phone", "ui_pause",
		"ui_sound_on", "ui_sound_off", "ui_close", "ui_back", "ui_home", "ui_joystick",
		"ui_app_time", "ui_app_map", "ui_app_garage", "ui_app_camera", "ui_app_shield", "ui_app_settings",
	]
	var icons_loaded76 := 0
	var icons_bad76 := ""
	var icons_mip76 := 0
	var icons_alpha76 := 0
	for nm76 in ICONS_V10:
		var path76: String = "res://assets/icons/" + String(nm76) + ".png"
		if not ResourceLoader.exists(path76):
			icons_bad76 += String(nm76) + ":missing "
			continue
		var tex76: Texture2D = load(path76)
		if tex76 == null:
			icons_bad76 += String(nm76) + ":load "
			continue
		var img76: Image = tex76.get_image()
		var ok76: bool = tex76.get_width() == 256 and tex76.get_height() == 256 and img76 != null and not img76.is_empty()
		if ok76:
			var corner76: Color = img76.get_pixel(0, 0)
			var used76: Rect2i = img76.get_used_rect()
			if corner76.a < 0.01 and used76.size.x > 64 and used76.size.y > 64:
				icons_alpha76 += 1
			else:
				ok76 = false
		var imp76 := FileAccess.get_file_as_string(path76 + ".import")
		if imp76.contains("mipmaps/generate=true"):
			icons_mip76 += 1
		if ok76:
			icons_loaded76 += 1
		else:
			icons_bad76 += String(nm76) + ":fmt "
	var hud_icons_used76: int = 0
	for k76 in ["day", "sunset", "night"]:
		if main.hud.time_btns.has(k76) and main.hud.time_btns[k76].icon != null:
			hud_icons_used76 += 1
	if main.hud.settings_btn != null and main.hud.settings_btn.icon != null:
		hud_icons_used76 += 1
	if main.hud.pause_btn != null and main.hud.pause_btn.icon != null:
		hud_icons_used76 += 1
	if main.hud.phone.toggle_btn != null and main.hud.phone.toggle_btn.icon_tex != null:
		hud_icons_used76 += 1
	var act_icons76: int = 0
	for b76 in [main.hud.attack_btn, main.hud.jump_btn, main.hud.enter_btn, main.hud.sprint_btn, main.hud.exit_btn, main.hud.horn_btn]:
		if b76 != null and b76.icon_tex != null:
			act_icons76 += 1
	var wheel_icons76: int = 0
	for b76b in [main.hud.steering_wheel, main.hud.gas_pedal, main.hud.brake_pedal]:
		if b76b != null and b76b.icon_tex != null:
			wheel_icons76 += 1
	var apps_icons76: int = 0
	for ab76 in main.hud.phone.app_buttons.values():
		if ab76 != null and ab76.icon_tex != null:
			apps_icons76 += 1
	var set_icons76: int = 0
	if main.hud.settings_ui != null:
		for sb76 in main.hud.settings_ui.scheme_btns.values():
			if sb76.icon_tex != null:
				set_icons76 += 1
		for st76 in main.hud.settings_ui.time_btns.values():
			if st76.icon_tex != null:
				set_icons76 += 1
	# emoji scan — source files + live UI strings
	var emoji_bad76 := ""
	var emoji_n76 := 0
	var scan_files76 := ["hud.gd", "phone_ui.gd", "phone_button.gd", "phone_status_draw.gd", "settings_ui.gd",
		"touch_button.gd", "touch_steering_wheel.gd", "touch_pedal.gd", "touch_slider.gd", "speedometer.gd"]
	for sf76 in scan_files76:
		var src76 := FileAccess.get_file_as_string("res://scripts/" + String(sf76))
		for ci76 in src76.length():
			var cp76: int = src76.unicode_at(ci76)
			if (cp76 >= 0x1F000 and cp76 <= 0x1FAFF) or (cp76 >= 0x2600 and cp76 <= 0x27BF) or (cp76 >= 0x1F1E6 and cp76 <= 0x1F1FF) or cp76 == 0xFE0F or (cp76 >= 0x2B00 and cp76 <= 0x2B55):
				emoji_n76 += 1
				emoji_bad76 += String(sf76) + "@" + str(ci76) + " "
				break
	for nd76 in main.hud.find_children("*", "", true, false):
		var txts76: Array = []
		if nd76 is Label:
			txts76.append((nd76 as Label).text)
		elif nd76 is Button:
			txts76.append((nd76 as Button).text)
		var lv76 = nd76.get("label")
		if lv76 != null:
			txts76.append(String(lv76))
		var cv76 = nd76.get("caption")
		if cv76 != null:
			txts76.append(String(cv76))
		var sv76 = nd76.get("sub")
		if sv76 != null:
			txts76.append(String(sv76))
		for t76 in txts76:
			var ts76: String = String(t76)
			for ci76b in ts76.length():
				var cp76b: int = ts76.unicode_at(ci76b)
				if (cp76b >= 0x1F000 and cp76b <= 0x1FAFF) or (cp76b >= 0x2600 and cp76b <= 0x27BF) or (cp76b >= 0x1F1E6 and cp76b <= 0x1F1FF) or cp76b == 0xFE0F or (cp76b >= 0x2B00 and cp76b <= 0x2B55):
					emoji_n76 += 1
					emoji_bad76 += "ui:" + ts76 + " "
					break
	var t76_ok: bool = icons_loaded76 == ICONS_V10.size() and icons_mip76 == ICONS_V10.size() and icons_alpha76 == ICONS_V10.size() \
		and hud_icons_used76 == 6 and act_icons76 == 6 and wheel_icons76 == 3 and apps_icons76 == 6 and set_icons76 == 5 \
		and emoji_n76 == 0
	var t76_detail := "png=%d/%d (256px, alpha bg %d, mipmap %d) bad=[%s] | used: top=%d/6 actions=%d/6 drive=%d/3 phone_apps=%d/6 settings=%d/5 | emoji_hits=%d [%s]" % [icons_loaded76, ICONS_V10.size(), icons_alpha76, icons_mip76, icons_bad76, hud_icons_used76, act_icons76, wheel_icons76, apps_icons76, set_icons76, emoji_n76, emoji_bad76]
	_check(t76_ok, "T76 ui_icons_png_loaded_no_emoji", t76_detail)

	# T77 — driving mode auto-switch: seated in a car hides the on-foot joystick + attack/jump/sprint/enter
	# buttons and shows the steering wheel + gas/brake pedals + exit/horn + speedometer (all non-overlapping);
	# leaving the car restores the on-foot set; helicopter flight keeps its joystick + flight buttons.
	main.player.revive_full()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	await _wait(0.35)
	main.hud.set_drive_scheme("wheel")
	await _wait(0.15)
	var hud77 = main.hud
	var foot_ok77: bool = (not hud77.drive_mode) and hud77.joystick != null and hud77.joystick.visible \
		and hud77.attack_btn.visible and hud77.jump_btn.visible and hud77.sprint_btn.visible and hud77.enter_btn.visible \
		and (not hud77.steering_wheel.visible) and (not hud77.gas_pedal.visible) and (not hud77.brake_pedal.visible) \
		and (not hud77.exit_btn.visible) and (not hud77.speedometer.visible) and (not hud77.settings_open)
	var veh77 = main.vehicles[1]
	main.player._enter_vehicle(veh77)
	await _wait(0.85)
	var driving_ok77: bool = main.player.driving == veh77
	var drive_ui77: bool = hud77.drive_mode and (not hud77.joystick.visible) and (not hud77.attack_btn.visible) \
		and (not hud77.jump_btn.visible) and (not hud77.sprint_btn.visible) and (not hud77.enter_btn.visible) \
		and hud77.steering_wheel.visible and hud77.gas_pedal.visible and hud77.brake_pedal.visible \
		and hud77.exit_btn.visible and hud77.horn_btn.visible and hud77.speedometer.visible
	var rects77: Array = []
	if hud77.touch_mode:
		rects77 = [
			["wheel", hud77.steering_wheel.get_global_rect()],
			["gas", hud77.gas_pedal.get_global_rect()],
			["brake", hud77.brake_pedal.get_global_rect()],
			["exit", hud77.exit_btn.get_global_rect()],
			["horn", hud77.horn_btn.get_global_rect()],
			["speedo", hud77.speedometer.get_global_rect()],
		]
	var overlap77 := ""
	var inside77 := true
	var vp77: Rect2 = hud77.get_viewport().get_visible_rect()
	for i77 in rects77.size():
		var r77: Rect2 = rects77[i77][1]
		if r77.position.x < -0.5 or r77.position.y < -0.5 or r77.end.x > vp77.size.x + 0.5 or r77.end.y > vp77.size.y + 0.5:
			inside77 = false
		for j77 in range(i77 + 1, rects77.size()):
			if r77.intersects(rects77[j77][1]):
				overlap77 += String(rects77[i77][0]) + "x" + String(rects77[j77][0]) + " "
	# speedometer must also stay clear of the grid of touch buttons (hidden while driving anyway)
	var layout_ok77: bool = inside77 and overlap77 == ""
	# leave the car -> on-foot controls return
	main.handle_interact(main.player)
	var tt77 := 0.0
	while tt77 < 1.2 and main.player.driving != null:
		await _wait(0.05)
		tt77 += 0.05
	await _wait(0.25)
	var exited77: bool = main.player.driving == null
	var back77: bool = exited77 and (not hud77.drive_mode) and hud77.joystick.visible and hud77.attack_btn.visible \
		and hud77.jump_btn.visible and hud77.enter_btn.visible and (not hud77.steering_wheel.visible) and (not hud77.speedometer.visible)
	# helicopter compatibility: flight mode shows joystick + flight buttons and no driving controls
	main.set_process(false)   # main._process pushes set_flight_mode(false) every frame while on foot
	hud77.set_flight_mode(true)
	await _wait(0.1)
	var heli_ok77: bool = hud77.joystick.visible and hud77.heli_up_btn.visible and hud77.heli_down_btn.visible and hud77.heli_fail_btn.visible \
		and (not hud77.steering_wheel.visible) and (not hud77.gas_pedal.visible) and (not hud77.attack_btn.visible)
	hud77.set_flight_mode(false)
	await _wait(0.1)
	var heli_back77: bool = hud77.joystick.visible and hud77.attack_btn.visible and (not hud77.heli_up_btn.visible)
	main.set_process(true)
	var t77_ok: bool = foot_ok77 and driving_ok77 and drive_ui77 and layout_ok77 and back77 and heli_ok77 and heli_back77
	var t77_detail := "foot=%s | enter=%s drive_ui=%s | layout: inside=%s overlaps=[%s] | exit: driving_null=%s back_on_foot=%s | heli compat=%s restore=%s | rects wheel=%s gas=%s brake=%s exit=%s speedo=%s" % [str(foot_ok77), str(driving_ok77), str(drive_ui77), str(inside77), overlap77, str(exited77), str(back77), str(heli_ok77), str(heli_back77), str(rects77[0][1] if rects77.size() > 0 else Rect2()), str(rects77[1][1] if rects77.size() > 1 else Rect2()), str(rects77[2][1] if rects77.size() > 2 else Rect2()), str(rects77[3][1] if rects77.size() > 3 else Rect2()), str(rects77[5][1] if rects77.size() > 5 else Rect2())]
	_check(t77_ok, "T77 driving_mode_auto_switch_layout", t77_detail)

	# T78 — multi-touch driving: real ScreenTouch on the steering wheel (drag left -> steer -1..+1, ±120° visual,
	# spring return to 0 on release) while a second finger holds the gas pedal -> the car really accelerates and
	# turns LEFT; then the brake/reverse pedal slows the car and reverses (gear R).
	for o78 in main.officers:
		o78.reset_to_home()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	var veh78 = main.vehicles[10]
	veh78.rotation.y = PI * 0.5
	veh78.heading = PI * 0.5
	veh78.global_position = Vector3(-70.0, 0.5, 344.0)
	veh78.snap_to_ground()
	veh78.vel_fwd = 0.0
	veh78.steer = 0.0
	veh78.hp = 100.0
	main.player.revive_full()
	main.player._enter_vehicle_commit(veh78)
	main.hud.set_drive_scheme("wheel")
	await _wait(0.35)
	var hud78 = main.hud
	var w78 = hud78.steering_wheel
	var g78 = hud78.gas_pedal
	var b78 = hud78.brake_pedal
	var t78_ok := false
	var t78_detail := "drive controls missing"
	if w78 != null and g78 != null and b78 != null and main.player.driving == veh78:
		var wc78: Vector2 = w78.get_global_rect().get_center()
		var gc78: Vector2 = g78.get_global_rect().get_center()
		var bc78: Vector2 = b78.get_global_rect().get_center()
		var h0_78: float = veh78.heading
		var p0_78: Vector3 = veh78.global_position
		# finger 31: steering wheel press + drag LEFT 40 px
		var w_down := InputEventScreenTouch.new()
		w_down.index = 31
		w_down.pressed = true
		w_down.position = wc78
		get_viewport().push_input(w_down, true)
		await _wait(0.06)
		var w_drag := InputEventScreenDrag.new()
		w_drag.index = 31
		w_drag.position = wc78 + Vector2(-40.0, 0.0)
		w_drag.relative = Vector2(-40.0, 0.0)
		get_viewport().push_input(w_drag, true)
		await _wait(0.18)
		# finger 32: gas pedal press at the SAME time (multi-touch)
		var g_down := InputEventScreenTouch.new()
		g_down.index = 32
		g_down.pressed = true
		g_down.position = gc78
		get_viewport().push_input(g_down, true)
		await _wait(0.1)
		var both_held78: bool = w78.active and g78.is_down
		var steer_v78: float = w78.steer_value
		var steer_hud78: float = hud78.drive_steer
		var wheel_deg_mid78: float = w78.wheel_angle_deg
		var throttle_hud78: float = hud78.drive_throttle
		await _wait(0.95)
		var vf_gas78: float = veh78.vel_fwd
		var kmh_gas78: float = veh78.speed_kmh()
		var h_left78: float = veh78.heading
		var moved78: float = Vector2(veh78.global_position.x - p0_78.x, veh78.global_position.z - p0_78.z).length()
		var wheel_deg_hold78: float = w78.wheel_angle_deg
		# release finger 31 (wheel) and finger 32 (gas)
		var w_up := InputEventScreenTouch.new()
		w_up.index = 31
		w_up.pressed = false
		w_up.position = wc78 + Vector2(-40.0, 0.0)
		get_viewport().push_input(w_up, true)
		var g_up := InputEventScreenTouch.new()
		g_up.index = 32
		g_up.pressed = false
		g_up.position = gc78
		get_viewport().push_input(g_up, true)
		await _wait(0.75)
		var steer_after78: float = w78.steer_value
		var wheel_deg_after78: float = w78.wheel_angle_deg
		var wheel_active_after78: bool = w78.active
		# brake / reverse pedal: first slows the forward car, then reverses
		var kmh_before_brake78: float = veh78.speed_kmh()
		var b_down := InputEventScreenTouch.new()
		b_down.index = 33
		b_down.pressed = true
		b_down.position = bc78
		get_viewport().push_input(b_down, true)
		await _wait(0.55)
		var kmh_braking78: float = veh78.speed_kmh()
		var tt78 := 0.0
		while tt78 < 3.2 and veh78.vel_fwd > -0.35:
			await _wait(0.08)
			tt78 += 0.08
		var vf_rev78: float = veh78.vel_fwd
		var gear_rev78: String = hud78.speedometer.gear if hud78.speedometer != null else ""
		var brake_down78: bool = b78.is_down
		var b_up := InputEventScreenTouch.new()
		b_up.index = 33
		b_up.pressed = false
		b_up.position = bc78
		get_viewport().push_input(b_up, true)
		await _wait(0.15)
		var steer_sign_ok78: bool = steer_v78 < -0.25 and absf(steer_hud78 - steer_v78) < 0.01
		var wheel_vis_ok78: bool = wheel_deg_mid78 < -3.0 and wheel_deg_hold78 < -5.0
		var gas_ok78: bool = both_held78 and throttle_hud78 > 0.9 and vf_gas78 > 1.5 and kmh_gas78 > 5.0 and moved78 > 1.5
		var left_turn_ok78: bool = h_left78 > h0_78 + 0.03
		var center_ok78: bool = absf(steer_after78) < 0.02 and absf(wheel_deg_after78) < 3.0 and (not wheel_active_after78)
		var brake_ok78: bool = kmh_before_brake78 > 2.0 and kmh_braking78 < kmh_before_brake78 - 1.0 and brake_down78
		var rev_ok78: bool = vf_rev78 < -0.35 and gear_rev78 == "R"
		t78_ok = steer_sign_ok78 and wheel_vis_ok78 and gas_ok78 and left_turn_ok78 and center_ok78 and brake_ok78 and rev_ok78
		t78_detail = "wheel drag(-40px): steer=%.2f hud=%.2f angle mid=%.1f° held=%.1f° (left=-) | multitouch both=%s throttle=%.2f | gas: vf=%.2f m/s %.1f km/h moved=%.1f m heading %.2f→%.2f (left %s) | release: steer=%.3f angle=%.1f° active=%s | brake: %.1f→%.1f km/h then vf=%.2f gear=%s down=%s (R %s) | max±120°" % [steer_v78, steer_hud78, wheel_deg_mid78, wheel_deg_hold78, str(both_held78), throttle_hud78, vf_gas78, kmh_gas78, moved78, h0_78, h_left78, str(left_turn_ok78), steer_after78, wheel_deg_after78, str(wheel_active_after78), kmh_before_brake78, kmh_braking78, vf_rev78, gear_rev78, str(brake_down78), str(rev_ok78)]
		# sanity: steering wheel visual clamp ±120° (real drag far right, then far left)
		var c_down := InputEventScreenTouch.new()
		c_down.index = 34
		c_down.pressed = true
		c_down.position = wc78
		get_viewport().push_input(c_down, true)
		await _wait(0.05)
		var c_drag_r := InputEventScreenDrag.new()
		c_drag_r.index = 34
		c_drag_r.position = wc78 + Vector2(260.0, 0.0)
		c_drag_r.relative = Vector2(260.0, 0.0)
		get_viewport().push_input(c_drag_r, true)
		await _wait(0.6)
		var max_deg_pos78: float = w78.wheel_angle_deg
		var steer_max78: float = w78.steer_value
		var c_drag_l := InputEventScreenDrag.new()
		c_drag_l.index = 34
		c_drag_l.position = wc78 + Vector2(-260.0, 0.0)
		c_drag_l.relative = Vector2(-520.0, 0.0)
		get_viewport().push_input(c_drag_l, true)
		await _wait(0.7)
		var max_deg_neg78: float = w78.wheel_angle_deg
		var steer_min78: float = w78.steer_value
		var c_up := InputEventScreenTouch.new()
		c_up.index = 34
		c_up.pressed = false
		c_up.position = wc78 + Vector2(-260.0, 0.0)
		get_viewport().push_input(c_up, true)
		await _wait(0.5)
		w78.reset_state()
		t78_ok = t78_ok and steer_max78 > 0.95 and steer_min78 < -0.95 and max_deg_pos78 > 80.0 and max_deg_pos78 <= 121.5 and max_deg_neg78 < -80.0 and max_deg_neg78 >= -121.5
		t78_detail += " | clamp +%.0f° / %.0f° (steer %.2f / %.2f)" % [max_deg_pos78, max_deg_neg78, steer_max78, steer_min78]
	_check(t78_ok, "T78 multitouch_wheel_pedals_real_vehicle", t78_detail)
	main.player.revive_full()
	veh78.vel_fwd = 0.0
	veh78.steer = 0.0
	await _wait(0.3)

	# T79 — settings panel: open via the top gear icon, version label, 핸들 ↔ 조이스틱 switch (live while driving),
	# sound mute toggle + master volume slider, camera sensitivity slider (+ look-drag scaling), time icons,
	# wanted clear, close via 계속하기 / X.
	main.player.revive_full()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	main.hud.set_drive_scheme("wheel")
	main.sound.set_muted(false)
	main.sound.set_master_volume(1.0)
	main.player.set_look_sensitivity(1.0)
	await _wait(0.3)
	var st79 = main.hud.settings_ui
	var t79_ok := false
	var t79_detail := "settings_ui missing"
	if st79 != null:
		await _emu_tap_ui(main.hud.settings_btn)
		await _wait(0.35)
		var opened79: bool = st79.is_open and main.hud.settings_open and st79.panel.visible and st79.dim.visible
		var version79: bool = st79.version_label != null and st79.version_label.text == String(st79.VERSION_STR) and st79.version_label.text.contains("Hello City v1.0.1")
		var hidden79: bool = (not main.hud.joystick.visible) and (not main.hud.attack_btn.visible) and (not main.hud.crosshair.visible)
		# scheme: joystick then back to wheel through real taps
		await _tap_ui(st79.scheme_btns["joystick"], 42)
		var scheme_joy79: bool = main.hud.drive_scheme == "joystick" and st79.scheme_btns["joystick"].active and (not st79.scheme_btns["wheel"].active)
		# sound mute toggle (x2 restores) + volume slider real touch at 35 %
		var m0_79: bool = main.sound.muted
		await _tap_ui(st79.sound_toggle, 43)
		var m1_79: bool = main.sound.muted
		await _tap_ui(st79.sound_toggle, 44)
		var m2_79: bool = main.sound.muted
		var vol_r79: Rect2 = st79.volume_slider.get_global_rect()
		var vx35: float = vol_r79.position.x + 16.0 + (vol_r79.size.x - 32.0) * 0.35
		await _tap_point(Vector2(vx35, vol_r79.get_center().y), 45)
		var vol35_79: float = main.sound.master_volume
		var bus_db79: float = AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master"))
		var vol_lbl79: String = st79.volume_label.text
		var vol_ok79: bool = absf(vol35_79 - 0.35) < 0.04 and absf(bus_db79 - linear_to_db(maxf(vol35_79, 0.001))) < 0.3
		# restore volume 100 % by tapping the right end
		await _tap_point(Vector2(vol_r79.position.x + vol_r79.size.x - 16.0, vol_r79.get_center().y), 46)
		var vol100_79: float = main.sound.master_volume
		# sensitivity slider at 75 % -> 0.4 + 1.6*0.75 = 1.6x
		var sens_r79: Rect2 = st79.sensitivity_slider.get_global_rect()
		await _tap_point(Vector2(sens_r79.position.x + 16.0 + (sens_r79.size.x - 32.0) * 0.75, sens_r79.get_center().y), 47)
		var sens_79: float = main.player.look_sensitivity
		var sens_lbl79: String = st79.sensitivity_value_label.text
		var sens_ok79: bool = absf(sens_79 - 1.6) < 0.06 and sens_lbl79 == "1.60×"
		# time icons
		await _tap_ui(st79.time_btns["night"], 48)
		var time_night79: bool = main.env_ctrl.current == "night" and st79.time_btns["night"].active
		await _tap_ui(st79.time_btns["day"], 49)
		var time_day79: bool = main.env_ctrl.current == "day"
		# wanted clear
		main.wanted = 2
		main.hud.set_wanted(2)
		st79._refresh_wanted()
		await _wait(0.08)
		await _tap_ui(st79.clear_wanted_btn, 50)
		var wanted_clear79: bool = main.wanted == 0
		# close via 계속하기
		await _tap_ui(st79.continue_btn, 51)
		await _wait(0.35)
		var closed79: bool = (not st79.is_open) and (not main.hud.settings_open) and (not st79.panel.visible) and main.hud.joystick.visible
		# live scheme switch while driving: joystick scheme -> joystick + pedals shown, wheel hidden
		var veh79 = main.vehicles[2]
		main.player._enter_vehicle(veh79)
		await _wait(0.85)
		var joy_drive79: bool = main.hud.drive_mode and main.hud.drive_scheme == "joystick" and main.hud.joystick.visible \
			and (not main.hud.steering_wheel.visible) and main.hud.gas_pedal.visible and main.hud.brake_pedal.visible
		# joystick actually drives the car in joystick scheme
		var jv79 = main.hud.joystick
		var jc79: Vector2 = jv79.get_global_rect().get_center()
		var jd79 := InputEventScreenTouch.new()
		jd79.index = 52
		jd79.pressed = true
		jd79.position = jc79
		get_viewport().push_input(jd79, true)
		await _wait(0.05)
		var jm79 := InputEventScreenDrag.new()
		jm79.index = 52
		jm79.position = jc79 + Vector2(0.0, -70.0)
		jm79.relative = Vector2(0.0, -70.0)
		get_viewport().push_input(jm79, true)
		await _wait(0.5)
		var joy_throttle79: bool = main.hud.move_vec.y > 0.5
		var jr79 := InputEventScreenTouch.new()
		jr79.index = 52
		jr79.pressed = false
		jr79.position = jc79 + Vector2(0.0, -70.0)
		get_viewport().push_input(jr79, true)
		await _wait(0.15)
		# reopen settings while driving -> switch back to wheel -> close via X
		await _emu_tap_ui(main.hud.settings_btn)
		await _wait(0.35)
		await _tap_ui(st79.scheme_btns["wheel"], 54)
		await _tap_ui(st79.close_btn, 55)
		await _wait(0.35)
		var wheel_back79: bool = main.hud.drive_scheme == "wheel" and main.hud.steering_wheel.visible and (not main.hud.joystick.visible) and (not st79.is_open)
		main.handle_interact(main.player)
		await _wait(0.9)
		# look-drag scaling verified on foot (yaw delta ≈ -50 px * 0.0052 * 1.6)
		main.player.revive_full()
		await _wait(0.35)
		var yaw0_79: float = main.player.yaw
		var look_p := InputEventScreenTouch.new()
		look_p.index = 56
		look_p.pressed = true
		look_p.position = Vector2(640.0, 220.0)
		get_viewport().push_input(look_p, true)
		await _wait(0.05)
		var look_d := InputEventScreenDrag.new()
		look_d.index = 56
		look_d.position = Vector2(690.0, 220.0)
		look_d.relative = Vector2(50.0, 0.0)
		get_viewport().push_input(look_d, true)
		await _wait(0.12)
		var look_u := InputEventScreenTouch.new()
		look_u.index = 56
		look_u.pressed = false
		look_u.position = Vector2(690.0, 220.0)
		get_viewport().push_input(look_u, true)
		await _wait(0.1)
		var dyaw79: float = main.player.yaw - yaw0_79
		var look_scale_ok79: bool = dyaw79 < -0.25 and absf(dyaw79 + 50.0 * 0.0052 * 1.6) < 0.12
		# restore defaults (sensitivity 1.0x, volume 100%, scheme wheel)
		main.player.set_look_sensitivity(1.0)
		main.sound.set_master_volume(1.0)
		main.sound.set_muted(false)
		main.hud.set_drive_scheme("wheel")
		main.env_ctrl.select("day")
		await _wait(1.7)
		var sound_ok79: bool = (m1_79 != m0_79) and (m2_79 == m0_79) and vol_ok79 and absf(vol100_79 - 1.0) < 0.03
		t79_ok = opened79 and version79 and hidden79 and scheme_joy79 and sound_ok79 and sens_ok79 and time_night79 and time_day79 \
			and wanted_clear79 and closed79 and joy_drive79 and joy_throttle79 and wheel_back79 and look_scale_ok79
		t79_detail = "open=%s version=%s controls_hidden=%s | scheme→joystick=%s | mute %s→%s→%s volume=%.2f (bus %.1f dB, %s) restore=%.2f | sens=%.2f× (%s) look-drag Δyaw=%.3f rad (expect -0.416, %s) | time night=%s day=%s | wanted clear=%s | close=%s | driving: joystick_scheme=%s joy_throttle=%s switch→wheel=%s" % [str(opened79), str(version79), str(hidden79), str(scheme_joy79), str(m0_79), str(m1_79), str(m2_79), vol35_79, bus_db79, vol_lbl79, vol100_79, sens_79, sens_lbl79, dyaw79, str(look_scale_ok79), str(time_night79), str(time_day79), str(wanted_clear79), str(closed79), str(joy_drive79), str(joy_throttle79), str(wheel_back79)]
	_check(t79_ok, "T79 settings_panel_scheme_sound_sensitivity", t79_detail)

	# T80 — smartphone redesign: dark bezel + dynamic island notch + status bar (clock, signal bars, battery),
	# 6-app PNG icon grid on home, app switching, shield app clears wanted, 설정 app hooks into the HUD
	# settings panel, bottom nav bar back/home, close returns to the on-foot HUD.
	main.player.revive_full()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	await _wait(0.4)
	var ph80 = main.hud.phone
	var t80_ok := false
	var t80_detail := "phone missing"
	if ph80 != null:
		await _tap_ui(ph80.toggle_btn, 57)
		await _wait(0.35)
		var opened80: bool = ph80.is_open and ph80.panel.visible and ph80.current_app == "home" and ph80.screen != null
		var notch80: bool = ph80.island != null and ph80.island.mode == "notch" and ph80.island.visible and ph80.island.size.x >= 70.0
		var status80: bool = ph80.clock_label != null and ph80.clock_label.text.length() == 5 and ph80.clock_label.text.contains(":") \
			and ph80.status_icons != null and ph80.status_icons.mode == "icons" and ph80.status_icons.battery > 0.0 and ph80.status_icons.signal_level >= 1
		var app_keys80: Array = ["weather", "travel", "garage", "camera", "shield", "settings"]
		var grid_ok80 := true
		var grid_rects80: Array = []
		var grid_names80 := ""
		for k80 in app_keys80:
			if not ph80.app_buttons.has(k80):
				grid_ok80 = false
				continue
			var ab80 = ph80.app_buttons[k80]
			if not ab80.visible or ab80.icon_tex == null or ab80.label == "":
				grid_ok80 = false
			grid_rects80.append(ab80.get_global_rect())
			grid_names80 += String(k80) + ":" + String(ab80.label) + " "
		var grid_overlap80 := false
		for i80 in grid_rects80.size():
			for j80 in range(i80 + 1, grid_rects80.size()):
				if (grid_rects80[i80] as Rect2).intersects(grid_rects80[j80]):
					grid_overlap80 = true
		var rows80 := {}
		for gr80 in grid_rects80:
			rows80[int(round((gr80 as Rect2).position.y))] = true
		grid_ok80 = grid_ok80 and grid_rects80.size() == 6 and (not grid_overlap80) and rows80.size() == 2
		# switch apps through real taps
		await _tap_ui(ph80.app_buttons["weather"], 58)
		var on_weather80: bool = ph80.current_app == "weather" and ph80.pages["weather"].visible and ph80.weather_btns.size() == 3 \
			and ph80.weather_btns["day"].icon_tex != null and ph80.weather_btns["night"].icon_tex != null
		await _tap_ui(ph80.page_back_btns["weather"], 59)
		var back_home80: bool = ph80.current_app == "home"
		await _tap_ui(ph80.app_buttons["shield"], 60)
		main.wanted = 2
		main.hud.set_wanted(2)
		ph80._refresh_shield()
		await _wait(0.08)
		var shield_page80: bool = ph80.current_app == "shield" and ph80.shield_clear_btn != null and ph80.shield_clear_btn.icon_tex != null
		await _tap_ui(ph80.shield_clear_btn, 61)
		await _wait(0.1)
		var shield_ok80: bool = shield_page80 and main.wanted == 0 and ph80.shield_status.text.contains("0")
		await _tap_ui(ph80.bar_home_btn, 62)
		await _tap_ui(ph80.app_buttons["settings"], 63)
		var phone_settings80: bool = ph80.current_app == "settings" and ph80.mute_toggle != null and ph80.wanted_btn != null and ph80.open_settings_btn != null
		# 설정 app -> 게임 설정 opens the HUD settings panel (phone closes)
		await _tap_ui(ph80.open_settings_btn, 64)
		await _wait(0.4)
		var linked80: bool = (not ph80.is_open) and main.hud.settings_ui.is_open and main.hud.settings_open
		await _tap_ui(main.hud.settings_ui.continue_btn, 65)
		await _wait(0.4)
		var settings_closed80: bool = (not main.hud.settings_ui.is_open) and (not main.hud.settings_open)
		# reopen -> camera app -> bar home -> close button
		await _tap_ui(ph80.toggle_btn, 66)
		await _wait(0.35)
		var reopened80: bool = ph80.is_open and ph80.current_app == "home"
		await _tap_ui(ph80.app_buttons["camera"], 67)
		var cam_page80: bool = ph80.current_app == "camera" and ph80.shutter_btn != null and ph80.shutter_btn.icon_tex != null
		await _tap_ui(ph80.bar_home_btn, 68)
		var home_again80: bool = ph80.current_app == "home"
		await _tap_ui(ph80.close_btn, 69)
		await _wait(0.4)
		var closed80: bool = (not ph80.is_open) and (not ph80.panel.visible) and ph80.toggle_btn.visible and main.hud.joystick.visible
		t80_ok = opened80 and notch80 and status80 and grid_ok80 and on_weather80 and back_home80 and shield_ok80 and phone_settings80 \
			and linked80 and settings_closed80 and reopened80 and cam_page80 and home_again80 and closed80
		t80_detail = "open=%s screen/bezel=%s notch=%s(x%.0f) status=%s clock=%s | grid=%s rows=%d apps=[%s] | weather=%s back=%s | shield=%s wanted=%d | settings_app=%s → hud_settings=%s closed=%s | reopen=%s camera=%s home=%s close=%s" % [str(opened80), str(ph80.screen != null), str(notch80), (ph80.island.size.x if ph80.island != null else 0.0), str(status80), (ph80.clock_label.text if ph80.clock_label != null else "?"), str(grid_ok80), rows80.size(), grid_names80, str(on_weather80), str(back_home80), str(shield_ok80), main.wanted, str(phone_settings80), str(linked80), str(settings_closed80), str(reopened80), str(cam_page80), str(home_again80), str(closed80)]
	_check(t80_ok, "T80 smartphone_design_grid_statusbar_apps", t80_detail)
	main.player.revive_full()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	await _wait(0.2)


func _max_emission_scan(root: Node) -> Array:
	# maximum StandardMaterial3D emission_energy_multiplier under root (MeshInstance3D + MultiMeshInstance3D)
	var mx := 0.0
	var where := ""
	var over := 0
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var mat: Material = mi.get_surface_override_material(si)
			if mat == null:
				mat = mi.mesh.surface_get_material(si)
			if mat is StandardMaterial3D:
				var sm: StandardMaterial3D = mat
				if sm.emission_enabled:
					if sm.emission_energy_multiplier > mx:
						mx = sm.emission_energy_multiplier
						where = String(mi.name)
					if sm.emission_energy_multiplier > 1.6005:
						over += 1
	for mm in root.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi: MultiMeshInstance3D = mm
		if mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var mesh: Mesh = mmi.multimesh.mesh
		for si2 in mesh.get_surface_count():
			var mat2: Material = mmi.material_override
			if mat2 == null:
				mat2 = mesh.surface_get_material(si2)
			if mat2 is StandardMaterial3D:
				var sm2: StandardMaterial3D = mat2
				if sm2.emission_enabled:
					if sm2.emission_energy_multiplier > mx:
						mx = sm2.emission_energy_multiplier
						where = String(mmi.name)
					if sm2.emission_energy_multiplier > 1.6005:
						over += 1
	return [mx, where, over]


func _run_v101() -> void:
	# ================= v1.0.1 tests (T81–T85) =================
	var w101 = main.world

	# T81 — interior-mapping quads fit the REAL facade (no floating panels on the cinema / hotel / irregular faces),
	# every kept panel recomputed from the height-sliced model profile, calm daytime glass tone, museum sign clear
	var im81: Dictionary = w101.interior_mapping
	var pdata81: Array = im81.get("panel_data", [])
	var mmi81: MultiMeshInstance3D = im81.get("mmi", null)
	var panels81: int = pdata81.size()
	var fit_bad81 := 0
	var gap_max81 := 0.0
	var var_max81 := 0.0
	var banned81 := 0
	var xf_bad81 := 0
	var verify_n81 := 0
	for i81 in panels81:
		var q81: Dictionary = pdata81[i81]
		var f81: String = String(q81.get("file", ""))
		if f81.contains("cinema") or f81.contains("hotel"):
			banned81 += 1
		var gap81: float = float(q81.get("gap", 9.0))
		var var81: float = float(q81.get("var", 9.0))
		gap_max81 = maxf(gap_max81, gap81)
		var_max81 = maxf(var_max81, var81)
		if gap81 < 0.03 or gap81 > 0.15 or var81 > 0.25:
			fit_bad81 += 1
		var fit81: Dictionary = w101.interiors._fit_face(f81, Vector2(float(q81.get("lfx", 0.0)), float(q81.get("lfy", 0.0))), float(q81.get("y0n", 0.0)), float(q81.get("y1n", 1.0)), float(q81.get("h_m", 1.0)))
		verify_n81 += 1
		if fit81.is_empty() or float(fit81["var"]) > 0.25 or absf(float(fit81["out"]) + 0.06 - float(q81.get("off", -99.0))) > 0.02:
			fit_bad81 += 1
		# quad centre = base centre + face normal * off, and the MultiMesh instance transform must match
		var ang81: float = float(q81["ang"])
		var n81 := Vector3(sin(ang81), 0.0, cos(ang81))
		var expect81 := Vector3(float(q81["cx"]), float(q81["base_y"]) + float(q81["h"]) * 0.5, float(q81["cz"])) + n81 * float(q81["off"])
		var pos81: Vector3 = q81["pos"]
		if expect81.distance_to(pos81) > 0.02:
			fit_bad81 += 1
		if mmi81 != null and mmi81.multimesh != null and i81 < mmi81.multimesh.instance_count:
			var io81: Vector3 = mmi81.multimesh.get_instance_transform(i81).origin
			if io81.distance_to(pos81) > 0.02:
				xf_bad81 += 1
	var checked81: int = int(im81.get("checked", 0))
	var dropped81: int = int(im81.get("dropped", 0))
	var quad_node81 = w101.find_child("InteriorMappingWindows", true, false)
	var counts_ok81: bool = panels81 == 0 and banned81 == 0 and xf_bad81 == 0 and verify_n81 == 0 \
		and checked81 >= 300 and dropped81 == checked81 and quad_node81 == null and (mmi81 == null or not is_instance_valid(mmi81))
	var mat81: ShaderMaterial = im81.get("mat", null)
	var scode81: String = mat81.shader.code if mat81 != null and mat81.shader != null else ""
	var tone_ok81: bool = scode81.contains("vec3(0.46, 0.47, 0.50)") and scode81.contains("0.26 + 0.18 * shade") and scode81.contains("vec3(1.05, 0.92, 0.74)")
	# museum sign: upper-right of the back wall, clear of the T-rex silhouette projected from the door
	var msign81 := {}
	for sr81 in w101.sign_records:
		if String((sr81 as Dictionary).get("key", "")) == "in_museum":
			msign81 = sr81
	var msign_ok81 := false
	var msign_d81 := "missing"
	if not msign81.is_empty():
		var mp81: Vector3 = msign81["pos"]
		var mw81: float = float(msign81["w"])
		var mh81: float = float(msign81["h"])
		var lx81: float = mp81.x - 70.0
		var lz81: float = mp81.z - (-95.4265)
		var ly81: float = mp81.y - (0.16 + 0.14)
		var x_lo81: float = lx81 - mw81 * 0.5
		var x_hi81: float = lx81 + mw81 * 0.5
		var y_lo81: float = ly81 - mh81 * 0.5
		var y_hi81: float = ly81 + mh81 * 0.5
		msign_ok81 = lx81 > 0.0 and x_lo81 > 2.5 and x_hi81 < 10.0 and y_lo81 > 4.0 and y_hi81 < 5.2 and lz81 < -3.6 and lz81 > -4.05
		msign_d81 = "local=(%.2f,%.2f,%.2f) size=%.1fx%.1f x=[%.2f..%.2f] y=[%.2f..%.2f]" % [lx81, ly81, lz81, mw81, mh81, x_lo81, x_hi81, y_lo81, y_hi81]
	var t81_ok: bool = fit_bad81 == 0 and gap_max81 <= 0.15 and var_max81 <= 0.25 and counts_ok81 and tone_ok81 and msign_ok81
	var t81_detail := "panels=%d (tower=%d outer=%d core=%d) checked=%d dropped=%d | flush gap max=%.2f m var max=%.2f m | re-verified=%d bad=%d xf_bad=%d banned(cinema/hotel)=%d | day tone calm=%s | museum sign %s -> %s" % [panels81, int(im81.get("tower", 0)), int(im81.get("outer", 0)), int(im81.get("core", 0)), checked81, dropped81, gap_max81, var_max81, verify_n81, fit_bad81, xf_bad81, banned81, str(tone_ok81), msign_d81, str(msign_ok81)]
	_check(t81_ok, "T81 interior_mapping_flush_no_floating_museum_sign", t81_detail)

	# T82 — beach: animated water.gdshader ocean (waves + sun specular + shallow/deep gradient + shore foam),
	# wet<->dry sand PBR gradient shader, parasols / sunbeds / palms / info board strictly on the sand strip
	var ocean82: ShaderMaterial = w101.ocean_mat
	var wcode82: String = ocean82.shader.code if ocean82 != null and ocean82.shader != null else ""
	var water_ok82: bool = w101.water_shader_ok and ocean82 != null and w101.water_nodes.size() == 1 \
		and w101.water_nodes[0].material_override == ocean82 \
		and wcode82.contains("TIME") and wcode82.contains("NORMAL") and wcode82.contains("SPECULAR") \
		and wcode82.contains("shallow_col") and wcode82.contains("deep_col") and wcode82.contains("foam_col") \
		and wcode82.contains("wave_h") and not wcode82.contains("texture(")
	var pm82: PlaneMesh = w101.water_nodes[0].mesh if (w101.water_nodes.size() == 1 and w101.water_nodes[0].mesh is PlaneMesh) else null
	water_ok82 = water_ok82 and pm82 != null and pm82.size.x >= 1800.0 and pm82.size.y >= 600.0 and pm82.subdivide_width >= 20
	var sand82: ShaderMaterial = w101.mat_sand if w101.mat_sand is ShaderMaterial else null
	var scode82: String = sand82.shader.code if sand82 != null and sand82.shader != null else ""
	var sand_ok82: bool = w101.sand_shader_ok and sand82 != null and scode82.contains("wet_col") and scode82.contains("dry_col") and scode82.contains("ROUGHNESS") and scode82.contains("0.20, 0.90") and float(sand82.get_shader_parameter("shore_z")) >= 359.0
	var bp82: Dictionary = w101.beach_props
	var bprops_ok82: bool = int(bp82.get("intrusions", -1)) == 0 and int(bp82.get("parasols", 0)) >= 24 and int(bp82.get("sunbeds", 0)) >= 48 and int(bp82.get("palms", 0)) >= 16 and int(bp82.get("info_signs", 0)) >= 1 \
		and float(bp82.get("min_z", 0.0)) >= 320.0 and float(bp82.get("max_z", 999.0)) <= 358.0 and float(bp82.get("min_x", -999.0)) >= -398.0 and float(bp82.get("max_x", 999.0)) <= 398.0
	var beach_node82: MeshInstance3D = w101.furniture_root.get_node_or_null("BeachParasolsSunbeds")
	var bmesh_ok82: bool = beach_node82 != null and beach_node82.mesh != null and beach_node82.mesh.get_surface_count() >= 6
	var info_ok82 := false
	for ch82 in w101.furniture_root.get_children():
		if ch82 is Label3D and String((ch82 as Label3D).text).contains("해변 안내"):
			info_ok82 = true
	var t82_ok: bool = water_ok82 and sand_ok82 and bprops_ok82 and bmesh_ok82 and info_ok82
	var t82_detail := "water shader=%s nodes=%d plane=%s | sand PBR shader=%s wet/dry roughness=%s | parasols=%d sunbeds=%d palms=%d info=%d intrusions=%d z=[%.1f..%.1f] x=[%.0f..%.0f] merged_surfaces=%d -> %s" % [str(water_ok82), w101.water_nodes.size(), str(pm82 != null), str(sand_ok82), str(scode82.contains("0.20, 0.90")), int(bp82.get("parasols", 0)), int(bp82.get("sunbeds", 0)), int(bp82.get("palms", 0)), int(bp82.get("info_signs", 0)), int(bp82.get("intrusions", -1)), float(bp82.get("min_z", 0.0)), float(bp82.get("max_z", 0.0)), float(bp82.get("min_x", 0.0)), float(bp82.get("max_x", 0.0)), (beach_node82.mesh.get_surface_count() if beach_node82 != null and beach_node82.mesh != null else 0), str(t82_ok)]
	_check(t82_ok, "T82 beach_water_shader_sand_gradient_props", t82_detail)

	# T83 — Central Park: extra plane-tree rows + hero trees (wind shader), walk benches, 33 park lamps (anchors),
	# PARK CAFE kiosk (glass front, sign, 4 terrace tables, 8 chairs, 2 parasols, warm night lights)
	var pd83: Dictionary = w101.park_details
	var pr_ok83 := not pd83.is_empty()
	var cafe_rect83: Rect2 = pd83.get("cafe_rect", Rect2())
	var cafe_mesh83: MeshInstance3D = pd83.get("cafe_mesh", null)
	var park_rect83 := Rect2(-293.0, -293.0, 586.0, 115.0)
	var cafe_in83: bool = park_rect83.encloses(cafe_rect83) and cafe_rect83.size.x >= 10.0 and cafe_rect83.size.y >= 6.0
	var prom83 := Rect2(-300.0, -239.0, 600.0, 8.0)
	var walk83_hit: bool = cafe_rect83.intersects(prom83)
	for vx83 in [-150.0, 0.0, 150.0]:
		if cafe_rect83.intersects(Rect2(float(vx83) - 3.0, -293.0, 6.0, 115.0)):
			walk83_hit = true
	var plaza_c83 := Vector2(0.0, -235.0)
	var nearest83 := 999.0
	for corner in [cafe_rect83.position, Vector2(cafe_rect83.end.x, cafe_rect83.position.y), cafe_rect83.end, Vector2(cafe_rect83.position.x, cafe_rect83.end.y)]:
		nearest83 = minf(nearest83, (corner as Vector2).distance_to(plaza_c83))
	var cafe_clear83: bool = (not walk83_hit) and nearest83 > 18.0
	var sign83 := {}
	for sr83 in w101.sign_records:
		if String((sr83 as Dictionary).get("key", "")) == "park_cafe":
			sign83 = sr83
	var sign_tex_ok83 := false
	for sm83 in w101.sign_mats:
		if String((sm83 as Dictionary).get("key", "")) == "park_cafe":
			sign_tex_ok83 = bool((sm83 as Dictionary).get("tex_ok", false))
	var gen83 := FileAccess.open("res://tools/gen_signs.py", FileAccess.READ)
	var gen_txt83: String = gen83.get_as_text() if gen83 != null else ""
	var sign_ok83: bool = not sign83.is_empty() and sign_tex_ok83 and gen_txt83.contains("PARK CAFE") and gen_txt83.contains("파크 카페") and gen_txt83.contains("park_cafe")
	var tree_ok83: bool = int(pd83.get("park_extra_tree_count", 0)) >= 16 and int(pd83.get("park_hero_tree_count", 0)) >= 3 and int(w101.park_tree_count) >= 28 and w101.tree_wind_material_count > 0
	var bench_ok83: bool = int(pd83.get("park_bench_count", 0)) >= 24
	var park_anchors83 := 0
	for lp83 in w101.lamp_points:
		var lv83: Vector3 = lp83
		if lv83.z < -178.0 and lv83.z > -293.0 and absf(lv83.x) <= 293.0 and absf(lv83.y - 6.03) < 0.25:
			park_anchors83 += 1
	var lamp_ok83: bool = int(pd83.get("park_lamp_count", 0)) >= 24 and park_anchors83 >= 24
	var lights83: Array = pd83.get("cafe_lights", [])
	main.env_ctrl.select("night")
	await _wait(1.7)
	var lit83 := 0
	for l83 in lights83:
		if is_instance_valid(l83) and (l83 as OmniLight3D).light_energy >= 1.0:
			lit83 += 1
	main.env_ctrl.select("day")
	await _wait(1.7)
	var dark83 := 0
	for l83b in lights83:
		if is_instance_valid(l83b) and (l83b as OmniLight3D).light_energy <= 0.01:
			dark83 += 1
	var terrace_ok83: bool = lights83.size() >= 2 and lit83 == lights83.size() and dark83 == lights83.size() and (pd83.get("cafe_tables", []) as Array).size() >= 4 and int(pd83.get("cafe_chairs", 0)) >= 8 and int(pd83.get("cafe_parasols", 0)) >= 2
	var cafe_ok83: bool = cafe_mesh83 != null and cafe_mesh83.mesh != null and cafe_mesh83.mesh.get_surface_count() >= 6 and cafe_in83 and cafe_clear83 and sign_ok83 and terrace_ok83
	var t83_ok: bool = pr_ok83 and tree_ok83 and bench_ok83 and lamp_ok83 and cafe_ok83
	var t83_detail := "trees extra=%d hero=%d park_total=%d wind_mats=%d | benches=%d lamps=%d anchors=%d | cafe mesh_surfaces=%d rect=%s in_park=%s clear_walks=%s (plaza %.1f m) sign=%s lights %d/%d night → %d/%d day tables=%d chairs=%d parasols=%d -> %s" % [int(pd83.get("park_extra_tree_count", 0)), int(pd83.get("park_hero_tree_count", 0)), int(w101.park_tree_count), w101.tree_wind_material_count, int(pd83.get("park_bench_count", 0)), int(pd83.get("park_lamp_count", 0)), park_anchors83, (cafe_mesh83.mesh.get_surface_count() if cafe_mesh83 != null and cafe_mesh83.mesh != null else 0), str(cafe_rect83), str(cafe_in83), str(cafe_clear83), nearest83, str(sign_ok83), lit83, lights83.size(), dark83, lights83.size(), (pd83.get("cafe_tables", []) as Array).size(), int(pd83.get("cafe_chairs", 0)), int(pd83.get("cafe_parasols", 0)), str(t83_ok)]
	_check(t83_ok, "T83 central_park_trees_benches_lamps_cafe", t83_detail)

	# T84 — Vulkan Glow/Bloom runaway guard (5639 s05/s42): conservative glow (threshold >= 1.6, luminance cap <= 2.5,
	# intensity <= 0.35, bloom <= 0.04, wide glow mips off), NO emissive material > 1.6 anywhere (ambulance / police /
	# helicopter / buildings / signs / interiors, day AND night), night-only subtle headlight cones, edge-only speed lines
	var en84 = main.env_ctrl
	var presets_ok84 := true
	var pdetail84 := ""
	for pk84 in ["day", "sunset", "night"]:
		var pr84: Dictionary = en84.PRESETS[pk84]
		var gi84: float = float(pr84.get("glow", 9.0))
		var gt84: float = float(pr84.get("glow_threshold", 0.0))
		var gb84: float = float(pr84.get("glow_bloom", 9.0))
		if gi84 > 0.35 or gt84 < 1.6 or gb84 > 0.04:
			presets_ok84 = false
		pdetail84 += "%s(i%.2f,t%.2f,b%.2f) " % [pk84, gi84, gt84, gb84]
	main.env_ctrl.select("sunset")
	await _wait(1.7)
	var env84 = en84.env
	var live_ok84: bool = env84.glow_hdr_threshold >= 1.6 and env84.glow_hdr_luminance_cap <= 2.5 and env84.glow_intensity <= 0.35 and env84.glow_bloom <= 0.04 and env84.glow_hdr_scale <= 1.0 \
		and env84.get_glow_level(3) <= 0.0001 and env84.get_glow_level(4) <= 0.0001 and env84.get_glow_level(5) <= 0.0001 and env84.get_glow_level(6) <= 0.0001
	var cone_sunset84: bool = main.hcone_mmi.visible   # must be FALSE: no cones at sunset any more
	var scan_sun84: Array = _max_emission_scan(main)
	main.env_ctrl.select("night")
	await _wait(1.7)
	var scan_night84: Array = _max_emission_scan(main)
	var amb84 = null
	for v84 in main.vehicles:
		if is_instance_valid(v84) and String(v84.model_path).to_lower().contains("ambulance"):
			amb84 = v84
			break
	var amb_ok84: bool = amb84 != null and EmissiveGuard.max_emission_in_tree(amb84) <= 1.6005 and (amb84.beacon_mats as Array).size() >= 1
	var police_ok84 := false
	for v84b in main.vehicles:
		if is_instance_valid(v84b) and bool(v84b.is_police):
			var lbe84: Array = v84b.lightbar_energies()
			police_ok84 = EmissiveGuard.max_emission_in_tree(v84b) <= 1.6005 and maxf(float(lbe84[0]), float(lbe84[1])) <= 1.6005 and maxf(float(lbe84[0]), float(lbe84[1])) >= 1.0
			break
	var heli_ok84 := false
	for h84 in main.helicopters:
		if is_instance_valid(h84):
			heli_ok84 = EmissiveGuard.max_emission_in_tree(h84) <= 1.6005
			break
	# park cafe at night also <= 1.6 and there are warm orange (not cyan) glow sources
	main.env_ctrl.select("day")
	await _wait(1.7)
	var scan_day84: Array = _max_emission_scan(main)
	var em_max84: float = maxf(float(scan_sun84[0]), maxf(float(scan_night84[0]), float(scan_day84[0])))
	var em_over84: int = int(scan_sun84[2]) + int(scan_night84[2]) + int(scan_day84[2])
	var cone_int84: float = float(main.hcone_mat.get_shader_parameter("intensity"))
	var cone_code84: String = main.hcone_mat.shader.code
	var cone_ok84: bool = (not cone_sunset84) and cone_int84 <= 0.30 and cone_code84.contains("0.10 + 0.32 * vf") and cone_code84.contains("0.15 + 0.85 * fade")
	var sl84 = main.hud.speed_lines
	var sl_src84 := ""
	var fsl84 := FileAccess.open("res://scripts/speed_lines.gd", FileAccess.READ)
	if fsl84 != null:
		sl_src84 = fsl84.get_as_text()
	var inner_min84 := 9.0
	if sl84 != null:
		for sd84 in sl84._seeds:
			inner_min84 = minf(inner_min84, float(sd84["r"]))
	var sl_ok84: bool = sl84 != null and sl84._seeds.size() >= 30 and inner_min84 >= 0.60 and sl_src84.contains("EDGE_INNER_MIN") and sl_src84.contains("edge") and not sl_src84.contains("0.30, 0.52")
	var t84_ok: bool = presets_ok84 and live_ok84 and em_over84 == 0 and em_max84 <= 1.6005 and amb_ok84 and police_ok84 and heli_ok84 and cone_ok84 and sl_ok84
	var t84_detail := "glow presets %s| live thr=%.2f cap=%.1f int=%.2f bloom=%.2f tight_mips=%s | emission max day/sunset/night = %.2f/%.2f/%.2f (%s) over=%d | ambulance=%s police=%s heli=%s | headlight cone sunset_visible=%s intensity=%.2f subtle=%s | speed-lines inner_min=%.2f edge-only=%s -> %s" % [pdetail84, env84.glow_hdr_threshold, env84.glow_hdr_luminance_cap, env84.glow_intensity, env84.glow_bloom, str(live_ok84), float(scan_day84[0]), float(scan_sun84[0]), float(scan_night84[0]), String(scan_night84[1]), em_over84, str(amb_ok84), str(police_ok84), str(heli_ok84), str(cone_sunset84), cone_int84, str(cone_code84.contains("0.10 + 0.32 * vf")), inner_min84, str(sl_ok84), str(t84_ok)]
	_check(t84_ok, "T84 vulkan_glow_caps_emissive_cone_speedlines", t84_detail)
	main.env_ctrl.select("day")
	await _wait(1.7)

	# T85 — police chase: NO immediate foot-officer pop-in on wanted rise; the patrol car races in first,
	# brakes to a stop 12-19 m away, opens its driver door and 1-2 officers dismount and chase / aim
	var ch85 = main.chase
	main.player.revive_full()
	main.player.hp = main.player.max_hp
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	ch85.cleanup_all()
	ch85.test_active = true
	await _wait(0.3)
	var open0_85: int = ch85.total_door_opens
	var dis0_85: int = ch85.total_dismounts
	var spawn0_85: int = ch85.total_spawned_officers
	main.player.revive_full()
	main.player.global_position = Vector3(0.0, 0.8, 10.5)
	main.player.velocity = Vector3.ZERO
	await _wait(0.25)
	main.wanted = 2
	main.heat = 28.0
	main.hud.set_wanted(2)
	ch85.on_wanted_changed()
	ch85.force_sync(30)
	var cars_imm85: int = ch85.count_alive_cars()
	var off_imm85: int = ch85.count_officers()
	var dist_imm85 := 9999.0
	var car85 = null
	for c85 in ch85.cars:
		if is_instance_valid(c85) and not bool(c85.get("destroyed")):
			if car85 == null:
				car85 = c85
			dist_imm85 = minf(dist_imm85, Vector2(c85.global_position.x - main.player.global_position.x, c85.global_position.z - main.player.global_position.z).length())
	var phases85: Array = []
	var arrived_ok85 := false
	var stopped_ok85 := false
	var door_ok85 := false
	var stop_d85 := 9999.0
	var prev_phase85 := ""
	var door_before85: int = int(car85.get("door_open_count")) if car85 != null else 0
	for i85 in 120:
		await _wait(0.2)
		main.player.hp = main.player.max_hp
		if car85 == null or not is_instance_valid(car85):
			break
		var ph85: String = String(car85.get_meta("chase_phase", ""))
		if ph85 != prev_phase85:
			phases85.append(ph85)
			prev_phase85 = ph85
		var d85: float = Vector2(car85.global_position.x - main.player.global_position.x, car85.global_position.z - main.player.global_position.z).length()
		if d85 <= 24.0:
			arrived_ok85 = true
		if ph85 == "stopping" or ph85 == "dismount" or ph85 == "deployed":
			stop_d85 = minf(stop_d85, d85)
			if absf(float(car85.get("vel_fwd"))) <= 0.7:
				stopped_ok85 = true
			if int(car85.get("door_open_count")) > door_before85 or int(car85.get("door_open_count")) > 0:
				door_ok85 = true
		if ph85 == "deployed" and ch85.count_officers() > 0:
			break
	var officer_from_car85 := 0
	for o85 in ch85.officers:
		if is_instance_valid(o85) and o85.has_meta("dismounted_from") and o85.get_meta("dismounted_from") == car85:
			officer_from_car85 += 1
	var off_final85: int = ch85.count_officers()
	var dismount_ok85: bool = officer_from_car85 >= 1 and off_final85 >= 1 and off_final85 <= 3 and ch85.total_door_opens > open0_85 and ch85.total_dismounts > dis0_85 and ch85.total_spawned_officers > spawn0_85
	var seq_ok85: bool = cars_imm85 >= 1 and cars_imm85 <= 2 and off_imm85 == 0 and dist_imm85 >= 30.0 and arrived_ok85 and stopped_ok85 and door_ok85 and dismount_ok85 and stop_d85 >= 9.0 and stop_d85 <= 26.0 and phases85.has("enroute") and phases85.has("stopping") and phases85.has("dismount") and phases85.has("deployed")
	var cm85 := ""
	for c85d in ch85.cars:
		if is_instance_valid(c85d):
			cm85 += "%s need=%d door=%d d=%.0f | " % [String(c85d.get_meta("chase_phase", "?")), int(c85d.get_meta("dismount_need", -1)), int(c85d.get("door_open_count")), Vector2(c85d.global_position.x - main.player.global_position.x, c85d.global_position.z - main.player.global_position.z).length()]
	var t85_detail := "wanted=%d ★2 immediate: cars=%d officers=%d (must be 0) nearest=%.0f m | phases=%s | arrived=%s stopped=%s stop_dist=%.1f m door_open=+%d (%s) | dismount: from_car=%d officers=%d total_dismounts=%d | cars[%s] -> %s" % [main.wanted,cars_imm85, off_imm85, dist_imm85, str(phases85), str(arrived_ok85), str(stopped_ok85), stop_d85, int(car85.get("door_open_count")) - door_before85 if car85 != null and is_instance_valid(car85) else 0, str(door_ok85), officer_from_car85, off_final85, ch85.total_dismounts - dis0_85, cm85, str(seq_ok85)]
	_check(seq_ok85, "T85 police_car_arrives_stops_door_dismount", t85_detail)
	ch85.test_active = false
	ch85.cleanup_all()
	main.wanted = 0
	main.heat = 0.0
	main.hud.set_wanted(0)
	main.player.revive_full()
	await _wait(0.3)
