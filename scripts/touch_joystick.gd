extends Control
# Virtual joystick (dynamic centre). value: x right+, y up+ (forward).

var value: Vector2 = Vector2.ZERO
var active: bool = false
var touch_id: int = -1
var _knob: Vector2 = Vector2.ZERO
var _center: Vector2 = Vector2.ZERO
var _maxd: float = 80.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not active:
			active = true
			touch_id = st.index
			_center = st.position
			_maxd = maxf(size.x * 0.5 - 30.0, 30.0)
			_update(st.position)
		elif not st.pressed and st.index == touch_id:
			_reset()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if active and sd.index == touch_id:
			_update(sd.position)
	elif event is InputEventMouseButton:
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
		if active and touch_id == -1:
			_update((event as InputEventMouseMotion).position)


func _update(p: Vector2) -> void:
	var d := p - _center
	if d.length() > _maxd:
		d = d.normalized() * _maxd
	_knob = d
	value = Vector2(d.x / _maxd, -d.y / _maxd)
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
