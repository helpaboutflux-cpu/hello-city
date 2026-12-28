extends Control
# Touch / mouse round action button drawn with _draw (no theme assets).
# v0.3.1 real-device fixes:
#  - handles raw InputEventScreenTouch in _input() (hit-test = get_global_rect().has_point(),
#    tracks one finger index, marks the event handled so it never reaches the camera look-drag).
#    On Android the Control GUI pass / emulated mouse can drop real finger presses, so the old
#    _gui_input path could miss button touches (발사·조준·점프·탑승·달리기·헬기 상승/하강/엔진고장).
#  - emulated mouse events generated from touch are ignored here (never double-fire)
#  - desktop real mouse (device 0) still works for editor testing
#  - resets its pressed state on focus loss / app pause / visibility change so a dropped
#    finger index can never leave the button stuck white.

signal down_changed(is_down: bool)
signal tapped()
signal released_hold(held_secs: float)   # natural finger/mouse release of a hold button (not a reset)

var label: String = ""
var hold: bool = true
var is_down: bool = false
var active_state: bool = false
var font: Font
var accent: Color = Color(1, 1, 1, 0.85)
var fill: Color = Color(0.06, 0.09, 0.15, 0.52)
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
	draw_circle(c, r, Color(1.0, 1.0, 1.0, 0.92) if on else fill)
	draw_arc(c, r - 1.5, 0.0, TAU, 40, Color(0.06, 0.09, 0.15, 0.6) if on else accent, 2.0, true)
	if font != null and label != "":
		var fs := int(clampf(r * 0.42, 12.0, 24.0))
		var ts := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(font, c + Vector2(-ts.x * 0.5, fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.06, 0.09, 0.15) if on else Color(1.0, 1.0, 1.0, 0.95))
