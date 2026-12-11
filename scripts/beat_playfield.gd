class_name BeatPlayfield
extends Control

signal first_interaction

const PAD_MARGIN_X := 28.0
const MATRIX_TOP := 8.0
const MATRIX_H := 92.0
const MATRIX_GAP := 10.0
const MUTE_COL_W := 44.0
const PAD_BOTTOM_MARGIN := 12.0
const MAX_PARTICLES := 180
const MAX_TRAIL_POINTS := 28

const LANES := [
	{"id": "kick",  "label": "KICK", "short": "K"},
	{"id": "snare", "label": "SNR",  "short": "S"},
	{"id": "hat",   "label": "HAT",  "short": "H"},
	{"id": "perc",  "label": "PERC", "short": "P"},
]

var beat_engine: BeatEngine
var synth_engine: SynthEngine
var accent_color: Color = Color(0.10, 0.92, 1.0)

var _mouse_down: bool = false
var _painting_lane: String = ""
var _paint_target_val: float = 0.0
var _last_painted_step: int = -1
var _active_touches: Dictionary = {}  # touch_index -> Vector2
var _primary_touch_id: int = -1
var _interacted: bool = false
var _time: float = 0.0
var _last_step_seen: int = -1

var _trail: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _burst_rings: Array[Dictionary] = []
var _wave_pts := PackedVector2Array()
var _font_label: Font
var _font_bold: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_wave_pts.resize(BeatEngine.SCOPE_SIZE)
	_font_label = ThemeDB.fallback_font
	_font_bold = ThemeDB.fallback_font
	if ResourceLoader.exists("res://assets/fonts/SpaceMono-Bold.ttf"):
		_font_label = load("res://assets/fonts/SpaceMono-Bold.ttf")
	if ResourceLoader.exists("res://assets/fonts/ChakraPetch-Bold.ttf"):
		_font_bold = load("res://assets/fonts/ChakraPetch-Bold.ttf")


func release_active_pointers() -> void:
	_mouse_down = false
	_painting_lane = ""
	_last_painted_step = -1
	_active_touches.clear()
	_primary_touch_id = -1
	if beat_engine != null:
		beat_engine.xy_touch_active = false
		if beat_engine.roll_mode != 0:
			beat_engine.roll_mode = 0


func _mark_interacted() -> void:
	if not _interacted:
		_interacted = true
		first_interaction.emit()


func _get_matrix_rect() -> Rect2:
	var w := maxf(size.x - PAD_MARGIN_X * 2.0, 80.0)
	return Rect2(PAD_MARGIN_X, MATRIX_TOP, w, MATRIX_H)


func _get_pad_rect() -> Rect2:
	var top_y := MATRIX_TOP + MATRIX_H + MATRIX_GAP
	var w := maxf(size.x - PAD_MARGIN_X * 2.0, 40.0)
	var h := maxf(size.y - top_y - PAD_BOTTOM_MARGIN, 40.0)
	return Rect2(PAD_MARGIN_X, top_y, w, h)


func _hit_test_matrix(local_pos: Vector2) -> Dictionary:
	var mat := _get_matrix_rect()
	if not mat.has_point(local_pos):
		return {}
	var row_h := mat.size.y / float(LANES.size())
	var row_idx := clampi(int((local_pos.y - mat.position.y) / maxf(row_h, 1.0)), 0, LANES.size() - 1)
	var lane_id := str(LANES[row_idx]["id"])
	if local_pos.x <= mat.position.x + MUTE_COL_W:
		return {"kind": "mute", "lane": lane_id, "row": row_idx}
	var grid_x := mat.position.x + MUTE_COL_W + 6.0
	var grid_w := maxf(mat.size.x - MUTE_COL_W - 6.0, 16.0)
	if local_pos.x < grid_x:
		return {}
	var step_idx := clampi(int(((local_pos.x - grid_x) / grid_w) * 16.0), 0, 15)
	return {"kind": "step", "lane": lane_id, "row": row_idx, "step": step_idx}


func _handle_matrix_press(hit: Dictionary, local_pos: Vector2) -> void:
	var lane := str(hit["lane"])
	if str(hit["kind"]) == "mute":
		var muted := beat_engine.toggle_lane_mute(lane)
		var col: Color = BeatPresets.DRUM_COLORS.get(lane, accent_color)
		_spawn_spark(local_pos, Color(0.5, 0.55, 0.65) if muted else col)
		queue_redraw()
		return
	var step_idx := int(hit["step"])
	var next_v := beat_engine.cycle_step_velocity(lane, step_idx)
	_painting_lane = lane
	_paint_target_val = next_v
	_last_painted_step = step_idx
	if next_v > 0.05:
		beat_engine.trigger_drum("rim" if (lane == "perc" and next_v < 0.88) else lane, next_v)
		_spawn_spark(local_pos, BeatPresets.DRUM_COLORS.get(lane, accent_color))
	queue_redraw()


func _handle_matrix_drag(local_pos: Vector2) -> void:
	if _painting_lane.is_empty():
		return
	var hit := _hit_test_matrix(local_pos)
	if hit.is_empty() or str(hit["kind"]) != "step":
		return
	var step_idx := int(hit["step"])
	if step_idx == _last_painted_step:
		return
	_last_painted_step = step_idx
	beat_engine.set_lane_step_value(_painting_lane, step_idx, _paint_target_val)
	if _paint_target_val > 0.05:
		_spawn_spark(local_pos, BeatPresets.DRUM_COLORS.get(_painting_lane, accent_color))
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if beat_engine == null:
		return

	# Multi-touch support: tap/drag sequencer matrix OR 1st finger sculpts XY, 2nd finger engages 1/16 live roll!
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if ev.pressed:
			_mark_interacted()
			var m_hit := _hit_test_matrix(ev.position)
			if not m_hit.is_empty() and _primary_touch_id == -1:
				_handle_matrix_press(m_hit, ev.position)
				accept_event()
				return
			_active_touches[ev.index] = ev.position
			if _primary_touch_id == -1:
				_primary_touch_id = ev.index
				_update_xy_from_pos(ev.position, false)
			else:
				beat_engine.roll_mode = 2
				_spawn_burst(ev.position, Color(1.0, 0.25, 0.85), 74.0)
		else:
			if not _painting_lane.is_empty() and not _active_touches.has(ev.index):
				_painting_lane = ""
				_last_painted_step = -1
				accept_event()
				return
			_active_touches.erase(ev.index)
			if ev.index == _primary_touch_id:
				_primary_touch_id = -1
				if not _active_touches.is_empty():
					var next_id: int = _active_touches.keys()[0]
					_primary_touch_id = next_id
					_update_xy_from_pos(_active_touches[next_id] as Vector2, true)
				else:
					beat_engine.xy_touch_active = false
			if _active_touches.size() < 2 and beat_engine.roll_mode == 2:
				beat_engine.roll_mode = 0
		accept_event()
		return

	if event is InputEventScreenDrag:
		var ev := event as InputEventScreenDrag
		if not _painting_lane.is_empty() and not _active_touches.has(ev.index):
			_handle_matrix_drag(ev.position)
			accept_event()
			return
		_active_touches[ev.index] = ev.position
		if ev.index == _primary_touch_id:
			_update_xy_from_pos(ev.position, true)
		accept_event()
		return

	# Desktop mouse: click/drag matrix OR left drag sculpts XY, right hold triggers live 1/16 stutter roll
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mark_interacted()
				var m_hit := _hit_test_matrix(mb.position)
				if not m_hit.is_empty():
					_handle_matrix_press(m_hit, mb.position)
					accept_event()
					return
				_mouse_down = true
				_update_xy_from_pos(mb.position, false)
			else:
				_mouse_down = false
				_painting_lane = ""
				_last_painted_step = -1
				beat_engine.xy_touch_active = false
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_mark_interacted()
				beat_engine.roll_mode = 2
				_spawn_burst(mb.position, Color(1.0, 0.25, 0.85), 78.0)
			else:
				beat_engine.roll_mode = 0
			accept_event()
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if not _painting_lane.is_empty():
			_handle_matrix_drag(mm.position)
		elif _mouse_down:
			_update_xy_from_pos(mm.position, true)


func _update_xy_from_pos(local_pos: Vector2, is_drag: bool) -> void:
	var pad := _get_pad_rect()
	var nx := clampf((local_pos.x - pad.position.x) / maxf(pad.size.x, 1.0), 0.0, 1.0)
	var ny := clampf(1.0 - (local_pos.y - pad.position.y) / maxf(pad.size.y, 1.0), 0.0, 1.0)
	var clamped_pos := Vector2(
		pad.position.x + nx * pad.size.x,
		pad.position.y + (1.0 - ny) * pad.size.y
	)

	beat_engine.ensure_audio_started()
	if not is_drag and not beat_engine.playing:
		beat_engine.set_playing(true)

	beat_engine.set_xy(nx, ny, true)

	var col := _get_xy_color(nx, ny)
	_append_trail(clamped_pos, col)
	if not is_drag:
		_spawn_burst(clamped_pos, col, 84.0)
	else:
		_spawn_spark(clamped_pos, col)


func _get_xy_color(nx: float, ny: float) -> Color:
	var c_low := Color(0.10, 0.92, 1.0)
	var c_high := Color(1.0, 0.22, 0.82)
	var c_bright := Color(0.55, 1.0, 0.24)
	return c_low.lerp(c_bright, nx * 0.65).lerp(c_high, ny * 0.65)


func _append_trail(pos: Vector2, col: Color) -> void:
	if not _trail.is_empty():
		var last: Dictionary = _trail[_trail.size() - 1]
		if ((last["pos"] as Vector2) - pos).length_squared() < 12.0:
			last["life"] = 1.0
			return
	_trail.append({
		"pos": pos,
		"life": 1.0,
		"color": col,
	})
	if _trail.size() > MAX_TRAIL_POINTS:
		_trail.pop_front()


func _spawn_spark(pos: Vector2, col: Color) -> void:
	if _particles.size() >= MAX_PARTICLES:
		_particles.pop_front()
	var ang := randf() * TAU
	var spd := randf_range(24.0, 110.0)
	_particles.append({
		"pos": pos + Vector2(randf_range(-5.0, 5.0), randf_range(-5.0, 5.0)),
		"vel": Vector2(cos(ang), sin(ang)) * spd,
		"life": 1.0,
		"decay": randf_range(1.8, 2.8),
		"radius": randf_range(2.2, 4.6),
		"color": col,
	})


func _spawn_burst(pos: Vector2, col: Color, max_r: float) -> void:
	if _burst_rings.size() >= 14:
		_burst_rings.pop_front()
	_burst_rings.append({
		"pos": pos,
		"radius": 10.0,
		"max_radius": max_r,
		"life": 1.0,
		"color": col,
	})
	for i in range(12):
		if _particles.size() >= MAX_PARTICLES:
			_particles.pop_front()
		var ang := (float(i) / 12.0) * TAU + randf_range(-0.15, 0.15)
		var spd := randf_range(95.0, 230.0)
		_particles.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"life": 1.0,
			"decay": randf_range(1.9, 2.8),
			"radius": randf_range(2.4, 4.5),
			"color": col.lerp(Color(1.0, 1.0, 1.0), 0.35 if (i % 3 == 0) else 0.0),
		})


func trigger_visual_hit(drum_id: String) -> void:
	var pad := _get_pad_rect()
	var puck := _get_puck_pos(pad)
	var col: Color = BeatPresets.DRUM_COLORS.get(drum_id, accent_color)
	_spawn_burst(puck, col, 96.0 if drum_id == "kick" else 68.0)


func _get_puck_pos(pad: Rect2) -> Vector2:
	var nx := beat_engine.xy_x if beat_engine != null else 0.68
	var ny := beat_engine.xy_y if beat_engine != null else 0.52
	return Vector2(
		pad.position.x + nx * pad.size.x,
		pad.position.y + (1.0 - ny) * pad.size.y
	)


func _process(delta: float) -> void:
	_time += delta
	var dt := minf(delta, 0.05)

	# Spawn synced beat pulse ring on kick/snare steps
	if beat_engine != null and beat_engine.playing:
		if beat_engine.current_step != _last_step_seen:
			_last_step_seen = beat_engine.current_step
			var pad := _get_pad_rect()
			var puck := _get_puck_pos(pad)
			if bool(beat_engine.last_step_hits.get("kick", false)):
				_spawn_burst(puck, beat_engine.get_pattern_accent(), 108.0)
			elif bool(beat_engine.last_step_hits.get("snare", false)) or bool(beat_engine.last_step_hits.get("clap", false)):
				_spawn_burst(puck, Color(1.0, 0.24, 0.82), 78.0)

	# Update particles
	var i := _particles.size() - 1
	while i >= 0:
		var p: Dictionary = _particles[i]
		var vel: Vector2 = p["vel"] as Vector2
		p["pos"] = (p["pos"] as Vector2) + vel * dt
		p["vel"] = vel * maxf(0.0, 1.0 - dt * 3.2)
		p["life"] = float(p["life"]) - float(p["decay"]) * dt
		if float(p["life"]) <= 0.0:
			_particles.remove_at(i)
		i -= 1

	# Update trail
	var t_idx := _trail.size() - 1
	while t_idx >= 0:
		var pt: Dictionary = _trail[t_idx]
		pt["life"] = float(pt["life"]) - dt * 2.2
		if float(pt["life"]) <= 0.0:
			_trail.remove_at(t_idx)
		t_idx -= 1

	# Update rings
	var r_idx := _burst_rings.size() - 1
	while r_idx >= 0:
		var ring: Dictionary = _burst_rings[r_idx]
		ring["life"] = float(ring["life"]) - dt * 2.5
		ring["radius"] = lerpf(float(ring["radius"]), float(ring["max_radius"]), clampf(dt * 9.0, 0.0, 1.0))
		if float(ring["life"]) <= 0.0:
			_burst_rings.remove_at(r_idx)
		r_idx -= 1

	if visible:
		queue_redraw()


func _draw() -> void:
	if size.x < 20.0 or size.y < 20.0:
		return

	var pad := _get_pad_rect()
	var pat_col := beat_engine.get_pattern_accent() if beat_engine != null else accent_color
	var kick_e := beat_engine.kick_env if beat_engine != null else 0.0
	var snare_e := beat_engine.snare_env if beat_engine != null else 0.0
	var beat_rms := beat_engine.rms_level if beat_engine != null else 0.0
	var is_playing := beat_engine.playing if beat_engine != null else false
	var is_rolling := beat_engine != null and beat_engine.roll_mode > 0
	var is_filling := beat_engine != null and beat_engine.fill_active

	# 1. Interactive 4-Lane x 16-Step Sequencer Matrix (tap steps to cycle OFF/NORM/ACCENT, tap lane to MUTE)
	_draw_step_matrix(pat_col, is_playing)

	# 2. XY Pad Frame & Reactive Neon Grid
	var bg_col := Color(0.025, 0.035, 0.09, 0.78)
	draw_rect(pad, bg_col, true)
	var frame_col := Color(1.0, 0.24, 0.84) if is_rolling else (Color(1.0, 0.66, 0.16) if is_filling else pat_col)
	var border_alpha := 0.48 + kick_e * 0.44 + (0.28 if (is_rolling or is_filling) else 0.0)
	draw_rect(pad, Color(frame_col.r, frame_col.g, frame_col.b, clampf(border_alpha, 0.0, 1.0)), false, 2.4 if (is_rolling or is_filling) else 1.8)

	# Quadrant grid lines (4x4) + crisp corner ticks
	for c in range(1, 4):
		var gx := pad.position.x + pad.size.x * (float(c) / 4.0)
		var is_mid := (c == 2)
		var a := (0.22 if is_mid else 0.08) + kick_e * 0.10
		draw_line(Vector2(gx, pad.position.y), Vector2(gx, pad.end.y), Color(frame_col.r, frame_col.g, frame_col.b, a), 1.4 if is_mid else 1.0)
	for r in range(1, 4):
		var gy := pad.position.y + pad.size.y * (float(r) / 4.0)
		var is_mid := (r == 2)
		var a := (0.22 if is_mid else 0.08) + snare_e * 0.10
		draw_line(Vector2(pad.position.x, gy), Vector2(pad.end.x, gy), Color(frame_col.r, frame_col.g, frame_col.b, a), 1.4 if is_mid else 1.0)

	# 3. Secondary Synced Synth Waveform (when synth voices/drones are active!)
	if synth_engine != null and synth_engine.rms_level > 0.01:
		_draw_waveform(pad, synth_engine.scope_samples, accent_color, 0.34, 2.0)

	# 4. Primary Beat Oscilloscope Waveform
	if beat_engine != null:
		_draw_waveform(pad, beat_engine.scope_samples, frame_col, 0.88, 3.6 + beat_rms * 2.8)

	# 5. Crisp Quadrant Labels (aligned cleanly to pad corners)
	var lbl_dim := Color(0.75, 0.88, 1.0, 0.48)
	draw_string(_font_label, Vector2(pad.position.x + 12.0, pad.position.y + 19.0), "DEEP DUB + HYPER FILLS", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, lbl_dim)
	draw_string(_font_label, Vector2(pad.end.x - 190.0, pad.position.y + 19.0), "CRISP DRIVE + HYPER FILLS", HORIZONTAL_ALIGNMENT_RIGHT, 178.0, 11, lbl_dim)
	draw_string(_font_label, Vector2(pad.position.x + 12.0, pad.end.y - 10.0), "WARM SUB · MINIMAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, lbl_dim)
	draw_string(_font_label, Vector2(pad.end.x - 180.0, pad.end.y - 10.0), "BRIGHT CUT · MINIMAL", HORIZONTAL_ALIGNMENT_RIGHT, 168.0, 11, lbl_dim)

	# 6. Neon Drag Ribbon Trail
	if _trail.size() >= 2:
		for k in range(_trail.size() - 1):
			var p0: Dictionary = _trail[k]
			var p1: Dictionary = _trail[k + 1]
			var a := minf(float(p0["life"]), float(p1["life"]))
			if a <= 0.02:
				continue
			var tc: Color = p1["color"]
			draw_line(p0["pos"] as Vector2, p1["pos"] as Vector2, Color(tc.r, tc.g, tc.b, a * 0.24), 12.0 * a + 2.0, true)
			draw_line(p0["pos"] as Vector2, p1["pos"] as Vector2, Color(tc.r, tc.g, tc.b, a * 0.72), 4.5 * a + 1.0, true)

	# 7. Shockwave Rings
	for ring in _burst_rings:
		var rc: Color = ring["color"]
		var rl: float = float(ring["life"])
		var rr: float = float(ring["radius"])
		var rp: Vector2 = ring["pos"]
		draw_arc(rp, rr, 0.0, TAU, 32, Color(rc.r, rc.g, rc.b, rl * 0.30), 5.0 * rl + 1.0, true)
		draw_arc(rp, rr, 0.0, TAU, 32, Color(0.96, 0.99, 1.0, rl * 0.72), 1.8 * rl + 0.5, true)

	# 8. Neon Particles
	for p in _particles:
		var pc: Color = p["color"]
		var pl: float = float(p["life"])
		var pp: Vector2 = p["pos"]
		var pr: float = float(p["radius"]) * pl
		draw_circle(pp, pr * 2.2, Color(pc.r, pc.g, pc.b, pl * 0.22))
		draw_circle(pp, maxf(pr, 1.2), Color(pc.r, pc.g, pc.b, pl * 0.85))

	# 9. Active XY Sculpting Puck & Crosshair Lasers
	var puck := _get_puck_pos(pad)
	var nx := beat_engine.xy_x if beat_engine != null else 0.68
	var ny := beat_engine.xy_y if beat_engine != null else 0.52
	var puck_col := _get_xy_color(nx, ny)
	var active_boost := 1.0 if (beat_engine != null and beat_engine.xy_touch_active) else 0.74
	var beat_pulse := 1.0 + kick_e * 0.32 + snare_e * 0.18

	draw_line(Vector2(puck.x, pad.position.y), Vector2(puck.x, pad.end.y), Color(puck_col.r, puck_col.g, puck_col.b, 0.28 * active_boost), 1.6)
	draw_line(Vector2(pad.position.x, puck.y), Vector2(pad.end.x, puck.y), Color(puck_col.r, puck_col.g, puck_col.b, 0.28 * active_boost), 1.6)

	var base_r := 24.0 * beat_pulse
	draw_circle(puck, base_r * 1.65, Color(puck_col.r, puck_col.g, puck_col.b, 0.14 * active_boost))
	draw_arc(puck, base_r * 1.25, 0.0, TAU, 36, Color(puck_col.r, puck_col.g, puck_col.b, 0.55 * active_boost), 2.4, true)
	draw_arc(puck, base_r * 0.78, 0.0, TAU, 32, Color(puck_col.r, puck_col.g, puck_col.b, 0.92), 3.0, true)
	draw_circle(puck, 8.0, Color(0.96, 0.99, 1.0, 0.96))

	# Live parameter readout tag near puck
	var cut_pct := int(round(nx * 100.0))
	var nrg_pct := int(round(ny * 100.0))
	var dub_pct := int(round(clampf((ny - 0.42) / 0.58, 0.0, 1.0) * 100.0))
	var tag := "CUT %d%% · NRG %d%% · DUB %d%%" % [cut_pct, nrg_pct, dub_pct]
	if is_rolling:
		var r_lbl := "1/32 ROLL · " if beat_engine.roll_mode == 3 else ("1/16 ROLL · " if beat_engine.roll_mode == 2 else "1/8 ROLL · ")
		tag = r_lbl + tag
	elif is_filling:
		tag = "LIVE FILL · " + tag
	var tag_w := float(tag.length()) * 7.4 + 14.0
	var tag_x := clampf(puck.x - tag_w * 0.5, pad.position.x + 8.0, pad.end.x - tag_w - 8.0)
	var tag_y := maxf(puck.y - base_r - 12.0, pad.position.y + 38.0)
	var pill_rect := Rect2(tag_x - 6.0, tag_y - 13.0, tag_w, 18.0)
	draw_rect(pill_rect, Color(0.02, 0.03, 0.08, 0.86), true)
	draw_rect(pill_rect, Color(puck_col.r, puck_col.g, puck_col.b, 0.55), false, 1.0)
	draw_string(_font_label, Vector2(tag_x, tag_y), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, puck_col.lerp(Color(1.0, 1.0, 1.0), 0.25))


func _draw_step_matrix(pat_col: Color, is_playing: bool) -> void:
	var mat := _get_matrix_rect()
	var row_gap := 3.0
	var row_h := (mat.size.y - row_gap * 3.0) / 4.0
	var grid_x := mat.position.x + MUTE_COL_W + 6.0
	var grid_w := maxf(mat.size.x - MUTE_COL_W - 6.0, 16.0)
	var col_gap := 3.0
	var cell_w := (grid_w - col_gap * 15.0) / 16.0
	var cur_step := beat_engine.current_step if beat_engine != null else 0

	# Subtle backing plate
	draw_rect(Rect2(mat.position - Vector2(2.0, 2.0), mat.size + Vector2(4.0, 4.0)), Color(0.025, 0.035, 0.085, 0.72), true)

	for r in range(LANES.size()):
		var lane_def: Dictionary = LANES[r]
		var lane_id := str(lane_def["id"])
		var lane_label := str(lane_def["label"])
		var lane_col: Color = BeatPresets.DRUM_COLORS.get(lane_id, pat_col)
		var ry := mat.position.y + float(r) * (row_h + row_gap)
		var is_muted := beat_engine != null and beat_engine.is_lane_muted(lane_id)

		var env_v := 0.0
		if beat_engine != null and not is_muted:
			match lane_id:
				"kick":
					env_v = beat_engine.kick_env
				"snare":
					env_v = beat_engine.snare_env
				"hat":
					env_v = beat_engine.hat_env
				"perc":
					env_v = beat_engine.perc_env

		# Left lane mute button pill
		var mute_rect := Rect2(mat.position.x, ry, MUTE_COL_W, row_h)
		var m_bg := Color(0.05, 0.06, 0.12, 0.90) if is_muted else Color(lane_col.r * 0.18, lane_col.g * 0.18, lane_col.b * 0.22, 0.90 + env_v * 0.10)
		var m_bd := Color(0.35, 0.38, 0.48, 0.45) if is_muted else Color(lane_col.r, lane_col.g, lane_col.b, 0.55 + env_v * 0.45)
		draw_rect(mute_rect, m_bg, true)
		draw_rect(mute_rect, m_bd, false, 1.5 if env_v > 0.2 else 1.0)
		var txt_col := Color(0.45, 0.48, 0.58, 0.65) if is_muted else lane_col.lerp(Color(1.0, 1.0, 1.0), env_v * 0.5)
		draw_string(_font_bold, Vector2(mute_rect.position.x + 1.0, ry + row_h * 0.5 + 4.0), lane_label, HORIZONTAL_ALIGNMENT_CENTER, MUTE_COL_W - 2.0, 10, txt_col)
		if is_muted:
			draw_line(Vector2(mute_rect.position.x + 6.0, ry + row_h * 0.5), Vector2(mute_rect.end.x - 6.0, ry + row_h * 0.5), Color(1.0, 0.30, 0.40, 0.85), 1.5)

		# 16 interactive step cells (OFF / GHOST / NORM / ACCENT)
		for s in range(16):
			var cx := grid_x + float(s) * (cell_w + col_gap)
			var rect := Rect2(cx, ry, cell_w, row_h)
			var is_beat_group := ((s / 4) % 2) == 0
			var is_current := is_playing and (s == cur_step)
			var val := beat_engine.get_lane_step_value(lane_id, s) if beat_engine != null else 0.0
			var is_on := val > 0.05
			var is_ghost := is_on and val < 0.55
			var is_accent := val >= 0.88

			var bg := Color(0.055, 0.075, 0.15, 0.88) if is_beat_group else Color(0.04, 0.055, 0.12, 0.88)
			if is_on and not is_ghost:
				var alpha_fill := (0.20 if is_muted else (0.78 if is_accent else 0.48)) + (0.18 if is_current else 0.0)
				bg = Color(lane_col.r, lane_col.g, lane_col.b, clampf(alpha_fill, 0.0, 0.96))
			elif is_current:
				bg = Color(pat_col.r, pat_col.g, pat_col.b, 0.24)
			draw_rect(rect, bg, true)

			if is_ghost:
				var g_h := row_h * 0.44
				var g_a := (0.18 if is_muted else 0.46) + (0.18 if is_current else 0.0)
				draw_rect(Rect2(cx + 1.5, ry + row_h - g_h - 1.0, cell_w - 3.0, g_h), Color(lane_col.r, lane_col.g, lane_col.b, clampf(g_a, 0.0, 0.85)), true)

			if is_accent and not is_muted:
				# Crisp bright top pip for accented hits
				draw_rect(Rect2(cx + 3.0, ry + 2.0, cell_w - 6.0, 2.5), Color(0.96, 1.0, 1.0, 0.90), true)

			var b_col := Color(0.96, 1.0, 1.0, 0.92) if is_current else (Color(lane_col.r, lane_col.g, lane_col.b, 0.35 if is_muted else (0.48 if is_ghost else 0.72)) if is_on else Color(0.24, 0.32, 0.50, 0.36 if (s % 4 == 0) else 0.20))
			draw_rect(rect, b_col, false, 1.6 if is_current else 1.0)


func _draw_waveform(pad: Rect2, samples: PackedFloat32Array, col: Color, alpha: float, width: float) -> void:
	var n := samples.size()
	if n < 4:
		return
	var mid_y := pad.position.y + pad.size.y * 0.5
	var amp_px := pad.size.y * 0.34
	if _wave_pts.size() != n:
		_wave_pts.resize(n)
	var inv_n := 1.0 / float(n - 1)
	for i in range(n):
		var t := float(i) * inv_n
		var x := pad.position.x + t * pad.size.x
		var y := mid_y - clampf(samples[i], -1.0, 1.0) * amp_px
		_wave_pts[i] = Vector2(x, y)
	draw_polyline(_wave_pts, Color(col.r, col.g, col.b, alpha * 0.22), width * 2.4, true)
	draw_polyline(_wave_pts, Color(col.r, col.g, col.b, alpha * 0.78), width, true)
	draw_polyline(_wave_pts, Color(0.92, 0.98, 1.0, alpha * 0.85), maxf(width * 0.38, 1.2), true)
