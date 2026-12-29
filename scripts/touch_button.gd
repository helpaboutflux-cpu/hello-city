extends Control
# Touch / mouse round action button drawn with _draw (no theme assets).
# v0.3.1 real-device fixes:
#  - handles raw InputEventScreenTouch in _input() (hit-test = get_global_rect().has_point(),
#    tracks one finger index, marks the event handled so it never reaches the camera look-drag).
#  - emulated mouse events generated from touch are ignored here (never double-fire)
#  - desktop real mouse (device 0) still works for editor testing
#  - resets its pressed state on focus loss / app pause / visibility change
# v1.0.0 icon buttons: `icon_tex` (assets/icons/ui_*.png) drawn centred instead of the text label;
#    optional `caption` (2-4 chars) drawn small under the icon for contextual buttons (탑승/하차).
#    `label` stays the logical name (T33 checks 발사/조준 on the unified attack/aim button).

signal down_changed(is_down: bool)
signal tapped()
signal released_hold(held_secs: float)   # natural finger/mouse release of a hold button (not a reset)

var label: String = ""
var caption: String = ""
var icon_tex: Texture2D = null
var icon_scale: float = 0.50
var hold: bool = true
var is_down: bool = false
var active_state: bool = false
var font: Font
var accent: Color = Color(1.0, 0.80, 0.45, 0.95)
var fill: Color = Color(0.04, 0.07, 0.13, 0.56)
var _touch_id: int = -1
var _mouse_down: bool = false
var _last_tap_ms: int = -1000
var _press_ms: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process_input(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		reset_state()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		reset_state()


func reset_state() -> void:
	_touch_id = -1
	_mouse_down = false
	if is_down:
		is_down = false
		down_changed.emit(false)
	queue_redraw()


func _hit(p: Vector2) -> bool:
	return is_visible_in_tree() and get_global_rect().has_point(p)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _touch_id == -1 and not _mouse_down and _hit(st.position):
				_touch_id = st.index
				_press()
				get_viewport().set_input_as_handled()
		elif _touch_id != -1 and st.index == _touch_id:
			_touch_id = -1
			_release()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return   # touch is already handled via InputEventScreenTouch — never double-fire
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not _mouse_down and _touch_id == -1 and _hit(mb.position):
					_mouse_down = true
					_press()
					get_viewport().set_input_as_handled()
			elif _mouse_down:
				_mouse_down = false
				_release()
				get_viewport().set_input_as_handled()


func _press() -> void:
	if not hold:
		var now := Time.get_ticks_msec()
		if now - _last_tap_ms > 120:
			_last_tap_ms = now
			tapped.emit()
		queue_redraw()
		return
	_press_ms = Time.get_ticks_msec()
	is_down = true
	down_changed.emit(true)
	queue_redraw()


func _release() -> void:
	if not hold:
		return
	if is_down:
		is_down = false
		released_hold.emit(float(Time.get_ticks_msec() - _press_ms) / 1000.0)
		down_changed.emit(false)
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 2.0
	var on := is_down or active_state
	# glass body
	draw_circle(c, r, Color(0.05, 0.08, 0.14, 0.60))
	if on:
		draw_circle(c, r, Color(1.0, 1.0, 1.0, 0.92) if is_down else Color(accent.r, accent.g, accent.b, 0.95))
	# rim
	draw_arc(c, r - 1.5, 0.0, TAU, 48, accent if (on or active_state) else Color(1, 1, 1, 0.30), 2.4 if on else 1.8, true)
	# inner soft ring
	draw_arc(c, r - 7.0, 0.0, TAU, 48, Color(1, 1, 1, 0.10 if not on else 0.25), 1.4, true)
	var ink: Color = Color(0.06, 0.09, 0.15, 0.96) if is_down else Color(1, 1, 1, 0.97)
	if icon_tex != null:
		var px: float = minf(size.x, size.y) * icon_scale
		var y_off: float = -5.0 if caption != "" else 0.0
		draw_texture_rect(icon_tex, Rect2(c.x - px * 0.5, c.y - px * 0.5 + y_off, px, px), false, ink)
		if caption != "" and font != null:
			var cfs: int = int(clampf(r * 0.20, 11.0, 16.0))
			var cs: Vector2 = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_CENTER, -1, cfs)
			draw_string(font, Vector2(c.x - cs.x * 0.5, c.y + r * 0.78), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, ink)
	elif font != null and label != "":
		var fs := int(clampf(r * 0.42, 12.0, 24.0))
		var ts := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(font, c + Vector2(-ts.x * 0.5, fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
