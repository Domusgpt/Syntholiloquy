class_name LlmBridgeModal
extends CanvasLayer

## Sleek Neon AI / LLM Control Bridge Modal.
## ASK AI: describe a sound in plain words; Syntholiloquy AI (AiPatchClient →
## deploy/ai-proxy) answers with validated bridge commands that are applied here
## and shown in the editor. The JSON tools stay: copy the system prompt for any
## LLM, paste/edit JSON commands or presets, RUN / APPLY, inspect live state.

signal closed

var _bridge: LlmBridge
var _accent_color: Color = Color(0.10, 0.92, 1.0)
var _font_bold: Font
var _font_reg: Font
var _font_mono: Font
var _is_touch: bool = false

var _backdrop: ColorRect
var _card_panel: PanelContainer
var _api_badge: Label
var _editor: TextEdit
var _state_view: TextEdit
var _result_label: Label
var _status_label: Label
var _status_timer: float = 0.0
var _ai: AiPatchClient
var _ai_input: LineEdit
var _ai_btn: Button
var _ai_chips: Array[Button] = []

const AI_IDEAS := ["dark techno bass", "dreamy shimmer pad", "glitchy wobble lead", "lofi keys + vinyl"]

const SAMPLE_PAYLOADS := {
	"DREAM PAD": {
		"action": "createPreset",
		"name": "Nebula Glass Pad",
		"category": "PAD",
		"description": "Shimmering cosmic FM pad in D Lydian",
		"load": true,
		"params": {
			"key": "D",
			"scale": "LYDIAN",
			"waveform": "FM",
			"filter_mode": "LP",
			"filter_cutoff": 0.56,
			"filter_res": 0.24,
			"detune": 0.72,
			"chorus_mix": 0.68,
			"reverb_preset": "COSMIC",
			"reverb_mix": 0.80,
			"echo_enabled": true,
			"echo_mix": 0.46,
			"attack": 0.26,
			"release": 0.95,
			"chord_mode": "7TH"
		}
	},
	"ACID ARP": [
		{
			"action": "setParams",
			"params": {
				"key": "F#",
				"scale": "PHRYGIAN",
				"bpm": 128,
				"octave": -1,
				"waveform": "SAW",
				"filter_cutoff": 0.36,
				"filter_res": 0.78,
				"filter_env": 0.72,
				"overdrive": 0.58,
				"arp_enabled": true,
				"arp_mode": "U-D",
				"arp_rate": "1/16",
				"arp_octaves": 2
			}
		},
		{"action": "triggerChord", "notes": ["F#2", "C#3", "F#3"], "duration_ms": 1400}
	],
	"CHORD MEM": [
		{
			"action": "setChordMemory",
			"enabled": true,
			"bank": "CYBER NOIR",
			"quantize": "1-BAR",
			"voice_leading": true,
			"bass_double": true,
			"strum_ms": 20,
			"auto_cycle": true
		},
		{"action": "setParams", "params": {"key": "C", "scale": "DORIAN", "bpm": 116}}
	],
	"AUDITION": {
		"action": "triggerChord",
		"notes": ["C3", "G3", "B3", "D4", "E4"],
		"duration_ms": 1100,
		"velocity": 0.88,
		"strum_ms": 24
	}
}


func _init() -> void:
	layer = 20
	visible = false


func setup(bridge: LlmBridge, font_bold: Font, font_reg: Font, font_mono: Font, accent: Color) -> void:
	_bridge = bridge
	_font_bold = font_bold
	_font_reg = font_reg
	_font_mono = font_mono
	_accent_color = accent
	_is_touch = DisplayServer.is_touchscreen_available()
	_ai = AiPatchClient.new()
	_ai.name = "AiPatchClient"
	add_child(_ai)
	_ai.request_started.connect(_on_ai_started)
	_ai.request_finished.connect(_on_ai_finished)
	_build_ui()


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.015, 0.022, 0.055, 0.82)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_modal()
		elif ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			close_modal()
	)
	add_child(_backdrop)

	var margin_root := MarginContainer.new()
	margin_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin_root.add_theme_constant_override("margin_left", 26)
	margin_root.add_theme_constant_override("margin_right", 26)
	margin_root.add_theme_constant_override("margin_top", 20)
	margin_root.add_theme_constant_override("margin_bottom", 20)
	add_child(margin_root)

	_card_panel = PanelContainer.new()
	_card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_card_style()
	margin_root.add_child(_card_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_card_panel.add_child(vbox)

	# Header Row
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "AI / LLM CONTROL BRIDGE"
	title.add_theme_font_override("font", _font_bold)
	title.add_theme_font_size_override("font_size", 20 if _is_touch else 18)
	title.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0))
	hdr.add_child(title)

	_api_badge = Label.new()
	_api_badge.text = "window.%s · READY" % LlmBridge.API_NAME
	_api_badge.add_theme_font_override("font", _font_mono)
	_api_badge.add_theme_font_size_override("font_size", 11)
	_api_badge.add_theme_color_override("font_color", Color(0.18, 1.0, 0.78))
	hdr.add_child(_api_badge)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(spacer)

	var copy_schema_btn := _make_btn("COPY SCHEMA PROMPT", Color(0.14, 1.0, 0.78), true)
	copy_schema_btn.tooltip_text = "Copy complete LLM System Prompt + JSON Schema to clipboard"
	copy_schema_btn.pressed.connect(_on_copy_schema)
	hdr.add_child(copy_schema_btn)

	var close_btn := _make_btn("CLOSE", Color(1.0, 0.34, 0.48), false)
	close_btn.pressed.connect(close_modal)
	hdr.add_child(close_btn)

	_build_ai_section(vbox)

	# Sample Chips Row
	var chip_row := HBoxContainer.new()
	chip_row.add_theme_constant_override("separation", 6)
	vbox.add_child(chip_row)

	var chip_lbl := Label.new()
	chip_lbl.text = "JSON EXAMPLES:"
	chip_lbl.add_theme_font_override("font", _font_bold)
	chip_lbl.add_theme_font_size_override("font_size", 11)
	chip_lbl.add_theme_color_override("font_color", Color(0.70, 0.85, 0.98, 0.85))
	chip_row.add_child(chip_lbl)

	for cname in SAMPLE_PAYLOADS.keys():
		var cbtn := _make_btn(str(cname), Color(0.68, 0.42, 1.0), false)
		var sample_key := str(cname)
		cbtn.pressed.connect(func() -> void:
			_editor.text = JSON.stringify(SAMPLE_PAYLOADS[sample_key], "  ")
			_show_status("LOADED EXAMPLE: %s" % sample_key, Color(0.68, 0.86, 1.0))
		)
		chip_row.add_child(cbtn)

	var chip_sp := Control.new()
	chip_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip_row.add_child(chip_sp)

	_status_label = Label.new()
	_status_label.text = "Paste JSON command or preset from any LLM and click RUN / APPLY"
	_status_label.add_theme_font_override("font", _font_mono)
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color(0.70, 0.88, 1.0, 0.85))
	chip_row.add_child(_status_label)

	# Main Split: Left = Command JSON Editor, Right = Live State Snapshot
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 10)
	vbox.add_child(split)

	var left_box := VBoxContainer.new()
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_box.size_flags_stretch_ratio = 1.15
	left_box.add_theme_constant_override("separation", 6)
	split.add_child(left_box)

	var left_hdr := HBoxContainer.new()
	left_hdr.add_theme_constant_override("separation", 6)
	left_box.add_child(left_hdr)

	var ed_lbl := Label.new()
	ed_lbl.text = "JSON COMMAND / PRESET PAYLOAD"
	ed_lbl.add_theme_font_override("font", _font_bold)
	ed_lbl.add_theme_font_size_override("font_size", 12)
	ed_lbl.add_theme_color_override("font_color", _accent_color)
	left_hdr.add_child(ed_lbl)

	var ed_sp := Control.new()
	ed_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_hdr.add_child(ed_sp)

	var clear_btn := _make_btn("CLEAR", Color(0.65, 0.78, 0.92), false)
	clear_btn.pressed.connect(func() -> void: _editor.text = "")
	left_hdr.add_child(clear_btn)

	var run_btn := _make_btn("▶ RUN / APPLY", Color(0.14, 1.0, 0.74), true)
	run_btn.pressed.connect(_on_run_command)
	left_hdr.add_child(run_btn)

	_editor = TextEdit.new()
	_editor.set_meta(&"text_entry_title", "COMMAND JSON")
	_editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor.add_theme_font_override("font", _font_mono)
	_editor.add_theme_font_size_override("font_size", 12)
	_editor.text = JSON.stringify(SAMPLE_PAYLOADS["DREAM PAD"], "  ")
	_style_text_edit(_editor)
	left_box.add_child(_editor)

	# Right Box: Live Synth State Snapshot
	var right_box := VBoxContainer.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_box.size_flags_stretch_ratio = 0.85
	right_box.add_theme_constant_override("separation", 6)
	split.add_child(right_box)

	var right_hdr := HBoxContainer.new()
	right_hdr.add_theme_constant_override("separation", 6)
	right_box.add_child(right_hdr)

	var st_lbl := Label.new()
	st_lbl.text = "LIVE STATE SNAPSHOT"
	st_lbl.add_theme_font_override("font", _font_bold)
	st_lbl.add_theme_font_size_override("font_size", 12)
	st_lbl.add_theme_color_override("font_color", Color(0.96, 0.42, 0.88))
	right_hdr.add_child(st_lbl)

	var st_sp := Control.new()
	st_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_hdr.add_child(st_sp)

	var ref_btn := _make_btn("REFRESH", Color(0.18, 0.86, 1.0), false)
	ref_btn.pressed.connect(refresh_state_view)
	right_hdr.add_child(ref_btn)

	var copy_st_btn := _make_btn("COPY JSON", Color(0.96, 0.42, 0.88), false)
	copy_st_btn.pressed.connect(func() -> void:
		refresh_state_view()
		_copy_to_clipboard(_state_view.text)
		_show_status("COPIED LIVE STATE JSON!", Color(0.96, 0.48, 0.90))
	)
	right_hdr.add_child(copy_st_btn)

	_state_view = TextEdit.new()
	_state_view.editable = false
	_state_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_state_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_state_view.add_theme_font_override("font", _font_mono)
	_state_view.add_theme_font_size_override("font_size", 11)
	_style_text_edit(_state_view)
	right_box.add_child(_state_view)

	# Bottom Result Bar
	_result_label = Label.new()
	_result_label.text = "RESULT: READY"
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_label.add_theme_font_override("font", _font_mono)
	_result_label.add_theme_font_size_override("font_size", 11)
	_result_label.add_theme_color_override("font_color", Color(0.68, 0.90, 1.0, 0.90))
	vbox.add_child(_result_label)


func _build_ai_section(parent: VBoxContainer) -> void:
	var ai_row := HBoxContainer.new()
	ai_row.add_theme_constant_override("separation", 8)
	parent.add_child(ai_row)

	_ai_input = LineEdit.new()
	_ai_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_input.max_length = AiPatchClient.MAX_PROMPT
	_ai_input.placeholder_text = "Describe a sound: dark rolling techno bass at 126 bpm…"
	_ai_input.set_meta(&"text_entry_title", "ASK AI")
	_ai_input.set_meta(&"text_entry_action", "ASK")
	_ai_input.clear_button_enabled = true
	_ai_input.add_theme_font_override("font", _font_reg)
	_ai_input.add_theme_font_size_override("font_size", 16 if _is_touch else 14)
	_ai_input.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0))
	_ai_input.add_theme_color_override("font_placeholder_color", Color(0.62, 0.78, 0.95, 0.55))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.018, 0.028, 0.062, 0.96)
	sb.border_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 8.0 if _is_touch else 6.0
	sb.content_margin_bottom = 8.0 if _is_touch else 6.0
	_ai_input.add_theme_stylebox_override("normal", sb)
	_ai_input.add_theme_stylebox_override("focus", sb)
	_ai_input.text_submitted.connect(func(_t: String) -> void: _on_ask_ai())
	ai_row.add_child(_ai_input)

	_ai_btn = _make_btn("ASK AI ▶", Color(1.0, 0.36, 0.86), true)
	_ai_btn.custom_minimum_size = Vector2(120, 0)
	_ai_btn.tooltip_text = "Make or change the patch from your description"
	_ai_btn.pressed.connect(_on_ask_ai)
	ai_row.add_child(_ai_btn)

	var idea_row := HBoxContainer.new()
	idea_row.add_theme_constant_override("separation", 6)
	parent.add_child(idea_row)
	var try_lbl := Label.new()
	try_lbl.text = "TRY:"
	try_lbl.add_theme_font_override("font", _font_bold)
	try_lbl.add_theme_font_size_override("font_size", 11)
	try_lbl.add_theme_color_override("font_color", Color(0.70, 0.85, 0.98, 0.85))
	idea_row.add_child(try_lbl)
	for idea in AI_IDEAS:
		var chip := _make_btn(str(idea).to_upper(), Color(1.0, 0.36, 0.86), false)
		var text := str(idea)
		chip.pressed.connect(func() -> void:
			_ai_input.text = text
			_on_ask_ai()
		)
		idea_row.add_child(chip)
		_ai_chips.append(chip)

	var note := Label.new()
	note.text = "Your words and the current synth settings go to Syntholiloquy AI (an open model on Hugging Face) to make the patch. Nothing is stored."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_override("font", _font_reg)
	note.add_theme_font_size_override("font_size", 10)
	note.add_theme_color_override("font_color", Color(0.62, 0.76, 0.92, 0.70))
	parent.add_child(note)


## Puts the caret in a text field: through the touch entry sheet on phones and
## tablets (the canvas field cannot take the on-screen keyboard), directly otherwise.
func _focus_text(field: Control) -> void:
	var tte := get_node_or_null("/root/TouchTextEntry")
	if tte != null and tte.has_method("focus_field"):
		tte.focus_field(field)
	elif field.focus_mode != Control.FOCUS_NONE:
		field.grab_focus()


func _on_ask_ai() -> void:
	if _ai == null or _bridge == null:
		return
	if _ai.busy:
		_ai.cancel()
		return
	var prompt := _ai_input.text.strip_edges()
	if prompt.is_empty():
		_show_status("DESCRIBE A SOUND FIRST", Color(1.0, 0.76, 0.36))
		_focus_text(_ai_input)
		return
	_ai.ask(prompt, _bridge.get_state())


func _on_ai_started() -> void:
	_ai_btn.text = "CANCEL ■"
	for c in _ai_chips:
		c.disabled = true
	_result_label.text = "AI: THINKING…"
	_result_label.add_theme_color_override("font_color", Color(1.0, 0.60, 0.92))
	_show_status("ASKING SYNTHOLILOQUY AI…", Color(1.0, 0.60, 0.92))


func _on_ai_finished(res: Dictionary) -> void:
	_ai_btn.text = "ASK AI ▶"
	for c in _ai_chips:
		c.disabled = false
	if not bool(res.get("ok", false)):
		if str(res.get("error_kind", "")) == "cancelled":
			_result_label.text = "AI: CANCELLED"
			_result_label.add_theme_color_override("font_color", Color(0.68, 0.90, 1.0, 0.90))
			return
		_result_label.text = "AI: %s" % str(res.get("message", "Something went wrong"))
		_result_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.46))
		_show_status("AI REQUEST FAILED", Color(1.0, 0.42, 0.48))
		return
	var commands: Array = res.get("commands", []) as Array
	# Show exactly what the AI asked for; it can be edited and re-run.
	_editor.text = JSON.stringify(commands, "  ")
	var exec := _bridge.execute_command(commands)
	var say := str(res.get("say", ""))
	if bool(exec.get("ok", false)):
		_result_label.text = "AI: %s · %d command%s applied" % [say if not say.is_empty() else "Done", commands.size(), "" if commands.size() == 1 else "s"]
		_result_label.add_theme_color_override("font_color", Color(0.18, 1.0, 0.76))
		_show_status("AI PATCH APPLIED · %.1fs" % (float(res.get("ms", 0)) / 1000.0), Color(0.18, 1.0, 0.76))
	else:
		_result_label.text = "AI: partly applied · %s" % str(exec.get("error", ""))
		_result_label.add_theme_color_override("font_color", Color(1.0, 0.76, 0.36))
	refresh_state_view()


func open_modal(accent: Color) -> void:
	_accent_color = accent
	_apply_card_style()
	refresh_state_view()
	if _api_badge != null and _bridge != null:
		_api_badge.text = ("window.%s · WEB ACTIVE" % LlmBridge.API_NAME) if _bridge.web_bridge_active else ("%s · LOCAL BRIDGE READY" % LlmBridge.API_NAME)
	visible = true


func close_modal() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func refresh_state_view() -> void:
	if _bridge == null or _state_view == null:
		return
	_state_view.text = JSON.stringify(_bridge.get_state(), "  ")


func _on_run_command() -> void:
	if _bridge == null:
		return
	var res := _bridge.execute_command(_editor.text)
	var ok := bool(res.get("ok", false))
	if ok:
		_result_label.text = "RESULT: OK · Applied successfully!"
		_result_label.add_theme_color_override("font_color", Color(0.18, 1.0, 0.76))
		_show_status("COMMAND APPLIED LIVE!", Color(0.18, 1.0, 0.76))
	else:
		var err := str(res.get("error", "Unknown error"))
		_result_label.text = "RESULT: ERROR · %s" % err
		_result_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.46))
		_show_status("ERROR: %s" % err, Color(1.0, 0.42, 0.48))
	refresh_state_view()


func _on_copy_schema() -> void:
	if _bridge == null:
		return
	_copy_to_clipboard(_bridge.get_llm_system_prompt())
	_show_status("COPIED LLM SYSTEM PROMPT + SCHEMA TO CLIPBOARD!", Color(0.18, 1.0, 0.78))


func _copy_to_clipboard(text: String) -> void:
	DisplayServer.clipboard_set(text)
	if OS.has_feature("web"):
		var nav: Variant = JavaScriptBridge.get_interface("navigator")
		if nav is JavaScriptObject:
			var clip: Variant = (nav as JavaScriptObject).clipboard
			if clip is JavaScriptObject:
				(clip as JavaScriptObject).writeText(text)


func _show_status(msg: String, col: Color) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override("font_color", col)
		_status_timer = 4.0


func _process(delta: float) -> void:
	if _status_timer > 0.0:
		_status_timer = maxf(0.0, _status_timer - delta)


func _apply_card_style() -> void:
	if _card_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.032, 0.044, 0.095, 0.96)
	sb.border_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.65)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	_card_panel.add_theme_stylebox_override("panel", sb)


func _style_text_edit(te: TextEdit) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.018, 0.028, 0.062, 0.96)
	sb.border_color = Color(0.22, 0.56, 0.84, 0.42)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	te.add_theme_stylebox_override("normal", sb)
	te.add_theme_color_override("font_color", Color(0.86, 0.96, 1.0))


func _make_btn(txt: String, col: Color, filled: bool) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", _font_bold)
	b.add_theme_font_size_override("font_size", 13 if _is_touch else 11)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col.r, col.g, col.b, 0.24 if filled else 0.10)
	sb.border_color = Color(col.r, col.g, col.b, 0.85 if filled else 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0))
	return b
