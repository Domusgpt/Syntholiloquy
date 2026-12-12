class_name MidiInputPanel
extends CanvasLayer

## Sleek floating glassmorphic MIDI Input Drawer for Neon Wave Synth.
## Non-blocking & draggable so musicians can play external MIDI keyboards/controllers
## while configuring device selection, MIDI channel filter, velocity curve, pitch bend
## range, and watching the live incoming MIDI activity & CC mapping monitor.

signal closed
signal scan_requested
signal panic_requested

const COLOR_READY := Color(0.10, 1.0, 0.72)
const COLOR_WARN := Color(1.0, 0.68, 0.16)
const COLOR_ERR := Color(1.0, 0.28, 0.44)
const COLOR_IDLE := Color(0.36, 0.50, 0.72)

var _root: Control
var _panel: PanelContainer
var _panel_sb: StyleBoxFlat
var _header_hbox: HBoxContainer
var _title_lbl: Label
var _status_badge: Label
var _scan_btn: Button
var _panic_btn: Button
var _close_btn: Button

var _device_lbl: Label
var _device_option: OptionButton
var _ch_lbl: Label
var _ch_option: OptionButton
var _vel_btn: Button
var _pb_btn: Button

var _monitor_box: PanelContainer
var _monitor_sb: StyleBoxFlat
var _led_dot: Label
var _activity_lbl: Label
var _notes_badge: Label
var _sus_badge: Label

var _cc_pills: Dictionary = {}  # key -> { "panel": PanelContainer, "sb": StyleBoxFlat, "lbl": Label }
var _hint_lbl: Label

var _midi_mgr: MidiInputManager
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

var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _user_repositioned: bool = false
var _suppress_option_signals: bool = false
var _last_activity_txt: String = ""
var _last_notes_txt: String = ""

var _btn_off_sb: StyleBoxFlat
var _btn_hover_sb: StyleBoxFlat
var _btn_active_sb: StyleBoxFlat
var _btn_panic_sb: StyleBoxFlat
var _btn_close_sb: StyleBoxFlat
var _opt_sb: StyleBoxFlat
var _popup_sb: StyleBoxFlat


func _ready() -> void:
	layer = 12
	visible = false

	_root = Control.new()
	_root.name = "MidiOverlayRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_panel = PanelContainer.new()
	_panel.name = "MidiInputPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_panel)

	_panel_sb = StyleBoxFlat.new()
	_panel_sb.bg_color = Color(0.024, 0.034, 0.082, 0.95)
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
	_btn_hover_sb = _make_btn_style(Color(0.11, 0.16, 0.28, 0.96), Color(0.45, 0.85, 1.0, 0.85))
	_btn_active_sb = _make_btn_style(Color(0.08, 0.28, 0.34, 0.96), Color(0.12, 1.0, 0.76, 0.92))
	_btn_panic_sb = _make_btn_style(Color(0.20, 0.09, 0.06, 0.92), Color(1.0, 0.56, 0.18, 0.72))
	_btn_close_sb = _make_btn_style(Color(0.18, 0.06, 0.12, 0.92), Color(1.0, 0.30, 0.52, 0.65))
	_opt_sb = _make_btn_style(Color(0.045, 0.068, 0.14, 0.96), Color(0.26, 0.52, 0.80, 0.65))
	_popup_sb = StyleBoxFlat.new()
	_popup_sb.bg_color = Color(0.03, 0.045, 0.10, 0.98)
	_popup_sb.border_color = Color(0.18, 0.82, 1.0, 0.65)
	_popup_sb.set_border_width_all(1)
	_popup_sb.set_corner_radius_all(8)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	_panel.add_child(vbox)

	# 1. Header Row (draggable)
	_header_hbox = HBoxContainer.new()
	_header_hbox.add_theme_constant_override("separation", 6)
	_header_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_header_hbox.mouse_filter = Control.MOUSE_FILTER_STOP
	_header_hbox.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_header_hbox.gui_input.connect(_on_header_gui_input)
	vbox.add_child(_header_hbox)

	_title_lbl = Label.new()
	_title_lbl.text = "MIDI INPUT"
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_hbox.add_child(_title_lbl)

	_status_badge = Label.new()
	_status_badge.text = "IDLE"
	_status_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_hbox.add_child(_status_badge)

	var hdr_spacer := Control.new()
	hdr_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_hbox.add_child(hdr_spacer)

	_scan_btn = Button.new()
	_scan_btn.focus_mode = Control.FOCUS_NONE
	_scan_btn.text = "SCAN"
	_scan_btn.tooltip_text = "Request Web MIDI Access / Refresh Connected Devices"
	_scan_btn.pressed.connect(func() -> void:
		scan_requested.emit()
	)
	_header_hbox.add_child(_scan_btn)

	_panic_btn = Button.new()
	_panic_btn.focus_mode = Control.FOCUS_NONE
	_panic_btn.text = "PANIC"
	_panic_btn.tooltip_text = "All Notes Off (CC123) — Release Stuck Notes & Reset Modulators"
	_panic_btn.pressed.connect(func() -> void:
		panic_requested.emit()
	)
	_header_hbox.add_child(_panic_btn)

	_close_btn = Button.new()
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.text = "X"
	_close_btn.tooltip_text = "Close MIDI Input Drawer (F7)"
	_close_btn.pressed.connect(func() -> void:
		set_open(false)
		closed.emit()
	)
	_header_hbox.add_child(_close_btn)

	# 2. Device Selector Row
	var dev_row := HBoxContainer.new()
	dev_row.add_theme_constant_override("separation", 6)
	vbox.add_child(dev_row)

	_device_lbl = Label.new()
	_device_lbl.text = "DEVICE"
	dev_row.add_child(_device_lbl)

	_device_option = OptionButton.new()
	_device_option.focus_mode = Control.FOCUS_NONE
	_device_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_device_option.custom_minimum_size = Vector2(220.0, 26.0)
	_device_option.fit_to_longest_item = false
	_device_option.tooltip_text = "Select All Connected MIDI Inputs or a Specific Hardware Controller"
	_device_option.item_selected.connect(_on_device_selected)
	dev_row.add_child(_device_option)

	# 3. Channel Filter, Velocity Curve & Pitch Bend Range Row
	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 6)
	vbox.add_child(ctrl_row)

	_ch_lbl = Label.new()
	_ch_lbl.text = "CH"
	ctrl_row.add_child(_ch_lbl)

	_ch_option = OptionButton.new()
	_ch_option.focus_mode = Control.FOCUS_NONE
	_ch_option.custom_minimum_size = Vector2(86.0, 26.0)
	_ch_option.tooltip_text = "Filter Incoming MIDI Channel (ALL or 1-16)"
	_ch_option.add_item("ALL (1-16)", 0)
	for ch in range(1, 17):
		_ch_option.add_item("CH %d" % ch, ch)
	_ch_option.select(0)
	_ch_option.item_selected.connect(_on_channel_selected)
	ctrl_row.add_child(_ch_option)

	_vel_btn = Button.new()
	_vel_btn.focus_mode = Control.FOCUS_NONE
	_vel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vel_btn.text = "VEL: LINEAR"
	_vel_btn.tooltip_text = "Cycle MIDI Velocity Sensitivity Curve (Linear / Soft / Hard / Fixed)"
	_vel_btn.pressed.connect(func() -> void:
		if _midi_mgr != null:
			_midi_mgr.cycle_velocity_curve()
	)
	ctrl_row.add_child(_vel_btn)

	_pb_btn = Button.new()
	_pb_btn.focus_mode = Control.FOCUS_NONE
	_pb_btn.text = "PB: ±2st"
	_pb_btn.tooltip_text = "Cycle MIDI Pitch Bend Range (±2 / ±7 / ±12 Semitones)"
	_pb_btn.pressed.connect(func() -> void:
		if _midi_mgr != null:
			_midi_mgr.cycle_pitch_bend_range()
	)
	ctrl_row.add_child(_pb_btn)

	# 4. Live Incoming MIDI Activity Monitor
	_monitor_box = PanelContainer.new()
	_monitor_sb = StyleBoxFlat.new()
	_monitor_sb.bg_color = Color(0.018, 0.026, 0.062, 0.96)
	_monitor_sb.border_color = Color(0.22, 0.36, 0.58, 0.55)
	_monitor_sb.set_border_width_all(1)
	_monitor_sb.set_corner_radius_all(8)
	_monitor_sb.content_margin_left = 8.0
	_monitor_sb.content_margin_right = 8.0
	_monitor_sb.content_margin_top = 5.0
	_monitor_sb.content_margin_bottom = 5.0
	_monitor_box.add_theme_stylebox_override("panel", _monitor_sb)
	vbox.add_child(_monitor_box)

	var mon_hbox := HBoxContainer.new()
	mon_hbox.add_theme_constant_override("separation", 6)
	_monitor_box.add_child(mon_hbox)

	_led_dot = Label.new()
	_led_dot.text = "●"
	mon_hbox.add_child(_led_dot)

	_activity_lbl = Label.new()
	_activity_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_activity_lbl.text = "WAITING FOR MIDI INPUT..."
	_activity_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mon_hbox.add_child(_activity_lbl)

	_notes_badge = Label.new()
	_notes_badge.text = "0N"
	mon_hbox.add_child(_notes_badge)

	_sus_badge = Label.new()
	_sus_badge.text = "SUS"
	mon_hbox.add_child(_sus_badge)

	# 5. Live Supported CC Mapping Readout Row
	var cc_row := HBoxContainer.new()
	cc_row.add_theme_constant_override("separation", 4)
	cc_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(cc_row)

	var cc_specs: Array[Array] = [
		["cc1", "CC1 MOD 0%"],
		["cc64", "CC64 SUS"],
		["cc74", "CC74 CUT"],
		["cc71", "CC71 RES"],
		["pb", "PB 0.0st"],
	]
	for spec in cc_specs:
		var p_key: String = str(spec[0])
		var p_txt: String = str(spec[1])
		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var psb := StyleBoxFlat.new()
		psb.bg_color = Color(0.05, 0.075, 0.15, 0.90)
		psb.border_color = Color(0.24, 0.36, 0.56, 0.45)
		psb.set_border_width_all(1)
		psb.set_corner_radius_all(6)
		psb.content_margin_left = 5.0
		psb.content_margin_right = 5.0
		psb.content_margin_top = 3.0
		psb.content_margin_bottom = 3.0
		pill.add_theme_stylebox_override("panel", psb)
		var plbl := Label.new()
		plbl.text = p_txt
		plbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pill.add_child(plbl)
		cc_row.add_child(pill)
		_cc_pills[p_key] = {"panel": pill, "sb": psb, "lbl": plbl}

	# 6. Status / Fallback Feedback Line
	_hint_lbl = Label.new()
	_hint_lbl.text = "Connect a USB or Bluetooth MIDI keyboard to play live, feed ARP chords, or trigger/transpose SEQ."
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_lbl.custom_minimum_size = Vector2(400.0, 0.0)
	vbox.add_child(_hint_lbl)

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


func setup(midi_mgr: MidiInputManager, bold_font: Font, reg_font: Font, mono_font: Font, accent: Color) -> void:
	_midi_mgr = midi_mgr
	_font_bold = bold_font
	_font_reg = reg_font
	_font_mono = mono_font
	_primary_col = accent
	_apply_styles()
	refresh_from_manager()


func set_palette(primary: Color, secondary: Color, tertiary: Color) -> void:
	_primary_col = primary
	_secondary_col = secondary
	_tertiary_col = tertiary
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


func is_open() -> bool:
	return _is_open


func set_open(open_state: bool) -> void:
	_is_open = open_state
	visible = _is_open
	if _is_open:
		refresh_from_manager()
		_apply_styles()
		call_deferred("_reposition_panel")


func toggle_open() -> void:
	set_open(not _is_open)


func refresh_from_manager() -> void:
	if _midi_mgr == null:
		return

	# Rebuild device dropdown preserving selection
	_suppress_option_signals = true
	_device_option.clear()
	var dev_count := _midi_mgr.devices.size()
	var all_lbl := "All Devices (%d connected)" % dev_count if dev_count > 0 else "All Devices (None Detected)"
	_device_option.add_item(all_lbl, 0)
	_device_option.set_item_metadata(0, "")
	var sel_idx := 0
	for i in range(dev_count):
		var d: Dictionary = _midi_mgr.devices[i]
		var d_id := str(d.get("id", ""))
		var d_name := str(d.get("name", "MIDI Input"))
		var d_man := str(d.get("manufacturer", ""))
		var full_lbl := ("%s (%s)" % [d_name, d_man]) if (not d_man.is_empty() and not d_name.contains(d_man)) else d_name
		var item_idx := i + 1
		_device_option.add_item(full_lbl, item_idx)
		_device_option.set_item_metadata(item_idx, d_id)
		if d_id == _midi_mgr.selected_device_id:
			sel_idx = item_idx
	_device_option.select(sel_idx)

	# Sync channel filter
	var ch_idx := _ch_option.get_item_index(_midi_mgr.channel_filter)
	if ch_idx >= 0 and _ch_option.selected != ch_idx:
		_ch_option.select(ch_idx)
	_suppress_option_signals = false

	# Sync velocity curve & pitch bend range buttons
	var vc_name: String = MidiInputManager.VELOCITY_CURVE_NAMES[clampi(_midi_mgr.velocity_curve, 0, MidiInputManager.VELOCITY_CURVE_NAMES.size() - 1)]
	_vel_btn.text = "VEL: %s" % vc_name
	_pb_btn.text = "PB: ±%dst" % int(round(_midi_mgr.pitch_bend_range))

	# Status badge & message
	_status_badge.text = _midi_mgr.get_status_badge_text()
	var st_col := COLOR_IDLE
	match _midi_mgr.status:
		MidiInputManager.Status.READY:
			st_col = COLOR_READY
		MidiInputManager.Status.REQUESTING, MidiInputManager.Status.NO_DEVICES:
			st_col = COLOR_WARN
		MidiInputManager.Status.DENIED, MidiInputManager.Status.UNAVAILABLE:
			st_col = COLOR_ERR
	_status_badge.add_theme_color_override("font_color", st_col)
	_hint_lbl.text = _midi_mgr.status_message
	var hint_col := COLOR_ERR.lerp(Color.WHITE, 0.25) if (_midi_mgr.status == MidiInputManager.Status.DENIED or _midi_mgr.status == MidiInputManager.Status.UNAVAILABLE) else Color(0.66, 0.80, 0.94, 0.82)
	_hint_lbl.add_theme_color_override("font_color", hint_col)
	update_live_monitor()


func update_live_monitor() -> void:
	if _midi_mgr == null or not _is_open:
		return

	var flash := _midi_mgr.activity_flash
	var connected := _midi_mgr.is_connected_any()
	var led_col := COLOR_READY if connected else (COLOR_WARN if _midi_mgr.status == MidiInputManager.Status.NO_DEVICES else COLOR_ERR)
	if flash > 0.05:
		led_col = led_col.lerp(Color.WHITE, flash * 0.72)
	_led_dot.add_theme_color_override("font_color", Color(led_col.r, led_col.g, led_col.b, 0.45 + 0.55 * maxf(flash, 0.65 if connected else 0.2)))

	var mon_border := _primary_col.lerp(COLOR_READY, 0.45) if flash > 0.05 else Color(0.22, 0.36, 0.58)
	_monitor_sb.border_color = Color(mon_border.r, mon_border.g, mon_border.b, 0.48 + flash * 0.50)

	if _midi_mgr.last_message_text != _last_activity_txt:
		_last_activity_txt = _midi_mgr.last_message_text
		_activity_lbl.text = _last_activity_txt

	var n_txt := "%dN" % _midi_mgr.active_midi_note_count
	if n_txt != _last_notes_txt:
		_last_notes_txt = n_txt
		_notes_badge.text = n_txt
	_notes_badge.add_theme_color_override("font_color", COLOR_READY if _midi_mgr.active_midi_note_count > 0 else Color(0.55, 0.66, 0.80, 0.65))
	_sus_badge.add_theme_color_override("font_color", Color(1.0, 0.74, 0.20) if _midi_mgr.cc64_sustain else Color(0.42, 0.52, 0.66, 0.45))

	# Update live CC mapping pills
	_update_cc_pill("cc1", "CC1 MOD %d%%" % int(round(_midi_mgr.cc1_mod * 100.0)), _midi_mgr.cc1_mod > 0.02, _primary_col)
	_update_cc_pill("cc64", "CC64 %s" % ("HOLD" if _midi_mgr.cc64_sustain else "SUS"), _midi_mgr.cc64_sustain, COLOR_WARN)
	var cut_txt := ("CC74 %d%%" % int(round(_midi_mgr.cc74_cutoff * 100.0))) if _midi_mgr.cc74_cutoff >= 0.0 else "CC74 CUT"
	_update_cc_pill("cc74", cut_txt, _midi_mgr.cc74_cutoff >= 0.0, COLOR_READY)
	var res_txt := ("CC71 %d%%" % int(round(_midi_mgr.cc71_res * 100.0))) if _midi_mgr.cc71_res >= 0.0 else "CC71 RES"
	_update_cc_pill("cc71", res_txt, _midi_mgr.cc71_res >= 0.0, _tertiary_col)
	var pb_semi := _midi_mgr.pitch_bend_norm * _midi_mgr.pitch_bend_range
	_update_cc_pill("pb", "PB %+.1fst" % pb_semi if absf(pb_semi) > 0.04 else "PB 0.0st", absf(pb_semi) > 0.04, _secondary_col)


func _update_cc_pill(key: String, text_val: String, active: bool, col: Color) -> void:
	if not _cc_pills.has(key):
		return
	var entry: Dictionary = _cc_pills[key] as Dictionary
	var lbl := entry["lbl"] as Label
	var sb := entry["sb"] as StyleBoxFlat
	if lbl.text != text_val:
		lbl.text = text_val
	if active:
		sb.bg_color = Color(col.r * 0.16, col.g * 0.16, col.b * 0.16, 0.94)
		sb.border_color = Color(col.r, col.g, col.b, 0.85)
		lbl.add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.35))
	else:
		sb.bg_color = Color(0.05, 0.075, 0.15, 0.90)
		sb.border_color = Color(0.24, 0.36, 0.56, 0.45)
		lbl.add_theme_color_override("font_color", Color(0.62, 0.74, 0.88, 0.72))


func _on_device_selected(idx: int) -> void:
	if _suppress_option_signals or _midi_mgr == null:
		return
	var meta: Variant = _device_option.get_item_metadata(idx)
	_midi_mgr.set_selected_device(str(meta) if meta != null else "")


func _on_channel_selected(idx: int) -> void:
	if _suppress_option_signals or _midi_mgr == null:
		return
	var ch_id := _ch_option.get_item_id(idx)
	_midi_mgr.set_channel_filter(ch_id)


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


func _clamp_panel_pos(pos: Vector2) -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	var sz := _panel.get_combined_minimum_size()
	if _panel.size.x > sz.x:
		sz = _panel.size
	var max_x := maxf(8.0, vp.x - sz.x - 8.0)
	var max_y := maxf(8.0, vp.y - sz.y - 8.0)
	return Vector2(clampf(pos.x, 8.0, max_x), clampf(pos.y, 8.0, max_y))


func _reposition_panel() -> void:
	if not is_inside_tree() or _panel == null:
		return
	_panel.reset_size()
	var vp := get_viewport().get_visible_rect().size
	var sz := _panel.get_combined_minimum_size()
	if not _user_repositioned:
		# Dock cleanly near top-right below the TopPanel so it sits right under the MIDI IN button
		var x := clampf(vp.x - sz.x - 16.0, 12.0, maxf(12.0, vp.x - sz.x - 12.0))
		var y := clampf(_top_clearance + 8.0, 56.0, maxf(56.0, vp.y - sz.y - 16.0))
		_panel.position = Vector2(x, y)
	else:
		_panel.position = _clamp_panel_pos(_panel.position)


func _apply_styles() -> void:
	if _panel == null:
		return
	var fs := _font_scale
	var title_fs := int(round(13.0 * fs))
	var btn_fs := int(round(11.0 * fs))
	var lbl_fs := int(round(11.0 * fs))
	var mono_fs := int(round(10.5 * fs))
	var pill_fs := int(round(9.5 * fs))

	_panel_sb.border_color = Color(_primary_col.r, _primary_col.g, _primary_col.b, 0.72)
	_panel_sb.shadow_color = Color(_primary_col.r, _primary_col.g, _primary_col.b, 0.22)

	if _font_bold != null:
		_title_lbl.add_theme_font_override("font", _font_bold)
		_scan_btn.add_theme_font_override("font", _font_bold)
		_panic_btn.add_theme_font_override("font", _font_bold)
		_close_btn.add_theme_font_override("font", _font_bold)
		_vel_btn.add_theme_font_override("font", _font_bold)
		_pb_btn.add_theme_font_override("font", _font_bold)
		_device_lbl.add_theme_font_override("font", _font_bold)
		_ch_lbl.add_theme_font_override("font", _font_bold)
	if _font_mono != null:
		_status_badge.add_theme_font_override("font", _font_mono)
		_activity_lbl.add_theme_font_override("font", _font_mono)
		_notes_badge.add_theme_font_override("font", _font_mono)
		_sus_badge.add_theme_font_override("font", _font_mono)
		for k in _cc_pills:
			var plbl := (_cc_pills[k] as Dictionary)["lbl"] as Label
			plbl.add_theme_font_override("font", _font_mono)
	if _font_reg != null:
		_hint_lbl.add_theme_font_override("font", _font_reg)
		_device_option.add_theme_font_override("font", _font_reg)
		_ch_option.add_theme_font_override("font", _font_reg)

	_title_lbl.add_theme_font_size_override("font_size", title_fs)
	_title_lbl.add_theme_color_override("font_color", _primary_col.lerp(Color.WHITE, 0.35))
	_status_badge.add_theme_font_size_override("font_size", mono_fs)
	_device_lbl.add_theme_font_size_override("font_size", lbl_fs)
	_device_lbl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.94, 0.85))
	_ch_lbl.add_theme_font_size_override("font_size", lbl_fs)
	_ch_lbl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.94, 0.85))
	_activity_lbl.add_theme_font_size_override("font_size", mono_fs)
	_activity_lbl.add_theme_color_override("font_color", Color(0.88, 0.96, 1.0, 0.94))
	_notes_badge.add_theme_font_size_override("font_size", mono_fs)
	_sus_badge.add_theme_font_size_override("font_size", mono_fs)
	_hint_lbl.add_theme_font_size_override("font_size", int(round(10.5 * fs)))
	_hint_lbl.custom_minimum_size.x = round(410.0 * clampf(_ui_scale, 0.95, 1.25))

	for k in _cc_pills:
		var plbl := (_cc_pills[k] as Dictionary)["lbl"] as Label
		plbl.add_theme_font_size_override("font_size", pill_fs)

	var std_btns: Array[Button] = [_scan_btn, _vel_btn, _pb_btn]
	for b in std_btns:
		b.add_theme_font_size_override("font_size", btn_fs)
		b.add_theme_stylebox_override("normal", _btn_off_sb)
		b.add_theme_stylebox_override("hover", _btn_hover_sb)
		b.add_theme_stylebox_override("pressed", _btn_active_sb)
		b.add_theme_color_override("font_color", Color(0.86, 0.94, 1.0))

	_panic_btn.add_theme_font_size_override("font_size", btn_fs)
	_panic_btn.add_theme_stylebox_override("normal", _btn_panic_sb)
	_panic_btn.add_theme_stylebox_override("hover", _btn_hover_sb)
	_panic_btn.add_theme_stylebox_override("pressed", _btn_panic_sb)
	_panic_btn.add_theme_color_override("font_color", Color(1.0, 0.82, 0.56))

	_close_btn.add_theme_font_size_override("font_size", btn_fs)
	_close_btn.add_theme_stylebox_override("normal", _btn_close_sb)
	_close_btn.add_theme_stylebox_override("hover", _btn_hover_sb)
	_close_btn.add_theme_stylebox_override("pressed", _btn_close_sb)
	_close_btn.add_theme_color_override("font_color", Color(1.0, 0.74, 0.82))

	var opt_btns: Array[OptionButton] = [_device_option, _ch_option]
	for opt in opt_btns:
		opt.add_theme_font_size_override("font_size", btn_fs)
		opt.add_theme_stylebox_override("normal", _opt_sb)
		opt.add_theme_stylebox_override("hover", _btn_hover_sb)
		opt.add_theme_stylebox_override("pressed", _btn_hover_sb)
		opt.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
		var pop: PopupMenu = opt.get_popup()
		if pop != null:
			pop.add_theme_stylebox_override("panel", _popup_sb)
			pop.add_theme_font_size_override("font_size", btn_fs)
