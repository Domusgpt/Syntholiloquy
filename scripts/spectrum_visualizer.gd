class_name SpectrumVisualizer
extends Control

enum VizMode {
	SPECTRUM = 0,
	OSCILLOSCOPE = 1,
	DUAL = 2,
}

const VIZ_MODE_NAMES := ["SPEC", "SCOPE", "DUAL"]
const SCOPE_DRAW_POINTS := 128
const SCOPE_TRAIL_FRAMES := 10
const SCOPE_TRAIL_INTERVAL := 0.0165  # ~60Hz snapshot rate -> ~165ms smooth CRT phosphor tail

const NUM_BANDS := 48
const MIN_FREQ := 32.0
const MAX_FREQ := 16000.0
const MIN_DB := 64.0
const ECHO_HISTORY_FRAMES := 56
const ECHO_SAMPLE_INTERVAL := 0.028  # ~35.7 Hz -> ~1.56s history window
const FREQ_MARKERS := [
	{"freq": 60.0, "label": "60Hz"},
	{"freq": 250.0, "label": "250Hz"},
	{"freq": 1000.0, "label": "1kHz"},
	{"freq": 4000.0, "label": "4kHz"},
	{"freq": 12000.0, "label": "12kHz"},
]

var synth_engine: SynthEngine
var beat_engine: BeatEngine
var gyro_controller: GyroController
var accent_color: Color = Color(0.10, 0.92, 1.0)
var palette_secondary: Color = Color(0.24, 0.52, 1.0)
var palette_tertiary: Color = Color(0.95, 0.22, 0.88)
var custom_palette_active: bool = false
var beat_mode: bool = false
var viz_mode: int = VizMode.SPECTRUM

var energy_sub: float = 0.0
var energy_bass: float = 0.0
var energy_mid: float = 0.0
var energy_high: float = 0.0
var energy_total: float = 0.0
var master_dynamics: float = 0.0

var _analyzer: AudioEffectSpectrumAnalyzerInstance
var _bus_idx: int = 0
var _effect_idx: int = -1
var _time: float = 0.0
var _fft_frame_toggle: int = 0
var _log_min_freq: float = 0.0
var _inv_log_span: float = 1.0
var _glow_tex: GradientTexture2D
var _font_mono: Font

# Pre-allocated frequency band tables & smoothing state (zero per-frame allocations)
var _freq_edges := PackedFloat32Array()
var _band_centers := PackedFloat32Array()
var _bands := PackedFloat32Array()
var _peaks := PackedFloat32Array()
var _peak_hold := PackedFloat32Array()
var _raw_bands := PackedFloat32Array()
var _marker_norms := PackedFloat32Array()

# Circular echo history buffer: flat array of ECHO_HISTORY_FRAMES * NUM_BANDS floats
var _echo_history := PackedFloat32Array()
var _echo_write_row: int = 0
var _echo_accum: float = 0.0
var _echo1_bands := PackedFloat32Array()
var _echo2_bands := PackedFloat32Array()

# Pre-allocated drawing polyline buffers (smooth interpolated vector curve + echo tails)
var _crest_pts := PackedVector2Array()
var _smooth_crest_pts := PackedVector2Array()
var _echo1_pts := PackedVector2Array()
var _echo2_pts := PackedVector2Array()

# Pre-allocated real-time oscilloscope & CRT phosphor persistence ring buffer (zero per-frame allocations)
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

# Smoothed 4-band + Master bus dynamics telemetry
var _smooth_energy: float = 0.0
var _smooth_sub: float = 0.0
var _smooth_bass: float = 0.0
var _smooth_mid: float = 0.0
var _smooth_high: float = 0.0
var _master_peak_l: float = 0.0
var _master_peak_r: float = 0.0
var _master_peak_hold_l: float = 0.0
var _master_peak_hold_r: float = 0.0
var _smooth_sc_gr: float = 0.0
var _smooth_lim_gr: float = 0.0
var _smooth_filter_norm: float = 0.55
var _smooth_res: float = 0.18
var _smooth_lfo_pan: float = 0.0

var _smooth_echo_l: float = 0.0
var _smooth_echo_r: float = 0.0
var _smooth_tilt_x: float = 0.0
var _smooth_tilt_y: float = 0.0
var _smooth_vib: float = 0.0
var _shimmer_phase: float = 0.0
var _smooth_space_bloom: float = 1.0
var _smooth_space_tail: float = 1.0
var _smooth_space_tint: Color = Color(0.18, 0.88, 1.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font_mono = ThemeDB.fallback_font
	if ResourceLoader.exists("res://assets/fonts/SpaceMono-Bold.ttf"):
		_font_mono = load("res://assets/fonts/SpaceMono-Bold.ttf")

	# Smooth radial feather texture for velvety ambient neon nebula blooms
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.34, 0.70, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.44),
		Color(1.0, 1.0, 1.0, 0.11),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_glow_tex = GradientTexture2D.new()
	_glow_tex.gradient = grad
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(1.0, 0.5)
	_glow_tex.width = 64
	_glow_tex.height = 64

	_freq_edges.resize(NUM_BANDS + 1)
	_band_centers.resize(NUM_BANDS)
	var log_ratio := log(MAX_FREQ / MIN_FREQ)
	_log_min_freq = log(MIN_FREQ)
	_inv_log_span = 1.0 / log_ratio
	for i in range(NUM_BANDS + 1):
		var t := float(i) / float(NUM_BANDS)
		_freq_edges[i] = MIN_FREQ * exp(t * log_ratio)
	for i in range(NUM_BANDS):
		_band_centers[i] = sqrt(_freq_edges[i] * _freq_edges[i + 1])

	_marker_norms.resize(FREQ_MARKERS.size())
	for m in range(FREQ_MARKERS.size()):
		var mf := float(FREQ_MARKERS[m]["freq"])
		_marker_norms[m] = clampf((log(mf) - _log_min_freq) * _inv_log_span, 0.0, 1.0)

	_bands.resize(NUM_BANDS)
	_bands.fill(0.0)
	_peaks.resize(NUM_BANDS)
	_peaks.fill(0.0)
	_peak_hold.resize(NUM_BANDS)
	_peak_hold.fill(0.0)
	_raw_bands.resize(NUM_BANDS)
	_raw_bands.fill(0.0)

	_echo_history.resize(ECHO_HISTORY_FRAMES * NUM_BANDS)
	_echo_history.fill(0.0)
	_echo1_bands.resize(NUM_BANDS)
	_echo1_bands.fill(0.0)
	_echo2_bands.resize(NUM_BANDS)
	_echo2_bands.fill(0.0)

	_crest_pts.resize(NUM_BANDS)
	_smooth_crest_pts.resize((NUM_BANDS - 1) * 2 + 1)
	_echo1_pts.resize(NUM_BANDS)
	_echo2_pts.resize(NUM_BANDS)

	_scope_linear.resize(SynthEngine.SCOPE_SIZE)
	_scope_linear.fill(0.0)
	_scope_cur_norm.resize(SCOPE_DRAW_POINTS)
	_scope_cur_norm.fill(0.0)
	_scope_pts.resize(SCOPE_DRAW_POINTS)
	_scope_work_pts.resize(SCOPE_DRAW_POINTS)
	_scope_trail_ring.resize(SCOPE_TRAIL_FRAMES * SCOPE_DRAW_POINTS)
	_scope_trail_ring.fill(0.0)
	_scope_trail_energy.resize(SCOPE_TRAIL_FRAMES)
	_scope_trail_energy.fill(0.0)

	call_deferred("_bind_analyzer")


func set_viz_mode(mode: int) -> void:
	viz_mode = clampi(mode, 0, VIZ_MODE_NAMES.size() - 1)
	_scope_trail_write = 0
	_scope_trail_filled = 0
	_scope_trail_accum = 0.0
	_scope_afterglow = 0.0
	queue_redraw()


func get_bands() -> PackedFloat32Array:
	return _bands


func get_peaks() -> PackedFloat32Array:
	return _peaks


func get_freq_norm(freq: float) -> float:
	return clampf((log(clampf(freq, MIN_FREQ, MAX_FREQ)) - _log_min_freq) * _inv_log_span, 0.0, 1.0)


func _bind_analyzer() -> void:
	_bus_idx = 0
	_effect_idx = -1
	_analyzer = null
	var count := AudioServer.get_bus_effect_count(_bus_idx)
	for i in range(count):
		if AudioServer.get_bus_effect(_bus_idx, i) is AudioEffectSpectrumAnalyzer:
			_effect_idx = i
			break
	if _effect_idx != -1:
		var inst := AudioServer.get_bus_effect_instance(_bus_idx, _effect_idx)
		if inst is AudioEffectSpectrumAnalyzerInstance:
			_analyzer = inst as AudioEffectSpectrumAnalyzerInstance


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt

	if _analyzer == null:
		_bind_analyzer()

	# 1. Smooth Gyroscope Tilt, Vibrato & Master Bus Dynamics
	var tx := gyro_controller.tilt_x if (gyro_controller != null and gyro_controller.enabled) else 0.0
	var ty := gyro_controller.tilt_y if (gyro_controller != null and gyro_controller.enabled) else 0.0
	var vib := gyro_controller.vibrato_amount if (gyro_controller != null and gyro_controller.enabled) else 0.0
	var g_lerp := clampf(dt * 11.0, 0.0, 1.0)
	_smooth_tilt_x = lerpf(_smooth_tilt_x, tx, g_lerp)
	_smooth_tilt_y = lerpf(_smooth_tilt_y, ty, g_lerp)
	_smooth_vib = lerpf(_smooth_vib, vib, g_lerp)
	_shimmer_phase += dt * (4.2 + _smooth_vib * 16.0)

	# Live Master Bus Stereo Peak Dynamics (L/R dB -> normalized 0..1)
	var bus_l_db := AudioServer.get_bus_peak_volume_left_db(_bus_idx, 0)
	var bus_r_db := AudioServer.get_bus_peak_volume_right_db(_bus_idx, 0)
	var peak_l_raw := clampf((bus_l_db + 54.0) / 54.0, 0.0, 1.0) if bus_l_db > -120.0 else 0.0
	var peak_r_raw := clampf((bus_r_db + 54.0) / 54.0, 0.0, 1.0) if bus_r_db > -120.0 else 0.0

	var sc_gr := synth_engine.sidechain_gr if synth_engine != null else 0.0
	var lim_gr := synth_engine.limiter_gr if synth_engine != null else 0.0
	var lfo_pan := synth_engine.lfo_pan_mod_live if synth_engine != null else 0.0
	var eff_cut := synth_engine.effective_filter_cutoff_live if synth_engine != null else 0.55
	var eff_res := synth_engine.filter_res if synth_engine != null else 0.18
	_smooth_sc_gr = lerpf(_smooth_sc_gr, sc_gr, clampf(dt * 20.0, 0.0, 1.0))
	_smooth_lim_gr = lerpf(_smooth_lim_gr, lim_gr, clampf(dt * 18.0, 0.0, 1.0))
	_smooth_lfo_pan = lerpf(_smooth_lfo_pan, lfo_pan, clampf(dt * 16.0, 0.0, 1.0))
	_smooth_filter_norm = lerpf(_smooth_filter_norm, clampf(eff_cut, 0.02, 0.98), clampf(dt * 16.0, 0.0, 1.0))
	_smooth_res = lerpf(_smooth_res, clampf(eff_res, 0.0, 1.0), clampf(dt * 14.0, 0.0, 1.0))

	# 2. Sample Real-Time Audio Spectrum at 30Hz (every other frame) while smoothing visually at 60fps
	_fft_frame_toggle = (_fft_frame_toggle + 1) & 1
	if _fft_frame_toggle == 0:
		var fft_peak := 0.0
		if _analyzer != null:
			var inv_nb := 1.0 / float(NUM_BANDS - 1)
			for i in range(NUM_BANDS):
				var mag_vec := _analyzer.get_magnitude_for_frequency_range(
					_freq_edges[i],
					_freq_edges[i + 1],
					AudioEffectSpectrumAnalyzerInstance.MAGNITUDE_AVERAGE
				)
				var mag := (mag_vec.x + mag_vec.y) * 0.5
				if mag > fft_peak:
					fft_peak = mag
				var boost := 1.0 + float(i) * inv_nb * 2.15
				var db := linear_to_db(maxf(mag * boost, 0.000001))
				_raw_bands[i] = clampf((db + MIN_DB) / MIN_DB, 0.0, 1.0)
		else:
			_raw_bands.fill(0.0)

		# Blend synthetic harmonics only when FFT is quiet / dummy audio driver
		if fft_peak <= 0.002:
			_blend_synth_harmonics(1.0 if fft_peak <= 0.00025 else 0.25)

	# Fallback stereo peak dynamics when running on dummy audio driver
	if peak_l_raw < 0.005 and peak_r_raw < 0.005:
		var synth_rms := clampf((synth_engine.rms_level if synth_engine != null else 0.0) * 2.8, 0.0, 1.0)
		var beat_e := 0.0
		if beat_engine != null and beat_engine.playing:
			beat_e = clampf(beat_engine.kick_env * 0.85 + beat_engine.snare_env * 0.55, 0.0, 1.0)
		var comb := clampf(maxf(synth_rms, beat_e), 0.0, 1.0)
		var pan_bias := clampf(_smooth_lfo_pan * 0.45 + (synth_engine.spatial_x if synth_engine != null else 0.0) * 0.35, -0.5, 0.5)
		peak_l_raw = clampf(comb * (1.0 - maxf(pan_bias, 0.0)), 0.0, 1.0)
		peak_r_raw = clampf(comb * (1.0 - maxf(-pan_bias, 0.0)), 0.0, 1.0)

	var pk_atk := clampf(dt * 28.0, 0.0, 1.0)
	var pk_rel := clampf(dt * 8.5, 0.0, 1.0)
	_master_peak_l = lerpf(_master_peak_l, peak_l_raw, pk_atk if peak_l_raw > _master_peak_l else pk_rel)
	_master_peak_r = lerpf(_master_peak_r, peak_r_raw, pk_atk if peak_r_raw > _master_peak_r else pk_rel)
	_master_peak_hold_l = maxf(_master_peak_l, _master_peak_hold_l - dt * 0.42)
	_master_peak_hold_r = maxf(_master_peak_r, _master_peak_hold_r - dt * 0.42)

	# 4. Fast-attack, natural-decay band smoothing + peak hold caps + 4-band split (Sub / Bass / Mid / High)
	var atk_rate := clampf(dt * 26.0, 0.0, 1.0)
	var rel_rate := clampf(dt * 7.2, 0.0, 1.0)
	var sub_sum := 0.0
	var bass_sum := 0.0
	var mid_sum := 0.0
	var high_sum := 0.0
	var total_sum := 0.0
	var inv_nb_m1 := 1.0 / float(NUM_BANDS - 1)
	var sub_end := int(NUM_BANDS * 11 / 64)
	var bass_end := int(NUM_BANDS * 22 / 64)
	var mid_end := int(NUM_BANDS * 44 / 64)

	# Sidechain pumping subtly breathes the harmonic spectrum height in sync with kick ducking
	var sc_pump_scale := 1.0 - _smooth_sc_gr * 0.22

	for i in range(NUM_BANDS):
		var target := _raw_bands[i] * (1.0 if i < 6 else sc_pump_scale)
		var t := float(i) * inv_nb_m1
		var idle_wave := (0.022 + 0.016 * sin(_time * 1.8 + t * TAU * 2.2 + _smooth_tilt_x * 2.5)) * (1.0 - absf(t - 0.5) * 0.88)
		target = maxf(target, idle_wave)

		var cur := _bands[i]
		if target > cur:
			cur = lerpf(cur, target, atk_rate)
		else:
			cur = lerpf(cur, target, rel_rate)
		_bands[i] = cur

		if cur >= _peaks[i]:
			_peaks[i] = cur
			_peak_hold[i] = 0.24
		else:
			if _peak_hold[i] > 0.0:
				_peak_hold[i] -= dt
			else:
				_peaks[i] = maxf(cur, _peaks[i] - dt * 0.52)

		total_sum += cur
		if i < sub_end:
			sub_sum += cur
		elif i < bass_end:
			bass_sum += cur
		elif i < mid_end:
			mid_sum += cur
		else:
			high_sum += cur

	_smooth_energy = lerpf(_smooth_energy, total_sum / float(NUM_BANDS), clampf(dt * 13.0, 0.0, 1.0))
	_smooth_sub = lerpf(_smooth_sub, sub_sum / float(maxi(sub_end, 1)), clampf(dt * 16.0, 0.0, 1.0))
	_smooth_bass = lerpf(_smooth_bass, bass_sum / float(maxi(bass_end - sub_end, 1)), clampf(dt * 15.0, 0.0, 1.0))
	_smooth_mid = lerpf(_smooth_mid, mid_sum / float(maxi(mid_end - bass_end, 1)), clampf(dt * 14.0, 0.0, 1.0))
	_smooth_high = lerpf(_smooth_high, high_sum / float(maxi(NUM_BANDS - mid_end, 1)), clampf(dt * 14.0, 0.0, 1.0))

	energy_total = _smooth_energy
	energy_sub = _smooth_sub
	energy_bass = _smooth_bass
	energy_mid = _smooth_mid
	energy_high = _smooth_high
	master_dynamics = maxf(_master_peak_l, _master_peak_r)

	# 5. Update Spatial Reverb Visual Atmosphere & Echo History Ring
	if synth_engine != null:
		var rp: Dictionary = synth_engine.get_reverb_preset_data()
		var sp_lerp := clampf(dt * 4.5, 0.0, 1.0)
		var rev_on := 1.0 if synth_engine.reverb_enabled else 0.0
		var room_mod := lerpf(0.60, 1.42, clampf(synth_engine.reverb_room_size, 0.0, 1.0))
		var width_mod := lerpf(0.82, 1.24, clampf(synth_engine.reverb_stereo_width * 0.5, 0.0, 1.0))
		var target_bloom := lerpf(0.35, float(rp.get("viz_bloom", 1.0)) * room_mod * width_mod, rev_on)
		var target_tail := lerpf(0.30, float(rp.get("viz_tail", 1.0)) * room_mod, rev_on)
		_smooth_space_bloom = lerpf(_smooth_space_bloom, clampf(target_bloom, 0.30, 1.85), sp_lerp)
		_smooth_space_tail = lerpf(_smooth_space_tail, clampf(target_tail, 0.30, 1.85), sp_lerp)
		_smooth_space_tint = _smooth_space_tint.lerp(rp.get("accent", Color(0.18, 0.88, 1.0)), sp_lerp)

	var echo_l := synth_engine.echo_level_l if synth_engine != null else 0.0
	var echo_r := synth_engine.echo_level_r if synth_engine != null else 0.0
	_smooth_echo_l = lerpf(_smooth_echo_l, echo_l, clampf(dt * 10.0, 0.0, 1.0))
	_smooth_echo_r = lerpf(_smooth_echo_r, echo_r, clampf(dt * 10.0, 0.0, 1.0))

	_echo_accum += dt
	while _echo_accum >= ECHO_SAMPLE_INTERVAL:
		_echo_accum -= ECHO_SAMPLE_INTERVAL
		var row_base := _echo_write_row * NUM_BANDS
		for i in range(NUM_BANDS):
			_echo_history[row_base + i] = _bands[i]
		_echo_write_row = (_echo_write_row + 1) % ECHO_HISTORY_FRAMES

	var echo_time := synth_engine.get_effective_delay_seconds() if synth_engine != null else 0.34
	var rev_mix := (synth_engine.reverb_mix if synth_engine.reverb_enabled else 0.0) if synth_engine != null else 0.35
	var ambient_rev_tail := clampf(rev_mix * maxf(_smooth_space_tail - 0.72, 0.0) * 0.55, 0.0, 0.48)
	var echo_active := synth_engine != null and (synth_engine.echo_enabled or synth_engine.macro_space or _smooth_echo_l > 0.008 or _smooth_echo_r > 0.008 or ambient_rev_tail > 0.05)
	var echo_mix := clampf((synth_engine.echo_mix + synth_engine.mod_echo_offset) if synth_engine != null else 0.45, 0.0, 1.0)
	var echo_fb := synth_engine.echo_feedback if synth_engine != null else 0.5
	var space_boost := 0.35 if (synth_engine != null and synth_engine.macro_space) else 0.0
	var base_tap := (echo_mix * 0.85 + space_boost) if (synth_engine != null and (synth_engine.echo_enabled or synth_engine.macro_space)) else 0.0
	var tap1_gain := clampf((base_tap + ambient_rev_tail) * clampf(_smooth_space_tail, 0.65, 1.35) * (1.0 if echo_active else 0.0), 0.0, 1.0)
	var tap2_gain := clampf(tap1_gain * (0.42 + echo_fb * 0.50 + maxf(_smooth_space_tail - 1.0, 0.0) * 0.28), 0.0, 0.90)

	var eff_delay_t := echo_time * clampf(0.82 + _smooth_space_tail * 0.18, 0.75, 1.25)
	var delay_rows_1 := clampi(int(round(eff_delay_t / ECHO_SAMPLE_INTERVAL)), 2, ECHO_HISTORY_FRAMES - 2)
	var delay_rows_2 := clampi(int(round((eff_delay_t * 1.75) / ECHO_SAMPLE_INTERVAL)), 4, ECHO_HISTORY_FRAMES - 1)
	var row1 := posmod(_echo_write_row - 1 - delay_rows_1, ECHO_HISTORY_FRAMES) * NUM_BANDS
	var row2 := posmod(_echo_write_row - 1 - delay_rows_2, ECHO_HISTORY_FRAMES) * NUM_BANDS

	var e_lerp := clampf(dt * 14.0, 0.0, 1.0)
	for i in range(NUM_BANDS):
		var t1 := _echo_history[row1 + i] * tap1_gain
		var t2 := _echo_history[row2 + i] * tap2_gain
		_echo1_bands[i] = lerpf(_echo1_bands[i], t1, e_lerp)
		_echo2_bands[i] = lerpf(_echo2_bands[i], t2, e_lerp)

	if viz_mode != VizMode.SPECTRUM:
		_scope_trail_accum = minf(_scope_trail_accum + dt, SCOPE_TRAIL_INTERVAL * 2.0)
		_scope_afterglow = maxf(_scope_afterglow * exp(-dt * 4.2), 0.0)

	queue_redraw()


func _filter_response(freq: float, fc: float, res: float, mode: int) -> float:
	var ratio := freq / maxf(fc, 40.0)
	var gain := 1.0
	if mode == SynthPresets.FilterMode.LOWPASS:
		if ratio > 1.0:
			gain = 1.0 / (1.0 + pow(ratio, 3.2))
	elif mode == SynthPresets.FilterMode.HIGHPASS:
		if ratio < 1.0:
			gain = 1.0 / (1.0 + pow(1.0 / maxf(ratio, 0.05), 3.0))
	else:  # BANDPASS
		var dist := absf(log(maxf(ratio, 0.05)))
		gain = exp(-dist * dist * 1.8)
	if res > 0.08:
		var log_d := absf(log(maxf(ratio, 0.05)))
		var q_bump := exp(-log_d * log_d * (6.0 + res * 10.0)) * res * 0.95
		gain += q_bump
	return clampf(gain, 0.04, 1.95)


func _blend_synth_harmonics(weight: float) -> void:
	if weight <= 0.001:
		return
	var log_min := _log_min_freq
	var inv_log_span := _inv_log_span

	if synth_engine != null:
		var voices := synth_engine.get_visual_voices()
		var wf := synth_engine.waveform
		var drive := synth_engine.overdrive
		var sub_lvl := synth_engine.sub_level
		var bend_mult := pow(2.0, (synth_engine.mod_pitch_bend + synth_engine.lfo_pitch_mod_live) / 12.0)
		var fc := clampf(48.0 * pow(2.0, _smooth_filter_norm * 7.65), 48.0, 9800.0)
		var res := _smooth_res
		var fmode := synth_engine.filter_mode

		var v_limit := mini(voices.size(), 4)
		for vi in range(v_limit):
			var v: Dictionary = voices[vi]
			var amp := float(v["amp"])
			if amp < 0.02:
				continue
			var f0 := float(v["freq"]) * bend_mult
			if f0 < 20.0:
				continue

			var harm_count := 3 if wf == 0 else (4 if wf == 1 else 5)
			for h_idx in range(1, harm_count + 1):
				var hf := f0 * float(h_idx)
				if hf > MAX_FREQ:
					break
				var h_amp := amp / pow(float(h_idx), 1.30 if wf == 0 else (1.10 if wf == 1 else 0.76))
				if wf == 3 and (h_idx % 2) == 0:
					h_amp *= 0.24
				h_amp *= (1.0 + drive * 0.48)
				h_amp *= _filter_response(hf, fc, res, fmode)
				_splat_freq(hf, h_amp * 0.78 * weight, log_min, inv_log_span, 1.45)

			if sub_lvl > 0.05:
				var sub_f := f0 * 0.5
				var sub_g := _filter_response(sub_f, fc, res, fmode)
				_splat_freq(sub_f, amp * sub_lvl * 0.68 * sub_g * weight, log_min, inv_log_span, 1.8)

	# Also reflect live beat engine sub-kick / snare / hi-hat transients
	if beat_engine != null and beat_engine.playing:
		var ke := beat_engine.kick_env
		var se := beat_engine.snare_env
		if ke > 0.02:
			_splat_freq(56.0, ke * 0.88 * weight, log_min, inv_log_span, 2.8)
		if se > 0.02:
			_splat_freq(240.0, se * 0.56 * weight, log_min, inv_log_span, 2.2)
			_splat_freq(3400.0, se * 0.52 * weight, log_min, inv_log_span, 3.0)


func _splat_freq(freq: float, strength: float, log_min: float, inv_log_span: float, width_bands: float) -> void:
	if freq < MIN_FREQ * 0.7 or freq > MAX_FREQ * 1.1 or strength <= 0.005:
		return
	var norm := (log(clampf(freq, MIN_FREQ, MAX_FREQ)) - log_min) * inv_log_span
	var center := norm * float(NUM_BANDS - 1)
	var c_i := int(round(center))
	var radius := int(ceil(width_bands * 2.0))
	var inv_2sig2 := 1.0 / maxf(2.0 * width_bands * width_bands, 0.25)
	for b in range(maxi(0, c_i - radius), mini(NUM_BANDS, c_i + radius + 1)):
		var d := float(b) - center
		var g := exp(-(d * d) * inv_2sig2) * strength
		_raw_bands[b] = clampf(maxf(_raw_bands[b], g) + g * 0.16, 0.0, 1.0)


func set_palette(primary: Color, secondary: Color, tertiary: Color, is_custom: bool) -> void:
	accent_color = primary
	palette_secondary = secondary
	palette_tertiary = tertiary
	custom_palette_active = is_custom


func _band_color(t: float, primary_col: Color) -> Color:
	# Sleek Neon Wave palette: Cyan -> Electric Blue -> Violet -> Magenta (or custom palette theme)
	var shifted := clampf(t + _smooth_tilt_x * 0.18 + _smooth_lfo_pan * 0.10, 0.0, 1.0)
	if custom_palette_active:
		if shifted < 0.5:
			return primary_col.lerp(palette_secondary, shifted * 2.0)
		return palette_secondary.lerp(palette_tertiary, (shifted - 0.5) * 2.0)
	var col_cyan := primary_col.lerp(Color(0.06, 0.94, 1.0), 0.52)
	var col_blue := Color(0.18, 0.46, 1.0)
	var col_violet := Color(0.60, 0.20, 1.0)
	var col_magenta := Color(1.0, 0.18, 0.84)
	if shifted < 0.34:
		return col_cyan.lerp(col_blue, shifted / 0.34)
	elif shifted < 0.68:
		return col_blue.lerp(col_violet, (shifted - 0.34) / 0.34)
	return col_violet.lerp(col_magenta, (shifted - 0.68) / 0.32)


func _draw() -> void:
	if size.x < 20.0 or size.y < 20.0:
		return

	var w := size.x
	var h := size.y

	var primary_col := accent_color
	if beat_mode and beat_engine != null and not custom_palette_active:
		primary_col = primary_col.lerp(beat_engine.get_pattern_accent(), 0.55)
	var sec_col := palette_secondary if custom_palette_active else Color(0.48, 0.20, 1.0)
	var ter_col := palette_tertiary if custom_palette_active else Color(0.94, 0.18, 0.86)

	var kick_e := beat_engine.kick_env if (beat_engine != null and beat_engine.playing) else 0.0
	var echo_pulse := clampf((_smooth_echo_l + _smooth_echo_r) * 1.4, 0.0, 1.0)
	var space_env := 1.0 if (synth_engine != null and synth_engine.macro_space) else 0.0
	var reverb_amt := synth_engine.reverb_mix if synth_engine != null else 0.3
	var master_dyn := maxf(_master_peak_l, _master_peak_r)

	# Horizon line sits in the lower-middle of the performance playfield; tilt & sidechain gently sculpt it
	var base_horizon_y := h * (0.65 - _smooth_tilt_y * 0.060 + _smooth_sc_gr * 0.018)
	var tilt_slope := (_smooth_tilt_x * 0.070 + _smooth_lfo_pan * 0.018) * h
	var max_bar_h := h * (0.41 + _smooth_tilt_y * 0.05 + space_env * 0.05 + master_dyn * 0.04)

	# 1. Atmospheric Reactive Nebula Glow (2 balanced radial blooms to minimize mobile GPU overdraw)
	if _glow_tex != null:
		var cx := w * (0.5 + _smooth_tilt_x * 0.14 + _smooth_lfo_pan * 0.08)
		var cy := base_horizon_y - h * 0.08
		var bloom_r := maxf(w, h) * (0.32 + 0.07 * _smooth_space_bloom + (_smooth_sub + _smooth_bass) * 0.13 + kick_e * 0.09 + reverb_amt * 0.08 * _smooth_space_bloom)

		var r_c := bloom_r * 0.82
		var cyan_aura := Color(primary_col.r, primary_col.g, primary_col.b, 0.10 + _smooth_energy * 0.15 + _smooth_sub * 0.08 + kick_e * 0.07)
		draw_texture_rect(_glow_tex, Rect2(cx - w * 0.18 - r_c, cy - r_c, r_c * 2.0, r_c * 2.0), false, cyan_aura)

		var r_m := bloom_r * 0.76
		var mag_c := ter_col.lerp(_smooth_space_tint, 0.18 if custom_palette_active else 0.35)
		var mag_aura := Color(mag_c.r, mag_c.g, mag_c.b, 0.08 + _smooth_high * 0.16 + echo_pulse * 0.14 + space_env * 0.08)
		draw_texture_rect(_glow_tex, Rect2(cx + w * 0.18 - r_m, cy - h * 0.03 - r_m, r_m * 2.0, r_m * 2.0), false, mag_aura)

		# Resonant Filter Cutoff Peak Flare when resonance is dialed up
		if _smooth_res > 0.22 and _smooth_energy > 0.03:
			var fc := clampf(48.0 * pow(2.0, _smooth_filter_norm * 7.65), MIN_FREQ, MAX_FREQ)
			var fc_norm := clampf((log(fc) - _log_min_freq) * _inv_log_span, 0.0, 1.0)
			var fx := 26.0 + fc_norm * maxf(w - 52.0, 40.0)
			var fy := base_horizon_y + (fc_norm - 0.5) * 2.0 * tilt_slope - max_bar_h * (0.28 + _smooth_energy * 0.42)
			var res_r := 52.0 + _smooth_res * 88.0 + _smooth_energy * 45.0
			var res_col := _band_color(fc_norm, primary_col).lerp(Color(1.0, 0.95, 1.0), 0.35)
			res_col.a = clampf((_smooth_res - 0.20) * (0.14 + _smooth_energy * 0.26), 0.0, 0.34)
			draw_texture_rect(_glow_tex, Rect2(fx - res_r, fy - res_r, res_r * 2.0, res_r * 2.0), false, res_col)

	var show_spectrum := (viz_mode == VizMode.SPECTRUM or viz_mode == VizMode.DUAL)
	var show_scope := (viz_mode == VizMode.OSCILLOSCOPE or viz_mode == VizMode.DUAL)
	var spec_alpha_mul := 0.42 if viz_mode == VizMode.DUAL else 1.0

	if show_spectrum:
		# 2. Compute Bar Geometry & Smooth Vector Crest Polylines
		var pad_x := 26.0
		var usable_w := maxf(w - pad_x * 2.0, 40.0)
		var step_x := usable_w / float(NUM_BANDS)
		var bar_w := maxf(step_x * 0.54, 2.5)
		var inv_nb_m1 := 1.0 / float(NUM_BANDS - 1)

		var spread_mul := clampf(_smooth_space_bloom, 0.65, 1.55)
		var echo_shift_1 := (-15.0 * spread_mul - _smooth_echo_l * 24.0) + _smooth_tilt_x * 16.0 + _smooth_lfo_pan * 14.0
		var echo_shift_2 := (17.0 * spread_mul + _smooth_echo_r * 28.0) - _smooth_tilt_x * 16.0 - _smooth_lfo_pan * 14.0

		for i in range(NUM_BANDS):
			var t := float(i) * inv_nb_m1
			var x := pad_x + (float(i) + 0.5) * step_x
			var hy := base_horizon_y + (t - 0.5) * 2.0 * tilt_slope
			var vib_wave := sin(_shimmer_phase + t * TAU * 3.0) * _smooth_vib * 9.0

			var bh := _bands[i] * max_bar_h
			_crest_pts[i] = Vector2(x, hy - bh + vib_wave)

			var eh1 := _echo1_bands[i] * max_bar_h * 0.92
			var eh2 := _echo2_bands[i] * max_bar_h * 0.80
			_echo1_pts[i] = Vector2(clampf(x + echo_shift_1, 0.0, w), hy - eh1 - 4.0)
			_echo2_pts[i] = Vector2(clampf(x + echo_shift_2, 0.0, w), hy - eh2 - 10.0)

		# Build 2x-oversampled Catmull-Rom smooth vector neon curve for liquid high-FPS contour
		var out_idx := 0
		for i in range(NUM_BANDS - 1):
			var p0 := _crest_pts[maxi(i - 1, 0)]
			var p1 := _crest_pts[i]
			var p2 := _crest_pts[i + 1]
			var p3 := _crest_pts[mini(i + 2, NUM_BANDS - 1)]
			_smooth_crest_pts[out_idx] = p1
			out_idx += 1
			var mid_pt := (p1 + p2) * 0.5625 - (p0 + p3) * 0.0625
			_smooth_crest_pts[out_idx] = mid_pt
			out_idx += 1
		_smooth_crest_pts[out_idx] = _crest_pts[NUM_BANDS - 1]

		# 3. Echo / Spatial Delay Tail Ghost Spectrum Ribbons (behind live bars)
		var has_echo_vis := synth_engine != null and (synth_engine.echo_enabled or synth_engine.macro_space or echo_pulse > 0.01 or (reverb_amt > 0.15 and _smooth_space_tail > 0.95))
		if has_echo_vis:
			var tail_vis := clampf(_smooth_space_tail, 0.70, 1.45)
			var e2_alpha := clampf((0.09 + echo_pulse * 0.22 + space_env * 0.10) * tail_vis, 0.0, 0.52) * spec_alpha_mul
			var e1_alpha := clampf((0.14 + echo_pulse * 0.30 + space_env * 0.12) * tail_vis, 0.0, 0.66) * spec_alpha_mul
			var tap2_col := sec_col.lerp(_smooth_space_tint, 0.20 if custom_palette_active else 0.45)
			var tap1_col := ter_col.lerp(_smooth_space_tint, 0.20 if custom_palette_active else 0.40)
			draw_polyline(_echo2_pts, Color(tap2_col.r, tap2_col.g, tap2_col.b, e2_alpha * 0.42), 9.0, true)
			draw_polyline(_echo2_pts, Color(lerpf(tap2_col.r, 1.0, 0.25), lerpf(tap2_col.g, 1.0, 0.25), lerpf(tap2_col.b, 1.0, 0.25), e2_alpha), 2.0, true)
			draw_polyline(_echo1_pts, Color(tap1_col.r, tap1_col.g, tap1_col.b, e1_alpha * 0.40), 10.0, true)
			draw_polyline(_echo1_pts, Color(lerpf(tap1_col.r, 1.0, 0.30), lerpf(tap1_col.g, 1.0, 0.30), lerpf(tap1_col.b, 1.0, 0.30), e1_alpha), 2.4, true)

		# 4. Glowing 48-Band Neon Spectrum Bars + Mirrored Floor Reflection + Floating Peak Caps
		for i in range(NUM_BANDS):
			var val := _bands[i]
			var peak_val := _peaks[i]
			if val < 0.012 and peak_val < 0.04:
				continue
			var t := float(i) * inv_nb_m1
			var cx_bar := pad_x + (float(i) + 0.5) * step_x
			var hy := base_horizon_y + (t - 0.5) * 2.0 * tilt_slope
			var bh := maxf(val * max_bar_h, 2.0)
			var col := _band_color(t, primary_col)

			var x_left := cx_bar - bar_w * 0.5
			var y_top := hy - bh

			if val > 0.05:
				var glow_a := (0.06 + val * 0.18 + _smooth_vib * 0.04) * spec_alpha_mul
				draw_rect(
					Rect2(x_left - bar_w * 0.42, y_top - 3.0, bar_w * 1.84, bh + 5.0),
					Color(col.r, col.g, col.b, glow_a),
					true
				)

			var core_a := (0.14 + val * 0.34) * spec_alpha_mul
			draw_rect(
				Rect2(x_left, y_top, bar_w, bh),
				Color(col.r, col.g, col.b, core_a),
				true
			)

			if val > 0.14:
				var inner_w := maxf(bar_w * 0.30, 1.4)
				draw_rect(
					Rect2(cx_bar - inner_w * 0.5, y_top + 1.0, inner_w, maxf(bh - 2.0, 1.0)),
					Color(lerpf(col.r, 1.0, 0.58), lerpf(col.g, 1.0, 0.58), lerpf(col.b, 1.0, 0.58), val * 0.36 * spec_alpha_mul),
					true
				)

			if val > 0.03:
				var refl_h := bh * 0.34
				draw_rect(
					Rect2(x_left, hy + 2.0, bar_w, refl_h),
					Color(col.r, col.g, col.b, (0.04 + val * 0.12) * spec_alpha_mul),
					true
				)

			if peak_val > 0.04:
				var py := hy - peak_val * max_bar_h - 3.0
				draw_rect(
					Rect2(x_left - 0.8, py, bar_w + 1.6, 2.2),
					Color(lerpf(col.r, 1.0, 0.50), lerpf(col.g, 1.0, 0.50), lerpf(col.b, 1.0, 0.50), (0.30 + peak_val * 0.48) * spec_alpha_mul),
					true
				)

		# 5. Continuous Multi-Pass Smooth Glowing Vector Harmonic Crest Curve
		var crest_outer_col := primary_col.lerp(ter_col, 0.40)
		crest_outer_col.a = (0.11 + _smooth_energy * 0.22 + master_dyn * 0.08) * spec_alpha_mul
		draw_polyline(_smooth_crest_pts, crest_outer_col, 9.5, true)

		var crest_mid_col := primary_col.lerp(sec_col, 0.35)
		crest_mid_col.a = (0.18 + _smooth_energy * 0.30) * spec_alpha_mul
		draw_polyline(_smooth_crest_pts, crest_mid_col, 3.6, true)

		var crest_core_col := Color(0.82, 0.96, 1.0, (0.28 + _smooth_energy * 0.46) * spec_alpha_mul)
		draw_polyline(_smooth_crest_pts, crest_core_col, 1.5, true)

		# 6. Tilted Horizon Baseline Glow + Subtle Log-Frequency Axis Ticks (60Hz / 250Hz / 1kHz / 4kHz)
		var h_left := Vector2(0.0, base_horizon_y - tilt_slope)
		var h_right := Vector2(w, base_horizon_y + tilt_slope)
		draw_line(h_left, h_right, Color(primary_col.r, primary_col.g, primary_col.b, (0.09 + _smooth_energy * 0.15 + master_dyn * 0.06) * spec_alpha_mul), 6.0, true)
		draw_line(h_left, h_right, Color(0.72, 0.94, 1.0, (0.20 + _smooth_energy * 0.22) * spec_alpha_mul), 1.3, true)

		if _font_mono != null:
			for m in range(FREQ_MARKERS.size()):
				var mn := _marker_norms[m]
				var mx := pad_x + mn * usable_w
				var mhy := base_horizon_y + (mn - 0.5) * 2.0 * tilt_slope
				var tick_col := Color(0.65, 0.88, 1.0, (0.24 + _smooth_energy * 0.16) * spec_alpha_mul)
				draw_line(Vector2(mx, mhy - 4.0), Vector2(mx, mhy + 4.0), tick_col, 1.2)
				draw_string(_font_mono, Vector2(mx - 14.0, mhy + 15.0), str(FREQ_MARKERS[m]["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.68, 0.86, 1.0, (0.26 + _smooth_energy * 0.14) * spec_alpha_mul))

	if show_scope:
		_draw_oscilloscope(w, h, primary_col, sec_col, ter_col, master_dyn)

	# 7. Sleek Master Bus Stereo Dynamics Edge Rails (Left & Right live peak meters integrated into the backdrop margins)
	var rail_top := h * 0.22
	var rail_bot := h * 0.72
	var rail_h := maxf(rail_bot - rail_top, 40.0)
	_draw_master_rail(8.0, rail_top, rail_h, _master_peak_l, _master_peak_hold_l, primary_col, _smooth_lim_gr)
	_draw_master_rail(w - 12.0, rail_top, rail_h, _master_peak_r, _master_peak_hold_r, ter_col, _smooth_lim_gr)


func _draw_oscilloscope(w: float, h: float, primary_col: Color, sec_col: Color, ter_col: Color, master_dyn: float) -> void:
	var pad_x := 28.0
	var usable_w := maxf(w - pad_x * 2.0, 40.0)
	var center_y := h * (0.47 - _smooth_tilt_y * 0.045)
	var amp_h := h * (0.26 if viz_mode == VizMode.OSCILLOSCOPE else 0.21)

	# 1. Subtle Oscilloscope Vector Graticule Grid
	var grid_alpha := 0.11 if viz_mode == VizMode.OSCILLOSCOPE else 0.06
	var grid_col := Color(primary_col.r, primary_col.g, primary_col.b, grid_alpha)
	var top_y := center_y - amp_h
	var bot_y := center_y + amp_h
	draw_line(Vector2(pad_x, center_y), Vector2(w - pad_x, center_y), Color(primary_col.r, primary_col.g, primary_col.b, grid_alpha * 1.8), 1.1)
	draw_line(Vector2(pad_x, top_y), Vector2(w - pad_x, top_y), grid_col, 1.0)
	draw_line(Vector2(pad_x, bot_y), Vector2(w - pad_x, bot_y), grid_col, 1.0)
	draw_line(Vector2(pad_x, center_y - amp_h * 0.5), Vector2(w - pad_x, center_y - amp_h * 0.5), grid_col * Color(1, 1, 1, 0.7), 1.0)
	draw_line(Vector2(pad_x, center_y + amp_h * 0.5), Vector2(w - pad_x, center_y + amp_h * 0.5), grid_col * Color(1, 1, 1, 0.7), 1.0)
	for gx in range(9):
		var vx := pad_x + (float(gx) / 8.0) * usable_w
		draw_line(Vector2(vx, top_y), Vector2(vx, bot_y), grid_col * Color(1, 1, 1, 0.75), 1.0)

	# 2. Unwrap SynthEngine circular scope_samples buffer in chronological order
	var n_ring := SynthEngine.SCOPE_SIZE
	var max_abs := 0.0
	if synth_engine != null and synth_engine.scope_samples.size() == n_ring:
		var w_idx := synth_engine.get_scope_write_idx()
		var src := synth_engine.scope_samples
		for i in range(n_ring):
			var s := src[(w_idx + i) & (n_ring - 1)]
			_scope_linear[i] = s
			var a := absf(s)
			if a > max_abs:
				max_abs = a
	else:
		_scope_linear.fill(0.0)

	# 3. Rising Zero-Crossing Trigger Stabilization (locks waveform phase cleanly at 60fps)
	var trigger_idx := 0
	var search_limit := n_ring - SCOPE_DRAW_POINTS - 2
	if max_abs > 0.012:
		var thresh := max_abs * 0.08
		for i in range(1, search_limit):
			if _scope_linear[i - 1] <= 0.0 and _scope_linear[i] > thresh:
				trigger_idx = i
				break

	# Auto-gain gently normalizes quiet tones while preserving overdrive/limiting dynamics
	var target_gain := clampf(0.76 / maxf(max_abs, 0.18), 1.0, 2.4) if max_abs > 0.015 else 1.0
	_scope_smooth_gain = lerpf(_scope_smooth_gain, target_gain, 0.16)

	# Build current normalized oscilloscope trace & screen polyline
	var inv_span := 1.0 / float(SCOPE_DRAW_POINTS - 1)
	var is_idle := max_abs < 0.008
	var energy_boost := clampf(max_abs * 1.4 + master_dyn * 0.5, 0.0, 1.0)
	_scope_afterglow = maxf(_scope_afterglow, energy_boost)
	var glow_energy := maxf(energy_boost, _scope_afterglow * 0.86)
	var mode_alpha := 1.0 if viz_mode == VizMode.OSCILLOSCOPE else 0.88

	for i in range(SCOPE_DRAW_POINTS):
		var t := float(i) * inv_span
		var x := pad_x + t * usable_w
		var sample_v := 0.0
		if is_idle:
			# Subtle living idle carrier line before first touch
			var env_edge := sin(t * PI)
			sample_v = sin(_time * 2.6 + t * TAU * 2.5 + _smooth_tilt_x * 2.0) * 0.045 * env_edge
		else:
			sample_v = clampf(_scope_linear[trigger_idx + i] * _scope_smooth_gain, -1.12, 1.12)
		_scope_cur_norm[i] = sample_v
		_scope_pts[i] = Vector2(x, center_y - sample_v * amp_h)

	# 4. Multi-Frame CRT Phosphor Persistence Ghost Trails (oldest -> newest, resize-safe projection)
	if _scope_trail_filled > 0:
		var count := _scope_trail_filled
		var oldest_slot := posmod(_scope_trail_write - count, SCOPE_TRAIL_FRAMES)
		for step in range(count):
			var slot := (oldest_slot + step) % SCOPE_TRAIL_FRAMES
			var base_off := slot * SCOPE_DRAW_POINTS
			var age_norm := float(step + 1) / float(count)
			var decay := pow(age_norm, 1.85)
			var slot_e := maxf(_scope_trail_energy[slot], glow_energy * 0.38)
			var alpha_scale := (0.048 + slot_e * 0.30) * decay * mode_alpha
			if alpha_scale < 0.006:
				continue

			for i in range(SCOPE_DRAW_POINTS):
				var t := float(i) * inv_span
				_scope_work_pts[i] = Vector2(pad_x + t * usable_w, center_y - _scope_trail_ring[base_off + i] * amp_h)

			# Dual-layer CRT phosphor hue shift through active theme palette (secondary -> tertiary -> primary)
			var trail_col := sec_col.lerp(ter_col, clampf(age_norm * 1.18, 0.0, 1.0))
			if age_norm > 0.60:
				trail_col = trail_col.lerp(primary_col, ((age_norm - 0.60) / 0.40) * 0.58)

			# Wide velvety phosphor afterglow halo on the freshest 3 persistence ghosts
			if step >= count - 3:
				draw_polyline(_scope_work_pts, Color(trail_col.r, trail_col.g, trail_col.b, alpha_scale * 0.38), lerpf(8.0, 13.0, age_norm), true)
			draw_polyline(_scope_work_pts, Color(trail_col.r, trail_col.g, trail_col.b, alpha_scale), lerpf(1.7, 3.8, age_norm), true)

	# 5. Primary Multi-Pass Glowing CRT Neon Oscilloscope Beam
	var outer_col := primary_col.lerp(ter_col, clampf(_smooth_res * 0.45, 0.0, 0.45))
	draw_polyline(_scope_pts, Color(outer_col.r, outer_col.g, outer_col.b, (0.14 + glow_energy * 0.28) * mode_alpha), 15.0, true)
	draw_polyline(_scope_pts, Color(primary_col.r, primary_col.g, primary_col.b, (0.44 + glow_energy * 0.44) * mode_alpha), 4.6, true)
	var core_col := primary_col.lerp(Color(1.0, 1.0, 1.0), 0.78)
	draw_polyline(_scope_pts, Color(core_col.r, core_col.g, core_col.b, (0.58 + glow_energy * 0.40) * mode_alpha), 1.9, true)

	# Capture normalized waveform snapshot into phosphor ring buffer at steady ~60Hz cadence
	if _scope_trail_filled == 0 or _scope_trail_accum >= SCOPE_TRAIL_INTERVAL:
		if _scope_trail_accum >= SCOPE_TRAIL_INTERVAL:
			_scope_trail_accum -= SCOPE_TRAIL_INTERVAL
		var dst_off := _scope_trail_write * SCOPE_DRAW_POINTS
		for i in range(SCOPE_DRAW_POINTS):
			_scope_trail_ring[dst_off + i] = _scope_cur_norm[i]
		_scope_trail_energy[_scope_trail_write] = glow_energy
		_scope_trail_write = (_scope_trail_write + 1) % SCOPE_TRAIL_FRAMES
		if _scope_trail_filled < SCOPE_TRAIL_FRAMES:
			_scope_trail_filled += 1

	# 6. Subtle Oscilloscope HUD Stamp (Waveform + Filter + Drive telemetry)
	if _font_mono != null and synth_engine != null and viz_mode == VizMode.OSCILLOSCOPE:
		var wf_name: String = SynthPresets.WAVEFORM_NAMES[clampi(synth_engine.waveform, 0, SynthPresets.WAVEFORM_NAMES.size() - 1)]
		var f_name: String = SynthPresets.FILTER_NAMES[clampi(synth_engine.filter_mode, 0, SynthPresets.FILTER_NAMES.size() - 1)]
		var stamp := "SCOPE · %s · %s %d%% · DRV %d%%" % [
			wf_name,
			f_name,
			int(round(_smooth_filter_norm * 100.0)),
			int(round(synth_engine.overdrive * 100.0)),
		]
		draw_string(_font_mono, Vector2(pad_x + 6.0, top_y - 6.0), stamp, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(primary_col.r, primary_col.g, primary_col.b, 0.48))


func _draw_master_rail(x: float, y_top: float, rail_h: float, level: float, peak_hold: float, col: Color, lim_gr: float) -> void:
	# Subtle dark track
	draw_rect(Rect2(x, y_top, 4.0, rail_h), Color(0.18, 0.26, 0.42, 0.16), true)
	var fill_h := clampf(level, 0.0, 1.0) * rail_h
	if fill_h > 1.5:
		var y_fill := y_top + rail_h - fill_h
		var dyn_col := col.lerp(Color(1.0, 0.36, 0.50), clampf(lim_gr * 1.8, 0.0, 1.0))
		draw_rect(Rect2(x - 2.0, y_fill - 2.0, 8.0, fill_h + 4.0), Color(dyn_col.r, dyn_col.g, dyn_col.b, 0.12 + level * 0.18), true)
		draw_rect(Rect2(x, y_fill, 4.0, fill_h), Color(dyn_col.r, dyn_col.g, dyn_col.b, 0.26 + level * 0.48), true)
	if peak_hold > 0.04:
		var py := y_top + rail_h - clampf(peak_hold, 0.0, 1.0) * rail_h
		draw_rect(Rect2(x - 1.0, py - 1.0, 6.0, 2.2), Color(1.0, 0.96, 1.0, 0.35 + peak_hold * 0.50), true)
