extends Control
# v0.4.0 — rounded rectangular tap target for the in-game smartphone / settings UI.
# v1.0.0 — PNG icon support (assets/icons/ui_*.png): app grid tiles, pill / toggle / page / icon
#          buttons draw a crisp white icon texture instead of procedural glyphs (glyph fallback kept).
# Drawn with _draw (no theme assets) and fed by raw InputEventScreenTouch in _input()
# (same real-device-safe path as touch_button.gd: tracks one finger index, hit-tests
# get_global_rect(), marks the event handled, ignores emulated mouse events from touch).
# Desktop mouse (device 0) still works for editor testing.

signal tapped()

var label: String = ""
var sub: String = ""
var glyph: String = ""
var icon_tex: Texture2D = null
var style: String = "list"          # app | list | pill | toggle | dest | page | icon
var active: bool = false
var enabled: bool = true
var accent: Color = Color(0.55, 0.68, 0.86)
var swatch: Color = Color(0, 0, 0, 0)
var font_bold: Font
var font_med: Font
var text_align: int = HORIZONTAL_ALIGNMENT_LEFT

var _touch_id: int = -1
var _mouse_down: bool = false
var _last_tap_ms: int = -1000
var _pressed_visual: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(true)


func reset_state() -> void:
	_touch_id = -1
	_mouse_down = false
	_pressed_visual = false
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		reset_state()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		reset_state()


func _hit(p: Vector2) -> bool:
	return is_visible_in_tree() and enabled and get_global_rect().has_point(p)


func _fire() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_tap_ms < 90:
		return
	_last_tap_ms = now
	_pressed_visual = true
	queue_redraw()
	tapped.emit()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _touch_id == -1 and not _mouse_down and _hit(st.position):
				_touch_id = st.index
				get_viewport().set_input_as_handled()
				_fire()
		elif _touch_id != -1 and st.index == _touch_id:
			_touch_id = -1
			_pressed_visual = false
			queue_redraw()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not _mouse_down and _touch_id == -1 and _hit(mb.position):
					_mouse_down = true
					get_viewport().set_input_as_handled()
					_fire()
			elif _mouse_down:
				_mouse_down = false
				_pressed_visual = false
				queue_redraw()
				get_viewport().set_input_as_handled()


func _box(bg: Color, radius: int, border: Color = Color(0, 0, 0, 0), bw: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if bw > 0:
		sb.set_border_width_all(bw)
		sb.border_color = border
	return sb


func _draw_icon_tex(center: Vector2, px: float, col: Color) -> void:
	if icon_tex == null:
		return
	var r := Rect2(center - Vector2(px, px) * 0.5, Vector2(px, px))
	draw_texture_rect(icon_tex, r, false, col)


func _draw() -> void:
	if size.x < 2.0 or size.y < 2.0:
		return
	var r := Rect2(Vector2.ZERO, size)
	if style == "app":
		_draw_app(r)
	elif style == "pill":
		_draw_pill(r)
	elif style == "toggle":
		_draw_toggle(r)
	elif style == "page":
		_draw_page(r)
	elif style == "dest":
		_draw_list(r, true)
	elif style == "icon":
		_draw_icon(r)
	else:
		_draw_list(r, false)


func _draw_icon(r: Rect2) -> void:
	var on := active or _pressed_visual
	var bg := Color(1, 1, 1, 0.94) if on else Color(0.05, 0.08, 0.14, 0.66)
	draw_style_box(_box(bg, int(r.size.y * 0.34), Color(1, 1, 1, 0.26), 1), r)
	var c := r.get_center()
	var col := Color(0.06, 0.09, 0.15) if on else Color(1, 1, 1, 0.95)
	if icon_tex != null:
		var px: float = r.size.y * (0.48 if label == "" else 0.42)
		_draw_icon_tex(c + Vector2(0.0, -6.0 if label != "" else 0.0), px, col)
	elif glyph != "":
		_draw_glyph(c + Vector2(0.0, -7.0 if label != "" else 0.0), r.size.y * 0.24, col)
	if label != "" and font_med != null:
		var fs := int(clampf(r.size.y * 0.22, 9.0, 16.0))
		var ts := font_med.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(font_med, Vector2(c.x - ts.x * 0.5, r.end.y - 5.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_app(r: Rect2) -> void:
	# v1.0.0 home-screen tile: coloured rounded-square app icon (PNG glyph) + short label below
	var pressed := _pressed_visual
	var tile_sz: float = minf(minf(r.size.x - 6.0, r.size.y - 34.0), 66.0)
	var tile := Rect2(r.position.x + (r.size.x - tile_sz) * 0.5, r.position.y + 4.0, tile_sz, tile_sz)
	var base: Color = accent if not pressed else accent.lightened(0.18)
	# soft drop shadow
	var sh := StyleBoxFlat.new()
	sh.bg_color = Color(0.0, 0.0, 0.0, 0.32)
	sh.set_corner_radius_all(int(tile_sz * 0.28))
	draw_style_box(sh, Rect2(tile.position + Vector2(0.0, 3.0), tile.size))
	# tile body (two-tone for a subtle sheen)
	var body := StyleBoxFlat.new()
	body.bg_color = Color(base.r, base.g, base.b, 0.96)
	body.border_color = Color(1, 1, 1, 0.22)
	body.set_border_width_all(1)
	body.set_corner_radius_all(int(tile_sz * 0.28))
	draw_style_box(body, tile)
	var gloss := StyleBoxFlat.new()
	gloss.bg_color = Color(1, 1, 1, 0.10)
	gloss.set_corner_radius_all(int(tile_sz * 0.24))
	draw_style_box(gloss, Rect2(tile.position + Vector2(3.0, 3.0), Vector2(tile.size.x - 6.0, tile.size.y * 0.42)))
	# icon
	if icon_tex != null:
		_draw_icon_tex(tile.get_center(), tile_sz * 0.58, Color(1, 1, 1, 0.97))
	elif glyph != "":
		_draw_glyph(tile.get_center(), tile_sz * 0.26, Color(1, 1, 1, 0.97))
	# label
	if font_med != null and label != "":
		var fs: int = 13
		var ts: Vector2 = font_med.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(font_med, Vector2(r.position.x + (r.size.x - ts.x) * 0.5, tile.end.y + 20.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.96, 0.97, 0.99))


func _draw_list(r: Rect2, show_sub: bool) -> void:
	var dim := not enabled
	var bg := Color(0.20, 0.24, 0.32, 0.98) if _pressed_visual else Color(0.13, 0.16, 0.22, 0.94)
	if dim:
		bg.a = 0.45
	draw_style_box(_box(bg, 14, Color(1, 1, 1, 0.07), 1), r)
	var tx := 16.0
	if swatch.a > 0.01:
		draw_circle(Vector2(18.0, r.size.y * 0.5), minf(9.0, r.size.y * 0.22), swatch)
		tx = 36.0
	if font_med != null:
		var fs := int(clampf(r.size.y * 0.34, 12.0, 18.0))
		var base_y := r.size.y * (0.44 if show_sub and sub != "" else 0.5) + fs * 0.36
		var col := Color(0.97, 0.98, 0.99, 0.55 if dim else 0.98)
		draw_string(font_med, Vector2(tx, base_y), label, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - tx - 30.0, fs, col)
		if show_sub and sub != "" and font_med != null:
			var fs2 := int(clampf(r.size.y * 0.24, 9.0, 13.0))
			draw_string(font_med, Vector2(tx, base_y + fs2 + 2.0), sub, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - tx - 30.0, fs2, Color(0.66, 0.72, 0.80))
	if glyph != "":
		_draw_glyph(Vector2(r.size.x - 22.0, r.size.y * 0.5), minf(9.0, r.size.y * 0.24), Color(0.78, 0.84, 0.92, 0.5))


func _draw_pill(r: Rect2) -> void:
	var on := active
	var bg := accent if on else Color(0.15, 0.19, 0.26, 0.95)
	if _pressed_visual:
		bg = bg.lightened(0.12)
	if not enabled:
		bg.a *= 0.5
	draw_style_box(_box(bg, int(minf(r.size.y * 0.5, 18.0)), Color(1, 1, 1, 0.12), 1), r)
	var col := Color(0.06, 0.08, 0.12) if on else Color(0.96, 0.97, 0.99, 0.55 if not enabled else 0.95)
	var fs := int(clampf(r.size.y * 0.42, 11.0, 17.0))
	var has_icon: bool = icon_tex != null
	if font_med == null:
		return
	var ts: Vector2 = font_med.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs) if label != "" else Vector2.ZERO
	var icon_px: float = minf(r.size.y * 0.56, 24.0)
	var gap: float = 6.0 if (has_icon and label != "") else 0.0
	var total_w: float = (icon_px if has_icon else 0.0) + gap + ts.x
	var x0: float = r.position.x + (r.size.x - total_w) * 0.5
	if has_icon:
		_draw_icon_tex(Vector2(x0 + icon_px * 0.5, r.position.y + r.size.y * 0.5), icon_px, col)
	if label != "":
		draw_string(font_med, Vector2(x0 + (icon_px + gap if has_icon else 0.0), r.position.y + r.size.y * 0.5 + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_toggle(r: Rect2) -> void:
	draw_style_box(_box(Color(0.13, 0.16, 0.22, 0.94), 14, Color(1, 1, 1, 0.07), 1), r)
	var tx: float = 16.0
	var col := Color(0.97, 0.98, 0.99)
	if icon_tex != null:
		var px: float = minf(r.size.y * 0.46, 24.0)
		_draw_icon_tex(Vector2(tx + px * 0.5, r.position.y + r.size.y * 0.5), px, col)
		tx += px + 10.0
	if font_med != null:
		var fs := int(clampf(r.size.y * 0.36, 12.0, 17.0))
		draw_string(font_med, Vector2(tx, r.position.y + r.size.y * 0.5 + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - tx - 100.0, fs, col)
	# pill track
	var tw := 62.0
	var th := 30.0
	var tr := Rect2(r.position.x + r.size.x - tw - 14.0, r.position.y + (r.size.y - th) * 0.5, tw, th)
	var track := accent if active else Color(0.28, 0.32, 0.40, 0.95)
	draw_style_box(_box(track, 15), tr)
	var knob_x := tr.position.x + (tw - 15.0 if active else 15.0)
	draw_circle(Vector2(knob_x, tr.position.y + th * 0.5), 11.5, Color(0.97, 0.98, 0.99))


func _draw_page(r: Rect2) -> void:
	var bg := Color(0.20, 0.24, 0.32, 0.98) if _pressed_visual else Color(0.13, 0.16, 0.22, 0.9)
	draw_style_box(_box(bg, 12, Color(1, 1, 1, 0.08), 1), r)
	var col := Color(0.90, 0.93, 0.97, 0.92)
	if icon_tex != null:
		var px: float = minf(r.size.x, r.size.y) * 0.50
		_draw_icon_tex(r.get_center(), px, col)
	elif glyph == "back":
		_draw_glyph(r.get_center(), minf(r.size.x, r.size.y) * 0.30, col)
	elif font_med != null and label != "":
		var fs := int(clampf(r.size.y * 0.42, 11.0, 16.0))
		var ts := font_med.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(font_med, Vector2(r.position.x + (r.size.x - ts.x) * 0.5, r.position.y + r.size.y * 0.5 + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_glyph(c: Vector2, r: float, col: Color) -> void:
	match glyph:
		"sun":
			draw_circle(c, r * 0.5, col)
			for i in 8:
				var a := TAU * float(i) / 8.0
				var d := Vector2(cos(a), sin(a))
				draw_line(c + d * r * 0.72, c + d * r * 1.05, col, maxf(1.5, r * 0.14), true)
		"pin":
			draw_circle(c + Vector2(0, -r * 0.18), r * 0.52, col)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-r * 0.48, r * 0.05), c + Vector2(r * 0.48, r * 0.05), c + Vector2(0, r * 0.95)
			]), col)
			draw_circle(c + Vector2(0, -r * 0.18), r * 0.22, Color(0.14, 0.17, 0.22, 0.9))
		"car":
			draw_style_box(_box(col, int(r * 0.22)), Rect2(c.x - r * 0.95, c.y - r * 0.55, r * 1.9, r * 0.95))
			draw_style_box(_box(col, int(r * 0.18)), Rect2(c.x - r * 0.55, c.y - r * 0.95, r * 1.1, r * 0.65))
			draw_circle(Vector2(c.x - r * 0.55, c.y + r * 0.48), r * 0.28, col)
			draw_circle(Vector2(c.x + r * 0.55, c.y + r * 0.48), r * 0.28, col)
		"camera":
			draw_style_box(_box(col, int(r * 0.2)), Rect2(c.x - r, c.y - r * 0.62, r * 2.0, r * 1.36))
			draw_style_box(_box(col, int(r * 0.12)), Rect2(c.x - r * 0.34, c.y - r * 0.92, r * 0.68, r * 0.38))
			draw_circle(c, r * 0.42, Color(0.16, 0.19, 0.25, 0.95))
			draw_circle(c, r * 0.26, col)
		"gear":
			draw_circle(c, r * 0.72, col)
			for i in 8:
				var a2 := TAU * float(i) / 8.0
				var d2 := Vector2(cos(a2), sin(a2))
				draw_circle(c + d2 * r * 0.86, r * 0.20, col)
			draw_circle(c, r * 0.34, Color(0.16, 0.19, 0.25, 0.95))
		"back":
			draw_polyline(PackedVector2Array([c + Vector2(r * 0.35, -r * 0.75), c + Vector2(-r * 0.35, 0), c + Vector2(r * 0.35, r * 0.75)]), col, maxf(2.0, r * 0.24), true)
		"home":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r, -r * 0.05), c + Vector2(0, -r * 0.95), c + Vector2(r, -r * 0.05)]), col)
			draw_style_box(_box(col, int(r * 0.14)), Rect2(c.x - r * 0.68, c.y - r * 0.12, r * 1.36, r * 0.95))
		"close":
			draw_line(c + Vector2(-r * 0.7, -r * 0.7), c + Vector2(r * 0.7, r * 0.7), col, maxf(2.0, r * 0.22), true)
			draw_line(c + Vector2(r * 0.7, -r * 0.7), c + Vector2(-r * 0.7, r * 0.7), col, maxf(2.0, r * 0.22), true)
		"time":
			draw_arc(c, r * 0.9, 0.0, TAU, 24, col, maxf(1.5, r * 0.16), true)
			draw_line(c, c + Vector2(0, -r * 0.55), col, maxf(1.5, r * 0.16), true)
			draw_line(c, c + Vector2(r * 0.4, r * 0.1), col, maxf(1.5, r * 0.16), true)
		"phone":
			var pw := r * 0.62
			var ph := r * 0.95
			var phone_sb := _box(Color(0, 0, 0, 0), int(pw * 0.34), col, int(maxf(1.8, r * 0.16)))
			draw_style_box(phone_sb, Rect2(c.x - pw, c.y - ph, pw * 2.0, ph * 2.0))
			draw_circle(Vector2(c.x, c.y + ph * 0.62), r * 0.12, col)
		_:
			pass
