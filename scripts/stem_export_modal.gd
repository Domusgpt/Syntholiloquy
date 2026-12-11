class_name StemExportModal
extends CanvasLayer

signal export_requested(source_mode: String, stem_ids: Array[String], bit_depth: int, include_midi: bool)
signal closed

var _font_bold: Font
var _font_reg: Font
var _font_mono: Font
var _accent_color: Color = Color(0.10, 0.92, 1.0)
var _is_touch: bool = false

var _source_mode: String = "live"  # "live" or "seq"
var _bit_depth: int = 16           # 16 or 24
var _include_midi: bool = true
var _selected_stems: Dictionary = {
	"lead": true,
	"bass": true,
	"drums": true,
	"pads": true,
}

var _has_live: bool = false
var _live_dur: float = 0.0
var _has_seq: bool = false
var _seq_bars: int = 2
var _bpm: int = 118
var _stem_peaks: Dictionary = {}
var _busy: bool = false

var _backdrop: ColorRect
var _center_box: CenterContainer
var _card_panel: PanelContainer
var _title_label: Label
var _close_btn: Button
var _src_live_btn: Button
var _src_seq_btn: Button
var _fmt_16_btn: Button
var _fmt_24_btn: Button
var _source_info_label: Label
var _stem_checks: Dictionary = {}      # stem_id -> CheckBox
var _stem_badges: Dictionary = {}      # stem_id -> Label
var _stem_cards: Dictionary = {}       # stem_id -> PanelContainer
var _all_toggle_btn: Button
var _midi_check: CheckBox
var _progress_bar: ProgressBar
var _status_label: Label
var _export_btn: Button


func _init() -> void:
	layer = 20
	visible = false


func setup(font_bold: Font, font_reg: Font, font_mono: Font, accent: Color) -> void:
	_font_bold = font_bold
	_font_reg = font_reg
	_font_mono = font_mono
	_accent_color = accent
	_is_touch = DisplayServer.is_touchscreen_available()
	_build_ui()


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.015, 0.022, 0.055, 0.78)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if _busy:
			return
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_modal()
		elif ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			close_modal()
	)
	add_child(_backdrop)

	var margin_root := MarginContainer.new()
	margin_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin_root.add_theme_constant_override("margin_left", 20)
	margin_root.add_theme_constant_override("margin_right", 20)
	margin_root.add_theme_constant_override("margin_top", 16)
	margin_root.add_theme_constant_override("margin_bottom", 16)
	add_child(margin_root)

	_center_box = CenterContainer.new()
	_center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin_root.add_child(_center_box)

	_card_panel = PanelContainer.new()
	_card_panel.custom_minimum_size = Vector2(560 if not _is_touch else 620, 0)
	_card_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_card_style()
	_center_box.add_child(_card_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	_card_panel.add_child(main_vbox)

	# --- Header Row ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	main_vbox.add_child(header)

	_title_label = Label.new()
	_title_label.text = "STEM MULTITRACK EXPORT (.WAV)"
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_override("font", _font_bold)
	_title_label.add_theme_font_size_override("font_size", 21 if _is_touch else 18)
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0))
	header.add_child(_title_label)

	_close_btn = Button.new()
	_close_btn.text = "X"
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.custom_minimum_size = Vector2(40 if _is_touch else 32, 36 if _is_touch else 28)
	_close_btn.add_theme_font_override("font", _font_bold)
	_close_btn.add_theme_font_size_override("font_size", 15 if _is_touch else 13)
	_style_pill(_close_btn, Color(1.0, 0.34, 0.44), false)
	_close_btn.pressed.connect(close_modal)
	header.add_child(_close_btn)

	# --- Source & Format Row ---
	var cfg_row := HBoxContainer.new()
	cfg_row.add_theme_constant_override("separation", 6)
	cfg_row.alignment = BoxContainer.ALIGNMENT_CENTER
	main_vbox.add_child(cfg_row)

	var src_lbl := Label.new()
	src_lbl.text = "SOURCE"
	src_lbl.add_theme_font_override("font", _font_bold)
	src_lbl.add_theme_font_size_override("font_size", 13 if _is_touch else 11)
	src_lbl.add_theme_color_override("font_color", Color(0.68, 0.84, 0.96))
	cfg_row.add_child(src_lbl)

	_src_live_btn = _make_option_pill("LIVE TAKE", func() -> void:
		_source_mode = "live"
		_refresh_view()
	)
	cfg_row.add_child(_src_live_btn)

	_src_seq_btn = _make_option_pill("SEQ LOOP", func() -> void:
		_source_mode = "seq"
		_refresh_view()
	)
	cfg_row.add_child(_src_seq_btn)

	var cfg_spacer := Control.new()
	cfg_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cfg_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cfg_row.add_child(cfg_spacer)

	var fmt_lbl := Label.new()
	fmt_lbl.text = "WAV"
	fmt_lbl.add_theme_font_override("font", _font_bold)
	fmt_lbl.add_theme_font_size_override("font_size", 13 if _is_touch else 11)
	fmt_lbl.add_theme_color_override("font_color", Color(0.68, 0.84, 0.96))
	cfg_row.add_child(fmt_lbl)

	_fmt_16_btn = _make_option_pill("48k 16-BIT", func() -> void:
		_bit_depth = 16
		_refresh_view()
	)
	cfg_row.add_child(_fmt_16_btn)

	_fmt_24_btn = _make_option_pill("48k 24-BIT", func() -> void:
		_bit_depth = 24
		_refresh_view()
	)
	cfg_row.add_child(_fmt_24_btn)

	_source_info_label = Label.new()
	_source_info_label.text = ""
	_source_info_label.add_theme_font_override("font", _font_mono)
	_source_info_label.add_theme_font_size_override("font_size", 13 if _is_touch else 11)
	_source_info_label.add_theme_color_override("font_color", Color(0.72, 0.90, 1.0, 0.92))
	main_vbox.add_child(_source_info_label)

	# --- 4 Stem Selection Cards (2x2 Grid) ---
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	main_vbox.add_child(grid)

	for sid in StemExporter.STEM_IDS:
		var col: Color = StemExporter.STEM_COLORS[sid]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_stem_card(card, col, true)
		grid.add_child(card)
		_stem_cards[sid] = card

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 3)
		card.add_child(cv)

		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 6)
		cv.add_child(top_r)

		var cb := CheckBox.new()
		cb.text = str(StemExporter.STEM_NAMES[sid])
		cb.button_pressed = true
		cb.focus_mode = Control.FOCUS_NONE
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.add_theme_font_override("font", _font_bold)
		cb.add_theme_font_size_override("font_size", 16 if _is_touch else 13)
		cb.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0))
		cb.add_theme_color_override("font_pressed_color", col)
		cb.add_theme_color_override("font_hover_color", col)
		var captured_sid: String = str(sid)
		cb.toggled.connect(func(pressed: bool) -> void:
			_selected_stems[captured_sid] = pressed
			_refresh_view()
		)
		top_r.add_child(cb)
		_stem_checks[sid] = cb

		var badge := Label.new()
		badge.text = "READY"
		badge.add_theme_font_override("font", _font_mono)
		badge.add_theme_font_size_override("font_size", 11 if _is_touch else 10)
		badge.add_theme_color_override("font_color", col)
		top_r.add_child(badge)
		_stem_badges[sid] = badge

		var sub := Label.new()
		sub.text = str(StemExporter.STEM_SUBTITLES[sid])
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.add_theme_font_override("font", _font_reg)
		sub.add_theme_font_size_override("font_size", 12 if _is_touch else 11)
		sub.add_theme_color_override("font_color", Color(0.70, 0.80, 0.90, 0.88))
		cv.add_child(sub)

	# --- Options & Actions Row ---
	var opt_row := HBoxContainer.new()
	opt_row.add_theme_constant_override("separation", 8)
	opt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	main_vbox.add_child(opt_row)

	_all_toggle_btn = _make_option_pill("ALL STEMS", _on_toggle_all_stems)
	opt_row.add_child(_all_toggle_btn)

	_midi_check = CheckBox.new()
	_midi_check.text = "INCLUDE MIDI (.mid)"
	_midi_check.button_pressed = true
	_midi_check.focus_mode = Control.FOCUS_NONE
	_midi_check.add_theme_font_override("font", _font_bold)
	_midi_check.add_theme_font_size_override("font_size", 14 if _is_touch else 12)
	_midi_check.add_theme_color_override("font_color", Color(0.84, 0.95, 1.0))
	_midi_check.toggled.connect(func(pressed: bool) -> void:
		_include_midi = pressed
		_refresh_view()
	)
	opt_row.add_child(_midi_check)

	var opt_spacer := Control.new()
	opt_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	opt_row.add_child(opt_spacer)

	_export_btn = Button.new()
	_export_btn.text = "EXPORT WAV STEMS"
	_export_btn.focus_mode = Control.FOCUS_NONE
	_export_btn.custom_minimum_size = Vector2(186 if _is_touch else 166, 42 if _is_touch else 34)
	_export_btn.add_theme_font_override("font", _font_bold)
	_export_btn.add_theme_font_size_override("font_size", 15 if _is_touch else 13)
	_export_btn.pressed.connect(_on_export_pressed)
	opt_row.add_child(_export_btn)

	# --- Progress Bar & Status ---
	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 8)
	_progress_bar.visible = false
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.06, 0.10, 0.18, 0.95)
	pb_bg.set_corner_radius_all(4)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = _accent_color
	pb_fill.set_corner_radius_all(4)
	_progress_bar.add_theme_stylebox_override("background", pb_bg)
	_progress_bar.add_theme_stylebox_override("fill", pb_fill)
	main_vbox.add_child(_progress_bar)

	_status_label = Label.new()
	_status_label.text = "Choose stems and click EXPORT WAV STEMS to save separate stereo .wav files."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_override("font", _font_reg)
	_status_label.add_theme_font_size_override("font_size", 13 if _is_touch else 11)
	_status_label.add_theme_color_override("font_color", Color(0.72, 0.86, 0.96, 0.92))
	main_vbox.add_child(_status_label)


func _make_option_pill(lbl: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = lbl
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0, 34 if _is_touch else 26)
	btn.add_theme_font_override("font", _font_bold)
	btn.add_theme_font_size_override("font_size", 13 if _is_touch else 11)
	btn.pressed.connect(cb)
	return btn


func _apply_card_style() -> void:
	if _card_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.032, 0.052, 0.112, 0.96)
	sb.border_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.68)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 18
	_card_panel.add_theme_stylebox_override("panel", sb)


func _style_stem_card(card: PanelContainer, col: Color, selected: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col.r * 0.10 + 0.03, col.g * 0.10 + 0.04, col.b * 0.12 + 0.08, 0.92 if selected else 0.55)
	sb.border_color = Color(col.r, col.g, col.b, 0.78 if selected else 0.22)
	sb.set_border_width_all(2 if selected else 1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)


func _style_pill(btn: Button, col: Color, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(col.r, col.g, col.b, 0.92)
		sb.border_color = Color(1.0, 1.0, 1.0, 0.72)
		btn.add_theme_color_override("font_color", Color(0.03, 0.05, 0.10))
		btn.add_theme_color_override("font_hover_color", Color(0.03, 0.05, 0.10))
	else:
		sb.bg_color = Color(0.07, 0.11, 0.21, 0.90)
		sb.border_color = Color(col.r, col.g, col.b, 0.45)
		btn.add_theme_color_override("font_color", Color(0.86, 0.94, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)


func open_modal(
	preferred_source: String,
	has_live: bool,
	live_dur: float,
	has_seq: bool,
	seq_bars: int,
	bpm: int,
	stem_peaks: Dictionary,
	accent: Color
) -> void:
	_accent_color = accent
	_has_live = has_live
	_live_dur = live_dur
	_has_seq = has_seq
	_seq_bars = seq_bars
	_bpm = bpm
	_stem_peaks = stem_peaks.duplicate()
	_busy = false

	if preferred_source == "seq" and has_seq:
		_source_mode = "seq"
	elif preferred_source == "live" and has_live:
		_source_mode = "live"
	elif has_live:
		_source_mode = "live"
	elif has_seq:
		_source_mode = "seq"
	else:
		_source_mode = preferred_source

	_apply_card_style()
	_progress_bar.visible = false
	_progress_bar.value = 0.0
	_status_label.text = "Select stems below to render clean 48kHz stereo .wav multitracks."
	_status_label.add_theme_color_override("font_color", Color(0.72, 0.86, 0.96, 0.92))
	_refresh_view()
	visible = true


func close_modal() -> void:
	if _busy:
		return
	if visible:
		visible = false
		closed.emit()


func set_progress(current_idx: int, total_count: int, msg: String) -> void:
	_busy = current_idx < total_count
	_progress_bar.visible = true
	_progress_bar.value = (float(current_idx) / float(maxi(total_count, 1))) * 100.0
	_status_label.text = msg
	_status_label.add_theme_color_override("font_color", Color(0.24, 1.0, 0.80))
	_export_btn.disabled = _busy
	_close_btn.disabled = _busy


func show_export_result(ok: bool, msg: String) -> void:
	_busy = false
	_export_btn.disabled = false
	_close_btn.disabled = false
	_progress_bar.visible = ok
	if ok:
		_progress_bar.value = 100.0
		_status_label.add_theme_color_override("font_color", Color(0.24, 1.0, 0.78))
	else:
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.70, 0.30))
	_status_label.text = msg
	_refresh_view()


func _get_selected_stem_ids() -> Array[String]:
	var ids: Array[String] = []
	for sid in StemExporter.STEM_IDS:
		if bool(_selected_stems.get(sid, false)):
			ids.append(sid)
	return ids


func _on_toggle_all_stems() -> void:
	var all_on := _get_selected_stem_ids().size() == StemExporter.STEM_IDS.size()
	var next_v := not all_on
	for sid in StemExporter.STEM_IDS:
		_selected_stems[sid] = next_v
		if _stem_checks.has(sid):
			(_stem_checks[sid] as CheckBox).set_pressed_no_signal(next_v)
	_refresh_view()


func _on_export_pressed() -> void:
	if _busy:
		return
	var ids := _get_selected_stem_ids()
	if ids.is_empty() and not _include_midi:
		show_export_result(false, "Select at least one stem or MIDI to export.")
		return
	export_requested.emit(_source_mode, ids, _bit_depth, _include_midi)


func _refresh_view() -> void:
	_style_pill(_src_live_btn, _accent_color, _source_mode == "live")
	_style_pill(_src_seq_btn, _accent_color, _source_mode == "seq")
	_style_pill(_fmt_16_btn, Color(0.24, 1.0, 0.76), _bit_depth == 16)
	_style_pill(_fmt_24_btn, Color(0.24, 1.0, 0.76), _bit_depth == 24)

	var sel_ids := _get_selected_stem_ids()
	var all_on := sel_ids.size() == StemExporter.STEM_IDS.size()
	_all_toggle_btn.text = "CLEAR ALL" if all_on else "ALL STEMS"
	_style_pill(_all_toggle_btn, _accent_color, all_on)

	var source_ready := (_source_mode == "live" and _has_live) or (_source_mode == "seq" and _has_seq)
	if _source_mode == "live":
		if _has_live:
			var secs := int(floor(_live_dur))
			_source_info_label.text = "LIVE RECORDING READY · %d:%02d @ %d BPM · 48kHz %d-BIT STEREO" % [secs / 60, secs % 60, _bpm, _bit_depth]
		else:
			_source_info_label.text = "NO LIVE RECORDING YET — Press MIDI REC (F9) to capture live stems, or switch to SEQ LOOP."
	else:
		if _has_seq:
			_source_info_label.text = "SEQ LOOP READY · %d BARS @ %d BPM · 48kHz %d-BIT STEREO" % [_seq_bars, _bpm, _bit_depth]
		else:
			_source_info_label.text = "NO SEQ STEPS YET — Paint steps or click GROOVE in the SEQ tab, or switch to LIVE TAKE."

	for sid in StemExporter.STEM_IDS:
		var col: Color = StemExporter.STEM_COLORS[sid]
		var is_sel := bool(_selected_stems.get(sid, false))
		_style_stem_card(_stem_cards[sid] as PanelContainer, col, is_sel)
		var badge: Label = _stem_badges[sid] as Label
		if _source_mode == "live":
			var pk := float(_stem_peaks.get(sid, 0.0))
			if pk > 0.002:
				badge.text = "SIGNAL %.0f%%" % clampf(pk * 100.0, 1.0, 100.0)
				badge.add_theme_color_override("font_color", col)
			else:
				badge.text = "SILENT"
				badge.add_theme_color_override("font_color", Color(0.50, 0.58, 0.68))
		else:
			badge.text = "SEQ RENDER" if _has_seq else "EMPTY"
			badge.add_theme_color_override("font_color", col if _has_seq else Color(0.50, 0.58, 0.68))

	var file_cnt := sel_ids.size() + (1 if _include_midi else 0)
	_export_btn.text = "EXPORT (%d FILES)" % file_cnt if file_cnt > 0 else "SELECT STEMS"
	_export_btn.disabled = _busy or (not source_ready) or file_cnt == 0
	_style_pill(_export_btn, Color(0.18, 1.0, 0.74), source_ready and file_cnt > 0)
