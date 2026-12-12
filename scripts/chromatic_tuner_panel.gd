class_name ChromaticTunerPanel
extends CanvasLayer

## Dedicated floating Real-Time Chromatic Pitch Tuner Display Module.
## Non-blocking CanvasLayer so musicians can play Synth, Theremin, Laser Harp,
## Air Cam, Arpeggiator, Step Sequencer, and Launch Pads while watching live pitch.
## Displays large Note Name + Octave, exact Frequency (Hz), Cents deviation (-50..+50),
## glowing vector arc + needle meter with +/-5c in-tune target zone, A4 Reference
## selector (440 / 432 / 442 Hz), and HOLD freeze toggle.

signal closed
signal a4_ref_changed(a4_hz: float)

const A4_REFERENCES: Array[float] = [440.0, 432.0, 442.0]
const IN_TUNE_CENTS := 5.0

const COLOR_IN_TUNE := Color(0.10, 1.0, 0.72)    # Electric emerald-cyan
const COLOR_FLAT := Color(1.0, 0.68, 0.14)       # Solar amber
const COLOR_SHARP := Color(1.0, 0.22, 0.78)      # Hot neon magenta
const COLOR_IDLE := Color(0.28, 0.42, 0.62)

var _root: Control
var _panel: PanelContainer
var _panel_sb: StyleBoxFlat
var _header_hbox: HBoxContainer
var _title_lbl: Label
var _source_lbl: Label
var _a4_btn: Button
var _hold_btn: Button
var _close_btn: Button
var _gauge: _ChromaticTunerGauge

var _font_bold: Font
var _font_reg: Font
var _font_mono: Font

var _primary_col: Color = Color(0.10, 0.92, 1.0)
var _secondary_col: Color = Color(0.24, 0.52, 1.0)
var _tertiary_col: Color = Color(0.95, 0.22, 0.88)

var _ui_scale: float = 1.0
var _font_scale: float = 1.0
var _top_clearance: float = 64.0
var _is_open: bool = false
var _a4_idx: int = 0
var _hold_enabled: bool = false

# Dragging support on header bar
var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _user_repositioned: bool = false

var _btn_off_sb: StyleBoxFlat
var _btn_hover_sb: StyleBoxFlat
var _btn_active_sb: StyleBoxFlat
var _btn_close_sb: StyleBoxFlat


func _ready() -> void:
	layer = 12
	visible = false

	_root = Control.new()
	_root.name = "TunerOverlayRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_panel = PanelContainer.new()
	_panel.name = "TunerPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_panel)

	_panel_sb = StyleBoxFlat.new()
	_panel_sb.bg_color = Color(0.024, 0.034, 0.082, 0.94)
	_panel_sb.border_color = Color(0.14, 0.90, 1.0, 0.68)
	_panel_sb.set_border_width_all(2)
	_panel_sb.set_corner_radius_all(12)
	_panel_sb.content_margin_left = 12.0
	_panel_sb.content_margin_right = 12.0
	_panel_sb.content_margin_top = 8.0
	_panel_sb.content_margin_bottom = 10.0
	_panel_sb.shadow_color = Color(0.08, 0.86, 1.0, 0.22)
	_panel_sb.shadow_size = 10
	_panel.add_theme_stylebox_override("panel", _panel_sb)

	_btn_off_sb = _make_btn_style(Color(0.06, 0.09, 0.18, 0.92), Color(0.28, 0.44, 0.68, 0.55))
	_btn_hover_sb = _make_btn_style(Color(0.11, 0.16, 0.28, 0.96), Color(0.45, 0.85, 1.0, 0.82))
	_btn_active_sb = _make_btn_style(Color(0.08, 0.30, 0.34, 0.96), Color(0.12, 1.0, 0.76, 0.95))
	_btn_close_sb = _make_btn_style(Color(0.18, 0.06, 0.12, 0.92), Color(1.0, 0.30, 0.52, 0.65))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_panel.add_child(vbox)

	# Header Row (draggable)
	_header_hbox = HBoxContainer.new()
	_header_hbox.add_theme_constant_override("separation", 6)
	_header_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_header_hbox.mouse_filter = Control.MOUSE_FILTER_STOP
	_header_hbox.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_header_hbox.gui_input.connect(_on_header_gui_input)
	vbox.add_child(_header_hbox)

	_title_lbl = Label.new()
	_title_lbl.text = "CHROMATIC TUNER"
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_hbox.add_child(_title_lbl)

	_source_lbl = Label.new()
	_source_lbl.text = "SYNTH"
	_source_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_hbox.add_child(_source_lbl)

	var hdr_spacer := Control.new()
	hdr_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_hbox.add_child(hdr_spacer)

	_a4_btn = Button.new()
	_a4_btn.focus_mode = Control.FOCUS_NONE
	_a4_btn.text = "A4 440Hz"
	_a4_btn.tooltip_text = "Cycle A4 Reference Pitch (440 Hz / 432 Hz / 442 Hz)"
	_a4_btn.pressed.connect(_on_a4_pressed)
	_header_hbox.add_child(_a4_btn)

	_hold_btn = Button.new()
	_hold_btn.focus_mode = Control.FOCUS_NONE
	_hold_btn.text = "HOLD"
	_hold_btn.tooltip_text = "Freeze / Hold Current Pitch Readout"
	_hold_btn.pressed.connect(_on_hold_pressed)
	_header_hbox.add_child(_hold_btn)

	_close_btn = Button.new()
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.text = "X"
	_close_btn.tooltip_text = "Close Chromatic Pitch Tuner"
	_close_btn.pressed.connect(func() -> void:
		set_open(false)
		closed.emit()
	)
	_header_hbox.add_child(_close_btn)

	# Glowing Vector Arc / Needle Gauge
	_gauge = _ChromaticTunerGauge.new()
	_gauge.name = "TunerGauge"
	_gauge.custom_minimum_size = Vector2(396.0, 174.0)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_gauge)

	get_viewport().size_changed.connect(_on_viewport_resized)
	_apply_styles()
	_reposition_panel()


func _make_btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	return sb


func setup(bold_font: Font, reg_font: Font, mono_font: Font, accent: Color) -> void:
	_font_bold = bold_font
	_font_reg = reg_font
	_font_mono = mono_font
	_primary_col = accent
	if _gauge != null:
		_gauge.set_fonts(_font_bold, _font_reg, _font_mono)
		_gauge.set_palette(_primary_col, _secondary_col, _tertiary_col)
	_apply_styles()


func set_palette(primary: Color, secondary: Color, tertiary: Color) -> void:
	_primary_col = primary
	_secondary_col = secondary
	_tertiary_col = tertiary
	if _gauge != null:
		_gauge.set_palette(primary, secondary, tertiary)
	_apply_styles()


func set_ui_scale(scale_factor: float, font_scale: float) -> void:
	_ui_scale = clampf(scale_factor, 0.85, 1.6)
	_font_scale = clampf(font_scale, 0.85, 1.45)
	_apply_styles()
	call_deferred("_reposition_panel")


func set_top_clearance(top_y: float) -> void:
	_top_clearance = maxf(top_y, 52.0)
	if not _user_repositioned:
		call_deferred("_reposition_panel")


func set_a4_reference(a4_hz: float) -> void:
	var best_idx := 0
	var best_diff := 9999.0
	for i in range(A4_REFERENCES.size()):
		var d := absf(A4_REFERENCES[i] - a4_hz)
		if d < best_diff:
			best_diff = d
			best_idx = i
	_a4_idx = best_idx
	var ref_hz := A4_REFERENCES[_a4_idx]
	if _a4_btn != null:
		_a4_btn.text = "A4 %dHz" % int(round(ref_hz))
	if _gauge != null:
		_gauge.set_a4_reference(ref_hz)
	_refresh_button_states()


func get_a4_reference() -> float:
	return A4_REFERENCES[clampi(_a4_idx, 0, A4_REFERENCES.size() - 1)]


func is_open() -> bool:
	return _is_open


func set_open(open_state: bool) -> void:
	_is_open = open_state
	visible = _is_open
	if _is_open:
		_apply_styles()
		call_deferred("_reposition_panel")


func toggle_open() -> void:
	set_open(not _is_open)


func update_tuner(freq_hz: float, is_active: bool, voice_count: int, source_label: String, accent: Color) -> void:
	if _source_lbl != null and _source_lbl.text != source_label:
		_source_lbl.text = source_label
	if _gauge == null:
		return
	_gauge.update_signal(freq_hz, is_active, voice_count, source_label, accent, _hold_enabled)
	if _panel_sb != null:
		var border_col := _gauge.get_live_border_color()
		_panel_sb.border_color = border_col
		_panel_sb.shadow_color = Color(border_col.r, border_col.g, border_col.b, 0.24)


func _on_a4_pressed() -> void:
	_a4_idx = (_a4_idx + 1) % A4_REFERENCES.size()
	var ref_hz := A4_REFERENCES[_a4_idx]
	_a4_btn.text = "A4 %dHz" % int(round(ref_hz))
	if _gauge != null:
		_gauge.set_a4_reference(ref_hz)
	_refresh_button_states()
	a4_ref_changed.emit(ref_hz)


func _on_hold_pressed() -> void:
	_hold_enabled = not _hold_enabled
	if _gauge != null:
		_gauge.set_hold(_hold_enabled)
	_refresh_button_states()


func _on_header_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_offset = _panel.position - get_viewport().get_mouse_position()
				_user_repositioned = true
			else:
				_dragging = false
			_header_hbox.accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_panel.position = _clamp_panel_pos(get_viewport().get_mouse_position() + _drag_offset)
		_header_hbox.accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_dragging = true
			_drag_offset = _panel.position - st.position
			_user_repositioned = true
		else:
			_dragging = false
		_header_hbox.accept_event()
	elif event is InputEventScreenDrag and _dragging:
		var sd := event as InputEventScreenDrag
		_panel.position = _clamp_panel_pos(sd.position + _drag_offset)
		_header_hbox.accept_event()


func _on_viewport_resized() -> void:
	if not is_inside_tree():
		return
	_apply_styles()
	call_deferred("_reposition_panel")


func _apply_styles() -> void:
	if _panel == null or not is_inside_tree():
		return
	var vp_size := get_viewport().get_visible_rect().size
	var is_touch := DisplayServer.is_touchscreen_available()
	var compact_mobile := vp_size.x < 520.0

	var target_gauge_w: float = round(396.0 * (1.0 + (_ui_scale - 1.0) * 0.45))
	var max_gauge_w := maxf(240.0, vp_size.x - 48.0)
	var gauge_w := minf(target_gauge_w, max_gauge_w)
	var target_gauge_h: float = round((162.0 if compact_mobile else 174.0) * (1.0 + (_ui_scale - 1.0) * 0.35))
	var max_gauge_h := maxf(132.0, vp_size.y * 0.36)
	var gauge_h := minf(target_gauge_h, max_gauge_h)

	if _gauge != null:
		_gauge.custom_minimum_size = Vector2(gauge_w, gauge_h)
		_gauge.set_scale_factor(_font_scale)

	var title_fs := int(round((12.0 if compact_mobile else 13.0) * _font_scale))
	var badge_fs := int(round(10.0 * _font_scale))
	var btn_fs := int(round((12.0 if is_touch else 11.0) * _font_scale))
	var btn_min_h: float = 32.0 if is_touch else float(round(24.0 * _font_scale))

	if _font_bold != null:
		_title_lbl.add_theme_font_override("font", _font_bold)
		_a4_btn.add_theme_font_override("font", _font_bold)
		_hold_btn.add_theme_font_override("font", _font_bold)
		_close_btn.add_theme_font_override("font", _font_bold)
	if _font_mono != null:
		_source_lbl.add_theme_font_override("font", _font_mono)

	_title_lbl.add_theme_font_size_override("font_size", title_fs)
	_title_lbl.add_theme_color_override("font_color", _primary_col.lerp(Color.WHITE, 0.25))

	_source_lbl.add_theme_font_size_override("font_size", badge_fs)
	_source_lbl.add_theme_color_override("font_color", _secondary_col.lerp(Color(0.85, 0.94, 1.0), 0.42))

	for btn in [_a4_btn, _hold_btn, _close_btn]:
		btn.add_theme_font_size_override("font_size", btn_fs)
		btn.custom_minimum_size.y = btn_min_h
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
		btn.add_theme_color_override("font_pressed_color", Color.WHITE)

	_close_btn.custom_minimum_size.x = maxf(26.0, btn_min_h)
	_close_btn.add_theme_stylebox_override("normal", _btn_close_sb)
	_close_btn.add_theme_stylebox_override("hover", _btn_hover_sb)
	_close_btn.add_theme_stylebox_override("pressed", _btn_close_sb)
	_close_btn.add_theme_color_override("font_color", Color(1.0, 0.55, 0.68))

	_refresh_button_states()


func _refresh_button_states() -> void:
	if _a4_btn == null or _hold_btn == null:
		return
	var alt_a4 := (_a4_idx != 0)
	_a4_btn.add_theme_stylebox_override("normal", _btn_active_sb if alt_a4 else _btn_off_sb)
	_a4_btn.add_theme_stylebox_override("hover", _btn_hover_sb)
	_a4_btn.add_theme_stylebox_override("pressed", _btn_active_sb)
	_a4_btn.add_theme_color_override("font_color", Color(0.14, 1.0, 0.80) if alt_a4 else Color(0.84, 0.92, 1.0))

	_hold_btn.text = "HOLD ON" if _hold_enabled else "HOLD"
	_hold_btn.add_theme_stylebox_override("normal", _btn_active_sb if _hold_enabled else _btn_off_sb)
	_hold_btn.add_theme_stylebox_override("hover", _btn_hover_sb)
	_hold_btn.add_theme_stylebox_override("pressed", _btn_active_sb)
	_hold_btn.add_theme_color_override("font_color", Color(1.0, 0.82, 0.28) if _hold_enabled else Color(0.84, 0.92, 1.0))


func _reposition_panel() -> void:
	if _panel == null or not is_inside_tree():
		return
	_panel.reset_size()
	var vp_size := get_viewport().get_visible_rect().size
	var psize := _panel.get_combined_minimum_size()
	if _panel.size.x > psize.x:
		psize.x = _panel.size.x
	if _panel.size.y > psize.y:
		psize.y = _panel.size.y
	if not _user_repositioned:
		var target_x: float = round((vp_size.x - psize.x) * 0.5)
		var target_y: float = round(_top_clearance + 6.0)
		_panel.position = _clamp_panel_pos(Vector2(target_x, target_y))
	else:
		_panel.position = _clamp_panel_pos(_panel.position)


func _clamp_panel_pos(pos: Vector2) -> Vector2:
	var vp_size := get_viewport().get_visible_rect().size
	var psize := _panel.size
	if psize.x < 10.0 or psize.y < 10.0:
		psize = _panel.get_combined_minimum_size()
	var margin := 8.0
	var max_x := maxf(margin, vp_size.x - psize.x - margin)
	var max_y := maxf(margin, vp_size.y - psize.y - margin)
	return Vector2(clampf(pos.x, margin, max_x), clampf(pos.y, margin, max_y))


class _ChromaticTunerGauge extends Control:
	const IN_TUNE_CENTS := 5.0
	const COLOR_IN_TUNE := Color(0.10, 1.0, 0.72)
	const COLOR_FLAT := Color(1.0, 0.68, 0.14)
	const COLOR_SHARP := Color(1.0, 0.22, 0.78)
	const COLOR_IDLE := Color(0.32, 0.46, 0.66)

	var _font_bold: Font
	var _font_reg: Font
	var _font_mono: Font
	var _font_scale: float = 1.0

	var _primary_col: Color = Color(0.10, 0.92, 1.0)
	var _secondary_col: Color = Color(0.24, 0.52, 1.0)
	var _tertiary_col: Color = Color(0.95, 0.22, 0.88)
	var _accent_col: Color = Color(0.10, 0.92, 1.0)

	var _a4_ref_hz: float = 440.0
	var _hold: bool = false
	var _active: bool = false
	var _has_reading: bool = false
	var _freq_hz: float = 0.0
	var _target_freq_hz: float = 0.0
	var _midi_nearest: int = 69
	var _note_name: String = "--"
	var _prev_note_name: String = ""
	var _next_note_name: String = ""
	var _cents: float = 0.0
	var _disp_cents: float = 0.0
	var _voice_count: int = 0
	var _source_label: String = "SYNTH"

	var _active_glow: float = 0.0
	var _in_tune_glow: float = 0.0
	var _pulse_time: float = 0.0
	var _diamond_pts := PackedVector2Array()
	var _dirty: bool = true

	func _ready() -> void:
		_font_bold = ThemeDB.fallback_font
		_font_reg = ThemeDB.fallback_font
		_font_mono = ThemeDB.fallback_font
		_diamond_pts.resize(4)

	func set_fonts(bold_f: Font, reg_f: Font, mono_f: Font) -> void:
		if bold_f != null:
			_font_bold = bold_f
		if reg_f != null:
			_font_reg = reg_f
		if mono_f != null:
			_font_mono = mono_f
		_dirty = true
		queue_redraw()

	func set_palette(primary: Color, secondary: Color, tertiary: Color) -> void:
		_primary_col = primary
		_secondary_col = secondary
		_tertiary_col = tertiary
		_dirty = true
		queue_redraw()

	func set_scale_factor(fs: float) -> void:
		_font_scale = clampf(fs, 0.85, 1.45)
		_dirty = true
		queue_redraw()

	func set_a4_reference(hz: float) -> void:
		_a4_ref_hz = clampf(hz, 400.0, 480.0)
		if _has_reading and _freq_hz > 15.0:
			_recompute_pitch_from_freq(_freq_hz)
		_dirty = true
		queue_redraw()

	func set_hold(hold_on: bool) -> void:
		_hold = hold_on
		_dirty = true
		queue_redraw()

	func update_signal(freq_hz: float, is_active: bool, voice_count: int, source_label: String, accent: Color, hold_on: bool) -> void:
		_accent_col = accent
		_source_label = source_label
		_hold = hold_on

		if _hold and _has_reading:
			return

		if is_active and freq_hz > 15.0:
			if not _active or absf(freq_hz - _freq_hz) > 0.02 or voice_count != _voice_count:
				_dirty = true
			_active = true
			_has_reading = true
			_voice_count = voice_count
			_recompute_pitch_from_freq(freq_hz)
		else:
			if _active:
				_dirty = true
			_active = false
			_voice_count = 0
			if not _hold:
				_has_reading = false
				_freq_hz = 0.0
				_target_freq_hz = 0.0
				_cents = 0.0
				_note_name = "--"
				_prev_note_name = ""
				_next_note_name = ""

	func _recompute_pitch_from_freq(freq_hz: float) -> void:
		_freq_hz = freq_hz
		var midi_f := 69.0 + 12.0 * (log(freq_hz / _a4_ref_hz) / log(2.0))
		var nearest := int(round(midi_f))
		_midi_nearest = nearest
		_cents = clampf((midi_f - float(nearest)) * 100.0, -50.0, 50.0)
		_target_freq_hz = _a4_ref_hz * pow(2.0, float(nearest - 69) / 12.0)
		_note_name = _format_midi_note(nearest)
		_prev_note_name = _format_midi_note(nearest - 1)
		_next_note_name = _format_midi_note(nearest + 1)

	func _format_midi_note(midi_n: int) -> String:
		var idx := posmod(midi_n, 12)
		var oct := int(floor(float(midi_n) / 12.0)) - 1
		return "%s%d" % [SynthPresets.NOTE_NAMES[idx], oct]

	func get_live_border_color() -> Color:
		if _has_reading:
			var tc := _get_tuning_color(_disp_cents)
			return Color(tc.r, tc.g, tc.b, 0.58 + _in_tune_glow * 0.36)
		return Color(_primary_col.r, _primary_col.g, _primary_col.b, 0.52)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var dt := minf(delta, 0.05)
		_pulse_time += dt

		var lit := _active or (_hold and _has_reading)
		var target_active := 1.0 if lit else 0.0
		var is_in_tune := lit and absf(_cents) <= IN_TUNE_CENTS
		var target_in_tune := 1.0 if is_in_tune else 0.0

		var prev_ag := _active_glow
		var prev_itg := _in_tune_glow
		var prev_dc := _disp_cents

		_active_glow = lerpf(_active_glow, target_active, clampf(dt * 16.0, 0.0, 1.0))
		_in_tune_glow = lerpf(_in_tune_glow, target_in_tune, clampf(dt * 15.0, 0.0, 1.0))

		if lit:
			_disp_cents = lerpf(_disp_cents, _cents, clampf(dt * 28.0, 0.0, 1.0))
		else:
			_disp_cents = lerpf(_disp_cents, 0.0, clampf(dt * 10.0, 0.0, 1.0))

		var moving := lit or _active_glow > 0.005 or _in_tune_glow > 0.005 or absf(_active_glow - prev_ag) > 0.001 or absf(_in_tune_glow - prev_itg) > 0.001 or absf(_disp_cents - prev_dc) > 0.03
		if _dirty or moving:
			_dirty = false
			queue_redraw()

	func _get_tuning_color(cents_val: float) -> Color:
		var abs_c := absf(cents_val)
		if abs_c <= IN_TUNE_CENTS:
			return COLOR_IN_TUNE
		var t := clampf((abs_c - IN_TUNE_CENTS) / 30.0, 0.0, 1.0)
		if cents_val < 0.0:
			return COLOR_IN_TUNE.lerp(COLOR_FLAT, t)
		return COLOR_IN_TUNE.lerp(COLOR_SHARP, t)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 120.0 or h < 90.0:
			return

		var lit := _active or (_hold and _has_reading)
		var tune_col := _get_tuning_color(_disp_cents) if lit else _primary_col.lerp(COLOR_IDLE, 0.55)
		var pulse := 0.5 + 0.5 * sin(_pulse_time * 6.8)

		# Subtle recessed dark inner display backing
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.014, 0.020, 0.052, 0.88), true)
		draw_rect(Rect2(0.5, 0.5, w - 1.0, h - 1.0), Color(tune_col.r, tune_col.g, tune_col.b, 0.22 + _active_glow * 0.24), false, 1.0)

		# --- 1. Glowing Vector Arc Meter (-50c to +50c) ---
		var arc_span := deg_to_rad(52.0) # +/- 52 degrees around -PI/2 (straight up)
		var cx := w * 0.5
		var arc_r := minf(w * 0.44, h * 0.88)
		var arc_top_y := 26.0
		var cy := arc_top_y + arc_r
		var a_start := -PI * 0.5 - arc_span
		var a_end := -PI * 0.5 + arc_span

		# Recessed arc track
		draw_arc(Vector2(cx, cy), arc_r, a_start, a_end, 48, Color(0.10, 0.16, 0.28, 0.85), 8.0, true)
		draw_arc(Vector2(cx, cy), arc_r, a_start, a_end, 48, Color(0.28, 0.40, 0.62, 0.32), 1.2, true)

		# Center +/- 5 cents IN-TUNE target zone on arc
		var in_tune_rad := arc_span * (IN_TUNE_CENTS / 50.0)
		var z_start := -PI * 0.5 - in_tune_rad
		var z_end := -PI * 0.5 + in_tune_rad
		var zone_alpha := 0.22 + _in_tune_glow * (0.58 + 0.16 * pulse)
		draw_arc(Vector2(cx, cy), arc_r, z_start, z_end, 16, Color(COLOR_IN_TUNE.r, COLOR_IN_TUNE.g, COLOR_IN_TUNE.b, zone_alpha), 9.0, true)
		if _in_tune_glow > 0.05:
			draw_arc(Vector2(cx, cy), arc_r, z_start, z_end, 16, Color(COLOR_IN_TUNE.r, COLOR_IN_TUNE.g, COLOR_IN_TUNE.b, 0.25 * _in_tune_glow), 16.0, true)

		# Active glowing deviation arc ribbon from 0c to needle
		if _active_glow > 0.03:
			var norm_c := clampf(_disp_cents / 50.0, -1.0, 1.0)
			var needle_ang := -PI * 0.5 + norm_c * arc_span
			var r0 := minf(-PI * 0.5, needle_ang)
			var r1 := maxf(-PI * 0.5, needle_ang)
			if r1 - r0 > 0.008:
				draw_arc(Vector2(cx, cy), arc_r, r0, r1, 24, Color(tune_col.r, tune_col.g, tune_col.b, 0.22 * _active_glow), 12.0, true)
				draw_arc(Vector2(cx, cy), arc_r, r0, r1, 24, Color(tune_col.r, tune_col.g, tune_col.b, 0.85 * _active_glow), 4.5, true)

		# Radial tick marks every 5c (-50 to +50)
		var tick_fs := int(round(9.5 * _font_scale))
		for ti in range(-10, 11):
			var frac := float(ti) / 10.0
			var ang := -PI * 0.5 + frac * arc_span
			var dir := Vector2(cos(ang), sin(ang))
			var is_center := (ti == 0)
			var is_major := (ti % 5 == 0)
			var inner_r := arc_r - (12.0 if is_center else (9.0 if is_major else 5.5))
			var outer_r := arc_r + (6.5 if is_center else (4.5 if is_major else 2.5))
			var t_col := Color(0.46, 0.58, 0.78, 0.45)
			if is_center:
				t_col = Color(COLOR_IN_TUNE.r, COLOR_IN_TUNE.g, COLOR_IN_TUNE.b, 0.55 + _in_tune_glow * 0.45)
			elif is_major:
				t_col = Color(0.66, 0.78, 0.94, 0.72)
			draw_line(Vector2(cx, cy) + dir * inner_r, Vector2(cx, cy) + dir * outer_r, t_col, 2.0 if is_center else (1.4 if is_major else 1.0), true)

			if is_major:
				var lbl_r := arc_r + 14.5
				var lpos := Vector2(cx, cy) + dir * lbl_r
				var t_str := "0" if ti == 0 else ("%+d" % (ti * 5))
				draw_string(_font_mono, Vector2(lpos.x - 18.0, lpos.y + 3.0), t_str, HORIZONTAL_ALIGNMENT_CENTER, 36.0, tick_fs, t_col)

		# FLAT / SHARP corner labels flanking the arc
		var fs_side := int(round(10.0 * _font_scale))
		var flat_col := Color(COLOR_FLAT.r, COLOR_FLAT.g, COLOR_FLAT.b, 0.45 + (0.50 if (lit and _disp_cents < -IN_TUNE_CENTS) else 0.0))
		var sharp_col := Color(COLOR_SHARP.r, COLOR_SHARP.g, COLOR_SHARP.b, 0.45 + (0.50 if (lit and _disp_cents > IN_TUNE_CENTS) else 0.0))
		draw_string(_font_bold, Vector2(10.0, 20.0), "FLAT", HORIZONTAL_ALIGNMENT_LEFT, 60.0, fs_side, flat_col)
		draw_string(_font_bold, Vector2(w - 70.0, 20.0), "SHARP", HORIZONTAL_ALIGNMENT_RIGHT, 60.0, fs_side, sharp_col)

		# Glowing Vector Needle
		var needle_norm := clampf(_disp_cents / 50.0, -1.0, 1.0)
		var n_ang := -PI * 0.5 + needle_norm * arc_span
		var n_dir := Vector2(cos(n_ang), sin(n_ang))
		var tip_pt := Vector2(cx, cy) + n_dir * (arc_r + 5.0)
		var tail_pt := Vector2(cx, cy) + n_dir * (arc_r - 30.0)
		var needle_alpha := 0.28 + _active_glow * 0.72
		if _active_glow > 0.04:
			draw_line(tail_pt, tip_pt, Color(tune_col.r, tune_col.g, tune_col.b, 0.24 * _active_glow), 8.0, true)
			draw_line(tail_pt, tip_pt, Color(tune_col.r, tune_col.g, tune_col.b, 0.58 * _active_glow), 4.0, true)
		draw_line(tail_pt, tip_pt, Color(tune_col.r, tune_col.g, tune_col.b, needle_alpha), 2.2, true)
		draw_circle(tip_pt, 3.0 + _in_tune_glow * 1.2, Color(0.96, 1.0, 1.0, needle_alpha))

		# Center in-tune diamond lock pip at 0c
		if _in_tune_glow > 0.05:
			var lock_pt := Vector2(cx, arc_top_y)
			var dr := 4.8 + 1.0 * pulse
			_diamond_pts[0] = Vector2(lock_pt.x, lock_pt.y - dr)
			_diamond_pts[1] = Vector2(lock_pt.x + dr, lock_pt.y)
			_diamond_pts[2] = Vector2(lock_pt.x, lock_pt.y + dr)
			_diamond_pts[3] = Vector2(lock_pt.x - dr, lock_pt.y)
			draw_colored_polygon(_diamond_pts, Color(COLOR_IN_TUNE.r, COLOR_IN_TUNE.g, COLOR_IN_TUNE.b, 0.90 * _in_tune_glow))
			draw_circle(lock_pt, 1.8, Color(1.0, 1.0, 1.0, 0.95 * _in_tune_glow))

		# --- 2. Large Hero Note Name + Octave (Center) ---
		var note_y := h * 0.62
		var note_fs := int(round(clampf(h * 0.25, 28.0, 44.0) * clampf(_font_scale, 0.95, 1.22)))
		var note_col := tune_col.lerp(Color(0.96, 1.0, 1.0), 0.38 + _in_tune_glow * 0.22) if lit else Color(0.42, 0.54, 0.72, 0.58)
		var note_box_w := 170.0
		var note_pos := Vector2(cx - note_box_w * 0.5, note_y)

		if lit:
			var ga := 0.24 + _in_tune_glow * (0.20 + 0.08 * pulse)
			var gc := Color(tune_col.r, tune_col.g, tune_col.b, ga)
			draw_string(_font_bold, note_pos + Vector2(-1.5, 0.0), _note_name, HORIZONTAL_ALIGNMENT_CENTER, note_box_w, note_fs, gc)
			draw_string(_font_bold, note_pos + Vector2(1.5, 0.0), _note_name, HORIZONTAL_ALIGNMENT_CENTER, note_box_w, note_fs, gc)
			draw_string(_font_bold, note_pos + Vector2(0.0, -1.5), _note_name, HORIZONTAL_ALIGNMENT_CENTER, note_box_w, note_fs, gc)
			draw_string(_font_bold, note_pos + Vector2(0.0, 1.5), _note_name, HORIZONTAL_ALIGNMENT_CENTER, note_box_w, note_fs, gc)
		draw_string(_font_bold, note_pos, _note_name, HORIZONTAL_ALIGNMENT_CENTER, note_box_w, note_fs, note_col)

		# Neighbor chromatic notes on left/right for instant context
		if lit and not _prev_note_name.is_empty():
			var nb_fs := int(round(13.0 * _font_scale))
			var nb_col := Color(0.54, 0.66, 0.84, 0.42)
			draw_string(_font_bold, Vector2(cx - 134.0, note_y - 6.0), _prev_note_name, HORIZONTAL_ALIGNMENT_CENTER, 56.0, nb_fs, nb_col)
			draw_string(_font_bold, Vector2(cx + 78.0, note_y - 6.0), _next_note_name, HORIZONTAL_ALIGNMENT_CENTER, 56.0, nb_fs, nb_col)

		# Status tag directly beneath the Note Name
		var status_y := note_y + 18.0
		var status_fs := int(round(10.5 * _font_scale))
		var status_txt := "READY - PLAY ANY NOTE"
		var status_col := Color(0.58, 0.72, 0.88, 0.68)
		if lit:
			if absf(_cents) <= IN_TUNE_CENTS:
				status_txt = "IN TUNE" if not _hold else "IN TUNE · HELD"
				status_col = COLOR_IN_TUNE
			elif _cents < 0.0:
				status_txt = "FLAT" if not _hold else "FLAT · HELD"
				status_col = COLOR_FLAT
			else:
				status_txt = "SHARP" if not _hold else "SHARP · HELD"
				status_col = COLOR_SHARP
			if _voice_count > 1:
				status_txt = "%s · %dV" % [status_txt, _voice_count]
		draw_string(_font_bold, Vector2(0.0, status_y), status_txt, HORIZONTAL_ALIGNMENT_CENTER, w, status_fs, status_col)

		# --- 3. Bottom Telemetry Row: Exact Hz (Left) + Exact Cents (Right) ---
		var tele_y := h - 22.0
		var tele_fs := int(round(13.0 * _font_scale))
		var sub_fs := int(round(9.5 * _font_scale))
		if lit:
			var hz_str := ("%.2f Hz" % _freq_hz) if _freq_hz < 100.0 else ("%.1f Hz" % _freq_hz)
			draw_string(_font_mono, Vector2(12.0, tele_y), hz_str, HORIZONTAL_ALIGNMENT_LEFT, w * 0.48, tele_fs, Color(0.92, 0.97, 1.0, 0.98))

			var tgt_str := ("TGT %.2f Hz" % _target_freq_hz) if _target_freq_hz < 100.0 else ("TGT %.1f Hz" % _target_freq_hz)
			draw_string(_font_mono, Vector2(0.0, tele_y), tgt_str, HORIZONTAL_ALIGNMENT_CENTER, w, sub_fs, Color(0.62, 0.76, 0.92, 0.74))

			var cents_str := "0.0¢" if absf(_cents) < 0.05 else ("%+.1f¢" % _cents)
			draw_string(_font_mono, Vector2(w * 0.52, tele_y), cents_str, HORIZONTAL_ALIGNMENT_RIGHT, w * 0.48 - 12.0, tele_fs, tune_col)
		else:
			var ref_str := "A4 = %d.0 Hz" % int(round(_a4_ref_hz))
			draw_string(_font_mono, Vector2(12.0, tele_y), "---.- Hz", HORIZONTAL_ALIGNMENT_LEFT, w * 0.45, tele_fs, Color(0.45, 0.58, 0.76, 0.55))
			draw_string(_font_mono, Vector2(0.0, tele_y), ref_str, HORIZONTAL_ALIGNMENT_CENTER, w, sub_fs, Color(0.58, 0.72, 0.88, 0.65))
			draw_string(_font_mono, Vector2(w * 0.55, tele_y), "--¢", HORIZONTAL_ALIGNMENT_RIGHT, w * 0.45 - 12.0, tele_fs, Color(0.45, 0.58, 0.76, 0.55))

		# --- 4. Fine Linear Cents Bar along bottom edge ---
		var bx := 12.0
		var bw := w - 24.0
		var by := h - 9.0
		var bh := 5.0
		var bmid := bx + bw * 0.5
		draw_rect(Rect2(bx, by - bh * 0.5, bw, bh), Color(0.07, 0.11, 0.22, 0.95), true)
		var z_hw := bw * (IN_TUNE_CENTS / 100.0)
		draw_rect(Rect2(bmid - z_hw, by - bh * 0.5, z_hw * 2.0, bh), Color(COLOR_IN_TUNE.r, COLOR_IN_TUNE.g, COLOR_IN_TUNE.b, 0.18 + _in_tune_glow * 0.48), true)
		draw_line(Vector2(bmid, by - 4.0), Vector2(bmid, by + 4.0), Color(COLOR_IN_TUNE.r, COLOR_IN_TUNE.g, COLOR_IN_TUNE.b, 0.50 + _in_tune_glow * 0.50), 1.4)
		if _active_glow > 0.03:
			var px := bmid + clampf(_disp_cents / 50.0, -1.0, 1.0) * (bw * 0.49)
			var fx0 := minf(bmid, px)
			var fw := absf(px - bmid)
			if fw > 0.6:
				draw_rect(Rect2(fx0, by - 1.6, fw, 3.2), Color(tune_col.r, tune_col.g, tune_col.b, 0.72 * _active_glow), true)
			draw_circle(Vector2(px, by), 3.4, Color(tune_col.r, tune_col.g, tune_col.b, 0.95 * _active_glow))
			draw_circle(Vector2(px, by), 1.5, Color(1.0, 1.0, 1.0, 0.98 * _active_glow))
