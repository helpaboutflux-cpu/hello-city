extends Node3D
# Rigged GLB character driver.
#  - Manual AnimationPlayer stepping so procedural skeleton overrides can be layered on top
#    every frame (aim pose on upper arms / forearms + recoil kick).
#  - Skeleton-space directions assume the glTF model faces +Z (verified for Grab3D and tevy rigs).
#  - The owning body must rotate this node by PI so the rig's +Z matches the body's -Z forward.

var model: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var is_rig: bool = false

var b_upper_r: int = -1
var b_fore_r: int = -1
var b_hand_r: int = -1
var b_upper_l: int = -1
var b_fore_l: int = -1
var b_hand_l: int = -1
var b_head: int = -1
var b_foot_l: int = -1
var b_foot_r: int = -1

var idle_anim: String = ""
var walk_anim: String = ""
var run_anim: String = ""
var cur_anim: String = ""
var has_idle: bool = false
var anim_speed: float = 0.0

# v0.2: rigs without an idle clip (Grab3D Casual Man) freeze the walk cycle when standing
# and blend back to a captured neutral standing pose — legs stop mid-stride forever bug fix.
var standing: bool = false
var stand_blend: float = 0.0
var has_stand_pose: bool = false
var stand_rot: Array = []
var stand_pos: Array = []
var neutral_time: float = 0.0

# aim / recoil
var aim_target: bool = false
var aim_weight: float = 0.0
var aim_blend_speed: float = 11.0
var recoil: float = 0.0
var recoil_vel: float = 0.0
var flash_t: float = 0.0

var gun: Node3D
var flash: MeshInstance3D
var flash_light: OmniLight3D
var cap: Node3D

const GUN_MAT_COLOR := Color(0.11, 0.12, 0.14)


func setup(model_path: String, opts: Dictionary = {}) -> void:
	var scn: PackedScene = load(model_path)
	if scn == null:
		push_error("RigCharacter: missing model " + model_path)
		return
	model = scn.instantiate()
	add_child(model)
	if opts.has("scale"):
		var sc: float = float(opts["scale"])
		model.scale = Vector3(sc, sc, sc)
	if opts.has("yaw_offset"):
		model.rotation_degrees.y = float(opts["yaw_offset"])
	var skels := model.find_children("*", "Skeleton3D", true, false)
	var anims := model.find_children("*", "AnimationPlayer", true, false)
	if anims.size() > 0:
		anim = anims[0]
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var list: Array = anim.get_animation_list()
		walk_anim = _pick(list, ["walk"], "")
		run_anim = _pick(list, ["run", "jog", "sprint"], walk_anim)
		idle_anim = _pick(list, ["idle", "stand"], "")
		has_idle = idle_anim != ""
	if skels.size() > 0:
		skel = skels[0]
		is_rig = true
		_bind_bones()
		if opts.get("cop", false):
			_apply_cop_tint()
		if opts.get("has_gun", false):
			_make_gun(bool(opts.get("flash_light", false)))
		if opts.get("cop", false):
			_make_cap()
	if is_rig and walk_anim != "":
		cur_anim = idle_anim if has_idle else walk_anim
		anim.play(cur_anim)
		anim.advance(0.0)
		if not has_idle:
			_build_stand_pose()


func _pick(list: Array, cands: Array, fallback: String) -> String:
	for c in cands:
		for n in list:
			if String(n).to_lower() == String(c).to_lower():
				return String(n)
	return fallback


func _bind_bones() -> void:
	var names: Array = []
	for i in skel.get_bone_count():
		names.append(String(skel.get_bone_name(i)).to_lower())
	b_upper_r = _find(names, ["rightarm", "upperarm_r", "upper_arm_r", "mixamorig:rightarm"])
	b_fore_r = _find(names, ["rightforearm", "forearm_r"])
	b_hand_r = _find(names, ["righthand", "hand_r"])
	b_upper_l = _find(names, ["leftarm", "upperarm_l", "upper_arm_l", "mixamorig:leftarm"])
	b_fore_l = _find(names, ["leftforearm", "forearm_l"])
	b_hand_l = _find(names, ["lefthand", "hand_l"])
	b_head = _find(names, ["head"])
	b_foot_l = _find(names, ["leftfoot", "foot_l", "left_foot"])
	b_foot_r = _find(names, ["rightfoot", "foot_r", "right_foot"])


func _build_stand_pose() -> void:
	# Sample the walk cycle and pick the passing pose where both feet line up (legs together),
	# then cache that neutral skeleton pose for standing still.
	if skel == null or anim == null or walk_anim == "":
		return
	if b_foot_l < 0 or b_foot_r < 0:
		return
	var an: Animation = anim.get_animation(walk_anim)
	if an == null:
		return
	var dur: float = maxf(an.length, 0.05)
	var best_t := 0.0
	var best_score := 1e9
	var samples := 24
	for i in samples:
		var t: float = dur * float(i) / float(samples)
		anim.play(walk_anim)
		anim.seek(t, true)
		var pl: Vector3 = skel.get_bone_global_pose(b_foot_l).origin
		var pr: Vector3 = skel.get_bone_global_pose(b_foot_r).origin
		var score: float = absf(pl.z - pr.z) + absf(pl.y - pr.y) * 1.4 + absf(pl.x - pr.x) * 0.2
		if score < best_score:
			best_score = score
			best_t = t
	anim.play(walk_anim)
	anim.seek(best_t, true)
	stand_rot.clear()
	stand_pos.clear()
	for i in skel.get_bone_count():
		stand_rot.append(skel.get_bone_pose_rotation(i))
		stand_pos.append(skel.get_bone_pose_position(i))
	has_stand_pose = true
	neutral_time = best_t
	anim.play(walk_anim)
	anim.seek(0.0, true)


func _find(names: Array, cands: Array) -> int:
	for c in cands:
		for i in names.size():
			if names[i] == c:
				return i
	for c in cands:
		for i in names.size():
			if String(names[i]).begins_with(c):
				return i
	return -1


func _apply_cop_tint() -> void:
	var tint := Color(0.42, 0.50, 0.86)
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(s)
			var mat: StandardMaterial3D
			if src is StandardMaterial3D:
				mat = (src as StandardMaterial3D).duplicate()
				mat.albedo_color = tint
				mat.roughness = 0.82
				mat.metallic = 0.0
			else:
				mat = StandardMaterial3D.new()
				mat.albedo_color = Color(0.10, 0.14, 0.28)
				mat.roughness = 0.8
			mi.set_surface_override_material(s, mat)


func _make_gun(with_light: bool) -> void:
	gun = Node3D.new()
	add_child(gun)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = GUN_MAT_COLOR
	gm.metallic = 0.65
	gm.roughness = 0.38
	var slide := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(0.042, 0.058, 0.255)
	slide.mesh = sb
	slide.material_override = gm
	slide.position = Vector3(0.0, 0.0, -0.06)
	gun.add_child(slide)
	var grip := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(0.038, 0.115, 0.05)
	grip.mesh = gb
	grip.material_override = gm
	grip.position = Vector3(0.0, -0.075, 0.045)
	grip.rotation_degrees = Vector3(-14.0, 0.0, 0.0)
	gun.add_child(grip)
	var guard := MeshInstance3D.new()
	var gdb := BoxMesh.new()
	gdb.size = Vector3(0.03, 0.012, 0.09)
	guard.mesh = gdb
	guard.material_override = gm
	guard.position = Vector3(0.0, -0.052, -0.005)
	gun.add_child(guard)
	flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	sm.radial_segments = 8
	sm.rings = 4
	flash.mesh = sm
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.84, 0.45)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.70, 0.30)
	fm.emission_energy_multiplier = 4.0
	flash.material_override = fm
	flash.position = Vector3(0.0, 0.006, -0.2)
	flash.visible = false
	gun.add_child(flash)
	if with_light:
		flash_light = OmniLight3D.new()
		flash_light.light_color = Color(1.0, 0.78, 0.45)
		flash_light.light_energy = 0.0
		flash_light.omni_range = 6.0
		flash_light.position = Vector3(0.0, 0.02, -0.25)
		gun.add_child(flash_light)
	gun.visible = false


func _make_cap() -> void:
	cap = Node3D.new()
	add_child(cap)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.06, 0.09, 0.20)
	cmat.roughness = 0.8
	var crown := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.125
	cm.bottom_radius = 0.118
	cm.height = 0.07
	cm.radial_segments = 14
	crown.mesh = cm
	crown.material_override = cmat
	cap.add_child(crown)
	var top := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.142
	tm.bottom_radius = 0.126
	tm.height = 0.028
	tm.radial_segments = 14
	top.mesh = tm
	top.position = Vector3(0.0, 0.045, 0.0)
	top.material_override = cmat
	cap.add_child(top)
	var brim := MeshInstance3D.new()
	var brm := BoxMesh.new()
	brm.size = Vector3(0.19, 0.014, 0.105)
	brim.mesh = brm
	brim.position = Vector3(0.0, -0.036, 0.14)
	brim.rotation_degrees = Vector3(9.0, 0.0, 0.0)
	brim.material_override = cmat
	cap.add_child(brim)
	var badge := MeshInstance3D.new()
	var bgm := BoxMesh.new()
	bgm.size = Vector3(0.034, 0.03, 0.012)
	badge.mesh = bgm
	badge.position = Vector3(0.0, 0.018, 0.122)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.78, 0.30)
	gold.metallic = 0.8
	gold.roughness = 0.3
	badge.material_override = gold
	cap.add_child(badge)
	cap.visible = false


# ---------------------------------------------------------------------------
# Locomotion (animation selection)
# ---------------------------------------------------------------------------

func update_locomotion(speed: float, running: bool) -> void:
	if not is_rig or anim == null or walk_anim == "":
		return
	if speed < 0.25:
		standing = true
		if has_idle:
			cur_anim = idle_anim
			anim_speed = 1.0
		else:
			cur_anim = walk_anim
			anim_speed = 0.0
	elif running and run_anim != "":
		standing = false
		cur_anim = run_anim
		anim_speed = clampf(speed / 4.6, 0.6, 1.75)
	else:
		standing = false
		cur_anim = walk_anim
		anim_speed = clampf(speed / 1.55, 0.45, 1.75)
	if anim.current_animation != cur_anim:
		anim.play(cur_anim)


func fire() -> void:
	recoil = 0.46
	recoil_vel = 0.0
	flash_t = 0.07


func facing_world() -> Vector3:
	var f := global_transform.basis.z
	f.y = 0.0
	if f.length() < 0.001:
		return Vector3(0.0, 0.0, 1.0)
	return f.normalized()


func hand_world() -> Vector3:
	if not is_rig or b_hand_r < 0:
		return global_position + facing_world() * 0.4 + Vector3.UP * 1.2
	return skel.global_transform * bone_global(b_hand_r).origin


func muzzle_world() -> Vector3:
	return hand_world() + facing_world() * 0.3 + Vector3.UP * 0.04


# ---------------------------------------------------------------------------
# Per-frame: base animation -> procedural aim / recoil -> attachments
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if recoil > 0.0001 or absf(recoil_vel) > 0.0001:
		recoil_vel += (-recoil * 240.0 - recoil_vel * 24.0) * delta
		recoil = recoil + recoil_vel * delta
		if recoil <= 0.0005 or recoil > 1.2:
			recoil = 0.0
			if absf(recoil_vel) < 0.05:
				recoil_vel = 0.0
	aim_weight = move_toward(aim_weight, 1.0 if aim_target else 0.0, aim_blend_speed * delta)
	if anim != null:
		if cur_anim != "" and anim.current_animation != cur_anim:
			anim.play(cur_anim)
		if standing and not has_idle and has_stand_pose:
			# freeze the walk cycle and blend the skeleton to the neutral standing pose
			stand_blend = move_toward(stand_blend, 1.0, delta * 7.0)
		else:
			if anim_speed > 0.02:
				anim.advance(delta * anim_speed)
			stand_blend = move_toward(stand_blend, 0.0, delta * 9.0)
		if not has_idle and has_stand_pose and stand_blend > 0.001 and skel != null:
			var sw: float = stand_blend * stand_blend * (3.0 - 2.0 * stand_blend)
			for i in skel.get_bone_count():
				if i < stand_rot.size():
					var q: Quaternion = skel.get_bone_pose_rotation(i).slerp(stand_rot[i], sw)
					skel.set_bone_pose_rotation(i, q)
					skel.set_bone_pose_position(i, skel.get_bone_pose_position(i).lerp(stand_pos[i], sw))
	if is_rig and (aim_weight > 0.001 or recoil > 0.001):
		_apply_aim()
	_update_attachments(delta)


func _apply_aim() -> void:
	var kick := recoil
	var w := aim_weight
	# gun hand (right side = -X in glTF space facing +Z)
	_aim_bone(b_upper_r, b_fore_r, Vector3(0.32, 0.05 + kick * 0.85, 0.95 - kick * 0.40), w)
	_aim_bone(b_fore_r, b_hand_r, Vector3(0.10, 0.12 + kick * 0.60, 0.98 - kick * 0.25), w)
	# support hand (left side = +X)
	_aim_bone(b_upper_l, b_fore_l, Vector3(-0.36, 0.04 + kick * 0.30, 0.93), w)
	_aim_bone(b_fore_l, b_hand_l, Vector3(-0.26, 0.15 + kick * 0.45, 0.95 - kick * 0.15), w)


func _aim_bone(idx: int, child: int, want_dir: Vector3, w: float) -> void:
	if idx < 0 or child < 0:
		return
	var g := bone_global(idx)
	var cg := bone_global(child)
	var cur := cg.origin - g.origin
	if cur.length() < 0.00001:
		return
	var q := Quaternion(cur.normalized(), want_dir.normalized())
	var nb := Basis(q) * g.basis
	var blended := g.basis.slerp(nb, clampf(w, 0.0, 1.0))
	_set_bone_global(idx, Transform3D(blended, g.origin))


func _set_bone_global(idx: int, ng: Transform3D) -> void:
	var parent := skel.get_bone_parent(idx)
	var pg := bone_global(parent) if parent >= 0 else Transform3D()
	var nl := pg.affine_inverse() * ng
	skel.set_bone_pose_position(idx, nl.origin)
	skel.set_bone_pose_rotation(idx, nl.basis.orthonormalized().get_rotation_quaternion())


func bone_global(idx: int) -> Transform3D:
	if skel == null or idx < 0:
		return Transform3D()
	var t := Transform3D()
	var chain: Array = []
	var i := idx
	while i >= 0:
		chain.append(i)
		i = skel.get_bone_parent(i)
	chain.reverse()
	for b in chain:
		var q := skel.get_bone_pose_rotation(b)
		var pos := skel.get_bone_pose_position(b)
		var s := skel.get_bone_pose_scale(b)
		t = t * Transform3D(Basis(q) * Basis.from_scale(s), pos)
	return t


func _update_attachments(delta: float) -> void:
	if gun != null:
		var show := aim_weight > 0.04 or recoil > 0.02
		gun.visible = show
		if show:
			var fwd := facing_world()
			var gp := hand_world() + fwd * 0.05 + Vector3.UP * 0.03
			gun.global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), gp)
		if flash_t > 0.0:
			flash_t -= delta
			if flash != null:
				flash.visible = true
			if flash_light != null:
				flash_light.light_energy = 4.5
		else:
			if flash != null:
				flash.visible = false
			if flash_light != null:
				flash_light.light_energy = 0.0
	if cap != null and is_rig and b_head >= 0:
		var hd: Vector3 = skel.global_transform * bone_global(b_head).origin
		var sc := skel.global_transform.basis.get_scale().y
		var fwd2 := facing_world()
		cap.visible = true
		cap.global_transform = Transform3D(Basis(Vector3.UP, atan2(fwd2.x, fwd2.z)), hd + Vector3(0.0, 0.165 * sc, 0.0) + fwd2 * 0.012)
