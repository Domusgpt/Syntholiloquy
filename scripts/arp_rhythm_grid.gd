class_name ArpRhythmGrid
extends Control

signal step_changed(step_idx: int, new_state: int)

enum StepState {
	REST = 0,
	PLAY = 1,
	ACCENT = 2,
	TIE = 3,
}

var steps: PackedInt32Array = PackedInt32Array()
var step_length: int = 8
var active_step: int = -1
var arp_active: bool = false
var accent_color: Color = Color(0.68, 0.38, 1.0)

var _hover_idx: int = -1
var _last_drawn_step: int = -2
var _last_drawn_active: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(280.0, 28.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Click/Tap Steps: Play · Accent · Tie · Rest (Right-Click = Rest)"
	if steps.size() < 16:
		steps.resize(16)
		steps.fill(StepState.PLAY)


func set_pattern(new_steps: PackedInt32Array, new_len: int, col: Color) -> void:
	var changed := (new_len != step_length) or (col != accent_color) or (steps.size() != 16)
	if steps.size() != 16:
		steps.resize(16)
	for i in range(16):
		var v := int(new_steps[i]) if i < new_steps.size() else StepState.PLAY
		if steps[i] != v:
			steps[i] = v
			changed = true
	step_length = 16 if new_len >= 16 else 8
	accent_color = col
	if changed and is_visible_in_tree():
		queue_redraw()


func update_playhead(step_idx: int, is_active: bool) -> void:
	if step_idx == _last_drawn_step and is_active == _last_drawn_active:
		return
	active_step = step_idx
	arp_active = is_active
	_last_drawn_step = step_idx
	_last_drawn_active = is_active
	if is_visible_in_tree():
		queue_redraw()


func _pos_to_step(local_pos: Vector2) -> int:
	if size.x <= 4.0 or step_length <= 0:
		return -1
	var idx := int(floor((local_pos.x / size.x) * float(step_length)))
	return clampi(idx, 0, step_length - 1)


func _cycle_step(idx: int, force_rest: bool = false) -> void:
	if idx < 0 or idx >= step_length:
		return
	if steps.size() < 16:
		steps.resize(16)
		steps.fill(StepState.PLAY)
	var cur := int(steps[idx])
	var nxt: int
	if force_rest:
		nxt = StepState.REST
	else:
		# Musical cycle: PLAY -> ACCENT -> TIE -> REST -> PLAY
		match cur:
			StepState.PLAY:
				nxt = StepState.ACCENT
			StepState.ACCENT:
				nxt = StepState.TIE
			StepState.TIE:
				nxt = StepState.REST
			_:
				nxt = StepState.PLAY
	steps[idx] = nxt
	step_changed.emit(idx, nxt)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var hi := _pos_to_step(mm.position)
		if hi != _hover_idx:
			_hover_idx = hi
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var idx := _pos_to_step(mb.position)
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_cycle_step(idx, false)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				_cycle_step(idx, true)
				accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			var idx := _pos_to_step(st.position)
			_cycle_step(idx, false)
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		if _hover_idx != -1:
			_hover_idx = -1
			queue_redraw()


func _draw() -> void:
	if size.x < 16.0 or size.y < 10.0:
		return

	var w := size.x
	var h := size.y
	var n := maxi(step_length, 1)
	var gap := 3.0 if n <= 8 else 2.0
	var cell_w := (w - gap * float(n - 1)) / float(n)
	if cell_w < 4.0:
		cell_w = 4.0

	var col_play := accent_color
	var col_accent := Color(1.0, 0.34, 0.88).lerp(Color(1.0, 0.85, 0.35), 0.35)
	var col_tie := Color(0.14, 0.94, 1.0)

	for i in range(n):
		var x := float(i) * (cell_w + gap)
		var st := int(steps[i]) if i < steps.size() else StepState.PLAY
		var is_cur := arp_active and (active_step == i)
		var is_downbeat := (i % 4) == 0

		# Base dark recessed slot
		var bg_col := Color(0.06, 0.08, 0.16, 0.92) if is_downbeat else Color(0.04, 0.05, 0.11, 0.88)
		if i == _hover_idx:
			bg_col = bg_col.lightened(0.10)
		var cell_rect := Rect2(x, 1.0, cell_w, h - 2.0)
		draw_rect(cell_rect, bg_col, true)

		var border_col := Color(0.28, 0.38, 0.58, 0.55) if is_downbeat else Color(0.20, 0.26, 0.42, 0.42)
		if is_cur:
			border_col = Color(1.0, 1.0, 1.0, 0.95)
		draw_rect(cell_rect, border_col, false, 1.4 if is_cur else 1.0)

		# State visual encoding
		if st == StepState.PLAY:
			var bar_h := (h - 6.0) * 0.62
			var bar_y := h - 3.0 - bar_h
			var c := col_play.lightened(0.22) if is_cur else col_play
			draw_rect(Rect2(x + 2.0, bar_y, maxf(cell_w - 4.0, 2.0), bar_h), Color(c.r, c.g, c.b, 0.82), true)
			draw_rect(Rect2(x + 2.0, bar_y, maxf(cell_w - 4.0, 2.0), 2.0), Color(0.92, 0.98, 1.0, 0.85), true)
		elif st == StepState.ACCENT:
			var bar_h := h - 5.0
			var bar_y := 2.5
			var c := col_accent.lightened(0.20) if is_cur else col_accent
			draw_rect(Rect2(x + 1.5, bar_y, maxf(cell_w - 3.0, 2.0), bar_h), Color(c.r, c.g, c.b, 0.92), true)
			draw_rect(Rect2(x + 1.5, bar_y, maxf(cell_w - 3.0, 2.0), 3.0), Color(1.0, 1.0, 1.0, 0.96), true)
		elif st == StepState.TIE:
			# Glowing horizontal bridge connecting from the previous step
			var mid_y := h * 0.5
			var bridge_h := 6.0
			var c := col_tie.lightened(0.22) if is_cur else col_tie
			draw_rect(Rect2(x - gap, mid_y - bridge_h * 0.5, cell_w + gap - 2.0, bridge_h), Color(c.r, c.g, c.b, 0.72), true)
			draw_rect(Rect2(x - gap, mid_y - 1.0, cell_w + gap - 2.0, 2.0), Color(0.90, 0.99, 1.0, 0.88), true)
		else:
			# REST: subtle dim center dot
			draw_rect(Rect2(x + cell_w * 0.5 - 1.5, h * 0.5 - 1.5, 3.0, 3.0), Color(0.35, 0.42, 0.58, 0.45), true)

		# Playhead glow overlay
		if is_cur:
			draw_rect(cell_rect, Color(1.0, 1.0, 1.0, 0.16), true)
