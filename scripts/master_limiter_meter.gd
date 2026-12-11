class_name MasterLimiterMeter
extends Control

var gr_norm: float = 0.0          # 0.0 (idle) .. 1.0 (12+ dB gain reduction)
var gr_db: float = 0.0            # 0.0 down to -24.0 dB
var peak_norm: float = 0.0        # 0.0 .. 1.0 output peak level
var peak_db: float = -60.0        # output peak in dBFS
var ceiling_db: float = -0.3      # brickwall ceiling in dBFS
var tube_drive: float = 0.18      # 0.0 .. 1.0 tube saturation drive
var limiter_enabled: bool = true
var clipping: bool = false

var _disp_gr: float = 0.0
var _peak_gr: float = 0.0
var _peak_gr_hold: float = 0.0
var _disp_peak: float = 0.0
var _clip_flash: float = 0.0
var _font_bold: Font
var _font_mono: Font


func _ready() -> void:
	custom_minimum_size = Vector2(248.0, 34.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_text = "Real-Time Master Brickwall Limiter Gain Reduction (GR) & Output Peak Meter"


func set_fonts(bold_f: Font, mono_f: Font) -> void:
	_font_bold = bold_f
	_font_mono = mono_f
	queue_redraw()


func update_meter(
	new_gr_norm: float,
	new_gr_db: float,
	new_peak_lin: float,
	new_peak_db: float,
	new_ceiling_db: float,
	new_tube_drive: float,
	is_limiter_on: bool,
	is_clipping: bool,
	delta: float
) -> void:
	var dt := minf(delta, 0.05)
	var tgt_gr := clampf(new_gr_norm, 0.0, 1.0) if is_limiter_on else 0.0
	var tgt_peak := clampf(new_peak_lin, 0.0, 1.0)

	var prev_disp_gr := _disp_gr
	var prev_peak_gr := _peak_gr
	var prev_disp_peak := _disp_peak
	var prev_clip_flash := _clip_flash
	var state_changed := (
		(is_limiter_on != limiter_enabled)
		or (is_clipping != clipping)
		or (absf(new_ceiling_db - ceiling_db) > 0.05)
		or (absf(new_tube_drive - tube_drive) > 0.02)
	)

	gr_norm = tgt_gr
	gr_db = new_gr_db if is_limiter_on else 0.0
	peak_norm = tgt_peak
	peak_db = new_peak_db
	ceiling_db = new_ceiling_db
	tube_drive = clampf(new_tube_drive, 0.0, 1.0)
	limiter_enabled = is_limiter_on
	clipping = is_clipping

	# Snappy attack for peak catch, smooth falloff for legible mastering meter
	if tgt_gr > _disp_gr:
		_disp_gr = lerpf(_disp_gr, tgt_gr, minf(dt * 48.0, 1.0))
	else:
		_disp_gr = lerpf(_disp_gr, tgt_gr, minf(dt * 12.0, 1.0))
	if _disp_gr < 0.003:
		_disp_gr = 0.0

	if _disp_gr >= _peak_gr:
		_peak_gr = _disp_gr
		_peak_gr_hold = 0.22
	elif _peak_gr_hold > 0.0:
		_peak_gr_hold = maxf(0.0, _peak_gr_hold - dt)
	else:
		_peak_gr = maxf(_disp_gr, _peak_gr - dt * 1.4)
	if _peak_gr < 0.004:
		_peak_gr = 0.0

	if tgt_peak > _disp_peak:
		_disp_peak = lerpf(_disp_peak, tgt_peak, minf(dt * 40.0, 1.0))
	else:
		_disp_peak = lerpf(_disp_peak, tgt_peak, minf(dt * 10.0, 1.0))
	if _disp_peak < 0.002:
		_disp_peak = 0.0

	if is_clipping:
		_clip_flash = 1.0
	else:
		_clip_flash = maxf(0.0, _clip_flash - dt * 2.4)

	if is_visible_in_tree() and (
		state_changed
		or absf(_disp_gr - prev_disp_gr) > 0.002
		or absf(_peak_gr - prev_peak_gr) > 0.002
		or absf(_disp_peak - prev_disp_peak) > 0.003
		or absf(_clip_flash - prev_clip_flash) > 0.01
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
	draw_rect(bg_rect, Color(0.035, 0.045, 0.10, 0.95), true)

	# Reactive housing border
	var border_col := Color(0.16, 0.88, 0.66, 0.48)
	if _clip_flash > 0.05:
		border_col = Color(1.0, 0.22, 0.34, 0.65 + _clip_flash * 0.35)
	elif not limiter_enabled:
		border_col = Color(0.45, 0.52, 0.66, 0.36)
	elif _disp_gr > 0.03:
		border_col = Color(1.0, 0.62, 0.16, 0.52 + _disp_gr * 0.44)
	draw_rect(bg_rect, border_col, false, 1.2)

	# Subtle warm tube glow tint on left edge when tube drive is pushed
	if tube_drive > 0.04:
		draw_rect(Rect2(1.5, 1.5, 3.0, h - 3.0), Color(1.0, 0.54, 0.14, 0.22 + tube_drive * 0.68), true)

	# Subtle reactive wash when actively catching peaks or clipping
	if _clip_flash > 0.05:
		draw_rect(bg_rect.grow(-1.5), Color(1.0, 0.18, 0.28, _clip_flash * 0.20), true)
	elif limiter_enabled and _disp_gr > 0.02:
		draw_rect(bg_rect.grow(-1.5), Color(1.0, 0.56, 0.14, _disp_gr * 0.14), true)

	# --- TOP ROW: GR Label + 14-segment LED Gain Reduction bar + GR dB readout ---
	var row1_y := 5.0
	var bar_h := 9.0
	var label_x := 8.0
	var bar_x := 28.0
	var readout_w := 44.0
	var bar_w := maxf(w - bar_x - readout_w - 6.0, 40.0)

	if bold_f != null:
		var gr_lbl_col := Color(1.0, 0.70, 0.24, 0.96) if (limiter_enabled and _disp_gr > 0.02) else (Color(0.76, 0.86, 0.96, 0.78) if limiter_enabled else Color(0.45, 0.52, 0.64, 0.55))
		draw_string(bold_f, Vector2(label_x, row1_y + 8.0), "GR", HORIZONTAL_ALIGNMENT_LEFT, 22.0, 9, gr_lbl_col)

	var seg_count := 14
	var seg_gap := 1.5
	var seg_w := (bar_w - seg_gap * float(seg_count - 1)) / float(seg_count)
	for i in range(seg_count):
		var sx := bar_x + float(i) * (seg_w + seg_gap)
		var seg_rect := Rect2(sx, row1_y, seg_w, bar_h)
		var seg_thresh := float(i) / float(seg_count)
		var frac := float(i + 1) / float(seg_count)
		var lit := limiter_enabled and (_disp_gr > seg_thresh + 0.012)
		if lit:
			var intensity := clampf((_disp_gr - seg_thresh) * float(seg_count), 0.30, 1.0)
			var c_low := Color(1.0, 0.78, 0.20, 1.0)
			var c_mid := Color(1.0, 0.44, 0.18, 1.0)
			var c_hi := Color(1.0, 0.20, 0.44, 1.0)
			var col := c_low.lerp(c_mid, clampf(frac * 1.5, 0.0, 1.0))
			if frac > 0.62:
				col = c_mid.lerp(c_hi, (frac - 0.62) / 0.38)
			col.a = 0.50 + intensity * 0.50
			draw_rect(seg_rect, col, true)
		else:
			var dim := Color(0.13, 0.16, 0.26, 0.76) if limiter_enabled else Color(0.09, 0.11, 0.19, 0.50)
			draw_rect(seg_rect, dim, true)

	# Peak-hold tick on GR bar
	if limiter_enabled and _peak_gr > 0.025:
		var px := bar_x + clampf(_peak_gr, 0.0, 1.0) * bar_w
		px = clampf(px, bar_x, bar_x + bar_w - 1.5)
		draw_rect(Rect2(px, row1_y - 1.0, 1.8, bar_h + 2.0), Color(1.0, 0.94, 0.86, 0.94), true)

	if mono_f != null:
		var gr_txt := "BYP"
		var gr_col := Color(0.48, 0.54, 0.66, 0.65)
		if limiter_enabled:
			if gr_db < -0.1:
				gr_txt = "%.1fdB" % gr_db
				gr_col = Color(1.0, 0.66, 0.22, 0.96)
			else:
				gr_txt = "0.0dB"
				gr_col = Color(0.70, 0.82, 0.94, 0.75)
		draw_string(mono_f, Vector2(w - readout_w - 4.0, row1_y + 8.0), gr_txt, HORIZONTAL_ALIGNMENT_RIGHT, readout_w, 9, gr_col)

	# --- BOTTOM ROW: Output Peak Mini-Bar + Peak dB + CLIP-SAFE Status Badge ---
	var row2_y := 19.0
	var badge_w := 64.0
	var pk_bar_x := 28.0
	var pk_readout_w := 42.0
	var pk_bar_w := maxf(w - pk_bar_x - pk_readout_w - badge_w - 12.0, 26.0)
	var pk_bar_h := 6.0

	if bold_f != null:
		draw_string(bold_f, Vector2(label_x, row2_y + 7.5), "OUT", HORIZONTAL_ALIGNMENT_LEFT, 22.0, 8, Color(0.60, 0.74, 0.88, 0.76))

	var pk_bg := Rect2(pk_bar_x, row2_y + 1.5, pk_bar_w, pk_bar_h)
	draw_rect(pk_bg, Color(0.10, 0.13, 0.22, 0.88), true)
	if _disp_peak > 0.005:
		var fill_w := clampf(_disp_peak, 0.0, 1.0) * pk_bar_w
		var pk_col := Color(0.14, 0.94, 0.74, 0.92)
		if _clip_flash > 0.05:
			pk_col = Color(1.0, 0.22, 0.34, 0.98)
		elif _disp_peak > 0.86:
			pk_col = Color(1.0, 0.70, 0.20, 0.95)
		draw_rect(Rect2(pk_bar_x, row2_y + 1.5, fill_w, pk_bar_h), pk_col, true)

	# Ceiling marker tick on Output Peak bar
	if limiter_enabled:
		var ceil_lin := db_to_linear(clampf(ceiling_db, -6.0, -0.1))
		var cx := pk_bar_x + clampf(ceil_lin, 0.0, 1.0) * pk_bar_w
		draw_rect(Rect2(cx - 0.8, row2_y, 1.6, pk_bar_h + 3.0), Color(0.95, 0.98, 1.0, 0.85), true)

	if mono_f != null:
		var pk_txt := "-inf" if peak_db <= -55.0 else "%.1fdB" % peak_db
		var pk_txt_col := Color(1.0, 0.30, 0.40, 0.98) if _clip_flash > 0.05 else Color(0.74, 0.86, 0.96, 0.80)
		draw_string(mono_f, Vector2(pk_bar_x + pk_bar_w + 3.0, row2_y + 8.0), pk_txt, HORIZONTAL_ALIGNMENT_RIGHT, pk_readout_w, 8, pk_txt_col)

	# Status badge pill on bottom-right
	var badge_rect := Rect2(w - badge_w - 5.0, row2_y - 1.0, badge_w, 11.0)
	var badge_txt := "CLIP-SAFE"
	var badge_bg := Color(0.08, 0.34, 0.26, 0.92)
	var badge_fg := Color(0.24, 1.0, 0.76, 0.98)
	if _clip_flash > 0.05:
		badge_txt = "CLIP!"
		badge_bg = Color(0.55, 0.08, 0.16, 0.96)
		badge_fg = Color(1.0, 0.88, 0.90, 1.0)
	elif not limiter_enabled:
		badge_txt = "BYPASS"
		badge_bg = Color(0.16, 0.19, 0.28, 0.86)
		badge_fg = Color(0.62, 0.70, 0.82, 0.85)
	elif _disp_gr > 0.03:
		badge_txt = "LIMITING"
		badge_bg = Color(0.42, 0.24, 0.06, 0.94)
		badge_fg = Color(1.0, 0.78, 0.26, 1.0)

	draw_rect(badge_rect, badge_bg, true)
	draw_rect(badge_rect, Color(badge_fg.r, badge_fg.g, badge_fg.b, 0.55), false, 1.0)
	if bold_f != null:
		draw_string(bold_f, Vector2(badge_rect.position.x, badge_rect.position.y + 8.5), badge_txt, HORIZONTAL_ALIGNMENT_CENTER, badge_w, 8, badge_fg)
