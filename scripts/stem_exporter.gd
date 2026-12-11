class_name StemExporter
extends Node

signal state_changed
signal export_progress(current_idx: int, total_count: int, status_text: String)

const INTERNAL_SAMPLE_RATE := 24000
const EXPORT_SAMPLE_RATE := 48000     # Exact 2x upsample from 24kHz -> crisp 48kHz stereo WAV
const MAX_CAPTURE_SECONDS := 90.0
const MAX_CAPTURE_FRAMES := int(INTERNAL_SAMPLE_RATE * MAX_CAPTURE_SECONDS)

const STEM_IDS := ["lead", "bass", "drums", "pads"]
const STEM_NAMES := {
	"lead": "SYNTH LEAD",
	"bass": "BASS",
	"drums": "DRUMS",
	"pads": "PADS",
}
const STEM_SUBTITLES := {
	"lead": "Playfield, Theremin, Laser Harp & Arp voices",
	"bass": "Sub-oscillator & low-end bassline layer",
	"drums": "Beat Pad & SEQ percussion lanes",
	"pads": "Drone, 1-Touch Chords & Launch Pad harmonies",
}
const STEM_COLORS := {
	"lead": Color(0.10, 0.92, 1.0),
	"bass": Color(0.42, 0.56, 1.0),
	"drums": Color(1.0, 0.62, 0.16),
	"pads": Color(0.96, 0.28, 0.86),
}

var synth_engine: SynthEngine
var beat_engine: BeatEngine

var capturing: bool = false
var is_exporting: bool = false
var last_export_paths: Array[String] = []
var _export_counter: int = 0

# Interleaved stereo float32 capture buffers at 24kHz: [L0, R0, L1, R1, ...]
var _live_lead := PackedFloat32Array()
var _live_bass := PackedFloat32Array()
var _live_drums := PackedFloat32Array()
var _live_pads := PackedFloat32Array()

var peak_lead: float = 0.0
var peak_bass: float = 0.0
var peak_drums: float = 0.0
var peak_pads: float = 0.0


func start_live_capture() -> void:
	_live_lead.clear()
	_live_bass.clear()
	_live_drums.clear()
	_live_pads.clear()
	peak_lead = 0.0
	peak_bass = 0.0
	peak_drums = 0.0
	peak_pads = 0.0
	capturing = true
	if synth_engine != null:
		synth_engine.stem_capture_active = true
	if beat_engine != null:
		beat_engine.stem_capture_active = true
	state_changed.emit()


func stop_live_capture() -> void:
	if not capturing:
		return
	capturing = false
	if synth_engine != null:
		synth_engine.stem_capture_active = false
	if beat_engine != null:
		beat_engine.stem_capture_active = false
	_align_live_stem_lengths()
	state_changed.emit()


func clear_live_capture() -> void:
	capturing = false
	if synth_engine != null:
		synth_engine.stem_capture_active = false
	if beat_engine != null:
		beat_engine.stem_capture_active = false
	_live_lead.clear()
	_live_bass.clear()
	_live_drums.clear()
	_live_pads.clear()
	peak_lead = 0.0
	peak_bass = 0.0
	peak_drums = 0.0
	peak_pads = 0.0
	state_changed.emit()


func get_live_frame_count() -> int:
	var s_frames := _live_lead.size() >> 1
	var d_frames := _live_drums.size() >> 1
	return maxi(s_frames, d_frames)


func get_live_duration_seconds() -> float:
	return float(get_live_frame_count()) / float(INTERNAL_SAMPLE_RATE)


func has_live_audio() -> bool:
	return get_live_frame_count() >= 1200 and (peak_lead > 0.002 or peak_bass > 0.002 or peak_drums > 0.002 or peak_pads > 0.002)


func get_stem_peak(stem_id: String) -> float:
	match stem_id:
		"lead":
			return peak_lead
		"bass":
			return peak_bass
		"drums":
			return peak_drums
		"pads":
			return peak_pads
	return 0.0


func push_synth_stems(
	lead_l: PackedFloat32Array, lead_r: PackedFloat32Array,
	bass_l: PackedFloat32Array, bass_r: PackedFloat32Array,
	pad_l: PackedFloat32Array, pad_r: PackedFloat32Array,
	num_frames: int
) -> void:
	if not capturing or num_frames <= 0:
		return
	var cur_frames := _live_lead.size() >> 1
	var room := MAX_CAPTURE_FRAMES - cur_frames
	if room <= 0:
		return
	var n := mini(num_frames, room)
	var old_sz := _live_lead.size()
	var new_sz := old_sz + n * 2
	_live_lead.resize(new_sz)
	_live_bass.resize(new_sz)
	_live_pads.resize(new_sz)

	var p_lead := peak_lead
	var p_bass := peak_bass
	var p_pads := peak_pads
	var w := old_sz
	for i in range(n):
		var ll := lead_l[i]
		var lr := lead_r[i]
		_live_lead[w] = ll
		_live_lead[w + 1] = lr
		var al := maxf(absf(ll), absf(lr))
		if al > p_lead:
			p_lead = al

		var bl := bass_l[i]
		var br := bass_r[i]
		_live_bass[w] = bl
		_live_bass[w + 1] = br
		var ab := maxf(absf(bl), absf(br))
		if ab > p_bass:
			p_bass = ab

		var pl := pad_l[i]
		var pr := pad_r[i]
		_live_pads[w] = pl
		_live_pads[w + 1] = pr
		var ap := maxf(absf(pl), absf(pr))
		if ap > p_pads:
			p_pads = ap
		w += 2

	peak_lead = p_lead
	peak_bass = p_bass
	peak_pads = p_pads


func push_synth_silence(num_frames: int) -> void:
	if not capturing or num_frames <= 0:
		return
	var cur_frames := _live_lead.size() >> 1
	var room := MAX_CAPTURE_FRAMES - cur_frames
	if room <= 0:
		return
	var n := mini(num_frames, room)
	var old_sz := _live_lead.size()
	var new_sz := old_sz + n * 2
	_live_lead.resize(new_sz)
	_live_bass.resize(new_sz)
	_live_pads.resize(new_sz)
	for i in range(old_sz, new_sz):
		_live_lead[i] = 0.0
		_live_bass[i] = 0.0
		_live_pads[i] = 0.0


func push_drum_block(buf: PackedVector2Array, num_frames: int) -> void:
	if not capturing or num_frames <= 0:
		return
	var cur_frames := _live_drums.size() >> 1
	var room := MAX_CAPTURE_FRAMES - cur_frames
	if room <= 0:
		return
	var n := mini(num_frames, room)
	var old_sz := _live_drums.size()
	var new_sz := old_sz + n * 2
	_live_drums.resize(new_sz)
	var p_drums := peak_drums
	var w := old_sz
	for i in range(n):
		var v := buf[i]
		_live_drums[w] = v.x
		_live_drums[w + 1] = v.y
		var ad := maxf(absf(v.x), absf(v.y))
		if ad > p_drums:
			p_drums = ad
		w += 2
	peak_drums = p_drums


func push_drum_silence(num_frames: int) -> void:
	if not capturing or num_frames <= 0:
		return
	var cur_frames := _live_drums.size() >> 1
	var room := MAX_CAPTURE_FRAMES - cur_frames
	if room <= 0:
		return
	var n := mini(num_frames, room)
	var old_sz := _live_drums.size()
	var new_sz := old_sz + n * 2
	_live_drums.resize(new_sz)
	for i in range(old_sz, new_sz):
		_live_drums[i] = 0.0


func _align_live_stem_lengths() -> void:
	var target_len := maxi(maxi(_live_lead.size(), _live_bass.size()), maxi(_live_drums.size(), _live_pads.size()))
	if target_len <= 0:
		return
	_pad_float_array(_live_lead, target_len)
	_pad_float_array(_live_bass, target_len)
	_pad_float_array(_live_drums, target_len)
	_pad_float_array(_live_pads, target_len)


static func _pad_float_array(arr: PackedFloat32Array, target_len: int) -> void:
	var old_sz := arr.size()
	if old_sz >= target_len:
		return
	arr.resize(target_len)
	for i in range(old_sz, target_len):
		arr[i] = 0.0


func _get_live_buffer(stem_id: String) -> PackedFloat32Array:
	_align_live_stem_lengths()
	match stem_id:
		"lead":
			return _live_lead
		"bass":
			return _live_bass
		"drums":
			return _live_drums
		"pads":
			return _live_pads
	return PackedFloat32Array()


# ==============================================================================
#  OFFLINE STEP SEQUENCER STEM RENDERER (24kHz Stereo Float32 -> 48kHz WAV)
# ==============================================================================

func render_seq_stem(stem_id: String, step_seq: StepSequencer) -> PackedFloat32Array:
	if step_seq == null:
		return PackedFloat32Array()
	var total_steps := step_seq.get_total_steps()
	var bpm := clampf(beat_engine.bpm if beat_engine != null else 118.0, 60.0, 180.0)
	var swing_val := clampf(beat_engine.swing if beat_engine != null else 0.04, 0.0, 0.35)
	var sr := float(INTERNAL_SAMPLE_RATE)
	var base_step_samples := (60.0 / (bpm * 4.0)) * sr

	# Precompute exact start sample for each step (respecting BeatEngine swing)
	var step_starts := PackedInt32Array()
	step_starts.resize(total_steps + 1)
	var cursor := 0.0
	for s in range(total_steps):
		step_starts[s] = int(round(cursor))
		var swing_scale := (1.0 + swing_val) if (s % 2 == 0) else (1.0 - swing_val)
		cursor += base_step_samples * swing_scale
	var loop_frames := int(round(cursor))
	step_starts[total_steps] = loop_frames

	# Add a clean 0.45s tail so note releases / echoes finish naturally without clicks
	var tail_frames := int(round(0.45 * sr))
	var total_frames := loop_frames + tail_frames

	match stem_id:
		"lead":
			return _render_seq_lead(step_seq, step_starts, total_steps, total_frames, bpm)
		"bass":
			return _render_seq_bass(step_seq, step_starts, total_steps, total_frames)
		"drums":
			return _render_seq_drums(step_seq, step_starts, total_steps, total_frames, bpm)
		"pads":
			return _render_seq_pads(step_seq, step_starts, total_steps, loop_frames, total_frames)
	return PackedFloat32Array()


func _render_seq_lead(
	step_seq: StepSequencer,
	step_starts: PackedInt32Array,
	total_steps: int,
	total_frames: int,
	bpm: float
) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(total_frames * 2)
	out.fill(0.0)

	var sr := float(INTERNAL_SAMPLE_RATE)
	var inv_sr := 1.0 / sr
	var wf: int = synth_engine.waveform if synth_engine != null else SynthPresets.Waveform.SAWTOOTH
	var cutoff_base := synth_engine.filter_cutoff if synth_engine != null else 0.58
	var res_val := synth_engine.filter_res if synth_engine != null else 0.20
	var detune_val := synth_engine.detune if synth_engine != null else 0.14
	var env_atk := maxf(synth_engine.env_attack if synth_engine != null else 0.015, 0.005)
	var env_rel := clampf(synth_engine.env_release if synth_engine != null else 0.22, 0.05, 0.40)
	var echo_on := synth_engine.echo_enabled if synth_engine != null else true
	var echo_mix := (synth_engine.echo_mix if synth_engine != null else 0.36) * (0.48 if echo_on else 0.0)
	var echo_fb := clampf(synth_engine.echo_feedback if synth_engine != null else 0.42, 0.0, 0.72)

	var det_off := detune_val * 0.012
	var lad_k := clampf(res_val * 3.1, 0.0, 3.1)

	# Synthesize each active melody cell into stereo buffer
	for s in range(total_steps):
		var start_i := step_starts[s]
		var step_len := maxi(step_starts[s + 1] - start_i, 320)
		var gate_len := int(round(float(step_len) * 0.84))
		var rel_len := int(round(env_rel * sr))
		var note_total := mini(gate_len + rel_len, total_frames - start_i)
		if note_total <= 0:
			continue

		var fired := 0
		for r in range(StepSequencer.MELODY_ROWS):
			var vel := step_seq.get_synth_cell(s, r)
			if vel <= 0.05:
				continue
			var midi_n := step_seq.get_synth_cell_midi(s, r)
			var freq := SynthPresets.midi_to_freq(float(midi_n))
			var dt_osc := freq * inv_sr
			var pan := lerpf(-0.42, 0.42, float(r) / float(StepSequencer.MELODY_ROWS - 1))
			var p_ang := (pan * 0.5 + 0.5) * 1.5707963
			var pan_l := cos(p_ang) * 0.52 * vel * (0.86 if fired > 0 else 1.0)
			var pan_r := sin(p_ang) * 0.52 * vel * (0.86 if fired > 0 else 1.0)

			var cut := clampf(cutoff_base * 0.72 + vel * 0.34, 0.14, 0.94)
			var fc := clampf(80.0 * pow(2.0, cut * 7.2), 80.0, sr * 0.40)
			var g_raw := tan(PI * fc * inv_sr)
			var lad_g := g_raw / (1.0 + g_raw)
			var g2 := lad_g * lad_g
			var g4 := g2 * g2

			var ph := 0.0
			var ph_l := 0.27
			var ph_r := 0.63
			var mp := 0.0
			var ls1 := 0.0
			var ls2 := 0.0
			var ls3 := 0.0
			var ls4 := 0.0
			var atk_step := inv_sr / env_atk
			var rel_c := exp(-inv_sr / maxf(env_rel * 0.45, 0.03))
			var env := 0.0

			for k in range(note_total):
				if k < gate_len:
					env = minf(env + atk_step, 1.0)
				else:
					env *= rel_c
					if env < 0.0004:
						break
				ph += dt_osc
				if ph >= 1.0:
					ph -= 1.0
				ph_l += dt_osc * (1.0 - det_off)
				if ph_l >= 1.0:
					ph_l -= 1.0
				ph_r += dt_osc * (1.0 + det_off)
				if ph_r >= 1.0:
					ph_r -= 1.0

				var core_s := 0.0
				if wf == 0:
					core_s = sin(ph * TAU)
				elif wf == 1:
					core_s = (1.0 - 4.0 * absf(ph - 0.5)) * 0.85 + sin(ph * TAU) * 0.15
				elif wf == 2:
					core_s = _polyblep_saw(ph, dt_osc)
				elif wf == 3:
					core_s = _polyblep_square(ph, dt_osc)
				else:
					mp += dt_osc * 2.0
					if mp >= 1.0:
						mp -= 1.0
					core_s = sin(ph * TAU + (1.4 + vel) * sin(mp * TAU)) * 0.82

				var ul := sin(ph_l * TAU) if wf == 0 else _polyblep_saw(ph_l, dt_osc)
				var ur := sin(ph_r * TAU) if wf == 0 else _polyblep_saw(ph_r, dt_osc)
				var sig := core_s * 0.72 + (ul + ur) * 0.22
				var spread := (ur - ul) * 0.18 * detune_val

				# 4-pole ZDF analog ladder lowpass
				var fb_s := lad_g * (lad_g * (lad_g * ls1 + ls2) + ls3) + ls4
				var u := (sig - lad_k * fb_s) / (1.0 + lad_k * g4)
				var uc := clampf(u, -3.0, 3.0)
				var uc2 := uc * uc
				var u_sat := uc * (27.0 + uc2) / (27.0 + 9.0 * uc2)
				var v1 := (u_sat - ls1) * lad_g
				var y1 := v1 + ls1
				ls1 = clampf(y1 + v1, -6.0, 6.0)
				var v2 := (y1 - ls2) * lad_g
				var y2 := v2 + ls2
				ls2 = clampf(y2 + v2, -6.0, 6.0)
				var v3 := (y2 - ls3) * lad_g
				var y3 := v3 + ls3
				ls3 = clampf(y3 + v3, -6.0, 6.0)
				var v4 := (y3 - ls4) * lad_g
				var y4 := v4 + ls4
				ls4 = clampf(y4 + v4, -6.0, 6.0)

				var idx := (start_i + k) * 2
				var vo := y4 * env
				out[idx] += vo * pan_l - spread * env * 0.35
				out[idx + 1] += vo * pan_r + spread * env * 0.35

			fired += 1
			if fired >= 4:
				break

	# Tempo-synced ping-pong stereo echo pass on Lead stem
	if echo_mix > 0.01:
		var d_samp := clampi(int(round((60.0 / bpm) * 0.75 * sr)), 1200, 28000)
		var d_r_samp := clampi(int(round(float(d_samp) * 0.75)), 900, 28000)
		var d_buf_l := PackedFloat32Array()
		var d_buf_r := PackedFloat32Array()
		d_buf_l.resize(30000)
		d_buf_l.fill(0.0)
		d_buf_r.resize(30000)
		d_buf_r.fill(0.0)
		var d_idx := 0
		var lp_l := 0.0
		var lp_r := 0.0
		for i in range(total_frames):
			var ii := i * 2
			var rl := d_idx - d_samp
			if rl < 0:
				rl += 30000
			var rr := d_idx - d_r_samp
			if rr < 0:
				rr += 30000
			lp_l += 0.35 * (d_buf_l[rl] - lp_l)
			lp_r += 0.35 * (d_buf_r[rr] - lp_r)
			var dry_l := out[ii]
			var dry_r := out[ii + 1]
			d_buf_l[d_idx] = clampf(dry_l * 0.55 + lp_r * echo_fb, -2.0, 2.0)
			d_buf_r[d_idx] = clampf(dry_r * 0.55 + lp_l * echo_fb, -2.0, 2.0)
			out[ii] = dry_l + lp_l * echo_mix
			out[ii + 1] = dry_r + lp_r * echo_mix
			d_idx += 1
			if d_idx >= 30000:
				d_idx = 0

	return out


func _render_seq_bass(
	step_seq: StepSequencer,
	step_starts: PackedInt32Array,
	total_steps: int,
	total_frames: int
) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(total_frames * 2)
	out.fill(0.0)

	var sr := float(INTERNAL_SAMPLE_RATE)
	var inv_sr := 1.0 / sr
	var sub_amt := clampf((synth_engine.sub_level if synth_engine != null else 0.35) + 0.45, 0.45, 1.0)

	for s in range(total_steps):
		var start_i := step_starts[s]
		var step_len := maxi(step_starts[s + 1] - start_i, 320)

		# Find lowest active melody note on this step for the bassline root
		var lowest_midi := -1
		var bass_vel := 0.0
		for r in range(StepSequencer.MELODY_ROWS):
			var v := step_seq.get_synth_cell(s, r)
			if v > 0.05:
				lowest_midi = step_seq.get_synth_cell_midi(s, r)
				bass_vel = v
				break
		if lowest_midi < 0:
			continue

		# Drop into sub/bass register (C1..G2, MIDI 33..52)
		var bass_midi := lowest_midi - 12
		while bass_midi > 52:
			bass_midi -= 12
		while bass_midi < 31:
			bass_midi += 12

		var freq := SynthPresets.midi_to_freq(float(bass_midi))
		var dt_osc := freq * inv_sr
		var gate_len := int(round(float(step_len) * 0.90))
		var rel_len := int(round(0.18 * sr))
		var note_total := mini(gate_len + rel_len, total_frames - start_i)
		if note_total <= 0:
			continue

		var ph := 0.0
		var ph_sub := 0.0
		var lp1 := 0.0
		var lp2 := 0.0
		var env := 0.0
		var atk_step := inv_sr / 0.008
		var rel_c := exp(-inv_sr / 0.075)
		var gain := 0.62 * bass_vel * sub_amt

		for k in range(note_total):
			if k < gate_len:
				env = minf(env + atk_step, 1.0)
			else:
				env *= rel_c
				if env < 0.0004:
					break
			ph += dt_osc
			if ph >= 1.0:
				ph -= 1.0
			ph_sub += dt_osc * 0.5
			if ph_sub >= 1.0:
				ph_sub -= 1.0

			# Warm analog sub sine + filtered saw body
			var saw_s := _polyblep_saw(ph, dt_osc)
			var lp_c := lerpf(0.06, 0.22, env)
			lp1 += lp_c * (saw_s - lp1)
			lp2 += lp_c * (lp1 - lp2)
			var sig := (sin(ph * TAU) * 0.58 + sin(ph_sub * TAU) * 0.22 + lp2 * 0.42) * env * gain

			var idx := (start_i + k) * 2
			out[idx] += sig
			out[idx + 1] += sig

	return out


func _render_seq_drums(
	step_seq: StepSequencer,
	step_starts: PackedInt32Array,
	total_steps: int,
	total_frames: int,
	bpm: float
) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(total_frames * 2)
	out.fill(0.0)

	var sr := float(INTERNAL_SAMPLE_RATE)
	var inv_sr := 1.0 / sr
	var k_pitch := beat_engine._kick_pitch if beat_engine != null else 54.0
	var k_decay := beat_engine._kick_decay if beat_engine != null else 0.30
	var s_tone := beat_engine._snare_tone if beat_engine != null else 185.0
	var vol_gain := (beat_engine.master_volume if beat_engine != null else 0.80) * 0.84

	# Build fast step-trigger lookup at exact start samples
	var step_at_frame: Dictionary = {}
	for s in range(total_steps):
		step_at_frame[step_starts[s]] = s

	var kick_amp := 0.0
	var kick_atk := 1.0
	var kick_phase := 0.0
	var kick_pitch_env := 0.0
	var kick_click_env := 0.0

	var snare_amp := 0.0
	var snare_body_amp := 0.0
	var snare_atk := 1.0
	var snare_phase := 0.0
	var snare_lp := 0.0
	var snare_hp := 0.0

	var clap_amp := 0.0
	var clap_timer := 0.0
	var clap_lp := 0.0
	var clap_bp := 0.0

	var hat_amp := 0.0
	var hat_atk := 1.0
	var hat_decay_c := exp(-34.0 / sr)
	var hat_hp_prev := 0.0
	var hat_hp_out := 0.0
	var hat_hp2_prev := 0.0
	var hat_hp2_out := 0.0
	var hat_p1 := 0.0
	var hat_p2 := 0.0
	var hat_p3 := 0.0

	var rim_amp := 0.0
	var rim_atk := 1.0
	var rim_p1 := 0.0
	var rim_p2 := 0.0
	var rim_click := 0.0

	var perc_amp := 0.0
	var perc_atk := 1.0
	var perc_phase := 0.0
	var perc_mod_phase := 0.0
	var perc_pitch_env := 0.0

	var n_seed: int = 0x13579BDF

	var kick_atk_step := inv_sr / 0.0018
	var snare_atk_step := inv_sr / 0.0012
	var hat_atk_step := inv_sr / 0.0010
	var rim_atk_step := inv_sr / 0.0009
	var perc_atk_step := inv_sr / 0.0015

	var kick_decay_c := exp(-inv_sr / maxf(k_decay, 0.12))
	var kick_pitch_c := exp(-inv_sr / 0.024)
	var kick_click_c := exp(-inv_sr / 0.0035)
	var snare_noise_c := exp(-inv_sr / 0.115)
	var snare_body_c := exp(-inv_sr / 0.065)
	var clap_decay_c := exp(-inv_sr / 0.140)
	var rim_decay_c := exp(-inv_sr / 0.036)
	var rim_click_c := exp(-inv_sr / 0.0045)
	var perc_decay_c := exp(-inv_sr / 0.095)
	var perc_pitch_c := exp(-inv_sr / 0.030)

	# Keep reference to bpm for subtle groove timing integrity
	var _bpm_unused := bpm

	for i in range(total_frames):
		if step_at_frame.has(i):
			var s := int(step_at_frame[i])
			var kv := step_seq.get_beat_cell(s, 0)
			if kv > 0.05:
				if kick_amp < 0.02:
					kick_phase = 0.0
					kick_atk = 0.0
				kick_amp = maxf(kick_amp * 0.45, kv)
				kick_pitch_env = 1.0
				kick_click_env = 1.0
			var sv := step_seq.get_beat_cell(s, 1)
			if sv > 0.05:
				if snare_body_amp < 0.02 and snare_amp < 0.02:
					snare_phase = 0.0
					snare_atk = 0.0
				snare_amp = maxf(snare_amp * 0.4, sv)
				snare_body_amp = maxf(snare_body_amp * 0.4, sv)
				if sv >= 0.90:
					clap_amp = maxf(clap_amp * 0.4, sv * 0.68)
					clap_timer = 0.0
			var hv := step_seq.get_beat_cell(s, 2)
			if hv > 0.05:
				if hat_amp < 0.02:
					hat_atk = 0.0
				if hv >= 0.92:
					hat_amp = maxf(hat_amp * 0.45, hv * 0.90)
					hat_decay_c = exp(-6.8 / sr)
				else:
					hat_amp = maxf(hat_amp * 0.35, hv * 0.85)
					hat_decay_c = exp(-34.0 / sr)
			var pv := step_seq.get_beat_cell(s, 3)
			if pv > 0.05:
				if pv >= 0.90:
					if perc_amp < 0.02:
						perc_phase = 0.0
						perc_mod_phase = 0.0
						perc_atk = 0.0
					perc_amp = maxf(perc_amp * 0.4, pv * 0.86)
					perc_pitch_env = 1.0
				else:
					if rim_amp < 0.02:
						rim_p1 = 0.0
						rim_p2 = 0.0
						rim_atk = 0.0
					rim_amp = maxf(rim_amp * 0.35, pv * 0.90)
					rim_click = 1.0

		n_seed = (n_seed * 1664525 + 1013904223) & 0x7FFFFFFF
		var noise := (float(n_seed) / 1073741824.0) - 1.0

		var ml := 0.0
		var mr := 0.0

		if kick_amp > 0.0004:
			kick_atk = minf(kick_atk + kick_atk_step, 1.0)
			var kf := k_pitch + k_pitch * 4.2 * kick_pitch_env
			kick_phase += kf * inv_sr
			if kick_phase >= 1.0:
				kick_phase -= 1.0
			var kp := kick_phase * TAU
			var k_body := sin(kp) + sin(kp + kp) * 0.08 * kick_pitch_env
			var k_in := clampf((k_body + noise * kick_click_env * 0.18) * kick_amp * kick_atk * 1.40, -3.0, 3.0)
			var k2 := k_in * k_in
			var k_sig := (k_in * (27.0 + k2) / (27.0 + 9.0 * k2)) * 0.86
			ml += k_sig
			mr += k_sig
			kick_amp *= kick_decay_c
			kick_pitch_env *= kick_pitch_c
			kick_click_env *= kick_click_c

		if snare_amp > 0.0004 or snare_body_amp > 0.0004:
			snare_atk = minf(snare_atk + snare_atk_step, 1.0)
			var sf := s_tone + 95.0 * snare_body_amp
			snare_phase += sf * inv_sr
			if snare_phase >= 1.0:
				snare_phase -= 1.0
			snare_lp += 0.42 * (noise - snare_lp)
			snare_hp += 0.08 * (snare_lp - snare_hp)
			var s_sig := ((snare_lp - snare_hp) * snare_amp * 0.80 + sin(snare_phase * TAU) * snare_body_amp * 0.46) * snare_atk
			ml += s_sig * 0.96
			mr += s_sig * 1.04
			snare_amp *= snare_noise_c
			snare_body_amp *= snare_body_c

		if clap_amp > 0.0004:
			clap_timer += inv_sr
			var burst := 1.0
			if clap_timer < 0.030:
				var m := fmod(clap_timer, 0.010)
				burst = 0.30 + 0.70 * minf(m * 800.0, 1.0) * (1.0 - minf(m * 100.0, 1.0))
			clap_lp += 0.34 * (noise - clap_lp)
			clap_bp += 0.18 * ((noise - clap_lp) - clap_bp)
			var c_sig := clap_bp * clap_amp * burst * 1.22
			ml += c_sig * 1.08
			mr += c_sig * 0.92
			clap_amp *= clap_decay_c

		if hat_amp > 0.0004:
			hat_atk = minf(hat_atk + hat_atk_step, 1.0)
			hat_p1 = fmod(hat_p1 + 3120.0 * inv_sr, 1.0)
			hat_p2 = fmod(hat_p2 + 4580.0 * inv_sr, 1.0)
			hat_p3 = fmod(hat_p3 + 6240.0 * inv_sr, 1.0)
			var m1 := 1.0 if hat_p1 < 0.5 else -1.0
			var m2 := 1.0 if hat_p2 < 0.5 else -1.0
			var m3 := 1.0 if hat_p3 < 0.5 else -1.0
			var h_raw := noise * 0.68 + (m1 * m2 + m2 * m3) * 0.16
			hat_hp_out = 0.78 * (hat_hp_out + h_raw - hat_hp_prev)
			hat_hp_prev = h_raw
			hat_hp2_out = 0.78 * (hat_hp2_out + hat_hp_out - hat_hp2_prev)
			hat_hp2_prev = hat_hp_out
			var h_sig := hat_hp2_out * hat_amp * hat_atk * 0.44
			ml += h_sig * 0.88
			mr += h_sig * 1.12
			hat_amp *= hat_decay_c

		if rim_amp > 0.0004:
			rim_atk = minf(rim_atk + rim_atk_step, 1.0)
			rim_p1 = fmod(rim_p1 + (468.0 + 180.0 * rim_click) * inv_sr, 1.0)
			rim_p2 = fmod(rim_p2 + 1690.0 * inv_sr, 1.0)
			var r_sig := (sin(rim_p1 * TAU) * 0.62 + sin(rim_p2 * TAU) * 0.34 + noise * rim_click * 0.24) * rim_amp * rim_atk * 0.56
			ml += r_sig * 0.90
			mr += r_sig * 1.10
			rim_amp *= rim_decay_c
			rim_click *= rim_click_c

		if perc_amp > 0.0004:
			perc_atk = minf(perc_atk + perc_atk_step, 1.0)
			var pf := 260.0 + 380.0 * perc_pitch_env
			perc_phase = fmod(perc_phase + pf * inv_sr, 1.0)
			perc_mod_phase = fmod(perc_mod_phase + pf * 2.41 * inv_sr, 1.0)
			var p_sig := sin(perc_phase * TAU + sin(perc_mod_phase * TAU) * 1.8 * perc_pitch_env) * perc_amp * perc_atk * 0.46
			ml += p_sig * 1.14
			mr += p_sig * 0.86
			perc_amp *= perc_decay_c
			perc_pitch_env *= perc_pitch_c

		var idx := i * 2
		out[idx] = ml * vol_gain
		out[idx + 1] = mr * vol_gain

	return out


func _render_seq_pads(
	step_seq: StepSequencer,
	step_starts: PackedInt32Array,
	total_steps: int,
	loop_frames: int,
	total_frames: int
) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(total_frames * 2)
	out.fill(0.0)

	var sr := float(INTERNAL_SAMPLE_RATE)
	var inv_sr := 1.0 / sr
	var bars := maxi(step_seq.bar_count, 1)
	var scale_m := synth_engine.scale_mode if synth_engine != null else SynthPresets.ScaleMode.MINOR
	var is_maj := (scale_m == SynthPresets.ScaleMode.MAJOR)
	var chord_intervals: PackedFloat32Array = PackedFloat32Array([0.0, 4.0, 7.0, 11.0]) if is_maj else PackedFloat32Array([0.0, 3.0, 7.0, 10.0])

	# Render one lush sustained stereo pad chord per bar, rooted on the bar's anchor note
	for b in range(bars):
		var s0 := b * StepSequencer.STEPS_PER_BAR
		var s1 := mini((b + 1) * StepSequencer.STEPS_PER_BAR, total_steps)
		var bar_start := step_starts[s0]
		var bar_end := step_starts[s1]
		var bar_len := maxi(bar_end - bar_start, 1200)

		# Find anchor root MIDI for this bar
		var root_midi := int(round(step_seq.get_row_midi(0)))
		for s in range(s0, s1):
			var found := false
			for r in range(StepSequencer.MELODY_ROWS):
				if step_seq.get_synth_cell(s, r) > 0.05:
					root_midi = step_seq.get_synth_cell_midi(s, r)
					found = true
					break
			if found:
				break

		# Keep pad voicing in warm mid register (MIDI 48..64)
		while root_midi > 64:
			root_midi -= 12
		while root_midi < 48:
			root_midi += 12

		var rel_len := mini(int(round(0.38 * sr)), total_frames - bar_end)
		var pad_total := mini(bar_len + maxi(rel_len, 0), total_frames - bar_start)
		if pad_total <= 0:
			continue

		var atk_frames := mini(int(round(0.28 * sr)), bar_len / 2)
		var rel_start := bar_len
		var note_count := chord_intervals.size()

		for n_idx in range(note_count):
			var midi_f := float(root_midi) + chord_intervals[n_idx]
			var freq := SynthPresets.midi_to_freq(midi_f)
			var dt_osc := freq * inv_sr
			var pan := lerpf(-0.55, 0.55, float(n_idx) / float(maxi(note_count - 1, 1)))
			var p_ang := (pan * 0.5 + 0.5) * 1.5707963
			var gain_l := cos(p_ang) * 0.22
			var gain_r := sin(p_ang) * 0.22

			var ph1 := float(n_idx) * 0.19
			var ph2 := float(n_idx) * 0.37
			var lp1 := 0.0
			var lp2 := 0.0

			for k in range(pad_total):
				var env := 1.0
				if k < atk_frames:
					env = float(k) / float(maxi(atk_frames, 1))
				elif k >= rel_start:
					var rk := float(k - rel_start) / float(maxi(pad_total - rel_start, 1))
					env = clampf(1.0 - rk, 0.0, 1.0)
				env = env * env * (3.0 - 2.0 * env)

				ph1 += dt_osc * 0.9965
				if ph1 >= 1.0:
					ph1 -= 1.0
				ph2 += dt_osc * 1.0035
				if ph2 >= 1.0:
					ph2 -= 1.0

				var s1_osc := _polyblep_saw(ph1, dt_osc) * 0.55 + sin(ph1 * TAU) * 0.45
				var s2_osc := _polyblep_saw(ph2, dt_osc) * 0.55 + sin(ph2 * TAU) * 0.45
				var raw := (s1_osc + s2_osc) * 0.5
				lp1 += 0.14 * (raw - lp1)
				lp2 += 0.14 * (lp1 - lp2)
				var spread := (s2_osc - s1_osc) * 0.14

				var idx := (bar_start + k) * 2
				out[idx] += (lp2 * gain_l - spread * 0.12) * env
				out[idx + 1] += (lp2 * gain_r + spread * 0.12) * env

	# Prevent unused parameter warning while keeping exact loop_frames signature
	if loop_frames <= 0:
		return PackedFloat32Array()
	return out


static func _polyblep_saw(p: float, dt: float) -> float:
	var s := 2.0 * p - 1.0
	if p < dt:
		var x := p / dt
		s -= (x + x - x * x - 1.0)
	elif p > 1.0 - dt:
		var x := (p - 1.0) / dt
		s -= (x * x + x + x + 1.0)
	return s


static func _polyblep_square(p: float, dt: float) -> float:
	var s := 1.0 if p < 0.5 else -1.0
	if p < dt:
		var x := p / dt
		s += (x + x - x * x - 1.0)
	elif p > 1.0 - dt:
		var x := (p - 1.0) / dt
		s += (x * x + x + x + 1.0)
	var sp := p - 0.5
	if sp < 0.0:
		sp += 1.0
	if sp < dt:
		var x := sp / dt
		s -= (x + x - x * x - 1.0)
	elif sp > 1.0 - dt:
		var x := (sp - 1.0) / dt
		s -= (x * x + x + x + 1.0)
	return s * 0.85


# ==============================================================================
#  HIGH-QUALITY 48kHz STEREO PCM WAV ENCODER (16-BIT & 24-BIT, ZERO CLIPPING)
# ==============================================================================

static func encode_wav_pcm(interleaved_24k: PackedFloat32Array, bit_depth: int = 16, ceiling_db: float = -0.3) -> PackedByteArray:
	var bits := 24 if bit_depth == 24 else 16
	var bytes_per_sample := bits >> 3
	var in_frames := interleaved_24k.size() >> 1
	if in_frames <= 0:
		return PackedByteArray()

	# 1. Mastering safety pass at 24kHz: DC block + 2ms edge fades + transparent brickwall ceiling
	var clean := PackedFloat32Array()
	clean.resize(in_frames * 2)
	var dc_xl := 0.0
	var dc_yl := 0.0
	var dc_xr := 0.0
	var dc_yr := 0.0
	var fade_n := mini(48, in_frames / 4)
	var ceil_lin := clampf(db_to_linear(clampf(ceiling_db, -6.0, -0.1)), 0.50, 0.988)
	var knee := ceil_lin * 0.93
	var margin := maxf(ceil_lin - knee, 0.005)

	for i in range(in_frames):
		var ii := i * 2
		var sl := interleaved_24k[ii]
		var sr := interleaved_24k[ii + 1]
		var dcl := sl - dc_xl + 0.996 * dc_yl
		dc_xl = sl
		dc_yl = dcl
		var dcr := sr - dc_xr + 0.996 * dc_yr
		dc_xr = sr
		dc_yr = dcr

		var fade := 1.0
		if fade_n > 0:
			if i < fade_n:
				fade = float(i) / float(fade_n)
			elif i >= in_frames - fade_n:
				fade = float(in_frames - 1 - i) / float(fade_n)
		dcl *= fade
		dcr *= fade

		# Transparent soft-knee brickwall limiter -> hard ceiling (zero digital clipping)
		if absf(dcl) > knee:
			dcl = signf(dcl) * (knee + margin * tanh((absf(dcl) - knee) / margin))
		if absf(dcr) > knee:
			dcr = signf(dcr) * (knee + margin * tanh((absf(dcr) - knee) / margin))

		clean[ii] = clampf(dcl, -ceil_lin, ceil_lin)
		clean[ii + 1] = clampf(dcr, -ceil_lin, ceil_lin)

	# 2. Exact 2x cubic Catmull-Rom upsampling (24kHz -> 48kHz) directly into PCM WAV bytes
	var out_frames := in_frames * 2
	var num_channels := 2
	var block_align := num_channels * bytes_per_sample
	var data_size := out_frames * block_align
	var wav := PackedByteArray()
	wav.resize(44 + data_size)

	# RIFF header
	wav[0] = 0x52; wav[1] = 0x49; wav[2] = 0x46; wav[3] = 0x46  # "RIFF"
	wav.encode_u32(4, 36 + data_size)
	wav[8] = 0x57; wav[9] = 0x41; wav[10] = 0x56; wav[11] = 0x45  # "WAVE"
	# fmt chunk
	wav[12] = 0x66; wav[13] = 0x6D; wav[14] = 0x74; wav[15] = 0x20  # "fmt "
	wav.encode_u32(16, 16)                                       # PCM fmt size
	wav.encode_u16(20, 1)                                        # AudioFormat = 1 (PCM)
	wav.encode_u16(22, num_channels)                             # Stereo
	wav.encode_u32(24, EXPORT_SAMPLE_RATE)                       # 48000 Hz
	wav.encode_u32(28, EXPORT_SAMPLE_RATE * block_align)         # ByteRate
	wav.encode_u16(32, block_align)                              # BlockAlign
	wav.encode_u16(34, bits)                                     # 16 or 24 bit
	# data chunk
	wav[36] = 0x64; wav[37] = 0x61; wav[38] = 0x74; wav[39] = 0x61  # "data"
	wav.encode_u32(40, data_size)

	var w := 44
	var last_f := in_frames - 1
	if bits == 16:
		for i in range(in_frames):
			var i0 := maxi(i - 1, 0) * 2
			var i1 := i * 2
			var i2 := mini(i + 1, last_f) * 2
			var i3 := mini(i + 2, last_f) * 2

			var l1 := clean[i1]
			var r1 := clean[i1 + 1]
			# Midpoint Catmull-Rom interpolation at t = 0.5: (-p0 + 9*p1 + 9*p2 - p3) / 16
			var l_mid := clampf((-clean[i0] + 9.0 * l1 + 9.0 * clean[i2] - clean[i3]) * 0.0625, -0.999, 0.999)
			var r_mid := clampf((-clean[i0 + 1] + 9.0 * r1 + 9.0 * clean[i2 + 1] - clean[i3 + 1]) * 0.0625, -0.999, 0.999)

			wav.encode_s16(w, clampi(int(round(l1 * 32767.0)), -32768, 32767))
			wav.encode_s16(w + 2, clampi(int(round(r1 * 32767.0)), -32768, 32767))
			wav.encode_s16(w + 4, clampi(int(round(l_mid * 32767.0)), -32768, 32767))
			wav.encode_s16(w + 6, clampi(int(round(r_mid * 32767.0)), -32768, 32767))
			w += 8
	else:
		# 24-bit signed little-endian PCM
		for i in range(in_frames):
			var i0 := maxi(i - 1, 0) * 2
			var i1 := i * 2
			var i2 := mini(i + 1, last_f) * 2
			var i3 := mini(i + 2, last_f) * 2

			var l1 := clean[i1]
			var r1 := clean[i1 + 1]
			var l_mid := clampf((-clean[i0] + 9.0 * l1 + 9.0 * clean[i2] - clean[i3]) * 0.0625, -0.999, 0.999)
			var r_mid := clampf((-clean[i0 + 1] + 9.0 * r1 + 9.0 * clean[i2 + 1] - clean[i3 + 1]) * 0.0625, -0.999, 0.999)

			var s_l1 := clampi(int(round(l1 * 8388607.0)), -8388608, 8388607)
			var s_r1 := clampi(int(round(r1 * 8388607.0)), -8388608, 8388607)
			var s_lm := clampi(int(round(l_mid * 8388607.0)), -8388608, 8388607)
			var s_rm := clampi(int(round(r_mid * 8388607.0)), -8388608, 8388607)

			wav[w] = s_l1 & 0xFF
			wav[w + 1] = (s_l1 >> 8) & 0xFF
			wav[w + 2] = (s_l1 >> 16) & 0xFF
			wav[w + 3] = s_r1 & 0xFF
			wav[w + 4] = (s_r1 >> 8) & 0xFF
			wav[w + 5] = (s_r1 >> 16) & 0xFF
			wav[w + 6] = s_lm & 0xFF
			wav[w + 7] = (s_lm >> 8) & 0xFF
			wav[w + 8] = (s_lm >> 16) & 0xFF
			wav[w + 9] = s_rm & 0xFF
			wav[w + 10] = (s_rm >> 8) & 0xFF
			wav[w + 11] = (s_rm >> 16) & 0xFF
			w += 12

	return wav


func _save_or_download_wav(bytes: PackedByteArray, filename: String) -> Dictionary:
	if bytes.is_empty():
		return {"ok": false, "message": "EMPTY WAV"}
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, filename, "audio/wav")
		return {
			"ok": true,
			"filename": filename,
			"path": filename,
			"byte_count": bytes.size(),
		}

	var dir_path := "user://stem_exports"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var full_path := "%s/%s" % [dir_path, filename]
	var f := FileAccess.open(full_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "message": "SAVE ERR"}
	f.store_buffer(bytes)
	f.close()
	return {
		"ok": true,
		"filename": filename,
		"path": full_path,
		"byte_count": bytes.size(),
	}


func export_stems_async(
	source_mode: String,
	stem_ids: Array[String],
	bit_depth: int,
	include_midi: bool,
	step_seq: StepSequencer,
	midi_rec: MidiRecorder
) -> Dictionary:
	if is_exporting:
		return {"ok": false, "message": "BUSY"}
	if stem_ids.is_empty() and not include_midi:
		return {"ok": false, "message": "SELECT STEMS"}

	var use_live := (source_mode == "live")
	if use_live and capturing:
		stop_live_capture()
		if midi_rec != null and midi_rec.recording:
			midi_rec.stop_recording()

	if use_live and not has_live_audio():
		return {"ok": false, "message": "NO LIVE AUDIO"}
	if (not use_live) and (step_seq == null or not step_seq.has_any_data()):
		return {"ok": false, "message": "NO SEQ STEPS"}

	is_exporting = true
	last_export_paths.clear()
	_export_counter += 1
	var bpm_int := int(round(beat_engine.bpm if beat_engine != null else 118.0))
	var tag := "live" if use_live else ("seq_%dbars" % (step_seq.bar_count if step_seq != null else 2))
	var total_items := stem_ids.size() + (1 if include_midi else 0)
	var done := 0
	var exported_files: Array[String] = []
	var total_bytes: int = 0

	for sid in stem_ids:
		var s_label := str(STEM_NAMES.get(sid, sid.to_upper()))
		export_progress.emit(done, total_items, "RENDERING %s (%d/%d)..." % [s_label, done + 1, total_items])
		if is_inside_tree():
			await get_tree().process_frame

		var buf_24k: PackedFloat32Array = _get_live_buffer(sid) if use_live else render_seq_stem(sid, step_seq)
		var stem_ceil_db := synth_engine.master_ceiling_db if (synth_engine != null and synth_engine.master_limiter_enabled) else -0.3
		var wav_bytes := encode_wav_pcm(buf_24k, bit_depth, stem_ceil_db)
		var fname := "neon_wave_%s_%dbpm_%02d_%s.wav" % [tag, bpm_int, _export_counter, sid]
		var res := _save_or_download_wav(wav_bytes, fname)
		if bool(res.get("ok", false)):
			exported_files.append(fname)
			last_export_paths.append(str(res.get("path", fname)))
			total_bytes += int(res.get("byte_count", 0))
		done += 1

		# Brief stagger on web so browser download managers accept multiple sequential downloads cleanly
		if OS.has_feature("web") and is_inside_tree() and done < total_items:
			await get_tree().create_timer(0.16).timeout

	var midi_exported := false
	if include_midi and midi_rec != null:
		export_progress.emit(done, total_items, "EXPORTING MIDI (%d/%d)..." % [done + 1, total_items])
		if is_inside_tree():
			await get_tree().process_frame
		var m_res: Dictionary = midi_rec.export_midi() if (use_live and midi_rec.has_midi_data()) else midi_rec.export_step_sequencer(step_seq)
		if bool(m_res.get("ok", false)):
			midi_exported = true
			exported_files.append(str(m_res.get("filename", "")))
			total_bytes += int(m_res.get("byte_count", 0))
		done += 1

	is_exporting = false
	export_progress.emit(total_items, total_items, "EXPORT COMPLETE")
	state_changed.emit()

	return {
		"ok": not exported_files.is_empty(),
		"files": exported_files,
		"paths": last_export_paths.duplicate(),
		"wav_count": stem_ids.size(),
		"midi_exported": midi_exported,
		"bit_depth": bit_depth,
		"sample_rate": EXPORT_SAMPLE_RATE,
		"total_bytes": total_bytes,
		"source": source_mode,
	}
