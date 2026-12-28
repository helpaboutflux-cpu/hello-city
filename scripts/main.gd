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
const MDL := "res://assets/models/"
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
var vehicles: Array = []
var helicopters: Array = []
var officers: Array = []
var pedestrians: Array = []
var traffic: Array = []
var guards: Array = []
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

func _spawn_vehicle(model_path: String, pos: Vector3, yaw: float, is_player_car: bool = false):
	var v = VehicleScript.new()
	v.is_player_car = is_player_car
	v.position = pos
	v.rotation.y = yaw
	add_child(v)
	v.setup(self, model_path)
	v.snap_to_ground()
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
	# 4 core ambient traffic cars (avenue + cross street) and 3 v0.3 cars covering the expanded map:
	# Coastal Blvd (east + west) and the Hello Ring south loop.
	var defs := [
		[SPORTS[0], "x", 8.7, 1.0, 9.5, 0.15],
		[SPORTS[1], "x", -8.7, -1.0, 8.6, 0.62],
		[SPORTS[2], "z", -43.2, 1.0, 8.0, 0.30],
		[SPORTS[3], "z", -36.8, -1.0, 7.6, 0.75],
		[SPORTS[4], "x", 303.4, 1.0, 11.5, 0.12, -410.0, 410.0],
		[SPORTS[5], "x", 296.6, -1.0, 10.8, 0.58, -410.0, 410.0],
		[SPORTS[0], "x", 173.6, 1.0, 9.2, 0.24, -181.0, 181.0],
	]
	for i in defs.size():
		var d = defs[i]
		var t = TrafficScript.new()
		add_child(t)
		if d.size() >= 8:
			t.setup(self, MDL + d[0], d[1], d[2], d[3], d[4], d[5], i, d[6], d[7])
		else:
			t.setup(self, MDL + d[0], d[1], d[2], d[3], d[4], d[5], i)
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
	var night := preset == "night"
	for v in vehicles:
		if is_instance_valid(v):
			v.set_night(night)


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
		veh.set_night(env_ctrl.current == "night")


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
