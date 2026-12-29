extends Control
# Hello City v0.3 — HUD mini-map.
# Static base map (districts, park, boardwalk, beach, ocean, roads, buildings) is baked once
# into an ImageTexture, then live markers (player arrow, helicopters, police station) are
# redrawn at ~12 Hz. World X maps to screen X (east right), world Z maps to screen Y (south down).

const MAP_WORLD := Rect2(-470.0, -450.0, 940.0, 940.0)
const VIEW_SIZE := 188.0
const VIEW_INSET := 4.0
const VIEW_INNER := 180.0
const BASE_PX := 256
const REDRAW_DT := 0.08

var main
var hud
var f_bold: Font
var base_texture: ImageTexture
var base_hi_texture: ImageTexture
var base_image: Image
var _bake_px: int = 256
var tap_to_open: bool = true
var map_world: Rect2 = MAP_WORLD

var markers_updated: bool = false
var last_draw_ok: bool = false
var player_px: Vector2 = Vector2.ZERO
var player_angle: float = 0.0
var heli_px: Array = []
var station_px: Vector2 = Vector2.ZERO
var landmark_px: Array = []          # v0.5.0: [{key, letter, color, pos: Vector2}]
var interior_px: Array = []          # v0.8.0: [{key, color, pos: Vector2}] enterable interior door icons
var marker_counts: Dictionary = {"player": 0, "heli": 0, "police": 0, "landmarks": 0, "interiors": 0}
var _acc: float = 0.0
var _pulse: float = 0.0
var _labels: Array = []


func setup(main_node, hud_node) -> void:
	main = main_node
	hud = hud_node
	f_bold = hud.f_bold if hud != null else null
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	size = Vector2(VIEW_SIZE, VIEW_SIZE)
	_build_base()
	_build_labels()
	_update_markers()


func world_to_map(wx: float, wz: float) -> Vector2:
	var s: float = VIEW_INNER / MAP_WORLD.size.x
	return Vector2(VIEW_INSET + (wx - MAP_WORLD.position.x) * s, VIEW_INSET + (wz - MAP_WORLD.position.y) * s)


func _img_rect(x0: float, z0: float, x1: float, z1: float, col: Color) -> void:
	if base_image == null:
		return
	var s: float = float(_bake_px) / MAP_WORLD.size.x
	var px0 := clampi(int(floor((x0 - MAP_WORLD.position.x) * s)), 0, _bake_px - 1)
	var px1 := clampi(int(ceil((x1 - MAP_WORLD.position.x) * s)), px0 + 1, _bake_px)
	var py0 := clampi(int(floor((z0 - MAP_WORLD.position.y) * s)), 0, _bake_px - 1)
	var py1 := clampi(int(ceil((z1 - MAP_WORLD.position.y) * s)), py0 + 1, _bake_px)
	base_image.fill_rect(Rect2i(px0, py0, maxi(1, px1 - px0), maxi(1, py1 - py0)), col)


func _build_base() -> void:
	base_texture = _bake(BASE_PX)
	base_hi_texture = _bake(1024)


func _bake(px: int) -> ImageTexture:
	_bake_px = px
	base_image = Image.create(px, px, false, Image.FORMAT_RGBA8)
	base_image.fill(Color(0.155, 0.19, 0.25))
	var w = main.world
	# --- districts ---
	_img_rect(-420.0, -293.0, 420.0, 178.0, Color(0.19, 0.23, 0.30))      # midtown / outer land
	_img_rect(-420.0, -420.0, 420.0, -307.0, Color(0.24, 0.27, 0.25))     # north hills
	_img_rect(-177.0, -162.0, 177.0, 162.0, Color(0.16, 0.31, 0.22))      # greenbelt ring
	_img_rect(-155.0, -135.0, 155.0, 135.0, Color(0.26, 0.29, 0.35))      # downtown
	_img_rect(-293.0, -293.0, 293.0, -178.0, Color(0.16, 0.40, 0.24))     # central park
	_img_rect(-293.0, -239.0, 293.0, -231.0, Color(0.43, 0.49, 0.42))     # park promenade
	_img_rect(-3.0, -293.0, 3.0, -178.0, Color(0.43, 0.49, 0.42))
	_img_rect(-153.0, -293.0, -147.0, -178.0, Color(0.43, 0.49, 0.42))
	_img_rect(147.0, -293.0, 153.0, -178.0, Color(0.43, 0.49, 0.42))
	# v0.5.0 — Korean apartment complex (동쪽, 진입로·중앙 정원·놀이터 구역)
	if w.district_rects.has("apartment"):
		var ar: Rect2 = w.district_rects["apartment"]
		_img_rect(ar.position.x, ar.position.y, ar.end.x, ar.end.y, Color(0.17, 0.35, 0.22))
		_img_rect(313.5, -243.0, 354.5, -131.0, Color(0.22, 0.48, 0.28))     # central park lawn
		_img_rect(380.8, -220.2, 397.2, -207.8, Color(0.66, 0.42, 0.30))    # playground rubber tiles
		_img_rect(358.4, -289.5, 365.6, -84.0, Color(0.46, 0.50, 0.56))     # through drive
	_img_rect(-420.0, 178.0, 420.0, 307.0, Color(0.21, 0.25, 0.32))       # waterfront blocks
	_img_rect(-420.0, 307.0, 420.0, 318.0, Color(0.52, 0.39, 0.24))       # boardwalk
	_img_rect(-420.0, 318.0, 420.0, 360.0, Color(0.76, 0.67, 0.46))       # beach sand
	_img_rect(-950.0, 360.0, 950.0, 430.0, Color(0.20, 0.52, 0.64))       # shallow ocean
	_img_rect(-950.0, 430.0, 950.0, 560.0, Color(0.13, 0.40, 0.58))       # mid ocean
	_img_rect(-950.0, 560.0, 950.0, 1000.0, Color(0.08, 0.29, 0.49))      # deep ocean
	# --- buildings (faint blocks) ---
	for br in w.building_rects:
		var r: Rect2 = br
		_img_rect(r.position.x, r.position.y, r.end.x, r.end.y, Color(0.44, 0.49, 0.57, 0.78))
	# --- roads on top ---
	for rr in w.road_rects:
		var r2: Rect2 = rr
		_img_rect(r2.position.x, r2.position.y, r2.end.x, r2.end.y, Color(0.70, 0.74, 0.80))
	# --- pier ---
	_img_rect(-5.0, 318.0, 5.0, 420.0, Color(0.56, 0.43, 0.27))
	return ImageTexture.create_from_image(base_image)


func _add_label(text: String, wx: float, wz: float, font_size: int, col: Color) -> void:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if f_bold != null:
		l.add_theme_font_override("font", f_bold)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.85))
	l.add_theme_constant_override("outline_size", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(80.0, 12.0)
	var p := world_to_map(wx, wz)
	l.position = Vector2(p.x - 40.0, p.y - 6.0)
	add_child(l)
	_labels.append(l)


func _build_labels() -> void:
	_add_label("DOWNTOWN", 0.0, -58.0, 8, Color(1, 1, 1, 0.82))
	_add_label("PARK", -120.0, -242.0, 8, Color(0.80, 1.0, 0.82, 0.9))
	_add_label("MIDTOWN", 352.0, -76.0, 8, Color(1, 1, 1, 0.62))
	_add_label("MIDTOWN", -352.0, -76.0, 8, Color(1, 1, 1, 0.62))
	_add_label("HILLS", 0.0, -386.0, 8, Color(1, 1, 1, 0.60))
	_add_label("BEACH", 280.0, 339.0, 8, Color(0.26, 0.20, 0.10, 0.95))
	_add_label("OCEAN", 0.0, 452.0, 9, Color(0.84, 0.95, 1.0, 0.85))
	_add_label("APT", 362.0, -160.0, 8, Color(0.82, 1.0, 0.84, 0.95))


func _update_markers() -> void:
	heli_px.clear()
	landmark_px.clear()
	interior_px.clear()
	marker_counts = {"player": 0, "heli": 0, "police": 0, "landmarks": 0, "interiors": 0}
	if main == null:
		return
	var pl = main.player
	if pl != null and is_instance_valid(pl):
		var wpos: Vector3 = pl.global_position
		var fwd := Vector2(-sin(pl.yaw), -cos(pl.yaw))
		if pl.piloting != null and is_instance_valid(pl.piloting):
			wpos = pl.piloting.global_position
			var hy: float = pl.piloting.yaw
			fwd = Vector2(sin(hy), cos(hy))
		elif pl.driving != null and is_instance_valid(pl.driving):
			wpos = pl.driving.global_position
			var hh: float = pl.driving.heading
			fwd = Vector2(sin(hh), cos(hh))
		player_px = world_to_map(wpos.x, wpos.z)
		player_angle = atan2(fwd.y, fwd.x)
		marker_counts["player"] = 1
	for h in main.helicopters:
		if is_instance_valid(h):
			heli_px.append(world_to_map(h.global_position.x, h.global_position.z))
	marker_counts["heli"] = heli_px.size()
	station_px = world_to_map(0.0, 52.0)
	marker_counts["police"] = 1
	# v0.5.0 landmark markers (P is drawn separately below; F/H/C/S/M/L/A from world.landmark_markers)
	if main.world != null:
		for lm in main.world.landmark_markers:
			if String(lm.get("key", "")) == "police":
				continue
			var lp: Vector2 = lm["pos"]
			var mp := world_to_map(lp.x, lp.y)
			landmark_px.append({"key": lm["key"], "letter": lm["letter"], "color": lm["color"], "pos": mp})
	marker_counts["landmarks"] = landmark_px.size()
	# v0.8.0 — walk-in interior door icons (kept visible on the mini-map while inside too)
	for im in main.world.interior_markers:
		var iw: Vector2 = im["pos"]
		var imp := world_to_map(iw.x, iw.y)
		interior_px.append({"key": im["key"], "color": im["color"], "pos": imp})
	marker_counts["interiors"] = interior_px.size()
	markers_updated = true


func _input(event: InputEvent) -> void:
	# v0.6.0 — tap the mini-map to open the big city map (real ScreenTouch first; desktop mouse separate)
	if not tap_to_open or hud == null or not is_visible_in_tree():
		return
	if hud.phone_open or hud.map_open or hud.is_paused:
		return
	var hit := false
	var pos := Vector2.ZERO
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			hit = true
			pos = st.position
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			hit = true
			pos = mb.position
	if hit and get_global_rect().has_point(pos):
		get_viewport().set_input_as_handled()
		if hud.has_method("open_big_map"):
			hud.open_big_map()


func _process(delta: float) -> void:
	if main == null:
		return
	_acc += delta
	_pulse += delta
	if _acc >= REDRAW_DT:
		_acc = 0.0
		_update_markers()
		queue_redraw()


func _draw() -> void:
	# rounded-ish dark panel + border
	draw_rect(Rect2(0.0, 0.0, VIEW_SIZE, VIEW_SIZE), Color(0.03, 0.06, 0.12, 0.60))
	draw_rect(Rect2(0.0, 0.0, VIEW_SIZE, VIEW_SIZE), Color(1, 1, 1, 0.24), false, 1.5)
	if base_texture != null:
		draw_texture_rect(base_texture, Rect2(VIEW_INSET, VIEW_INSET, VIEW_INNER, VIEW_INNER), false)
	# v0.5.0 landmark markers: F 소방서 · H 병원 · C 시청 · S 쇼핑몰 · M 박물관 · L 도서관 · A 아파트 단지
	for lm in landmark_px:
		var lmv: Dictionary = lm
		var lpos: Vector2 = lmv["pos"]
		draw_circle(lpos, 4.2, Color(0.04, 0.07, 0.12, 0.92))
		draw_circle(lpos, 3.2, lmv["color"])
		if f_bold != null:
			draw_string(f_bold, lpos + Vector2(-2.4, 3.0), String(lmv["letter"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1, 1))
	# v0.8.0 interior door icons (warm door glyph inside a dark ring)
	for imk in interior_px:
		var imv: Dictionary = imk
		var ipos: Vector2 = imv["pos"]
		draw_circle(ipos, 5.2, Color(0.04, 0.07, 0.12, 0.95))
		draw_circle(ipos, 4.2, Color(1.0, 0.84, 0.38, 1.0))
		draw_rect(Rect2(ipos.x - 1.5, ipos.y - 2.2, 3.0, 4.4), Color(0.08, 0.12, 0.20, 1.0))
	# police station (blue dot + P)
	draw_circle(station_px, 4.0, Color(0.08, 0.16, 0.32, 0.9))
	draw_circle(station_px, 3.0, Color(0.36, 0.64, 1.0, 1.0))
	if f_bold != null:
		draw_string(f_bold, station_px + Vector2(-2.4, 3.0), "P", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1, 1))
	# helicopters (amber dots)
	for hp in heli_px:
		var p: Vector2 = hp
		var r: float = 2.6 + 0.7 * sin(_pulse * 5.0)
		draw_circle(p, r + 1.0, Color(0.05, 0.05, 0.08, 0.85))
		draw_circle(p, r, Color(1.0, 0.80, 0.25, 1.0))
	# player arrow (triangle oriented to facing direction)
	if int(marker_counts.get("player", 0)) > 0:
		var pts := PackedVector2Array()
		var ca := cos(player_angle)
		var sa := sin(player_angle)
		var raw := [Vector2(6.4, 0.0), Vector2(-4.2, 4.0), Vector2(-2.0, 0.0), Vector2(-4.2, -4.0)]
		for v in raw:
			var vv: Vector2 = v
			pts.append(player_px + Vector2(vv.x * ca - vv.y * sa, vv.x * sa + vv.y * ca))
		draw_colored_polygon(pts, Color(1.0, 0.96, 0.72, 1.0))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.08, 0.06, 0.02, 0.9), 1.2, true)
	# compass N
	if f_bold != null:
		draw_string(f_bold, Vector2(VIEW_INSET + 3.0, VIEW_INSET + 11.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1, 0.75))
	last_draw_ok = true
