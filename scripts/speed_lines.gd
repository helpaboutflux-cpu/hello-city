extends Control
# Hello City v0.7.0 — subtle radial speed lines at the screen edges while driving fast (>= 50 km/h).
# Cheap 2D _draw overlay (no post-processing / motion blur — gl_compatibility 60 fps friendly).
# Intensity 0..1 is driven by HUD.set_speed_fx(kmh); hidden at 0 (on foot / slow / phone / map open).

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
			"r": rng.randf_range(0.30, 0.52),
			"len": rng.randf_range(0.10, 0.26),
			"w": rng.randf_range(1.0, 2.6),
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
	var diag: float = s.length() * 0.5
	for sd in _seeds:
		var a: float = float(sd["ang"])
		var ph: float = fposmod(_t * 2.6 + float(sd["ph"]), 1.0)
		var r0: float = (float(sd["r"]) + ph * 0.22) * diag
		var r1: float = r0 + float(sd["len"]) * diag * (0.5 + 0.5 * intensity)
		var dir := Vector2(cos(a), sin(a))
		var p0: Vector2 = c + dir * r0
		var p1: Vector2 = c + dir * r1
		var al: float = intensity * 0.26 * (1.0 - absf(ph - 0.55) * 1.6)
		draw_line(p0, p1, Color(1.0, 1.0, 1.0, clampf(al, 0.0, 0.3)), float(sd["w"]) * (0.6 + 0.7 * intensity), true)
