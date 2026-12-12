class_name MasterCompMeter
extends Control

var gr_norm: float = 0.0          # 0.0 (idle) .. 1.0 (18+ dB gain reduction)
var gr_db: float = 0.0            # 0.0 down to -24.0 dB
var input_norm: float = 0.0       # 0.0 .. 1.0 pre-comp bus level
var threshold_db: float = -12.0   # -36.0 .. 0.0 dB
var ratio: float = 3.0            # 1.5 .. 12.0
var makeup_db: float = 2.0        # 0.0 .. 18.0 dB
var comp_enabled: bool = true

var _disp_gr: float = 0.0
var _peak_gr: float = 0.0
var _peak_gr_hold: float = 0.0
var _disp_in: float = 0.0
var _font_bold: Font
var _font_mono: Font


func _ready() -> void:
	custom_minimum_size = Vector2(210.0, 34.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_text = "Real-Time Master Bus Compressor Gain Reduction (GR) & Threshold Meter"


func set_fonts(bold_f: Font, mono_f: Font) -> void:
	_font_bold = bold_f
	_font_mono = mono_f
	queue_redraw()


func update_meter(
	new_gr_norm: float,
	new_gr_db: float,
	new_input_norm: float,
	new_thresh_db: float,
	new_ratio: float,
	new_makeup_db: float,
	is_comp_on: bool,
	delta: float
) -> void:
	var dt := minf(delta, 0.05)
	var tgt_gr := clampf(new_gr_norm, 0.0, 1.0) if is_comp_on else 0.0
	var tgt_in := clampf(new_input_norm, 0.0, 1.0)

	var prev_disp_gr := _disp_gr
	var prev_peak_gr := _peak_gr
	var prev_disp_in := _disp_in
	var state_changed := (
		(is_comp_on != comp_enabled)
		or (absf(new_thresh_db - threshold_db) > 0.05)
		or (absf(new_ratio - ratio) > 0.05)
		or (absf(new_makeup_db - makeup_db) > 0.05)
	)

	gr_norm = tgt_gr
	gr_db = new_gr_db if is_comp_on else 0.0
	input_norm = tgt_in
	threshold_db = new_thresh_db
	ratio = new_ratio
	makeup_db = new_makeup_db
	comp_enabled = is_comp_on

	if tgt_gr > _disp_gr:
		_disp_gr = lerpf(_disp_gr, tgt_gr, minf(dt * 42.0, 1.0))
	else:
		_disp_gr = lerpf(_disp_gr, tgt_gr, minf(dt * 11.0, 1.0))
	if _disp_gr < 0.003:
		_disp_gr = 0.0

	if _disp_gr >= _peak_gr:
		_peak_gr = _disp_gr
		_peak_gr_hold = 0.24
	elif _peak_gr_hold > 0.0:
		_peak_gr_hold = maxf(0.0, _peak_gr_hold - dt)
	else:
		_peak_gr = maxf(_disp_gr, _peak_gr - dt * 1.35)
	if _peak_gr < 0.004:
		_peak_gr = 0.0

	if tgt_in > _disp_in:
		_disp_in = lerpf(_disp_in, tgt_in, minf(dt * 36.0, 1.0))
	else:
		_disp_in = lerpf(_disp_in, tgt_in, minf(dt * 9.0, 1.0))
	if _disp_in < 0.002:
		_disp_in = 0.0

	if is_visible_in_tree() and (
		state_changed
		or absf(_disp_gr - prev_disp_gr) > 0.002
		or absf(_peak_gr - prev_peak_gr) > 0.002
		or absf(_disp_in - prev_disp_in) > 0.003
	):
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 8.0 or h <= 8.0:
		return

	var mono_f := _font_mono if _font_mono != null else ThemeDB.fallback_font
	var bold_f := _font_bold if _font_bold != null else ThemeDB.fallback_font

	var bg_rect := Rect2(Vector2.ZERO, size)
	draw_rect(bg_rect, Color(0.032, 0.044, 0.098, 0.96), true)

	# Reactive housing border
	var border_col := Color(0.14, 0.88, 1.0, 0.46)
	if not comp_enabled:
		border_col = Color(0.42, 0.50, 0.64, 0.34)
	elif _disp_gr > 0.03:
		border_col = Color(0.18, 0.92, 1.0).lerp(Color(0.95, 0.28, 0.88), clampf(_disp_gr * 1.35, 0.0, 1.0))
		border_col.a = 0.52 + _disp_gr * 0.44
	draw_rect(bg_rect, border_col, false, 1.2)

	# Subtle reactive wash when gluing the mix
	if comp_enabled and _disp_gr > 0.02:
		draw_rect(bg_rect.grow(-1.5), Color(0.18, 0.84, 1.0, _disp_gr * 0.12), true)

	# --- TOP ROW: GR Label + 14-segment LED Gain Reduction bar + GR dB readout ---
	var row1_y := 5.0
	var bar_h := 9.0
	var label_x := 7.0
	var bar_x := 27.0
	var readout_w := 44.0
	var bar_w := maxf(w - bar_x - readout_w - 6.0, 36.0)

	if bold_f != null:
		var gr_lbl_col := Color(0.24, 0.96, 1.0, 0.96) if (comp_enabled and _disp_gr > 0.02) else (Color(0.76, 0.86, 0.96, 0.78) if comp_enabled else Color(0.45, 0.52, 0.64, 0.55))
		draw_string(bold_f, Vector2(label_x, row1_y + 8.0), "GR", HORIZONTAL_ALIGNMENT_LEFT, 22.0, 9, gr_lbl_col)

	var seg_count := 14
	var seg_gap := 1.5
	var seg_w := (bar_w - seg_gap * float(seg_count - 1)) / float(seg_count)
	for i in range(seg_count):
		var sx := bar_x + float(i) * (seg_w + seg_gap)
		var seg_rect := Rect2(sx, row1_y, seg_w, bar_h)
		var seg_thresh := float(i) / float(seg_count)
		var frac := float(i + 1) / float(seg_count)
		var lit := comp_enabled and (_disp_gr > seg_thresh + 0.012)
		if lit:
			var intensity := clampf((_disp_gr - seg_thresh) * float(seg_count), 0.30, 1.0)
			var c_low := Color(0.14, 0.94, 0.98, 1.0)
			var c_mid := Color(0.58, 0.42, 1.0, 1.0)
			var c_hi := Color(1.0, 0.28, 0.72, 1.0)
			var col := c_low.lerp(c_mid, clampf(frac * 1.45, 0.0, 1.0))
			if frac > 0.64:
				col = c_mid.lerp(c_hi, (frac - 0.64) / 0.36)
			col.a = 0.50 + intensity * 0.50
			draw_rect(seg_rect, col, true)
		else:
			var dim := Color(0.12, 0.16, 0.26, 0.76) if comp_enabled else Color(0.09, 0.11, 0.19, 0.50)
			draw_rect(seg_rect, dim, true)

	# Peak-hold tick on GR bar
	if comp_enabled and _peak_gr > 0.025:
		var px := bar_x + clampf(_peak_gr, 0.0, 1.0) * bar_w
		px = clampf(px, bar_x, bar_x + bar_w - 1.5)
		draw_rect(Rect2(px, row1_y - 1.0, 1.8, bar_h + 2.0), Color(0.92, 0.98, 1.0, 0.94), true)

	if mono_f != null:
		var gr_txt := "BYP"
		var gr_col := Color(0.48, 0.54, 0.66, 0.65)
		if comp_enabled:
			if gr_db < -0.1:
				gr_txt = "%.1fdB" % gr_db
				gr_col = Color(0.28, 0.96, 1.0, 0.96) if gr_db > -6.0 else Color(1.0, 0.42, 0.84, 0.98)
			else:
				gr_txt = "0.0dB"
				gr_col = Color(0.70, 0.82, 0.94, 0.75)
		draw_string(mono_f, Vector2(w - readout_w - 4.0, row1_y + 8.0), gr_txt, HORIZONTAL_ALIGNMENT_RIGHT, readout_w, 9, gr_col)

	# --- BOTTOM ROW: Pre-Comp Bus Input Bar + Threshold Marker + Status Badge ---
	var row2_y := 19.0
	var badge_w := 58.0
	var in_bar_x := 27.0
	var in_bar_w := maxf(w - in_bar_x - badge_w - 11.0, 28.0)
	var in_bar_h := 6.0

	if bold_f != null:
		draw_string(bold_f, Vector2(label_x, row2_y + 7.5), "BUS", HORIZONTAL_ALIGNMENT_LEFT, 22.0, 8, Color(0.60, 0.74, 0.88, 0.76))

	var in_bg := Rect2(in_bar_x, row2_y + 1.5, in_bar_w, in_bar_h)
	draw_rect(in_bg, Color(0.10, 0.13, 0.22, 0.88), true)
	if _disp_in > 0.005:
		var fill_w := clampf(_disp_in, 0.0, 1.0) * in_bar_w
		var in_col := Color(0.18, 0.88, 1.0, 0.88) if comp_enabled else Color(0.48, 0.58, 0.74, 0.68)
		if comp_enabled and _disp_gr > 0.08:
			in_col = Color(0.56, 0.44, 1.0, 0.94)
		draw_rect(Rect2(in_bar_x, row2_y + 1.5, fill_w, in_bar_h), in_col, true)

	# Threshold marker tick on Bus Input bar (-48 dB .. 0 dB mapped 0..1)
	if comp_enabled:
		var th_norm := clampf((threshold_db + 48.0) / 48.0, 0.0, 1.0)
		var tx := in_bar_x + th_norm * in_bar_w
		draw_rect(Rect2(tx - 0.8, row2_y, 1.6, in_bar_h + 3.0), Color(1.0, 0.76, 0.22, 0.92), true)

	# Status badge pill on bottom-right
	var badge_rect := Rect2(w - badge_w - 5.0, row2_y - 1.0, badge_w, 11.0)
	var badge_txt := "READY"
	var badge_bg := Color(0.08, 0.24, 0.36, 0.92)
	var badge_fg := Color(0.28, 0.94, 1.0, 0.96)
	if not comp_enabled:
		badge_txt = "BYPASS"
		badge_bg = Color(0.16, 0.19, 0.28, 0.86)
		badge_fg = Color(0.62, 0.70, 0.82, 0.85)
	elif _disp_gr > 0.45:
		badge_txt = "CRUSH"
		badge_bg = Color(0.44, 0.12, 0.36, 0.94)
		badge_fg = Color(1.0, 0.46, 0.88, 1.0)
	elif _disp_gr > 0.04:
		badge_txt = "GLUING"
		badge_bg = Color(0.16, 0.20, 0.46, 0.94)
		badge_fg = Color(0.66, 0.84, 1.0, 1.0)

	draw_rect(badge_rect, badge_bg, true)
	draw_rect(badge_rect, Color(badge_fg.r, badge_fg.g, badge_fg.b, 0.55), false, 1.0)
	if bold_f != null:
		draw_string(bold_f, Vector2(badge_rect.position.x, badge_rect.position.y + 8.5), badge_txt, HORIZONTAL_ALIGNMENT_CENTER, badge_w, 8, badge_fg)
