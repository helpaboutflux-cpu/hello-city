extends Control
# Hello City v1.0.0 — real rotatable steering wheel (replaces the joystick while driving).
#  · raw InputEventScreenTouch / InputEventScreenDrag in _input() (same real-device-safe path as
#    touch_joystick.gd / touch_button.gd — one tracked finger index, hit-tests get_global_rect(),
#    marks the event handled, ignores emulated mouse generated from touch).
#  · finger drags LEFT/RIGHT across the wheel -> visual rotation up to ±120° and
#    steer_value in [-1.0 .. +1.0]  (-1.0 = full LEFT, +1.0 = full RIGHT).
#  · on release the wheel springs back to 0° (damped) — steer_value returns to 0.0.
#  · multi-touch safe: the wheel owns exactly one finger index; other fingers can hold the
#    gas / brake pedals at the same time (multi-touch driving).
#  · desktop mouse (device 0) still drives it for editor testing.

signal steer_changed(value: float)

const MAX_ANGLE_DEG := 120.0
const DRAG_TRAVEL_RATIO := 0.42     # fraction of the wheel width for full lock (±1.0)
const RETURN_SPEED := 6.5           # steer units per second when released (spring damping)
const VISUAL_LERP := 16.0

var steer_value: float = 0.0        # -1.0 LEFT .. +1.0 RIGHT
var wheel_angle_deg: float = 0.0    # visual rotation, target = steer_value * 120
var active: bool = false
var touch_id: int = -1
var _mouse_drag: bool = false
var _start_x: float = 0.0
var _start_steer: float = 0.0
var icon_tex: Texture2D
var accent: Color = Color(1.0, 0.80, 0.45)
var font: Font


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
	active = false
	touch_id = -1
	_mouse_drag = false
	steer_value = 0.0
	wheel_angle_deg = 0.0
	queue_redraw()


func _hit(p: Vector2) -> bool:
	return is_visible_in_tree() and get_global_rect().grow(8.0).has_point(p)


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
			_end()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if active and not _mouse_drag and sd.index == touch_id:
			_update(sd.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not active and _hit(mb.position):
					_mouse_drag = true
					_begin(-1, mb.position)
					get_viewport().set_input_as_handled()
			elif _mouse_drag:
				_end()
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
	_start_x = pos.x
	_start_steer = steer_value
	queue_redraw()


func _update(pos: Vector2) -> void:
	var travel: float = maxf(size.x * DRAG_TRAVEL_RATIO, 40.0)
	var delta: float = (pos.x - _start_x) / travel
	var v: float = clampf(_start_steer + delta, -1.0, 1.0)
	if absf(v) < 0.06:
		v = 0.0
	if not is_equal_approx(v, steer_value):
		steer_value = v
		steer_changed.emit(steer_value)
	queue_redraw()


func _end() -> void:
	active = false
	touch_id = -1
	_mouse_drag = false
	queue_redraw()


func _process(delta: float) -> void:
	# released: spring-damped return to centre
	if not active and steer_value != 0.0:
		steer_value = move_toward(steer_value, 0.0, RETURN_SPEED * delta)
		if absf(steer_value) < 0.004:
			steer_value = 0.0
	var target_deg: float = steer_value * MAX_ANGLE_DEG
	var new_deg: float = lerpf(wheel_angle_deg, target_deg, clampf(delta * VISUAL_LERP, 0.0, 1.0))
	if absf(new_deg - target_deg) < 0.05:
		new_deg = target_deg
	if absf(new_deg - wheel_angle_deg) > 0.01:
		wheel_angle_deg = new_deg
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r: float = minf(size.x, size.y) * 0.5 - 2.0
	# dark glass base disc
	draw_circle(c, r, Color(0.04, 0.07, 0.13, 0.50))
	draw_arc(c, r - 1.5, 0.0, TAU, 56, accent if active else Color(1, 1, 1, 0.24), 2.5 if active else 1.8, true)
	if active:
		draw_arc(c, r - 7.0, 0.0, TAU, 56, Color(accent.r, accent.g, accent.b, 0.35), 2.0, true)
	# rotating steering wheel glyph
	var ang: float = deg_to_rad(wheel_angle_deg)
	draw_set_transform(c, ang, Vector2.ONE)
	if icon_tex != null:
		var s: float = r * 1.70
		draw_texture_rect(icon_tex, Rect2(-s * 0.5, -s * 0.5, s, s), false, Color(1, 1, 1, 0.97))
	else:
		# procedural fallback (only if the PNG failed to load)
		draw_arc(Vector2.ZERO, r * 0.72, 0.0, TAU, 40, Color(1, 1, 1, 0.95), 7.0, true)
		draw_line(Vector2(-r * 0.70, 0), Vector2(r * 0.70, 0), Color(1, 1, 1, 0.95), 7.0, true)
		draw_line(Vector2(0, 0), Vector2(0, r * 0.70), Color(1, 1, 1, 0.95), 7.0, true)
		draw_circle(Vector2.ZERO, r * 0.22, Color(1, 1, 1, 0.95))
		draw_circle(Vector2.ZERO, r * 0.11, Color(0.05, 0.08, 0.14, 0.95))
	# top-centre marker dot rotates with the rim so the angle is easy to read
	draw_circle(Vector2(0.0, -r * 0.86), 4.5, accent)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# short "turn" arrows left / right at mid height (subtle hint)
	var ah: float = r * 0.22
	_draw_hint_arrow(Vector2(c.x - r - 2.0, c.y), -1.0, ah, Color(1, 1, 1, 0.42))
	_draw_hint_arrow(Vector2(c.x + r + 2.0, c.y), 1.0, ah, Color(1, 1, 1, 0.42))


func _draw_hint_arrow(tip: Vector2, dir: float, h: float, col: Color) -> void:
	var back: Vector2 = tip - Vector2(dir * h * 0.55, 0.0)
	draw_line(back, tip, col, 2.2, true)
	draw_line(tip, tip + Vector2(-dir * h * 0.45, -h * 0.42), col, 2.2, true)
	draw_line(tip, tip + Vector2(-dir * h * 0.45, h * 0.42), col, 2.2, true)
