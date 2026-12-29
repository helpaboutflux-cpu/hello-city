extends Node3D
# Builds the whole Hello City district procedurally:
#   - layered ground roads + sidewalks + lane markings + crosswalks
#   - city blocks with Mint CC0 buildings + tevy.dev police station landmark
#   - curved elevated overpass (8 m) with ramps and pillars placed ONLY where they
#     stand on the avenue median (never clipping ground roads or buildings)
#   - street furniture, palms and re-used CC0/CC BY props

const TEX := "res://assets/textures/"
const MDL := "res://assets/models/"
const EmissiveGuard := preload("res://scripts/emissive_guard.gd")
const InteriorsScript = preload("res://scripts/interiors.gd")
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
	{"rect": Rect2(307.0, -293.0, 113.0, 212.0), "kind": "apartment"},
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

# ===================== v0.5.0 — real architecture only =====================
# The boxy Kenney filler buildings are retired (0 placements). Every core landmark, outer district
# building and horizon-ring tower now uses a real CC0 architectural model (tevy.dev metric LOD1/LOD2
# with self-emissive night windows, or mint.gg PBR landmark buildings).
const SIGNS_DIR := "res://assets/textures/signs/"
const APT_RECT := Rect2(307.0, -293.0, 113.0, 212.0)
const APT_GATE_S_X := 362.0
const APT_GATE_S_Z := -85.0
const APT_GATE_N_X := 362.0
const APT_GATE_N_Z := -289.2
const APT_DRIVE_X0 := 358.4
const APT_DRIVE_X1 := 365.6

# Core landmark buildings — mint.gg PBR models normalised to real city height (key, file, cx, cz, yaw, h, tint)
const CORE_MINT := [
	["library", "mint_library.glb", -70.0, -108.0, 0.0, 11.0, Color(0.97, 0.99, 1.0)],
	["museum", "mint_museum.glb", 70.0, -108.0, 0.0, 14.0, Color(1.0, 0.97, 0.92)],
	# v0.6.0 — the old small curved white mall is replaced by the wide procedural HELLO MALL (_build_hello_mall)
	["hotel", "mint_hotel.glb", 71.0, -50.0, 270.0, 30.0, Color(1.0, 0.96, 0.90)],
	["cafe_core", "mint_corner_cafe.glb", 76.0, -31.0, 0.0, 9.0, Color(1.0, 0.98, 0.96)],
	["cinema", "mint_cinema.glb", -70.0, 55.0, 0.0, 22.0, Color(1.0, 0.94, 0.90)],
	["restaurant_e", "mint_restaurant.glb", 73.0, 57.0, 0.0, 9.0, Color(1.0, 0.97, 0.94)],
	["super_core_e", "mint_supermarket.glb", 67.0, 33.0, 0.0, 8.0, Color(0.96, 1.0, 0.97)],
	["school", "mint_school.glb", 355.0, -44.0, 0.0, 12.0, Color(0.95, 0.98, 1.0)],
]

# Core landmark buildings — tevy.dev metric models at native 1:1 scale (key, file, cx, cz, yaw)
const CORE_REAL := [
	["townhall", "tevy_town_hall.glb", 0.0, -113.0, 0.0],
	["r0c4_apt", "tevy_apartment_block.glb", 130.5, -118.0, 0.0],
	["r0c4_villa", "tevy_korean_villa_block.glb", 130.5, -98.0, 180.0],
	["mall_front1", "tevy_storefront_module.glb", -55.2, -56.0, 90.0],
	["mall_front2", "tevy_storefront_module.glb", -55.2, -34.0, 90.0],
	["pencil", "tevy_pencil_building.glb", 55.5, -57.0, 0.0],
	["village_core", "tevy_village_shop.glb", 58.2, -30.5, 0.0],
	["storefront_hotel", "tevy_storefront_module.glb", 52.8, -44.0, 270.0],
	["corner_core_w", "tevy_corner_shop_block.glb", -70.0, 34.0, 0.0],
	["storefront_cw1", "tevy_storefront_module.glb", -53.2, 34.0, 90.0],
	["storefront_cw2", "tevy_storefront_module.glb", -53.2, 55.0, 90.0],
	["storefront_ce1", "tevy_storefront_module.glb", 52.8, 34.0, 270.0],
	["storefront_ce2", "tevy_storefront_module.glb", 52.8, 55.0, 270.0],
	["storefront_museum", "tevy_storefront_module.glb", 86.0, -108.0, 270.0],
	["apt_r3c1", "tevy_apartment_block.glb", -70.0, 111.0, 0.0],
	["villa_r3c1a", "tevy_korean_villa_block.glb", -76.8, 92.0, 0.0],
	["villa_r3c1b", "tevy_korean_villa_block.glb", -63.2, 92.0, 180.0],
	["hospital", "tevy_hospital.glb", 0.0, 111.0, 180.0],
	["fire", "tevy_fire_station.glb", 70.0, 112.0, 180.0],
	["c0r1_apt", "tevy_apartment_block.glb", -130.5, -55.0, 0.0],
	["c0r1_villaA", "tevy_korean_villa_block.glb", -141.0, -35.0, 0.0],
	["c0r1_villaB", "tevy_korean_villa_block.glb", -119.5, -35.0, 180.0],
	["c0r2_corner", "tevy_corner_shop_block.glb", -130.5, 35.0, 0.0],
	["c0r2_mixedA", "tevy_mixed_tenant_block.glb", -140.0, 56.0, 0.0],
	["c0r2_mixedB", "tevy_mixed_tenant_block.glb", -120.0, 56.0, 180.0],
	["c0r3_apt", "tevy_apartment_block.glb", -130.5, 113.0, 0.0],
	["c0r3_villa", "tevy_korean_villa_block.glb", -130.5, 92.0, 0.0],
	["c4r1_apt", "tevy_apartment_block.glb", 130.5, -55.0, 0.0],
	["c4r1_villaA", "tevy_korean_villa_block.glb", 120.0, -35.0, 0.0],
	["c4r1_villaB", "tevy_korean_villa_block.glb", 141.5, -35.0, 180.0],
	["c4r2_corner", "tevy_corner_shop_block.glb", 130.5, 35.0, 0.0],
	["c4r2_mixedA", "tevy_mixed_tenant_block.glb", 121.0, 56.0, 0.0],
	["c4r2_mixedB", "tevy_mixed_tenant_block.glb", 141.0, 56.0, 180.0],
	["c4r3_apt", "tevy_apartment_block.glb", 130.5, 113.0, 0.0],
	["c4r3_villa", "tevy_korean_villa_block.glb", 130.5, 92.0, 0.0],
]

# Apartment complex landmark buildings placed inside APT_RECT (validated non-overlapping, inside parcel)
const APT_TOWERS := [
	["apt101", 336.0, -255.0, 0.0, "dong101"],
	["apt102", 388.0, -255.0, 0.0, "dong102"],
	["apt103", 336.0, -121.0, 180.0, "dong103"],
	["apt104", 388.0, -121.0, 180.0, "dong104"],
]
const APT_SHOPS := [
	# key, file, cx, cz, yaw, h, sign_key, sign_w, sign_h, sign_y (above ground)
	["shop_convenience", "mint_convenience_store.glb", 331.0, -85.8, 0.0, 5.2, "convenience", 7.4, 1.5, 4.35],
	["shop_cafe", "mint_corner_cafe.glb", 346.0, -86.8, 0.0, 9.0, "cafe", 5.4, 1.3, 7.55],
	["shop_small_retail", "mint_small_retail.glb", 379.5, -86.4, 0.0, 6.2, "shop", 6.0, 1.35, 5.05],
	["shop_restaurant", "mint_restaurant.glb", 330.0, -283.6, 180.0, 9.0, "restaurant", 8.2, 1.45, 7.45],
	["shop_supermarket", "mint_supermarket.glb", 398.0, -283.3, 180.0, 8.0, "mart", 9.0, 1.45, 6.55],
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
var mat_sand: Material
var mat_wood: StandardMaterial3D
var mat_ocean: StandardMaterial3D
var mat_ocean_mid: StandardMaterial3D
var mat_ocean_shallow: StandardMaterial3D
var mat_foam: StandardMaterial3D
var water_nodes: Array = []
# v1.0.1 — animated ocean water shader + sand PBR shader + beach / park dressing records (selftest)
var ocean_mat: ShaderMaterial
var water_shader_ok: bool = false
var sand_shader_ok: bool = false
var beach_props: Dictionary = {}
var park_details: Dictionary = {}
var park_lamp_count: int = 0
var park_bench_count: int = 0
var park_hero_tree_count: int = 0
var park_extra_tree_count: int = 0
var cafe_lights: Array = []

var geo_root: Node3D
var buildings_root: Node3D
var furniture_root: Node3D
var props_root: Node3D
var overpass_root: Node3D
var lights_root: Node3D
var world_body: StaticBody3D

var mat_asphalt: StandardMaterial3D
# v0.9.0 — light ReflectionProbes (downtown plaza / HELLO MALL front / beach road) for clear-coat & glass reflections
var reflection_probes: Array = []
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

# v0.5.0 real architecture state
var boxy_building_count: int = 0          # placements of retired boxy Kenney filler models (must be 0)
var landmark_info: Dictionary = {}        # key -> {file, cx, cz, yaw, w, d, h, ground_y, rect}
var apartment_info: Dictionary = {}       # complex-wide facts (towers, playground, park, gates, shops...)
var detail_tree_count: int = 0            # v0.5.0 street-detail trees (greenbelt ring + hills frontage)
var bus_stop_count: int = 0
var sign_mats: Array = []                 # [{mat}] night backlight materials
var sign_count: int = 0
var sign_records: Array = []              # [{key, pos: Vector3, yaw, w, h}]
var landmark_markers: Array = []          # minimap markers [{key,label,letter,pos:Vector2,color}]
var emissive_mats: Array = []             # [{mat, base}] self-emissive tevy window / lamp materials
var _sign_mat_cache: Dictionary = {}
var mat_hedge: StandardMaterial3D
var _apt_lamp_glass: StandardMaterial3D
# v0.6.0 — street detail / props / clearance records
var prop_records: Array = []              # [{name, pos: Vector3, half: Vector2}] checked against roads & crosswalks
var road_prop_intrusion_count: int = 0
var crosswalk_rects: Array[Rect2] = []
var street_detail: Dictionary = {}        # hydrants, mailboxes, walk_signals, bollards, direction_signs, arrows
var mat_soil: StandardMaterial3D
var mat_bollard_glow: StandardMaterial3D
var mat_hedge_leaf: StandardMaterial3D
var mall_info: Dictionary = {}            # v0.6.0 HELLO MALL wide box store facts
# v0.7.0 — overpass detail / blob shadows / occlusion / culling facts
var overpass_detail: Dictionary = {}
var occluder_boxes: Array = []            # [{cx, cz, w, d, h, gy, yaw, kind}]
var occluder_count: int = 0
var blob_shadow_count: int = 0
var blob_shadow_mmi: MultiMeshInstance3D = null
var culled_mesh_count: int = 0
var shadow_off_small_count: int = 0
var prop_blob_spots: Array = []
var tree_blob_radii: Array = []
# v0.8.0 — enterable interiors (hospital / mall / museum / apt lobby / model house) + interior mapping
var interiors = null
var interiors_info: Dictionary = {}
var interior_markers: Array = []
var interior_mapping: Dictionary = {}


const LAMP_POLE_DARK := Color(0.36, 0.39, 0.44)   # v0.5.0: charcoal street-lamp metal (no glowing white needle poles)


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
	_build_signs()
	_build_landmark_markers()
	_build_landmark_rooftop()
	_build_ground_helipad()
	_build_skyline_ring()
	_build_overpass()
	_build_street_furniture()
	_build_expansion_furniture()
	_build_trees()
	_build_expansion_trees()
	# v1.0.1 — Central Park trees/benches/lamps/PARK CAFE + beach parasols/sunbeds/palms/info board
	_build_park_details()
	_build_beach_props()
	_build_props()
	_build_map_details()
	_build_v060_street_details()
	# v0.8.0 — walk-in interiors, transparent glass fronts and interior-mapping facade windows
	_build_interiors()
	_build_night_lighting()
	# v1.0.1 — global emissive ceiling (<= 1.6) over every MeshInstance3D / MultiMeshInstance3D material
	_clamp_all_emissive()
	_build_static_collision()
	_validate_prop_clearance()
	# v0.7.0 — occlusion boxes, blob contact shadows, and distance/shadow culling pass (frame-rate guard)
	_build_occluders()
	_build_blob_shadows()
	_post_optimize_culling()
	# v0.9.0 — 3 light box-projected ReflectionProbes (UPDATE_ONCE) over the downtown plaza, HELLO MALL front and
	# the beach road: car clear-coat / glass pick up nearby buildings + sky. Placed AFTER culling so the cull
	# pass never removes the probe node itself.
	_build_reflection_probes()


# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------

func _texmat(albedo_file: String, tint: Color, tri: float, normal_file: String = "", rough: float = 0.9, metallic: float = 0.0, rough_file: String = "", norm_scale: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(TEX + albedo_file)
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metallic
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(tri, tri, tri)
	# v0.7.0 anti-shimmer (real-device 6058): mipmapped textures + 16x anisotropic filtering
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if normal_file != "":
		m.normal_enabled = true
		m.normal_texture = load(TEX + normal_file)
		m.normal_scale = norm_scale
	if rough_file != "":
		m.roughness_texture = load(TEX + rough_file)
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	return m


func _flatmat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _build_materials() -> void:
	# v0.6.0 — real CC0 PBR ground textures (Poly Haven 1K JPG, albedo + normal + roughness):
	#   asphalt_02 (roads, 5 m tile) · leafy_grass (lawns, 4.5 m tile) · patterned_paving_02 (pavers, 3.2 m tile)
	# v0.7.0 anti-shimmer + fresh grass:
	#   * normal_scale 1.1-1.25 -> 0.40-0.45 (far-distance normal shimmer on motion was the 6058 jaggies)
	#   * tile scale relaxed (5 m asphalt -> 6.2 m, pavers 3.2 m -> 4.2 m, grass 4.5 m -> 5.5 m)
	#   * grass-albedo.jpg is the hue-shifted fresh emerald turf (tools/make_grass_green.py, mean sRGB 74/164/50)
	# v0.9.0 — calmer, less saturated asphalt (neutral cool-grey) so the golden-hour light reads cleanly
	mat_asphalt = _texmat("asphalt-albedo.jpg", Color(0.66, 0.672, 0.69), 0.16, "asphalt-normal.jpg", 0.95, 0.0, "asphalt-rough.jpg", 0.42)
	mat_asphalt.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat_asphalt.metallic_specular = 0.55
	mat_pavers = _texmat("pavers-albedo.jpg", Color(0.84, 0.83, 0.80), 0.24, "pavers-normal.jpg", 0.95, 0.0, "pavers-rough.jpg", 0.42)
	mat_concrete = _texmat("concrete-albedo.jpg", Color(0.78, 0.78, 0.76), 0.20, "concrete-normal.jpg", 0.86, 0.0, "", 0.45)
	mat_grass = _texmat("grass-albedo.jpg", Color(0.94, 1.0, 0.88), 0.18, "grass-normal.jpg", 0.96, 0.0, "grass-rough.jpg", 0.40)
	mat_median = _texmat("grass-albedo.jpg", Color(0.96, 1.0, 0.90), 0.24, "grass-normal.jpg", 0.96, 0.0, "grass-rough.jpg", 0.40)
	mat_soil = _texmat("grass-albedo.jpg", Color(0.42, 0.34, 0.24), 0.9, "grass-normal.jpg", 0.99, 0.0, "grass-rough.jpg", 0.40)
	mat_hedge_leaf = _texmat("grass-albedo.jpg", Color(0.30, 0.52, 0.26), 0.95, "grass-normal.jpg", 0.95, 0.0, "grass-rough.jpg", 0.40)
	mat_white = _flatmat(Color(0.80, 0.80, 0.76))
	mat_yellow = _flatmat(Color(0.84, 0.67, 0.20))
	mat_rail = _texmat("concrete-albedo.jpg", Color(0.80, 0.80, 0.78), 0.5, "concrete-normal.jpg", 0.85, 0.0, "", 0.45)
	mat_rail.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_ledge = _texmat("concrete-albedo.jpg", Color(0.70, 0.71, 0.72), 0.5, "concrete-normal.jpg", 0.8, 0.0, "", 0.45)
	mat_bollard_glow = StandardMaterial3D.new()
	mat_bollard_glow.albedo_color = Color(0.95, 0.88, 0.62)
	mat_bollard_glow.emission_enabled = true
	mat_bollard_glow.emission = Color(1.0, 0.82, 0.45)
	mat_bollard_glow.emission_energy_multiplier = 0.0
	mat_pad = StandardMaterial3D.new()
	mat_pad.albedo_color = Color(0.16, 0.17, 0.19)
	mat_pad.roughness = 0.78
	mat_pad.metallic = 0.05
	mat_pad_line = _flatmat(Color(0.88, 0.88, 0.84))
	mat_glow = StandardMaterial3D.new()
	mat_glow.albedo_color = Color(0.72, 0.95, 1.0)
	mat_glow.emission_enabled = true
	mat_glow.emission = Color(0.40, 0.86, 1.0)
	mat_glow.emission_energy_multiplier = 1.5
	mat_dark_metal = StandardMaterial3D.new()
	mat_dark_metal.albedo_color = Color(0.11, 0.13, 0.16)
	mat_dark_metal.roughness = 0.38
	mat_dark_metal.metallic = 0.55
	# v0.3: waterfront / park materials
	# v1.0.1 — sand becomes a wet <-> dry PBR gradient shader (wet dark glossy near the waterline, dry warm
	# matte inland) instead of a flat pavers-textured slab.
	mat_sand = _make_sand_material()
	mat_wood = _texmat("pavers-albedo.jpg", Color(0.66, 0.47, 0.29), 0.36, "pavers-normal.jpg", 0.82, 0.0, "", 0.45)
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


func _make_sand_material() -> Material:
	sand_shader_ok = false
	var sp := "res://scripts/sand.gdshader"
	if ResourceLoader.exists(sp):
		var sh: Shader = load(sp) as Shader
		if sh != null:
			sand_shader_ok = true
			var sm := ShaderMaterial.new()
			sm.shader = sh
			sm.set_shader_parameter("shore_z", SHORE_Z)
			sm.set_shader_parameter("wet_width", 15.0)
			return sm
	return _texmat("pavers-albedo.jpg", Color(0.96, 0.87, 0.65), 0.10, "", 0.96)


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
		# v0.6.0 — junction box: the avenue slabs stop at xc +/- 6 and the cross street stops at z = +/- 15,
		# so this square was uncovered and the grass ground slab showed through (real-device 6046).
		_slab(xc - CROSS_HALF, -AVE_HALF, xc + CROSS_HALF, AVE_HALF, ROAD_Y, 0.9, mat_asphalt)
		road_rects.append(Rect2(xc - CROSS_HALF, -135.0, CROSS_HALF * 2.0, 270.0))
		road_rects.append(Rect2(xc - CROSS_HALF, -AVE_HALF, CROSS_HALF * 2.0, AVE_HALF * 2.0))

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


func _lane_arrow_x(mb, xc: float, z: float, dirx: float, y: float = MARK_Y) -> void:
	# straight lane arrow centred at xc pointing along dirx (+1 = east, -1 = west)
	var tail: float = xc - 1.5 * dirx
	var neck: float = xc + 0.5 * dirx
	var tip: float = xc + 1.55 * dirx
	_quad_rect(mb, minf(tail, neck), z - 0.11, maxf(tail, neck), z + 0.11, y)
	var hw := 0.44
	mb.add_tri(Vector3(neck, y, z - hw), Vector3(neck, y, z + hw), Vector3(tip, y, z), Vector3.UP)


func _lane_arrow_z(mb, zc: float, x: float, dirz: float, y: float = MARK_Y) -> void:
	var tail: float = zc - 1.5 * dirz
	var neck: float = zc + 0.5 * dirz
	var tip: float = zc + 1.55 * dirz
	_quad_rect(mb, x - 0.11, minf(tail, neck), x + 0.11, maxf(tail, neck), y)
	var hw := 0.44
	mb.add_tri(Vector3(x - hw, y, neck), Vector3(x + hw, y, neck), Vector3(x, y, tip), Vector3.UP)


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
			crosswalk_rects.append(Rect2(bx, -14.2, 2.3, 28.2))
		# across the cross street (north & south side of the avenue)
		for bz in [-18.8, 15.6]:
			var x: float = float(xc) - CROSS_HALF + 0.4
			while x < float(xc) + CROSS_HALF - 0.6:
				_quad_rect(wb, x, bz, x + 0.62, bz + 2.3, MARK_Y)
				x += 1.24
			crosswalk_rects.append(Rect2(xc - CROSS_HALF + 0.4, bz, 11.0, 2.3))
		# stop lines (eastbound in south carriageway, westbound in north carriageway)
		_quad_rect(wb, xc - CROSS_HALF - 4.1, 6.3, xc - CROSS_HALF - 3.65, 14.6, MARK_Y)
		_quad_rect(wb, xc + CROSS_HALF + 3.65, -14.6, xc + CROSS_HALF + 4.1, -6.3, MARK_Y)
		# stop lines on the cross street approaches
		_quad_rect(wb, xc - 5.6, -AVE_SW_HALF - 4.1, xc - 3.05, -AVE_SW_HALF - 3.65, MARK_Y)
		_quad_rect(wb, xc + 3.05, AVE_SW_HALF + 3.65, xc + 5.6, AVE_SW_HALF + 4.1, MARK_Y)
		# v0.6.0 lane arrows before every signalised junction (east/west + north/south approaches)
		for lz in [8.25, 12.75]:
			_lane_arrow_x(wb, xc - CROSS_HALF - 9.0, lz, 1.0)
			_lane_arrow_x(wb, xc + CROSS_HALF + 9.0, -lz, -1.0)
		for lx in [xc - 3.0, xc + 3.0]:
			_lane_arrow_z(wb, -AVE_SW_HALF - 9.0, lx, 1.0)
			_lane_arrow_z(wb, AVE_SW_HALF + 9.0, lx, -1.0)
	street_detail["lane_arrows"] = CROSS_XS.size() * 8

	# --- v0.6.0 apartment complex south (정문) & north (후문) gate crosswalks + stop lines ---
	for gz in [-75.0, -300.0]:
		var gbx := 360.85
		var gz0: float = gz - 7.0 + 0.4
		var gz1: float = gz + 7.0 - 0.2
		var zz: float = gz0
		while zz < gz1 - 0.4:
			_quad_rect(wb, gbx, zz, gbx + 2.3, zz + 0.62, MARK_Y)
			zz += 1.24
		crosswalk_rects.append(Rect2(gbx, gz0, 2.3, 11.6))
		# stop lines both approaches
		_quad_rect(wb, 356.05, gz - 5.8, 356.50, gz - 0.2, MARK_Y)
		_quad_rect(wb, 367.50, gz + 0.2, 367.95, gz + 5.8, MARK_Y)
	street_detail["gate_crosswalks"] = 2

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
	if file.contains("museum") or file.contains("school") or file.contains("library"):
		return {"rough": 0.62, "metal": 0.08, "spec": 0.5}
	if file.contains("hotel") or file.contains("mall") or file.contains("cinema"):
		return {"rough": 0.48, "metal": 0.16, "spec": 0.55}
	return {"rough": 0.72, "metal": 0.05, "spec": 0.45}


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
	return {"w": w, "d": d, "h": target_h, "cx": cx, "cz": cz, "inst": inst, "yaw": yaw_deg, "ground_y": gy}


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
		occluder_boxes.append({"cx": cx, "cz": cz, "yaw": deg_to_rad(yaw_deg), "w": float(d.get("w", 10.0)), "d": float(d.get("d", 10.0)), "h": h, "gy": SIDEWALK_Y, "kind": "core"})
	return d


func collapse_h(collide_h: float, h: float) -> float:
	return collide_h if collide_h > 0.0 else h


# ---------------------------------------------------------------------------
# v0.5.0 real architecture helpers (tevy metric models + landmarks + signs)
# ---------------------------------------------------------------------------

func _mesh_tris(m: Mesh) -> int:
	var t := 0
	if m == null:
		return 0
	for s in m.get_surface_count():
		var arrs = m.surface_get_arrays(s)
		if arrs.size() > Mesh.ARRAY_INDEX and arrs[Mesh.ARRAY_INDEX] != null:
			t += int((arrs[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
		elif arrs.size() > Mesh.ARRAY_VERTEX and arrs[Mesh.ARRAY_VERTEX] != null:
			t += int((arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3)
	return t


func _register_emissive_mat(m: StandardMaterial3D, base_e: float) -> void:
	if m == null or not m.emission_enabled:
		return
	# v1.0.1 — cap every registered emissive base at 1.6 (tevy GLBs ship KHR emissive strength up to 20:
	# tevy_village_shop canopy_light = 20, hospital lamp_green = 6, police lamp_blue = 6 … — the Vulkan
	# bloom runaway seen in real-device 5639 s05/s42/s20).
	base_e = clampf(base_e, 0.0, EmissiveGuard.EMISSION_CAP)
	m.emission_energy_multiplier = minf(m.emission_energy_multiplier, EmissiveGuard.EMISSION_CAP)
	for e in emissive_mats:
		if e["mat"] == m:
			return
	var rec := {"mat": m, "base": base_e}
	emissive_mats.append(rec)
	station_emissive_mats.append(rec)


func _place_real(file: String, cx: float, cz: float, yaw_deg: float, opts: Dictionary = {}) -> Dictionary:
	# tevy.dev models are authored at real metric scale (1 unit = 1 m): place at native height × scale.
	if file.contains("kenney"):
		boxy_building_count += 1
	var scale: float = float(opts.get("scale", 1.0))
	var h: float = _model_size(file).y * scale
	var gy: float = float(opts.get("ground_y", SIDEWALK_Y))
	var d := _place_model(MDL + "buildings/" + file, cx, cz, yaw_deg, h, {
		"collide": bool(opts.get("collide", true)), "collide_h": h,
		"footprint": bool(opts.get("footprint", true)), "ground_y": gy})
	if d.is_empty():
		return d
	d["file"] = file
	d["scale"] = scale
	building_count += 1
	occluder_boxes.append({"cx": cx, "cz": cz, "yaw": deg_to_rad(yaw_deg), "w": float(d.get("w", 10.0)), "d": float(d.get("d", 10.0)), "h": h, "gy": gy, "kind": "real"})
	if bool(opts.get("emissive", true)):
		_collect_emissive_overrides(d["inst"])
	return d


func _reg_landmark(key: String, d: Dictionary, file: String, extra: Dictionary = {}) -> void:
	if d.is_empty():
		return
	var gy: float = float(d.get("ground_y", SIDEWALK_Y))
	var w: float = float(d.get("w", 0.0))
	var dd: float = float(d.get("d", 0.0))
	var yaw: float = float(d.get("yaw", 0.0))
	var yaw_r := deg_to_rad(yaw)
	var ex: float = dd if (int(yaw) % 180 == 90) else w
	var ez: float = w if (int(yaw) % 180 == 90) else dd
	var cx: float = float(d.get("cx", 0.0))
	var cz: float = float(d.get("cz", 0.0))
	var rec := {
		"key": key, "file": file, "cx": cx, "cz": cz, "yaw": yaw, "w": w, "d": dd, "h": float(d.get("h", 0.0)),
		"ground_y": gy,
		"rect": Rect2(cx - ex * 0.5, cz - ez * 0.5, ex, ez),
		"fwd": Vector3(sin(yaw_r), 0.0, cos(yaw_r)),
	}
	for k in extra.keys():
		rec[k] = extra[k]
	landmark_info[key] = rec


func _place_mint_landmark(key: String, file: String, cx: float, cz: float, yaw_deg: float, h: float, tint: Color = Color(0, 0, 0, 0)) -> Dictionary:
	if file.contains("kenney"):
		boxy_building_count += 1
	var d := _place_building(file, cx, cz, yaw_deg, h, -1.0, tint)
	_reg_landmark(key, d, file)
	return d


func _sign_mat(key: String) -> StandardMaterial3D:
	if _sign_mat_cache.has(key):
		return _sign_mat_cache[key]
	var path: String = SIGNS_DIR + key + ".png"
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 1.0, 1.0)
	m.albedo_texture = tex
	m.roughness = 0.55
	m.metallic = 0.0
	# v0.7.0 fix (real-device 6064): ADD operator + white emission turned every poster / HELLO MALL logo into a
	# blank white sheet at night. MULTIPLY keeps the original logo colours & lettering readable while backlit.
	m.emission_enabled = tex != null
	m.emission = Color(1.0, 1.0, 1.0)
	m.emission_texture = tex
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	m.emission_energy_multiplier = 0.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_sign_mat_cache[key] = m
	sign_mats.append({"mat": m, "key": key, "tex_ok": tex != null})
	return m


func _add_sign(key: String, pos: Vector3, yaw_deg: float, size: Vector2, back_panel: bool = true) -> void:
	# Thin dark backing frame + textured front panel. Faces +Z of its holder, rotated by yaw_deg.
	var holder := Node3D.new()
	holder.name = "Sign_" + key
	holder.position = pos
	holder.rotation_degrees.y = yaw_deg
	if back_panel:
		var back := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(size.x + 0.16, size.y + 0.16, 0.10)
		back.mesh = bm
		back.material_override = mat_dark_metal
		back.position = Vector3(0.0, 0.0, -0.055)
		back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(back)
	var face := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	face.mesh = qm
	face.material_override = _sign_mat(key)
	face.position = Vector3(0.0, 0.0, 0.006)
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(face)
	buildings_root.add_child(holder)
	sign_count += 1
	sign_records.append({"key": key, "pos": pos, "yaw": yaw_deg, "w": size.x, "h": size.y})


func _sign_on_front(key: String, rec: Dictionary, y_above_ground: float, size: Vector2, out: float = 0.16, both_sides: bool = false) -> void:
	# Mount flush on the building's AABB front face (front = local +Z rotated by rec.yaw).
	var yaw: float = float(rec["yaw"])
	var yr := deg_to_rad(yaw)
	var fwd := Vector3(sin(yr), 0.0, cos(yr))
	var c := Vector3(float(rec["cx"]), float(rec.get("ground_y", SIDEWALK_Y)) + y_above_ground, float(rec["cz"]))
	_add_sign(key, c + fwd * (float(rec["d"]) * 0.5 + out), yaw, size)
	if both_sides:
		_add_sign(key, c - fwd * (float(rec["d"]) * 0.5 + out), yaw + 180.0, size)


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

	# --- Police Station landmark record (signs / minimap) ---
	if not ps.is_empty():
		_reg_landmark("police", ps, "tevy_police_station.glb")

	# --- v0.5.0: every remaining core block is a real CC0 landmark building (no boxy filler models) ---
	_build_core_landmarks()


func _build_core_landmarks() -> void:
	# 13 outer + 4 inner-footprint blocks: civic row (town hall · library · museum), commercial blocks
	# (mall · hotel · cinema · shops), emergency/public row (hospital · fire station), residential blocks.
	for e in CORE_MINT:
		_place_mint_landmark(String(e[0]), String(e[1]), float(e[2]), float(e[3]), float(e[4]), float(e[5]), e[6])
	for e in CORE_REAL:
		# v0.6.0 — tevy_storefront_module (12 x 6 x 2.7 m paper-thin facade sheet, real-device 6042 "앞쪽만 있는 상가") is retired
		if String(e[1]).contains("storefront_module"):
			continue
		var d := _place_real(String(e[1]), float(e[2]), float(e[3]), float(e[4]))
		_reg_landmark(String(e[0]), d, String(e[1]))
	_build_hello_mall()


func _build_hello_mall() -> void:
	# v0.6.0 — HELLO MALL: wide low-rise Korean department-store box (47 m x 30 m x 15.5 m — the whole west block),
	# 1F stone podium + long glass show window + entrance canopy, 3-storey dark glass curtain wall with stone piers,
	# large HELLO MALL logo + 4 advertising posters on the front, banners on both side faces. Night backlight via sign_mats.
	var cx := -70.0
	var cz := -46.0
	var W := 47.0
	var D := 30.0
	var H := 15.5
	var gy := SIDEWALK_Y
	var root := Node3D.new()
	root.name = "HelloMall"
	buildings_root.add_child(root)
	var mat_stone := _texmat("concrete-albedo.jpg", Color(0.86, 0.84, 0.80), 0.33, "concrete-normal.jpg", 0.82)
	var mat_dark := _texmat("concrete-albedo.jpg", Color(0.24, 0.26, 0.30), 0.4, "concrete-normal.jpg", 0.7)
	var mat_glass := StandardMaterial3D.new()
	mat_glass.albedo_color = Color(0.10, 0.17, 0.24)
	mat_glass.roughness = 0.07
	mat_glass.metallic = 0.55
	mat_glass.emission_enabled = true
	# v0.7.0: soft warm interior light only (base 0.24 / 0.40 × night 1.15 -> 0.28 / 0.46; never a white sheet)
	mat_glass.emission = Color(1.0, 0.78, 0.50)
	mat_glass.emission_energy_multiplier = 0.0
	_register_emissive_mat(mat_glass, 0.24)
	var mat_glass_warm := mat_glass.duplicate() as StandardMaterial3D
	mat_glass_warm.albedo_color = Color(0.24, 0.19, 0.13)
	mat_glass_warm.roughness = 0.10
	mat_glass_warm.metallic = 0.3
	mat_glass_warm.emission = Color(1.0, 0.80, 0.52)
	_register_emissive_mat(mat_glass_warm, 0.40)
	# 1) stone podium (1F)
	_vbox(Vector3(cx, gy + 2.2, cz), Vector3(W, 4.4, D), mat_stone, root)
	# 2) upper glass curtain wall (inset 1.5 m on each side)
	_vbox(Vector3(cx, gy + 4.4 + (H - 4.4) * 0.5, cz), Vector3(W - 3.0, H - 4.4, D - 2.4), mat_glass, root)
	# 3) stone corner piers + floor spandrels + roof parapet
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_vbox(Vector3(cx + sx * (W * 0.5 - 0.9), gy + H * 0.5, cz + sz * (D * 0.5 - 0.9)), Vector3(1.8, H, 1.8), mat_stone, root)
	for by in [8.1, 11.8]:
		_vbox(Vector3(cx, gy + by, cz), Vector3(W - 2.6, 0.55, D - 2.0), mat_dark, root)
	_vbox(Vector3(cx, gy + H + 0.25, cz), Vector3(W + 0.5, 0.5, D + 0.5), mat_dark, root)
	# vertical stone fins across the glass front for rhythm
	for fx in [-18.0, -9.0, 0.0, 9.0, 18.0]:
		_vbox(Vector3(cx + fx, gy + 9.9, cz + D * 0.5 - 1.15), Vector3(0.5, H - 4.6, 0.35), mat_stone, root)
	# 4) 1F glass show windows (left / right of the v0.8.0 glass atrium annex — the annex itself is built by
	#    scripts/interiors.gd: x -83..-57, z -31..-22.5 with a real transparent glass front, automatic doors,
	#    a 2-storey atrium lobby, mezzanine, twin escalators, food court, racks and info kiosk)
	var fz: float = cz + D * 0.5
	for sxw in [-1.0, 1.0]:
		_vbox(Vector3(cx + sxw * 16.6, gy + 2.05, fz + 0.10), Vector3(12.6, 3.3, 0.26), mat_glass_warm, root)
	# slim steel mullions on the side show windows
	for sxm in [-22.4, -16.6, -10.4, 10.4, 16.6, 22.4]:
		_vbox(Vector3(cx + sxm, gy + 2.05, fz + 0.24), Vector3(0.14, 3.4, 0.16), mat_dark_metal, root)
	# 5) rooftop plant boxes
	_vbox(Vector3(cx - 2.0, gy + H + 1.15, cz - 3.0), Vector3(16.0, 1.8, 5.0), mat_dark, root)
	# collision + footprint + landmark record
	_add_box_collider(Vector3(cx, gy + H * 0.5, cz), Vector3(W, H, D), 0.0)
	building_rects.append(Rect2(cx - W * 0.5, cz - D * 0.5, W, D).grow(0.4))
	building_count += 1
	occluder_boxes.append({"cx": cx, "cz": cz, "yaw": 0.0, "w": W, "d": D, "h": H, "gy": gy, "kind": "mall"})
	landmark_info["mall"] = {
		"key": "mall", "file": "hello_mall", "cx": cx, "cz": cz, "yaw": 0.0, "w": W, "d": D, "h": H,
		"ground_y": gy, "rect": Rect2(cx - W * 0.5, cz - D * 0.5, W, D), "fwd": Vector3(0.0, 0.0, 1.0),
	}
	# 6) HELLO MALL logo + 4 advertising posters on the front (facing +Z to the avenue)
	_add_sign("mall_logo", Vector3(cx, gy + 13.3, fz + 0.16), 0.0, Vector2(20.0, 3.8))
	_add_sign("mall_ad1", Vector3(cx - 18.0, gy + 8.7, fz + 0.16), 0.0, Vector2(4.2, 7.2))
	_add_sign("mall_ad2", Vector3(cx - 10.6, gy + 8.7, fz + 0.16), 0.0, Vector2(4.2, 7.2))
	_add_sign("mall_ad3", Vector3(cx + 10.6, gy + 8.7, fz + 0.16), 0.0, Vector2(4.2, 7.2))
	_add_sign("mall_ad4", Vector3(cx + 18.0, gy + 8.7, fz + 0.16), 0.0, Vector2(4.2, 7.2))
	# side faces (east +X / west -X)
	_add_sign("mall_ad2", Vector3(cx + W * 0.5 + 0.14, gy + 9.0, cz), 90.0, Vector2(9.0, 3.2))
	_add_sign("mall_ad4", Vector3(cx - W * 0.5 - 0.14, gy + 9.0, cz), 270.0, Vector2(9.0, 3.2))
	var vis_end_note := "banners=7"
	mall_info = {
		"cx": cx, "cz": cz, "w": W, "d": D, "h": H, "gy": gy, "rect": Rect2(cx - W * 0.5, cz - D * 0.5, W, D),
		"banners": ["mall_logo", "mall_ad1", "mall_ad2", "mall_ad3", "mall_ad4"], "glass_mat": mat_glass, "note": vis_end_note,
	}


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

# ---------------------------------------------------------------------------
# v0.5.0 — generic MultiMesh builder for real CC0 architecture
#   Instantiates a building model once, duplicates each MeshInstance3D mesh + material
#   (keeping its PBR textures and registering self-emissive window materials for the
#   night factor) and instances it across all items in a single MultiMesh per sub-mesh.
# ---------------------------------------------------------------------------

func _build_model_multimesh(file: String, items: Array, prefix: String, ground_y: float, vis_end: float, cast_shadow: bool, count_ring: bool = false) -> int:
	var scn: PackedScene = load(MDL + "buildings/" + file)
	if scn == null:
		push_error("WorldBuilder: missing multimesh model " + file)
		return 0
	var tmp: Node3D = scn.instantiate()
	var ab := _model_aabb(tmp)
	var gi := 0
	var total_tris := 0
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
				if mat.emission_enabled:
					mat.emission_energy_multiplier = minf(mat.emission_energy_multiplier, EmissiveGuard.EMISSION_CAP)
					_register_emissive_mat(mat, mat.emission_energy_multiplier)
				base_mesh.surface_set_material(s_i, mat)
		total_tris += _mesh_tris(base_mesh)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = base_mesh
		mm.instance_count = items.size()
		for i in items.size():
			var it: Dictionary = items[i]
			var k: float = float(it["s"])
			var R := Basis(Vector3.UP, float(it["yaw"]))
			var B := R.scaled(Vector3(k, k, k))
			var o := Vector3(-ab.get_center().x * k, -ab.position.y * k, -ab.get_center().z * k)
			var wpos := Vector3(float(it["x"]), ground_y, float(it["z"]))
			mm.set_instance_transform(i, Transform3D(B, wpos + R * o) * local_xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = prefix + file.get_basename() + ("_%d" % gi if gi > 0 else "")
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_end > 0.0:
			mmi.visibility_range_end = vis_end
		buildings_root.add_child(mmi)
		gi += 1
	tmp.free()
	if prefix.begins_with("Outer_"):
		outer_multimesh_count += gi
		outer_triangle_count += total_tris * items.size()
	if count_ring:
		ring_triangles += total_tris * items.size()
	return gi


# ---------------------------------------------------------------------------
# Distant skyline ring (MultiMesh of real CC0 LOD2 towers — no boxy models)
# ---------------------------------------------------------------------------

func _build_skyline_ring() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026122903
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
		var r := rng.randf()
		var file: String = "tevy_korean_apartment_tower_l2.glb"
		if r > 0.28:
			file = "tevy_mixed_tenant_block_l2.glb"
		if r > 0.50:
			file = "tevy_pencil_building_l2.glb"
		if r > 0.68:
			file = "tevy_apartment_block_l2.glb"
		if r > 0.84:
			file = "tevy_corner_shop_block_l2.glb"
		var sz := _model_size(file)
		var base_h: float = sz.y
		var dist_fade: float = 1.0 - 0.24 * clampf((Vector2(x, z).length() - 440.0) / 300.0, 0.0, 1.0)
		var h: float = clampf(base_h, 12.9, 92.0) * rng.randf_range(0.88, 1.30) * dist_fade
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
		if not groups.has(file):
			groups[file] = []
		var yaw_deg: float = float(rng.randi() % 4) * 90.0 + rng.randf_range(-8.0, 8.0)
		groups[file].append({"x": x, "z": z, "yaw": deg_to_rad(yaw_deg), "s": s, "h": h})
		var ww: float = sz.x * s
		var dd: float = sz.z * s
		building_rects.append(Rect2(x - ww * 0.5, z - dd * 0.5, ww, dd).grow(0.4))
		_add_box_collider(Vector3(x, h * 0.5, z), Vector3(ww, h, dd))
		occluder_boxes.append({"cx": x, "cz": z, "yaw": deg_to_rad(yaw_deg), "w": ww, "d": dd, "h": h, "gy": 0.0, "kind": "ring"})
		building_count += 1
		ring_building_count += 1
	for file in groups.keys():
		_build_model_multimesh(String(file), groups[file], "Ring_", 0.0, 420.0, false, true)


# ---------------------------------------------------------------------------
# Overpass (v0.5.0: straight centerline over the avenue median, 8 m high, ramps both ends, median pillars)
#   Deck centerline AND every T-pier are sampled from the SAME _ov_frame(x) function. The old lateral
#   ±4.8 m sine wobble made the deck weave off the median while the piers appeared detached / over the
#   lanes — v0.5.0 keeps z = 0 so the deck (z ±5) and the pier caps (z ±5.2) stay inside the median (z ±6)
#   and never block the lower carriageways (z 6..15).
# ---------------------------------------------------------------------------

func _ov_z(x: float) -> float:
	return 0.0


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
	# v0.7.0 — Korean urban expressway upgrade (overpass detail pass):
	#   * box-girder deck: 3 longitudinal concrete box girders under the slab + fascia lips + expansion-joint bands
	#   * sloped New-Jersey barriers + 2 rows of steel safety-pipe railing + night reflector delineators
	#   * T-piers rebuilt as footing -> chamfered/tapered column -> cap beam -> bearing pads, with a yellow/black
	#     safety band at the base (all piers merged into a handful of meshes — ~80 fewer MeshInstance nodes than v0.6)
	#   * symmetrical overpass lamp masts along both barriers + under-bridge downlight strips (emissive at night)
	# Geometry stays inside |z| <= 5.25 (T43 deck overhang guard) and the drivable collision trimesh is unchanged.
	var st_top := SurfaceTool.new()
	st_top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bot := SurfaceTool.new()
	st_bot.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rail = load("res://scripts/mesh_builder.gd").new()
	var col_pts := PackedVector3Array()
	var wb = load("res://scripts/mesh_builder.gd").new()

	# merged detail materials / batches
	var st_steel := SurfaceTool.new(); st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_joint := SurfaceTool.new(); st_joint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_delin := SurfaceTool.new(); st_delin.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_lamp_pole := SurfaceTool.new(); st_lamp_pole.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_lamp_head := SurfaceTool.new(); st_lamp_head.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_down := SurfaceTool.new(); st_down.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat_steel := StandardMaterial3D.new()
	mat_steel.albedo_color = Color(0.58, 0.62, 0.67)
	mat_steel.roughness = 0.36
	mat_steel.metallic = 0.65
	mat_steel.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_steel.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var mat_reflector := StandardMaterial3D.new()
	mat_reflector.albedo_color = Color(0.95, 0.78, 0.35)
	mat_reflector.roughness = 0.4
	mat_reflector.emission_enabled = true
	mat_reflector.emission = Color(1.0, 0.80, 0.40)
	mat_reflector.emission_energy_multiplier = 0.0
	_register_emissive_mat(mat_reflector, 1.5)
	var mat_ov_lamp := StandardMaterial3D.new()
	mat_ov_lamp.albedo_color = Color(0.95, 0.92, 0.82)
	mat_ov_lamp.roughness = 0.4
	mat_ov_lamp.emission_enabled = true
	mat_ov_lamp.emission = Color(1.0, 0.82, 0.55)
	mat_ov_lamp.emission_energy_multiplier = 0.0
	_register_emissive_mat(mat_ov_lamp, 2.6)
	var mat_down := StandardMaterial3D.new()
	mat_down.albedo_color = Color(0.86, 0.88, 0.90)
	mat_down.roughness = 0.4
	mat_down.emission_enabled = true
	mat_down.emission = Color(1.0, 0.84, 0.62)
	mat_down.emission_energy_multiplier = 0.0
	_register_emissive_mat(mat_down, 1.1)
	var mat_band_y := StandardMaterial3D.new()
	mat_band_y.albedo_color = Color(0.93, 0.72, 0.10)
	mat_band_y.roughness = 0.6
	mat_band_y.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mat_band_k := StandardMaterial3D.new()
	mat_band_k.albedo_color = Color(0.06, 0.06, 0.07)
	mat_band_k.roughness = 0.7
	mat_band_k.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st_band_y := SurfaceTool.new(); st_band_y.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_band_k := SurfaceTool.new(); st_band_k.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step := 2.5
	var x := -OV_END
	var prev := _ov_frame(x)
	var idx := 0
	var ov_counts := {"girder_tris": 0, "joints": 0, "posts": 0, "delineators": 0, "lamps": 0, "downlights": 0}
	while x < OV_END - 0.001:
		x = minf(x + step, OV_END)
		var cur := _ov_frame(x)
		var n_prev: Vector3 = prev[3]
		var n_cur: Vector3 = cur[3]
		var lat_prev: Vector3 = prev[2]
		var lat_cur: Vector3 = cur[2]

		# top surface (asphalt — mat_asphalt carries mipmaps + 16x anisotropic + softened normal)
		var a := _ov_pt(prev, -OV_HALF_W, 0.0)
		var b := _ov_pt(prev, OV_HALF_W, 0.0)
		var c := _ov_pt(cur, OV_HALF_W, 0.0)
		var d := _ov_pt(cur, -OV_HALF_W, 0.0)
		_ov_tri(st_top, a, b, c, n_prev, n_prev, n_cur)
		_ov_tri(st_top, a, c, d, n_prev, n_cur, n_cur)
		col_pts.append(a); col_pts.append(b); col_pts.append(c)
		col_pts.append(a); col_pts.append(c); col_pts.append(d)

		# bottom surface (concrete slab soffit)
		var ab := _ov_pt(prev, -OV_HALF_W, -OV_THICK)
		var bb := _ov_pt(prev, OV_HALF_W, -OV_THICK)
		var cb := _ov_pt(cur, OV_HALF_W, -OV_THICK)
		var db := _ov_pt(cur, -OV_HALF_W, -OV_THICK)
		_ov_tri(st_bot, ab, bb, cb, -n_prev, -n_prev, -n_cur)
		_ov_tri(st_bot, ab, cb, db, -n_prev, -n_cur, -n_cur)

		# side faces (concrete beam edge)
		_ov_quad_n(st_bot, a, d, db, ab, -lat_prev, -lat_cur)
		_ov_quad_n(st_bot, b, c, cb, bb, lat_prev, lat_cur)

		# --- v0.7.0 box-girder detail under the slab: 3 longitudinal girders (lat -3.1 / 0 / +3.1, 0.95 wide, 0.62 deep)
		for goff in [-3.1, 0.0, 3.1]:
			_ov_beam(st_bot, prev, cur, goff, 0.474, 0.62)
			ov_counts["girder_tris"] += 6
		# fascia lips: outer vertical face dropping 0.50 m just inside the slab edge + soffit return
		for sd in [-1.0, 1.0]:
			_ov_fascia(st_bot, prev, cur, sd, OV_HALF_W, 0.50, 0.20)
		# cross diaphragms every 5 steps (12.5 m): a thin 0.28 m concrete web between girders under the slab
		if idx % 5 == 2:
			for seg in [[-3.1, -1.4], [-1.6, -0.05], [0.05, 1.6], [1.4, 3.1]]:
				var l0: float = float(seg[0]); var l1: float = float(seg[1])
				var q0 := _ov_pt(prev, l0, -OV_THICK); var q1 := _ov_pt(prev, l1, -OV_THICK)
				var q2 := _ov_pt(cur, l1, -OV_THICK); var q3 := _ov_pt(cur, l0, -OV_THICK)
				_ov_quad_n(st_bot, q0, q1, q2, q3, -prev[1], -cur[1])

		# jersey barriers (sloped profile) along both edges
		_ov_barrier(st_rail, prev, cur, 1.0)
		_ov_barrier(st_rail, prev, cur, -1.0)

		# steel safety railing: 2 pipe rows + a post every step (2.5 m) on top of each barrier
		for sd in [-1.0, 1.0]:
			var roff: float = sd * (OV_HALF_W - 0.30)
			_ov_pipe(st_steel, prev, cur, roff, 0.86 + 0.62, 0.065)
			_ov_pipe(st_steel, prev, cur, roff, 0.86 + 1.06, 0.065)
			_ov_box_basis(st_steel, _ov_pt(prev, roff, 0.86) + n_prev * 0.58, Vector3(0.085, 1.10, 0.085), Basis.IDENTITY)
			ov_counts["posts"] += 2

		# expansion joints on the deck (dark steel band across the lanes every ~30 m)
		if idx % 12 == 6:
			var jp := _ov_pt(prev, -OV_HALF_W + 0.42, 0.012)
			var jq := _ov_pt(prev, OV_HALF_W - 0.42, 0.012)
			var jr := _ov_pt(cur, OV_HALF_W - 0.42, 0.012)
			var js := _ov_pt(cur, -OV_HALF_W + 0.42, 0.012)
			_ov_quad_n(st_joint, jp, jq, jr, js, n_prev, n_cur)
			ov_counts["joints"] += 1

		# night reflector delineators on top of both barriers every 7.5 m
		if idx % 3 == 1:
			for sd2 in [-1.0, 1.0]:
				var doff: float = sd2 * (OV_HALF_W - 0.30)
				_ov_box_basis(st_delin, _ov_pt(prev, doff, 0.86 + 0.12), Vector3(0.11, 0.14, 0.06), Basis.IDENTITY)
				ov_counts["delineators"] += 1

		# symmetrical overpass lamp masts every 15 m (both barriers): pole + inward arm + LED head
		if idx % 6 == 3:
			for sd3 in [-1.0, 1.0]:
				var loff: float = sd3 * (OV_HALF_W - 0.30)
				var base_p := _ov_pt(prev, loff, 0.86)
				var top_p := base_p + Vector3(0.0, 2.9, 0.0)
				_ov_box_basis(st_lamp_pole, base_p + Vector3(0.0, 1.45, 0.0), Vector3(0.11, 2.9, 0.11), Basis.IDENTITY)
				var arm_end := top_p + Vector3(0.0, 0.08, -sd3 * 1.15)
				_ov_box_basis(st_lamp_pole, (top_p + arm_end) * 0.5, Vector3(0.07, 0.07, 1.15), Basis.IDENTITY)
				_ov_box_basis(st_lamp_head, arm_end + Vector3(0.0, -0.06, -sd3 * 0.10), Vector3(0.22, 0.09, 0.36), Basis.IDENTITY)
				ov_counts["lamps"] += 2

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
	mi_top.name = "OverpassDeck"
	overpass_root.add_child(mi_top)

	var bot_mesh := st_bot.commit()
	var mi_bot := MeshInstance3D.new()
	mi_bot.mesh = bot_mesh
	mi_bot.material_override = mat_rail
	mi_bot.name = "OverpassStructure"
	overpass_root.add_child(mi_bot)

	var rail_mi: MeshInstance3D = st_rail.commit(mat_rail, false)
	if rail_mi != null:
		rail_mi.name = "OverpassBarriers"
		overpass_root.add_child(rail_mi)
	var mark_mi: MeshInstance3D = wb.commit(mat_white)
	if mark_mi != null:
		mark_mi.name = "OverpassMarkings"
		overpass_root.add_child(mark_mi)
	# v0.7.0 merged detail batches (6 MeshInstance total for the whole expressway detail)
	_commit_st(st_steel, mat_steel, "OverpassRailSteel")
	_commit_st(st_joint, mat_dark_metal, "OverpassExpansionJoints")
	_commit_st(st_delin, mat_reflector, "OverpassDelineators")
	_commit_st(st_lamp_pole, mat_dark_metal, "OverpassLampPoles")
	_commit_st(st_lamp_head, mat_ov_lamp, "OverpassLampHeads")

	# Collision (concave trimesh on top surface) — unchanged from v0.5/v0.6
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

	# ---- T-piers (merged into 3 concrete batches + 2 hazard-band batches) ----
	var st_pier := SurfaceTool.new(); st_pier.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_pier_dark := SurfaceTool.new(); st_pier_dark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pier_n := 0
	var station := -322.0
	while station <= 322.001:
		if _pillar_valid(station):
			_add_pillar_merged(station, st_pier, st_pier_dark, st_band_y, st_band_k, st_down)
			pier_n += 1
			ov_counts["downlights"] += 1
		else:
			pillar_skipped += 1
		station += 14.0
	_commit_st(st_down, mat_down, "OverpassDownlights")
	_commit_st(st_pier, mat_rail, "OverpassPiers")
	_commit_st(st_pier_dark, mat_dark_metal, "OverpassBearingPads")
	_commit_st(st_band_y, mat_band_y, "OverpassHazardYellow")
	_commit_st(st_band_k, mat_band_k, "OverpassHazardBlack")
	overpass_span_x = OV_END
	overpass_detail = {"girder_tris": ov_counts["girder_tris"], "joints": ov_counts["joints"], "posts": ov_counts["posts"], "delineators": ov_counts["delineators"], "lamps": ov_counts["lamps"], "downlights": ov_counts["downlights"], "piers": pier_n, "merged_pier_meshes": 5, "rail_pipes": 4}

	# Highway signs at both ramp approaches
	_add_highway_sign(Vector3(350.0, 6.4, 0.0), -PI * 0.5)
	_add_highway_sign(Vector3(-350.0, 6.4, 0.0), PI * 0.5)


func _commit_st(st: SurfaceTool, mat: Material, node_name: String) -> void:
	if st == null:
		return
	var mesh: ArrayMesh = st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.name = node_name
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	overpass_root.add_child(mi)


func _st_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	st.set_normal(n); st.set_uv(Vector2(a.x + a.z, a.y)); st.add_vertex(a)
	st.set_normal(n); st.set_uv(Vector2(b.x + b.z, b.y)); st.add_vertex(b)
	st.set_normal(n); st.set_uv(Vector2(c.x + c.z, c.y)); st.add_vertex(c)


func _st_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_st_tri(st, a, b, c, n)
	_st_tri(st, a, c, d, n)


func _ov_box_basis(st: SurfaceTool, center: Vector3, size: Vector3, b: Basis) -> void:
	# axis-aligned (optionally yawed) box added to a SurfaceTool (6 quads, world normals)
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	for ax in 3:
		for sgn in [-1.0, 1.0]:
			var nl := Vector3.ZERO
			nl[ax] = sgn
			var n: Vector3 = (b * nl).normalized()
			var ua: Vector3 = Vector3.ZERO; ua[(ax + 1) % 3] = 1.0
			var va: Vector3 = Vector3.ZERO; va[(ax + 2) % 3] = 1.0
			var hu: float = size[(ax + 1) % 3] * 0.5
			var hv: float = size[(ax + 2) % 3] * 0.5
			var ctr: Vector3 = center + b * (nl * (size[ax] * 0.5))
			var u: Vector3 = (b * ua) * hu
			var v: Vector3 = (b * va) * hv
			_st_quad(st, ctr - u - v, ctr + u - v, ctr + u + v, ctr - u + v, n)


func _ov_beam(st: SurfaceTool, prev: Array, cur: Array, lat_c: float, half_w: float, drop: float) -> void:
	# under-deck longitudinal box girder: bottom face + 2 sides (hangs `drop` below the slab soffit)
	var base: float = -OV_THICK
	var a0 := _ov_pt(prev, lat_c - half_w, base); var b0 := _ov_pt(prev, lat_c + half_w, base)
	var c0 := _ov_pt(cur, lat_c + half_w, base); var d0 := _ov_pt(cur, lat_c - half_w, base)
	var a1 := _ov_pt(prev, lat_c - half_w, base - drop); var b1 := _ov_pt(prev, lat_c + half_w, base - drop)
	var c1 := _ov_pt(cur, lat_c + half_w, base - drop); var d1 := _ov_pt(cur, lat_c - half_w, base - drop)
	var n_prev: Vector3 = prev[3]; var n_cur: Vector3 = cur[3]
	var lat_prev: Vector3 = prev[2]; var lat_cur: Vector3 = cur[2]
	_ov_quad_n(st, a1, b1, c1, d1, -n_prev * 0.9 + lat_prev * 0.1, -n_cur * 0.9 + lat_cur * 0.1)
	_ov_quad_n(st, a0, d0, d1, a1, -lat_prev, -lat_cur)
	_ov_quad_n(st, b0, b1, c1, c0, lat_prev, lat_cur)


func _ov_fascia(st: SurfaceTool, prev: Array, cur: Array, side: float, lat_edge: float, drop: float, thick: float) -> void:
	# outer edge fascia lip + soffit return along the deck edge
	var lat_prev: Vector3 = prev[2]; var lat_cur: Vector3 = cur[2]
	var n_prev: Vector3 = prev[3]; var n_cur: Vector3 = cur[3]
	var lo: float = side * (lat_edge - thick)
	var hi: float = side * lat_edge
	var a0 := _ov_pt(prev, hi, 0.0); var b0 := _ov_pt(cur, hi, 0.0)
	var a1 := _ov_pt(prev, hi, -drop); var b1 := _ov_pt(cur, hi, -drop)
	var c1 := _ov_pt(cur, lo, -drop); var d1 := _ov_pt(prev, lo, -drop)
	_ov_quad_n(st, a0, a1, b1, b0, lat_prev * side, lat_cur * side)
	_ov_quad_n(st, a1, d1, c1, b1, -n_prev, -n_cur)


func _ov_pipe(st: SurfaceTool, prev: Array, cur: Array, lat_off: float, up: float, r: float) -> void:
	# square-section steel handrail pipe along the deck edge (cheap 4-face tube)
	var p0 := _ov_pt(prev, lat_off, up); var p1 := _ov_pt(cur, lat_off, up)
	var lat_prev: Vector3 = prev[2]; var lat_cur: Vector3 = cur[2]
	var n_prev: Vector3 = prev[3]; var n_cur: Vector3 = cur[3]
	_ov_quad_n(st, p0 - lat_prev * r + n_prev * r, p1 - lat_cur * r + n_cur * r, p1 + lat_cur * r + n_cur * r, p0 + lat_prev * r + n_prev * r, (n_prev + n_cur).normalized(), (n_prev + n_cur).normalized())
	_ov_quad_n(st, p0 - lat_prev * r - n_prev * r, p1 - lat_cur * r - n_cur * r, p1 + lat_cur * r - n_cur * r, p0 + lat_prev * r - n_prev * r, (-n_prev - n_cur).normalized(), (-n_prev - n_cur).normalized())
	_ov_quad_n(st, p0 + lat_prev * r - n_prev * r, p1 + lat_cur * r - n_cur * r, p1 + lat_cur * r + n_cur * r, p0 + lat_prev * r + n_prev * r, (lat_prev + lat_cur).normalized(), (lat_prev + lat_cur).normalized())
	_ov_quad_n(st, p0 - lat_prev * r - n_prev * r, p1 - lat_cur * r - n_cur * r, p1 - lat_cur * r + n_cur * r, p0 - lat_prev * r + n_prev * r, (-lat_prev - lat_cur).normalized(), (-lat_prev - lat_cur).normalized())


func _ov_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	st.set_normal(na); st.set_uv(Vector2(a.x, a.z) * 0.2); st.add_vertex(a)
	st.set_normal(nb); st.set_uv(Vector2(b.x, b.z) * 0.2); st.add_vertex(b)
	st.set_normal(nc); st.set_uv(Vector2(c.x, c.z) * 0.2); st.add_vertex(c)


func _ov_quad_n(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3) -> void:
	_ov_tri(st, a, b, c, na, na, nb)
	_ov_tri(st, a, c, d, na, nb, nb)


func _ov_barrier(mb, prev: Array, cur: Array, side: float) -> void:
	# v0.7.0 sloped New-Jersey barrier: 0.46 m footing -> 0.22 m top at 0.86 m height (within |z| <= 5.1)
	var base_w := 0.46
	var top_w := 0.22
	var h_low := 0.24
	var h_top := 0.86
	var off: float = side * (OV_HALF_W - base_w * 0.5 - 0.02)
	var n_prev: Vector3 = prev[3]
	var n_cur: Vector3 = cur[3]
	var lat_prev: Vector3 = prev[2]
	var lat_cur: Vector3 = cur[2]
	var b_l0 := _ov_pt(prev, off - base_w * 0.5, 0.0); var b_r0 := _ov_pt(prev, off + base_w * 0.5, 0.0)
	var b_l1 := _ov_pt(cur, off - base_w * 0.5, 0.0); var b_r1 := _ov_pt(cur, off + base_w * 0.5, 0.0)
	var m_l0 := _ov_pt(prev, off - base_w * 0.5, h_low); var m_r0 := _ov_pt(prev, off + base_w * 0.5, h_low)
	var m_l1 := _ov_pt(cur, off - base_w * 0.5, h_low); var m_r1 := _ov_pt(cur, off + base_w * 0.5, h_low)
	var t_l0 := _ov_pt(prev, off - top_w * 0.5, h_top); var t_r0 := _ov_pt(prev, off + top_w * 0.5, h_top)
	var t_l1 := _ov_pt(cur, off - top_w * 0.5, h_top); var t_r1 := _ov_pt(cur, off + top_w * 0.5, h_top)
	# top
	mb.add_quad(t_l0, t_r0, t_r1, t_l1, n_prev)
	# upper sloped faces (inner & outer)
	mb.add_quad(m_l0, m_l1, t_l1, t_l0, (-lat_prev + n_prev * 0.45).normalized())
	mb.add_quad(m_r0, t_r0, t_r1, m_r1, (lat_prev + n_prev * 0.45).normalized())
	# lower vertical faces
	mb.add_quad(b_l0, b_l1, m_l1, m_l0, -lat_prev)
	mb.add_quad(b_r0, m_r0, m_r1, b_r1, lat_prev)
	# end caps
	mb.add_quad(b_l0, b_r0, t_r0, t_l0, -prev[1])


func _pillar_valid(x: float) -> bool:
	# v0.8.0: a ramp pier needs at least a 1.2 m column under its cap beam (skip the low ramp-landing stubs)
	var deck_y: float = _ov_h(x) + ROAD_Y
	if deck_y - OV_THICK * 0.95 - 0.9 < 1.27 + 1.2:
		return false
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
	# the pier cap beam is 10.4 m wide (lateral ±5.2): its ends must stay inside the median too
	if absf(center.y + lat2.y * 5.2) > MEDIAN_HALF - 0.4 or absf(center.y - lat2.y * 5.2) > MEDIAN_HALF - 0.4:
		return false
	var probes := [
		center,
		center + lat2 * 0.8, center - lat2 * 0.8,
		center + lat2 * 5.2, center - lat2 * 5.2,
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
	# legacy wrapper kept for callers/tests: build one pier into temporary SurfaceTools and commit
	var a := SurfaceTool.new(); a.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b := SurfaceTool.new(); b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := SurfaceTool.new(); c.begin(Mesh.PRIMITIVE_TRIANGLES)
	var d := SurfaceTool.new(); d.begin(Mesh.PRIMITIVE_TRIANGLES)
	var e := SurfaceTool.new(); e.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_pillar_merged(x, a, b, c, d, e)
	_commit_st(a, mat_rail, "Pillar")
	_commit_st(b, mat_dark_metal, "PillarPad")


func _add_pillar_merged(x: float, st_pier: SurfaceTool, st_dark: SurfaceTool, st_band_y: SurfaceTool, st_band_k: SurfaceTool, st_down: SurfaceTool = null) -> void:
	# v0.7.0 T-pier: footing (1.0 m) -> tapered chamfered column -> cap beam (10.4 x 0.9 x 1.55) -> 4 bearing pads,
	# plus a yellow/black hazard band on the column base. Collision box unchanged; pillar_positions recorded.
	var fr := _ov_frame(x)
	var c: Vector3 = fr[0]
	var lat: Vector3 = fr[2]
	var bottom_y: float = c.y - OV_THICK * 0.95
	var cap_h := 0.9
	var col_h: float = bottom_y - cap_h
	# v0.8.0 fix (real-device 6068): the descending ramp ends (x > ~300) had deck heights so low that the
	# column height inverted -> the yellow/black hazard band interpolation exploded to a 30-60 m wide
	# striped sheet covering the road! Skip any pier whose column would be shorter than 1.2 m.
	if col_h < 1.27 + 1.2:
		return
	var yaw := atan2(-lat.z, lat.x)
	var basis := Basis(Vector3.UP, yaw)
	var base_y: float = 0.03
	var foot_h := 1.0
	var foot_w := 2.9
	# 1) footing block (sits on the median / ground)
	_ov_box_basis(st_pier, Vector3(c.x, base_y + foot_h * 0.5, c.z), Vector3(foot_w, foot_h, foot_w), basis)
	# chamfer collar on top of the footing
	_ov_box_basis(st_pier, Vector3(c.x, base_y + foot_h + 0.12, c.z), Vector3(2.2, 0.24, 2.2), basis)
	# 2) tapered column: 1.85 m square at the collar -> 1.30 m square under the cap
	var col_y0: float = base_y + foot_h + 0.24
	var col_y1: float = col_h
	var hb := 0.92
	var ht := 0.65
	_ov_taper_column(st_pier, Vector3(c.x, col_y0, c.z), Vector3(c.x, col_y1, c.z), basis, hb, ht)
	# 3) cap beam (crosshead) + chamfer strip under it
	_ov_box_basis(st_pier, Vector3(c.x, bottom_y - cap_h * 0.5, c.z), Vector3(10.4, cap_h, 1.55), basis)
	_ov_box_basis(st_pier, Vector3(c.x, bottom_y - cap_h - 0.10, c.z), Vector3(8.6, 0.22, 1.15), basis)
	# 4) bearing pads (4 rubber pads between the cap beam and the box girders)
	for poff in [-3.1, -1.05, 1.05, 3.1]:
		var pad_pos: Vector3 = Vector3(c.x, bottom_y + 0.07, c.z) + lat * poff
		_ov_box_basis(st_dark, pad_pos, Vector3(0.62, 0.14, 0.55), basis)
	# 5) yellow / black hazard band around the column base (y 0.65..1.55 above the collar)
	var band_y0: float = col_y0 + 0.35
	var band_y1: float = col_y0 + 1.25
	var n_stripes := 6
	for i in n_stripes:
		var t0: float = float(i) / float(n_stripes)
		var t1: float = float(i + 1) / float(n_stripes)
		var y0: float = lerpf(band_y0, band_y1, t0)
		var y1: float = lerpf(band_y0, band_y1, t1)
		var bt0: float = clampf((y0 - col_y0) / maxf(col_y1 - col_y0, 0.01), 0.0, 1.0)
		var bt1: float = clampf((y1 - col_y0) / maxf(col_y1 - col_y0, 0.01), 0.0, 1.0)
		var h0: float = lerpf(hb, ht, bt0) + 0.035
		var h1: float = lerpf(hb, ht, bt1) + 0.035
		var st_b: SurfaceTool = st_band_y if i % 2 == 0 else st_band_k
		_ov_band_ring(st_b, Vector3(c.x, 0.0, c.z), basis, y0, y1, h0, h1)
	# 6) under-bridge downlight strip (emissive at night) on the cap soffit
	if st_down != null:
		_ov_box_basis(st_down, Vector3(c.x, col_h - 0.03, c.z), Vector3(0.30, 0.06, 2.2), basis)
	# collider (unchanged from v0.6)
	_add_box_collider(Vector3(c.x, (col_h + cap_h) * 0.5, c.z), Vector3(1.6, col_h + cap_h, 1.6), yaw)
	pillar_positions.append(Vector3(c.x, 0.0, c.z))


func _ov_taper_column(st: SurfaceTool, p0: Vector3, p1: Vector3, basis: Basis, hb: float, ht: float) -> void:
	# 4-sided tapered frustum (square bottom hb -> square top ht)
	var corners := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
	for i in 4:
		var c0: Vector3 = corners[i]
		var c1: Vector3 = corners[(i + 1) % 4]
		var b0: Vector3 = p0 + basis * Vector3(c0.x * hb, 0.0, c0.z * hb)
		var b1: Vector3 = p0 + basis * Vector3(c1.x * hb, 0.0, c1.z * hb)
		var t1: Vector3 = p1 + basis * Vector3(c1.x * ht, 0.0, c1.z * ht)
		var t0: Vector3 = p1 + basis * Vector3(c0.x * ht, 0.0, c0.z * ht)
		var mid: Vector3 = (c0 + c1) * 0.5
		var n: Vector3 = (basis * Vector3(mid.x, 0.42, mid.z)).normalized()
		_st_quad(st, b0, b1, t1, t0, n)
	# top cap
	_st_quad(st, p1 + basis * Vector3(-ht, 0, -ht), p1 + basis * Vector3(ht, 0, -ht), p1 + basis * Vector3(ht, 0, ht), p1 + basis * Vector3(-ht, 0, ht), Vector3.UP)


func _ov_band_ring(st: SurfaceTool, c: Vector3, basis: Basis, y0: float, y1: float, h0: float, h1: float) -> void:
	var corners := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
	for i in 4:
		var c0: Vector3 = corners[i]
		var c1: Vector3 = corners[(i + 1) % 4]
		var b0: Vector3 = c + basis * Vector3(c0.x * h0, y0, c0.z * h0)
		var b1: Vector3 = c + basis * Vector3(c1.x * h0, y0, c1.z * h0)
		var t1: Vector3 = c + basis * Vector3(c1.x * h1, y1, c1.z * h1)
		var t0: Vector3 = c + basis * Vector3(c0.x * h1, y1, c0.z * h1)
		var mid: Vector3 = (c0 + c1) * 0.5
		var n: Vector3 = (basis * Vector3(mid.x, 0.0, mid.z)).normalized()
		_st_quad(st, b0, b1, t1, t0, n)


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
		_place_model(lamp_path, lx, -17.3, 180.0, 6.4, {"parent": furniture_root, "footprint": false, "tint": LAMP_POLE_DARK})
		_add_lamp_anchor(lx, -17.3, 180.0, SIDEWALK_Y, 6.4)
	var lamp_xs_s := [-122.5, -87.5, -52.5, -17.5, 17.5, 52.5, 87.5, 122.5]
	for lx in lamp_xs_s:
		_place_model(lamp_path, lx, 17.3, 0.0, 6.4, {"parent": furniture_root, "footprint": false, "tint": LAMP_POLE_DARK})
		_add_lamp_anchor(lx, 17.3, 0.0, SIDEWALK_Y, 6.4)
	# Secondary street lamps (visual only)
	for sx in [-120.0, -60.0, 0.0, 60.0, 120.0]:
		for sz in [-SIDE_Z - 8.5, SIDE_Z + 8.5]:
			var syaw: float = 180.0 if sz < 0.0 else 0.0
			_place_model(lamp_path, sx, sz, syaw, 6.0, {"parent": furniture_root, "footprint": false, "tint": LAMP_POLE_DARK})
			_add_lamp_anchor(sx, sz, syaw, SIDEWALK_Y, 6.0)

	# v0.3.1: night point lights are now a repositionable 12-light pool built in _build_night_lighting()
	# (previous build had 6 static OmniLights under avenue lamps only).

	# v0.6.0: the old thin grey stick signals (Kenney traffic_light.glb) are gone — every downtown junction now
	# has Korean integrated cantilever signal + street-lamp poles built by main._setup_traffic_signals().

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
	tree_blob_radii.append(clampf(target_h * 0.34, 1.5, 4.0))
	tree_count += 1
	if kind == "palm":
		palm_count += 1
		# v0.6.0 — the Grab3D date-palm mesh carries a 1.4 m pale sand mound at its base that read as a
		# "white disc" (real-device 6036/6039). Cover it with a dark soil tree-pit + concrete ring.
		var pit := MeshInstance3D.new()
		var pcm := CylinderMesh.new()
		pcm.top_radius = 1.52
		pcm.bottom_radius = 1.52
		pcm.height = 0.075
		pcm.radial_segments = 18
		pit.mesh = pcm
		pit.material_override = mat_soil
		pit.position = Vector3(x, ground_y + 0.04, z)
		pit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geo_root.add_child(pit)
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
	prop_blob_spots.append({"x": x, "y": ground_y + 0.03, "z": z, "r": clampf(h * 0.82, 0.55, 2.6)})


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
	_prop("trashcan_blue.glb", -31.5, -17.9, 0.0, 1.05)
	_prop("trashcan_blue.glb", 31.5, 17.9, 0.0, 1.05)
	_prop("trashcan_blue.glb", 64.0, -17.4, 30.0, 1.05)
	_prop("dumpster.glb", -62.0, -17.5, 90.0, 1.25)
	_prop("dumpster.glb", 62.0, 17.5, 270.0, 1.25)
	_register_prop("dumpster", Vector3(-62.0, SIDEWALK_Y, -17.5), 1.05, 0.75)
	_register_prop("dumpster", Vector3(62.0, SIDEWALK_Y, 17.5), 1.05, 0.75)
	_register_prop("bin", Vector3(-31.5, SIDEWALK_Y, -17.9), 0.30, 0.30)
	_register_prop("bin", Vector3(31.5, SIDEWALK_Y, 17.9), 0.30, 0.30)
	_register_prop("bin", Vector3(64.0, SIDEWALK_Y, -17.4), 0.30, 0.30)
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
	# v1.0.1 — replaced by ONE water.gdshader surface (animated swell + ripple normal + sun specular +
	# shallow/deep turquoise-navy gradient + shore foam).
	_build_ocean_water()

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


func _build_ocean_water() -> void:
	# v1.0.1 — one subdivided PlaneMesh over the whole ocean rect with water.gdshader (Mobile Vulkan safe:
	# arithmetic only, 40x14 subdivision = 1,120 tris). Falls back to the old flat strip if the shader is absent.
	ocean_mat = null
	water_shader_ok = false
	var wp := "res://scripts/water.gdshader"
	if not ResourceLoader.exists(wp):
		_water_plane(-950.0, SHORE_Z, 950.0, SHORE_Z + 640.0, mat_ocean)
		return
	var ws: Shader = load(wp) as Shader
	if ws == null:
		_water_plane(-950.0, SHORE_Z, 950.0, SHORE_Z + 640.0, mat_ocean)
		return
	water_shader_ok = true
	var pm := PlaneMesh.new()
	pm.size = Vector2(1900.0, 640.0)
	pm.subdivide_width = 40
	pm.subdivide_depth = 14
	var mi := MeshInstance3D.new()
	mi.name = "OceanWater"
	mi.mesh = pm
	ocean_mat = ShaderMaterial.new()
	ocean_mat.shader = ws
	ocean_mat.set_shader_parameter("shore_z", SHORE_Z)
	ocean_mat.set_shader_parameter("deep_span", 520.0)
	ocean_mat.set_shader_parameter("foam_width", 7.0)
	ocean_mat.set_shader_parameter("wave_height", 0.10)
	mi.material_override = ocean_mat
	mi.position = Vector3(0.0, 0.04, SHORE_Z + 320.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geo_root.add_child(mi)
	water_nodes.append(mi)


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


var _outer_groups: Dictionary = {}


func _outer_pick(kind: String, rng: RandomNumberGenerator) -> String:
	var r := rng.randf()
	if kind == "midtown":
		if r < 0.10: return "tevy_office_tower_l2.glb"
		if r < 0.28: return "tevy_apartment_block_l2.glb"
		if r < 0.44: return "tevy_corner_shop_block_l2.glb"
		if r < 0.60: return "tevy_korean_apartment_tower_l2.glb"
		if r < 0.74: return "tevy_mixed_tenant_block_l2.glb"
		if r < 0.86: return "tevy_pencil_building_l2.glb"
		if r < 0.94: return "tevy_harbour_office.glb"
		return "tevy_supermarket_shell_l2.glb"
	if kind == "residential":
		if r < 0.34: return "tevy_korean_apartment_tower_l2.glb"
		if r < 0.58: return "tevy_korean_villa_block_l2.glb"
		if r < 0.74: return "tevy_apartment_block_l2.glb"
		if r < 0.86: return "tevy_mixed_tenant_block_l2.glb"
		if r < 0.94: return "tevy_school_building_l2.glb"
		return "tevy_village_shop_l2.glb"
	if kind == "waterfront":
		if r < 0.20: return "tevy_harbour_office.glb"
		if r < 0.42: return "tevy_corner_shop_block_l2.glb"
		if r < 0.60: return "tevy_mixed_tenant_block_l2.glb"
		if r < 0.74: return "tevy_korean_villa_block_l2.glb"
		if r < 0.86: return "tevy_supermarket_shell_l2.glb"
		return "tevy_pencil_building_l2.glb"
	# hills
	if r < 0.46: return "tevy_korean_villa_block_l2.glb"
	if r < 0.68: return "tevy_apartment_block_l2.glb"
	if r < 0.86: return "tevy_mixed_tenant_block_l2.glb"
	return "tevy_school_building_l2.glb"


func _build_expansion_buildings() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026122813
	_outer_groups.clear()
	for parcel in OUTER_PARCELS:
		if String(parcel["kind"]) == "apartment":
			continue
		_fill_outer_parcel(parcel, rng)
	_build_apartment_complex()
	_make_outer_multimeshes()


func _fill_outer_parcel(parcel: Dictionary, rng: RandomNumberGenerator) -> void:
	var rect: Rect2 = parcel["rect"]
	var kind: String = parcel["kind"]
	var usable := rect.grow(-3.5)
	var area: float = usable.size.x * usable.size.y
	# v0.5.0: outer districts are built from real CC0 tevy.dev LOD2 architecture (MultiMesh batches, real
	# metric footprints scaled 0.9–1.12×, self-emissive night windows). No boxy filler models remain.
	var spacing := 640.0
	if kind == "hills":
		spacing = 700.0
	elif kind == "waterfront":
		spacing = 640.0
	elif kind == "residential":
		spacing = 620.0
	var target: int = maxi(1, int(area / spacing))
	var placed := 0
	for attempt in target * 120:
		if placed >= target:
			break
		var file: String = _outer_pick(kind, rng)
		var sz := _model_size(file)
		var hscale: float = rng.randf_range(0.90, 1.12)
		var kh: float = sz.y * hscale
		var s: float = hscale
		var ww: float = sz.x * s
		var dd: float = sz.z * s
		if ww > usable.size.x - 1.0 or dd > usable.size.y - 1.0:
			continue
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
		building_rects.append(raw_r.grow(0.4))
		outer_building_rects.append(raw_r.grow(0.4))
		_add_box_collider(Vector3(cx, SIDEWALK_Y + kh * 0.5, cz), Vector3(ww, kh, dd), deg_to_rad(yaw_deg))
		if not _outer_groups.has(file):
			_outer_groups[file] = []
		_outer_groups[file].append({"x": cx, "z": cz, "yaw": deg_to_rad(yaw_deg), "s": s, "h": kh})
		occluder_boxes.append({"cx": cx, "cz": cz, "yaw": deg_to_rad(yaw_deg), "w": ww, "d": dd, "h": kh, "gy": SIDEWALK_Y, "kind": "outer"})
		outer_building_count += 1
		building_count += 1
		placed += 1


func _make_outer_multimeshes() -> void:
	for file in _outer_groups.keys():
		_build_model_multimesh(String(file), _outer_groups[file], "Outer_", SIDEWALK_Y, 280.0, true)


# ---------------------------------------------------------------------------
# v0.5.0 — Korean apartment complex (korean-apartment-tower district)
#   Closed/semi-closed block inside parcel x 307..420, z -293..-81 with a wide central green space:
#   - 4 × 20-storey korean-apartment-tower (101–104동), two rows facing the central park
#   - central park (lawn, walks, pond + rim, pergola, benches, plane trees, hedges, planters)
#   - children's playground (rubber safety tiles, slide tower, swing, seesaw, leg swing)
#   - community center (low modern tevy village-shop building ×1.25) + front plaza
#   - low perimeter walls with two openings: 정문 on the z=-75 side street (south) and
#     후문 on the z=-300 outer road (north), each with an arch + HELLO 아파트 sign
#   - gate-side shops: 정문 = 편의점 · 카페 · 상가 (+ guard house), 후문 = 레스토랑 · 마트
# ---------------------------------------------------------------------------

func _apt_wall(x0: float, z0: float, x1: float, z1: float, h: float = 1.0) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var w: float = maxf(absf(x1 - x0), 0.30)
	var d: float = maxf(absf(z1 - z0), 0.30)
	_vbox(Vector3(cx, SIDEWALK_Y + h * 0.5, cz), Vector3(w, h, d), mat_ledge, geo_root)
	_add_box_collider(Vector3(cx, SIDEWALK_Y + h * 0.5, cz), Vector3(w, h, d))
	prop_count += 1


func _apt_static(file: String, x: float, z: float, yaw_deg: float, ground_y: float) -> void:
	var h: float = _model_size(file).y
	_place_model(MDL + "buildings/" + file, x, z, yaw_deg, maxf(h, 0.01), {"parent": props_root, "footprint": false, "ground_y": ground_y})


func _build_apt_gate(south: bool) -> Dictionary:
	var gx: float = APT_GATE_S_X if south else APT_GATE_N_X
	var gz: float = APT_GATE_S_Z if south else APT_GATE_N_Z
	var gy := SIDEWALK_Y
	for sx in [-5.4, 5.4]:
		var px: float = gx + sx
		_vbox(Vector3(px, gy + 2.2, gz), Vector3(1.8, 4.4, 1.8), mat_concrete, geo_root)
		_vbox(Vector3(px, gy + 4.55, gz), Vector3(2.1, 0.3, 2.1), mat_ledge, geo_root)
		_add_box_collider(Vector3(px, gy + 2.2, gz), Vector3(1.8, 4.4, 1.8))
		prop_count += 1
	_vbox(Vector3(gx, gy + 5.05, gz), Vector3(14.0, 1.3, 0.7), mat_dark_metal, geo_root)
	prop_count += 1
	var sgn: float = 1.0 if south else -1.0
	var face_yaw: float = 0.0 if south else 180.0
	_add_sign("apt_gate", Vector3(gx, gy + 5.05, gz + sgn * 0.375), face_yaw, Vector2(8.8, 1.22))
	_add_sign("apt_gate", Vector3(gx, gy + 5.05, gz - sgn * 0.375), face_yaw + 180.0, Vector2(8.8, 1.22))
	return {"x": gx, "z": gz, "face_yaw": face_yaw}


func _build_guard_house() -> void:
	var gy := SIDEWALK_Y
	var c := Vector3(370.1, gy, -89.6)
	_vbox(c + Vector3(0.0, 1.35, 0.0), Vector3(3.2, 2.7, 2.8), mat_white, geo_root)
	_vbox(c + Vector3(0.0, 2.82, 0.0), Vector3(3.7, 0.24, 3.3), mat_dark_metal, geo_root)
	_vbox(c + Vector3(-0.55, 1.65, 1.42), Vector3(1.7, 0.95, 0.06), _apt_lamp_glass, geo_root)
	_vbox(c + Vector3(0.95, 1.15, 1.42), Vector3(0.86, 2.0, 0.06), mat_dark_metal, geo_root)
	_add_box_collider(c + Vector3(0.0, 1.35, 0.0), Vector3(3.2, 2.7, 2.8))
	prop_count += 1


func _build_apartment_complex() -> void:
	if mat_hedge == null:
		mat_hedge = mat_hedge_leaf
	_apt_lamp_glass = StandardMaterial3D.new()
	_apt_lamp_glass.albedo_color = Color(0.58, 0.70, 0.78)
	_apt_lamp_glass.roughness = 0.18
	_apt_lamp_glass.metallic = 0.25
	var gy := SIDEWALK_Y

	# --- visual surfaces: central park lawn, walks, circular plaza, through-drive, south garden ---
	_slab(313.5, -243.0, 354.5, -131.0, gy + 0.05, 0.06, mat_grass, geo_root)
	_slab(331.5, -243.0, 336.5, -131.0, gy + 0.065, 0.06, mat_pavers, geo_root)
	_slab(313.5, -182.0, 354.5, -177.0, gy + 0.065, 0.06, mat_pavers, geo_root)
	_slab(APT_DRIVE_X0, -289.5, APT_DRIVE_X1, -84.0, gy + 0.045, 0.06, mat_asphalt, geo_root)
	_slab(368.0, -150.0, 413.5, -131.5, gy + 0.045, 0.06, mat_pavers, geo_root)
	_slab(369.0, -170.0, 384.5, -131.5, gy + 0.05, 0.06, mat_pavers, geo_root)
	var cplaza := MeshInstance3D.new()
	var cpm := CylinderMesh.new()
	cpm.top_radius = 5.2
	cpm.bottom_radius = 5.2
	cpm.height = 0.07
	cpm.radial_segments = 28
	cplaza.mesh = cpm
	cplaza.material_override = mat_pavers
	cplaza.position = Vector3(334.0, gy + 0.075, -179.5)
	geo_root.add_child(cplaza)

	# --- small pond (연못) with concrete rim + centre jet ---
	var pond := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 4.5
	pm.bottom_radius = 4.5
	pm.height = 0.05
	pm.radial_segments = 28
	pond.mesh = pm
	var pond_mat := StandardMaterial3D.new()
	pond_mat.albedo_color = Color(0.24, 0.50, 0.60, 0.94)
	pond_mat.roughness = 0.06
	pond_mat.metallic = 0.30
	pond.material_override = pond_mat
	pond.position = Vector3(324.0, gy + 0.10, -205.0)
	geo_root.add_child(pond)
	var rim := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 4.55
	rm.outer_radius = 5.05
	rm.rings = 28
	rm.ring_segments = 8
	rim.mesh = rm
	rim.material_override = mat_concrete
	rim.position = Vector3(324.0, gy + 0.13, -205.0)
	geo_root.add_child(rim)
	_vbox(Vector3(324.0, gy + 0.55, -205.0), Vector3(0.5, 1.0, 0.5), mat_concrete, geo_root)

	# --- pergola (정자) at the park north-east corner ---
	var pg := Vector3(345.0, gy + 0.05, -224.0)
	for sx in [-2.9, 2.9]:
		for sz in [-1.9, 1.9]:
			_vbox(pg + Vector3(sx, 1.35, sz), Vector3(0.24, 2.7, 0.24), mat_wood, geo_root)
	for i in 7:
		_vbox(pg + Vector3(0.0, 2.78, -1.95 + float(i) * 0.65), Vector3(6.6, 0.10, 0.28), mat_wood, geo_root)
	for sx in [-3.1, 3.1]:
		_vbox(pg + Vector3(sx, 2.62, 0.0), Vector3(0.22, 0.18, 4.4), mat_wood, geo_root)

	# --- trees (tevy plane LOD2 + GPU wind shader) ---
	var tree_spots := [Vector2(318.0, -233.0), Vector2(327.0, -228.0), Vector2(344.0, -236.0), Vector2(349.0, -214.0), Vector2(343.0, -196.0), Vector2(318.0, -188.0), Vector2(348.0, -172.0), Vector2(320.0, -152.0), Vector2(327.0, -140.0), Vector2(374.0, -234.0), Vector2(404.0, -216.0), Vector2(406.0, -142.0)]
	var ti := 0
	for tp in tree_spots:
		var tv: Vector2 = tp
		_place_tree("tevy_plane_tree_lod2.glb", "plane", tv.x, tv.y, float((ti * 83 + 17) % 360), 9.6 + float(ti % 3) * 0.5, gy + 0.06)
		ti += 1

	# --- hedges (tevy clipped hedge, real 2 m modules) around park + playground ---
	var hedge_spots: Array = []
	var hz := -239.0
	while hz <= -135.0:
		hedge_spots.append(Vector2(314.3, hz))
		hedge_spots.append(Vector2(353.7, hz))
		hz += 2.5
	for hx in range(378, 412, 3):
		hedge_spots.append(Vector2(float(hx), -237.5))
	# v0.7.0: 96 clipped-hedge modules merged into ONE MultiMesh batch (96 MeshInstances -> 1, 1 draw call)
	var hedge_mm_spots: Array = []
	for hs in hedge_spots:
		var hv: Vector2 = hs
		hedge_mm_spots.append({"x": hv.x, "z": hv.y, "yaw_deg": 0.0, "y": gy + 0.06})
	_build_simple_multimesh(MDL + "buildings/tevy_clipped_hedge.glb", hedge_mm_spots, maxf(_model_size("tevy_clipped_hedge.glb").y, 0.01), gy + 0.06, props_root, false, 120.0)
	# trimmed hedge strips along the inside of the west / east perimeter walls
	_vbox(Vector3(311.9, gy + 0.5, -187.0), Vector3(0.9, 1.0, 198.0), mat_hedge, geo_root)
	_vbox(Vector3(415.1, gy + 0.5, -187.0), Vector3(0.9, 1.0, 198.0), mat_hedge, geo_root)

	# --- planters ---
	var planter_spots := [Vector2(352.5, -88.5), Vector2(371.5, -93.5), Vector2(338.0, -122.0), Vector2(386.0, -122.0), Vector2(313.8, -130.0), Vector2(353.8, -130.0), Vector2(387.5, -172.0), Vector2(412.0, -168.0)]
	for ps in planter_spots:
		var pv: Vector2 = ps
		_apt_static("tevy_concrete_planter.glb", pv.x, pv.y, 0.0, gy + 0.04)

	# --- playground (east of the drive): rubber safety tiles + slide / swing / seesaw / leg swing ---
	for rx in [384.9, 393.1]:
		for rz in [-217.1, -210.9]:
			_apt_static("tevy_playground_rubber_floor.glb", rx, rz, 0.0, gy + 0.02)
	_apt_static("tevy_playground_slide_tower.glb", 385.0, -214.5, 0.0, gy + 0.03)
	_apt_static("tevy_playground_swing.glb", 392.8, -211.8, 0.0, gy + 0.03)
	_apt_static("tevy_playground_seesaw.glb", 393.6, -218.0, 15.0, gy + 0.03)
	_apt_static("tevy_playground_leg_swing.glb", 381.6, -209.5, 0.0, gy + 0.03)
	_apt_static("tevy_park_bench.glb", 377.0, -223.5, 0.0, gy + 0.03)
	_apt_static("tevy_park_bench.glb", 401.5, -204.5, 180.0, gy + 0.03)

	# --- park benches ---
	var bench_spots := [[329.6, -205.0, 270.0], [318.2, -205.0, 90.0], [334.0, -195.5, 0.0], [334.0, -162.0, 0.0], [321.0, -141.0, 45.0], [347.0, -162.0, 180.0], [345.0, -222.4, 180.0]]
	for bs in bench_spots:
		_apt_static("tevy_park_bench.glb", float(bs[0]), float(bs[1]), float(bs[2]), gy + 0.06)

	# --- warm garden lamps (anchored for the pooled night lights) ---
	var lamp_spots := [[316.0, -128.0, 180.0], [352.0, -128.0, 0.0], [356.0, -90.0, 180.0], [368.0, -90.0, 180.0], [356.0, -286.0, 0.0], [368.0, -286.0, 0.0], [316.0, -182.0, 180.0], [352.0, -182.0, 0.0], [372.0, -178.0, 270.0], [410.0, -178.0, 90.0]]
	for ls in lamp_spots:
		var lyaw: float = float(ls[2])
		_place_model(MDL + "props/street_light_curved.glb", float(ls[0]), float(ls[1]), lyaw, 6.4, {"parent": furniture_root, "footprint": false, "tint": LAMP_POLE_DARK})
		_add_lamp_anchor(float(ls[0]), float(ls[1]), lyaw, gy, 6.4)

	# --- perimeter low walls (gaps at the two gates + shop frontages) ---
	_apt_wall(310.3, -288.0, 310.3, -86.0)
	_apt_wall(416.7, -288.0, 416.7, -86.0)
	for seg in [[310.3, -84.3, 323.5, -84.3], [351.2, -84.3, 355.7, -84.3], [368.3, -84.3, 373.7, -84.3], [385.3, -84.3, 416.7, -84.3]]:
		_apt_wall(float(seg[0]), float(seg[1]), float(seg[2]), float(seg[3]))
	for seg in [[310.3, -289.7, 321.0, -289.7], [338.9, -289.7, 355.7, -289.7], [368.3, -289.7, 386.8, -289.7], [409.4, -289.7, 416.7, -289.7]]:
		_apt_wall(float(seg[0]), float(seg[1]), float(seg[2]), float(seg[3]))

	# --- south gate (정문, z = -75 side street) + guard house; north gate (후문, z = -300 road) ---
	var gs := _build_apt_gate(true)
	var gn := _build_apt_gate(false)
	_build_guard_house()
	_vbox(Vector3(362.0, gy + 0.075, -85.0), Vector3(9.0, 0.02, 0.35), mat_yellow, geo_root)
	var dtz := -92.0
	while dtz > -286.0:
		_vbox(Vector3(362.0, gy + 0.08, dtz), Vector3(0.16, 0.015, 2.4), mat_white, geo_root)
		dtz -= 6.0

	# --- towers (tevy LOD1 20-storey) + community center (village shop ×1.25) + gate shops (mint PBR) ---
	var towers: Array = []
	for e in APT_TOWERS:
		var td := _place_real("tevy_korean_apartment_tower.glb", float(e[1]), float(e[2]), float(e[3]))
		_reg_landmark(String(e[0]), td, "tevy_korean_apartment_tower.glb", {"dong": String(e[4])})
		towers.append(String(e[0]))
	var cd := _place_real("tevy_village_shop.glb", 393.0, -160.0, 270.0, {"scale": 1.25})
	_reg_landmark("community", cd, "tevy_village_shop.glb")
	var shops: Array = []
	for e in APT_SHOPS:
		_place_mint_landmark(String(e[0]), String(e[1]), float(e[2]), float(e[3]), float(e[4]), float(e[5]), Color(1.0, 0.99, 0.97))
		shops.append(String(e[0]))
	apartment_info = {
		"rect": APT_RECT,
		"towers": towers,
		"community": "community",
		"shops": shops,
		"gate_south": Vector3(APT_GATE_S_X, gy, APT_GATE_S_Z),
		"gate_north": Vector3(APT_GATE_N_X, gy, APT_GATE_N_Z),
		"guard_house": Vector3(370.1, gy, -89.6),
		"playground": {"center": Vector2(389.0, -214.0), "tiles": 4, "slide": Vector2(385.0, -214.5), "swing": Vector2(392.8, -211.8), "seesaw": Vector2(393.6, -218.0), "leg_swing": Vector2(381.6, -209.5)},
		"park": {"pond": Vector2(324.0, -205.0), "pergola": Vector2(345.0, -224.0), "benches": bench_spots.size() + 2, "trees": tree_spots.size(), "hedges": hedge_spots.size(), "planters": planter_spots.size(), "lamps": lamp_spots.size()},
		"gates": [gs, gn],
		"drive_x": [APT_DRIVE_X0, APT_DRIVE_X1],
	}


# ---------------------------------------------------------------------------
# v0.5.0 — Korean sign panels on every landmark (thin framed panels with a soft night backlight)
# ---------------------------------------------------------------------------

func _build_signs() -> void:
	# civic / public / commercial landmarks
	if landmark_info.has("police"):
		_sign_on_front("police", landmark_info["police"], 6.4, Vector2(7.6, 1.5), 0.20)
	if landmark_info.has("fire"):
		_sign_on_front("fire", landmark_info["fire"], 7.2, Vector2(9.6, 1.92), 0.18)
	if landmark_info.has("hospital"):
		_sign_on_front("hospital", landmark_info["hospital"], 7.7, Vector2(12.0, 2.4), 0.22)
		_sign_on_front("emergency", landmark_info["hospital"], 4.9, Vector2(5.2, 1.24), 0.28)
	if landmark_info.has("townhall"):
		_sign_on_front("cityhall", landmark_info["townhall"], 16.2, Vector2(12.4, 2.38), 0.22)
	# v0.7.0: legacy v0.5 small "HELLO MALL SHOPPING MALL" sign removed — it overlapped the big
	# HELLO MALL logo of _build_hello_mall (real-device 6061). _build_hello_mall owns all mall signage.
	if landmark_info.has("museum"):
		_sign_on_front("museum", landmark_info["museum"], 11.2, Vector2(9.4, 1.88), 0.16)
	if landmark_info.has("library"):
		_sign_on_front("library", landmark_info["library"], 9.4, Vector2(8.6, 1.72), 0.16)
	if landmark_info.has("hotel"):
		_sign_on_front("hotel", landmark_info["hotel"], 25.8, Vector2(6.8, 1.36), 0.16)
	if landmark_info.has("school"):
		_sign_on_front("school", landmark_info["school"], 10.6, Vector2(8.4, 1.68), 0.16)
	if landmark_info.has("cinema"):
		_sign_on_front("cinema", landmark_info["cinema"], 19.4, Vector2(8.8, 1.76), 0.16)
	# downtown shop signs
	if landmark_info.has("cafe_core"):
		_sign_on_front("cafe", landmark_info["cafe_core"], 7.4, Vector2(4.8, 1.15), 0.14)
	if landmark_info.has("super_core_e"):
		_sign_on_front("mart", landmark_info["super_core_e"], 6.5, Vector2(8.6, 1.38), 0.14)
	if landmark_info.has("restaurant_e"):
		_sign_on_front("restaurant", landmark_info["restaurant_e"], 7.3, Vector2(8.0, 1.42), 0.14)
	for sk in ["corner_core_w", "c0r2_corner", "c4r2_corner", "village_core"]:
		if landmark_info.has(sk):
			_sign_on_front("shop", landmark_info[sk], 4.6, Vector2(5.4, 1.2), 0.14)
	for sk in ["mall_front1", "mall_front2", "storefront_cw1", "storefront_cw2", "storefront_ce1", "storefront_ce2"]:
		if landmark_info.has(sk):
			_sign_on_front("shop", landmark_info[sk], 4.3, Vector2(4.4, 0.98), 0.14)

	# apartment complex: dong numbers on the towers, community center, gate shops
	for e in APT_TOWERS:
		var tk := String(e[0])
		if landmark_info.has(tk):
			_sign_on_front(String(e[4]), landmark_info[tk], 56.6, Vector2(6.4, 1.52), 0.18)
	if landmark_info.has("community"):
		_sign_on_front("community", landmark_info["community"], 4.7, Vector2(9.4, 1.74), 0.16)
	for e in APT_SHOPS:
		var sk2 := String(e[0])
		if landmark_info.has(sk2):
			_sign_on_front(String(e[6]), landmark_info[sk2], float(e[9]), Vector2(float(e[7]), float(e[8])), 0.16)


func _build_landmark_markers() -> void:
	landmark_markers = [
		{"key": "police", "label": "경찰서", "letter": "P", "pos": Vector2(0.0, 52.0), "color": Color(0.36, 0.64, 1.0)},
		{"key": "fire", "label": "소방서", "letter": "F", "pos": Vector2(70.0, 104.0), "color": Color(0.86, 0.28, 0.22)},
		{"key": "hospital", "label": "병원", "letter": "H", "pos": Vector2(0.0, 100.0), "color": Color(0.22, 0.72, 0.44)},
		{"key": "city", "label": "시청", "letter": "C", "pos": Vector2(0.0, -113.0), "color": Color(0.88, 0.72, 0.36)},
		{"key": "mall", "label": "쇼핑몰", "letter": "S", "pos": Vector2(-70.0, -44.0), "color": Color(0.95, 0.60, 0.26)},
		{"key": "museum", "label": "박물관", "letter": "M", "pos": Vector2(70.0, -108.0), "color": Color(0.72, 0.58, 0.86)},
		{"key": "library", "label": "도서관", "letter": "L", "pos": Vector2(-70.0, -108.0), "color": Color(0.36, 0.74, 0.84)},
		{"key": "apartment", "label": "아파트 단지", "letter": "A", "pos": Vector2(362.0, -75.0), "color": Color(0.52, 0.82, 0.48)},
	]
	district_rects["apartment"] = APT_RECT


# ---------------------------------------------------------------------------
# v0.3 repeated props via MultiMesh (street lamps, palms, benches, tree groves)
# ---------------------------------------------------------------------------

func _build_simple_multimesh(file: String, spots: Array, target_h: float, ground_y: float, parent: Node3D, cast_shadow: bool = false, vis_end: float = 0.0, tint_mul: Color = Color(1, 1, 1)) -> int:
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
	var darken: bool = tint_mul.r < 0.999 or tint_mul.g < 0.999 or tint_mul.b < 0.999
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		var local_xf := _mm_rel_xf(mi, inst)
		var use_mesh: Mesh = mi.mesh
		if darken:
			use_mesh = mi.mesh.duplicate()
			for s_i in use_mesh.get_surface_count():
				var srcm: Material = use_mesh.surface_get_material(s_i)
				if srcm is StandardMaterial3D:
					var dm: StandardMaterial3D = (srcm as StandardMaterial3D).duplicate()
					var cc: Color = dm.albedo_color
					dm.albedo_color = Color(cc.r * tint_mul.r, cc.g * tint_mul.g, cc.b * tint_mul.b, cc.a)
					if dm.emission_enabled:
						dm.emission_energy_multiplier = minf(dm.emission_energy_multiplier, EmissiveGuard.EMISSION_CAP)
						_register_emissive_mat(dm, dm.emission_energy_multiplier)
					use_mesh.surface_set_material(s_i, dm)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = use_mesh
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
		mmi.visibility_range_end = 220.0
		furniture_root.add_child(mmi)
		created += 1
	inst.free()
	if created > 0:
		for sp in spots:
			tree_positions.append(Vector3(float(sp["x"]), ground_y, float(sp["z"])))
			tree_blob_radii.append(clampf(float(sp.get("h", 10.0)) * 0.34, 1.5, 4.0))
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
	# v0.5.0: ring-lamp rows get a small deterministic zig-zag so they never form a perfectly straight
	# white-needle line at the player's vanishing point (charcoal metal poles, LAMP_POLE_DARK).
	var lamps: Array = []
	var ring_lamps_x := [-154.0, -110.0, -66.0, -22.0, 22.0, 66.0, 110.0, 154.0]
	for i in ring_lamps_x.size():
		var jx: float = float((i * 7) % 5 - 2) * 0.65
		lamps.append({"x": ring_lamps_x[i] + jx, "z": -RING_INNER_Z + 1.2, "yaw_deg": 0.0, "y": 0.03})
		lamps.append({"x": ring_lamps_x[i] - jx, "z": RING_INNER_Z - 1.2, "yaw_deg": 180.0, "y": 0.03})
	var ring_lamps_z := [-140.0, -95.0, -50.0, 0.0, 50.0, 95.0, 140.0]
	for i in ring_lamps_z.size():
		var jz: float = float((i * 5) % 5 - 2) * 0.65
		lamps.append({"x": -RING_INNER_X + 1.2, "z": ring_lamps_z[i] + jz, "yaw_deg": 90.0, "y": 0.03})
		lamps.append({"x": RING_INNER_X - 1.2, "z": ring_lamps_z[i] - jz, "yaw_deg": 270.0, "y": 0.03})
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
	# v1.0.1 — Central Park walk lamps (same curved lamp model; _add_lamp_anchor below feeds night bulbs + pool)
	var park_lamps: Array = []
	for deg in [0.0, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0]:
		var prad := deg_to_rad(deg + 22.5)
		park_lamps.append({"x": park_plaza_center.x + cos(prad) * 20.5, "z": park_plaza_center.y + sin(prad) * 20.5, "yaw_deg": deg + 112.5, "y": PARK_Y + 0.05})
	for lx in [-252.0, -184.0, -116.0, -50.0, 50.0, 116.0, 184.0, 252.0]:
		park_lamps.append({"x": lx, "z": park_plaza_center.y - 4.9, "yaw_deg": 0.0, "y": PARK_Y + 0.05})
		park_lamps.append({"x": lx + 13.0, "z": park_plaza_center.y + 4.9, "yaw_deg": 180.0, "y": PARK_Y + 0.05})
	for vx in [-150.0, 0.0, 150.0]:
		park_lamps.append({"x": vx - 3.6, "z": -275.0, "yaw_deg": 90.0, "y": PARK_Y + 0.05})
		park_lamps.append({"x": vx + 3.6, "z": -215.0, "yaw_deg": 270.0, "y": PARK_Y + 0.05})
		park_lamps.append({"x": vx - 3.6, "z": -193.0, "yaw_deg": 90.0, "y": PARK_Y + 0.05})
	for pl in park_lamps:
		lamps.append(pl)
	park_lamp_count = park_lamps.size()
	if _build_simple_multimesh(MDL + "props/street_light_curved.glb", lamps, 6.4, 0.05, furniture_root, false, 320.0, LAMP_POLE_DARK) > 0:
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
	# v1.0.1 — park walkway benches along the horizontal promenade (z=-235 ± 5.6 m) and the three vertical
	# walks (x=-150/0/150 ± 4.4 m), facing the path; clear of the plaza disc (r 24.5 benches) and the cafe.
	var park_bench_spots: Array = []
	for pbx in range(-270, 271, 34):
		var pbxf: float = float(pbx)
		if absf(pbxf) < 30.0 or absf(absf(pbxf) - 150.0) < 7.0:
			continue
		if pbxf > 24.0 and pbxf < 58.0:
			continue   # PARK CAFE terrace (cafe + keep-clear) sits on the north side of the promenade there
		park_bench_spots.append({"x": pbxf, "z": park_plaza_center.y - 5.6, "yaw_deg": 180.0, "y": PARK_Y + 0.07})
		park_bench_spots.append({"x": pbxf + 17.0, "z": park_plaza_center.y + 5.6, "yaw_deg": 0.0, "y": PARK_Y + 0.07})
	for vx in [-150.0, 0.0, 150.0]:
		for bz in [-274.0, -208.0]:
			park_bench_spots.append({"x": vx - 4.4, "z": bz, "yaw_deg": 90.0, "y": PARK_Y + 0.07})
			park_bench_spots.append({"x": vx + 4.4, "z": bz + 16.0, "yaw_deg": 270.0, "y": PARK_Y + 0.07})
	for pb in park_bench_spots:
		benches.append(pb)
	park_bench_count = 8 + park_bench_spots.size()
	_build_simple_multimesh(MDL + "props/picnic_table.glb", benches, 0.80, PARK_Y + 0.07, furniture_root, false, 130.0)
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
	if _build_simple_multimesh(MDL + "props/tree_palm.glb", palm_spots, 5.6, BOARDWALK_Y, furniture_root, true, 280.0) > 0:
		for sp in palm_spots:
			tree_positions.append(Vector3(float(sp["x"]), BOARDWALK_Y, float(sp["z"])))
			tree_blob_radii.append(clampf(float(sp.get("h", 5.6)) * 0.34, 1.5, 4.0))
		mm_tree_count += palm_spots.size()
		boardwalk_palm_count = palm_spots.size()


# ---------------------------------------------------------------------------
# v1.0.1 — Central Park dressing (trees, benches via _build_expansion_furniture, lamps, PARK CAFE kiosk)
#          + beach dressing (parasols, sunbeds, palms, beach info board)
# ---------------------------------------------------------------------------

func _mk_bucket_mesh(buckets: Array) -> ArrayMesh:
	# buckets: [{mat: Material, st: SurfaceTool}] -> ONE multi-surface ArrayMesh (1 MeshInstance)
	var am := ArrayMesh.new()
	for b in buckets:
		var st: SurfaceTool = b["st"]
		var arrays: Array = st.commit_to_arrays()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		am.surface_set_material(am.get_surface_count() - 1, b["mat"])
	return am


func _build_park_details() -> void:
	# v1.0.1 ("센트럴 파크에는 나무나 벤치, 가로등, 카페도 배치해줘"): extra plane-tree rows with the tevy wind
	# shader, 4 hero plane trees around the plaza, and the PARK CAFE kiosk (glass front, awning, warm sign,
	# terrace tables / chairs / parasols / night lights). Everything stays inside PARK_RECT and clear of the
	# walks (|z + 235| <= 4, x = -150/0/150 ± 3) and the plaza disc (r 18).
	var gy := PARK_Y
	var pc := park_plaza_center
	var cafe_c := Vector3(40.0, gy, -262.0)
	var cafe_keep := Rect2(cafe_c.x - 6.8, cafe_c.z - 4.4, 13.6, 12.6)
	park_details = {}

	# ---- extra plane-tree rows (MultiMesh, existing tevy wind shader) ----
	var pt_spots: Array = []
	var seq := 0
	for ax in range(-276, 277, 30):
		var axf: float = float(ax)
		if absf(axf) < 30.0 or absf(absf(axf) - 150.0) < 7.0:
			continue
		for zz in [pc.y - 7.8, pc.y + 7.8]:
			var pp := Vector2(axf + float((seq * 13) % 7 - 3), float(zz) + float((seq % 2) * 1.4 - 0.7))
			if _mm_tree_spot_ok(pp) and not cafe_keep.has_point(pp):
				pt_spots.append({"x": pp.x, "z": pp.y, "yaw_deg": float((seq * 79 + 11) % 360), "h": 9.2 + float(seq % 4) * 0.55})
				seq += 1
	for vx in [-150.0, 0.0, 150.0]:
		for az in range(-280, -190, 28):
			var azf: float = float(az)
			if absf(azf - pc.y) < 10.0:
				continue
			for sx in [-6.4, 6.4]:
				var pp2 := Vector2(float(vx) + float(sx), azf + float((seq % 3) * 2.0 - 2.0))
				if _mm_tree_spot_ok(pp2) and not cafe_keep.has_point(pp2):
					pt_spots.append({"x": pp2.x, "z": pp2.y, "yaw_deg": float((seq * 61 + 23) % 360), "h": 8.8 + float(seq % 4) * 0.6})
					seq += 1
	var rows_ok: int = _build_multimesh_tree_group(MDL + "trees/tevy_plane_tree_lod2.glb", "plane", pt_spots, gy, true)
	park_extra_tree_count = pt_spots.size() if rows_ok > 0 else 0
	park_tree_count += park_extra_tree_count
	# ---- 4 hero plane trees (LOD1, full wind shader) on the plaza ring ----
	var hero_spots := [Vector2(-17.5, -257.5), Vector2(19.0, -256.0), Vector2(-18.5, -212.0), Vector2(20.0, -213.0)]
	var hi := 0
	for hs in hero_spots:
		if not _mm_tree_spot_ok(hs) or cafe_keep.has_point(hs):
			continue
		_place_tree("tevy_plane_tree.glb", "plane", hs.x, hs.y, float((hi * 97 + 31) % 360), 11.2 + float(hi % 2) * 0.7, gy)
		hi += 1
	park_hero_tree_count = hi

	# ---- PARK CAFE kiosk ----
	var cx: float = cafe_c.x
	var cz: float = cafe_c.z
	var CW := 11.0
	var CD := 7.0
	var CH := 3.4
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 12
	cyl.rings = 1
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 10
	cone.rings = 1
	cone.cap_top = true
	cone.cap_bottom = false
	var m_wall := StandardMaterial3D.new()
	m_wall.albedo_color = Color(0.95, 0.90, 0.80)
	m_wall.roughness = 0.82
	var m_wood := StandardMaterial3D.new()
	m_wood.albedo_color = Color(0.58, 0.41, 0.26)
	m_wood.roughness = 0.62
	var m_roof := StandardMaterial3D.new()
	m_roof.albedo_color = Color(0.19, 0.22, 0.24)
	m_roof.roughness = 0.55
	var m_glass := StandardMaterial3D.new()
	m_glass.albedo_color = Color(0.20, 0.17, 0.12)
	m_glass.roughness = 0.12
	m_glass.metallic = 0.25
	m_glass.emission_enabled = true
	m_glass.emission = Color(1.0, 0.80, 0.52)
	m_glass.emission_energy_multiplier = 0.45
	_register_emissive_mat(m_glass, 0.45)
	var m_lamp := StandardMaterial3D.new()
	m_lamp.albedo_color = Color(1.0, 0.92, 0.72)
	m_lamp.emission_enabled = true
	m_lamp.emission = Color(1.0, 0.84, 0.58)
	m_lamp.emission_energy_multiplier = 1.3
	_register_emissive_mat(m_lamp, 1.3)
	var m_table := StandardMaterial3D.new()
	m_table.albedo_color = Color(0.96, 0.95, 0.92)
	m_table.roughness = 0.45
	var m_canopy := StandardMaterial3D.new()
	m_canopy.albedo_color = Color(0.86, 0.36, 0.26)
	m_canopy.roughness = 0.68
	m_canopy.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st_wall := SurfaceTool.new()
	st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_roof := SurfaceTool.new()
	st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glass := SurfaceTool.new()
	st_glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_lamp := SurfaceTool.new()
	st_lamp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_table := SurfaceTool.new()
	st_table.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_canopy := SurfaceTool.new()
	st_canopy.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bz: float = cz + CD * 0.5     # front facade z
	# deck (wood) under kiosk + terrace
	st_wood.append_from(box, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(13.6, 0.16, 12.6)), Vector3(cx, gy + 0.08, cz + 1.4)))
	# walls + roof + parapet box
	st_wall.append_from(box, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(CW, CH, CD)), Vector3(cx, gy + 0.16 + CH * 0.5, cz)))
	st_roof.append_from(box, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(CW + 0.8, 0.30, CD + 0.8)), Vector3(cx, gy + 0.16 + CH + 0.15, cz)))
	# front glass band + door + mullions (dark wood)
	st_glass.append_from(box, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(9.0, 2.05, 0.14)), Vector3(cx, gy + 0.16 + 1.42, bz + 0.03)))
	for mx in [-4.5, -2.7, -0.9, 0.9, 2.7, 4.5]:
		st_wood.append_from(box, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.14, 2.15, 0.20)), Vector3(cx + float(mx), gy + 0.16 + 1.42, bz + 0.08)))
	# awning over the terrace (wood) + under-awning warm lamp strip
	st_wood.append_from(box, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(9.4, 0.12, 2.1)), Vector3(cx, gy + 0.16 + 2.66, bz + 1.0)))
	st_lamp.append_from(box, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(8.6, 0.07, 0.16)), Vector3(cx, gy + 0.16 + 2.56, bz + 1.5)))
	# roof fascia + sign board frame above the front eave
	st_roof.append_from(box, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(7.4, 1.12, 0.22)), Vector3(cx, gy + 0.16 + CH + 0.62, bz + 0.34)))
	# terrace tables (4) + parasols (2)
	var table_spots: Array = []
	var txs := [-3.6, -1.2, 1.2, 3.6]
	for ti in 4:
		var tx: float = cx + float(txs[ti])
		var tz: float = bz + 3.4
		table_spots.append(Vector3(tx, gy + 0.16, tz))
		st_table.append_from(cyl, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.96, 0.06, 0.96)), Vector3(tx, gy + 0.16 + 0.76, tz)))
		st_roof.append_from(cyl, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.10, 0.74, 0.10)), Vector3(tx, gy + 0.16 + 0.37, tz)))
		st_roof.append_from(cyl, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.52, 0.05, 0.52)), Vector3(tx, gy + 0.16 + 0.025, tz)))
	for pi2 in [0, 3]:
		var px2: float = cx + float(txs[pi2])
		var pz2: float = bz + 3.4
		st_canopy.append_from(cone, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(1.55, 0.42, 1.55)), Vector3(px2, gy + 0.16 + 2.38, pz2)))
		st_table.append_from(cyl, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.06, 2.32, 0.06)), Vector3(px2, gy + 0.16 + 1.16, pz2)))
	var buckets: Array = [
		{"mat": m_wall, "st": st_wall}, {"mat": m_wood, "st": st_wood}, {"mat": m_roof, "st": st_roof},
		{"mat": m_glass, "st": st_glass}, {"mat": m_lamp, "st": st_lamp}, {"mat": m_table, "st": st_table},
		{"mat": m_canopy, "st": st_canopy},
	]
	var am := _mk_bucket_mesh(buckets)
	var cafe_mi := MeshInstance3D.new()
	cafe_mi.name = "ParkCafe"
	cafe_mi.mesh = am
	cafe_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	furniture_root.add_child(cafe_mi)
	# collider for the kiosk body
	_add_box_collider(Vector3(cx, gy + 0.16 + CH * 0.5, cz), Vector3(CW, CH + 0.4, CD))
	# terrace chairs (8) via cafe_chair.glb MultiMesh
	var chair_spots: Array = []
	for ts in table_spots:
		var tp: Vector3 = ts
		chair_spots.append({"x": tp.x - 0.78, "z": tp.z, "yaw_deg": 90.0, "y": gy + 0.16})
		chair_spots.append({"x": tp.x + 0.78, "z": tp.z, "yaw_deg": 270.0, "y": gy + 0.16})
	_build_simple_multimesh(MDL + "props/cafe_chair.glb", chair_spots, 0.92, gy + 0.16, furniture_root, false, 130.0)
	# park cafe sign (PARK CAFE · 파크 카페) on the roof fascia
	_add_sign("park_cafe", Vector3(cx, gy + 0.16 + CH + 0.62, bz + 0.47), 0.0, Vector2(6.6, 1.02))
	# warm terrace / window lights (night only)
	cafe_lights = []
	for lpos in [Vector3(cx - 2.6, gy + 2.3, bz + 1.5), Vector3(cx + 2.6, gy + 2.3, bz + 1.5), Vector3(cx, gy + 2.2, bz + 3.6)]:
		var ol := OmniLight3D.new()
		ol.name = "ParkCafeLight"
		ol.light_color = Color(1.0, 0.82, 0.55)
		ol.light_energy = 0.0
		ol.omni_range = 11.0
		ol.omni_attenuation = 1.3
		ol.shadow_enabled = false
		ol.position = lpos
		ol.visible = false
		lights_root.add_child(ol)
		cafe_lights.append(ol)
	park_details = {
		"cafe_pos": Vector3(cx, gy + 0.16 + CH * 0.5, cz), "cafe_size": Vector3(CW, CH, CD),
		"cafe_rect": Rect2(cx - CW * 0.5, cz - CD * 0.5, CW, CD), "cafe_mesh": cafe_mi, "cafe_glass": m_glass,
		"cafe_lamp": m_lamp, "cafe_sign_key": "park_cafe", "cafe_sign_pos": Vector3(cx, gy + 0.16 + CH + 0.62, bz + 0.47),
		"cafe_tables": table_spots, "cafe_chairs": chair_spots.size(), "cafe_parasols": 2, "cafe_lights": cafe_lights,
		"park_lamp_count": park_lamp_count, "park_bench_count": park_bench_count,
		"park_extra_tree_count": park_extra_tree_count, "park_hero_tree_count": park_hero_tree_count,
	}


func _build_beach_props() -> void:
	# v1.0.1 ("해변가의 바다와 모래를 좀 개선해줘"): parasols + sunbed pairs (ONE merged multi-surface mesh),
	# a beach palm row (cheap palm MultiMesh) and a beach info board. Every item sits on the sand strip only
	# (z 322..354, |x| <= 396) and outside the pier corridor (|x| <= 10) -> 0 pier / road / boardwalk intrusion.
	beach_props = {"parasols": 0, "sunbeds": 0, "palms": 0, "info_signs": 0, "intrusions": 0, "min_z": 999.0, "max_z": -999.0, "min_x": 999.0, "max_x": -999.0, "spots": []}
	var gy := BEACH_Y
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 8
	cyl.rings = 1
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 10
	cone.rings = 1
	cone.cap_top = true
	cone.cap_bottom = false
	var m_pole := StandardMaterial3D.new()
	m_pole.albedo_color = Color(0.90, 0.90, 0.88)
	m_pole.roughness = 0.5
	var m_bed := StandardMaterial3D.new()
	m_bed.albedo_color = Color(0.94, 0.94, 0.92)
	m_bed.roughness = 0.78
	var m_leg := StandardMaterial3D.new()
	m_leg.albedo_color = Color(0.70, 0.68, 0.64)
	m_leg.roughness = 0.62
	var canopy_cols := [Color(0.93, 0.32, 0.27), Color(0.14, 0.62, 0.68), Color(0.96, 0.71, 0.22), Color(0.90, 0.90, 0.88)]
	var buckets: Array = []
	var st_can: Array = []
	for c in canopy_cols:
		var cm := StandardMaterial3D.new()
		cm.albedo_color = c
		cm.roughness = 0.66
		cm.cull_mode = BaseMaterial3D.CULL_DISABLED
		var stc := SurfaceTool.new()
		stc.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_can.append(stc)
		buckets.append({"mat": cm, "st": stc})
	var st_pole := SurfaceTool.new()
	st_pole.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bed := SurfaceTool.new()
	st_bed.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_leg := SurfaceTool.new()
	st_leg.begin(Mesh.PRIMITIVE_TRIANGLES)
	buckets.append({"mat": m_pole, "st": st_pole})
	buckets.append({"mat": m_bed, "st": st_bed})
	buckets.append({"mat": m_leg, "st": st_leg})
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026122912
	var rows := [330.5, 344.5]
	var pi := 0
	for rz in rows:
		var x: float = -380.0 + (8.0 if pi % 2 == 1 else 0.0)
		while x <= 380.01:
			if absf(x) > 12.0:
				var px: float = clampf(x + rng.randf_range(-1.4, 1.4), -394.0, 394.0)
				var pz: float = clampf(float(rz) + rng.randf_range(-1.8, 1.8), 322.0, 351.5)
				var P := Vector3(px, gy, pz)
				beach_props["parasols"] = int(beach_props["parasols"]) + 1
				(st_can[pi % st_can.size()] as SurfaceTool).append_from(cone, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(1.30, 0.42, 1.30)), P + Vector3(0.0, 2.30, 0.0)))
				st_pole.append_from(cyl, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.07, 2.30, 0.07)), P + Vector3(0.0, 1.15, 0.0)))
				var yaw_b: float = rng.randf_range(-0.20, 0.20)
				var bR := Basis(Vector3.UP, yaw_b)
				for so in [-0.64, 0.64]:
					var bp: Vector3 = P + Vector3(float(so), 0.0, 1.42)
					beach_props["sunbeds"] = int(beach_props["sunbeds"]) + 1
					st_bed.append_from(box, 0, Transform3D(bR.scaled(Vector3(0.72, 0.10, 1.90)), bp + Vector3(0.0, 0.40, 0.0)))
					st_bed.append_from(box, 0, Transform3D(bR * Basis(Vector3.RIGHT, deg_to_rad(-32.0)) * Basis.from_scale(Vector3(0.72, 0.08, 0.72)), bp + Vector3(0.0, 0.55, -1.02)))
					for lx in [-0.27, 0.27]:
						for lz in [-0.76, 0.76]:
							var lp: Vector3 = bp + bR * Vector3(float(lx), 0.17, float(lz))
							st_leg.append_from(box, 0, Transform3D(bR.scaled(Vector3(0.07, 0.34, 0.07)), lp))
				beach_props["spots"].append(Vector2(px, pz))
				beach_props["min_x"] = minf(float(beach_props["min_x"]), px)
				beach_props["max_x"] = maxf(float(beach_props["max_x"]), px)
				beach_props["min_z"] = minf(float(beach_props["min_z"]), pz)
				beach_props["max_z"] = maxf(float(beach_props["max_z"]), pz + 2.4)
			x += 30.0
		pi += 1
	var am := _mk_bucket_mesh(buckets)
	if am.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "BeachParasolsSunbeds"
		mi.mesh = am
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		furniture_root.add_child(mi)
	# palm row (cheap palm MultiMesh at the beach back / near the waterline)
	var palm_spots: Array = []
	var pj := 0
	var bx2: float = -392.0
	while bx2 <= 392.01:
		if absf(bx2) > 11.0:
			var pz2: float = 322.6 if pj % 2 == 0 else 351.0
			palm_spots.append({"x": clampf(bx2 + float((pj * 37) % 9 - 4), -396.0, 396.0), "z": pz2, "yaw_deg": float((pj * 71 + 15) % 360), "h": 5.4 + float(pj % 3) * 0.45})
		bx2 += 31.0
		pj += 1
	if _build_simple_multimesh(MDL + "props/tree_palm.glb", palm_spots, 5.6, gy, furniture_root, true, 280.0) > 0:
		for sp in palm_spots:
			tree_positions.append(Vector3(float(sp["x"]), gy, float(sp["z"])))
			tree_blob_radii.append(clampf(float(sp.get("h", 5.6)) * 0.34, 1.5, 4.0))
		mm_tree_count += palm_spots.size()
		beach_props["palms"] = palm_spots.size()
	# beach info board near the boardwalk steps, left of the pier (z 321.2 -> sand strip)
	var isx := -22.0
	var isz := 321.2
	_vbox(Vector3(isx - 1.25, gy + 0.95, isz), Vector3(0.10, 1.9, 0.10), mat_dark_metal, furniture_root)
	_vbox(Vector3(isx + 1.25, gy + 0.95, isz), Vector3(0.10, 1.9, 0.10), mat_dark_metal, furniture_root)
	_vbox(Vector3(isx, gy + 1.65, isz), Vector3(2.9, 1.0, 0.10), mat_wood, furniture_root)
	var blbl := Label3D.new()
	blbl.text = "해변 안내 · BEACH GUIDE"
	blbl.font = load("res://assets/fonts/Pretendard-Bold.otf")
	blbl.font_size = 56
	blbl.pixel_size = 0.0048
	blbl.modulate = Color(1.0, 0.97, 0.88)
	blbl.outline_size = 8
	blbl.outline_modulate = Color(0.10, 0.08, 0.05)
	blbl.position = Vector3(isx, gy + 1.74, isz - 0.07)
	blbl.rotation.y = PI
	furniture_root.add_child(blbl)
	var blbl2 := Label3D.new()
	blbl2.text = "수영 가능 구역 · 안전요원 상시 대기"
	blbl2.font = blbl.font
	blbl2.font_size = 34
	blbl2.pixel_size = 0.0042
	blbl2.modulate = Color(0.95, 0.93, 0.82)
	blbl2.outline_size = 6
	blbl2.outline_modulate = Color(0.10, 0.08, 0.05)
	blbl2.position = Vector3(isx, gy + 1.42, isz - 0.07)
	blbl2.rotation.y = PI
	furniture_root.add_child(blbl2)
	beach_props["info_signs"] = 1
	beach_props["info_sign_pos"] = Vector3(isx, gy + 1.65, isz)
	# validate: every prop strictly on the sand strip, outside the pier corridor
	var intr := 0
	for s2 in beach_props["spots"]:
		var v: Vector2 = s2
		if v.x < beach_rect.position.x + 2.0 or v.x > beach_rect.end.x - 2.0 or v.y < beach_rect.position.y + 2.0 or v.y > beach_rect.end.y - 4.0 or absf(v.x) < 10.0:
			intr += 1
	beach_props["intrusions"] = intr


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
	# tevy.dev buildings ship self-emissive window / lamp materials; duplicate + store so the night
	# factor can drive them (off in daylight, warm glow at sunset/night).
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src = mi.mesh.surface_get_material(s)
			if src is StandardMaterial3D and (src as StandardMaterial3D).emission_enabled:
					var dup: StandardMaterial3D = (src as StandardMaterial3D).duplicate()
					dup.emission_energy_multiplier = minf(dup.emission_energy_multiplier, EmissiveGuard.EMISSION_CAP)
					mi.set_surface_override_material(s, dup)
					_register_emissive_mat(dup, dup.emission_energy_multiplier)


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
		if rec.get("self_emissive", false) or file.begins_with("tevy_"):
			continue   # self-emissive tevy window textures are driven directly by apply_night_factor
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
		var budget: int = 130 if kind == "core" else 55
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


# ---------------------------------------------------------------------------
# v0.5.0 — street-level detail pass: "맵이 너무 허전하네"
#   curbs + sidewalk-edge hedges on every block, parking bays (fire station · hospital · curbside),
#   bus shelters, bollards, bins, benches, planters, greenbelt & hills tree lines.
# ---------------------------------------------------------------------------

var mat_bus_glass: StandardMaterial3D


func _curb_ring(b: Rect2, w: float = 0.42, hh: float = 0.07) -> void:
	var gy := SIDEWALK_Y
	var cx := b.position.x + b.size.x * 0.5
	var cz := b.position.y + b.size.y * 0.5
	_vbox(Vector3(cx, gy + hh * 0.5, b.position.y + w * 0.5), Vector3(b.size.x, hh, w), mat_ledge, geo_root)
	_vbox(Vector3(cx, gy + hh * 0.5, b.end.y - w * 0.5), Vector3(b.size.x, hh, w), mat_ledge, geo_root)
	_vbox(Vector3(b.position.x + w * 0.5, gy + hh * 0.5, cz), Vector3(w, hh, b.size.y), mat_ledge, geo_root)
	_vbox(Vector3(b.end.x - w * 0.5, gy + hh * 0.5, cz), Vector3(w, hh, b.size.y), mat_ledge, geo_root)


func _hedge_line(x0: float, z0: float, x1: float, z1: float, h: float = 0.78, d: float = 0.85) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var w: float = maxf(absf(x1 - x0), d)
	var dd: float = maxf(absf(z1 - z0), d)
	_vbox(Vector3(cx, SIDEWALK_Y + h * 0.5, cz), Vector3(w, h, dd), mat_hedge, geo_root)
	prop_count += 1


func _add_bus_stop(x: float, z: float, yaw_deg: float) -> void:
	if mat_bus_glass == null:
		mat_bus_glass = StandardMaterial3D.new()
		mat_bus_glass.albedo_color = Color(0.42, 0.56, 0.66, 0.55)
		mat_bus_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat_bus_glass.roughness = 0.12
		mat_bus_glass.metallic = 0.25
		mat_bus_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var r := Node3D.new()
	r.name = "BusStop"
	r.position = Vector3(x, SIDEWALK_Y, z)
	r.rotation_degrees.y = yaw_deg
	furniture_root.add_child(r)
	bus_stop_count += 1
	for sx in [-2.05, 2.05]:
		_vbox(Vector3(sx, 1.3, -0.55), Vector3(0.10, 2.6, 0.10), mat_dark_metal, r)
		_vbox(Vector3(sx, 1.3, 0.30), Vector3(0.08, 2.6, 0.08), mat_dark_metal, r)
	_vbox(Vector3(0.0, 2.66, -0.12), Vector3(4.6, 0.12, 1.75), mat_dark_metal, r)
	_vbox(Vector3(0.0, 1.55, -0.55), Vector3(4.0, 1.35, 0.05), mat_bus_glass, r)
	_vbox(Vector3(0.0, 0.48, -0.20), Vector3(3.2, 0.08, 0.42), mat_wood, r)
	for sx in [-1.4, 1.4]:
		_vbox(Vector3(sx, 0.24, -0.20), Vector3(0.08, 0.48, 0.36), mat_dark_metal, r)
	_vbox(Vector3(2.5, 1.7, 0.45), Vector3(0.09, 3.4, 0.09), mat_dark_metal, r)
	var lbl := Label3D.new()
	lbl.text = "BUS · 버스"
	lbl.font = load("res://assets/fonts/Pretendard-Bold.otf")
	lbl.font_size = 64
	lbl.pixel_size = 0.0062
	lbl.modulate = Color(1.0, 0.93, 0.55)
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.08, 0.06, 0.02)
	lbl.position = Vector3(2.5, 3.15, 0.45)
	# v0.6.0 — double_sided=true mirrored the Korean text from behind (real-device 6036 "스버 · SUB").
	# Two single-sided labels facing opposite directions both read correctly.
	lbl.double_sided = false
	r.add_child(lbl)
	var lbl_back := lbl.duplicate() as Label3D
	lbl_back.position = Vector3(2.5, 3.15, 0.44)
	lbl_back.rotation.y = PI
	r.add_child(lbl_back)
	prop_count += 4
	_register_prop("bus_stop", Vector3(x, SIDEWALK_Y, z), 2.75, 1.0)


func _build_map_details() -> void:
	if mat_hedge == null:
		mat_hedge = mat_hedge_leaf

	# --- 1) curbs on all 19 core blocks + trimmed hedge borders on the sidewalk edges ---
	for ci in COLS.size():
		for ri in ROWS.size():
			var b := _usable(ci, ri).grow(4.5)
			_curb_ring(b)
			for side in 4:
				var t: float = 0.5 + 0.06 * float((ci * 3 + ri * 5 + side) % 4)
				var seg: float = 9.0 + float((ci + ri * 2 + side * 3) % 3) * 3.5
				var drop: float = 1.35
				if side == 0:
					_hedge_line(b.position.x + b.size.x * t - seg * 0.5, b.position.y + drop, b.position.x + b.size.x * t + seg * 0.5, b.position.y + drop)
				elif side == 1:
					_hedge_line(b.position.x + b.size.x * t - seg * 0.5, b.end.y - drop, b.position.x + b.size.x * t + seg * 0.5, b.end.y - drop)
				elif side == 2:
					_hedge_line(b.position.x + drop, b.position.y + b.size.y * t - seg * 0.5, b.position.x + drop, b.position.y + b.size.y * t + seg * 0.5)
				else:
					_hedge_line(b.end.x - drop, b.position.y + b.size.y * t - seg * 0.5, b.end.x - drop, b.position.y + b.size.y * t + seg * 0.5)

	# --- 2) curbs on every outer parcel (paver parcels + hills) ---
	for parcel in OUTER_PARCELS:
		_curb_ring(parcel["rect"] as Rect2, 0.5, 0.06)

	# --- 3) parking bays: fire station (yellow), hospital ambulance bay (white), curbside bays (side streets) ---
	for bx in [54.6, 66.8, 68.4, 80.6]:
		_vbox(Vector3(bx, SIDEWALK_Y + 0.06, 88.0), Vector3(0.15, 0.025, 14.0), mat_yellow, geo_root)
	_vbox(Vector3(67.6, SIDEWALK_Y + 0.06, 94.9), Vector3(26.0, 0.025, 0.15), mat_yellow, geo_root)
	for bx in [-13.5, -4.5, 4.5, 13.5]:
		_vbox(Vector3(bx, SIDEWALK_Y + 0.06, 86.4), Vector3(0.15, 0.025, 9.4), mat_white, geo_root)
	_vbox(Vector3(0.0, SIDEWALK_Y + 0.06, 90.95), Vector3(27.0, 0.025, 0.15), mat_white, geo_root)
	for side in [-1.0, 1.0]:
		var zl: float = side * (SIDE_Z - SIDE_HALF + 2.9)
		var z0b: float = side * (SIDE_Z - SIDE_HALF + 0.15)
		var z1b: float = side * (SIDE_Z - SIDE_HALF + 5.7)
		for range_x in [[-100.0, -54.0], [-26.0, 26.0], [54.0, 100.0]]:
			var xa: float = float(range_x[0])
			var xb: float = float(range_x[1])
			_vbox(Vector3((xa + xb) * 0.5, SIDEWALK_Y + 0.058, zl), Vector3(xb - xa, 0.02, 0.13), mat_white, geo_root)
			var bx2: float = xa
			while bx2 <= xb + 0.01:
				_vbox(Vector3(bx2, SIDEWALK_Y + 0.058, (z0b + z1b) * 0.5), Vector3(0.13, 0.02, absf(z1b - z0b)), mat_white, geo_root)
				bx2 += 6.0

	# --- 4) bus shelters on the avenue sidewalks (open bench/glass side faces the road!) ---
	# v0.6.0 fix (real-device 6036): south-sidewalk shelters at z=+16.9 are turned 180° (open side to -Z road).
	for st in [[-86.0, 16.9, 180.0], [20.0, 16.9, 180.0], [86.0, 16.9, 180.0], [-20.0, -16.9, 0.0], [60.0, -16.9, 0.0]]:
		_add_bus_stop(float(st[0]), float(st[1]), float(st[2]))

	# --- 5) bollards at the 4 signalised crosswalks + avenue corners (>= 0.8 m inside the sidewalk) ---
	for xc in CROSS_XS:
		for sx in [-1.0, 1.0]:
			for zz in [-16.25, 16.25]:
				var px: float = float(xc) + sx * 10.9
				_vbox(Vector3(px, SIDEWALK_Y + 0.38, zz), Vector3(0.16, 0.76, 0.16), mat_dark_metal, geo_root)
				_register_prop("bollard", Vector3(px, SIDEWALK_Y, zz), 0.10, 0.10)
				prop_count += 1
	for bx in [-12.0, -6.0, 6.0, 12.0]:
		for zz2 in [-19.8, 19.8]:
			if absf(bx) > 7.0:
				_vbox(Vector3(bx * 2.5, SIDEWALK_Y + 0.38, zz2), Vector3(0.16, 0.76, 0.16), mat_dark_metal, geo_root)
				_register_prop("bollard", Vector3(bx * 2.5, SIDEWALK_Y, zz2), 0.10, 0.10)
				prop_count += 1

	# --- 6) street planters, benches, bins along the civic / commercial fronts ---
	var planter_spots := [Vector2(-26.0, -86.0), Vector2(-18.0, -86.0), Vector2(18.0, -86.0), Vector2(26.0, -86.0), Vector2(-52.2, -86.5), Vector2(52.2, -86.5), Vector2(-86.0, -20.0), Vector2(86.0, -20.0), Vector2(-86.0, 20.0), Vector2(86.0, 20.0), Vector2(-24.0, 20.6), Vector2(24.0, 20.6), Vector2(-24.0, 86.2), Vector2(24.0, 86.2)]
	var planter_items: Array = []
	for pp2 in planter_spots:
		planter_items.append({"x": pp2.x, "z": pp2.y, "yaw_deg": 0.0, "y": SIDEWALK_Y + 0.01})
		_register_prop("planter", Vector3(pp2.x, SIDEWALK_Y, pp2.y), 1.0, 0.5)
	_build_simple_multimesh(MDL + "buildings/tevy_concrete_planter.glb", planter_items, 1.24, SIDEWALK_Y + 0.01, furniture_root, true, 0.0)
	# v0.6.0: the 4 benches that stood in the side-street carriageways (z = +-70) were removed (real-device 6039)
	var bench_spots2 := [[-52.2, -29.0, 0.0], [52.2, -29.0, 180.0], [-30.0, -92.0, 0.0], [30.0, -92.0, 0.0], [-30.0, 90.0, 0.0], [30.0, 90.0, 0.0], [-92.0, 26.0, 0.0], [92.0, 26.0, 180.0], [-88.0, 20.8, 0.0], [22.0, 20.8, 0.0]]
	var bench_items: Array = []
	for bs2 in bench_spots2:
		bench_items.append({"x": float(bs2[0]), "z": float(bs2[1]), "yaw_deg": float(bs2[2]), "y": SIDEWALK_Y + 0.01})
		_register_prop("bench", Vector3(float(bs2[0]), SIDEWALK_Y, float(bs2[1])), 0.9, 0.4)
	_build_simple_multimesh(MDL + "buildings/tevy_park_bench.glb", bench_items, 0.92, SIDEWALK_Y + 0.01, furniture_root, true, 0.0)
	for tb in [Vector2(-84.2, 16.2), Vector2(22.2, 16.2), Vector2(88.2, 16.2), Vector2(-22.2, -16.2), Vector2(62.2, -16.2), Vector2(-14.0, -20.6), Vector2(14.0, -20.6), Vector2(-14.0, 20.6), Vector2(14.0, 20.6), Vector2(-50.6, -86.0), Vector2(50.6, -86.0), Vector2(-50.6, 86.0), Vector2(50.6, 86.0)]:
		var bin := MeshInstance3D.new()
		var bcm := CylinderMesh.new()
		bcm.top_radius = 0.27
		bcm.bottom_radius = 0.23
		bcm.height = 0.86
		bcm.radial_segments = 10
		bin.mesh = bcm
		bin.material_override = mat_dark_metal
		bin.position = Vector3(tb.x, SIDEWALK_Y + 0.43, tb.y)
		geo_root.add_child(bin)
		_register_prop("bin", Vector3(tb.x, SIDEWALK_Y, tb.y), 0.30, 0.30)
		prop_count += 1

	# --- 7) extra tree lines: greenbelt ring (16) + hills frontage (10) via MultiMesh wind shader ---
	var extra_spots: Array = []
	var ti2 := 0
	for zline in [-157.2, 157.2]:
		for tx in [-120.0, -60.0, 0.0, 60.0, 120.0]:
			var p3 := Vector2(tx, zline)
			if _mm_tree_spot_ok(p3):
				extra_spots.append({"x": p3.x, "z": p3.y, "yaw_deg": float((ti2 * 67 + 15) % 360), "h": 9.8 + float(ti2 % 3) * 0.5})
				ti2 += 1
	for xline in [-166.0, 166.0]:
		for tz in [-120.0, -60.0, 0.0, 60.0, 120.0]:
			var p4 := Vector2(xline, tz)
			if _mm_tree_spot_ok(p4):
				extra_spots.append({"x": p4.x, "z": p4.y, "yaw_deg": float((ti2 * 91 + 30) % 360), "h": 9.6 + float(ti2 % 3) * 0.55})
				ti2 += 1
	for hx2 in [-300.0, -240.0, -180.0, -120.0, -60.0, 0.0, 60.0, 120.0, 180.0, 240.0, 300.0]:
		var p5 := Vector2(hx2, -310.5)
		if _mm_tree_spot_ok(p5):
			extra_spots.append({"x": p5.x, "z": p5.y, "yaw_deg": float((ti2 * 53 + 10) % 360), "h": 9.2 + float(ti2 % 3) * 0.5})
			ti2 += 1
	if not extra_spots.is_empty():
		_build_multimesh_tree_group(MDL + "trees/tevy_plane_tree_lod2.glb", "plane", extra_spots, 0.03, false)
		detail_tree_count = extra_spots.size()

	# --- 8) greenbelt hedge dashes around the ring (visual green rhythm between tree groups) ---
	for dz in [-157.2, 157.2]:
		for hx3 in [-142.0, -90.0, -34.0, 34.0, 90.0, 142.0]:
			_hedge_line(hx3 - 7.0, dz + 1.8, hx3 + 7.0, dz + 1.8, 0.65, 0.75)
	for dx in [-166.0, 166.0]:
		for hz3 in [-140.0, -85.0, -30.0, 30.0, 85.0, 140.0]:
			_hedge_line(dx + 1.8, hz3 - 7.0, dx + 1.8, hz3 + 7.0, 0.65, 0.75)


func _build_interiors() -> void:
	var ib = InteriorsScript.new()
	ib.setup(self)
	ib.build()
	interiors = ib


func interior_at(world_pos: Vector3) -> String:
	# returns the interior key whose zone AABB contains world_pos ("" when outdoors)
	for k in interiors_info.keys():
		var rec: Dictionary = interiors_info[k]
		var z: AABB = rec["zone"]
		if z.has_point(world_pos):
			return String(k)
	return ""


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
		night_lamp_mat.emission_energy_multiplier = 1.6 * eff     # v1.0.1 cap (was 3.3)
	if mat_bollard_glow != null:
		mat_bollard_glow.emission_energy_multiplier = 1.45 * eff   # v1.0.1 cap (was 2.4)
	if lamp_glow_mmi != null:
		lamp_glow_mmi.visible = eff > 0.02
	# v1.0.1 — PARK CAFE terrace warm lights (off by day, warm by night)
	for cl in cafe_lights:
		if is_instance_valid(cl):
			cl.light_energy = 1.6 * eff
	for l in lamp_pool:
		if is_instance_valid(l):
			(l as OmniLight3D).light_energy = 2.6 * eff
	var we: float = 0.0
	if f >= 0.18:
		we = lerpf(0.45, 1.45, inv)   # v1.0.1 cap (was 0.55..2.3)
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
	var se: float = 0.0 if f < 0.12 else lerpf(0.35, 1.0, inv)   # v1.0.1: base <= 1.6 × se <= 1.0 -> <= 1.6
	for e in emissive_mats:
		var sm: StandardMaterial3D = e["mat"]
		if is_instance_valid(sm):
			sm.emission_energy_multiplier = minf(float(e["base"]) * se, EmissiveGuard.EMISSION_CAP)
	# v0.7.0 building signs: matte print by day, gentle own-colour backlight at sunset / night
	# (EMISSION_OP_MULTIPLY × the PNG keeps logos / posters sharp instead of blank white — real-device 6064)
	var sgn_e: float = 0.0 if f < 0.12 else lerpf(0.55, 0.95, inv)
	for srec in sign_mats:
		var sg: StandardMaterial3D = srec["mat"]
		if is_instance_valid(sg) and bool(srec.get("tex_ok", false)):
			sg.emission_energy_multiplier = sgn_e
	# v0.8.0 — interior lamps / glass night glow + interior-mapping facade windows
	if interiors != null:
		interiors.apply_night(f)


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


# ===========================================================================
# v0.6.0 — real street detail (crosswalk helpers live in _build_road_markings),
# fire hydrants · mailboxes · pedestrian signals · glowing bollards · Korean direction signs ·
# clipped hedge / flower shrub MultiMesh greenery, and the prop-vs-road clearance audit.
# ===========================================================================

func _register_prop(nm: String, pos: Vector3, half_x: float, half_z: float, yaw_deg: float = 0.0) -> void:
	prop_records.append({"name": nm, "pos": pos, "hx": half_x, "hz": half_z, "yaw": yaw_deg})


func _prop_rect(rec: Dictionary) -> Rect2:
	var hx: float = float(rec["hx"])
	var hz: float = float(rec["hz"])
	var ya: float = deg_to_rad(float(rec.get("yaw", 0.0)))
	var ex: float = absf(cos(ya)) * hx + absf(sin(ya)) * hz
	var ey: float = absf(sin(ya)) * hx + absf(cos(ya)) * hz
	var p: Vector3 = rec["pos"]
	return Rect2(p.x - ex, p.z - ey, ex * 2.0, ey * 2.0)


func _validate_prop_clearance() -> void:
	var bad := 0
	var bad_names: Array = []
	for rec in prop_records:
		var r: Rect2 = _prop_rect(rec)
		var hit := false
		for rr in road_rects:
			if r.intersects((rr as Rect2).grow(0.8)):
				hit = true
				break
		if not hit:
			for cw in crosswalk_rects:
				if r.intersects(cw):
					hit = true
					break
		if hit:
			bad += 1
			if bad_names.size() < 24:
				bad_names.append(String(rec["name"]) + "@(" + str(snappedf(rec["pos"].x, 0.1)) + "," + str(snappedf(rec["pos"].z, 0.1)) + ")")
	road_prop_intrusion_count = bad
	if bad > 0:
		print("[WORLD] road_prop_intruders=", bad, " ", bad_names)
	street_detail["prop_records"] = prop_records.size()


func _build_v060_street_details() -> void:
	# ---- A) clipped hedges + flower shrubs (MultiMesh, CC0 tevy.dev) -------------------------------
	var hedge_spots: Array = []
	for hx in [-88.0, -80.0, -62.0, -54.0, 54.0, 62.0, 80.0, 88.0]:
		hedge_spots.append({"x": hx, "z": -20.9, "yaw_deg": 0.0, "y": SIDEWALK_Y})
		hedge_spots.append({"x": hx, "z": 20.9, "yaw_deg": 0.0, "y": SIDEWALK_Y})
	for hx in [-40.0, -24.0, 24.0, 40.0]:
		hedge_spots.append({"x": hx, "z": -86.6, "yaw_deg": 0.0, "y": SIDEWALK_Y})
	for hx in [-150.0, -138.0, -126.0, 126.0, 138.0, 150.0]:
		hedge_spots.append({"x": hx, "z": 20.9, "yaw_deg": 0.0, "y": SIDEWALK_Y})
		hedge_spots.append({"x": hx, "z": -20.9, "yaw_deg": 0.0, "y": SIDEWALK_Y})
	for hx in [-230.0, -210.0, -190.0, 190.0, 210.0, 230.0]:
		hedge_spots.append({"x": hx, "z": 20.9, "yaw_deg": 0.0, "y": SIDEWALK_Y})
		hedge_spots.append({"x": hx, "z": -20.9, "yaw_deg": 0.0, "y": SIDEWALK_Y})
	var hedge_count: int = _build_simple_multimesh(MDL + "buildings/tevy_clipped_hedge.glb", hedge_spots, 1.25, SIDEWALK_Y, furniture_root, false, 0.0)
	var shrub_total := 0
	var shrub_specs := [
		["tevy_blue_hydrangea.glb", [Vector2(-26.0, -86.0), Vector2(-18.0, -86.0), Vector2(18.0, -86.0), Vector2(26.0, -86.0), Vector2(-52.2, -86.5), Vector2(52.2, -86.5)], 1.1],
		["tevy_lavender_clump.glb", [Vector2(-86.0, -20.0), Vector2(86.0, -20.0), Vector2(-86.0, 20.0), Vector2(86.0, 20.0), Vector2(-24.0, 20.6), Vector2(24.0, 20.6), Vector2(-24.0, 86.2), Vector2(24.0, 86.2)], 0.9],
		["tevy_red_rose_bush.glb", [Vector2(-72.5, -26.0), Vector2(-65.5, -26.0), Vector2(64.0, -91.0), Vector2(76.0, -91.0), Vector2(-40.0, -86.6), Vector2(40.0, -86.6)], 1.15],
	]
	for sp in shrub_specs:
		var spots: Array = []
		for p in sp[1]:
			spots.append({"x": (p as Vector2).x, "z": (p as Vector2).y, "yaw_deg": 0.0, "y": SIDEWALK_Y})
		shrub_total += _build_simple_multimesh(MDL + "buildings/" + String(sp[0]), spots, float(sp[2]), SIDEWALK_Y, furniture_root, false, 0.0)
		shrub_total += spots.size() - 1
	shrub_total += _build_simple_multimesh(MDL + "buildings/tevy_hazel_shrub.glb", [{"x": -15.0, "z": -186.0, "yaw_deg": 0.0, "y": 0.17}, {"x": 15.0, "z": -186.0, "yaw_deg": 90.0, "y": 0.17}], 3.2, 0.17, furniture_root, true, 0.0)
	street_detail["hedges"] = hedge_spots.size()
	street_detail["shrubs"] = shrub_total

	# ---- B) fire hydrants (red) ---------------------------------------------------------------------
	var hyd_pos: Array = [Vector2(26.5, 16.5), Vector2(-26.5, -16.5), Vector2(70.5, 16.5), Vector2(-76.0, -16.6), Vector2(80.5, -16.5), Vector2(-80.5, 16.5), Vector2(51.0, 84.2), Vector2(-51.0, 84.2)]
	var hyd_spots: Array = []
	for hp in hyd_pos:
		hyd_spots.append({"x": hp.x, "z": hp.y, "yaw_deg": 0.0, "y": SIDEWALK_Y})
		_register_prop("hydrant", Vector3(hp.x, SIDEWALK_Y, hp.y), 0.22, 0.22)
	var hyd_n: int = _build_simple_multimesh(MDL + "buildings/tevy_fire_hydrant.glb", hyd_spots, 0.84, SIDEWALK_Y, furniture_root, false, 0.0)
	street_detail["hydrants"] = hyd_pos.size() if hyd_n > 0 else 0

	# ---- C) mailboxes -------------------------------------------------------------------------------
	var mail_spots := [{"x": 52.5, "z": 16.4, "yaw_deg": 0.0, "y": SIDEWALK_Y}, {"x": -52.5, "z": -16.4, "yaw_deg": 180.0, "y": SIDEWALK_Y}, {"x": 12.5, "z": -16.4, "yaw_deg": 180.0, "y": SIDEWALK_Y}, {"x": 362.8, "z": -83.4, "yaw_deg": 180.0, "y": SIDEWALK_Y}]
	for mp in mail_spots:
		_register_prop("mailbox", Vector3(mp["x"], SIDEWALK_Y, mp["z"]), 0.20, 0.30)
	var mail_n: int = _build_simple_multimesh(MDL + "buildings/tevy_mailbox.glb", mail_spots, 1.45, SIDEWALK_Y, furniture_root, false, 0.0)
	street_detail["mailboxes"] = mail_spots.size() if mail_n > 0 else 0

	# ---- D) pedestrian signal poles at the 4 signalised junctions -------------------------------------
	var ws_spots: Array = []
	for xc in CROSS_XS:
		ws_spots.append({"x": xc - 9.4, "z": 16.4, "yaw_deg": 0.0, "y": SIDEWALK_Y})
		ws_spots.append({"x": xc + 9.4, "z": -16.4, "yaw_deg": 180.0, "y": SIDEWALK_Y})
	for wp in ws_spots:
		_register_prop("walk_signal", Vector3(wp["x"], SIDEWALK_Y, wp["z"]), 0.25, 0.36)
	var ws_n: int = _build_simple_multimesh(MDL + "buildings/tevy_walk_signal.glb", ws_spots, 3.05, SIDEWALK_Y, furniture_root, false, 0.0)
	street_detail["walk_signals"] = ws_spots.size() if ws_n > 0 else 0

	# ---- E) Korean direction signs (thin panel on a dark pole) ---------------------------------------
	var dir_defs := [["dir_city", -10.0, 16.4, 0.0], ["dir_hospital", 10.0, 16.4, 0.0], ["dir_fire", 54.0, 16.4, 0.0], ["dir_beach", 0.0, -16.4, 180.0], ["dir_apt", 140.0, 16.4, 0.0], ["dir_police", -54.0, -16.4, 180.0]]
	for dd in dir_defs:
		var dx: float = float(dd[1])
		var dz: float = float(dd[2])
		var dyaw: float = float(dd[3])
		_vbox(Vector3(dx, SIDEWALK_Y + 1.55, dz), Vector3(0.085, 3.1, 0.085), mat_dark_metal, geo_root)
		_add_sign(String(dd[0]), Vector3(dx, SIDEWALK_Y + 2.75, dz), dyaw, Vector2(2.1, 0.62), false)
		_register_prop("dir_sign", Vector3(dx, SIDEWALK_Y, dz), 0.30, 0.30)
	street_detail["direction_signs"] = dir_defs.size()

	# ---- F) night-glowing bollards at park / gate / pier entrances -----------------------------------
	var glow_spots: Array = [Vector3(-6.0, SIDEWALK_Y, -180.4), Vector3(6.0, SIDEWALK_Y, -180.4), Vector3(354.4, SIDEWALK_Y, -83.0), Vector3(369.6, SIDEWALK_Y, -83.0), Vector3(354.4, SIDEWALK_Y, -291.2), Vector3(369.6, SIDEWALK_Y, -291.2), Vector3(-2.4, 0.34, 309.4), Vector3(2.4, 0.34, 309.4), Vector3(-4.6, SIDEWALK_Y, 20.5), Vector3(4.6, SIDEWALK_Y, 20.5), Vector3(357.2, SIDEWALK_Y, -99.6), Vector3(367.0, SIDEWALK_Y, -99.6)]
	# perf: all 12 glowing bollards are two MultiMeshInstance3D nodes (dark body + emissive ring)
	var gb_mesh := CylinderMesh.new()
	gb_mesh.top_radius = 0.085
	gb_mesh.bottom_radius = 0.10
	gb_mesh.height = 0.86
	gb_mesh.radial_segments = 10
	var gr_mesh := CylinderMesh.new()
	gr_mesh.top_radius = 0.093
	gr_mesh.bottom_radius = 0.093
	gr_mesh.height = 0.12
	gr_mesh.radial_segments = 10
	var gmm_b := MultiMesh.new()
	gmm_b.transform_format = MultiMesh.TRANSFORM_3D
	gmm_b.mesh = gb_mesh
	gmm_b.instance_count = glow_spots.size()
	var gmm_r := MultiMesh.new()
	gmm_r.transform_format = MultiMesh.TRANSFORM_3D
	gmm_r.mesh = gr_mesh
	gmm_r.instance_count = glow_spots.size()
	for gi in glow_spots.size():
		var p: Vector3 = glow_spots[gi]
		gmm_b.set_instance_transform(gi, Transform3D(Basis.IDENTITY, Vector3(p.x, p.y + 0.43, p.z)))
		gmm_r.set_instance_transform(gi, Transform3D(Basis.IDENTITY, Vector3(p.x, p.y + 0.70, p.z)))
		_register_prop("glow_bollard", Vector3(p.x, p.y, p.z), 0.13, 0.13)
	var gb_mmi := MultiMeshInstance3D.new()
	gb_mmi.name = "GlowBollardBody"
	gb_mmi.multimesh = gmm_b
	gb_mmi.material_override = mat_dark_metal
	geo_root.add_child(gb_mmi)
	var gr_mmi := MultiMeshInstance3D.new()
	gr_mmi.name = "GlowBollardRing"
	gr_mmi.multimesh = gmm_r
	gr_mmi.material_override = mat_bollard_glow
	gr_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geo_root.add_child(gr_mmi)
	var glow_n: int = glow_spots.size()
	street_detail["glow_bollards"] = glow_n


# ===========================================================================
# v0.7.0 — occlusion culling, contact blob shadows, distance/shadow culling
# ===========================================================================


# ---------------------------------------------------------------------------
# v0.9.0 — ReflectionProbes (Forward Mobile / Vulkan)
# ---------------------------------------------------------------------------
# Three lightweight box-projected probes rendered ONCE (UPDATE_ONCE, shadows off) at load. They sit over
# the three places the user drives most: the downtown fountain plaza before the glass tower, the HELLO MALL
# front plaza, and the beach road / boardwalk. Any clear-coat car body, glass window or glossy trim inside
# a probe box reflects the nearby buildings + golden-hour sky in real time (the HDRI sky stays the fallback
# outside the boxes). No per-frame cost: 3 probes × 6 faces rendered a single time.
const PROBE_DEFS := [
	{"name": "ProbeDowntownPlaza", "kind": "downtown_plaza", "pos": Vector3(0.0, 10.0, -26.0), "size": Vector3(92.0, 40.0, 78.0)},
	{"name": "ProbeHelloMallFront", "kind": "hello_mall_front", "pos": Vector3(-70.0, 10.0, -22.0), "size": Vector3(86.0, 38.0, 72.0)},
	{"name": "ProbeBeachRoad", "kind": "beach_road", "pos": Vector3(0.0, 9.0, 296.0), "size": Vector3(260.0, 34.0, 104.0)},
]


func _clamp_all_emissive() -> void:
	# v1.0.1 — Mobile-Vulkan glow guard: after night lighting is built, NO emissive material anywhere in the
	# world may exceed EmissiveGuard.EMISSION_CAP (1.6). (tevy_walk_signal lamp_hand = 4.0 etc. never pass
	# through _register_emissive_mat when they are baked into a shared MultiMesh mesh.)
	EmissiveGuard.clamp_tree(self, EmissiveGuard.EMISSION_CAP)
	EmissiveGuard.clamp_multimesh_tree(self, EmissiveGuard.EMISSION_CAP)


func _build_reflection_probes() -> void:
	reflection_probes.clear()
	var root := Node3D.new()
	root.name = "ReflectionProbes"
	add_child(root)
	for d in PROBE_DEFS:
		var probe := ReflectionProbe.new()
		probe.name = String(d["name"])
		probe.position = d["pos"]
		probe.size = d["size"]
		probe.origin_offset = Vector3(0.0, 1.5, 0.0)
		probe.box_projection = true
		probe.interior = false
		probe.enable_shadows = false
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.intensity = 1.0
		probe.max_distance = 120.0
		probe.cull_mask = 0xFFFFF
		probe.set_meta("probe_kind", String(d["kind"]))
		root.add_child(probe)
		reflection_probes.append(probe)


func _build_occluders() -> void:
	# BoxOccluder3D behind every sizeable building (core landmarks, HELLO MALL, outer districts, skyline ring).
	# With rendering/occlusion_culling/use_occlusion_culling=true the renderer skips whole building batches that
	# are hidden behind these boxes (real-device frame-rate pass).
	var root := Node3D.new()
	root.name = "Occluders"
	add_child(root)
	var n := 0
	# v0.8.0: the 4 enterable buildings (their cleared occluders) are built FIRST so the 220-node cap can never
	# drop the pulled-back occluder of an interior facade (e.g. 101동 behind the mall / outer districts).
	var ordered: Array = []
	for b in occluder_boxes:
		if bool(b.get("cleared", false)):
			ordered.append(b)
	for b in occluder_boxes:
		if not bool(b.get("cleared", false)):
			ordered.append(b)
	for b in ordered:
		var w: float = float(b["w"])
		var d: float = float(b["d"])
		var h: float = float(b["h"])
		if h < 10.0 or w * d < 70.0 or w < 4.0 or d < 4.0:
			continue
		if n >= 220:
			break
		var oi := OccluderInstance3D.new()
		var bo := BoxOccluder3D.new()
		bo.size = Vector3(w * 0.94, h * 0.95, d * 0.94)
		oi.occluder = bo
		oi.name = "%s_%d" % [String(b.get("kind", "bld")), n]
		var gy: float = float(b.get("gy", SIDEWALK_Y))
		oi.transform = Transform3D(Basis(Vector3.UP, float(b.get("yaw", 0.0))), Vector3(float(b["cx"]), gy + h * 0.5, float(b["cz"])))
		oi.set_meta("occ_kind", String(b.get("kind", "bld")))
		root.add_child(oi)
		n += 1
	occluder_count = n


func _build_blob_shadows() -> void:
	# Soft radial contact-shadow decals (blob shadows) under every tree and street prop — replaces SSAO on the
	# gl_compatibility renderer. One MultiMesh = 1 draw call for all of them; quads sit +0.03 m above the ground
	# (no z-fighting) and are alpha-blended dark navy. Vehicle blobs are a second dynamic MultiMesh in main.gd.
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.03, 0.05, 0.08, 0.50)
	mat.albedo_texture = load(TEX + "blob_shadow.png")
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.render_priority = 1
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.0, 1.0)
	pm.material = mat
	var items: Array = []
	for i in tree_positions.size():
		var tp: Vector3 = tree_positions[i]
		var r: float = float(tree_blob_radii[i]) if i < tree_blob_radii.size() else 2.6
		items.append({"x": tp.x, "y": tp.y + 0.035, "z": tp.z, "r": r * 1.15})
	for pp in prop_blob_spots:
		items.append({"x": float(pp["x"]), "y": float(pp["y"]), "z": float(pp["z"]), "r": float(pp["r"]) * 1.6})
	if items.is_empty():
		blob_shadow_count = 0
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = pm
	mm.instance_count = items.size()
	for i in items.size():
		var it: Dictionary = items[i]
		var r2: float = float(it["r"])
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(r2, 1.0, r2)), Vector3(float(it["x"]), float(it["y"]), float(it["z"]))))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BlobShadows_Static"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 170.0
	mmi.set_meta("blob_shadow", true)
	geo_root.add_child(mmi)
	blob_shadow_mmi = mmi
	blob_shadow_count = items.size()


func _post_optimize_culling() -> void:
	# v0.7.0 frame-rate guard (real-device 6058 "프레임이 좀 떨어지는 문제"):
	#   * small street props / furniture: visibility_range_end 60-80 m + no shadow casting
	#   * lamp poles / thin furniture : 150 m + no shadow casting
	#   * trees & mid furniture       : 210 m, keep shadows
	#   * buildings (non-multimesh)   : 240 m (signs 170 m), keep shadows
	#   * outer districts / ring / tree groves already culled at 280 / 420 / 220 m
	# Only the big buildings, trees and vehicles still cast shadows.
	var culled := 0
	var shadow_off := 0
	# --- Props: all small street furniture ---
	for m in props_root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		var sz: Vector3 = _world_mesh_size(mi)
		var mx: float = maxf(sz.x, maxf(sz.y, sz.z))
		mi.visibility_range_end = 70.0 if mx < 2.4 else 115.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shadow_off += 1
		culled += 1
	# --- Furniture: trees / palms / lamps / benches ---
	for m in furniture_root.find_children("*", "MeshInstance3D", true, false):
		var mi2: MeshInstance3D = m
		if mi2.mesh == null:
			continue
		var sz2: Vector3 = _world_mesh_size(mi2)
		var mx2: float = maxf(sz2.x, maxf(sz2.y, sz2.z))
		var fp: float = sz2.x * sz2.z
		if _near_tree(mi2.global_position.x, mi2.global_position.z) or fp >= 9.0:
			# tree canopy / trunk / palm: farthest outdoor cull, keeps shadows
			mi2.visibility_range_end = 210.0
		elif mx2 < 2.2:
			mi2.visibility_range_end = 70.0
			if mi2.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				shadow_off += 1
		elif fp < 3.0 and mx2 > 3.2:
			# thin tall pole (street lamp / lamp arm) — no shadow, 150 m cull
			mi2.visibility_range_end = 150.0
			if mi2.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				shadow_off += 1
		else:
			mi2.visibility_range_end = 130.0
			if mi2.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				shadow_off += 1
		mi2.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		culled += 1
	# --- Ground slabs / road markings / tree pits: flat ground never needs to cast shadows ---
	for m in geo_root.find_children("*", "MeshInstance3D", true, false):
		var mig: MeshInstance3D = m
		if mig.mesh == null:
			continue
		if mig.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			mig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shadow_off += 1
	# --- Buildings (non-multimesh models, signs, mall parts) ---
	for m in buildings_root.find_children("*", "MeshInstance3D", true, false):
		var mi3: MeshInstance3D = m
		if mi3.mesh == null:
			continue
		var sz3: Vector3 = _world_mesh_size(mi3)
		var mx3: float = maxf(sz3.x, maxf(sz3.y, sz3.z))
		if mx3 < 3.0:
			mi3.visibility_range_end = 170.0
		elif mx3 < 16.0:
			mi3.visibility_range_end = 240.0
		else:
			mi3.visibility_range_end = 300.0
		mi3.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		culled += 1
	culled_mesh_count = culled
	shadow_off_small_count = shadow_off


func _world_mesh_size(mi: MeshInstance3D) -> Vector3:
	var ab: AABB = mi.get_aabb()
	var sc: Vector3 = mi.global_transform.basis.get_scale().abs()
	return Vector3(ab.size.x * sc.x, ab.size.y * sc.y, ab.size.z * sc.z)


func _near_tree(x: float, z: float) -> bool:
	for tp in tree_positions:
		var dx: float = tp.x - x
		var dz: float = tp.z - z
		if dx * dx + dz * dz < 2.6:
			return true
	return false
