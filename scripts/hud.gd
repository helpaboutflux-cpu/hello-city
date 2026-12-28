extends CanvasLayer
# Clean minimal HUD: title chip, wanted pips, health bar, time-of-day toggle (낮/노을/밤),
# speedometer, contextual prompt, touch controls (joystick + action buttons), pause overlay.

const TouchButton := preload("res://scripts/touch_button.gd")
const TouchJoystick := preload("res://scripts/touch_joystick.gd")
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

var f_bold: Font
var f_med: Font

var root: Control
var game_ui: Control
var joystick
var fire_btn
var aim_btn
var jump_btn
var enter_btn
var sprint_btn
var wanted_label: Label
var pips: Array = []
var health_bar: ProgressBar
var speed_label: Label
var prompt_label: Label
var hint_label: Label
var time_btns: Dictionary = {}
var pause_overlay: Control
var damage_rect: ColorRect
var title_box: Control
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
	_build_touch_controls()
	_build_overlays()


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
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 2)
	return l


func _build_top_left() -> void:
	var box := VBoxContainer.new()
	box.name = "TopLeft"
	box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	box.offset_left = 26.0
	box.offset_top = 18.0
	box.offset_right = 420.0
	box.offset_bottom = 210.0
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_ui.add_child(box)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var title := _mk_label("HELLO CITY", 24, Color(1, 1, 1, 0.96), f_bold, true)
	row.add_child(title)
	var sub := _mk_label("TOMORROW GAMES", 11, Color(1, 1, 1, 0.62), f_med)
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
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.94) if active else Color(0.05, 0.08, 0.14, 0.58)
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
	var col := Color(0.05, 0.08, 0.14) if active else Color(1, 1, 1, 0.92)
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
	speed_label = _mk_label("", 30, Color(1, 1, 1, 0.95), f_bold, true)
	speed_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	speed_label.offset_left = -160.0
	speed_label.offset_right = 160.0
	speed_label.offset_top = -80.0
	speed_label.offset_bottom = -34.0
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_ui.add_child(speed_label)

	prompt_label = _mk_label("", 17, Color(1, 1, 1, 0.95), f_med)
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.offset_left = -220.0
	prompt_label.offset_right = 220.0
	prompt_label.offset_top = -128.0
	prompt_label.offset_bottom = -92.0
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.visible = false
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.05, 0.08, 0.14, 0.62)
	psb.set_corner_radius_all(16)
	psb.content_margin_left = 14
	psb.content_margin_right = 14
	psb.content_margin_top = 4
	psb.content_margin_bottom = 4
	prompt_label.add_theme_stylebox_override("normal", psb)
	game_ui.add_child(prompt_label)

	hint_label = _mk_label("WASD 이동 · Shift 달리기 · Space 점프 · 마우스 사격/우클릭 조준 · E 탑승 · T 낮/노을/밤 · Esc 일시정지", 13, Color(1, 1, 1, 0.72), f_med)
	hint_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint_label.offset_left = 26.0
	hint_label.offset_right = 760.0
	hint_label.offset_top = -36.0
	hint_label.offset_bottom = -12.0
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.visible = not touch_mode
	game_ui.add_child(hint_label)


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

	fire_btn = _mk_touch_button("발사", false, -160.0, -170.0, 116.0)
	fire_btn.down_changed.connect(func(d): btn_fire = d)
	aim_btn = _mk_touch_button("조준", true, -286.0, -160.0, 110.0)
	aim_btn.down_changed.connect(func(d): btn_aim_held = d)
	jump_btn = _mk_touch_button("점프", false, -160.0, -278.0, 92.0)
	jump_btn.tapped.connect(func(): _jump_q = true)
	enter_btn = _mk_touch_button("탑승", false, -278.0, -280.0, 96.0)
	enter_btn.tapped.connect(func(): _interact_q = true)
	sprint_btn = _mk_touch_button("달리기", false, -376.0, -154.0, 84.0)
	sprint_btn.tapped.connect(_on_sprint_tapped)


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
	var t2 := _mk_label("TOMORROW GAMES  ·  v0.1.0", 20, Color(1.0, 0.86, 0.62, 0.95), f_med, true)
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
	var p2 := _mk_label("TOMORROW GAMES  ·  Phase 1  ·  v0.1.0", 15, Color(1, 1, 1, 0.7), f_med)
	p2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(p2)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(10, 16)
	pv.add_child(sp)
	for line in [
		"PC  —  WASD 이동 · Shift 달리기 · Space 점프 · 마우스 좌클릭 사격 · 우클릭 조준",
		"          E 탑승/하차 · T 낮/노을/밤 · Esc 일시정지",
		"모바일  —  왼쪽 조이스틱 이동 · 오른쪽 드래그 시점 · 버튼으로 발사/조준/점프/탑승",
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
	else:
		speed_label.text = "%d km/h" % int(round(kmh))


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


func _on_time_pressed(preset: String) -> void:
	if main != null and main.env_ctrl != null:
		main.env_ctrl.select(preset)


func toggle_pause() -> void:
	if main == null:
		return
	if main.selftest_running:
		return
	is_paused = not is_paused
	get_tree().paused = is_paused
	pause_overlay.visible = is_paused
	game_ui.visible = not is_paused
	if is_paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- queued one-shot inputs consumed by Player ---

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
			if _look_touch_id == -1:
				_look_touch_id = st.index
		elif st.index == _look_touch_id:
			_look_touch_id = -1
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _look_touch_id:
			look_delta += sd.relative
