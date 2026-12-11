class_name ChromaticTuner
extends Control

## Sleek glowing neon chromatic note tuner widget for the Top HUD.
## Displays active chromatic note + octave, exact frequency (Hz), cents deviation,
## and a real-time -50 to +50 cents glowing bar/needle with an in-tune lock indicator.

const IN_TUNE_CENTS := 5.0
const COLOR_IN_TUNE := Color(0.10, 1.0, 0.72)    # Electric cyan-emerald
const COLOR_FLAT := Color(1.0, 0.68, 0.14)       # Solar amber
const COLOR_SHARP := Color(1.0, 0.22, 0.78)      # Hot neon magenta
const COLOR_IDLE := Color(0.28, 0.42, 0.62)

var _active: bool = false
var _freq_hz: float = 0.0
var _note_name: String = "--"
var _cents: float = 0.0
var _disp_cents: float = 0.0
var _voice_count: int = 0
var _idle_status: String = "READY"
var _accent_color: Color = Color(0.10, 0.92, 1.0)
var _midi_recording: bool = false
var _midi_rec_badge: String = ""

var _active_glow: float = 0.0
var _in_tune_glow: float = 0.0
var _pulse_time: float = 0.0

var _font_bold: Font
var _font_mono: Font
var _bg_style: StyleBoxFlat
var _diamond_pts := PackedVector2Array()
var _dirty: bool = true


func _ready() -> void:
	custom_minimum_size = Vector2(182.0, 34.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font_bold = ThemeDB.fallback_font
	_font_mono = ThemeDB.fallback_font
	if ResourceLoader.exists("res://assets/fonts/ChakraPetch-Bold.ttf"):
		_font_bold = load("res://assets/fonts/ChakraPetch-Bold.ttf")
	if ResourceLoader.exists("res://assets/fonts/SpaceMono-Bold.ttf"):
		_font_mono = load("res://assets/fonts/SpaceMono-Bold.ttf")
	_bg_style = StyleBoxFlat.new()
	_bg_style.bg_color = Color(0.025, 0.035, 0.085, 0.94)
	_bg_style.set_border_width_all(1)
	_bg_style.set_corner_radius_all(7)
	_diamond_pts.resize(4)


func set_fonts(bold_font: Font, mono_font: Font) -> void:
	if bold_font != null:
		_font_bold = bold_font
	if mono_font != null:
		_font_mono = mono_font
	_dirty = true
	queue_redraw()


func update_tuner(freq_hz: float, is_active: bool, voice_count: int, idle_status: String, accent: Color, midi_rec: bool = false, midi_badge: String = "") -> void:
	if is_active != _active or voice_count != _voice_count or idle_status != _idle_status or accent != _accent_color or absf(freq_hz - _freq_hz) > 0.05 or midi_rec != _midi_recording or midi_badge != _midi_rec_badge:
		_dirty = true
	_accent_color = accent
	_idle_status = idle_status
	_voice_count = voice_count
	_midi_recording = midi_rec
	_midi_rec_badge = midi_badge
	if is_active and freq_hz > 15.0:
		_active = true
		_freq_hz = freq_hz
		var midi_f := 69.0 + 12.0 * (log(freq_hz / 440.0) / log(2.0))
		var nearest := int(round(midi_f))
		_cents = clampf((midi_f - float(nearest)) * 100.0, -50.0, 50.0)
		var note_idx := posmod(nearest, 12)
		var oct := int(floor(float(nearest) / 12.0)) - 1
		_note_name = "%s%d" % [SynthPresets.NOTE_NAMES[note_idx], oct]
	else:
		_active = false
		_freq_hz = 0.0
		_cents = 0.0
		_note_name = "--"


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_pulse_time += dt
	var target_active := 1.0 if _active else 0.0
	var is_in_tune := _active and absf(_cents) <= IN_TUNE_CENTS
	var target_in_tune := 1.0 if is_in_tune else 0.0

	var prev_ag := _active_glow
	var prev_itg := _in_tune_glow
	var prev_dc := _disp_cents

	_active_glow = lerpf(_active_glow, target_active, clampf(dt * 18.0, 0.0, 1.0))
	_in_tune_glow = lerpf(_in_tune_glow, target_in_tune, clampf(dt * 16.0, 0.0, 1.0))

	if _active:
		_disp_cents = lerpf(_disp_cents, _cents, clampf(dt * 32.0, 0.0, 1.0))
	else:
		_disp_cents = lerpf(_disp_cents, 0.0, clampf(dt * 12.0, 0.0, 1.0))

	var anim_moving := _active or _midi_recording or _active_glow > 0.005 or _in_tune_glow > 0.005 or absf(_active_glow - prev_ag) > 0.001 or absf(_in_tune_glow - prev_itg) > 0.001 or absf(_disp_cents - prev_dc) > 0.05
	if _dirty or anim_moving:
		_dirty = false
		queue_redraw()


func _get_tuning_color(cents_val: float) -> Color:
	var abs_c := absf(cents_val)
	if abs_c <= IN_TUNE_CENTS:
		return COLOR_IN_TUNE
	var t := clampf((abs_c - IN_TUNE_CENTS) / 32.0, 0.0, 1.0)
	if cents_val < 0.0:
		return COLOR_IN_TUNE.lerp(COLOR_FLAT, t)
	return COLOR_IN_TUNE.lerp(COLOR_SHARP, t)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 40.0 or h < 20.0:
		return

	var tune_col := _get_tuning_color(_disp_cents) if _active else _accent_color.lerp(COLOR_IDLE, 0.55)
	var pulse := 0.5 + 0.5 * sin(_pulse_time * 7.5)
	var rec_col := Color(1.0, 0.22, 0.34)
	var border_col := rec_col.lerp(Color(1.0, 0.52, 0.60), pulse * 0.35) if _midi_recording else COLOR_IDLE.lerp(tune_col, 0.25 + _active_glow * 0.65)

	# 1. Recessed dark glass housing with subtle neon outer glow when active or MIDI recording
	var rect := Rect2(Vector2.ZERO, Vector2(w, h))
	_bg_style.border_color = Color(border_col.r, border_col.g, border_col.b, (0.68 + pulse * 0.28) if _midi_recording else (0.42 + _active_glow * 0.50))
	if _midi_recording:
		_bg_style.shadow_color = Color(rec_col.r, rec_col.g, rec_col.b, 0.20 + pulse * 0.20)
		_bg_style.shadow_size = 5
	elif _active_glow > 0.05:
		_bg_style.shadow_color = Color(tune_col.r, tune_col.g, tune_col.b, (0.22 + _in_tune_glow * 0.20) * _active_glow)
		_bg_style.shadow_size = 5
	else:
		_bg_style.shadow_size = 0
	draw_style_box(_bg_style, rect)

	# Subtle top sheen highlight
	draw_line(Vector2(8.0, 1.5), Vector2(w - 8.0, 1.5), Color(border_col.r, border_col.g, border_col.b, 0.16 + (_active_glow * 0.22 if not _midi_recording else 0.30)), 1.0)

	# 2. Left Note Badge Zone (x: 4 .. 56)
	var div_x := 58.0
	draw_line(Vector2(div_x, 5.0), Vector2(div_x, h - 5.0), Color(border_col.r, border_col.g, border_col.b, 0.26), 1.0)

	var note_col := tune_col.lerp(Color(0.95, 1.0, 1.0), 0.35 + _in_tune_glow * 0.20) if _active else Color(0.45, 0.55, 0.72, 0.65)
	var note_size := 17
	var note_box_w := div_x - 6.0
	var note_pos := Vector2(3.0, h * 0.5 + 6.5)

	# Multi-pass neon text glow for active chromatic note
	if _active:
		var glow_a := 0.28 + _in_tune_glow * (0.18 + 0.08 * pulse)
		draw_string(_font_bold, note_pos + Vector2(-1.0, 0.0), _note_name, HORIZONTAL_ALIGNMENT_CENTER, note_box_w, note_size, Color(tune_col.r, tune_col.g, tune_col.b, glow_a))
		draw_string(_font_bold, note_pos + Vector2(1.0, 0.0), _note_name, HORIZONTAL_ALIGNMENT_CENTER, note_box_w, note_size, Color(tune_col.r, tune_col.g, tune_col.b, glow_a))
		draw_string(_font_bold, note_pos + Vector2(0.0, -1.0), _note_name, HORIZONTAL_ALIGNMENT_CENTER, note_box_w, note_size, Color(tune_col.r, tune_col.g, tune_col.b, glow_a))
		draw_string(_font_bold, note_pos + Vector2(0.0, 1.0), _note_name, HORIZONTAL_ALIGNMENT_CENTER, note_box_w, note_size, Color(tune_col.r, tune_col.g, tune_col.b, glow_a))
	draw_string(_font_bold, note_pos, _note_name, HORIZONTAL_ALIGNMENT_CENTER, note_box_w, note_size, note_col)

	# Pulsing red MIDI REC dot in top-left corner of housing so it stays visible even while playing notes
	if _midi_recording:
		var dot_pos := Vector2(9.0, 8.5)
		draw_circle(dot_pos, 4.2 + pulse * 1.1, Color(rec_col.r, rec_col.g, rec_col.b, 0.26 + pulse * 0.20))
		draw_circle(dot_pos, 2.5, Color(1.0, 0.30, 0.42, 0.78 + pulse * 0.22))

	# 3. Right Zone: Top Row (Exact Hz + Cents/Status) & Bottom Row (Cents Meter Bar)
	var rx := div_x + 7.0
	var rw := w - rx - 7.0

	if _active:
		var hz_str := "%.1f Hz" % _freq_hz
		draw_string(_font_mono, Vector2(rx, 14.5), hz_str, HORIZONTAL_ALIGNMENT_LEFT, rw * 0.65, 11, Color(0.90, 0.96, 1.0, 0.96))

		if _midi_recording and not _midi_rec_badge.is_empty():
			draw_string(_font_mono, Vector2(rx, 14.5), _midi_rec_badge, HORIZONTAL_ALIGNMENT_RIGHT, rw, 10, Color(1.0, 0.42, 0.52, 0.85 + pulse * 0.15))
		else:
			var rounded_c := int(round(_cents))
			var cents_str := "0¢" if rounded_c == 0 else ("%+d¢" % rounded_c)
			if _voice_count > 1:
				cents_str = "%s %dV" % [cents_str, _voice_count]
			draw_string(_font_mono, Vector2(rx, 14.5), cents_str, HORIZONTAL_ALIGNMENT_RIGHT, rw, 10, tune_col)
	else:
		var status_col := Color(1.0, 0.44, 0.54, 0.85 + pulse * 0.15) if _midi_recording else Color(0.62, 0.74, 0.90, 0.78)
		draw_string(_font_mono, Vector2(rx, 14.5), _idle_status, HORIZONTAL_ALIGNMENT_LEFT, rw, 10, status_col)

	# 4. Real-Time Chromatic Cents Bar (-50¢ to +50¢)
	var bar_y := 24.5
	var bar_h := 5.0
	var bar_rect := Rect2(rx, bar_y - bar_h * 0.5, rw, bar_h)
	var mid_x := rx + rw * 0.5

	# Recessed bar track
	draw_rect(bar_rect, Color(0.08, 0.11, 0.22, 0.95), true)
	draw_rect(bar_rect, Color(0.24, 0.34, 0.52, 0.42), false, 1.0)

	# Subtle in-tune target zone (±5 cents = ±10% of half-width)
	var zone_half_w := rw * 0.05
	var zone_alpha := 0.14 + _in_tune_glow * (0.40 + 0.14 * pulse)
	draw_rect(
		Rect2(mid_x - zone_half_w, bar_rect.position.y, zone_half_w * 2.0, bar_h),
		Color(COLOR_IN_TUNE.r, COLOR_IN_TUNE.g, COLOR_IN_TUNE.b, zone_alpha),
		true
	)

	# Scale tick marks: -50, -25, 0, +25, +50
	for t_i in range(-2, 3):
		var tx := mid_x + float(t_i) * (rw * 0.25)
		var is_center := (t_i == 0)
		var tick_half := 4.8 if is_center else 2.8
		var tick_col := Color(COLOR_IN_TUNE.r, COLOR_IN_TUNE.g, COLOR_IN_TUNE.b, 0.42 + _in_tune_glow * 0.58) if is_center else Color(0.42, 0.54, 0.72, 0.35)
		draw_line(Vector2(tx, bar_y - tick_half), Vector2(tx, bar_y + tick_half), tick_col, 1.6 if is_center else 1.0)

	# Active deviation ribbon + glowing needle
	if _active_glow > 0.03:
		var norm_c := clampf(_disp_cents / 50.0, -1.0, 1.0)
		var needle_x := mid_x + norm_c * (rw * 0.48)

		# Glowing fill ribbon from center (0) to needle
		var fill_x0 := minf(mid_x, needle_x)
		var fill_w := absf(needle_x - mid_x)
		if fill_w > 0.8:
			draw_rect(
				Rect2(fill_x0, bar_y - 1.8, fill_w, 3.6),
				Color(tune_col.r, tune_col.g, tune_col.b, 0.68 * _active_glow),
				true
			)

		# Needle outer glow halo
		draw_circle(Vector2(needle_x, bar_y), 5.6 + _in_tune_glow * 1.4, Color(tune_col.r, tune_col.g, tune_col.b, 0.28 * _active_glow))
		# Crisp glowing vertical needle + diamond core
		draw_line(Vector2(needle_x, bar_y - 5.2), Vector2(needle_x, bar_y + 5.2), Color(tune_col.r, tune_col.g, tune_col.b, 0.95 * _active_glow), 2.4, true)
		draw_circle(Vector2(needle_x, bar_y), 2.1, Color(0.96, 1.0, 1.0, 0.98 * _active_glow))

	# Center "in-tune" lock diamond pip on top of center tick
	if _in_tune_glow > 0.05:
		var d_r := 3.2 + 0.6 * pulse
		_diamond_pts[0] = Vector2(mid_x, bar_y - d_r)
		_diamond_pts[1] = Vector2(mid_x + d_r, bar_y)
		_diamond_pts[2] = Vector2(mid_x, bar_y + d_r)
		_diamond_pts[3] = Vector2(mid_x - d_r, bar_y)
		draw_colored_polygon(_diamond_pts, Color(COLOR_IN_TUNE.r, COLOR_IN_TUNE.g, COLOR_IN_TUNE.b, 0.88 * _in_tune_glow))
		draw_circle(Vector2(mid_x, bar_y), 1.4, Color(1.0, 1.0, 1.0, 0.95 * _in_tune_glow))
