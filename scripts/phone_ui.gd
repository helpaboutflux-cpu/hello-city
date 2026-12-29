extends Control
# Hello City v0.5.0 — in-game smartphone.
# A clean dark translucent phone that slides up from the bottom-right when the 폰 button is tapped.
# 5 apps (all driven by raw InputEventScreenTouch via phone_button.gd):
#   1 시간/날씨 — 낮 / 노을 / 밤 switch, synced with the HUD toggle
#   2 빠른 이동 — 10 landmark destinations (경찰서 · 소방서 · 병원 · 시청 · 쇼핑몰 · 박물관 · 아파트 단지 ·
#                  센트럴 파크 · 해변 부두 · 옥상 전망대) in a 2-column grid, one-tap fade teleport (safe dismount)
#   3 차고      — vehicle catalog (police + 10 new tevy models + 6 sports), summon in front of the player
#   4 카메라    — hides HUD + phone, white flash + shutter sound + "촬영 완료!" toast, PNG to user://shots/
#   5 설정      — sound mute toggle, wanted clear, controls summary

const PhoneButton := preload("res://scripts/phone_button.gd")

const PANEL_W := 376.0
const PANEL_MARGIN := 14.0
const GARAGE_PAGE_SIZE := 6
const APPS := [
	{"id": "weather", "label": "시간/날씨", "sub": "낮 · 노을 · 밤", "glyph": "sun", "accent": Color(0.76, 0.57, 0.25)},
	{"id": "travel", "label": "빠른 이동", "sub": "10곳 순간이동", "glyph": "pin", "accent": Color(0.26, 0.51, 0.55)},
	{"id": "garage", "label": "차고", "sub": "차량 소환", "glyph": "car", "accent": Color(0.31, 0.44, 0.63)},
	{"id": "camera", "label": "카메라", "sub": "화면 촬영", "glyph": "camera", "accent": Color(0.42, 0.36, 0.53)},
	{"id": "settings", "label": "설정", "sub": "소리 · 수배", "glyph": "gear", "accent": Color(0.37, 0.42, 0.48)},
]
const TRAVEL_DESTS := [
	{"key": "police", "label": "경찰서", "sub": "중앙 남쪽 · 광장"},
	{"key": "fire", "label": "소방서", "sub": "남쪽 · 119"},
	{"key": "hospital", "label": "병원", "sub": "남쪽 응급실"},
	{"key": "city", "label": "시청", "sub": "북쪽 시빅 광장"},
	{"key": "mall", "label": "쇼핑몰", "sub": "서쪽 상업 지구"},
	{"key": "museum", "label": "박물관", "sub": "북쪽 문화 거리"},
	{"key": "apartment", "label": "아파트 단지", "sub": "동쪽 · 정문 앞"},
	{"key": "park", "label": "센트럴 파크", "sub": "북쪽 그린벨트"},
	{"key": "harbor", "label": "해변 부두", "sub": "남쪽 해안"},
	{"key": "rooftop", "label": "옥상 전망대", "sub": "60m 타워"},
]
const TIME_NAMES := {"day": "낮", "sunset": "노을", "night": "밤"}

var hud
var main
var is_open: bool = false
var current_app: String = "home"
var _pages_ready: bool = false

var toggle_btn
var panel: PanelContainer
var panel_h: float = 600.0
var page_stack: VBoxContainer
var pages: Dictionary = {}
var page_back_btns: Dictionary = {}
var bar_back_btn
var bar_home_btn
var close_btn
var clock_label: Label

var app_buttons: Dictionary = {}
var weather_btns: Dictionary = {}
var weather_now: Label
var travel_btns: Dictionary = {}
var garage_slots: Array = []
var garage_page: int = 0
var garage_page_label: Label
var garage_status: Label
var garage_prev
var garage_next
var shutter_btn
var camera_status: Label
var mute_toggle
var wanted_btn
var wanted_status: Label

var photos_taken: int = 0
var last_photo_path: String = ""
var flash_rect: ColorRect
var _flash_tween: Tween
var _slide_tween: Tween
var _clock_t: float = 0.0
var _cam_busy: bool = false
var _cam_t: float = 0.0
var _cam_phase: int = 0   # 0 idle, 1 hidden-wait, 2 flash-wait
var _cam_prev_ui: bool = true
var _last_preset: String = ""


func setup(hud_node, main_node) -> void:
	hud = hud_node
	main = main_node
	name = "PhoneUI"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_toggle()
	_build_panel()
	_build_flash()
	_pages_ready = true


func _build_flash() -> void:
	flash_rect = ColorRect.new()
	flash_rect.name = "CameraFlash"
	flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.visible = false
	hud.root.add_child(flash_rect)


# ---------------------------------------------------------------------------
# Builders
# ---------------------------------------------------------------------------

func _mk_label(text: String, fs: int, col: Color, font: Font) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font != null else hud.f_med)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _mk_btn(style: String, label: String, glyph: String, sub: String = "") -> Control:
	var b = PhoneButton.new()
	b.style = style
	b.label = label
	b.glyph = glyph
	b.sub = sub
	b.font_bold = hud.f_bold
	b.font_med = hud.f_med
	return b


func _btn_tap(btn, cb: Callable) -> void:
	btn.tapped.connect(func():
		if main != null and main.sound != null:
			main.sound.play_ui()
		cb.call())


func _build_toggle() -> void:
	toggle_btn = _mk_btn("icon", "폰", "phone")
	toggle_btn.name = "PhoneToggleButton"
	toggle_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	toggle_btn.offset_left = -96.0
	toggle_btn.offset_right = -16.0
	toggle_btn.offset_top = 268.0
	toggle_btn.offset_bottom = 348.0
	add_child(toggle_btn)
	_btn_tap(toggle_btn, func(): toggle_phone())


func _build_panel() -> void:
	panel = PanelContainer.new()
	panel.name = "PhonePanel"
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.055, 0.065, 0.095, 0.93)
	psb.set_corner_radius_all(40)
	psb.border_color = Color(0.45, 0.50, 0.58, 0.38)
	psb.set_border_width_all(2)
	psb.content_margin_left = 10.0
	psb.content_margin_right = 10.0
	psb.content_margin_top = 10.0
	psb.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", psb)
	panel.visible = false
	add_child(panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(root_v)

	# status bar
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 8)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.custom_minimum_size = Vector2(0, 36)
	root_v.add_child(status)
	clock_label = _mk_label("00:00", 17, Color(0.96, 0.97, 0.99), hud.f_bold)
	clock_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status.add_child(clock_label)
	var carrier := _mk_label("Hello City  5G", 12, Color(0.66, 0.72, 0.80), hud.f_med)
	carrier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carrier.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	carrier.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status.add_child(carrier)
	var close_b := _mk_btn("page", "", "close")
	close_b.custom_minimum_size = Vector2(36, 36)
	_btn_tap(close_b, func(): close_phone())
	status.add_child(close_b)
	close_btn = close_b

	# screen
	var screen := PanelContainer.new()
	screen.name = "PhoneScreen"
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.085, 0.105, 0.145, 0.97)
	ssb.set_corner_radius_all(30)
	ssb.border_color = Color(1, 1, 1, 0.05)
	ssb.set_border_width_all(1)
	ssb.content_margin_left = 14.0
	ssb.content_margin_right = 14.0
	ssb.content_margin_top = 12.0
	ssb.content_margin_bottom = 12.0
	screen.add_theme_stylebox_override("panel", ssb)
	root_v.add_child(screen)

	page_stack = VBoxContainer.new()
	page_stack.name = "PageStack"
	page_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_stack.add_theme_constant_override("separation", 6)
	page_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(page_stack)

	_build_page_home()
	_build_page_weather()
	_build_page_travel()
	_build_page_garage()
	_build_page_camera()
	_build_page_settings()
	for pid in pages.keys():
		pages[pid].visible = false

	# home bar
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 12)
	bar.custom_minimum_size = Vector2(0, 44)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(bar)
	var back_b := _mk_btn("page", "", "back")
	back_b.custom_minimum_size = Vector2(74, 40)
	_btn_tap(back_b, func(): go_back())
	bar.add_child(back_b)
	bar_back_btn = back_b
	var home_b := _mk_btn("page", "", "home")
	home_b.custom_minimum_size = Vector2(74, 40)
	_btn_tap(home_b, func(): go_home())
	bar.add_child(home_b)
	bar_home_btn = home_b

	_refresh_clock()
	_refresh_weather()
	_refresh_garage()
	_refresh_settings()
	_refresh_camera()


func _new_page(pid: String, title: String = "") -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "Page_" + pid
	page.add_theme_constant_override("separation", 10)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages[pid] = page
	page_stack.add_child(page)
	if title != "":
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var back := _mk_btn("page", "", "back")
		back.custom_minimum_size = Vector2(54, 40)
		_btn_tap(back, func(): go_back())
		head.add_child(back)
		page_back_btns[pid] = back
		var tl := _mk_label(title, 22, Color(0.96, 0.97, 0.99), hud.f_bold)
		tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(tl)
		page.add_child(head)
	return page


func _build_page_home() -> void:
	var page := _new_page("home")
	var hi := _mk_label("무엇을 할까요?", 15, Color(0.72, 0.78, 0.86), hud.f_med)
	page.add_child(hi)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(grid)
	for app in APPS:
		var b = _mk_btn("app", String(app["label"]), String(app["glyph"]), String(app["sub"]))
		b.accent = app["accent"]
		b.custom_minimum_size = Vector2(0, 126)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
		app_buttons[String(app["id"])] = b
		var aid := String(app["id"])
		_btn_tap(b, func(): open_app(aid))
	var foot := _mk_label("Hello City v0.9.0 · Tomorrow Games", 11, Color(0.52, 0.58, 0.66), hud.f_med)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(foot)


func _build_page_weather() -> void:
	var page := _new_page("weather", "시간/날씨")
	weather_now = _mk_label("현재: 낮", 28, Color(0.97, 0.98, 0.99), hud.f_bold)
	weather_now.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(weather_now)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(0, 58)
	page.add_child(row)
	for preset in ["day", "sunset", "night"]:
		var b = _mk_btn("pill", String(TIME_NAMES[preset]), "")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.accent = Color(0.80, 0.68, 0.46) if preset != "night" else Color(0.55, 0.63, 0.82)
		row.add_child(b)
		weather_btns[preset] = b
		var p_id: String = String(preset)
		_btn_tap(b, func(): _on_time_preset(p_id))
	page.add_child(_mk_label("낮에는 가로등과 차량 전조등이 꺼지고,\n노을·밤에는 가로등·헤드라이트·경광등이 켜집니다.", 13, Color(0.68, 0.74, 0.82), hud.f_med))
	page.add_child(_mk_label("상단 낮/노을/밤 버튼과 같은 상태입니다.", 12, Color(0.52, 0.58, 0.66), hud.f_med))


func _build_page_travel() -> void:
	var page := _new_page("travel", "빠른 이동")
	var tip := _mk_label("탑승 중이면 안전하게 하차한 뒤 이동합니다.", 12, Color(0.62, 0.68, 0.76), hud.f_med)
	page.add_child(tip)
	# v0.5.0: 10 landmark destinations in a clean 2-column grid (5 rows)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(grid)
	for d in TRAVEL_DESTS:
		var b = _mk_btn("dest", String(d["label"]), "pin", String(d["sub"]))
		b.custom_minimum_size = Vector2(0, 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
		travel_btns[String(d["key"])] = b
		var key := String(d["key"])
		_btn_tap(b, func(): _on_travel(key))


func _build_page_garage() -> void:
	var page := _new_page("garage", "차고")
	garage_status = _mk_label("차량 0종 · 최대 3대 소환 (오래된 순 교체)", 12, Color(0.66, 0.72, 0.80), hud.f_med)
	page.add_child(garage_status)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(grid)
	for i in GARAGE_PAGE_SIZE:
		var b = _mk_btn("list", "", "")
		b.custom_minimum_size = Vector2(0, 76)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
		garage_slots.append(b)
		var idx := i
		_btn_tap(b, func(): _on_garage_slot(idx))
	var pager := HBoxContainer.new()
	pager.add_theme_constant_override("separation", 8)
	pager.custom_minimum_size = Vector2(0, 40)
	pager.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(pager)
	garage_prev = _mk_btn("page", "이전", "")
	garage_prev.custom_minimum_size = Vector2(84, 40)
	pager.add_child(garage_prev)
	_btn_tap(garage_prev, func(): _garage_page_step(-1))
	garage_page_label = _mk_label("1 / 4", 14, Color(0.86, 0.90, 0.95), hud.f_med)
	garage_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	garage_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	garage_page_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pager.add_child(garage_page_label)
	garage_next = _mk_btn("page", "다음", "")
	garage_next.custom_minimum_size = Vector2(84, 40)
	pager.add_child(garage_next)
	_btn_tap(garage_next, func(): _garage_page_step(1))


func _build_page_camera() -> void:
	var page := _new_page("camera", "카메라")
	page.add_child(_mk_label("HUD와 폰을 잠시 숨기고\n화면을 그대로 찰칵 촬영합니다.", 14, Color(0.72, 0.78, 0.86), hud.f_med))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 10)
	page.add_child(sp)
	shutter_btn = _mk_btn("pill", "촬영", "")
	shutter_btn.accent = Color(0.82, 0.84, 0.87)
	shutter_btn.custom_minimum_size = Vector2(0, 84)
	shutter_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(shutter_btn)
	_btn_tap(shutter_btn, func(): take_photo())
	camera_status = _mk_label("촬영 0장", 15, Color(0.9, 0.92, 0.95), hud.f_med)
	camera_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(camera_status)
	var note := _mk_label("가능하면 user://shots/ 에 PNG로 저장하고,\n저장이 안 되면 화면 플래시만 남깁니다.", 12, Color(0.55, 0.61, 0.69), hud.f_med)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(note)


func _build_page_settings() -> void:
	var page := _new_page("settings", "설정")
	mute_toggle = _mk_btn("toggle", "사운드 음소거", "")
	mute_toggle.custom_minimum_size = Vector2(0, 56)
	mute_toggle.accent = Color(0.55, 0.68, 0.86)
	page.add_child(mute_toggle)
	_btn_tap(mute_toggle, func(): _on_mute_toggle())
	wanted_btn = _mk_btn("pill", "경찰 수배 해제", "")
	wanted_btn.accent = Color(0.76, 0.45, 0.42)
	wanted_btn.custom_minimum_size = Vector2(0, 54)
	page.add_child(wanted_btn)
	_btn_tap(wanted_btn, func(): _on_clear_wanted())
	wanted_status = _mk_label("현재 수배 0", 13, Color(0.72, 0.78, 0.86), hud.f_med)
	wanted_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(wanted_status)
	var ctrl := _mk_label(
		"조작 요약\n· 왼쪽 조이스틱: 이동 · 오른쪽 드래그: 시점\n· 발사: 짧게 탭 1발 / 길게 누르면 조준 후 발사\n· 점프 · 탑승 · 달리기 버튼 · 헬기 상승/하강\n· 폰: 빠른 이동 · 차고 · 카메라 · 설정",
		13, Color(0.70, 0.76, 0.84), hud.f_med)
	ctrl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(ctrl)


# ---------------------------------------------------------------------------
# Layout / open / close
# ---------------------------------------------------------------------------

func _layout_panel() -> void:
	var vp: Vector2 = get_viewport_rect().size
	panel_h = clampf(vp.y * 0.80, 400.0, 660.0)
	panel.offset_left = -(PANEL_W + PANEL_MARGIN)
	panel.offset_right = -PANEL_MARGIN
	if not is_open:
		panel.offset_top = 12.0
		panel.offset_bottom = 12.0 + panel_h


func _animate_slide(open: bool) -> void:
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	_layout_panel()
	var target_top: float = -(panel_h + 14.0) if open else 12.0
	var target_bottom: float = -14.0 if open else (panel_h + 12.0)
	if open:
		panel.offset_top = 12.0
		panel.offset_bottom = 12.0 + panel_h
		panel.visible = true
	_slide_tween = create_tween()
	_slide_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_slide_tween.set_parallel(true)
	_slide_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_slide_tween.tween_property(panel, "offset_top", target_top, 0.22)
	_slide_tween.tween_property(panel, "offset_bottom", target_bottom, 0.22)
	if not open:
		_slide_tween.chain().tween_callback(func(): _hide_panel_if_closed())


func _hide_panel_if_closed() -> void:
	if not is_open:
		panel.visible = false


func open_phone(app_id: String = "home") -> void:
	if _cam_busy:
		return
	if is_open:
		show_page(app_id)
		return
	is_open = true
	toggle_btn.active = true
	toggle_btn.visible = false
	toggle_btn.queue_redraw()
	if hud != null:
		hud.set_phone_open(true)
	_refresh_clock()
	show_page(app_id)
	_animate_slide(true)


func close_phone() -> void:
	if not is_open:
		return
	is_open = false
	toggle_btn.active = false
	toggle_btn.visible = true
	toggle_btn.queue_redraw()
	if hud != null:
		hud.set_phone_open(false)
	_animate_slide(false)


func toggle_phone() -> void:
	if is_open:
		close_phone()
	else:
		open_phone("home")


func open_app(app_id: String) -> void:
	if app_id == "camera":
		show_page("camera")
		return
	show_page(app_id)


func show_page(pid: String) -> void:
	if not pages.has(pid):
		pid = "home"
	current_app = pid
	for k in pages.keys():
		pages[k].visible = (k == pid)
	match pid:
		"weather": _refresh_weather()
		"garage": _refresh_garage()
		"camera": _refresh_camera()
		"settings": _refresh_settings()
		"travel": pass
		"home": pass


func go_home() -> void:
	show_page("home")


func go_back() -> void:
	if current_app == "home":
		close_phone()
	else:
		show_page("home")


func blocks_point(p: Vector2) -> bool:
	if toggle_btn != null and toggle_btn.visible and toggle_btn.get_global_rect().has_point(p):
		return true
	if is_open and panel != null and panel.visible and panel.get_global_rect().has_point(p):
		return true
	return false


# ---------------------------------------------------------------------------
# App actions
# ---------------------------------------------------------------------------

func _on_time_preset(preset: String) -> void:
	if main != null and main.env_ctrl != null:
		main.env_ctrl.select(preset)
	_refresh_weather()


func _refresh_weather() -> void:
	if weather_now == null or main == null or main.env_ctrl == null:
		return
	var cur: String = main.env_ctrl.current
	_last_preset = cur
	weather_now.text = "현재: " + String(TIME_NAMES.get(cur, cur))
	for preset in weather_btns.keys():
		var b = weather_btns[preset]
		b.active = (preset == cur)
		b.queue_redraw()
		if hud != null and hud.time_btns.has(preset):
			pass


func _on_travel(key: String) -> void:
	if main == null:
		return
	close_phone()
	var ok: bool = main.quick_travel(key)
	if not ok and hud != null:
		hud.show_toast("지금은 이동할 수 없습니다", 1.6)


func _garage_entries() -> Array:
	if main == null or main.vehicle_catalog == null:
		return []
	return main.vehicle_catalog


func _refresh_garage() -> void:
	var entries := _garage_entries()
	var total_pages: int = maxi(1, int(ceil(float(entries.size()) / float(GARAGE_PAGE_SIZE))))
	garage_page = clampi(garage_page, 0, total_pages - 1)
	if garage_page_label != null:
		garage_page_label.text = "%d / %d" % [garage_page + 1, total_pages]
	if garage_prev != null:
		garage_prev.enabled = garage_page > 0
		garage_prev.queue_redraw()
	if garage_next != null:
		garage_next.enabled = garage_page < total_pages - 1
		garage_next.queue_redraw()
	if garage_status != null:
		garage_status.text = "차량 %d종 · 소환 %d대 · 최대 3대 (오래된 순 교체)" % [entries.size(), int(main.summoned_vehicles.size()) if main != null else 0]
	for i in garage_slots.size():
		var b = garage_slots[i]
		var idx: int = garage_page * GARAGE_PAGE_SIZE + i
		if idx < entries.size():
			var e: Dictionary = entries[idx]
			b.enabled = true
			b.label = String(e.get("name", "차량"))
			b.sub = String(e.get("kind", ""))
			var tint: Color = e.get("tint", Color(0, 0, 0, 0))
			b.swatch = Color(0.72, 0.75, 0.80) if tint.a <= 0.01 else tint
			if b.swatch.v < 0.2:
				b.swatch = b.swatch.lightened(0.45)
		else:
			b.enabled = false
			b.label = ""
			b.sub = ""
			b.swatch = Color(0, 0, 0, 0)
		b.queue_redraw()


func _garage_page_step(d: int) -> void:
	garage_page += d
	_refresh_garage()


func _on_garage_slot(slot_i: int) -> void:
	var entries := _garage_entries()
	var idx: int = garage_page * GARAGE_PAGE_SIZE + slot_i
	if idx < 0 or idx >= entries.size():
		return
	var e: Dictionary = entries[idx]
	if main == null:
		return
	var veh = main.summon_vehicle(String(e.get("id", "")))
	if veh != null and hud != null:
		hud.show_toast("소환: " + String(e.get("name", "차량")), 1.6)
	_refresh_garage()


func _refresh_camera() -> void:
	if camera_status == null:
		return
	var extra := ""
	if last_photo_path != "":
		extra = " · 저장: " + last_photo_path.get_file()
	camera_status.text = "촬영 %d장%s" % [photos_taken, extra]


func take_photo() -> bool:
	if _cam_busy:
		return false
	_cam_busy = true
	_cam_phase = 1
	_cam_t = 0.20
	_cam_prev_ui = true
	if hud != null:
		_cam_prev_ui = hud.game_ui.visible
		hud.reset_touch_state()
		hud.game_ui.visible = false
	return true


func _capture_frame() -> void:
	photos_taken += 1
	if main != null and main.sound != null:
		main.sound.play_shutter()
	# white flash
	if flash_rect != null:
		if _flash_tween != null and _flash_tween.is_valid():
			_flash_tween.kill()
		flash_rect.visible = true
		flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
		_flash_tween = create_tween()
		_flash_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_flash_tween.tween_property(flash_rect, "color:a", 0.88, 0.045)
		_flash_tween.tween_property(flash_rect, "color:a", 0.0, 0.24)
		_flash_tween.tween_callback(func(): flash_rect.visible = false)
	# try to save a PNG screenshot (mobile/desktop); headless or failure stays graceful
	var saved := ""
	if DisplayServer.get_name() != "headless":
		var vp := get_viewport()
		if vp != null:
			var tex := vp.get_texture()
			if tex != null:
				var img: Image = tex.get_image()
				if img != null and not img.is_empty():
					if DirAccess.make_dir_recursive_absolute("user://shots") == OK:
						var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
						var path := "user://shots/hellocity_%s.png" % stamp
						if img.save_png(path) == OK:
							saved = path
	last_photo_path = saved
	_refresh_camera()


func _finish_camera() -> void:
	_cam_busy = false
	_cam_phase = 0
	if hud != null:
		hud.game_ui.visible = _cam_prev_ui
		if is_open and panel != null:
			panel.visible = true
		hud.show_toast("촬영 완료!", 1.5)


func _on_mute_toggle() -> void:
	if main != null and main.sound != null:
		main.sound.toggle_muted()
	_refresh_settings()


func _on_clear_wanted() -> void:
	if main != null:
		main.clear_wanted()
	_refresh_settings()
	if hud != null:
		hud.show_toast("수배 해제", 1.4)


func _refresh_settings() -> void:
	if mute_toggle != null and main != null and main.sound != null:
		mute_toggle.active = main.sound.muted
		mute_toggle.queue_redraw()
	if wanted_status != null and main != null:
		wanted_status.text = "현재 수배 %d" % int(main.wanted)
	if wanted_btn != null and main != null:
		wanted_btn.enabled = int(main.wanted) > 0
		wanted_btn.queue_redraw()


# ---------------------------------------------------------------------------
# Per-frame
# ---------------------------------------------------------------------------

func _refresh_clock() -> void:
	if clock_label == null:
		return
	var t := Time.get_time_dict_from_system()
	clock_label.text = "%02d:%02d" % [int(t.get("hour", 0)), int(t.get("minute", 0))]


func _process(delta: float) -> void:
	if not _pages_ready:
		return
	_clock_t -= delta
	if _clock_t <= 0.0:
		_clock_t = 1.0
		_refresh_clock()
	# camera sequence: hide -> capture -> restore
	if _cam_busy:
		_cam_t -= delta
		if _cam_t <= 0.0:
			if _cam_phase == 1:
				_capture_frame()
				_cam_phase = 2
				_cam_t = 0.16
			elif _cam_phase == 2:
				_finish_camera()
	if is_open:
		match current_app:
			"weather":
				if main != null and main.env_ctrl != null and main.env_ctrl.current != _last_preset:
					_refresh_weather()
			"settings":
				_refresh_settings()
			"garage":
				if garage_status != null and main != null:
					garage_status.text = "차량 %d종 · 소환 %d대 · 최대 3대 (오래된 순 교체)" % [main.vehicle_catalog.size(), int(main.summoned_vehicles.size())]
