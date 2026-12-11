class_name BeatEngine
extends Node

signal step_advanced(step_idx: int)
signal pattern_changed(pattern_idx: int)
signal playing_changed(is_playing: bool)
signal kick_triggered(velocity: float)
signal drum_triggered(drum_id: String, velocity: float)

const SAMPLE_RATE := 24000.0         # Exact 1/2 of 48kHz WebAudio -> zero fractional resampling artifacts
const BUFFER_LENGTH := 0.60          # 600ms ring buffer capacity (immune to WebAssembly jitter)
const INITIAL_LEAD_DESKTOP := 0.130  # 130ms desktop queue
const INITIAL_LEAD_WEB := 0.215      # 215ms Web/Chrome queue
const MAX_LEAD_SEC := 0.380
const SUB_BLOCK_SIZE := 256          # 10.6ms fixed sub-blocks -> zero zipper noise
const MAX_FILL_PER_FRAME := 1536     # Cap per-frame synthesis to prevent lag-frame spirals
const SCOPE_SIZE := 256
const MAX_DELAY_SAMPLES := 24000     # 1.0s stereo dub delay buffer at 24kHz
const LIM_LOOKAHEAD := 96            # 4.0ms true lookahead at 24kHz
const STEP_COUNT := 16
const SIN_LUT_SIZE := 4096
const SIN_LUT_MASK := 4095

@export var playing: bool = false
@export var bpm: float = 118.0
@export var swing: float = 0.04
@export var humanize: float = 0.0          # 0.0 .. 1.0 organic groove velocity/timing feel
@export var pattern_index: int = 0
@export var kit_index: int = 0             # 0=AUTO, 1=808 SUB, 2=909 PUNCH, 3=CYBER, 4=LO-FI, 5=INDUST
@export var kit_pitch: float = 0.0         # -6.0 .. +6.0 semitones global drum pitch tuning
@export var kit_decay: float = 1.0         # 0.5 .. 1.8 global drum decay multiplier
@export var master_volume: float = 0.80

# Master Spatial 3D Panner & Stereo Width (synced with Master FX Rack)
@export var spatial_x: float = 0.0
@export var spatial_z: float = 0.0
@export var stereo_width: float = 1.0

# Master Output Rack: Input Gain -> Warm Tube Saturation Drive -> Brickwall Limiter (synced with FX Rack)
@export var master_input_gain_db: float = 0.0
@export var master_tube_drive: float = 0.18
@export var master_limiter_enabled: bool = true
@export var master_ceiling_db: float = -0.3

# Live Beat XY Pad sculpting parameters (0..1)
var xy_x: float = 0.68
var xy_y: float = 0.52
var xy_touch_active: bool = false
var gyro_filter_offset: float = 0.0

# Live stutter / beat-repeat roll mode: 0 = off, 1 = 1/8 roll, 2 = 1/16 roll
var roll_mode: int = 0
# Momentary live turnaround fill (synced to 16th clock)
var fill_active: bool = false
# Per-lane mute switches (kick, snare, hat, perc)
var muted_lanes: Dictionary = {
	"kick": false,
	"snare": false,
	"hat": false,
	"perc": false,
}

# Shared master transport state (read by both SYNTH and BEAT PAD tabs)
var current_step: int = 0
var step_phase: float = 0.0
var beat_phase: float = 0.0
var bar_phase: float = 0.0
var total_steps_elapsed: int = 0

# Real-time visual telemetry for both views
var scope_samples := PackedFloat32Array()
var rms_level: float = 0.0
var kick_env: float = 0.0
var snare_env: float = 0.0
var hat_env: float = 0.0
var perc_env: float = 0.0
var last_step_hits: Dictionary = {
	"kick": false,
	"snare": false,
	"clap": false,
	"hat": false,
	"rim": false,
	"perc": false,
}

# Audio generator
var stem_exporter: StemExporter
var stem_capture_active: bool = false
var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _buffer_capacity: int = int(SAMPLE_RATE * BUFFER_LENGTH)
var _target_lead_sec: float = INITIAL_LEAD_DESKTOP
var _last_skips: int = 0
var _scope_write_idx: int = 0
var _push_buf := PackedVector2Array()
var _tail_samples: int = 0

# Sample-accurate sequencer clock
var _step_sample_accum: float = 0.0
var _roll_sample_accum: float = 0.0
var _was_playing: bool = false

# Cached pattern arrays for fast zero-allocation audio loop
var _kick_steps: PackedFloat32Array = PackedFloat32Array()
var _snare_steps: PackedFloat32Array = PackedFloat32Array()
var _clap_steps: PackedFloat32Array = PackedFloat32Array()
var _hat_c_steps: PackedFloat32Array = PackedFloat32Array()
var _hat_o_steps: PackedFloat32Array = PackedFloat32Array()
var _rim_steps: PackedFloat32Array = PackedFloat32Array()
var _perc_steps: PackedFloat32Array = PackedFloat32Array()
var _extra_hat_steps: PackedFloat32Array = PackedFloat32Array()
var _kick_pitch: float = 54.0
var _kick_decay: float = 0.30
var _snare_tone: float = 185.0
var _pattern_accent: Color = Color(0.10, 0.92, 1.0)

# Procedural drum voice states (click-free retriggering — never snaps atk to 0 mid-hit!)
var _kick_amp: float = 0.0
var _kick_atk: float = 1.0
var _kick_phase: float = 0.0
var _kick_pitch_env: float = 0.0
var _kick_click_env: float = 0.0

var _snare_amp: float = 0.0
var _snare_body_amp: float = 0.0
var _snare_atk: float = 1.0
var _snare_phase: float = 0.0
var _snare_lp: float = 0.0
var _snare_hp: float = 0.0

var _clap_amp: float = 0.0
var _clap_timer: float = 0.0
var _clap_bp: float = 0.0
var _clap_lp: float = 0.0

var _hat_amp: float = 0.0
var _hat_atk: float = 1.0
var _hat_decay_c: float = 0.9985
var _hat_hp_prev: float = 0.0
var _hat_hp_out: float = 0.0
var _hat_hp2_prev: float = 0.0
var _hat_hp2_out: float = 0.0
var _hat_metal_p1: float = 0.0
var _hat_metal_p2: float = 0.0
var _hat_metal_p3: float = 0.0

var _rim_amp: float = 0.0
var _rim_atk: float = 1.0
var _rim_phase1: float = 0.0
var _rim_phase2: float = 0.0
var _rim_click: float = 0.0

var _perc_amp: float = 0.0
var _perc_atk: float = 1.0
var _perc_phase: float = 0.0
var _perc_mod_phase: float = 0.0
var _perc_pitch_env: float = 0.0

# Fast deterministic LCG noise state
var _noise_seed: int = 0x13579BDF

# Cytomic TPT SVF stereo master filter + per-sample interpolated coefficients
var _svf_ic1_l: float = 0.0
var _svf_ic2_l: float = 0.0
var _svf_ic1_r: float = 0.0
var _svf_ic2_r: float = 0.0
var _svf_a1: float = 0.5
var _svf_a2: float = 0.25
var _svf_a3: float = 0.125
var _svf_da1: float = 0.0
var _svf_da2: float = 0.0
var _svf_da3: float = 0.0
var _svf_inited: bool = false
var _smooth_xy_x: float = 0.68
var _smooth_xy_y: float = 0.52
var _smooth_gyro_off: float = 0.0
var _smooth_master_vol: float = 0.80

# Stereo tempo-synced dub delay (smoothly interpolated + warm tanh feedback)
var _delay_l := PackedFloat32Array()
var _delay_r := PackedFloat32Array()
var _delay_write_idx: int = 0
var _smooth_delay_samples: float = 9152.0
var _delay_lp_l: float = 0.0
var _delay_lp_r: float = 0.0
var _delay_hp_l: float = 0.0
var _delay_hp_r: float = 0.0

# Master Spatial 3D Panner & Stereo Width smoothed state
var _sm_spatial_x: float = 0.0
var _sm_spatial_z: float = 0.0
var _sm_stereo_width: float = 1.0
var _sp_lp_l: float = 0.0
var _sp_lp_r: float = 0.0
var _sp_shadow_l: float = 0.0
var _sp_shadow_r: float = 0.0
var _sp_allpass_s: float = 0.0

# Master DC blocker, Tube Saturation stage & 4ms lookahead brickwall limiter
var _dc_x_l: float = 0.0
var _dc_y_l: float = 0.0
var _dc_x_r: float = 0.0
var _dc_y_r: float = 0.0
var _sm_in_gain: float = 1.0
var _sm_tube_drive: float = 0.18
var _sm_lim_wet: float = 1.0
var _sm_lim_ceil: float = 0.96605
var _tube_lp_l: float = 0.0
var _tube_lp_r: float = 0.0
var _tube_dc_xl: float = 0.0
var _tube_dc_yl: float = 0.0
var _tube_dc_xr: float = 0.0
var _tube_dc_yr: float = 0.0
var _lim_env: float = 1.0
var _lim_la_l := PackedFloat32Array()
var _lim_la_r := PackedFloat32Array()
var _lim_la_idx: int = 0
var limiter_gr: float = 0.0
var limiter_gr_db: float = 0.0
var output_peak_lin: float = 0.0
var output_peak_db: float = -60.0
var output_clipping: bool = false

# Tap tempo history & LUT / optimization state
var _tap_times: Array[float] = []
var _sin_lut := PackedFloat32Array()
var _dub_tail_samples: int = 0
var _retrig_declick_l: float = 0.0
var _retrig_declick_r: float = 0.0
var _last_kick_s: float = 0.0
var _last_snare_s: float = 0.0
var _last_hat_s: float = 0.0
var _last_rim_s: float = 0.0
var _last_perc_s: float = 0.0
var _prev_dry_blend: float = 0.27
var _prev_drive: float = 1.18
var _prev_drive_inv: float = 1.21


func _ready() -> void:
	process_priority = -19
	_target_lead_sec = INITIAL_LEAD_WEB if OS.has_feature("web") else INITIAL_LEAD_DESKTOP
	_sin_lut.resize(SIN_LUT_SIZE)
	var lut_step := TAU / float(SIN_LUT_SIZE)
	for i in range(SIN_LUT_SIZE):
		_sin_lut[i] = sin(float(i) * lut_step)
	scope_samples.resize(SCOPE_SIZE)
	scope_samples.fill(0.0)
	_delay_l.resize(MAX_DELAY_SAMPLES)
	_delay_l.fill(0.0)
	_delay_r.resize(MAX_DELAY_SAMPLES)
	_delay_r.fill(0.0)
	_lim_la_l.resize(LIM_LOOKAHEAD)
	_lim_la_l.fill(0.0)
	_lim_la_r.resize(LIM_LOOKAHEAD)
	_lim_la_r.fill(0.0)

	apply_pattern(0, true)
	_smooth_delay_samples = clampf((60.0 / maxf(bpm, 60.0)) * 0.75 * SAMPLE_RATE, 1200.0, float(MAX_DELAY_SAMPLES - 8))
	_smooth_master_vol = master_volume

	_player = AudioStreamPlayer.new()
	_player.name = "BeatStreamPlayer"
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SAMPLE_RATE
	gen.buffer_length = BUFFER_LENGTH
	_player.stream = gen
	# Generators can only stream. On web, Godot 4.3+ defaults players to
	# "sample" playback (audio/general/default_playback_type.web), which cannot
	# play a generator and would log a warning before falling back.
	_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	_player.volume_db = -1.5
	add_child(_player)

	call_deferred("_deferred_start_audio")


func _bind_beat_bus() -> void:
	if _player != null and AudioServer.get_bus_index(&"Beat") != -1:
		_player.bus = &"Beat"


func _deferred_start_audio() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_bind_beat_bus()
	ensure_audio_started()


func ensure_audio_started() -> void:
	if _player == null:
		return
	_bind_beat_bus()
	if not _player.playing:
		_player.play()
		_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
		if _playback != null:
			var avail := _playback.get_frames_available()
			if avail > 0:
				_buffer_capacity = avail
			_last_skips = _playback.get_skips()
			var prefill := mini(avail, int(SAMPLE_RATE * _target_lead_sec))
			if prefill > 0:
				_fill_audio_chunked(prefill)
	elif _playback == null:
		_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback


## Read-only audio health for diagnostics/telemetry: generator underruns
## (skips) since start and the adaptive buffer lead the engine settled on.
func get_audio_health() -> Dictionary:
	return {
		"playing": _player != null and _player.playing,
		"skips": _playback.get_skips() if _playback != null else 0,
		"lead_ms": int(round(_target_lead_sec * 1000.0)),
	}


func apply_pattern(idx: int, apply_default_tempo: bool = true) -> void:
	pattern_index = clampi(idx, 0, BeatPresets.PATTERNS.size() - 1)
	var p: Dictionary = BeatPresets.get_pattern(pattern_index)
	if apply_default_tempo:
		bpm = clampf(float(p.get("bpm", 118.0)), 60.0, 180.0)
		swing = clampf(float(p.get("swing", 0.04)), 0.0, 0.35)
	_apply_effective_kit_timbre()
	_pattern_accent = p.get("accent", Color(0.10, 0.92, 1.0))

	var steps: Dictionary = p["steps"]
	_kick_steps = _to_packed_16(steps.get("kick", []))
	_snare_steps = _to_packed_16(steps.get("snare", []))
	_clap_steps = _to_packed_16(steps.get("clap", []))
	_hat_c_steps = _to_packed_16(steps.get("hat_c", []))
	_hat_o_steps = _to_packed_16(steps.get("hat_o", []))
	_rim_steps = _to_packed_16(steps.get("rim", []))
	_perc_steps = _to_packed_16(steps.get("perc", []))
	_extra_hat_steps = _to_packed_16(p.get("extra_hat", []))
	pattern_changed.emit(pattern_index)


func apply_kit(idx: int) -> void:
	kit_index = clampi(idx, 0, BeatPresets.DRUM_KITS.size() - 1)
	var k: Dictionary = BeatPresets.get_kit(kit_index)
	kit_pitch = clampf(float(k.get("pitch_semi", 0.0)), -6.0, 6.0)
	kit_decay = clampf(float(k.get("decay_mult", 1.0)), 0.5, 1.8)
	_apply_effective_kit_timbre()


func _apply_effective_kit_timbre() -> void:
	var p: Dictionary = BeatPresets.get_pattern(pattern_index)
	var k: Dictionary = BeatPresets.get_kit(kit_index)
	var kp_ov := float(k.get("kick_pitch_override", 0.0))
	var kd_ov := float(k.get("kick_decay_override", 0.0))
	var st_ov := float(k.get("snare_tone_override", 0.0))
	_kick_pitch = kp_ov if kp_ov > 1.0 else float(p.get("kick_pitch", 54.0))
	_kick_decay = kd_ov if kd_ov > 0.01 else float(p.get("kick_decay", 0.30))
	_snare_tone = st_ov if st_ov > 1.0 else float(p.get("snare_tone", 185.0))


func get_pattern_name() -> String:
	return str(BeatPresets.get_pattern(pattern_index).get("name", "WAVE"))


func get_pattern_accent() -> Color:
	return _pattern_accent


func toggle_lane_mute(lane: String) -> bool:
	var next_m := not bool(muted_lanes.get(lane, false))
	muted_lanes[lane] = next_m
	return next_m


func is_lane_muted(lane: String) -> bool:
	return bool(muted_lanes.get(lane, false))


func get_lane_step_value(lane: String, step_idx: int) -> float:
	var s := posmod(step_idx, STEP_COUNT)
	match lane:
		"kick":
			return _kick_steps[s]
		"snare":
			return maxf(_snare_steps[s], _clap_steps[s])
		"hat":
			return maxf(_hat_c_steps[s], _hat_o_steps[s])
		"perc":
			return maxf(_perc_steps[s], _rim_steps[s])
	return 0.0


func set_lane_step_value(lane: String, step_idx: int, val: float) -> void:
	var s := posmod(step_idx, STEP_COUNT)
	var v := clampf(val, 0.0, 1.0)
	match lane:
		"kick":
			_kick_steps[s] = v
		"snare":
			_snare_steps[s] = v
			_clap_steps[s] = v * 0.72 if v > 0.85 else 0.0
		"hat":
			_hat_c_steps[s] = v
			_hat_o_steps[s] = v if v > 0.90 else 0.0
		"perc":
			_perc_steps[s] = v if v > 0.85 else 0.0
			_rim_steps[s] = v


func cycle_step_velocity(lane: String, step_idx: int) -> float:
	var cur := get_lane_step_value(lane, step_idx)
	var next_v := 0.0
	if cur < 0.08:
		next_v = 0.40   # Ghost note
	elif cur < 0.55:
		next_v = 0.74   # Normal hit
	elif cur < 0.88:
		next_v = 1.00   # Accented hit
	else:
		next_v = 0.0    # Off
	set_lane_step_value(lane, step_idx, next_v)
	return next_v


func get_step_preview(step_idx: int) -> Dictionary:
	var s := posmod(step_idx, STEP_COUNT)
	return {
		"kick": _kick_steps[s] > 0.05,
		"snare": _snare_steps[s] > 0.05 or _clap_steps[s] > 0.05,
		"hat": _hat_c_steps[s] > 0.05 or _hat_o_steps[s] > 0.05,
		"perc": _perc_steps[s] > 0.05 or _rim_steps[s] > 0.05,
	}


func set_playing(enabled: bool) -> void:
	if enabled:
		ensure_audio_started()
		if not playing:
			current_step = 0
			_step_sample_accum = 0.0
			_roll_sample_accum = 0.0
			step_phase = 0.0
			beat_phase = 0.0
			bar_phase = 0.0
			_trigger_step(0)
	playing = enabled
	_was_playing = enabled
	playing_changed.emit(playing)


func set_bpm(new_bpm: float) -> void:
	bpm = clampf(new_bpm, 60.0, 180.0)


func register_tap_tempo() -> float:
	var now := float(Time.get_ticks_msec()) * 0.001
	if not _tap_times.is_empty() and (now - _tap_times[_tap_times.size() - 1]) > 2.2:
		_tap_times.clear()
	_tap_times.append(now)
	if _tap_times.size() > 5:
		_tap_times.pop_front()
	if _tap_times.size() >= 2:
		var total_dt := _tap_times[_tap_times.size() - 1] - _tap_times[0]
		var avg_beat := total_dt / float(_tap_times.size() - 1)
		if avg_beat > 0.15:
			set_bpm(round(60.0 / avg_beat))
	return bpm


func set_xy(norm_x: float, norm_y: float, is_active: bool) -> void:
	xy_x = clampf(norm_x, 0.0, 1.0)
	xy_y = clampf(norm_y, 0.0, 1.0)
	xy_touch_active = is_active


func trigger_drum(drum_id: String, velocity: float = 1.0, from_sequencer: bool = false) -> void:
	ensure_audio_started()
	var vel := clampf(velocity, 0.1, 1.12)
	if humanize > 0.005:
		_noise_seed = (_noise_seed * 1664525 + 1013904223) & 0x7FFFFFFF
		var h_rnd := (float(_noise_seed & 0xFFFF) * 0.0000305185) - 1.0
		vel = clampf(vel * (1.0 + h_rnd * humanize * 0.22), 0.12, 1.15)
	_tail_samples = int(SAMPLE_RATE * 2.2)
	var dec_m := clampf(kit_decay, 0.5, 1.8)
	match drum_id:
		"kick":
			if _kick_amp >= 0.01:
				_retrig_declick_l = clampf(_retrig_declick_l + _last_kick_s, -0.75, 0.75)
				_retrig_declick_r = clampf(_retrig_declick_r + _last_kick_s, -0.75, 0.75)
			_kick_phase = 0.0
			_kick_atk = 0.0
			_kick_amp = maxf(_kick_amp * 0.30, vel)
			_kick_pitch_env = 1.0
			_kick_click_env = 1.0
			kick_env = maxf(kick_env, vel)
			kick_triggered.emit(vel)
		"snare":
			if _snare_body_amp >= 0.01 or _snare_amp >= 0.01:
				_retrig_declick_l = clampf(_retrig_declick_l + _last_snare_s * 0.96, -0.75, 0.75)
				_retrig_declick_r = clampf(_retrig_declick_r + _last_snare_s * 1.04, -0.75, 0.75)
			_snare_phase = 0.0
			_snare_atk = 0.0
			_snare_amp = maxf(_snare_amp * 0.30, vel)
			_snare_body_amp = maxf(_snare_body_amp * 0.30, vel)
			snare_env = maxf(snare_env, vel)
		"clap":
			_clap_amp = maxf(_clap_amp * 0.4, vel)
			_clap_timer = 0.0
			snare_env = maxf(snare_env, vel * 0.85)
		"hat_c", "hat":
			if _hat_amp >= 0.01:
				_retrig_declick_l = clampf(_retrig_declick_l + _last_hat_s * 0.88, -0.75, 0.75)
				_retrig_declick_r = clampf(_retrig_declick_r + _last_hat_s * 1.12, -0.75, 0.75)
			_hat_atk = 0.0
			_hat_amp = maxf(_hat_amp * 0.30, vel * 0.85)
			_hat_decay_c = exp(-(34.0 / dec_m) / SAMPLE_RATE)
			hat_env = maxf(hat_env, vel * 0.85)
		"hat_o":
			if _hat_amp >= 0.01:
				_retrig_declick_l = clampf(_retrig_declick_l + _last_hat_s * 0.88, -0.75, 0.75)
				_retrig_declick_r = clampf(_retrig_declick_r + _last_hat_s * 1.12, -0.75, 0.75)
			_hat_atk = 0.0
			_hat_amp = maxf(_hat_amp * 0.38, vel * 0.90)
			_hat_decay_c = exp(-(6.8 / dec_m) / SAMPLE_RATE)
			hat_env = maxf(hat_env, vel)
		"rim":
			if _rim_amp >= 0.01:
				_retrig_declick_l = clampf(_retrig_declick_l + _last_rim_s * 0.90, -0.75, 0.75)
				_retrig_declick_r = clampf(_retrig_declick_r + _last_rim_s * 1.10, -0.75, 0.75)
			_rim_phase1 = 0.0
			_rim_phase2 = 0.0
			_rim_atk = 0.0
			_rim_amp = maxf(_rim_amp * 0.30, vel * 0.90)
			_rim_click = 1.0
			perc_env = maxf(perc_env, vel * 0.92)
		"perc":
			if _perc_amp >= 0.01:
				_retrig_declick_l = clampf(_retrig_declick_l + _last_perc_s * 1.14, -0.75, 0.75)
				_retrig_declick_r = clampf(_retrig_declick_r + _last_perc_s * 0.86, -0.75, 0.75)
			_perc_phase = 0.0
			_perc_mod_phase = 0.0
			_perc_atk = 0.0
			_perc_amp = maxf(_perc_amp * 0.32, vel * 0.86)
			_perc_pitch_env = 1.0
			perc_env = maxf(perc_env, vel)
	if not from_sequencer:
		drum_triggered.emit(drum_id, vel)


func _to_packed_16(arr: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(STEP_COUNT)
	for i in range(STEP_COUNT):
		out[i] = float(arr[i]) if i < arr.size() else 0.0
	return out


func _get_step_duration_samples(step_idx: int) -> float:
	var base_step_sec := 60.0 / (maxf(bpm, 60.0) * 4.0)
	var swing_scale := (1.0 + swing) if (step_idx % 2 == 0) else (1.0 - swing)
	if humanize > 0.005:
		_noise_seed = (_noise_seed * 1664525 + 1013904223) & 0x7FFFFFFF
		var h_jit := ((float(_noise_seed & 0xFFFF) * 0.0000305185) - 1.0) * humanize * 0.045
		swing_scale += h_jit
	return maxf(base_step_sec * swing_scale * SAMPLE_RATE, 320.0)


func _trigger_step(step_idx: int) -> void:
	var s := posmod(step_idx, STEP_COUNT)
	var energy := _smooth_xy_y

	var hit_kick := false
	var hit_snare := false
	var hit_clap := false
	var hit_hat := false
	var hit_rim := false
	var hit_perc := false

	var m_kick := bool(muted_lanes.get("kick", false))
	var m_snare := bool(muted_lanes.get("snare", false))
	var m_hat := bool(muted_lanes.get("hat", false))
	var m_perc := bool(muted_lanes.get("perc", false))

	# Live turnaround fill injection when FILL is held!
	if fill_active:
		var ramp := 0.55 + 0.50 * (float(s % 8) / 7.0)
		if not m_snare and (s % 2 == 0 or s >= 12):
			trigger_drum("snare", ramp)
			hit_snare = true
		if not m_perc and (s % 2 == 1 or s >= 13):
			trigger_drum("rim" if (s % 4 == 1) else "perc", ramp * 0.92)
			hit_rim = (s % 4 == 1)
			hit_perc = not hit_rim
		if not m_hat:
			trigger_drum("hat_o" if s == 15 else "hat_c", 0.72 + 0.25 * ramp)
			hit_hat = true
		if not m_kick and (s == 0 or s == 8 or s == 14):
			trigger_drum("kick", 0.95)
			hit_kick = true
	else:
		if not m_kick:
			var kv := _kick_steps[s]
			if kv > 0.05 and (kv >= 0.7 or energy >= 0.22):
				trigger_drum("kick", kv)
				hit_kick = true

		if not m_snare:
			var sv := _snare_steps[s]
			if sv > 0.05 and (sv >= 0.65 and energy >= 0.14 or energy >= 0.32):
				trigger_drum("snare", sv * clampf(0.55 + energy * 0.55, 0.4, 1.05))
				hit_snare = true

			var cv := _clap_steps[s]
			if cv > 0.05 and energy >= 0.20:
				trigger_drum("clap", cv * clampf(0.5 + energy * 0.6, 0.35, 1.05))
				hit_clap = true

		if not m_hat:
			var hov := _hat_o_steps[s]
			var hcv := _hat_c_steps[s]
			var ehv := _extra_hat_steps[s]
			if hov > 0.05 and energy >= 0.30:
				trigger_drum("hat_o", hov * clampf(0.45 + energy * 0.65, 0.35, 1.05))
				hit_hat = true
			elif hcv > 0.05 and energy >= 0.18:
				trigger_drum("hat_c", hcv * clampf(0.45 + energy * 0.65, 0.35, 1.05))
				hit_hat = true
			elif ehv > 0.05 and energy >= 0.58:
				var extra_gain := (energy - 0.58) / 0.42
				trigger_drum("hat_c", ehv * (0.35 + extra_gain * 0.65))
				hit_hat = true

		if not m_perc:
			var rv := _rim_steps[s]
			if rv > 0.05 and (rv >= 0.70 or energy >= 0.26):
				trigger_drum("rim", rv * clampf(0.52 + energy * 0.55, 0.4, 1.05))
				hit_rim = true

			var pv := _perc_steps[s]
			if pv > 0.05 and (pv >= 0.85 or energy >= 0.36):
				trigger_drum("perc", pv * clampf(0.5 + energy * 0.6, 0.4, 1.05))
				hit_perc = true

	last_step_hits["kick"] = hit_kick
	last_step_hits["snare"] = hit_snare
	last_step_hits["clap"] = hit_clap
	last_step_hits["hat"] = hit_hat
	last_step_hits["rim"] = hit_rim
	last_step_hits["perc"] = hit_perc
	step_advanced.emit(s)


func _trigger_roll_hit() -> void:
	if _smooth_xy_y > 0.68:
		trigger_drum("hat_c", 0.92)
		trigger_drum("rim", 0.78)
	elif _smooth_xy_y > 0.34:
		trigger_drum("snare", 0.78)
		trigger_drum("hat_c", 0.68)
	else:
		trigger_drum("kick", 0.94)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	kick_env = maxf(0.0, kick_env - dt * 4.8)
	snare_env = maxf(0.0, snare_env - dt * 5.6)
	hat_env = maxf(0.0, hat_env - dt * 7.5)
	perc_env = maxf(0.0, perc_env - dt * 5.2)

	if _playback == null:
		if _player != null and _player.playing:
			_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
		if _playback == null:
			return

	var skips := _playback.get_skips()
	if skips > _last_skips:
		_last_skips = skips
		_target_lead_sec = minf(_target_lead_sec + 0.020, MAX_LEAD_SEC)

	var frames_available := _playback.get_frames_available()
	if frames_available <= 0:
		return
	if frames_available > _buffer_capacity:
		_buffer_capacity = frames_available

	var target_lead_frames := int(SAMPLE_RATE * _target_lead_sec)
	var queued_frames := maxi(_buffer_capacity - frames_available, 0)
	var needed := target_lead_frames - queued_frames
	if needed <= 0:
		return

	var to_fill := mini(frames_available, mini(needed, MAX_FILL_PER_FRAME))
	_fill_audio_chunked(to_fill)


func _fill_audio_chunked(total_frames: int) -> void:
	var remaining := total_frames
	while remaining > 0:
		var chunk := mini(remaining, SUB_BLOCK_SIZE)
		_fill_audio_buffer(chunk)
		remaining -= chunk


func _fill_audio_buffer(num_frames: int) -> void:
	if _push_buf.size() != num_frames:
		_push_buf.resize(num_frames)

	# Ultra-fast idle bypass when BeatEngine is stopped and all drums + dub tail are silent!
	var any_drum := (_kick_amp > 0.0004 or _snare_amp > 0.0004 or _snare_body_amp > 0.0004 or _clap_amp > 0.0004 or _hat_amp > 0.0004 or _rim_amp > 0.0004 or _perc_amp > 0.0004)
	if not playing and roll_mode == 0 and not any_drum and _tail_samples <= 0:
		if rms_level > 0.0001:
			_delay_l.fill(0.0)
			_delay_r.fill(0.0)
			_delay_lp_l = 0.0
			_delay_lp_r = 0.0
			_delay_hp_l = 0.0
			_delay_hp_r = 0.0
			_dc_x_l = 0.0
			_dc_y_l = 0.0
			_dc_x_r = 0.0
			_dc_y_r = 0.0
			_sp_lp_l = 0.0
			_sp_lp_r = 0.0
			_sp_shadow_l = 0.0
			_sp_shadow_r = 0.0
			_sp_allpass_s = 0.0
			_svf_ic1_l = 0.0
			_svf_ic2_l = 0.0
			_svf_ic1_r = 0.0
			_svf_ic2_r = 0.0
			_tube_lp_l = 0.0
			_tube_lp_r = 0.0
			_tube_dc_xl = 0.0
			_tube_dc_yl = 0.0
			_tube_dc_xr = 0.0
			_tube_dc_yr = 0.0
			_lim_env = 1.0
			_lim_la_l.fill(0.0)
			_lim_la_r.fill(0.0)
			_lim_la_idx = 0
			limiter_gr = 0.0
			limiter_gr_db = 0.0
			output_peak_lin = 0.0
			output_peak_db = -60.0
			output_clipping = false
		_push_buf.fill(Vector2.ZERO)
		_playback.push_buffer(_push_buf)
		if stem_capture_active and stem_exporter != null:
			stem_exporter.push_drum_silence(num_frames)
		rms_level = lerpf(rms_level, 0.0, 0.25)
		output_peak_lin = lerpf(output_peak_lin, 0.0, 0.30)
		output_peak_db = -60.0 if output_peak_lin < 0.0005 else (20.0 * log(output_peak_lin) / log(10.0))
		output_clipping = false
		step_phase = 0.0
		beat_phase = 0.0
		return

	if playing or roll_mode > 0 or any_drum:
		_tail_samples = int(SAMPLE_RATE * 2.0)
	else:
		_tail_samples = maxi(_tail_samples - num_frames, 0)

	var inv_sr := 1.0 / SAMPLE_RATE
	var block_dt := float(num_frames) * inv_sr
	var inv_n := 1.0 / float(maxi(num_frames, 1))
	var smooth_coeff := 1.0 - exp(-block_dt * 36.0)
	var delay_smooth_coeff := 1.0 - exp(-block_dt * 12.0)
	var lim_atk_coeff := 1.0 - exp(-inv_sr / 0.0018)
	var lim_rel_coeff := 1.0 - exp(-inv_sr / 0.085)

	# Block-rate parameter smoothing + per-sample SVF, spatial, vol, dub, delay & master output interpolation
	var prev_delay_s := _smooth_delay_samples
	var prev_sp_x := _sm_spatial_x
	var prev_sp_z := _sm_spatial_z
	var prev_sp_w := _sm_stereo_width
	var prev_in_gain := _sm_in_gain
	var prev_tube_drive := _sm_tube_drive
	var prev_lim_wet := _sm_lim_wet
	var prev_lim_ceil := _sm_lim_ceil
	var prev_vol_gain := _smooth_master_vol * 0.78
	var prev_dub_send := clampf((_smooth_xy_y - 0.42) * 0.64, 0.0, 0.38)
	var target_delay_samples := clampf((60.0 / maxf(bpm, 60.0)) * 0.75 * SAMPLE_RATE, 1200.0, float(MAX_DELAY_SAMPLES - 8))
	_smooth_xy_x += (xy_x - _smooth_xy_x) * smooth_coeff
	_smooth_xy_y += (xy_y - _smooth_xy_y) * smooth_coeff
	_smooth_gyro_off += (gyro_filter_offset - _smooth_gyro_off) * smooth_coeff
	_smooth_master_vol += (master_volume - _smooth_master_vol) * smooth_coeff
	_smooth_delay_samples += (target_delay_samples - _smooth_delay_samples) * delay_smooth_coeff
	_sm_spatial_x += (clampf(spatial_x, -1.0, 1.0) - _sm_spatial_x) * smooth_coeff
	_sm_spatial_z += (clampf(spatial_z, -1.0, 1.0) - _sm_spatial_z) * smooth_coeff
	_sm_stereo_width += (clampf(stereo_width, 0.0, 2.0) - _sm_stereo_width) * smooth_coeff
	var target_in_gain := db_to_linear(clampf(master_input_gain_db, -12.0, 12.0))
	var target_tube_drive := clampf(master_tube_drive, 0.0, 1.0)
	var target_lim_wet := 1.0 if master_limiter_enabled else 0.0
	var target_lim_ceil := db_to_linear(clampf(master_ceiling_db, -6.0, -0.1))
	_sm_in_gain += (target_in_gain - _sm_in_gain) * smooth_coeff
	_sm_tube_drive += (target_tube_drive - _sm_tube_drive) * smooth_coeff
	_sm_lim_wet += (target_lim_wet - _sm_lim_wet) * smooth_coeff
	_sm_lim_ceil += (target_lim_ceil - _sm_lim_ceil) * smooth_coeff

	var eff_x := clampf(_smooth_xy_x + _smooth_gyro_off * 0.25, 0.03, 1.0)
	var fc := clampf(110.0 * pow(2.0, eff_x * 6.45), 110.0, SAMPLE_RATE * 0.40)
	var g := tan(PI * fc * inv_sr)
	var svf_k := clampf(1.55 - _smooth_xy_y * 0.68, 0.75, 1.55)
	var t_a1 := 1.0 / (1.0 + g * (g + svf_k))
	var t_a2 := g * t_a1
	var t_a3 := g * t_a2

	var a1 := _svf_a1
	var a2 := _svf_a2
	var a3 := _svf_a3
	var da1 := 0.0
	var da2 := 0.0
	var da3 := 0.0
	if not _svf_inited:
		a1 = t_a1
		a2 = t_a2
		a3 = t_a3
		_svf_inited = true
	else:
		da1 = (t_a1 - a1) * inv_n
		da2 = (t_a2 - a2) * inv_n
		da3 = (t_a3 - a3) * inv_n

	var dry_blend_end := clampf((eff_x - 0.58) * 2.38, 0.0, 1.0) * 0.65
	var crunch := clampf((eff_x - 0.65) / 0.35, 0.0, 1.0)
	var drive_end := 1.0 + crunch * 2.1
	var drive_inv_end := 1.0 / tanh(drive_end)
	var dry_blend_cur := _prev_dry_blend
	var dry_blend_step := (dry_blend_end - _prev_dry_blend) * inv_n
	var drive_cur := _prev_drive
	var drive_step := (drive_end - _prev_drive) * inv_n
	var drive_inv_cur := _prev_drive_inv
	var drive_inv_step := (drive_inv_end - _prev_drive_inv) * inv_n
	_prev_dry_blend = dry_blend_end
	_prev_drive = drive_end
	_prev_drive_inv = drive_inv_end
	var dub_send_end := clampf((_smooth_xy_y - 0.42) * 0.64, 0.0, 0.38)
	var dub_send_cur := prev_dub_send
	var dub_send_step := (dub_send_end - prev_dub_send) * inv_n
	var vol_gain_end := _smooth_master_vol * 0.78
	var vol_gain_cur := prev_vol_gain
	var vol_gain_step := (vol_gain_end - prev_vol_gain) * inv_n

	# Fast click-free attack ramps (1.0 - 1.8ms)
	var kick_atk_step := inv_sr / 0.0018
	var snare_atk_step := inv_sr / 0.0012
	var hat_atk_step := inv_sr / 0.0010
	var rim_atk_step := inv_sr / 0.0009
	var perc_atk_step := inv_sr / 0.0015

	# Drum decay coefficients (scaled by kit_decay for snappy vs long-tail shaping)
	var dec_m := clampf(kit_decay, 0.5, 1.8)
	var pitch_m := pow(2.0, clampf(kit_pitch, -6.0, 6.0) / 12.0)
	var kick_decay_c := exp(-inv_sr / maxf(_kick_decay * dec_m, 0.10))
	var kick_pitch_c := exp(-inv_sr / 0.024)
	var kick_click_c := exp(-inv_sr / 0.0035)
	var snare_noise_c := exp(-inv_sr / (0.115 * dec_m))
	var snare_body_c := exp(-inv_sr / (0.065 * dec_m))
	var clap_decay_c := exp(-inv_sr / (0.140 * dec_m))
	var rim_decay_c := exp(-inv_sr / (0.036 * dec_m))
	var rim_click_c := exp(-inv_sr / 0.0045)
	var perc_decay_c := exp(-inv_sr / (0.095 * dec_m))
	var perc_pitch_c := exp(-inv_sr / 0.030)

	var step_dur := _get_step_duration_samples(current_step)
	var roll_div := 2.0 if roll_mode == 1 else (4.0 if roll_mode == 2 else (8.0 if roll_mode == 3 else 0.0))
	var roll_dur := (60.0 / maxf(bpm, 60.0)) * SAMPLE_RATE / maxf(roll_div, 1.0)

	# Hoist hot master/filter/delay/spatial state into local stack registers
	var ic1_l := _svf_ic1_l
	var ic2_l := _svf_ic2_l
	var ic1_r := _svf_ic1_r
	var ic2_r := _svf_ic2_r
	var d_idx := _delay_write_idx
	var d_samp_cur := prev_delay_s
	var d_samp_step := (_smooth_delay_samples - prev_delay_s) * inv_n
	var dlp_l := _delay_lp_l
	var dlp_r := _delay_lp_r
	var dhp_l := _delay_hp_l
	var dhp_r := _delay_hp_r
	var sp_lp_l := _sp_lp_l
	var sp_lp_r := _sp_lp_r
	var sp_sh_l := _sp_shadow_l
	var sp_sh_r := _sp_shadow_r
	var sp_ap_s := _sp_allpass_s
	var sp_w_cur := prev_sp_w
	var sp_w_step := (_sm_stereo_width - prev_sp_w) * inv_n
	var sp_wn_start := 1.0 / sqrt(1.0 + maxf(prev_sp_w - 1.0, 0.0) * 0.32)
	var sp_wn_end := 1.0 / sqrt(1.0 + maxf(_sm_stereo_width - 1.0, 0.0) * 0.32)
	var sp_wn_cur := sp_wn_start
	var sp_wn_step := (sp_wn_end - sp_wn_start) * inv_n
	var sp_x_cur := prev_sp_x
	var sp_x_step := (_sm_spatial_x - prev_sp_x) * inv_n
	var sp_z_cur := prev_sp_z
	var sp_z_step := (_sm_spatial_z - prev_sp_z) * inv_n
	var use_spatial := (
		absf(_sm_spatial_x) > 0.002 or absf(prev_sp_x) > 0.002
		or absf(_sm_spatial_z) > 0.002 or absf(prev_sp_z) > 0.002
		or absf(_sm_stereo_width - 1.0) > 0.004 or absf(prev_sp_w - 1.0) > 0.004
	)
	var dc_xl := _dc_x_l
	var dc_yl := _dc_y_l
	var dc_xr := _dc_x_r
	var dc_yr := _dc_y_r
	var in_g_cur := prev_in_gain
	var in_g_step := (_sm_in_gain - prev_in_gain) * inv_n
	var td_cur := prev_tube_drive
	var td_step := (_sm_tube_drive - prev_tube_drive) * inv_n
	var use_tube := (_sm_tube_drive > 0.002 or prev_tube_drive > 0.002)
	var t_pre_start := 1.0 + prev_tube_drive * 3.2
	var t_pre_step := ((1.0 + _sm_tube_drive * 3.2) - t_pre_start) * inv_n
	var t_pre_cur := t_pre_start
	var t_bias_start := prev_tube_drive * 0.19
	var t_bias_end := _sm_tube_drive * 0.19
	var t_bias_cur := t_bias_start
	var t_bias_step := (t_bias_end - t_bias_start) * inv_n
	var t_bdc_start := t_bias_start * (27.0 + t_bias_start * t_bias_start) / (27.0 + 9.0 * t_bias_start * t_bias_start)
	var t_bdc_end := t_bias_end * (27.0 + t_bias_end * t_bias_end) / (27.0 + 9.0 * t_bias_end * t_bias_end)
	var t_bdc_cur := t_bdc_start
	var t_bdc_step := (t_bdc_end - t_bdc_start) * inv_n
	var t_comp_start := 1.0 / (1.0 + prev_tube_drive * 0.58)
	var t_comp_end := 1.0 / (1.0 + _sm_tube_drive * 0.58)
	var t_comp_cur := t_comp_start
	var t_comp_step := (t_comp_end - t_comp_start) * inv_n
	var tube_lp_c := lerpf(0.92, 0.56, _sm_tube_drive)
	var tube_lp_l := _tube_lp_l
	var tube_lp_r := _tube_lp_r
	var tdc_xl := _tube_dc_xl
	var tdc_yl := _tube_dc_yl
	var tdc_xr := _tube_dc_xr
	var tdc_yr := _tube_dc_yr
	var lim_wet_cur := prev_lim_wet
	var lim_wet_step := (_sm_lim_wet - prev_lim_wet) * inv_n
	var ceil_cur := prev_lim_ceil
	var ceil_step := (_sm_lim_ceil - prev_lim_ceil) * inv_n
	var lim_e := _lim_env
	var la_idx := _lim_la_idx
	var lim_min_e := 1.0
	var block_peak := 0.0
	var n_seed := _noise_seed
	var sc_idx := _scope_write_idx
	var is_playing := playing
	var r_mode := roll_mode
	var k_pitch := _kick_pitch * pitch_m
	var s_tone := _snare_tone * pitch_m
	var sum_sq := 0.0
	var sin_lut := _sin_lut
	var dec_l := _retrig_declick_l
	var dec_r := _retrig_declick_r
	if dub_send_cur > 0.002 or dub_send_end > 0.002:
		_dub_tail_samples = int(SAMPLE_RATE * 1.8)
	else:
		_dub_tail_samples = maxi(_dub_tail_samples - num_frames, 0)
	var use_dub_delay := (dub_send_cur > 0.002 or dub_send_end > 0.002 or _dub_tail_samples > 0)

	for i in range(num_frames):
		# Advance sample-accurate transport clock
		if is_playing:
			_step_sample_accum += 1.0
			if _step_sample_accum >= step_dur:
				_step_sample_accum -= step_dur
				current_step = (current_step + 1) % STEP_COUNT
				total_steps_elapsed += 1
				step_dur = _get_step_duration_samples(current_step)
				if r_mode == 0:
					_trigger_step(current_step)
					dec_l = _retrig_declick_l
					dec_r = _retrig_declick_r
			if r_mode > 0:
				_roll_sample_accum += 1.0
				if _roll_sample_accum >= roll_dur:
					_roll_sample_accum -= roll_dur
					_trigger_roll_hit()
					dec_l = _retrig_declick_l
					dec_r = _retrig_declick_r
			else:
				_roll_sample_accum = 0.0
		elif r_mode > 0:
			_roll_sample_accum += 1.0
			if _roll_sample_accum >= roll_dur:
				_roll_sample_accum -= roll_dur
				_trigger_roll_hit()
				dec_l = _retrig_declick_l
				dec_r = _retrig_declick_r

		# Fast white noise via 32-bit LCG
		n_seed = (n_seed * 1664525 + 1013904223) & 0x7FFFFFFF
		var noise := (float(n_seed) / 1073741824.0) - 1.0

		var mix_l := 0.0
		var mix_r := 0.0
		if absf(dec_l) > 0.0002 or absf(dec_r) > 0.0002:
			mix_l += dec_l
			mix_r += dec_r
			dec_l *= 0.955
			dec_r *= 0.955
		else:
			dec_l = 0.0
			dec_r = 0.0

		# 1. Analog Punchy Sub Kick (fast 4096-pt Sine LUT)
		if _kick_amp > 0.0004:
			_kick_atk = minf(_kick_atk + kick_atk_step, 1.0)
			var kf := k_pitch + k_pitch * 4.2 * _kick_pitch_env
			_kick_phase += kf * inv_sr
			if _kick_phase >= 1.0:
				_kick_phase -= 1.0
			var k_idx := int(_kick_phase * 4096.0)
			var k_body := sin_lut[k_idx & 4095] + sin_lut[(k_idx + k_idx) & 4095] * 0.08 * _kick_pitch_env
			var k_in := clampf((k_body + noise * _kick_click_env * 0.18) * _kick_amp * _kick_atk * 1.40, -3.0, 3.0)
			var k2 := k_in * k_in
			var k_sig := (k_in * (27.0 + k2) / (27.0 + 9.0 * k2)) * 0.86
			_last_kick_s = k_sig
			mix_l += k_sig
			mix_r += k_sig
			_kick_amp *= kick_decay_c
			_kick_pitch_env *= kick_pitch_c
			_kick_click_env *= kick_click_c
		else:
			_last_kick_s = 0.0

		# 2. Snappy Electronic Snare
		if _snare_amp > 0.0004 or _snare_body_amp > 0.0004:
			_snare_atk = minf(_snare_atk + snare_atk_step, 1.0)
			var sf := s_tone + 95.0 * _snare_body_amp
			_snare_phase += sf * inv_sr
			if _snare_phase >= 1.0:
				_snare_phase -= 1.0
			_snare_lp += 0.42 * (noise - _snare_lp)
			_snare_hp += 0.08 * (_snare_lp - _snare_hp)
			var s_sig := ((_snare_lp - _snare_hp) * _snare_amp * 0.80 + sin_lut[int(_snare_phase * 4096.0) & 4095] * _snare_body_amp * 0.46) * _snare_atk
			_last_snare_s = s_sig
			mix_l += s_sig * 0.96
			mix_r += s_sig * 1.04
			_snare_amp *= snare_noise_c
			_snare_body_amp *= snare_body_c
		else:
			_last_snare_s = 0.0

		# 3. Click-Free Multi-Tap Electronic Clap (smooth raised micro-envelopes)
		if _clap_amp > 0.0004:
			_clap_timer += inv_sr
			var burst := 1.0
			if _clap_timer < 0.030:
				var m := fmod(_clap_timer, 0.010)
				var tap_atk := minf(m * 800.0, 1.0)
				var tap_dec := 1.0 - minf(m * 100.0, 1.0)
				burst = 0.30 + 0.70 * tap_atk * tap_dec
			_clap_lp += 0.34 * (noise - _clap_lp)
			_clap_bp += 0.18 * ((noise - _clap_lp) - _clap_bp)
			var c_sig := _clap_bp * _clap_amp * burst * 1.22
			mix_l += c_sig * 1.08
			mix_r += c_sig * 0.92
			_clap_amp *= clap_decay_c

		# 4. Crisp 808-Style Metallic Hi-Hat
		if _hat_amp > 0.0004:
			_hat_atk = minf(_hat_atk + hat_atk_step, 1.0)
			_hat_metal_p1 += 3120.0 * inv_sr
			if _hat_metal_p1 >= 1.0:
				_hat_metal_p1 -= 1.0
			_hat_metal_p2 += 4580.0 * inv_sr
			if _hat_metal_p2 >= 1.0:
				_hat_metal_p2 -= 1.0
			_hat_metal_p3 += 6240.0 * inv_sr
			if _hat_metal_p3 >= 1.0:
				_hat_metal_p3 -= 1.0
			var m1 := 1.0 if _hat_metal_p1 < 0.5 else -1.0
			var m2 := 1.0 if _hat_metal_p2 < 0.5 else -1.0
			var m3 := 1.0 if _hat_metal_p3 < 0.5 else -1.0
			var h_raw := noise * 0.68 + (m1 * m2 + m2 * m3) * 0.16
			_hat_hp_out = 0.78 * (_hat_hp_out + h_raw - _hat_hp_prev)
			_hat_hp_prev = h_raw
			_hat_hp2_out = 0.78 * (_hat_hp2_out + _hat_hp_out - _hat_hp2_prev)
			_hat_hp2_prev = _hat_hp_out
			var h_sig := _hat_hp2_out * _hat_amp * _hat_atk * 0.44
			_last_hat_s = h_sig
			mix_l += h_sig * 0.88
			mix_r += h_sig * 1.12
			_hat_amp *= _hat_decay_c
		else:
			_last_hat_s = 0.0

		# 5. Crisp Electronic Rimshot / Woodblock Click
		if _rim_amp > 0.0004:
			_rim_atk = minf(_rim_atk + rim_atk_step, 1.0)
			_rim_phase1 += (468.0 + 180.0 * _rim_click) * inv_sr
			if _rim_phase1 >= 1.0:
				_rim_phase1 -= 1.0
			_rim_phase2 += 1690.0 * inv_sr
			if _rim_phase2 >= 1.0:
				_rim_phase2 -= 1.0
			var r_sig := (sin_lut[int(_rim_phase1 * 4096.0) & 4095] * 0.62 + sin_lut[int(_rim_phase2 * 4096.0) & 4095] * 0.34 + noise * _rim_click * 0.24) * _rim_amp * _rim_atk * 0.56
			_last_rim_s = r_sig
			mix_l += r_sig * 0.90
			mix_r += r_sig * 1.10
			_rim_amp *= rim_decay_c
			_rim_click *= rim_click_c
		else:
			_last_rim_s = 0.0

		# 6. FM Synth Perc / Tom
		if _perc_amp > 0.0004:
			_perc_atk = minf(_perc_atk + perc_atk_step, 1.0)
			var pf := 260.0 + 380.0 * _perc_pitch_env
			_perc_phase += pf * inv_sr
			if _perc_phase >= 1.0:
				_perc_phase -= 1.0
			_perc_mod_phase += (pf * 2.41) * inv_sr
			if _perc_mod_phase >= 1.0:
				_perc_mod_phase -= 1.0
			var p_mod := sin_lut[int(_perc_mod_phase * 4096.0) & 4095] * 0.2864789 * _perc_pitch_env
			var p_sig := sin_lut[int((_perc_phase + p_mod + 4.0) * 4096.0) & 4095] * _perc_amp * _perc_atk * 0.46
			_last_perc_s = p_sig
			mix_l += p_sig * 1.14
			mix_r += p_sig * 0.86
			_perc_amp *= perc_decay_c
			_perc_pitch_env *= perc_pitch_c
		else:
			_last_perc_s = 0.0

		# Per-sample interpolated Master Cytomic TPT SVF Low-Pass Filter
		a1 += da1
		a2 += da2
		a3 += da3

		var v3_l := mix_l - ic2_l
		var v1_l := a1 * ic1_l + a2 * v3_l
		var v2_l := ic2_l + a2 * ic1_l + a3 * v3_l
		ic1_l = clampf(2.0 * v1_l - ic1_l, -6.0, 6.0)
		ic2_l = clampf(2.0 * v2_l - ic2_l, -6.0, 6.0)

		var v3_r := mix_r - ic2_r
		var v1_r := a1 * ic1_r + a2 * v3_r
		var v2_r := ic2_r + a2 * ic1_r + a3 * v3_r
		ic1_r = clampf(2.0 * v1_r - ic1_r, -6.0, 6.0)
		ic2_r = clampf(2.0 * v2_r - ic2_r, -6.0, 6.0)

		var filt_l := v2_l + (mix_l - v2_l) * dry_blend_cur
		var filt_r := v2_r + (mix_r - v2_r) * dry_blend_cur
		dry_blend_cur += dry_blend_step

		# Continuous gain-compensated analog warmth (per-sample interpolated -> zero XY zipper noise)
		var xl := clampf(filt_l * drive_cur, -3.0, 3.0)
		var xl2 := xl * xl
		filt_l = (xl * (27.0 + xl2) / (27.0 + 9.0 * xl2)) * drive_inv_cur
		var xr := clampf(filt_r * drive_cur, -3.0, 3.0)
		var xr2 := xr * xr
		filt_r = (xr * (27.0 + xr2) / (27.0 + 9.0 * xr2)) * drive_inv_cur
		drive_cur += drive_step
		drive_inv_cur += drive_inv_step

		# Smoothly interpolated tempo-synced stereo dub delay (skipped when dry & silent -> saves ~30% CPU!)
		var d_clean_l := 0.0
		var d_clean_r := 0.0
		if use_dub_delay:
			var rl_pos := float(d_idx) - d_samp_cur
			var rl0 := int(rl_pos)
			if rl_pos < 0.0:
				rl0 -= 1
			var rlf := rl_pos - float(rl0)
			if rl0 < 0:
				rl0 += MAX_DELAY_SAMPLES
			var rl1 := rl0 + 1
			if rl1 >= MAX_DELAY_SAMPLES:
				rl1 = 0
			var dl := _delay_l[rl0] + (_delay_l[rl1] - _delay_l[rl0]) * rlf

			var rr_pos := float(d_idx) - (d_samp_cur * 0.667)
			var rr0 := int(rr_pos)
			if rr_pos < 0.0:
				rr0 -= 1
			var rrf := rr_pos - float(rr0)
			if rr0 < 0:
				rr0 += MAX_DELAY_SAMPLES
			var rr1 := rr0 + 1
			if rr1 >= MAX_DELAY_SAMPLES:
				rr1 = 0
			var dr := _delay_r[rr0] + (_delay_r[rr1] - _delay_r[rr0]) * rrf

			dlp_l += 0.36 * (dl - dlp_l)
			dlp_r += 0.36 * (dr - dlp_r)
			dhp_l += 0.05 * (dlp_l - dhp_l)
			dhp_r += 0.05 * (dlp_r - dhp_r)
			d_clean_l = dlp_l - dhp_l
			d_clean_r = dlp_r - dhp_r

			var dl_in := clampf(filt_l * dub_send_cur + d_clean_r * 0.42, -3.0, 3.0)
			var dl2 := dl_in * dl_in
			_delay_l[d_idx] = dl_in * (27.0 + dl2) / (27.0 + 9.0 * dl2)
			var dr_in := clampf(filt_r * dub_send_cur + d_clean_l * 0.42, -3.0, 3.0)
			var dr2 := dr_in * dr_in
			_delay_r[d_idx] = dr_in * (27.0 + dr2) / (27.0 + 9.0 * dr2)

			d_idx += 1
			if d_idx >= MAX_DELAY_SAMPLES:
				d_idx = 0
		d_samp_cur += d_samp_step
		dub_send_cur += dub_send_step

		var sig_l := (filt_l + d_clean_l * 0.38) * vol_gain_cur
		var sig_r := (filt_r + d_clean_r * 0.38) * vol_gain_cur
		vol_gain_cur += vol_gain_step

		# Master Spatial 3D Panner & Mid-Side Stereo Width (matches SynthEngine -> zero clicks)
		if use_spatial:
			var mid := (sig_l + sig_r) * 0.5
			var side := (sig_l - sig_r) * 0.5
			if sp_w_cur > 1.01:
				var ap_out := -0.58 * mid + sp_ap_s
				sp_ap_s = mid + 0.58 * ap_out
				side += ap_out * (sp_w_cur - 1.0) * 0.16
			var w_side := side * sp_w_cur
			var sl := (mid + w_side) * sp_wn_cur
			var sr := (mid - w_side) * sp_wn_cur
			sp_wn_cur += sp_wn_step

			var px := sp_x_cur
			if px >= 0.0:
				var att_l := 1.0 - px * 0.86
				var fold_r := px * 0.52
				var n_l := sl * att_l
				var n_r := sr + sl * fold_r
				var sh_c := lerpf(0.95, 0.24, px)
				sp_sh_l += sh_c * (n_l - sp_sh_l)
				sl = sp_sh_l
				sr = n_r * (1.0 - px * 0.14)
			else:
				var apx := -px
				var att_r := 1.0 - apx * 0.86
				var fold_l := apx * 0.52
				var n_r := sr * att_r
				var n_l := sl + sr * fold_l
				var sh_c := lerpf(0.95, 0.24, apx)
				sp_sh_r += sh_c * (n_r - sp_sh_r)
				sr = sp_sh_r
				sl = n_l * (1.0 - apx * 0.14)

			var rear_amt := clampf(-sp_z_cur, 0.0, 1.0)
			if rear_amt > 0.005:
				var air_c := lerpf(0.96, 0.22, rear_amt)
				sp_lp_l += air_c * (sl - sp_lp_l)
				sp_lp_r += air_c * (sr - sp_lp_r)
				var dist_g := lerpf(1.0, 0.72, rear_amt)
				sig_l = sp_lp_l * dist_g
				sig_r = sp_lp_r * dist_g
			else:
				var near_g := 1.0 + maxf(sp_z_cur, 0.0) * 0.12
				sig_l = sl * near_g
				sig_r = sr * near_g
				sp_lp_l = sig_l
				sp_lp_r = sig_r

			sp_w_cur += sp_w_step
			sp_x_cur += sp_x_step
			sp_z_cur += sp_z_step

		# DC blocker
		var dcl := sig_l - dc_xl + 0.995 * dc_yl
		dc_xl = sig_l
		dc_yl = dcl
		var dcr := sig_r - dc_xr + 0.995 * dc_yr
		dc_xr = sig_r
		dc_yr = dcr

		# Master Input Gain (-12 dB .. +12 dB, per-sample smoothed)
		var tl := dcl * in_g_cur
		var tr := dcr * in_g_cur
		in_g_cur += in_g_step

		# Warm Asymmetric Tube Saturation Drive (even + odd triode harmonics + silky HF transformer rounding)
		if use_tube:
			var td := td_cur
			var til := clampf(tl * t_pre_cur + t_bias_cur, -3.0, 3.0)
			var til2 := til * til
			var tsat_l := ((til * (27.0 + til2) / (27.0 + 9.0 * til2)) - t_bdc_cur) * t_comp_cur
			var tir := clampf(tr * t_pre_cur + t_bias_cur, -3.0, 3.0)
			var tir2 := tir * tir
			var tsat_r := ((tir * (27.0 + tir2) / (27.0 + 9.0 * tir2)) - t_bdc_cur) * t_comp_cur

			tube_lp_l += tube_lp_c * (tsat_l - tube_lp_l)
			tube_lp_r += tube_lp_c * (tsat_r - tube_lp_r)
			var tout_l := tsat_l + (tube_lp_l - tsat_l) * (0.28 * td)
			var tout_r := tsat_r + (tube_lp_r - tsat_r) * (0.28 * td)
			tl += (tout_l - tl) * td
			tr += (tout_r - tr) * td

			# Post-tube micro DC high-pass so asymmetric harmonics never offset the brickwall limiter
			var t_dcl := tl - tdc_xl + 0.996 * tdc_yl
			tdc_xl = tl
			tdc_yl = t_dcl
			tl = t_dcl
			var t_dcr := tr - tdc_xr + 0.996 * tdc_yr
			tdc_xr = tr
			tdc_yr = t_dcr
			tr = t_dcr
			td_cur += td_step
			t_pre_cur += t_pre_step
			t_bias_cur += t_bias_step
			t_bdc_cur += t_bdc_step
			t_comp_cur += t_comp_step

		# True 4ms Lookahead Master Brickwall Limiter (strict ceiling clamp, zero digital clipping)
		var peak := maxf(absf(tl), absf(tr))
		var target_lim := (ceil_cur / peak) if peak > ceil_cur else 1.0
		lim_e += (target_lim - lim_e) * (lim_atk_coeff if target_lim < lim_e else lim_rel_coeff)
		if lim_wet_cur > 0.05 and lim_e < lim_min_e:
			lim_min_e = lim_e

		var del_l := _lim_la_l[la_idx]
		var del_r := _lim_la_r[la_idx]
		_lim_la_l[la_idx] = tl
		_lim_la_r[la_idx] = tr
		la_idx += 1
		if la_idx >= LIM_LOOKAHEAD:
			la_idx = 0

		var lim_l := del_l * lim_e
		var lim_r := del_r * lim_e
		var knee := ceil_cur * 0.96
		var margin := maxf(ceil_cur - knee, 0.002)
		var al := absf(lim_l)
		if al > knee:
			var kl := clampf((al - knee) / margin, 0.0, 3.0)
			var kl2 := kl * kl
			lim_l = signf(lim_l) * (knee + margin * (kl * (27.0 + kl2) / (27.0 + 9.0 * kl2)))
		var ar := absf(lim_r)
		if ar > knee:
			var kr := clampf((ar - knee) / margin, 0.0, 3.0)
			var kr2 := kr * kr
			lim_r = signf(lim_r) * (knee + margin * (kr * (27.0 + kr2) / (27.0 + 9.0 * kr2)))
		lim_l = clampf(lim_l, -ceil_cur, ceil_cur)
		lim_r = clampf(lim_r, -ceil_cur, ceil_cur)

		var out_l := del_l + (lim_l - del_l) * lim_wet_cur
		var out_r := del_r + (lim_r - del_r) * lim_wet_cur
		lim_wet_cur += lim_wet_step
		ceil_cur += ceil_step

		var sample_pk := maxf(absf(out_l), absf(out_r))
		if sample_pk > block_peak:
			block_peak = sample_pk

		_push_buf[i] = Vector2(clampf(out_l, -1.0, 1.0), clampf(out_r, -1.0, 1.0))

		var mono := (out_l + out_r) * 0.5
		sum_sq += mono * mono
		if (i & 1) == 0:
			scope_samples[sc_idx] = clampf(mono, -1.0, 1.0)
			sc_idx = (sc_idx + 1) & (SCOPE_SIZE - 1)

	_retrig_declick_l = dec_l
	_retrig_declick_r = dec_r

	_svf_ic1_l = ic1_l
	_svf_ic2_l = ic2_l
	_svf_ic1_r = ic1_r
	_svf_ic2_r = ic2_r
	_svf_a1 = t_a1
	_svf_a2 = t_a2
	_svf_a3 = t_a3
	_delay_write_idx = d_idx
	_delay_lp_l = dlp_l
	_delay_lp_r = dlp_r
	_delay_hp_l = dhp_l
	_delay_hp_r = dhp_r
	_sp_lp_l = sp_lp_l
	_sp_lp_r = sp_lp_r
	_sp_shadow_l = sp_sh_l
	_sp_shadow_r = sp_sh_r
	_sp_allpass_s = sp_ap_s
	_dc_x_l = dc_xl
	_dc_y_l = dc_yl
	_dc_x_r = dc_xr
	_dc_y_r = dc_yr
	_tube_lp_l = tube_lp_l
	_tube_lp_r = tube_lp_r
	_tube_dc_xl = tdc_xl
	_tube_dc_yl = tdc_yl
	_tube_dc_xr = tdc_xr
	_tube_dc_yr = tdc_yr
	_lim_env = lim_e
	_lim_la_idx = la_idx
	var eff_gr_lin := lim_min_e if master_limiter_enabled else 1.0
	limiter_gr_db = (20.0 * log(maxf(eff_gr_lin, 0.06)) / log(10.0)) if eff_gr_lin < 0.998 else 0.0
	limiter_gr = clampf(-limiter_gr_db / 12.0, 0.0, 1.0)
	output_peak_lin = block_peak
	output_peak_db = 20.0 * log(maxf(block_peak, 0.0001)) / log(10.0)
	output_clipping = (not master_limiter_enabled) and (block_peak >= 0.992)
	_noise_seed = n_seed
	_scope_write_idx = sc_idx

	if playing:
		step_phase = clampf(_step_sample_accum / maxf(step_dur, 1.0), 0.0, 0.999)
		beat_phase = fmod((float(current_step % 4) + step_phase) / 4.0, 1.0)
		bar_phase = (float(current_step) + step_phase) / float(STEP_COUNT)
	else:
		step_phase = 0.0
		beat_phase = 0.0

	_playback.push_buffer(_push_buf)
	if stem_capture_active and stem_exporter != null:
		stem_exporter.push_drum_block(_push_buf, num_frames)
	var inst_rms := sqrt(sum_sq / float(maxi(num_frames, 1)))
	rms_level = lerpf(rms_level, inst_rms, 0.38)
