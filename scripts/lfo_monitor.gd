class_name LfoMonitor
extends Control

var waveform: int = 0
var phase: float = 0.0
var value: float = 0.0
var active: bool = true
var depth_activity: float = 0.0
var accent_color: Color = Color(0.10, 0.92, 1.0)

var _pts := PackedVector2Array()
const SAMPLES := 28


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pts.resize(SAMPLES)


func update_monitor(wf: int, ph: float, val: float, is_active: bool, activity: float, col: Color) -> void:
	waveform = wf
	phase = ph
	value = val
	active = is_active
	depth_activity = clampf(activity, 0.0, 1.0)
	accent_color = col
	queue_redraw()


func _eval_wave(t: float) -> float:
	match waveform:
		0:  # SINE
			return sin(t * TAU)
		1:  # TRIANGLE
			return 1.0 - 4.0 * absf(t - 0.5)
		2:  # SAW
			return 2.0 * t - 1.0
		3:  # SQUARE
			return 1.0 if t < 0.5 else -1.0
		_:  # SAMPLE & HOLD (stepped visual preview)
			var step_i := int(floor(t * 6.0))
			const SH_STEPS := [0.65, -0.45, 0.92, -0.82, 0.28, -0.18]
			return SH_STEPS[step_i % SH_STEPS.size()]


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 12.0 or h < 12.0:
		return

	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.03, 0.04, 0.09, 0.92), true)
	var border_a := 0.55 if (active and depth_activity > 0.01) else 0.24
	draw_rect(rect.grow(-0.5), Color(accent_color.r, accent_color.g, accent_color.b, border_a), false, 1.0)

	var pad_x := 4.0
	var pad_y := 5.0
	var inner_w := w - pad_x * 2.0
	var mid_y := h * 0.5
	var amp_y := (h * 0.5 - pad_y) * (0.45 + 0.55 * clampf(depth_activity, 0.2, 1.0))

	# Center zero axis
	draw_line(Vector2(pad_x, mid_y), Vector2(w - pad_x, mid_y), Color(0.35, 0.45, 0.65, 0.25), 1.0)

	# Waveform preview curve
	for i in range(SAMPLES):
		var t := float(i) / float(SAMPLES - 1)
		var y_v := _eval_wave(t)
		_pts[i] = Vector2(pad_x + t * inner_w, mid_y - y_v * amp_y)

	var dim := 1.0 if active else 0.30
	var glow_a := (0.14 + depth_activity * 0.26) * dim
	var line_a := (0.42 + depth_activity * 0.52) * dim
	draw_polyline(_pts, Color(accent_color.r, accent_color.g, accent_color.b, glow_a), 4.5, true)
	draw_polyline(_pts, Color(lerpf(accent_color.r, 1.0, 0.25), lerpf(accent_color.g, 1.0, 0.25), lerpf(accent_color.b, 1.0, 0.25), line_a), 1.5, true)

	# Animated phase playhead dot
	if active:
		var px := pad_x + clampf(phase, 0.0, 1.0) * inner_w
		var py := mid_y - clampf(value, -1.0, 1.0) * amp_y
		var dot_pos := Vector2(px, py)
		draw_circle(dot_pos, 5.0, Color(accent_color.r, accent_color.g, accent_color.b, 0.28 + depth_activity * 0.28))
		draw_circle(dot_pos, 2.3, Color(1.0, 1.0, 1.0, 0.85 + depth_activity * 0.15))
