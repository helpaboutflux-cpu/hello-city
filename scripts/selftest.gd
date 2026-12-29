extends Node
# Headless self-test (run with:  godot --headless --path . -- --selftest)
# Exercises grounding, walking, aim pose, shooting, driving, the overpass ramp, time toggle
# and the officer AI, printing PASS/FAIL per check.

var main
var _passed := 0
var _total := 0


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


func _run() -> void:
	await _wait(0.6)
	print("[SELFTEST] buildings=", main.world.building_count, " props=", main.world.prop_count, " vehicles=", main.vehicles.size(), " officers=", main.officers.size(), " peds=", main.pedestrians.size(), " traffic=", main.traffic.size(), " pillars=", main.world.pillar_positions.size(), " pillars_skipped=", main.world.pillar_skipped, " building_rects=", main.world.building_rects.size())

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
	await _wait(0.15)
	Input.action_press("move_forward")
	await _wait(2.2)
	var spd: float = veh.speed_kmh()
	Input.action_release("move_forward")
	_check(main.player.driving == veh and spd > 15.0, "T5 drive", "kmh=%.1f" % spd)
	main.player._exit_vehicle()
	await _wait(0.2)

	# T6 climb the curved overpass ramp: place car at ramp start heading +X
	# (v0.3: the expressway was extended — its ramp now starts at x = -340)
	main.player._enter_vehicle(veh)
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
	await _wait(0.2)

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
	await _wait(0.25)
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
		await _wait(0.15)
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
	var ok24: bool = d_ocean.position.y >= 350.0 and d_ocean.size.x >= 1800.0 and d_ocean.end.y >= 900.0 and d_park.size.x >= 500.0 and d_beach.size.y >= 30.0 and d_board.size.y >= 8.0 and w2.water_nodes.size() >= 4 and w2.outer_building_count >= 300 and outer_mm_nodes >= 6 and w2.mm_tree_count >= 30 and w2.lamp_multimesh_count >= 60 and w2.park_tree_count >= 10 and w2.boardwalk_palm_count >= 28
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
	var t34_ok: bool = d_ok and sun_ok and night_lamp_e > 2.0 and night_lamp_e > sun_lamp_e + 1.0 and night_win_e > 1.5 and night_win_e > sun_win_e + 0.6 and night_pool_e > 1.5 and night_pool_e > sun_pool_e + 0.8 and night_early_vis and night_late_vis and night_lights_on and pool_max_d < 150.0 and proc_win34 >= 400 and w31.emissive_mats.size() >= 60 and w31.lamp_point_count >= 100 and w31.lamp_pool.size() == 12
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
		t35_detail = "open=%s ctrls_hidden=%s weather=%s/%s travel(police=%.1fm/%s harbor=%s) garage=%s[summoned=%d min_d=%.1f grounded=%s] camera=%s settings=%s close=%s photo=%s" % [str(opened), str(controls_hidden), str(on_weather), str(weather_ok), d_police, str(police_ok), str(harbor_ok), str(summon_ok), summoned_n, sum_min_d, str(summon_grounded), str(camera_ok), str(settings_ok), str(closed_ok), ("saved" if ph.last_photo_path != "" else "flash")]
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
		if sz36.z < 1.5 or sz36.z > 13.5 or sz36.y < 0.4:
			load_bad += "%s(%.1fx%.1fx%.1f) " % [p36.get_file(), sz36.x, sz36.y, sz36.z]
		if p36.contains("tevy_"):
			new_tevy += 1
			if sz36.z >= 3.4 and sz36.z <= 13.5:
				new_ok += 1
		if p36.contains("tevy_bus"):
			bus_len = sz36.z
		if p36.contains("tevy_sedan"):
			sedan_len = sz36.z
		if p36.contains("tevy_pickup"):
			pickup_len = sz36.z
		if p36.contains("tevy_ambulance"):
			amb_len = sz36.z
	var tr_models := {}
	for t36 in main.traffic:
		tr_models[String(t36.get_meta("model_path", ""))] = true
		t36.overlap_count = 0
	await _wait(1.6)
	var ov36 := 0
	for t36 in main.traffic:
		ov36 += t36.overlap_count
	var traffic_ok36: bool = main.traffic.size() >= 14 and main.traffic.size() <= 20 and tr_models.size() >= 6 and ov36 == 0
	var t36_sizes: bool = bus_len > 10.0 and sedan_len > 4.0 and sedan_len < 5.6 and pickup_len > 4.6 and amb_len > 6.5
	var parking_ok36: bool = main.vehicles.size() >= 24
	t36_ok = main.vehicle_catalog.size() >= 20 and distinct_models >= 18 and new_tevy >= 10 and new_ok == new_tevy and load_bad == "" and traffic_ok36 and t36_sizes and parking_ok36 and main.vehicle_catalog.size() % 6 == 0
	t36_detail = "catalog=%d distinct_models=%d new_tevy=%d/%d traffic=%d traffic_types=%d overlaps=%d | sizes: bus=%.1f sedan=%.1f pickup=%.1f ambulance=%.1f | parked+summoned=%d bad=[%s]" % [main.vehicle_catalog.size(), distinct_models, new_ok, new_tevy, main.traffic.size(), tr_models.size(), ov36, bus_len, sedan_len, pickup_len, amb_len, main.vehicles.size(), load_bad]
	_check(t36_ok, "T36 vehicle_catalog_traffic", t36_detail)

	# T37 night vehicle lights: headlights off (day) -> on (night), brake lights brighten, pooled beams, police light bar alternates
	main.env_ctrl.select("day")
	await _wait(1.7)
	var t37_ok := false
	var t37_detail := ""
	var pv37 = main.vehicles[0]
	var tv37 = main.traffic[0]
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
	await _wait(0.12)
	var bv37 = main.player.driving
	bv37.vel_fwd = 8.0
	await _wait(0.22)
	var brake_on: bool = bv37.braking and bv37.tail_emission() > night_tail37 + 0.2
	var brake_tail_val: float = bv37.tail_emission()
	var brake_flag_val: bool = bv37.braking
	main.player._exit_vehicle()
	await _wait(0.2)
	# police light bar alternates red / blue
	pv37.set_lightbar_time(0.1)
	var lb_a: Array = pv37.lightbar_energies()
	pv37.set_lightbar_time(0.45)
	var lb_b: Array = pv37.lightbar_energies()
	var bar_ok: bool = float(lb_a[0]) > 2.0 and float(lb_a[1]) < 0.2 and float(lb_b[0]) < 0.2 and float(lb_b[1]) > 2.0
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
		for n38 in ["footstep", "gunshot", "shutter", "engine_loop", "heli_loop", "city_ambient", "ui_tap"]:
			lens.append("%s=%.2fs" % [n38, sm.streams[n38].get_length() if sm.streams.has(n38) else 0.0])
		var all_ok38: bool = sm.all_valid() and sm.loaded_count == 7 and sm.missing.is_empty() and sm.one_shots.size() == 4 and sm.loops.size() == 3 and sm.ambient_started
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
		var trig_ok38: bool = int(sm.play_count.get("gunshot", 0)) == c0_38 + 1 and int(sm.play_count.get("footstep", 0)) == f0_38 + 1 and int(sm.play_count.get("ui_tap", 0)) == u0_38 + 1
		sm.set_muted(before38)
		var unmuted_ok38: bool = (sm.muted == before38) and bus_i >= 0 and (AudioServer.is_bus_mute(bus_i) == before38)
		var loops_ok38: bool = sm.loops.has("engine_loop") and sm.loops.has("heli_loop") and sm.loops.has("city_ambient")
		var end_ok38: bool = sm.set_engine(true, 0.5) == null and sm.engine_active == true
		sm.set_engine(false, 0.0)
		var heli_ok38: bool = true
		sm.set_heli(true, 0.5)
		heli_ok38 = sm.heli_active == true
		sm.set_heli(false, 0.0)
		t38_ok = all_ok38 and muted_ok38 and trig_ok38 and unmuted_ok38 and loops_ok38 and end_ok38 and heli_ok38
		t38_detail = "loaded=%d/7 missing=%s loops=%d one_shots=%d mute=%s bus_mute_ok=%s restore=%s triggers_ok=%s engine_loop=%s heli_loop=%s | %s" % [sm.loaded_count, str(sm.missing), sm.loops.size(), sm.one_shots.size(), str(sm.muted), str(muted_ok38), str(unmuted_ok38), str(trig_ok38), str(end_ok38), str(heli_ok38), " ".join(lens)]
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
		var stopped_ok: bool = stop_x < -46.0 and stop_speed < 0.12 and front_gap > 0.5 and front_gap < 2.9 and brake_tail39 >= 1.9 and behind_d > 4.5 and ov39 == 0
		sig39.set_clock(0.0)
		sig39.set_paused(false)
		await _wait(1.8)
		var go_x: float = tc0.global_position.x
		var go_speed: float = tc0.cur_speed
		var go_ok: bool = go_x > stop_x + 2.0 and (go_x + tc0.length * 0.5) > -46.9 and go_speed > 2.0
		var cycle_ok: bool = s_g == "green" and s_y == "yellow" and s_r == "red" and sz_g == "green" and e_g > 2.0 and e_y > 2.0 and e_r > 2.0 and e_r_dim < 0.2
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
		if ResourceLoader.exists(fp40):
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

	# T44 — vehicle lens boxes flush inside the model AABB (no protruding tail/head lamps) + HUD pill separation +
	# street-detail pass coverage (bus stops, planter/bench/tree lines, curbs/hedges/bays)
	var lens_n44 := 0
	var lens_bad44 := 0
	for v44 in main.vehicles:
		for arr44 in [v44.head_lenses, v44.tail_lenses]:
			for l44 in arr44:
				lens_n44 += 1
				var lm44: MeshInstance3D = l44
				var lp44: Vector3 = lm44.position
				var hb44: Vector3 = (lm44.mesh as BoxMesh).size
				var outer44: float = absf(lp44.x) + hb44.x * 0.5
				if outer44 > v44.width * 0.38 or absf(lp44.z) + hb44.z * 0.5 > v44.length * 0.5 + 0.001 or hb44.x > v44.width * 0.14 or hb44.y > v44.height * 0.07 or lp44.y < 0.0 or lp44.y + hb44.y * 0.5 > v44.height:
					lens_bad44 += 1
	for t44 in main.traffic:
		for c44 in t44.get_children():
			if not (c44 is MeshInstance3D):
				continue
			var tm44: MeshInstance3D = c44
			if tm44.material_override != t44.head_mat and tm44.material_override != t44.tail_mat:
				continue
			lens_n44 += 1
			var tp44: Vector3 = tm44.position
			var th44: Vector3 = (tm44.mesh as BoxMesh).size
			var touter44: float = absf(tp44.x) + th44.x * 0.5
			if touter44 > t44.width * 0.38 or absf(tp44.z) + th44.z * 0.5 > t44.length * 0.5 + 0.001 or th44.x > t44.width * 0.14 or th44.y > t44.height * 0.07 or tp44.y < 0.0 or tp44.y + th44.y * 0.5 > t44.height:
				lens_bad44 += 1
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
	var t44_ok: bool = lens_bad44 == 0 and lens_n44 >= 60 and hud_pill_ok44 and hud_hide_ok44 and detail_ok44
	var t44_detail := "lenses=%d outside_aabb=%d | hud prompt_rect=%s speed_rect=%s gap=%.1f styled=%s hide_when_empty=%s | detail: extra_trees=%d bus_stops=%d" % [lens_n44, lens_bad44, str(pr44), str(sr44), sr44.position.y - pr44.end.y, str(hud_pill_ok44), str(hud_hide_ok44), int(w43.detail_tree_count), int(w43.bus_stop_count)]
	_check(t44_ok, "T44 lens_flush_hud_pills_street_detail", t44_detail)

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
