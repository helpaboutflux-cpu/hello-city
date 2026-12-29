extends Node3D
# Builds the whole Hello City district procedurally:
#   - layered ground roads + sidewalks + lane markings + crosswalks
#   - city blocks with Mint CC0 buildings + tevy.dev police station landmark
#   - curved elevated overpass (8 m) with ramps and pillars placed ONLY where they
#     stand on the avenue median (never clipping ground roads or buildings)
#   - street furniture, palms and re-used CC0/CC BY props

const TEX := "res://assets/textures/"
const MDL := "res://assets/models/"
const TREE_WIND_SHADER := "res://scripts/tree_wind.gdshader"
const BUILDING_PALETTE := [
	Color(1.0, 0.95, 0.86),   # warm cream / limestone
	Color(0.94, 0.87, 0.76),  # sandstone beige
	Color(0.84, 0.82, 0.78),  # pale stone
	Color(0.80, 0.87, 0.98),  # cool slate blue glazing
	Color(0.90, 0.94, 1.0),   # silver glass
	Color(0.62, 0.64, 0.68),  # charcoal concrete
	Color(0.88, 0.71, 0.58),  # muted terracotta / brick
	Color(0.78, 0.85, 0.78),  # soft sage grey
	Color(0.76, 0.70, 0.64),  # taupe stone
	Color(0.97, 0.90, 0.78),  # pale ochre
]

const AVE_HALF := 15.0
const MEDIAN_HALF := 6.0
const AVE_SW_HALF := 19.0
const AVE_LEN := 420.0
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

# Overpass (v0.3: extended to span the whole expanded city: flat -295..295, ramps land at +-340)
const OV_FLAT_HALF := 295.0
const OV_END := 340.0
const OV_H := 8.0
const OV_HALF_W := 5.0
const OV_THICK := 0.9

# ===================== v0.3 map expansion =====================
const PLAYABLE_HALF := 420.0
# Hello Ring (rectangular loop boulevard around downtown)
const RING_C := 185.0
const RING_Z := 170.0
const RING_INNER_X := 177.0
const RING_OUTER_X := 193.0
const RING_INNER_Z := 162.0
const RING_OUTER_Z := 178.0
# Outer north-south boulevards (x = +-300) and outer east-west roads (z = -300 / +300)
const OUTER_NS_IN := 293.0
const OUTER_NS_OUT := 307.0
const OUTER_ROAD_LIMIT := 410.0
# Coastline / Waterfront (south, +Z)
const COAST_IN := 293.0
const COAST_OUT := 307.0
const BOARDWALK_Z0 := 307.0
const BOARDWALK_Z1 := 318.0
const BEACH_Z1 := 360.0
const SHORE_Z := 360.0
const SHORE_BLOCK_Z := 353.0
const PIER_X_HALF := 5.0
const PIER_Z1 := 420.0
const BEACH_Y := 0.11
const BOARDWALK_Y := 0.34
# Central Park (north of the ring)
const PARK_RECT := Rect2(-293.0, -293.0, 586.0, 115.0)
const PARK_Y := 0.16
# Avenue carriageway segments, split at every junction so road slabs never overlap/z-fight.
const AVE_SEGS := [Vector2(-420.0, -307.0), Vector2(-293.0, -193.0), Vector2(-177.0, -106.0), Vector2(-94.0, -46.0), Vector2(-34.0, 34.0), Vector2(46.0, 94.0), Vector2(106.0, 177.0), Vector2(193.0, 293.0), Vector2(307.0, 420.0)]
# Extra avenue median + sidewalk strips outside the 5 core columns.
const AVE_EXTRA_SEGS := [Vector2(-420.0, -307.0), Vector2(-293.0, -193.0), Vector2(-177.0, -155.0), Vector2(155.0, 177.0), Vector2(193.0, 293.0), Vector2(307.0, 420.0)]
# Side street extension segments (z = +-75).
const SIDE_EXTRA_SEGS := [Vector2(-420.0, -307.0), Vector2(-293.0, -193.0), Vector2(-177.0, -155.0), Vector2(155.0, 177.0), Vector2(193.0, 293.0), Vector2(307.0, 420.0)]
# Outer residential / midtown / waterfront / hills parcel definitions (all between roads, no overlaps).
const OUTER_PARCELS := [
	{"rect": Rect2(193.0, -178.0, 100.0, 97.0), "kind": "midtown"},
	{"rect": Rect2(193.0, -69.0, 100.0, 50.0), "kind": "midtown"},
	{"rect": Rect2(193.0, 19.0, 100.0, 50.0), "kind": "midtown"},
	{"rect": Rect2(193.0, 81.0, 100.0, 97.0), "kind": "midtown"},
	{"rect": Rect2(307.0, -293.0, 113.0, 212.0), "kind": "residential"},
	{"rect": Rect2(307.0, -69.0, 113.0, 50.0), "kind": "residential"},
	{"rect": Rect2(307.0, 19.0, 113.0, 50.0), "kind": "residential"},
	{"rect": Rect2(307.0, 81.0, 113.0, 97.0), "kind": "midtown"},
	{"rect": Rect2(-293.0, -178.0, 100.0, 97.0), "kind": "midtown"},
	{"rect": Rect2(-293.0, -69.0, 100.0, 50.0), "kind": "midtown"},
	{"rect": Rect2(-293.0, 19.0, 100.0, 50.0), "kind": "midtown"},
	{"rect": Rect2(-293.0, 81.0, 100.0, 97.0), "kind": "midtown"},
	{"rect": Rect2(-420.0, -293.0, 113.0, 212.0), "kind": "residential"},
	{"rect": Rect2(-420.0, -69.0, 113.0, 50.0), "kind": "residential"},
	{"rect": Rect2(-420.0, 19.0, 113.0, 50.0), "kind": "residential"},
	{"rect": Rect2(-420.0, 81.0, 113.0, 97.0), "kind": "midtown"},
	{"rect": Rect2(-420.0, 178.0, 113.0, 115.0), "kind": "waterfront"},
	{"rect": Rect2(-293.0, 178.0, 187.0, 115.0), "kind": "waterfront"},
	{"rect": Rect2(-94.0, 178.0, 48.0, 115.0), "kind": "waterfront"},
	{"rect": Rect2(-34.0, 178.0, 68.0, 115.0), "kind": "waterfront"},
	{"rect": Rect2(46.0, 178.0, 48.0, 115.0), "kind": "waterfront"},
	{"rect": Rect2(106.0, 178.0, 187.0, 115.0), "kind": "waterfront"},
	{"rect": Rect2(307.0, 178.0, 113.0, 115.0), "kind": "waterfront"},
	{"rect": Rect2(-420.0, -420.0, 840.0, 113.0), "kind": "hills"},
]
const OUTER_PALETTE := [
	Color(0.97, 0.82, 0.68), Color(0.99, 0.91, 0.72), Color(0.72, 0.86, 0.97), Color(0.80, 0.94, 0.83),
	Color(0.97, 0.83, 0.89), Color(0.87, 0.83, 0.97), Color(0.99, 0.95, 0.71), Color(0.82, 0.91, 0.89),
	Color(0.94, 0.75, 0.62), Color(0.75, 0.85, 0.91), Color(0.91, 0.89, 0.81), Color(0.86, 0.95, 0.73),
]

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

# v0.2: dense skyline, tinted buildings, trees, rooftop access & helipads
var reserved_rects: Array[Rect2] = []
var tree_positions: Array[Vector3] = []
var tree_count: int = 0
var palm_count: int = 0
var plane_count: int = 0
var tree_wind_material_count: int = 0
var ring_building_count: int = 0
var ring_triangles: int = 0
var roof_info: Dictionary = {}
var ground_heli_pad: Vector3 = Vector3.ZERO
var ground_pad_yaw: float = 0.0
var _tree_mat_cache: Dictionary = {}
var _tint_counter: int = 0
var _rng_fill := RandomNumberGenerator.new()

# v0.3 map expansion state
var outer_building_count: int = 0
var outer_triangle_count: int = 0
var outer_multimesh_count: int = 0
var outer_building_rects: Array[Rect2] = []
var mm_tree_count: int = 0
var park_tree_count: int = 0
var greenbelt_tree_count: int = 0
var boardwalk_palm_count: int = 0
var lamp_multimesh_count: int = 0
var ring_road_rects: Array[Rect2] = []
var district_rects: Dictionary = {}
var overpass_span_x: float = 0.0
var beach_rect: Rect2
var boardwalk_rect: Rect2
var ocean_rect: Rect2
var pier_rect: Rect2
var park_plaza_center: Vector2 = Vector2(0.0, -235.0)
var mat_sand: StandardMaterial3D
var mat_wood: StandardMaterial3D
var mat_ocean: StandardMaterial3D
var mat_ocean_mid: StandardMaterial3D
var mat_ocean_shallow: StandardMaterial3D
var mat_foam: StandardMaterial3D
var water_nodes: Array = []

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
var mat_pad: StandardMaterial3D
var mat_pad_line: StandardMaterial3D
var mat_glow: StandardMaterial3D
var mat_dark_metal: StandardMaterial3D
var mat_ledge: StandardMaterial3D
var mat_water: StandardMaterial3D

# v0.3.1 night lighting (street-lamp bulbs + pooled OmniLight3D + warm window lights)
var lamp_points: Array = []              # Vector3 light anchors (lamp head positions)
var lamp_point_count: int = 0
var lamp_pool: Array = []                # OmniLight3D pool (repositioned near the player)
var night_lamp_mat: StandardMaterial3D   # emissive bulb material (energy 0 at day)
var lamp_glow_mmi: MultiMeshInstance3D
var window_mats: Dictionary = {}         # "warm" / "cream" emissive window materials
var window_mmi_early: Array = []         # sunset+ subset
var window_mmi_late: Array = []          # night-only full set
var window_early_count: int = 0
var window_late_count: int = 0
var station_emissive_mats: Array = []    # [{mat, base}] police-station emissive materials
var night_factor: float = 0.0
var _building_light_records: Array = []
var _window_profiles: Dictionary = {}
var _night_win_groups: Dictionary = {}
const NIGHT_WIN_SLICES := 48
const LAMP_POOL_SIZE := 12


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
	_build_expansion_ground()
	_build_road_markings()
	_build_expansion_markings()
	_build_buildings()
	_build_expansion_buildings()
	_build_landmark_rooftop()
	_build_ground_helipad()
	_build_skyline_ring()
	_build_overpass()
	_build_street_furniture()
	_build_expansion_furniture()
	_build_trees()
	_build_expansion_trees()
	_build_props()
	_build_night_lighting()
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
	# v0.2: darker, contrastier ground albedos + subtle glossy road catchlight (day no longer blows out white).
	mat_asphalt = _texmat("asphalt-albedo.jpg", Color(0.66, 0.67, 0.70), 0.20, "asphalt-normal.jpg", 0.68)
	mat_asphalt.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat_asphalt.metallic_specular = 0.55
	mat_pavers = _texmat("pavers-albedo.jpg", Color(0.72, 0.71, 0.69), 0.42, "pavers-normal.jpg", 0.86)
	mat_concrete = _texmat("concrete-albedo.jpg", Color(0.76, 0.76, 0.74), 0.28, "concrete-normal.jpg", 0.86)
	mat_grass = _texmat("grass-albedo.jpg", Color(0.58, 0.70, 0.50), 0.07)
	mat_median = _texmat("grass-albedo.jpg", Color(0.60, 0.72, 0.50), 0.33)
	mat_white = _flatmat(Color(0.78, 0.78, 0.73))
	mat_yellow = _flatmat(Color(0.83, 0.66, 0.20))
	mat_rail = _texmat("concrete-albedo.jpg", Color(0.80, 0.80, 0.78), 0.5, "concrete-normal.jpg", 0.85)
	mat_ledge = _texmat("concrete-albedo.jpg", Color(0.70, 0.71, 0.72), 0.5, "concrete-normal.jpg", 0.8)
	mat_pad = StandardMaterial3D.new()
	mat_pad.albedo_color = Color(0.16, 0.17, 0.19)
	mat_pad.roughness = 0.78
	mat_pad.metallic = 0.05
	mat_pad_line = _flatmat(Color(0.88, 0.88, 0.84))
	mat_glow = StandardMaterial3D.new()
	mat_glow.albedo_color = Color(0.72, 0.95, 1.0)
	mat_glow.emission_enabled = true
	mat_glow.emission = Color(0.40, 0.86, 1.0)
	mat_glow.emission_energy_multiplier = 2.6
	mat_dark_metal = StandardMaterial3D.new()
	mat_dark_metal.albedo_color = Color(0.11, 0.13, 0.16)
	mat_dark_metal.roughness = 0.38
	mat_dark_metal.metallic = 0.55
	# v0.3: waterfront / park materials
	mat_sand = _texmat("pavers-albedo.jpg", Color(0.96, 0.87, 0.65), 0.10, "", 0.96)
	mat_wood = _texmat("pavers-albedo.jpg", Color(0.66, 0.47, 0.29), 0.36, "pavers-normal.jpg", 0.82)
	mat_water = StandardMaterial3D.new()
	mat_water.albedo_color = Color(0.16, 0.48, 0.62, 0.82)
	mat_water.roughness = 0.08
	mat_water.metallic = 0.22
	mat_ocean = _water_mat(Color(0.035, 0.25, 0.50), 0.12, 0.32)
	mat_ocean_mid = _water_mat(Color(0.05, 0.36, 0.61), 0.09, 0.28)
	mat_ocean_shallow = _water_mat(Color(0.10, 0.53, 0.66), 0.06, 0.18)
	mat_foam = StandardMaterial3D.new()
	mat_foam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_foam.albedo_color = Color(0.93, 0.97, 1.0)


func _water_mat(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = 0.62
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return m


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
	# Outskirts grass (y = 0) — v0.3 widened to carry the distant skyline ring
	_slab(-760.0, -760.0, 760.0, 760.0, 0.0, 0.8, mat_grass)

	# Avenue carriageways (z -15..-6 and 6..15) split at every junction so slabs never overlap
	for seg in AVE_SEGS:
		_slab(seg.x, -AVE_HALF, seg.y, -MEDIAN_HALF, ROAD_Y, 0.9, mat_asphalt)
		_slab(seg.x, MEDIAN_HALF, seg.y, AVE_HALF, ROAD_Y, 0.9, mat_asphalt)
		road_rects.append(Rect2(seg.x, -AVE_HALF, seg.y - seg.x, AVE_HALF - MEDIAN_HALF))
		road_rects.append(Rect2(seg.x, MEDIAN_HALF, seg.y - seg.x, AVE_HALF - MEDIAN_HALF))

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
	# v0.3: ring road & outer boulevard junctions also break the avenue lane lines
	for jx in [RING_INNER_X, OUTER_NS_IN]:
		skip_ave.append(Vector2(jx - 3.8, jx + (OUTER_NS_OUT - OUTER_NS_IN) + 3.8 if jx == OUTER_NS_IN else jx + (RING_OUTER_X - RING_INNER_X) + 3.8))
		skip_ave.append(Vector2(-skip_ave[skip_ave.size() - 1].y, -skip_ave[skip_ave.size() - 1].x))
	skip_ave.sort_custom(func(a, b): return a.x < b.x)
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


func _gloss_for(file: String) -> Dictionary:
	# Realistic matte-vs-shiny contrast: glass towers glossy, stone/brick matte.
	if file.contains("glass_skyscraper"):
		return {"rough": 0.16, "metal": 0.55, "spec": 0.62}
	if file.contains("modern_office"):
		return {"rough": 0.26, "metal": 0.36, "spec": 0.58}
	if file.contains("japanese"):
		return {"rough": 0.76, "metal": 0.06, "spec": 0.45}
	if file.contains("kenney"):
		return {"rough": 0.56, "metal": 0.14, "spec": 0.5}
	return {"rough": 0.8, "metal": 0.05, "spec": 0.45}


func _next_tint() -> Color:
	# Deterministic palette walk so neighbouring buildings never share the same tint.
	var i: int = (_tint_counter * 3 + int(_tint_counter / 2)) % BUILDING_PALETTE.size()
	_tint_counter += 1
	return BUILDING_PALETTE[i]


func _apply_tint(inst: Node3D, tint: Color, gloss: Dictionary) -> void:
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(s)
			if src is StandardMaterial3D:
				var sm: StandardMaterial3D = src as StandardMaterial3D
				var mat: StandardMaterial3D = sm.duplicate()
				var c: Color = sm.albedo_color
				mat.albedo_color = Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, c.a)
				if gloss.has("rough"):
					mat.roughness = float(gloss["rough"])
				if gloss.has("metal"):
					mat.metallic = float(gloss["metal"])
				if gloss.has("spec"):
					mat.metallic_specular = float(gloss["spec"])
				mi.set_surface_override_material(s, mat)
			elif src == null:
				var mat2 := StandardMaterial3D.new()
				mat2.albedo_color = tint
				mat2.roughness = float(gloss.get("rough", 0.8))
				mat2.metallic = float(gloss.get("metal", 0.05))
				mi.set_surface_override_material(s, mat2)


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
	if opts.has("tint") or opts.has("gloss"):
		_apply_tint(inst, opts.get("tint", Color.WHITE), opts.get("gloss", {}))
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
	return {"w": w, "d": d, "h": target_h, "cx": cx, "cz": cz, "inst": inst}


func _add_box_collider(pos: Vector3, size: Vector3, yaw: float = 0.0, layer_body: StaticBody3D = null) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	(layer_body if layer_body != null else world_body).add_child(cs)


func _place_building(file: String, cx: float, cz: float, yaw_deg: float, h: float, collide_h: float = -1.0, tint: Color = Color(0, 0, 0, 0)) -> Dictionary:
	var use_tint: Color = tint if tint.a > 0.0 else _next_tint()
	var gloss := _gloss_for(file)
	var d := _place_model(MDL + "buildings/" + file, cx, cz, yaw_deg, h, {"collide": true, "collide_h": (collapse_h(collide_h, h)), "tint": use_tint, "gloss": gloss})
	building_count += 1
	if not d.is_empty():
		_building_light_records.append({"file": file, "cx": cx, "cz": cz, "yaw": yaw_deg, "h": h, "kind": "core"})
	return d


func collapse_h(collide_h: float, h: float) -> float:
	return collide_h if collide_h > 0.0 else h


func _build_buildings() -> void:
	_tint_counter = 0
	# --- Central north: 60 m glass landmark + fountain plaza (front faces +Z toward the plaza) ---
	var landmark := _place_building("mint_glass_skyscraper.glb", 0.0, -45.0, 0.0, 60.0, -1.0, Color(0.88, 0.94, 1.0))
	_place_building("mint_japanese_building.glb", 23.0, -28.0, 0.0, 18.0, -1.0, Color(0.98, 0.86, 0.72))
	# Dense downtown infill around the glass tower (fountain plaza & tower entrance stay clear)
	_place_building("mint_modern_office.glb", -21.0, -56.0, 0.0, 40.0, -1.0, Color(0.74, 0.82, 0.94))
	_place_building("mint_japanese_building.glb", -24.2, -41.5, 0.0, 19.0, -1.0, Color(0.90, 0.72, 0.58))
	_place_building("mint_glass_skyscraper.glb", 21.5, -57.0, 0.0, 42.0, -1.0, Color(0.84, 0.90, 0.98))
	_place_building("mint_japanese_building.glb", 24.2, -41.5, 0.0, 20.0, -1.0, Color(0.88, 0.84, 0.76))
	var lw: float = float(landmark.get("w", 14.9))
	var ld: float = float(landmark.get("d", 15.2))
	roof_info = {
		"cx": 0.0, "cz": -45.0, "w": lw, "d": ld,
		"top_y": SIDEWALK_Y + 60.0,           # building collider top
		"deck_y": SIDEWALK_Y + 60.0 + 0.06,    # walkable roof deck top
		"front_z": -45.0 + ld * 0.5,
	}
	# keep the plaza / fountain / tower entrance zone free of further buildings
	reserved_rects.append(Rect2(-4.8, -45.0 + ld * 0.5 - 0.4, 9.6, 6.6))
	reserved_rects.append(Rect2(-15.5, -35.5, 11.5, 11.0))

	# --- Police Station (central south block) ---
	var st_raw_h := 19.36
	var ps := _place_model(MDL + "buildings/tevy_police_station.glb", STATION_POS.x, STATION_POS.y, STATION_YAW, st_raw_h * STATION_SCALE, {"collide": false, "footprint": false})
	building_count += 1
	if not ps.is_empty():
		_collect_emissive_overrides(ps["inst"])
		_add_box_collider(Vector3(STATION_POS.x, SIDEWALK_Y + 5.0, STATION_POS.y), Vector3(float(ps["w"]), 10.0, float(ps["d"])), deg_to_rad(STATION_YAW))
		# building footprint rect (kept inside its own block; the forecourt north of it stays free)
		building_rects.append(Rect2(STATION_POS.x - float(ps["w"]) * 0.5, STATION_POS.y - float(ps["d"]) * 0.5, float(ps["w"]), float(ps["d"])))
	# Police forecourt parking spots (cars parked neatly facing the avenue)
	for px in [-7.4, -2.5, 2.5, 7.4]:
		parked_police_spots.append({"pos": Vector2(px, 30.6), "yaw_deg": 180.0})
	# Forecourt + driveway stay open: no buildings in this rectangle
	reserved_rects.append(Rect2(-15.0, 20.0, 30.0, 42.0))
	# Dense side buildings on the station block (west & east of the forecourt)
	_place_building("mint_japanese_building.glb", -22.5, 34.0, 0.0, 18.0)
	_place_building("mint_japanese_building.glb", -22.5, 55.0, 0.0, 20.0)
	_place_building("mint_japanese_building.glb", 22.5, 34.0, 0.0, 17.0)
	_place_building("mint_japanese_building.glb", 22.5, 55.0, 0.0, 21.0)

	# --- Inner corner blocks (packed tight around the landmarks) ---
	_place_building("mint_modern_office.glb", -74.0, -48.0, 0.0, 54.0, -1.0, Color(0.72, 0.80, 0.93))
	_place_building("mint_japanese_building.glb", -55.5, -28.5, 0.0, 16.0, -1.0, Color(0.98, 0.85, 0.70))
	_place_building("mint_japanese_building.glb", -56.8, -53.5, 0.0, 22.0)
	_place_building("mint_japanese_building.glb", -67.0, -27.5, 0.0, 15.0)
	_place_building("mint_japanese_building.glb", -84.5, -30.0, 0.0, 18.0)

	_place_building("mint_modern_office.glb", 74.0, -48.0, 0.0, 54.0, -1.0, Color(0.76, 0.83, 0.95))
	_place_building("mint_japanese_building.glb", 55.5, -28.5, 0.0, 16.0, -1.0, Color(0.86, 0.74, 0.60))
	_place_building("mint_japanese_building.glb", 57.0, -53.5, 0.0, 22.0)
	_place_building("mint_japanese_building.glb", 67.0, -27.5, 0.0, 15.0)
	_place_building("mint_japanese_building.glb", 84.5, -30.0, 0.0, 18.0)

	_place_building("mint_glass_skyscraper.glb", -70.0, 44.0, 90.0, 58.0, -1.0, Color(0.78, 0.86, 0.98))
	_place_building("mint_japanese_building.glb", -55.0, 59.0, 0.0, 18.0)
	_place_building("mint_japanese_building.glb", -84.5, 27.5, 90.0, 14.0)
	_place_building("mint_japanese_building.glb", -81.5, 58.0, 0.0, 20.0)
	_place_building("mint_japanese_building.glb", -56.0, 43.0, 0.0, 22.0)
	_place_building("mint_japanese_building.glb", -66.0, 57.0, 0.0, 18.0)

	_place_building("mint_modern_office.glb", 74.0, 48.0, 0.0, 54.0, -1.0, Color(0.78, 0.80, 0.86))
	_place_building("mint_japanese_building.glb", 55.0, 28.5, 0.0, 16.0)
	_place_building("mint_japanese_building.glb", 57.0, 57.0, 0.0, 20.0)
	_place_building("mint_glass_skyscraper.glb", 56.5, 43.0, 0.0, 38.0)

	# --- Outer blocks: dense packed filler skyline (deterministic RNG) ---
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


var _model_size_cache: Dictionary = {}


func _model_size(file: String) -> Vector3:
	if _model_size_cache.has(file):
		return _model_size_cache[file]
	var scn: PackedScene = load(MDL + "buildings/" + file)
	if scn == null:
		return Vector3(1, 1, 1)
	var inst: Node3D = scn.instantiate()
	var ab := _model_aabb(inst)
	inst.free()
	var sz := Vector3(maxf(ab.size.x, 0.01), maxf(ab.size.y, 0.01), maxf(ab.size.z, 0.01))
	_model_size_cache[file] = sz
	return sz


func _fill_outer_block(ci: int, ri: int, rng: RandomNumberGenerator) -> void:
	# Rejection-packed dense block: mostly cheap Kenney mid/high-rise, at most one Mint Japanese building.
	var usable := _usable(ci, ri)
	var placed := 0
	var used_japanese := false
	var target: int = 10 + (ci * 3 + ri) % 3
	for attempt in 320:
		if placed >= target:
			break
		var use_jp := (not used_japanese) and rng.randf() < 0.11
		var file := ""
		var kh := 18.0
		if use_jp:
			file = "mint_japanese_building.glb"
			kh = rng.randf_range(15.0, 26.0)
		else:
			var r := rng.randf()
			if r < 0.18:
				file = "kenney_low_detail_building_wide_a.glb"
				kh = rng.randf_range(13.0, 24.0)
			elif r < 0.40:
				var low_names := ["a", "b", "c", "d", "e", "f"]
				file = "kenney_low_detail_building_" + low_names[rng.randi() % 6] + ".glb"
				kh = rng.randf_range(16.0, 30.0)
			else:
				var sk_names := ["a", "b", "c", "d", "e"]
				file = "kenney_building_skyscraper_" + sk_names[rng.randi() % 5] + ".glb"
				kh = rng.randf_range(22.0, 48.0)
		var sz := _model_size(file)
		var s: float = kh / sz.y
		var ww: float = sz.x * s
		var dd: float = sz.z * s
		var yaw_deg: float = float(rng.randi() % 4) * 90.0
		var ex := dd if (int(yaw_deg) == 90 or int(yaw_deg) == 270) else ww
		var ez := ww if (int(yaw_deg) == 90 or int(yaw_deg) == 270) else dd
		if ex > usable.size.x - 1.0 or ez > usable.size.y - 1.0:
			continue
		var cx := rng.randf_range(usable.position.x + ex * 0.5 + 0.5, usable.end.x - ex * 0.5 - 0.5)
		var cz := rng.randf_range(usable.position.y + ez * 0.5 + 0.5, usable.end.y - ez * 0.5 - 0.5)
		var fr := Rect2(cx - ex * 0.5, cz - ez * 0.5, ex, ez).grow(0.85)
		if not _rect_free(fr, usable):
			continue
		_place_building(file, cx, cz, yaw_deg, kh)
		placed += 1
		if use_jp:
			used_japanese = true


func _rect_free(r: Rect2, usable: Rect2) -> bool:
	if r.position.x < usable.position.x or r.position.y < usable.position.y or r.end.x > usable.end.x or r.end.y > usable.end.y:
		return false
	for br in building_rects:
		if br.intersects(r):
			return false
	for rr in reserved_rects:
		if rr.intersects(r):
			return false
	return true


# ---------------------------------------------------------------------------
# Rooftop access (glass landmark) + helipad visuals
# ---------------------------------------------------------------------------

func _add_helipad_visual(center: Vector3, radius: float) -> void:
	# center = pad surface centre. All meshes are visual only (deck collider already handles standing).
	var disc := MeshInstance3D.new()
	var dc := CylinderMesh.new()
	dc.top_radius = radius
	dc.bottom_radius = radius
	dc.height = 0.05
	dc.radial_segments = 28
	disc.mesh = dc
	disc.material_override = mat_pad
	disc.position = center + Vector3(0.0, 0.03, 0.0)
	buildings_root.add_child(disc)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius - 0.42
	tm.outer_radius = radius - 0.18
	tm.rings = 28
	tm.ring_segments = 8
	ring.mesh = tm
	ring.material_override = mat_pad_line
	ring.position = center + Vector3(0.0, 0.065, 0.0)
	buildings_root.add_child(ring)
	# White "H" marking lying flat on the pad
	for sx in [-1.0, 1.0]:
		var bar := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.42, 0.03, radius * 0.95)
		bar.mesh = bb
		bar.material_override = mat_pad_line
		bar.position = center + Vector3(sx * radius * 0.24, 0.07, 0.0)
		buildings_root.add_child(bar)
	var cross := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(radius * 0.48, 0.03, 0.42)
	cross.mesh = cb
	cross.material_override = mat_pad_line
	cross.position = center + Vector3(0.0, 0.07, 0.0)
	buildings_root.add_child(cross)


func _build_landmark_rooftop() -> void:
	if roof_info.is_empty():
		return
	var cx: float = float(roof_info["cx"])
	var cz: float = float(roof_info["cz"])
	var w: float = float(roof_info["w"])
	var d: float = float(roof_info["d"])
	var deck_y: float = float(roof_info["deck_y"])
	var front_z: float = cz + d * 0.5
	var back_z: float = cz - d * 0.5

	# --- Roof deck slab + collider ---
	_slab(cx - w * 0.5 - 0.15, cz - d * 0.5 - 0.15, cx + w * 0.5 + 0.15, cz + d * 0.5 + 0.15, deck_y, 0.5, mat_concrete, buildings_root)
	_add_box_collider(Vector3(cx, deck_y - 2.0, cz), Vector3(w + 0.3, 4.0, d + 0.3))

	# --- Waist-high safety ledges (player jump clears them easily) ---
	var ledge_h := 0.55
	var ledge_t := 0.32
	var lx := w * 0.5 + 0.1
	var lz := d * 0.5 + 0.1
	var ledge_defs := [
		[Vector3(cx, deck_y + ledge_h * 0.5, cz - lz + ledge_t * 0.5), Vector3(w + 0.3, ledge_h, ledge_t)],
		[Vector3(cx, deck_y + ledge_h * 0.5, cz + lz - ledge_t * 0.5), Vector3(w + 0.3, ledge_h, ledge_t)],
		[Vector3(cx - lx + ledge_t * 0.5, deck_y + ledge_h * 0.5, cz), Vector3(ledge_t, ledge_h, d + 0.3)],
		[Vector3(cx + lx - ledge_t * 0.5, deck_y + ledge_h * 0.5, cz), Vector3(ledge_t, ledge_h, d + 0.3)],
	]
	for ld in ledge_defs:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = ld[1]
		mi.mesh = bm
		mi.material_override = mat_ledge
		mi.position = ld[0]
		buildings_root.add_child(mi)
		_add_box_collider(ld[0], ld[1])

	# --- Helipad on the roof (rear half of the deck) ---
	var pad_r := clampf(minf(w, d) * 0.5 - 1.6, 3.0, 4.4)
	var pad_c := Vector3(cx, deck_y, back_z + 2.0 + pad_r)
	_add_helipad_visual(pad_c, pad_r)
	roof_info["pad_center"] = pad_c + Vector3(0.0, 0.02, 0.0)
	roof_info["pad_yaw"] = 0.0

	# --- Rooftop elevator hut (return to ground) ---
	var hut_x := cx + 3.4
	var hut_z := front_z - 1.7
	var hut := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(2.0, 2.5, 1.4)
	hut.mesh = hb
	hut.material_override = mat_dark_metal
	hut.position = Vector3(hut_x, deck_y + 1.25, hut_z)
	buildings_root.add_child(hut)
	_add_box_collider(Vector3(hut_x, deck_y + 1.25, hut_z), Vector3(2.0, 2.5, 1.4))
	var door := MeshInstance3D.new()
	var db := BoxMesh.new()
	db.size = Vector3(1.1, 2.0, 0.08)
	door.mesh = db
	door.material_override = mat_glow
	door.position = Vector3(hut_x, deck_y + 1.05, hut_z - 0.72)
	buildings_root.add_child(door)
	var roof_ring := MeshInstance3D.new()
	var rrc := CylinderMesh.new()
	rrc.top_radius = 1.05
	rrc.bottom_radius = 1.05
	rrc.height = 0.04
	rrc.radial_segments = 22
	roof_ring.mesh = rrc
	roof_ring.material_override = mat_glow
	roof_ring.position = Vector3(hut_x, deck_y + 0.035, hut_z - 2.1)
	buildings_root.add_child(roof_ring)
	roof_info["elevator_roof"] = Vector3(hut_x, deck_y + 0.05, hut_z - 2.1)

	# --- Ground-floor glowing elevator door + entry ring (plaza side of the tower) ---
	var frame := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(2.7, 3.3, 0.26)
	frame.mesh = fb
	frame.material_override = mat_dark_metal
	frame.position = Vector3(cx, SIDEWALK_Y + 1.55, front_z + 0.14)
	buildings_root.add_child(frame)
	var gdoor := MeshInstance3D.new()
	var gdb := BoxMesh.new()
	gdb.size = Vector3(1.9, 2.7, 0.10)
	gdoor.mesh = gdb
	gdoor.material_override = mat_glow
	gdoor.position = Vector3(cx, SIDEWALK_Y + 1.45, front_z + 0.30)
	buildings_root.add_child(gdoor)
	var lbl := Label3D.new()
	lbl.text = "ROOF · 옥상"
	lbl.font = load("res://assets/fonts/Pretendard-Bold.otf")
	lbl.font_size = 48
	lbl.pixel_size = 0.008
	lbl.modulate = Color(0.85, 0.97, 1.0)
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.02, 0.06, 0.10)
	lbl.position = Vector3(cx, SIDEWALK_Y + 3.75, front_z + 0.34)
	buildings_root.add_child(lbl)
	var gring := MeshInstance3D.new()
	var grc := CylinderMesh.new()
	grc.top_radius = 1.05
	grc.bottom_radius = 1.05
	grc.height = 0.04
	grc.radial_segments = 22
	gring.mesh = grc
	gring.material_override = mat_glow
	gring.position = Vector3(cx, SIDEWALK_Y + 0.035, front_z + 2.4)
	buildings_root.add_child(gring)
	roof_info["elevator_ground"] = Vector3(cx, SIDEWALK_Y + 0.05, front_z + 2.4)


func _build_ground_helipad() -> void:
	# Ground-level helipad on the plaza east side so the helicopter is easy to find on foot.
	var c := Vector3(12.0, SIDEWALK_Y, -27.5)
	_add_helipad_visual(c, 4.5)
	# thin collision-free deck is the block slab itself (SIDEWALK_Y)
	ground_heli_pad = c + Vector3(0.0, 0.02, 0.0)
	ground_pad_yaw = 0.0
	# keep the pad clear of buildings
	reserved_rects.append(Rect2(c.x - 5.0, c.z - 5.0, 10.0, 10.0))


# ---------------------------------------------------------------------------
# Distant skyline ring (MultiMesh: 1 draw batch per model, low draw calls)
# ---------------------------------------------------------------------------

func _ring_file(key: String) -> String:
	if key == "low_wide":
		return "kenney_low_detail_building_wide_a.glb"
	if key.begins_with("low_"):
		return "kenney_low_detail_building_" + key.substr(4) + ".glb"
	return "kenney_building_skyscraper_" + key.substr(4) + ".glb"


func _build_skyline_ring() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026122903
	var sk_models := ["a", "b", "c", "d", "e"]
	var groups: Dictionary = {}
	var placed_pos: Array = []
	var tries := 0
	var target := 96
	# v0.3: the horizon ring now wraps the expanded 840 m city — east / west / north bands
	# (the south side is open ocean, so no ring buildings are placed across the bay).
	var ring_bands := [
		Rect2(-650.0, -450.0, 198.0, 800.0),
		Rect2(452.0, -450.0, 198.0, 800.0),
		Rect2(-650.0, -650.0, 1300.0, 196.0),
	]
	while placed_pos.size() < target and tries < 14000:
		tries += 1
		var band: Rect2 = ring_bands[rng.randi() % 3]
		var x := rng.randf_range(band.position.x, band.end.x)
		var z := rng.randf_range(band.position.y, band.end.y)
		var is_low := rng.randf() < 0.22
		var key := ""
		var h := 0.0
		if is_low:
			key = "low_wide" if rng.randf() < 0.5 else "low_" + ["a", "c", "e"][rng.randi() % 3]
			h = rng.randf_range(16.0, 30.0)
		else:
			key = "sky_" + sk_models[rng.randi() % sk_models.size()]
			var dist_fade: float = 1.0 - 0.24 * clampf((Vector2(x, z).length() - 440.0) / 300.0, 0.0, 1.0)
			h = rng.randf_range(38.0, 92.0) * dist_fade
		var sz := _model_size(_ring_file(key))
		var s: float = h / sz.y
		var fp: float = maxf(sz.x, sz.z) * s
		var ok := true
		for pp in placed_pos:
			var pd: float = (pp["pos"] as Vector2).distance_to(Vector2(x, z))
			var min_sep: float = maxf((fp + float(pp["fp"])) * 0.58 + 2.5, 12.0)
			if pd < min_sep:
				ok = false
				break
		if not ok:
			continue
		placed_pos.append({"pos": Vector2(x, z), "fp": fp})
		if not groups.has(key):
			groups[key] = []
		var yaw_deg: float = float(rng.randi() % 4) * 90.0 + rng.randf_range(-8.0, 8.0)
		groups[key].append({"x": x, "z": z, "yaw": deg_to_rad(yaw_deg), "s": s, "h": h, "tint": _next_tint()})
	for key in groups.keys():
		var file: String = _ring_file(key)
		var items: Array = groups[key]
		var scn: PackedScene = load(MDL + "buildings/" + file)
		if scn == null:
			continue
		var tmp: Node3D = scn.instantiate()
		var mi0: MeshInstance3D = null
		for m in tmp.find_children("*", "MeshInstance3D", true, false):
			mi0 = m
			break
		if mi0 == null or mi0.mesh == null:
			tmp.free()
			continue
		var base_mesh: Mesh = mi0.mesh.duplicate()
		var local_xf: Transform3D = mi0.transform
		tmp.free()
		var gloss := _gloss_for(file)
		for s_i in base_mesh.get_surface_count():
			var src: Material = base_mesh.surface_get_material(s_i)
			if src is StandardMaterial3D:
				var mat: StandardMaterial3D = (src as StandardMaterial3D).duplicate()
				mat.albedo_color = Color.WHITE
				mat.vertex_color_use_as_albedo = true
				mat.roughness = float(gloss.get("rough", 0.56))
				mat.metallic = float(gloss.get("metal", 0.14))
				mat.metallic_specular = float(gloss.get("spec", 0.5))
				base_mesh.surface_set_material(s_i, mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = base_mesh
		mm.instance_count = items.size()
		var tris_per := 0
		for s_i in base_mesh.get_surface_count():
			var arrs = base_mesh.surface_get_arrays(s_i)
			if arrs.size() > Mesh.ARRAY_INDEX and arrs[Mesh.ARRAY_INDEX] != null:
				tris_per += int((arrs[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
			elif arrs.size() > Mesh.ARRAY_VERTEX and arrs[Mesh.ARRAY_VERTEX] != null:
				tris_per += int((arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3)
		for i in items.size():
			var it: Dictionary = items[i]
			var b := Basis(Vector3.UP, float(it["yaw"])).scaled(Vector3(float(it["s"]), float(it["s"]), float(it["s"])))
			mm.set_instance_transform(i, Transform3D(b, Vector3(float(it["x"]), 0.0, float(it["z"]))) * local_xf)
			var tc: Color = it["tint"]
			mm.set_instance_color(i, Color(tc.r, tc.g, tc.b, 1.0))
			var sz := _model_size(file)
			var ww: float = sz.x * float(it["s"])
			var dd: float = sz.z * float(it["s"])
			building_rects.append(Rect2(float(it["x"]) - ww * 0.5, float(it["z"]) - dd * 0.5, ww, dd).grow(0.4))
			_add_box_collider(Vector3(float(it["x"]), float(it["h"]) * 0.5, float(it["z"])), Vector3(ww, float(it["h"]), dd))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Ring_" + key
		mmi.multimesh = mm
		buildings_root.add_child(mmi)
		ring_building_count += items.size()
		ring_triangles += tris_per * items.size()
		building_count += items.size()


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
	# v0.3: the expressway now spans -340..340, so pillars run the whole median (-322..322)
	var station := -322.0
	while station <= 322.001:
		if _pillar_valid(station):
			_add_pillar(station)
		else:
			pillar_skipped += 1
		station += 14.0
	overpass_span_x = OV_END

	# Highway signs at both ramp approaches
	_add_highway_sign(Vector3(350.0, 6.4, 0.0), -PI * 0.5)
	_add_highway_sign(Vector3(-350.0, 6.4, 0.0), PI * 0.5)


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
		_add_lamp_anchor(lx, -17.3, 180.0, SIDEWALK_Y, 6.4)
	var lamp_xs_s := [-122.5, -87.5, -52.5, -17.5, 17.5, 52.5, 87.5, 122.5]
	for lx in lamp_xs_s:
		_place_model(lamp_path, lx, 17.3, 0.0, 6.4, {"parent": furniture_root, "footprint": false})
		_add_lamp_anchor(lx, 17.3, 0.0, SIDEWALK_Y, 6.4)
	# Secondary street lamps (visual only)
	for sx in [-120.0, -60.0, 0.0, 60.0, 120.0]:
		for sz in [-SIDE_Z - 8.5, SIDE_Z + 8.5]:
			var syaw: float = 180.0 if sz < 0.0 else 0.0
			_place_model(lamp_path, sx, sz, syaw, 6.0, {"parent": furniture_root, "footprint": false})
			_add_lamp_anchor(sx, sz, syaw, SIDEWALK_Y, 6.0)

	# v0.3.1: night point lights are now a repositionable 12-light pool built in _build_night_lighting()
	# (previous build had 6 static OmniLights under avenue lamps only).

	# Decorative traffic lights at the outer avenue intersections (the downtown cross streets
	# x = ±40 now carry real working signals built by main._setup_traffic_signals()).
	var tl_path := MDL + "props/traffic_light.glb"
	for xc in [-100.0, 100.0]:
		_place_model(tl_path, xc + 7.4, -17.2, 180.0, 4.2, {"parent": furniture_root, "footprint": false})
		_place_model(tl_path, xc - 7.4, 17.2, 0.0, 4.2, {"parent": furniture_root, "footprint": false})

	# Trees (v0.2): tevy plane trees + Grab3D date palms with GPU wind shader are built in _build_trees()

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
# Trees (v0.2): tevy plane trees + Grab3D date palms with GPU wind sway shader
# ---------------------------------------------------------------------------

func _tree_wind_material(src: StandardMaterial3D, role: String, kind: String) -> ShaderMaterial:
	var key := kind + ":" + role
	if _tree_mat_cache.has(key):
		return _tree_mat_cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = load(TREE_WIND_SHADER)
	if src != null:
		if src.albedo_texture != null:
			mat.set_shader_parameter("use_texture", 1.0)
			mat.set_shader_parameter("albedo_tex", src.albedo_texture)
		else:
			mat.set_shader_parameter("use_texture", 0.0)
		mat.set_shader_parameter("albedo_tint", src.albedo_color)
		var sc := 0.0
		if src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			sc = maxf(src.alpha_scissor_threshold, 0.35)
		if sc <= 0.01 and kind == "plane" and role == "leaves":
			# tevy plane-tree leaves are an alpha-masked leaf atlas — always scissor-cut them
			sc = 0.5
		mat.set_shader_parameter("alpha_scissor", sc)
	else:
		mat.set_shader_parameter("use_texture", 0.0)
		mat.set_shader_parameter("albedo_tint", Color(0.32, 0.42, 0.24))
	if kind == "plane":
		mat.set_shader_parameter("height_start", 3.4)
		mat.set_shader_parameter("height_full", 10.6)
		mat.set_shader_parameter("wind_speed", 1.0)
		mat.set_shader_parameter("sway_amp", 0.30)
		mat.set_shader_parameter("flutter_amp", 0.06)
		if role == "leaves":
			mat.set_shader_parameter("sway_amp", 0.38)
			mat.set_shader_parameter("flutter_amp", 0.075)
		elif role == "branches":
			mat.set_shader_parameter("flutter_amp", 0.015)
		else:
			mat.set_shader_parameter("sway_amp", 0.14)
			mat.set_shader_parameter("flutter_amp", 0.0)
		mat.set_shader_parameter("roughness", 0.82)
		mat.set_shader_parameter("specular", 0.22)
	else:
		# Date palm: pin the trunk base, bend & sway the upper fronds more softly
		mat.set_shader_parameter("height_start", 1.7)
		mat.set_shader_parameter("height_full", 7.4)
		mat.set_shader_parameter("wind_speed", 0.9)
		mat.set_shader_parameter("sway_amp", 0.44)
		mat.set_shader_parameter("flutter_amp", 0.10)
		mat.set_shader_parameter("roughness", 0.82)
		mat.set_shader_parameter("specular", 0.20)
	_tree_mat_cache[key] = mat
	tree_wind_material_count += 1
	return mat


func _apply_tree_wind(inst: Node3D, kind: String) -> int:
	var count := 0
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		var nm := String(mi.name).to_lower()
		var role := "leaves"
		if nm.contains("trunk"):
			role = "trunk"
		elif nm.contains("branch"):
			role = "branches"
		for s in mi.mesh.get_surface_count():
			var src = mi.mesh.surface_get_material(s)
			var sm: StandardMaterial3D = (src as StandardMaterial3D) if src is StandardMaterial3D else null
			var wm := _tree_wind_material(sm, role, kind)
			mi.set_surface_override_material(s, wm)
			count += 1
	return count


func _place_tree(file: String, kind: String, x: float, z: float, yaw_deg: float, target_h: float, ground_y: float = SIDEWALK_Y) -> void:
	var path: String = MDL + "trees/" + file
	var scn: PackedScene = load(path)
	if scn == null:
		push_error("WorldBuilder: missing tree " + path)
		return
	var inst: Node3D = scn.instantiate()
	var ab := _model_aabb(inst)
	if ab.size.y < 0.001:
		ab = AABB(ab.position, Vector3(1.0, 1.0, 1.0))
	var s: float = target_h / ab.size.y
	inst.scale = Vector3(s, s, s)
	inst.position = Vector3(-ab.get_center().x * s, -ab.position.y * s, -ab.get_center().z * s)
	var holder := Node3D.new()
	holder.position = Vector3(x, ground_y, z)
	holder.rotation_degrees.y = yaw_deg
	holder.add_child(inst)
	furniture_root.add_child(holder)
	_apply_tree_wind(inst, kind)
	tree_positions.append(Vector3(x, ground_y, z))
	tree_count += 1
	if kind == "palm":
		palm_count += 1
	else:
		plane_count += 1


func _tree_spot_blocked(p: Vector2, extra: Array) -> bool:
	for rt in road_rects:
		if rt.grow(0.8).has_point(p):
			return true
	# police station forecourt & driveway keep-clear (starts inside the block at z = 19)
	if p.x > -15.0 and p.x < 15.0 and p.y > 18.8 and p.y < 64.0:
		return true
	# overpass deck / ramp footprint
	if absf(p.x) < 168.0 and absf(p.y - _ov_z(p.x)) < 6.2:
		return true
	for e in extra:
		if (e as Vector2).distance_to(p) < 5.0:
			return true
	for tp in tree_positions:
		if Vector2(tp.x, tp.z).distance_to(p) < 5.0:
			return true
	return false


func _build_trees() -> void:
	# --- Grab3D date palms along the avenue sidewalks (north / south) + plaza ---
	var palm_n := [-128.0, -88.0, -54.0, -20.0, 20.0, 54.0, 88.0, 128.0]
	var palm_s := [-145.0, -110.0, -68.0, -28.0, 28.0, 68.0, 110.0, 145.0]
	for i in palm_n.size():
		_place_tree("grab3d_date_palm.glb", "palm", palm_n[i], -17.55, float((i * 73) % 360), 7.4 + float(i % 3) * 0.55)
	for i in palm_s.size():
		_place_tree("grab3d_date_palm.glb", "palm", palm_s[i], 17.55, float((i * 131 + 40) % 360), 7.3 + float((i + 1) % 3) * 0.60)
	var plaza_palms := [Vector2(-24.0, -26.5), Vector2(26.0, -34.5), Vector2(-27.0, -32.5), Vector2(-26.0, 22.8)]
	for i in plaza_palms.size():
		var pp: Vector2 = plaza_palms[i]
		_place_tree("grab3d_date_palm.glb", "palm", pp.x, pp.y, float((i * 97) % 360), 7.8 + float(i % 2) * 0.6)
	# --- tevy plane trees: LOD1 on the central avenue, LOD2 along the secondary streets ---
	var plane_lod1 := [
		Vector2(-12.0, -17.6), Vector2(12.0, -17.6),
	]
	for i in plane_lod1.size():
		var pp: Vector2 = plane_lod1[i]
		_place_tree("tevy_plane_tree.glb", "plane", pp.x, pp.y, float((i * 113 + 25) % 360), 10.2 + float(i % 2) * 0.6)
	var plane_lod2: Array = []
	# v0.3 LOD trim: the outer avenue planes use tevy LOD2 (~4.7k tris vs 20k) to keep the budget lean
	for pp3 in [Vector2(-122.0, -17.6), Vector2(122.0, -17.6), Vector2(-134.0, 17.6), Vector2(134.0, 17.6), Vector2(-8.0, 17.6), Vector2(8.0, 17.6)]:
		plane_lod2.append(pp3)
	for x in [-134.0, -70.0, -20.0, 20.0, 70.0, 134.0]:
		plane_lod2.append(Vector2(x, 67.3))
		plane_lod2.append(Vector2(x, -67.3))
	for x in [-134.0, -20.0, 20.0, 134.0]:
		plane_lod2.append(Vector2(x, 82.7))
		plane_lod2.append(Vector2(x, -82.7))
	for i in plane_lod2.size():
		var pp: Vector2 = plane_lod2[i]
		if _tree_spot_blocked(pp, plane_lod1):
			continue
		_place_tree("tevy_plane_tree_lod2.glb", "plane", pp.x, pp.y, float((i * 59 + 13) % 360), 9.4 + float(i % 3) * 0.5)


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
	_prop("trashcan_blue.glb", 17.2, -22.0, 0.0, 1.05)
	_prop("trashcan_blue.glb", -12.8, -32.2, 0.0, 1.05)
	_prop("plant_bush.glb", -26.0, -24.5, 0.0, 1.2)
	_prop("plant_bush.glb", 27.0, -50.0, 40.0, 1.2)
	_prop("plant_bush.glb", 16.5, -21.0, 80.0, 1.2)
	_prop("plant_bush.glb", -28.5, -46.0, 15.0, 1.2)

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


# ===========================================================================
# v0.3 — MASSIVE MAP EXPANSION
#   Hello Ring loop road, outer boulevards, Central Park greenbelt, Harbor
#   waterfront (boardwalk + beach + ocean + pier), outer residential/midtown
#   MultiMesh districts, extended 680 m expressway, horizon ring.
# ===========================================================================

func _build_expansion_ground() -> void:
	# -------------------- Hello Ring (rectangular loop boulevard) --------------------
	ring_road_rects = [
		Rect2(-RING_INNER_X, -RING_OUTER_Z, RING_INNER_X * 2.0, RING_OUTER_Z - RING_INNER_Z),
		Rect2(-RING_INNER_X, RING_INNER_Z, RING_INNER_X * 2.0, RING_OUTER_Z - RING_INNER_Z),
		Rect2(-RING_OUTER_X, -RING_OUTER_Z, RING_OUTER_X - RING_INNER_X, RING_OUTER_Z * 2.0),
		Rect2(RING_INNER_X, -RING_OUTER_Z, RING_OUTER_X - RING_INNER_X, RING_OUTER_Z * 2.0),
	]
	for rr in ring_road_rects:
		_slab(rr.position.x, rr.position.y, rr.end.x, rr.end.y, ROAD_Y, 0.9, mat_asphalt)
		road_rects.append(rr)

	# -------------------- Outer N-S boulevards (x = +-300) --------------------
	for sgn in [-1.0, 1.0]:
		var x0: float = (OUTER_NS_IN if sgn > 0.0 else -OUTER_NS_OUT)
		var x1: float = (OUTER_NS_OUT if sgn > 0.0 else -OUTER_NS_IN)
		_slab(x0, -OUTER_NS_OUT, x1, OUTER_NS_OUT, ROAD_Y, 0.9, mat_asphalt)
		road_rects.append(Rect2(x0, -OUTER_NS_OUT, x1 - x0, OUTER_NS_OUT * 2.0))

	# -------------------- Outer north road (z = -300) & Coastal Blvd (z = +300) --------------------
	for zc in [-300.0, 300.0]:
		var z0: float = float(zc) - 7.0
		var z1: float = float(zc) + 7.0
		_slab(-OUTER_NS_IN, z0, OUTER_NS_IN, z1, ROAD_Y, 0.9, mat_asphalt)
		_slab(-420.0, z0, -OUTER_NS_OUT, z1, ROAD_Y, 0.9, mat_asphalt)
		_slab(OUTER_NS_OUT, z0, 420.0, z1, ROAD_Y, 0.9, mat_asphalt)
		road_rects.append(Rect2(-420.0, z0, 840.0, 14.0))

	# -------------------- Cross street extensions (x = +-40, +-100) --------------------
	for xc in CROSS_XS:
		# north: core edge -> ring inner edge
		_slab(xc - CROSS_HALF, -RING_INNER_Z, xc + CROSS_HALF, -135.0, ROAD_Y, 0.9, mat_asphalt)
		road_rects.append(Rect2(xc - CROSS_HALF, -RING_INNER_Z, CROSS_HALF * 2.0, RING_INNER_Z - 135.0))
		# south: core edge -> ring inner edge, and ring outer edge -> coast inner edge
		_slab(xc - CROSS_HALF, 135.0, xc + CROSS_HALF, RING_INNER_Z, ROAD_Y, 0.9, mat_asphalt)
		_slab(xc - CROSS_HALF, RING_OUTER_Z, xc + CROSS_HALF, COAST_IN, ROAD_Y, 0.9, mat_asphalt)
		road_rects.append(Rect2(xc - CROSS_HALF, 135.0, CROSS_HALF * 2.0, COAST_IN - 135.0))

	# -------------------- Side street extensions (z = +-75) --------------------
	for zs in [-SIDE_Z, SIDE_Z]:
		for seg in SIDE_EXTRA_SEGS:
			_slab(seg.x, zs - SIDE_HALF, seg.y, zs + SIDE_HALF, ROAD_Y, 0.9, mat_asphalt)
			road_rects.append(Rect2(seg.x, zs - SIDE_HALF, seg.y - seg.x, SIDE_HALF * 2.0))

	# -------------------- Avenue median + sidewalk strips outside the core columns --------------------
	for seg in AVE_EXTRA_SEGS:
		_slab(seg.x, -MEDIAN_HALF, seg.y, MEDIAN_HALF, MEDIAN_Y, 0.9, mat_median)
		median_rects.append(Rect2(seg.x, -MEDIAN_HALF, seg.y - seg.x, MEDIAN_HALF * 2.0))
		_slab(seg.x, -AVE_SW_HALF, seg.y, -AVE_HALF, SIDEWALK_Y, 0.9, mat_pavers)
		_slab(seg.x, AVE_HALF, seg.y, AVE_SW_HALF, SIDEWALK_Y, 0.9, mat_pavers)

	# -------------------- Outer parcel ground slabs --------------------
	for parcel in OUTER_PARCELS:
		var r: Rect2 = parcel["rect"]
		var pm: Material = mat_grass if String(parcel["kind"]) == "hills" else mat_pavers
		_slab(r.position.x, r.position.y, r.end.x, r.end.y, SIDEWALK_Y, 0.9, pm)

	# -------------------- Central Park (Greenbelt District) --------------------
	var pr := PARK_RECT
	_slab(pr.position.x, pr.position.y, pr.end.x, pr.end.y, PARK_Y, 0.9, mat_grass)
	# promenade paths (visual only, laid on the 0.16 park lawn)
	_slab(pr.position.x, park_plaza_center.y - 4.0, pr.end.x, park_plaza_center.y + 4.0, PARK_Y + 0.025, 0.05, mat_pavers)
	for px in [-150.0, 0.0, 150.0]:
		_slab(px - 3.0, pr.position.y, px + 3.0, pr.end.y, PARK_Y + 0.025, 0.05, mat_pavers)
	# central circular plaza
	var plaza := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 18.0
	pc.bottom_radius = 18.0
	pc.height = 0.06
	pc.radial_segments = 40
	plaza.mesh = pc
	plaza.material_override = mat_pavers
	plaza.position = Vector3(park_plaza_center.x, PARK_Y + 0.03, park_plaza_center.y)
	geo_root.add_child(plaza)

	# -------------------- Waterfront: boardwalk, beach, pier, ocean --------------------
	boardwalk_rect = Rect2(-420.0, BOARDWALK_Z0, 840.0, BOARDWALK_Z1 - BOARDWALK_Z0)
	beach_rect = Rect2(-420.0, BOARDWALK_Z1, 840.0, BEACH_Z1 - BOARDWALK_Z1)
	ocean_rect = Rect2(-950.0, SHORE_Z, 1900.0, 640.0)
	pier_rect = Rect2(-PIER_X_HALF, BOARDWALK_Z1, PIER_X_HALF * 2.0, PIER_Z1 - BOARDWALK_Z1)
	_slab(boardwalk_rect.position.x, boardwalk_rect.position.y, boardwalk_rect.end.x, boardwalk_rect.end.y, BOARDWALK_Y, 0.34, mat_wood)
	_slab(beach_rect.position.x, beach_rect.position.y, beach_rect.end.x, beach_rect.end.y, BEACH_Y, 0.5, mat_sand)
	# wooden pier stretching into the bay
	_slab(pier_rect.position.x, pier_rect.position.y, pier_rect.end.x, pier_rect.end.y, BOARDWALK_Y, 0.34, mat_wood)
	for sx in [-1.0, 1.0]:
		_vbox(Vector3(sx * (PIER_X_HALF - 0.15), BOARDWALK_Y + 0.55, (BOARDWALK_Z1 + PIER_Z1) * 0.5), Vector3(0.26, 1.1, PIER_Z1 - BOARDWALK_Z1), mat_wood, geo_root)
	_vbox(Vector3(0.0, BOARDWALK_Y + 0.55, PIER_Z1 - 0.15), Vector3(PIER_X_HALF * 2.0, 1.1, 0.26), mat_wood, geo_root)
	# layered ocean colour bands (adjacent strips — never overlap, so no z-fighting)
	_water_plane(-950.0, SHORE_Z, 950.0, SHORE_Z + 4.0, mat_foam)
	_water_plane(-950.0, SHORE_Z + 4.0, 950.0, SHORE_Z + 70.0, mat_ocean_shallow)
	_water_plane(-950.0, SHORE_Z + 70.0, 950.0, SHORE_Z + 200.0, mat_ocean_mid)
	_water_plane(-950.0, SHORE_Z + 200.0, 950.0, SHORE_Z + 640.0, mat_ocean)

	# -------------------- District metadata (minimap + selftest) --------------------
	district_rects = {
		"downtown": Rect2(-155.0, -135.0, 310.0, 270.0),
		"greenbelt": Rect2(-RING_INNER_X, -RING_INNER_Z, RING_INNER_X * 2.0, RING_INNER_Z * 2.0),
		"park": PARK_RECT,
		"waterfront": Rect2(-420.0, RING_OUTER_Z, 840.0, BEACH_Z1 - RING_OUTER_Z),
		"beach": beach_rect,
		"boardwalk": boardwalk_rect,
		"ocean": ocean_rect,
		"midtown_east": Rect2(193.0, -293.0, 227.0, 471.0),
		"midtown_west": Rect2(-420.0, -293.0, 227.0, 471.0),
		"north_hills": Rect2(-420.0, -420.0, 840.0, 113.0),
	}


func _vbox(center: Vector3, size: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	(parent if parent != null else geo_root).add_child(mi)
	return mi


func _water_plane(x0: float, z0: float, x1: float, z1: float, mat: Material) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = Vector2(x1 - x0, z1 - z0)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.position = Vector3((x0 + x1) * 0.5, 0.04, (z0 + z1) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geo_root.add_child(mi)
	water_nodes.append(mi)
	return mi


func _build_expansion_markings() -> void:
	var wb = load("res://scripts/mesh_builder.gd").new()
	var yb = load("res://scripts/mesh_builder.gd").new()

	# --- Hello Ring ---
	var ring_south_skips: Array = []
	for xc in CROSS_XS:
		ring_south_skips.append(Vector2(xc - CROSS_HALF - 3.6, xc + CROSS_HALF + 3.6))
	# north segment (z = -170)
	_dash_x(wb, -RING_Z, 0.09, -173.0, 173.0, 3.2, 4.2, [])
	_solid_x(wb, -RING_Z - 7.1, -RING_Z - 6.94, -173.0, 173.0, [])
	_solid_x(wb, -RING_Z + 6.94, -RING_Z + 7.1, -173.0, 173.0, [])
	# south segment (z = +170)
	_dash_x(wb, RING_Z, 0.09, -173.0, 173.0, 3.2, 4.2, ring_south_skips)
	_solid_x(wb, RING_Z - 7.1, RING_Z - 6.94, -173.0, 173.0, ring_south_skips)
	_solid_x(wb, RING_Z + 6.94, RING_Z + 7.1, -173.0, 173.0, ring_south_skips)
	# west / east segments (x = +-185), broken across the avenue corridor
	for xc in [-185.0, 185.0]:
		var sk: Array = [Vector2(-AVE_SW_HALF - 2.5, AVE_SW_HALF + 2.5)]
		_dash_z(wb, xc, 0.09, -174.0, 174.0, 3.2, 4.2, sk)
		_solid_z(wb, xc - 7.1, xc - 6.94, -174.0, 174.0, sk)
		_solid_z(wb, xc + 6.94, xc + 7.1, -174.0, 174.0, sk)

	# --- Outer N-S boulevards (x = +-300) ---
	for xc in [-300.0, 300.0]:
		var sk: Array = [Vector2(-310.0, -290.0), Vector2(-84.0, -66.0), Vector2(-22.0, 22.0), Vector2(66.0, 84.0), Vector2(290.0, 310.0)]
		_dash_z(wb, xc, 0.09, -305.0, 305.0, 3.4, 4.4, sk)
		_solid_z(wb, xc - 6.4, xc - 6.24, -305.0, 305.0, sk)
		_solid_z(wb, xc + 6.24, xc + 6.4, -305.0, 305.0, sk)

	# --- Outer north road (z = -300) ---
	var sk_n: Array = [Vector2(-310.6, -289.4), Vector2(289.4, 310.6)]
	_solid_x(yb, -300.09, -299.91, -417.0, 417.0, sk_n)
	for lz in [-296.8, -303.2]:
		_dash_x(wb, lz, 0.08, -417.0, 417.0, 3.6, 4.6, sk_n)
	_solid_x(wb, -306.4, -306.24, -417.0, 417.0, sk_n)
	_solid_x(wb, -293.76, -293.6, -417.0, 417.0, sk_n)

	# --- Coastal Boulevard (z = +300) ---
	var sk_c: Array = [Vector2(-310.6, -289.4)]
	for xc in CROSS_XS:
		sk_c.append(Vector2(xc - CROSS_HALF - 3.6, xc + CROSS_HALF + 3.6))
	sk_c.append(Vector2(289.4, 310.6))
	sk_c.sort_custom(func(a, b): return a.x < b.x)
	_solid_x(yb, 299.91, 300.09, -417.0, 417.0, sk_c)
	for lz in [296.8, 303.2]:
		_dash_x(wb, lz, 0.08, -417.0, 417.0, 3.6, 4.6, sk_c)
	_solid_x(wb, 293.6, 293.76, -417.0, 417.0, sk_c)
	_solid_x(wb, 306.24, 306.4, -417.0, 417.0, sk_c)

	# --- Cross street extensions (x = +-40, +-100) ---
	for xc in CROSS_XS:
		for seg in [[-160.5, -137.0], [137.0, 160.5], [180.0, 291.0]]:
			var z0: float = seg[0]
			var z1: float = seg[1]
			_solid_z(yb, xc - 0.09, xc + 0.09, z0, z1, [])
			_dash_z(wb, xc - 3.0, 0.08, z0, z1, 3.2, 4.2, [])
			_dash_z(wb, xc + 3.0, 0.08, z0, z1, 3.2, 4.2, [])
			_solid_z(wb, xc - 5.66, xc - 5.50, z0, z1, [])
			_solid_z(wb, xc + 5.50, xc + 5.66, z0, z1, [])

	# --- Side street extensions (z = +-75) ---
	for zs in [-SIDE_Z, SIDE_Z]:
		for seg in SIDE_EXTRA_SEGS:
			var x0: float = seg.x + 2.0
			var x1: float = seg.y - 2.0
			_solid_x(yb, zs - 0.09, zs + 0.09, x0, x1, [])
			_dash_x(wb, zs - 3.0, 0.08, x0, x1, 3.2, 4.2, [])
			_dash_x(wb, zs + 3.0, 0.08, x0, x1, 3.2, 4.2, [])
			_solid_x(wb, zs - 5.66, zs - 5.50, x0, x1, [])
			_solid_x(wb, zs + 5.50, zs + 5.66, x0, x1, [])

	var wmi: MeshInstance3D = wb.commit(mat_white)
	if wmi != null:
		geo_root.add_child(wmi)
	var ymi: MeshInstance3D = yb.commit(mat_yellow)
	if ymi != null:
		geo_root.add_child(ymi)


# ---------------------------------------------------------------------------
# v0.3 outer districts: MultiMesh instanced colorful buildings
# ---------------------------------------------------------------------------

func _mm_rel_xf(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D()
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _ring_file_outer(key: String) -> String:
	if key == "low_wide":
		return "kenney_low_detail_building_wide_a.glb"
	if key.begins_with("low_"):
		return "kenney_low_detail_building_" + key.substr(4) + ".glb"
	return "kenney_building_skyscraper_" + key.substr(4) + ".glb"


var _outer_groups: Dictionary = {}
var _outer_tint_i: int = 0


func _outer_next_tint(rng: RandomNumberGenerator) -> Color:
	_outer_tint_i += 1
	return OUTER_PALETTE[(rng.randi() + _outer_tint_i * 5) % OUTER_PALETTE.size()]


func _build_expansion_buildings() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026122813
	_outer_groups.clear()
	_outer_tint_i = 0
	for parcel in OUTER_PARCELS:
		_fill_outer_parcel(parcel, rng)
	_make_outer_multimeshes()


func _fill_outer_parcel(parcel: Dictionary, rng: RandomNumberGenerator) -> void:
	var rect: Rect2 = parcel["rect"]
	var kind: String = parcel["kind"]
	var usable := rect.grow(-3.5)
	var area: float = usable.size.x * usable.size.y
	# v0.3: outer districts are low/mid-rise colourful blocks — cheap Kenney low-detail models only
	# (MultiMesh keeps this to a handful of draw calls and ~50k triangles for 350+ buildings).
	var spacing := 720.0
	if kind == "hills":
		spacing = 820.0
	elif kind == "waterfront":
		spacing = 720.0
	elif kind == "residential":
		spacing = 700.0
	var target: int = maxi(1, int(area / spacing))
	var placed := 0
	for attempt in target * 90:
		if placed >= target:
			break
		var file: String = "kenney_low_detail_building_" + String(["a", "b", "c", "d", "e", "f", "wide_a"][rng.randi() % 7]) + ".glb"
		var kh := 20.0
		if kind == "hills":
			kh = rng.randf_range(9.0, 16.0)
		elif kind == "residential":
			kh = rng.randf_range(12.0, 24.0)
		elif kind == "waterfront":
			kh = rng.randf_range(16.0, 32.0)
		else:  # midtown
			kh = rng.randf_range(20.0, 36.0)
		var sz := _model_size(file)
		var s: float = kh / sz.y
		var ww: float = sz.x * s
		var dd: float = sz.z * s
		var yaw_deg: float = float(rng.randi() % 4) * 90.0
		var ex: float = dd if (int(yaw_deg) == 90 or int(yaw_deg) == 270) else ww
		var ez: float = ww if (int(yaw_deg) == 90 or int(yaw_deg) == 270) else dd
		if ex > usable.size.x - 1.0 or ez > usable.size.y - 1.0:
			continue
		var cx := rng.randf_range(usable.position.x + ex * 0.5 + 0.5, usable.end.x - ex * 0.5 - 0.5)
		var cz := rng.randf_range(usable.position.y + ez * 0.5 + 0.5, usable.end.y - ez * 0.5 - 0.5)
		var fr := Rect2(cx - ex * 0.5, cz - ez * 0.5, ex, ez).grow(0.85)
		if not _rect_free(fr, usable):
			continue
		var raw_r := Rect2(cx - ex * 0.5, cz - ez * 0.5, ex, ez)
		var on_road := false
		for rr in road_rects:
			if (rr as Rect2).intersects(raw_r):
				on_road = true
				break
		if on_road:
			continue
		var tint := _outer_next_tint(rng)
		building_rects.append(raw_r.grow(0.4))
		outer_building_rects.append(raw_r.grow(0.4))
		_add_box_collider(Vector3(cx, SIDEWALK_Y + kh * 0.5, cz), Vector3(ww, kh, dd), deg_to_rad(yaw_deg))
		if not _outer_groups.has(file):
			_outer_groups[file] = []
		_outer_groups[file].append({"x": cx, "z": cz, "yaw": deg_to_rad(yaw_deg), "s": s, "h": kh, "tint": tint})
		_building_light_records.append({"file": file, "cx": cx, "cz": cz, "yaw": yaw_deg, "h": kh, "kind": kind})
		outer_building_count += 1
		building_count += 1
		placed += 1


func _make_outer_multimeshes() -> void:
	for file in _outer_groups.keys():
		var items: Array = _outer_groups[file]
		var scn: PackedScene = load(MDL + "buildings/" + file)
		if scn == null:
			continue
		var tmp: Node3D = scn.instantiate()
		var ab := _model_aabb(tmp)
		var gloss := _gloss_for(file)
		var gi := 0
		for m in tmp.find_children("*", "MeshInstance3D", true, false):
			var mi0: MeshInstance3D = m
			if mi0.mesh == null:
				continue
			var local_xf := _mm_rel_xf(mi0, tmp)
			var base_mesh: Mesh = mi0.mesh.duplicate()
			for s_i in base_mesh.get_surface_count():
				var src: Material = base_mesh.surface_get_material(s_i)
				if src is StandardMaterial3D:
					var mat: StandardMaterial3D = (src as StandardMaterial3D).duplicate()
					mat.albedo_color = Color.WHITE
					mat.vertex_color_use_as_albedo = true
					mat.roughness = float(gloss.get("rough", 0.56))
					mat.metallic = float(gloss.get("metal", 0.14))
					mat.metallic_specular = float(gloss.get("spec", 0.5))
					base_mesh.surface_set_material(s_i, mat)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = base_mesh
			mm.instance_count = items.size()
			for i in items.size():
				var it: Dictionary = items[i]
				var k: float = float(it["s"])
				var o := Vector3(-ab.get_center().x * k, -ab.position.y * k, -ab.get_center().z * k)
				var R := Basis(Vector3.UP, float(it["yaw"]))
				var B := R.scaled(Vector3(k, k, k))
				var wpos := Vector3(float(it["x"]), SIDEWALK_Y, float(it["z"]))
				mm.set_instance_transform(i, Transform3D(B, wpos + R * o) * local_xf)
				var tc: Color = it["tint"]
				mm.set_instance_color(i, Color(tc.r, tc.g, tc.b, 1.0))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Outer_" + file.get_basename() + ("_%d" % gi if gi > 0 else "")
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 560.0
			buildings_root.add_child(mmi)
			outer_multimesh_count += 1
			var tris_per := 0
			for s_i in base_mesh.get_surface_count():
				var arrs = base_mesh.surface_get_arrays(s_i)
				if arrs.size() > Mesh.ARRAY_INDEX and arrs[Mesh.ARRAY_INDEX] != null:
					tris_per += int((arrs[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
				elif arrs.size() > Mesh.ARRAY_VERTEX and arrs[Mesh.ARRAY_VERTEX] != null:
					tris_per += int((arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3)
			outer_triangle_count += tris_per * items.size()
			gi += 1
		tmp.free()


# ---------------------------------------------------------------------------
# v0.3 repeated props via MultiMesh (street lamps, palms, benches, tree groves)
# ---------------------------------------------------------------------------

func _build_simple_multimesh(file: String, spots: Array, target_h: float, ground_y: float, parent: Node3D, cast_shadow: bool = false, vis_end: float = 0.0) -> int:
	if spots.is_empty():
		return 0
	var scn: PackedScene = load(file)
	if scn == null:
		push_error("WorldBuilder: missing multimesh model " + file)
		return 0
	var inst: Node3D = scn.instantiate()
	var ab := _model_aabb(inst)
	if ab.size.y < 0.001:
		ab = AABB(ab.position, Vector3(1.0, 1.0, 1.0))
	var created := 0
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		var local_xf := _mm_rel_xf(mi, inst)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mi.mesh
		mm.instance_count = spots.size()
		for i in spots.size():
			var sp: Dictionary = spots[i]
			var h_i: float = float(sp.get("h", target_h))
			var k: float = h_i / ab.size.y
			var o := Vector3(-ab.get_center().x * k, -ab.position.y * k, -ab.get_center().z * k)
			var R := Basis(Vector3.UP, deg_to_rad(float(sp.get("yaw_deg", 0.0))))
			var B := R.scaled(Vector3(k, k, k))
			var wpos := Vector3(float(sp["x"]), float(sp.get("y", ground_y)), float(sp["z"]))
			mm.set_instance_transform(i, Transform3D(B, wpos + R * o) * local_xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MM_" + file.get_basename() + ("_%d" % created if created > 0 else "")
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_end > 0.0:
			mmi.visibility_range_end = vis_end
		parent.add_child(mmi)
		created += 1
	inst.free()
	return created


func _build_multimesh_tree_group(file: String, kind: String, spots: Array, ground_y: float, cast_shadow: bool = true) -> int:
	if spots.is_empty():
		return 0
	var scn: PackedScene = load(file)
	if scn == null:
		push_error("WorldBuilder: missing tree " + file)
		return 0
	var inst: Node3D = scn.instantiate()
	var ab := _model_aabb(inst)
	if ab.size.y < 0.001:
		ab = AABB(ab.position, Vector3(1.0, 1.0, 1.0))
	var created := 0
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		var role := "leaves"
		var nm := String(mi.name).to_lower()
		if nm.contains("trunk"):
			role = "trunk"
		elif nm.contains("branch"):
			role = "branches"
		var base_mesh: Mesh = mi.mesh.duplicate()
		for s_i in base_mesh.get_surface_count():
			var src = base_mesh.surface_get_material(s_i)
			var sm: StandardMaterial3D = (src as StandardMaterial3D) if src is StandardMaterial3D else null
			var wm := _tree_wind_material(sm, role, kind)
			base_mesh.surface_set_material(s_i, wm)
		var local_xf := _mm_rel_xf(mi, inst)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = base_mesh
		mm.instance_count = spots.size()
		for i in spots.size():
			var sp: Dictionary = spots[i]
			var h_i: float = float(sp.get("h", 10.0))
			var k: float = h_i / ab.size.y
			var o := Vector3(-ab.get_center().x * k, -ab.position.y * k, -ab.get_center().z * k)
			var R := Basis(Vector3.UP, deg_to_rad(float(sp.get("yaw_deg", 0.0))))
			var B := R.scaled(Vector3(k, k, k))
			var wpos := Vector3(float(sp["x"]), ground_y, float(sp["z"]))
			mm.set_instance_transform(i, Transform3D(B, wpos + R * o) * local_xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MMTree_" + file.get_basename() + ("_%d" % created if created > 0 else "")
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		furniture_root.add_child(mmi)
		created += 1
	inst.free()
	if created > 0:
		for sp in spots:
			tree_positions.append(Vector3(float(sp["x"]), ground_y, float(sp["z"])))
		mm_tree_count += spots.size()
	return created


func _mm_tree_spot_ok(p: Vector2) -> bool:
	for rt in road_rects:
		if (rt as Rect2).grow(1.0).has_point(p):
			return false
	for br in building_rects:
		if (br as Rect2).grow(0.8).has_point(p):
			return false
	# legacy T13 overpass-ramp exclusion footprint
	if absf(p.x) < 168.0 and absf(p.y - _ov_z(p.x)) < 6.4:
		return false
	for tp in tree_positions:
		if Vector2(tp.x, tp.z).distance_to(p) < 5.0:
			return false
	if PARK_RECT.grow(1.0).has_point(p):
		if absf(p.y - park_plaza_center.y) < 5.0:
			return false
		if absf(p.x) < 4.5 or absf(absf(p.x) - 150.0) < 4.5:
			return false
		if p.distance_to(park_plaza_center) < 22.0:
			return false
	return true


func _build_expansion_furniture() -> void:
	# ---- MultiMesh street lamps across the expanded road network ----
	var lamps: Array = []
	for x in [-154.0, -110.0, -66.0, -22.0, 22.0, 66.0, 110.0, 154.0]:
		lamps.append({"x": x, "z": -RING_INNER_Z + 1.2, "yaw_deg": 0.0, "y": 0.03})
		lamps.append({"x": x, "z": RING_INNER_Z - 1.2, "yaw_deg": 180.0, "y": 0.03})
	for z in [-140.0, -95.0, -50.0, 0.0, 50.0, 95.0, 140.0]:
		lamps.append({"x": -RING_INNER_X + 1.2, "z": z, "yaw_deg": 90.0, "y": 0.03})
		lamps.append({"x": RING_INNER_X - 1.2, "z": z, "yaw_deg": 270.0, "y": 0.03})
	var cx := -400.0
	while cx <= 400.01:
		lamps.append({"x": cx, "z": COAST_IN - 1.6, "yaw_deg": 180.0, "y": 0.16})
		lamps.append({"x": cx + 12.0, "z": -OUTER_NS_OUT - 1.6, "yaw_deg": 180.0, "y": 0.16})
		cx += 44.0
	var cz := -276.0
	while cz <= 276.01:
		lamps.append({"x": -OUTER_NS_OUT - 1.6, "z": cz, "yaw_deg": 270.0, "y": 0.16})
		lamps.append({"x": OUTER_NS_OUT + 1.6, "z": cz, "yaw_deg": 90.0, "y": 0.16})
		cz += 46.0
	# street lamps on the expanded cross / side streets (outer parcels)
	for xc in CROSS_XS:
		for zz in [206.0, 246.0, 286.0]:
			lamps.append({"x": xc + 7.4, "z": zz, "yaw_deg": 90.0, "y": 0.16})
	for zs in [-SIDE_Z, SIDE_Z]:
		for xx in [-350.0, -230.0, 230.0, 350.0]:
			lamps.append({"x": xx, "z": zs + 7.4, "yaw_deg": 0.0 if zs > 0.0 else 180.0, "y": 0.16})
	if _build_simple_multimesh(MDL + "props/street_light_curved.glb", lamps, 6.4, 0.05, furniture_root, false, 540.0) > 0:
		lamp_multimesh_count = lamps.size()
		for lp in lamps:
			_add_lamp_anchor(float(lp["x"]), float(lp["z"]), float(lp["yaw_deg"]), float(lp.get("y", 0.05)), 6.4)

	# ---- Central Park: fountain, benches, sign ----
	_add_fountain(Vector3(park_plaza_center.x, PARK_Y + 0.06, park_plaza_center.y))
	var benches: Array = []
	for deg in [30.0, 60.0, 120.0, 150.0, 210.0, 240.0, 300.0, 330.0]:
		var rad := deg_to_rad(deg)
		benches.append({"x": cos(rad) * 24.5, "z": park_plaza_center.y + sin(rad) * 24.5, "yaw_deg": deg + 90.0, "y": PARK_Y + 0.07})
	for bx in [-240.0, -150.0, -60.0, 60.0, 150.0, 240.0]:
		benches.append({"x": bx, "z": 310.7, "yaw_deg": 0.0, "y": BOARDWALK_Y})
	_build_simple_multimesh(MDL + "props/picnic_table.glb", benches, 0.80, PARK_Y + 0.07, furniture_root, true, 0.0)
	# Park entrance sign (faces the downtown side)
	for sx in [-4.7, 4.7]:
		_vbox(Vector3(sx, PARK_Y + 2.6, -180.2), Vector3(0.28, 5.2, 0.28), mat_dark_metal, furniture_root)
	_vbox(Vector3(0.0, PARK_Y + 5.2, -180.2), Vector3(10.8, 1.9, 0.18), mat_dark_metal, furniture_root)
	var park_lbl := Label3D.new()
	park_lbl.text = "HELLO CENTRAL PARK"
	park_lbl.font = load("res://assets/fonts/Pretendard-Bold.otf")
	park_lbl.font_size = 64
	park_lbl.pixel_size = 0.0085
	park_lbl.modulate = Color(0.88, 1.0, 0.90)
	park_lbl.outline_size = 8
	park_lbl.outline_modulate = Color(0.03, 0.12, 0.06)
	park_lbl.position = Vector3(0.0, PARK_Y + 5.2, -180.08)
	furniture_root.add_child(park_lbl)

	# ---- Pier entrance arch sign (HELLO PIER · 바다) ----
	for sx in [-5.9, 5.9]:
		_vbox(Vector3(sx, BOARDWALK_Y + 3.1, BOARDWALK_Z1 + 2.0), Vector3(0.36, 6.2, 0.36), mat_wood, furniture_root)
	_vbox(Vector3(0.0, BOARDWALK_Y + 6.0, BOARDWALK_Z1 + 2.0), Vector3(12.6, 1.5, 0.34), mat_wood, furniture_root)
	var pier_lbl := Label3D.new()
	pier_lbl.text = "HELLO PIER · 바다"
	pier_lbl.font = load("res://assets/fonts/Pretendard-Bold.otf")
	pier_lbl.font_size = 72
	pier_lbl.pixel_size = 0.009
	pier_lbl.modulate = Color(1.0, 0.95, 0.82)
	pier_lbl.outline_size = 8
	pier_lbl.outline_modulate = Color(0.16, 0.08, 0.03)
	pier_lbl.position = Vector3(0.0, BOARDWALK_Y + 6.0, BOARDWALK_Z1 + 1.80)
	pier_lbl.rotation.y = PI
	furniture_root.add_child(pier_lbl)


func _build_expansion_trees() -> void:
	# ---- Central Park plane-tree groves (tevy LOD2, MultiMesh + GPU wind shader) ----
	var groves := [Vector2(-218.0, -205.0), Vector2(-228.0, -268.0), Vector2(218.0, -205.0), Vector2(228.0, -268.0)]
	var park_spots: Array = []
	var gi := 0
	for g in groves:
		for off in [Vector2(-9.0, -7.5), Vector2(8.5, -8.0), Vector2(0.0, 9.0)]:
			var p: Vector2 = g + off
			if not _mm_tree_spot_ok(p):
				continue
			park_spots.append({"x": p.x, "z": p.y, "yaw_deg": float((gi * 71 + 20) % 360), "h": 10.2 + float((gi * 3) % 4) * 0.55})
			gi += 1
	park_spots = park_spots.slice(0, 12)
	if not park_spots.is_empty():
		_build_multimesh_tree_group(MDL + "trees/tevy_plane_tree_lod2.glb", "plane", park_spots, PARK_Y, true)
		park_tree_count = park_spots.size()

	# ---- Greenbelt ring plane trees (distant, MultiMesh) ----
	var gb_defs := [Vector2(-140.0, -148.0), Vector2(140.0, -148.0), Vector2(-140.0, 148.0), Vector2(140.0, 148.0)]
	var gb_spots: Array = []
	var gbi := 0
	for p in gb_defs:
		if _mm_tree_spot_ok(p):
			gb_spots.append({"x": p.x, "z": p.y, "yaw_deg": float((gbi * 113 + 40) % 360), "h": 9.6 + float(gbi % 3) * 0.5})
			gbi += 1
	if not gb_spots.is_empty():
		_build_multimesh_tree_group(MDL + "trees/tevy_plane_tree_lod2.glb", "plane", gb_spots, 0.03, false)
		greenbelt_tree_count = gb_spots.size()

	# ---- Boardwalk cheap palm MultiMesh (36) + 2 hero Grab3D date palms at the pier ----
	var palm_spots: Array = []
	var pi := 0
	var bx := -404.0
	while bx <= 404.01:
		if absf(bx) > 12.0:
			var p2 := Vector2(bx, BOARDWALK_Z0 + 4.4)
			if _mm_tree_spot_ok(p2):
				palm_spots.append({"x": p2.x, "z": p2.y, "yaw_deg": float((pi * 53) % 360), "h": 5.4 + float(pi % 3) * 0.5})
				pi += 1
		bx += 22.5
	var before_mm := mm_tree_count
	if _build_simple_multimesh(MDL + "props/tree_palm.glb", palm_spots, 5.6, BOARDWALK_Y, furniture_root, true, 440.0) > 0:
		for sp in palm_spots:
			tree_positions.append(Vector3(float(sp["x"]), BOARDWALK_Y, float(sp["z"])))
		mm_tree_count += palm_spots.size()
		boardwalk_palm_count = palm_spots.size()


# ---------------------------------------------------------------------------
# v0.3.1 Night lighting: street-lamp glow + pooled OmniLight3D + warm window lights
# ---------------------------------------------------------------------------

func _add_lamp_anchor(x: float, z: float, yaw_deg: float, ground_y: float, h: float) -> void:
	# street_light_curved.glb: the arm tip sits ~1.85 m toward local -Z of the pole (scaled to h).
	var a := deg_to_rad(yaw_deg)
	var off: Vector3 = Basis(Vector3.UP, a) * Vector3(0.0, 0.0, -1.85)
	var head := Vector3(x + off.x, ground_y + h - 0.58, z + off.z)
	lamp_points.append(head)
	lamp_point_count = lamp_points.size()


func _collect_emissive_overrides(inst: Node3D) -> void:
	# Police station GLB ships emissive window / lamp materials; duplicate + store so the night
	# factor can drive them (off in daylight).
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src = mi.mesh.surface_get_material(s)
			if src is StandardMaterial3D and (src as StandardMaterial3D).emission_enabled:
				var dup: StandardMaterial3D = (src as StandardMaterial3D).duplicate()
				mi.set_surface_override_material(s, dup)
				station_emissive_mats.append({"mat": dup, "base": dup.emission_energy_multiplier})


func _window_profile(file: String) -> Dictionary:
	# Height-sliced facade extents of a building model (normalised to unit height, centred x/z).
	# Windows are placed on these real per-floor silhouettes, so tapered towers (glass skyscraper,
	# japanese building) never get floating / clipping window quads.
	if _window_profiles.has(file):
		return _window_profiles[file]
	var scn: PackedScene = load(MDL + "buildings/" + file)
	if scn == null:
		_window_profiles[file] = {}
		return {}
	var tmp: Node3D = scn.instantiate()
	var ab := _model_aabb(tmp)
	var h0: float = maxf(ab.size.y, 0.001)
	var cx0: float = ab.get_center().x
	var cz0: float = ab.get_center().z
	var min_y: float = ab.position.y
	var minx := PackedFloat32Array()
	var maxx := PackedFloat32Array()
	var minz := PackedFloat32Array()
	var maxz := PackedFloat32Array()
	for i in NIGHT_WIN_SLICES:
		minx.append(1e9)
		maxx.append(-1e9)
		minz.append(1e9)
		maxz.append(-1e9)
	for m in tmp.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		var xf := _mm_rel_xf(mi, tmp)
		for s in mi.mesh.get_surface_count():
			var arrs = mi.mesh.surface_get_arrays(s)
			if arrs.size() <= Mesh.ARRAY_VERTEX or arrs[Mesh.ARRAY_VERTEX] == null:
				continue
			for v in (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var p: Vector3 = xf * v
				var qy: float = clampf((p.y - min_y) / h0, 0.0, 0.99999)
				var si: int = int(qy * NIGHT_WIN_SLICES)
				var qx: float = (p.x - cx0) / h0
				var qz: float = (p.z - cz0) / h0
				if qx < minx[si]:
					minx[si] = qx
				if qx > maxx[si]:
					maxx[si] = qx
				if qz < minz[si]:
					minz[si] = qz
				if qz > maxz[si]:
					maxz[si] = qz
	tmp.free()
	# Box models (Kenney) only have vertices at the bottom and the top, so most height slices are
	# empty — borrow the nearest valid slice's extents so every floor gets a facade silhouette.
	var has_any := false
	for i in NIGHT_WIN_SLICES:
		if minx[i] <= maxx[i] and minz[i] <= maxz[i]:
			has_any = true
			break
	if not has_any:
		_window_profiles[file] = {}
		return {}
	for i in NIGHT_WIN_SLICES:
		if minx[i] > maxx[i] or minz[i] > maxz[i]:
			var j: int = i - 1
			while j >= 0 and (minx[j] > maxx[j] or minz[j] > maxz[j]):
				j -= 1
			if j < 0:
				j = i + 1
				while j < NIGHT_WIN_SLICES and (minx[j] > maxx[j] or minz[j] > maxz[j]):
					j += 1
			if j >= 0 and j < NIGHT_WIN_SLICES:
				minx[i] = minx[j]
				maxx[i] = maxx[j]
				minz[i] = minz[j]
				maxz[i] = maxz[j]
	var prof := {"minx": minx, "maxx": maxx, "minz": minz, "maxz": maxz}
	_window_profiles[file] = prof
	return prof


func _night_win_prob(file: String, kind: String) -> Array:
	# [p_total (night), p_early (sunset subset)] — fraction of windows that are lit
	if file.contains("glass_skyscraper") or file.contains("modern_office") or file.contains("skyscraper"):
		return [0.62, 0.34]
	if file.contains("japanese"):
		return [0.50, 0.26]
	if kind == "midtown":
		return [0.56, 0.30]
	if kind == "waterfront":
		return [0.54, 0.28]
	if kind == "residential":
		return [0.48, 0.26]
	if kind == "hills":
		return [0.40, 0.22]
	return [0.52, 0.28]


func _push_window(group: String, xf: Transform3D) -> void:
	if not _night_win_groups.has(group):
		_night_win_groups[group] = []
	_night_win_groups[group].append(xf)


func _build_night_windows() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026122907
	_night_win_groups.clear()
	var face_normals := [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	var face_bases := [Basis.IDENTITY, Basis(Vector3.UP, PI), Basis(Vector3.UP, PI * 0.5), Basis(Vector3.UP, -PI * 0.5)]
	for rec in _building_light_records:
		var file: String = rec["file"]
		var kind: String = rec["kind"]
		var prof: Dictionary = _window_profile(file)
		if prof.is_empty():
			continue
		var minx: PackedFloat32Array = prof["minx"]
		var maxx: PackedFloat32Array = prof["maxx"]
		var minz: PackedFloat32Array = prof["minz"]
		var maxz: PackedFloat32Array = prof["maxz"]
		var h: float = float(rec["h"])
		var floors: int = clampi(int(round(h / 3.3)), 0, 26)
		if floors < 1:
			continue
		var R := Basis(Vector3.UP, deg_to_rad(float(rec["yaw"])))
		var base := Vector3(float(rec["cx"]), SIDEWALK_Y, float(rec["cz"]))
		var probs := _night_win_prob(file, kind)
		var p_total: float = probs[0]
		var p_early: float = probs[1]
		var budget: int = 90 if kind == "core" else 55
		var fh: float = h / float(floors)
		var win_h: float = clampf(fh * 0.46, 0.8, 1.7)
		var added := 0
		for fl in floors:
			if added >= budget:
				break
			var y_c: float = (float(fl) + 0.5) / float(floors)
			var y_world: float = y_c * h
			if y_world < 2.4:
				continue   # ground floor: shopfronts / entrances stay dark
			var si: int = clampi(int(y_c * NIGHT_WIN_SLICES), 0, NIGHT_WIN_SLICES - 1)
			if minx[si] > maxx[si] or minz[si] > maxz[si]:
				continue
			var lx0: float = minx[si] * h
			var lx1: float = maxx[si] * h
			var lz0: float = minz[si] * h
			var lz1: float = maxz[si] * h
			for fi in 4:
				var n_l: Vector3 = face_normals[fi]
				var span0: float
				var span1: float
				var plane: float
				if fi == 0:      # +Z face
					span0 = lx0; span1 = lx1; plane = lz1
				elif fi == 1:    # -Z face
					span0 = lx0; span1 = lx1; plane = lz0
				elif fi == 2:    # +X face
					span0 = lz0; span1 = lz1; plane = lx1
				else:            # -X face
					span0 = lz0; span1 = lz1; plane = lx0
				var span_w: float = span1 - span0
				if span_w < 2.2:
					continue
				var cols: int = maxi(1, int(span_w / 3.0))
				var cell_w: float = span_w / float(cols)
				var win_w: float = clampf(cell_w * 0.46, 0.7, 1.5)
				for c in cols:
					if added >= budget:
						break
					var roll: float = rng.randf()
					if roll > p_total:
						continue
					if rng.randf() < 0.12:
						continue      # natural gaps
					var s_c: float = span0 + (float(c) + 0.5) * cell_w
					var lp: Vector3
					if fi == 0 or fi == 1:
						lp = Vector3(s_c, y_world, plane)
					else:
						lp = Vector3(plane, y_world, s_c)
					var n_w: Vector3 = R * n_l
					var wpos: Vector3 = base + R * lp + n_w * 0.07
					var rb: Basis = R * face_bases[fi]
					var xf := Transform3D(rb.scaled(Vector3(win_w, win_h, 1.0)), wpos)
					var early: bool = roll < p_early
					var tone: String = "cream" if rng.randf() < 0.30 else "warm"
					_push_window(("early_" if early else "late_") + tone, xf)
					added += 1


func _build_night_lighting() -> void:
	# ---- emissive street-lamp bulbs (one MultiMesh for every lamp head) ----
	night_lamp_mat = StandardMaterial3D.new()
	night_lamp_mat.albedo_color = Color(0.92, 0.88, 0.78)
	night_lamp_mat.roughness = 0.4
	night_lamp_mat.emission_enabled = true
	night_lamp_mat.emission = Color(1.0, 0.80, 0.50)   # warm sodium, never neon
	night_lamp_mat.emission_energy_multiplier = 0.0
	if not lamp_points.is_empty():
		var bulb := SphereMesh.new()
		bulb.radius = 0.24
		bulb.height = 0.48
		bulb.radial_segments = 8
		bulb.rings = 4
		bulb.material = night_lamp_mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = bulb
		mm.instance_count = lamp_points.size()
		for i in lamp_points.size():
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, lamp_points[i]))
		lamp_glow_mmi = MultiMeshInstance3D.new()
		lamp_glow_mmi.name = "LampGlow"
		lamp_glow_mmi.multimesh = mm
		lamp_glow_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp_glow_mmi.visible = false
		lights_root.add_child(lamp_glow_mmi)

	# ---- pooled OmniLight3D (repositioned to the 12 nearest lamps around the player) ----
	for i in LAMP_POOL_SIZE:
		var ol := OmniLight3D.new()
		ol.name = "LampPool_%d" % i
		ol.light_color = Color(1.0, 0.80, 0.55)
		ol.light_energy = 0.0
		ol.omni_range = 24.0
		ol.omni_attenuation = 1.35
		ol.shadow_enabled = false
		ol.visible = false
		ol.position = Vector3(0.0, -40.0, 0.0)
		lights_root.add_child(ol)
		lamp_pool.append(ol)
		night_lights.append(ol)

	# ---- building window lights (warm yellow / cream / soft off-white only) ----
	_build_night_windows()
	for tone in ["warm", "cream"]:
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.20, 0.19, 0.17) if tone == "warm" else Color(0.20, 0.20, 0.19)
		wm.roughness = 0.35
		wm.emission_enabled = true
		wm.emission = Color(1.0, 0.78, 0.46) if tone == "warm" else Color(1.0, 0.91, 0.78)
		wm.emission_energy_multiplier = 0.0
		wm.cull_mode = BaseMaterial3D.CULL_DISABLED
		window_mats[tone] = wm
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	for grp in ["early_warm", "early_cream", "late_warm", "late_cream"]:
		if not _night_win_groups.has(grp):
			continue
		var items: Array = _night_win_groups[grp]
		if items.is_empty():
			continue
		var tone2: String = grp.get_slice("_", 1)
		var mm2 := MultiMesh.new()
		mm2.transform_format = MultiMesh.TRANSFORM_3D
		mm2.mesh = quad
		mm2.instance_count = items.size()
		for i in items.size():
			mm2.set_instance_transform(i, items[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "NightWindows_" + grp
		mmi.multimesh = mm2
		mmi.material_override = window_mats[tone2]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 360.0
		mmi.visible = false
		lights_root.add_child(mmi)
		if grp.begins_with("early"):
			window_mmi_early.append(mmi)
			window_early_count += items.size()
		else:
			window_mmi_late.append(mmi)
			window_late_count += items.size()
	_night_win_groups.clear()
	apply_night_factor(night_factor)


func apply_night_factor(f: float) -> void:
	# 0 = day (everything off), 0.35 = sunset (lamps dim + early windows), 1 = night (full)
	night_factor = f
	var eff: float = clampf((f - 0.04) / 0.96, 0.0, 1.0)
	var inv: float = clampf((f - 0.18) / 0.82, 0.0, 1.0)
	if night_lamp_mat != null:
		night_lamp_mat.emission_energy_multiplier = 3.3 * eff
	if lamp_glow_mmi != null:
		lamp_glow_mmi.visible = eff > 0.02
	for l in lamp_pool:
		if is_instance_valid(l):
			(l as OmniLight3D).light_energy = 2.6 * eff
	var we: float = 0.0
	if f >= 0.18:
		we = lerpf(0.55, 2.3, inv)
	if window_mats.has("warm"):
		(window_mats["warm"] as StandardMaterial3D).emission_energy_multiplier = we
	if window_mats.has("cream"):
		(window_mats["cream"] as StandardMaterial3D).emission_energy_multiplier = we
	var early_on: bool = f >= 0.18
	var late_on: bool = f >= 0.62
	for m in window_mmi_early:
		if is_instance_valid(m):
			m.visible = early_on
	for m in window_mmi_late:
		if is_instance_valid(m):
			m.visible = late_on
	var se: float = 0.0 if f < 0.12 else lerpf(0.35, 1.15, inv)
	for e in station_emissive_mats:
		var sm: StandardMaterial3D = e["mat"]
		if is_instance_valid(sm):
			sm.emission_energy_multiplier = float(e["base"]) * se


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

	# ================= v0.3 expansion colliders =================
	# Avenue sidewalk strips + medians outside the core columns
	for seg in AVE_EXTRA_SEGS:
		var ew: float = seg.y - seg.x
		var ecx: float = (seg.x + seg.y) * 0.5
		_add_box_collider(Vector3(ecx, SIDEWALK_Y * 0.5, -17.0), Vector3(ew, SIDEWALK_Y, 4.0))
		_add_box_collider(Vector3(ecx, SIDEWALK_Y * 0.5, 17.0), Vector3(ew, SIDEWALK_Y, 4.0))
		_add_box_collider(Vector3(ecx, MEDIAN_Y * 0.5, 0.0), Vector3(ew, MEDIAN_Y, MEDIAN_HALF * 2.0))
	# Outer parcel slabs (pavers / grass at sidewalk height)
	for parcel in OUTER_PARCELS:
		var r: Rect2 = parcel["rect"]
		_add_box_collider(Vector3(r.position.x + r.size.x * 0.5, SIDEWALK_Y * 0.5, r.position.y + r.size.y * 0.5), Vector3(r.size.x, SIDEWALK_Y, r.size.y))
	# Central Park lawn
	var pr := PARK_RECT
	_add_box_collider(Vector3(pr.position.x + pr.size.x * 0.5, PARK_Y * 0.5, pr.position.y + pr.size.y * 0.5), Vector3(pr.size.x, PARK_Y, pr.size.y))
	# Boardwalk, beach, pier and pier side rails
	_add_box_collider(Vector3(boardwalk_rect.position.x + boardwalk_rect.size.x * 0.5, BOARDWALK_Y * 0.5, boardwalk_rect.position.y + boardwalk_rect.size.y * 0.5), Vector3(boardwalk_rect.size.x, BOARDWALK_Y, boardwalk_rect.size.y))
	_add_box_collider(Vector3(beach_rect.position.x + beach_rect.size.x * 0.5, BEACH_Y * 0.5, beach_rect.position.y + beach_rect.size.y * 0.5), Vector3(beach_rect.size.x, BEACH_Y, beach_rect.size.y))
	_add_box_collider(Vector3(pier_rect.position.x + pier_rect.size.x * 0.5, BOARDWALK_Y * 0.5, pier_rect.position.y + pier_rect.size.y * 0.5), Vector3(pier_rect.size.x, BOARDWALK_Y, pier_rect.size.y))
	for sx in [-1.0, 1.0]:
		_add_box_collider(Vector3(sx * (PIER_X_HALF - 0.15), BOARDWALK_Y + 0.55, (BOARDWALK_Z1 + PIER_Z1) * 0.5), Vector3(0.3, 1.1, PIER_Z1 - BOARDWALK_Z1))
	_add_box_collider(Vector3(0.0, BOARDWALK_Y + 0.55, PIER_Z1 - 0.15), Vector3(PIER_X_HALF * 2.0, 1.1, 0.3))
