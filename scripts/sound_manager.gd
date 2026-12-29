extends Node
# Hello City v0.4.0 — procedural sound manager.
# Every clip is a self-generated 16-bit PCM WAV under res://assets/audio/ (see _tools/gen_audio.py):
#   footstep · gunshot · shutter · engine_loop · heli_loop · city_ambient · ui_tap · siren (v0.9.0)
# AudioStreamPlayers only (no 3D panning) so mobile + headless stay cheap and deterministic.
# `muted` is the single user-facing switch (phone 설정 app + pause overlay).

const AUDIO := "res://assets/audio/"
const TRACKS := ["footstep", "gunshot", "shutter", "engine_loop", "heli_loop", "city_ambient", "ui_tap", "door_open", "door_close", "crash", "glass_break", "explosion", "siren"]
const LOOP_TRACKS := ["engine_loop", "heli_loop", "city_ambient", "siren"]
const ONE_SHOT_TRACKS := ["footstep", "gunshot", "shutter", "ui_tap", "door_open", "door_close", "crash", "glass_break", "explosion"]

var muted: bool = false
var master_volume: float = 1.0      # v1.0.0 — settings panel master volume (0.0 .. 1.0)
var streams: Dictionary = {}        # name -> AudioStream
var missing: Array = []
var loaded_count: int = 0
var total_length: float = 0.0
var one_shots: Dictionary = {}      # name -> Array of AudioStreamPlayer
var loops: Dictionary = {}          # name -> AudioStreamPlayer
var play_count: Dictionary = {}     # name -> int (counts triggers even while muted)
var _rr: Dictionary = {}            # name -> next player index
var engine_active: bool = false
var heli_active: bool = false
var siren_active: bool = false
var siren_level: float = 0.0
var ambient_started: bool = false
var footstep_count: int = 0
var last_footstep_running: bool = false


func setup() -> void:
	name = "Sound"
	for n in TRACKS:
		var path := AUDIO + String(n) + ".wav"
		if not ResourceLoader.exists(path):
			missing.append(n)
			continue
		var st = load(path)
		if st == null:
			missing.append(n)
			continue
		if st is AudioStreamWAV:
			var wav: AudioStreamWAV = st
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if LOOP_TRACKS.has(n) else AudioStreamWAV.LOOP_DISABLED
			if LOOP_TRACKS.has(n):
				wav.loop_begin = 0
				wav.loop_end = int(round(wav.get_length() * float(wav.mix_rate)))
		streams[n] = st
		loaded_count += 1
		total_length += st.get_length()
		play_count[n] = 0
		if ONE_SHOT_TRACKS.has(n):
			var arr: Array = []
			for i in 2:
				var p := AudioStreamPlayer.new()
				p.name = String(n) + "_%d" % i
				p.stream = st
				p.volume_db = -10.0
				add_child(p)
				arr.append(p)
			one_shots[n] = arr
			_rr[n] = 0
		elif LOOP_TRACKS.has(n):
			var lp := AudioStreamPlayer.new()
			lp.name = String(n) + "_loop"
			lp.stream = st
			lp.volume_db = -60.0
			add_child(lp)
			loops[n] = lp
	# ambient bed starts silently and stays looping — volume follows the player's distance to the beach
	if loops.has("city_ambient"):
		var ap: AudioStreamPlayer = loops["city_ambient"]
		ap.volume_db = -24.0
		ap.play()
		ambient_started = true
	_apply_mute()


func _apply_mute() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, muted)


func set_muted(m: bool) -> void:
	muted = m
	_apply_mute()


func set_master_volume(v: float) -> void:
	# v1.0.0 settings panel — 0..1 master volume mapped to the Master bus in dB
	master_volume = clampf(v, 0.0, 1.0)
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		if master_volume <= 0.001:
			AudioServer.set_bus_volume_db(bus, -80.0)
		else:
			AudioServer.set_bus_volume_db(bus, linear_to_db(master_volume))


func toggle_muted() -> bool:
	set_muted(not muted)
	return muted


func is_track_valid(n: String) -> bool:
	if not streams.has(n):
		return false
	var st: AudioStream = streams[n]
	return st != null and st.get_length() > 0.01


func all_valid() -> bool:
	if loaded_count != TRACKS.size():
		return false
	for n in TRACKS:
		if not is_track_valid(n):
			return false
	return true


func play(sound: String, vol_db: float = 0.0, pitch: float = 1.0) -> bool:
	if not play_count.has(sound):
		return false
	play_count[sound] = int(play_count[sound]) + 1
	if not one_shots.has(sound):
		return false
	var arr: Array = one_shots[sound]
	var idx: int = int(_rr[sound]) % arr.size()
	_rr[sound] = idx + 1
	var p: AudioStreamPlayer = arr[idx]
	p.volume_db = vol_db
	p.pitch_scale = clampf(pitch, 0.4, 2.5)
	p.play()
	return true


func play_footstep(running: bool) -> void:
	footstep_count += 1
	last_footstep_running = running
	var jitter := 0.94 + 0.12 * float(footstep_count % 3) / 2.0
	play("footstep", -9.0 if running else -14.0, (1.14 if running else 0.95) * jitter)


func play_gunshot() -> void:
	play("gunshot", -3.0, 1.0)


func play_shutter() -> void:
	play("shutter", -2.0, 1.0)


func play_ui() -> void:
	play("ui_tap", -12.0, 1.0)


func play_door_open() -> void:
	play("door_open", -5.0, 1.0)


func play_door_close() -> void:
	play("door_close", -3.0, 1.0)


func play_crash(vol_db: float = -3.0) -> void:
	# v0.7.0: vehicle collision crunch (pitch varies slightly so repeated hits don't machine-gun)
	play("crash", vol_db, 0.94 + 0.10 * float(int(play_count.get("crash", 0)) % 3) / 2.0)


func play_glass_break(vol_db: float = -4.0) -> void:
	play("glass_break", vol_db, 0.96 + 0.08 * float(int(play_count.get("glass_break", 0)) % 3) / 2.0)


func play_explosion(vol_db: float = 0.0) -> void:
	play("explosion", vol_db, 1.0)


func set_engine(active: bool, speed01: float = 0.0) -> void:
	if not loops.has("engine_loop"):
		engine_active = active
		return
	var p: AudioStreamPlayer = loops["engine_loop"]
	engine_active = active
	if active:
		if not p.playing:
			p.play()
		p.pitch_scale = lerpf(0.62, 1.75, clampf(speed01, 0.0, 1.0))
		p.volume_db = lerpf(-17.0, -7.0, clampf(speed01, 0.0, 1.0))
	elif p.playing:
		p.stop()


func set_heli(active: bool, speed01: float = 0.0) -> void:
	if not loops.has("heli_loop"):
		heli_active = active
		return
	var p: AudioStreamPlayer = loops["heli_loop"]
	heli_active = active
	if active:
		if not p.playing:
			p.play()
		p.pitch_scale = lerpf(0.92, 1.18, clampf(speed01, 0.0, 1.0))
		p.volume_db = lerpf(-11.0, -6.0, clampf(speed01, 0.0, 1.0))
	elif p.playing:
		p.stop()


func set_siren(active: bool, level01: float = 0.5) -> void:
	# v0.9.0 — police chase siren wail loop (volume follows the nearest chasing patrol car)
	siren_active = active
	siren_level = clampf(level01, 0.0, 1.0)
	if not loops.has("siren"):
		return
	var p: AudioStreamPlayer = loops["siren"]
	if active:
		if not p.playing:
			p.play()
		p.pitch_scale = 1.0
		p.volume_db = lerpf(-28.0, -7.0, siren_level)
	elif p.playing:
		p.stop()


func set_ambient(beach01: float) -> void:
	if not loops.has("city_ambient"):
		return
	var p: AudioStreamPlayer = loops["city_ambient"]
	if not p.playing:
		p.play()
	p.volume_db = lerpf(-24.0, -9.0, clampf(beach01, 0.0, 1.0))


func update_from_game(main_ref) -> void:
	# called every frame from main._process — engine / helicopter loops + ambient volume
	var eng_on := false
	var eng_s01 := 0.0
	var heli_on := false
	var heli_s01 := 0.0
	var beach01 := 0.0
	if main_ref != null and main_ref.player != null:
		var pl = main_ref.player
		if pl.driving != null and not pl.dead:
			eng_on = true
			eng_s01 = clampf(absf(pl.driving.vel_fwd) / 27.0, 0.0, 1.0)
		if pl.piloting != null and not pl.dead:
			heli_on = true
			heli_s01 = clampf(absf(pl.piloting.fwd_speed) / 17.0, 0.0, 1.0)
		var z: float = pl.global_position.z
		beach01 = clampf((z - 250.0) / 105.0, 0.0, 1.0)
	set_engine(eng_on, eng_s01)
	set_heli(heli_on, heli_s01)
	set_ambient(beach01)
	# v0.9.0 — siren loop only while the player IS wanted and a chase unit is active (distance drives volume)
	var chase = main_ref.get("chase") if main_ref != null else null
	var siren_on: bool = chase != null and is_instance_valid(chase) and chase.has_method("chase_running") and chase.chase_running() and int(main_ref.get("wanted")) > 0
	set_siren(siren_on, chase.siren_level() if siren_on else 0.0)


func reset_counters() -> void:
	for n in play_count.keys():
		play_count[n] = 0
	footstep_count = 0
