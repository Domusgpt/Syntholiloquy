class_name GenerativeParticleVisualizer
extends Control

enum GenMode {
	NEBULA = 0,
	VORTEX = 1,
	STARBURST = 2,
	OFF = 3,
}

const MODE_NAMES := ["NEBULA", "VORTEX", "BURST", "OFF"]
const MODE_LABELS := ["Nebula Swirl", "Vortex Pulse", "Starburst", "Off"]

const AMBIENT_COUNT := 72
const BURST_COUNT := 64
const WAVE_COUNT := 6

@export var gen_mode: int = GenMode.NEBULA

var spectrum_viz: SpectrumVisualizer
var synth_engine: SynthEngine
var beat_engine: BeatEngine
var gyro_controller: GyroController

var primary_color: Color = Color(0.10, 0.92, 1.0)
var secondary_color: Color = Color(0.24, 0.52, 1.0)
var tertiary_color: Color = Color(0.95, 0.22, 0.88)

# Pre-allocated SoA buffers for persistent ambient generative particles (zero per-frame allocations)
var _amb_angle := PackedFloat32Array()
var _amb_radius := PackedFloat32Array()       # normalized 0.0 .. 1.0 of min(w, h) * 0.5
var _amb_base_radius := PackedFloat32Array()
var _amb_ang_vel := PackedFloat32Array()
var _amb_size := PackedFloat32Array()
var _amb_phase := PackedFloat32Array()
var _amb_band := PackedInt32Array()           # 0 = bass/sub, 1 = mid, 2 = high
var _amb_arm := PackedInt32Array()
var _amb_pos := PackedVector2Array()
var _amb_prev_pos := PackedVector2Array()
var _amb_energy := PackedFloat32Array()

# Pre-allocated ring-buffer pool for note-attack & drum-hit burst particles
var _b_pos := PackedVector2Array()
var _b_vel := PackedVector2Array()
var _b_life := PackedFloat32Array()
var _b_max_life := PackedFloat32Array()
var _b_size := PackedFloat32Array()
var _b_hue_t := PackedFloat32Array()
var _b_swirl := PackedFloat32Array()
var _b_write_idx: int = 0

# Pre-allocated pool for expanding neon shockwave rings on note/drum hits
var _w_center := PackedVector2Array()
var _w_radius := PackedFloat32Array()
var _w_max_radius := PackedFloat32Array()
var _w_life := PackedFloat32Array()
var _w_max_life := PackedFloat32Array()
var _w_hue_t := PackedFloat32Array()
var _w_width := PackedFloat32Array()
var _w_write_idx: int = 0

# Deterministic lightweight RNG for burst scatter
var _rng := RandomNumberGenerator.new()
var _glow_tex: GradientTexture2D
var _time: float = 0.0
var _center: Vector2 = Vector2(640.0, 340.0)
var _field_radius: float = 320.0
var _positions_primed: bool = false

# Smoothed real-time audio telemetry
var _amp_env: float = 0.0
var _peak_pulse: float = 0.0
var _smooth_bass: float = 0.0
var _smooth_mid: float = 0.0
var _smooth_high: float = 0.0
var _pitch_norm: float = 0.38
var _smooth_cutoff: float = 0.55
var _prev_cutoff: float = 0.55
var _smooth_sweep: float = 0.0
var _smooth_res: float = 0.18
var _swirl_kick_impulse: float = 0.0
var _radial_kick_impulse: float = 0.0

var _cur_primary: Color = Color(0.10, 0.92, 1.0)
var _cur_secondary: Color = Color(0.24, 0.52, 1.0)
var _cur_tertiary: Color = Color(0.95, 0.22, 0.88)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 0x4E454F57

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.64, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.52),
		Color(1.0, 1.0, 1.0, 0.12),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_glow_tex = GradientTexture2D.new()
	_glow_tex.gradient = grad
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(1.0, 0.5)
	_glow_tex.width = 32
	_glow_tex.height = 32

	_amb_angle.resize(AMBIENT_COUNT)
	_amb_radius.resize(AMBIENT_COUNT)
	_amb_base_radius.resize(AMBIENT_COUNT)
	_amb_ang_vel.resize(AMBIENT_COUNT)
	_amb_size.resize(AMBIENT_COUNT)
	_amb_phase.resize(AMBIENT_COUNT)
	_amb_band.resize(AMBIENT_COUNT)
	_amb_arm.resize(AMBIENT_COUNT)
	_amb_pos.resize(AMBIENT_COUNT)
	_amb_prev_pos.resize(AMBIENT_COUNT)
	_amb_energy.resize(AMBIENT_COUNT)

	_b_pos.resize(BURST_COUNT)
	_b_vel.resize(BURST_COUNT)
	_b_life.resize(BURST_COUNT)
	_b_life.fill(0.0)
	_b_max_life.resize(BURST_COUNT)
	_b_max_life.fill(1.0)
	_b_size.resize(BURST_COUNT)
	_b_hue_t.resize(BURST_COUNT)
	_b_swirl.resize(BURST_COUNT)

	_w_center.resize(WAVE_COUNT)
	_w_radius.resize(WAVE_COUNT)
	_w_max_radius.resize(WAVE_COUNT)
	_w_life.resize(WAVE_COUNT)
	_w_life.fill(0.0)
	_w_max_life.resize(WAVE_COUNT)
	_w_max_life.fill(1.0)
	_w_hue_t.resize(WAVE_COUNT)
	_w_width.resize(WAVE_COUNT)

	_seed_ambient_particles()
	visible = (gen_mode != GenMode.OFF)


func set_palette(primary: Color, secondary: Color, tertiary: Color) -> void:
	primary_color = primary
	secondary_color = secondary
	tertiary_color = tertiary


func set_gen_mode(mode: int) -> void:
	gen_mode = clampi(mode, 0, MODE_NAMES.size() - 1)
	visible = (gen_mode != GenMode.OFF)
	if visible:
		_positions_primed = false
		queue_redraw()


func _seed_ambient_particles() -> void:
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.seed = 0x91A7C3E5
	for i in range(AMBIENT_COUNT):
		var band := 0 if i < 20 else (1 if i < 48 else 2)
		var arm := i % 3
		var t_in_band := float(i) / float(AMBIENT_COUNT)
		_amb_band[i] = band
		_amb_arm[i] = arm
		var base_r: float
		if band == 0:
			base_r = seed_rng.randf_range(0.14, 0.36)
		elif band == 1:
			base_r = seed_rng.randf_range(0.34, 0.70)
		else:
			base_r = seed_rng.randf_range(0.62, 1.06)
		_amb_base_radius[i] = base_r
		_amb_radius[i] = base_r
		_amb_angle[i] = (float(arm) * TAU / 3.0) + base_r * 3.1 + seed_rng.randf_range(-0.42, 0.42) + t_in_band * 0.4
		var dir_sign := 1.0 if (band != 1 or (i & 1) == 0) else -0.78
		_amb_ang_vel[i] = dir_sign * seed_rng.randf_range(0.24, 0.62)
		if band == 0:
			_amb_size[i] = seed_rng.randf_range(5.2, 8.6)
		elif band == 1:
			_amb_size[i] = seed_rng.randf_range(3.6, 6.2)
		else:
			_amb_size[i] = seed_rng.randf_range(2.2, 4.2)
		_amb_phase[i] = seed_rng.randf_range(0.0, TAU)
		_amb_energy[i] = 0.0
		_amb_pos[i] = _center
		_amb_prev_pos[i] = _center


func on_note_attack(midi: float, velocity: float, norm_x: float, norm_y: float) -> void:
	if gen_mode == GenMode.OFF or size.x < 20.0 or size.y < 20.0:
		return
	var vel := clampf(velocity, 0.20, 1.20)
	var hue_t := clampf((midi - 36.0) / 48.0, 0.0, 1.0)
	var play_top := 64.0
	var play_bot := maxf(size.y - 120.0, play_top + 80.0)
	var origin: Vector2
	if gen_mode == GenMode.STARBURST:
		# Starburst erupts from focal core biased subtly toward note X/Y
		var nx_off := (clampf(norm_x, 0.0, 1.0) - 0.5) * size.x * 0.24
		var ny_off := (clampf(norm_y, 0.0, 1.0) - 0.5) * (play_bot - play_top) * 0.24
		origin = _center + Vector2(nx_off, ny_off)
	elif gen_mode == GenMode.VORTEX:
		var ang := clampf(norm_x, 0.0, 1.0) * TAU + _time * 0.9
		var r := _field_radius * lerpf(0.22, 0.72, clampf(1.0 - norm_y, 0.0, 1.0))
		origin = _center + Vector2(cos(ang) * r * 1.18, sin(ang) * r * 0.78)
	else:
		origin = Vector2(
			lerpf(42.0, size.x - 42.0, clampf(norm_x, 0.0, 1.0)),
			lerpf(play_top + 20.0, play_bot - 20.0, clampf(norm_y, 0.0, 1.0))
		)

	var count := clampi(int(round(6.0 + vel * 6.0)), 6, 12)
	var base_spd := (115.0 + vel * 155.0) * (1.35 if gen_mode == GenMode.STARBURST else 1.0)
	var swirl_val := (1.8 if gen_mode == GenMode.VORTEX else (0.95 if gen_mode == GenMode.NEBULA else 0.25)) * (1.0 if hue_t >= 0.5 else -1.0)
	_spawn_burst(origin, count, base_spd, hue_t, swirl_val, 0.55 + vel * 0.42, 3.4 + vel * 3.0)
	_spawn_wave(origin, (70.0 + vel * 115.0) * (1.25 if gen_mode == GenMode.STARBURST else 1.0), hue_t, 0.46 + vel * 0.26, 2.2 + vel * 1.4)

	_swirl_kick_impulse = clampf(_swirl_kick_impulse + 0.35 + vel * 0.45, 0.0, 1.8)
	_radial_kick_impulse = clampf(_radial_kick_impulse + 0.22 + vel * 0.30, 0.0, 1.4)


func on_drum_hit(drum_id: String, velocity: float) -> void:
	if gen_mode == GenMode.OFF or size.x < 20.0 or size.y < 20.0:
		return
	var vel := clampf(velocity, 0.25, 1.25)
	if drum_id == "kick":
		var count := clampi(int(round(8.0 + vel * 6.0)), 8, 14)
		_spawn_burst(_center, count, 140.0 + vel * 180.0, 0.06, 0.65, 0.62 + vel * 0.32, 4.6 + vel * 3.4)
		_spawn_wave(_center, _field_radius * (0.68 + vel * 0.42), 0.05, 0.54 + vel * 0.22, 3.2 + vel * 1.8)
		_radial_kick_impulse = clampf(_radial_kick_impulse + 0.70 + vel * 0.65, 0.0, 2.0)
		_swirl_kick_impulse = clampf(_swirl_kick_impulse + 0.30 + vel * 0.35, 0.0, 1.8)
	elif drum_id == "snare" or drum_id == "clap":
		var count := clampi(int(round(7.0 + vel * 5.0)), 7, 12)
		var offset := Vector2(_rng.randf_range(-40.0, 40.0), _rng.randf_range(-24.0, 24.0))
		_spawn_burst(_center + offset, count, 175.0 + vel * 195.0, 0.92, -1.35, 0.44 + vel * 0.26, 3.2 + vel * 2.4)
		_spawn_wave(_center + offset, _field_radius * (0.48 + vel * 0.30), 0.90, 0.38 + vel * 0.18, 2.0 + vel * 1.2)
		_swirl_kick_impulse = clampf(_swirl_kick_impulse + 0.55 + vel * 0.45, 0.0, 1.8)
	else:
		# hat / rim / perc -> crisp outer-rim high-frequency sparks
		var count := clampi(int(round(3.0 + vel * 3.0)), 3, 6)
		var rim_ang := _rng.randf_range(0.0, TAU)
		var rim_r := _field_radius * _rng.randf_range(0.55, 0.92)
		var rim_pt := _center + Vector2(cos(rim_ang) * rim_r * 1.22, sin(rim_ang) * rim_r * 0.72)
		_spawn_burst(rim_pt, count, 120.0 + vel * 130.0, 0.68, 1.9, 0.30 + vel * 0.18, 2.2 + vel * 1.6)


func _spawn_burst(origin: Vector2, count: int, speed: float, hue_t: float, swirl: float, max_life: float, base_sz: float) -> void:
	var angle_step := TAU / float(maxi(count, 1))
	var base_ang := _rng.randf_range(0.0, TAU)
	for i in range(count):
		var idx := _b_write_idx
		_b_write_idx = (_b_write_idx + 1) % BURST_COUNT
		var ang := base_ang + float(i) * angle_step + _rng.randf_range(-0.22, 0.22)
		var spd := speed * _rng.randf_range(0.55, 1.28)
		_b_pos[idx] = origin + Vector2(cos(ang), sin(ang)) * _rng.randf_range(2.0, 10.0)
		_b_vel[idx] = Vector2(cos(ang), sin(ang)) * spd
		var life := max_life * _rng.randf_range(0.72, 1.18)
		_b_life[idx] = life
		_b_max_life[idx] = life
		_b_size[idx] = base_sz * _rng.randf_range(0.68, 1.32)
		_b_hue_t[idx] = clampf(hue_t + _rng.randf_range(-0.14, 0.14), 0.0, 1.0)
		_b_swirl[idx] = swirl * _rng.randf_range(0.75, 1.35)


func _spawn_wave(origin: Vector2, max_r: float, hue_t: float, max_life: float, line_w: float) -> void:
	var idx := _w_write_idx
	_w_write_idx = (_w_write_idx + 1) % WAVE_COUNT
	_w_center[idx] = origin
	_w_radius[idx] = 8.0
	_w_max_radius[idx] = maxf(max_r, 36.0)
	_w_life[idx] = max_life
	_w_max_life[idx] = max_life
	_w_hue_t[idx] = clampf(hue_t, 0.0, 1.0)
	_w_width[idx] = line_w


func _palette_color(t: float, energy: float = 0.0) -> Color:
	var u := clampf(t, 0.0, 1.0)
	var col: Color
	if u < 0.5:
		col = _cur_primary.lerp(_cur_secondary, u * 2.0)
	else:
		col = _cur_secondary.lerp(_cur_tertiary, (u - 0.5) * 2.0)
	if energy > 0.35:
		var hot := clampf((energy - 0.35) * 0.55, 0.0, 0.42)
		col = col.lerp(Color(0.96, 0.99, 1.0), hot)
	return col


func _process(delta: float) -> void:
	if gen_mode == GenMode.OFF:
		return
	if size.x < 20.0 or size.y < 20.0:
		return

	var dt := minf(delta, 0.05)
	_time += dt

	# Smooth palette transitions
	var col_lerp := clampf(dt * 6.5, 0.0, 1.0)
	_cur_primary = _cur_primary.lerp(primary_color, col_lerp)
	_cur_secondary = _cur_secondary.lerp(secondary_color, col_lerp)
	_cur_tertiary = _cur_tertiary.lerp(tertiary_color, col_lerp)

	# 1. Sample Real-Time Audio Telemetry (Amplitude RMS/Peak, Frequency Bands, Pitch, Filter Cutoff/Sweep)
	var raw_bass := 0.0
	var raw_mid := 0.0
	var raw_high := 0.0
	var spec_dyn := 0.0
	var spec_total := 0.0
	if spectrum_viz != null:
		raw_bass = clampf(spectrum_viz.energy_sub * 0.65 + spectrum_viz.energy_bass * 0.60, 0.0, 1.25)
		raw_mid = clampf(spectrum_viz.energy_mid * 1.18, 0.0, 1.25)
		raw_high = clampf(spectrum_viz.energy_high * 1.32, 0.0, 1.25)
		spec_dyn = spectrum_viz.master_dynamics
		spec_total = spectrum_viz.energy_total

	var synth_rms := synth_engine.rms_level if synth_engine != null else 0.0
	var synth_peak := synth_engine.output_peak_lin if synth_engine != null else 0.0
	var beat_rms := beat_engine.rms_level if (beat_engine != null and beat_engine.playing) else 0.0
	var kick_env := beat_engine.kick_env if (beat_engine != null and beat_engine.playing) else 0.0

	var raw_amp := clampf(maxf(maxf(synth_rms * 2.6, beat_rms * 2.4), maxf(spec_total * 1.45, spec_dyn * 0.92)), 0.0, 1.25)
	var raw_peak := clampf(maxf(synth_peak * 1.25, maxf(kick_env * 0.95, spec_dyn)), 0.0, 1.35)

	var atk_fast := clampf(dt * 24.0, 0.0, 1.0)
	var rel_med := clampf(dt * 7.5, 0.0, 1.0)
	_amp_env = lerpf(_amp_env, raw_amp, atk_fast if raw_amp > _amp_env else rel_med)
	_peak_pulse = lerpf(_peak_pulse, raw_peak, clampf(dt * 30.0, 0.0, 1.0) if raw_peak > _peak_pulse else clampf(dt * 9.5, 0.0, 1.0))

	var b_lerp := clampf(dt * 15.0, 0.0, 1.0)
	_smooth_bass = lerpf(_smooth_bass, maxf(raw_bass, kick_env * 0.90), b_lerp)
	_smooth_mid = lerpf(_smooth_mid, raw_mid, b_lerp)
	_smooth_high = lerpf(_smooth_high, raw_high, b_lerp)

	# Pitch telemetry (logarithmic 55 Hz .. 2200 Hz -> 0.0 .. 1.0)
	var target_pitch := _pitch_norm
	if synth_engine != null and synth_engine.primary_freq > 24.0 and synth_engine.active_voice_count > 0:
		var bend_factor := pow(2.0, (synth_engine.mod_pitch_bend + synth_engine.lfo_pitch_mod_live) / 12.0)
		var pf := clampf(synth_engine.primary_freq * bend_factor, 55.0, 2200.0)
		target_pitch = clampf(log(pf / 55.0) / log(2200.0 / 55.0), 0.0, 1.0)
	else:
		# Drift gently toward neutral pitch when idle
		target_pitch = lerpf(_pitch_norm, 0.36, clampf(dt * 1.8, 0.0, 1.0))
	_pitch_norm = lerpf(_pitch_norm, target_pitch, clampf(dt * 12.0, 0.0, 1.0))

	# Filter cutoff, resonance, and real-time sweep velocity
	var live_cut := synth_engine.effective_filter_cutoff_live if synth_engine != null else 0.55
	var live_res := synth_engine.effective_res_live if synth_engine != null else 0.18
	var res_sweep := absf(synth_engine.res_sweep_value) if (synth_engine != null and synth_engine.res_sweep_enabled) else 0.0
	var lfo_cut := absf(synth_engine.lfo_cutoff_mod_live) if synth_engine != null else 0.0

	var cut_vel := absf(live_cut - _prev_cutoff) / maxf(dt, 0.008)
	_prev_cutoff = live_cut
	var raw_sweep := clampf(cut_vel * 0.42 + lfo_cut * 1.35 + res_sweep * 0.75, 0.0, 1.6)
	_smooth_cutoff = lerpf(_smooth_cutoff, clampf(live_cut, 0.02, 0.98), clampf(dt * 14.0, 0.0, 1.0))
	_smooth_res = lerpf(_smooth_res, clampf(live_res, 0.0, 1.0), clampf(dt * 12.0, 0.0, 1.0))
	_smooth_sweep = lerpf(_smooth_sweep, raw_sweep, clampf(dt * 18.0, 0.0, 1.0) if raw_sweep > _smooth_sweep else clampf(dt * 5.2, 0.0, 1.0))

	_swirl_kick_impulse = maxf(0.0, _swirl_kick_impulse - dt * 2.6)
	_radial_kick_impulse = maxf(0.0, _radial_kick_impulse - dt * 3.4)

	# Focal center (gently shifted by gyro tilt and LFO pan, centered in the playfield region)
	var tilt_x := gyro_controller.tilt_x if (gyro_controller != null and gyro_controller.enabled) else 0.0
	var tilt_y := gyro_controller.tilt_y if (gyro_controller != null and gyro_controller.enabled) else 0.0
	var lfo_pan := synth_engine.lfo_pan_mod_live if synth_engine != null else 0.0
	_center = Vector2(
		size.x * (0.50 + tilt_x * 0.10 + lfo_pan * 0.05),
		size.y * (0.46 + tilt_y * 0.07)
	)
	_field_radius = minf(size.x * 0.44, size.y * 0.44)
	var aspect_x := clampf((size.x * 0.44) / maxf(_field_radius, 1.0), 1.0, 1.55)
	var aspect_y := 0.84

	# Angular velocity multiplier driven by pitch, mid-high frequencies, and filter cutoff/sweep
	var swirl_drive := 0.48 + _pitch_norm * 1.25 + (_smooth_mid * 0.85 + _smooth_high * 1.15) \
		+ _smooth_cutoff * 0.65 + _smooth_sweep * 1.45 + _swirl_kick_impulse * 0.95
	var cut_scale := lerpf(0.74, 1.24, _smooth_cutoff)
	var pulse_scale := 1.0 + _amp_env * 0.24 + _peak_pulse * 0.14 + _radial_kick_impulse * 0.16
	var e_lerp := clampf(dt * 12.0, 0.0, 1.0)

	# 2. Update Ambient Generative Particle Field
	for i in range(AMBIENT_COUNT):
		var band := _amb_band[i]
		var ph := _amb_phase[i]
		var band_e := _smooth_bass if band == 0 else (_smooth_mid if band == 1 else _smooth_high)
		var total_e := clampf(band_e * 0.72 + _amp_env * 0.45 + _smooth_sweep * 0.25, 0.0, 1.35)
		_amb_energy[i] = lerpf(_amb_energy[i], total_e, e_lerp)

		var prev_p := _amb_pos[i]
		var new_p: Vector2

		if gen_mode == GenMode.NEBULA:
			# Multi-arm cosmic nebula swirl: angular speed scales with pitch, mid-high & filter sweep
			var w_vel := _amb_ang_vel[i] * swirl_drive * (1.22 if band == 2 else (1.0 if band == 1 else 0.78))
			var ang := _amb_angle[i] + w_vel * dt
			_amb_angle[i] = ang
			var breath := sin(_time * (1.4 + _smooth_cutoff * 1.8) + ph) * (0.045 + _smooth_res * 0.055)
			var target_r := _amb_base_radius[i] * cut_scale * pulse_scale + breath + band_e * 0.12
			var cur_r := lerpf(_amb_radius[i], clampf(target_r, 0.08, 1.38), clampf(dt * 6.5, 0.0, 1.0))
			_amb_radius[i] = cur_r
			var spiral_twist := ang + cur_r * (1.35 + _smooth_sweep * 0.95)
			var rx := cur_r * _field_radius * aspect_x
			var ry := cur_r * _field_radius * aspect_y
			new_p = _center + Vector2(cos(spiral_twist) * rx, sin(spiral_twist) * ry)

		elif gen_mode == GenMode.VORTEX:
			# Concentric harmonic vortex rings: inner bass, mid counter-swirl, outer high halo
			var ring_base := 0.25 if band == 0 else (0.54 if band == 1 else 0.86)
			var dir_mul := 1.0 if band != 1 else -1.15
			var w_vel := dir_mul * (0.55 + _amb_size[i] * 0.06) * swirl_drive * 1.15
			var ang := _amb_angle[i] + w_vel * dt
			_amb_angle[i] = ang
			var harmonic_wave := sin(ang * float(3 + band * 2) + _time * 2.4 + ph) * (0.03 + _smooth_res * 0.065 + band_e * 0.05)
			var target_r := ring_base * lerpf(0.72, 1.22, _smooth_cutoff) * pulse_scale + harmonic_wave
			var cur_r := lerpf(_amb_radius[i], clampf(target_r, 0.10, 1.32), clampf(dt * 9.0, 0.0, 1.0))
			_amb_radius[i] = cur_r
			var rx := cur_r * _field_radius * aspect_x
			var ry := cur_r * _field_radius * aspect_y
			new_p = _center + Vector2(cos(ang) * rx, sin(ang) * ry)

		else:
			# STARBURST: radial outward supernova rays twisting with pitch & filter sweeps
			var radial_spd := (0.24 + _amp_env * 0.68 + band_e * 0.55 + _radial_kick_impulse * 0.45) * lerpf(0.75, 1.38, _smooth_cutoff)
			var cur_r := _amb_radius[i] + radial_spd * dt
			var ang := _amb_angle[i] + (_amb_ang_vel[i] * 0.35 * (0.4 + _pitch_norm + _smooth_sweep * 1.3)) * dt
			if cur_r > 1.32:
				cur_r = _rng.randf_range(0.03, 0.12)
				ang = _rng.randf_range(0.0, TAU)
				prev_p = _center + Vector2(cos(ang) * cur_r * _field_radius * aspect_x, sin(ang) * cur_r * _field_radius * aspect_y)
			_amb_radius[i] = cur_r
			_amb_angle[i] = ang
			var rx := cur_r * _field_radius * aspect_x
			var ry := cur_r * _field_radius * aspect_y
			new_p = _center + Vector2(cos(ang) * rx, sin(ang) * ry)

		_amb_prev_pos[i] = new_p if not _positions_primed else prev_p
		_amb_pos[i] = new_p

	_positions_primed = true

	# 3. Update Pooled Note/Drum Burst Particles
	var b_damp := exp(-dt * 2.1)
	for i in range(BURST_COUNT):
		var life := _b_life[i]
		if life <= 0.0:
			continue
		life -= dt
		_b_life[i] = life
		if life <= 0.0:
			continue
		var v := _b_vel[i]
		# Apply pitch/filter-driven angular swirl torque to burst trails
		var sw := _b_swirl[i] * (0.75 + _pitch_norm * 0.85 + _smooth_sweep * 1.1) * dt
		if absf(sw) > 0.0001:
			var cs := cos(sw)
			var sn := sin(sw)
			v = Vector2(v.x * cs - v.y * sn, v.x * sn + v.y * cs)
		v *= b_damp
		_b_vel[i] = v
		_b_pos[i] += v * dt

	# 4. Update Expanding Shockwave Rings
	for i in range(WAVE_COUNT):
		var life := _w_life[i]
		if life <= 0.0:
			continue
		life -= dt
		_w_life[i] = life
		if life <= 0.0:
			continue
		var prog := 1.0 - (life / maxf(_w_max_life[i], 0.01))
		var eased := 1.0 - pow(1.0 - clampf(prog, 0.0, 1.0), 2.4)
		_w_radius[i] = lerpf(10.0, _w_max_radius[i], eased)

	queue_redraw()


func _draw() -> void:
	if gen_mode == GenMode.OFF or _glow_tex == null:
		return

	# 1. Breathing Generative Core Aura (subtle, stays cleanly behind playfield & UI)
	var core_r := _field_radius * (0.28 + _amp_env * 0.24 + _peak_pulse * 0.12 + _smooth_cutoff * 0.10)
	var core_col := _palette_color(_pitch_norm * 0.55 + _smooth_cutoff * 0.35, _amp_env)
	var aura_a := clampf(0.05 + _amp_env * 0.11 + _peak_pulse * 0.07, 0.04, 0.24)
	draw_texture_rect(
		_glow_tex,
		Rect2(_center.x - core_r, _center.y - core_r, core_r * 2.0, core_r * 2.0),
		false,
		Color(core_col.r, core_col.g, core_col.b, aura_a)
	)

	# 2. Mode-Specific Geometric Guides (Vortex orbital rings or Nebula spiral filaments)
	if gen_mode == GenMode.VORTEX:
		var aspect_x := clampf((size.x * 0.44) / maxf(_field_radius, 1.0), 1.0, 1.55)
		var ring_radii := [0.25, 0.54, 0.86]
		var ring_energies := [_smooth_bass, _smooth_mid, _smooth_high]
		for r_idx in range(3):
			var re := float(ring_energies[r_idx])
			var rr := float(ring_radii[r_idx]) * _field_radius * lerpf(0.72, 1.22, _smooth_cutoff) * (1.0 + _amp_env * 0.22 + _radial_kick_impulse * 0.14)
			var r_col := _palette_color(float(r_idx) * 0.5, re)
			var r_alpha := clampf(0.06 + re * 0.14 + _smooth_res * 0.07, 0.05, 0.26)
			draw_set_transform(_center, 0.0, Vector2(aspect_x, 0.84))
			draw_arc(Vector2.ZERO, rr, 0.0, TAU, 48, Color(r_col.r, r_col.g, r_col.b, r_alpha), 1.4 + re * 1.4, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif gen_mode == GenMode.NEBULA and (_amp_env > 0.06 or _smooth_sweep > 0.12):
		# Subtle glowing filament connectors along spiral arms when audio is active
		var fil_a := clampf(0.04 + _amp_env * 0.11 + _smooth_sweep * 0.06, 0.03, 0.20)
		var fil_col := _cur_primary.lerp(_cur_tertiary, clampf(_pitch_norm, 0.0, 1.0))
		for i in range(0, AMBIENT_COUNT - 3, 2):
			var p0 := _amb_pos[i]
			var p1 := _amb_pos[i + 3]
			if p0.distance_squared_to(p1) < 190.0 * 190.0:
				draw_line(p0, p1, Color(fil_col.r, fil_col.g, fil_col.b, fil_a), 1.0, true)

	# 3. Expanding Note/Drum Shockwave Rings
	for i in range(WAVE_COUNT):
		var life := _w_life[i]
		if life <= 0.0:
			continue
		var norm_l := clampf(life / maxf(_w_max_life[i], 0.01), 0.0, 1.0)
		var col := _palette_color(_w_hue_t[i], norm_l)
		var alpha := norm_l * norm_l * 0.42
		draw_arc(_w_center[i], _w_radius[i], 0.0, TAU, 40, Color(col.r, col.g, col.b, alpha), maxf(1.0, _w_width[i] * norm_l), true)

	# 4. Persistent Ambient Generative Particles (pulse in size/brightness with RMS/peak & band energy)
	var amp_size_mul := 1.0 + _amp_env * 0.65 + _peak_pulse * 0.42
	for i in range(AMBIENT_COUNT):
		var p := _amb_pos[i]
		var prev_p := _amb_prev_pos[i]
		var band := _amb_band[i]
		var e := _amb_energy[i]

		var hue_t := (0.08 if band == 0 else (0.50 if band == 1 else 0.92))
		hue_t = clampf(hue_t + (_pitch_norm - 0.4) * 0.22 + (_smooth_cutoff - 0.5) * 0.14, 0.0, 1.0)
		var col := _palette_color(hue_t, e)

		var r := _amb_size[i] * amp_size_mul * (0.78 + e * 0.68)
		var glow_r := r * (2.4 + e * 1.4 + _peak_pulse * 0.5)
		var glow_a := clampf(0.08 + e * 0.24 + _amp_env * 0.10, 0.06, 0.44)
		var core_a := clampf(0.24 + e * 0.44 + _peak_pulse * 0.18, 0.20, 0.85)

		# Motion streak trail (amplified during fast swirls, filter sweeps, and starburst rays)
		var delta_p := p - prev_p
		var d2 := delta_p.length_squared()
		if d2 > 2.25 and d2 < 24000.0:
			var trail_mul := 3.6 if gen_mode == GenMode.STARBURST else (2.8 if gen_mode == GenMode.VORTEX else 2.4)
			var tail := p - delta_p * (trail_mul + _smooth_sweep * 1.2)
			draw_line(tail, p, Color(col.r, col.g, col.b, glow_a * 0.85), maxf(1.1, r * 0.36), true)

		draw_texture_rect(
			_glow_tex,
			Rect2(p.x - glow_r, p.y - glow_r, glow_r * 2.0, glow_r * 2.0),
			false,
			Color(col.r, col.g, col.b, glow_a)
		)
		var cr := maxf(1.2, r * 0.40)
		draw_circle(p, cr, Color(lerpf(col.r, 1.0, 0.55), lerpf(col.g, 1.0, 0.55), lerpf(col.b, 1.0, 0.55), core_a))

	# 5. Pooled Note-Attack & Drum-Hit Burst Particles
	for i in range(BURST_COUNT):
		var life := _b_life[i]
		if life <= 0.0:
			continue
		var norm_l := clampf(life / maxf(_b_max_life[i], 0.01), 0.0, 1.0)
		var p := _b_pos[i]
		var v := _b_vel[i]
		var col := _palette_color(_b_hue_t[i], norm_l * 0.9)

		var r := _b_size[i] * (0.45 + norm_l * 0.95) * (1.0 + _peak_pulse * 0.30)
		var glow_r := r * 2.7
		var glow_a := norm_l * norm_l * 0.48
		var core_a := norm_l * 0.92

		if v.length_squared() > 900.0:
			var tail := p - v * 0.048
			draw_line(tail, p, Color(col.r, col.g, col.b, glow_a * 0.90), maxf(1.2, r * 0.44), true)

		draw_texture_rect(
			_glow_tex,
			Rect2(p.x - glow_r, p.y - glow_r, glow_r * 2.0, glow_r * 2.0),
			false,
			Color(col.r, col.g, col.b, glow_a)
		)
		draw_circle(p, maxf(1.2, r * 0.42), Color(lerpf(col.r, 1.0, 0.62), lerpf(col.g, 1.0, 0.62), lerpf(col.b, 1.0, 0.62), core_a))
