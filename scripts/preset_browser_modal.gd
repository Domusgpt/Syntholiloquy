class_name PresetBrowserModal
extends CanvasLayer

signal preset_selected(bank_idx: int)
signal save_preset_requested(preset_name: String, category: String)
signal delete_user_preset_requested(preset_id: String)
signal favorite_toggled(preset_id: String)
signal audition_requested
signal mutate_requested
signal closed

const FILTER_TABS := [
	"ALL",
	"FAVORITES",
	"USER",
	"BASS",
	"LEAD",
	"PAD",
	"PLUCK & HARP",
	"KEYS & CHORD",
	"ARP & SEQ",
	"AMBIENT & SPACE",
	"GLITCH & FX",
]

var _all_presets: Array[Dictionary] = []
var _favorite_ids: Dictionary = {}  # preset_id -> true
var _active_bank_idx: int = -1
var _active_category: String = "ALL"
var _search_query: String = ""
var _accent_color: Color = Color(0.10, 0.92, 1.0)
var _font_bold: Font
var _font_reg: Font
var _font_mono: Font
var _is_touch: bool = false

var _backdrop: ColorRect
var _margin_root: MarginContainer
var _card_panel: PanelContainer
var _title_label: Label
var _count_label: Label
var _audition_btn: Button
var _random_btn: Button
var _mutate_btn: Button
var _close_btn: Button
var _search_edit: LineEdit
var _tab_flow: HFlowContainer
var _tab_buttons: Dictionary = {}  # category -> Button
var _scroll: ScrollContainer
var _grid: GridContainer
var _empty_label: Label
var _name_input: LineEdit
var _cat_option: OptionButton
var _save_btn: Button
var _status_label: Label
var _status_timer: float = 0.0
var _filtered_indices: Array[int] = []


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
	# Full-screen dim backdrop (clicking outside closes modal)
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.015, 0.022, 0.055, 0.80)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_modal()
		elif ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			close_modal()
	)
	add_child(_backdrop)

	_margin_root = MarginContainer.new()
	_margin_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin_root.add_theme_constant_override("margin_left", 28)
	_margin_root.add_theme_constant_override("margin_right", 28)
	_margin_root.add_theme_constant_override("margin_top", 20)
	_margin_root.add_theme_constant_override("margin_bottom", 20)
	add_child(_margin_root)

	_card_panel = PanelContainer.new()
	_card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_card_panel_style()
	_margin_root.add_child(_card_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 9)
	_card_panel.add_child(main_vbox)

	# --- Header Row ---
	var header_hbox := HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 8)
	header_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	main_vbox.add_child(header_hbox)

	_title_label = Label.new()
	_title_label.text = "PRESET SOUND BANK"
	_title_label.add_theme_font_override("font", _font_bold)
	_title_label.add_theme_font_size_override("font_size", 22 if _is_touch else 19)
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0))
	header_hbox.add_child(_title_label)

	_count_label = Label.new()
	_count_label.text = "168 FACTORY · 0 USER"
	_count_label.add_theme_font_override("font", _font_mono)
	_count_label.add_theme_font_size_override("font_size", 14 if _is_touch else 11)
	_count_label.add_theme_color_override("font_color", Color(0.68, 0.88, 1.0, 0.90))
	header_hbox.add_child(_count_label)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search 160+ presets by name, tag, or vibe..."
	_search_edit.set_meta(&"text_entry_title", "SEARCH PRESETS")
	_search_edit.clear_button_enabled = true
	_search_edit.custom_minimum_size = Vector2(210, 38 if _is_touch else 30)
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.add_theme_font_override("font", _font_reg)
	_search_edit.add_theme_font_size_override("font_size", 15 if _is_touch else 13)
	_style_line_edit(_search_edit)
	_search_edit.text_changed.connect(func(new_text: String) -> void:
		_search_query = new_text.strip_edges().to_lower()
		_rebuild_preset_grid()
	)
	header_hbox.add_child(_search_edit)

	_audition_btn = Button.new()
	_audition_btn.text = "AUDITION"
	_audition_btn.tooltip_text = "Play a live musical preview chord with the active patch"
	_audition_btn.focus_mode = Control.FOCUS_NONE
	_audition_btn.custom_minimum_size = Vector2(92 if _is_touch else 78, 38 if _is_touch else 30)
	_audition_btn.add_theme_font_override("font", _font_bold)
	_audition_btn.add_theme_font_size_override("font_size", 14 if _is_touch else 11)
	_style_pill_button(_audition_btn, Color(0.14, 1.0, 0.78), false)
	_audition_btn.pressed.connect(func() -> void:
		audition_requested.emit()
	)
	header_hbox.add_child(_audition_btn)

	_random_btn = Button.new()
	_random_btn.text = "RANDOM"
	_random_btn.tooltip_text = "Load a random preset from the current filter"
	_random_btn.focus_mode = Control.FOCUS_NONE
	_random_btn.custom_minimum_size = Vector2(86 if _is_touch else 72, 38 if _is_touch else 30)
	_random_btn.add_theme_font_override("font", _font_bold)
	_random_btn.add_theme_font_size_override("font_size", 14 if _is_touch else 11)
	_style_pill_button(_random_btn, Color(0.72, 0.36, 1.0), false)
	_random_btn.pressed.connect(_on_random_pressed)
	header_hbox.add_child(_random_btn)

	_mutate_btn = Button.new()
	_mutate_btn.text = "MUTATE"
	_mutate_btn.tooltip_text = "Musically mutate current synth parameters for instant sound design"
	_mutate_btn.focus_mode = Control.FOCUS_NONE
	_mutate_btn.custom_minimum_size = Vector2(84 if _is_touch else 70, 38 if _is_touch else 30)
	_mutate_btn.add_theme_font_override("font", _font_bold)
	_mutate_btn.add_theme_font_size_override("font_size", 14 if _is_touch else 11)
	_style_pill_button(_mutate_btn, Color(1.0, 0.64, 0.16), false)
	_mutate_btn.pressed.connect(func() -> void:
		mutate_requested.emit()
		show_save_feedback("PATCH MUTATED · READY TO SAVE!")
	)
	header_hbox.add_child(_mutate_btn)

	_close_btn = Button.new()
	_close_btn.text = "CLOSE"
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.custom_minimum_size = Vector2(84 if _is_touch else 68, 38 if _is_touch else 30)
	_close_btn.add_theme_font_override("font", _font_bold)
	_close_btn.add_theme_font_size_override("font_size", 14 if _is_touch else 12)
	_style_pill_button(_close_btn, Color(1.0, 0.28, 0.44), false)
	_close_btn.pressed.connect(close_modal)
	header_hbox.add_child(_close_btn)

	# --- Category Filter Tabs ---
	_tab_flow = HFlowContainer.new()
	_tab_flow.add_theme_constant_override("h_separation", 6)
	_tab_flow.add_theme_constant_override("v_separation", 6)
	main_vbox.add_child(_tab_flow)

	for cat in FILTER_TABS:
		var btn := Button.new()
		btn.text = ("★ " + cat) if cat == "FAVORITES" else cat
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(0, 36 if _is_touch else 26)
		btn.add_theme_font_override("font", _font_bold)
		btn.add_theme_font_size_override("font_size", 13 if _is_touch else 11)
		var c_key: String = str(cat)
		btn.pressed.connect(func() -> void:
			_active_category = c_key
			_refresh_tab_styles()
			_rebuild_preset_grid()
		)
		_tab_flow.add_child(btn)
		_tab_buttons[c_key] = btn

	# --- Scrollable Preset Grid ---
	var grid_panel := PanelContainer.new()
	grid_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var gp_sb := StyleBoxFlat.new()
	gp_sb.bg_color = Color(0.025, 0.035, 0.08, 0.86)
	gp_sb.border_color = Color(0.24, 0.38, 0.62, 0.40)
	gp_sb.set_border_width_all(1)
	gp_sb.set_corner_radius_all(8)
	gp_sb.content_margin_left = 10
	gp_sb.content_margin_right = 10
	gp_sb.content_margin_top = 10
	gp_sb.content_margin_bottom = 10
	grid_panel.add_theme_stylebox_override("panel", gp_sb)
	main_vbox.add_child(grid_panel)

	var scroll_stack := VBoxContainer.new()
	scroll_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_panel.add_child(scroll_stack)

	_empty_label = Label.new()
	_empty_label.text = "No presets match your filter. Try another category, star your favorites, or save a custom patch below!"
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty_label.add_theme_font_override("font", _font_reg)
	_empty_label.add_theme_font_size_override("font_size", 16 if _is_touch else 14)
	_empty_label.add_theme_color_override("font_color", Color(0.66, 0.78, 0.94, 0.78))
	_empty_label.visible = false
	scroll_stack.add_child(_empty_label)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll_stack.add_child(_scroll)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_scroll.add_child(_grid)

	# --- Create & Save Custom Preset Footer ---
	var save_panel := PanelContainer.new()
	var sp_sb := StyleBoxFlat.new()
	sp_sb.bg_color = Color(0.035, 0.055, 0.12, 0.92)
	sp_sb.border_color = Color(0.32, 0.88, 0.62, 0.55)
	sp_sb.set_border_width_all(1)
	sp_sb.set_corner_radius_all(8)
	sp_sb.content_margin_left = 12
	sp_sb.content_margin_right = 12
	sp_sb.content_margin_top = 8
	sp_sb.content_margin_bottom = 8
	save_panel.add_theme_stylebox_override("panel", sp_sb)
	main_vbox.add_child(save_panel)

	var save_hbox := HBoxContainer.new()
	save_hbox.add_theme_constant_override("separation", 8)
	save_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	save_panel.add_child(save_hbox)

	var save_lbl := Label.new()
	save_lbl.text = "CREATE PATCH"
	save_lbl.add_theme_font_override("font", _font_bold)
	save_lbl.add_theme_font_size_override("font_size", 15 if _is_touch else 12)
	save_lbl.add_theme_color_override("font_color", Color(0.55, 1.0, 0.42))
	save_hbox.add_child(save_lbl)

	_name_input = LineEdit.new()
	_name_input.placeholder_text = "Enter custom preset name..."
	_name_input.set_meta(&"text_entry_title", "PRESET NAME")
	_name_input.set_meta(&"text_entry_action", "SAVE")
	_name_input.max_length = 30
	_name_input.clear_button_enabled = true
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.custom_minimum_size = Vector2(200, 38 if _is_touch else 30)
	_name_input.add_theme_font_override("font", _font_reg)
	_name_input.add_theme_font_size_override("font_size", 16 if _is_touch else 13)
	_style_line_edit(_name_input)
	_name_input.text_submitted.connect(func(_t: String) -> void:
		_on_save_pressed()
	)
	save_hbox.add_child(_name_input)

	_cat_option = OptionButton.new()
	_cat_option.focus_mode = Control.FOCUS_NONE
	_cat_option.custom_minimum_size = Vector2(168, 38 if _is_touch else 30)
	_cat_option.add_theme_font_override("font", _font_bold)
	_cat_option.add_theme_font_size_override("font_size", 14 if _is_touch else 11)
	_cat_option.add_item("USER", 0)
	for i in range(PresetBankData.CATEGORIES.size()):
		_cat_option.add_item(PresetBankData.CATEGORIES[i], i + 1)
	_cat_option.select(0)
	save_hbox.add_child(_cat_option)

	_save_btn = Button.new()
	_save_btn.text = "SAVE CURRENT"
	_save_btn.focus_mode = Control.FOCUS_NONE
	_save_btn.custom_minimum_size = Vector2(142, 40 if _is_touch else 30)
	_save_btn.add_theme_font_override("font", _font_bold)
	_save_btn.add_theme_font_size_override("font_size", 15 if _is_touch else 12)
	_style_pill_button(_save_btn, Color(0.32, 1.0, 0.56), true)
	_save_btn.pressed.connect(_on_save_pressed)
	save_hbox.add_child(_save_btn)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.add_theme_font_override("font", _font_mono)
	_status_label.add_theme_font_size_override("font_size", 13 if _is_touch else 11)
	_status_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.42))
	_status_label.visible = false
	save_hbox.add_child(_status_label)

	_refresh_tab_styles()


func _process(delta: float) -> void:
	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.0 and _status_label != null:
			_status_label.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			close_modal()
			get_viewport().set_input_as_handled()


func open_modal(all_presets: Array[Dictionary], active_idx: int, accent: Color, fav_ids: Dictionary = {}) -> void:
	_accent_color = accent
	_all_presets = all_presets
	_active_bank_idx = active_idx
	_favorite_ids = fav_ids
	_apply_card_panel_style()
	_update_counts()
	_refresh_tab_styles()
	_rebuild_preset_grid()
	visible = true


func update_bank(all_presets: Array[Dictionary], active_idx: int, accent: Color, fav_ids: Dictionary = {}) -> void:
	_accent_color = accent
	_all_presets = all_presets
	_active_bank_idx = active_idx
	if not fav_ids.is_empty() or _favorite_ids.is_empty():
		_favorite_ids = fav_ids
	if visible:
		_apply_card_panel_style()
		_update_counts()
		_refresh_tab_styles()
		_rebuild_preset_grid()


func show_save_feedback(msg: String) -> void:
	if _status_label == null:
		return
	_status_label.text = msg
	_status_label.visible = true
	_status_timer = 3.0


func close_modal() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _on_random_pressed() -> void:
	if _filtered_indices.is_empty():
		return
	var pick_idx := _filtered_indices[randi() % _filtered_indices.size()]
	_active_bank_idx = pick_idx
	preset_selected.emit(pick_idx)
	_rebuild_preset_grid()


func _on_save_pressed() -> void:
	var raw_name := _name_input.text.strip_edges()
	if raw_name.is_empty():
		var user_count := 0
		for p in _all_presets:
			if bool(p.get("is_user", false)):
				user_count += 1
		raw_name = "Custom Patch %d" % (user_count + 1)
	var cat_text := _cat_option.get_item_text(_cat_option.selected)
	_name_input.text = ""
	save_preset_requested.emit(raw_name, cat_text)


func _update_counts() -> void:
	var factory_c := 0
	var user_c := 0
	for p in _all_presets:
		if bool(p.get("is_user", false)):
			user_c += 1
		else:
			factory_c += 1
	if _count_label != null:
		_count_label.text = "%d FACTORY · %d USER · %d FAV" % [factory_c, user_c, _favorite_ids.size()]


func _refresh_tab_styles() -> void:
	for cat in FILTER_TABS:
		var c_key: String = str(cat)
		if not _tab_buttons.has(c_key):
			continue
		var btn: Button = _tab_buttons[c_key]
		var is_sel: bool = (c_key == _active_category)
		var col: Color = _accent_color
		if c_key == "FAVORITES":
			col = Color(1.0, 0.84, 0.22)
		elif c_key != "ALL":
			col = PresetBankData.get_category_color(c_key)
		_style_pill_button(btn, col, is_sel)


func _build_spec_tag(preset: Dictionary) -> String:
	var wf_i := clampi(int(preset.get("waveform", 0)), 0, SynthPresets.WAVEFORM_NAMES.size() - 1)
	var flt_i := clampi(int(preset.get("filter_mode", 0)), 0, SynthPresets.FILTER_NAMES.size() - 1)
	var parts: Array[String] = [SynthPresets.WAVEFORM_NAMES[wf_i], SynthPresets.FILTER_NAMES[flt_i]]
	if bool(preset.get("arp_enabled", false)):
		parts.append("ARP")
	elif int(preset.get("chord_mode", 0)) > 0:
		parts.append(SynthPresets.CHORD_NAMES[clampi(int(preset.get("chord_mode", 0)), 0, SynthPresets.CHORD_NAMES.size() - 1)])
	if bool(preset.get("vinyl_enabled", false)):
		parts.append("VINYL")
	elif float(preset.get("bitcrush", 0.0)) > 0.12:
		parts.append("CRUSH")
	return " · ".join(parts)


func _rebuild_preset_grid() -> void:
	if _grid == null:
		return
	for ch in _grid.get_children():
		ch.queue_free()
	_filtered_indices.clear()

	# Adapt column count cleanly for narrower editor panes or portrait phones
	var vp_w := get_viewport().get_visible_rect().size.x if get_viewport() != null else 1280.0
	_grid.columns = 1 if vp_w < 760.0 else (2 if vp_w < 1180.0 else 3)

	var matches := 0
	for i in range(_all_presets.size()):
		var p: Dictionary = _all_presets[i]
		var pid := str(p.get("id", ""))
		var is_user := bool(p.get("is_user", false))
		var p_cat := str(p.get("category", "LEAD"))
		if _active_category == "FAVORITES":
			if not _favorite_ids.has(pid):
				continue
		elif _active_category == "USER":
			if not is_user:
				continue
		elif _active_category != "ALL":
			if p_cat != _active_category:
				continue

		if not _search_query.is_empty():
			var spec := _build_spec_tag(p)
			var hay := ("%s %s %s %s" % [str(p.get("name", "")), p_cat, str(p.get("subtitle", "")), spec]).to_lower()
			if not hay.contains(_search_query):
				continue

		matches += 1
		_filtered_indices.append(i)
		_grid.add_child(_create_preset_card(i, p))

	_empty_label.visible = (matches == 0)
	_scroll.visible = (matches > 0)


func _create_preset_card(bank_idx: int, preset: Dictionary) -> PanelContainer:
	var is_active := (bank_idx == _active_bank_idx)
	var is_user := bool(preset.get("is_user", false))
	var pid := str(preset.get("id", ""))
	var is_fav := _favorite_ids.has(pid)
	var cat := str(preset.get("category", "LEAD"))
	var col: Color = preset.get("accent", PresetBankData.get_category_color(cat))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col.r * 0.18 + 0.04, col.g * 0.18 + 0.05, col.b * 0.18 + 0.10, 0.95) if is_active else Color(0.045, 0.06, 0.13, 0.90)
	sb.border_color = Color(col.r, col.g, col.b, 0.96) if is_active else Color(col.r, col.g, col.b, 0.34)
	sb.set_border_width_all(2 if is_active else 1)
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 5)
	card.add_child(hbox)

	var fav_btn := Button.new()
	fav_btn.text = "★" if is_fav else "☆"
	fav_btn.tooltip_text = "Toggle Favorite Preset"
	fav_btn.focus_mode = Control.FOCUS_NONE
	fav_btn.flat = true
	fav_btn.custom_minimum_size = Vector2(34 if _is_touch else 24, 34 if _is_touch else 26)
	fav_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fav_btn.add_theme_font_override("font", _font_bold)
	fav_btn.add_theme_font_size_override("font_size", 18 if _is_touch else 14)
	fav_btn.add_theme_color_override("font_color", Color(1.0, 0.86, 0.24) if is_fav else Color(0.45, 0.56, 0.74, 0.65))
	fav_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.45))
	fav_btn.pressed.connect(func() -> void:
		favorite_toggled.emit(pid)
	)
	hbox.add_child(fav_btn)

	var load_btn := Button.new()
	load_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_btn.focus_mode = Control.FOCUS_NONE
	load_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	load_btn.flat = true
	load_btn.custom_minimum_size = Vector2(0, 56 if _is_touch else 44)
	var idx := bank_idx
	load_btn.pressed.connect(func() -> void:
		_active_bank_idx = idx
		preset_selected.emit(idx)
		_rebuild_preset_grid()
	)
	hbox.add_child(load_btn)

	var text_vbox := VBoxContainer.new()
	text_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_vbox.add_theme_constant_override("separation", 2)
	load_btn.add_child(text_vbox)

	var top_line := HBoxContainer.new()
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_line.add_theme_constant_override("separation", 6)
	text_vbox.add_child(top_line)

	var badge := Label.new()
	badge.text = ("USER · " + cat) if (is_user and cat != "USER") else cat
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_override("font", _font_mono)
	badge.add_theme_font_size_override("font_size", 10 if _is_touch else 9)
	badge.add_theme_color_override("font_color", col.lerp(Color(1.0, 1.0, 1.0), 0.28))
	top_line.add_child(badge)

	var name_lbl := Label.new()
	name_lbl.text = str(preset.get("name", "Patch"))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_override("font", _font_bold)
	name_lbl.add_theme_font_size_override("font_size", 15 if _is_touch else 13)
	name_lbl.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0) if is_active else Color(0.88, 0.94, 1.0))
	top_line.add_child(name_lbl)

	var spec_lbl := Label.new()
	spec_lbl.text = _build_spec_tag(preset)
	spec_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spec_lbl.add_theme_font_override("font", _font_mono)
	spec_lbl.add_theme_font_size_override("font_size", 10 if _is_touch else 9)
	spec_lbl.add_theme_color_override("font_color", Color(0.58, 0.78, 0.96, 0.72))
	top_line.add_child(spec_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = str(preset.get("subtitle", ""))
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub_lbl.add_theme_font_override("font", _font_reg)
	sub_lbl.add_theme_font_size_override("font_size", 12 if _is_touch else 11)
	sub_lbl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.94, 0.78))
	text_vbox.add_child(sub_lbl)

	if is_user:
		var del_btn := Button.new()
		del_btn.text = "DEL"
		del_btn.focus_mode = Control.FOCUS_NONE
		del_btn.tooltip_text = "Delete Custom Preset"
		del_btn.custom_minimum_size = Vector2(50 if _is_touch else 40, 34 if _is_touch else 24)
		del_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		del_btn.add_theme_font_override("font", _font_bold)
		del_btn.add_theme_font_size_override("font_size", 11 if _is_touch else 10)
		_style_pill_button(del_btn, Color(1.0, 0.26, 0.38), false)
		del_btn.pressed.connect(func() -> void:
			delete_user_preset_requested.emit(pid)
		)
		hbox.add_child(del_btn)

	return card


func _apply_card_panel_style() -> void:
	if _card_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.032, 0.045, 0.10, 0.96)
	sb.border_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.72)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	sb.shadow_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.20)
	sb.shadow_size = 12
	_card_panel.add_theme_stylebox_override("panel", sb)


func _style_line_edit(le: LineEdit) -> void:
	var n_sb := StyleBoxFlat.new()
	n_sb.bg_color = Color(0.025, 0.038, 0.09, 0.94)
	n_sb.border_color = Color(0.28, 0.44, 0.72, 0.55)
	n_sb.set_border_width_all(1)
	n_sb.set_corner_radius_all(6)
	n_sb.content_margin_left = 10
	n_sb.content_margin_right = 10
	n_sb.content_margin_top = 4
	n_sb.content_margin_bottom = 4
	var f_sb := n_sb.duplicate() as StyleBoxFlat
	f_sb.border_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.92)
	le.add_theme_stylebox_override("normal", n_sb)
	le.add_theme_stylebox_override("focus", f_sb)
	le.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0))
	le.add_theme_color_override("font_placeholder_color", Color(0.56, 0.68, 0.86, 0.68))


func _style_pill_button(btn: Button, col: Color, active: bool) -> void:
	var n_sb := StyleBoxFlat.new()
	n_sb.bg_color = Color(col.r * 0.28 + 0.04, col.g * 0.28 + 0.05, col.b * 0.28 + 0.09, 0.96) if active else Color(0.05, 0.07, 0.14, 0.88)
	n_sb.border_color = Color(col.r, col.g, col.b, 0.96) if active else Color(col.r, col.g, col.b, 0.44)
	n_sb.set_border_width_all(2 if active else 1)
	n_sb.set_corner_radius_all(6)
	n_sb.content_margin_left = 10
	n_sb.content_margin_right = 10
	n_sb.content_margin_top = 4
	n_sb.content_margin_bottom = 4
	var h_sb := n_sb.duplicate() as StyleBoxFlat
	h_sb.bg_color = Color(col.r * 0.34 + 0.06, col.g * 0.34 + 0.07, col.b * 0.34 + 0.12, 0.98)
	h_sb.border_color = Color(col.r, col.g, col.b, 0.98)
	btn.add_theme_stylebox_override("normal", n_sb)
	btn.add_theme_stylebox_override("hover", h_sb)
	btn.add_theme_stylebox_override("pressed", h_sb)
	btn.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0) if active else Color(0.84, 0.92, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
