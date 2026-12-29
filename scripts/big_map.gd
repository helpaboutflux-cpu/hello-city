extends Control
# Hello City v0.6.0 — large city map overlay opened by tapping the HUD mini-map.
#  - full-screen dim backdrop; centred 860x860 panel (fits 720-high logical view by scaling to the shorter side)
#  - crisp 1024 px baked base map (districts, roads, overpass, park, beach, apartment complex) from minimap.gd
#  - landmark markers P·F·H·C·S·M·L·A + Korean labels (경찰서 · 소방서 · 병원 · 시청 · 쇼핑몰 · 박물관 · 도서관 · 아파트 단지)
#    + 센트럴 파크 / 해변 부두 pills — TAP a marker to quick-travel there (hud.fade_teleport → main.quick_travel) and close!
#  - live dots: player arrow · helicopters · police officers · NPC traffic cars
#  - ✕ button (top-right) or tapping the backdrop closes it.

const MAP_WORLD := Rect2(-470.0, -450.0, 940.0, 940.0)
const PANEL_PAD := 14.0
const TOP_BAR := 44.0

var main
var hud
var is_open: bool = false
var f_bold: Font
var f_med: Font
var map_rect: Rect2 = Rect2()
var close_rect: Rect2 = Rect2()
var hit_areas: Array = []          # [{key, rect: Rect2, name}]
var tap_count: int = 0
var marker_tap_count: int = 0
var last_open_frame: int = 0
var _pulse: float = 0.0
var _label_items: Array = []       # [{key, label, wx, wz, color, letter, tappable, rect: Rect2}]
var _interior_items: Array = []    # v0.8.0: [{key, label, pos: Vector2, color}] enterable interior icons


func setup(main_node, hud_node) -> void:
	main = main_node
	hud = hud_node
	f_bold = hud.f_bold if hud != null else null
	f_med = hud.f_med if hud != null else null
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(true)


func _layout() -> void:
	var vp: Vector2 = size
	if vp.x < 10.0 or vp.y < 10.0:
		vp = get_viewport_rect().size
	var side: float = minf(vp.y - TOP_BAR - PANEL_PAD * 2.0 - 10.0, vp.x - 24.0)
	side = clampf(side, 320.0, 900.0)
	map_rect = Rect2((vp.x - side) * 0.5, (vp.y - side) * 0.5 + 12.0, side, side)
	var panel := Rect2(map_rect.position.x - PANEL_PAD, map_rect.position.y - TOP_BAR, map_rect.size.x + PANEL_PAD * 2.0, map_rect.size.y + TOP_BAR + PANEL_PAD)
	close_rect = Rect2(panel.end.x - 56.0, panel.position.y + 4.0, 48.0, 40.0)


func map_px(wx: float, wz: float) -> Vector2:
	return Vector2(
		map_rect.position.x + (wx - MAP_WORLD.position.x) / MAP_WORLD.size.x * map_rect.size.x,
		map_rect.position.y + (wz - MAP_WORLD.position.y) / MAP_WORLD.size.y * map_rect.size.y)


func _rebuild_items() -> void:
	_layout()
	_label_items.clear()
	hit_areas.clear()
	_interior_items.clear()
	if main == null or main.world == null:
		return
	# v0.8.0 — enterable interior markers (small warm door glyph + name)
	for im in main.world.interior_markers:
		var iw: Vector2 = im["pos"]
		_interior_items.append({"key": im["key"], "label": String(im["label"]), "pos": map_px(iw.x, iw.y), "color": im["color"]})
	for lm in main.world.landmark_markers:
		var key: String = String(lm.get("key", ""))
		if key == "police":
			key = "police"
		var lp: Vector2 = lm["pos"]
		var c: Vector2 = map_px(lp.x, lp.y)
		var lab: String = String(lm.get("label", ""))
		var r := Rect2(c.x - 62.0, c.y - 18.0, 124.0, 58.0)
		_label_items.append({"key": key, "letter": String(lm.get("letter", "")), "label": lab, "color": lm.get("color", Color(1, 1, 1)), "pos": c, "rect": r})
		hit_areas.append({"key": key, "rect": r, "name": lab})
	# extra: central park & harbor pier (quick-travel pills)
	var extras := [
		{"key": "park", "label": "센트럴 파크", "wx": 0.0, "wz": -258.0, "color": Color(0.42, 0.80, 0.48)},
		{"key": "harbor", "label": "해변 부두", "wx": 0.0, "wz": 392.0, "color": Color(0.30, 0.72, 0.94)},
	]
	for e in extras:
		var c2: Vector2 = map_px(float(e["wx"]), float(e["wz"]))
		var r2 := Rect2(c2.x - 56.0, c2.y - 15.0, 112.0, 34.0)
		_label_items.append({"key": String(e["key"]), "letter": "", "label": String(e["label"]), "color": e["color"], "pos": c2, "rect": r2})
		hit_areas.append({"key": String(e["key"]), "rect": r2, "name": String(e["label"])})


func open_map() -> void:
	is_open = true
	visible = true
	tap_count += 1
	last_open_frame = Engine.get_process_frames()
	_rebuild_items()
	queue_redraw()


func close_map() -> void:
	is_open = false
	visible = false
	if hud != null:
		hud.on_map_closed()
	queue_redraw()


func open_panel_rect() -> Rect2:
	_layout()
	return Rect2(map_rect.position.x - PANEL_PAD, map_rect.position.y - TOP_BAR, map_rect.size.x + PANEL_PAD * 2.0, map_rect.size.y + TOP_BAR + PANEL_PAD)


func _activate(key: String) -> void:
	marker_tap_count += 1
	close_map()
	if main != null and main.has_method("quick_travel"):
		main.quick_travel(key)


func _handle_press(pos: Vector2) -> bool:
	if not is_open:
		return false
	if close_rect.grow(6.0).has_point(pos):
		close_map()
		return true
	for a in hit_areas:
		if (a["rect"] as Rect2).has_point(pos):
			_activate(String(a["key"]))
			return true
	var panel := open_panel_rect()
	if not panel.has_point(pos):
		close_map()
		return true
	return true


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_handle_press(st.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_handle_press(mb.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and k.keycode == KEY_ESCAPE:
			close_map()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_open:
		return
	_pulse += delta
	queue_redraw()


func _draw() -> void:
	if not is_open:
		return
	if _label_items.is_empty():
		_rebuild_items()
	var vp: Vector2 = size
	# dim backdrop
	draw_rect(Rect2(0.0, 0.0, vp.x, vp.y), Color(0.02, 0.03, 0.06, 0.66))
	var panel := open_panel_rect()
	draw_rect(panel, Color(0.07, 0.10, 0.15, 0.97))
	draw_rect(panel, Color(0.55, 0.72, 0.92, 0.55), false, 2.0)
	# --- title bar ---
	var title: String = "HELLO CITY 지도"
	if f_bold != null:
		draw_string(f_bold, Vector2(panel.position.x + 14.0, panel.position.y + 30.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.94, 0.78))
		if f_med != null:
			draw_string(f_med, Vector2(panel.position.x + 14.0 + 190.0, panel.position.y + 29.0), "랜드마크를 누르면 바로 이동 · ✕ 닫기", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.82, 0.90, 1.0, 0.85))
	# close button
	var cc: Vector2 = close_rect.position + close_rect.size * 0.5
	draw_circle(cc, 20.0, Color(0.85, 0.22, 0.20, 0.95) if close_rect.grow(6.0).has_point(get_viewport().get_mouse_position()) else Color(0.32, 0.14, 0.14, 0.95))
	draw_arc(cc, 20.0, 0.0, TAU, 28, Color(1, 1, 1, 0.75), 1.8, true)
	if f_bold != null:
		draw_string(f_bold, cc + Vector2(-10.0, 8.0), "✕", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 1, 1, 0.97))
	# --- base map ---
	var hi_tex: Texture2D = null
	if hud != null and hud.minimap != null:
		hi_tex = hud.minimap.base_hi_texture
	if hi_tex == null and hud != null and hud.minimap != null:
		hi_tex = hud.minimap.base_texture
	if hi_tex != null:
		draw_texture_rect(hi_tex, map_rect, false)
	draw_rect(map_rect, Color(1, 1, 1, 0.35), false, 1.5)
	# --- live dots: NPC traffic (white), officers (blue), helis (amber) ---
	if main != null:
		for tc in main.traffic:
			if is_instance_valid(tc):
				var tp: Vector2 = map_px(tc.global_position.x, tc.global_position.z)
				draw_circle(tp, 3.0, Color(0.05, 0.07, 0.12, 0.9))
				draw_circle(tp, 2.2, Color(1.0, 0.95, 0.78, 0.95))
		for o in main.officers:
			if is_instance_valid(o):
				var op: Vector2 = map_px(o.global_position.x, o.global_position.z)
				draw_circle(op, 3.4, Color(0.30, 0.56, 1.0, 0.95))
		for h in main.helicopters:
			if is_instance_valid(h):
				var hp: Vector2 = map_px(h.global_position.x, h.global_position.z)
				var hr: float = 5.0 + 1.4 * sin(_pulse * 5.0)
				draw_circle(hp, hr, Color(1.0, 0.80, 0.25, 0.95))
				draw_arc(hp, hr + 4.0, 0.0, TAU, 20, Color(1.0, 0.80, 0.25, 0.45), 1.6, true)
	# --- landmarks: letter circle + Korean label ---
	for it in _label_items:
		var itv: Dictionary = it
		var p: Vector2 = itv["pos"]
		var col: Color = itv["color"]
		var lab: String = String(itv["label"])
		if String(itv["letter"]) != "":
			draw_circle(p, 17.0, Color(0.04, 0.07, 0.12, 0.95))
			draw_circle(p, 14.0, col)
			draw_arc(p, 17.0, 0.0, TAU, 27, Color(1, 1, 1, 0.85), 2.0, true)
			if f_bold != null:
				draw_string(f_bold, p + Vector2(-7.0, 7.0), String(itv["letter"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 1))
		# Korean label plate
		if f_bold != null:
			var fs: int = 17
			var tw: float = f_bold.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var plate := Rect2(p.x - tw * 0.5 - 8.0, p.y + 19.0, tw + 16.0, 24.0)
			if String(itv["letter"]) == "":
				plate = Rect2(p.x - tw * 0.5 - 10.0, p.y - 1.0, tw + 20.0, 28.0)
				draw_rect(Rect2(plate.position - Vector2(4, 3), plate.size + Vector2(8, 6)), Color(0.04, 0.07, 0.12, 0.92))
				draw_rect(Rect2(plate.position - Vector2(4, 3), plate.size + Vector2(8, 6)), col, false, 2.0)
				draw_string(f_bold, Vector2(plate.position.x + 10.0, plate.position.y + 21.0), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 1))
			else:
				draw_rect(plate, Color(0.04, 0.07, 0.12, 0.82))
				draw_string(f_bold, Vector2(plate.position.x + 8.0, plate.position.y + 18.0), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.97, 0.86, 1))
	# --- v0.8.0 enterable interior icons (warm door + "실내" name) ---
	for ii in _interior_items:
		var iv: Dictionary = ii
		var ip: Vector2 = iv["pos"]
		draw_circle(ip, 9.0, Color(0.04, 0.07, 0.12, 0.95))
		draw_circle(ip, 7.0, Color(1.0, 0.84, 0.38, 1.0))
		draw_rect(Rect2(ip.x - 2.6, ip.y - 4.0, 5.2, 8.0), Color(0.08, 0.12, 0.20, 1.0))
		if f_bold != null:
			var itxt: String = "실내 · " + String(iv["label"])
			var its: int = 13
			var itw: float = f_bold.get_string_size(itxt, HORIZONTAL_ALIGNMENT_LEFT, -1, its).x
			var iplate := Rect2(ip.x - itw * 0.5 - 6.0, ip.y + 11.0, itw + 12.0, 19.0)
			draw_rect(iplate, Color(0.04, 0.07, 0.12, 0.86))
			draw_rect(iplate, iv["color"], false, 1.5)
			draw_string(f_bold, Vector2(iplate.position.x + 6.0, iplate.position.y + 14.0), itxt, HORIZONTAL_ALIGNMENT_LEFT, -1, its, Color(1.0, 0.95, 0.80, 1.0))
	# --- player arrow ---
	if main != null and main.player != null and is_instance_valid(main.player):
		var pl = main.player
		var wpos: Vector3 = pl.global_position
		var ang: float = 0.0
		if pl.driving != null and is_instance_valid(pl.driving):
			wpos = pl.driving.global_position
			ang = pl.driving.heading
		elif pl.piloting != null and is_instance_valid(pl.piloting):
			wpos = pl.piloting.global_position
			ang = pl.piloting.yaw
		var fwd := Vector2(-sin(pl.yaw), -cos(pl.yaw)) if pl.driving == null else Vector2(sin(ang), cos(ang))
		var pp: Vector2 = map_px(wpos.x, wpos.z)
		var pa: float = atan2(fwd.y, fwd.x)
		var ca: float = cos(pa)
		var sa: float = sin(pa)
		var pts := PackedVector2Array()
		for v in [Vector2(16.0, 0.0), Vector2(-10.5, 9.5), Vector2(-5.0, 0.0), Vector2(-10.5, -9.5)]:
			var vv: Vector2 = v
			pts.append(pp + Vector2(vv.x * ca - vv.y * sa, vv.x * sa + vv.y * ca))
		draw_colored_polygon(pts, Color(1.0, 0.97, 0.70, 1.0))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.10, 0.07, 0.02, 0.95), 2.2, true)
		draw_arc(pp, 24.0 + 3.0 * sin(_pulse * 4.0), 0.0, TAU, 28, Color(1.0, 0.97, 0.70, 0.55), 2.0, true)
