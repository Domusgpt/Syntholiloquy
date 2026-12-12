extends Node
## TouchTextEntry: typing into the app's text fields from a phone or tablet.
##
## The app's text fields (MOOD, ASK AI, preset search and name, pad label, the
## AI JSON editor) are drawn by the engine inside its canvas. A hardware keyboard
## reaches them; a phone's on-screen keyboard does not reliably:
##   * In the browser the engine routes text through a hidden 1 px element that it
##     re-focuses every 100 ms. Mobile keyboards type through composition and
##     autocorrect, and what they type is lost; iOS never opens a keyboard at all.
##   * On a phone held in landscape the keyboard covers the lower half of the
##     screen, where the MOOD bar is, so even working input cannot be seen.
##
## So a TOUCH on a text field opens an entry sheet at the top of the screen:
##   Web:    a real HTML <input> / <textarea> owned by the page
##           (window.SyntholiloquyTextEntry in platform/web/shell.html), so the
##           browser's own keyboard, autocorrect, composition, paste and
##           selection handles all work.
##   Native: an engine panel with its own LineEdit / TextEdit at the top of the
##           screen, above the keyboard.
## What is typed is mirrored live into the field (text_changed is emitted, so
## search-as-you-type keeps working). The action button / Enter commits and
## emits text_submitted (MOOD morphs, ASK AI asks, a preset name saves); tapping
## outside keeps the text without submitting; ✕ / Escape restores the original.
##
## Mouse and hardware-keyboard use is unchanged: only touches (and the mouse
## events the engine emulates from them) open the sheet. While input is touch,
## canvas text fields cannot take keyboard focus, so the engine never summons
## its own hidden keyboard path behind the sheet.
##
## Owners may name a field and its action:
##   field.set_meta(&"text_entry_title", "MOOD")
##   field.set_meta(&"text_entry_action", "MORPH")
## Telemetry: text_entry {action: open|commit|close|cancel, field, backend,
## chars}. The length only, never the text.

signal opened(field: Control)
signal closed(field: Control, action: String)

const WEB_API := "SyntholiloquyTextEntry"
const LAYER := 120
const META_TITLE := &"text_entry_title"
const META_ACTION := &"text_entry_action"
const META_OWN := &"_text_entry_own"
const META_SEEN := &"_text_entry_seen"
const META_FOCUS_MODE := &"_text_entry_focus_mode"
const META_PRESS := &"_text_entry_press"
const TAP_SLOP_PX := 12.0

const INPUT_TYPES := {
	LineEdit.KEYBOARD_TYPE_DEFAULT: "text",
	LineEdit.KEYBOARD_TYPE_MULTILINE: "text",
	LineEdit.KEYBOARD_TYPE_NUMBER: "numeric",
	LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL: "decimal",
	LineEdit.KEYBOARD_TYPE_PHONE: "tel",
	LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS: "email",
	LineEdit.KEYBOARD_TYPE_PASSWORD: "password",
	LineEdit.KEYBOARD_TYPE_URL: "url",
}

const C_PANEL := Color(0.020, 0.027, 0.070, 0.98)
const C_EDGE := Color(0.10, 0.92, 1.0, 0.85)
const C_INK := Color(0.92, 0.97, 1.0)
const C_MUTED := Color(0.55, 0.65, 0.85, 0.75)
const C_TITLE := Color(0.10, 0.92, 1.0)

## Set false to leave text fields to the engine (tests, embedding hosts).
var enabled := true
## True while the latest pointer input came from a touch screen.
var touch_mode := false

var _fields: Array[WeakRef] = []
var _active: Control = null
var _original := ""
var _backend := ""
var _title_text := ""

var _web_api: JavaScriptObject = null
var _web_checked := false
var _cb_input: JavaScriptObject = null
var _cb_end: JavaScriptObject = null

# Native sheet (built on first use).
var _layer: CanvasLayer = null
var _scrim: ColorRect = null
var _panel: PanelContainer = null
var _title: Label = null
var _line: LineEdit = null
var _area: TextEdit = null
var _done_btn: Button = null
var _cancel_btn: Button = null
var _font_reg: Font = null
var _font_bold: Font = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	touch_mode = DisplayServer.is_touchscreen_available() and _is_mobile_platform()
	get_tree().node_added.connect(_on_node_added)
	_register_tree(get_tree().root)


static func _is_mobile_platform() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")


# ---------------------------------------------------------------- public API

func is_open() -> bool:
	return _active != null


## The field being edited, or null.
func get_active() -> Control:
	return _active if is_instance_valid(_active) else null


## "web" or "native" while open.
func get_backend() -> String:
	return _backend


## Opens the sheet for `field` (a LineEdit or TextEdit).
func open(field: Control) -> void:
	if not enabled or not _is_text_field(field) or not _is_editable(field):
		return
	if _active == field:
		return
	if _active != null:
		_finish("close")
	_active = field
	_original = _field_text(field)
	_title_text = _title_for(field)
	var info := _describe(field)
	var api := _get_web_api()
	if api != null:
		_backend = "web"
		if _cb_input == null:
			_cb_input = JavaScriptBridge.create_callback(_on_web_input)
			_cb_end = JavaScriptBridge.create_callback(_on_web_end)
		api.open(JSON.stringify(info), _cb_input, _cb_end)
	else:
		_backend = "native"
		_open_native(info)
	set_process(true)
	_track("open", field)
	opened.emit(field)


## Focus a field for typing: the sheet while input is touch, the field itself
## otherwise. Use it where code would call grab_focus() on a text field.
func focus_field(field: Control) -> void:
	if field == null or not field.is_visible_in_tree():
		return
	if enabled and touch_mode:
		open(field)
	elif field.focus_mode != Control.FOCUS_NONE:
		field.grab_focus()


## Ends editing. action: "commit" (keep + submit), "close" (keep), "cancel"
## (restore the original text).
func finish(action: String) -> void:
	_finish(action)


## Text currently in the native sheet (tests and diagnostics).
func sheet_text() -> String:
	if _area != null and _area.visible:
		return _area.text
	return _line.text if _line != null else ""


# ---------------------------------------------------------------- field registry

func _register_tree(n: Node) -> void:
	_on_node_added(n)
	for c in n.get_children():
		_register_tree(c)


func _on_node_added(n: Node) -> void:
	if not _is_text_field(n) or n.has_meta(META_OWN) or n.has_meta(META_SEEN):
		return
	var field := n as Control
	field.set_meta(META_SEEN, true)
	field.gui_input.connect(_on_field_gui_input.bind(field))
	_fields.append(weakref(field))
	if touch_mode and enabled:
		_hold_focus(field)


func _is_text_field(n: Object) -> bool:
	return n is LineEdit or n is TextEdit


func _is_editable(field: Control) -> bool:
	return field.is_visible_in_tree() and bool(field.get("editable"))


# While input is touch, canvas text fields cannot take keyboard focus: focus would
# make the engine start its own keyboard path (the hidden element on the web, the
# OS keyboard aimed at a field it may cover on Android) behind the sheet.
func _hold_focus(field: Control) -> void:
	if not field.has_meta(META_FOCUS_MODE):
		field.set_meta(META_FOCUS_MODE, field.focus_mode)
	if field.has_focus():
		field.release_focus()
	field.focus_mode = Control.FOCUS_NONE


func _restore_focus(field: Control) -> void:
	if field.has_meta(META_FOCUS_MODE):
		field.focus_mode = field.get_meta(META_FOCUS_MODE)
		field.remove_meta(META_FOCUS_MODE)


func _set_touch_mode(on: bool) -> void:
	if on == touch_mode:
		return
	touch_mode = on
	var live: Array[WeakRef] = []
	for ref in _fields:
		var f := ref.get_ref() as Control
		if f == null:
			continue
		live.append(ref)
		if not enabled:
			continue
		if on:
			_hold_focus(f)
		else:
			_restore_focus(f)
	_fields = live


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	# A finger down means touch; a real mouse button down means mouse. Motion is
	# ignored: browsers report finger movement as pointer motion too.
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_set_touch_mode(true)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION \
			and (event as InputEventMouseButton).pressed:
		_set_touch_mode(false)
	if _backend == "native" and _active != null and event.is_action_pressed("ui_cancel"):
		_finish("cancel")
		get_viewport().set_input_as_handled()


func _on_field_gui_input(event: InputEvent, field: Control) -> void:
	if not enabled or not is_instance_valid(field):
		return
	var pos := Vector2.ZERO
	var pressed := false
	if event is InputEventScreenTouch:
		pos = (event as InputEventScreenTouch).position
		pressed = (event as InputEventScreenTouch).pressed
	elif event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		pos = mb.position
		pressed = mb.pressed
	else:
		return
	if not _is_editable(field):
		return # read-only text: let it scroll and select as usual
	if field is LineEdit and _over_clear_button(field as LineEdit, pos):
		return # the field's own × clears it
	field.accept_event()
	if pressed:
		field.set_meta(META_PRESS, pos)
	elif field.has_meta(META_PRESS):
		# A tap, not a drag (a finger sliding over the field to scroll past it).
		var start: Vector2 = field.get_meta(META_PRESS)
		field.remove_meta(META_PRESS)
		if start.distance_to(pos) <= TAP_SLOP_PX * 2.0 and Rect2(Vector2.ZERO, field.size).grow(TAP_SLOP_PX).has_point(pos):
			open(field)


func _over_clear_button(le: LineEdit, pos: Vector2) -> bool:
	if not le.clear_button_enabled or le.text.is_empty():
		return false
	var icon := le.get_theme_icon(&"clear")
	var sb := le.get_theme_stylebox(&"normal")
	var w := (float(icon.get_width()) if icon != null else 16.0) + (sb.get_margin(SIDE_RIGHT) if sb != null else 0.0)
	return pos.x > le.size.x - w


# ---------------------------------------------------------------- editing

func _process(_delta: float) -> void:
	if _active == null:
		set_process(false)
		return
	if not is_instance_valid(_active) or not _active.is_visible_in_tree():
		# The field went away (its panel closed): drop the sheet, keep what was typed.
		_finish("close")


func _apply(field: Control, text: String) -> void:
	if not is_instance_valid(field):
		return
	if field is LineEdit:
		var le := field as LineEdit
		if le.max_length > 0:
			text = text.left(le.max_length)
		if le.text == text:
			return
		le.text = text
		le.caret_column = text.length()
		le.text_changed.emit(text)
	elif field is TextEdit:
		var te := field as TextEdit
		if te.text == text:
			return
		te.text = text
		te.set_caret_line(te.get_line_count() - 1)
		te.set_caret_column(te.get_line(te.get_line_count() - 1).length())
		te.text_changed.emit() # setting .text does not emit it


func _finish(action: String, value: Variant = null) -> void:
	if _active == null:
		return
	var field := _active
	var text: String = str(value) if value != null else _sheet_value()
	_active = null
	var from_web := value != null
	_hide_sheet(from_web)
	if is_instance_valid(field):
		_apply(field, _original if action == "cancel" else text)
		_track(action, field)
		if action == "commit" and field is LineEdit:
			var le := field as LineEdit
			le.text_submitted.emit(le.text)
	_backend = ""
	closed.emit(field if is_instance_valid(field) else null, action)


func _sheet_value() -> String:
	if _backend == "native":
		return sheet_text()
	return _field_text(_active) if is_instance_valid(_active) else ""


func _field_text(field: Control) -> String:
	return str(field.get("text"))


func _title_for(field: Control) -> String:
	if field.has_meta(META_TITLE):
		return str(field.get_meta(META_TITLE))
	# A label just before the field in its row names it (e.g. "MOOD").
	var p := field.get_parent()
	if p != null and field.get_index() > 0:
		var prev := p.get_child(field.get_index() - 1)
		if prev is Label and not (prev as Label).text.strip_edges().is_empty():
			return (prev as Label).text.strip_edges()
	return "TEXT"


func _describe(field: Control) -> Dictionary:
	var action := str(field.get_meta(META_ACTION, "DONE"))
	var info := {
		"title": _title_text,
		"text": _field_text(field),
		"placeholder": str(field.get("placeholder_text")),
		"multiline": field is TextEdit,
		"action": action,
		"enter": "done" if action == "DONE" else "go",
		"max_length": 0,
		"type": "text",
	}
	if field is LineEdit:
		var le := field as LineEdit
		info.max_length = le.max_length
		info.type = "password" if le.secret else str(INPUT_TYPES.get(le.virtual_keyboard_type, "text"))
	return info


func _track(action: String, field: Control) -> void:
	var tel := get_node_or_null("/root/AppTelemetry")
	if tel == null or not tel.has_method("track"):
		return
	tel.track("text_entry", {
		"action": action,
		"field": _title_text.to_lower().left(32),
		"backend": _backend,
		"chars": _field_text(field).length() if is_instance_valid(field) else 0,
	})


# ---------------------------------------------------------------- web backend

func _get_web_api() -> JavaScriptObject:
	if not OS.has_feature("web"):
		return null
	if not _web_checked:
		_web_checked = true
		_web_api = JavaScriptBridge.get_interface(WEB_API)
	return _web_api


func _on_web_input(args: Array) -> void:
	if _active != null and _backend == "web" and args.size() > 0:
		_apply(_active, str(args[0]))


func _on_web_end(args: Array) -> void:
	if _active == null or _backend != "web":
		return
	var action := str(args[0]) if args.size() > 0 else "close"
	var value: String = str(args[1]) if args.size() > 1 else _field_text(_active)
	if action not in ["commit", "close", "cancel"]:
		action = "close"
	_finish(action, value)


# ---------------------------------------------------------------- native sheet

func _hide_sheet(from_web: bool) -> void:
	if _backend == "web":
		var api := _get_web_api()
		if api != null and not from_web:
			api.close()
	elif _layer != null:
		if _line.has_focus():
			_line.release_focus()
		if _area.has_focus():
			_area.release_focus()
		_layer.visible = false


func _open_native(info: Dictionary) -> void:
	if _layer == null:
		_build_native()
	_layout_native()
	_title.text = str(info.title)
	var multi := bool(info.multiline)
	_line.visible = not multi
	_area.visible = multi
	_done_btn.text = str(info.action)
	if multi:
		_area.text = str(info.text)
		_area.placeholder_text = str(info.placeholder)
	else:
		var src := _active as LineEdit
		_line.max_length = int(info.max_length)
		_line.secret = src.secret
		_line.virtual_keyboard_type = src.virtual_keyboard_type
		_line.placeholder_text = str(info.placeholder)
		_line.text = str(info.text)
		_line.caret_column = _line.text.length()
	_layer.visible = true
	# Focusing the sheet's own field summons the OS keyboard on phones.
	(_area if multi else _line).grab_focus.call_deferred()


## Converts a size in density-independent points to UI units, so the sheet is
## finger-sized on a phone whatever the stretch scale and screen density.
func _dp(v: float) -> float:
	var vp := get_viewport().get_visible_rect().size
	var win := Vector2(DisplayServer.window_get_size())
	var units_per_px := vp.x / win.x if win.x > 0.0 else 1.0
	var px_per_dp := maxf(1.0, DisplayServer.screen_get_scale())
	return roundf(v * px_per_dp * units_per_px)


func _build_native() -> void:
	_font_reg = _load_font("res://assets/fonts/ChakraPetch-Regular.ttf")
	_font_bold = _load_font("res://assets/fonts/ChakraPetch-Bold.ttf")

	_layer = CanvasLayer.new()
	_layer.name = "TouchTextEntrySheet"
	_layer.layer = LAYER
	_layer.visible = false
	add_child(_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)

	_scrim = ColorRect.new()
	_scrim.color = Color(0.008, 0.006, 0.03, 0.62)
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim.gui_input.connect(func(e: InputEvent) -> void:
		var released := (e is InputEventScreenTouch and not (e as InputEventScreenTouch).pressed) \
			or (e is InputEventMouseButton and not (e as InputEventMouseButton).pressed)
		if released:
			_scrim.accept_event()
			_finish("close")
	)
	root.add_child(_scrim)

	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_panel)

	var vb := VBoxContainer.new()
	_panel.add_child(vb)
	_title = Label.new()
	_title.add_theme_color_override("font_color", C_TITLE)
	vb.add_child(_title)

	var row := HBoxContainer.new()
	row.name = "Row"
	vb.add_child(row)

	_cancel_btn = _make_button("✕", false)
	_cancel_btn.tooltip_text = "Cancel"
	_cancel_btn.pressed.connect(func() -> void: _finish("cancel"))
	row.add_child(_cancel_btn)

	_line = LineEdit.new()
	_line.set_meta(META_OWN, true)
	_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line.clear_button_enabled = true
	_line.text_changed.connect(func(t: String) -> void:
		if _active != null and _backend == "native":
			_apply(_active, t)
	)
	_line.text_submitted.connect(func(_t: String) -> void: _finish("commit"))
	row.add_child(_line)

	_area = TextEdit.new()
	_area.set_meta(META_OWN, true)
	_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_area.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_area.text_changed.connect(func() -> void:
		if _active != null and _backend == "native":
			_apply(_active, _area.text)
	)
	row.add_child(_area)

	_done_btn = _make_button("DONE", true)
	_done_btn.pressed.connect(func() -> void: _finish("commit"))
	row.add_child(_done_btn)


func _layout_native() -> void:
	var pad := _dp(12.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL
	sb.border_color = C_EDGE
	sb.border_width_bottom = maxi(2, int(_dp(1.5)))
	sb.shadow_color = Color(0.10, 0.92, 1.0, 0.18)
	sb.shadow_size = int(_dp(10.0))
	# Keep clear of notches and rounded corners.
	var safe := DisplayServer.get_display_safe_area()
	var win := Vector2(DisplayServer.window_get_size())
	var vp := get_viewport().get_visible_rect().size
	var k := vp.x / win.x if win.x > 0.0 else 1.0
	var inset_l := 0.0
	var inset_r := 0.0
	var inset_t := 0.0
	if safe.size.x > 0 and safe.size.x <= win.x and safe.size.y <= win.y:
		inset_l = float(safe.position.x) * k
		inset_r = maxf(0.0, win.x - float(safe.end.x)) * k
		inset_t = float(safe.position.y) * k
	sb.content_margin_left = pad + inset_l
	sb.content_margin_right = pad + inset_r
	sb.content_margin_top = _dp(8.0) + inset_t
	sb.content_margin_bottom = pad
	_panel.add_theme_stylebox_override("panel", sb)
	(_panel.get_child(0) as VBoxContainer).add_theme_constant_override("separation", int(_dp(6.0)))
	(_panel.get_child(0).get_node("Row") as HBoxContainer).add_theme_constant_override("separation", int(_dp(8.0)))

	_title.add_theme_font_override("font", _font_bold)
	_title.add_theme_font_size_override("font_size", int(_dp(12.0)))

	var field_sb := StyleBoxFlat.new()
	field_sb.bg_color = Color(0.012, 0.018, 0.045, 1.0)
	field_sb.border_color = Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.65)
	field_sb.set_border_width_all(maxi(1, int(_dp(1.0))))
	field_sb.set_corner_radius_all(int(_dp(8.0)))
	field_sb.content_margin_left = _dp(12.0)
	field_sb.content_margin_right = _dp(12.0)
	field_sb.content_margin_top = _dp(6.0)
	field_sb.content_margin_bottom = _dp(6.0)
	var focus_sb := field_sb.duplicate() as StyleBoxFlat
	focus_sb.border_color = C_EDGE
	for f: Control in [_line, _area]:
		f.add_theme_stylebox_override("normal", field_sb)
		f.add_theme_stylebox_override("focus", focus_sb)
		f.add_theme_font_override("font", _font_reg)
		f.add_theme_font_size_override("font_size", int(_dp(18.0)))
		f.add_theme_color_override("font_color", C_INK)
		f.add_theme_color_override("font_placeholder_color", C_MUTED)
		f.add_theme_color_override("caret_color", C_EDGE)
	_line.custom_minimum_size = Vector2(0, _dp(46.0))
	_area.custom_minimum_size = Vector2(0, _dp(132.0))
	for b: Button in [_done_btn, _cancel_btn]:
		b.custom_minimum_size = Vector2(_dp(46.0), _dp(46.0))
		b.add_theme_font_override("font", _font_bold)
		b.add_theme_font_size_override("font_size", int(_dp(15.0)))


func _make_button(label: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.92, 1.0, 0.92) if primary else Color(0.06, 0.08, 0.16, 0.95)
	sb.border_color = Color(0.10, 0.92, 1.0, 0.70)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = sb.bg_color.lightened(0.12)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	var ink := Color(0.02, 0.07, 0.10) if primary else C_INK
	b.add_theme_color_override("font_color", ink)
	b.add_theme_color_override("font_hover_color", ink)
	b.add_theme_color_override("font_pressed_color", ink)
	return b


func _load_font(path: String) -> Font:
	return load(path) as Font if ResourceLoader.exists(path) else null
