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


func _check(ok: bool, label: String, detail: String = "") -> void:
	_total += 1
	if ok:
		_passed += 1
		print("[SELFTEST] PASS ", label, "  ", detail)
	else:
		print("[SELFTEST] FAIL ", label, "  ", detail)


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
	main.player._enter_vehicle(veh)
	veh.vel_fwd = 0.0
	veh.heading = PI * 0.5
	veh.rotation.y = veh.heading
	var zx: float = main.world._ov_z(-150.0)
	veh.global_position = Vector3(-150.0, 0.6, zx)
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
	for i in main.world.building_rects.size():
		for j in range(i + 1, main.world.building_rects.size()):
			var inter: Rect2 = main.world.building_rects[i].intersection(main.world.building_rects[j])
			if inter.size.x > 1.0 and inter.size.y > 1.0:
				overlaps += 1
	_check(overlaps == 0, "T11 buildings_no_overlap", "overlaps=%d" % overlaps)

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

	# T13 render budget summary (instances counted as drawn, before culling)
	var tris := 0
	var mesh_instances := 0
	for mi in main.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = mi.mesh
		if m == null:
			continue
		mesh_instances += 1
		for s in m.get_surface_count():
			var arrays = m.surface_get_arrays(s)
			if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null:
				tris += int((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
			elif arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] != null:
				tris += int((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3)
	print("[SELFTEST] render_budget mesh_instances=", mesh_instances, " triangles=", tris)

	print("[SELFTEST] RESULT ", _passed, "/", _total)
	if main.hud != null:
		print("[SELFTEST] hud_time=", main.env_ctrl.current)
	await _wait(0.1)
	get_tree().quit(0 if _passed == _total else 1)
