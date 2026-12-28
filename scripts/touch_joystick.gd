extends Control
# Virtual joystick (dynamic centre). value: x right+, y up+ (forward).
# v0.3.1 real-device fixes:
#  - receives raw InputEventScreenTouch / InputEventScreenDrag in _input() instead of _gui_input()
#    (on Android the Control GUI pass can be skipped or swallowed by the emulated mouse event,
#    which dropped the finger entirely). Hit-test = get_global_rect().has_point(), one tracked
#    finger index (multi-touch safe), and the event is marked handled so it never leaks into the
#    HUD camera look-drag handler.
#  - screen Y grows downward while the game wants up = +1 (forward): value = (d.x, -d.y).
#  - desktop real mouse (device != DEVICE_ID_EMULATION) still works for editor testing.
#  - deadzone (thumb tremor -> exact Vector2.ZERO), clean reset on focus loss / pause.

const DEADZONE := 0.12

var value: Vector2 = Vector2.ZERO
var active: bool = false
var touch_id: int = -1          # finger index currently steering (-1 = none)
var _mouse_drag: bool = false   # desktop mouse pointer is steering
var _knob: Vector2 = Vector2.ZERO
var _center: Vector2 = Vector2.ZERO
var _maxd: float = 80.0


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
	_reset()


func _hit(p: Vector2) -> bool:
	return is_visible_in_tree() and get_global_rect().has_point(p)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if not active and _hit(st.position):
				_begin(st.index, st.position)
				get_viewport().set_input_as_handled()
		elif active and st.index == touch_id:
			_reset()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if active and not _mouse_drag and sd.index == touch_id:
			_update(sd.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return   # touch is handled via InputEventScreenTouch above — never double-fire
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not active and _hit(mb.position):
					_mouse_drag = true
					_begin(-1, mb.position)
					get_viewport().set_input_as_handled()
			elif _mouse_drag:
				_reset()
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if active and _mouse_drag:
			_update((event as InputEventMouseMotion).position)
			get_viewport().set_input_as_handled()


func _begin(index: int, pos: Vector2) -> void:
	active = true
	touch_id = index
	_center = pos
	_maxd = maxf(size.x * 0.5 - 30.0, 30.0)
	_update(pos)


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
		# screen Y grows downward; the game wants up = +1 (forward), down = -1 (back)
		value = Vector2(d.x, -d.y).normalized() * mag
	queue_redraw()


func _reset() -> void:
	active = false
	touch_id = -1
	_mouse_drag = false
	value = Vector2.ZERO
	_knob = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := size.x * 0.5 - 8.0
	draw_circle(c, r, Color(0.06, 0.09, 0.15, 0.36))
	draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.55), 2.0, true)
	draw_circle(c + _knob, 30.0, Color(1, 1, 1, 0.88) if active else Color(1, 1, 1, 0.5))
