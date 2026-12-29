extends Control
# Hello City v1.0.0 — modern driving speedometer (bottom-centre while driving):
# dark glass card + semicircular progress arc + digital km/h + gear chip (P / D / R).
# Sits in the middle bottom gap between the steering wheel (left) and the pedals (right).

const MAX_KMH := 100.0
const ACCENT := Color(1.0, 0.80, 0.45)
const ARC_BG := Color(1.0, 1.0, 1.0, 0.16)
const GREEN := Color(0.40, 0.86, 0.62)
const RED := Color(0.96, 0.42, 0.36)

var kmh: float = 0.0
var gear: String = "P"      # P | D | R
var font_bold: Font
var font_med: Font
var _shown_kmh: int = -1
var _shown_gear: String = ""


func set_values(new_kmh: float, new_gear: String) -> void:
	var k: int = int(round(absf(new_kmh)))
	if k != _shown_kmh or new_gear != _shown_gear:
		_shown_kmh = k
		_shown_gear = new_gear
		kmh = float(k)
		gear = new_gear
		queue_redraw()


func _draw() -> void:
	if size.x < 40.0 or size.y < 40.0:
		return
	var r := Rect2(Vector2.ZERO, size)
	# glass card
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.06, 0.11, 0.66)
	sb.border_color = Color(1, 1, 1, 0.18)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(int(size.y * 0.32))
	draw_style_box(sb, r)
	# semicircular arc (200° .. 340°, sweeping over the top of the card)
	var c := Vector2(size.x * 0.5, size.y - 30.0)
	var rad: float = size.x * 0.30
	var a0: float = deg_to_rad(200.0)
	var a1: float = deg_to_rad(340.0)
	draw_arc(c, rad, a0, a1, 40, ARC_BG, 9.0, true)
	var ratio: float = clampf(kmh / MAX_KMH, 0.0, 1.0)
	if ratio > 0.004:
		draw_arc(c, rad, a0, a0 + (a1 - a0) * ratio, 40, ACCENT, 9.0, true)
	# tick dots at start / end
	draw_circle(c + Vector2(cos(a0), sin(a0)) * rad, 2.2, Color(1, 1, 1, 0.40))
	draw_circle(c + Vector2(cos(a1), sin(a1)) * rad, 2.2, Color(1, 1, 1, 0.40))
	# digital speed
	if font_bold != null:
		var txt: String = "%d" % int(kmh)
		var fs: int = int(clampf(size.x * 0.20, 26.0, 40.0))
		var ts: Vector2 = font_bold.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(font_bold, Vector2((size.x - ts.x) * 0.5, size.y * 0.72), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.98))
		if font_med != null:
			var unit := "km/h"
			var ufs: int = 12
			var us: Vector2 = font_med.get_string_size(unit, HORIZONTAL_ALIGNMENT_CENTER, -1, ufs)
			draw_string(font_med, Vector2((size.x - us.x) * 0.5, size.y - 12.0), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, ufs, Color(1, 1, 1, 0.62))
	# gear chip (left side)
	var chip := Rect2(12.0, 12.0, 34.0, 30.0)
	var csb := StyleBoxFlat.new()
	var gcol: Color = Color(0.7, 0.74, 0.80)
	if gear == "D":
		gcol = GREEN
	elif gear == "R":
		gcol = RED
	csb.bg_color = Color(gcol.r, gcol.g, gcol.b, 0.20)
	csb.border_color = Color(gcol.r, gcol.g, gcol.b, 0.85)
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(9)
	draw_style_box(csb, chip)
	if font_bold != null:
		var gfs: int = 17
		var gs: Vector2 = font_bold.get_string_size(gear, HORIZONTAL_ALIGNMENT_CENTER, -1, gfs)
		draw_string(font_bold, Vector2(chip.position.x + (chip.size.x - gs.x) * 0.5, chip.position.y + 21.0), gear, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs, gcol)
	# signal dots on the right (gas green / brake red activity)
	var dx: float = size.x - 20.0
	for i in 3:
		var active_col: Color = ACCENT if (i == 0 and gear == "R") else Color(1, 1, 1, 0.18)
		draw_circle(Vector2(dx - i * 9.0, 20.0), 2.4, active_col)
