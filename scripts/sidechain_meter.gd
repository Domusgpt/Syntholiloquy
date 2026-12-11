class_name SidechainMeter
extends Control

var gr_level: float = 0.0        # 0.0 (idle) .. 1.0 (max gain reduction)
var enabled: bool = true
var accent_color: Color = Color(1.0, 0.30, 0.56)

var _display_gr: float = 0.0
var _peak_gr: float = 0.0
var _peak_hold_timer: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(26.0, 68.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_text = "Real-Time Sidechain Gain Reduction Meter"


func update_meter(gr_norm: float, is_enabled: bool, col: Color, delta: float) -> void:
	var dt := minf(delta, 0.05)
	var target := clampf(gr_norm, 0.0, 1.0) if is_enabled else 0.0
	var prev_disp := _display_gr
	var prev_peak := _peak_gr
	var state_changed := (is_enabled != enabled) or (col != accent_color)

	enabled = is_enabled
	accent_color = col
	gr_level = target

	# Snappy attack for visual pump response, smooth decay for legible falloff
	if target > _display_gr:
		_display_gr = lerpf(_display_gr, target, minf(dt * 42.0, 1.0))
	else:
		_display_gr = lerpf(_display_gr, target, minf(dt * 14.0, 1.0))
	if _display_gr < 0.003:
		_display_gr = 0.0

	if _display_gr >= _peak_gr:
		_peak_gr = _display_gr
		_peak_hold_timer = 0.16
	elif _peak_hold_timer > 0.0:
		_peak_hold_timer = maxf(0.0, _peak_hold_timer - dt)
	else:
		_peak_gr = maxf(_display_gr, _peak_gr - dt * 1.65)
	if _peak_gr < 0.004:
		_peak_gr = 0.0

	if is_visible_in_tree() and (state_changed or absf(_display_gr - prev_disp) > 0.002 or absf(_peak_gr - prev_peak) > 0.002):
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 2.0 or h <= 2.0:
		return

	var pump_col := Color(1.0, 0.30, 0.56)
	var bg_rect := Rect2(Vector2.ZERO, size)
	draw_rect(bg_rect, Color(0.04, 0.05, 0.12, 0.94), true)

	var border_alpha := (0.42 + _display_gr * 0.52) if enabled else 0.20
	var border_col := Color(pump_col.r, pump_col.g, pump_col.b, border_alpha) if enabled else Color(0.40, 0.48, 0.62, border_alpha)
	draw_rect(bg_rect, border_col, false, 1.2)

	# Subtle reactive glow wash inside housing during ducking pulse
	if enabled and _display_gr > 0.01:
		draw_rect(bg_rect.grow(-1.5), Color(pump_col.r, pump_col.g, pump_col.b, _display_gr * 0.18), true)

	# Top-down segmented LED gain-reduction bar (10 segments)
	var pad_x := 4.0
	var top_y := 4.0
	var meter_h := maxf(h - 17.0, 16.0)
	var meter_w := maxf(w - pad_x * 2.0, 6.0)
	var seg_count := 10
	var seg_gap := 1.5
	var seg_h := (meter_h - seg_gap * float(seg_count - 1)) / float(seg_count)

	for i in range(seg_count):
		var frac := float(i + 1) / float(seg_count)
		var seg_y := top_y + float(i) * (seg_h + seg_gap)
		var seg_rect := Rect2(pad_x, seg_y, meter_w, seg_h)
		var seg_thresh := float(i) / float(seg_count)
		var lit := enabled and (_display_gr > seg_thresh + 0.015)

		if lit:
			var seg_intensity := clampf((_display_gr - seg_thresh) * float(seg_count), 0.25, 1.0)
			# Gradient: cyan/magenta at top -> hot coral/amber at deep ducking
			var c_top := Color(accent_color.r, accent_color.g, accent_color.b, 1.0)
			var c_mid := Color(1.0, 0.28, 0.62, 1.0)
			var c_deep := Color(1.0, 0.58, 0.14, 1.0)
			var seg_col := c_top.lerp(c_mid, clampf(frac * 1.4, 0.0, 1.0))
			if frac > 0.65:
				seg_col = c_mid.lerp(c_deep, (frac - 0.65) / 0.35)
			seg_col.a = 0.45 + seg_intensity * 0.55
			draw_rect(seg_rect, seg_col, true)
		else:
			var dim_col := Color(0.14, 0.17, 0.28, 0.72) if enabled else Color(0.10, 0.12, 0.20, 0.48)
			draw_rect(seg_rect, dim_col, true)

	# Peak-hold horizontal tick
	if enabled and _peak_gr > 0.03:
		var peak_y := top_y + clampf(_peak_gr, 0.0, 1.0) * meter_h
		peak_y = clampf(peak_y, top_y, top_y + meter_h - 1.5)
		draw_rect(Rect2(pad_x - 1.0, peak_y, meter_w + 2.0, 1.8), Color(1.0, 0.92, 0.96, 0.92), true)

	# Bottom "GR" label
	var font := ThemeDB.fallback_font
	if font != null:
		var lbl_col := Color(1.0, 0.52, 0.74, 0.92) if (enabled and _display_gr > 0.05) else (Color(0.72, 0.84, 0.96, 0.72) if enabled else Color(0.45, 0.52, 0.65, 0.52))
		draw_string(font, Vector2(0.0, h - 3.0), "GR", HORIZONTAL_ALIGNMENT_CENTER, w, 9, lbl_col)
