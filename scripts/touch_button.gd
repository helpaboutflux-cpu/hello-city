extends Control
# Touch / mouse round action button drawn with _draw (no theme assets).
# Mobile-safe (v0.2):
#  - handles InputEventScreenTouch directly and IGNORES emulated mouse events
#    (emulate_mouse_from_touch=true generates both, which would double-fire!)
#  - desktop real mouse (device 0) still works for editor testing
#  - resets its pressed state on focus loss / app pause / visibility change so a dropped
#    finger index can never leave the button stuck white.

signal down_changed(is_down: bool)
signal tapped()

var label: String = ""
var hold: bool = true
var is_down: bool = false
var active_state: bool = false
var font: Font
var accent: Color = Color(1, 1, 1, 0.85)
var fill: Color = Color(0.06, 0.09, 0.15, 0.52)
var _touch_id: int = -1
var _last_tap_ms: int = -1000


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		reset_state()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		reset_state()


func reset_state() -> void:
	_touch_id = -1
	if is_down:
		is_down = false
		down_changed.emit(false)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _touch_id == -1:
				_touch_id = st.index
				_press()
		else:
			# accept own finger release, or a stray release to unstick a lost finger index
			if st.index == _touch_id or _touch_id == -1:
				_touch_id = -1
				_release()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return   # touch is already handled above — never double-fire
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press()
			else:
				_release()


func _press() -> void:
	if not hold:
		var now := Time.get_ticks_msec()
		if now - _last_tap_ms > 120:
			_last_tap_ms = now
			tapped.emit()
		queue_redraw()
		return
	is_down = true
	down_changed.emit(true)
	queue_redraw()


func _release() -> void:
	if not hold:
		return
	if is_down:
		is_down = false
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
