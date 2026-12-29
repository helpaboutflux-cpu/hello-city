extends Control
# Hello City v1.0.0 — modern dark-glass Settings panel (opened from the top-bar gear icon or from
# the smartphone 설정 app). Sections:
#   · 운전 조작 방식 : 핸들 + 페달 (default)  <->  조이스틱     (instant switch, live while driving)
#   · 사운드          : ON/OFF icon toggle + master volume slider
#   · 시간대          : 낮 / 노을 / 밤 icon buttons
#   · 카메라 감도     : sensitivity slider (0.4x .. 2.0x)
#   · 수배 해제       : shield icon button (clears wanted / stand-down police)
#   · 버전 표시       : Hello City v1.0.0 · Tomorrow Games · Vulkan
#   · 계속하기 / 닫기(X)
# All buttons are PhoneButtons (raw InputEventScreenTouch) and sliders are TouchSliders (raw touch),
# so every control works on a real device without relying on emulated mouse input.

const PhoneButton := preload("res://scripts/phone_button.gd")
const TouchSlider := preload("res://scripts/touch_slider.gd")
const ICON_DIR := "res://assets/icons/"
const VERSION_STR := "Hello City v1.0.0 · Tomorrow Games · Vulkan"
const PANEL_W := 620.0
const PANEL_H := 612.0
const SENS_MIN := 0.4
const SENS_MAX := 2.0

var hud
var main
var is_open: bool = false
var _built: bool = false
var _paused_by_me: bool = false
var _tween: Tween

var dim: ColorRect
var panel: Panel
var version_label: Label
var scheme_btns: Dictionary = {}
var sound_toggle
var sound_status_label: Label
var volume_slider
var volume_label: Label
var time_btns: Dictionary = {}
var sensitivity_slider
var sensitivity_value_label: Label
var clear_wanted_btn
var wanted_status_label: Label
var continue_btn
var close_btn


func setup(hud_node, main_node) -> void:
	hud = hud_node
	main = main_node
	name = "SettingsUI"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	_built = true


func _icon(n: String) -> Texture2D:
	var p := ICON_DIR + n + ".png"
	if ResourceLoader.exists(p):
		return load(p)
	return null


func _mk_label(text: String, fs: int, col: Color, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", hud.f_bold if bold else hud.f_med)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _mk_btn(style: String, label: String, icon_name: String, accent: Color = Color(0.55, 0.68, 0.86)) -> Control:
	var b = PhoneButton.new()
	b.style = style
	b.label = label
	b.icon_tex = _icon(icon_name) if icon_name != "" else null
	b.accent = accent
	b.font_bold = hud.f_bold
	b.font_med = hud.f_med
	return b


func _tap(btn, cb: Callable) -> void:
	btn.tapped.connect(func():
		if main != null and main.sound != null:
			main.sound.play_ui()
		cb.call())


func _card(parent: VBoxContainer, title: String, sub: String = "") -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.14, 0.20, 0.92)
	sb.border_color = Color(1, 1, 1, 0.07)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	head.add_child(_mk_label(title, 15, Color(0.95, 0.97, 0.99), true))
	if sub != "":
		var s := _mk_label(sub, 11, Color(0.62, 0.69, 0.78))
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(s)
	return v


func _row(parent: VBoxContainer, sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(h)
	return h


func _build() -> void:
	dim = ColorRect.new()
	dim.name = "SettingsDim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.015, 0.025, 0.05, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.visible = false
	add_child(dim)

	panel = Panel.new()
	panel.name = "SettingsPanel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -PANEL_W * 0.5
	panel.offset_right = PANEL_W * 0.5
	panel.offset_top = -PANEL_H * 0.5
	panel.offset_bottom = PANEL_H * 0.5
	panel.pivot_offset = Vector2(PANEL_W * 0.5, PANEL_H * 0.5)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.04, 0.055, 0.095, 0.975)
	psb.border_color = Color(0.56, 0.63, 0.74, 0.34)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(30)
	panel.add_theme_stylebox_override("panel", psb)
	panel.visible = false
	add_child(panel)

	var v := VBoxContainer.new()
	v.name = "SettingsVBox"
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 24.0
	v.offset_right = -24.0
	v.offset_top = 16.0
	v.offset_bottom = -16.0
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)

	# ---- header ----
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.custom_minimum_size = Vector2(0, 42)
	v.add_child(head)
	var gear_tex := _icon("ui_settings")
	if gear_tex != null:
		var ic := TextureRect.new()
		ic.texture = gear_tex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(30, 30)
		ic.modulate = Color(1.0, 0.80, 0.45, 0.98)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(ic)
	head.add_child(_mk_label("설정", 26, Color(0.98, 0.99, 1.0), true))
	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hsp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(hsp)
	version_label = _mk_label(VERSION_STR, 12, Color(0.62, 0.69, 0.78))
	version_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(version_label)
	close_btn = _mk_btn("page", "", "ui_close")
	close_btn.name = "SettingsCloseButton"
	close_btn.custom_minimum_size = Vector2(44, 40)
	head.add_child(close_btn)
	_tap(close_btn, func(): close_settings())

	# ---- 1) 운전 조작 방식 ----
	var c1 := _card(v, "운전 조작", "차량 탑승 중 컨트롤")
	var r1 := _row(c1, 8)
	for it in [["wheel", "핸들 + 페달", "ui_steering_wheel", Color(1.0, 0.80, 0.45)],
			["joystick", "조이스틱", "ui_joystick", Color(0.44, 0.66, 0.94)]]:
		var b = _mk_btn("pill", String(it[1]), String(it[2]), it[3])
		b.name = "Scheme_" + String(it[0])
		b.custom_minimum_size = Vector2(0, 46)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r1.add_child(b)
		scheme_btns[String(it[0])] = b
		var sid: String = String(it[0])
		_tap(b, func(): _on_scheme(sid))

	# ---- 2) 사운드 ----
	var c2 := _card(v, "사운드")
	sound_toggle = _mk_btn("toggle", "사운드", "ui_sound_on", Color(0.40, 0.86, 0.62))
	sound_toggle.name = "SoundToggle"
	sound_toggle.custom_minimum_size = Vector2(0, 44)
	c2.add_child(sound_toggle)
	_tap(sound_toggle, func(): _on_sound_toggle())
	var r2 := _row(c2, 10)
	var vl := _mk_label("마스터 음량", 13, Color(0.80, 0.85, 0.92))
	vl.custom_minimum_size = Vector2(96, 0)
	vl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r2.add_child(vl)
	volume_slider = TouchSlider.new()
	volume_slider.name = "VolumeSlider"
	volume_slider.min_value = 0.0
	volume_slider.max_value = 1.0
	volume_slider.value = 1.0
	volume_slider.accent = Color(0.40, 0.86, 0.62)
	volume_slider.custom_minimum_size = Vector2(0, 38)
	volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume_slider.value_changed.connect(_on_volume_changed)
	r2.add_child(volume_slider)
	volume_label = _mk_label("100%", 13, Color(0.86, 0.90, 0.96))
	volume_label.custom_minimum_size = Vector2(52, 0)
	volume_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	volume_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r2.add_child(volume_label)

	# ---- 3) 시간대 ----
	var c3 := _card(v, "시간대")
	var r3 := _row(c3, 8)
	for it in [["day", "낮", "ui_sun", Color(0.94, 0.72, 0.32)],
			["sunset", "노을", "ui_sunset", Color(0.92, 0.52, 0.34)],
			["night", "밤", "ui_moon", Color(0.46, 0.58, 0.88)]]:
		var b = _mk_btn("pill", String(it[1]), String(it[2]), it[3])
		b.custom_minimum_size = Vector2(0, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r3.add_child(b)
		time_btns[String(it[0])] = b
		var pid: String = String(it[0])
		_tap(b, func(): _on_time(pid))

	# ---- 4) 카메라 감도 ----
	var c4 := _card(v, "카메라 감도")
	var r4 := _row(c4, 10)
	var cl := _mk_label("시점 회전 속도", 13, Color(0.80, 0.85, 0.92))
	cl.custom_minimum_size = Vector2(96, 0)
	cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r4.add_child(cl)
	sensitivity_slider = TouchSlider.new()
	sensitivity_slider.name = "SensitivitySlider"
	sensitivity_slider.min_value = SENS_MIN
	sensitivity_slider.max_value = SENS_MAX
	sensitivity_slider.value = 0.375
	sensitivity_slider.accent = Color(0.52, 0.70, 0.96)
	sensitivity_slider.custom_minimum_size = Vector2(0, 38)
	sensitivity_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sensitivity_slider.value_changed.connect(_on_sensitivity_changed)
	r4.add_child(sensitivity_slider)
	sensitivity_value_label = _mk_label("1.00×", 13, Color(0.86, 0.90, 0.96))
	sensitivity_value_label.custom_minimum_size = Vector2(52, 0)
	sensitivity_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sensitivity_value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r4.add_child(sensitivity_value_label)

	# ---- 5) 수배 해제 ----
	var c5 := _card(v, "수배")
	var r5 := _row(c5, 10)
	clear_wanted_btn = _mk_btn("pill", "수배 해제", "ui_app_shield", Color(0.86, 0.46, 0.42))
	clear_wanted_btn.name = "ClearWantedButton"
	clear_wanted_btn.custom_minimum_size = Vector2(176, 44)
	r5.add_child(clear_wanted_btn)
	_tap(clear_wanted_btn, func(): _on_clear_wanted())
	wanted_status_label = _mk_label("현재 수배 0", 13, Color(0.78, 0.83, 0.90))
	wanted_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wanted_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wanted_status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r5.add_child(wanted_status_label)

	# ---- footer ----
	continue_btn = _mk_btn("pill", "계속하기", "", Color(0.40, 0.86, 0.62))
	continue_btn.name = "ContinueButton"
	continue_btn.custom_minimum_size = Vector2(0, 48)
	continue_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(continue_btn)
	_tap(continue_btn, func(): close_settings())


# ---------------------------------------------------------------------------
# Open / close
# ---------------------------------------------------------------------------

func open_settings() -> void:
	if not _built or is_open:
		return
	is_open = true
	visible = true
	if hud != null:
		hud.set_settings_open(true)
	_refresh_all()
	dim.visible = true
	panel.visible = true
	dim.color = Color(0.015, 0.025, 0.05, 0.0)
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.94, 0.94)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_parallel(true)
	_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(dim, "color:a", 0.62, 0.18)
	_tween.tween_property(panel, "modulate:a", 1.0, 0.18)
	_tween.tween_property(panel, "scale", Vector2.ONE, 0.22)
	# pause the world while the panel is open (never during headless selftest)
	if main != null and not main.selftest_running and not get_tree().paused:
		get_tree().paused = true
		_paused_by_me = true


func close_settings() -> void:
	if not is_open:
		return
	is_open = false
	if hud != null:
		hud.set_settings_open(false)
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_parallel(true)
	_tween.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(dim, "color:a", 0.0, 0.14)
	_tween.tween_property(panel, "modulate:a", 0.0, 0.14)
	_tween.chain().tween_callback(func(): _hide_if_closed())


func _hide_if_closed() -> void:
	if not is_open:
		dim.visible = false
		panel.visible = false
		visible = false


func blocks_point(_p: Vector2) -> bool:
	return is_open


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

func _on_scheme(id: String) -> void:
	if hud != null:
		hud.set_drive_scheme(id)
	_refresh_scheme()


func _on_sound_toggle() -> void:
	if main != null and main.sound != null:
		main.sound.toggle_muted()
	_refresh_sound()


func _on_volume_changed(v: float) -> void:
	if main != null and main.sound != null:
		main.sound.set_master_volume(v)
	_refresh_sound()


func _on_time(preset: String) -> void:
	if main != null and main.env_ctrl != null:
		main.env_ctrl.select(preset)
	_refresh_time()


func _on_sensitivity_changed(v01: float) -> void:
	var sens: float = lerpf(SENS_MIN, SENS_MAX, clampf(v01, 0.0, 1.0))
	if main != null and main.player != null:
		main.player.set_look_sensitivity(sens)
	_refresh_sensitivity()


func _on_clear_wanted() -> void:
	if main != null:
		main.clear_wanted()
	_refresh_wanted()
	if hud != null:
		hud.show_toast("수배 해제", 1.4)


# ---------------------------------------------------------------------------
# Refresh
# ---------------------------------------------------------------------------

func _refresh_all() -> void:
	_refresh_scheme()
	_refresh_sound()
	_refresh_time()
	_refresh_sensitivity()
	_refresh_wanted()
	if version_label != null:
		version_label.text = VERSION_STR


func _refresh_scheme() -> void:
	var cur: String = "wheel"
	if hud != null:
		cur = String(hud.drive_scheme)
	for k in scheme_btns.keys():
		var b = scheme_btns[k]
		b.active = (k == cur)
		b.queue_redraw()


func _refresh_sound() -> void:
	if main == null or main.sound == null:
		return
	var muted: bool = main.sound.muted
	if sound_toggle != null:
		sound_toggle.active = muted
		sound_toggle.label = "사운드 켜짐" if not muted else "사운드 꺼짐"
		sound_toggle.icon_tex = _icon("ui_sound_off" if muted else "ui_sound_on")
		sound_toggle.queue_redraw()
	var vol: float = main.sound.master_volume
	if volume_slider != null:
		volume_slider.set_value_silent(vol)
	if volume_label != null:
		volume_label.text = "%d%%" % int(round(vol * 100.0))


func _refresh_time() -> void:
	var cur: String = "day"
	if main != null and main.env_ctrl != null:
		cur = main.env_ctrl.current
	for k in time_btns.keys():
		var b = time_btns[k]
		b.active = (k == cur)
		b.queue_redraw()


func _refresh_sensitivity() -> void:
	var sens: float = 1.0
	if main != null and main.player != null:
		sens = main.player.look_sensitivity
	if sensitivity_slider != null:
		sensitivity_slider.set_value_silent(clampf((sens - SENS_MIN) / (SENS_MAX - SENS_MIN), 0.0, 1.0))
	if sensitivity_value_label != null:
		sensitivity_value_label.text = "%.2f×" % sens


func _refresh_wanted() -> void:
	var w: int = 0
	if main != null:
		w = int(main.wanted)
	if wanted_status_label != null:
		wanted_status_label.text = "현재 수배 %d" % w
	if clear_wanted_btn != null:
		clear_wanted_btn.enabled = true
		clear_wanted_btn.queue_redraw()
