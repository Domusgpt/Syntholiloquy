class_name GyroRadar
extends Control

signal recenter_requested

var tilt_x: float = 0.0
var tilt_y: float = 0.0
var vibrato: float = 0.0
var gyro_enabled: bool = true
var sensor_live: bool = false
var accent_color: Color = Color(0.10, 0.92, 1.0)


func _ready() -> void:
	custom_minimum_size = Vector2(46.0, 46.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Tilt / Mod Radar (Tap to Recenter)"


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			recenter_requested.emit()
			accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			recenter_requested.emit()
			accept_event()


func update_telemetry(tx: float, ty: float, vib: float, enabled_flag: bool, col: Color, is_live: bool = false) -> void:
	var changed := (
		absf(tx - tilt_x) > 0.002
		or absf(ty - tilt_y) > 0.002
		or absf(vib - vibrato) > 0.002
		or enabled_flag != gyro_enabled
		or col != accent_color
		or is_live != sensor_live
	)
	if not changed:
		return
	tilt_x = tx
	tilt_y = ty
	vibrato = vib
	gyro_enabled = enabled_flag
	accent_color = col
	sensor_live = is_live
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.44
	var base_col := accent_color if gyro_enabled else Color(0.45, 0.48, 0.58)
	var tilt_mag := clampf(Vector2(tilt_x, tilt_y).length(), 0.0, 1.0)

	# Outer radar ring
	draw_circle(c, r, Color(0.05, 0.07, 0.14, 0.88))
	var ring_alpha := 0.85 if (gyro_enabled and (sensor_live or tilt_mag > 0.05)) else 0.52
	draw_arc(c, r, 0.0, TAU, 28, Color(base_col.r, base_col.g, base_col.b, ring_alpha), 2.0 if sensor_live else 1.6, true)
	draw_arc(c, r * 0.5, 0.0, TAU, 20, Color(base_col.r, base_col.g, base_col.b, 0.24), 1.0, true)

	# Crosshairs
	draw_line(Vector2(c.x - r, c.y), Vector2(c.x + r, c.y), Color(base_col.r, base_col.g, base_col.b, 0.24), 1.0)
	draw_line(Vector2(c.x, c.y - r), Vector2(c.x, c.y + r), Color(base_col.r, base_col.g, base_col.b, 0.24), 1.0)

	# Vibrato energy ring
	if vibrato > 0.04:
		var vib_r := r * (0.35 + vibrato * 0.62)
		draw_arc(c, vib_r, 0.0, TAU, 24, Color(1.0, 0.22, 0.82, 0.35 + vibrato * 0.55), 2.2, true)

	# Tilt dot & vector
	var dot := c + Vector2(clampf(tilt_x, -1.0, 1.0), -clampf(tilt_y, -1.0, 1.0)) * (r * 0.78)
	draw_line(c, dot, Color(base_col.r, base_col.g, base_col.b, 0.55 + tilt_mag * 0.35), 1.8)
	draw_circle(dot, 5.2 + tilt_mag * 2.0, Color(base_col.r, base_col.g, base_col.b, 0.35))
	draw_circle(dot, 2.9, Color(0.95, 0.99, 1.0, 0.96))

	# Small live hardware sensor status LED in top-right corner
	if sensor_live and gyro_enabled:
		draw_circle(Vector2(size.x - 5.0, 5.0), 3.0, Color(0.28, 1.0, 0.55, 0.95))
