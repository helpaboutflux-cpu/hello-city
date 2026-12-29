extends Node3D
# Hello City — Tomorrow Games
# Entry point: builds the world, environment, player, vehicles, police, citizens and HUD.

const WorldBuilderScript = preload("res://scripts/world_builder.gd")
const EnvScript = preload("res://scripts/environment_controller.gd")
const PlayerScript = preload("res://scripts/player.gd")
const VehicleScript = preload("res://scripts/vehicle.gd")
const HeliScript = preload("res://scripts/helicopter.gd")
const OfficerScript = preload("res://scripts/police_officer.gd")
const PedScript = preload("res://scripts/pedestrian.gd")
const TrafficScript = preload("res://scripts/traffic_car.gd")
const HudScript = preload("res://scripts/hud.gd")
const SelfTestScript = preload("res://scripts/selftest.gd")
const SoundManagerScript = preload("res://scripts/sound_manager.gd")
const TrafficLightScript = preload("res://scripts/traffic_light.gd")
const PoliceChaseScript = preload("res://scripts/police_chase.gd")
const MDL := "res://assets/models/"

# v0.6.0 vehicle catalog — 30 garage entries (5 pages × 6) over 16 distinct CC0 tevy.dev GLB models.
# EVERY land vehicle + the helicopter carries its own real door_* pivot (door_FL / door_L / door / …):
# the 15 door-less models from v0.5.0 (Mint police, zuujis sports cars, tevy hatchback/suv/pickup/van/bus/yellow taxi)
# were retired and replaced by 11 new tevy.dev LOD2 models (fire engine, minivan, supercar, classic coupe,
# off-road 4x4, kei van, tow truck, garbage truck, rally car, motorhome, semi truck).
# Colours are all realistic road-car tones — zero neon / hot-pink.
const VEHICLE_CATALOG := [
	{"id": "police_patrol", "name": "순찰차", "kind": "경찰차", "model": "vehicles/police_patrol_tevy.glb", "tint": Color(0, 0, 0, 0), "police": true},
	{"id": "fire_engine", "name": "소방차", "kind": "소방차", "model": "vehicles/tevy_fire_engine.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "ambulance", "name": "앰뷸런스", "kind": "긴급차", "model": "vehicles/tevy_ambulance.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "tow_truck", "name": "견인차", "kind": "견인차", "model": "vehicles/tevy_tow_truck.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "sedan_silver", "name": "패밀리 세단 실버", "kind": "세단", "model": "vehicles/tevy_sedan.glb", "tint": Color(0.62, 0.64, 0.67)},
	{"id": "sedan_navy", "name": "패밀리 세단 네이비", "kind": "세단", "model": "vehicles/tevy_sedan.glb", "tint": Color(0.09, 0.13, 0.25)},
	{"id": "sedan_white", "name": "패밀리 세단 화이트", "kind": "세단", "model": "vehicles/tevy_sedan.glb", "tint": Color(0.84, 0.85, 0.86)},
	{"id": "taxi_city", "name": "도시 택시", "kind": "택시", "model": "vehicles/tevy_taxi.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "classic_cream", "name": "클래식 쿠페 크림", "kind": "클래식", "model": "vehicles/tevy_classic_coupe.glb", "tint": Color(0.86, 0.80, 0.64)},
	{"id": "classic_red", "name": "클래식 쿠페 레드", "kind": "클래식", "model": "vehicles/tevy_classic_coupe.glb", "tint": Color(0.52, 0.10, 0.10)},
	{"id": "muscle_burgundy", "name": "머슬카 버건디", "kind": "머슬카", "model": "vehicles/tevy_muscle.glb", "tint": Color(0.34, 0.08, 0.10)},
	{"id": "muscle_blue", "name": "머슬카 딥블루", "kind": "머슬카", "model": "vehicles/tevy_muscle.glb", "tint": Color(0.10, 0.17, 0.36)},
	{"id": "minivan_white", "name": "패밀리 미니밴 화이트", "kind": "미니밴", "model": "vehicles/tevy_minivan.glb", "tint": Color(0.86, 0.87, 0.88)},
	{"id": "minivan_grey", "name": "패밀리 미니밴 그레이", "kind": "미니밴", "model": "vehicles/tevy_minivan.glb", "tint": Color(0.42, 0.45, 0.49)},
	{"id": "minivan_blue", "name": "패밀리 미니밴 네이비", "kind": "미니밴", "model": "vehicles/tevy_minivan.glb", "tint": Color(0.13, 0.21, 0.37)},
	{"id": "kei_white", "name": "경차 밴 화이트", "kind": "경차", "model": "vehicles/tevy_kei_van.glb", "tint": Color(0.88, 0.88, 0.86)},
	{"id": "kei_green", "name": "경차 밴 딥그린", "kind": "경차", "model": "vehicles/tevy_kei_van.glb", "tint": Color(0.14, 0.27, 0.20)},
	{"id": "kei_yellow", "name": "경차 밴 크림옐로", "kind": "경차", "model": "vehicles/tevy_kei_van.glb", "tint": Color(0.84, 0.76, 0.52)},
	{"id": "offroad_black", "name": "오프로드 4x4 블랙", "kind": "4x4", "model": "vehicles/tevy_offroad_4x4.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "offroad_sand", "name": "오프로드 4x4 샌드", "kind": "4x4", "model": "vehicles/tevy_offroad_4x4.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "offroad_forest", "name": "오프로드 4x4 포레스트", "kind": "4x4", "model": "vehicles/tevy_offroad_4x4.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "supercar_red", "name": "슈퍼카 로쏘", "kind": "슈퍼카", "model": "vehicles/tevy_supercar.glb", "tint": Color(0.60, 0.08, 0.08)},
	{"id": "supercar_yellow", "name": "슈퍼카 옐로", "kind": "슈퍼카", "model": "vehicles/tevy_supercar.glb", "tint": Color(0.86, 0.68, 0.14)},
	{"id": "supercar_silver", "name": "슈퍼카 실버", "kind": "슈퍼카", "model": "vehicles/tevy_supercar.glb", "tint": Color(0.64, 0.67, 0.71)},
	{"id": "rally_blue", "name": "랠리카 블루", "kind": "랠리", "model": "vehicles/tevy_rally_car.glb", "tint": Color(0.14, 0.33, 0.68)},
	{"id": "rally_white", "name": "랠리카 화이트", "kind": "랠리", "model": "vehicles/tevy_rally_car.glb", "tint": Color(0.86, 0.87, 0.88)},
	{"id": "rally_red", "name": "랠리카 레드", "kind": "랠리", "model": "vehicles/tevy_rally_car.glb", "tint": Color(0.66, 0.13, 0.10)},
	{"id": "garbage_truck", "name": "청소차", "kind": "청소차", "model": "vehicles/tevy_garbage_truck.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "motorhome", "name": "캠핑카", "kind": "캠핑카", "model": "vehicles/tevy_motorhome.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "semi_truck", "name": "화물 트럭", "kind": "트럭", "model": "vehicles/tevy_semi_truck.glb", "tint": Color(0, 0, 0, 0)},
]

const QUICK_TRAVEL := {
	"police": {"pos": Vector3(0.0, 0.6, 21.0), "yaw": PI, "name": "경찰서"},
	"park": {"pos": Vector3(0.0, 0.6, -224.0), "yaw": 0.0, "name": "센트럴 파크"},
	"harbor": {"pos": Vector3(0.0, 0.75, 312.0), "yaw": PI, "name": "해변 부두"},
	"rooftop": {"pos": Vector3.ZERO, "yaw": 0.0, "name": "옥상 전망대"},
	# v0.5.0 — landmark quick travel (fire station · hospital · city hall · mall · museum · apartment complex)
	"fire": {"pos": Vector3(70.0, 0.6, 87.0), "yaw": PI, "name": "소방서"},
	"hospital": {"pos": Vector3(0.0, 0.6, 87.5), "yaw": PI, "name": "병원"},
	"city": {"pos": Vector3(0.0, 0.6, -90.0), "yaw": 0.0, "name": "시청"},
	"mall": {"pos": Vector3(-70.0, 0.6, -24.0), "yaw": 0.0, "name": "쇼핑몰"},
	"museum": {"pos": Vector3(70.0, 0.6, -91.0), "yaw": 0.0, "name": "박물관"},
	"apartment": {"pos": Vector3(362.0, 0.6, -75.0), "yaw": 0.0, "name": "아파트 단지"},
}

const CHARACTERS := [
	"characters/citizen_hiker.glb",
	"characters/citizen_cyclist.glb",
	"characters/citizen_road_worker.glb",
	"characters/citizen_dog_walker.glb",
]
const CHARACTERS_HEAVY := "characters/citizen_casual_walker.glb"

var world
var env_ctrl
var player
var hud
var sound
var phone
var vehicles: Array = []
var helicopters: Array = []
var officers: Array = []
var pedestrians: Array = []
var traffic: Array = []
var traffic_board_count: int = 0
var guards: Array = []
var traffic_signals: Array = []
var traffic_signals_enabled: bool = true
var summoned_vehicles: Array = []
var vehicle_catalog: Array = VEHICLE_CATALOG
var headlight_pool: Array = []
var headlight_pool_active: int = 0
var _light_pool_timer: float = 0.0
var _last_night_level: float = -1.0
var quick_travel_count: int = 0
var last_travel_key: String = ""
var summon_count: int = 0
var wanted: int = 0
var heat: float = 0.0
# v0.9.0 — wanted-star-scaled police pursuit director (patrol cars / SUV / roadblocks / officers / heli)
var chase = null
var selftest_running: bool = false
var elevator_uses: int = 0
var ground_respawn_point: Vector3 = Vector3.ZERO
var _tracers: Array = []
var _tracer_mat_cache: Dictionary = {}
# v0.7.0 — headlight light-cone multimesh, vehicle blob-shadow multimesh, explosion shockwave counter
var hcone_mmi: MultiMeshInstance3D
var hcone_mat: ShaderMaterial
var hcone_capacity: int = 220
var hcone_count: int = 0
var vblob_mmi: MultiMeshInstance3D
var vblob_mat: StandardMaterial3D
var vblob_capacity: int = 128
var vblob_count: int = 0
var vehicle_explosion_events: int = 0
# v0.8.0 — walk-in interiors (hospital / mall / museum / apartment lobby / model house)
var current_interior: String = ""
var interior_enter_count: int = 0
var interior_exit_count: int = 0
var interior_toasts: int = 0
const HCONE_LEN := 6.4
const HCONE_TOP_R := 0.16
const HCONE_BOT_R := 1.9
const VEHICLE_BLOB_ALPHA := 0.55


func _ready() -> void:
	_setup_input()
	randomize()

	world = WorldBuilderScript.new()
	world.name = "World"
	add_child(world)
	world.build()

	env_ctrl = EnvScript.new()
	env_ctrl.name = "Environment"
	add_child(env_ctrl)
	env_ctrl.setup(world.night_lights, world)
	env_ctrl.time_changed.connect(_on_time_changed)

	sound = SoundManagerScript.new()
	add_child(sound)
	sound.setup()

	_setup_traffic_signals()
	_setup_headlight_pool()
	_spawn_vehicles()
	_spawn_helicopters()
	_spawn_officers()
	_spawn_pedestrians()
	_spawn_traffic()
	_spawn_player()
	# v0.9.0 — police pursuit director (★1–2 patrol cars + officers, ★3–4 roadblocks + SUV swarm, ★5 helicopter)
	chase = PoliceChaseScript.new()
	add_child(chase)
	chase.setup(self)
	_setup_vehicle_fx()
	if not world.ground_heli_pad.is_zero_approx():
		ground_respawn_point = world.ground_heli_pad + Vector3(0.0, 0.35, 5.5)

	hud = HudScript.new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(self)
	phone = hud.phone
	hud.set_time(env_ctrl.current)
	hud.set_health(player.hp, player.max_hp)
	hud.set_wanted(0)
	hud.set_speed(-1)
	hud.show_title()
	_on_time_changed("day")

	var args := OS.get_cmdline_user_args()
	if args.has("--selftest"):
		selftest_running = true
		var st = SelfTestScript.new()
		st.name = "SelfTest"
		st.main = self
		add_child(st)
	elif not hud.touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT],
		"jump": [KEY_SPACE],
		"interact": [KEY_E, KEY_F],
		"time_toggle": [KEY_T],
		"pause": [KEY_ESCAPE],
		"descend": [KEY_CTRL, KEY_Q],
		"engine_fail": [KEY_K],
	}
	for action in keys.keys():
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	if InputMap.has_action("fire"):
		InputMap.erase_action("fire")
	InputMap.add_action("fire")
	var fire_ev := InputEventMouseButton.new()
	fire_ev.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("fire", fire_ev)
	if InputMap.has_action("aim"):
		InputMap.erase_action("aim")
	InputMap.add_action("aim")
	var aim_ev := InputEventMouseButton.new()
	aim_ev.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("aim", aim_ev)


# ---------------------------------------------------------------------------
# Spawning
# ---------------------------------------------------------------------------

func _setup_traffic_signals() -> void:
	# v0.6.0 Korean integrated signal + street-lamp poles at the two downtown cross-street intersections
	# (x = -40 and x = +40). Every junction gets 4 poles on the sidewalk corners; each pole has a 5.4 m cantilever
	# arm over the carriageway with a horizontal RED / YELLOW / GREEN housing facing the approaching lane,
	# plus a warm LED street-lamp arm at 7.5 m. The 20 s cycle is unchanged (T39).
	var defs := [
		{"c": Vector2(-40.0, 10.5), "box": [-46.0, -34.0, 6.0, 15.0]},
		{"c": Vector2(-40.0, -10.5), "box": [-46.0, -34.0, -15.0, -6.0]},
		{"c": Vector2(40.0, 10.5), "box": [34.0, 46.0, 6.0, 15.0]},
		{"c": Vector2(40.0, -10.5), "box": [34.0, 46.0, -15.0, -6.0]},
	]
	var gy: float = 0.16
	for d in defs:
		var sig = TrafficLightScript.new()
		add_child(sig)
		var bx: Array = d["box"]
		var cx: float = (d["c"] as Vector2).x
		var cz: float = (d["c"] as Vector2).y
		var masts: Array = []
		if cz > 0.0:
			# south carriageway: eastbound E-W traffic — SE corner pole, arm north over the road, lamps face -X
			masts.append({"pos": Vector3(cx + 7.7, gy, 16.55), "axis": "x", "arm": Vector3(0.0, 0.0, -1.0), "face": Vector3(-1.0, 0.0, 0.0)})
			# northbound cross traffic (lane x = cx - 3.2): SW corner pole, arm +X, lamps face -Z
			masts.append({"pos": Vector3(cx - 7.7, gy, 16.55), "axis": "z", "arm": Vector3(1.0, 0.0, 0.0), "face": Vector3(0.0, 0.0, -1.0)})
		else:
			# north carriageway: westbound E-W traffic — NW corner pole, arm south, lamps face +X
			masts.append({"pos": Vector3(cx - 7.7, gy, -16.55), "axis": "x", "arm": Vector3(0.0, 0.0, 1.0), "face": Vector3(1.0, 0.0, 0.0)})
			# southbound cross traffic (lane x = cx + 3.2): NE corner pole, arm -X, lamps face +Z
			masts.append({"pos": Vector3(cx + 7.7, gy, -16.55), "axis": "z", "arm": Vector3(-1.0, 0.0, 0.0), "face": Vector3(0.0, 0.0, 1.0)})
		sig.setup(d["c"], float(bx[0]), float(bx[1]), float(bx[2]), float(bx[3]), masts)
		traffic_signals.append(sig)
func _setup_headlight_pool() -> void:
	# shared pool of 8 SpotLight3D (4 cars × 2 beams, shadow off) — repositioned every 0.25 s to the
	# player's vehicle + nearest 3 vehicles/traffic cars. No per-vehicle spotlight nodes exist.
	for i in 8:
		var sp := SpotLight3D.new()
		sp.name = "HeadBeam_%d" % i
		sp.light_color = Color(1.0, 0.94, 0.82)
		sp.light_energy = 2.4
		sp.spot_range = 30.0
		sp.spot_angle = 32.0
		sp.spot_angle_attenuation = 1.2
		sp.spot_attenuation = 1.0
		sp.shadow_enabled = false
		sp.visible = false
		add_child(sp)
		headlight_pool.append(sp)


func _spawn_vehicle(model_path: String, pos: Vector3, yaw: float, is_player_car: bool = false, opts: Dictionary = {}):
	var v = VehicleScript.new()
	v.is_player_car = is_player_car
	v.position = pos
	v.rotation.y = yaw
	add_child(v)
	v.setup(self, model_path, opts)
	v.snap_to_ground()
	if v.lightbar_red_mat != null:
		v.lightbar_offset = fposmod(absf(v.global_position.x) * 0.173 + absf(v.global_position.z) * 0.117, 1.0)
	if env_ctrl != null:
		v.set_light_night(env_ctrl.night_factor)
	vehicles.append(v)
	return v


func _spawn_vehicles() -> void:
	# 4 police patrol cars (tevy patrol — door-equipped) parked neatly in the station forecourt
	for i in mini(4, world.parked_police_spots.size()):
		var spot: Dictionary = world.parked_police_spots[i]
		var p2: Vector2 = spot["pos"]
		_spawn_vehicle(MDL + "vehicles/police_patrol_tevy.glb", Vector3(p2.x, 0.3, p2.y), deg_to_rad(float(spot["yaw_deg"])), true)

	# v0.6.0 parked fleet — every model is a door-equipped CC0 tevy.dev LOD2 vehicle
	# [catalog id, x, z, yaw]
	var parked := [
		["kei_green", -30.0, 13.0, PI * 0.5], ["taxi_city", 30.0, 13.0, PI * 0.5],
		["rally_blue", -16.0, -13.0, -PI * 0.5], ["supercar_red", 70.0, -71.8, -PI * 0.5],
		["classic_cream", -70.0, 71.8, PI * 0.5],
		["sedan_navy", -70.0, 78.2, PI * 0.5], ["kei_white", -20.0, 78.2, PI * 0.5],
		["offroad_black", 20.0, 78.2, PI * 0.5], ["classic_red", 70.0, 78.2, PI * 0.5],
		["kei_yellow", -70.0, -78.2, -PI * 0.5],
		["sedan_white", -92.0, 322.5, 0.0], ["minivan_grey", -84.0, 322.5, 0.0],
		["rally_white", 110.0, 322.5, PI], ["muscle_burgundy", 118.5, 322.5, PI],
		["supercar_yellow", 158.0, -244.5, PI * 0.5], ["kei_green", 166.0, -244.5, PI * 0.5],
		["minivan_blue", -150.0, -305.0, PI * 0.5], ["sedan_white", -142.0, -305.0, PI * 0.5],
		["offroad_forest", 130.0, -305.0, PI * 0.5],
		# two ambulances parked in front of the hospital emergency forecourt (z 81..91.8)
		["ambulance", -9.0, 86.4, PI * 0.5], ["ambulance", 9.0, 86.4, PI * 0.5],
		# v0.6.0 — TWO boarding-capable fire engines in the fire-station bays (replace the static props)
		["fire_engine", 62.0, 87.4, PI * 0.5], ["fire_engine", 79.0, 87.4, PI * 0.5],
		# large vehicles: side-street parking bays + outer north road shoulder
		["garbage_truck", 80.0, 78.2, PI * 0.5], ["motorhome", -82.0, -78.2, -PI * 0.5],
		["tow_truck", -36.0, 78.2, PI * 0.5], ["semi_truck", 250.0, -304.4, PI * 0.5],
		["muscle_blue", 88.0, 78.2, PI * 0.5],
	]
	for ep in parked:
		var e := catalog_entry(String(ep[0]))
		if e.is_empty():
			continue
		_spawn_vehicle(MDL + String(e["model"]), Vector3(float(ep[1]), 0.4, float(ep[2])), float(ep[3]), false, {
			"tint": e.get("tint", Color(0, 0, 0, 0)), "police": bool(e.get("police", false))})


func _spawn_officers() -> void:
	var routes := [
		[Vector3(6.0, 0.3, 36.5), Vector3(10.8, 0.3, 31.0), Vector3(10.8, 0.3, 25.5), Vector3(1.0, 0.3, 24.2)],
		[Vector3(-11.0, 0.3, 25.0), Vector3(-11.2, 0.3, 36.5), Vector3(-3.2, 0.3, 37.2)],
		[Vector3(-12.0, 0.3, -24.5), Vector3(-23.0, 0.3, -33.0), Vector3(-19.0, 0.3, -56.0), Vector3(0.0, 0.3, -59.0), Vector3(19.0, 0.3, -56.0), Vector3(24.0, 0.3, -35.0), Vector3(-3.0, 0.3, -24.8)],
		[Vector3(54.0, 0.3, -22.0), Vector3(88.0, 0.3, -22.0), Vector3(88.0, 0.3, -66.0), Vector3(54.0, 0.3, -66.0)],
	]
	var starts := [Vector3(-6.5, 0.3, 36.0), Vector3(-9.0, 0.3, 26.0), Vector3(-8.0, 0.3, -25.0), Vector3(60.0, 0.3, -22.5)]
	for i in routes.size():
		var o = OfficerScript.new()
		o.position = starts[i]
		o.rotation.y = PI
		add_child(o)
		o.setup(self, routes[i])
		officers.append(o)

	# Two static Mint police officers on guard at the station entrance (facing the avenue)
	_spawn_mint_guard(Vector3(3.3, 0.16, 37.2), PI)
	_spawn_mint_guard(Vector3(-3.3, 0.16, 37.2), PI)


func _spawn_mint_guard(pos: Vector3, yaw: float) -> void:
	var scn: PackedScene = load(MDL + "characters/police_officer_mint.glb")
	if scn == null:
		return
	var inst: Node3D = scn.instantiate()
	var raw_h := 1.907
	var s := 1.84 / raw_h
	inst.scale = Vector3(s, s, s)
	# raw model is centred vertically: min y ~ -0.958 → lift feet to y = 0
	inst.position = Vector3(0.0, 0.958 * s, 0.0)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	holder.add_child(inst)
	add_child(holder)
	guards.append(holder)


func _spawn_pedestrians() -> void:
	# v0.6.0 — 36 citizens dispersed over the whole city (downtown, mall/civic plaza, hospital/fire, park,
	# apartment complex, boardwalk/beach, outer midtown). 9k-tri models mostly; visibility trimmed to 140 m.
	var y := 0.18
	var defs := []
	# (1) 6 downtown block loops
	defs.append([Vector3(-30.5, y, -22.5), Vector3(30.5, y, -22.5), Vector3(30.5, y, -65.5), Vector3(-30.5, y, -65.5)])
	defs.append([Vector3(30.5, y, 22.5), Vector3(30.5, y, 65.5), Vector3(-30.5, y, 65.5), Vector3(-30.5, y, 22.5)])
	defs.append([Vector3(-90.0, y, -22.5), Vector3(-50.0, y, -22.5), Vector3(-50.0, y, -65.5), Vector3(-90.0, y, -65.5)])
	defs.append([Vector3(50.0, y, 22.5), Vector3(90.0, y, 22.5), Vector3(90.0, y, 65.5), Vector3(50.0, y, 65.5)])
	defs.append([Vector3(50.0, y, -22.5), Vector3(90.0, y, -22.5), Vector3(90.0, y, -65.5), Vector3(50.0, y, -65.5)])
	defs.append([Vector3(-90.0, y, 22.5), Vector3(-50.0, y, 22.5), Vector3(-50.0, y, 65.5), Vector3(-90.0, y, 65.5)])
	# (2) 6 avenue sidewalk strollers (north & south)
	defs.append([Vector3(-140.0, y, -17.6), Vector3(-70.0, y, -17.6), Vector3(-70.0, y, -17.9), Vector3(-140.0, y, -17.9)])
	defs.append([Vector3(20.0, y, -17.6), Vector3(140.0, y, -17.6), Vector3(140.0, y, -17.9), Vector3(20.0, y, -17.9)])
	defs.append([Vector3(-140.0, y, 17.6), Vector3(-60.0, y, 17.6), Vector3(-60.0, y, 17.9), Vector3(-140.0, y, 17.9)])
	defs.append([Vector3(-10.0, y, 17.6), Vector3(60.0, y, 17.6), Vector3(60.0, y, 17.9), Vector3(-10.0, y, 17.9)])
	# (3) mall front / civic plaza / hospital / fire station
	defs.append([Vector3(-48.5, y, -60.0), Vector3(-48.5, y, -28.0), Vector3(-49.5, y, -28.0), Vector3(-49.5, y, -60.0)])
	defs.append([Vector3(-90.0, y, -95.0), Vector3(-50.0, y, -95.0), Vector3(-50.0, y, -94.4), Vector3(-90.0, y, -94.4)])
	defs.append([Vector3(50.0, y, -95.0), Vector3(90.0, y, -95.0), Vector3(90.0, y, -94.4), Vector3(50.0, y, -94.4)])
	defs.append([Vector3(-24.0, y, -88.0), Vector3(24.0, y, -88.0), Vector3(24.0, y, -87.4), Vector3(-24.0, y, -87.4)])
	defs.append([Vector3(-28.0, y, 83.6), Vector3(-14.0, y, 83.6), Vector3(-14.0, y, 83.9), Vector3(-28.0, y, 83.9)])
	defs.append([Vector3(48.0, y, 83.4), Vector3(90.0, y, 83.4), Vector3(90.0, y, 83.7), Vector3(48.0, y, 83.7)])
	# (4) Central Park promenade & cross path
	var py: float = 0.17
	defs.append([Vector3(-270.0, py, -231.0), Vector3(-20.0, py, -231.0), Vector3(-20.0, py, -230.4), Vector3(-270.0, py, -230.4)])
	defs.append([Vector3(20.0, py, -231.0), Vector3(270.0, py, -231.0), Vector3(270.0, py, -230.4), Vector3(20.0, py, -230.4)])
	defs.append([Vector3(1.5, py, -286.0), Vector3(1.5, py, -184.0), Vector3(0.2, py, -184.0), Vector3(0.2, py, -286.0)])
	defs.append([Vector3(-148.5, py, -286.0), Vector3(-148.5, py, -184.0), Vector3(-149.8, py, -184.0), Vector3(-149.8, py, -286.0)])
	# (5) boardwalk & beach
	var by: float = 0.35
	defs.append([Vector3(-390.0, by, 311.5), Vector3(-30.0, by, 311.5), Vector3(-30.0, by, 312.2), Vector3(-390.0, by, 312.2)])
	defs.append([Vector3(30.0, by, 312.2), Vector3(390.0, by, 312.2), Vector3(390.0, by, 311.5), Vector3(30.0, by, 311.5)])
	var sy: float = 0.13
	defs.append([Vector3(20.0, sy, 336.0), Vector3(180.0, sy, 336.0), Vector3(180.0, sy, 336.6), Vector3(20.0, sy, 336.6)])
	# (6) Korean apartment complex — through drive, park walk, gate shops
	var ay: float = 0.17
	defs.append([Vector3(361.5, ay, -282.0), Vector3(361.5, ay, -92.0), Vector3(362.6, ay, -92.0), Vector3(362.6, ay, -282.0)])
	defs.append([Vector3(334.0, ay, -238.0), Vector3(334.0, ay, -138.0), Vector3(333.0, ay, -138.0), Vector3(333.0, ay, -238.0)])
	defs.append([Vector3(326.0, ay, -82.0), Vector3(398.0, ay, -82.0), Vector3(398.0, ay, -81.4), Vector3(326.0, ay, -81.4)])
	defs.append([Vector3(325.0, ay, -287.6), Vector3(405.0, ay, -287.6), Vector3(405.0, ay, -287.0), Vector3(325.0, ay, -287.0)])
	# (7) outer midtown frontage strollers along the avenue sidewalks (east & west)
	defs.append([Vector3(200.0, y, -17.6), Vector3(285.0, y, -17.6), Vector3(285.0, y, -17.9), Vector3(200.0, y, -17.9)])
	defs.append([Vector3(200.0, y, 17.6), Vector3(285.0, y, 17.6), Vector3(285.0, y, 17.9), Vector3(200.0, y, 17.9)])
	# ===== v0.8.0 — denser city-wide citizens (50 routes): interiors + every district =====
	var iy: float = 0.33          # interior floor top (0.16 + 0.14) + 0.03
	var my_ := -20.9
	# (8) HELLO MALL atrium lobby (inside) + mall front plaza
	defs.append([Vector3(-77.0, iy, -28.0), Vector3(-63.0, iy, -28.0), Vector3(-63.0, iy, -28.4), Vector3(-77.0, iy, -28.4)])
	defs.append([Vector3(-88.0, y, my_), Vector3(-52.0, y, my_), Vector3(-52.0, y, my_ - 0.4), Vector3(-88.0, y, my_ - 0.4)])
	# (9) hospital emergency lobby (inside) + hospital forecourt sidewalks
	defs.append([Vector3(6.0, iy, 86.3), Vector3(-6.0, iy, 86.3), Vector3(-6.0, iy, 86.7), Vector3(6.0, iy, 86.7)])
	defs.append([Vector3(-40.0, y, 83.1), Vector3(-16.0, y, 83.1), Vector3(-16.0, y, 83.5), Vector3(-40.0, y, 83.5)])
	defs.append([Vector3(16.0, y, 83.1), Vector3(40.0, y, 83.1), Vector3(40.0, y, 83.5), Vector3(16.0, y, 83.5)])
	# (10) museum exhibition hall (inside) + museum plaza
	defs.append([Vector3(62.5, iy, -92.6), Vector3(75.5, iy, -92.6), Vector3(75.5, iy, -92.2), Vector3(62.5, iy, -92.2)])
	defs.append([Vector3(57.0, y, -89.3), Vector3(83.0, y, -89.3), Vector3(83.0, y, -89.7), Vector3(57.0, y, -89.7)])
	# (11) apartment: 101 lobby (inside), model house living room (inside), playground, park cross path, community plaza, east garden
	defs.append([Vector3(333.0, iy, -243.2), Vector3(339.0, iy, -243.2), Vector3(339.0, iy, -243.6), Vector3(333.0, iy, -243.6)])
	defs.append([Vector3(375.5, iy, -189.0), Vector3(375.5, iy, -184.0), Vector3(375.9, iy, -184.0), Vector3(375.9, iy, -189.0)])
	defs.append([Vector3(368.0, ay, -204.0), Vector3(398.0, ay, -204.0), Vector3(398.0, ay, -203.6), Vector3(368.0, ay, -203.6)])
	defs.append([Vector3(314.5, ay, -179.5), Vector3(353.0, ay, -179.5), Vector3(353.0, ay, -179.9), Vector3(314.5, ay, -179.9)])
	defs.append([Vector3(374.0, ay, -145.0), Vector3(406.0, ay, -145.0), Vector3(406.0, ay, -145.4), Vector3(374.0, ay, -145.4)])
	defs.append([Vector3(402.0, ay, -236.0), Vector3(402.0, ay, -180.0), Vector3(402.4, ay, -180.0), Vector3(402.4, ay, -236.0)])
	# (12) boardwalk centre gap, pier, east beach
	defs.append([Vector3(-26.0, by, 311.8), Vector3(26.0, by, 311.8), Vector3(26.0, by, 312.2), Vector3(-26.0, by, 312.2)])
	defs.append([Vector3(1.6, 0.35, 410.0), Vector3(1.6, 0.35, 330.0), Vector3(1.2, 0.35, 330.0), Vector3(1.2, 0.35, 410.0)])
	defs.append([Vector3(200.0, 0.13, 340.0), Vector3(320.0, 0.13, 340.0), Vector3(320.0, 0.13, 340.6), Vector3(200.0, 0.13, 340.6)])
	# (13) outer west midtown avenue sidewalks + inner avenue gaps
	defs.append([Vector3(-285.0, y, -17.6), Vector3(-200.0, y, -17.6), Vector3(-200.0, y, -17.9), Vector3(-285.0, y, -17.9)])
	defs.append([Vector3(-285.0, y, 17.6), Vector3(-200.0, y, 17.6), Vector3(-200.0, y, 17.9), Vector3(-285.0, y, 17.9)])
	defs.append([Vector3(-66.0, y, -17.6), Vector3(-14.0, y, -17.6), Vector3(-14.0, y, -17.9), Vector3(-66.0, y, -17.9)])
	defs.append([Vector3(62.0, y, -17.6), Vector3(102.0, y, -17.6), Vector3(102.0, y, -17.9), Vector3(62.0, y, -17.9)])
	defs.append([Vector3(100.0, y, 17.6), Vector3(140.0, y, 17.6), Vector3(140.0, y, 17.9), Vector3(100.0, y, 17.9)])
	defs.append([Vector3(-190.0, y, -17.6), Vector3(-142.0, y, -17.6), Vector3(-142.0, y, -17.9), Vector3(-190.0, y, -17.9)])

	for i in defs.size():
		var route: Array = defs[i]
		var p = PedScript.new()
		add_child(p)
		# v0.8.0: low-poly 9k-tri citizens everywhere (heavy 28k walker only at two legacy indices)
		var model_path: String = MDL + (CHARACTERS_HEAVY if (i == 3 or i == 23) else CHARACTERS[i % CHARACTERS.size()])
		p.setup(model_path, route, 1.05 + float(i % 4) * 0.14, i + 7)
		if route.size() > 1:
			var a: Vector3 = route[0]
			var b: Vector3 = route[1]
			p.global_position = a.lerp(b, 0.2 + 0.15 * float(i % 4))
			p.idx = 1
			p._home = a
		# mobile 60 fps guard: pedestrians cull at 105 m (95-115 m band) and never cast shadows
		for mi in p.find_children("*", "MeshInstance3D", true, false):
			var pmi: MeshInstance3D = mi
			pmi.visibility_range_end = 105.0
			pmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pedestrians.append(p)


const TRAFFIC_DEFS := [
	# v0.6.0: 30 ambient NPC traffic cars (all door-equipped tevy.dev LOD2 models, realistic colours).
	# Indices 0..17 keep the v0.4 lanes/limits so T22 / T27 / T39 stay valid; 18..25 = Hello Ring loop,
	# 26..27 = coastal westbound + outer lane, 28..29 = outer N-S boulevard in front of the apartment complex.
	# [catalog id, axis, lane, dir, speed, start_t, limit_lo, limit_hi]
	["sedan_silver", "x", 8.7, 1.0, 9.5, 0.15, 0.0, 0.0],
	["offroad_black", "x", -8.7, -1.0, 8.6, 0.62, 0.0, 0.0],
	["kei_white", "z", -43.2, 1.0, 8.0, 0.30, 0.0, 0.0],
	["minivan_grey", "z", -36.8, -1.0, 7.6, 0.75, 0.0, 0.0],
	["minivan_white", "x", 303.4, 1.0, 11.5, 0.12, -410.0, 410.0],
	["sedan_navy", "x", 296.6, -1.0, 10.8, 0.58, -410.0, 410.0],
	["kei_green", "x", 173.6, 1.0, 9.2, 0.24, -181.0, 181.0],
	["taxi_city", "z", -43.2, 1.0, 8.4, 0.72, 0.0, 0.0],
	["muscle_burgundy", "x", 8.7, 1.0, 9.0, 0.70, 0.0, 0.0],
	["sedan_white", "x", -8.7, -1.0, 8.2, 0.20, 0.0, 0.0],
	["rally_blue", "z", -36.8, -1.0, 8.8, 0.15, 0.0, 0.0],
	["offroad_sand", "z", 36.8, 1.0, 8.6, 0.40, 0.0, 0.0],
	["sedan_silver", "z", 43.2, -1.0, 8.0, 0.85, 0.0, 0.0],
	["minivan_blue", "x", 303.4, 1.0, 10.5, 0.62, -410.0, 410.0],
	["kei_yellow", "x", 296.6, -1.0, 11.0, 0.05, -410.0, 410.0],
	["offroad_forest", "x", 173.6, 1.0, 9.8, 0.70, -181.0, 181.0],
	["sedan_navy", "x", 166.4, -1.0, 9.0, 0.35, -181.0, 181.0],
	["motorhome", "z", 296.8, 1.0, 10.0, 0.25, -296.0, 296.0],
	# Hello Ring loop (18..25)
	["minivan_white", "x", 174.2, 1.0, 10.4, 0.18, -181.0, 181.0],
	["rally_white", "x", 165.8, -1.0, 10.0, 0.58, -181.0, 181.0],
	["classic_cream", "x", -174.2, -1.0, 10.2, 0.35, -181.0, 181.0],
	["supercar_red", "x", -165.8, 1.0, 10.8, 0.80, -181.0, 181.0],
	["offroad_black", "z", 181.2, 1.0, 9.8, 0.22, -176.0, 176.0],
	["kei_white", "z", 188.8, -1.0, 9.4, 0.66, -176.0, 176.0],
	["sedan_white", "z", -181.2, -1.0, 10.2, 0.12, -176.0, 176.0],
	["taxi_city", "z", -188.8, 1.0, 9.6, 0.48, -176.0, 176.0],
	# v0.6.0: 28 cars (coastal already has 4 lanes from indices 4/5/13/14)
	# outer N-S boulevard x ~ 300 (async) in front of the apartment complex (26..27)
	["minivan_grey", "z", 296.6, -1.0, 10.4, 0.40, -292.0, 292.0],
	["supercar_silver", "z", 303.2, 1.0, 10.6, 0.72, -292.0, 292.0],
]


func _spawn_traffic_car(d: Array, idx: int, start_t_override: float = -1.0):
	var e := catalog_entry(String(d[0]))
	if e.is_empty():
		return null
	var t = TrafficScript.new()
	add_child(t)
	var st: float = float(d[5]) if start_t_override < 0.0 else start_t_override
	t.setup(self, MDL + String(e["model"]), d[1], d[2], d[3], d[4], st, idx, d[6], d[7], e.get("tint", Color(0, 0, 0, 0)))
	return t


func _spawn_traffic() -> void:
	for i in TRAFFIC_DEFS.size():
		var t = _spawn_traffic_car(TRAFFIC_DEFS[i], i)
		if t != null:
			traffic.append(t)


func _board_traffic_car(tc) -> void:
	# v0.6.0 — NPC traffic car boarding (swap): stop the NPC car, spawn a drivable Vehicle with the same model /
	# colour / position / heading, replay the door open-close animation & sound, add wanted +1, and put a fresh
	# NPC car on the same route far away so the traffic density stays the same.
	if player == null or tc == null or not is_instance_valid(tc):
		return
	if player.driving != null or player.piloting != null or player.enter_pending != null or player.dead:
		return
	var e := {}
	for ce in vehicle_catalog:
		if MDL + String(ce["model"]) == tc.model_path_s:
			if e.is_empty():
				e = ce
			if ce.get("tint", Color(0, 0, 0, 0)) == tc.tint_c:
				e = ce
				break
	if e.is_empty():
		return
	var pos: Vector3 = tc.global_position
	var yaw: float = tc.rotation.y
	var carry: float = clampf(tc.cur_speed, 0.0, 5.0)
	var old_idx: int = tc.car_index
	var veh = _spawn_vehicle(MDL + String(e["model"]), pos + Vector3(0.0, 0.25, 0.0), yaw, false, {
		"tint": e.get("tint", Color(0, 0, 0, 0)), "police": bool(e.get("police", false))})
	if veh == null:
		return
	veh.vel_fwd = carry
	veh.heading = yaw
	traffic.erase(tc)
	# density kept: fresh NPC car on the same route, placed as far from the player as the route allows
	if old_idx >= 0 and old_idx < TRAFFIC_DEFS.size():
		var d = TRAFFIC_DEFS[old_idx]
		var lo: float = float(d[6]) if float(d[7]) > float(d[6]) else -182.0
		var hi: float = float(d[7]) if float(d[7]) > float(d[6]) else 182.0
		if float(d[6]) == 0.0 and float(d[7]) == 0.0:
			if String(d[1]) == "z":
				lo = -128.0
				hi = 128.0
		var best_t := 0.9
		var best_d := -1.0
		for ct in [0.08, 0.3, 0.55, 0.8, 0.93]:
			var cpos: Vector3
			if String(d[1]) == "x":
				cpos = Vector3(lerpf(lo, hi, float(ct)), 0.05, float(d[2]))
			else:
				cpos = Vector3(float(d[2]), 0.05, lerpf(lo, hi, float(ct)))
			var dd: float = cpos.distance_to(player.global_position)
			if dd > best_d:
				best_d = dd
				best_t = float(ct)
		var nt = _spawn_traffic_car(d, old_idx, best_t)
		if nt != null:
			traffic.append(nt)
	traffic_board_count += 1
	tc.queue_free()
	add_wanted(1)
	player.in_vehicle_cooldown = 0.0
	player._enter_vehicle(veh)


func _spawn_helicopters() -> void:
	# 1) parked on the 60 m glass landmark rooftop helipad
	if not world.roof_info.is_empty() and world.roof_info.has("pad_center"):
		var rp: Vector3 = world.roof_info["pad_center"]
		_spawn_helicopter(Vector3(rp.x, float(world.roof_info["deck_y"]) + 0.07, rp.z), float(world.roof_info.get("pad_yaw", 0.0)))
	# 2) ground-level helipad on the plaza (easy to find on foot)
	if not world.ground_heli_pad.is_zero_approx():
		_spawn_helicopter(Vector3(world.ground_heli_pad.x, world.ground_heli_pad.y + 0.05, world.ground_heli_pad.z), world.ground_pad_yaw)


func _spawn_helicopter(pad_pos: Vector3, pad_yaw: float):
	var h = HeliScript.new()
	h.name = "Helicopter"
	add_child(h)
	h.setup(self, MDL + "vehicles/helicopter_light.glb", pad_pos, pad_yaw)
	helicopters.append(h)
	return h


func _spawn_player() -> void:
	player = PlayerScript.new()
	player.name = "Player"
	player.position = Vector3(-8.0, 0.5, 23.5)
	player.rotation.y = PI
	add_child(player)
	player.setup(self)


# ---------------------------------------------------------------------------
# Interaction: vehicles, helicopters, rooftop elevators
# ---------------------------------------------------------------------------

func _find_interact() -> Dictionary:
	var best := {"kind": "", "target": null, "prompt": "", "label": "탑승", "dist": 9999.0}
	if player == null or player.dead:
		return best
	var pos: Vector3 = player.global_position
	# nearest car (existing helper uses horizontal distance)
	var veh = get_nearest_vehicle(pos, 3.6)
	if veh != null:
		var dv: Vector3 = veh.global_position - pos
		dv.y = 0.0
		best = {"kind": "vehicle", "target": veh, "prompt": "탑승 · E", "label": "탑승", "dist": dv.length()}
	# v0.6.0 — boardable NPC traffic cars (within 4.5 m, beat any far vehicle)
	if float(best["dist"]) > 4.5 or best["kind"] == "":
		var tc_best = null
		var tc_d := 4.5
		for tc in traffic:
			if not is_instance_valid(tc) or tc.get_meta("boarding", false):
				continue
			var dtc: Vector3 = tc.global_position - pos
			dtc.y = 0.0
			if dtc.length() < tc_d and absf(tc.global_position.y - pos.y) < 2.5:
				tc_d = dtc.length()
				tc_best = tc
		if tc_best != null and tc_d < float(best["dist"]):
			best = {"kind": "traffic", "target": tc_best, "prompt": "탑승 · E", "label": "탑승", "dist": tc_d}
	# parked helicopters
	for h in helicopters:
		if not is_instance_valid(h) or h.state != 0:
			continue
		var dh: Vector3 = h.global_position - pos
		var dy: float = absf(dh.y)
		dh.y = 0.0
		if dh.length() < 5.2 and dy < 4.0 and dh.length() < float(best["dist"]):
			best = {"kind": "heli", "target": h, "prompt": "탑승 · E", "label": "탑승", "dist": dh.length()}
	# rooftop elevator zones (ground door + roof return hut)
	if not world.roof_info.is_empty():
		if world.roof_info.has("elevator_ground"):
			var eg: Vector3 = world.roof_info["elevator_ground"]
			var dg: Vector3 = eg - pos
			if Vector2(dg.x, dg.z).length() < 2.4 and absf(dg.y) < 3.0 and Vector2(dg.x, dg.z).length() < float(best["dist"]):
				best = {"kind": "elev_up", "target": null, "prompt": "옥상 · E", "label": "옥상", "dist": Vector2(dg.x, dg.z).length()}
		if world.roof_info.has("elevator_roof"):
			var er: Vector3 = world.roof_info["elevator_roof"]
			var dr: Vector3 = er - pos
			if Vector2(dr.x, dr.z).length() < 2.4 and absf(dr.y) < 3.5 and Vector2(dr.x, dr.z).length() < float(best["dist"]):
				best = {"kind": "elev_down", "target": null, "prompt": "1층 · E", "label": "1층", "dist": Vector2(dr.x, dr.z).length()}
	# v0.8.0 — enterable interiors: E at the doorway (walking straight through the open glass door also works)
	if not world.interiors_info.is_empty():
		var cur_in: String = world.interior_at(pos)
		if cur_in != "":
			var rec: Dictionary = world.interiors_info[cur_in]
			var din: Vector3 = rec["door_in"]
			var ddx: float = pos.x - din.x
			var ddz: float = pos.z - din.z
			var dd_in: float = Vector2(ddx, ddz).length()
			if dd_in < 2.4 and absf(pos.y - float(rec["floor_y"])) < 2.8 and dd_in < float(best["dist"]):
				best = {"kind": "interior_exit", "target": cur_in, "prompt": "나가기 · E", "label": "나가기", "dist": dd_in}
		else:
			for k in world.interiors_info.keys():
				var rec2: Dictionary = world.interiors_info[k]
				var dout: Vector3 = rec2["door_out"]
				var ddx2: float = pos.x - dout.x
				var ddz2: float = pos.z - dout.z
				var dd_out: float = Vector2(ddx2, ddz2).length()
				if dd_out < 2.8 and absf(pos.y - float(rec2["floor_y"])) < 2.9 and dd_out < float(best["dist"]):
					best = {"kind": "interior_enter", "target": String(k), "prompt": "들어가기 · E", "label": "들어가기", "dist": dd_out}
	return best


func handle_interact(p) -> void:
	if p == null:
		return
	if p.piloting != null:
		var h = p.piloting
		if h.state == 0 or h.is_on_ground():
			p._exit_helicopter(h)
		return
	if p.driving != null:
		if bool(p.driving.get("is_flipped")) and not bool(p.driving.get("recovering")) and p.driving.has_method("recover_upright"):
			p.driving.recover_upright()
			return
		p._exit_vehicle()
		return
	if p.dead or p.enter_pending != null or p.exit_pending:
		return
	var it := _find_interact()
	match String(it["kind"]):
		"vehicle":
			p._enter_vehicle(it["target"])
		"traffic":
			_board_traffic_car(it["target"])
		"heli":
			p._enter_helicopter(it["target"])
		"elev_up":
			use_elevator(true)
		"elev_down":
			use_elevator(false)
		"interior_enter":
			enter_interior(String(it["target"]))
		"interior_exit":
			exit_interior()


func use_elevator(up: bool) -> void:
	if player == null or world.roof_info.is_empty():
		return
	if player.driving != null or player.piloting != null or player.dead:
		return
	elevator_uses += 1
	var dest: Vector3 = world.roof_info["elevator_roof"] if up else world.roof_info["elevator_ground"]
	var target_yaw: float = 0.0 if up else PI
	if hud != null:
		hud.fade_teleport(func(): _elevator_teleport(dest, target_yaw))
	else:
		_elevator_teleport(dest, target_yaw)


func _elevator_teleport(dest: Vector3, target_yaw: float) -> void:
	if player == null:
		return
	player.global_position = dest + Vector3(0.0, 0.15, 0.0)
	player.velocity = Vector3.ZERO
	player.yaw = target_yaw
	player.rotation.y = target_yaw
	player.pitch = -0.22
	if player.cam_pivot != null:
		player.cam_pivot.global_position = player.global_position + Vector3(0.0, 1.55, 0.0)
	if hud != null:
		hud.show_toast("옥상 헬기장" if dest.y > 30.0 else "1층 광장", 1.4)


# ---------------------------------------------------------------------------
# v0.8.0 — interior entry / exit (E button / touch button) + indoor state
# ---------------------------------------------------------------------------

func enter_interior(key: String) -> bool:
	if player == null or world.interiors_info.is_empty() or not world.interiors_info.has(key):
		return false
	if player.driving != null or player.piloting != null or player.dead:
		return false
	interior_enter_count += 1
	var rec: Dictionary = world.interiors_info[key]
	var dest: Vector3 = (rec["spawn_in"] as Vector3) + Vector3(0.0, 0.16, 0.0)
	var yaw_t: float = float(rec["spawn_in_yaw"])
	if hud != null:
		hud.fade_teleport(func(): _interior_teleport(key, dest, yaw_t))
	else:
		_interior_teleport(key, dest, yaw_t)
	return true


func exit_interior() -> bool:
	var key: String = current_interior
	if key == "":
		if player != null:
			key = world.interior_at(player.global_position)
	if key == "" or world.interiors_info.is_empty() or not world.interiors_info.has(key):
		return false
	if player == null or player.driving != null or player.piloting != null or player.dead:
		return false
	interior_exit_count += 1
	var rec: Dictionary = world.interiors_info[key]
	var dest: Vector3 = (rec["spawn_out"] as Vector3) + Vector3(0.0, 0.18, 0.0)
	var yaw_t: float = float(rec["spawn_out_yaw"])
	if hud != null:
		hud.fade_teleport(func(): _interior_teleport("", dest, yaw_t))
	else:
		_interior_teleport("", dest, yaw_t)
	return true


func _interior_teleport(key: String, dest: Vector3, yaw_t: float) -> void:
	if player == null:
		return
	player.global_position = dest
	player.velocity = Vector3.ZERO
	player.yaw = yaw_t
	player.rotation.y = yaw_t
	player.pitch = -0.16
	if player.cam_pivot != null:
		player.cam_pivot.global_position = dest + Vector3(0.0, 1.55, 0.0)
	_set_current_interior(key)


func _set_current_interior(key: String) -> void:
	if key == current_interior:
		return
	current_interior = key
	if player != null and player.has_method("set_indoor"):
		player.set_indoor(key != "")
	if key != "" and world != null and world.interiors_info.has(key):
		interior_toasts += 1
		if hud != null:
			hud.show_toast("실내 · " + String(world.interiors_info[key]["name"]), 1.9)


func on_player_entered_helicopter(_h) -> void:
	if hud != null:
		hud.set_flight_mode(true)
		hud.set_enter_button_label("하차")
		hud.set_interact("하차 · E")
		hud.show_toast("W/S 전후 · A/D 회전 · Space 상승 · Shift 하강 · K 엔진고장", 3.0)


func on_player_exited_helicopter(_h) -> void:
	if hud != null:
		hud.set_flight_mode(false)
		hud.set_enter_button_label("탑승")


func on_helicopter_exploded(_h, _pos: Vector3) -> void:
	pass


# ---------------------------------------------------------------------------
# Game systems
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_sync_vehicle_lights()
	_update_headlight_pool(delta)
	_update_vehicle_fx()
	if sound != null:
		sound.update_from_game(self)
	# Wanted heat decay
	if wanted > 0:
		heat -= delta
		if heat <= 0.0:
			wanted -= 1
			heat = 16.0 if wanted > 0 else 0.0
			if hud != null:
				hud.set_wanted(wanted)
			if chase != null:
				chase.on_wanted_changed()
	# HUD speed & prompts
	if hud != null and player != null:
		if player.piloting != null:
			var h = player.piloting
			hud.set_flight_mode(true)
			hud.set_speed(-1)
			hud.set_altitude(h.altitude_m(), h.speed_kmh())
			hud.set_interact("하차 · E" if h.is_on_ground() else "착륙 후 하차")
			hud.set_enter_button_label("하차")
		elif player.driving != null:
			hud.set_flight_mode(false)
			hud.set_altitude(-1.0, 0.0)
			var kmh: float = player.driving.speed_kmh()
			hud.set_speed(kmh)
			hud.set_speed_fx(kmh)
			var flipped: bool = bool(player.driving.get("is_flipped")) and not bool(player.driving.get("recovering"))
			hud.set_interact("복구 · E" if flipped else "하차 · E")
			hud.set_enter_button_label("복구" if flipped else "하차")
		else:
			hud.set_flight_mode(false)
			hud.set_altitude(-1.0, 0.0)
			hud.set_speed(-1)
			hud.set_speed_fx(0.0)
			if not player.dead:
				var it := _find_interact()
				if String(it["kind"]) != "":
					hud.set_interact(String(it["prompt"]))
					hud.set_enter_button_label(String(it["label"]))
				else:
					hud.set_interact("")
					hud.set_enter_button_label("탑승")
			else:
				hud.set_interact("")
	# v0.8.0 — interior zone tracking (walk-in, quick travel, teleport all update the indoor state)
	if world != null and player != null and not world.interiors_info.is_empty():
		var in_key := ""
		if not player.dead and player.driving == null and player.piloting == null:
			in_key = world.interior_at(player.global_position)
		_set_current_interior(in_key)
	# Tracers
	var i := _tracers.size() - 1
	while i >= 0:
		_tracers[i]["t"] -= delta
		if _tracers[i]["t"] <= 0.0:
			var n: Node3D = _tracers[i]["node"]
			if is_instance_valid(n):
				n.queue_free()
			_tracers.remove_at(i)
		i -= 1


func _unhandled_input(event: InputEvent) -> void:
	if selftest_running:
		return
	if event.is_action_pressed("time_toggle"):
		env_ctrl.cycle()


func _on_time_changed(preset: String) -> void:
	if hud != null:
		hud.set_time(preset)
	_last_night_level = -1.0   # force _sync_vehicle_lights() to push the new env_ctrl.night_factor
	if sound != null and sound.muted:
		pass


func catalog_entry(cid: String) -> Dictionary:
	for e in vehicle_catalog:
		if String(e["id"]) == cid:
			return e
	return {}


func clear_wanted() -> void:
	wanted = 0
	heat = 0.0
	if hud != null:
		hud.set_wanted(0)
	for o in officers:
		if is_instance_valid(o):
			o.reset_to_home()
	if chase != null:
		chase.cleanup_all()


func quick_travel(key: String) -> bool:
	if player == null or player.dead or not QUICK_TRAVEL.has(key):
		return false
	var info: Dictionary = QUICK_TRAVEL[key]
	var dest: Vector3 = info["pos"]
	if key == "rooftop":
		if world.roof_info.is_empty() or not world.roof_info.has("elevator_roof"):
			return false
		dest = (world.roof_info["elevator_roof"] as Vector3) + Vector3(0.0, 0.15, 0.0)
	# safe dismount first: car exit / grounded helicopter exit / airborne helicopter is set back on its pad
	if player.driving != null:
		player._exit_vehicle(true)
	if player.piloting != null:
		var h = player.piloting
		if h.is_on_ground() and h.state == 1:
			player._exit_helicopter(h, true)
		else:
			player.piloting = null
			h.reset_to_pad()
			player.collision_layer = player.LAYER_PLAYER
			player.collision_mask = player.LAYER_WORLD
			player.rig.visible = true
			player.velocity = Vector3.ZERO
			player.in_vehicle_cooldown = 0.5
			if player.cam != null:
				player.cam.make_current()
			on_player_exited_helicopter(h)
	quick_travel_count += 1
	last_travel_key = key
	if hud != null:
		hud.fade_teleport(func(): _apply_quick_travel(dest, float(info["yaw"]), String(info["name"])))
	else:
		_apply_quick_travel(dest, float(info["yaw"]), String(info["name"]))
	return true


func _apply_quick_travel(dest: Vector3, target_yaw: float, label: String) -> void:
	if player == null:
		return
	player.global_position = dest
	player.velocity = Vector3.ZERO
	player.yaw = target_yaw
	player.rotation.y = target_yaw
	player.pitch = -0.18
	if player.cam_pivot != null:
		player.cam_pivot.global_position = player.global_position + Vector3(0.0, 1.55, 0.0)
	if hud != null:
		hud.show_toast(label, 1.5)


func _summon_spot_clear(cand: Vector3, fwd: Vector3) -> bool:
	if player == null:
		return false
	var space := get_world_3d().direct_space_state
	var from := Vector3(cand.x, cand.y + 3.0, cand.z)
	var to := Vector3(cand.x, cand.y - 3.0, cand.z)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	if (hit["normal"] as Vector3).y < 0.80:
		return false
	if absf(float(hit["position"].y) - player.global_position.y) > 2.5:
		return false
	# obstacle check ahead of the candidate spot
	var o_from := cand + Vector3(0.0, 1.0, 0.0)
	var o_to := o_from + fwd * 3.2
	var q2 := PhysicsRayQueryParameters3D.create(o_from, o_to, 1)
	if not space.intersect_ray(q2).is_empty():
		return false
	for v in vehicles:
		if is_instance_valid(v):
			var dv: Vector3 = v.global_position - cand
			if Vector2(dv.x, dv.z).length() < 3.7:
				return false
	for t in traffic:
		if is_instance_valid(t):
			var dt: Vector3 = t.global_position - cand
			if Vector2(dt.x, dt.z).length() < 4.2:
				return false
	return true


func _find_summon_spot() -> Dictionary:
	if player == null:
		return {}
	var pyaw: float = player.yaw
	var fwd := Vector3(-sin(pyaw), 0.0, -cos(pyaw))
	var right := Vector3(cos(pyaw), 0.0, -sin(pyaw))
	var origin: Vector3 = player.global_position
	for d in [7.5, 12.0, 9.5, 5.5]:
		for lat in [0.0, 3.4, -3.4, 6.8, -6.8]:
			var cand: Vector3 = origin + fwd * float(d) + right * float(lat)
			cand = Vector3(cand.x, origin.y, cand.z)
			if _summon_spot_clear(cand, fwd):
				return {"pos": cand + Vector3(0.0, 0.45, 0.0), "yaw": pyaw + PI}
	var fb: Vector3 = origin + fwd * 7.5
	return {"pos": Vector3(fb.x, origin.y + 0.5, fb.z), "yaw": pyaw + PI}


func summon_vehicle(cid: String):
	var e := catalog_entry(cid)
	if e.is_empty() or player == null:
		return null
	var spot := _find_summon_spot()
	if spot.is_empty():
		return null
	var v = _spawn_vehicle(MDL + String(e["model"]), spot["pos"], float(spot["yaw"]), false, {
		"tint": e.get("tint", Color(0, 0, 0, 0)), "police": bool(e.get("police", false))})
	summoned_vehicles.append(v)
	while summoned_vehicles.size() > 3:
		var old = summoned_vehicles.pop_front()
		if is_instance_valid(old):
			if player != null and player.driving == old:
				player._exit_vehicle(true)
			vehicles.erase(old)
			old.queue_free()
	summon_count += 1
	return v


func _sync_vehicle_lights() -> void:
	var lvl: float = env_ctrl.night_factor if env_ctrl != null else 0.0
	if absf(lvl - _last_night_level) < 0.004:
		return
	_last_night_level = lvl
	for v in vehicles:
		if is_instance_valid(v):
			v.set_light_night(lvl)
	for t in traffic:
		if is_instance_valid(t):
			t.set_light_night(lvl)
	for sig in traffic_signals:
		if is_instance_valid(sig) and sig.has_method("set_night"):
			sig.set_night(lvl)


func _update_headlight_pool(delta: float) -> void:
	_light_pool_timer -= delta
	if _light_pool_timer > 0.0:
		return
	_light_pool_timer = 0.25
	var on: bool = env_ctrl != null and env_ctrl.night_factor > 0.18
	if not on:
		for sp in headlight_pool:
			sp.visible = false
		headlight_pool_active = 0
		return
	var focus: Vector3 = player.global_position if player != null else Vector3.ZERO
	var chosen: Array = []
	if player != null and player.driving != null and is_instance_valid(player.driving):
		chosen.append(player.driving)
	var cands: Array = []
	for v in vehicles:
		if not is_instance_valid(v) or (player != null and v == player.driving):
			continue
		cands.append([v, v.global_position.distance_to(focus)])
	for t in traffic:
		if is_instance_valid(t):
			cands.append([t, t.global_position.distance_to(focus)])
	cands.sort_custom(func(a, b): return float(a[1]) < float(b[1]))
	for c in cands:
		if chosen.size() >= 4:
			break
		if float(c[1]) < 95.0:
			chosen.append(c[0])
	var idx := 0
	for car in chosen:
		for side in [-1.0, 1.0]:
			if idx >= headlight_pool.size() or idx >= 8:
				break
			var sp: SpotLight3D = headlight_pool[idx]
			sp.global_transform = car.headlight_local_xform(side)
			sp.light_energy = 2.4
			sp.visible = true
			idx += 1
	for j in range(idx, headlight_pool.size()):
		var sp2: SpotLight3D = headlight_pool[j]
		sp2.visible = false
		sp2.light_energy = 0.0
	headlight_pool_active = idx


func add_wanted(n: int) -> void:
	if player != null and player.dead:
		return
	wanted = clampi(wanted + n, 0, 5)
	heat = 28.0
	if hud != null:
		hud.set_wanted(wanted)
	if chase != null:
		chase.on_wanted_changed()


func get_nearest_vehicle(pos: Vector3, max_dist: float):
	var best = null
	var best_d := max_dist
	for v in vehicles:
		if not is_instance_valid(v):
			continue
		var d: Vector3 = v.global_position - pos
		d.y = 0.0
		if d.length() < best_d:
			best_d = d.length()
			best = v
	return best


func on_player_entered_vehicle(veh) -> void:
	if hud != null:
		hud.set_interact("하차 · E")
		hud.set_enter_button_label("하차")
		veh.set_light_night(env_ctrl.night_factor if env_ctrl != null else 0.0)


func on_player_exited_vehicle(_veh) -> void:
	if hud != null:
		hud.set_enter_button_label("탑승")


func on_player_died() -> void:
	wanted = 0
	heat = 0.0
	if hud != null:
		hud.set_wanted(0)
		hud.cancel_attack()
	for o in officers:
		if is_instance_valid(o):
			o.reset_to_home()
	if chase != null:
		chase.cleanup_all()


func spawn_tracer(from: Vector3, to: Vector3, color: Color = Color(1, 0.85, 0.5)) -> void:
	var d: Vector3 = to - from
	var dist := d.length()
	if dist < 0.6:
		return
	var key := color.to_html(false)
	var mat: StandardMaterial3D
	if _tracer_mat_cache.has(key):
		mat = _tracer_mat_cache[key]
	else:
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.5
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_tracer_mat_cache[key] = mat
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 0.03, dist)
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var mid: Vector3 = (from + to) * 0.5
	mi.global_transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), mid)
	_tracers.append({"node": mi, "t": 0.07})


# ---------------------------------------------------------------------------
# v0.7.0 — headlight light cones (additive volumetric look), vehicle blob shadows,
#          explosion shockwave
# ---------------------------------------------------------------------------

func _setup_vehicle_fx() -> void:
	# ---- headlight light cones: one additive cone per headlamp, all in a single MultiMesh (1 draw call) ----
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 cone_color : source_color = vec4(1.0, 0.92, 0.76, 1.0);
	// v1.0.1 — subtle additive beam (intensity 0.22, was 0.62): at sunset the old cone read as a pale plastic
	// cone in front of every car (5638 s05). Formula max alpha ~ 0.13, and the cones only show at NIGHT.
uniform float intensity = 0.22;
void fragment() {
	float vf = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.5);
	float fade = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.35);
	float a = intensity * (0.10 + 0.32 * vf + 0.18 * fade) * (0.15 + 0.85 * fade);
	ALBEDO = cone_color.rgb * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
	hcone_mat = ShaderMaterial.new()
	hcone_mat.shader = sh
	hcone_mat.set_shader_parameter("cone_color", Color(1.0, 0.92, 0.76))
	hcone_mat.set_shader_parameter("intensity", 0.22)
	var cone := CylinderMesh.new()
	cone.top_radius = HCONE_TOP_R
	cone.bottom_radius = HCONE_BOT_R
	cone.height = HCONE_LEN
	cone.radial_segments = 10
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	cone.material = hcone_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cone
	mm.instance_count = hcone_capacity
	var zero := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -100.0, 0.0))
	for i in hcone_capacity:
		mm.set_instance_transform(i, zero)
	hcone_mmi = MultiMeshInstance3D.new()
	hcone_mmi.name = "HeadlightCones"
	hcone_mmi.multimesh = mm
	hcone_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hcone_mmi.custom_aabb = AABB(Vector3(-700.0, -60.0, -700.0), Vector3(1400.0, 320.0, 1400.0))
	hcone_mmi.visibility_range_end = 120.0
	add_child(hcone_mmi)

	# ---- vehicle contact shadows (blob shadows) under every vehicle / traffic car: 1 dynamic MultiMesh ----
	vblob_mat = StandardMaterial3D.new()
	vblob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vblob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vblob_mat.albedo_color = Color(0.02, 0.035, 0.06, VEHICLE_BLOB_ALPHA)
	vblob_mat.albedo_texture = load("res://assets/textures/blob_shadow.png")
	vblob_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	vblob_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	vblob_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	vblob_mat.render_priority = 1
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.0, 1.0)
	pm.material = vblob_mat
	var mm2 := MultiMesh.new()
	mm2.transform_format = MultiMesh.TRANSFORM_3D
	mm2.mesh = pm
	mm2.instance_count = vblob_capacity
	for i in vblob_capacity:
		mm2.set_instance_transform(i, zero)
	vblob_mmi = MultiMeshInstance3D.new()
	vblob_mmi.name = "VehicleBlobShadows"
	vblob_mmi.multimesh = mm2
	vblob_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vblob_mmi.custom_aabb = AABB(Vector3(-700.0, -20.0, -700.0), Vector3(1400.0, 80.0, 1400.0))
	add_child(vblob_mmi)


func _all_fx_cars() -> Array:
	var out: Array = []
	for v in vehicles:
		if is_instance_valid(v):
			out.append(v)
	for t in traffic:
		if is_instance_valid(t):
			out.append(t)
	return out


func _update_vehicle_fx() -> void:
	if hcone_mmi == null or vblob_mmi == null:
		return
	var cars := _all_fx_cars()
	# v1.0.1 — cones only at NIGHT (night_factor > 0.6; sunset is 0.35): at sunset they looked like white cones
	# in front of parked cars / police forecourt (5638 s05 "하얀 덩어리" = parked police cars' cones).
	var night_on: bool = env_ctrl != null and env_ctrl.night_factor > 0.6
	var zero := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -100.0, 0.0))
	var hmm: MultiMesh = hcone_mmi.multimesh
	var vmm: MultiMesh = vblob_mmi.multimesh
	var hi := 0
	var vi := 0
	var cone_local := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, -(HCONE_LEN * 0.5 + 0.1)))
	for car in cars:
		var destroyed: bool = bool(car.get("destroyed"))
		# ---- blob shadow ----
		if vi < vblob_capacity:
			if destroyed:
				vmm.set_instance_transform(vi, zero)
			else:
				var yaw: float = car.rotation.y
				var sx: float = float(car.width) * 1.65
				var sz: float = float(car.length) * 1.18
				var b := Basis(Vector3.UP, yaw).scaled(Vector3(sx, 1.0, sz))
				var p: Vector3 = car.global_position + Vector3(0.0, 0.04, 0.0)
				vmm.set_instance_transform(vi, Transform3D(b, p))
			vi += 1
		# ---- headlight cones (night / sunset only) ----
		for side in [-1.0, 1.0]:
			if hi < hcone_capacity:
				if night_on and not destroyed:
					var xf: Transform3D = car.headlight_local_xform(side)
					hmm.set_instance_transform(hi, xf * cone_local)
				else:
					hmm.set_instance_transform(hi, zero)
				hi += 1
	while hi < hcone_capacity:
		hmm.set_instance_transform(hi, zero)
		hi += 1
	while vi < vblob_capacity:
		vmm.set_instance_transform(vi, zero)
		vi += 1
	hcone_count = cars.size() * 2
	vblob_count = cars.size()
	hcone_mmi.visible = night_on
	vblob_mmi.visible = true


func on_vehicle_exploded(veh) -> void:
	# v0.7.0 explosion shockwave: nearby cars are blown away + damaged, people within the blast are knocked down
	vehicle_explosion_events += 1
	if veh == null or not is_instance_valid(veh):
		return
	var pos: Vector3 = veh.global_position
	var radius := 8.0
	for v in vehicles:
		if not is_instance_valid(v) or v == veh:
			continue
		var d: Vector3 = v.global_position - pos
		d.y = 0.0
		if d.length() > radius:
			continue
		var dir: Vector3 = d.normalized() if d.length() > 0.05 else Vector3(1.0, 0.0, 0.0)
		var fall: float = clampf(1.0 - d.length() / radius, 0.0, 1.0)
		v.apply_impact(dir * (9.0 * fall + 3.0), 0.0, 14.0 * fall + 4.0)
	for t in traffic:
		if not is_instance_valid(t):
			continue
		var d2: Vector3 = t.global_position - pos
		d2.y = 0.0
		if d2.length() > radius:
			continue
		var dir2: Vector3 = d2.normalized() if d2.length() > 0.05 else Vector3(1.0, 0.0, 0.0)
		var fall2: float = clampf(1.0 - d2.length() / radius, 0.0, 1.0)
		t.apply_impact(dir2 * (8.0 * fall2 + 2.5), 0.0, 12.0 * fall2 + 3.0)
	for p in pedestrians:
		if not is_instance_valid(p) or p.down:
			continue
		var d3: Vector3 = p.global_position - pos
		d3.y = 0.0
		if d3.length() < radius:
			p.take_damage(999.0, pos, veh)
			p.hit_by_car_count += 1
			p.knock_vel = (d3.normalized() if d3.length() > 0.05 else Vector3(1.0, 0.0, 0.0)) * 8.0 * clampf(1.0 - d3.length() / radius, 0.2, 1.0)
	for o in officers:
		if not is_instance_valid(o) or o.state == 3:
			continue
		var d4: Vector3 = o.global_position - pos
		d4.y = 0.0
		if d4.length() < radius:
			o.take_damage(220.0, pos, veh)
	if player != null and not player.dead and player.piloting == null and player.driving != veh:
		var dp: Vector3 = player.global_position - pos
		if dp.length() < radius:
			var fallp: float = clampf(1.0 - dp.length() / radius, 0.0, 1.0)
			player.shake_camera(0.7 + 0.5 * fallp)
			if player.driving == null:
				player.take_damage(22.0 * fallp)
