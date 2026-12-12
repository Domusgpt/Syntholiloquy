class_name SpectrumEqBar
extends Control

const FREQ_MARKERS := [
	{"freq": 60.0, "label": "60Hz"},
	{"freq": 250.0, "label": "250Hz"},
	{"freq": 1000.0, "label": "1kHz"},
	{"freq": 4000.0, "label": "4kHz"},
	{"freq": 12000.0, "label": "12kHz"},
]

var spectrum_viz: SpectrumVisualizer
var synth_engine: SynthEngine
var beat_engine: BeatEngine

var primary_color: Color = Color(0.10, 0.92, 1.0)
var secondary_color: Color = Color(0.24, 0.52, 1.0)
var tertiary_color: Color = Color(0.95, 0.22, 0.88)
var custom_palette_active: bool = false
var beat_mode: bool = false

var _font_mono: Font
var _ui_scale: float = 1.0
var _font_scale: float = 1.0
var _time: float = 0.0
var _smooth_cutoff_norm: float = 0.55
var _smooth_res: float = 0.18
var _curve_pts := PackedVector2Array()
var _glow_tex: GradientTexture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	custom_minimum_size = Vector2(0.0, 52.0)
	_font_mono = ThemeDB.fallback_font
	if ResourceLoader.exists("res://assets/fonts/SpaceMono-Bold.ttf"):
		_font_mono = load("res://assets/fonts/SpaceMono-Bold.ttf")

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.72),
		Color(1.0, 1.0, 1.0, 0.22),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_glow_tex = GradientTexture2D.new()
	_glow_tex.gradient = grad
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(1.0, 0.5)
	_glow_tex.width = 48
	_glow_tex.height = 48

	_curve_pts.resize(SpectrumVisualizer.NUM_BANDS)


func set_font(mono_font: Font) -> void:
	if mono_font != null:
		_font_mono = mono_font
		queue_redraw()


func set_palette(primary: Color, secondary: Color, tertiary: Color, is_custom: bool) -> void:
	primary_color = primary
	secondary_color = secondary
	tertiary_color = tertiary
	custom_palette_active = is_custom
	queue_redraw()


func set_ui_scale(ui_scale: float, font_scale: float) -> void:
	_ui_scale = clampf(ui_scale, 1.0, 1.5)
	_font_scale = clampf(font_scale, 1.0, 1.4)
	var target_h := 52.0
	if _ui_scale >= 1.45:
		target_h = 66.0
	elif _ui_scale >= 1.20:
		target_h = 60.0
	custom_minimum_size = Vector2(0.0, target_h)
	queue_redraw()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt
	if synth_engine != null:
		var eff_cut := clampf(synth_engine.effective_filter_cutoff_live, 0.02, 0.98)
		var eff_res := clampf(synth_engine.filter_res, 0.0, 1.0)
		_smooth_cutoff_norm = lerpf(_smooth_cutoff_norm, eff_cut, clampf(dt * 16.0, 0.0, 1.0))
		_smooth_res = lerpf(_smooth_res, eff_res, clampf(dt * 14.0, 0.0, 1.0))
	queue_redraw()


func _band_color(t: float, p_col: Color) -> Color:
	var u := clampf(t, 0.0, 1.0)
	if custom_palette_active:
		if u < 0.5:
			return p_col.lerp(secondary_color, u * 2.0)
		return secondary_color.lerp(tertiary_color, (u - 0.5) * 2.0)
	var col_cyan := p_col.lerp(Color(0.06, 0.94, 1.0), 0.45)
	var col_blue := Color(0.20, 0.50, 1.0)
	var col_violet := Color(0.64, 0.24, 1.0)
	var col_magenta := Color(1.0, 0.20, 0.86)
	if u < 0.34:
		return col_cyan.lerp(col_blue, u / 0.34)
	elif u < 0.68:
		return col_blue.lerp(col_violet, (u - 0.34) / 0.34)
	return col_violet.lerp(col_magenta, (u - 0.68) / 0.32)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 80.0 or h < 28.0:
		return

	var p_col := primary_color
	if beat_mode and beat_engine != null and not custom_palette_active:
		p_col = p_col.lerp(beat_engine.get_pattern_accent(), 0.50)
	var s_col := secondary_color if custom_palette_active else Color(0.45, 0.26, 1.0)
	var t_col := tertiary_color if custom_palette_active else Color(0.96, 0.22, 0.86)

	var energy := spectrum_viz.energy_total if spectrum_viz != null else 0.0
	var e_low := clampf((spectrum_viz.energy_sub * 0.60 + spectrum_viz.energy_bass * 0.55) if spectrum_viz != null else 0.0, 0.0, 1.0)
	var e_mid := clampf(spectrum_viz.energy_mid if spectrum_viz != null else 0.0, 0.0, 1.0)
	var e_high := clampf(spectrum_viz.energy_high if spectrum_viz != null else 0.0, 0.0, 1.0)

	# 1. Recessed Dark Analyzer Screen & Subtle Neon Frame
	var screen_rect := Rect2(0.0, 0.0, w, h)
	draw_rect(screen_rect, Color(0.018, 0.024, 0.062, 0.94), true)
	draw_rect(
		Rect2(0.5, 0.5, w - 1.0, h - 1.0),
		Color(p_col.r, p_col.g, p_col.b, 0.26 + energy * 0.22),
		false,
		1.0
	)
	# Soft top bezel shimmer
	draw_line(
		Vector2(2.0, 1.0),
		Vector2(w - 2.0, 1.0),
		Color(lerpf(p_col.r, 1.0, 0.45), lerpf(p_col.g, 1.0, 0.45), lerpf(p_col.b, 1.0, 0.45), 0.16 + energy * 0.18),
		1.0
	)

	var label_font_size := clampi(int(round(9.0 * _font_scale)), 9, 12)
	var axis_h := float(label_font_size) + 4.0
	var top_pad := 4.0
	var pad_x := 10.0
	var plot_top := top_pad
	var plot_bot := maxf(h - axis_h - 1.0, plot_top + 14.0)
	var plot_h := plot_bot - plot_top
	var usable_w := maxf(w - pad_x * 2.0, 40.0)

	# 2. Ambient Phosphor Under-Glow inside Screen
	if _glow_tex != null and energy > 0.015:
		var glow_r := maxf(plot_h * 2.2, 64.0)
		var g_left := Color(p_col.r, p_col.g, p_col.b, clampf(0.06 + e_low * 0.16, 0.0, 0.24))
		draw_texture_rect(_glow_tex, Rect2(pad_x + usable_w * 0.18 - glow_r, plot_bot - glow_r * 0.65, glow_r * 2.0, glow_r * 1.3), false, g_left)
		var g_right := Color(t_col.r, t_col.g, t_col.b, clampf(0.05 + e_high * 0.16, 0.0, 0.24))
		draw_texture_rect(_glow_tex, Rect2(pad_x + usable_w * 0.80 - glow_r, plot_bot - glow_r * 0.65, glow_r * 2.0, glow_r * 1.3), false, g_right)

	# 3. Subtle Horizontal dB Graticule Lines
	var grid_col := Color(p_col.r, p_col.g, p_col.b, 0.09)
	for g in range(1, 4):
		var gy := plot_top + plot_h * (float(g) / 4.0)
		draw_line(Vector2(pad_x, gy), Vector2(w - pad_x, gy), grid_col, 1.0)

	# 4. Vertical Log-Frequency Scale Gridlines & Bottom Labels (60Hz, 250Hz, 1kHz, 4kHz, 12kHz)
	var tick_line_col := Color(p_col.r, p_col.g, p_col.b, 0.12)
	var tick_mark_col := Color(lerpf(p_col.r, 1.0, 0.35), lerpf(p_col.g, 1.0, 0.35), lerpf(p_col.b, 1.0, 0.35), 0.42)
	var label_col := Color(0.74, 0.88, 1.0, 0.64)
	for m in range(FREQ_MARKERS.size()):
		var mf := float(FREQ_MARKERS[m]["freq"])
		var norm := _get_freq_norm(mf)
		var mx := pad_x + norm * usable_w
		draw_line(Vector2(mx, plot_top), Vector2(mx, plot_bot), tick_line_col, 1.0)
		draw_line(Vector2(mx, plot_bot), Vector2(mx, plot_bot + 2.5), tick_mark_col, 1.0)
		if _font_mono != null:
			var txt := str(FREQ_MARKERS[m]["label"])
			var tw := _font_mono.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, label_font_size).x
			var lx := clampf(mx - tw * 0.5, pad_x, w - pad_x - tw)
			draw_string(_font_mono, Vector2(lx, h - 3.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, label_font_size, label_col)

	# Baseline Glow
	draw_line(
		Vector2(pad_x, plot_bot),
		Vector2(w - pad_x, plot_bot),
		Color(p_col.r, p_col.g, p_col.b, 0.34 + energy * 0.26),
		1.2
	)

	# 5. Live 48-Band Glowing FFT EQ Bars + Soft Phosphor Glow + Peak-Hold Caps + Smooth Harmonic Curve
	var bands := spectrum_viz.get_bands() if spectrum_viz != null else PackedFloat32Array()
	var peaks := spectrum_viz.get_peaks() if spectrum_viz != null else PackedFloat32Array()
	var n_bands := bands.size()
	if n_bands > 1:
		if _curve_pts.size() != n_bands:
			_curve_pts.resize(n_bands)

		var step_x := usable_w / float(n_bands)
		var bar_w := maxf(step_x * 0.66, 2.2)
		var inv_nm1 := 1.0 / float(n_bands - 1)
		var seg_step := 4.0 if _ui_scale < 1.2 else 5.0

		for i in range(n_bands):
			var raw_val := clampf(bands[i], 0.0, 1.0)
			var raw_pk := clampf(peaks[i] if i < peaks.size() else raw_val, 0.0, 1.0)
			var val := clampf(pow(raw_val, 0.72) * 1.48, 0.0, 1.0) if raw_val > 0.004 else 0.0
			var pk := clampf(pow(raw_pk, 0.72) * 1.48, 0.0, 1.0) if raw_pk > 0.004 else 0.0
			var t := float(i) * inv_nm1
			var cx := pad_x + (float(i) + 0.5) * step_x
			var x_left := cx - bar_w * 0.5
			var bh := val * (plot_h - 3.0)
			var y_top := plot_bot - bh
			_curve_pts[i] = Vector2(cx, y_top)

			var col := _band_color(t, p_col)

			# Soft phosphor outer aura behind active bar
			if val > 0.05:
				var glow_a := 0.10 + val * 0.28
				draw_rect(
					Rect2(x_left - bar_w * 0.40, maxf(y_top - 3.0, plot_top), bar_w * 1.80, bh + 3.0),
					Color(col.r, col.g, col.b, glow_a),
					true
				)

			# Main glowing neon bar fill
			if bh >= 1.2:
				var body_a := 0.38 + val * 0.58
				draw_rect(
					Rect2(x_left, y_top, bar_w, bh),
					Color(col.r, col.g, col.b, body_a),
					true
				)
				# Bright phosphor core filament
				var inner_w := maxf(bar_w * 0.40, 1.2)
				draw_rect(
					Rect2(cx - inner_w * 0.5, y_top, inner_w, bh),
					Color(lerpf(col.r, 1.0, 0.56), lerpf(col.g, 1.0, 0.56), lerpf(col.b, 1.0, 0.56), 0.24 + val * 0.50),
					true
				)

			# Floating Peak-Hold Cap with phosphor glow
			if pk > 0.05:
				var py := clampf(plot_bot - pk * (plot_h - 3.0) - 2.4, plot_top, plot_bot - 2.4)
				var cap_col := Color(lerpf(col.r, 1.0, 0.70), lerpf(col.g, 1.0, 0.70), lerpf(col.b, 1.0, 0.70), 0.62 + pk * 0.36)
				draw_rect(Rect2(x_left - 0.8, py - 1.0, bar_w + 1.6, 4.0), Color(col.r, col.g, col.b, 0.20 + pk * 0.24), true)
				draw_rect(Rect2(x_left, py, bar_w, 2.2), cap_col, true)

		# Subtle horizontal LED scanline notches across the bar plot for hardware EQ texture
		var scan_y := plot_bot - seg_step
		var scan_col := Color(0.015, 0.022, 0.055, 0.38)
		while scan_y > plot_top + 1.0:
			draw_line(Vector2(pad_x, scan_y), Vector2(w - pad_x, scan_y), scan_col, 1.0)
			scan_y -= seg_step

		# Smooth glowing harmonic crest contour line
		var curve_aura := p_col.lerp(t_col, 0.38)
		curve_aura.a = 0.16 + energy * 0.26
		draw_polyline(_curve_pts, curve_aura, 4.2, true)
		var curve_core := Color(0.88, 0.97, 1.0, 0.34 + energy * 0.46)
		draw_polyline(_curve_pts, curve_core, 1.2, true)

	# 6. Live Filter Cutoff Frequency Marker on EQ Axis
	if synth_engine != null:
		var fc := clampf(48.0 * pow(2.0, _smooth_cutoff_norm * 7.65), SpectrumVisualizer.MIN_FREQ, SpectrumVisualizer.MAX_FREQ)
		var fc_norm := _get_freq_norm(fc)
		var fx := pad_x + fc_norm * usable_w
		var fc_col := _band_color(fc_norm, p_col).lerp(Color(1.0, 0.96, 1.0), 0.42)
		var fc_alpha := 0.24 + _smooth_res * 0.46 + energy * 0.18
		draw_line(Vector2(fx, plot_top), Vector2(fx, plot_bot), Color(fc_col.r, fc_col.g, fc_col.b, fc_alpha * 0.55), 1.2)
		var tri := PackedVector2Array([
			Vector2(fx, plot_top + 4.5),
			Vector2(fx - 3.5, plot_top),
			Vector2(fx + 3.5, plot_top),
		])
		draw_colored_polygon(tri, Color(fc_col.r, fc_col.g, fc_col.b, clampf(fc_alpha, 0.30, 0.92)))

	# 7. Crisp Corner Micro-Badges: Left "FFT EQ" + Right "L / M / H" Band Energy Readout
	if _font_mono != null:
		var badge_fs := clampi(int(round(8.5 * _font_scale)), 8, 11)
		var badge_y := plot_top + float(badge_fs)
		draw_string(
			_font_mono,
			Vector2(pad_x + 2.0, badge_y),
			"FFT EQ",
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			badge_fs,
			Color(lerpf(p_col.r, 1.0, 0.35), lerpf(p_col.g, 1.0, 0.35), lerpf(p_col.b, 1.0, 0.35), 0.58 + energy * 0.25)
		)

		# Compact L / M / H harmonic energy mini-bars on top-right
		var pill_w := 22.0 * _font_scale
		var pill_h := maxf(3.0 * _font_scale, 3.0)
		var gap := 6.0 * _font_scale
		var right_x := w - pad_x - 2.0
		var labels := ["H", "M", "L"]
		var vals := [e_high, e_mid, e_low]
		var cols := [t_col, s_col, p_col]
		var cur_x := right_x
		for k in range(3):
			var bar_x := cur_x - pill_w
			var bar_y := plot_top + float(badge_fs) * 0.5 - pill_h * 0.5 + 1.0
			draw_rect(Rect2(bar_x, bar_y, pill_w, pill_h), Color(0.14, 0.18, 0.30, 0.65), true)
			var fill_w := pill_w * clampf(vals[k], 0.0, 1.0)
			if fill_w > 0.5:
				var bc: Color = cols[k]
				draw_rect(Rect2(bar_x, bar_y, fill_w, pill_h), Color(bc.r, bc.g, bc.b, 0.85), true)
			var lw := _font_mono.get_string_size(labels[k], HORIZONTAL_ALIGNMENT_LEFT, -1, badge_fs).x
			draw_string(
				_font_mono,
				Vector2(bar_x - lw - 3.0, badge_y),
				labels[k],
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				badge_fs,
				Color(0.76, 0.88, 1.0, 0.58 + vals[k] * 0.36)
			)
			cur_x = bar_x - lw - 3.0 - gap


func _get_freq_norm(freq: float) -> float:
	if spectrum_viz != null:
		return spectrum_viz.get_freq_norm(freq)
	var log_min := log(SpectrumVisualizer.MIN_FREQ)
	var log_span := log(SpectrumVisualizer.MAX_FREQ / SpectrumVisualizer.MIN_FREQ)
	return clampf((log(clampf(freq, SpectrumVisualizer.MIN_FREQ, SpectrumVisualizer.MAX_FREQ)) - log_min) / log_span, 0.0, 1.0)
