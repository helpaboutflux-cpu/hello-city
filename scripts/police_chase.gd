extends Node3D
# Hello City v0.9.0 — wanted-star-scaled LARGE POLICE PURSUIT director (GTA style).
#
# v1.0.1 (real-device feedback "수배가 되자마자 경찰이 바로 나타나는게 아니라 경찰차가 먼저 오고 거기서
# 경찰이 내리는거야"): foot officers NEVER pop in next to the player any more. A chase car first drives in
# from a far road (46-84 m) with its light bar + siren, brakes to a stop 12-19 m from the player, opens its
# driver door (open_driver_door tween + door_open.wav) and 1-2 officers step out of that car (driver side,
# then passenger side) into CHASE/COMBAT. Sequence per car: enroute -> stopping -> dismount -> deployed.
#
#   ★1–2  : 1–2 patrol cars racing in (light bar red/blue ON, siren wail ON) then 2–3 dismounting officers
#   ★3–4  : 4–6 patrol cars / police SUV + roadblocks spawned across the road AHEAD of the player +
#           4–6 foot officers
#   ★5    : 8 police cars + POLICE HELICOPTER circling 30 m around the player at ~40 m altitude with a
#           searchlight + blinking red/blue beacons (shootable: take_damage -> engine fail -> crash)
#
# Chase cars are ordinary Vehicle instances driven by a tiny ChaseDriver (the same input interface the
# player's driving uses), so they collide with the SAT OBB vehicle system, get knocked back, shattered,
# set on fire and explode exactly like every other car, and hitting citizens / officers adds wanted.
# Wanted 0 -> every unit stops chasing (handbrake), far units are freed at once and the rest are removed
# after a short grace period, so the frame budget returns to the baseline — nothing accumulates.
# All spawns are capped (8 cars + 6 roadblock cars + 6 officers + 1 helicopter) and far stragglers are
# reaped every sync tick.

const OfficerScript = preload("res://scripts/police_officer.gd")
const HeliScript = preload("res://scripts/helicopter.gd")

const MDL := "res://assets/models/"
const MODEL_PATROL := MDL + "vehicles/police_patrol_tevy.glb"
const MODEL_SUV := MDL + "vehicles/tevy_offroad_4x4.glb"
const MODEL_SEDAN := MDL + "vehicles/tevy_sedan.glb"
const MODEL_HELI := MDL + "vehicles/helicopter_light.glb"

const SYNC_INTERVAL := 0.25
const CAR_SPAWN_MIN := 46.0
const CAR_SPAWN_MAX := 84.0
const CAR_DESPAWN_DIST := 260.0
const ROADBLOCK_SPAWN_DIST := 58.0        # how far AHEAD of the player the roadblock is placed
const ROADBLOCK_DESPAWN_DIST := 210.0
const OFFICER_DESPAWN_DIST := 110.0
const CALM_CAR_DIST := 70.0               # wanted 0: cars farther than this are freed instantly
const CALM_GRACE_SEC := 10.0              # wanted 0: remaining cars are freed after this grace
const CALM_OFFICER_GRACE := 2.5
const CALM_ROADBLOCK_GRACE := 2.0
const CALM_HELI_GRACE := 4.0
const WRECK_LINGER_SEC := 6.0
const MAX_SPAWN_PER_TICK := 2
# v1.0.1 — arrive -> stop -> door -> dismount sequence
const STOP_DIST_MIN := 14.0
const STOP_DIST_MAX := 19.0
const STOP_SPEED_EPS := 0.45
const DOOR_OPEN_SEC := 0.42
const DISMOUNT_MAX_PER_CAR := 2


# ---------------------------------------------------------------------------
# Chase AI driver — implements the interface Vehicle._physics_process() expects
# (a `dead` bool and get_vehicle_input() -> {throttle, steer, handbrake}).
# ---------------------------------------------------------------------------
class ChaseDriver extends RefCounted:
	var veh = null
	var target_pos: Vector3 = Vector3.ZERO
	var chasing: bool = true
	var dead: bool = false
	var input: Dictionary = {"throttle": 0.0, "steer": 0.0, "handbrake": false}
	var stuck_t: float = 0.0
	var reverse_t: float = 0.0
	var rev_steer: float = 0.0
	var reverse_count: int = 0
	var stop_mode: bool = false     # v1.0.1 — arrival: brake to a stop, hold the handbrake

	func get_vehicle_input() -> Dictionary:
		return input

	func tick(delta: float) -> void:
		if veh == null or not is_instance_valid(veh) or bool(veh.get("destroyed")):
			input = {"throttle": 0.0, "steer": 0.0, "handbrake": true}
			return
		var speed: float = absf(float(veh.get("vel_fwd")))
		if not chasing:
			# wanted 0 — pull over: brake, then hold the handbrake until the director frees the car
			if speed > 0.4:
				input = {"throttle": -1.0 if float(veh.get("vel_fwd")) > 0.0 else 1.0, "steer": 0.0, "handbrake": false}
			else:
				input = {"throttle": 0.0, "steer": 0.0, "handbrake": true}
			return
		if stop_mode:
			# v1.0.1 — the car has reached the player: brake, then hold the handbrake while the officers get out
			if speed > 0.35:
				input = {"throttle": -1.0 if float(veh.get("vel_fwd")) > 0.0 else 1.0, "steer": 0.0, "handbrake": false}
			else:
				input = {"throttle": 0.0, "steer": 0.0, "handbrake": true}
			return
		var d: Vector3 = target_pos - veh.global_position
		d.y = 0.0
		var dist: float = d.length()
		if reverse_t > 0.0:
			reverse_t -= delta
			input = {"throttle": -1.0, "steer": rev_steer, "handbrake": false}
			return
		var desired_yaw: float = atan2(d.x, d.z)      # vehicle forward = (sin heading, 0, cos heading)
		var heading: float = float(veh.get("heading"))
		var err: float = wrapf(desired_yaw - heading, -PI, PI)
		var steer: float = clampf(err * 1.6, -1.0, 1.0)
		var throttle: float = 1.0
		if absf(err) > 1.25 and speed > 8.0:
			throttle = 0.2
		elif absf(err) > 0.55 and speed > 17.0:
			throttle = 0.5
		elif dist < 7.5:
			throttle = 0.4
		# stuck against a wall / another car -> short reverse manoeuvre with mirrored steering
		if throttle > 0.25 and speed < 1.0:
			stuck_t += delta
		else:
			stuck_t = maxf(0.0, stuck_t - delta * 2.0)
		if stuck_t > 1.1:
			stuck_t = 0.0
			reverse_t = 0.95
			reverse_count += 1
			rev_steer = -signf(err) if absf(err) > 0.08 else 1.0
			input = {"throttle": -1.0, "steer": rev_steer, "handbrake": false}
			return
		input = {"throttle": throttle, "steer": steer, "handbrake": false}


var main = null
var cars: Array = []          # chase cars (Vehicle nodes, driven by a ChaseDriver)
var officers: Array = []      # spawned foot officers (also in main.officers)
var roadblocks: Array = []    # [{cars: Array, barrier: Node3D, center: Vector3}]
var chase_heli = null         # ★5 AI police helicopter (HeliScript)

# stats (selftest + report)
var total_spawned_cars: int = 0
var total_spawned_officers: int = 0
var total_spawned_roadblocks: int = 0
var total_heli_spawned: int = 0
var total_removed_cars: int = 0
var total_removed_officers: int = 0
var total_removed_roadblocks: int = 0
var total_wrecks: int = 0
var peak_cars: int = 0
var peak_officers: int = 0
var peak_roadblocks: int = 0
var heli_down_count: int = 0
var total_door_opens: int = 0      # v1.0.1 — chase cars that opened the driver door to let officers out
var total_dismounts: int = 0       # v1.0.1 — cars that actually dismounted >= 1 officer
var immediate_foot_spawns: int = 0 # v1.0.1 — must stay 0 (no pop-in foot officers on wanted rise)

var sync_t: float = 0.0
var calm_t: float = 0.0
var spawn_counter: int = 0
var roadblock_counter: int = 0
var test_active: bool = false      # selftest only: lets T74/T75 drive the director without other tests
var was_engaged: bool = false

var _yellow_mat: StandardMaterial3D
var _dark_mat: StandardMaterial3D


func setup(main_node) -> void:
	main = main_node
	name = "PoliceChase"
	# pre-create the roadblock barrier materials once (never at spawn time)
	_yellow_mat = StandardMaterial3D.new()
	_yellow_mat.albedo_color = Color(0.95, 0.72, 0.08)
	_yellow_mat.roughness = 0.55
	_dark_mat = StandardMaterial3D.new()
	_dark_mat.albedo_color = Color(0.07, 0.07, 0.08)
	_dark_mat.roughness = 0.7


func is_active() -> bool:
	if main == null:
		return false
	if main.selftest_running and not test_active:
		return false
	return true


# ---------------------------------------------------------------------------
# Desired force per wanted star (brief §3)
# ---------------------------------------------------------------------------
static func wanted_targets(w: int) -> Dictionary:
	if w <= 0:
		return {"cars": 0, "officers": 0, "roadblocks": 0, "heli": false}
	if w == 1:
		return {"cars": 1, "officers": 2, "roadblocks": 0, "heli": false}
	if w == 2:
		return {"cars": 2, "officers": 3, "roadblocks": 0, "heli": false}
	if w == 3:
		return {"cars": 4, "officers": 4, "roadblocks": 1, "heli": false}
	if w == 4:
		return {"cars": 6, "officers": 6, "roadblocks": 2, "heli": false}
	return {"cars": 8, "officers": 6, "roadblocks": 2, "heli": true}


func on_wanted_changed() -> void:
	# called by main.add_wanted() — react on the same frame instead of waiting for the next sync tick
	sync_t = 0.0
	if main != null and main.wanted > 0:
		calm_t = 0.0


func _physics_process(delta: float) -> void:
	if not is_active():
		return
	var player = main.player
	if player == null:
		return
	# 1) steer every chase car toward the player (input is consumed by Vehicle._physics_process)
	for c in cars:
		if is_instance_valid(c) and c.driver != null and c.driver is ChaseDriver:
			c.driver.target_pos = player.global_position
			c.driver.tick(delta)
	# 2) spawn / trim / reap
	update_chase(delta)


func update_chase(delta: float) -> void:
	if main == null or main.player == null:
		return
	_prune_invalid()
	var focus: Vector3 = main.player.global_position
	var wanted: int = main.wanted
	# ---- destroyed chase cars: count the wreck, free it after a few seconds, let the force refill ----
	for c in cars:
		if not is_instance_valid(c):
			continue
		if bool(c.get("destroyed")):
			if not bool(c.get_meta("chase_counted_wreck", false)):
				c.set_meta("chase_counted_wreck", true)
				total_wrecks += 1
			var wt: float = float(c.get_meta("chase_wreck_t", WRECK_LINGER_SEC)) - delta
			c.set_meta("chase_wreck_t", wt)
			if wt <= 0.0:
				_remove_car(c)
	# ---- wanted 0: natural stand-down + cleanup ----
	if wanted <= 0:
		_calm_down(delta, focus)
		return
	calm_t = 0.0
	was_engaged = true
	var want: Dictionary = wanted_targets(wanted)
	# v1.0.1 — drive the car-first arrival / stop / door-open / dismount sequence every physics tick
	_update_dismounts(delta, focus, want)
	# ---- reap far stragglers (frame-budget guard) ----
	for c in cars.duplicate():
		if is_instance_valid(c) and _xz_dist(c.global_position, focus) > CAR_DESPAWN_DIST:
			_remove_car(c)
	for o in officers.duplicate():
		if is_instance_valid(o) and _xz_dist(o.global_position, focus) > OFFICER_DESPAWN_DIST:
			_remove_officer(o)
	for rb in roadblocks.duplicate():
		if _xz_dist(rb["center"], focus) > ROADBLOCK_DESPAWN_DIST:
			_remove_roadblock(rb)
	# ---- wanted decreased: trim the surplus (farthest first) ----
	_trim_cars(int(want["cars"]), focus)
	_trim_officers(int(want["officers"]), focus)
	while roadblocks.size() > int(want["roadblocks"]):
		_remove_roadblock(roadblocks[roadblocks.size() - 1])
	if not bool(want["heli"]) and chase_heli != null:
		_remove_heli()
	# ---- paced spawning ----
	sync_t -= delta
	if sync_t > 0.0:
		return
	sync_t = SYNC_INTERVAL
	var alive_cars: int = count_alive_cars()
	var budget: int = MAX_SPAWN_PER_TICK
	while alive_cars < int(want["cars"]) and budget > 0:
		if _spawn_chase_car() == null:
			break
		alive_cars += 1
		budget -= 1
	# v1.0.1 — NO immediate foot-officer pop-in: officers now dismount ONLY from chase cars after they
	# stop 12-19 m away (see _update_dismounts, called every physics tick below).
	if roadblocks.size() < int(want["roadblocks"]):
		_spawn_roadblock()
	if bool(want["heli"]) and (chase_heli == null or not is_instance_valid(chase_heli)):
		_spawn_chase_heli()
	peak_cars = maxi(peak_cars, count_alive_cars())
	peak_officers = maxi(peak_officers, count_officers())
	peak_roadblocks = maxi(peak_roadblocks, roadblocks.size())


func force_sync(steps: int = 24) -> void:
	# deterministic synchronous fill for the headless self-test (same code path as the 60 Hz ticks)
	for i in steps:
		sync_t = 0.0
		update_chase(SYNC_INTERVAL + 0.01)


func _calm_down(delta: float, focus: Vector3) -> void:
	calm_t += delta
	for c in cars.duplicate():
		if not is_instance_valid(c):
			cars.erase(c)
			continue
		if c.driver != null and c.driver is ChaseDriver:
			c.driver.chasing = false
		if calm_t > CALM_GRACE_SEC or _xz_dist(c.global_position, focus) > CALM_CAR_DIST:
			_remove_car(c)
	for o in officers.duplicate():
		if not is_instance_valid(o):
			officers.erase(o)
			continue
		if int(o.state) != 3:   # not DOWN -> back to PATROL (their own physics stops the chase)
			o.state = OfficerScript.State.PATROL
		if calm_t > CALM_OFFICER_GRACE or _xz_dist(o.global_position, focus) > 60.0:
			_remove_officer(o)
	for rb in roadblocks.duplicate():
		if calm_t > CALM_ROADBLOCK_GRACE or _xz_dist(rb["center"], focus) > 120.0:
			_remove_roadblock(rb)
	if chase_heli != null:
		if is_instance_valid(chase_heli):
			chase_heli.ai_leave = true
			chase_heli.ai_chase = true
			if calm_t > CALM_HELI_GRACE or _xz_dist(chase_heli.global_position, focus) > 300.0:
				_remove_heli()
		else:
			chase_heli = null
	if cars.is_empty() and officers.is_empty() and roadblocks.is_empty() and chase_heli == null:
		calm_t = 0.0
		was_engaged = false


func cleanup_all() -> void:
	# instant wipe (player died / clear_wanted / quick-travel reset)
	for c in cars.duplicate():
		_remove_car(c)
	for o in officers.duplicate():
		_remove_officer(o)
	for rb in roadblocks.duplicate():
		_remove_roadblock(rb)
	_remove_heli()
	calm_t = 0.0
	was_engaged = false


# ---------------------------------------------------------------------------
# Counts / queries
# ---------------------------------------------------------------------------
func _prune_invalid() -> void:
	for i in range(cars.size() - 1, -1, -1):
		if not is_instance_valid(cars[i]):
			cars.remove_at(i)
	for i in range(officers.size() - 1, -1, -1):
		if not is_instance_valid(officers[i]):
			officers.remove_at(i)
	for i in range(roadblocks.size() - 1, -1, -1):
		var rb: Dictionary = roadblocks[i]
		var any_ok := false
		for cv in rb["cars"]:
			if is_instance_valid(cv):
				any_ok = true
		if not any_ok:
			if is_instance_valid(rb.get("barrier")):
				rb["barrier"].queue_free()
			roadblocks.remove_at(i)
	if chase_heli != null and not is_instance_valid(chase_heli):
		chase_heli = null


func count_alive_cars() -> int:
	var n := 0
	for c in cars:
		if is_instance_valid(c) and not bool(c.get("destroyed")):
			n += 1
	return n


func count_officers() -> int:
	var n := 0
	for o in officers:
		if is_instance_valid(o):
			n += 1
	return n


func count_roadblocks() -> int:
	return roadblocks.size()


func has_heli() -> bool:
	return chase_heli != null and is_instance_valid(chase_heli)


func chase_running() -> bool:
	return count_alive_cars() > 0 or count_officers() > 0 or roadblocks.size() > 0 or has_heli()


func siren_level() -> float:
	if main == null or main.player == null:
		return 0.0
	var focus: Vector3 = main.player.global_position
	var best: float = 9999.0
	for c in cars:
		if is_instance_valid(c) and not bool(c.get("destroyed")):
			best = minf(best, _xz_dist(c.global_position, focus))
	for rb in roadblocks:
		best = minf(best, _xz_dist(rb["center"], focus) + 8.0)
	if has_heli():
		best = minf(best, _xz_dist(chase_heli.global_position, focus) + 10.0)
	for o in officers:
		if is_instance_valid(o):
			best = minf(best, _xz_dist(o.global_position, focus) + 18.0)
	if best > 110.0:
		return 0.0
	return clampf(1.0 - (best - 8.0) / 100.0, 0.05, 1.0)


func _xz_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---------------------------------------------------------------------------
# Spawning — chase cars
# ---------------------------------------------------------------------------
func _spawn_chase_car():
	var focus: Vector3 = main.player.global_position
	var spot: Dictionary = _pick_road_spot(focus, CAR_SPAWN_MIN, CAR_SPAWN_MAX, 8.0)
	if spot.is_empty():
		return null
	var p: Vector2 = spot["pos"]
	var yaw: float = atan2(focus.x - p.x, focus.z - p.y)   # face the player
	# ★3+ mixes in police SUVs / patrol sedans (all with the red/blue roof light bar)
	var idx: int = spawn_counter
	var model: String = MODEL_PATROL
	var tint := Color(0.0, 0.0, 0.0, 0.0)
	var kind := "patrol"
	if main.wanted >= 3 and idx % 3 == 1:
		kind = "suv"
		model = MODEL_SUV
		tint = Color(0.90, 0.92, 0.95)
	elif main.wanted >= 3 and idx % 5 == 4:
		kind = "sedan"
		model = MODEL_SEDAN
		tint = Color(0.93, 0.95, 0.98)
	var veh = main._spawn_vehicle(model, Vector3(p.x, 0.25, p.y), yaw, false, {"tint": tint, "police": true})
	if veh == null:
		return null
	veh.heading = yaw
	veh.set_meta("chase_role", "chase")
	veh.set_meta("chase_kind", kind)
	veh.set_meta("chase_wreck_t", WRECK_LINGER_SEC)
	veh.set_meta("chase_counted_wreck", false)
	veh.set_meta("chase_phase", "enroute")
	veh.set_meta("stop_dist", randf_range(STOP_DIST_MIN, STOP_DIST_MAX))
	var drv := ChaseDriver.new()
	drv.veh = veh
	drv.target_pos = focus
	drv.chasing = true
	veh.driver = drv
	veh.vel_fwd = 4.0          # rolling out of the side street already
	cars.append(veh)
	spawn_counter += 1
	total_spawned_cars += 1
	return veh


func _road_spawn_points(focus: Vector3, min_d: float, max_d: float) -> Array:
	var out: Array = []
	var f2 := Vector2(focus.x, focus.z)
	for r in main.world.road_rects:
		var rr: Rect2 = r
		var inner: Rect2 = rr.grow(-3.0)
		if inner.size.x <= 0.1 or inner.size.y <= 0.1:
			continue
		var along_x: bool = inner.size.x >= inner.size.y
		var span: float = inner.size.x if along_x else inner.size.y
		var n: int = maxi(2, int(span / 9.0))
		for i in n + 1:
			var t: float = float(i) / float(n)
			var p: Vector2
			if along_x:
				p = Vector2(lerpf(inner.position.x, inner.end.x, t), inner.get_center().y)
			else:
				p = Vector2(inner.get_center().x, lerpf(inner.position.y, inner.end.y, t))
			var dist: float = p.distance_to(f2)
			if dist >= min_d and dist <= max_d:
				out.append({"pos": p, "rect": rr, "dist": dist})
	return out


func _pick_road_spot(focus: Vector3, min_d: float, max_d: float, clearance: float) -> Dictionary:
	var cands: Array = _road_spawn_points(focus, min_d, max_d)
	if cands.is_empty():
		cands = _road_spawn_points(focus, min_d * 0.55, max_d * 1.7)
	if cands.is_empty():
		return {}
	var start: int = (spawn_counter * 3 + roadblock_counter) % cands.size()
	for step in cands.size():
		var c: Dictionary = cands[(start + step * 7) % cands.size()]
		var p: Vector2 = c["pos"]
		if _spot_free(Vector3(p.x, 0.25, p.y), clearance):
			return c
	return {}


func _spot_free(pos: Vector3, clearance: float) -> bool:
	if main == null:
		return true
	for v in main.vehicles:
		if is_instance_valid(v) and _xz_dist(v.global_position, pos) < clearance:
			return false
	return true


func _trim_cars(target: int, focus: Vector3) -> void:
	while count_alive_cars() > target:
		# remove the alive chase car farthest from the player
		var far = null
		var far_d := -1.0
		for c in cars:
			if not is_instance_valid(c) or bool(c.get("destroyed")):
				continue
			var d: float = _xz_dist(c.global_position, focus)
			if d > far_d:
				far_d = d
				far = c
		if far == null:
			break
		_remove_car(far)


func _remove_car(veh) -> void:
	if veh == null:
		return
	cars.erase(veh)
	if is_instance_valid(veh):
		if main != null and main.vehicles.has(veh):
			main.vehicles.erase(veh)
		if veh.driver != null and veh.driver is ChaseDriver:
			veh.driver.chasing = false
		veh.queue_free()
		total_removed_cars += 1


# ---------------------------------------------------------------------------
# v1.0.1 — car-first sequence: enroute -> stopping -> dismount (door tween) -> deployed officers
# ---------------------------------------------------------------------------
func _update_dismounts(delta: float, focus: Vector3, want: Dictionary) -> void:
	var target_off: int = int(want["officers"])
	# officers already dismounted + seats already promised to another car still braking / opening its door
	var reserved: int = count_officers()
	for c0 in cars:
		if is_instance_valid(c0) and not bool(c0.get("destroyed")) and String(c0.get_meta("chase_phase", "")) == "dismount":
			reserved += int(c0.get_meta("dismount_need", 0))
	for c in cars:
		if not is_instance_valid(c) or bool(c.get("destroyed")):
			continue
		var phase: String = String(c.get_meta("chase_phase", "enroute"))
		var d: float = _xz_dist(c.global_position, focus)
		var spd: float = absf(float(c.get("vel_fwd")))
		if phase == "enroute":
			# v1.0.1 — start braking early enough to stop AT stop_dist (14-19 m): + v²/(2a) + reaction margin
			var v_enr: float = absf(float(c.get("vel_fwd")))
			var brake_d: float = (v_enr * v_enr) / 44.0 + v_enr * 0.12
			if d <= float(c.get_meta("stop_dist", 15.0)) + brake_d:
				c.set_meta("chase_phase", "stopping")
				if c.driver != null and c.driver is ChaseDriver:
					c.driver.stop_mode = true
		elif phase == "stopping":
			if spd <= STOP_SPEED_EPS or bool(c.get_meta("stopping_hold", false)):
				c.set_meta("stopping_hold", true)
				var need: int = clampi(target_off - reserved, 0, DISMOUNT_MAX_PER_CAR)
				reserved += need
				if need <= 0:
					c.set_meta("chase_phase", "deployed")
					continue
				c.set_meta("dismount_need", need)
				c.set_meta("door_open_before", int(c.get("door_open_count")))
				c.open_driver_door(DOOR_OPEN_SEC)
				if main != null and main.sound != null and main.sound.has_method("play_door_open"):
					main.sound.play_door_open()
				c.set_meta("chase_phase", "dismount")
				c.set_meta("dismount_t", DOOR_OPEN_SEC)
				total_door_opens += 1
		elif phase == "dismount":
			var t: float = float(c.get_meta("dismount_t", 0.0)) - delta
			c.set_meta("dismount_t", t)
			if t <= 0.0:
				var want_n: int = clampi(target_off - count_officers(), 0, int(c.get_meta("dismount_need", 1)))
				_spawn_officers_from_car(c, want_n)
				c.close_driver_door(DOOR_OPEN_SEC)
				c.set_meta("chase_phase", "deployed")
				c.set_meta("deployed_ms", Time.get_ticks_msec())


func _spawn_officers_from_car(car, n: int) -> int:
	# Officers step out of the stopped chase car: driver door side first, then the passenger side;
	# a behind-the-car spot is the fallback when a side spot has no ground / is blocked.
	if n <= 0 or car == null or not is_instance_valid(car):
		return 0
	var side: Vector3 = car.global_transform.basis.x
	side.y = 0.0
	if side.length() < 0.01:
		side = Vector3(1.0, 0.0, 0.0)
	side = side.normalized()
	var fwd: Vector3 = car.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3(0.0, 0.0, 1.0)
	fwd = fwd.normalized()
	var w: float = float(car.get("width")) if car.get("width") != null else 1.9
	var len_c: float = float(car.get("length")) if car.get("length") != null else 4.6
	var spots: Array = []
	spots.append(car.get_exit_position())
	spots.append(car.global_position - side * (w * 0.5 + 1.05) + fwd * 0.2 + Vector3(0.0, 0.35, 0.0))
	spots.append(car.global_position - fwd * (len_c * 0.5 + 0.95) + Vector3(0.0, 0.35, 0.0))
	spots.append(car.global_position - fwd * (len_c * 0.5 + 0.95) + side * 0.9 + Vector3(0.0, 0.35, 0.0))
	var focus: Vector3 = main.player.global_position if main != null and main.player != null else car.global_position
	var space = main.get_world_3d().direct_space_state
	var made := 0
	for sp in spots:
		if made >= n:
			break
		var p: Vector3 = sp
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 3.0, p.z), Vector3(p.x, p.y - 5.0, p.z), 1)
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			continue
		var hp: Vector3 = hit["position"]
		if absf(hp.y - car.global_position.y) > 3.0:
			continue
		var sp2 := Vector3(hp.x, hp.y + 0.32, hp.z)
		var o = OfficerScript.new()
		o.position = sp2
		var to_p: Vector3 = focus - sp2
		o.rotation.y = atan2(-to_p.x, -to_p.z) if to_p.length() > 0.1 else float(car.get("heading"))
		main.add_child(o)
		o.setup(main, [sp2])
		o.home_pos = sp2
		o.state = OfficerScript.State.CHASE
		o.set_meta("dismounted_from", car)
		o.set_meta("dismount_index", made)
		main.officers.append(o)
		officers.append(o)
		total_spawned_officers += 1
		made += 1
	if made > 0:
		total_dismounts += 1
	return made


func _trim_officers(target: int, focus: Vector3) -> void:
	while count_officers() > target:
		var far = null
		var far_d := -1.0
		for o in officers:
			if not is_instance_valid(o):
				continue
			var d: float = _xz_dist(o.global_position, focus)
			if d > far_d:
				far_d = d
				far = o
		if far == null:
			break
		_remove_officer(far)


func _remove_officer(o) -> void:
	if o == null:
		return
	officers.erase(o)
	if is_instance_valid(o):
		if main != null and main.officers.has(o):
			main.officers.erase(o)
		o.queue_free()
		total_removed_officers += 1


# ---------------------------------------------------------------------------
# Spawning — roadblock across the road AHEAD of the player (★3+)
# ---------------------------------------------------------------------------
func _spawn_roadblock() -> bool:
	var player = main.player
	var focus: Vector3 = player.global_position
	# "ahead" = the direction the player is driving / looking
	var fwd := Vector3(0.0, 0.0, 1.0)
	if player.driving != null and is_instance_valid(player.driving):
		fwd = player.driving.global_transform.basis.z
	else:
		var py: float = float(player.yaw) if player.get("yaw") != null else float(player.rotation.y)
		fwd = Vector3(-sin(py), 0.0, -cos(py))
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3(0.0, 0.0, 1.0)
	fwd = fwd.normalized()
	# try a few distances ahead so a second roadblock never lands on top of the first one
	for attempt in 4:
		var lead: float = ROADBLOCK_SPAWN_DIST + 42.0 * float((roadblock_counter + attempt) % 3)
		var ahead: Vector3 = focus + fwd * lead
		# nearest road rect (carriageway) to that point, within 26 m
		var best := {}
		var best_d := 1e9
		for r in main.world.road_rects:
			var rr: Rect2 = r
			var inner: Rect2 = rr.grow(-2.8)
			if inner.size.x <= 0.1 or inner.size.y <= 0.1:
				continue
			var q := Vector2(clampf(ahead.x, inner.position.x, inner.end.x), clampf(ahead.z, inner.position.y, inner.end.y))
			var d: float = q.distance_to(Vector2(ahead.x, ahead.z))
			if d < best_d and d <= 26.0:
				best_d = d
				best = {"pos": q, "rect": rr}
		if best.is_empty():
			continue
		var rr2: Rect2 = best["rect"]
		var c2: Vector2 = best["pos"]
		var dup := false
		for rb0 in roadblocks:
			var rc: Vector3 = rb0["center"]
			if Vector2(rc.x - c2.x, rc.z - c2.y).length() < 26.0:
				dup = true
				break
		if dup:
			continue
		var road_along_x: bool = rr2.size.x >= rr2.size.y
		# the barricade line runs ACROSS the carriageway: cars face across the road (yaw 0 = +Z)
		var car_yaw: float = 0.0 if road_along_x else PI * 0.5
		var road_dir := Vector2(1.0, 0.0) if road_along_x else Vector2(0.0, 1.0)
		var lane_center: float = rr2.get_center().y if road_along_x else rr2.get_center().x
		var lane_half: float = (rr2.size.y if road_along_x else rr2.size.x) * 0.5 - 0.6
		# 3 parked patrol cars side by side along the road axis fill the carriageway (OBB blocks the player's car)
		var cars_rb: Array = []
		for k in [-1, 0, 1]:
			var along: float = float(k) * 3.05
			var p: Vector2 = c2 + road_dir * along
			if road_along_x:
				p.y = lane_center
			else:
				p.x = lane_center
			var veh = main._spawn_vehicle(MODEL_PATROL, Vector3(p.x, 0.25, p.y), car_yaw + (0.10 if k == 0 else 0.0), false, {"police": true})
			if veh != null:
				veh.heading = veh.rotation.y
				veh.set_meta("chase_role", "roadblock")
				veh.set_meta("chase_kind", "patrol")
				cars_rb.append(veh)
		# striped yellow / black barricade stripes over the line (visual — the parked cars are the solid obstacle)
		var barrier := Node3D.new()
		barrier.name = "RoadblockBarrier"
		main.add_child(barrier)
		var mid: Vector3 = Vector3(c2.x, 0.06, c2.y)
		barrier.position = mid
		for row_y in [0.62, 1.02]:
			var segs := 5
			var total_w: float = minf(lane_half * 2.0, 9.0)
			var seg_w: float = total_w / float(segs)
			for s in segs:
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(seg_w + 0.02, 0.34, 0.16) if road_along_x else Vector3(0.16, 0.34, seg_w + 0.02)
				mi.mesh = bm
				mi.material_override = _yellow_mat if s % 2 == 0 else _dark_mat
				var off: float = -total_w * 0.5 + seg_w * (float(s) + 0.5)
				if road_along_x:
					mi.position = Vector3(0.0, row_y, off)
				else:
					mi.position = Vector3(off, row_y, 0.0)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				barrier.add_child(mi)
		if cars_rb.is_empty():
			barrier.queue_free()
			continue
		roadblocks.append({"cars": cars_rb, "barrier": barrier, "center": mid})
		roadblock_counter += 1
		total_spawned_roadblocks += 1
		return true
	return false


func _remove_roadblock(rb) -> void:
	if rb == null:
		return
	roadblocks.erase(rb)
	if is_instance_valid(rb.get("barrier")):
		rb["barrier"].queue_free()
	for cv in rb["cars"]:
		if is_instance_valid(cv):
			if main != null and main.vehicles.has(cv):
				main.vehicles.erase(cv)
			cv.queue_free()
	total_removed_roadblocks += 1


# ---------------------------------------------------------------------------
# Spawning — ★5 police helicopter
# ---------------------------------------------------------------------------
func _spawn_chase_heli() -> bool:
	if has_heli():
		return true
	var focus: Vector3 = main.player.global_position
	var h = HeliScript.new()
	h.name = "PoliceHelicopter"
	main.add_child(h)
	var ang: float = randf() * TAU
	var spawn_pos := Vector3(focus.x + cos(ang) * 80.0, maxf(focus.y + 44.0, 48.0), focus.z + sin(ang) * 80.0)
	spawn_pos.x = clampf(spawn_pos.x, -400.0, 400.0)
	spawn_pos.z = clampf(spawn_pos.z, -280.0, 330.0)
	var yaw: float = atan2(focus.x - spawn_pos.x, focus.z - spawn_pos.z)
	h.setup(main, MODEL_HELI, spawn_pos, yaw)
	h.enable_ai_chase(spawn_pos, yaw)
	h.set_meta("chase_role", "heli")
	if not h.exploded.is_connected(_on_chase_heli_exploded):
		h.exploded.connect(_on_chase_heli_exploded)
	chase_heli = h
	total_heli_spawned += 1
	return true


func _on_chase_heli_exploded(heli, _pos: Vector3) -> void:
	heli_down_count += 1
	if chase_heli == heli:
		chase_heli = null
	if is_instance_valid(heli):
		heli.queue_free()


func _remove_heli() -> void:
	if chase_heli == null:
		return
	var h = chase_heli
	chase_heli = null
	if is_instance_valid(h):
		h.queue_free()
