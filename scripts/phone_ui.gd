extends Control
# Hello City v1.0.0 — in-game smartphone (redesigned).
#  · dark bezel + rounded screen + dynamic island notch + status bar (in-game clock, signal bars, battery)
#  · home screen with a 3 x 2 PNG app-icon grid (ui_app_time / map / garage / camera / shield / settings)
#  · bottom nav bar (back · home indicator · home) — raw InputEventScreenTouch via phone_button.gd
#  Apps:
#   1 날씨   — 낮 / 노을 / 밤 icon switch, synced with the HUD weather icons
#   2 이동   — 10 landmark quick-travel destinations (2-column grid, safe dismount)
#   3 차고   — vehicle catalog, summon in front of the player (max 3, oldest replaced)
#   4 카메라 — hides HUD + phone, white flash + shutter sound + "촬영 완료!" toast, PNG to user://shots/
#   5 수배   — wanted status + one-tap 수배 해제 (shield)
#   6 설정   — sound toggle, 수배 해제, and 게임 설정 (opens the HUD settings panel)

const PhoneButton := preload("res://scripts/phone_button.gd")
const StatusDraw := preload("res://scripts/phone_status_draw.gd")
const ICON_DIR := "res://assets/icons/"

const PANEL_W := 392.0
const PANEL_MARGIN := 14.0
const GARAGE_PAGE_SIZE := 6
const APPS := [
	{"id": "weather", "label": "날씨", "icon": "ui_app_time", "accent": Color(0.86, 0.60, 0.24)},
	{"id": "travel", "label": "이동", "icon": "ui_app_map", "accent": Color(0.22, 0.56, 0.62)},
	{"id": "garage", "label": "차고", "icon": "ui_app_garage", "accent": Color(0.28, 0.45, 0.72)},
	{"id": "camera", "label": "카메라", "icon": "ui_app_camera", "accent": Color(0.46, 0.38, 0.68)},
	{"id": "shield", "label": "수배", "icon": "ui_app_shield", "accent": Color(0.74, 0.36, 0.34)},
	{"id": "settings", "label": "설정", "icon": "ui_app_settings", "accent": Color(0.38, 0.44, 0.52)},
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
const TIME_ICONS := {"day": "ui_sun", "sunset": "ui_sunset", "night": "ui_moon"}

var hud
var main
var is_open: bool = false
var current_app: String = "home"
var _pages_ready: bool = false
var _icons: Dictionary = {}

var toggle_btn
var panel: Panel
var screen: Panel
var island
var status_icons
var panel_h: float = 600.0
var page_stack: VBoxContainer
var pages: Dictionary = {}
var page_back_btns: Dictionary = {}
var bar_back_btn
var bar_home_btn
var close_btn
var clock_label: Label
var hero_clock: Label
var hero_weather: Label
var hero_weather_icon: TextureRect

var app_buttons: Dictionary = {}
var weather_btns: Dictionary = {}
var weather_now: Label
var weather_icon: TextureRect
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
var shield_clear_btn
var shield_status: Label
var open_settings_btn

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


func _icon(name: String) -> Texture2D:
	if _icons.has(name):
		return _icons[name]
	var p := ICON_DIR + name + ".png"
	if ResourceLoader.exists(p):
		var t: Texture2D = load(p)
		_icons[name] = t
		return t
	return null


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


func _mk_btn(style: String, label: String, glyph: String, sub: String = "", icon_name: String = "") -> Control:
	var b = PhoneButton.new()
	b.style = style
	b.label = label
	b.glyph = glyph
	b.sub = sub
	if icon_name != "":
		b.icon_tex = _icon(icon_name)
	b.font_bold = hud.f_bold
	b.font_med = hud.f_med
	return b


func _btn_tap(btn, cb: Callable) -> void:
	btn.tapped.connect(func():
		if main != null and main.sound != null:
			main.sound.play_ui()
		cb.call())


func _build_toggle() -> void:
	# top-right icon row: weather pill (…-176) · settings (-162..-118) · PHONE (-112..-68) · pause (-62..-18)
	toggle_btn = _mk_btn("icon", "", "", "", "ui_phone")
	toggle_btn.name = "PhoneToggleButton"
	toggle_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	toggle_btn.offset_left = -112.0
	toggle_btn.offset_right = -68.0
	toggle_btn.offset_top = 14.0
	toggle_btn.offset_bottom = 58.0
	add_child(toggle_btn)
	_btn_tap(toggle_btn, func(): toggle_phone())


func _build_panel() -> void:
	panel = Panel.new()
	panel.name = "PhonePanel"
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.025, 0.032, 0.048, 0.97)
	psb.set_corner_radius_all(50)
	psb.border_color = Color(0.42, 0.47, 0.56, 0.55)
	psb.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", psb)
	panel.visible = false
	add_child(panel)

	# inner screen
	screen = Panel.new()
	screen.name = "PhoneScreen"
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.offset_left = 9.0
	screen.offset_top = 9.0
	screen.offset_right = -9.0
	screen.offset_bottom = -9.0
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.068, 0.084, 0.118, 0.985)
	ssb.set_corner_radius_all(41)
	ssb.border_color = Color(1, 1, 1, 0.05)
	ssb.set_border_width_all(1)
	screen.add_theme_stylebox_override("panel", ssb)
	panel.add_child(screen)

	# status bar
	var status := HBoxContainer.new()
	status.name = "StatusBar"
	status.set_anchors_preset(Control.PRESET_TOP_WIDE)
	status.offset_left = 22.0
	status.offset_right = -14.0
	status.offset_top = 12.0
	status.offset_bottom = 46.0
	status.add_theme_constant_override("separation", 8)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(status)
	clock_label = _mk_label("00:00", 16, Color(0.96, 0.97, 0.99), hud.f_bold)
	clock_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status.add_child(clock_label)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.add_child(sp)
	status_icons = StatusDraw.new()
	status_icons.mode = "icons"
	status_icons.custom_minimum_size = Vector2(56, 18)
	status_icons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status.add_child(status_icons)
	var sp2 := Control.new()
	sp2.custom_minimum_size = Vector2(6, 0)
	sp2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.add_child(sp2)
	var close_b = _mk_btn("page", "", "close", "", "ui_close")
	close_b.custom_minimum_size = Vector2(34, 34)
	_btn_tap(close_b, func(): close_phone())
	status.add_child(close_b)
	close_btn = close_b

	# dynamic island (notch) — top centre of the screen
	island = StatusDraw.new()
	island.name = "DynamicIsland"
	island.mode = "notch"
	island.set_anchors_preset(Control.PRESET_CENTER_TOP)
	island.offset_left = -44.0
	island.offset_right = 44.0
	island.offset_top = 8.0
	island.offset_bottom = 32.0
	screen.add_child(island)

	# page stack
	page_stack = VBoxContainer.new()
	page_stack.name = "PageStack"
	page_stack.set_anchors_preset(Control.PRESET_FULL_RECT)
	page_stack.offset_left = 14.0
	page_stack.offset_right = -14.0
	page_stack.offset_top = 58.0
	page_stack.offset_bottom = -54.0
	page_stack.add_theme_constant_override("separation", 6)
	page_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(page_stack)

	_build_page_home()
	_build_page_weather()
	_build_page_travel()
	_build_page_garage()
	_build_page_camera()
	_build_page_shield()
	_build_page_settings()
	for pid in pages.keys():
		pages[pid].visible = false

	# bottom nav bar: back · home indicator · home
	var bar := HBoxContainer.new()
	bar.name = "NavBar"
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 10)
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 14.0
	bar.offset_right = -14.0
	bar.offset_top = -48.0
	bar.offset_bottom = -8.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(bar)
	var back_b := _mk_btn("page", "", "back", "", "ui_back")
	back_b.custom_minimum_size = Vector2(54, 36)
	_btn_tap(back_b, func(): go_back())
	bar.add_child(back_b)
	bar_back_btn = back_b
	var sp3 := Control.new()
	sp3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(sp3)
	var handle := Panel.new()
	handle.custom_minimum_size = Vector2(112, 5)
	handle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	handle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(1, 1, 1, 0.55)
	hsb.set_corner_radius_all(3)
	handle.add_theme_stylebox_override("panel", hsb)
	bar.add_child(handle)
	var sp4 := Control.new()
	sp4.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp4.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(sp4)
	var home_b := _mk_btn("page", "", "home", "", "ui_home")
	home_b.custom_minimum_size = Vector2(54, 36)
	_btn_tap(home_b, func(): go_home())
	bar.add_child(home_b)
	bar_home_btn = home_b

	_refresh_clock()
	_refresh_weather()
	_refresh_garage()
	_refresh_settings()
	_refresh_camera()
	_refresh_shield()


func _new_page(pid: String, title: String = "") -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "Page_" + pid
	page.add_theme_constant_override("separation", 8)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages[pid] = page
	page_stack.add_child(page)
	if title != "":
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var back := _mk_btn("page", "", "back", "", "ui_back")
		back.custom_minimum_size = Vector2(48, 36)
		_btn_tap(back, func(): go_back())
		head.add_child(back)
		page_back_btns[pid] = back
		var tl := _mk_label(title, 21, Color(0.96, 0.97, 0.99), hud.f_bold)
		tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(tl)
		page.add_child(head)
	return page


func _card_sb(bg: Color, radius: int, border_a: float = 0.07) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = Color(1, 1, 1, border_a)
	sb.set_border_width_all(1)
	return sb


func _build_page_home() -> void:
	var page := _new_page("home")
	# hero card: clock + current weather
	var hero := PanelContainer.new()
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hsb := _card_sb(Color(0.11, 0.14, 0.20, 0.88), 20)
	hsb.content_margin_left = 14
	hsb.content_margin_right = 14
	hsb.content_margin_top = 8
	hsb.content_margin_bottom = 8
	hero.add_theme_stylebox_override("panel", hsb)
	page.add_child(hero)
	var hr := HBoxContainer.new()
	hr.add_theme_constant_override("separation", 12)
	hr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero.add_child(hr)
	hero_clock = _mk_label("00:00", 30, Color(0.98, 0.99, 1.0), hud.f_bold)
	hero_clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hr.add_child(hero_clock)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hr.add_child(hv)
	hero_weather = _mk_label("맑은 낮", 14, Color(0.88, 0.92, 0.97), hud.f_med)
	hero_weather.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hv.add_child(hero_weather)
	var hsub := _mk_label("Hello City · 5G", 11, Color(0.58, 0.65, 0.74), hud.f_med)
	hsub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hv.add_child(hsub)
	hero_weather_icon = TextureRect.new()
	hero_weather_icon.texture = _icon("ui_sun")
	hero_weather_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero_weather_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero_weather_icon.custom_minimum_size = Vector2(32, 32)
	hero_weather_icon.modulate = Color(0.94, 0.76, 0.38)
	hero_weather_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hr.add_child(hero_weather_icon)

	# 3 x 2 app icon grid
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(grid)
	for app in APPS:
		var b = _mk_btn("app", String(app["label"]), "", "", String(app["icon"]))
		b.name = "App_" + String(app["id"])
		b.accent = app["accent"]
		b.custom_minimum_size = Vector2(0, 100)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
		app_buttons[String(app["id"])] = b
		var aid := String(app["id"])
		_btn_tap(b, func(): open_app(aid))
	var foot := _mk_label("Hello City v1.0.1 · Tomorrow Games", 11, Color(0.52, 0.58, 0.66), hud.f_med)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(foot)


func _build_page_weather() -> void:
	var page := _new_page("weather", "날씨")
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 4)
	page.add_child(sp)
	weather_icon = TextureRect.new()
	weather_icon.texture = _icon("ui_sun")
	weather_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	weather_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	weather_icon.custom_minimum_size = Vector2(0, 88)
	weather_icon.modulate = Color(0.96, 0.82, 0.48)
	weather_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(weather_icon)
	weather_now = _mk_label("현재: 낮", 24, Color(0.97, 0.98, 0.99), hud.f_bold)
	weather_now.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(weather_now)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(0, 54)
	page.add_child(row)
	for preset in ["day", "sunset", "night"]:
		var b = _mk_btn("pill", String(TIME_NAMES[preset]), "", "", String(TIME_ICONS[preset]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.accent = Color(0.80, 0.68, 0.46) if preset != "night" else Color(0.46, 0.58, 0.84)
		row.add_child(b)
		weather_btns[preset] = b
		var p_id: String = String(preset)
		_btn_tap(b, func(): _on_time_preset(p_id))
	var note := _mk_label("낮에는 가로등과 차량 전조등이 꺼지고,\n노을·밤에는 가로등·헤드라이트·경광등이 켜집니다.", 13, Color(0.68, 0.74, 0.82), hud.f_med)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(note)
	var note2 := _mk_label("상단 날씨 아이콘과 같은 상태입니다.", 12, Color(0.52, 0.58, 0.66), hud.f_med)
	note2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(note2)


func _build_page_travel() -> void:
	var page := _new_page("travel", "빠른 이동")
	var tip := _mk_label("탑승 중이면 안전하게 하차한 뒤 이동합니다.", 12, Color(0.62, 0.68, 0.76), hud.f_med)
	page.add_child(tip)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 7)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(grid)
	for d in TRAVEL_DESTS:
		var b = _mk_btn("dest", String(d["label"]), "pin", String(d["sub"]))
		b.custom_minimum_size = Vector2(0, 56)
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
		b.custom_minimum_size = Vector2(0, 74)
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
	var desc := _mk_label("HUD와 폰을 잠시 숨기고\n화면을 그대로 찰칵 촬영합니다.", 14, Color(0.72, 0.78, 0.86), hud.f_med)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(desc)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8)
	page.add_child(sp)
	shutter_btn = _mk_btn("pill", "촬영", "", "", "ui_app_camera")
	shutter_btn.accent = Color(0.82, 0.84, 0.87)
	shutter_btn.custom_minimum_size = Vector2(0, 82)
	shutter_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(shutter_btn)
	_btn_tap(shutter_btn, func(): take_photo())
	camera_status = _mk_label("촬영 0장", 15, Color(0.9, 0.92, 0.95), hud.f_med)
	camera_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(camera_status)
	var note := _mk_label("가능하면 user://shots/ 에 PNG로 저장하고,\n저장이 안 되면 화면 플래시만 남깁니다.", 12, Color(0.55, 0.61, 0.69), hud.f_med)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(note)


func _build_page_shield() -> void:
	var page := _new_page("shield", "수배")
	var ic := TextureRect.new()
	ic.texture = _icon("ui_app_shield")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(0, 84)
	ic.modulate = Color(0.94, 0.52, 0.46)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(ic)
	shield_status = _mk_label("현재 수배 0", 22, Color(0.96, 0.97, 0.99), hud.f_bold)
	shield_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(shield_status)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 4)
	page.add_child(sp)
	shield_clear_btn = _mk_btn("pill", "수배 해제", "", "", "ui_app_shield")
	shield_clear_btn.accent = Color(0.86, 0.46, 0.42)
	shield_clear_btn.custom_minimum_size = Vector2(0, 58)
	shield_clear_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(shield_clear_btn)
	_btn_tap(shield_clear_btn, func(): _on_clear_wanted())
	var note := _mk_label("수배가 0이 되면 추격 경찰과 헬기가 철수합니다.", 12, Color(0.58, 0.65, 0.73), hud.f_med)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(note)


func _build_page_settings() -> void:
	var page := _new_page("settings", "설정")
	open_settings_btn = _mk_btn("pill", "게임 설정 열기", "", "", "ui_settings")
	open_settings_btn.accent = Color(0.86, 0.68, 0.38)
	open_settings_btn.custom_minimum_size = Vector2(0, 54)
	open_settings_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(open_settings_btn)
	_btn_tap(open_settings_btn, func(): _on_open_game_settings())
	mute_toggle = _mk_btn("toggle", "사운드", "", "", "ui_sound_on")
	mute_toggle.custom_minimum_size = Vector2(0, 54)
	mute_toggle.accent = Color(0.40, 0.86, 0.62)
	page.add_child(mute_toggle)
	_btn_tap(mute_toggle, func(): _on_mute_toggle())
	wanted_btn = _mk_btn("pill", "수배 해제", "", "", "ui_app_shield")
	wanted_btn.accent = Color(0.82, 0.44, 0.40)
	wanted_btn.custom_minimum_size = Vector2(0, 52)
	page.add_child(wanted_btn)
	_btn_tap(wanted_btn, func(): _on_clear_wanted())
	wanted_status = _mk_label("현재 수배 0", 13, Color(0.72, 0.78, 0.86), hud.f_med)
	wanted_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(wanted_status)
	var ctrl := _mk_label(
		"빠른 안내\n· 도보: 왼쪽 조이스틱 · 오른쪽 드래그 시점 · 아이콘 버튼\n· 공격: 짧게 탭 1발 / 길게 누르면 조준 후 발사\n· 운전: 왼쪽 스티어링 휠 + 오른쪽 가속·브레이크 페달\n· 설정에서 핸들 ↔ 조이스틱, 음량, 감도를 바꿀 수 있습니다.",
		12, Color(0.70, 0.76, 0.84), hud.f_med)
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
	else:
		panel.offset_top = -(panel_h + 14.0)
		panel.offset_bottom = -14.0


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
	_refresh_weather()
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
		"shield": _refresh_shield()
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
	var icon_name: String = String(TIME_ICONS.get(cur, "ui_sun"))
	var iv: Color = Color(0.96, 0.80, 0.42)
	if cur == "sunset":
		iv = Color(0.96, 0.56, 0.36)
	elif cur == "night":
		iv = Color(0.56, 0.68, 0.96)
	if weather_icon != null:
		weather_icon.texture = _icon(icon_name)
		weather_icon.modulate = iv
	if hero_weather != null:
		hero_weather.text = "맑은 " + String(TIME_NAMES.get(cur, cur))
	if hero_weather_icon != null:
		hero_weather_icon.texture = _icon(icon_name)
		hero_weather_icon.modulate = iv
	for preset in weather_btns.keys():
		var b = weather_btns[preset]
		b.active = (preset == cur)
		b.queue_redraw()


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
	_refresh_shield()
	if hud != null:
		hud.show_toast("수배 해제", 1.4)


func _on_open_game_settings() -> void:
	close_phone()
	if hud != null:
		hud.open_settings()


func _refresh_settings() -> void:
	if mute_toggle != null and main != null and main.sound != null:
		mute_toggle.active = main.sound.muted
		mute_toggle.icon_tex = _icon("ui_sound_off" if main.sound.muted else "ui_sound_on")
		mute_toggle.queue_redraw()
	if wanted_status != null and main != null:
		wanted_status.text = "현재 수배 %d" % int(main.wanted)
	if wanted_btn != null and main != null:
		wanted_btn.enabled = int(main.wanted) > 0
		wanted_btn.queue_redraw()


func _refresh_shield() -> void:
	if shield_status != null and main != null:
		shield_status.text = "현재 수배 %d" % int(main.wanted)
	if shield_clear_btn != null and main != null:
		shield_clear_btn.enabled = int(main.wanted) > 0
		shield_clear_btn.queue_redraw()


# ---------------------------------------------------------------------------
# Per-frame
# ---------------------------------------------------------------------------

func _refresh_clock() -> void:
	var now := Time.get_time_dict_from_system()
	var s := "%02d:%02d" % [int(now.get("hour", 0)), int(now.get("minute", 0))]
	if clock_label != null:
		clock_label.text = s
	if hero_clock != null:
		hero_clock.text = s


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
			"shield":
				_refresh_shield()
			"garage":
				if garage_status != null and main != null:
					garage_status.text = "차량 %d종 · 소환 %d대 · 최대 3대 (오래된 순 교체)" % [main.vehicle_catalog.size(), int(main.summoned_vehicles.size())]
			"home":
				if main != null and main.env_ctrl != null and main.env_ctrl.current != _last_preset:
					_refresh_weather()
