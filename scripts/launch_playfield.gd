class_name LaunchPlayfield
extends Control

signal first_interaction
signal pad_selected_for_edit(pad_idx: int)

const GRID_COLS := 4
const GRID_ROWS := 4
const MARGIN_X := 28.0
const HEADER_H := 30.0
const PAD_GAP := 10.0
const BOTTOM_PAD := 8.0

var launch_engine: LaunchPadEngine
var synth_engine: SynthEngine
var beat_engine: BeatEngine
var accent_color: Color = Color(0.10, 0.92, 1.0)

var edit_mode: bool = false
var selected_pad_idx: int = 0

var _interacted: bool = false
var _time: float = 0.0
var _touch_to_pad: Dictionary = {}   # touch_index -> pad_idx
var _mouse_pad: int = -1
var _ripples: Array[Dictionary] = []

var _font_bold: Font
var _font_mono: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font_bold = ThemeDB.fallback_font
	_font_mono = ThemeDB.fallback_font
	if ResourceLoader.exists("res://assets/fonts/ChakraPetch-Bold.ttf"):
		_font_bold = load("res://assets/fonts/ChakraPetch-Bold.ttf")
	if ResourceLoader.exists("res://assets/fonts/SpaceMono-Bold.ttf"):
		_font_mono = load("res://assets/fonts/SpaceMono-Bold.ttf")


func set_edit_mode(enabled: bool) -> void:
	edit_mode = enabled
	if edit_mode:
		release_active_pointers()
	queue_redraw()


func spawn_pad_ripple(pad_idx: int, col: Color) -> void:
	var r := _get_pad_rect(pad_idx)
	if r.size.x <= 2.0:
		return
	_ripples.append({
		"center": r.get_center(),
		"radius": minf(r.size.x, r.size.y) * 0.22,
		"max_radius": maxf(r.size.x, r.size.y) * 0.92,
		"color": col,
		"alpha": 0.92,
	})
	if _ripples.size() > 24:
		_ripples.pop_front()


func release_active_pointers() -> void:
	if launch_engine != null:
		for tid in _touch_to_pad.keys():
			launch_engine.release_pad(int(_touch_to_pad[tid]))
		if _mouse_pad >= 0:
			launch_engine.release_pad(_mouse_pad)
	_touch_to_pad.clear()
	_mouse_pad = -1


func _mark_interacted() -> void:
	if not _interacted:
		_interacted = true
		first_interaction.emit()


func _get_grid_rect() -> Rect2:
	var max_w := minf(size.x - MARGIN_X * 2.0, 980.0)
	var x0 := (size.x - max_w) * 0.5
	var y0 := HEADER_H + 8.0
	var h := maxf(size.y - y0 - BOTTOM_PAD, 160.0)
	return Rect2(x0, y0, maxf(max_w, 200.0), h)


func _get_pad_rect(idx: int) -> Rect2:
	var g := _get_grid_rect()
	var col := idx % GRID_COLS
	var row := int(idx / GRID_COLS)
	var cell_w := (g.size.x - PAD_GAP * float(GRID_COLS - 1)) / float(GRID_COLS)
	var cell_h := (g.size.y - PAD_GAP * float(GRID_ROWS - 1)) / float(GRID_ROWS)
	var px := g.position.x + float(col) * (cell_w + PAD_GAP)
	var py := g.position.y + float(row) * (cell_h + PAD_GAP)
	return Rect2(px, py, cell_w, cell_h)


func _hit_test_pad(local_pos: Vector2) -> int:
	var g := _get_grid_rect()
	if not g.has_point(local_pos):
		return -1
	for i in range(LaunchPadEngine.PAD_COUNT):
		if _get_pad_rect(i).has_point(local_pos):
			return i
	return -1


func _handle_pad_down(pad_idx: int) -> void:
	if pad_idx < 0 or launch_engine == null:
		return
	if edit_mode:
		selected_pad_idx = pad_idx
		pad_selected_for_edit.emit(pad_idx)
		spawn_pad_ripple(pad_idx, Color(1.0, 0.72, 0.18))
		queue_redraw()
		return
	launch_engine.press_pad(pad_idx)
	spawn_pad_ripple(pad_idx, launch_engine.get_pad_color(pad_idx))
	queue_redraw()


func _handle_pad_up(pad_idx: int) -> void:
	if pad_idx < 0 or launch_engine == null or edit_mode:
		return
	launch_engine.release_pad(pad_idx)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not visible or launch_engine == null:
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_mark_interacted()
			var p_idx := _hit_test_pad(st.position)
			if p_idx >= 0:
				_touch_to_pad[st.index] = p_idx
				_handle_pad_down(p_idx)
		else:
			if _touch_to_pad.has(st.index):
				var p_idx := int(_touch_to_pad[st.index])
				_touch_to_pad.erase(st.index)
				_handle_pad_up(p_idx)
		accept_event()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mark_interacted()
				var p_idx := _hit_test_pad(mb.position)
				_mouse_pad = p_idx
				if p_idx >= 0:
					_handle_pad_down(p_idx)
			else:
				if _mouse_pad >= 0:
					_handle_pad_up(_mouse_pad)
					_mouse_pad = -1
			accept_event()


func _process(delta: float) -> void:
	if not visible:
		return
	var dt := minf(delta, 0.05)
	_time += dt
	var idx := _ripples.size() - 1
	while idx >= 0:
		var rp: Dictionary = _ripples[idx]
		rp["radius"] = lerpf(float(rp["radius"]), float(rp["max_radius"]), clampf(dt * 7.0, 0.0, 1.0))
		rp["alpha"] = float(rp["alpha"]) - dt * 2.1
		if float(rp["alpha"]) <= 0.02:
			_ripples.remove_at(idx)
		idx -= 1
	queue_redraw()


func _draw() -> void:
	if launch_engine == null:
		return

	var g := _get_grid_rect()

	# Top status strip inside Launch Playfield: Beat LEDs + Mode/Chord readout
	var hdr_rect := Rect2(g.position.x, 4.0, g.size.x, HEADER_H - 2.0)
	var hdr_bg := Color(0.05, 0.06, 0.13, 0.78)
	var hdr_border := Color(1.0, 0.68, 0.18, 0.72) if edit_mode else Color(accent_color.r, accent_color.g, accent_color.b, 0.34)
	_draw_rounded_rect(hdr_rect, hdr_bg, hdr_border, 1.2, 8.0)

	# 4 Beat Clock LEDs on left of header
	var cur_beat := int(launch_engine.current_step / 4) % 4
	var led_x := hdr_rect.position.x + 12.0
	var led_y := hdr_rect.position.y + hdr_rect.size.y * 0.5
	for b in range(4):
		var is_cur := (b == cur_beat)
		var led_col := accent_color if b == 0 else Color(0.56, 0.86, 1.0)
		var rad := 5.2 if is_cur else 3.6
		draw_circle(Vector2(led_x + float(b) * 16.0, led_y), rad, Color(led_col.r, led_col.g, led_col.b, 0.96 if is_cur else 0.26))
		if is_cur:
			draw_circle(Vector2(led_x + float(b) * 16.0, led_y), rad + 3.0, Color(led_col.r, led_col.g, led_col.b, 0.24))

	var bpm_val := int(round(beat_engine.bpm)) if beat_engine != null else 118
	var q_name: String = LaunchPadEngine.QUANTIZE_NAMES[clampi(launch_engine.quantize_mode, 0, LaunchPadEngine.QUANTIZE_NAMES.size() - 1)]
	var status_txt := "EDIT MODE · PAD %02d SELECTED · CUSTOMIZE BELOW" % (selected_pad_idx + 1) if edit_mode else (
		"LAUNCH MATRIX · %d BPM · QUANT: %s" % [bpm_val, q_name]
	)
	var status_col := Color(1.0, 0.78, 0.28, 0.96) if edit_mode else Color(0.84, 0.94, 1.0, 0.90)
	draw_string(_font_bold, Vector2(led_x + 74.0, led_y + 4.5), status_txt, HORIZONTAL_ALIGNMENT_LEFT, g.size.x * 0.58, 12, status_col)

	var chord_now := launch_engine.get_active_chord_label()
	var right_txt := "CHORD: %s" % chord_now if not chord_now.is_empty() else "ROWS 1-2: CHORDS · ROWS 3-4: LOOPS"
	var right_col := Color(0.98, 0.42, 0.92, 0.95) if not chord_now.is_empty() else Color(0.62, 0.76, 0.92, 0.74)
	draw_string(_font_mono, Vector2(hdr_rect.position.x + hdr_rect.size.x * 0.48, led_y + 4.5), right_txt, HORIZONTAL_ALIGNMENT_RIGHT, hdr_rect.size.x * 0.50, 11, right_col)

	# Draw expanding ripples behind pad labels
	for rp in _ripples:
		var c: Color = rp["color"]
		var a: float = clampf(float(rp["alpha"]), 0.0, 1.0)
		draw_arc(rp["center"] as Vector2, float(rp["radius"]), 0.0, TAU, 36, Color(c.r, c.g, c.b, a * 0.55), 2.5, true)

	# Draw 4x4 Launch Pad Grid
	var q_prog := launch_engine.get_quantize_countdown_progress()
	var blink := 0.55 + 0.45 * sin(_time * 12.0)

	for i in range(LaunchPadEngine.PAD_COUNT):
		var r := _get_pad_rect(i)
		var pad := launch_engine.get_pad(i)
		var col := launch_engine.get_pad_color(i)
		var is_active := launch_engine.is_pad_active(i)
		var queued := launch_engine.get_pad_queued(i)
		var pulse := launch_engine.get_pad_pulse(i)
		var role := int(pad.get("role", LaunchPadEngine.PadRole.CHORD))
		var is_sel_edit := edit_mode and (i == selected_pad_idx)

		# Pad body fill & glow
		var bg_alpha := 0.78
		var fill_col := Color(0.05, 0.06, 0.13, bg_alpha)
		if is_active:
			fill_col = fill_col.lerp(Color(col.r, col.g, col.b, 0.42 + pulse * 0.24), 0.72)
		elif queued != 0:
			fill_col = fill_col.lerp(Color(col.r, col.g, col.b, 0.16 + blink * 0.14), 0.55)
		elif is_sel_edit:
			fill_col = fill_col.lerp(Color(1.0, 0.68, 0.16, 0.28), 0.65)

		var border_col := Color(col.r, col.g, col.b, 0.44)
		var border_w := 1.6
		if is_sel_edit:
			border_col = Color(1.0, 0.78, 0.22, 0.98)
			border_w = 2.8
		elif is_active:
			border_col = Color(col.r, col.g, col.b, 0.96).lerp(Color.WHITE, pulse * 0.45)
			border_w = 2.5
		elif queued != 0:
			border_col = Color(col.r, col.g, col.b, 0.65 + blink * 0.35)
			border_w = 2.2

		# Outer soft neon halo when active or selected
		if is_active or is_sel_edit:
			var halo_c := border_col
			halo_c.a = 0.20 + pulse * 0.22
			_draw_rounded_rect(r.grow(3.0), Color(0, 0, 0, 0), halo_c, 3.0, 12.0)

		_draw_rounded_rect(r, fill_col, border_col, border_w, 10.0)

		# Subtle top accent bar inside pad
		var top_bar := Rect2(r.position.x + 8.0, r.position.y + 5.0, r.size.x - 16.0, 3.0)
		draw_rect(top_bar, Color(col.r, col.g, col.b, 0.88 if is_active else 0.32), true)

		# Top-left Pad Index & Top-right Role Badge
		var badge_y := r.position.y + 21.0
		var num_str := "%02d" % (i + 1)
		draw_string(_font_mono, Vector2(r.position.x + 10.0, badge_y), num_str, HORIZONTAL_ALIGNMENT_LEFT, 28.0, 10, Color(col.r, col.g, col.b, 0.78))

		var role_txt := "LOOP"
		if role == LaunchPadEngine.PadRole.CHORD:
			role_txt = "PROG" if int(pad.get("chord_mode", 0)) == LaunchPadEngine.ChordPlayMode.PROGRESSION else "CHORD"
		if queued == 1:
			role_txt = "QUEUED"
		elif queued == -1:
			role_txt = "STOPPING"
		elif is_active:
			role_txt = "LIVE"
		var role_col := Color(1.0, 1.0, 1.0, 0.95) if (is_active or queued != 0) else Color(col.r, col.g, col.b, 0.76)
		if is_active and queued == 0:
			var dot_pos := Vector2(r.end.x - 42.0, badge_y - 3.5)
			draw_circle(dot_pos, 3.2, Color(1.0, 1.0, 1.0, 0.95))
			draw_circle(dot_pos, 5.4, Color(col.r, col.g, col.b, 0.45))
		draw_string(_font_mono, Vector2(r.position.x + 36.0, badge_y), role_txt, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 46.0, 10, role_col)

		# Center Main Pad Label
		var lbl := str(pad.get("label", "PAD"))
		var center_y := r.position.y + r.size.y * 0.54
		var main_col := Color.WHITE if is_active else Color(0.92, 0.97, 1.0, 0.94)
		var font_sz := 18 if lbl.length() <= 7 else (15 if lbl.length() <= 11 else 13)
		draw_string(_font_bold, Vector2(r.position.x + 8.0, center_y), lbl, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16.0, font_sz, main_col)

		# Sub-label (chord quality / progression / loop category)
		var sub_txt := launch_engine.get_pad_subtitle(i)
		var sub_y := r.position.y + r.size.y * 0.76
		var sub_col := Color(0.88, 0.95, 1.0, 0.88) if is_active else Color(0.66, 0.78, 0.92, 0.72)
		draw_string(_font_mono, Vector2(r.position.x + 8.0, sub_y), sub_txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16.0, 10, sub_col)

		# Bottom progress strip: Quantized countdown ring/bar OR Active BPM bar progress OR Progression step dots
		var prog_rect := Rect2(r.position.x + 10.0, r.end.y - 10.0, r.size.x - 20.0, 4.0)
		if queued != 0:
			draw_rect(prog_rect, Color(0.08, 0.10, 0.18, 0.85), true)
			var q_col := Color(1.0, 0.78, 0.22, 0.95) if queued == 1 else Color(1.0, 0.30, 0.42, 0.95)
			draw_rect(Rect2(prog_rect.position, Vector2(prog_rect.size.x * q_prog, prog_rect.size.y)), q_col, true)
			# Countdown ring around center
			var ring_rad := minf(r.size.x, r.size.y) * 0.34
			draw_arc(r.get_center(), ring_rad, -PI * 0.5, -PI * 0.5 + TAU * q_prog, 32, q_col, 2.4, true)
		elif is_active:
			draw_rect(prog_rect, Color(0.08, 0.10, 0.18, 0.75), true)
			draw_rect(Rect2(prog_rect.position, Vector2(prog_rect.size.x * launch_engine.bar_phase, prog_rect.size.y)), Color(col.r, col.g, col.b, 0.95), true)
			# Active BPM-synced pulse ring
			var pr := minf(r.size.x, r.size.y) * (0.28 + pulse * 0.12)
			draw_arc(r.get_center(), pr, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.24 + pulse * 0.38), 1.8, true)


var _draw_sb := StyleBoxFlat.new()


func _draw_rounded_rect(rect: Rect2, fill: Color, border: Color, border_w: float, radius: float) -> void:
	_draw_sb.bg_color = fill
	_draw_sb.border_color = border
	_draw_sb.set_border_width_all(int(round(border_w)))
	_draw_sb.set_corner_radius_all(int(round(radius)))
	draw_style_box(_draw_sb, rect)
