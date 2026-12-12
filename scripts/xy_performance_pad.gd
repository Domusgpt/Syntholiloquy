class_name XyPerformancePad
extends Control

signal first_interaction
signal morph_changed(x_val: float, y_val: float, weight: float, active_count: int)

const PAD_MARGIN_X := 24.0
const PAD_MARGIN_TOP := 6.0
const PAD_MARGIN_BOTTOM := 10.0
const MAX_PUCKS := 6
const MAX_PARTICLES := 220
const MAX_TRAIL_POINTS := 24
const PUCK_GRAB_RADIUS := 42.0

const KEY_PLAY_ORDER := [
	KEY_A, KEY_S, KEY_D, KEY_F, KEY_G, KEY_H, KEY_J, KEY_K
]

const PARAM_DEFS := [
	{"id": SynthEngine.XyParam.FILTER_CUTOFF, "name": "FILTER CUTOFF", "short": "CUTOFF", "min_lbl": "DARK", "max_lbl": "BRIGHT"},
	{"id": SynthEngine.XyParam.RESONANCE,     "name": "RESONANCE",     "short": "RES",    "min_lbl": "FLAT", "max_lbl": "ACID"},
	{"id": SynthEngine.XyParam.REVERB_DEPTH,  "name": "REVERB DEPTH",  "short": "REVERB", "min_lbl": "DRY",  "max_lbl": "VAST"},
	{"id": SynthEngine.XyParam.ECHO_MIX,      "name": "ECHO MIX",      "short": "ECHO",   "min_lbl": "DRY",  "max_lbl": "DUB"},
	{"id": SynthEngine.XyParam.STEREO_WIDTH,  "name": "STEREO WIDTH",  "short": "WIDTH",  "min_lbl": "MONO", "max_lbl": "ULTRA"},
	{"id": SynthEngine.XyParam.DRIVE_WARMTH,  "name": "DRIVE / WARMTH","short": "DRIVE",  "min_lbl": "CLEAN","max_lbl": "SAT"},
	{"id": SynthEngine.XyParam.LFO_RATE,      "name": "LFO RATE",      "short": "LFO HZ", "min_lbl": "SLOW", "max_lbl": "FAST"},
	{"id": SynthEngine.XyParam.PITCH_BEND,    "name": "PITCH BEND",    "short": "PITCH",  "min_lbl": "-12ST","max_lbl": "+12ST"},
	{"id": SynthEngine.XyParam.UNISON_DETUNE, "name": "UNISON DETUNE", "short": "DETUNE", "min_lbl": "TIGHT","max_lbl": "SUPER"},
]

enum PadMode {
	AXES = 0,
	PRESET_MORPH = 1,
}

const MORPH_Y_DEFS := [
	{"id": SynthEngine.MorphYTarget.BRIGHTNESS,    "name": "BRIGHTNESS",     "short": "BRIGHT", "min_lbl": "DARK",  "max_lbl": "OPEN"},
	{"id": SynthEngine.MorphYTarget.RESONANCE,     "name": "RESONANCE",      "short": "RES",    "min_lbl": "FLAT",  "max_lbl": "ACID"},
	{"id": SynthEngine.MorphYTarget.REVERB_DEPTH,  "name": "REVERB DEPTH",   "short": "REVERB", "min_lbl": "DRY",   "max_lbl": "VAST"},
	{"id": SynthEngine.MorphYTarget.ECHO_MIX,      "name": "ECHO MIX",       "short": "ECHO",   "min_lbl": "DRY",   "max_lbl": "DUB"},
	{"id": SynthEngine.MorphYTarget.DRIVE_WARMTH,  "name": "DRIVE / WARMTH", "short": "DRIVE",  "min_lbl": "CLEAN", "max_lbl": "SAT"},
	{"id": SynthEngine.MorphYTarget.STEREO_WIDTH,  "name": "STEREO WIDTH",   "short": "WIDTH",  "min_lbl": "MONO",  "max_lbl": "ULTRA"},
	{"id": SynthEngine.MorphYTarget.LFO_RATE,      "name": "LFO RATE",       "short": "LFO HZ", "min_lbl": "SLOW",  "max_lbl": "FAST"},
	{"id": SynthEngine.MorphYTarget.UNISON_DETUNE, "name": "UNISON DETUNE",  "short": "DETUNE", "min_lbl": "TIGHT", "max_lbl": "SUPER"},
]

var synth_engine: SynthEngine
var beat_engine: BeatEngine
var loop_recorder: LoopRecorder
var accent_color: Color = Color(0.10, 0.92, 1.0)

var pad_mode: int = PadMode.AXES
var x_param: int = SynthEngine.XyParam.FILTER_CUTOFF
var y_param: int = SynthEngine.XyParam.RESONANCE
var latch_enabled: bool = false

# Preset Morph (State A <-> State B) metadata & persistent position
var morph_y_target: int = SynthEngine.MorphYTarget.BRIGHTNESS
var morph_preset_a_name: String = "Cyberpunk Bass"
var morph_preset_a_cat: String = "BASS"
var morph_preset_a_color: Color = Color(0.10, 0.92, 1.0)
var morph_preset_b_name: String = "Ambient Pad"
var morph_preset_b_cat: String = "PAD"
var morph_preset_b_color: Color = Color(1.0, 0.22, 0.78)
var morph_anchor: Vector2 = Vector2(0.5, 0.5)

# Smooth composite output
var composite_x: float = 0.5
var composite_y: float = 0.5
var morph_weight: float = 0.0

var _pucks: Array[Dictionary] = []
var _next_puck_uid: int = 1
var _color_seq: int = 0
var _active_keys: Dictionary = {}
var _mouse_puck_uid: int = -1
var _touch_to_puck: Dictionary = {}  # touch_index -> puck_uid
var _last_tap_msec: int = 0
var _last_tap_puck_uid: int = -1
var _interacted: bool = false
var _time: float = 0.0
var _last_beat_step: int = -1
var _kick_pulse: float = 0.0

var _particles: Array[Dictionary] = []
var _ripples: Array[Dictionary] = []
var _scope_pts := PackedVector2Array()
var _centroid_pts := PackedVector2Array()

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
	_scope_pts.resize(96)
	_centroid_pts.resize(5)


static func get_param_def(param_id: int) -> Dictionary:
	for d in PARAM_DEFS:
		if int(d["id"]) == param_id:
			return d
	return PARAM_DEFS[0]


static func get_morph_y_def(target_id: int) -> Dictionary:
	for d in MORPH_Y_DEFS:
		if int(d["id"]) == target_id:
			return d
	return MORPH_Y_DEFS[0]


static func format_morph_y_value(target_id: int, norm_val: float) -> String:
	var n := clampf(norm_val, 0.0, 1.0)
	match target_id:
		SynthEngine.MorphYTarget.BRIGHTNESS:
			var pct := int(round((n - 0.5) * 200.0))
			if absi(pct) <= 2:
				return "0%"
			return "%+d%%" % pct
		SynthEngine.MorphYTarget.STEREO_WIDTH:
			return "%d%%" % int(round(n * 200.0))
		SynthEngine.MorphYTarget.LFO_RATE:
			var rate := 0.5 * pow(32.0, n)
			return "%.1fHz" % rate
		_:
			return "%d%%" % int(round(n * 100.0))


static func format_param_value(param_id: int, norm_val: float) -> String:
	var n := clampf(norm_val, 0.0, 1.0)
	match param_id:
		SynthEngine.XyParam.FILTER_CUTOFF:
			var hz := 65.0 * pow(2.0, n * 7.2)
			if hz >= 1000.0:
				return "%.1fkHz" % (hz / 1000.0)
			return "%dHz" % int(round(hz))
		SynthEngine.XyParam.STEREO_WIDTH:
			return "%d%%" % int(round(n * 200.0))
		SynthEngine.XyParam.LFO_RATE:
			var rate := 0.5 * pow(32.0, n)
			return "%.1fHz" % rate
		SynthEngine.XyParam.PITCH_BEND:
			var semi := SynthEngine.xy_norm_to_pitch_bend_semi(n)
			if absf(semi) < 0.08:
				return "0.0st"
			return "%+.1fst" % semi
		_:
			return "%d%%" % int(round(n * 100.0))


func set_pad_mode(mode: int) -> void:
	pad_mode = clampi(mode, PadMode.AXES, PadMode.PRESET_MORPH)
	if pad_mode == PadMode.PRESET_MORPH:
		composite_x = morph_anchor.x
		composite_y = morph_anchor.y
	_push_morph_to_synth()
	queue_redraw()


func set_morph_y_target(target_id: int) -> void:
	morph_y_target = clampi(target_id, 0, MORPH_Y_DEFS.size() - 1)
	_push_morph_to_synth()
	queue_redraw()


func set_morph_presets_meta(name_a: String, cat_a: String, col_a: Color, name_b: String, cat_b: String, col_b: Color) -> void:
	morph_preset_a_name = name_a
	morph_preset_a_cat = cat_a
	morph_preset_a_color = col_a
	morph_preset_b_name = name_b
	morph_preset_b_cat = cat_b
	morph_preset_b_color = col_b
	# Ensure A and B hues stay visually distinct on the pad
	var va := Vector3(morph_preset_a_color.r, morph_preset_a_color.g, morph_preset_a_color.b)
	var vb := Vector3(morph_preset_b_color.r, morph_preset_b_color.g, morph_preset_b_color.b)
	if va.distance_to(vb) < 0.22:
		morph_preset_a_color = Color(0.10, 0.92, 1.0)
		morph_preset_b_color = Color(1.0, 0.22, 0.78)
	queue_redraw()


func set_morph_position(nx: float, ny: float) -> void:
	morph_anchor = Vector2(clampf(nx, 0.0, 1.0), clampf(ny, 0.0, 1.0))
	if pad_mode == PadMode.PRESET_MORPH and get_active_puck_count() == 0:
		composite_x = morph_anchor.x
		composite_y = morph_anchor.y
		_push_morph_to_synth()
	queue_redraw()


func set_axes(new_x: int, new_y: int) -> void:
	x_param = clampi(new_x, 0, PARAM_DEFS.size() - 1)
	y_param = clampi(new_y, 0, PARAM_DEFS.size() - 1)
	_push_morph_to_synth()
	queue_redraw()


func set_latch_enabled(enabled: bool) -> void:
	latch_enabled = enabled
	if not latch_enabled:
		# Release any latched pucks that aren't currently held by a finger/mouse
		for p in _pucks:
			if bool(p["latched"]) and str(p["pointer_id"]).is_empty():
				p["latched"] = false
				p["releasing"] = true
	queue_redraw()


func clear_all_pucks() -> void:
	for p in _pucks:
		var pad := _get_pad_rect()
		var px := _norm_to_px(pad, p["pos"] as Vector2)
		_spawn_ripple(px, p["color"] as Color, 72.0)
	_pucks.clear()
	_touch_to_puck.clear()
	_mouse_puck_uid = -1
	if pad_mode == PadMode.PRESET_MORPH:
		morph_anchor = Vector2(0.5, 0.5)
		composite_x = 0.5
		composite_y = 0.5
	_push_morph_to_synth()
	queue_redraw()


func release_non_latched_pointers() -> void:
	_touch_to_puck.clear()
	_mouse_puck_uid = -1
	for p in _pucks:
		if not str(p["pointer_id"]).is_empty():
			p["pointer_id"] = ""
			if not latch_enabled:
				p["latched"] = false
				p["releasing"] = true
			else:
				p["latched"] = true
	for kc in _active_keys.keys():
		if synth_engine != null:
			synth_engine.release_voice("key_%d" % int(kc))
	_active_keys.clear()


func get_active_puck_count() -> int:
	var c := 0
	for p in _pucks:
		if not bool(p["releasing"]):
			c += 1
	return c


func has_latched_pucks() -> bool:
	for p in _pucks:
		if bool(p["latched"]) and not bool(p["releasing"]):
			return true
	return false


func _mark_interacted() -> void:
	if not _interacted:
		_interacted = true
		first_interaction.emit()


func _get_pad_rect() -> Rect2:
	var w := maxf(size.x - PAD_MARGIN_X * 2.0, 80.0)
	var h := maxf(size.y - PAD_MARGIN_TOP - PAD_MARGIN_BOTTOM, 60.0)
	return Rect2(PAD_MARGIN_X, PAD_MARGIN_TOP, w, h)


func _px_to_norm(pad: Rect2, local_pos: Vector2) -> Vector2:
	var nx := clampf((local_pos.x - pad.position.x) / maxf(pad.size.x, 1.0), 0.0, 1.0)
	var ny := clampf(1.0 - (local_pos.y - pad.position.y) / maxf(pad.size.y, 1.0), 0.0, 1.0)
	return Vector2(nx, ny)


func _norm_to_px(pad: Rect2, norm: Vector2) -> Vector2:
	return Vector2(
		pad.position.x + clampf(norm.x, 0.0, 1.0) * pad.size.x,
		pad.position.y + (1.0 - clampf(norm.y, 0.0, 1.0)) * pad.size.y
	)


func _find_puck_by_uid(uid: int) -> Dictionary:
	for p in _pucks:
		if int(p["uid"]) == uid:
			return p
	return {}


func _find_nearest_free_puck(pad: Rect2, local_pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d := PUCK_GRAB_RADIUS
	for p in _pucks:
		if bool(p["releasing"]):
			continue
		if not str(p["pointer_id"]).is_empty():
			continue
		var p_px := _norm_to_px(pad, p["pos"] as Vector2)
		var d := p_px.distance_to(local_pos)
		if d < best_d:
			best_d = d
			best = p
	return best


func _assign_slot() -> int:
	var used: Dictionary = {}
	for p in _pucks:
		if not bool(p["releasing"]):
			used[int(p["slot"])] = true
	for s in range(1, MAX_PUCKS + 1):
		if not used.has(s):
			return s
	return 1


func _spawn_or_grab_puck(pointer_id: String, local_pos: Vector2, allow_double_tap_remove: bool) -> int:
	var pad := _get_pad_rect()
	var norm := _px_to_norm(pad, local_pos)
	var clamped_px := _norm_to_px(pad, norm)

	# Grab an existing latched puck if touching near it
	var near := _find_nearest_free_puck(pad, clamped_px)
	if not near.is_empty():
		var uid := int(near["uid"])
		var now := Time.get_ticks_msec()
		if allow_double_tap_remove and uid == _last_tap_puck_uid and (now - _last_tap_msec) < 300:
			_last_tap_puck_uid = -1
			near["latched"] = false
			near["releasing"] = true
			near["pointer_id"] = ""
			_spawn_ripple(clamped_px, near["color"] as Color, 82.0)
			return -1
		_last_tap_puck_uid = uid
		_last_tap_msec = now
		near["pointer_id"] = pointer_id
		near["target"] = norm
		near["releasing"] = false
		near["energy"] = 1.0
		_spawn_ripple(clamped_px, near["color"] as Color, 68.0)
		return uid

	# Cap active pucks by recycling oldest latched puck if full
	var active_count := get_active_puck_count()
	if active_count >= MAX_PUCKS:
		for i in range(_pucks.size()):
			var cand: Dictionary = _pucks[i]
			if str(cand["pointer_id"]).is_empty():
				_pucks.remove_at(i)
				break

	var uid := _next_puck_uid
	_next_puck_uid += 1
	var col: Color = morph_preset_a_color.lerp(morph_preset_b_color, norm.x) if pad_mode == PadMode.PRESET_MORPH else SynthPresets.VOICE_COLORS[_color_seq % SynthPresets.VOICE_COLORS.size()]
	_color_seq += 1
	var slot := _assign_slot()

	var puck := {
		"uid": uid,
		"slot": slot,
		"pointer_id": pointer_id,
		"latched": latch_enabled,
		"releasing": false,
		"target": norm,
		"pos": norm,
		"vel": Vector2.ZERO,
		"energy": 1.0,
		"alpha": 1.0,
		"color": col,
		"trail": [{"pos": norm, "life": 1.0}],
	}
	_pucks.append(puck)
	_spawn_ripple(clamped_px, col, 96.0)
	_spawn_burst_particles(clamped_px, col, 14)
	return uid


func _move_puck(uid: int, local_pos: Vector2) -> void:
	if uid < 0:
		return
	var p := _find_puck_by_uid(uid)
	if p.is_empty():
		return
	var pad := _get_pad_rect()
	var norm := _px_to_norm(pad, local_pos)
	p["target"] = norm
	p["energy"] = 1.0
	p["releasing"] = false


func _release_puck(uid: int) -> void:
	if uid < 0:
		return
	var p := _find_puck_by_uid(uid)
	if p.is_empty():
		return
	p["pointer_id"] = ""
	if latch_enabled:
		p["latched"] = true
		var pad := _get_pad_rect()
		var px := _norm_to_px(pad, p["pos"] as Vector2)
		_spawn_ripple(px, p["color"] as Color, 56.0)
	else:
		p["latched"] = false
		p["releasing"] = true


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return

	# Multi-touch (mobile / tablet)
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		var pid := "touch_%d" % st.index
		if st.pressed:
			_mark_interacted()
			var uid := _spawn_or_grab_puck(pid, st.position, true)
			if uid >= 0:
				_touch_to_puck[st.index] = uid
		else:
			if _touch_to_puck.has(st.index):
				var uid := int(_touch_to_puck[st.index])
				_touch_to_puck.erase(st.index)
				_release_puck(uid)
		accept_event()
		return

	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _touch_to_puck.has(sd.index):
			_move_puck(int(_touch_to_puck[sd.index]), sd.position)
		accept_event()
		return

	# Desktop mouse (left drag = puck; right click on latched puck = remove it)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mark_interacted()
				_mouse_puck_uid = _spawn_or_grab_puck("mouse", mb.position, mb.double_click)
			else:
				if _mouse_puck_uid >= 0:
					_release_puck(_mouse_puck_uid)
					_mouse_puck_uid = -1
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var pad := _get_pad_rect()
			var near := _find_nearest_free_puck(pad, mb.position)
			if not near.is_empty():
				near["latched"] = false
				near["releasing"] = true
				near["pointer_id"] = ""
				_spawn_ripple(_norm_to_px(pad, near["pos"] as Vector2), near["color"] as Color, 76.0)
			accept_event()
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _mouse_puck_uid >= 0:
			_move_puck(_mouse_puck_uid, mm.position)
			accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if synth_engine == null or not visible:
		return
	if event is InputEventKey:
		if get_viewport().gui_get_focus_owner() is LineEdit:
			return
		var ke := event as InputEventKey
		if ke.echo:
			return
		var idx := KEY_PLAY_ORDER.find(ke.keycode)
		if idx != -1:
			var vid := "key_%d" % ke.keycode
			if ke.pressed:
				_mark_interacted()
				_active_keys[ke.keycode] = true
				var nx := float(idx) / float(KEY_PLAY_ORDER.size() - 1)
				var ny := 0.34
				synth_engine.report_touch_velocity(clampf(0.32 + float(_active_keys.size()) * 0.14, 0.25, 0.92))
				synth_engine.trigger_or_update_voice(vid, nx, ny)
				if loop_recorder != null:
					loop_recorder.record_voice_event(vid, true, nx, ny)
			else:
				_active_keys.erase(ke.keycode)
				if loop_recorder != null:
					loop_recorder.record_voice_event(vid, false, 0.0, 0.0)
				synth_engine.release_voice(vid)
			get_viewport().set_input_as_handled()


func _spawn_ripple(pos: Vector2, col: Color, max_r: float) -> void:
	if _ripples.size() >= 18:
		_ripples.pop_front()
	_ripples.append({
		"pos": pos,
		"radius": 8.0,
		"max_radius": max_r,
		"life": 1.0,
		"color": col,
	})


func _spawn_burst_particles(pos: Vector2, col: Color, count: int) -> void:
	for i in range(count):
		if _particles.size() >= MAX_PARTICLES:
			_particles.pop_front()
		var ang := (float(i) / float(maxi(count, 1))) * TAU + randf_range(-0.18, 0.18)
		var spd := randf_range(65.0, 195.0)
		_particles.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"life": 1.0,
			"decay": randf_range(1.8, 2.9),
			"radius": randf_range(2.0, 4.4),
			"color": col.lerp(Color(1.0, 1.0, 1.0), 0.35 if (i % 3 == 0) else 0.0),
		})


func _spawn_trail_spark(pos: Vector2, vel_dir: Vector2, col: Color) -> void:
	if _particles.size() >= MAX_PARTICLES:
		_particles.pop_front()
	var jitter := Vector2(randf_range(-38.0, 38.0), randf_range(-38.0, 38.0))
	_particles.append({
		"pos": pos + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0)),
		"vel": -vel_dir * randf_range(20.0, 75.0) + jitter,
		"life": 1.0,
		"decay": randf_range(2.0, 3.2),
		"radius": randf_range(1.8, 3.8),
		"color": col,
	})


func _push_morph_to_synth() -> void:
	if synth_engine == null:
		return
	if pad_mode == PadMode.PRESET_MORPH:
		synth_engine.clear_xy_morph()
		synth_engine.set_preset_morph(visible, composite_x, composite_y, morph_y_target)
	else:
		synth_engine.set_preset_morph(false, composite_x, composite_y, morph_y_target)
		synth_engine.set_xy_morph(x_param, composite_x, y_param, composite_y, morph_weight)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt

	var is_pm := (pad_mode == PadMode.PRESET_MORPH)

	# Sync beat kick pulse for subtle reactive grid glow
	_kick_pulse = maxf(0.0, _kick_pulse - dt * 3.6)
	if beat_engine != null and beat_engine.playing:
		if beat_engine.current_step != _last_beat_step:
			_last_beat_step = beat_engine.current_step
			if bool(beat_engine.last_step_hits.get("kick", false)):
				_kick_pulse = 1.0
				if visible and (not _pucks.is_empty() or is_pm):
					var pad := _get_pad_rect()
					var cp := _norm_to_px(pad, Vector2(composite_x, composite_y))
					var r_col := morph_preset_a_color.lerp(morph_preset_b_color, composite_x) if is_pm else accent_color
					_spawn_ripple(cp, r_col, 118.0)

	# Critically-damped glide/inertia physics for every puck (smooth, fluid, zero zipper noise)
	var pad := _get_pad_rect()
	var sum_x := 0.0
	var sum_y := 0.0
	var weight_sum := 0.0
	var active_count := 0

	var i := _pucks.size() - 1
	while i >= 0:
		var p: Dictionary = _pucks[i]
		var target: Vector2 = p["target"] as Vector2
		var pos: Vector2 = p["pos"] as Vector2
		var vel: Vector2 = p["vel"] as Vector2

		# Spring-damper glide (natural frequency ~16 rad/s, critically damped -> silky fast response)
		var stiffness := 240.0
		var damping := 28.0
		var accel := (target - pos) * stiffness - vel * damping
		vel += accel * dt
		pos += vel * dt
		pos.x = clampf(pos.x, 0.0, 1.0)
		pos.y = clampf(pos.y, 0.0, 1.0)
		p["pos"] = pos
		p["vel"] = vel
		if is_pm:
			p["color"] = morph_preset_a_color.lerp(morph_preset_b_color, pos.x)

		var is_rel := bool(p["releasing"])
		var is_held := not str(p["pointer_id"]).is_empty()
		if is_rel:
			var a := float(p["alpha"]) - dt * 3.6
			p["alpha"] = maxf(0.0, a)
			p["energy"] = maxf(0.0, float(p["energy"]) - dt * 3.0)
			if a <= 0.005:
				_pucks.remove_at(i)
				i -= 1
				continue
		else:
			active_count += 1
			var w := 1.15 if is_held else 1.0
			sum_x += pos.x * w
			sum_y += pos.y * w
			weight_sum += w
			p["energy"] = lerpf(float(p["energy"]), 1.0 if is_held else 0.72, clampf(dt * 8.0, 0.0, 1.0))

		# Trail & particle emission when puck glides
		var trail: Array = p["trail"]
		var spd := vel.length()
		if visible and not is_rel:
			var need_pt := trail.is_empty()
			if not need_pt:
				var last_pt: Vector2 = (trail[trail.size() - 1] as Dictionary)["pos"] as Vector2
				need_pt = (last_pt - pos).length_squared() > 0.00012
			if need_pt:
				trail.append({"pos": pos, "life": 1.0})
				if trail.size() > MAX_TRAIL_POINTS:
					trail.pop_front()
			if spd > 0.14:
				var px := _norm_to_px(pad, pos)
				var v_px := Vector2(vel.x * pad.size.x, -vel.y * pad.size.y)
				_spawn_trail_spark(px, v_px.normalized(), p["color"] as Color)

		var t_i := trail.size() - 1
		while t_i >= 0:
			var td: Dictionary = trail[t_i]
			td["life"] = float(td["life"]) - dt * (2.6 if is_rel else 1.8)
			if float(td["life"]) <= 0.0:
				trail.remove_at(t_i)
			t_i -= 1

		i -= 1

	# Smooth composite morph target & blend weight (0 when idle in AXES; persistent in PRESET_MORPH)
	var target_weight := 1.0 if (active_count > 0 or is_pm) else 0.0
	var weight_rate := 16.0 if active_count > 0 else 5.5
	morph_weight = lerpf(morph_weight, target_weight, clampf(dt * weight_rate, 0.0, 1.0))
	if morph_weight < 0.001 and active_count == 0 and not is_pm:
		morph_weight = 0.0

	if weight_sum > 0.001:
		var tgt_x := clampf(sum_x / weight_sum, 0.0, 1.0)
		var tgt_y := clampf(sum_y / weight_sum, 0.0, 1.0)
		var comp_c := clampf(dt * 22.0, 0.0, 1.0)
		composite_x = lerpf(composite_x, tgt_x, comp_c)
		composite_y = lerpf(composite_y, tgt_y, comp_c)
		if is_pm:
			morph_anchor = Vector2(composite_x, composite_y)
	elif is_pm:
		var comp_c := clampf(dt * 14.0, 0.0, 1.0)
		composite_x = lerpf(composite_x, morph_anchor.x, comp_c)
		composite_y = lerpf(composite_y, morph_anchor.y, comp_c)

	_push_morph_to_synth()
	morph_changed.emit(composite_x, composite_y, morph_weight, active_count)

	# Update particles & ripples
	var pi := _particles.size() - 1
	while pi >= 0:
		var pt: Dictionary = _particles[pi]
		var pv: Vector2 = pt["vel"] as Vector2
		pt["pos"] = (pt["pos"] as Vector2) + pv * dt
		pt["vel"] = pv * maxf(0.0, 1.0 - dt * 3.4)
		pt["life"] = float(pt["life"]) - float(pt["decay"]) * dt
		if float(pt["life"]) <= 0.0:
			_particles.remove_at(pi)
		pi -= 1

	var ri := _ripples.size() - 1
	while ri >= 0:
		var rp: Dictionary = _ripples[ri]
		rp["life"] = float(rp["life"]) - dt * 2.1
		rp["radius"] = lerpf(float(rp["max_radius"]), 8.0, maxf(0.0, float(rp["life"])))
		if float(rp["life"]) <= 0.0:
			_ripples.remove_at(ri)
		ri -= 1

	if visible:
		queue_redraw()


func _draw() -> void:
	var pad := _get_pad_rect()
	var rms := synth_engine.rms_level if synth_engine != null else 0.0
	var energy_boost := clampf(rms * 1.8 + _kick_pulse * 0.45, 0.0, 1.0)
	var is_pm := (pad_mode == PadMode.PRESET_MORPH)
	var col_a := morph_preset_a_color if is_pm else accent_color
	var col_b := morph_preset_b_color if is_pm else Color(0.98, 0.28, 0.86)
	var blend_col := col_a.lerp(col_b, composite_x) if is_pm else col_a.lerp(col_b, composite_y)

	# Dark translucent reactive pad backdrop
	draw_rect(pad, Color(0.03, 0.04, 0.10, 0.78), true)

	# Preset Morph A<->B side energy fields (State A left glow, State B right glow)
	if is_pm:
		var a_strength := clampf(1.0 - composite_x, 0.15, 1.0)
		var b_strength := clampf(composite_x, 0.15, 1.0)
		var side_w := pad.size.x * 0.28
		for step in range(4):
			var frac := float(step) / 4.0
			var strip_w := side_w * (1.0 - frac * 0.72)
			var a_alpha := (0.042 - frac * 0.008) * a_strength * (0.85 + energy_boost * 0.35)
			var b_alpha := (0.042 - frac * 0.008) * b_strength * (0.85 + energy_boost * 0.35)
			draw_rect(Rect2(pad.position.x, pad.position.y, strip_w, pad.size.y), Color(col_a.r, col_a.g, col_a.b, a_alpha), true)
			draw_rect(Rect2(pad.end.x - strip_w, pad.position.y, strip_w, pad.size.y), Color(col_b.r, col_b.g, col_b.b, b_alpha), true)

	# Subtle energy radial glow around composite point when active
	var comp_px := _norm_to_px(pad, Vector2(composite_x, composite_y))
	if morph_weight > 0.02:
		draw_circle(comp_px, 148.0 * morph_weight * (0.9 + energy_boost * 0.25), Color(blend_col.r, blend_col.g, blend_col.b, 0.07 * morph_weight))
		draw_circle(comp_px, 78.0 * morph_weight, Color(blend_col.r, blend_col.g, blend_col.b, 0.11 * morph_weight))

	# Glowing vector grid lines (8x8 subdivisions)
	var divs := 8
	for g in range(1, divs):
		var frac := float(g) / float(divs)
		var is_center := (g == divs / 2)
		var gx := pad.position.x + frac * pad.size.x
		var gy := pad.position.y + frac * pad.size.y
		var line_a := (0.28 if is_center else 0.11) + energy_boost * (0.14 if is_center else 0.05)
		var v_base := col_a.lerp(col_b, frac) if is_pm else col_a
		var h_base := blend_col if is_pm else col_b
		var v_col := Color(v_base.r, v_base.g, v_base.b, line_a)
		var h_col := Color(h_base.r, h_base.g, h_base.b, line_a)
		draw_line(Vector2(gx, pad.position.y), Vector2(gx, pad.end.y), v_col, 1.4 if is_center else 1.0)
		draw_line(Vector2(pad.position.x, gy), Vector2(pad.end.x, gy), h_col, 1.4 if is_center else 1.0)

	# Live subtle oscilloscope waveform woven through the center of the XY pad
	if synth_engine != null and synth_engine.scope_samples.size() >= SynthEngine.SCOPE_SIZE:
		var mid_y := pad.position.y + pad.size.y * 0.5
		var amp_px := pad.size.y * (0.14 + morph_weight * 0.08)
		var n_pts := _scope_pts.size()
		for k in range(n_pts):
			var t := float(k) / float(n_pts - 1)
			var s_idx := int(t * float(SynthEngine.SCOPE_SIZE - 1))
			var s_val := synth_engine.scope_samples[s_idx]
			_scope_pts[k] = Vector2(pad.position.x + t * pad.size.x, mid_y - s_val * amp_px)
		var wave_col := blend_col if is_pm else col_a.lerp(col_b, composite_y * morph_weight)
		draw_polyline(_scope_pts, Color(wave_col.r, wave_col.g, wave_col.b, 0.18 + energy_boost * 0.24), 3.6, true)
		draw_polyline(_scope_pts, Color(wave_col.r, wave_col.g, wave_col.b, 0.40 + energy_boost * 0.34), 1.5, true)

	# Outer glowing neon frame (split A->B border in PRESET_MORPH mode)
	var border_a := 0.48 + energy_boost * 0.35 + morph_weight * 0.16
	if is_pm:
		draw_rect(pad, Color(blend_col.r, blend_col.g, blend_col.b, border_a), false, 1.6)
		# Left A edge bar & Right B edge bar
		draw_line(Vector2(pad.position.x, pad.position.y), Vector2(pad.position.x, pad.end.y), Color(col_a.r, col_a.g, col_a.b, 0.85), 3.0)
		draw_line(Vector2(pad.end.x, pad.position.y), Vector2(pad.end.x, pad.end.y), Color(col_b.r, col_b.g, col_b.b, 0.85), 3.0)
	else:
		draw_rect(pad, Color(col_a.r, col_a.g, col_a.b, border_a), false, 1.6)

	# Corner brackets
	var brk := 16.0
	var brk_l := Color(col_a.r, col_a.g, col_a.b, 0.90) if is_pm else Color(0.85, 0.96, 1.0, 0.72)
	var brk_r := Color(col_b.r, col_b.g, col_b.b, 0.90) if is_pm else Color(0.85, 0.96, 1.0, 0.72)
	draw_line(pad.position, pad.position + Vector2(brk, 0.0), brk_l, 2.2)
	draw_line(pad.position, pad.position + Vector2(0.0, brk), brk_l, 2.2)
	draw_line(Vector2(pad.end.x, pad.position.y), Vector2(pad.end.x - brk, pad.position.y), brk_r, 2.2)
	draw_line(Vector2(pad.end.x, pad.position.y), Vector2(pad.end.x, pad.position.y + brk), brk_r, 2.2)
	draw_line(Vector2(pad.position.x, pad.end.y), Vector2(pad.position.x + brk, pad.end.y), brk_l, 2.2)
	draw_line(Vector2(pad.position.x, pad.end.y), Vector2(pad.position.x, pad.end.y - brk), brk_l, 2.2)
	draw_line(pad.end, pad.end - Vector2(brk, 0.0), brk_r, 2.2)
	draw_line(pad.end, pad.end - Vector2(0.0, brk), brk_r, 2.2)

	# Expanding neon ripples
	for rp in _ripples:
		var life := clampf(float(rp["life"]), 0.0, 1.0)
		var col: Color = rp["color"] as Color
		var r := float(rp["radius"])
		var rpos: Vector2 = rp["pos"] as Vector2
		draw_arc(rpos, r, 0.0, TAU, 36, Color(col.r, col.g, col.b, life * 0.65), 2.2 * life + 0.8, true)

	# Trailing glowing particles
	for pt in _particles:
		var life := clampf(float(pt["life"]), 0.0, 1.0)
		var col: Color = pt["color"] as Color
		var r := float(pt["radius"]) * (0.45 + life * 0.55)
		var ppos: Vector2 = pt["pos"] as Vector2
		draw_circle(ppos, r * 2.1, Color(col.r, col.g, col.b, life * 0.22))
		draw_circle(ppos, r, Color(col.r, col.g, col.b, life * 0.88))

	# Count active pucks
	var active_puck_count := 0
	for p in _pucks:
		if not bool(p["releasing"]):
			active_puck_count += 1

	# Composite guide crosshairs & Preset Morph A<->B energy bridge
	if morph_weight > 0.02:
		if is_pm:
			var a_w := 1.0 - composite_x
			var b_w := composite_x
			# Glowing A<->B bridge beam from left terminal to puck and puck to right terminal
			var left_pt := Vector2(pad.position.x, comp_px.y)
			var right_pt := Vector2(pad.end.x, comp_px.y)
			draw_line(left_pt, comp_px, Color(col_a.r, col_a.g, col_a.b, 0.22 + a_w * 0.45), 3.6, true)
			draw_line(left_pt, comp_px, Color(col_a.r, col_a.g, col_a.b, 0.55 + a_w * 0.40), 1.4, true)
			draw_line(comp_px, right_pt, Color(col_b.r, col_b.g, col_b.b, 0.22 + b_w * 0.45), 3.6, true)
			draw_line(comp_px, right_pt, Color(col_b.r, col_b.g, col_b.b, 0.55 + b_w * 0.40), 1.4, true)
			# Vertical guide line
			draw_line(Vector2(comp_px.x, pad.position.y), Vector2(comp_px.x, pad.end.y), Color(blend_col.r, blend_col.g, blend_col.b, 0.38), 1.3)
			# Edge terminal pips
			draw_circle(left_pt, 5.5, Color(col_a.r, col_a.g, col_a.b, 0.95))
			draw_circle(right_pt, 5.5, Color(col_b.r, col_b.g, col_b.b, 0.95))
			draw_circle(Vector2(comp_px.x, pad.end.y), 4.5, Color(blend_col.r, blend_col.g, blend_col.b, 0.95))
		else:
			var cx_col := Color(col_a.r, col_a.g, col_a.b, 0.42 * morph_weight)
			var cy_col := Color(col_b.r, col_b.g, col_b.b, 0.42 * morph_weight)
			draw_line(Vector2(comp_px.x, pad.position.y), Vector2(comp_px.x, pad.end.y), cx_col, 1.4)
			draw_line(Vector2(pad.position.x, comp_px.y), Vector2(pad.end.x, comp_px.y), cy_col, 1.4)
			draw_circle(Vector2(comp_px.x, pad.end.y), 4.5, Color(col_a.r, col_a.g, col_a.b, 0.95 * morph_weight))
			draw_circle(Vector2(pad.position.x, comp_px.y), 4.5, Color(col_b.r, col_b.g, col_b.b, 0.95 * morph_weight))

	# Multi-puck constellation lines + composite centroid orb when 2+ pucks are active
	if active_puck_count >= 2:
		for p in _pucks:
			if bool(p["releasing"]):
				continue
			var p_px := _norm_to_px(pad, p["pos"] as Vector2)
			var col: Color = p["color"] as Color
			draw_line(p_px, comp_px, Color(col.r, col.g, col.b, 0.46), 1.8, true)
		var cr := 11.0 + sin(_time * 7.0) * 1.8
		_centroid_pts[0] = comp_px + Vector2(0.0, -cr)
		_centroid_pts[1] = comp_px + Vector2(cr, 0.0)
		_centroid_pts[2] = comp_px + Vector2(0.0, cr)
		_centroid_pts[3] = comp_px + Vector2(-cr, 0.0)
		_centroid_pts[4] = comp_px + Vector2(0.0, -cr)
		draw_polyline(_centroid_pts, Color(1.0, 1.0, 1.0, 0.88), 2.0, true)
		draw_circle(comp_px, 4.2, Color(1.0, 1.0, 1.0, 0.95))

	# Persistent Morph Anchor Puck when in PRESET_MORPH mode and no finger is currently touching
	if is_pm and active_puck_count == 0:
		var pulse := 1.0 + 0.08 * sin(_time * 3.8)
		var anchor_r := (26.0 + energy_boost * 6.0) * pulse
		draw_circle(comp_px, anchor_r * 1.45, Color(blend_col.r, blend_col.g, blend_col.b, 0.14))
		draw_arc(comp_px, anchor_r, 0.0, TAU, 36, Color(blend_col.r, blend_col.g, blend_col.b, 0.82), 2.0, true)
		var rot := _time * 1.1
		for s in range(4):
			var a0 := rot + float(s) * (PI * 0.5)
			draw_arc(comp_px, anchor_r * 0.68, a0, a0 + 0.85, 10, Color(1.0, 1.0, 1.0, 0.78), 1.6, true)
		draw_circle(comp_px, 7.5, Color(blend_col.r, blend_col.g, blend_col.b, 0.92))
		draw_circle(comp_px, 3.8, Color(0.98, 1.0, 1.0, 0.98))
		if _font_mono != null:
			var pct_b := int(round(composite_x * 100.0))
			var pct_a := 100 - pct_b
			var tag := "A:%d%%  B:%d%%  Y:%s" % [pct_a, pct_b, format_morph_y_value(morph_y_target, composite_y)]
			var lbl_x := comp_px.x + anchor_r + 12.0
			if lbl_x + 178.0 > pad.end.x:
				lbl_x = comp_px.x - anchor_r - 180.0
			var lbl_y := clampf(comp_px.y + 4.0, pad.position.y + 42.0, pad.end.y - 26.0)
			var tag_bg := Rect2(lbl_x - 5.0, lbl_y - 12.0, 174.0, 18.0)
			draw_rect(tag_bg, Color(0.03, 0.05, 0.11, 0.82), true)
			draw_rect(tag_bg, Color(blend_col.r, blend_col.g, blend_col.b, 0.65), false, 1.0)
			draw_string(_font_mono, Vector2(lbl_x, lbl_y), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.94, 0.98, 1.0, 0.95))

	# Draw individual puck trails & glowing neon reticles
	for p in _pucks:
		var col: Color = p["color"] as Color
		var alpha := clampf(float(p["alpha"]), 0.0, 1.0)
		var energy := clampf(float(p["energy"]), 0.2, 1.0)
		var norm: Vector2 = p["pos"] as Vector2
		var p_px := _norm_to_px(pad, norm)
		var is_latched := bool(p["latched"]) and str(p["pointer_id"]).is_empty()

		# Smooth tapered motion trail
		var trail: Array = p["trail"]
		if trail.size() > 1:
			for k in range(1, trail.size()):
				var t0: Dictionary = trail[k - 1]
				var t1: Dictionary = trail[k]
				var tl := clampf(float(t1["life"]), 0.0, 1.0) * alpha
				var q0 := _norm_to_px(pad, t0["pos"] as Vector2)
				var q1 := _norm_to_px(pad, t1["pos"] as Vector2)
				var seg_col := morph_preset_a_color.lerp(morph_preset_b_color, (t1["pos"] as Vector2).x) if is_pm else col
				draw_line(q0, q1, Color(seg_col.r, seg_col.g, seg_col.b, tl * 0.56), 2.0 + tl * 3.5, true)

		# Outer neon aura
		var outer_r := (28.0 + energy * 8.0 + _kick_pulse * 4.0) * (0.65 + alpha * 0.35)
		draw_circle(p_px, outer_r * 1.45, Color(col.r, col.g, col.b, 0.14 * alpha))
		draw_arc(p_px, outer_r, 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.78 * alpha), 2.0, true)

		# Rotating segmented inner reticle ring
		var rot := _time * (1.2 if is_latched else 2.6) + float(int(p["slot"])) * 0.9
		var seg_r := outer_r * 0.68
		for s in range(4):
			var a0 := rot + float(s) * (PI * 0.5)
			draw_arc(p_px, seg_r, a0, a0 + 0.85, 10, Color(1.0, 1.0, 1.0, 0.80 * alpha), 1.8, true)

		# Crosshair ticks
		var tick_in := outer_r + 3.0
		var tick_out := outer_r + 10.0
		var tick_col := Color(col.r, col.g, col.b, 0.88 * alpha)
		draw_line(p_px + Vector2(-tick_out, 0.0), p_px + Vector2(-tick_in, 0.0), tick_col, 1.8)
		draw_line(p_px + Vector2(tick_in, 0.0), p_px + Vector2(tick_out, 0.0), tick_col, 1.8)
		draw_line(p_px + Vector2(0.0, -tick_out), p_px + Vector2(0.0, -tick_in), tick_col, 1.8)
		draw_line(p_px + Vector2(0.0, tick_in), p_px + Vector2(0.0, tick_out), tick_col, 1.8)

		# Glowing core
		draw_circle(p_px, 8.0 * alpha, Color(col.r, col.g, col.b, 0.92 * alpha))
		draw_circle(p_px, 4.0 * alpha, Color(0.98, 1.0, 1.0, 0.98 * alpha))

		# Coordinate & slot tag beside puck
		if _font_mono != null and alpha > 0.25:
			var lock_tag := " LOCK" if is_latched else ""
			var tag := ""
			if is_pm:
				var pb := int(round(norm.x * 100.0))
				tag = "P%d%s  A:%d%% B:%d%%" % [int(p["slot"]), lock_tag, 100 - pb, pb]
			else:
				tag = "P%d%s  X:%.2f Y:%.2f" % [int(p["slot"]), lock_tag, norm.x, norm.y]
			var lbl_x := p_px.x + outer_r + 12.0
			if lbl_x + 165.0 > pad.end.x:
				lbl_x = p_px.x - outer_r - 166.0
			var lbl_y := clampf(p_px.y + 4.0, pad.position.y + 42.0, pad.end.y - 26.0)
			var tag_bg := Rect2(lbl_x - 5.0, lbl_y - 12.0, 162.0, 18.0)
			draw_rect(tag_bg, Color(0.03, 0.05, 0.11, 0.78 * alpha), true)
			draw_rect(tag_bg, Color(col.r, col.g, col.b, 0.55 * alpha), false, 1.0)
			draw_string(_font_mono, Vector2(lbl_x, lbl_y), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.94, 0.98, 1.0, 0.95 * alpha))

	# Mode-specific HUD overlays inside the pad
	if is_pm:
		var pct_b := int(round(composite_x * 100.0))
		var pct_a := 100 - pct_b
		var y_def := get_morph_y_def(morph_y_target)

		# Top-left State A badge
		var badge_h := 36.0
		var badge_w := minf(220.0, pad.size.x * 0.28)
		var rect_a := Rect2(pad.position.x + 12.0, pad.position.y + 10.0, badge_w, badge_h)
		draw_rect(rect_a, Color(0.03, 0.05, 0.12, 0.82), true)
		draw_rect(rect_a, Color(col_a.r, col_a.g, col_a.b, 0.78), false, 1.4)
		draw_rect(Rect2(rect_a.position.x, rect_a.position.y, 4.0, badge_h), col_a, true)

		# Top-right State B badge
		var rect_b := Rect2(pad.end.x - 12.0 - badge_w, pad.position.y + 10.0, badge_w, badge_h)
		draw_rect(rect_b, Color(0.03, 0.05, 0.12, 0.82), true)
		draw_rect(rect_b, Color(col_b.r, col_b.g, col_b.b, 0.78), false, 1.4)
		draw_rect(Rect2(rect_b.end.x - 4.0, rect_b.position.y, 4.0, badge_h), col_b, true)

		if _font_bold != null:
			var a_lbl := "STATE A · %d%%" % pct_a
			draw_string(_font_bold, Vector2(rect_a.position.x + 10.0, rect_a.position.y + 14.0), a_lbl, HORIZONTAL_ALIGNMENT_LEFT, badge_w - 16.0, 11, col_a)
			var b_lbl := "%d%% · STATE B" % pct_b
			draw_string(_font_bold, Vector2(rect_b.position.x + 6.0, rect_b.position.y + 14.0), b_lbl, HORIZONTAL_ALIGNMENT_RIGHT, badge_w - 16.0, 11, col_b)
		if _font_mono != null:
			draw_string(_font_mono, Vector2(rect_a.position.x + 10.0, rect_a.position.y + 29.0), morph_preset_a_name, HORIZONTAL_ALIGNMENT_LEFT, badge_w - 16.0, 11, Color(0.94, 0.98, 1.0, 0.94))
			draw_string(_font_mono, Vector2(rect_b.position.x + 6.0, rect_b.position.y + 29.0), morph_preset_b_name, HORIZONTAL_ALIGNMENT_RIGHT, badge_w - 16.0, 11, Color(0.94, 0.98, 1.0, 0.94))

		# Top-center sleek morph progress bar
		var gauge_w := clampf(pad.size.x - badge_w * 2.0 - 56.0, 90.0, 320.0)
		if gauge_w >= 90.0:
			var gx0 := pad.position.x + (pad.size.x - gauge_w) * 0.5
			var gy0 := pad.position.y + 25.0
			var g_rect := Rect2(gx0, gy0, gauge_w, 7.0)
			draw_rect(g_rect, Color(0.05, 0.08, 0.16, 0.88), true)
			var split_x := gx0 + composite_x * gauge_w
			draw_rect(Rect2(gx0, gy0, split_x - gx0, 7.0), Color(col_a.r, col_a.g, col_a.b, 0.72), true)
			draw_rect(Rect2(split_x, gy0, gx0 + gauge_w - split_x, 7.0), Color(col_b.r, col_b.g, col_b.b, 0.72), true)
			draw_rect(g_rect, Color(0.75, 0.90, 1.0, 0.35), false, 1.0)
			draw_circle(Vector2(split_x, gy0 + 3.5), 5.5, blend_col)
			draw_circle(Vector2(split_x, gy0 + 3.5), 2.6, Color(1.0, 1.0, 1.0, 0.98))
			if _font_bold != null:
				draw_string(_font_bold, Vector2(gx0, gy0 - 5.0), "PRESET MORPH A <-> B", HORIZONTAL_ALIGNMENT_CENTER, gauge_w, 10, Color(0.84, 0.94, 1.0, 0.78))

		# Bottom-left Y-Axis macro label & bottom-right hint
		if _font_bold != null:
			var y_title := "Y: %s  [%s -> %s]  %s" % [
				str(y_def["name"]),
				str(y_def["min_lbl"]),
				str(y_def["max_lbl"]),
				format_morph_y_value(morph_y_target, composite_y)
			]
			draw_string(_font_bold, Vector2(pad.position.x + 14.0, pad.end.y - 10.0), y_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(blend_col.r, blend_col.g, blend_col.b, 0.90))
			if active_puck_count == 0:
				var m_hint := "DRAG TO MORPH A <-> B  ·  AUDITION OR A-K KEYS TO HEAR"
				draw_string(_font_bold, Vector2(pad.end.x - 420.0, pad.end.y - 10.0), m_hint, HORIZONTAL_ALIGNMENT_RIGHT, 406.0, 11, Color(0.78, 0.90, 1.0, 0.56 + 0.14 * sin(_time * 2.5)))
	else:
		# Axis labels along bottom & left edges (AXES parameter mode)
		var x_def := get_param_def(x_param)
		var y_def := get_param_def(y_param)
		if _font_bold != null:
			var x_title := "X: %s  [%s  ->  %s]" % [str(x_def["name"]), str(x_def["min_lbl"]), str(x_def["max_lbl"])]
			draw_string(_font_bold, Vector2(pad.position.x + 14.0, pad.end.y - 10.0), x_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(col_a.r, col_a.g, col_a.b, 0.85))
			var y_title := "Y: %s  [%s  ->  %s]" % [str(y_def["name"]), str(y_def["min_lbl"]), str(y_def["max_lbl"])]
			draw_string(_font_bold, Vector2(pad.position.x + 14.0, pad.position.y + 20.0), y_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(col_b.r, col_b.g, col_b.b, 0.85))

		# Subtle idle prompt when no pucks are on the pad
		if active_puck_count == 0 and _font_bold != null:
			var prompt := "TOUCH OR DRAG TO MORPH  ·  MULTI-TOUCH SUPPORTED  ·  A-K KEYS PLAY NOTES"
			var cx := pad.position.x + pad.size.x * 0.5
			var cy := pad.position.y + pad.size.y * 0.5
			draw_string(_font_bold, Vector2(cx - 290.0, cy - 18.0), prompt, HORIZONTAL_ALIGNMENT_CENTER, 580.0, 13, Color(0.76, 0.90, 1.0, 0.48 + 0.14 * sin(_time * 2.5)))
