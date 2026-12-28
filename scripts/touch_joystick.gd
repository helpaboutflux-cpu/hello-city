extends Control
# Virtual joystick (dynamic centre). value: x right+, y up+ (forward).
# v0.2: deadzone (thumb tremor -> exact Vector2.ZERO), ignores emulated mouse events from
# touch, and resets cleanly on focus loss / pause so it can never stick.

const DEADZONE := 0.12

var value: Vector2 = Vector2.ZERO
var active: bool = false
var touch_id: int = -1
var _knob: Vector2 = Vector2.ZERO
var _center: Vector2 = Vector2.ZERO
var _maxd: float = 80.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		reset_state()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		reset_state()


func reset_state() -> void:
	_reset()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not active:
			active = true
			touch_id = st.index
			_center = st.position
			_maxd = maxf(size.x * 0.5 - 30.0, 30.0)
			_update(st.position)
		elif not st.pressed and (st.index == touch_id or touch_id == -1):
			_reset()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if active and sd.index == touch_id:
			_update(sd.position)
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return   # touch already handled above — never double-fire
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and not active:
				active = true
				touch_id = -1
				_center = mb.position
				_maxd = maxf(size.x * 0.5 - 30.0, 30.0)
				_update(mb.position)
			elif not mb.pressed and active and touch_id == -1:
				_reset()
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if active and touch_id == -1:
			_update((event as InputEventMouseMotion).position)


func _update(p: Vector2) -> void:
	var d := p - _center
	var l := d.length()
	if l > _maxd:
		d = d.normalized() * _maxd
		l = _maxd
	_knob = d
	var dz: float = _maxd * DEADZONE
	var mag := 0.0
	if l > dz:
		mag = clampf((l - dz) / maxf(_maxd - dz, 0.001), 0.0, 1.0)
	if mag <= 0.0 or l < 0.001:
		value = Vector2.ZERO
	else:
		value = d.normalized() * mag
	queue_redraw()


func _reset() -> void:
	active = false
	touch_id = -1
	value = Vector2.ZERO
	_knob = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := size.x * 0.5 - 8.0
	draw_circle(c, r, Color(0.06, 0.09, 0.15, 0.36))
	draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.55), 2.0, true)
	draw_circle(c + _knob, 30.0, Color(1, 1, 1, 0.88) if active else Color(1, 1, 1, 0.5))
