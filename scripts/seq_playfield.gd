class_name SeqPlayfield
extends Control

signal first_interaction

const MARGIN_X := 24.0
const TOP_BAR_Y := 6.0
const TOP_BAR_H := 26.0
const GRID_GAP := 8.0
const RAIL_W := 52.0
const BOTTOM_PAD := 10.0

const DRUM_LABELS: Array[String] = ["KICK", "SNR", "HAT", "PERC"]
const DRUM_IDS: Array[String] = ["kick", "snare", "hat", "perc"]

var step_sequencer: StepSequencer
var synth_engine: SynthEngine
var beat_engine: BeatEngine
var accent_color: Color = Color(0.10, 0.92, 1.0)

var _view_bar: int = 0
var _auto_follow_bar: bool = true
var _interacted: bool = false
var _time: float = 0.0
var _last_step_drawn: int = -1

# Drag-paint state
var _painting: bool = false
var _paint_kind: String = ""   # "synth" or "beat"
var _paint_row: int = -1
var _paint_val: float = 0.0
var _last_painted_step: int = -1
var _paint_touch_idx: int = -1

var _font_mono: Font
var _font_bold: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font_mono = ThemeDB.fallback_font
	_font_bold = ThemeDB.fallback_font
	if ResourceLoader.exists("res://assets/fonts/SpaceMono-Bold.ttf"):
		_font_mono = load("res://assets/fonts/SpaceMono-Bold.ttf")
	if ResourceLoader.exists("res://assets/fonts/ChakraPetch-Bold.ttf"):
		_font_bold = load("res://assets/fonts/ChakraPetch-Bold.ttf")


func _mark_interacted() -> void:
	if not _interacted:
		_interacted = true
		first_interaction.emit()


func release_active_pointers() -> void:
	_painting = false
	_paint_kind = ""
	_paint_row = -1
	_last_painted_step = -1
	_paint_touch_idx = -1


func _get_timeline_rect() -> Rect2:
	var w := maxf(size.x - MARGIN_X * 2.0, 120.0)
	return Rect2(MARGIN_X, TOP_BAR_Y, w, TOP_BAR_H)


func _get_synth_grid_rect() -> Rect2:
	var top_y := TOP_BAR_Y + TOP_BAR_H + GRID_GAP
	var avail_h := maxf(size.y - top_y - BOTTOM_PAD, 120.0)
	var synth_h := avail_h * 0.64
	var w := maxf(size.x - MARGIN_X * 2.0, 120.0)
	return Rect2(MARGIN_X, top_y, w, synth_h)


func _get_beat_grid_rect() -> Rect2:
	var sg := _get_synth_grid_rect()
	var top_y := sg.end.y + GRID_GAP
	var h := maxf(size.y - top_y - BOTTOM_PAD, 60.0)
	var w := maxf(size.x - MARGIN_X * 2.0, 120.0)
	return Rect2(MARGIN_X, top_y, w, h)


func _hit_test(local_pos: Vector2) -> Dictionary:
	if step_sequencer == null:
		return {}
	var tl := _get_timeline_rect()
	if tl.has_point(local_pos):
		var bars := step_sequencer.bar_count
		var bar_w := tl.size.x / float(maxi(bars, 1))
		var b_idx := clampi(int((local_pos.x - tl.position.x) / maxf(bar_w, 1.0)), 0, bars - 1)
		return {"kind": "bar_tab", "bar": b_idx}

	var sg := _get_synth_grid_rect()
	if sg.has_point(local_pos):
		var rows := StepSequencer.MELODY_ROWS
		var row_h := sg.size.y / float(rows)
		# Visual row 0 is top (highest pitch -> melody row 7)
		var vis_r := clampi(int((local_pos.y - sg.position.y) / maxf(row_h, 1.0)), 0, rows - 1)
		var mel_r := (rows - 1) - vis_r
		if local_pos.x <= sg.position.x + RAIL_W:
			return {"kind": "synth_preview", "row": mel_r}
		var gx := sg.position.x + RAIL_W + 6.0
		var gw := maxf(sg.size.x - RAIL_W - 6.0, 16.0)
		if local_pos.x < gx:
			return {}
		var step_local := clampi(int(((local_pos.x - gx) / gw) * 16.0), 0, 15)
		return {"kind": "synth", "row": mel_r, "step": _view_bar * 16 + step_local}

	var bg := _get_beat_grid_rect()
	if bg.has_point(local_pos):
		var lanes := StepSequencer.DRUM_LANE_COUNT
		var row_h := bg.size.y / float(lanes)
		var lane := clampi(int((local_pos.y - bg.position.y) / maxf(row_h, 1.0)), 0, lanes - 1)
		if local_pos.x <= bg.position.x + RAIL_W:
			return {"kind": "beat_preview", "row": lane}
		var gx := bg.position.x + RAIL_W + 6.0
		var gw := maxf(bg.size.x - RAIL_W - 6.0, 16.0)
		if local_pos.x < gx:
			return {}
		var step_local := clampi(int(((local_pos.x - gx) / gw) * 16.0), 0, 15)
		return {"kind": "beat", "row": lane, "step": _view_bar * 16 + step_local}

	return {}


func _handle_press(local_pos: Vector2) -> void:
	var hit := _hit_test(local_pos)
	if hit.is_empty():
		return
	var kind := str(hit["kind"])
	if kind == "bar_tab":
		var clicked_bar := int(hit["bar"])
		_view_bar = clicked_bar
		_auto_follow_bar = (step_sequencer.playing and clicked_bar == step_sequencer.get_current_bar())
		queue_redraw()
		return
	if kind == "synth_preview":
		var row := int(hit["row"])
		if synth_engine != null:
			var midi := step_sequencer.get_row_midi(row)
			synth_engine.trigger_sequencer_note(midi, 0.85, 0.22, row % SynthPresets.VOICE_COLORS.size())
			if step_sequencer.recording:
				step_sequencer.capture_synth_note(midi, 0.88)
		queue_redraw()
		return
	if kind == "beat_preview":
		var lane := int(hit["row"])
		if beat_engine != null:
			var did := DRUM_IDS[clampi(lane, 0, DRUM_IDS.size() - 1)]
			beat_engine.trigger_drum("hat_c" if did == "hat" else did, 0.95, false)
		queue_redraw()
		return
	if kind == "synth":
		var row := int(hit["row"])
		var step := int(hit["step"])
		var next_v := step_sequencer.toggle_synth_cell(step, row)
		_painting = true
		_paint_kind = "synth"
		_paint_row = row
		_paint_val = next_v
		_last_painted_step = step
		if next_v > 0.05 and synth_engine != null:
			synth_engine.trigger_sequencer_note(step_sequencer.get_row_midi(row), next_v, 0.16, row % SynthPresets.VOICE_COLORS.size())
		queue_redraw()
		return
	if kind == "beat":
		var lane := int(hit["row"])
		var step := int(hit["step"])
		var next_v := step_sequencer.toggle_beat_cell(step, lane)
		_painting = true
		_paint_kind = "beat"
		_paint_row = lane
		_paint_val = next_v
		_last_painted_step = step
		if next_v > 0.05 and beat_engine != null:
			var did := DRUM_IDS[clampi(lane, 0, DRUM_IDS.size() - 1)]
			beat_engine.trigger_drum("hat_c" if did == "hat" else did, next_v, true)
		queue_redraw()


func _handle_drag(local_pos: Vector2) -> void:
	if not _painting or step_sequencer == null:
		return
	var hit := _hit_test(local_pos)
	if hit.is_empty():
		return
	if str(hit["kind"]) != _paint_kind:
		return
	var step := int(hit["step"])
	var row := int(hit["row"])
	if step == _last_painted_step and row == _paint_row:
		return
	_last_painted_step = step
	_paint_row = row
	if _paint_kind == "synth":
		step_sequencer.set_synth_cell(step, row, _paint_val, -1)
	elif _paint_kind == "beat":
		step_sequencer.set_beat_cell(step, row, _paint_val)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not visible or step_sequencer == null:
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_mark_interacted()
			if _paint_touch_idx == -1:
				_paint_touch_idx = st.index
				_handle_press(st.position)
		elif st.index == _paint_touch_idx:
			release_active_pointers()
		accept_event()
		return

	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _paint_touch_idx:
			_handle_drag(sd.position)
		accept_event()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mark_interacted()
				_handle_press(mb.position)
			else:
				release_active_pointers()
			accept_event()
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _painting:
			_handle_drag(mm.position)
			accept_event()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += minf(delta, 0.05)
	if step_sequencer != null:
		if _view_bar >= step_sequencer.bar_count:
			_view_bar = 0
		if step_sequencer.playing:
			var cur_bar := step_sequencer.get_current_bar()
			if _auto_follow_bar and cur_bar != _view_bar:
				_view_bar = cur_bar
			if step_sequencer.current_step != _last_step_drawn or step_sequencer.recording:
				_last_step_drawn = step_sequencer.current_step
				queue_redraw()
		elif step_sequencer.recording:
			queue_redraw()


func _draw() -> void:
	if size.x < 40.0 or size.y < 40.0 or step_sequencer == null:
		return

	var is_playing := step_sequencer.playing
	var is_rec := step_sequencer.recording
	var cur_step := step_sequencer.current_step
	var bars := step_sequencer.bar_count
	var view_start := _view_bar * 16

	# 1. Top Loop Timeline & Bar Page Selector
	var tl := _get_timeline_rect()
	draw_rect(tl, Color(0.03, 0.04, 0.10, 0.88), true)
	var bar_gap := 4.0
	var bar_w := (tl.size.x - bar_gap * float(maxi(bars - 1, 0))) / float(maxi(bars, 1))
	for b in range(bars):
		var bx := tl.position.x + float(b) * (bar_w + bar_gap)
		var brect := Rect2(bx, tl.position.y, bar_w, tl.size.y)
		var is_sel := (b == _view_bar)
		var is_play_bar := is_playing and (step_sequencer.get_current_bar() == b)
		var density := step_sequencer.get_bar_density(b)
		var bg := Color(accent_color.r, accent_color.g, accent_color.b, 0.20) if is_sel else Color(0.05, 0.07, 0.15, 0.85)
		if is_rec and is_play_bar:
			bg = Color(1.0, 0.20, 0.36, 0.28)
		draw_rect(brect, bg, true)
		var bd := Color(1.0, 0.26, 0.42, 0.92) if (is_rec and is_play_bar) else (Color(accent_color.r, accent_color.g, accent_color.b, 0.88) if is_sel else Color(0.28, 0.38, 0.58, 0.45))
		draw_rect(brect, bd, false, 1.6 if is_sel else 1.0)

		# Mini note-density pips along bottom of bar tab
		var pips := mini(density, 12)
		if pips > 0:
			var pip_w := minf((bar_w - 16.0) / 12.0, 8.0)
			for pi in range(pips):
				draw_rect(Rect2(bx + 8.0 + float(pi) * (pip_w + 2.0), brect.end.y - 4.5, pip_w, 2.5), Color(accent_color.r, accent_color.g, accent_color.b, 0.78), true)

		var lbl := "BAR %d" % (b + 1)
		if is_rec and is_play_bar:
			lbl = "● REC BAR %d" % (b + 1)
		elif is_play_bar:
			lbl = "▶ BAR %d" % (b + 1)
		draw_string(_font_bold, Vector2(bx + 6.0, brect.position.y + 16.5), lbl, HORIZONTAL_ALIGNMENT_CENTER, bar_w - 12.0, 11, Color(0.95, 0.99, 1.0, 0.96) if is_sel else Color(0.72, 0.82, 0.96, 0.78))

	# Sweeping global loop playhead across timeline
	if is_playing:
		var ph_x := tl.position.x + step_sequencer.loop_phase * tl.size.x
		draw_line(Vector2(ph_x, tl.position.y), Vector2(ph_x, tl.end.y), Color(1.0, 0.30, 0.50, 0.95) if is_rec else Color(1.0, 1.0, 1.0, 0.92), 2.2)

	# 2. Melodic 8-Row x 16-Step Synth Sequencer Grid
	var sg := _get_synth_grid_rect()
	draw_rect(sg.grow(2.0), Color(0.025, 0.035, 0.09, 0.82), true)
	var frame_col := Color(1.0, 0.24, 0.42, 0.65 + 0.25 * sin(_time * 7.0)) if is_rec else Color(accent_color.r, accent_color.g, accent_color.b, 0.42)
	draw_rect(sg.grow(2.0), frame_col, false, 1.8 if is_rec else 1.2)

	var rows := StepSequencer.MELODY_ROWS
	var row_gap := 2.5
	var row_h := (sg.size.y - row_gap * float(rows - 1)) / float(rows)
	var gx := sg.position.x + RAIL_W + 6.0
	var gw := maxf(sg.size.x - RAIL_W - 6.0, 16.0)
	var col_gap := 3.0
	var cell_w := (gw - col_gap * 15.0) / 16.0

	for vis_r in range(rows):
		var mel_r := (rows - 1) - vis_r
		var ry := sg.position.y + float(vis_r) * (row_h + row_gap)
		var row_col: Color = SynthPresets.VOICE_COLORS[mel_r % SynthPresets.VOICE_COLORS.size()]
		var note_lbl := step_sequencer.get_row_label(mel_r)

		# Left pitch rail button
		var rail_rect := Rect2(sg.position.x, ry, RAIL_W, row_h)
		var rail_bg := Color(row_col.r * 0.16, row_col.g * 0.16, row_col.b * 0.22, 0.92) if not step_sequencer.synth_muted else Color(0.06, 0.07, 0.12, 0.72)
		draw_rect(rail_rect, rail_bg, true)
		draw_rect(rail_rect, Color(row_col.r, row_col.g, row_col.b, 0.50 if not step_sequencer.synth_muted else 0.22), false, 1.0)
		var txt_c := row_col.lerp(Color(1.0, 1.0, 1.0), 0.35) if not step_sequencer.synth_muted else Color(0.45, 0.50, 0.60, 0.55)
		draw_string(_font_mono, Vector2(rail_rect.position.x + 2.0, ry + row_h * 0.5 + 4.0), note_lbl, HORIZONTAL_ALIGNMENT_CENTER, RAIL_W - 4.0, 10, txt_c)

		for s_loc in range(16):
			var s_abs := view_start + s_loc
			var cx := gx + float(s_loc) * (cell_w + col_gap)
			var crect := Rect2(cx, ry, cell_w, row_h)
			var is_beat_grp := ((s_loc / 4) % 2) == 0
			var is_cur := is_playing and (s_abs == cur_step)
			var vel := step_sequencer.get_synth_cell(s_abs, mel_r)
			var is_on := vel > 0.05
			var is_acc := vel >= 0.90

			var c_bg := Color(0.055, 0.075, 0.15, 0.88) if is_beat_grp else Color(0.04, 0.055, 0.12, 0.88)
			if is_on:
				var a := (0.22 if step_sequencer.synth_muted else (0.82 if is_acc else 0.52)) + (0.16 if is_cur else 0.0)
				c_bg = Color(row_col.r, row_col.g, row_col.b, clampf(a, 0.0, 0.98))
			elif is_cur:
				c_bg = Color(accent_color.r, accent_color.g, accent_color.b, 0.22)
			draw_rect(crect, c_bg, true)

			if is_acc and not step_sequencer.synth_muted:
				draw_rect(Rect2(cx + 3.0, ry + 2.0, cell_w - 6.0, 2.5), Color(0.96, 1.0, 1.0, 0.90), true)

			var b_c := Color(0.98, 1.0, 1.0, 0.92) if is_cur else (Color(row_col.r, row_col.g, row_col.b, 0.35 if step_sequencer.synth_muted else 0.78) if is_on else Color(0.24, 0.32, 0.50, 0.35 if (s_loc % 4 == 0) else 0.18))
			draw_rect(crect, b_c, false, 1.5 if is_cur else 1.0)

	# 3. Beat 4-Row x 16-Step Drum Loop Grid
	var bg_rect := _get_beat_grid_rect()
	draw_rect(bg_rect.grow(2.0), Color(0.025, 0.035, 0.09, 0.82), true)
	draw_rect(bg_rect.grow(2.0), Color(0.95, 0.26, 0.84, 0.40), false, 1.2)

	var b_lanes := StepSequencer.DRUM_LANE_COUNT
	var b_row_h := (bg_rect.size.y - row_gap * float(b_lanes - 1)) / float(b_lanes)
	for l in range(b_lanes):
		var ry := bg_rect.position.y + float(l) * (b_row_h + row_gap)
		var did := DRUM_IDS[l]
		var l_col: Color = BeatPresets.DRUM_COLORS.get(did, accent_color)

		var rail_rect := Rect2(bg_rect.position.x, ry, RAIL_W, b_row_h)
		var r_bg := Color(l_col.r * 0.18, l_col.g * 0.18, l_col.b * 0.22, 0.92) if not step_sequencer.beat_muted else Color(0.06, 0.07, 0.12, 0.72)
		draw_rect(rail_rect, r_bg, true)
		draw_rect(rail_rect, Color(l_col.r, l_col.g, l_col.b, 0.55 if not step_sequencer.beat_muted else 0.22), false, 1.0)
		var txt_c := l_col.lerp(Color(1.0, 1.0, 1.0), 0.30) if not step_sequencer.beat_muted else Color(0.45, 0.50, 0.60, 0.55)
		draw_string(_font_bold, Vector2(rail_rect.position.x + 2.0, ry + b_row_h * 0.5 + 4.0), DRUM_LABELS[l], HORIZONTAL_ALIGNMENT_CENTER, RAIL_W - 4.0, 10, txt_c)

		for s_loc in range(16):
			var s_abs := view_start + s_loc
			var cx := gx + float(s_loc) * (cell_w + col_gap)
			var crect := Rect2(cx, ry, cell_w, b_row_h)
			var is_beat_grp := ((s_loc / 4) % 2) == 0
			var is_cur := is_playing and (s_abs == cur_step)
			var vel := step_sequencer.get_beat_cell(s_abs, l)
			var is_on := vel > 0.05
			var is_acc := vel >= 0.90

			var c_bg := Color(0.055, 0.075, 0.15, 0.88) if is_beat_grp else Color(0.04, 0.055, 0.12, 0.88)
			if is_on:
				var a := (0.22 if step_sequencer.beat_muted else (0.82 if is_acc else 0.50)) + (0.16 if is_cur else 0.0)
				c_bg = Color(l_col.r, l_col.g, l_col.b, clampf(a, 0.0, 0.98))
			elif is_cur:
				c_bg = Color(0.95, 0.26, 0.84, 0.22)
			draw_rect(crect, c_bg, true)

			if is_acc and not step_sequencer.beat_muted:
				draw_rect(Rect2(cx + 3.0, ry + 2.0, cell_w - 6.0, 2.5), Color(0.96, 1.0, 1.0, 0.90), true)

			var b_c := Color(0.98, 1.0, 1.0, 0.92) if is_cur else (Color(l_col.r, l_col.g, l_col.b, 0.35 if step_sequencer.beat_muted else 0.78) if is_on else Color(0.24, 0.32, 0.50, 0.35 if (s_loc % 4 == 0) else 0.18))
			draw_rect(crect, b_c, false, 1.5 if is_cur else 1.0)

	# 4. Subtle empty-grid guidance badge so musicians can start immediately
	if not step_sequencer.has_any_data():
		var hint_w := minf(sg.size.x - 40.0, 560.0)
		var hint_h := 30.0
		var hint_rect := Rect2(
			sg.position.x + (sg.size.x - hint_w) * 0.5,
			sg.position.y + (sg.size.y - hint_h) * 0.5,
			hint_w,
			hint_h
		)
		draw_rect(hint_rect, Color(0.02, 0.03, 0.09, 0.84), true)
		draw_rect(hint_rect, Color(accent_color.r, accent_color.g, accent_color.b, 0.55), false, 1.2)
		draw_string(
			_font_bold,
			Vector2(hint_rect.position.x + 8.0, hint_rect.position.y + 20.0),
			"TAP OR DRAG CELLS TO PAINT  ·  PRESS GROOVE FOR STARTER LOOP  ·  EXPORT .MID FOR DAW",
			HORIZONTAL_ALIGNMENT_CENTER,
			hint_w - 16.0,
			11,
			Color(0.86, 0.96, 1.0, 0.92)
		)
