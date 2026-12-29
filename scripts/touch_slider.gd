extends Control
# Hello City v1.0.0 — horizontal glass slider for the settings panel.
# Raw InputEventScreenTouch / InputEventScreenDrag in _input() (same real-device-safe path as the
# other touch controls) + desktop mouse (device 0). value is normalised 0..1; emits value_changed.

signal value_changed(value: float)

var value: float = 0.5
var min_value: float = 0.0
var max_value: float = 1.0
var step: float = 0.0
var accent: Color = Color(1.0, 0.80, 0.45)
var active: bool = false
var touch_id: int = -1
var _mouse_drag: bool = false
var drag_count: int = 0
const PAD_X := 16.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		active = false
		touch_id = -1
		_mouse_drag = false


func set_value_silent(v: float) -> void:
	value = clampf(v, 0.0, 1.0)
	queue_redraw()


func set_normalized(v: float, emit: bool = true) -> void:
	var nv: float = clampf(v, 0.0, 1.0)
	if not is_equal_approx(nv, value):
		value = nv
		if emit:
			value_changed.emit(value)
		queue_redraw()


func get_actual() -> float:
	return lerpf(min_value, max_value, value)


func _hit(p: Vector2) -> bool:
	return is_visible_in_tree() and get_global_rect().grow(14.0).has_point(p)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if touch_id == -1 and not _mouse_drag and _hit(st.position):
				touch_id = st.index
				active = true
				drag_count += 1
				_apply_pos(st.position.x)
				get_viewport().set_input_as_handled()
		elif touch_id != -1 and st.index == touch_id:
			touch_id = -1
			active = false
			queue_redraw()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if touch_id != -1 and sd.index == touch_id:
			_apply_pos(sd.position.x)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if touch_id == -1 and not _mouse_drag and _hit(mb.position):
					_mouse_drag = true
					active = true
					drag_count += 1
					_apply_pos(mb.position.x)
					get_viewport().set_input_as_handled()
			elif _mouse_drag:
				_mouse_drag = false
				active = false
				queue_redraw()
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _mouse_drag:
			_apply_pos((event as InputEventMouseMotion).position.x)
			get_viewport().set_input_as_handled()


func _apply_pos(px: float) -> void:
	var x0: float = get_global_rect().position.x + PAD_X
	var w: float = maxf(get_global_rect().size.x - PAD_X * 2.0, 10.0)
	var v: float = clampf((px - x0) / w, 0.0, 1.0)
	if step > 0.0:
		v = roundf(v / step) * step
	set_normalized(v, true)


func _draw() -> void:
	if size.x < 20.0 or size.y < 8.0:
		return
	var cy: float = size.y * 0.5
	var x0: float = PAD_X
	var x1: float = size.x - PAD_X
	# track
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.14)
	track.set_corner_radius_all(5)
	draw_style_box(track, Rect2(x0, cy - 5.0, x1 - x0, 10.0))
	# fill
	var kx: float = lerpf(x0, x1, value)
	if kx > x0 + 1.0:
		var fill := StyleBoxFlat.new()
		fill.bg_color = self.accent
		fill.set_corner_radius_all(5)
		draw_style_box(fill, Rect2(x0, cy - 5.0, kx - x0, 10.0))
	# knob
	draw_circle(Vector2(kx, cy), 15.0 if active else 13.0, Color(0.06, 0.09, 0.15, 0.85))
	draw_circle(Vector2(kx, cy), 11.0 if active else 9.0, Color(1, 1, 1, 0.98))
	draw_circle(Vector2(kx, cy), 4.0, self.accent)
