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
const MDL := "res://assets/models/"

# v0.4.0 vehicle catalog — 24 garage entries over 20 distinct GLB models:
#   4 police (Mint ×3 + tevy patrol), 10 new CC0 tevy.dev vehicles (LOD2, metric scale),
#   6 CC0 sports cars. `tint` swaps the tevy `paint` material to a realistic body colour.
const VEHICLE_CATALOG := [
	{"id": "police_bw", "name": "경찰차 흑백", "kind": "경찰차", "model": "vehicles/police_bw.glb", "tint": Color(0, 0, 0, 0), "police": true},
	{"id": "police_suv", "name": "경찰 SUV", "kind": "경찰차", "model": "vehicles/police_suv.glb", "tint": Color(0, 0, 0, 0), "police": true},
	{"id": "police_patrol", "name": "순찰차", "kind": "경찰차", "model": "vehicles/police_patrol_tevy.glb", "tint": Color(0, 0, 0, 0), "police": true},
	{"id": "police_future", "name": "미래형 경찰차", "kind": "경찰차", "model": "vehicles/police_futuristic.glb", "tint": Color(0, 0, 0, 0), "police": true},
	{"id": "sedan_silver", "name": "패밀리 세단 실버", "kind": "세단", "model": "vehicles/tevy_sedan.glb", "tint": Color(0.62, 0.64, 0.67)},
	{"id": "sedan_navy", "name": "패밀리 세단 네이비", "kind": "세단", "model": "vehicles/tevy_sedan.glb", "tint": Color(0.09, 0.13, 0.25)},
	{"id": "sedan_white", "name": "패밀리 세단 화이트", "kind": "세단", "model": "vehicles/tevy_sedan.glb", "tint": Color(0.84, 0.85, 0.86)},
	{"id": "hatch_white", "name": "해치백 화이트", "kind": "해치백", "model": "vehicles/tevy_hatchback.glb", "tint": Color(0.84, 0.85, 0.86)},
	{"id": "hatch_green", "name": "해치백 딥그린", "kind": "해치백", "model": "vehicles/tevy_hatchback.glb", "tint": Color(0.10, 0.22, 0.16)},
	{"id": "suv_black", "name": "SUV 블랙", "kind": "SUV", "model": "vehicles/tevy_suv.glb", "tint": Color(0.06, 0.065, 0.07)},
	{"id": "suv_beige", "name": "SUV 베이지", "kind": "SUV", "model": "vehicles/tevy_suv.glb", "tint": Color(0.68, 0.62, 0.52)},
	{"id": "taxi_yellow", "name": "옐로 택시", "kind": "택시", "model": "vehicles/tevy_taxi_yellow.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "taxi_city", "name": "도시 택시", "kind": "택시", "model": "vehicles/tevy_taxi.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "van_delivery", "name": "배달 밴", "kind": "밴", "model": "vehicles/tevy_van.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "pickup", "name": "픽업트럭", "kind": "픽업", "model": "vehicles/tevy_pickup.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "muscle_burgundy", "name": "머슬카 버건디", "kind": "머슬카", "model": "vehicles/tevy_muscle.glb", "tint": Color(0.34, 0.08, 0.10)},
	{"id": "bus_city", "name": "시내버스", "kind": "버스", "model": "vehicles/tevy_bus.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "ambulance", "name": "앰뷸런스", "kind": "긴급차", "model": "vehicles/tevy_ambulance.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "sports_bluehour", "name": "스포츠카 블루아워", "kind": "스포츠카", "model": "vehicles/sports_bluehour.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "sports_broadside", "name": "스포츠카 브로드사이드", "kind": "스포츠카", "model": "vehicles/sports_broadside.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "sports_longnote", "name": "스포츠카 롱노트", "kind": "스포츠카", "model": "vehicles/sports_longnote.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "sports_quickstep", "name": "스포츠카 퀵스텝", "kind": "스포츠카", "model": "vehicles/sports_quickstep.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "sports_skipjack", "name": "스포츠카 스킵잭", "kind": "스포츠카", "model": "vehicles/sports_skipjack.glb", "tint": Color(0, 0, 0, 0)},
	{"id": "sports_windshift", "name": "스포츠카 윈드시프트", "kind": "스포츠카", "model": "vehicles/sports_windshift.glb", "tint": Color(0, 0, 0, 0)},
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
	"mall": {"pos": Vector3(-53.0, 0.6, -44.0), "yaw": PI * 0.5, "name": "쇼핑몰"},
	"museum": {"pos": Vector3(70.0, 0.6, -91.0), "yaw": 0.0, "name": "박물관"},
	"apartment": {"pos": Vector3(362.0, 0.6, -75.0), "yaw": 0.0, "name": "아파트 단지"},
}

const CHARACTERS := [
	"characters/citizen_hiker.glb",
	"characters/citizen_cyclist.glb",
	"characters/citizen_road_worker.glb",
	"characters/citizen_casual_walker.glb",
	"characters/citizen_dog_walker.glb",
]
const SPORTS := [
	"vehicles/sports_bluehour.glb",
	"vehicles/sports_broadside.glb",
	"vehicles/sports_longnote.glb",
	"vehicles/sports_quickstep.glb",
	"vehicles/sports_skipjack.glb",
	"vehicles/sports_windshift.glb",
]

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
var selftest_running: bool = false
var elevator_uses: int = 0
var ground_respawn_point: Vector3 = Vector3.ZERO
var _tracers: Array = []
var _tracer_mat_cache: Dictionary = {}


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
	# 4 working signals at the two downtown cross-street intersections (x = -40 and x = +40)
	# where the E-W avenue lanes (z = ±8.7) cross the N-S cross-street lanes (x = ∓43.2 / ∓36.8).
	var defs := [
		{"c": Vector2(-40.0, 10.5), "box": [-46.0, -34.0, 6.0, 15.0], "ma": Vector3(-47.2, 0.16, 16.4), "ax": "x", "mb": Vector3(-32.8, 0.18, 4.6), "bz": "z"},
		{"c": Vector2(-40.0, -10.5), "box": [-46.0, -34.0, -15.0, -6.0], "ma": Vector3(-47.2, 0.18, -4.6), "ax": "x", "mb": Vector3(-32.8, 0.16, -16.4), "bz": "z"},
		{"c": Vector2(40.0, 10.5), "box": [34.0, 46.0, 6.0, 15.0], "ma": Vector3(32.8, 0.16, 16.4), "ax": "x", "mb": Vector3(47.2, 0.18, 4.6), "bz": "z"},
		{"c": Vector2(40.0, -10.5), "box": [34.0, 46.0, -15.0, -6.0], "ma": Vector3(32.8, 0.18, -4.6), "ax": "x", "mb": Vector3(47.2, 0.16, -16.4), "bz": "z"},
	]
	for d in defs:
		var sig = TrafficLightScript.new()
		add_child(sig)
		var bx: Array = d["box"]
		var masts := [
			{"pos": d["ma"], "axis": String(d["ax"])},
			{"pos": d["mb"], "axis": String(d["bz"])},
		]
		sig.setup(d["c"], float(bx[0]), float(bx[1]), float(bx[2]), float(bx[3]), masts)
		traffic_signals.append(sig)


func _setup_headlight_pool() -> void:
	# shared pool of 8 SpotLight3D (4 cars × 2 beams, shadow off) — repositioned every 0.25 s to the
	# player's vehicle + nearest 3 vehicles/traffic cars. No per-vehicle spotlight nodes exist.
	for i in 8:
		var sp := SpotLight3D.new()
		sp.name = "HeadBeam_%d" % i
		sp.light_color = Color(1.0, 0.94, 0.82)
		sp.light_energy = 3.2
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
	# 4 police vehicles parked neatly in the station forecourt, nose toward the avenue
	var police_models := [
		"vehicles/police_bw.glb",
		"vehicles/police_suv.glb",
		"vehicles/police_patrol_tevy.glb",
		"vehicles/police_futuristic.glb",
	]
	for i in mini(police_models.size(), world.parked_police_spots.size()):
		var spot: Dictionary = world.parked_police_spots[i]
		var p2: Vector2 = spot["pos"]
		_spawn_vehicle(MDL + police_models[i], Vector3(p2.x, 0.3, p2.y), deg_to_rad(float(spot["yaw_deg"])), true)

	# Parked general cars (CC0 zuujis sports cars) along the curbs
	var parked := [
		[Vector3(-58.0, 0.1, 13.0), PI * 0.5],
		[Vector3(60.0, 0.1, 13.0), PI * 0.5],
		[Vector3(-16.0, 0.1, -13.0), -PI * 0.5],
		[Vector3(70.0, 0.1, -71.8), -PI * 0.5],
		[Vector3(-70.0, 0.1, 71.8), PI * 0.5],
		[Vector3(76.0, 0.1, 13.0), PI * 0.5],
	]
	for i in parked.size():
		_spawn_vehicle(MDL + SPORTS[i % SPORTS.size()], parked[i][0], parked[i][1], false)

	# v0.4.0 — new CC0 tevy.dev vehicles parked around downtown curbs, park, beach and residential roads
	# [catalog id, x, z, yaw]
	var extra_parked := [
		["sedan_silver", -70.0, 78.2, PI * 0.5], ["hatch_white", -20.0, 78.2, PI * 0.5],
		["suv_black", 20.0, 78.2, PI * 0.5], ["taxi_yellow", 70.0, 78.2, PI * 0.5],
		["van_delivery", -70.0, -78.2, -PI * 0.5], ["pickup", 70.0, -78.2, -PI * 0.5],
		["sedan_navy", -92.0, 322.5, 0.0], ["suv_beige", -84.0, 322.5, 0.0],
		["hatch_green", 110.0, 322.5, PI], ["muscle_burgundy", 118.5, 322.5, PI],
		["sedan_white", 158.0, -244.5, PI * 0.5], ["hatch_green", 166.0, -244.5, PI * 0.5],
		["hatch_white", -150.0, -305.0, PI * 0.5], ["sedan_white", -142.0, -305.0, PI * 0.5],
		["suv_black", 130.0, -305.0, PI * 0.5],
		# v0.5.0 — two ambulances parked in front of the new hospital emergency forecourt (z 81..91.8)
		["ambulance", -9.0, 86.4, PI * 0.5], ["ambulance", 9.0, 86.4, PI * 0.5],
	]
	for ep in extra_parked:
		var e := catalog_entry(String(ep[0]))
		if e.is_empty():
			continue
		_spawn_vehicle(MDL + String(e["model"]), Vector3(float(ep[1]), 0.4, float(ep[2])), float(ep[3]), false, {
			"tint": e.get("tint", Color(0, 0, 0, 0)), "police": bool(e.get("police", false))})
	# v0.5.0 — two tevy.dev fire engines (LOD2, 10.5 m) parked in the fire-station forecourt bays
	for fx in [62.0, 79.0]:
		_spawn_vehicle(MDL + "buildings/tevy_fire_engine.glb", Vector3(fx, 0.35, 87.2), PI * 0.5, false)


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
	var y := 0.18
	var loops := [
		[Vector3(-30.5, y, -22.5), Vector3(30.5, y, -22.5), Vector3(30.5, y, -65.5), Vector3(-30.5, y, -65.5)],
		[Vector3(30.5, y, 22.5), Vector3(30.5, y, 65.5), Vector3(-30.5, y, 65.5), Vector3(-30.5, y, 22.5)],
		[Vector3(-90.0, y, -22.5), Vector3(-50.0, y, -22.5), Vector3(-50.0, y, -65.5), Vector3(-90.0, y, -65.5)],
		[Vector3(50.0, y, 22.5), Vector3(90.0, y, 22.5), Vector3(90.0, y, 65.5), Vector3(50.0, y, 65.5)],
		[Vector3(50.0, y, -22.5), Vector3(90.0, y, -22.5), Vector3(90.0, y, -65.5), Vector3(50.0, y, -65.5)],
		[Vector3(-90.0, y, 22.5), Vector3(-50.0, y, 22.5), Vector3(-50.0, y, 65.5), Vector3(-90.0, y, 65.5)],
		# avenue sidewalk strollers
		[Vector3(-58.0, y, -17.0), Vector3(58.0, y, -17.0), Vector3(58.0, y, -17.2), Vector3(-58.0, y, -17.2)],
		[Vector3(58.0, y, 17.0), Vector3(-58.0, y, 17.0), Vector3(-58.0, y, 17.2), Vector3(58.0, y, 17.2)],
	]
	var starts := [Vector3(-30.5, y, -40.0), Vector3(30.5, y, 40.0), Vector3(-70.0, y, -22.5), Vector3(70.0, y, 22.5), Vector3(70.0, y, -22.5), Vector3(-70.0, y, 22.5), Vector3(-50.0, y, -17.0), Vector3(50.0, y, 17.0)]
	for i in loops.size():
		var p = PedScript.new()
		add_child(p)
		p.position = starts[i]
		p.setup(MDL + CHARACTERS[i % CHARACTERS.size()], loops[i], 1.15 + float(i % 3) * 0.12, i + 7)
		# start partway along the loop edge
		if loops[i].size() > 1:
			var a: Vector3 = loops[i][0]
			var b: Vector3 = loops[i][1]
			p.global_position = a.lerp(b, 0.25 + 0.1 * float(i % 4))
			p.idx = 1
		pedestrians.append(p)


func _spawn_traffic() -> void:
	# v0.4.0: 18 ambient traffic cars across the city — 10 new CC0 tevy.dev models with realistic
	# colours (sedan / hatchback / SUV / taxi / van / pickup / muscle / bus) + the core lanes,
	# Coastal Blvd, Hello Ring loop, cross street +40 and the outer north-south boulevard.
	# Indices 0..6 keep the original v0.3 lanes/limits so T22/T27 stay valid.
	# [catalog id, axis, lane, dir, speed, start_t, limit_lo, limit_hi]
	var defs := [
		["sedan_silver", "x", 8.7, 1.0, 9.5, 0.15, 0.0, 0.0],
		["suv_black", "x", -8.7, -1.0, 8.6, 0.62, 0.0, 0.0],
		["hatch_white", "z", -43.2, 1.0, 8.0, 0.30, 0.0, 0.0],
		["taxi_yellow", "z", -36.8, -1.0, 7.6, 0.75, 0.0, 0.0],
		["van_delivery", "x", 303.4, 1.0, 11.5, 0.12, -410.0, 410.0],
		["sedan_navy", "x", 296.6, -1.0, 10.8, 0.58, -410.0, 410.0],
		["hatch_green", "x", 173.6, 1.0, 9.2, 0.24, -181.0, 181.0],
		["taxi_city", "z", -43.2, 1.0, 8.4, 0.72, 0.0, 0.0],
		["muscle_burgundy", "x", 8.7, 1.0, 9.0, 0.70, 0.0, 0.0],
		["sedan_white", "x", -8.7, -1.0, 8.2, 0.20, 0.0, 0.0],
		["pickup", "z", -36.8, -1.0, 8.8, 0.15, 0.0, 0.0],
		["suv_beige", "z", 36.8, 1.0, 8.6, 0.40, 0.0, 0.0],
		["sedan_silver", "z", 43.2, -1.0, 8.0, 0.85, 0.0, 0.0],
		["van_delivery", "x", 303.4, 1.0, 10.5, 0.62, -410.0, 410.0],
		["hatch_white", "x", 296.6, -1.0, 11.0, 0.05, -410.0, 410.0],
		["suv_black", "x", 173.6, 1.0, 9.8, 0.70, -181.0, 181.0],
		["sedan_navy", "x", 166.4, -1.0, 9.0, 0.35, -181.0, 181.0],
		["bus_city", "z", 296.8, 1.0, 10.0, 0.25, -296.0, 296.0],
	]
	for i in defs.size():
		var d = defs[i]
		var e := catalog_entry(String(d[0]))
		if e.is_empty():
			continue
		var t = TrafficScript.new()
		add_child(t)
		t.setup(self, MDL + String(e["model"]), d[1], d[2], d[3], d[4], d[5], i, d[6], d[7], e.get("tint", Color(0, 0, 0, 0)))
		traffic.append(t)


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
		p._exit_vehicle()
		return
	if p.dead:
		return
	var it := _find_interact()
	match String(it["kind"]):
		"vehicle":
			p._enter_vehicle(it["target"])
		"heli":
			p._enter_helicopter(it["target"])
		"elev_up":
			use_elevator(true)
		"elev_down":
			use_elevator(false)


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
			hud.set_speed(player.driving.speed_kmh())
			hud.set_interact("하차 · E")
			hud.set_enter_button_label("하차")
		else:
			hud.set_flight_mode(false)
			hud.set_altitude(-1.0, 0.0)
			hud.set_speed(-1)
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
		player._exit_vehicle()
	if player.piloting != null:
		var h = player.piloting
		if h.is_on_ground() and h.state == 1:
			player._exit_helicopter(h)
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
				player._exit_vehicle()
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
			sp.light_energy = 3.2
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
		mat.emission_energy_multiplier = 3.0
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
