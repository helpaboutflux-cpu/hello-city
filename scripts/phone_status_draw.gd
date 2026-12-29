extends Control
# Hello City v1.0.0 — smartphone chrome drawn by _draw:
#   mode "notch" : dynamic island pill (black, rounded) with a front camera lens dot
#   mode "icons" : 4 signal bars + battery outline/fill/nub

var mode: String = "notch"
var battery: float = 0.82
var signal_level: int = 3   # 0..4


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if mode == "notch":
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.008, 0.012, 0.02, 0.99)
		sb.border_color = Color(1, 1, 1, 0.06)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(int(size.y * 0.5))
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		var lens := Vector2(size.x - size.y * 0.52, size.y * 0.5)
		draw_circle(lens, size.y * 0.17, Color(0.07, 0.10, 0.16, 1.0))
		draw_circle(lens, size.y * 0.07, Color(0.16, 0.24, 0.38, 1.0))
		return
	# status icons: signal bars (left 24px) + battery (right 22px)
	var h: float = size.y
	for i in 4:
		var bh: float = h * (0.30 + 0.19 * float(i))
		var col := Color(1, 1, 1, 0.94) if i < signal_level else Color(1, 1, 1, 0.26)
		var sb2 := StyleBoxFlat.new()
		sb2.bg_color = col
		sb2.set_corner_radius_all(1)
		draw_style_box(sb2, Rect2(float(i) * 6.0, h - bh, 4.0, bh))
	# battery body
	var bx: float = size.x - 24.0
	var by: float = h * 0.14
	var bw: float = 22.0
	var bh2: float = h * 0.72
	var body := StyleBoxFlat.new()
	body.bg_color = Color(0, 0, 0, 0)
	body.border_color = Color(1, 1, 1, 0.72)
	body.set_border_width_all(1)
	body.set_corner_radius_all(3)
	draw_style_box(body, Rect2(bx, by, bw, bh2))
	# battery fill
	var fw: float = maxf((bw - 4.0) * clampf(battery, 0.0, 1.0), 1.0)
	var fill := StyleBoxFlat.new()
	var fcol := Color(1, 1, 1, 0.95) if battery > 0.2 else Color(0.96, 0.42, 0.36, 0.95)
	fill.bg_color = fcol
	fill.set_corner_radius_all(1)
	draw_style_box(fill, Rect2(bx + 2.0, by + 2.0, fw, bh2 - 4.0))
	# battery nub
	var nub := StyleBoxFlat.new()
	nub.bg_color = Color(1, 1, 1, 0.72)
	nub.set_corner_radius_all(1)
	draw_style_box(nub, Rect2(bx + bw + 1.0, by + bh2 * 0.28, 2.0, bh2 * 0.44))
