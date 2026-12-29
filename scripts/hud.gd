extends CanvasLayer
# Clean minimal HUD — v1.0.0 icon-based modern HUD.
#  · top-left: HELLO CITY title chip, wanted pips, health bar
#  · top-right: 3 weather icons (낮/노을/밤) · settings gear · phone icon · pause icon (all PNG icons)
#  · on foot  : left joystick + right icon buttons (crosshair attack/aim, jump, sprint, contextual
#               car_enter / enter_door / car_exit button) — unified attack/aim state machine kept.
#  · driving  : automatically swaps the on-foot controls for the driving set:
#                 left  = rotatable steering wheel (touch_steering_wheel.gd, ±120°, steer -1..+1)
#                 right = tall gas pedal + wide brake/reverse pedal (touch_pedal.gd)
#                         + car_exit icon button + horn icon button
#                 centre bottom = semicircular speedometer + km/h + gear P/D/R (speedometer.gd)
#               (settings can switch the scheme to 조이스틱 — joystick + pedals — at any time)
#  · settings : modern dark-glass settings panel (settings_ui.gd)
#  · phone    : in-game smartphone (phone_ui.gd) with PNG app icons, status bar and notch

const TouchButton := preload("res://scripts/touch_button.gd")
const TouchJoystick := preload("res://scripts/touch_joystick.gd")
const TouchSteeringWheel := preload("res://scripts/touch_steering_wheel.gd")
const TouchPedal := preload("res://scripts/touch_pedal.gd")
const SpeedometerScript := preload("res://scripts/speedometer.gd")
const MinimapScript := preload("res://scripts/minimap.gd")
const BigMapScript := preload("res://scripts/big_map.gd")
const CrosshairScript := preload("res://scripts/crosshair.gd")
const PhoneUIScript := preload("res://scripts/phone_ui.gd")
const SettingsUIScript := preload("res://scripts/settings_ui.gd")
const SpeedLinesScript := preload("res://scripts/speed_lines.gd")

const ICON_DIR := "res://assets/icons/"
const ICON_NAMES := [
	"ui_jump", "ui_sprint", "ui_crosshair", "ui_enter_door", "ui_car_enter",
	"ui_steering_wheel", "ui_pedal_gas", "ui_pedal_brake", "ui_car_exit", "ui_horn", "ui_headlight",
	"ui_sun", "ui_sunset", "ui_moon", "ui_settings", "ui_phone", "ui_pause",
	"ui_sound_on", "ui_sound_off", "ui_close", "ui_back", "ui_home", "ui_joystick",
	"ui_app_time", "ui_app_map", "ui_app_garage", "ui_app_camera", "ui_app_shield", "ui_app_settings",
]
const ACCENT := Color(1.0, 0.80, 0.45)

var main
var touch_mode := false
var is_paused := false
var settings_open := false

# Input state read by Player / Vehicle
var move_vec: Vector2 = Vector2.ZERO
var look_delta: Vector2 = Vector2.ZERO
var btn_fire: bool = false
var btn_aim_held: bool = false
var sprint_held: bool = false
var _jump_q: bool = false
var _interact_q: bool = false
var _handbrake_q: bool = false

# v1.0.0 driving controls state
var drive_mode: bool = false          # true while seated in a vehicle (not helicopter)
var drive_scheme: String = "wheel"    # "wheel" (핸들 + 페달, default) | "joystick" (조이스틱 + 페달)
var drive_steer: float = 0.0          # steering wheel output: -1.0 LEFT .. +1.0 RIGHT
var drive_throttle: float = 0.0       # pedals: +1 gas .. -1 brake/reverse
var horn_count: int = 0

# v0.3.1 unified attack/aim button state machine
const ATTACK_AIM_HOLD_SEC := 0.22
var _fire_q: bool = false
var _attack_held: bool = false
var _attack_hold_t: float = 0.0
var _attack_aiming: bool = false

var f_bold: Font
var f_med: Font
var ui_icons: Dictionary = {}

var root: Control
var game_ui: Control
var joystick
var attack_btn
var jump_btn
var enter_btn
var sprint_btn
var steering_wheel
var gas_pedal
var brake_pedal
var exit_btn
var horn_btn
var speedometer
var settings_ui
var settings_btn
var pause_btn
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


func _icon(name: String) -> Texture2D:
	if ui_icons.has(name):
		return ui_icons[name]
	var p := ICON_DIR + name + ".png"
	if ResourceLoader.exists(p):
		var t: Texture2D = load(p)
		ui_icons[name] = t
		return t
	return null


func _load_icons() -> void:
	for n in ICON_NAMES:
		_icon(String(n))


func setup(main_node) -> void:
	main = main_node
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	f_bold = load("res://assets/fonts/Pretendard-Bold.otf")
	f_med = load("res://assets/fonts/Pretendard-Medium.otf")
	touch_mode = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--touch-ui")
	_load_icons()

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
	_build_drive_controls()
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
	# v0.7.0 — radial speed lines at the screen edges while driving fast (on top)
	speed_lines = SpeedLinesScript.new()
	speed_lines.name = "SpeedLines"
	game_ui.add_child(speed_lines)
	speed_lines.size = game_ui.size
	# v1.0.0 — dark-glass settings panel (topmost)
	settings_ui = SettingsUIScript.new()
	settings_ui.name = "SettingsUI"
	game_ui.add_child(settings_ui)
	settings_ui.setup(self, main)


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
	# v1.0.0 auto drive-mode: seated in a car -> hide on-foot controls, show steering wheel + pedals + speedo
	var driving_now: bool = false
	if main != null and main.player != null:
		driving_now = main.player.driving != null and not flight_mode
	if driving_now != drive_mode:
		drive_mode = driving_now
		if steering_wheel != null:
			steering_wheel.reset_state()
		if gas_pedal != null:
			gas_pedal.reset_state()
		if brake_pedal != null:
			brake_pedal.reset_state()
		if exit_btn != null:
			exit_btn.reset_state()
		if horn_btn != null:
			horn_btn.reset_state()
		if joystick != null:
			joystick.reset_state()
		_apply_touch_controls_visibility()
		_apply_crosshair_visibility()
	var can_input: bool = not is_paused and not get_tree().paused and not phone_open and not map_open and not settings_open
	# steering wheel output (-1 left .. +1 right)
	if steering_wheel != null and steering_wheel.visible and can_input:
		drive_steer = steering_wheel.steer_value
	else:
		drive_steer = 0.0
	# pedal output (+1 gas .. -1 brake / reverse)
	var th := 0.0
	if gas_pedal != null and gas_pedal.visible and gas_pedal.is_down and can_input:
		th += 1.0
	if brake_pedal != null and brake_pedal.visible and brake_pedal.is_down and can_input:
		th -= 1.0
	drive_throttle = clampf(th, -1.0, 1.0)
	# v0.3.1: publish the virtual joystick to Player / Vehicle / Helicopter (on foot & joystick scheme).
	if joystick != null and joystick.visible and not is_paused and not get_tree().paused and not phone_open and not map_open and not settings_open:
		move_vec = joystick.value
	else:
		move_vec = Vector2.ZERO
	# speedometer (bottom-centre while driving)
	if speedometer != null:
		if drive_mode and main != null and main.player != null and main.player.driving != null and not phone_open and not map_open and not settings_open and not is_paused:
			var veh = main.player.driving
			var kmh: float = veh.speed_kmh()
			var vf: float = 0.0
			if veh.get("vel_fwd") != null:
				vf = float(veh.get("vel_fwd"))
			var gear: String = "P"
			if vf < -0.25 or (absf(vf) <= 0.25 and drive_throttle < -0.05):
				gear = "R"
			elif absf(vf) > 0.25 or drive_throttle > 0.05 or absf(move_vec.y) > 0.12:
				gear = "D"
			speedometer.set_values(kmh, gear)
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
	# every pause button sits on a translucent DARK pill (active = emerald-dark pill + bright ring)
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


func _style_icon_button(b: Button, active: bool) -> void:
	# v1.0.0 icon button on a translucent DARK glass pill (same dark-pill contract as v0.7.0, verified T63)
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(0.07, 0.30, 0.24, 0.92)
		sb.border_color = Color(0.55, 0.92, 0.74, 0.95)
	else:
		sb.bg_color = Color(0.04, 0.07, 0.13, 0.74)
		sb.border_color = Color(1.0, 1.0, 1.0, 0.24)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("focus", sb)
	b.add_theme_font_override("font", f_med)
	b.add_theme_font_size_override("font_size", 14)
	var col := Color(1.0, 1.0, 1.0, 0.98)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", col)
	b.add_theme_color_override("font_pressed_color", col)
	b.add_theme_color_override("font_focus_color", col)
	var icol := Color(1.0, 1.0, 1.0, 0.96)
	b.add_theme_color_override("icon_normal_color", icol)
	b.add_theme_color_override("icon_hover_color", icol)
	b.add_theme_color_override("icon_pressed_color", icol)
	b.add_theme_color_override("icon_focus_color", icol)


func _mk_top_icon_button(node_name: String, icon_name: String, off_r: float, off_w: float, top: float, h: float) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = ""
	b.icon = _icon(icon_name)
	b.expand_icon = true
	b.focus_mode = Control.FOCUS_NONE
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b.offset_left = off_r
	b.offset_right = off_r + off_w
	b.offset_top = top
	b.offset_bottom = top + h
	game_ui.add_child(b)
	_style_icon_button(b, false)
	return b


func _build_top_right() -> void:
	# top-right icon row (top 14..58, right margin 18): 3 weather icons · 설정 · (폰: phone_ui) · 일시정지
	var items := [["day", "ui_sun"], ["sunset", "ui_sunset"], ["night", "ui_moon"]]
	for i in items.size():
		var id: String = String(items[i][0])
		var b := _mk_top_icon_button("Time_" + id, String(items[i][1]), -316.0 + float(i) * 46.0, 44.0, 14.0, 44.0)
		b.pressed.connect(_on_time_pressed.bind(id))
		time_btns[id] = b
	settings_btn = _mk_top_icon_button("SettingsButton", "ui_settings", -162.0, 44.0, 14.0, 44.0)
	settings_btn.pressed.connect(open_settings)
	pause_btn = _mk_top_icon_button("PauseButton", "ui_pause", -62.0, 44.0, 14.0, 44.0)
	pause_btn.pressed.connect(toggle_pause)
	set_time("day")


func _build_center_bottom() -> void:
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
	prompt_label.offset_top = -206.0
	prompt_label.offset_bottom = -164.0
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

	# v0.3.1/v1.0.0 unified 공격/조준 button (icon: crosshair)
	#  - short tap (< 0.22 s)   -> immediate single shot
	#  - hold >= 0.22 s         -> aim while held (accent highlight, label "조준")
	#  - release after long hold -> single shot, aim ends
	attack_btn = _mk_touch_button("발사", true, -196.0, -196.0, 148.0, "ui_crosshair", "", 0.46)
	attack_btn.down_changed.connect(_on_attack_down_changed)
	attack_btn.released_hold.connect(_on_attack_released)
	jump_btn = _mk_touch_button("점프", false, -174.0, -316.0, 104.0, "ui_jump")
	jump_btn.tapped.connect(func(): _jump_q = true)
	enter_btn = _mk_touch_button("탑승", false, -292.0, -316.0, 104.0, "ui_car_enter", "탑승")
	enter_btn.tapped.connect(func(): _interact_q = true)
	sprint_btn = _mk_touch_button("달리기", false, -314.0, -172.0, 100.0, "ui_sprint")
	sprint_btn.tapped.connect(_on_sprint_tapped)

	# Flight-only buttons (shown while piloting the helicopter) — text labels kept as before
	heli_up_btn = _mk_touch_button("상승", true, -196.0, -196.0, 148.0)
	heli_up_btn.down_changed.connect(func(d): btn_heli_up = d)
	heli_down_btn = _mk_touch_button("하강", true, -344.0, -186.0, 116.0)
	heli_down_btn.down_changed.connect(func(d): btn_heli_down = d)
	heli_fail_btn = _mk_touch_button("엔진고장", false, -174.0, -316.0, 104.0)
	heli_fail_btn.tapped.connect(func(): _heli_fail_q = true)
	_set_flight_buttons_visible(false)


func _build_drive_controls() -> void:
	if not touch_mode:
		return
	# left-bottom: rotatable steering wheel (248 x 248)
	steering_wheel = TouchSteeringWheel.new()
	steering_wheel.name = "SteeringWheel"
	steering_wheel.icon_tex = _icon("ui_steering_wheel")
	steering_wheel.font = f_med
	steering_wheel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	steering_wheel.offset_left = 20.0
	steering_wheel.offset_top = -268.0
	steering_wheel.offset_right = 268.0
	steering_wheel.offset_bottom = -20.0
	game_ui.add_child(steering_wheel)

	# right-bottom: tall gas pedal (94 x 210) + wide brake/reverse pedal (106 x 152) to its left
	brake_pedal = TouchPedal.new()
	brake_pedal.name = "BrakePedal"
	brake_pedal.kind = "brake"
	brake_pedal.caption = "브레이크"
	brake_pedal.accent = Color(0.94, 0.42, 0.36)
	brake_pedal.icon_tex = _icon("ui_pedal_brake")
	brake_pedal.font = f_med
	brake_pedal.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	brake_pedal.offset_left = -232.0
	brake_pedal.offset_right = -126.0
	brake_pedal.offset_top = -172.0
	brake_pedal.offset_bottom = -20.0
	game_ui.add_child(brake_pedal)

	gas_pedal = TouchPedal.new()
	gas_pedal.name = "GasPedal"
	gas_pedal.kind = "gas"
	gas_pedal.caption = "가속"
	gas_pedal.accent = Color(0.36, 0.84, 0.60)
	gas_pedal.icon_tex = _icon("ui_pedal_gas")
	gas_pedal.font = f_med
	gas_pedal.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	gas_pedal.offset_left = -118.0
	gas_pedal.offset_right = -24.0
	gas_pedal.offset_top = -248.0
	gas_pedal.offset_bottom = -20.0
	game_ui.add_child(gas_pedal)

	# exit car icon button (above the gas pedal, no overlap) — 72 x 72
	exit_btn = _mk_touch_button("하차", false, -96.0, -336.0, 72.0, "ui_car_exit", "하차")
	exit_btn.name = "CarExitButton"
	exit_btn.tapped.connect(func(): _interact_q = true)

	# horn icon button (above the brake pedal) — 64 x 64
	horn_btn = _mk_touch_button("경적", false, -194.0, -270.0, 64.0, "ui_horn")
	horn_btn.name = "HornButton"
	horn_btn.tapped.connect(_on_horn_tapped)

	# centre-bottom speedometer (240 x 144) — clear gap between the wheel (ends x=268) and pedals (start x=1280-130=1150)
	speedometer = SpeedometerScript.new()
	speedometer.name = "Speedometer"
	speedometer.font_bold = f_bold
	speedometer.font_med = f_med
	speedometer.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	speedometer.offset_left = -120.0
	speedometer.offset_right = 120.0
	speedometer.offset_top = -158.0
	speedometer.offset_bottom = -14.0
	game_ui.add_child(speedometer)
	_apply_drive_controls_visibility(false)


func _apply_drive_controls_visibility(show_drive: bool) -> void:
	if steering_wheel != null:
		steering_wheel.visible = show_drive and drive_scheme == "wheel"
	if gas_pedal != null:
		gas_pedal.visible = show_drive
	if brake_pedal != null:
		brake_pedal.visible = show_drive
	if exit_btn != null:
		exit_btn.visible = show_drive
	if horn_btn != null:
		horn_btn.visible = show_drive
	if speedometer != null:
		speedometer.visible = show_drive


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
	# Single source of truth for touch-control visibility: flight / driving / on-foot + overlays.
	if joystick == null:
		return
	var show_game: bool = not phone_open and not map_open and not settings_open and not is_paused
	if flight_mode:
		joystick.visible = show_game
		if enter_btn != null:
			enter_btn.visible = false
		heli_up_btn.visible = show_game
		heli_down_btn.visible = show_game
		heli_fail_btn.visible = show_game
		attack_btn.visible = false
		jump_btn.visible = false
		sprint_btn.visible = false
		_apply_drive_controls_visibility(false)
	elif drive_mode:
		# on-foot buttons + joystick hidden; steering wheel (or joystick in joystick scheme) + pedals shown
		joystick.visible = show_game and drive_scheme == "joystick"
		if enter_btn != null:
			enter_btn.visible = false
		heli_up_btn.visible = false
		heli_down_btn.visible = false
		heli_fail_btn.visible = false
		attack_btn.visible = false
		jump_btn.visible = false
		sprint_btn.visible = false
		_apply_drive_controls_visibility(show_game)
		if not show_game and speedometer != null:
			speedometer.visible = false
	else:
		joystick.visible = show_game
		if enter_btn != null:
			enter_btn.visible = show_game
		heli_up_btn.visible = false
		heli_down_btn.visible = false
		heli_fail_btn.visible = false
		attack_btn.visible = show_game
		jump_btn.visible = show_game
		sprint_btn.visible = show_game
		_apply_drive_controls_visibility(false)
	# speed_label chip is only used on foot (driving shows the speedometer)
	if speed_label != null and speed_label.visible:
		speed_label.visible = (not drive_mode)
	if prompt_label != null and prompt_label.visible and drive_mode and touch_mode:
		prompt_label.visible = false


func set_settings_open(open: bool) -> void:
	settings_open = open
	if open:
		reset_touch_state()
		if phone != null and phone.is_open:
			phone.close_phone()
	_apply_touch_controls_visibility()
	_apply_crosshair_visibility()


func open_settings() -> void:
	if settings_ui == null or settings_ui.is_open:
		return
	if is_paused or main == null:
		return
	if main.sound != null:
		main.sound.play_ui()
	settings_ui.open_settings()


func set_drive_scheme(id: String) -> void:
	if id != "wheel" and id != "joystick":
		id = "wheel"
	drive_scheme = id
	if steering_wheel != null:
		steering_wheel.reset_state()
	if joystick != null:
		joystick.reset_state()
	_apply_touch_controls_visibility()


func set_phone_open(open: bool) -> void:
	phone_open = open
	if open:
		reset_touch_state()
	_apply_touch_controls_visibility()
	_apply_crosshair_visibility()


func open_big_map() -> void:
	if big_map == null or map_open or phone_open or settings_open or is_paused or main == null:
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
	# visible only on foot: hidden in vehicle / helicopter / title / pause / phone / big map / settings / dead
	if crosshair == null:
		return
	var show: bool = not phone_open and not map_open and not settings_open and not is_paused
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


func _mk_touch_button(text: String, hold: bool, off_l: float, off_t: float, sz: float, icon_name: String = "", caption_text: String = "", icon_scale: float = 0.50):
	var b = TouchButton.new()
	b.label = text
	b.caption = caption_text
	b.hold = hold
	b.font = f_bold
	if icon_name != "":
		b.icon_tex = _icon(icon_name)
		b.icon_scale = icon_scale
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


func _on_horn_tapped() -> void:
	horn_count += 1
	if main != null and main.sound != null:
		main.sound.play("ui_tap", -2.0, 0.72)
	if horn_btn != null:
		horn_btn.active_state = true
		horn_btn.queue_redraw()
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_interval(0.18)
		tw.tween_callback(func():
			if horn_btn != null:
				horn_btn.active_state = false
				horn_btn.queue_redraw())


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
	var t2 := _mk_label("TOMORROW GAMES  ·  v1.0.0", 20, Color(1.0, 0.86, 0.62, 0.95), f_med, true)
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
	var p2 := _mk_label("TOMORROW GAMES  ·  v1.0.0", 15, Color(1, 1, 1, 0.7), f_med)
	p2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(p2)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(10, 16)
	pv.add_child(sp)
	for line in [
		"PC  —  WASD 이동 · Shift 달리기 · Space 점프 · 마우스 좌클릭 사격 · 우클릭 조준",
		"          E 탑승/하차 · 옥상 엘리베이터 · T 낮/노을/밤 · Esc 일시정지",
		"헬기  —  W/S 전후 · A/D 좌우 회전 · Space 상승 · Shift 하강 · K 엔진 고장 · E 하차",
		"모바일  —  왼쪽 조이스틱 이동 · 오른쪽 드래그 시점 · 아이콘 버튼(점프/달리기/공격/탑승)",
		"운전  —  왼쪽 스티어링 휠 · 오른쪽 가속/브레이크 페달 · 하차 아이콘 (설정에서 조이스틱 전환)",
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
	if drive_mode:
		# driving uses the centre-bottom speedometer (speedometer.gd) instead of this chip
		speed_label.visible = false
		return
	if kmh < 0.0:
		speed_label.text = ""
		speed_label.visible = false
	else:
		speed_label.text = "%d km/h" % int(round(kmh))
		speed_label.visible = true


func set_speed_fx(kmh: float) -> void:
	if speed_lines == null:
		return
	var v := 0.0
	if kmh > 50.0 and not phone_open and not map_open and not settings_open and not is_paused and not get_tree().paused:
		v = clampf((kmh - 50.0) / 45.0, 0.0, 1.0)
	speed_lines.set_intensity(v)


func set_interact(text: String) -> void:
	if text == "":
		prompt_label.visible = false
	else:
		prompt_label.text = text
		prompt_label.visible = not (drive_mode and touch_mode and not phone_open and not map_open and not settings_open and not is_paused)


func set_enter_button_label(text: String) -> void:
	if enter_btn != null:
		enter_btn.label = text
		enter_btn.caption = text
		var icon_name := "ui_car_enter"
		if text == "하차":
			icon_name = "ui_car_exit"
		elif text == "복구":
			icon_name = "ui_settings"
		elif text == "나가기" or text == "들어가기" or text == "옥상" or text == "1층":
			icon_name = "ui_enter_door"
		enter_btn.icon_tex = _icon(icon_name)
		enter_btn.queue_redraw()


func set_flight_mode(on: bool) -> void:
	if flight_mode == on:
		return
	flight_mode = on
	if on and drive_mode:
		drive_mode = false
	_set_flight_buttons_visible(on)
	if not on:
		alt_label.visible = false
		btn_heli_up = false
		btn_heli_down = false
	_apply_touch_controls_visibility()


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
		_style_icon_button(time_btns[k], k == preset)
		time_btns[k].queue_redraw()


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
	drive_steer = 0.0
	drive_throttle = 0.0
	for b in [attack_btn, jump_btn, enter_btn, sprint_btn, heli_up_btn, heli_down_btn, heli_fail_btn, exit_btn, horn_btn]:
		if b != null:
			b.reset_state()
	if joystick != null:
		joystick.reset_state()
	if steering_wheel != null:
		steering_wheel.reset_state()
	if gas_pedal != null:
		gas_pedal.reset_state()
	if brake_pedal != null:
		brake_pedal.reset_state()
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
	if settings_ui != null and settings_ui.is_open:
		settings_ui.close_settings()
	reset_touch_state()
	is_paused = not is_paused
	get_tree().paused = is_paused
	pause_overlay.visible = is_paused
	game_ui.visible = not is_paused
	_refresh_pause_mute_label()
	_apply_touch_controls_visibility()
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
	if settings_open:
		return true
	if joystick != null and joystick.visible and joystick.get_global_rect().has_point(p):
		return true
	if steering_wheel != null and steering_wheel.visible and steering_wheel.get_global_rect().grow(8.0).has_point(p):
		return true
	for pd in [gas_pedal, brake_pedal]:
		if pd != null and pd.visible and pd.get_global_rect().grow(6.0).has_point(p):
			return true
	if phone != null and phone.blocks_point(p):
		return true
	for b in [attack_btn, jump_btn, enter_btn, sprint_btn, heli_up_btn, heli_down_btn, heli_fail_btn, exit_btn, horn_btn]:
		if b != null and b.visible and b.get_global_rect().has_point(p):
			return true
	for tb in time_btns.values():
		if tb != null and tb.visible and tb.get_global_rect().has_point(p):
			return true
	for tb2 in [settings_btn, pause_btn]:
		if tb2 != null and tb2.visible and tb2.get_global_rect().has_point(p):
			return true
	return false


# --- touch look drag (events that miss every control) ---

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if main != null and not main.selftest_running:
			if settings_open and settings_ui != null:
				settings_ui.close_settings()
			else:
				toggle_pause()
		return
	if not touch_mode or is_paused or settings_open or phone_open or map_open:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _point_over_control(st.position):
				return   # never steal a touch that started on a button / joystick / wheel / pedal
			if _look_touch_id == -1:
				_look_touch_id = st.index
		elif st.index == _look_touch_id or _look_touch_id == -1:
			_look_touch_id = -1
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _look_touch_id:
			look_delta += sd.relative
