extends CanvasLayer
# Clean minimal HUD: title chip, wanted pips, health bar, time-of-day toggle (낮/노을/밤),
# speedometer, contextual prompt, touch controls (joystick + action buttons), pause overlay.
# v0.3.1: _process() copies joystick.value into move_vec (the vector Player / Vehicle / Helicopter
#         read) — it was never assigned before, so every touch-control character stood still.
# v0.4.0: in-game smartphone (phone_ui.gd) with 폰 toggle button, pause-overlay mute switch,
#         touch-control hiding while the phone is open and UI tap sounds.

const TouchButton := preload("res://scripts/touch_button.gd")
const TouchJoystick := preload("res://scripts/touch_joystick.gd")
const MinimapScript := preload("res://scripts/minimap.gd")
const BigMapScript := preload("res://scripts/big_map.gd")
const CrosshairScript := preload("res://scripts/crosshair.gd")
const PhoneUIScript := preload("res://scripts/phone_ui.gd")
const SpeedLinesScript := preload("res://scripts/speed_lines.gd")
const ACCENT := Color(1.0, 0.80, 0.45)

var main
var touch_mode := false
var is_paused := false

# Input state read by Player / Vehicle
var move_vec: Vector2 = Vector2.ZERO
var look_delta: Vector2 = Vector2.ZERO
var btn_fire: bool = false
var btn_aim_held: bool = false
var sprint_held: bool = false
var _jump_q: bool = false
var _interact_q: bool = false
var _handbrake_q: bool = false

# v0.3.1 unified attack/aim button state machine
const ATTACK_AIM_HOLD_SEC := 0.22
var _fire_q: bool = false
var _attack_held: bool = false
var _attack_hold_t: float = 0.0
var _attack_aiming: bool = false

var f_bold: Font
var f_med: Font

var root: Control
var game_ui: Control
var joystick
var attack_btn
var jump_btn
var enter_btn
var sprint_btn
var wanted_label: Label
var pips: Array = []
var health_bar: ProgressBar
var speed_label: Label
var alt_label: Label
var toast_label: Label
var prompt_label: Label
var hint_label: Label
var time_btns: Dictionary = {}
var pause_overlay: Control
var damage_rect: ColorRect
var fade_rect: ColorRect
var title_box: Control
var heli_up_btn
var heli_down_btn
var heli_fail_btn
var minimap
var phone
var phone_open: bool = false
var map_open: bool = false
var big_map
var crosshair
var speed_lines
var hitmarker_count: int = 0
var pause_mute_btn: Button
var btn_heli_up: bool = false
var btn_heli_down: bool = false
var _heli_fail_q: bool = false
var flight_mode: bool = false
var _toast_tween: Tween
var _fade_tween: Tween
var _look_touch_id: int = -1
var _dmg_tween: Tween


func setup(main_node) -> void:
	main = main_node
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	f_bold = load("res://assets/fonts/Pretendard-Bold.otf")
	f_med = load("res://assets/fonts/Pretendard-Medium.otf")
	touch_mode = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--touch-ui")

	root = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	game_ui = Control.new()
	game_ui.name = "GameUI"
	game_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	game_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(game_ui)

	_build_top_left()
	_build_top_right()
	_build_center_bottom()
	_build_minimap()
	_build_touch_controls()
	_build_overlays()
	phone = PhoneUIScript.new()
	phone.name = "PhoneUI"
	game_ui.add_child(phone)
	phone.setup(self, main)
	# v0.6.0 — big city map overlay (opens from the mini-map tap) + aiming crosshair at screen centre
	big_map = BigMapScript.new()
	big_map.name = "BigMap"
	game_ui.add_child(big_map)
	big_map.setup(main, self)
	crosshair = CrosshairScript.new()
	crosshair.name = "Crosshair"
	game_ui.add_child(crosshair)
	crosshair.size = game_ui.size
	# v0.7.0 — radial speed lines at the screen edges while driving fast (added before crosshair in z-order? on top)
	speed_lines = SpeedLinesScript.new()
	speed_lines.name = "SpeedLines"
	game_ui.add_child(speed_lines)
	speed_lines.size = game_ui.size


func _process(delta: float) -> void:
	# v0.3.1 unified attack/aim button: hold >= 0.22 s => aim state while the finger stays down
	if _attack_held and not _attack_aiming:
		_attack_hold_t += delta
		if _attack_hold_t >= ATTACK_AIM_HOLD_SEC:
			_attack_aiming = true
			btn_aim_held = true
			if attack_btn != null:
				attack_btn.active_state = true
				attack_btn.label = "조준"
				attack_btn.queue_redraw()
	# v0.3.1: the missing link — publish the virtual joystick to Player / Vehicle / Helicopter.
	# (HUD runs with PROCESS_MODE_ALWAYS, so gate on the pause state explicitly.)
	if joystick != null and joystick.visible and not is_paused and not get_tree().paused:
		move_vec = joystick.value
	else:
		move_vec = Vector2.ZERO
	_apply_crosshair_visibility()


func _on_attack_down_changed(down: bool) -> void:
	if down:
		_attack_held = true
		_attack_hold_t = 0.0
		_attack_aiming = false
		btn_aim_held = false
	else:
		# cancel path (reset_state / pause / focus loss / flight switch): never fire
		_attack_held = false
		_attack_hold_t = 0.0
		_attack_aiming = false
		btn_aim_held = false
		_reset_attack_visual()


func _on_attack_released(_held_secs: float) -> void:
	if not _attack_held:
		return
	# short tap (< 0.22 s) -> one immediate shot; long press -> one shot at the end of the aim
	_attack_held = false
	_attack_hold_t = 0.0
	_attack_aiming = false
	btn_aim_held = false
	_fire_q = true
	_reset_attack_visual()


func _reset_attack_visual() -> void:
	if attack_btn != null:
		attack_btn.active_state = false
		attack_btn.label = "발사"
		attack_btn.queue_redraw()


func cancel_attack() -> void:
	# safe cancel without firing (death / respawn / pause / flight switch)
	_attack_held = false
	_attack_hold_t = 0.0
	_attack_aiming = false
	btn_aim_held = false
	_fire_q = false
	_reset_attack_visual()


# ---------------------------------------------------------------------------
# Build UI
# ---------------------------------------------------------------------------

func _mk_label(text: String, size: int, color: Color, font: Font, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font != null else f_bold)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		# dark outline + drop shadow so white text stays readable over bright sky/buildings
		l.add_theme_constant_override("outline_size", maxi(3, int(size * 0.12)))
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.10, 0.82))
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 2)
	return l


func _build_top_left() -> void:
	# subtle translucent dark backdrop panel so the white title never washes out on bright sky
	var panel := PanelContainer.new()
	panel.name = "TopLeftPanel"
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 14.0
	panel.offset_top = 12.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.03, 0.06, 0.12, 0.44)
	psb.set_corner_radius_all(14)
	psb.content_margin_left = 14.0
	psb.content_margin_right = 18.0
	psb.content_margin_top = 8.0
	psb.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", psb)
	game_ui.add_child(panel)

	var box := VBoxContainer.new()
	box.name = "TopLeft"
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var title := _mk_label("HELLO CITY", 24, Color(1, 1, 1, 0.98), f_bold, true)
	row.add_child(title)
	var sub := _mk_label("TOMORROW GAMES", 11, Color(1, 1, 1, 0.74), f_med)
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(sub)

	var wanted_row := HBoxContainer.new()
	wanted_row.add_theme_constant_override("separation", 8)
	wanted_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(wanted_row)
	wanted_label = _mk_label("WANTED", 12, Color(1.0, 0.42, 0.36, 0.95), f_bold)
	wanted_label.visible = false
	wanted_row.add_child(wanted_label)
	for i in 5:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 6)
		pip.color = Color(1, 1, 1, 0.2)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wanted_row.add_child(pip)
		pips.append(pip)

	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size = Vector2(190, 8)
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	health_bar.show_percentage = false
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.18)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(0.40, 0.84, 0.58, 0.95)
	fg.set_corner_radius_all(4)
	health_bar.add_theme_stylebox_override("background", bg)
	health_bar.add_theme_stylebox_override("fill", fg)
	box.add_child(health_bar)


func _style_button(b: Button, active: bool, font_size: int = 17) -> void:
	# v0.7.0 (real-device 6058): every time / pause button now sits on a translucent DARK pill (the old white
	# active pill vanished against the bright sky and left the "낮" label unreadable). Active = emerald-dark
	# pill with a bright accent ring; inactive = navy glass pill. White text on both.
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(0.07, 0.30, 0.24, 0.92)
		sb.border_color = Color(0.55, 0.92, 0.74, 0.95)
	else:
		sb.bg_color = Color(0.04, 0.07, 0.13, 0.72)
		sb.border_color = Color(1.0, 1.0, 1.0, 0.22)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("focus", sb)
	b.add_theme_font_override("font", f_med)
	b.add_theme_font_size_override("font_size", font_size)
	var col := Color(1.0, 1.0, 1.0, 0.98)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", col)
	b.add_theme_color_override("font_pressed_color", col)
	b.add_theme_color_override("font_focus_color", col)


func _build_top_right() -> void:
	var tbox := HBoxContainer.new()
	tbox.name = "TimeToggle"
	tbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tbox.offset_left = -322.0
	tbox.offset_top = 18.0
	tbox.offset_right = -86.0
	tbox.offset_bottom = 62.0
	tbox.alignment = BoxContainer.ALIGNMENT_END
	tbox.add_theme_constant_override("separation", 6)
	game_ui.add_child(tbox)
	var items := [["day", "낮"], ["sunset", "노을"], ["night", "밤"]]
	for it in items:
		var b := Button.new()
		b.text = it[1]
		b.custom_minimum_size = Vector2(64, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_on_time_pressed.bind(it[0]))
		tbox.add_child(b)
		time_btns[it[0]] = b
	var pbtn := Button.new()
	pbtn.name = "PauseButton"
	pbtn.text = "II"
	pbtn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pbtn.offset_left = -74.0
	pbtn.offset_top = 18.0
	pbtn.offset_right = -24.0
	pbtn.offset_bottom = 62.0
	pbtn.focus_mode = Control.FOCUS_NONE
	pbtn.pressed.connect(toggle_pause)
	game_ui.add_child(pbtn)
	_style_button(pbtn, false, 16)
	set_time("day")


func _build_center_bottom() -> void:
	# v0.5.0 layout fix (real-device screenshots): the speed readout and the interact prompt are now two
	# separate, opaque dark pill chips with a 14 px gap — world tail-lights can no longer bleed through
	# the digits and the "하차 · E" prompt no longer crowds "23 km/h". The speed chip hides when on foot.
	speed_label = _mk_label("", 26, Color(1, 1, 1, 0.97), f_bold, true)
	speed_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	speed_label.offset_left = -92.0
	speed_label.offset_right = 92.0
	speed_label.offset_top = -92.0
	speed_label.offset_bottom = -42.0
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	speed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.03, 0.06, 0.12, 0.84)
	ssb.set_corner_radius_all(20)
	ssb.border_color = Color(1.0, 1.0, 1.0, 0.16)
	ssb.set_border_width_all(1)
	ssb.content_margin_left = 14
	ssb.content_margin_right = 14
	ssb.content_margin_top = 4
	ssb.content_margin_bottom = 5
	speed_label.add_theme_stylebox_override("normal", ssb)
	speed_label.visible = false
	game_ui.add_child(speed_label)

	prompt_label = _mk_label("", 16, Color(1, 1, 1, 0.96), f_med)
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.offset_left = -150.0
	prompt_label.offset_right = 150.0
	prompt_label.offset_top = -148.0
	prompt_label.offset_bottom = -106.0
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_label.visible = false
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.03, 0.06, 0.12, 0.84)
	psb.set_corner_radius_all(20)
	psb.border_color = Color(1.0, 1.0, 1.0, 0.16)
	psb.set_border_width_all(1)
	psb.content_margin_left = 16
	psb.content_margin_right = 16
	psb.content_margin_top = 4
	psb.content_margin_bottom = 4
	prompt_label.add_theme_stylebox_override("normal", psb)
	game_ui.add_child(prompt_label)

	hint_label = _mk_label("WASD 이동 · Shift 달리기 · Space 점프 · 마우스 사격/우클릭 조준 · E 탑승/옥상 · T 낮/노을/밤 · Esc 일시정지", 13, Color(1, 1, 1, 0.76), f_med)
	hint_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint_label.offset_left = 26.0
	hint_label.offset_right = 920.0
	hint_label.offset_top = -36.0
	hint_label.offset_bottom = -12.0
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.visible = not touch_mode
	game_ui.add_child(hint_label)

	# Flight altimeter chip (top-centre, only shown while piloting the helicopter)
	alt_label = _mk_label("ALT 0 m", 20, Color(1, 1, 1, 0.96), f_bold, true)
	alt_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	alt_label.offset_left = -150.0
	alt_label.offset_right = 150.0
	alt_label.offset_top = 20.0
	alt_label.offset_bottom = 58.0
	alt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var asb := StyleBoxFlat.new()
	asb.bg_color = Color(0.03, 0.06, 0.12, 0.5)
	asb.set_corner_radius_all(16)
	asb.content_margin_top = 4
	asb.content_margin_bottom = 4
	alt_label.add_theme_stylebox_override("normal", asb)
	alt_label.visible = false
	game_ui.add_child(alt_label)

	toast_label = _mk_label("", 22, Color(1.0, 0.86, 0.52, 1.0), f_bold, true)
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -280.0
	toast_label.offset_right = 280.0
	toast_label.offset_top = 76.0
	toast_label.offset_bottom = 116.0
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.visible = false
	game_ui.add_child(toast_label)


func _build_minimap() -> void:
	minimap = MinimapScript.new()
	minimap.name = "MiniMap"
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.offset_left = -206.0
	minimap.offset_top = 72.0
	minimap.offset_right = -18.0
	minimap.offset_bottom = 260.0
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_ui.add_child(minimap)
	minimap.size = Vector2(188.0, 188.0)
	minimap.setup(main, self)


func _build_touch_controls() -> void:
	if not touch_mode:
		return
	joystick = TouchJoystick.new()
	joystick.name = "Joystick"
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.offset_left = 22.0
	joystick.offset_top = -252.0
	joystick.offset_right = 252.0
	joystick.offset_bottom = -22.0
	game_ui.add_child(joystick)

	# v0.3.1: one unified 공격/조준 button replaces the old separate 조준 + 발사 buttons.
	#  - short tap (< 0.22 s)   -> immediate single shot
	#  - hold >= 0.22 s         -> aim while held (white highlight + label "조준", arm raised)
	#  - release after long hold -> single shot, aim ends
	attack_btn = _mk_touch_button("발사", true, -196.0, -196.0, 148.0)
	attack_btn.down_changed.connect(_on_attack_down_changed)
	attack_btn.released_hold.connect(_on_attack_released)
	jump_btn = _mk_touch_button("점프", false, -174.0, -316.0, 104.0)
	jump_btn.tapped.connect(func(): _jump_q = true)
	enter_btn = _mk_touch_button("탑승", false, -292.0, -316.0, 104.0)
	enter_btn.tapped.connect(func(): _interact_q = true)
	sprint_btn = _mk_touch_button("달리기", false, -314.0, -172.0, 100.0)
	sprint_btn.tapped.connect(_on_sprint_tapped)

	# Flight-only buttons (shown while piloting the helicopter)
	heli_up_btn = _mk_touch_button("상승", true, -196.0, -196.0, 148.0)
	heli_up_btn.down_changed.connect(func(d): btn_heli_up = d)
	heli_down_btn = _mk_touch_button("하강", true, -344.0, -186.0, 116.0)
	heli_down_btn.down_changed.connect(func(d): btn_heli_down = d)
	heli_fail_btn = _mk_touch_button("엔진고장", false, -174.0, -316.0, 104.0)
	heli_fail_btn.tapped.connect(func(): _heli_fail_q = true)
	_set_flight_buttons_visible(false)


func _set_flight_buttons_visible(on: bool) -> void:
	if heli_up_btn == null:
		return
	if on:
		cancel_attack()
	else:
		btn_heli_up = false
		btn_heli_down = false
		heli_up_btn.reset_state()
		heli_down_btn.reset_state()
	_apply_touch_controls_visibility()


func _apply_touch_controls_visibility() -> void:
	# Single source of truth for touch-control visibility: flight mode vs on-foot + phone overlay.
	if joystick == null:
		return
	var show_game: bool = not phone_open and not map_open
	joystick.visible = show_game
	if enter_btn != null:
		enter_btn.visible = show_game
	if flight_mode:
		heli_up_btn.visible = show_game
		heli_down_btn.visible = show_game
		heli_fail_btn.visible = show_game
		attack_btn.visible = false
		jump_btn.visible = false
		sprint_btn.visible = false
	else:
		heli_up_btn.visible = false
		heli_down_btn.visible = false
		heli_fail_btn.visible = false
		attack_btn.visible = show_game
		jump_btn.visible = show_game
		sprint_btn.visible = show_game


func set_phone_open(open: bool) -> void:
	phone_open = open
	if open:
		reset_touch_state()
	_apply_touch_controls_visibility()
	_apply_crosshair_visibility()


func open_big_map() -> void:
	if big_map == null or map_open or phone_open or is_paused or main == null:
		return
	if main.sound != null:
		main.sound.play_ui()
	map_open = true
	big_map.open_map()
	reset_touch_state()
	_apply_touch_controls_visibility()
	_apply_crosshair_visibility()


func on_map_closed() -> void:
	map_open = false
	_apply_touch_controls_visibility()
	_apply_crosshair_visibility()


func _apply_crosshair_visibility() -> void:
	# visible only on foot: hidden in vehicle / helicopter / title / pause / phone / big map / dead
	if crosshair == null:
		return
	var show: bool = not phone_open and not map_open and not is_paused
	if main != null and main.player != null:
		var pl = main.player
		show = show and pl.driving == null and pl.piloting == null and not pl.dead
	else:
		show = false
	if title_box != null and title_box.visible:
		show = false
	if crosshair.visible != show:
		crosshair.visible = show
	if show and main != null and main.player != null:
		crosshair.aiming = bool(btn_aim_held or main.player.aiming)


func show_hitmarker(is_citizen: bool = false) -> void:
	hitmarker_count += 1
	if crosshair != null:
		crosshair.show_hit(is_citizen)


func _mk_touch_button(text: String, hold: bool, off_l: float, off_t: float, sz: float):
	var b = TouchButton.new()
	b.label = text
	b.hold = hold
	b.font = f_bold
	b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = off_l
	b.offset_top = off_t
	b.offset_right = off_l + sz
	b.offset_bottom = off_t + sz
	b.size = Vector2(sz, sz)
	game_ui.add_child(b)
	b.size = Vector2(sz, sz)
	return b


func _on_sprint_tapped() -> void:
	sprint_held = not sprint_held
	if sprint_btn != null:
		sprint_btn.active_state = sprint_held
		sprint_btn.queue_redraw()


func _build_overlays() -> void:
	damage_rect = ColorRect.new()
	damage_rect.name = "DamageFlash"
	damage_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_rect.color = Color(0.85, 0.12, 0.10, 0.0)
	damage_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(damage_rect)

	# Elevator / teleport fade overlay (black, alpha tweened)
	fade_rect = ColorRect.new()
	fade_rect.name = "FadeOverlay"
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0.02, 0.03, 0.06, 0.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)

	# Title intro
	title_box = CenterContainer.new()
	title_box.name = "TitleIntro"
	title_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(title_box)
	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 2)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_box.add_child(tv)
	var t1 := _mk_label("HELLO CITY", 76, Color(1, 1, 1, 0.98), f_bold, true)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(t1)
	var t2 := _mk_label("TOMORROW GAMES  ·  v0.6.0", 20, Color(1.0, 0.86, 0.62, 0.95), f_med, true)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(t2)

	# Pause overlay
	pause_overlay = ColorRect.new()
	pause_overlay.name = "PauseOverlay"
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.color = Color(0.04, 0.06, 0.11, 0.84)
	pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_overlay.visible = false
	root.add_child(pause_overlay)
	var pc := CenterContainer.new()
	pc.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.add_child(pc)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 10)
	pc.add_child(pv)
	var p0 := _mk_label("일시정지", 16, ACCENT, f_bold)
	p0.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(p0)
	var p1 := _mk_label("HELLO CITY", 52, Color(1, 1, 1, 0.98), f_bold)
	p1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(p1)
	var p2 := _mk_label("TOMORROW GAMES  ·  v0.6.0", 15, Color(1, 1, 1, 0.7), f_med)
	p2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(p2)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(10, 16)
	pv.add_child(sp)
	for line in [
		"PC  —  WASD 이동 · Shift 달리기 · Space 점프 · 마우스 좌클릭 사격 · 우클릭 조준",
		"          E 탑승/하차 · 옥상 엘리베이터 · T 낮/노을/밤 · Esc 일시정지",
		"헬기  —  W/S 전후 · A/D 좌우 회전 · Space 상승 · Shift 하강 · K 엔진 고장 · E 하차",
		"모바일  —  왼쪽 조이스틱 이동 · 오른쪽 드래그 시점 · 버튼으로 발사/조준/점프/탑승",
		"          헬기: 조이스틱 기울기 · 상승/하강 · 엔진고장 버튼",
	]:
		var pl := _mk_label(line, 15, Color(1, 1, 1, 0.82), f_med)
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pv.add_child(pl)
	var sp2 := Control.new()
	sp2.custom_minimum_size = Vector2(10, 14)
	pv.add_child(sp2)
	var resume := Button.new()
	resume.text = "계속하기"
	resume.custom_minimum_size = Vector2(220, 50)
	resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resume.focus_mode = Control.FOCUS_NONE
	resume.pressed.connect(toggle_pause)
	pv.add_child(resume)
	_style_button(resume, true, 20)
	pause_mute_btn = Button.new()
	pause_mute_btn.text = "사운드: 켜짐"
	pause_mute_btn.custom_minimum_size = Vector2(220, 44)
	pause_mute_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pause_mute_btn.focus_mode = Control.FOCUS_NONE
	pause_mute_btn.pressed.connect(_on_pause_mute_pressed)
	pv.add_child(pause_mute_btn)
	_style_button(pause_mute_btn, false, 17)
	_refresh_pause_mute_label()


# ---------------------------------------------------------------------------
# Runtime API
# ---------------------------------------------------------------------------

func show_title() -> void:
	title_box.visible = true
	title_box.modulate.a = 1.0
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_interval(2.0)
	tw.tween_property(title_box, "modulate:a", 0.0, 1.1)
	tw.tween_callback(func(): title_box.visible = false)


func set_wanted(level: int) -> void:
	wanted_label.visible = level > 0
	for i in pips.size():
		var active: bool = i < level
		pips[i].color = Color(0.95, 0.28, 0.24, 0.95) if active else Color(1, 1, 1, 0.2)


func set_health(hp: float, max_hp: float) -> void:
	health_bar.max_value = max_hp
	health_bar.value = clampf(hp, 0.0, max_hp)
	var ratio := clampf(hp / max_hp, 0.0, 1.0)
	var col := Color(0.40, 0.84, 0.58, 0.95) if ratio > 0.45 else (Color(0.96, 0.76, 0.30, 0.95) if ratio > 0.22 else Color(0.94, 0.34, 0.30, 0.95))
	var sb := health_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if sb != null:
		sb.bg_color = col


func set_speed(kmh: float) -> void:
	if kmh < 0.0:
		speed_label.text = ""
		speed_label.visible = false
	else:
		speed_label.text = "%d km/h" % int(round(kmh))
		speed_label.visible = true


func set_speed_fx(kmh: float) -> void:
	# v0.7.0 high-speed sensation: subtle edge speed lines ramp in from 50 km/h, full at 95 km/h
	if speed_lines == null:
		return
	var v := 0.0
	if kmh > 50.0 and not phone_open and not map_open and not is_paused and not get_tree().paused:
		v = clampf((kmh - 50.0) / 45.0, 0.0, 1.0)
	speed_lines.set_intensity(v)


func set_interact(text: String) -> void:
	if text == "":
		prompt_label.visible = false
	else:
		prompt_label.text = text
		prompt_label.visible = true


func set_enter_button_label(text: String) -> void:
	if enter_btn != null:
		enter_btn.label = text
		enter_btn.queue_redraw()


func set_flight_mode(on: bool) -> void:
	if flight_mode == on:
		return
	flight_mode = on
	_set_flight_buttons_visible(on)
	if not on:
		alt_label.visible = false
		btn_heli_up = false
		btn_heli_down = false

func set_altitude(alt_m: float, kmh: float) -> void:
	if alt_m < 0.0:
		alt_label.visible = false
		return
	alt_label.visible = true
	alt_label.text = "ALT %d m  ·  %d km/h" % [int(round(alt_m)), int(round(kmh))]


func show_toast(text: String, secs: float = 2.4) -> void:
	toast_label.text = text
	toast_label.visible = true
	toast_label.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_toast_tween.tween_interval(secs)
	_toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.45)
	_toast_tween.tween_callback(func(): toast_label.visible = false)


func fade_teleport(callback: Callable) -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fade_tween.tween_property(fade_rect, "color:a", 1.0, 0.18)
	_fade_tween.tween_callback(callback)
	_fade_tween.tween_interval(0.06)
	_fade_tween.tween_property(fade_rect, "color:a", 0.0, 0.26)


func set_time(preset: String) -> void:
	for k in time_btns.keys():
		_style_button(time_btns[k], k == preset)


func flash_damage() -> void:
	damage_rect.color = Color(0.85, 0.12, 0.10, 0.26)
	if _dmg_tween != null and _dmg_tween.is_valid():
		_dmg_tween.kill()
	_dmg_tween = create_tween()
	_dmg_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_dmg_tween.tween_property(damage_rect, "color:a", 0.0, 0.45)


func reset_touch_state() -> void:
	_look_touch_id = -1
	look_delta = Vector2.ZERO
	cancel_attack()
	btn_fire = false
	sprint_held = false
	btn_heli_up = false
	btn_heli_down = false
	_jump_q = false
	_interact_q = false
	_handbrake_q = false
	_heli_fail_q = false
	for b in [attack_btn, jump_btn, enter_btn, sprint_btn, heli_up_btn, heli_down_btn, heli_fail_btn]:
		if b != null:
			b.reset_state()
	if joystick != null:
		joystick.reset_state()
	if sprint_btn != null:
		sprint_btn.active_state = false
		sprint_btn.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		reset_touch_state()


func _on_time_pressed(preset: String) -> void:
	if main != null and main.sound != null:
		main.sound.play_ui()
	if main != null and main.env_ctrl != null:
		main.env_ctrl.select(preset)


func _on_pause_mute_pressed() -> void:
	if main != null and main.sound != null:
		main.sound.toggle_muted()
	_refresh_pause_mute_label()
	if main != null and main.sound != null:
		main.sound.play_ui()


func _refresh_pause_mute_label() -> void:
	if pause_mute_btn == null:
		return
	var muted: bool = main != null and main.sound != null and main.sound.muted
	pause_mute_btn.text = "사운드: 음소거" if muted else "사운드: 켜짐"


func toggle_pause() -> void:
	if main == null:
		return
	if main.selftest_running:
		return
	if main.sound != null:
		main.sound.play_ui()
	if phone != null and phone.is_open:
		phone.close_phone()
	reset_touch_state()
	is_paused = not is_paused
	get_tree().paused = is_paused
	pause_overlay.visible = is_paused
	game_ui.visible = not is_paused
	_refresh_pause_mute_label()
	if is_paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- queued one-shot inputs consumed by Player / Helicopter ---

func consume_jump() -> bool:
	var q := _jump_q
	_jump_q = false
	return q


func consume_interact() -> bool:
	var q := _interact_q
	_interact_q = false
	return q


func consume_handbrake() -> bool:
	var q := _handbrake_q
	_handbrake_q = false
	return q


func consume_heli_fail() -> bool:
	var q := _heli_fail_q
	_heli_fail_q = false
	return q


func consume_fire() -> bool:
	var q := _fire_q
	_fire_q = false
	return q


func _point_over_control(p: Vector2) -> bool:
	if joystick != null and joystick.visible and joystick.get_global_rect().has_point(p):
		return true
	if phone != null and phone.blocks_point(p):
		return true
	for b in [attack_btn, jump_btn, enter_btn, sprint_btn, heli_up_btn, heli_down_btn, heli_fail_btn]:
		if b != null and b.visible and b.get_global_rect().has_point(p):
			return true
	for tb in time_btns.values():
		if tb != null and tb.visible and tb.get_global_rect().has_point(p):
			return true
	return false


# --- touch look drag (events that miss every control) ---

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if main != null and not main.selftest_running:
			toggle_pause()
		return
	if not touch_mode or is_paused:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _point_over_control(st.position):
				return   # never steal a touch that started on a button / joystick
			if _look_touch_id == -1:
				_look_touch_id = st.index
		elif st.index == _look_touch_id or _look_touch_id == -1:
			_look_touch_id = -1
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _look_touch_id:
			look_delta += sd.relative
