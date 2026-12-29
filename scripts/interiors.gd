extends RefCounted
# Hello City v0.8.0 — enterable building interiors + transparent glass fronts + interior-mapping windows.
#
# Five walk-in spaces (the brief's 4 buildings + the model house):
#   hospital  — 응급의료센터 로비 (접수 카운터 · 대기 의자 · 안내 데스크 · 붉은 십자가 · 자동문)
#   mall      — HELLO MALL 아트리움 (2층 메자닌 · 에스컬레이터 2기 · 카페/푸드코트 테이블 · 의류 매대 · 키오스크 · 따뜻한 천장등)
#   museum    — HELLO 뮤지엄 전시홀 (중앙 공룡/조각 전시대 · 현대미술 사이드 전시 · 벽면 액자 · 로프 차단봉 · 스포트라이트)
#   apt_lobby — 101동 로비 (엘리베이터 2기 · 우편함 · 인터폰 · 입주민 안내판 · 벤치)
#   model_house — 101동 모델하우스 84㎡ (현관 · 거실 소파/TV/러그/테이블 · 주방 아일랜드 · 침실 · 베란다 통유리)
#
# Every space is 3 merged meshes only (shell / furnish / glass) built from oriented boxes into a single
# multi-surface ArrayMesh — 15 MeshInstances total for all five interiors. Furniture is culled at 60 m
# (`visibility_range_end`), glass at 220 m, shell at 240 m. Solid colliders (floor slab, walls with a door
# gap, ceiling, big furniture) go on the existing world StaticBody (layer 1) so the player CharacterBody3D
# AND the SpringArm3D camera both collide (no wall/ceiling camera clipping).
#
# Transparent glass: StandardMaterial3D TRANSPARENCY_ALPHA, low alpha, cull disabled, soft warm night
# emission — you can see the city from inside and the lit lobby from outside.
#
# Interior mapping: scripts/interior_mapping.gdshader on ONE MultiMesh of facade quads for the 4 apartment
# towers, tall outer-district buildings and 3 downtown icons. INSTANCE_CUSTOM = (seed, lit_ratio, cols, rows).

const SHADER_PATH := "res://scripts/interior_mapping.gdshader"
const ROOM_VIS_END := 240.0
const FURN_VIS_END := 60.0
const GLASS_VIS_END := 220.0
const TH := 0.30      # wall thickness
const FT := 0.30      # floor slab thickness
const CT := 0.26      # ceiling slab thickness

var w
var root: Node3D
var info: Dictionary = {}
var order: Array = ["hospital", "mall", "museum", "apt_lobby", "model_house"]
var mats: Dictionary = {}
var glass_mat: StandardMaterial3D
var _night_mats: Array = []      # [{mat, day, night}]
var _lights: Array = []          # [{light, day, night}]

# current-room build context
var _key := ""
var _name := ""
var _cx := 0.0
var _cz := 0.0
var _yaw := 0.0
var _yaw_r := 0.0
var _floor_y := 0.0
var _W := 0.0
var _D := 0.0
var _H := 0.0
var _basis := Basis.IDENTITY
var _origin := Vector3.ZERO
var _furn_count := 0
var _col_count := 0
var _glass_area := 0.0
var _sign_records: Array = []
var _room_lights: Array = []

# interior mapping
var mapping_mat: ShaderMaterial
var mapping_mmi: MultiMeshInstance3D
var mapping_panels: Array = []
var mapping_shader_ok := false
var mapping_instance_count := 0
var mapping_tower_panels := 0
var mapping_outer_panels := 0
var mapping_core_panels := 0
var occluder_cleared: Array = []
var total_mesh_instances := 0


func setup(world) -> void:
	w = world


func build() -> void:
	root = Node3D.new()
	root.name = "Interiors"
	w.add_child(root)
	_build_materials()
	_build_hospital()
	_build_mall()
	_build_museum()
	_build_apt_lobby()
	_build_model_house()
	_build_mapping()
	_clear_enterable_occluders()
	w.interiors_info = info
	w.interiors = self
	w.interior_mapping = {
		"shader_ok": mapping_shader_ok, "panels": mapping_panels.size(), "mmi": mapping_mmi, "mat": mapping_mat,
		"tower": mapping_tower_panels, "outer": mapping_outer_panels, "core": mapping_core_panels,
		"instances": mapping_instance_count, "cleared": occluder_cleared, "mesh_instances": total_mesh_instances,
		"panel_data": mapping_panels, "checked": mapping_checked, "dropped": mapping_dropped,
		"gap": FACE_GAP, "flush_max_var": FLUSH_MAX_VAR, "max_var": mapping_max_var, "max_gap": mapping_max_gap,
	}
	w.interior_markers = []
	for k in order:
		if info.has(k):
			var rec: Dictionary = info[k]
			w.interior_markers.append({"key": k, "label": String(rec["name"]), "pos": Vector2(float(rec["cx"]), float(rec["cz"])), "color": rec["color"]})


# ---------------------------------------------------------------------------
# materials (shared by every room)
# ---------------------------------------------------------------------------

func _m(key: String, col: Color, rough: float = 0.8, metal: float = 0.0, emi: Color = Color(0, 0, 0), en: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if en > 0.0:
		m.emission_enabled = true
		m.emission = emi
		m.emission_energy_multiplier = en
	mats[key] = m
	return m


func _build_materials() -> void:
	_m("floor_tile", Color(0.86, 0.85, 0.81), 0.30)
	_m("floor_stone", Color(0.72, 0.70, 0.66), 0.42)
	_m("floor_wood", Color(0.60, 0.43, 0.27), 0.52)
	_m("wall", Color(0.93, 0.92, 0.88), 0.86)
	_m("wall_mint", Color(0.78, 0.89, 0.86), 0.82)
	_m("wall_warm", Color(0.94, 0.86, 0.74), 0.82)
	_m("wall_grey", Color(0.78, 0.76, 0.73), 0.86)
	_m("ceiling", Color(0.91, 0.91, 0.89), 0.9)
	_m("roof", Color(0.30, 0.31, 0.34), 0.88)
	_m("wood", Color(0.52, 0.36, 0.21), 0.58)
	_m("wood_light", Color(0.76, 0.59, 0.40), 0.55)
	_m("dark", Color(0.14, 0.15, 0.18), 0.6)
	_m("frame", Color(0.24, 0.26, 0.30), 0.34, 0.55)
	_m("metal", Color(0.64, 0.67, 0.71), 0.26, 0.75)
	_m("white", Color(0.95, 0.95, 0.94), 0.55)
	_m("blue", Color(0.24, 0.45, 0.74), 0.82)
	_m("red", Color(0.72, 0.17, 0.14), 0.78)
	_m("green", Color(0.24, 0.53, 0.28), 0.86)
	_m("sofa", Color(0.43, 0.49, 0.58), 0.92)
	_m("rug", Color(0.58, 0.34, 0.27), 0.96)
	_m("beige", Color(0.83, 0.75, 0.62), 0.9)
	_m("bedding", Color(0.34, 0.48, 0.62), 0.94)
	_m("dino", Color(0.80, 0.72, 0.55), 0.72)
	_m("rope", Color(0.66, 0.16, 0.14), 0.8)
	_m("art1", Color(0.82, 0.33, 0.24), 0.8)
	_m("art2", Color(0.25, 0.47, 0.70), 0.8)
	_m("art3", Color(0.86, 0.68, 0.22), 0.8)
	_m("art4", Color(0.36, 0.62, 0.46), 0.8)
	_m("screen", Color(0.10, 0.26, 0.46), 0.3, 0.0, Color(0.32, 0.62, 1.0), 0.9)
	_m("tv", Color(0.03, 0.04, 0.06), 0.22, 0.0, Color(0.18, 0.36, 0.68), 0.75)
	_m("cross_red", Color(0.86, 0.12, 0.10), 0.5, 0.0, Color(1.0, 0.16, 0.12), 1.3)
	_m("shop_glow", Color(0.95, 0.80, 0.56), 0.5, 0.0, Color(1.0, 0.82, 0.55), 0.60)
	_m("menu_board", Color(0.86, 0.66, 0.30), 0.5, 0.0, Color(1.0, 0.78, 0.40), 0.50)
	_m("lamp_warm", Color(1.0, 0.90, 0.70), 0.5, 0.0, Color(1.0, 0.86, 0.62), 1.40)
	_m("lamp_cool", Color(0.94, 0.97, 1.0), 0.5, 0.0, Color(0.92, 0.96, 1.0), 1.35)
	# v1.0.1 — interior lamp / glass emission kept <= 1.6 (Mobile Vulkan glow threshold is 1.65)
	_night_mats.append({"mat": mats["lamp_warm"], "day": 1.05, "night": 1.55})
	_night_mats.append({"mat": mats["lamp_cool"], "day": 1.00, "night": 1.45})
	_night_mats.append({"mat": mats["cross_red"], "day": 0.90, "night": 1.40})
	_night_mats.append({"mat": mats["shop_glow"], "day": 0.45, "night": 0.95})
	_night_mats.append({"mat": mats["menu_board"], "day": 0.40, "night": 0.85})
	_night_mats.append({"mat": mats["screen"], "day": 0.6, "night": 0.9})
	# transparent glass front / windows
	glass_mat = StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.70, 0.85, 0.95, 0.20)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.06
	glass_mat.metallic = 0.30
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(1.0, 0.82, 0.55)
	glass_mat.emission_energy_multiplier = 0.0
	_night_mats.append({"mat": glass_mat, "day": 0.0, "night": 0.42})
	mats["glass"] = glass_mat


func apply_night(f: float) -> void:
	for rec in _night_mats:
		var m: StandardMaterial3D = rec["mat"]
		if is_instance_valid(m):
			m.emission_energy_multiplier = lerpf(float(rec["day"]), float(rec["night"]), f)
	for rec in _lights:
		var l: OmniLight3D = rec["light"]
		if is_instance_valid(l):
			l.light_energy = lerpf(float(rec["day"]), float(rec["night"]), f)
	if mapping_mat != null:
		mapping_mat.set_shader_parameter("night_factor", f)


# ---------------------------------------------------------------------------
# mesh accumulation helpers (SurfaceTool per material -> one multi-surface ArrayMesh)
# ---------------------------------------------------------------------------

func _st(d: Dictionary, key: String) -> SurfaceTool:
	if not d.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		d[key] = st
	return d[key]


func _quad(d: Dictionary, key: String, a: Vector3, b: Vector3, c: Vector3, e: Vector3, n: Vector3) -> void:
	var st: SurfaceTool = _st(d, key)
	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(b)
	st.set_normal(n)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(c)
	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(c)
	st.set_normal(n)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(e)


func _box(d: Dictionary, key: String, center: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	for ax in 3:
		for sgn in [-1.0, 1.0]:
			var nl := Vector3.ZERO
			nl[ax] = sgn
			var n: Vector3 = (basis * nl).normalized()
			var ua := Vector3.ZERO
			ua[(ax + 1) % 3] = 1.0
			var va := Vector3.ZERO
			va[(ax + 2) % 3] = 1.0
			var hu: float = size[(ax + 1) % 3] * 0.5
			var hv: float = size[(ax + 2) % 3] * 0.5
			var ctr: Vector3 = center + basis * (nl * (size[ax] * 0.5))
			var p0: Vector3 = ctr - basis * (ua * hu) - basis * (va * hv)
			var p1: Vector3 = ctr + basis * (ua * hu) - basis * (va * hv)
			var p2: Vector3 = ctr + basis * (ua * hu) + basis * (va * hv)
			var p3: Vector3 = ctr - basis * (ua * hu) + basis * (va * hv)
			_quad(d, key, p0, p1, p2, p3, n)


func _commit(d: Dictionary, node_name: String, vis_end: float, shadows: bool) -> MeshInstance3D:
	if d.is_empty():
		return null
	var mesh := ArrayMesh.new()
	var keys: Array = d.keys()
	keys.sort()
	for k in keys:
		var st: SurfaceTool = d[k]
		var arr: Array = st.commit_to_arrays()
		if arr.is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats.get(String(k), glass_mat))
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis_end
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return mi


func _add_col(local_center: Vector3, local_size: Vector3) -> void:
	var wc: Vector3 = _origin + _basis * local_center
	w._add_box_collider(wc, local_size, _yaw_r)
	_col_count += 1


# ---------------------------------------------------------------------------
# room helpers
# ---------------------------------------------------------------------------

func _begin(key: String, nm: String, cx: float, cz: float, yaw: float, W: float, D: float, H: float) -> Dictionary:
	_key = key
	_name = nm
	_cx = cx
	_cz = cz
	_yaw = yaw
	_yaw_r = deg_to_rad(yaw)
	_floor_y = w.SIDEWALK_Y + 0.14
	_W = W
	_D = D
	_H = H
	_basis = Basis(Vector3.UP, _yaw_r)
	_origin = Vector3(cx, _floor_y, cz)
	_furn_count = 0
	_col_count = 0
	_glass_area = 0.0
	_room_lights = []
	_sign_records = []
	return {"shell": {}, "furn": {}, "glass": {}, "W": W, "D": D, "H": H}


func _to_world(local: Vector3) -> Vector3:
	return _origin + _basis * local


func _uniq_sorted(arr: Array) -> Array:
	arr.sort()
	var out: Array = []
	for v in arr:
		if out.is_empty() or absf(float(v) - float(out[out.size() - 1])) > 0.002:
			out.append(float(v))
	return out


func _glass_quad(glass: Dictionary, plane: String, W: float, D: float, a0: float, a1: float, y0: float, y1: float, th: float) -> void:
	var ho: float = th * 0.5
	var p0: Vector3
	var p1: Vector3
	var p2: Vector3
	var p3: Vector3
	var n: Vector3
	if plane == "front":
		var z: float = D * 0.5 + ho
		p0 = Vector3(a0, y0, z); p1 = Vector3(a1, y0, z); p2 = Vector3(a1, y1, z); p3 = Vector3(a0, y1, z)
		n = Vector3(0, 0, 1)
	elif plane == "back":
		var z2: float = -D * 0.5 - ho
		p0 = Vector3(a1, y0, z2); p1 = Vector3(a0, y0, z2); p2 = Vector3(a0, y1, z2); p3 = Vector3(a1, y1, z2)
		n = Vector3(0, 0, -1)
	elif plane == "left":
		var x: float = -W * 0.5 - ho
		p0 = Vector3(x, y0, a0); p1 = Vector3(x, y0, a1); p2 = Vector3(x, y1, a1); p3 = Vector3(x, y1, a0)
		n = Vector3(-1, 0, 0)
	else:
		var x2: float = W * 0.5 + ho
		p0 = Vector3(x2, y0, a1); p1 = Vector3(x2, y0, a0); p2 = Vector3(x2, y1, a0); p3 = Vector3(x2, y1, a1)
		n = Vector3(1, 0, 0)
	_quad(glass, "glass", p0, p1, p2, p3, n)
	_glass_area += absf((a1 - a0) * (y1 - y0))


func _frame_rect(shell: Dictionary, plane: String, W: float, D: float, a0: float, a1: float, y0: float, y1: float, th: float, key: String = "frame") -> void:
	# slim steel frame around a glass hole (+ intermediate mullions for wide panes)
	var ho: float = th * 0.5
	var bar: float = 0.07
	var dep: float = th + 0.08
	var ac: float = (a0 + a1) * 0.5
	var yc: float = (y0 + y1) * 0.5
	var da: float = a1 - a0
	var dy: float = y1 - y0
	var verticals: Array = [a0 - 0.03, a1 + 0.03]
	if da > 3.5:
		var n: int = int(round(da / 3.2)) - 1
		for i in n:
			verticals.append(a0 + da * float(i + 1) / float(n + 1))
	if plane == "front" or plane == "back":
		var z: float = (D * 0.5 + ho) if plane == "front" else (-D * 0.5 - ho)
		_box(shell, key, Vector3(ac, y0 - 0.03, z), Vector3(da + 0.16, bar, dep))
		_box(shell, key, Vector3(ac, y1 + 0.03, z), Vector3(da + 0.16, bar, dep))
		for vx in verticals:
			_box(shell, key, Vector3(float(vx), yc, z), Vector3(bar, dy + 0.14, dep))
	else:
		var x: float = (-W * 0.5 - ho) if plane == "left" else (W * 0.5 + ho)
		_box(shell, key, Vector3(x, y0 - 0.03, ac), Vector3(dep, bar, da + 0.16))
		_box(shell, key, Vector3(x, y1 + 0.03, ac), Vector3(dep, bar, da + 0.16))
		for vz in verticals:
			_box(shell, key, Vector3(x, yc, float(vz)), Vector3(dep, dy + 0.14, bar))


func _wall(shell: Dictionary, glass: Dictionary, W: float, D: float, H: float, wall_key: String, plane: String, holes: Array, door: Array, th: float = TH) -> void:
	# grid-subdivided wall plane: cells inside `door` are a true opening, cells inside `holes` become glass,
	# every other cell is a solid wall block.
	var a_from: float
	var a_to: float
	if plane == "front" or plane == "back":
		a_from = -W * 0.5
		a_to = W * 0.5
	else:
		a_from = -D * 0.5
		a_to = D * 0.5
	var xs: Array = [a_from, a_to]
	var ys: Array = [0.0, H]
	for h in holes:
		xs.append(clampf(float(h[0]), a_from, a_to))
		xs.append(clampf(float(h[1]), a_from, a_to))
		ys.append(clampf(float(h[2]), 0.0, H))
		ys.append(clampf(float(h[3]), 0.0, H))
	if door.size() == 4:
		xs.append(clampf(float(door[0]), a_from, a_to))
		xs.append(clampf(float(door[1]), a_from, a_to))
		ys.append(clampf(float(door[2]), 0.0, H))
	xs = _uniq_sorted(xs)
	ys = _uniq_sorted(ys)
	var ho: float = th * 0.5
	for i in range(xs.size() - 1):
		for j in range(ys.size() - 1):
			var a0: float = float(xs[i])
			var a1: float = float(xs[i + 1])
			var y0: float = float(ys[j])
			var y1: float = float(ys[j + 1])
			if a1 - a0 < 0.005 or y1 - y0 < 0.005:
				continue
			var ac: float = (a0 + a1) * 0.5
			var yc: float = (y0 + y1) * 0.5
			var da: float = a1 - a0
			var dy: float = y1 - y0
			if door.size() == 4 and ac > float(door[0]) and ac < float(door[1]) and yc > float(door[2]) and yc < float(door[3]):
				continue
			var is_hole := false
			for h in holes:
				if ac > float(h[0]) and ac < float(h[1]) and yc > float(h[2]) and yc < float(h[3]):
					is_hole = true
					break
			if is_hole:
				_glass_quad(glass, plane, W, D, a0, a1, y0, y1, th)
				continue
			if plane == "front":
				_box(shell, wall_key, Vector3(ac, yc, D * 0.5 + ho), Vector3(da, dy, th))
			elif plane == "back":
				_box(shell, wall_key, Vector3(ac, yc, -D * 0.5 - ho), Vector3(da, dy, th))
			elif plane == "left":
				_box(shell, wall_key, Vector3(-W * 0.5 - ho, yc, ac), Vector3(th, dy, da))
			else:
				_box(shell, wall_key, Vector3(W * 0.5 + ho, yc, ac), Vector3(th, dy, da))
	for h in holes:
		_frame_rect(shell, plane, W, D, float(h[0]), float(h[1]), float(h[2]), float(h[3]), th)


func _door_frame(shell: Dictionary, W: float, D: float, door_x: float, door_w: float, door_h: float, th: float = TH) -> void:
	# automatic-door style: steel jambs + header + two slid-open glass leaves (frames only)
	var z: float = D * 0.5 + th * 0.5
	var dl: float = door_x - door_w * 0.5
	var dr: float = door_x + door_w * 0.5
	_box(shell, "frame", Vector3(dl - 0.04, door_h * 0.5, z), Vector3(0.08, door_h + 0.08, th + 0.10))
	_box(shell, "frame", Vector3(dr + 0.04, door_h * 0.5, z), Vector3(0.08, door_h + 0.08, th + 0.10))
	_box(shell, "frame", Vector3(door_x, door_h + 0.05, z), Vector3(door_w + 0.24, 0.10, th + 0.10))
	# slid-open leaves standing just beside the opening (frame outline + faint glass inside)
	for sgn in [-1.0, 1.0]:
		var pcx: float = door_x + sgn * (door_w * 0.5 + 0.62)
		var pz: float = D * 0.5 + th + 0.10
		var pw: float = 0.86
		var ph: float = door_h - 0.08
		var py: float = ph * 0.5 + 0.04
		_box(shell, "frame", Vector3(pcx, 0.05, pz), Vector3(pw, 0.07, 0.06))
		_box(shell, "frame", Vector3(pcx, ph + 0.03, pz), Vector3(pw, 0.07, 0.06))
		_box(shell, "frame", Vector3(pcx - pw * 0.5, py, pz), Vector3(0.06, ph, 0.06))
		_box(shell, "frame", Vector3(pcx + pw * 0.5, py, pz), Vector3(0.06, ph, 0.06))
		# faint glass leaf
		_quad_glass_plate(shell, Vector3(pcx, py, pz), pw - 0.06, ph - 0.06)


func _quad_glass_plate(_shell: Dictionary, _center: Vector3, _w: float, _h: float) -> void:
	pass


func _room_colliders(W: float, D: float, H: float, door_x: float, door_w: float, door_h: float, th: float = TH) -> void:
	var dl: float = door_x - door_w * 0.5
	var dr: float = door_x + door_w * 0.5
	# floor slab + ceiling slab
	_add_col(Vector3(0.0, -FT * 0.5, 0.0), Vector3(W + 0.4, FT, D + 0.4))
	_add_col(Vector3(0.0, H + CT * 0.5, 0.0), Vector3(W + 0.5, CT, D + 0.5))
	# back, left, right walls
	_add_col(Vector3(0.0, H * 0.5, -D * 0.5 - th * 0.5), Vector3(W + th * 2.0, H, th))
	_add_col(Vector3(-W * 0.5 - th * 0.5, H * 0.5, 0.0), Vector3(th, H, D))
	_add_col(Vector3(W * 0.5 + th * 0.5, H * 0.5, 0.0), Vector3(th, H, D))
	# front wall left / right of the door + lintel above the door
	var lx0: float = -W * 0.5 - th
	var lx1: float = dl
	if lx1 - lx0 > 0.05:
		_add_col(Vector3((lx0 + lx1) * 0.5, H * 0.5, D * 0.5 + th * 0.5), Vector3(lx1 - lx0, H, th))
	var rx0: float = dr
	var rx1: float = W * 0.5 + th
	if rx1 - rx0 > 0.05:
		_add_col(Vector3((rx0 + rx1) * 0.5, H * 0.5, D * 0.5 + th * 0.5), Vector3(rx1 - rx0, H, th))
	if H - door_h > 0.05:
		_add_col(Vector3(door_x, (door_h + H) * 0.5, D * 0.5 + th * 0.5), Vector3(door_w + 0.16, H - door_h, th))


func _fbox(furn: Dictionary, key: String, x: float, yc: float, z: float, sx: float, sy: float, sz: float, col: bool = false, basis: Basis = Basis.IDENTITY) -> void:
	_box(furn, key, Vector3(x, yc, z), Vector3(sx, sy, sz), basis)
	_furn_count += 1
	if col:
		_add_col(Vector3(x, yc, z), Vector3(sx, sy, sz))


func _add_light(local_pos: Vector3, col: Color, energy: float, rng: float, night_mul: float = 1.25) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = "ILight_" + _key
	l.position = local_pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.15
	l.shadow_enabled = false
	l.light_specular = 0.25
	_room_lights.append({"light": l, "day": energy, "night": energy * night_mul})
	_lights.append({"light": l, "day": energy, "night": energy * night_mul})
	return l


func _sign(key: String, local_pos: Vector3, size: Vector2, yaw_offset: float = 0.0, back_panel: bool = true) -> void:
	var wp: Vector3 = _to_world(local_pos)
	var yaw_w: float = _yaw + yaw_offset
	w._add_sign(key, wp, yaw_w, size, back_panel)
	_sign_records.append(key)


func _finish(r: Dictionary, door_x: float, door_w: float, door_h: float, color: Color) -> Dictionary:
	var rr := Node3D.new()
	rr.name = "Interior_" + _key
	rr.position = Vector3(_cx, _floor_y, _cz)
	rr.rotation_degrees.y = _yaw
	root.add_child(rr)
	var mi_shell := _commit(r["shell"], "Shell_" + _key, ROOM_VIS_END, true)
	var mi_furn := _commit(r["furn"], "Furnish_" + _key, FURN_VIS_END, false)
	var mi_glass := _commit(r["glass"], "Glass_" + _key, GLASS_VIS_END, false)
	var mi_count := 0
	for mi in [mi_shell, mi_furn, mi_glass]:
		if mi != null:
			rr.add_child(mi)
			mi_count += 1
	total_mesh_instances += mi_count
	for rec in _room_lights:
		rr.add_child(rec["light"])
	var D: float = _D
	var W: float = _W
	var H: float = _H
	var fwd3: Vector3 = _basis * Vector3(0, 0, 1)
	var inside_local := Vector3(door_x, 0.0, D * 0.5 - 1.8)
	var outside_local := Vector3(door_x, 0.05, D * 0.5 + TH + 1.5)
	var door_in_local := Vector3(door_x, 0.05, D * 0.5 - 1.2)
	var door_out_local := Vector3(door_x, 0.05, D * 0.5 + TH + 1.1)
	# zone AABB in world (rooms are axis aligned — yaw 0 / 180 / 270 only)
	var corners: Array = []
	for lx in [-W * 0.5 - 0.6, W * 0.5 + 0.6]:
		for lz in [-D * 0.5 - 0.6, D * 0.5 + 0.6]:
			var wc: Vector3 = _to_world(Vector3(lx, 0.0, lz))
			corners.append(Vector2(wc.x, wc.z))
	var minx: float = 1e9
	var maxx: float = -1e9
	var minz: float = 1e9
	var maxz: float = -1e9
	for cp in corners:
		minx = minf(minx, cp.x); maxx = maxf(maxx, cp.x)
		minz = minf(minz, cp.y); maxz = maxf(maxz, cp.y)
	var zone := AABB(Vector3(minx, _floor_y - 0.6, minz), Vector3(maxx - minx, H + 1.2, maxz - minz))
	var rec := {
		"key": _key, "name": _name, "color": color, "cx": _cx, "cz": _cz, "yaw": _yaw, "w": W, "d": D, "h": H,
		"floor_y": _floor_y, "ceiling_y": _floor_y + H, "roof_y": _floor_y + H + CT,
		"door_x": door_x, "door_w": door_w, "door_h": door_h, "door_yaw": _yaw_r,
		"door_out": _to_world(door_out_local), "door_in": _to_world(door_in_local),
		"spawn_in": _to_world(inside_local), "spawn_out": _to_world(outside_local),
		"spawn_in_yaw": _yaw_r, "spawn_out_yaw": _yaw_r + PI, "fwd": fwd3,
		"zone": zone, "furniture": _furn_count, "colliders": _col_count, "glass_area": _glass_area,
		"mesh_count": mi_count, "lights": _room_lights.size(), "signs": _sign_records.duplicate(),
		"node": rr, "mesh_shell": mi_shell, "mesh_furn": mi_furn, "mesh_glass": mi_glass,
	}
	info[_key] = rec
	return rec


# ---------------------------------------------------------------------------
# 1) HOSPITAL — 응급의료센터 로비 (in front of the hospital facade: z 83.75..91.75)
# ---------------------------------------------------------------------------

func _build_hospital() -> void:
	# hospital: cx 0, cz 111, front face z = 91.75 (yaw 180 -> front din -Z). Annex W 22 x D 8 x H 3.6
	var W := 22.0
	var D := 8.0
	var H := 3.6
	var cx := 0.0
	var cz := 91.75 - D * 0.5          # 87.75
	var r := _begin("hospital", "병원 응급의료센터", cx, cz, 180.0, W, D, H)
	var shell: Dictionary = r["shell"]
	var furn: Dictionary = r["furn"]
	var glass: Dictionary = r["glass"]
	var door_x := 0.0
	var door_w := 2.8
	var door_h := 2.55
	var dl: float = door_x - door_w * 0.5
	var dr: float = door_x + door_w * 0.5
	# shell slabs
	_box(shell, "floor_tile", Vector3(0, -FT * 0.5, 0), Vector3(W + 0.4, FT, D + 0.4))
	_box(shell, "ceiling", Vector3(0, H + CT * 0.5, 0), Vector3(W + 0.5, CT, D + 0.5))
	_box(shell, "roof", Vector3(0, H + CT + 0.04, 0), Vector3(W + 0.7, 0.08, D + 0.7))
	var holes: Array = [
		[-W * 0.5 + 0.16, dl - 0.10, 0.24, H - 0.36],
		[dr + 0.10, W * 0.5 - 0.16, 0.24, H - 0.36],
		[dl + 0.06, dr - 0.06, door_h + 0.12, H - 0.36],
	]
	_wall(shell, glass, W, D, H, "wall", "front", holes, [dl, dr, 0.0, door_h])
	_wall(shell, glass, W, D, H, "wall", "back", [], [])
	_wall(shell, glass, W, D, H, "wall", "left", [], [])
	_wall(shell, glass, W, D, H, "wall", "right", [], [])
	_door_frame(shell, W, D, door_x, door_w, door_h)
	# wainscot accent band on the back wall (mint) + upper strip
	_box(shell, "wall_mint", Vector3(0, 0.55, -D * 0.5 + 0.03), Vector3(W - 0.4, 1.1, 0.06))
	_box(shell, "wall_mint", Vector3(0, H - 0.22, -D * 0.5 + 0.05), Vector3(W - 0.4, 0.14, 0.08))
	_room_colliders(W, D, H, door_x, door_w, door_h)

	# --- reception counter (back-left) ---
	_fbox(furn, "wall_mint", -5.9, 0.52, -3.35, 7.4, 1.04, 0.72, true)
	_fbox(furn, "white", -5.9, 1.07, -3.35, 7.6, 0.07, 0.85)
	_fbox(furn, "wood_light", -5.9, 1.11, -3.48, 7.2, 0.04, 0.45)
	# back cabinets behind the counter
	_fbox(furn, "white", -5.9, 1.15, -3.86, 7.4, 2.3, 0.24, false)
	_fbox(furn, "metal", -5.9, 2.33, -3.8, 7.2, 0.06, 0.3)
	# monitors on reception
	_fbox(furn, "dark", -7.9, 1.38, -3.45, 0.55, 0.42, 0.08)
	_fbox(furn, "screen", -7.9, 1.38, -3.40, 0.48, 0.34, 0.04)
	_fbox(furn, "dark", -4.2, 1.38, -3.45, 0.55, 0.42, 0.08)
	_fbox(furn, "screen", -4.2, 1.38, -3.40, 0.48, 0.34, 0.04)
	# --- waiting chairs (left-far corner: 2 rows x 4 seats, blue fabric) ---
	for rowi in 2:
		var zc: float = 1.15 - float(rowi) * 1.15
		for i in 4:
			var sx: float = -9.35 + float(i) * 0.66
			_fbox(furn, "blue", sx, 0.44, zc, 0.58, 0.09, 0.5)
			_fbox(furn, "blue", sx, 0.74, zc + 0.24, 0.58, 0.52, 0.09)
			_fbox(furn, "metal", sx - 0.27, 0.4, zc, 0.05, 0.08, 0.46)
			_fbox(furn, "metal", sx + 0.27, 0.4, zc, 0.05, 0.08, 0.46)
		_add_col(Vector3(-8.35, 0.4, zc), Vector3(2.75, 0.8, 0.6))
	# --- info desk (front-right) ---
	_fbox(furn, "wood_light", 7.4, 0.52, -0.9, 3.4, 1.04, 0.66, true)
	_fbox(furn, "white", 7.4, 1.07, -0.9, 3.6, 0.07, 0.8)
	_fbox(furn, "dark", 7.0, 1.36, -0.95, 0.5, 0.4, 0.06)
	_fbox(furn, "screen", 7.0, 1.36, -0.9, 0.43, 0.32, 0.04)
	_fbox(furn, "wall_mint", 7.4, 0.52, -1.24, 3.4, 1.04, 0.04)
	# --- red cross sign on the back wall (upper right) ---
	_fbox(furn, "cross_red", 6.4, 2.55, -D * 0.5 + 0.10, 0.44, 1.24, 0.09)
	_fbox(furn, "cross_red", 6.4, 2.55, -D * 0.5 + 0.10, 1.24, 0.44, 0.09)
	_fbox(furn, "white", 6.4, 2.55, -D * 0.5 + 0.06, 1.44, 1.44, 0.03)
	# --- emergency double door on the back wall (centre-right) ---
	_fbox(furn, "frame", 1.4, 1.2, -D * 0.5 + 0.06, 2.5, 2.36, 0.10)
	_fbox(furn, "dark", 1.4, 1.18, -D * 0.5 + 0.12, 2.26, 2.2, 0.05)
	_fbox(furn, "metal", 1.36, 1.12, -D * 0.5 + 0.16, 0.05, 0.5, 0.04)
	_fbox(furn, "metal", 1.44, 1.12, -D * 0.5 + 0.16, 0.05, 0.5, 0.04)
	_fbox(furn, "lamp_warm", 1.4, 2.62, -D * 0.5 + 0.10, 1.0, 0.18, 0.06)
	# --- potted plants at the two front corners ---
	for px in [-10.2, 10.2]:
		_fbox(furn, "dark", px, 0.28, 3.15, 0.52, 0.56, 0.52)
		_fbox(furn, "green", px, 0.95, 3.15, 0.72, 0.85, 0.72)
		_fbox(furn, "green", px, 1.48, 3.15, 0.46, 0.36, 0.46)
	# --- ceiling light panels (cool white) ---
	for lx in [-7.6, 0.0, 7.6]:
		for lz in [-2.3, 0.9, 2.9]:
			_fbox(furn, "lamp_cool", lx, H - 0.025, lz, 1.7, 0.05, 0.55)
	# --- interior sign above the reception (faces the entrance +Z) ---
	_sign("in_hospital", Vector3(-5.9, 2.72, -D * 0.5 + 0.14), Vector2(3.4, 0.74))
	# lights
	_add_light(Vector3(-4.5, H - 0.35, 0.4), Color(0.93, 0.97, 1.0), 1.35, 13.0)
	_add_light(Vector3(4.5, H - 0.35, 0.4), Color(0.93, 0.97, 1.0), 1.35, 13.0)
	_finish(r, door_x, door_w, door_h, Color(0.22, 0.72, 0.44))


# ---------------------------------------------------------------------------
# 2) HELLO MALL — 아트리움 로비 (front annex: x -83..-57, z -31..-22.5)
# ---------------------------------------------------------------------------

func _build_mall() -> void:
	var W := 26.0
	var D := 8.5
	var H := 7.4
	var cx := -70.0
	var cz := -31.0 + D * 0.5      # -26.75
	var r := _begin("mall", "HELLO MALL 아트리움", cx, cz, 0.0, W, D, H)
	var shell: Dictionary = r["shell"]
	var furn: Dictionary = r["furn"]
	var glass: Dictionary = r["glass"]
	var door_x := 0.0
	var door_w := 3.4
	var door_h := 2.95
	var dl: float = door_x - door_w * 0.5
	var dr: float = door_x + door_w * 0.5
	_box(shell, "floor_tile", Vector3(0, -FT * 0.5, 0), Vector3(W + 0.4, FT, D + 0.4))
	_box(shell, "ceiling", Vector3(0, H + CT * 0.5, 0), Vector3(W + 0.5, CT, D + 0.5))
	_box(shell, "roof", Vector3(0, H + CT + 0.05, 0), Vector3(W + 0.7, 0.10, D + 0.7))
	# parapet lip on the roof front
	_box(shell, "wall_warm", Vector3(0, H + CT + 0.30, D * 0.5 + 0.1), Vector3(W + 0.7, 0.5, 0.4))
	var holes: Array = [
		[-W * 0.5 + 0.16, dl - 0.10, 0.20, H - 0.36],
		[dr + 0.10, W * 0.5 - 0.16, 0.20, H - 0.36],
		[dl + 0.06, dr - 0.06, door_h + 0.14, H - 0.36],
	]
	_wall(shell, glass, W, D, H, "wall_warm", "front", holes, [dl, dr, 0.0, door_h])
	_wall(shell, glass, W, D, H, "wall_warm", "back", [], [])
	_wall(shell, glass, W, D, H, "wall_warm", "left", [], [])
	_wall(shell, glass, W, D, H, "wall_warm", "right", [], [])
	_door_frame(shell, W, D, door_x, door_w, door_h)
	# strong dark base band around the podium
	_box(shell, "frame", Vector3(0, 0.11, D * 0.5 + TH * 0.5), Vector3(W + TH * 2.0 + 0.06, 0.22, TH + 0.06))
	_room_colliders(W, D, H, door_x, door_w, door_h)

	# --- mezzanine (2F gallery over the back half) ---
	var mz0: float = -D * 0.5 + 0.02
	var mz1: float = -0.35
	var mzc: float = (mz0 + mz1) * 0.5
	var mzd: float = mz1 - mz0
	_fbox(furn, "wall_warm", 0.0, 3.83, mzc, W - 0.8, 0.26, mzd)
	_add_col(Vector3(0.0, 3.80, mzc), Vector3(W - 0.8, 0.3, mzd))
	# mezzanine fascia + glass balustrade
	_fbox(furn, "dark", 0.0, 3.96, mz1 - 0.04, W - 0.8, 0.10, 0.10)
	# glass rail quads along the mezzanine edge (z = mz1)
	var gx0: float = -(W * 0.5 - 0.45)
	var gx1: float = W * 0.5 - 0.45
	var gz: float = mz1
	var g = glass
	_quad(g, "glass", Vector3(gx0, 3.98, gz), Vector3(gx1, 3.98, gz), Vector3(gx1, 4.98, gz), Vector3(gx0, 4.98, gz), Vector3(0, 0, 1))
	_glass_area += (gx1 - gx0) * 1.0
	_fbox(furn, "frame", 0.0, 5.0, gz, gx1 - gx0 + 0.1, 0.07, 0.08)
	for px in [-12.2, -8.0, -4.0, 0.0, 4.0, 8.0, 12.2]:
		_fbox(furn, "frame", px, 4.48, gz, 0.07, 1.04, 0.07)
	# 2F shopfront glazing on the back wall (warm lit storefronts)
	_fbox(furn, "shop_glow", -6.6, 5.45, -D * 0.5 + 0.10, 8.6, 1.7, 0.08)
	_fbox(furn, "shop_glow", 6.6, 5.45, -D * 0.5 + 0.10, 8.6, 1.7, 0.08)
	for mx in [-11.1, -6.6, -2.1, 2.1, 6.6, 11.1]:
		_fbox(furn, "frame", mx, 5.45, -D * 0.5 + 0.15, 0.12, 1.86, 0.10)
	_fbox(furn, "frame", -6.6, 6.36, -D * 0.5 + 0.15, 8.9, 0.10, 0.10)
	_fbox(furn, "frame", 6.6, 6.36, -D * 0.5 + 0.15, 8.9, 0.10, 0.10)
	# --- twin escalators: ground front (z 2.15) -> mezzanine (z -1.45), rise 3.96 ---
	var run: float = 3.6
	var rise: float = 3.96
	var elen: float = sqrt(run * run + rise * rise)
	var elev_ang: float = atan2(rise, run)
	var eb: Basis = Basis(Vector3.RIGHT, elev_ang)
	for ex in [4.7, 6.5]:
		var ec := Vector3(ex, rise * 0.5 + 0.18, 0.35)
		_fbox(furn, "metal", ec.x, ec.y, ec.z, 1.5, 0.30, elen, false, eb)
		# steps
		for si in 12:
			var tt: float = (float(si) + 0.5) / 12.0
			var sz: float = 2.15 - run * tt
			var sy: float = rise * tt + 0.20
			_fbox(furn, "frame", ex, sy, sz, 1.36, 0.06, 0.24)
		# glass balustrades both sides + handrail
		for sgn in [-1.0, 1.0]:
			var bx: float = ex + sgn * 0.78
			_fbox(furn, "frame", bx, ec.y + 0.62, ec.z, 0.07, 0.10, elen, false, eb)
			_fbox(furn, "dark", bx, ec.y + 0.32, ec.z, 0.04, 0.55, elen, false, eb)
		# landing plates
		_fbox(furn, "metal", ex, rise + 0.02, -1.55, 1.6, 0.10, 0.8)
		_add_col(Vector3(ex, 1.75, 0.35), Vector3(1.75, 3.2, 3.4))
	# --- food court / cafe tables (front-left) ---
	var table_pos: Array = [Vector3(-10.6, 0, 2.45), Vector3(-8.0, 0, 2.65), Vector3(-10.4, 0, 0.25), Vector3(-5.4, 0, 0.3)]
	for tp in table_pos:
		var tpos: Vector3 = tp
		_fbox(furn, "wood_light", tpos.x, 0.74, tpos.z, 1.05, 0.06, 1.05)
		_fbox(furn, "dark", tpos.x, 0.37, tpos.z, 0.12, 0.74, 0.12)
		_add_col(Vector3(tpos.x, 0.4, tpos.z), Vector3(1.05, 0.8, 1.05))
		for sgn in [-1.0, 1.0]:
			_fbox(furn, "red" if int(absf(tpos.x) * 10.0) % 2 == 0 else "blue", tpos.x + sgn * 0.78, 0.45, tpos.z, 0.44, 0.45, 0.44)
			_fbox(furn, "dark", tpos.x + sgn * 0.78, 0.22, tpos.z, 0.06, 0.44, 0.06)
			_fbox(furn, "red" if int(absf(tpos.x) * 10.0) % 2 == 0 else "blue", tpos.x, 0.45, tpos.z + sgn * 0.78, 0.44, 0.45, 0.44)
			_fbox(furn, "dark", tpos.x, 0.22, tpos.z + sgn * 0.78, 0.06, 0.44, 0.06)
	# cafe counter along the left wall + menu board
	_fbox(furn, "wood", -11.35, 0.53, -1.1, 0.92, 1.06, 4.6, true)
	_fbox(furn, "white", -11.35, 1.09, -1.1, 1.06, 0.07, 4.76)
	_fbox(furn, "metal", -11.3, 1.4, -2.4, 0.55, 0.55, 0.7)
	_fbox(furn, "dark", -11.3, 1.3, -0.6, 0.4, 0.4, 0.5)
	_fbox(furn, "menu_board", -12.6, 2.85, -1.1, 0.10, 1.15, 4.4)
	_fbox(furn, "dark", -12.6, 2.85, -1.1, 0.06, 1.27, 4.56)
	# --- clothing racks + showcase (front-right) ---
	for ri in 2:
		var rz: float = 0.5 + float(ri) * 1.55
		var rx: float = 10.4
		_fbox(furn, "metal", rx, 1.55, rz, 0.05, 0.05, 2.3)
		_fbox(furn, "metal", rx - 1.05, 0.78, rz, 0.05, 1.55, 0.05)
		_fbox(furn, "metal", rx + 1.05, 0.78, rz, 0.05, 1.55, 0.05)
		for ci in 6:
			var cz2: float = rz - 0.9 + float(ci) * 0.36
			var ck: String = ["art1", "art2", "art3", "art4", "blue", "red"][ci % 6]
			_fbox(furn, ck, rx, 1.06, cz2, 0.34, 0.92, 0.14)
		_add_col(Vector3(rx, 0.8, rz), Vector3(0.7, 1.6, 2.3))
	# mannequin stands next to the racks
	for mi in 2:
		var mx2: float = 8.4 - float(mi) * 0.0
		var mz2: float = 0.9 + float(mi) * 1.4
		_fbox(furn, "dark", 9.0, 0.03, mz2, 0.55, 0.06, 0.55)
		_fbox(furn, "metal", 9.0, 0.55, mz2, 0.07, 1.0, 0.07)
		_fbox(furn, "white", 9.0, 1.34, mz2, 0.42, 0.62, 0.26)
		_fbox(furn, "white", 9.0, 1.78, mz2, 0.2, 0.26, 0.2)
	# --- info kiosk (left of the door) ---
	_fbox(furn, "dark", -3.1, 0.78, 1.5, 0.72, 1.56, 0.42, true)
	_fbox(furn, "screen", -3.1, 1.15, 1.72, 0.56, 0.72, 0.04)
	_fbox(furn, "lamp_warm", -3.1, 1.62, 1.5, 0.8, 0.08, 0.5)
	# --- planters flanking the entrance (inside) ---
	for px in [-2.5, 2.5]:
		_fbox(furn, "dark", px, 0.32, 3.4, 0.6, 0.64, 0.6)
		_fbox(furn, "green", px, 1.05, 3.4, 0.82, 0.95, 0.82)
	# --- warm ceiling light strips + under-mezzanine downlights ---
	for lz in [-2.6, 0.4, 2.8]:
		_fbox(furn, "lamp_warm", 0.0, H - 0.03, lz, W - 3.0, 0.06, 0.42)
	for lx in [-8.0, 0.0, 8.0]:
		_fbox(furn, "lamp_warm", lx, 3.66, -2.2, 1.6, 0.05, 0.36)
	# --- hanging mall sign inside the atrium above the mezzanine edge ---
	_sign("in_mall", Vector3(0.0, 5.95, -0.55), Vector2(5.4, 1.08))
	for sx in [-2.2, 2.2]:
		_fbox(furn, "dark", sx, 6.55, -0.55, 0.04, 0.9, 0.04)
	# lights (warm atrium)
	_add_light(Vector3(-7.0, 6.4, 0.2), Color(1.0, 0.86, 0.66), 1.35, 15.0)
	_add_light(Vector3(6.2, 6.4, 0.2), Color(1.0, 0.86, 0.66), 1.35, 15.0)
	_add_light(Vector3(0.0, 3.2, -2.4), Color(1.0, 0.88, 0.70), 1.1, 10.0)
	_finish(r, door_x, door_w, door_h, Color(0.95, 0.60, 0.26))


# ---------------------------------------------------------------------------
# 3) MUSEUM — HELLO 뮤지엄 전시홀 (front annex: x 60..80, z -99.43..-91.43)
# ---------------------------------------------------------------------------

func _build_museum() -> void:
	var W := 20.0
	var D := 8.0
	var H := 5.2
	var cx := 70.0
	var cz := -99.4265 + D * 0.5     # -95.4265
	var r := _begin("museum", "HELLO 뮤지엄 전시홀", cx, cz, 0.0, W, D, H)
	var shell: Dictionary = r["shell"]
	var furn: Dictionary = r["furn"]
	var glass: Dictionary = r["glass"]
	var door_x := 0.0
	var door_w := 3.0
	var door_h := 2.8
	var dl: float = door_x - door_w * 0.5
	var dr: float = door_x + door_w * 0.5
	_box(shell, "floor_stone", Vector3(0, -FT * 0.5, 0), Vector3(W + 0.4, FT, D + 0.4))
	_box(shell, "ceiling", Vector3(0, H + CT * 0.5, 0), Vector3(W + 0.5, CT, D + 0.5))
	_box(shell, "roof", Vector3(0, H + CT + 0.04, 0), Vector3(W + 0.7, 0.08, D + 0.7))
	var holes: Array = [
		[-W * 0.5 + 0.16, dl - 0.10, 0.24, H - 0.40],
		[dr + 0.10, W * 0.5 - 0.16, 0.24, H - 0.40],
		[dl + 0.06, dr - 0.06, door_h + 0.14, H - 0.40],
	]
	_wall(shell, glass, W, D, H, "wall", "front", holes, [dl, dr, 0.0, door_h])
	_wall(shell, glass, W, D, H, "wall_grey", "back", [], [])
	_wall(shell, glass, W, D, H, "wall", "left", [], [])
	_wall(shell, glass, W, D, H, "wall", "right", [], [])
	_door_frame(shell, W, D, door_x, door_w, door_h)
	# stone base plinths along the walls
	_box(shell, "wall_grey", Vector3(0, 0.2, -D * 0.5 + 0.04), Vector3(W - 0.4, 0.4, 0.07))
	_room_colliders(W, D, H, door_x, door_w, door_h)

	# --- central exhibit: pedestal + dinosaur skeleton sculpture ---
	_fbox(furn, "wall_grey", 0.0, 0.36, -0.5, 3.4, 0.72, 3.4, true)
	_fbox(furn, "white", 0.0, 0.76, -0.5, 2.9, 0.08, 2.9)
	var dy0: float = 0.80
	# body / spine
	_fbox(furn, "dino", 0.0, dy0 + 1.35, -0.5, 0.52, 0.56, 2.1)
	# neck & head (front = +Z toward the glass door so it is visible from the street)
	_fbox(furn, "dino", 0.0, dy0 + 1.95, 0.75, 0.32, 1.2, 0.32)
	_fbox(furn, "dino", 0.0, dy0 + 2.6, 0.95, 0.36, 0.34, 0.7)
	# tail
	_fbox(furn, "dino", 0.0, dy0 + 1.3, -1.85, 0.34, 0.32, 1.2)
	_fbox(furn, "dino", 0.0, dy0 + 1.05, -2.55, 0.2, 0.2, 0.8)
	# 4 legs + ribs
	for lz in [-1.1, 0.15]:
		for lx in [-0.42, 0.42]:
			_fbox(furn, "dino", lx, dy0 + 0.55, lz, 0.2, 1.1, 0.22)
	for ri in 4:
		_fbox(furn, "dino", 0.0, dy0 + 1.95, -1.05 + float(ri) * 0.34, 0.9, 0.08, 0.12)
	# --- rope stanchions around the central pedestal ---
	var sx0 := 2.35
	var sz0 := 2.35
	var scx := 0.0
	var scz := -0.5
	var posts: Array = [Vector3(scx - sx0, 0, scz - sz0), Vector3(scx + sx0, 0, scz - sz0), Vector3(scx + sx0, 0, scz + sz0), Vector3(scx - sx0, 0, scz + sz0)]
	for pp in posts:
		_fbox(furn, "metal", pp.x, 0.47, pp.z, 0.07, 0.94, 0.07)
		_fbox(furn, "metal", pp.x, 0.03, pp.z, 0.28, 0.06, 0.28)
		_fbox(furn, "metal", pp.x, 0.98, pp.z, 0.14, 0.14, 0.14)
	for i in 4:
		var a: Vector3 = posts[i]
		var b: Vector3 = posts[(i + 1) % 4]
		var mid: Vector3 = (a + b) * 0.5
		var dvec: Vector3 = b - a
		var len: float = dvec.length()
		var ang: float = atan2(dvec.x, dvec.z)
		_fbox(furn, "rope", mid.x, 0.86, mid.z, 0.05, 0.05, len - 0.1, false, Basis(Vector3.UP, ang))
		# sagging mid rope (lower dip)
		_fbox(furn, "rope", mid.x, 0.74, mid.z, 0.05, 0.05, len * 0.6, false, Basis(Vector3.UP, ang))
	# --- two side pedestals: modern art cube stack / tall vase ---
	_fbox(furn, "white", -6.3, 0.55, -2.7, 1.25, 1.1, 1.25, true)
	_fbox(furn, "art1", -6.3, 1.42, -2.7, 0.62, 0.62, 0.62)
	_fbox(furn, "art2", -6.15, 1.98, -2.6, 0.44, 0.44, 0.44, false, Basis(Vector3.UP, 0.35))
	_fbox(furn, "art3", -6.42, 2.38, -2.78, 0.3, 0.3, 0.3, false, Basis(Vector3.UP, 0.7))
	_fbox(furn, "white", 6.3, 0.55, -2.7, 1.25, 1.1, 1.25, true)
	_fbox(furn, "art2", 6.3, 1.42, -2.7, 0.46, 0.64, 0.46)
	_fbox(furn, "art3", 6.3, 1.9, -2.7, 0.32, 0.32, 0.32)
	_fbox(furn, "art4", 6.3, 2.2, -2.7, 0.26, 0.28, 0.26)
	# --- framed art on the back wall + description panels + side-wall frames ---
	var arts_zz: Array = ["art1", "art2", "art3", "art4"]
	var art_xs: Array = [-7.0, -2.4, 2.4, 7.0]
	for i in art_xs.size():
		var ax: float = float(art_xs[i])
		if absf(ax - 0.0) < 4.0 and i == 3:
			continue
		_fbox(furn, "frame", ax, 3.25, -D * 0.5 + 0.10, 1.9, 1.45, 0.10)
		_fbox(furn, String(arts_zz[i % 4]), ax, 3.25, -D * 0.5 + 0.16, 1.66, 1.21, 0.05)
		_fbox(furn, "dark", ax, 1.65, -D * 0.5 + 0.08, 0.86, 0.56, 0.05)
		for li in 3:
			_fbox(furn, "white", ax, 1.80 - float(li) * 0.14, -D * 0.5 + 0.11, 0.62 - float(li) * 0.12, 0.04, 0.03)
	# side wall frames (left / right)
	for sgn in [-1.0, 1.0]:
		var wx: float = sgn * (W * 0.5 - 0.08)
		for fi in 2:
			var wz: float = -2.4 + float(fi) * 3.0
			_fbox(furn, "frame", wx, 3.1, wz, 0.10, 1.4, 1.8)
			_fbox(furn, String(arts_zz[(fi + (0 if sgn < 0 else 2)) % 4]), wx - sgn * 0.06, 3.1, wz, 0.05, 1.16, 1.56)
		_fbox(furn, "dark", wx - sgn * 0.05, 1.55, 0.6, 0.05, 0.5, 0.8)
	# --- benches ---
	for bx in [-6.4, 6.4]:
		_fbox(furn, "wood", bx, 0.42, 2.85, 2.1, 0.08, 0.55, true)
		_fbox(furn, "wood", bx, 0.68, 3.10, 2.1, 0.48, 0.08)
		_fbox(furn, "dark", bx - 0.9, 0.2, 2.85, 0.1, 0.4, 0.5)
		_fbox(furn, "dark", bx + 0.9, 0.2, 2.85, 0.1, 0.4, 0.5)
	# --- info desk (front-right) ---
	_fbox(furn, "wood_light", 7.6, 0.5, 3.15, 1.9, 1.0, 0.55, true)
	_fbox(furn, "white", 7.6, 1.03, 3.15, 2.04, 0.06, 0.66)
	_fbox(furn, "dark", 7.4, 1.32, 3.08, 0.46, 0.36, 0.05)
	_fbox(furn, "screen", 7.4, 1.32, 3.04, 0.4, 0.3, 0.04)
	# --- ceiling spotlights (dark cans + warm bulbs) on a track ---
	_fbox(furn, "dark", 0.0, H - 0.10, -0.5, W - 4.0, 0.06, 0.10)
	for i in 7:
		var spx: float = -7.5 + float(i) * 2.5
		var spz: float = -0.5 if i % 2 == 0 else 0.9
		_fbox(furn, "dark", spx, H - 0.22, spz, 0.24, 0.26, 0.24)
		_fbox(furn, "lamp_warm", spx, H - 0.37, spz, 0.15, 0.06, 0.15)
	# v1.0.1 (real-device 5639 s20) — the sign used to hang at x=0 y=4.35 where the T-rex head/neck (top 3.57 at
	# z=0.95) projects onto the back wall up to the ceiling when seen from the entrance. Moved to the upper-right
	# of the back wall, above the art frames (top 3.975), pushed flush to the wall: clear of the exhibit silhouette.
	_sign("in_museum", Vector3(5.15, 4.46, -D * 0.5 + 0.15), Vector2(3.4, 0.68))
	_add_light(Vector3(-4.5, 4.4, 0.6), Color(1.0, 0.94, 0.84), 1.25, 13.0)
	_add_light(Vector3(4.5, 4.4, 0.6), Color(1.0, 0.94, 0.84), 1.25, 13.0)
	_finish(r, door_x, door_w, door_h, Color(0.72, 0.58, 0.86))


# ---------------------------------------------------------------------------
# 4) APARTMENT 101동 로비 (front annex of apt101: x 330..342, z -246.41..-241.6)
# ---------------------------------------------------------------------------

func _build_apt_lobby() -> void:
	var W := 12.0
	var D := 4.8
	var H := 3.4
	var cx := 336.0
	var cz := -246.406 + D * 0.5      # -244.006
	var r := _begin("apt_lobby", "101동 로비", cx, cz, 0.0, W, D, H)
	var shell: Dictionary = r["shell"]
	var furn: Dictionary = r["furn"]
	var glass: Dictionary = r["glass"]
	var door_x := 0.0
	var door_w := 2.4
	var door_h := 2.5
	var dl: float = door_x - door_w * 0.5
	var dr: float = door_x + door_w * 0.5
	_box(shell, "floor_tile", Vector3(0, -FT * 0.5, 0), Vector3(W + 0.4, FT, D + 0.4))
	_box(shell, "ceiling", Vector3(0, H + CT * 0.5, 0), Vector3(W + 0.5, CT, D + 0.5))
	_box(shell, "roof", Vector3(0, H + CT + 0.04, 0), Vector3(W + 0.7, 0.08, D + 0.7))
	var holes: Array = [
		[-W * 0.5 + 0.16, dl - 0.10, 0.24, H - 0.36],
		[dr + 0.10, W * 0.5 - 0.16, 0.24, H - 0.36],
		[dl + 0.06, dr - 0.06, door_h + 0.12, H - 0.36],
	]
	_wall(shell, glass, W, D, H, "wall", "front", holes, [dl, dr, 0.0, door_h])
	_wall(shell, glass, W, D, H, "wall_grey", "back", [], [])
	_wall(shell, glass, W, D, H, "wall", "left", [], [])
	_wall(shell, glass, W, D, H, "wall", "right", [], [])
	_door_frame(shell, W, D, door_x, door_w, door_h)
	_room_colliders(W, D, H, door_x, door_w, door_h)

	# --- two elevator doors on the back wall ---
	for ex in [-2.6, 2.6]:
		_fbox(furn, "frame", ex, 1.16, -D * 0.5 + 0.08, 1.56, 2.32, 0.10)
		_fbox(furn, "metal", ex - 0.30, 1.1, -D * 0.5 + 0.15, 0.56, 2.08, 0.06)
		_fbox(furn, "metal", ex + 0.30, 1.1, -D * 0.5 + 0.15, 0.56, 2.08, 0.06)
		_fbox(furn, "dark", ex, 1.1, -D * 0.5 + 0.18, 0.03, 2.08, 0.03)
		# floor indicator + call button
		_fbox(furn, "dark", ex, 2.42, -D * 0.5 + 0.12, 0.62, 0.2, 0.05)
		_fbox(furn, "lamp_cool", ex, 2.42, -D * 0.5 + 0.16, 0.3, 0.1, 0.03)
		_fbox(furn, "dark", ex + 0.95, 1.25, -D * 0.5 + 0.10, 0.18, 0.32, 0.05)
		_fbox(furn, "lamp_warm", ex + 0.95, 1.32, -D * 0.5 + 0.14, 0.08, 0.08, 0.03)
	# --- directory board between the elevators ---
	_fbox(furn, "frame", 0.0, 1.62, -D * 0.5 + 0.08, 1.5, 1.15, 0.07)
	_fbox(furn, "white", 0.0, 1.62, -D * 0.5 + 0.12, 1.34, 1.0, 0.03)
	for li in 4:
		_fbox(furn, "dark", -0.06, 1.9 - float(li) * 0.2, -D * 0.5 + 0.145, 0.9 - float(li % 2) * 0.3, 0.05, 0.02)
	# --- mailboxes on the left wall ---
	for rowi in 3:
		for coli in 3:
			_fbox(furn, "metal", -W * 0.5 + 0.10, 1.15 + float(rowi) * 0.36, -1.4 + float(coli) * 0.44, 0.08, 0.32, 0.4)
			_fbox(furn, "dark", -W * 0.5 + 0.15, 1.15 + float(rowi) * 0.36, -1.4 + float(coli) * 0.44, 0.03, 0.05, 0.16)
	# --- intercom panel right of the door (right wall near entrance) ---
	_fbox(furn, "dark", W * 0.5 - 0.10, 1.35, 1.5, 0.07, 0.48, 0.34)
	_fbox(furn, "screen", W * 0.5 - 0.14, 1.4, 1.5, 0.03, 0.22, 0.22)
	_fbox(furn, "lamp_cool", W * 0.5 - 0.14, 1.24, 1.42, 0.03, 0.05, 0.05)
	# --- bench along the right wall + potted plant ---
	_fbox(furn, "wood", 4.8, 0.42, -1.6, 0.56, 0.08, 1.9, true)
	_fbox(furn, "wood", 5.1, 0.68, -1.6, 0.08, 0.48, 1.9)
	_fbox(furn, "dark", 4.8, 0.2, -2.35, 0.5, 0.4, 0.1)
	_fbox(furn, "dark", 4.8, 0.2, -0.85, 0.5, 0.4, 0.1)
	_fbox(furn, "dark", -5.2, 0.26, 1.9, 0.5, 0.52, 0.5)
	_fbox(furn, "green", -5.2, 0.9, 1.9, 0.72, 0.82, 0.72)
	# --- ceiling lights ---
	for lx in [-3.6, 0.0, 3.6]:
		_fbox(furn, "lamp_warm", lx, H - 0.025, 0.0, 1.5, 0.05, 0.5)
	# --- standing lobby sign outside the entrance (right of the door) ---
	_sign("in_apt", Vector3(2.9, 1.42, D * 0.5 + TH + 0.55), Vector2(2.2, 0.52))
	_add_light(Vector3(-2.8, H - 0.3, 0.3), Color(1.0, 0.90, 0.72), 1.2, 9.0)
	_add_light(Vector3(2.8, H - 0.3, 0.3), Color(1.0, 0.90, 0.72), 1.2, 9.0)
	_finish(r, door_x, door_w, door_h, Color(0.52, 0.82, 0.48))


# ---------------------------------------------------------------------------
# 5) MODEL HOUSE — 101동 모델하우스 84㎡ (x 370.5..381.5, z -198..-182, yaw 270)
# ---------------------------------------------------------------------------

func _build_model_house() -> void:
	var W := 16.0
	var D := 11.0
	var H := 3.8
	var cx := 376.0
	var cz := -190.0
	var r := _begin("model_house", "101동 모델하우스 84㎡", cx, cz, 270.0, W, D, H)
	var shell: Dictionary = r["shell"]
	var furn: Dictionary = r["furn"]
	var glass: Dictionary = r["glass"]
	# local +Z = world -X (front / entrance side facing the drive & park); local +X = world +Z (balcony end)
	var door_x := -3.0
	var door_w := 1.5
	var door_h := 2.3
	var dl: float = door_x - door_w * 0.5
	var dr: float = door_x + door_w * 0.5
	_box(shell, "floor_wood", Vector3(0, -FT * 0.5, 0), Vector3(W + 0.4, FT, D + 0.4))
	_box(shell, "ceiling", Vector3(0, H + CT * 0.5, 0), Vector3(W + 0.5, CT, D + 0.5))
	_box(shell, "roof", Vector3(0, H + CT + 0.04, 0), Vector3(W + 0.7, 0.08, D + 0.7))
	# front (west): bedroom window + door + big living window
	var front_holes: Array = [
		[-7.25, -4.35, 0.85, 2.5],
		[-0.85, 7.3, 0.35, 3.15],
	]
	_wall(shell, glass, W, D, H, "wall", "front", front_holes, [dl, dr, 0.0, door_h])
	# back (east): living side window
	var back_holes: Array = [
		[0.6, 6.6, 0.85, 2.6],
	]
	_wall(shell, glass, W, D, H, "wall", "back", back_holes, [])
	# north gable (local -X): bedroom side window
	var left_holes: Array = [
		[-1.9, 1.9, 0.9, 2.5],
	]
	_wall(shell, glass, W, D, H, "wall", "left", left_holes, [])
	# south gable (local +X = world +Z): full-height balcony picture window 9.2 m wide
	var right_holes: Array = [
		[-4.7, 4.7, 0.16, 3.15],
	]
	_wall(shell, glass, W, D, H, "wall", "right", right_holes, [])
	# door frame (single entry door - residential)
	var zf: float = D * 0.5 + TH * 0.5
	_box(shell, "wood", Vector3(dl - 0.05, door_h * 0.5, zf), Vector3(0.10, door_h + 0.1, TH + 0.10))
	_box(shell, "wood", Vector3(dr + 0.05, door_h * 0.5, zf), Vector3(0.10, door_h + 0.1, TH + 0.10))
	_box(shell, "wood", Vector3(door_x, door_h + 0.05, zf), Vector3(door_w + 0.2, 0.12, TH + 0.10))
	# entry door leaf (dark wood, closed look beside the opening: swung inward against the wall)
	_fbox(furn, "wood", dr + 0.42, 1.12, 5.05, 0.86, 2.2, 0.07)
	_fbox(furn, "metal", dr + 0.72, 1.05, 4.99, 0.06, 0.2, 0.05)
	_room_colliders(W, D, H, door_x, door_w, door_h)

	# --- interior partition wall (bedroom | living): x = -1.2 with a 2.0 m doorway at z 1.2..3.2 ---
	_fbox(furn, "wall", -1.2, H * 0.5, -2.1, 0.18, H, 6.6, true)
	_fbox(furn, "wall", -1.2, H * 0.5, 4.3, 0.18, H, 2.2, true)
	_fbox(furn, "wall", -1.2, 3.0, 2.2, 0.18, 1.0, 2.0, false)
	_add_col(Vector3(-1.2, 3.0, 2.2), Vector3(0.18, 1.0, 2.0))
	_fbox(furn, "wood", -1.2, 0.0, 2.2, 0.22, 0.02, 2.0)
	_fbox(furn, "wood", -1.2, 2.5, 2.2, 0.22, 0.06, 2.0)

	# --- balcony ledge outside the big window (local +X side) + glass railing ---
	_box(shell, "floor_stone", Vector3(W * 0.5 + 0.70, -0.10, 0.0), Vector3(1.4, 0.20, 9.6))
	_add_col(Vector3(W * 0.5 + 0.70, -0.10, 0.0), Vector3(1.4, 0.20, 9.6))
	var bx: float = W * 0.5 + 1.38
	_quad(glass, "glass", Vector3(bx, 0.0, -4.8), Vector3(bx, 0.0, 4.8), Vector3(bx, 1.1, 4.8), Vector3(bx, 1.1, -4.8), Vector3(1, 0, 0))
	_glass_area += 1.1 * 9.6
	_quad(glass, "glass", Vector3(W * 0.5 + 0.02, 0.0, -4.8), Vector3(bx, 0.0, -4.8), Vector3(bx, 1.1, -4.8), Vector3(W * 0.5 + 0.02, 1.1, -4.8), Vector3(0, 0, -1))
	_quad(glass, "glass", Vector3(bx, 0.0, 4.8), Vector3(W * 0.5 + 0.02, 0.0, 4.8), Vector3(W * 0.5 + 0.02, 1.1, 4.8), Vector3(bx, 1.1, 4.8), Vector3(0, 0, 1))
	_glass_area += 1.1 * 1.4 * 2.0
	_fbox(furn, "frame", bx, 1.12, 0.0, 0.08, 0.07, 9.7)
	_fbox(furn, "frame", W * 0.5 + 0.70, 1.12, -4.82, 1.44, 0.07, 0.07)
	_fbox(furn, "frame", W * 0.5 + 0.70, 1.12, 4.82, 1.44, 0.07, 0.07)
	for pz in [-4.8, -2.4, 0.0, 2.4, 4.8]:
		_fbox(furn, "frame", bx, 0.55, pz, 0.07, 1.1, 0.07)
	_add_col(Vector3(W * 0.5 + 1.38, 0.55, 0.0), Vector3(0.12, 1.1, 9.7))
	_add_col(Vector3(W * 0.5 + 0.70, 0.55, -4.82), Vector3(1.44, 1.1, 0.1))
	_add_col(Vector3(W * 0.5 + 0.70, 0.55, 4.82), Vector3(1.44, 1.1, 0.1))

	# ===== LIVING / DINING / KITCHEN (local x -1.1 .. 8) =====
	# sofa against the back wall, facing +Z (into the room)
	_fbox(furn, "sofa", 5.1, 0.36, -4.80, 2.8, 0.42, 0.95, false)
	_fbox(furn, "sofa", 5.1, 0.80, -5.20, 2.8, 0.74, 0.26, false)
	_fbox(furn, "sofa", 3.62, 0.55, -4.80, 0.24, 0.62, 0.95, false)
	_fbox(furn, "sofa", 6.58, 0.55, -4.80, 0.24, 0.62, 0.95, false)
	for cx2 in [4.35, 5.85]:
		_fbox(furn, "beige", cx2, 0.66, -4.86, 0.62, 0.18, 0.62, false)
	_add_col(Vector3(5.1, 0.45, -4.90), Vector3(3.1, 0.9, 1.1))
	# rug + coffee table
	_fbox(furn, "rug", 4.9, 0.015, -2.45, 4.4, 0.03, 3.0)
	_fbox(furn, "wood_light", 4.9, 0.42, -2.55, 1.5, 0.07, 0.8)
	_fbox(furn, "wood", 4.9, 0.21, -2.55, 0.9, 0.42, 0.12)
	_add_col(Vector3(4.9, 0.25, -2.55), Vector3(1.5, 0.5, 0.8))
	# TV console + wall TV on the partition wall (living side, facing +X)
	_fbox(furn, "wood", -0.86, 0.26, -3.1, 0.42, 0.52, 2.7, true)
	_fbox(furn, "tv", -0.70, 1.52, -3.1, 0.07, 0.95, 1.75)
	_fbox(furn, "dark", -0.74, 1.52, -3.1, 0.05, 1.06, 1.86)
	_fbox(furn, "dark", -0.86, 0.58, -3.1, 0.30, 0.07, 1.5)
	# kitchen island + 3 stools (single wall block: fridge + tall cabinet + counter along the partition)
	_fbox(furn, "metal", -0.78, 0.98, -0.65, 0.66, 1.96, 0.72, true)
	_fbox(furn, "white", -0.78, 1.15, 0.18, 0.64, 2.30, 0.82, true)
	_fbox(furn, "wood_light", -0.78, 2.28, 0.18, 0.68, 0.05, 0.86)
	_fbox(furn, "dark", -0.44, 1.1, 0.0, 0.03, 0.4, 0.6)
	_fbox(furn, "white", 1.9, 0.47, 3.1, 2.9, 0.94, 1.15, true)
	_fbox(furn, "wood_light", 1.9, 0.975, 3.1, 3.06, 0.08, 1.30)
	_fbox(furn, "metal", 1.2, 1.02, 3.1, 0.52, 0.03, 0.4)
	_fbox(furn, "dark", 2.55, 1.02, 3.1, 0.62, 0.03, 0.42)
	_fbox(furn, "metal", 1.2, 1.18, 2.85, 0.05, 0.30, 0.05)
	_fbox(furn, "metal", 1.36, 1.16, 2.85, 0.22, 0.04, 0.04)
	for si in 3:
		var stx: float = 1.05 + float(si) * 0.85
		_fbox(furn, "wood_light", stx, 0.66, 4.02, 0.42, 0.07, 0.42)
		_fbox(furn, "dark", stx, 0.33, 4.02, 0.08, 0.66, 0.08)
		_fbox(furn, "dark", stx, 0.02, 4.02, 0.36, 0.04, 0.36)
	# dining table (4 chairs) near the balcony window
	_fbox(furn, "wood", 6.25, 0.72, 1.55, 1.45, 0.07, 1.45)
	_fbox(furn, "dark", 6.25, 0.36, 1.55, 0.14, 0.72, 0.14)
	_fbox(furn, "dark", 6.25, 0.02, 1.55, 0.7, 0.05, 0.7)
	_add_col(Vector3(6.25, 0.4, 1.55), Vector3(1.45, 0.8, 1.45))
	for cd in [[5.25, 1.55, 0.0], [7.25, 1.55, 0.0], [6.25, 0.55, 0.0], [6.25, 2.55, 0.0]]:
		var cdx: float = cd[0]
		var cdz: float = cd[1]
		_fbox(furn, "beige", cdx, 0.46, cdz, 0.44, 0.06, 0.44)
		_fbox(furn, "wood", cdx, 0.23, cdz, 0.38, 0.46, 0.07 if absf(cdz - 1.55) > 0.01 else 0.38)
		if absf(cdz - 1.55) < 0.01:
			_fbox(furn, "wood", cdx + (0.2 if cdx < 6.25 else -0.2), 0.72, cdz, 0.07, 0.56, 0.42)
		else:
			_fbox(furn, "wood", cdx, 0.72, cdz + (0.2 if cdz > 1.55 else -0.2), 0.42, 0.56, 0.07)
	# plant + floor lamp living
	_fbox(furn, "dark", 7.35, 0.24, -5.0, 0.46, 0.48, 0.46)
	_fbox(furn, "green", 7.35, 0.86, -5.0, 0.66, 0.78, 0.66)
	_fbox(furn, "dark", 7.45, 0.02, 3.9, 0.34, 0.04, 0.34)
	_fbox(furn, "metal", 7.45, 0.85, 3.9, 0.05, 1.7, 0.05)
	_fbox(furn, "lamp_warm", 7.45, 1.74, 3.9, 0.34, 0.28, 0.34)
	# ceiling recessed lights - living
	for lx in [0.6, 2.8, 5.2, 7.0]:
		for lz in [-3.4, -0.4, 2.0]:
			if lx > 1.2 or lz < 0.0:
				_fbox(furn, "lamp_warm", lx, H - 0.02, lz, 0.55, 0.04, 0.55)

	# ===== BEDROOM (local x -8 .. -1.3) =====
	# bed: head against the north wall (x = -8)
	_fbox(furn, "wood", -6.35, 0.17, -2.0, 2.15, 0.34, 1.78, true)
	_fbox(furn, "white", -6.35, 0.48, -2.0, 2.0, 0.28, 1.66)
	_fbox(furn, "bedding", -5.72, 0.65, -2.0, 1.1, 0.12, 1.70)
	_fbox(furn, "white", -7.42, 0.68, -2.44, 0.46, 0.16, 0.58)
	_fbox(furn, "white", -7.42, 0.68, -1.56, 0.46, 0.16, 0.58)
	_fbox(furn, "wood", -7.92, 0.62, -2.0, 0.12, 1.24, 1.94)
	# nightstands + warm bedside lamps
	for nz in [-3.2, -0.8]:
		_fbox(furn, "wood_light", -7.55, 0.25, nz, 0.5, 0.5, 0.5, true)
		_fbox(furn, "lamp_warm", -7.55, 0.62, nz, 0.2, 0.22, 0.2)
	# wardrobe on the back wall
	_fbox(furn, "white", -4.55, 1.14, -5.14, 2.5, 2.28, 0.6, true)
	_fbox(furn, "wood", -4.55, 1.14, -4.82, 2.42, 2.16, 0.05)
	_fbox(furn, "metal", -4.55, 1.14, -4.78, 0.04, 1.0, 0.04)
	_fbox(furn, "metal", -5.1, 1.14, -4.78, 0.03, 0.7, 0.04)
	_fbox(furn, "metal", -4.0, 1.14, -4.78, 0.03, 0.7, 0.04)
	# dresser + mirror on the partition wall (bedroom side)
	_fbox(furn, "wood", -1.52, 0.42, -3.6, 0.42, 0.84, 1.5, true)
	_fbox(furn, "metal", -1.74, 1.55, -3.6, 0.05, 1.0, 1.0)
	_fbox(furn, "screen", -1.76, 1.55, -3.6, 0.02, 0.9, 0.9)
	# armchair + small rug in bedroom
	_fbox(furn, "beige", -3.1, 0.38, 3.2, 0.84, 0.42, 0.84)
	_fbox(furn, "beige", -3.1, 0.72, 3.66, 0.84, 0.64, 0.2)
	_fbox(furn, "rug", -4.8, 0.015, 1.6, 3.4, 0.03, 2.8)
	# bedroom ceiling lights
	for lx in [-5.6, -3.4]:
		for lz in [-3.4, 0.0, 2.8]:
			_fbox(furn, "lamp_warm", lx, H - 0.02, lz, 0.5, 0.04, 0.5)
	# xiaomi?-no: bespoke hallway shoe cabinet + mirror (foyer)
	_fbox(furn, "wood_light", -0.55, 0.48, 4.9, 1.0, 0.96, 0.38, true)
	_fbox(furn, "metal", -0.55, 1.5, 5.42, 0.62, 0.9, 0.04)
	# interior sign inside (above the TV wall) - faces +X? use partition: banner on partition living side facing +X
	_sign("in_model", Vector3(-1.08, 2.62, 0.9), Vector2(3.0, 0.6), 90.0, false)
	# lights
	_add_light(Vector3(3.4, H - 0.5, -1.2), Color(1.0, 0.88, 0.70), 1.30, 13.0)
	_add_light(Vector3(1.8, H - 0.5, 2.8), Color(1.0, 0.88, 0.70), 1.10, 10.0)
	_add_light(Vector3(-4.8, H - 0.5, 0.2), Color(1.0, 0.86, 0.68), 1.20, 10.5)
	# standing model-house sign outside the entrance (left of the door, facing the drive -X world)
	_sign("in_model", Vector3(door_x - 1.9, 1.45, D * 0.5 + TH + 0.9), Vector2(2.8, 0.56), 0.0, true)
	_finish(r, door_x, door_w, door_h, Color(0.86, 0.72, 0.42))


# ---------------------------------------------------------------------------
# interior mapping facade windows (apartment towers + tall outer buildings + downtown icons)
# ---------------------------------------------------------------------------

func _panel_from_face(cx: float, cz: float, base_y: float, face_n: Vector2, face_w: float, face_h: float, off_dist: float, seed: float, lit: float, tag: String, extra: Dictionary = {}) -> Dictionary:
	var n3 := Vector3(face_n.x, 0.0, face_n.y)
	var ang: float = atan2(n3.x, n3.z)
	var pos := Vector3(cx, base_y + face_h * 0.5, cz) + n3 * off_dist
	var cols: float = clampf(round(face_w / 3.3), 2.0, 18.0)
	var rows: float = clampf(round(face_h / 3.1), 2.0, 24.0)
	var rec := {"pos": pos, "ang": ang, "w": face_w, "h": face_h, "seed": seed, "lit": lit, "cols": cols, "rows": rows, "tag": tag}
	for ek in extra.keys():
		rec[ek] = extra[ek]
	return rec


# v1.0.1 — fit a facade panel against the REAL height-sliced model geometry (world._window_profile).
# Returns {} when the face is not a flat vertical wall over the whole panel height band (canopy,
# podium setback, taper, stepped balconies: surface variation > FLUSH_MAX_VAR) or too narrow — such
# buildings get NO interior-mapping panel at all (real-device 5636 / 5638 s28·s40 / 5639 s12·s49:
# quads floating 2-4 m in front of the cinema / hotel / outer buildings). Otherwise returns the
# outward-most plane, the measured variation and the common flat width so the quad is placed
# FACE_GAP (0.06 m) in front of the actual wall mesh.
const FACE_GAP := 0.06
const FLUSH_MAX_VAR := 0.25


func _fit_face(file: String, lf: Vector2, y0n: float, y1n: float, h_m: float) -> Dictionary:
	var prof: Dictionary = w._window_profile(file)
	if prof.is_empty():
		return {}
	var minx: PackedFloat32Array = prof["minx"]
	var maxx: PackedFloat32Array = prof["maxx"]
	var minz: PackedFloat32Array = prof["minz"]
	var maxz: PackedFloat32Array = prof["maxz"]
	var ns: int = minx.size()
	if ns == 0:
		return {}
	var i0: int = clampi(int(floor(y0n * float(ns))), 0, ns - 1)
	var i1: int = clampi(int(ceil(y1n * float(ns))) - 1, 0, ns - 1)
	if i1 < i0:
		i1 = i0
	var ax := 0
	var sgn := 1.0
	if absf(lf.y) >= absf(lf.x):
		ax = 0
		sgn = 1.0 if lf.y > 0.0 else -1.0
	else:
		ax = 1
		sgn = 1.0 if lf.x > 0.0 else -1.0
	var plane_min := 1e9
	var plane_max := -1e9
	var sp0 := -1e9
	var sp1 := 1e9
	var slices := 0
	for si in range(i0, i1 + 1):
		if minx[si] > maxx[si] or minz[si] > maxz[si]:
			continue
		slices += 1
		var plane: float
		var a0: float
		var a1: float
		if ax == 0:
			plane = maxz[si] if sgn > 0.0 else minz[si]
			a0 = minx[si]
			a1 = maxx[si]
		else:
			plane = maxx[si] if sgn > 0.0 else minx[si]
			a0 = minz[si]
			a1 = maxz[si]
		plane_min = minf(plane_min, plane)
		plane_max = maxf(plane_max, plane)
		sp0 = maxf(sp0, a0)
		sp1 = minf(sp1, a1)
	if slices == 0:
		return {}
	var outward: float = (plane_max if sgn > 0.0 else plane_min) * h_m
	var var_m: float = (plane_max - plane_min) * h_m
	var width_m: float = maxf(sp1 - sp0, 0.0) * h_m
	if OS.has_environment("HC_FIT_DBG"):
		var dbg_k := file + str(lf)
		if not _fit_dbg_seen.has(dbg_k):
			_fit_dbg_seen[dbg_k] = true
			print("[FIT] ", file, " lf=", lf, " out=", snappedf(outward, 0.01), " var=", snappedf(var_m, 0.01), " w=", snappedf(width_m, 0.01), " slices=", slices)
	return {"out": outward, "var": var_m, "width": width_m, "ax": ax, "sgn": sgn, "slices": slices}


var _fit_dbg_seen: Dictionary = {}
var mapping_checked: int = 0
var mapping_dropped: int = 0
var mapping_max_var: float = 0.0
var mapping_max_gap: float = 0.0


func _build_mapping() -> void:
	mapping_panels.clear()
	mapping_tower_panels = 0
	mapping_outer_panels = 0
	mapping_core_panels = 0
	mapping_checked = 0
	mapping_dropped = 0
	mapping_max_var = 0.0
	mapping_max_gap = 0.0
	if not ResourceLoader.exists(SHADER_PATH):
		push_warning("Interiors: interior_mapping.gdshader missing")
		return
	var sh: Shader = load(SHADER_PATH) as Shader
	if sh == null:
		return
	mapping_shader_ok = true
	mapping_mat = ShaderMaterial.new()
	mapping_mat.shader = sh
	mapping_mat.set_shader_parameter("night_factor", w.night_factor)
	var gy: float = w.SIDEWALK_Y

	# --- A) 4 Korean apartment towers: front + back faces (yaw 0 / 180), flush on the real wall ---
	var tower_file := "tevy_korean_apartment_tower.glb"
	var ti := 0
	for k in ["apt101", "apt102", "apt103", "apt104"]:
		if not w.landmark_info.has(k):
			continue
		var rec: Dictionary = w.landmark_info[k]
		var cx: float = float(rec["cx"])
		var cz: float = float(rec["cz"])
		var yaw: float = float(rec["yaw"])
		var ww: float = float(rec["w"])
		var hh: float = float(rec["h"])
		var yr: float = deg_to_rad(yaw)
		var fwd2 := Vector2(sin(yr), cos(yr))
		var back2 := -fwd2
		var ph: float = hh - 4.6
		var base_y: float = gy + 3.2
		var y0n: float = 3.2 / maxf(hh, 0.01)
		var y1n: float = (hh - 1.4) / maxf(hh, 0.01)
		var sd: float = 0.21 + float(ti) * 0.131
		var t_faces: Array = [[Vector2(0.0, 1.0), fwd2, sd, 0.55], [Vector2(0.0, -1.0), back2, sd + 0.43, 0.52]]
		for tf in t_faces:
			mapping_checked += 1
			var fit: Dictionary = _fit_face(tower_file, tf[0], y0n, y1n, hh)
			if fit.is_empty() or float(fit["var"]) > FLUSH_MAX_VAR or float(fit["width"]) < 6.0:
				mapping_dropped += 1
				continue
			var pw: float = minf(ww - 3.2, float(fit["width"]) - 1.0)
			if pw < 6.0:
				mapping_dropped += 1
				continue
			var off_t: float = float(fit["out"]) + FACE_GAP
			mapping_max_var = maxf(mapping_max_var, float(fit["var"]))
			mapping_max_gap = maxf(mapping_max_gap, FACE_GAP)
			mapping_panels.append(_panel_from_face(cx, cz, base_y, tf[1], pw, ph, off_t, float(tf[2]), float(tf[3]), "tower",
				{"file": tower_file, "var": float(fit["var"]), "gap": FACE_GAP, "off": off_t, "cx": cx, "cz": cz, "base_y": base_y, "y0n": y0n, "y1n": y1n, "lfx": tf[0].x, "lfy": tf[0].y, "h_m": hh}))
			mapping_tower_panels += 1
		ti += 1

	# --- B) tall outer-district buildings (h >= 13 m): the face looking toward downtown, flush only ---
	var oi := 0
	if w._outer_groups != null:
		for file in w._outer_groups.keys():
			var fname := String(file)
			for it in w._outer_groups[file]:
				if mapping_outer_panels >= 84:
					break
				var bh: float = float(it["h"])
				if bh < 13.0:
					continue
				var bx: float = float(it["x"])
				var bz: float = float(it["z"])
				var byaw: float = float(it["yaw"])
				var sc: float = float(it["s"])
				var sz: Vector3 = w._model_size(fname)
				var ww2: float = sz.x * sc
				var dd2: float = sz.z * sc
				if ww2 < 4.0 or dd2 < 4.0:
					continue
				var bb: Basis = Basis(Vector3.UP, byaw)
				# four local face normals in world
				var n_fz: Vector3 = bb * Vector3(0, 0, 1)
				var n_fx: Vector3 = bb * Vector3(1, 0, 0)
				var to_c := Vector2(-bx, -bz)
				if to_c.length() < 1.0:
					to_c = Vector2(0, 1)
				to_c = to_c.normalized()
				var cands: Array = [
					{"n": Vector2(n_fz.x, n_fz.z), "lf": Vector2(0.0, 1.0), "fw": ww2},
					{"n": Vector2(-n_fz.x, -n_fz.z), "lf": Vector2(0.0, -1.0), "fw": ww2},
					{"n": Vector2(n_fx.x, n_fx.z), "lf": Vector2(1.0, 0.0), "fw": dd2},
					{"n": Vector2(-n_fx.x, -n_fx.z), "lf": Vector2(-1.0, 0.0), "fw": dd2},
				]
				var best: Dictionary = cands[0]
				var best_dot: float = -2.0
				for cd in cands:
					var d2: float = (cd["n"] as Vector2).dot(to_c)
					if d2 > best_dot:
						best_dot = d2
						best = cd
				mapping_checked += 1
				var y0o: float = 2.6 / maxf(bh, 0.01)
				var y1o: float = (bh - 1.6) / maxf(bh, 0.01)
				var fit_o: Dictionary = _fit_face(fname, best["lf"], y0o, y1o, bh)
				if fit_o.is_empty() or float(fit_o["var"]) > FLUSH_MAX_VAR:
					mapping_dropped += 1
					continue
				var fw: float = minf(float(best["fw"]) * 0.84, float(fit_o["width"]) - 0.6)
				var fh: float = bh - 4.2
				if fw < 6.5 or fh < 6.0:
					mapping_dropped += 1
					continue
				var sdo: float = 0.37 + float(oi) * 0.173
				var off_o: float = float(fit_o["out"]) + FACE_GAP
				mapping_max_var = maxf(mapping_max_var, float(fit_o["var"]))
				mapping_panels.append(_panel_from_face(bx, bz, gy + 2.6, best["n"], fw, fh, off_o, fmod(sdo, 0.97), 0.50, "outer",
					{"file": fname, "var": float(fit_o["var"]), "gap": FACE_GAP, "off": off_o, "cx": bx, "cz": bz, "base_y": gy + 2.6, "y0n": y0o, "y1n": y1o, "lfx": best["lf"].x, "lfy": best["lf"].y, "h_m": bh}))
				mapping_outer_panels += 1
				oi += 1
			if mapping_outer_panels >= 84:
				break

	# --- C) downtown glass skyscraper: only if the real height-sliced wall is flat (tapered -> dropped) ---
	# (v1.0.1: the cinema / hotel interior-mapping quads are REMOVED — both mint landmarks have canopies and
	# irregular art-deco silhouettes, so a flat quad could never sit on their real wall; 5636 "이런 건물이 여러개 있어")
	if not w.roof_info.is_empty():
		var rw: float = float(w.roof_info["w"])
		var rcx: float = float(w.roof_info["cx"])
		var rcz: float = float(w.roof_info["cz"])
		var top_y: float = float(w.roof_info["top_y"])
		var h_gs: float = top_y - gy
		var gs_file := "mint_glass_skyscraper.glb"
		for gf in [Vector2(0.0, 1.0), Vector2(0.0, -1.0)]:
			mapping_checked += 1
			var fit_g: Dictionary = _fit_face(gs_file, gf, 4.5 / h_gs, (h_gs - 1.5) / h_gs, h_gs)
			if fit_g.is_empty() or float(fit_g["var"]) > FLUSH_MAX_VAR or float(fit_g["width"]) < 8.0:
				mapping_dropped += 1
				continue
			var gw: float = minf(rw - 2.6, float(fit_g["width"]) - 0.6)
			var gh: float = h_gs - 6.0
			var off_g: float = float(fit_g["out"]) + FACE_GAP
			mapping_max_var = maxf(mapping_max_var, float(fit_g["var"]))
			mapping_panels.append(_panel_from_face(rcx, rcz, gy + 4.5, gf, gw, gh, off_g, 0.83 if gf.y > 0.0 else 0.29, 0.58, "core",
				{"file": gs_file, "var": float(fit_g["var"]), "gap": FACE_GAP, "off": off_g, "cx": rcx, "cz": rcz, "base_y": gy + 4.5, "y0n": 4.5 / h_gs, "y1n": (h_gs - 1.5) / h_gs, "lfx": gf.x, "lfy": gf.y, "h_m": h_gs}))
			mapping_core_panels += 1

	if mapping_panels.is_empty():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mapping_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = mapping_panels.size()
	for i in mapping_panels.size():
		var p: Dictionary = mapping_panels[i]
		var b: Basis = Basis(Vector3.UP, float(p["ang"])) * Basis.from_scale(Vector3(float(p["w"]), float(p["h"]), 1.0))
		mm.set_instance_transform(i, Transform3D(b, p["pos"]))
		mm.set_instance_custom_data(i, Color(float(p["seed"]), float(p["lit"]), float(p["cols"]), float(p["rows"])))
	mapping_mmi = MultiMeshInstance3D.new()
	mapping_mmi.name = "InteriorMappingWindows"
	mapping_mmi.multimesh = mm
	mapping_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mapping_mmi.visibility_range_end = 320.0
	mapping_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mapping_mmi.custom_aabb = AABB(Vector3(-460, -10, -460), Vector3(920, 120, 920))
	mapping_mmi.set_meta("interior_mapping", true)
	w.add_child(mapping_mmi)
	mapping_instance_count = mapping_panels.size()


func _clear_enterable_occluders() -> void:
	# v0.8.0 — the 4 enterable buildings' BoxOccluders are pulled 2 m back from their front face so the
	# occluder never hides the glass lobby / interior geometry standing in front of the facade.
	# (HELLO MALL keeps its single "mall" occluder — T56 expects exactly one.)
	occluder_cleared.clear()
	var targets: Array = [
		{"key": "mall", "cx": -70.0, "cz": -46.0, "front_sign": 1.0, "kind": "mall"},
		{"key": "hospital", "cx": 0.0, "cz": 111.0, "front_sign": -1.0, "kind": "real"},
		{"key": "museum", "cx": 70.0, "cz": -108.0, "front_sign": 1.0, "kind": "core"},
		{"key": "apt101", "cx": 336.0, "cz": -255.0, "front_sign": 1.0, "kind": "real"},
	]
	for b in w.occluder_boxes:
		var bx: float = float(b["cx"])
		var bz: float = float(b["cz"])
		var kind: String = String(b.get("kind", ""))
		for t in targets:
			if absf(bx - float(t["cx"])) > 1.0 or absf(bz - float(t["cz"])) > 1.0 or kind != String(t["kind"]):
				continue
			if bool(b.get("cleared", false)):
				continue
			var depth: float = float(b["d"])
			if depth <= 6.0:
				continue
			# front face in world Z is cz + front_sign * d/2 -> pull it back by 2.0 m
			var sign: float = float(t["front_sign"])
			var nd: float = depth - 2.0
			b["d"] = nd
			b["cz"] = float(t["cz"]) - sign * 1.0     # shift the box away from the facade so the front 2 m is clear
			b["cleared"] = true
			b["interior_clear"] = String(t["key"])
			occluder_cleared.append(String(t["key"]))
