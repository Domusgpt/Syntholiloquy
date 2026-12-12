class_name SynthPlayfield
extends Control

signal first_interaction

const KEY_PLAY_ORDER := [
	KEY_A, KEY_S, KEY_D, KEY_F, KEY_G, KEY_H, KEY_J, KEY_K
]
const PLAYFIELD_PAD_X := 28.0
const THEREMIN_PAD_X := 64.0
const THEREMIN_PAD_Y := 24.0
const HARP_PAD_X := 56.0
const HARP_SEGMENTS := 32
const HARP_PLUCK_COOLDOWN := 0.048

var synth_engine: SynthEngine
var gyro_controller: GyroController
var air_theremin: AirThereminTracker
var beat_engine: BeatEngine
var loop_recorder: LoopRecorder
var step_sequencer: StepSequencer
var chord_memory: ChordMemoryEngine
var accent_color: Color = Color(0.10, 0.92, 1.0)
var palette_secondary: Color = Color(0.24, 0.52, 1.0)
var palette_tertiary: Color = Color(0.95, 0.22, 0.88)
var custom_palette_active: bool = false
var hover_play_enabled: bool = false
var harp_mode: bool = false
var theremin_mode: bool = false
var hide_playfield_scope: bool = false

var _mouse_down: bool = false
var _mouse_hover_active: bool = false
var _active_touches: Dictionary = {}  # touch_index -> Vector2
var _active_keys: Dictionary = {}     # keycode -> bool
var _interacted: bool = false
var _time: float = 0.0

# Voice tracking for drag trails & note-change bursts
var _voice_last_pos: Dictionary = {}   # voice_id -> Vector2
var _voice_last_note: Dictionary = {}  # voice_id -> int (rounded MIDI note)

# Theremin continuous touch tracking & antenna visuals
var _theremin_touch_idx: int = -1
var _theremin_visual_vol: float = 0.0
var _theremin_visual_nx: float = 0.5
var _theremin_visual_ny: float = 0.5
var _theremin_visual_active: bool = false
var _air_was_tracking: bool = false

# Laser Harp beams & pointer crossing / tactile hold trackers
var _harp_beams: Array[Dictionary] = []
var _harp_scale_cache: int = -1
var _harp_octave_cache: int = -99
var _harp_root_cache: int = -1
var _harp_pointers: Dictionary = {}        # pointer_id -> Vector2 (previous local pos)
var _harp_pointer_times: Dictionary = {}   # pointer_id -> float (previous timestamp)
var _harp_held_beams: Dictionary = {}      # pointer_id -> int (beam_idx currently held)
var _beam_pts := PackedVector2Array()
var _beam_ghost_pts := PackedVector2Array()

# Pre-allocated drawing caches & CRT phosphor persistence ring buffer (zero per-frame allocations)
const PLAYFIELD_SCOPE_POINTS := 128
const PLAYFIELD_TRAIL_FRAMES := 8
const PLAYFIELD_TRAIL_INTERVAL := 0.017
var _scope_linear := PackedFloat32Array()
var _scope_cur_norm := PackedFloat32Array()
var _scope_pts := PackedVector2Array()
var _scope_work_pts := PackedVector2Array()
var _scope_trail_ring := PackedFloat32Array()
var _scope_trail_energy := PackedFloat32Array()
var _scope_trail_write: int = 0
var _scope_trail_filled: int = 0
var _scope_trail_accum: float = 0.0
var _scope_afterglow: float = 0.0
var _scope_smooth_gain: float = 1.0
var _theremin_wave_pts := PackedVector2Array()
var _guides_cache: Array[Dictionary] = []
var _guides_scale_cache: int = -1
var _guides_octave_cache: int = -99
var _guides_root_cache: int = -1

# Pre-allocated SoA neon particle pool (zero per-frame Dictionary allocations), drag trails & shockwave rings
const MAX_PARTICLES := 160
const MAX_TRAIL_POINTS := 24
var _p_pos := PackedVector2Array()
var _p_vel := PackedVector2Array()
var _p_life := PackedFloat32Array()
var _p_decay := PackedFloat32Array()
var _p_rad := PackedFloat32Array()
var _p_col := PackedColorArray()
var _p_kind := PackedInt32Array()
var _p_count: int = 0
var _trails: Dictionary = {}           # voice_id -> Array[Dictionary] ({pos, life, color})
var _burst_rings: Array[Dictionary] = []
var _particle_spawn_accum: float = 0.0
var _font_label: Font


func set_palette(primary: Color, secondary: Color, tertiary: Color, is_custom: bool) -> void:
	accent_color = primary
	palette_secondary = secondary
	palette_tertiary = tertiary
	custom_palette_active = is_custom


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_beam_pts.resize(HARP_SEGMENTS + 1)
	_beam_ghost_pts.resize(HARP_SEGMENTS + 1)
	_scope_linear.resize(SynthEngine.SCOPE_SIZE)
	_scope_linear.fill(0.0)
	_scope_cur_norm.resize(PLAYFIELD_SCOPE_POINTS)
	_scope_cur_norm.fill(0.0)
	_scope_pts.resize(PLAYFIELD_SCOPE_POINTS)
	_scope_work_pts.resize(PLAYFIELD_SCOPE_POINTS)
	_scope_trail_ring.resize(PLAYFIELD_TRAIL_FRAMES * PLAYFIELD_SCOPE_POINTS)
	_scope_trail_ring.fill(0.0)
	_scope_trail_energy.resize(PLAYFIELD_TRAIL_FRAMES)
	_scope_trail_energy.fill(0.0)
	_theremin_wave_pts.resize(33)
	_p_pos.resize(MAX_PARTICLES)
	_p_vel.resize(MAX_PARTICLES)
	_p_life.resize(MAX_PARTICLES)
	_p_decay.resize(MAX_PARTICLES)
	_p_rad.resize(MAX_PARTICLES)
	_p_col.resize(MAX_PARTICLES)
	_p_kind.resize(MAX_PARTICLES)
	_font_label = ThemeDB.fallback_font
	var mono_path := "res://assets/fonts/SpaceMono-Bold.ttf"
	if ResourceLoader.exists(mono_path):
		_font_label = load(mono_path)


func _add_particle(pos: Vector2, vel: Vector2, decay: float, radius: float, col: Color, kind: int) -> void:
	var idx := _p_count
	if idx >= MAX_PARTICLES:
		idx = 0
	else:
		_p_count += 1
	_p_pos[idx] = pos
	_p_vel[idx] = vel
	_p_life[idx] = 1.0
	_p_decay[idx] = decay
	_p_rad[idx] = radius
	_p_col[idx] = col
	_p_kind[idx] = kind


func set_harp_mode(enabled: bool) -> void:
	if harp_mode == enabled:
		return
	release_non_drone_pointers()
	if enabled and theremin_mode:
		theremin_mode = false
		_theremin_touch_idx = -1
		if synth_engine != null:
			synth_engine.set_theremin_mode(false)
	harp_mode = enabled
	_harp_pointers.clear()
	_harp_pointer_times.clear()
	_harp_held_beams.clear()
	if synth_engine != null:
		synth_engine.clear_harp_queue()
	_sync_harp_beams(true)
	queue_redraw()


func set_theremin_mode(enabled: bool) -> void:
	if theremin_mode == enabled:
		return
	release_non_drone_pointers()
	if enabled and harp_mode:
		harp_mode = false
		_harp_pointers.clear()
		_harp_pointer_times.clear()
		_harp_held_beams.clear()
		if synth_engine != null:
			synth_engine.clear_harp_queue()
	theremin_mode = enabled
	_theremin_touch_idx = -1
	if synth_engine != null:
		synth_engine.set_theremin_mode(enabled)
	queue_redraw()


func _sync_harp_beams(force: bool = false) -> void:
	if synth_engine == null:
		return
	if not force and _harp_scale_cache == synth_engine.scale_mode and _harp_octave_cache == synth_engine.octave and _harp_root_cache == synth_engine.root_semitone and not _harp_beams.is_empty():
		return
	_harp_scale_cache = synth_engine.scale_mode
	_harp_octave_cache = synth_engine.octave
	_harp_root_cache = synth_engine.root_semitone
	var defs := SynthPresets.get_harp_beams(synth_engine.scale_mode, synth_engine.octave, synth_engine.root_semitone)
	var old_count := _harp_beams.size()
	var next_beams: Array[Dictionary] = []
	for i in range(defs.size()):
		var d: Dictionary = defs[i]
		var prev_energy := 0.0
		var prev_amp := 0.0
		var prev_phase := 0.0
		var prev_pluck_y := 0.5
		var prev_flash := 0.0
		if i < old_count:
			var ob: Dictionary = _harp_beams[i]
			prev_energy = float(ob.get("energy", 0.0))
			prev_amp = float(ob.get("amp", 0.0))
			prev_phase = float(ob.get("phase", 0.0))
			prev_pluck_y = float(ob.get("pluck_y", 0.5))
			prev_flash = float(ob.get("flash", 0.0))
		var nx := float(d["norm_x"])
		var base_freq := 34.0 + float(i) * 3.2
		next_beams.append({
			"index": i,
			"norm_x": nx,
			"stereo_pan": clampf((nx - 0.5) * 2.0, -1.0, 1.0),
			"midi": float(d["midi"]),
			"label": str(d["label"]),
			"is_root": bool(d["is_root"]),
			"color_idx": i % SynthPresets.VOICE_COLORS.size(),
			"energy": prev_energy,
			"m2_energy": 0.0,
			"m3_energy": 0.0,
			"amp": prev_amp,
			"m2_amp": 0.0,
			"m3_amp": 0.0,
			"phase": prev_phase,
			"m2_phase": 0.0,
			"m3_phase": 0.0,
			"freq": base_freq,
			"pluck_y": prev_pluck_y,
			"pluck_vel": 0.5,
			"flash": prev_flash,
			"last_pluck_t": -10.0,
			"hold_pointer": "",
			"hold_y": 0.5,
			"hold_pull_px": 0.0,
			"hold_bend_semi": 0.0,
			"hold_time": 0.0,
		})
	_harp_beams = next_beams


func _harp_norm_x_to_px(nx: float) -> float:
	var usable_w := maxf(size.x - HARP_PAD_X * 2.0, 1.0)
	return HARP_PAD_X + clampf(nx, 0.0, 1.0) * usable_w


func _get_harp_beam_spacing() -> float:
	var count := maxi(_harp_beams.size(), 2)
	var usable_w := maxf(size.x - HARP_PAD_X * 2.0, 1.0)
	return usable_w / float(count - 1)


func _get_beam_color(beam: Dictionary) -> Color:
	var idx := int(beam["index"])
	var count := maxi(_harp_beams.size(), 1)
	var t := float(idx) / float(maxi(count - 1, 1))
	var pal_col: Color = SynthPresets.VOICE_COLORS[int(beam["color_idx"]) % SynthPresets.VOICE_COLORS.size()]
	# Stereo-aware neon spectrum across the harp beams (cool cyan left -> electric magenta right)
	var stereo_tint := Color(0.12, 0.94, 1.0).lerp(Color(1.0, 0.28, 0.88), t)
	var spectrum_col := accent_color.lerp(pal_col, 0.30 + 0.18 * sin(t * PI)).lerp(stereo_tint, 0.24)
	if bool(beam["is_root"]):
		return spectrum_col.lerp(Color(0.90, 0.99, 1.0), 0.28)
	return spectrum_col


func _pluck_beam(beam_idx: int, local_y: float, swipe_dir: float, swipe_speed: float, hold_pointer_id: String = "") -> void:
	if synth_engine == null or beam_idx < 0 or beam_idx >= _harp_beams.size():
		return
	var beam: Dictionary = _harp_beams[beam_idx]
	var last_t := float(beam["last_pluck_t"])
	if (_time - last_t) < HARP_PLUCK_COOLDOWN:
		return
	beam["last_pluck_t"] = _time

	var h := maxf(size.y, 1.0)
	var ny := clampf(local_y / h, 0.0, 1.0)
	var nx := float(beam["norm_x"])
	var bx := _harp_norm_x_to_px(nx)
	var clamped_y := clampf(local_y, 24.0, h - 36.0)
	var py_norm := clampf((clamped_y - 20.0) / maxf(h - 54.0, 1.0), 0.06, 0.94)

	var dir := swipe_dir if absf(swipe_dir) > 0.1 else (1.0 if (beam_idx % 2 == 0) else -1.0)
	var vel_norm := clampf((swipe_speed - 140.0) / 1450.0, 0.0, 1.0)
	var expr := clampf(1.0 - ny, 0.15, 1.0)
	var vel := clampf(0.42 + expr * 0.32 + vel_norm * 0.46, 0.30, 1.22)
	# Plucking near top/bottom anchor points excites brighter higher harmonics (bridge effect)
	var edge_bright := clampf(absf(py_norm - 0.5) * 1.9, 0.0, 1.0)
	var pluck_brightness := clampf(0.20 + edge_bright * 0.45 + vel_norm * 0.35, 0.10, 1.0)

	# Realistic standing-wave modal excitation weighted by sin(n * PI * pluck_y)
	var base_disp := dir * (11.0 + vel_norm * 20.0)
	var w1 := sin(PI * py_norm)
	var w2 := sin(2.0 * PI * py_norm)
	var w3 := sin(3.0 * PI * py_norm)

	beam["energy"] = clampf(maxf(float(beam["energy"]) * 0.30, 0.65 + vel_norm * 0.72), 0.55, 1.45)
	beam["m2_energy"] = clampf(0.45 + vel_norm * 0.75 + edge_bright * 0.35, 0.30, 1.35)
	beam["m3_energy"] = clampf(0.28 + vel_norm * 0.80 + edge_bright * 0.45, 0.15, 1.25)
	beam["flash"] = clampf(0.58 + vel_norm * 0.48, 0.55, 1.10)
	beam["amp"] = base_disp * maxf(absf(w1), 0.35)
	beam["m2_amp"] = base_disp * w2 * (0.34 + edge_bright * 0.22)
	beam["m3_amp"] = base_disp * w3 * (0.20 + vel_norm * 0.18)
	beam["phase"] = 0.0
	beam["m2_phase"] = 0.35
	beam["m3_phase"] = 0.80
	beam["pluck_y"] = py_norm
	beam["pluck_vel"] = vel_norm

	# Sympathetic resonance shimmer on immediate neighboring harp beams
	if vel_norm > 0.25:
		var sym_e := 0.12 + vel_norm * 0.14
		for n_off in [-1, 1]:
			var nb_i: int = beam_idx + int(n_off)
			if nb_i >= 0 and nb_i < _harp_beams.size():
				var nb: Dictionary = _harp_beams[nb_i]
				if float(nb["energy"]) < sym_e:
					nb["energy"] = sym_e
					nb["amp"] = dir * (4.0 + vel_norm * 4.5)
					nb["m2_energy"] = maxf(float(nb.get("m2_energy", 0.0)), sym_e * 0.8)
					nb["m2_amp"] = dir * 2.5
					nb["pluck_y"] = py_norm

	if not hold_pointer_id.is_empty():
		beam["hold_pointer"] = hold_pointer_id
		beam["hold_y"] = py_norm
		beam["hold_pull_px"] = 0.0
		beam["hold_bend_semi"] = 0.0
		beam["hold_time"] = 0.0
		_harp_held_beams[hold_pointer_id] = beam_idx

	var col := _get_beam_color(beam)
	var pluck_pos := Vector2(bx, clamped_y)
	_spawn_harp_pluck_fx(pluck_pos, dir, col, vel_norm)

	synth_engine.trigger_harp_pluck(float(beam["midi"]), nx, ny, vel, int(beam["color_idx"]), pluck_brightness, hold_pointer_id)
	if loop_recorder != null and loop_recorder.recording:
		loop_recorder.record_voice_event("harp_b%d" % beam_idx, true, nx, ny)
	if step_sequencer != null and step_sequencer.recording:
		step_sequencer.capture_synth_note(float(beam["midi"]), vel)


func _release_harp_pointer(pointer_id: String, from_pull_snap: bool) -> void:
	if _harp_held_beams.has(pointer_id):
		var b_idx := int(_harp_held_beams[pointer_id])
		_harp_held_beams.erase(pointer_id)
		var snap_strength := 0.0
		if b_idx >= 0 and b_idx < _harp_beams.size():
			var beam: Dictionary = _harp_beams[b_idx]
			if str(beam.get("hold_pointer", "")) == pointer_id:
				var pull_px := float(beam.get("hold_pull_px", 0.0))
				var max_pull := maxf(_get_harp_beam_spacing() * 0.55, 22.0)
				snap_strength = clampf(absf(pull_px) / max_pull, 0.0, 1.0)
				if snap_strength > 0.12:
					# Releasing a pulled string launches a crisp damped oscillation
					var snap_dir := -signf(pull_px)
					beam["amp"] = snap_dir * (10.0 + snap_strength * 20.0)
					beam["m2_amp"] = snap_dir * (5.0 + snap_strength * 9.0)
					beam["energy"] = maxf(float(beam["energy"]), 0.60 + snap_strength * 0.65)
					beam["m2_energy"] = maxf(float(beam["m2_energy"]), 0.55 + snap_strength * 0.50)
					beam["flash"] = maxf(float(beam["flash"]), 0.50 + snap_strength * 0.45)
					beam["phase"] = 0.0
					if from_pull_snap:
						var bx := _harp_norm_x_to_px(float(beam["norm_x"]))
						var hy_px := lerpf(20.0, maxf(size.y - 34.0, 21.0), float(beam.get("hold_y", 0.5)))
						_spawn_harp_pluck_fx(Vector2(bx, hy_px), snap_dir, _get_beam_color(beam), snap_strength)
				beam["hold_pointer"] = ""
				beam["hold_pull_px"] = 0.0
				beam["hold_bend_semi"] = 0.0
				beam["hold_time"] = 0.0
		if synth_engine != null:
			synth_engine.release_harp_hold(pointer_id, snap_strength)
	if not from_pull_snap:
		_harp_pointers.erase(pointer_id)
		_harp_pointer_times.erase(pointer_id)


func _harp_handle_tap(pointer_id: String, local_pos: Vector2) -> void:
	_sync_harp_beams()
	_harp_pointers[pointer_id] = local_pos
	_harp_pointer_times[pointer_id] = _time
	if _harp_beams.is_empty():
		return
	var best_idx := -1
	var best_dist := 1e9
	for i in range(_harp_beams.size()):
		var bx := _harp_norm_x_to_px(float(_harp_beams[i]["norm_x"]))
		var d := absf(local_pos.x - bx)
		if d < best_dist:
			best_dist = d
			best_idx = i
	if best_idx != -1:
		var col := _get_beam_color(_harp_beams[best_idx])
		if _trails.has(pointer_id):
			_trails["fade_%d_%s" % [Time.get_ticks_msec(), pointer_id]] = _trails[pointer_id]
			_trails.erase(pointer_id)
		_append_trail_point(pointer_id, local_pos, col)
		var grab_rad := maxf(_get_harp_beam_spacing() * 0.55, 26.0)
		var hold_id := pointer_id if best_dist <= grab_rad else ""
		_pluck_beam(best_idx, local_pos.y, 1.0, 340.0, hold_id)


func _harp_handle_drag(pointer_id: String, local_pos: Vector2) -> void:
	_sync_harp_beams()
	if not _harp_pointers.has(pointer_id):
		_harp_pointers[pointer_id] = local_pos
		_harp_pointer_times[pointer_id] = _time
		return
	var prev_pos: Vector2 = _harp_pointers[pointer_id]
	var prev_t: float = float(_harp_pointer_times.get(pointer_id, _time - 0.016))
	var dt_move := clampf(_time - prev_t, 0.004, 0.12)
	_harp_pointers[pointer_id] = local_pos
	_harp_pointer_times[pointer_id] = _time

	var seg := local_pos - prev_pos
	var dist := seg.length()
	if dist < 1.0:
		return

	var est_speed := clampf(dist / dt_move, 80.0, 2600.0)
	var h := maxf(size.y, 1.0)

	# Check tactile beam hold / slide expression before strum crossing
	if _harp_held_beams.has(pointer_id):
		var held_idx := int(_harp_held_beams[pointer_id])
		if held_idx >= 0 and held_idx < _harp_beams.size():
			var h_beam: Dictionary = _harp_beams[held_idx]
			var h_bx := _harp_norm_x_to_px(float(h_beam["norm_x"]))
			var pull_dx := local_pos.x - h_bx
			var max_pull := maxf(_get_harp_beam_spacing() * 0.56, 26.0)
			if absf(pull_dx) <= max_pull and est_speed < 1150.0:
				var ny := clampf(local_pos.y / h, 0.0, 1.0)
				var py_norm := clampf((local_pos.y - 20.0) / maxf(h - 54.0, 1.0), 0.06, 0.94)
				var pull_norm := clampf(pull_dx / max_pull, -1.0, 1.0)
				var bend_semi := pull_norm * 0.95
				var vib_amt := clampf(absf(seg.y) / 14.0 + absf(pull_norm) * 0.16, 0.0, 0.34)
				h_beam["hold_y"] = py_norm
				h_beam["hold_pull_px"] = clampf(pull_dx * 0.62, -24.0, 24.0)
				h_beam["hold_bend_semi"] = bend_semi
				h_beam["energy"] = maxf(float(h_beam["energy"]), 0.38 + absf(pull_norm) * 0.35)
				if synth_engine != null:
					synth_engine.update_harp_hold(pointer_id, ny, bend_semi, vib_amt)
				var col := _get_beam_color(h_beam)
				_append_trail_point(pointer_id, Vector2(h_bx + float(h_beam["hold_pull_px"]), clampf(local_pos.y, 24.0, h - 36.0)), col)
				if dist >= 3.5:
					_spawn_ambient_spark(Vector2(h_bx + float(h_beam["hold_pull_px"]), clampf(local_pos.y, 24.0, h - 36.0)), col)
				return
			else:
				# User pulled past grab threshold or swiped fast -> snap-release & strum!
				_release_harp_pointer(pointer_id, true)

	_append_trail_point(pointer_id, local_pos, accent_color)
	var swipe_dir := signf(seg.x)
	var dx := local_pos.x - prev_pos.x
	if absf(dx) < 0.5:
		return

	var count := _harp_beams.size()
	var step_order: Array[int] = []
	if dx > 0.0:
		for i in range(count):
			step_order.append(i)
	else:
		for i in range(count - 1, -1, -1):
			step_order.append(i)

	for i in step_order:
		var bx := _harp_norm_x_to_px(float(_harp_beams[i]["norm_x"]))
		var crossed := (prev_pos.x < bx and local_pos.x >= bx) or (prev_pos.x > bx and local_pos.x <= bx)
		if crossed:
			var frac := clampf((bx - prev_pos.x) / dx, 0.0, 1.0)
			var cross_y := lerpf(prev_pos.y, local_pos.y, frac)
			_pluck_beam(i, cross_y, swipe_dir, est_speed, "")


func _spawn_harp_pluck_fx(pos: Vector2, swipe_dir: float, col: Color, vel_norm: float = 0.5) -> void:
	var v := clampf(vel_norm, 0.0, 1.0)
	# Velocity-scaled expanding light ripples from the pluck point (1 soft ring -> 3 vivid rings)
	var ring_count := 3 if v > 0.62 else (2 if v > 0.25 else 1)
	for r_i in range(ring_count):
		if _burst_rings.size() >= 30:
			_burst_rings.pop_front()
		var max_r := (52.0 + v * 48.0) + float(r_i) * (36.0 + v * 28.0)
		_burst_rings.append({
			"pos": pos,
			"radius": 5.0 + float(r_i) * 7.0,
			"max_radius": max_r,
			"life": 1.0,
			"color": col.lerp(Color(1.0, 1.0, 1.0), 0.42 if r_i == 0 else (0.14 if r_i == 1 else 0.0)),
		})

	# Neon particle burst biased along swipe direction + radial sparks scaled by velocity
	var burst_count := int(round(lerpf(8.0, 20.0, v)))
	for i in range(burst_count):
		var base_angle := (float(i) / float(burst_count)) * TAU + randf_range(-0.22, 0.22)
		var spd := randf_range(85.0, 210.0) * (0.75 + v * 0.85)
		var vel := Vector2(cos(base_angle), sin(base_angle)) * spd + Vector2(swipe_dir * randf_range(35.0, 110.0 + v * 90.0), 0.0)
		var spark_col := col.lerp(Color(1.0, 1.0, 1.0), 0.58 if (i % 3 == 0) else 0.16)
		_add_particle(
			pos + Vector2(randf_range(-4.0, 4.0), randf_range(-8.0, 8.0)),
			vel,
			randf_range(1.6, 2.7),
			randf_range(2.2, 4.2 + v * 1.6),
			spark_col,
			1
		)


func release_non_drone_pointers() -> void:
	for pid in _harp_held_beams.keys():
		_release_harp_pointer(str(pid), false)
	_harp_pointers.clear()
	_harp_pointer_times.clear()
	_harp_held_beams.clear()
	_theremin_touch_idx = -1
	if synth_engine == null:
		return
	if _mouse_down or _mouse_hover_active:
		_mouse_down = false
		_mouse_hover_active = false
		_release_voice_tracking("mouse")
		synth_engine.release_voice("mouse")
	_release_voice_tracking("theremin")
	synth_engine.release_voice("theremin")
	for tid in _active_touches.keys():
		var vid := "touch_%d" % int(tid)
		_release_voice_tracking(vid)
		synth_engine.release_voice(vid)
	_active_touches.clear()
	for kc in _active_keys.keys():
		var vid := "key_%d" % int(kc)
		_release_voice_tracking(vid)
		synth_engine.release_voice(vid)
	_active_keys.clear()


func _mark_interacted() -> void:
	if not _interacted:
		_interacted = true
		first_interaction.emit()


func _theremin_release() -> void:
	_release_voice_tracking("theremin")
	if loop_recorder != null:
		loop_recorder.record_voice_event("theremin", false, 0.0, 0.0)
	if synth_engine != null:
		synth_engine.release_voice("theremin")


func _gui_input(event: InputEvent) -> void:
	if synth_engine == null or not visible:
		return

	# Multi-touch (mobile / tablet)
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		var vid := "touch_%d" % ev.index
		if ev.pressed:
			_mark_interacted()
			_active_touches[ev.index] = ev.position
			if theremin_mode:
				var was_active := _theremin_touch_idx != -1
				_theremin_touch_idx = ev.index
				_theremin_update(ev.position, was_active)
			elif harp_mode:
				_harp_handle_tap(vid, ev.position)
			else:
				_trigger_at(vid, ev.position, false)
		else:
			_active_touches.erase(ev.index)
			_release_harp_pointer(vid, false)
			if theremin_mode:
				if ev.index == _theremin_touch_idx:
					if not _active_touches.is_empty():
						var keys := _active_touches.keys()
						var next_idx := int(keys[keys.size() - 1])
						_theremin_touch_idx = next_idx
						_theremin_update(_active_touches[next_idx] as Vector2, true)
					else:
						_theremin_touch_idx = -1
						if not _mouse_down and not _mouse_hover_active:
							_theremin_release()
			elif not harp_mode:
				_release_voice_tracking(vid)
				if loop_recorder != null:
					loop_recorder.record_voice_event(vid, false, 0.0, 0.0)
				synth_engine.release_voice(vid)
		accept_event()
		return

	if event is InputEventScreenDrag:
		var ev := event as InputEventScreenDrag
		var vid := "touch_%d" % ev.index
		_active_touches[ev.index] = ev.position
		if theremin_mode:
			if _theremin_touch_idx == -1 or ev.index == _theremin_touch_idx:
				_theremin_touch_idx = ev.index
				_theremin_update(ev.position, true)
		elif harp_mode:
			_harp_handle_drag(vid, ev.position)
		else:
			_trigger_at(vid, ev.position, true)
		accept_event()
		return

	# Desktop Mouse
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mark_interacted()
				_mouse_down = true
				if theremin_mode:
					_theremin_update(mb.position, _mouse_hover_active)
				elif harp_mode:
					_harp_handle_tap("mouse", mb.position)
				else:
					_trigger_at("mouse", mb.position, false)
			else:
				_mouse_down = false
				if theremin_mode:
					if not hover_play_enabled and _theremin_touch_idx == -1:
						_theremin_release()
				elif harp_mode:
					if not hover_play_enabled:
						_release_harp_pointer("mouse", false)
					else:
						_release_harp_pointer("mouse", true)
				elif not hover_play_enabled:
					_release_voice_tracking("mouse")
					if loop_recorder != null:
						loop_recorder.record_voice_event("mouse", false, 0.0, 0.0)
					synth_engine.release_voice("mouse")
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if gyro_controller != null:
				gyro_controller.nudge_desktop_filter(0.12)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if gyro_controller != null:
				gyro_controller.nudge_desktop_filter(-0.12)
			accept_event()
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if theremin_mode and air_theremin != null and air_theremin.enabled and air_theremin.using_fallback and not _mouse_down and _theremin_touch_idx == -1:
			_mark_interacted()
			var usable_w := maxf(size.x - THEREMIN_PAD_X * 2.0, 1.0)
			var usable_h := maxf(size.y - THEREMIN_PAD_Y * 2.0, 1.0)
			var fb_nx := clampf((mm.position.x - THEREMIN_PAD_X) / usable_w, 0.0, 1.0)
			var fb_ny := clampf((mm.position.y - THEREMIN_PAD_Y) / usable_h, 0.0, 1.0)
			air_theremin.report_fallback_pointer(fb_nx, fb_ny, true)
			return
		if _mouse_down:
			if theremin_mode:
				_theremin_update(mm.position, true)
			elif harp_mode:
				_harp_handle_drag("mouse", mm.position)
			else:
				_trigger_at("mouse", mm.position, true)
		elif hover_play_enabled:
			_mark_interacted()
			var was_hover := _mouse_hover_active
			_mouse_hover_active = true
			if theremin_mode:
				_theremin_update(mm.position, was_hover)
			elif harp_mode:
				_harp_handle_drag("mouse", mm.position)
			else:
				_trigger_at("mouse", mm.position, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_release_harp_pointer("mouse", false)
		if air_theremin != null and air_theremin.enabled and air_theremin.using_fallback:
			air_theremin.report_fallback_pointer(air_theremin.raw_x, air_theremin.raw_y, false)
		if _mouse_hover_active and not _mouse_down and synth_engine != null:
			_mouse_hover_active = false
			if theremin_mode:
				if _theremin_touch_idx == -1:
					_theremin_release()
			elif not harp_mode:
				_release_voice_tracking("mouse")
				synth_engine.release_voice("mouse")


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
				if harp_mode:
					_sync_harp_beams()
					if not _harp_beams.is_empty():
						var beam_i := clampi(idx, 0, _harp_beams.size() - 1)
						_pluck_beam(beam_i, size.y * 0.42, 1.0 if (idx % 2 == 0) else -1.0, 320.0)
				else:
					var nx := float(idx) / float(KEY_PLAY_ORDER.size() - 1)
					var ny := 0.34
					synth_engine.report_touch_velocity(clampf(0.32 + float(_active_keys.size()) * 0.14, 0.25, 0.92))
					synth_engine.trigger_or_update_voice(vid, nx, ny)
					if loop_recorder != null:
						loop_recorder.record_voice_event(vid, true, nx, ny)
					if step_sequencer != null and step_sequencer.recording:
						var k_midi := SynthPresets.norm_x_to_midi(nx, synth_engine.scale_mode, synth_engine.octave, synth_engine.root_semitone)
						step_sequencer.capture_synth_note(k_midi, 0.86)
					var col := synth_engine.get_voice_color(vid)
					var pos := Vector2(_theremin_norm_x_to_px(nx) if theremin_mode else _norm_x_to_px(nx), ny * size.y)
					if not theremin_mode:
						_spawn_note_burst(pos, col)
			else:
				_active_keys.erase(ke.keycode)
				if not harp_mode:
					_release_voice_tracking(vid)
					if loop_recorder != null:
						loop_recorder.record_voice_event(vid, false, 0.0, 0.0)
					synth_engine.release_voice(vid)
			get_viewport().set_input_as_handled()


func _release_voice_tracking(voice_id: String) -> void:
	_voice_last_pos.erase(voice_id)
	_voice_last_note.erase(voice_id)
	if chord_memory != null:
		chord_memory.handle_single_note_off(voice_id)


func _norm_x_to_px(nx: float) -> float:
	var usable_w := maxf(size.x - PLAYFIELD_PAD_X * 2.0, 1.0)
	return PLAYFIELD_PAD_X + clampf(nx, 0.0, 1.0) * usable_w


func _theremin_norm_x_to_px(nx: float) -> float:
	var usable_w := maxf(size.x - THEREMIN_PAD_X * 2.0, 1.0)
	return THEREMIN_PAD_X + clampf(nx, 0.0, 1.0) * usable_w


func _theremin_norm_y_to_px(ny: float) -> float:
	var usable_h := maxf(size.y - THEREMIN_PAD_Y * 2.0, 1.0)
	return THEREMIN_PAD_Y + clampf(ny, 0.0, 1.0) * usable_h


func _get_theremin_color(nx: float, vol: float) -> Color:
	var low_col := accent_color
	var high_col := Color(1.0, 0.24, 0.84)
	var base := low_col.lerp(high_col, clampf(nx, 0.0, 1.0))
	return base.lerp(Color(0.92, 0.99, 1.0), clampf(vol * 0.25, 0.0, 0.25))


func _theremin_update(local_pos: Vector2, is_drag: bool) -> void:
	var usable_w := maxf(size.x - THEREMIN_PAD_X * 2.0, 1.0)
	var usable_h := maxf(size.y - THEREMIN_PAD_Y * 2.0, 1.0)
	var nx := clampf((local_pos.x - THEREMIN_PAD_X) / usable_w, 0.0, 1.0)
	var ny := clampf((local_pos.y - THEREMIN_PAD_Y) / usable_h, 0.0, 1.0)
	var clamped_pos := Vector2(_theremin_norm_x_to_px(nx), _theremin_norm_y_to_px(ny))

	synth_engine.trigger_or_update_voice("theremin", nx, ny)
	if loop_recorder != null:
		loop_recorder.record_voice_event("theremin", true, nx, ny)

	var vol := SynthEngine.theremin_norm_y_to_amp(ny)
	var col := _get_theremin_color(nx, vol)

	if is_drag and _voice_last_pos.has("theremin"):
		var prev_pos: Vector2 = _voice_last_pos["theremin"]
		var seg := clamped_pos - prev_pos
		var dist := seg.length()
		synth_engine.report_touch_velocity(clampf(vol * 0.45 + (dist / 28.0) * 0.65, 0.08, 1.0))
		if dist >= 1.5:
			_append_trail_point("theremin", clamped_pos, col)
			if vol > 0.04:
				var steps := clampi(int(dist / 14.0), 1, 4)
				var drag_dir := seg / dist
				for s in range(steps):
					var frac := float(s + 1) / float(steps)
					var pt := prev_pos.lerp(clamped_pos, frac)
					_spawn_trail_particle(pt, drag_dir, col)
	else:
		synth_engine.report_touch_velocity(clampf(0.22 + vol * 0.55, 0.15, 0.90))
		if _trails.has("theremin"):
			_trails["fade_%d_theremin" % Time.get_ticks_msec()] = _trails["theremin"]
			_trails.erase("theremin")
		_append_trail_point("theremin", clamped_pos, col)

	_voice_last_pos["theremin"] = clamped_pos


func _trigger_at(voice_id: String, local_pos: Vector2, is_drag: bool) -> void:
	var usable_w := maxf(size.x - PLAYFIELD_PAD_X * 2.0, 1.0)
	var h := maxf(size.y, 1.0)
	var nx := clampf((local_pos.x - PLAYFIELD_PAD_X) / usable_w, 0.0, 1.0)
	var ny := clampf(local_pos.y / h, 0.0, 1.0)
	var clamped_pos := Vector2(clampf(local_pos.x, 0.0, size.x), clampf(local_pos.y, 0.0, h))

	var midi := SynthPresets.norm_x_to_midi(nx, synth_engine.scale_mode, synth_engine.octave, synth_engine.root_semitone)
	var note_key := int(round(midi))
	var had_prev_note := _voice_last_note.has(voice_id)
	var prev_note := int(_voice_last_note.get(voice_id, -999))
	_voice_last_note[voice_id] = note_key
	var expr := clampf(1.0 - ny, 0.08, 1.0)

	var cm_active := false
	if chord_memory != null and not theremin_mode and not harp_mode:
		if not had_prev_note or note_key != prev_note:
			cm_active = chord_memory.handle_single_note_on(voice_id, midi, clampf(0.42 + expr * 0.58, 0.35, 1.0))
		elif chord_memory.enabled:
			cm_active = true

	if not cm_active:
		synth_engine.trigger_or_update_voice(voice_id, nx, ny)
		if loop_recorder != null:
			loop_recorder.record_voice_event(voice_id, true, nx, ny)
	var col := synth_engine.get_voice_color(voice_id)
	if is_drag and _voice_last_pos.has(voice_id):
		var prev_pos: Vector2 = _voice_last_pos[voice_id]
		var seg := clamped_pos - prev_pos
		var dist := seg.length()
		var speed_vel := clampf(dist / 24.0, 0.0, 1.0)
		synth_engine.report_touch_velocity(clampf(expr * 0.35 + speed_vel * 0.72, 0.12, 1.0))
		if dist >= 2.0:
			_append_trail_point(voice_id, clamped_pos, col)
			var steps := clampi(int(dist / 10.0), 1, 6)
			var drag_dir := seg / dist
			for s in range(steps):
				var frac := float(s + 1) / float(steps)
				var pt := prev_pos.lerp(clamped_pos, frac)
				_spawn_trail_particle(pt, drag_dir, col)
	else:
		var touch_boost := float(maxi(_active_touches.size(), 1) - 1) * 0.14
		synth_engine.report_touch_velocity(clampf(0.18 + expr * 0.56 + touch_boost, 0.15, 0.95))
		if _trails.has(voice_id):
			_trails["fade_%d_%s" % [Time.get_ticks_msec(), voice_id]] = _trails[voice_id]
			_trails.erase(voice_id)
		_append_trail_point(voice_id, clamped_pos, col)

	_voice_last_pos[voice_id] = clamped_pos

	if not had_prev_note or note_key != prev_note:
		_spawn_note_burst(clamped_pos, col)
		if step_sequencer != null and step_sequencer.recording:
			step_sequencer.capture_synth_note(midi, clampf(0.45 + expr * 0.55, 0.45, 1.0))


func _append_trail_point(voice_id: String, pos: Vector2, col: Color) -> void:
	if not _trails.has(voice_id):
		_trails[voice_id] = []
	var pts: Array = _trails[voice_id]
	if not pts.is_empty():
		var last_pt: Dictionary = pts[pts.size() - 1]
		if ((last_pt["pos"] as Vector2) - pos).length_squared() < 9.0:
			last_pt["life"] = 1.0
			return
	pts.append({
		"pos": pos,
		"life": 1.0,
		"color": col,
	})
	if pts.size() > MAX_TRAIL_POINTS:
		pts.pop_front()


func _spawn_trail_particle(pos: Vector2, drag_dir: Vector2, col: Color) -> void:
	var perp := Vector2(-drag_dir.y, drag_dir.x)
	var drift := (-drag_dir * randf_range(12.0, 48.0)) + perp * randf_range(-28.0, 28.0)
	_add_particle(
		pos + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0)),
		drift,
		randf_range(1.6, 2.5),
		randf_range(2.6, 5.4),
		col,
		0
	)


func _spawn_note_burst(pos: Vector2, col: Color) -> void:
	if _burst_rings.size() >= 14:
		_burst_rings.pop_front()
	_burst_rings.append({
		"pos": pos,
		"radius": 10.0,
		"max_radius": randf_range(76.0, 108.0),
		"life": 1.0,
		"color": col,
	})

	var burst_count := 12
	for i in range(burst_count):
		var base_angle := (float(i) / float(burst_count)) * TAU + randf_range(-0.18, 0.18)
		var spd := randf_range(115.0, 290.0)
		var spark_col := col.lerp(Color(1.0, 1.0, 1.0), 0.45 if (i % 3 == 0) else 0.12)
		_add_particle(
			pos + Vector2(cos(base_angle), sin(base_angle)) * randf_range(3.0, 10.0),
			Vector2(cos(base_angle), sin(base_angle)) * spd,
			randf_range(1.8, 2.9),
			randf_range(2.5, 4.8),
			spark_col,
			1
		)


func _spawn_ambient_spark(pos: Vector2, col: Color) -> void:
	var angle := randf() * TAU
	var spd := randf_range(22.0, 95.0)
	_add_particle(
		pos + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)),
		Vector2(cos(angle), sin(angle)) * spd,
		randf_range(1.5, 2.5),
		randf_range(2.0, 4.4),
		col,
		0
	)


func _process(delta: float) -> void:
	_time += delta
	if not visible and _p_count == 0 and _burst_rings.is_empty() and _trails.is_empty():
		return
	var dt := minf(delta, 0.05)

	# Zero-allocation O(1) swap-remove particle update
	var drag0 := maxf(0.0, 1.0 - dt * 2.6)
	var drag1 := maxf(0.0, 1.0 - dt * 3.8)
	var i := _p_count - 1
	while i >= 0:
		var life := _p_life[i] - _p_decay[i] * dt
		if life <= 0.0:
			_p_count -= 1
			if i != _p_count:
				_p_pos[i] = _p_pos[_p_count]
				_p_vel[i] = _p_vel[_p_count]
				_p_life[i] = _p_life[_p_count]
				_p_decay[i] = _p_decay[_p_count]
				_p_rad[i] = _p_rad[_p_count]
				_p_col[i] = _p_col[_p_count]
				_p_kind[i] = _p_kind[_p_count]
		else:
			var vel := _p_vel[i]
			_p_pos[i] = _p_pos[i] + vel * dt
			_p_vel[i] = vel * (drag1 if _p_kind[i] == 1 else drag0)
			_p_life[i] = life
		i -= 1

	var empty_trails: Array[String] = []
	for vid in _trails:
		var pts: Array = _trails[vid]
		var j := pts.size() - 1
		while j >= 0:
			var pt: Dictionary = pts[j]
			pt["life"] = float(pt["life"]) - dt * 2.1
			if float(pt["life"]) <= 0.0:
				pts.remove_at(j)
			j -= 1
		if pts.is_empty():
			empty_trails.append(str(vid))
	for vid in empty_trails:
		_trails.erase(vid)

	var r_idx := _burst_rings.size() - 1
	while r_idx >= 0:
		var ring: Dictionary = _burst_rings[r_idx]
		var life: float = float(ring["life"]) - dt * 2.6
		ring["life"] = life
		ring["radius"] = lerpf(float(ring["radius"]), float(ring["max_radius"]), clampf(dt * 9.0, 0.0, 1.0))
		if life <= 0.0:
			_burst_rings.remove_at(r_idx)
		r_idx -= 1

	if harp_mode and visible:
		_sync_harp_beams()
		var decay_e1 := exp(-dt * 2.15)
		var decay_e2 := exp(-dt * 3.85)
		var decay_e3 := exp(-dt * 5.80)
		for b in _harp_beams:
			var is_held := not str(b.get("hold_pointer", "")).is_empty()
			var base_f := float(b["freq"])
			var e := float(b["energy"])
			if e > 0.002:
				var d1 := exp(-dt * 1.15) if is_held else decay_e1
				b["energy"] = maxf(e * d1, 0.24 if is_held else 0.0)
				b["phase"] = float(b["phase"]) + base_f * dt
			else:
				b["energy"] = 0.24 if is_held else 0.0
			var e2 := float(b.get("m2_energy", 0.0))
			if e2 > 0.002:
				b["m2_energy"] = e2 * decay_e2
				b["m2_phase"] = float(b.get("m2_phase", 0.0)) + base_f * 2.02 * dt
			else:
				b["m2_energy"] = 0.0
			var e3 := float(b.get("m3_energy", 0.0))
			if e3 > 0.002:
				b["m3_energy"] = e3 * decay_e3
				b["m3_phase"] = float(b.get("m3_phase", 0.0)) + base_f * 3.05 * dt
			else:
				b["m3_energy"] = 0.0
			if is_held:
				b["hold_time"] = float(b.get("hold_time", 0.0)) + dt
			var fl := float(b["flash"])
			if fl > 0.002:
				b["flash"] = maxf(0.0, fl - dt * 4.6)
			else:
				b["flash"] = 0.0

	if synth_engine != null and visible and theremin_mode:
		if air_theremin != null and air_theremin.enabled:
			var manual_holding := _mouse_down or _theremin_touch_idx != -1
			if not manual_holding:
				if air_theremin.is_tracking:
					var air_pos := Vector2(
						_theremin_norm_x_to_px(air_theremin.hand_x),
						_theremin_norm_y_to_px(air_theremin.hand_y)
					)
					_theremin_update(air_pos, _air_was_tracking)
					_air_was_tracking = true
				elif _air_was_tracking:
					_air_was_tracking = false
					if not _mouse_hover_active:
						_theremin_release()
		elif _air_was_tracking:
			_air_was_tracking = false
			if not _mouse_down and _theremin_touch_idx == -1 and not _mouse_hover_active:
				_theremin_release()

		var found_th := false
		var voices := synth_engine.get_visual_voices()
		for v in voices:
			if bool(v.get("theremin", false)) and (bool(v["active"]) or bool(v["drone"])):
				_theremin_visual_nx = lerpf(_theremin_visual_nx, float(v["norm_x"]), clampf(dt * 26.0, 0.0, 1.0))
				_theremin_visual_ny = lerpf(_theremin_visual_ny, float(v["norm_y"]), clampf(dt * 26.0, 0.0, 1.0))
				_theremin_visual_vol = lerpf(_theremin_visual_vol, float(v.get("vol", v["amp"])), clampf(dt * 22.0, 0.0, 1.0))
				found_th = true
				break
		_theremin_visual_active = found_th
		if not found_th:
			_theremin_visual_vol = lerpf(_theremin_visual_vol, 0.0, clampf(dt * 12.0, 0.0, 1.0))

	if synth_engine != null and visible and not harp_mode:
		_particle_spawn_accum += dt
		if _particle_spawn_accum >= 0.036:
			_particle_spawn_accum = 0.0
			var voices := synth_engine.get_visual_voices()
			for v in voices:
				if bool(v["active"]) or bool(v["drone"]):
					if theremin_mode:
						var vol_v := float(v.get("vol", v["amp"]))
						if vol_v > 0.04:
							var pos := Vector2(_theremin_norm_x_to_px(float(v["norm_x"])), _theremin_norm_y_to_px(float(v["norm_y"])))
							_spawn_ambient_spark(pos, _get_theremin_color(float(v["norm_x"]), vol_v))
					else:
						var pos := Vector2(_norm_x_to_px(float(v["norm_x"])), float(v["norm_y"]) * size.y)
						_spawn_ambient_spark(pos, v["color"] as Color)

	if visible:
		if not hide_playfield_scope:
			_scope_trail_accum = minf(_scope_trail_accum + dt, PLAYFIELD_TRAIL_INTERVAL * 2.0)
			_scope_afterglow = maxf(_scope_afterglow * exp(-dt * 4.5), 0.0)
		else:
			_scope_trail_filled = 0
			_scope_trail_accum = 0.0
		queue_redraw()


func _draw() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	var w := size.x
	var h := size.y
	var energy := synth_engine.rms_level if synth_engine != null else 0.0
	var kick_e := beat_engine.kick_env if (beat_engine != null and beat_engine.playing) else 0.0

	# 1. Subtle synthwave cyber grid (pulses in sync with BeatEngine!)
	var grid_alpha := (0.045 if (harp_mode or theremin_mode) else 0.07) + energy * 0.10 + kick_e * 0.12
	var grid_col := Color(accent_color.r, accent_color.g, accent_color.b, grid_alpha)
	var horiz_lines := 6
	for r in range(1, horiz_lines):
		var y := h * (float(r) / float(horiz_lines))
		draw_line(Vector2(0.0, y), Vector2(w, y), grid_col, 1.0 + kick_e * 0.8)

	# Synced beat progress micro-bar along top edge when backing beat or loop is running
	if beat_engine != null and beat_engine.playing:
		var pat_col := beat_engine.get_pattern_accent()
		var bar_w := w * beat_engine.bar_phase
		draw_rect(Rect2(0.0, 0.0, w, 3.0), Color(pat_col.r, pat_col.g, pat_col.b, 0.16), true)
		draw_rect(Rect2(0.0, 0.0, bar_w, 3.0), Color(pat_col.r, pat_col.g, pat_col.b, 0.82), true)

	if loop_recorder != null and (loop_recorder.recording or loop_recorder.playing_loop):
		var loop_col := Color(1.0, 0.22, 0.35, 0.85) if loop_recorder.recording else Color(0.45, 1.0, 0.32, 0.72)
		draw_rect(Rect2(0.0, 4.0, w * loop_recorder.loop_phase, 2.5), loop_col, true)

	if step_sequencer != null and (step_sequencer.playing or step_sequencer.recording):
		var seq_col := Color(1.0, 0.24, 0.44, 0.90) if step_sequencer.recording else Color(0.16, 1.0, 0.78, 0.78)
		draw_rect(Rect2(0.0, 7.0, w, 2.5), Color(seq_col.r, seq_col.g, seq_col.b, 0.16), true)
		draw_rect(Rect2(0.0, 7.0, w * step_sequencer.loop_phase, 2.5), seq_col, true)

	# 2 & 3. Mode-specific playfield core visuals
	if theremin_mode:
		if not hide_playfield_scope:
			_draw_oscilloscope(w, h, energy + kick_e * 0.18, 0.52)
		_draw_theremin_field(w, h, energy, kick_e)
	elif harp_mode:
		# Subtle background oscilloscope breathing behind the laser strings
		if not hide_playfield_scope:
			_draw_oscilloscope(w, h, energy + kick_e * 0.20, 0.42)
		_draw_laser_harp(w, h, energy, kick_e)
	else:
		if synth_engine != null:
			if _guides_scale_cache != synth_engine.scale_mode or _guides_octave_cache != synth_engine.octave or _guides_root_cache != synth_engine.root_semitone or _guides_cache.is_empty():
				_guides_scale_cache = synth_engine.scale_mode
				_guides_octave_cache = synth_engine.octave
				_guides_root_cache = synth_engine.root_semitone
				_guides_cache = SynthPresets.get_guide_positions(synth_engine.scale_mode, synth_engine.octave, synth_engine.root_semitone)
			for g in _guides_cache:
				var gx := _norm_x_to_px(float(g["norm_x"]))
				var is_root := bool(g["is_root"])
				var line_col := Color(accent_color.r, accent_color.g, accent_color.b, 0.28 if is_root else 0.13)
				draw_line(Vector2(gx, 14.0), Vector2(gx, h - 14.0), line_col, 1.8 if is_root else 1.0)
				var lbl := str(g["label"])
				var lbl_col := Color(accent_color.r, accent_color.g, accent_color.b, 0.72 if is_root else 0.42)
				draw_string(_font_label, Vector2(gx - 12.0, h - 16.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, lbl_col)
		if not hide_playfield_scope:
			_draw_oscilloscope(w, h, energy + kick_e * 0.25, 1.0)

	# 4. Glowing Neon Drag Ribbon Trails
	for vid in _trails:
		var pts: Array = _trails[vid]
		if pts.size() >= 2:
			for k in range(pts.size() - 1):
				var p0: Dictionary = pts[k]
				var p1: Dictionary = pts[k + 1]
				var a: float = minf(float(p0["life"]), float(p1["life"]))
				if a <= 0.02:
					continue
				var col: Color = p1["color"]
				var v0: Vector2 = p0["pos"]
				var v1: Vector2 = p1["pos"]
				draw_line(v0, v1, Color(col.r, col.g, col.b, a * 0.22), 14.0 * a + 2.0, true)
				draw_line(v0, v1, Color(col.r, col.g, col.b, a * 0.65), 5.5 * a + 1.0, true)
				draw_line(v0, v1, Color(0.95, 0.99, 1.0, a * 0.85), 2.0 * a + 0.5, true)

	# 5. Note-change / Pluck Shockwave Rings
	for ring in _burst_rings:
		var r_col: Color = ring["color"]
		var r_life: float = float(ring["life"])
		var r_rad: float = float(ring["radius"])
		var r_pos: Vector2 = ring["pos"]
		draw_arc(r_pos, r_rad, 0.0, TAU, 32, Color(r_col.r, r_col.g, r_col.b, r_life * 0.28), 6.0 * r_life + 1.0, true)
		draw_arc(r_pos, r_rad, 0.0, TAU, 32, Color(0.96, 0.99, 1.0, r_life * 0.78), 2.0 * r_life + 0.6, true)

	# 6. Neon Trail & Burst Particles (SoA zero-allocation pool)
	for pi in range(_p_count):
		var col := _p_col[pi]
		var life := _p_life[pi]
		var pos := _p_pos[pi]
		var rad := _p_rad[pi] * life
		var kind := _p_kind[pi]
		if kind == 1:
			var vel := _p_vel[pi]
			var tail := pos - vel * 0.045
			draw_line(tail, pos, Color(col.r, col.g, col.b, life * 0.35), rad * 2.2, true)
			draw_line(tail, pos, Color(col.r, col.g, col.b, life * 0.92), maxf(rad * 0.95, 1.4), true)
			draw_circle(pos, maxf(rad * 0.7, 1.2), Color(1.0, 1.0, 1.0, life * 0.9))
		else:
			draw_circle(pos, rad * 2.4, Color(col.r, col.g, col.b, life * 0.20))
			draw_circle(pos, rad * 1.25, Color(col.r, col.g, col.b, life * 0.62))
			draw_circle(pos, maxf(rad * 0.55, 1.0), Color(0.95, 0.99, 1.0, life * 0.88))

	# 7. Active Touch / Voice Rings & Beams (XY / Theremin mode + any held drones)
	if synth_engine != null:
		var voices := synth_engine.get_visual_voices()
		for v in voices:
			if harp_mode and not bool(v.get("drone", false)):
				continue
			if theremin_mode:
				_draw_theremin_orb(v, w, h)
			else:
				_draw_voice_orb(v, w, h)

		# 8. Active Smart Chord Progression Live Pill Strip
		if synth_engine.is_smart_chord_active() and not theremin_mode:
			_draw_chord_prog_strip(w)


func _draw_chord_prog_strip(w: float) -> void:
	var labels := synth_engine.get_prog_chord_labels()
	if labels.is_empty():
		return
	var pill_w := 76.0
	var pill_h := 25.0
	var gap := 6.0
	var mode_w := 88.0
	var total_w := mode_w + gap + float(labels.size()) * pill_w + float(labels.size() - 1) * gap
	var start_x := (w - total_w) * 0.5
	var y := 12.0
	var cur_step := posmod(synth_engine.prog_step, labels.size())
	var prog_col := Color(0.96, 0.28, 0.88)
	var step_col := Color(0.16, 1.0, 0.78)

	# 1-TOUCH / step mode badge on left of strip
	var mode_rect := Rect2(start_x, y, mode_w, pill_h)
	draw_rect(mode_rect, Color(0.04, 0.08, 0.14, 0.82), true)
	draw_rect(mode_rect, Color(step_col.r, step_col.g, step_col.b, 0.78), false, 1.4)
	var mode_txt := "1T · TOUCH" if synth_engine.prog_step_mode == 1 else "1T · BAR"
	draw_string(_font_label, Vector2(start_x, y + 17.0), mode_txt, HORIZONTAL_ALIGNMENT_CENTER, mode_w, 11, Color(step_col.r, step_col.g, step_col.b, 0.96))

	var chords_x := start_x + mode_w + gap
	for i in range(labels.size()):
		var px := chords_x + float(i) * (pill_w + gap)
		var rect := Rect2(px, y, pill_w, pill_h)
		var is_cur := (i == cur_step)
		var bg := Color(prog_col.r, prog_col.g, prog_col.b, 0.30) if is_cur else Color(0.04, 0.05, 0.12, 0.76)
		var bd := Color(prog_col.r, prog_col.g, prog_col.b, 0.96) if is_cur else Color(0.32, 0.42, 0.64, 0.42)
		draw_rect(rect, bg, true)
		draw_rect(rect, bd, false, 1.8 if is_cur else 1.0)
		var tc := Color(1.0, 0.96, 1.0, 0.98) if is_cur else Color(0.68, 0.78, 0.92, 0.74)
		draw_string(_font_label, Vector2(px, y + 17.0), labels[i], HORIZONTAL_ALIGNMENT_CENTER, pill_w, 12, tc)


func _draw_theremin_field(w: float, h: float, energy: float, kick_e: float) -> void:
	var pad_x := THEREMIN_PAD_X
	var pad_y := THEREMIN_PAD_Y
	var y_top := pad_y
	var y_bot := h - pad_y
	var field_h := maxf(y_bot - y_top, 1.0)
	var vol_x := 30.0
	var pitch_x := w - 30.0
	var th_cyan := accent_color
	var th_mag := Color(1.0, 0.24, 0.84)
	var active_glow := 0.35 + _theremin_visual_vol * 0.65 + energy * 0.30

	# Subtle electromagnetic field waves spanning between Volume Antenna (left) and Pitch Antenna (right)
	var wave_count := 5
	var segs := 32
	if _theremin_wave_pts.size() != segs + 1:
		_theremin_wave_pts.resize(segs + 1)
	var pull_x := _theremin_norm_x_to_px(_theremin_visual_nx)
	var pull_y := _theremin_norm_y_to_px(_theremin_visual_ny)
	for wi in range(wave_count):
		var frac := float(wi + 1) / float(wave_count + 1)
		var base_y := lerpf(y_top, y_bot, frac)
		var col_w := th_cyan.lerp(th_mag, frac)
		var wave_a := (0.07 + 0.08 * _theremin_visual_vol + kick_e * 0.06)
		for s in range(segs + 1):
			var t := float(s) / float(segs)
			var px := lerpf(vol_x + 12.0, pitch_x - 12.0, t)
			var env_pin := sin(t * PI)
			var ripple := sin(t * TAU * (2.5 + float(wi) * 0.5) - _time * (1.8 + _theremin_visual_nx * 3.0) + float(wi)) * (4.0 + energy * 14.0) * env_pin
			var py := base_y + ripple
			if _theremin_visual_active:
				var dx_p := (px - pull_x) / maxf(w * 0.22, 1.0)
				var dy_p := (base_y - pull_y) / maxf(h * 0.32, 1.0)
				var attract := exp(-(dx_p * dx_p + dy_p * dy_p))
				py = lerpf(py, pull_y, attract * (0.25 + 0.35 * _theremin_visual_vol))
			_theremin_wave_pts[s] = Vector2(px, py)
		draw_polyline(_theremin_wave_pts, Color(col_w.r, col_w.g, col_w.b, wave_a), 1.6, true)

	# Left: VOLUME ANTENNA loop & glowing amplitude meter rail
	var vol_rail_col := Color(th_cyan.r, th_cyan.g, th_cyan.b, 0.26 + kick_e * 0.15)
	draw_line(Vector2(vol_x, y_top), Vector2(vol_x, y_bot), vol_rail_col, 4.0, true)
	draw_arc(Vector2(vol_x, y_top + 10.0), 10.0, PI, TAU, 16, Color(th_cyan.r, th_cyan.g, th_cyan.b, 0.65), 2.2, true)

	# Filled vertical volume glow bar from bottom up to current volume
	var fill_h := clampf(_theremin_visual_vol, 0.0, 1.0) * field_h
	if fill_h > 1.5:
		var fill_top := y_bot - fill_h
		draw_line(Vector2(vol_x, y_bot), Vector2(vol_x, fill_top), Color(th_cyan.r, th_cyan.g, th_cyan.b, 0.28), 14.0, true)
		draw_line(Vector2(vol_x, y_bot), Vector2(vol_x, fill_top), Color(th_cyan.r, th_cyan.g, th_cyan.b, 0.85), 4.5, true)
		draw_line(Vector2(vol_x, y_bot), Vector2(vol_x, fill_top), Color(0.95, 0.99, 1.0, 0.92), 1.8, true)

	# Volume scale ticks (0% .. 100%)
	for ti in range(5):
		var tf := float(ti) / 4.0
		var ty := lerpf(y_bot, y_top, tf)
		var tick_len := 10.0 if (ti == 0 or ti == 2 or ti == 4) else 6.0
		draw_line(Vector2(vol_x + 5.0, ty), Vector2(vol_x + 5.0 + tick_len, ty), Color(th_cyan.r, th_cyan.g, th_cyan.b, 0.45), 1.4)
	draw_string(_font_label, Vector2(vol_x - 13.0, y_top - 6.0), "VOL", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(th_cyan.r, th_cyan.g, th_cyan.b, 0.85))

	# Right: PITCH ANTENNA vertical rod & pulsing electromagnetic arcs
	var pitch_pulse := 0.82 + 0.18 * sin(_time * 4.2)
	draw_line(Vector2(pitch_x, y_top + 6.0), Vector2(pitch_x, y_bot), Color(th_mag.r, th_mag.g, th_mag.b, 0.22 * active_glow), 14.0, true)
	draw_line(Vector2(pitch_x, y_top + 6.0), Vector2(pitch_x, y_bot), Color(th_mag.r, th_mag.g, th_mag.b, 0.72 * pitch_pulse), 4.0, true)
	draw_line(Vector2(pitch_x, y_top + 6.0), Vector2(pitch_x, y_bot), Color(1.0, 0.94, 0.99, 0.92), 1.6, true)
	# Antenna tip diode
	draw_circle(Vector2(pitch_x, y_top + 6.0), 10.0 + energy * 8.0, Color(th_mag.r, th_mag.g, th_mag.b, 0.26 * active_glow))
	draw_circle(Vector2(pitch_x, y_top + 6.0), 4.0, Color(1.0, 0.97, 1.0, 0.95))
	# Concentric RF field arcs radiating left from Pitch Antenna
	var arc_center := Vector2(pitch_x, lerpf(y_top, y_bot, 0.5))
	for ai in range(3):
		var phase_a := fmod(_time * 0.65 + float(ai) / 3.0, 1.0)
		var ar := 22.0 + phase_a * 88.0
		var aa := (1.0 - phase_a) * (0.20 + energy * 0.28 + _theremin_visual_vol * 0.18)
		draw_arc(arc_center, ar, PI * 0.62, PI * 1.38, 20, Color(th_mag.r, th_mag.g, th_mag.b, aa), 1.8, true)
	draw_string(_font_label, Vector2(pitch_x - 20.0, y_top - 6.0), "PITCH", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(th_mag.r, th_mag.g, th_mag.b, 0.88))

	# Bottom: Continuous unquantized frequency ruler (fine micro-ticks + octave reference labels)
	var ruler_y := y_bot + 2.0
	draw_line(Vector2(pad_x, ruler_y), Vector2(w - pad_x, ruler_y), Color(th_cyan.r, th_cyan.g, th_cyan.b, 0.30), 1.5)
	var octave_off := synth_engine.octave if synth_engine != null else 0
	var base_midi := SynthPresets.BASE_MIDI + float(octave_off) * 12.0
	for st in range(25):
		var nx := float(st) / SynthPresets.SPAN_SEMITONES
		var rx := _theremin_norm_x_to_px(nx)
		var is_oct := (st % 12) == 0
		var is_fifth := (st % 12) == 7
		var tick_h := 10.0 if is_oct else (6.0 if is_fifth else 3.5)
		var t_col := th_cyan.lerp(th_mag, nx)
		t_col.a = 0.72 if is_oct else (0.42 if is_fifth else 0.22)
		draw_line(Vector2(rx, ruler_y - tick_h), Vector2(rx, ruler_y + 2.0), t_col, 1.8 if is_oct else 1.0)
		if is_oct or is_fifth:
			var midi := base_midi + float(st)
			var freq := SynthPresets.midi_to_freq(midi)
			var lbl := "%s · %dHz" % [SynthPresets.midi_to_note_name(midi), int(round(freq))]
			var lx := clampf(rx - 30.0, pad_x - 8.0, w - pad_x - 76.0)
			draw_string(_font_label, Vector2(lx, h - 5.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(t_col.r, t_col.g, t_col.b, 0.84 if is_oct else 0.56))

	# Air / Camera Theremin neon tracking reticle, aura & status pill
	if air_theremin != null and air_theremin.enabled:
		_draw_air_theremin_overlay(w, h)


func _draw_air_theremin_overlay(w: float, _h: float) -> void:
	var st_col := Color(0.16, 1.0, 0.74)
	if air_theremin.status == AirThereminTracker.Status.REQUESTING:
		st_col = Color(0.24, 0.88, 1.0)
	elif air_theremin.using_fallback:
		st_col = Color(1.0, 0.78, 0.22)

	# Top-center Air Cam status pill
	var pill_txt := air_theremin.status_message
	var pill_w := clampf(float(pill_txt.length()) * 7.6 + 38.0, 210.0, minf(w - 140.0, 440.0))
	var pill_h := 24.0
	var pill_x := (w - pill_w) * 0.5
	var pill_y := 12.0
	draw_rect(Rect2(pill_x, pill_y, pill_w, pill_h), Color(0.04, 0.06, 0.13, 0.84), true)
	draw_rect(Rect2(pill_x, pill_y, pill_w, pill_h), Color(st_col.r, st_col.g, st_col.b, 0.82), false, 1.4)
	var dot_pulse := 0.65 + 0.35 * sin(_time * 6.0)
	draw_circle(Vector2(pill_x + 13.0, pill_y + pill_h * 0.5), 4.0, Color(st_col.r, st_col.g, st_col.b, dot_pulse))
	draw_string(_font_label, Vector2(pill_x + 22.0, pill_y + 16.5), pill_txt, HORIZONTAL_ALIGNMENT_LEFT, pill_w - 28.0, 11, Color(0.92, 0.98, 1.0, 0.94))

	# Neon hand-tracking reticle & aura
	var pos := Vector2(_theremin_norm_x_to_px(air_theremin.hand_x), _theremin_norm_y_to_px(air_theremin.hand_y))
	var active_f := 1.0 if air_theremin.is_tracking else 0.38
	var motion := air_theremin.motion_intensity
	var r_outer := 30.0 + motion * 26.0 + sin(_time * 5.0) * 3.0
	var r_inner := 16.0 + motion * 8.0

	# Soft radial aura
	draw_circle(pos, r_outer * 1.45, Color(st_col.r, st_col.g, st_col.b, (0.06 + motion * 0.10) * active_f))
	# Rotating segmented scanner arcs
	var rot := _time * (1.6 + motion * 2.8)
	for seg in range(4):
		var a0 := rot + float(seg) * (TAU * 0.25)
		draw_arc(pos, r_outer, a0, a0 + 0.85, 14, Color(st_col.r, st_col.g, st_col.b, 0.62 * active_f), 2.0, true)
	draw_arc(pos, r_inner, 0.0, TAU, 24, Color(st_col.r, st_col.g, st_col.b, 0.42 * active_f), 1.4, true)

	# 4 neon corner target brackets
	var b_off := r_inner + 8.0
	var b_len := 7.0
	var b_col := Color(0.95, 0.99, 1.0, 0.78 * active_f)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var c := pos + Vector2(sx * b_off, sy * b_off)
			draw_line(c, c + Vector2(-sx * b_len, 0.0), b_col, 1.8, true)
			draw_line(c, c + Vector2(0.0, -sy * b_len), b_col, 1.8, true)

	# Subtle tracking badge below reticle
	var tag := "AIR LOCK" if air_theremin.is_tracking else "WAVE HAND"
	if air_theremin.using_fallback:
		tag = "HOVER LOCK" if air_theremin.is_tracking else "MOVE CURSOR"
	draw_string(_font_label, Vector2(pos.x - 42.0, pos.y + r_outer + 15.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 10, Color(st_col.r, st_col.g, st_col.b, 0.86 * active_f))


func _draw_theremin_orb(v: Dictionary, w: float, h: float) -> void:
	var nx := float(v["norm_x"])
	var ny := float(v["norm_y"])
	var pos := Vector2(_theremin_norm_x_to_px(nx), _theremin_norm_y_to_px(ny))
	var vol := clampf(float(v.get("vol", v["amp"])), 0.0, 1.0)
	var vis_strength := maxf(vol, 0.18)
	var col := _get_theremin_color(nx, vol)
	var is_drone: bool = bool(v["drone"])

	var vol_x := 30.0
	var y_bot := h - THEREMIN_PAD_Y + 2.0

	# Glowing crosshair projection beams to Volume Antenna (left) and Frequency Ruler (bottom)
	draw_line(Vector2(pos.x, THEREMIN_PAD_Y), Vector2(pos.x, y_bot), Color(col.r, col.g, col.b, 0.16 + vol * 0.28), 2.0, true)
	draw_line(Vector2(vol_x, pos.y), Vector2(w - 30.0, pos.y), Color(col.r, col.g, col.b, 0.14 + vol * 0.24), 1.6, true)

	# Axis intersection markers on Volume Rail and Frequency Ruler
	draw_circle(Vector2(vol_x, pos.y), 5.5 + vol * 3.5, Color(col.r, col.g, col.b, 0.85))
	draw_circle(Vector2(vol_x, pos.y), 2.5, Color(1.0, 1.0, 1.0, 0.95))
	draw_circle(Vector2(pos.x, y_bot), 5.0 + vol * 3.0, Color(col.r, col.g, col.b, 0.85))
	draw_circle(Vector2(pos.x, y_bot), 2.2, Color(1.0, 1.0, 1.0, 0.95))

	# Harmonic electromagnetic energy rings around the active finger
	var freq := float(v["freq"])
	var shimmer := 1.0 + sin(_time * (6.0 + nx * 10.0)) * (0.06 + vol * 0.08)
	var base_r := (18.0 + vol * 34.0) * shimmer

	draw_circle(pos, base_r * 1.65, Color(col.r, col.g, col.b, 0.09 * vis_strength))
	draw_arc(pos, base_r * 1.32, 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.36 * vis_strength), 2.2, true)
	draw_arc(pos, base_r * 0.82, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.85 * vis_strength), 2.8, true)
	# Crosshair reticle ticks
	var ret_in := base_r * 0.42
	var ret_out := base_r * 1.08
	var ret_col := Color(0.95, 0.99, 1.0, 0.72 * vis_strength)
	draw_line(pos + Vector2(-ret_out, 0.0), pos + Vector2(-ret_in, 0.0), ret_col, 1.6, true)
	draw_line(pos + Vector2(ret_in, 0.0), pos + Vector2(ret_out, 0.0), ret_col, 1.6, true)
	draw_line(pos + Vector2(0.0, -ret_out), pos + Vector2(0.0, -ret_in), ret_col, 1.6, true)
	draw_line(pos + Vector2(0.0, ret_in), pos + Vector2(0.0, ret_out), ret_col, 1.6, true)
	draw_circle(pos, 5.5 + vol * 5.0, Color(0.96, 0.99, 1.0, 0.92 * vis_strength))

	if is_drone:
		var rot := _time * 1.8
		for seg in range(6):
			var a0 := rot + float(seg) * (TAU / 6.0)
			draw_arc(pos, base_r * 1.54, a0, a0 + 0.55, 10, Color(1.0, 0.85, 0.25, 0.85), 2.6, true)

	# Floating live pitch & volume readout badge
	var vol_pct := int(round(vol * 100.0))
	var tag := "%.1f Hz · %s · %d%%" % [freq, str(v["note"]), vol_pct]
	if is_drone:
		tag = "HOLD " + tag
	var tag_pos := Vector2(clampf(pos.x - 66.0, THEREMIN_PAD_X, w - THEREMIN_PAD_X - 165.0), maxf(pos.y - base_r - 14.0, 22.0))
	draw_string(_font_label, tag_pos + Vector2(1.0, 1.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.0, 0.0, 0.0, 0.88))
	draw_string(_font_label, tag_pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(col.r, col.g, col.b, 0.98))


func _draw_laser_harp(w: float, h: float, energy: float, kick_e: float) -> void:
	_sync_harp_beams()
	if _harp_beams.is_empty():
		return

	var y_top := 20.0
	var y_bot := h - 34.0
	var rail_col := Color(accent_color.r, accent_color.g, accent_color.b, 0.22 + energy * 0.16 + kick_e * 0.22)
	draw_line(Vector2(HARP_PAD_X - 20.0, y_top), Vector2(w - HARP_PAD_X + 20.0, y_top), rail_col, 2.0)
	draw_line(Vector2(HARP_PAD_X - 20.0, y_bot), Vector2(w - HARP_PAD_X + 20.0, y_bot), rail_col, 2.0)

	# Subtle stereo field L / R rail markers
	var stereo_l_col := Color(0.14, 0.94, 1.0, 0.55 + energy * 0.30)
	var stereo_r_col := Color(1.0, 0.28, 0.88, 0.55 + energy * 0.30)
	draw_string(_font_label, Vector2(HARP_PAD_X - 36.0, y_top + 4.0), "L", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, stereo_l_col)
	draw_string(_font_label, Vector2(w - HARP_PAD_X + 26.0, y_top + 4.0), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, stereo_r_col)

	for beam in _harp_beams:
		var bx := _harp_norm_x_to_px(float(beam["norm_x"]))
		var col := _get_beam_color(beam)
		var is_root := bool(beam["is_root"])
		var b_e := float(beam["energy"])
		var m2_e := float(beam.get("m2_energy", 0.0))
		var m3_e := float(beam.get("m3_energy", 0.0))
		var flash := float(beam["flash"])
		var p_vel := float(beam.get("pluck_vel", 0.5))
		var is_held := not str(beam.get("hold_pointer", "")).is_empty()
		var pull_px := float(beam.get("hold_pull_px", 0.0)) if is_held else 0.0
		var hold_y := float(beam.get("hold_y", 0.5))
		var shimmer := 0.88 + 0.12 * sin(_time * 4.5 + float(beam["index"]) * 0.85)
		var root_boost := 1.18 if is_root else 1.0

		var outer_w := (13.0 * root_boost) + b_e * 16.0 + flash * 11.0 + kick_e * 3.5 + (4.0 if is_held else 0.0)
		var mid_w := (4.4 * root_boost) + b_e * 5.2 + flash * 3.8 + (1.6 if is_held else 0.0)
		var core_w := (1.5 * root_boost) + b_e * 1.9 + flash * 2.0

		var outer_col := Color(col.r, col.g, col.b, clampf((0.12 + b_e * 0.16 + flash * 0.12) * shimmer, 0.0, 0.42))
		var mid_col := Color(col.r, col.g, col.b, clampf((0.46 + b_e * 0.40 + flash * 0.18) * shimmer, 0.0, 0.96))
		var core_col := Color(0.95, 0.99, 1.0, clampf(0.76 + b_e * 0.22 + flash * 0.14, 0.0, 1.0))

		if b_e > 0.008 or is_held or absf(pull_px) > 0.2:
			var amp1 := float(beam["amp"])
			var amp2 := float(beam.get("m2_amp", 0.0))
			var amp3 := float(beam.get("m3_amp", 0.0))
			var ph1 := float(beam["phase"])
			var ph2 := float(beam.get("m2_phase", 0.0))
			var ph3 := float(beam.get("m3_phase", 0.0))
			var py := hold_y if is_held else float(beam["pluck_y"])
			var s1_osc := sin(ph1)
			var s2_osc := sin(ph2)
			var s3_osc := sin(ph3)
			var vib_scale := 0.45 if is_held else 1.0
			var safe_hy := clampf(hold_y, 0.06, 0.94)

			for s in range(HARP_SEGMENTS + 1):
				var t := float(s) / float(HARP_SEGMENTS)
				var y := lerpf(y_top, y_bot, t)
				# Multi-mode standing-wave displacement pinned at top & bottom emitters
				var m1 := sin(t * PI) * s1_osc * amp1 * b_e
				var m2 := sin(t * TAU) * s2_osc * amp2 * m2_e
				var m3 := sin(t * PI * 3.0) * s3_osc * amp3 * m3_e
				var disp := (m1 + m2 + m3) * vib_scale
				# Physical triangular bow pull toward the holding finger
				if is_held and absf(pull_px) > 0.1:
					var tri := (t / safe_hy) if t <= safe_hy else ((1.0 - t) / (1.0 - safe_hy))
					disp += pull_px * clampf(tri, 0.0, 1.0)
				_beam_pts[s] = Vector2(bx + disp, y)
				# Inverted phase harmonic ghost envelope for high-velocity strums
				_beam_ghost_pts[s] = Vector2(bx - disp * 0.65, y)

			# Luminous standing-wave ghost aura on energetic plucks
			if b_e > 0.18 and not is_held:
				var ghost_a := clampf((b_e - 0.15) * (0.18 + p_vel * 0.22), 0.0, 0.34)
				draw_polyline(_beam_ghost_pts, Color(col.r, col.g, col.b, ghost_a), mid_w * 1.15, true)

			draw_polyline(_beam_pts, outer_col, outer_w, true)
			draw_polyline(_beam_pts, mid_col, mid_w, true)
			draw_polyline(_beam_pts, core_col, core_w, true)

			# Pluck-point luminous flare & horizontal laser lens streak
			var py_px := lerpf(y_top, y_bot, py)
			var center_idx := clampi(int(round(py * float(HARP_SEGMENTS))), 0, HARP_SEGMENTS)
			var flare_pos := _beam_pts[center_idx]
			var flare_r := (12.0 + p_vel * 10.0) + b_e * 16.0 + flash * 14.0
			draw_circle(flare_pos, flare_r, Color(col.r, col.g, col.b, (0.20 + flash * 0.28) * minf(b_e + (0.35 if is_held else 0.0), 1.0)))
			draw_circle(flare_pos, 4.5 + flash * 5.5, Color(1.0, 1.0, 1.0, 0.90 * minf(b_e + (0.45 if is_held else 0.0), 1.0)))
			if flash > 0.05:
				var streak_w := (20.0 + p_vel * 34.0) + flash * 42.0
				draw_line(
					Vector2(flare_pos.x - streak_w, py_px),
					Vector2(flare_pos.x + streak_w, py_px),
					Color(0.95, 0.99, 1.0, 0.70 * flash),
					2.2 + p_vel * 1.2,
					true
				)

			# Tactile finger-lock halo & pitch-bend readout when holding/sliding on a beam
			if is_held:
				var hold_r := 18.0 + sin(_time * 8.0) * 2.5
				draw_arc(flare_pos, hold_r, 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.85), 2.4, true)
				draw_arc(flare_pos, hold_r + 6.0, 0.0, TAU, 28, Color(0.95, 0.99, 1.0, 0.42), 1.2, true)
				var bend_s := float(beam.get("hold_bend_semi", 0.0))
				if absf(bend_s) > 0.08:
					var b_txt := "%+.2fst" % bend_s
					draw_string(_font_label, flare_pos + Vector2(-24.0, -hold_r - 8.0), b_txt, HORIZONTAL_ALIGNMENT_CENTER, 48.0, 10, Color(0.95, 0.99, 1.0, 0.92))
		else:
			var top_pt := Vector2(bx, y_top)
			var bot_pt := Vector2(bx, y_bot)
			draw_line(top_pt, bot_pt, outer_col, outer_w, true)
			draw_line(top_pt, bot_pt, mid_col, mid_w, true)
			draw_line(top_pt, bot_pt, core_col, core_w, true)

		# Top & bottom laser emitter diodes with stereo-pan energy pulse
		var diode_r := (5.0 if is_root else 3.8) + b_e * 3.4 + flash * 2.8 + (1.8 if is_held else 0.0)
		var diode_halo := Color(col.r, col.g, col.b, 0.26 + b_e * 0.38 + flash * 0.26)
		var diode_core := Color(0.95, 0.99, 1.0, 0.85 + flash * 0.15)
		draw_circle(Vector2(bx, y_top), diode_r * 2.2, diode_halo)
		draw_circle(Vector2(bx, y_top), diode_r * 0.72, diode_core)
		draw_circle(Vector2(bx, y_bot), diode_r * 2.4, diode_halo)
		draw_circle(Vector2(bx, y_bot), diode_r * 0.78, diode_core)

		# Crisp note label beneath bottom emitter
		var lbl := str(beam["label"])
		var lbl_col := col.lerp(Color(1.0, 1.0, 1.0), clampf((0.45 if is_root else 0.18) + b_e * 0.55 + flash * 0.4, 0.0, 1.0))
		lbl_col.a = clampf((0.92 if is_root else 0.72) + b_e * 0.28, 0.0, 1.0)
		var lbl_size := 13 if is_root else 12
		var lbl_x := bx - (11.0 if lbl.length() <= 2 else 15.0)
		var lbl_y := h - 11.0
		draw_string(_font_label, Vector2(lbl_x + 1.0, lbl_y + 1.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl_size, Color(0.0, 0.0, 0.0, 0.85))
		draw_string(_font_label, Vector2(lbl_x, lbl_y), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl_size, lbl_col)


func _draw_oscilloscope(w: float, h: float, energy: float, opacity: float = 1.0) -> void:
	if synth_engine == null:
		return
	var n_ring := SynthEngine.SCOPE_SIZE
	if synth_engine.scope_samples.size() != n_ring:
		return

	var primary_col := accent_color
	var sec_col := palette_secondary if custom_palette_active else primary_col.lerp(Color(0.24, 0.52, 1.0), 0.55)
	var ter_col := palette_tertiary if custom_palette_active else Color(0.95, 0.22, 0.88)

	# 1. Unwrap SynthEngine circular scope_samples in chronological order
	var w_idx := synth_engine.get_scope_write_idx()
	var src := synth_engine.scope_samples
	var max_abs := 0.0
	for i in range(n_ring):
		var s := src[(w_idx + i) & (n_ring - 1)]
		_scope_linear[i] = s
		var a := absf(s)
		if a > max_abs:
			max_abs = a

	# 2. Rising Zero-Crossing Trigger Stabilization (smooth lock during pitch bends & vibrato)
	var trigger_idx := 0
	var search_limit := n_ring - PLAYFIELD_SCOPE_POINTS - 2
	if max_abs > 0.012:
		var thresh := max_abs * 0.08
		for i in range(1, search_limit):
			if _scope_linear[i - 1] <= 0.0 and _scope_linear[i] > thresh:
				trigger_idx = i
				break

	var target_gain := clampf(0.74 / maxf(max_abs, 0.20), 1.0, 2.2) if max_abs > 0.015 else 1.0
	_scope_smooth_gain = lerpf(_scope_smooth_gain, target_gain, 0.16)

	var mid_y := h * 0.5
	var amp_px := h * 0.30
	var inv_span := 1.0 / float(PLAYFIELD_SCOPE_POINTS - 1)
	var is_idle := max_abs < 0.008
	var energy_boost := clampf(max_abs * 1.35 + energy * 0.55, 0.0, 1.0)
	_scope_afterglow = maxf(_scope_afterglow, energy_boost)
	var glow_energy := maxf(energy_boost, _scope_afterglow * 0.85)

	# 3. Build current normalized waveform & screen polyline
	for i in range(PLAYFIELD_SCOPE_POINTS):
		var t := float(i) * inv_span
		var sample_v := 0.0
		if is_idle:
			var env_edge := sin(t * PI)
			sample_v = sin(_time * 2.4 + t * TAU * 3.0) * 0.036 * env_edge
		else:
			sample_v = clampf(_scope_linear[trigger_idx + i] * _scope_smooth_gain, -1.08, 1.08)
		_scope_cur_norm[i] = sample_v
		_scope_pts[i] = Vector2(t * w, mid_y - sample_v * amp_px)

	# 4. Draw multi-frame CRT phosphor persistence trails (oldest -> newest, resize-safe projection)
	if _scope_trail_filled > 0:
		var count := _scope_trail_filled
		var oldest_slot := posmod(_scope_trail_write - count, PLAYFIELD_TRAIL_FRAMES)
		for step in range(count):
			var slot := (oldest_slot + step) % PLAYFIELD_TRAIL_FRAMES
			var base_off := slot * PLAYFIELD_SCOPE_POINTS
			var age_norm := float(step + 1) / float(count)
			var decay := pow(age_norm, 1.90)
			var slot_e := maxf(_scope_trail_energy[slot], glow_energy * 0.35)
			var alpha_scale := (0.045 + slot_e * 0.25) * decay * opacity
			if alpha_scale < 0.006:
				continue

			for i in range(PLAYFIELD_SCOPE_POINTS):
				var t := float(i) * inv_span
				_scope_work_pts[i] = Vector2(t * w, mid_y - _scope_trail_ring[base_off + i] * amp_px)

			var trail_col := sec_col.lerp(ter_col, clampf(age_norm * 1.15, 0.0, 1.0))
			if age_norm > 0.62:
				trail_col = trail_col.lerp(primary_col, (age_norm - 0.62) / 0.38 * 0.55)

			# Soft phosphor bloom on the freshest 2 persistence ghosts
			if step >= count - 2:
				draw_polyline(_scope_work_pts, Color(trail_col.r, trail_col.g, trail_col.b, alpha_scale * 0.42), lerpf(7.5, 11.5, age_norm), true)
			draw_polyline(_scope_work_pts, Color(trail_col.r, trail_col.g, trail_col.b, alpha_scale), lerpf(1.6, 3.4, age_norm), true)

	# 5. Primary Multi-Pass CRT Neon Beam (soft afterglow + neon body + tinted hot core)
	var outer_col := primary_col.lerp(ter_col, 0.25)
	outer_col.a = (0.12 + glow_energy * 0.26) * opacity
	draw_polyline(_scope_pts, outer_col, 13.5, true)

	var mid_col := primary_col.lerp(ter_col, 0.32)
	mid_col.a = (0.44 + glow_energy * 0.40) * opacity
	draw_polyline(_scope_pts, mid_col, 4.4, true)

	var core_col := primary_col.lerp(Color(1.0, 1.0, 1.0), 0.78)
	core_col.a = (0.72 + glow_energy * 0.24) * opacity
	draw_polyline(_scope_pts, core_col, 1.8, true)

	# 6. Capture normalized waveform snapshot into phosphor ring buffer at ~60Hz
	if _scope_trail_filled == 0 or _scope_trail_accum >= PLAYFIELD_TRAIL_INTERVAL:
		if _scope_trail_accum >= PLAYFIELD_TRAIL_INTERVAL:
			_scope_trail_accum -= PLAYFIELD_TRAIL_INTERVAL
		var dst_off := _scope_trail_write * PLAYFIELD_SCOPE_POINTS
		for i in range(PLAYFIELD_SCOPE_POINTS):
			_scope_trail_ring[dst_off + i] = _scope_cur_norm[i]
		_scope_trail_energy[_scope_trail_write] = glow_energy
		_scope_trail_write = (_scope_trail_write + 1) % PLAYFIELD_TRAIL_FRAMES
		if _scope_trail_filled < PLAYFIELD_TRAIL_FRAMES:
			_scope_trail_filled += 1


func _draw_voice_orb(v: Dictionary, w: float, h: float) -> void:
	var pos := Vector2(_norm_x_to_px(float(v["norm_x"])), float(v["norm_y"]) * h)
	var col: Color = v["color"]
	var amp: float = float(v["amp"])
	var is_drone: bool = bool(v["drone"])

	draw_line(Vector2(pos.x, 0.0), Vector2(pos.x, h), Color(col.r, col.g, col.b, 0.22 * amp), 2.0)
	draw_line(Vector2(0.0, pos.y), Vector2(w, pos.y), Color(col.r, col.g, col.b, 0.14 * amp), 1.2)

	var pulse := 1.0 + sin(_time * 9.0 + pos.x * 0.02) * 0.12
	var base_r := (22.0 + amp * 26.0) * pulse

	draw_circle(pos, base_r * 1.55, Color(col.r, col.g, col.b, 0.11 * amp))
	draw_arc(pos, base_r * 1.25, 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.38 * amp), 2.5, true)
	draw_arc(pos, base_r * 0.78, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.85 * amp), 3.0, true)
	draw_circle(pos, 7.5 + amp * 4.0, Color(0.95, 0.99, 1.0, 0.92 * amp))

	if is_drone:
		var rot := _time * 1.8
		for seg in range(6):
			var a0 := rot + float(seg) * (TAU / 6.0)
			draw_arc(pos, base_r * 1.48, a0, a0 + 0.55, 10, Color(1.0, 0.85, 0.25, 0.85), 2.6, true)

	var tag := "%s · %d Hz" % [str(v["note"]), int(round(float(v["freq"])))]
	if is_drone:
		tag = "HOLD " + tag
	var tag_pos := Vector2(clampf(pos.x - 42.0, 12.0, w - 130.0), maxf(pos.y - base_r - 14.0, 22.0))
	draw_string(_font_label, tag_pos + Vector2(1.0, 1.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.0, 0.0, 0.0, 0.85))
	draw_string(_font_label, tag_pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(col.r, col.g, col.b, 0.98))
