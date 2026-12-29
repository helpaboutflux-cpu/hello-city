extends Control
# Hello City v0.7.0 — subtle radial speed lines at the screen edges while driving fast (>= 50 km/h).
# Cheap 2D _draw overlay (no post-processing / motion blur — mobile 60 fps friendly).
# Intensity 0..1 is driven by HUD.set_speed_fx(kmh); hidden at 0 (on foot / slow / phone / map open).
#
# v1.0.1 (real-device 5638 s55): the streaks used to start 30-52% of the half-diagonal from the screen
# centre, so at high fall speed they crossed the centre character as white rods. Every streak now lives
# ONLY in the outer border band: its inner endpoint is at 66-94% of the distance from the centre to the
# screen edge along its own direction (exact elliptical radius >= 0.66), and it runs out toward the edge.

const EDGE_INNER_MIN := 0.66

var intensity: float = 0.0
var _t: float = 0.0
var _seeds: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 70707
	for i in 34:
		_seeds.append({
			"ang": rng.randf() * TAU,
			"r": rng.randf_range(0.66, 0.84),
			"len": rng.randf_range(0.07, 0.16),
			"w": rng.randf_range(1.0, 2.4),
			"ph": rng.randf(),
		})


func set_intensity(v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	if absf(v - intensity) < 0.01:
		return
	intensity = v
	visible = intensity > 0.01
	queue_redraw()


func _process(delta: float) -> void:
	if intensity <= 0.01:
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	if intensity <= 0.01:
		return
	var s: Vector2 = size
	var c: Vector2 = s * 0.5
	var hw: float = s.x * 0.5
	var hh: float = s.y * 0.5
	for sd in _seeds:
		var a: float = float(sd["ang"])
		var dir := Vector2(cos(a), sin(a))
		var dx: float = absf(dir.x)
		var dy: float = absf(dir.y)
		# distance from the screen centre to the screen edge along this direction
		var edge: float = minf((hw / dx) if dx > 0.0001 else 1e9, (hh / dy) if dy > 0.0001 else 1e9)
		var ph: float = fposmod(_t * 2.6 + float(sd["ph"]), 1.0)
		# outer band only: inner endpoint at 66-88% of the way to the edge, streak runs outward to the edge
		var r0: float = (float(sd["r"]) + ph * 0.04) * edge
		var r1: float = minf(r0 + float(sd["len"]) * edge * (0.5 + 0.5 * intensity), edge * 1.03)
		var p0: Vector2 = c + dir * r0
		var p1: Vector2 = c + dir * r1
		var al: float = intensity * 0.22 * (1.0 - absf(ph - 0.55) * 1.6)
		draw_line(p0, p1, Color(1.0, 1.0, 1.0, clampf(al, 0.0, 0.24)), float(sd["w"]) * (0.6 + 0.7 * intensity), true)
