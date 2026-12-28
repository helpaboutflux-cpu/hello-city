extends Node3D
# Builds the whole Hello City district procedurally:
#   - layered ground roads + sidewalks + lane markings + crosswalks
#   - city blocks with Mint CC0 buildings + tevy.dev police station landmark
#   - curved elevated overpass (8 m) with ramps and pillars placed ONLY where they
#     stand on the avenue median (never clipping ground roads or buildings)
#   - street furniture, palms and re-used CC0/CC BY props

const TEX := "res://assets/textures/"
const MDL := "res://assets/models/"

const AVE_HALF := 15.0
const MEDIAN_HALF := 6.0
const AVE_SW_HALF := 19.0
const AVE_LEN := 190.0
const CROSS_XS := [-100.0, -40.0, 40.0, 100.0]
const CROSS_HALF := 6.0
const SIDE_Z := 75.0
const SIDE_HALF := 6.0
const BLOCK_SW := 3.5
const COLS := [Vector2(-155.0, -106.0), Vector2(-94.0, -46.0), Vector2(-34.0, 34.0), Vector2(46.0, 94.0), Vector2(106.0, 155.0)]
const ROWS := [Vector2(-135.0, -81.0), Vector2(-69.0, -19.0), Vector2(19.0, 69.0), Vector2(81.0, 135.0)]

const SIDEWALK_Y := 0.16
const ROAD_Y := 0.05
const MEDIAN_Y := 0.18
const MARK_Y := 0.056

# Overpass
const OV_FLAT_HALF := 120.0
const OV_END := 165.0
const OV_H := 8.0
const OV_HALF_W := 5.0
const OV_THICK := 0.9

const STATION_POS := Vector2(0.0, 52.0)
const STATION_YAW := 180.0
const STATION_SCALE := 0.9

const KENNEY_FILLERS := [
	"kenney_low_detail_building_a.glb", "kenney_low_detail_building_b.glb", "kenney_low_detail_building_c.glb",
	"kenney_low_detail_building_d.glb", "kenney_low_detail_building_e.glb", "kenney_low_detail_building_f.glb",
	"kenney_low_detail_building_wide_a.glb", "kenney_building_skyscraper_a.glb", "kenney_building_skyscraper_b.glb",
	"kenney_building_skyscraper_c.glb", "kenney_building_skyscraper_d.glb", "kenney_building_skyscraper_e.glb",
]

var road_rects: Array[Rect2] = []
var building_rects: Array[Rect2] = []
var median_rects: Array[Rect2] = []
var pillar_positions: Array[Vector3] = []
var pillar_skipped: int = 0
var night_lights: Array = []
var building_count: int = 0
var prop_count: int = 0
var parked_police_spots: Array = []   # [{pos: Vector2, yaw_deg: float}]

var geo_root: Node3D
var buildings_root: Node3D
var furniture_root: Node3D
var props_root: Node3D
var overpass_root: Node3D
var lights_root: Node3D
var world_body: StaticBody3D

var mat_asphalt: StandardMaterial3D
var mat_pavers: StandardMaterial3D
var mat_concrete: StandardMaterial3D
var mat_grass: StandardMaterial3D
var mat_median: StandardMaterial3D
var mat_white: StandardMaterial3D
var mat_yellow: StandardMaterial3D
var mat_rail: StandardMaterial3D


func build() -> void:
	geo_root = Node3D.new(); geo_root.name = "Geometry"; add_child(geo_root)
	buildings_root = Node3D.new(); buildings_root.name = "Buildings"; add_child(buildings_root)
	furniture_root = Node3D.new(); furniture_root.name = "Furniture"; add_child(furniture_root)
	props_root = Node3D.new(); props_root.name = "Props"; add_child(props_root)
	overpass_root = Node3D.new(); overpass_root.name = "Overpass"; add_child(overpass_root)
	lights_root = Node3D.new(); lights_root.name = "NightLights"; add_child(lights_root)
	world_body = StaticBody3D.new()
	world_body.name = "WorldCollision"
	world_body.collision_layer = 1
	world_body.collision_mask = 0
	add_child(world_body)

	_build_materials()
	_build_ground_and_roads()
	_build_road_markings()
	_build_buildings()
	_build_overpass()
	_build_street_furniture()
	_build_props()
	_build_static_collision()


# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------

func _texmat(albedo_file: String, tint: Color, tri: float, normal_file: String = "", rough: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(TEX + albedo_file)
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metallic
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(tri, tri, tri)
	if normal_file != "":
		m.normal_enabled = true
		m.normal_texture = load(TEX + normal_file)
		m.normal_scale = 0.8
	return m


func _flatmat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _build_materials() -> void:
	mat_asphalt = _texmat("asphalt-albedo.jpg", Color(0.80, 0.80, 0.82), 0.20, "asphalt-normal.jpg", 0.95)
	mat_pavers = _texmat("pavers-albedo.jpg", Color(0.94, 0.94, 0.94), 0.42, "pavers-normal.jpg", 0.9)
	mat_concrete = _texmat("concrete-albedo.jpg", Color(0.92, 0.92, 0.90), 0.28, "concrete-normal.jpg", 0.88)
	mat_grass = _texmat("grass-albedo.jpg", Color(0.78, 0.86, 0.72), 0.07)
	mat_median = _texmat("grass-albedo.jpg", Color(0.86, 0.93, 0.80), 0.33)
	mat_white = _flatmat(Color(0.93, 0.93, 0.89))
	mat_yellow = _flatmat(Color(0.96, 0.78, 0.22))
	mat_rail = _texmat("concrete-albedo.jpg", Color(1.0, 1.0, 0.98), 0.5, "concrete-normal.jpg", 0.85)


# ---------------------------------------------------------------------------
# Ground, roads, sidewalks, blocks
# ---------------------------------------------------------------------------

func _slab(x0: float, z0: float, x1: float, z1: float, top_y: float, thickness: float, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(absf(x1 - x0), thickness, absf(z1 - z0))
	mi.mesh = bm
	mi.material_override = mat
	mi.position = Vector3((x0 + x1) * 0.5, top_y - thickness * 0.5, (z0 + z1) * 0.5)
	(parent if parent != null else geo_root).add_child(mi)
	return mi


func _build_ground_and_roads() -> void:
	# Outskirts grass (y = 0)
	_slab(-520.0, -520.0, 520.0, 520.0, 0.0, 0.8, mat_grass)

	# Avenue carriageways (z -15..-6 and 6..15, x -190..190)
	_slab(-AVE_LEN, -AVE_HALF, AVE_LEN, -MEDIAN_HALF, ROAD_Y, 0.9, mat_asphalt)
	_slab(-AVE_LEN, MEDIAN_HALF, AVE_LEN, AVE_HALF, ROAD_Y, 0.9, mat_asphalt)
	road_rects.append(Rect2(-AVE_LEN, -AVE_HALF, AVE_LEN * 2.0, AVE_HALF - MEDIAN_HALF))
	road_rects.append(Rect2(-AVE_LEN, MEDIAN_HALF, AVE_LEN * 2.0, AVE_HALF - MEDIAN_HALF))

	# Cross streets along Z (x = xc +- 6)
	for xc in CROSS_XS:
		_slab(xc - CROSS_HALF, -135.0, xc + CROSS_HALF, -AVE_HALF, ROAD_Y, 0.9, mat_asphalt)
		_slab(xc - CROSS_HALF, AVE_HALF, xc + CROSS_HALF, 135.0, ROAD_Y, 0.9, mat_asphalt)
		road_rects.append(Rect2(xc - CROSS_HALF, -135.0, CROSS_HALF * 2.0, 270.0))

	# Secondary east-west streets (z = +-75), split at cross streets
	for zs in [-SIDE_Z, SIDE_Z]:
		road_rects.append(Rect2(-155.0, zs - SIDE_HALF, 310.0, SIDE_HALF * 2.0))
		for seg in COLS:
			_slab(seg.x, zs - SIDE_HALF, seg.y, zs + SIDE_HALF, ROAD_Y, 0.9, mat_asphalt)

	# Avenue median (grass strips on block columns; pillars stand here)
	for seg in COLS:
		_slab(seg.x, -MEDIAN_HALF, seg.y, MEDIAN_HALF, MEDIAN_Y, 0.9, mat_median)
		median_rects.append(Rect2(seg.x, -MEDIAN_HALF, seg.y - seg.x, MEDIAN_HALF * 2.0))

	# Avenue sidewalk strips (on block columns, both sides)
	for seg in COLS:
		_slab(seg.x, -AVE_SW_HALF, seg.y, -AVE_HALF, SIDEWALK_Y, 0.9, mat_pavers)
		_slab(seg.x, AVE_HALF, seg.y, AVE_SW_HALF, SIDEWALK_Y, 0.9, mat_pavers)

	# City blocks (full outer rect at sidewalk height, pavers)
	for ci in COLS.size():
		for ri in ROWS.size():
			var b := _block_outer(ci, ri)
			_slab(b.position.x, b.position.y, b.end.x, b.end.y, SIDEWALK_Y, 0.9, mat_pavers)


func _block_outer(ci: int, ri: int) -> Rect2:
	var c: Vector2 = COLS[ci]
	var r: Vector2 = ROWS[ri]
	return Rect2(c.x, r.x, c.y - c.x, r.y - r.x)


func _usable(ci: int, ri: int) -> Rect2:
	return _block_outer(ci, ri).grow(-BLOCK_SW - 1.0)


# ---------------------------------------------------------------------------
# Road markings
# ---------------------------------------------------------------------------

func _quad_rect(mb, x0: float, z0: float, x1: float, z1: float, y: float) -> void:
	mb.add_quad(
		Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP)


func _overlaps_skip(a: float, b: float, skips: Array) -> bool:
	for s in skips:
		if b > s.x and a < s.y:
			return true
	return false


func _dash_x(mb, zc: float, half_w: float, x_start: float, x_end: float, dash: float, gap: float, skips: Array, y: float = MARK_Y) -> void:
	var x := x_start
	while x < x_end - 0.01:
		var x2 := minf(x + dash, x_end)
		if not _overlaps_skip(x, x2, skips):
			_quad_rect(mb, x, zc - half_w, x2, zc + half_w, y)
		x += dash + gap


func _solid_x(mb, z0: float, z1: float, x0: float, x1: float, skips: Array, y: float = MARK_Y) -> void:
	var cur := x0
	for s in skips:
		if s.x > cur:
			_quad_rect(mb, cur, z0, minf(s.x, x1), z1, y)
		cur = maxf(cur, s.y)
	if cur < x1:
		_quad_rect(mb, cur, z0, x1, z1, y)


func _dash_z(mb, xc: float, half_w: float, z_start: float, z_end: float, dash: float, gap: float, skips: Array, y: float = MARK_Y) -> void:
	var z := z_start
	while z < z_end - 0.01:
		var z2 := minf(z + dash, z_end)
		if not _overlaps_skip(z, z2, skips):
			_quad_rect(mb, xc - half_w, z, xc + half_w, z2, y)
		z += dash + gap


func _solid_z(mb, x0: float, x1: float, z0: float, z1: float, skips: Array, y: float = MARK_Y) -> void:
	var cur := z0
	for s in skips:
		if s.x > cur:
			_quad_rect(mb, x0, cur, x1, minf(s.x, z1), y)
		cur = maxf(cur, s.y)
	if cur < z1:
		_quad_rect(mb, x0, cur, x1, z1, y)


func _build_road_markings() -> void:
	var wb = load("res://scripts/mesh_builder.gd").new()
	var yb = load("res://scripts/mesh_builder.gd").new()

	# --- Avenue ---
	var skip_ave: Array = []
	for xc in CROSS_XS:
		skip_ave.append(Vector2(xc - CROSS_HALF - 3.8, xc + CROSS_HALF + 3.8))
	# lane dividers (dashed white) on both carriageways
	for zc in [-10.5, 10.5]:
		_dash_x(wb, zc, 0.08, -AVE_LEN + 2.0, AVE_LEN - 2.0, 3.2, 4.2, skip_ave)
	# curb-side edge lines
	_solid_x(wb, 14.50, 14.66, -AVE_LEN + 2.0, AVE_LEN - 2.0, skip_ave)
	_solid_x(wb, -14.66, -14.50, -AVE_LEN + 2.0, AVE_LEN - 2.0, skip_ave)

	# --- Cross streets ---
	for xc in CROSS_XS:
		var skip_cross: Array = [Vector2(-AVE_SW_HALF - 0.5, AVE_SW_HALF + 0.5)]
		for zs in [-SIDE_Z, SIDE_Z]:
			skip_cross.append(Vector2(zs - SIDE_HALF - 3.8, zs + SIDE_HALF + 3.8))
		skip_cross.append(Vector2(-200.0, -135.0))
		skip_cross.append(Vector2(135.0, 200.0))
		# center line (solid yellow) + dashed lane lines + edge lines
		_solid_z(yb, xc - 0.09, xc + 0.09, -135.0, 135.0, skip_cross)
		_dash_z(wb, xc - 3.0, 0.08, -135.0, 135.0, 3.2, 4.2, skip_cross)
		_dash_z(wb, xc + 3.0, 0.08, -135.0, 135.0, 3.2, 4.2, skip_cross)
		_solid_z(wb, xc - 5.66, xc - 5.50, -135.0, 135.0, skip_cross)
		_solid_z(wb, xc + 5.50, xc + 5.66, -135.0, 135.0, skip_cross)

	# --- Secondary streets ---
	for zs in [-SIDE_Z, SIDE_Z]:
		var skip_side: Array = []
		for xc in CROSS_XS:
			skip_side.append(Vector2(xc - CROSS_HALF - 3.8, xc + CROSS_HALF + 3.8))
		skip_side.append(Vector2(-300.0, -155.0))
		skip_side.append(Vector2(155.0, 300.0))
		_solid_x(yb, zs - 0.09, zs + 0.09, -155.0, 155.0, skip_side)
		_dash_x(wb, zs - 3.0, 0.08, -155.0, 155.0, 3.2, 4.2, skip_side)
		_dash_x(wb, zs + 3.0, 0.08, -155.0, 155.0, 3.2, 4.2, skip_side)
		_solid_x(wb, zs - 5.66, zs - 5.50, -155.0, 155.0, skip_side)
		_solid_x(wb, zs + 5.50, zs + 5.66, -155.0, 155.0, skip_side)

	# --- Crosswalks & stop lines at avenue x cross-street intersections ---
	for xc in CROSS_XS:
		# across the avenue (west & east side of the intersection)
		for bx in [xc - CROSS_HALF - 3.3, xc + CROSS_HALF + 0.9]:
			var z: float = -14.2
			while z < 14.0:
				_quad_rect(wb, bx, z, bx + 2.3, z + 0.62, MARK_Y)
				z += 1.24
		# across the cross street (north & south side of the avenue)
		for bz in [-18.8, 15.6]:
			var x: float = float(xc) - CROSS_HALF + 0.4
			while x < float(xc) + CROSS_HALF - 0.6:
				_quad_rect(wb, x, bz, x + 0.62, bz + 2.3, MARK_Y)
				x += 1.24
		# stop lines (eastbound in south carriageway, westbound in north carriageway)
		_quad_rect(wb, xc - CROSS_HALF - 4.1, 6.3, xc - CROSS_HALF - 3.65, 14.6, MARK_Y)
		_quad_rect(wb, xc + CROSS_HALF + 3.65, -14.6, xc + CROSS_HALF + 4.1, -6.3, MARK_Y)
		# stop lines on the cross street approaches
		_quad_rect(wb, xc - 5.6, -AVE_SW_HALF - 4.1, xc - 3.05, -AVE_SW_HALF - 3.65, MARK_Y)
		_quad_rect(wb, xc + 3.05, AVE_SW_HALF + 3.65, xc + 5.6, AVE_SW_HALF + 4.1, MARK_Y)

	var wmi: MeshInstance3D = wb.commit(mat_white)
	if wmi != null:
		geo_root.add_child(wmi)
	var ymi: MeshInstance3D = yb.commit(mat_yellow)
	if ymi != null:
		geo_root.add_child(ymi)


# ---------------------------------------------------------------------------
# Buildings
# ---------------------------------------------------------------------------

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


func _place_model(path: String, cx: float, cz: float, yaw_deg: float, target_h: float, opts: Dictionary = {}) -> Dictionary:
	var scn: PackedScene = load(path)
	if scn == null:
		push_error("WorldBuilder: missing model " + path)
		return {}
	var inst: Node3D = scn.instantiate()
	var ab := _model_aabb(inst)
	if ab.size.y < 0.0001:
		ab = AABB(ab.position, Vector3(0.5, 0.5, 0.5))
	var s: float = target_h / ab.size.y
	inst.scale = Vector3(s, s, s)
	inst.position = Vector3(-ab.get_center().x * s, -ab.position.y * s, -ab.get_center().z * s)
	var holder := Node3D.new()
	var gy: float = float(opts.get("ground_y", SIDEWALK_Y))
	holder.position = Vector3(cx, gy, cz)
	holder.rotation_degrees.y = yaw_deg
	holder.add_child(inst)
	var parent: Node3D = opts.get("parent", buildings_root)
	parent.add_child(holder)
	prop_count += 1
	var w: float = ab.size.x * s
	var d: float = ab.size.z * s
	var yaw := deg_to_rad(yaw_deg)
	if opts.get("footprint", true):
		var corners := [Vector2(-w * 0.5, -d * 0.5), Vector2(w * 0.5, -d * 0.5), Vector2(w * 0.5, d * 0.5), Vector2(-w * 0.5, d * 0.5)]
		var br := Basis(Vector3.UP, yaw)
		var minp := Vector2(1e9, 1e9)
		var maxp := Vector2(-1e9, -1e9)
		for c in corners:
			var rp: Vector3 = br * Vector3(c.x, 0.0, c.y)
			var wx: float = cx + rp.x
			var wz: float = cz + rp.z
			minp = Vector2(minf(minp.x, wx), minf(minp.y, wz))
			maxp = Vector2(maxf(maxp.x, wx), maxf(maxp.y, wz))
		building_rects.append(Rect2(minp, maxp - minp).grow(0.4))
	if opts.get("collide", false):
		var ch: float = float(opts.get("collide_h", target_h))
		_add_box_collider(Vector3(cx, gy + ch * 0.5, cz), Vector3(w, ch, d), yaw)
	return {"w": w, "d": d, "h": target_h, "cx": cx, "cz": cz}


func _add_box_collider(pos: Vector3, size: Vector3, yaw: float = 0.0, layer_body: StaticBody3D = null) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	(layer_body if layer_body != null else world_body).add_child(cs)


func _place_building(file: String, cx: float, cz: float, yaw_deg: float, h: float, collide_h: float = -1.0) -> Dictionary:
	var d := _place_model(MDL + "buildings/" + file, cx, cz, yaw_deg, h, {"collide": true, "collide_h": (collapse_h(collide_h, h))})
	building_count += 1
	return d


func collapse_h(collide_h: float, h: float) -> float:
	return collide_h if collide_h > 0.0 else h


func _build_buildings() -> void:
	# --- Central north: Glass Skyscraper landmark + plaza ---
	_place_building("mint_glass_skyscraper.glb", 0.0, -45.0, 0.0, 60.0)
	_place_building("mint_japanese_building.glb", 23.0, -28.0, 0.0, 18.0)

	# --- Police Station (central south block) ---
	var st_raw_h := 19.36
	var ps := _place_model(MDL + "buildings/tevy_police_station.glb", STATION_POS.x, STATION_POS.y, STATION_YAW, st_raw_h * STATION_SCALE, {"collide": false, "footprint": false})
	building_count += 1
	if not ps.is_empty():
		_add_box_collider(Vector3(STATION_POS.x, SIDEWALK_Y + 5.0, STATION_POS.y), Vector3(float(ps["w"]), 10.0, float(ps["d"])), deg_to_rad(STATION_YAW))
		# building footprint rect (kept inside its own block; the forecourt north of it stays free)
		building_rects.append(Rect2(STATION_POS.x - float(ps["w"]) * 0.5, STATION_POS.y - float(ps["d"]) * 0.5, float(ps["w"]), float(ps["d"])))
	# Police forecourt parking spots (cars parked neatly facing the avenue)
	for px in [-7.4, -2.5, 2.5, 7.4]:
		parked_police_spots.append({"pos": Vector2(px, 30.6), "yaw_deg": 180.0})

	# --- Inner corner blocks ---
	_place_building("mint_modern_office.glb", -74.0, -48.0, 0.0, 54.0)
	_place_building("mint_japanese_building.glb", -55.5, -28.5, 0.0, 16.0)
	_place_building("mint_modern_office.glb", 74.0, -48.0, 0.0, 54.0)
	_place_building("mint_japanese_building.glb", 55.5, -28.5, 0.0, 16.0)

	_place_building("mint_glass_skyscraper.glb", -70.0, 44.0, 90.0, 58.0)
	_place_building("mint_japanese_building.glb", -55.0, 59.0, 0.0, 18.0)
	_place_building("mint_japanese_building.glb", -84.5, 27.5, 90.0, 14.0)
	_place_building("mint_modern_office.glb", 74.0, 48.0, 0.0, 54.0)
	_place_building("mint_japanese_building.glb", 55.0, 28.5, 0.0, 16.0)

	# --- Outer blocks: filler skyline (deterministic RNG) ---
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261228
	var construction_blocks := [Vector2i(0, 3), Vector2i(4, 0)]
	for ci in COLS.size():
		for ri in ROWS.size():
			var inner := (ci >= 1 and ci <= 3 and (ri == 1 or ri == 2))
			if inner:
				continue
			if construction_blocks.has(Vector2i(ci, ri)):
				continue
			_fill_outer_block(ci, ri, rng)


func _fill_outer_block(ci: int, ri: int, rng: RandomNumberGenerator) -> void:
	var usable := _usable(ci, ri)
	var cell_w := usable.size.x * 0.5
	var cell_d := usable.size.y * 0.5
	var used_japanese := false
	for gy in 2:
		for gx in 2:
			if rng.randf() < 0.14:
				continue  # leave a small plaza / parking gap
			var cell := Rect2(usable.position.x + gx * cell_w, usable.position.y + gy * cell_d, cell_w, cell_d).grow(-2.8)
			var cx := cell.position.x + cell.size.x * 0.5 + rng.randf_range(-1.5, 1.5)
			var cz := cell.position.y + cell.size.y * 0.5 + rng.randf_range(-1.5, 1.5)
			var use_jp := (not used_japanese) and rng.randf() < 0.55
			if use_jp:
				var h := rng.randf_range(15.0, 24.0)
				var fp_w := 0.898 * (h / 1.857)
				var fp_d := 0.630 * (h / 1.857)
				# separation from neighbours in the same block
				if _rect_free(Rect2(cx - fp_w * 0.5, cz - fp_d * 0.5, fp_w, fp_d).grow(2.0), usable):
					_place_building("mint_japanese_building.glb", cx, cz, rng.randf_range(0, 3) * 90.0, h)
					used_japanese = true
				continue
			var file: String = KENNEY_FILLERS[rng.randi() % KENNEY_FILLERS.size()]
			var kh := rng.randf_range(11.0, 30.0)
			if file.contains("skyscraper"):
				kh = rng.randf_range(20.0, 38.0)
			# measure quickly to keep inside cell
			var scn: PackedScene = load(MDL + "buildings/" + file)
			if scn == null:
				continue
			var inst: Node3D = scn.instantiate()
			var ab := _model_aabb(inst)
			inst.free()
			var s: float = kh / maxf(ab.size.y, 0.001)
			var ww: float = ab.size.x * s
			var dd: float = ab.size.z * s
			var fr := Rect2(cx - ww * 0.5, cz - dd * 0.5, ww, dd)
			if fr.position.x < usable.position.x or fr.position.y < usable.position.y or fr.end.x > usable.end.x or fr.end.y > usable.end.y:
				continue
			if not _rect_free(fr.grow(1.2), usable):
				continue
			_place_building(file, cx, cz, 0.0, kh)


func _rect_free(r: Rect2, usable: Rect2) -> bool:
	for br in building_rects:
		if br.intersects(r):
			return false
	return true


# ---------------------------------------------------------------------------
# Overpass (curved, 8 m high, ramps both ends, median pillars)
# ---------------------------------------------------------------------------

func _ov_z(x: float) -> float:
	return 4.8 * sin(PI * x / 170.0)


func _ov_h(x: float) -> float:
	var ax := absf(x)
	if ax <= OV_FLAT_HALF:
		return OV_H
	if ax >= OV_END:
		return 0.0
	var t := (OV_END - ax) / (OV_END - OV_FLAT_HALF)
	t = t * t * (3.0 - 2.0 * t)
	return OV_H * t


func _ov_frame(x: float) -> Array:
	var eps := 0.6
	var h0 := _ov_h(x)
	var z0 := _ov_z(x)
	var h1 := _ov_h(x + eps)
	var z1 := _ov_z(x + eps)
	var hm := _ov_h(x - eps)
	var zm := _ov_z(x - eps)
	var t := Vector3(2.0 * eps, h1 - hm, z1 - zm).normalized()
	var lat := Vector3(-(z1 - zm), 0.0, 2.0 * eps).normalized()
	var n := lat.cross(t)
	if n.y < 0.0:
		n = -n
	n = n.normalized()
	var c := Vector3(x, h0 + ROAD_Y, z0)
	return [c, t, lat, n]


func _ov_pt(f: Array, lat_off: float, up_normal: float) -> Vector3:
	return f[0] + f[2] * lat_off + f[3] * up_normal


func _build_overpass() -> void:
	var st_top := SurfaceTool.new()
	st_top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bot := SurfaceTool.new()
	st_bot.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rail = load("res://scripts/mesh_builder.gd").new()
	var col_pts := PackedVector3Array()
	var wb = load("res://scripts/mesh_builder.gd").new()

	var step := 2.5
	var x := -OV_END
	var prev := _ov_frame(x)
	var idx := 0
	while x < OV_END - 0.001:
		x = minf(x + step, OV_END)
		var cur := _ov_frame(x)
		var n_prev: Vector3 = prev[3]
		var n_cur: Vector3 = cur[3]
		var lat_prev: Vector3 = prev[2]
		var lat_cur: Vector3 = cur[2]

		# top surface (asphalt)
		var a := _ov_pt(prev, -OV_HALF_W, 0.0)
		var b := _ov_pt(prev, OV_HALF_W, 0.0)
		var c := _ov_pt(cur, OV_HALF_W, 0.0)
		var d := _ov_pt(cur, -OV_HALF_W, 0.0)
		_ov_tri(st_top, a, b, c, n_prev, n_prev, n_cur)
		_ov_tri(st_top, a, c, d, n_prev, n_cur, n_cur)
		col_pts.append(a); col_pts.append(b); col_pts.append(c)
		col_pts.append(a); col_pts.append(c); col_pts.append(d)

		# bottom surface (concrete)
		var ab := _ov_pt(prev, -OV_HALF_W, -OV_THICK)
		var bb := _ov_pt(prev, OV_HALF_W, -OV_THICK)
		var cb := _ov_pt(cur, OV_HALF_W, -OV_THICK)
		var db := _ov_pt(cur, -OV_HALF_W, -OV_THICK)
		_ov_tri(st_bot, ab, bb, cb, -n_prev, -n_prev, -n_cur)
		_ov_tri(st_bot, ab, cb, db, -n_prev, -n_cur, -n_cur)

		# side faces (concrete beam edge)
		_ov_quad_n(st_bot, a, d, db, ab, -lat_prev, -lat_cur)
		_ov_quad_n(st_bot, b, c, cb, bb, lat_prev, lat_cur)

		# jersey barriers along both edges
		_ov_barrier(st_rail, prev, cur, 1.0)
		_ov_barrier(st_rail, prev, cur, -1.0)

		# lane markings on deck: dashed centre + solid edge lines
		var mark_off := 0.018
		if idx % 2 == 0:
			var z0 := _ov_pt(prev, -0.08, mark_off); var z1 := _ov_pt(prev, 0.08, mark_off)
			var z2 := _ov_pt(cur, 0.08, mark_off); var z3 := _ov_pt(cur, -0.08, mark_off)
			wb.add_quad(z0, z1, z2, z3, n_cur)
		for e in [-1.0, 1.0]:
			var e0 := _ov_pt(prev, e * (OV_HALF_W - 0.65) - 0.08, mark_off)
			var e1 := _ov_pt(prev, e * (OV_HALF_W - 0.65) + 0.08, mark_off)
			var e2 := _ov_pt(cur, e * (OV_HALF_W - 0.65) + 0.08, mark_off)
			var e3 := _ov_pt(cur, e * (OV_HALF_W - 0.65) - 0.08, mark_off)
			wb.add_quad(e0, e1, e2, e3, n_cur)

		prev = cur
		idx += 1

	# Commit deck meshes
	var top_mesh := st_top.commit()
	var mi_top := MeshInstance3D.new()
	mi_top.mesh = top_mesh
	mi_top.material_override = mat_asphalt
	overpass_root.add_child(mi_top)

	var bot_mesh := st_bot.commit()
	var mi_bot := MeshInstance3D.new()
	mi_bot.mesh = bot_mesh
	mi_bot.material_override = mat_concrete
	overpass_root.add_child(mi_bot)

	var rail_mi: MeshInstance3D = st_rail.commit(mat_rail, false)
	if rail_mi != null:
		overpass_root.add_child(rail_mi)
	var mark_mi: MeshInstance3D = wb.commit(mat_white)
	if mark_mi != null:
		overpass_root.add_child(mark_mi)

	# Collision (concave trimesh on top surface)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(col_pts)
	shape.backface_collision = true
	var sb := StaticBody3D.new()
	sb.name = "OverpassCollision"
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	sb.add_child(cs)
	add_child(sb)

	# Pillars: every 14 m where the base sits cleanly on the median (never on a road or building)
	var station := -112.0
	while station <= 112.001:
		if _pillar_valid(station):
			_add_pillar(station)
		else:
			pillar_skipped += 1
		station += 14.0

	# Highway signs at both ramp approaches
	_add_highway_sign(Vector3(174.0, 6.2, 0.0), -PI * 0.5)
	_add_highway_sign(Vector3(-174.0, 6.2, 0.0), PI * 0.5)


func _ov_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	st.set_normal(na); st.set_uv(Vector2(a.x, a.z) * 0.2); st.add_vertex(a)
	st.set_normal(nb); st.set_uv(Vector2(b.x, b.z) * 0.2); st.add_vertex(b)
	st.set_normal(nc); st.set_uv(Vector2(c.x, c.z) * 0.2); st.add_vertex(c)


func _ov_quad_n(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3) -> void:
	_ov_tri(st, a, b, c, na, na, nb)
	_ov_tri(st, a, c, d, na, nb, nb)


func _ov_barrier(mb, prev: Array, cur: Array, side: float) -> void:
	var rail_h := 0.9
	var rail_w := 0.34
	var off: float = side * (OV_HALF_W - rail_w * 0.5 - 0.02)
	var l0 := _ov_pt(prev, off - rail_w * 0.5, 0.0)
	var r0 := _ov_pt(prev, off + rail_w * 0.5, 0.0)
	var l1 := _ov_pt(cur, off - rail_w * 0.5, 0.0)
	var r1 := _ov_pt(cur, off + rail_w * 0.5, 0.0)
	var n_prev: Vector3 = prev[3]
	var n_cur: Vector3 = cur[3]
	var t0 := l0 + n_prev * rail_h; var t1 := r0 + n_prev * rail_h
	var t2 := r1 + n_cur * rail_h; var t3 := l1 + n_cur * rail_h
	# top
	mb.add_quad(t0, t1, t2, t3, n_prev)
	# outer & inner faces
	mb.add_quad(l0, l1, t3, t0, prev[2] * -signf(side))
	mb.add_quad(r0, r1, t2, t1, prev[2] * signf(side))


func _pillar_valid(x: float) -> bool:
	var fr := _ov_frame(x)
	var lat: Vector3 = fr[2]
	var center := Vector2(x, _ov_z(x))
	var in_median := false
	for mr in median_rects:
		if mr.has_point(center):
			in_median = true
			break
	if not in_median:
		return false
	var lat2 := Vector2(lat.x, lat.z).normalized()
	var probes := [
		center,
		center + lat2 * 0.8, center - lat2 * 0.8,
		center + Vector2(0.8, 0.0), center - Vector2(0.8, 0.0),
		center + Vector2(0.8, 0.8), center + Vector2(-0.8, 0.8),
		center + Vector2(0.8, -0.8), center + Vector2(-0.8, -0.8),
	]
	for p in probes:
		for rr in road_rects:
			if rr.has_point(p):
				return false
		for br in building_rects:
			if br.has_point(p):
				return false
	return true


func _add_pillar(x: float) -> void:
	var fr := _ov_frame(x)
	var c: Vector3 = fr[0]
	var lat: Vector3 = fr[2]
	var bottom_y: float = c.y - OV_THICK * 0.95
	var cap_h := 0.9
	var col_h: float = maxf(bottom_y - cap_h, 0.5)
	var yaw := atan2(-lat.z, lat.x)
	var basis := Basis(Vector3.UP, yaw)

	# column
	var col := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(1.45, col_h, 1.45)
	col.mesh = cb
	col.material_override = mat_concrete
	col.transform = Transform3D(basis, Vector3(c.x, col_h * 0.5, c.z))
	overpass_root.add_child(col)
	# pier cap beam across the deck width
	var cap := MeshInstance3D.new()
	var capb := BoxMesh.new()
	capb.size = Vector3(10.4, cap_h, 1.55)
	cap.mesh = capb
	cap.material_override = mat_concrete
	cap.transform = Transform3D(basis, Vector3(c.x, bottom_y - cap_h * 0.5, c.z))
	overpass_root.add_child(cap)
	# collider
	_add_box_collider(Vector3(c.x, (col_h + cap_h) * 0.5, c.z), Vector3(1.6, col_h + cap_h, 1.6), yaw)
	pillar_positions.append(Vector3(c.x, 0.0, c.z))


func _add_highway_sign(pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	overpass_root.add_child(root)
	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = Color(0.05, 0.32, 0.20)
	board_mat.roughness = 0.6
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.92, 0.92, 0.90)
	white.roughness = 0.5
	var board := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(10.2, 2.3, 0.14)
	board.mesh = bb
	board.material_override = board_mat
	root.add_child(board)
	var border := MeshInstance3D.new()
	var brb := BoxMesh.new()
	brb.size = Vector3(10.5, 2.6, 0.1)
	border.mesh = brb
	border.material_override = white
	border.position = Vector3(0, 0, -0.03)
	root.add_child(border)
	for px in [-3.6, 3.6]:
		var post := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.28, 7.4, 0.28)
		post.mesh = pb
		post.material_override = mat_concrete
		post.position = Vector3(px, -4.8, -0.12)
		root.add_child(post)
	var lbl := Label3D.new()
	lbl.text = "HELLO CITY EXPRESSWAY"
	lbl.font_size = 64
	lbl.pixel_size = 0.0095
	lbl.modulate = Color(1, 1, 1)
	lbl.outline_size = 10
	lbl.outline_modulate = Color(0.02, 0.14, 0.08)
	lbl.position = Vector3(0, 0.22, 0.09)
	root.add_child(lbl)
	var lbl2 := Label3D.new()
	lbl2.text = "DOWNTOWN  ·  TOMORROW GAMES"
	lbl2.font_size = 32
	lbl2.pixel_size = 0.008
	lbl2.modulate = Color(0.92, 0.95, 0.9)
	lbl2.outline_size = 6
	lbl2.outline_modulate = Color(0.02, 0.14, 0.08)
	lbl2.position = Vector3(0, -0.62, 0.09)
	root.add_child(lbl2)


# ---------------------------------------------------------------------------
# Street furniture: lamps, traffic lights, palms, plaza fountain
# ---------------------------------------------------------------------------

func _build_street_furniture() -> void:
	var lamp_path := MDL + "props/street_light_curved.glb"
	# Avenue street lamps — north side (arm rotated to face road) & south side
	var lamp_xs_n := [-140.0, -105.0, -70.0, -35.0, 0.0, 35.0, 70.0, 105.0, 140.0]
	for lx in lamp_xs_n:
		_place_model(lamp_path, lx, -17.3, 180.0, 6.4, {"parent": furniture_root, "footprint": false})
	var lamp_xs_s := [-122.5, -87.5, -52.5, -17.5, 17.5, 52.5, 87.5, 122.5]
	for lx in lamp_xs_s:
		_place_model(lamp_path, lx, 17.3, 0.0, 6.4, {"parent": furniture_root, "footprint": false})
	# Secondary street lamps (visual only)
	for sx in [-120.0, -60.0, 0.0, 60.0, 120.0]:
		for sz in [-SIDE_Z - 8.5, SIDE_Z + 8.5]:
			_place_model(lamp_path, sx, sz, 180.0 if sz < 0.0 else 0.0, 6.0, {"parent": furniture_root, "footprint": false})

	# Night point lights under six of the avenue lamps
	var light_spots := [Vector3(-70.0, 6.05, 15.1), Vector3(0.0, 6.05, 15.1), Vector3(70.0, 6.05, 15.1), Vector3(-35.0, 6.05, -15.1), Vector3(35.0, 6.05, -15.1), Vector3(105.0, 6.05, -15.1)]
	for lp in light_spots:
		var ol := OmniLight3D.new()
		ol.position = lp
		ol.light_color = Color(1.0, 0.84, 0.62)
		ol.light_energy = 2.3
		ol.omni_range = 26.0
		ol.omni_attenuation = 1.5
		ol.shadow_enabled = false
		ol.visible = false
		lights_root.add_child(ol)
		night_lights.append(ol)

	# Traffic lights at avenue intersections
	var tl_path := MDL + "props/traffic_light.glb"
	for xc in CROSS_XS:
		_place_model(tl_path, xc + 7.4, -17.2, 180.0, 4.2, {"parent": furniture_root, "footprint": false})
		_place_model(tl_path, xc - 7.4, 17.2, 0.0, 4.2, {"parent": furniture_root, "footprint": false})

	# Palms along avenue sidewalks and downtown plaza
	var palm_paths := [MDL + "props/tree_palm.glb", MDL + "props/tree_palm_tall.glb", MDL + "props/tree_palm_short.glb"]
	var palm_pts := [
		Vector2(-140.0, -17.6), Vector2(-87.0, -17.6), Vector2(-52.0, -17.6), Vector2(-17.0, -17.6), Vector2(17.0, -17.6), Vector2(52.0, -17.6), Vector2(87.0, -17.6), Vector2(140.0, -17.6),
		Vector2(-140.0, 17.6), Vector2(-87.0, 17.6), Vector2(-52.0, 17.6), Vector2(-17.0, 17.6), Vector2(17.0, 17.6), Vector2(52.0, 17.6), Vector2(87.0, 17.6), Vector2(140.0, 17.6),
		Vector2(-24.0, -26.0), Vector2(24.0, -36.0), Vector2(-24.0, -52.0), Vector2(20.0, -58.0), Vector2(-14.0, 25.0), Vector2(14.0, 25.0),
	]
	for i in palm_pts.size():
		var pp: Vector2 = palm_pts[i]
		var ph := 6.2 + float(i % 3) * 1.1
		_place_model(palm_paths[i % palm_paths.size()], pp.x, pp.y, float((i * 67) % 360), ph, {"parent": furniture_root, "footprint": false})

	# Plaza fountain (central north block, before the Glass Skyscraper)
	_add_fountain(Vector3(-10.0, SIDEWALK_Y, -29.0))


func _add_fountain(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	furniture_root.add_child(root)
	var basin := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 3.3
	bc.bottom_radius = 3.45
	bc.height = 0.62
	bc.radial_segments = 24
	basin.mesh = bc
	basin.material_override = mat_concrete
	basin.position = Vector3(0, 0.31, 0)
	root.add_child(basin)
	var water := MeshInstance3D.new()
	var wc := CylinderMesh.new()
	wc.top_radius = 2.9
	wc.bottom_radius = 2.9
	wc.height = 0.06
	wc.radial_segments = 24
	water.mesh = wc
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.30, 0.56, 0.74, 0.9)
	wmat.roughness = 0.08
	wmat.metallic = 0.2
	water.material_override = wmat
	water.position = Vector3(0, 0.58, 0)
	root.add_child(water)
	var pillar := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 0.35
	pc.bottom_radius = 0.5
	pc.height = 1.5
	pc.radial_segments = 14
	pillar.mesh = pc
	pillar.material_override = mat_concrete
	pillar.position = Vector3(0, 1.1, 0)
	root.add_child(pillar)
	var bowl := MeshInstance3D.new()
	var bw := CylinderMesh.new()
	bw.top_radius = 1.1
	bw.bottom_radius = 0.5
	bw.height = 0.28
	bw.radial_segments = 18
	bowl.mesh = bw
	bowl.material_override = mat_concrete
	bowl.position = Vector3(0, 1.95, 0)
	root.add_child(bowl)
	_add_box_collider(Vector3(pos.x, pos.y + 0.35, pos.z), Vector3(6.4, 0.7, 6.4), 0.0)


# ---------------------------------------------------------------------------
# Props (CC0 tevy/Kenney + CC BY 4.0 NVIDIA SimReady)
# ---------------------------------------------------------------------------

func _prop(file: String, x: float, z: float, yaw_deg: float, h: float, ground_y: float = SIDEWALK_Y) -> void:
	_place_model(MDL + "props/" + file, x, z, yaw_deg, h, {"parent": props_root, "footprint": false, "ground_y": ground_y})


func _build_props() -> void:
	# Police station forecourt
	_prop("traffic_cone.glb", -11.2, 24.6, 0.0, 0.78)
	_prop("traffic_cone.glb", 11.2, 24.6, 25.0, 0.78)
	_prop("traffic_cone.glb", -11.4, 36.1, 10.0, 0.78)
	_prop("traffic_cone.glb", 11.4, 36.1, 40.0, 0.78)
	_prop("barricade.glb", -13.6, 33.0, 90.0, 0.9)
	_prop("barricade.glb", 13.6, 33.0, 90.0, 0.9)
	_prop("trashcan_blue.glb", 5.6, 37.6, 0.0, 1.05)
	_prop("trashcan_blue.glb", -5.6, 37.6, 20.0, 1.05)

	# Downtown plaza (central north)
	_prop("picnic_table.glb", -20.0, -34.0, 15.0, 0.80)
	_prop("cafe_chair.glb", -16.6, -33.0, 120.0, 0.88)
	_prop("cafe_chair.glb", -22.6, -35.2, 250.0, 0.88)
	_prop("picnic_table.glb", 16.0, -37.5, 75.0, 0.80)
	_prop("cafe_chair.glb", 19.2, -36.2, 200.0, 0.88)
	_prop("trashcan_blue.glb", 12.5, -30.0, 0.0, 1.05)
	_prop("trashcan_blue.glb", -6.5, -44.0, 0.0, 1.05)
	_prop("plant_bush.glb", -26.0, -24.5, 0.0, 1.2)
	_prop("plant_bush.glb", 27.0, -50.0, 40.0, 1.2)
	_prop("plant_bush.glb", -27.0, -60.0, 80.0, 1.2)
	_prop("plant_bush.glb", 10.0, -24.0, 15.0, 1.2)

	# Sidewalk furniture along the avenue
	_prop("trashcan_blue.glb", -34.0, -17.4, 0.0, 1.05)
	_prop("trashcan_blue.glb", 34.0, 17.4, 0.0, 1.05)
	_prop("trashcan_blue.glb", 64.0, -17.4, 30.0, 1.05)
	_prop("dumpster.glb", -44.0, -17.3, 90.0, 1.25)
	_prop("dumpster.glb", 44.0, 17.3, 270.0, 1.25)
	_prop("road_sign_stop.glb", -34.0, 17.4, 180.0, 2.4)
	_prop("road_sign_street.glb", 34.0, -17.4, 0.0, 2.8)
	_prop("road_sign_street.glb", -70.0, 17.4, 180.0, 2.8)

	# Construction yard (outer NW block, col 0 row 0: x -155..-106, z -135..-81)
	_prop("shipping_container.glb", -140.0, -112.0, 90.0, 2.6)
	_prop("shipping_container.glb", -125.0, -99.0, 0.0, 2.6)
	_add_box_collider(Vector3(-140.0, SIDEWALK_Y + 1.3, -112.0), Vector3(6.2, 2.6, 2.6), 0.0)
	_add_box_collider(Vector3(-125.0, SIDEWALK_Y + 1.3, -99.0), Vector3(2.6, 2.6, 6.2), 0.0)
	_prop("crate_plywood.glb", -131.0, -103.5, 20.0, 0.95)
	_prop("crate_plywood.glb", -129.4, -104.2, 60.0, 0.95)
	_prop("crate_plywood.glb", -119.0, -110.0, 10.0, 0.95)
	_prop("pallet.glb", -134.0, -97.0, 30.0, 0.18)
	_prop("pallet.glb", -116.0, -101.0, 0.0, 0.18)
	_prop("drum_steel.glb", -121.5, -105.0, 0.0, 0.9)
	_prop("drum_steel.glb", -120.0, -106.1, 0.0, 0.9)
	_prop("drum_steel.glb", -133.0, -108.5, 0.0, 0.9)
	_prop("barricade.glb", -137.0, -117.0, 15.0, 0.9)
	_prop("barricade.glb", -129.0, -116.5, 10.0, 0.9)
	_prop("traffic_cone.glb", -135.5, -114.5, 0.0, 0.78)
	_prop("traffic_cone.glb", -127.5, -108.5, 0.0, 0.78)
	_prop("traffic_cone.glb", -115.0, -97.5, 0.0, 0.78)
	_prop("rock_large_a.glb", -145.0, -128.0, 0.0, 1.5)

	# Construction yard 2 (outer NE block, col 4 row 0: x 106..155, z -135..-81)
	_prop("shipping_container.glb", 136.0, -113.0, 0.0, 2.6)
	_prop("shipping_container.glb", 148.0, -100.0, 90.0, 2.6)
	_add_box_collider(Vector3(136.0, SIDEWALK_Y + 1.3, -113.0), Vector3(2.6, 2.6, 6.2), 0.0)
	_add_box_collider(Vector3(148.0, SIDEWALK_Y + 1.3, -100.0), Vector3(6.2, 2.6, 2.6), 0.0)
	_prop("crate_plywood.glb", 142.5, -104.0, 15.0, 0.95)
	_prop("crate_plywood.glb", 144.0, -105.0, 55.0, 0.95)
	_prop("drum_steel.glb", 131.0, -104.5, 0.0, 0.9)
	_prop("drum_steel.glb", 132.4, -105.6, 0.0, 0.9)
	_prop("pallet.glb", 139.0, -121.0, 20.0, 0.18)
	_prop("barricade.glb", 130.0, -117.0, 0.0, 0.9)
	_prop("traffic_cone.glb", 133.0, -112.0, 0.0, 0.78)
	_prop("traffic_cone.glb", 140.0, -107.5, 0.0, 0.78)


# ---------------------------------------------------------------------------
# Static collision for slabs/blocks/median
# ---------------------------------------------------------------------------

func _build_static_collision() -> void:
	# Infinite ground boundary at road level (y = 0.05)
	var gb := StaticBody3D.new()
	gb.name = "GroundBoundary"
	gb.collision_layer = 1
	gb.collision_mask = 0
	var gcs := CollisionShape3D.new()
	var wb := WorldBoundaryShape3D.new()
	wb.plane = Plane(Vector3.UP, -ROAD_Y)
	gcs.shape = wb
	gb.add_child(gcs)
	add_child(gb)

	# Blocks (sidewalk-height boxes)
	for ci in COLS.size():
		for ri in ROWS.size():
			var b := _block_outer(ci, ri)
			_add_box_collider(Vector3(b.position.x + b.size.x * 0.5, SIDEWALK_Y * 0.5, b.position.y + b.size.y * 0.5), Vector3(b.size.x, SIDEWALK_Y, b.size.y))
	# Avenue sidewalk strips
	for seg in COLS:
		var w: float = seg.y - seg.x
		var cx: float = (seg.x + seg.y) * 0.5
		_add_box_collider(Vector3(cx, SIDEWALK_Y * 0.5, -17.0), Vector3(w, SIDEWALK_Y, 4.0))
		_add_box_collider(Vector3(cx, SIDEWALK_Y * 0.5, 17.0), Vector3(w, SIDEWALK_Y, 4.0))
		# avenue median (curbed)
		_add_box_collider(Vector3(cx, MEDIAN_Y * 0.5, 0.0), Vector3(w, MEDIAN_Y, MEDIAN_HALF * 2.0))
