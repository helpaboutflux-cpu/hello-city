extends Control
# Hello City v0.6.0 — third-person aiming reticle at the screen centre.
# Thin dark outline + bright white centre dot + 4 short ticks (tighter / brighter while aiming: btn_aim_held),
# plus a 0.14 s hit-marker ✕ flash (red when a citizen is hit). Hidden in vehicles / helicopter / title / pause /
# phone / large map (hud._apply_crosshair_visibility).

var aiming: bool = false
var hit_t: float = 0.0
var hit_citizen: bool = false
const HIT_SEC := 0.14


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func show_hit(is_citizen: bool = false) -> void:
	hit_t = HIT_SEC
	hit_citizen = is_citizen
	queue_redraw()


func _process(delta: float) -> void:
	if hit_t > 0.0:
		hit_t = maxf(0.0, hit_t - delta)
		queue_redraw()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var gap: float = 4.5 if aiming else 8.0
	var length: float = 10.0 if aiming else 6.5
	var col: Color = Color(1, 1, 1, 0.98) if aiming else Color(1, 1, 1, 0.82)
	var out: Color = Color(0.02, 0.03, 0.05, 0.72)
	var dirs := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
	for d in dirs:
		var dv: Vector2 = d
		draw_line(c + dv * (gap - 1.4), c + dv * (gap + length + 1.4), out, 4.4, false)
		draw_line(c + dv * gap, c + dv * (gap + length), col, 2.0, false)
	draw_circle(c, 2.9 if aiming else 2.5, out)
	draw_circle(c, 1.9 if aiming else 1.6, col)
	if hit_t > 0.0:
		var a: float = clampf(hit_t / HIT_SEC, 0.0, 1.0)
		var hc: Color = Color(1.0, 0.32, 0.26, a) if hit_citizen else Color(1.0, 1.0, 1.0, a)
		for d in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var dv2: Vector2 = (d as Vector2).normalized()
			draw_line(c + dv2 * 6.0, c + dv2 * (13.5 + 2.0 * (1.0 - a)), Color(0.02, 0.03, 0.05, a * 0.75), 4.6, false)
			draw_line(c + dv2 * 6.5, c + dv2 * 13.0, hc, 2.6, false)
