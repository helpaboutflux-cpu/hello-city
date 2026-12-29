extends Control
# Hello City v1.0.0 — gas / brake-reverse pedal for touch driving.
#  · raw InputEventScreenTouch in _input() (multi-touch safe: each pedal owns its own finger
#    index, so the steering wheel and one or both pedals can be held at the same time).
#  · pressed visual feedback: the pedal sinks inward (offset + slight shrink), highlight fill
#    in its accent colour and the icon flips dark.
#  · gas  -> drive_throttle +1.0
#  · brake -> drive_throttle -1.0 (vehicle.gd brakes first while rolling forward, then reverses)

signal pressed_changed(is_down: bool)

var kind: String = "gas"            # "gas" | "brake"
var is_down: bool = false
var press_value: float = 0.0        # animated 0..1 press depth
var touch_id: int = -1
var _mouse_down: bool = false
var icon_tex: Texture2D
var font: Font
var accent: Color = Color(0.40, 0.86, 0.62)
var caption: String = ""
var press_count: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(true)
	set_process(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		reset_state()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		reset_state()


func reset_state() -> void:
	touch_id = -1
	_mouse_down = false
	if is_down:
		is_down = false
		pressed_changed.emit(false)
	press_value = 0.0
	queue_redraw()


func _hit(p: Vector2) -> bool:
	return is_visible_in_tree() and get_global_rect().grow(6.0).has_point(p)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if not is_down and not _mouse_down and touch_id == -1 and _hit(st.position):
				touch_id = st.index
				_set_down(true)
				get_viewport().set_input_as_handled()
		elif touch_id != -1 and st.index == touch_id:
			touch_id = -1
			_set_down(false)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return   # touch already handled through InputEventScreenTouch — never double-fire
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not is_down and not _mouse_down and touch_id == -1 and _hit(mb.position):
					_mouse_down = true
					_set_down(true)
					get_viewport().set_input_as_handled()
			elif _mouse_down:
				_mouse_down = false
				_set_down(false)
				get_viewport().set_input_as_handled()


func _set_down(d: bool) -> void:
	if d == is_down:
		return
	is_down = d
	if d:
		press_count += 1
	pressed_changed.emit(is_down)
	queue_redraw()


func _process(delta: float) -> void:
	var target: float = 1.0 if is_down else 0.0
	if not is_equal_approx(press_value, target):
		press_value = move_toward(press_value, target, delta * 12.0)
		queue_redraw()


func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	var p: float = press_value
	# sink: the pedal body moves down/right a little and shrinks when pressed
	var inset: float = 3.0 * p
	var r := Rect2(inset + 2.0, inset * 1.5 + 2.0, size.x - inset * 2.0 - 4.0, size.y - inset * 2.0 - 4.0)
	var rad: int = int(minf(r.size.x, r.size.y) * 0.24)
	var bg: Color = Color(0.04, 0.07, 0.13, 0.58)
	var border: Color = Color(1, 1, 1, 0.28)
	if is_down:
		bg = Color(accent.r, accent.g, accent.b, 0.86)
		border = Color(1.0, 1.0, 1.0, 0.85)
	elif p > 0.01:
		bg = bg.lerp(Color(accent.r, accent.g, accent.b, 0.80), p)
		border = border.lerp(Color(1.0, 1.0, 1.0, 0.75), p)
	# depth shadow under the pedal (suggests a raised pedal that presses down)
	if p < 0.95:
		var sh := StyleBoxFlat.new()
		sh.bg_color = Color(0.0, 0.0, 0.0, 0.34 * (1.0 - p))
		sh.set_corner_radius_all(rad)
		draw_style_box(sh, Rect2(r.position + Vector2(0.0, 5.0 + 3.0 * p * 0.0), r.size))
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(rad)
	draw_style_box(sb, r)
	# icon
	var cap_h: float = 24.0 if caption != "" else 6.0
	var area := Rect2(r.position.x + 10.0, r.position.y + 10.0, r.size.x - 20.0, r.size.y - 20.0 - cap_h)
	var icon_col: Color = Color(0.06, 0.08, 0.12, 0.95) if is_down or p > 0.5 else Color(1, 1, 1, 0.96)
	if icon_tex != null:
		var s: float = minf(area.size.x, area.size.y) * 0.86
		var ic_pos := area.position + (area.size - Vector2(s, s)) * 0.5
		draw_texture_rect(icon_tex, Rect2(ic_pos, Vector2(s, s)), false, icon_col)
	# caption
	if caption != "" and font != null:
		var fs: int = 14
		var ts: Vector2 = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		var col: Color = Color(0.06, 0.08, 0.12, 0.95) if is_down or p > 0.5 else Color(1, 1, 1, 0.88)
		draw_string(font, Vector2(r.position.x + (r.size.x - ts.x) * 0.5, r.end.y - 9.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
