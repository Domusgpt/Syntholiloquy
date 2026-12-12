class_name StepSequencer
extends Node

signal step_advanced(step_idx: int)
signal state_changed
signal pattern_modified

const MAX_BARS := 4
const STEPS_PER_BAR := 16
const MAX_STEPS := MAX_BARS * STEPS_PER_BAR
const MELODY_ROWS := 8
const DRUM_LANE_COUNT := 4
const DRUM_LANES := ["kick", "snare", "hat", "perc"]
const MAX_UNDO := 8

enum MidiSeqMode {
	RECORD_ONLY = 0,
	TRANSPOSE = 1,
	TRIGGER_TRANSPOSE = 2,
}

const MIDI_SEQ_MODE_NAMES := ["REC", "XPOSE", "TRIG"]

var synth_engine: SynthEngine
var beat_engine: BeatEngine
var midi_recorder: MidiRecorder

var playing: bool = false
var recording: bool = false
var bar_count: int = 2         # 1, 2, or 4 bars (16, 32, 64 steps)
var synth_muted: bool = false
var beat_muted: bool = false

@export var clock_div: int = SynthPresets.ArpRate.SIXTEENTH
@export var gate_length: float = 0.78  # 0.15 .. 0.98
@export var swing: float = 0.04        # 0.0 .. 0.35
@export var midi_seq_mode: int = MidiSeqMode.RECORD_ONLY
var midi_transpose: int = 0            # -24 .. +24 semitones relative to C3 (MIDI 60)

var current_step: int = 0
var step_phase: float = 0.0
var loop_phase: float = 0.0

# Flat zero-allocation step storage:
# Melody index = step * MELODY_ROWS + row (row 0 = lowest pitch, row 7 = highest pitch)
var _synth_vel := PackedFloat32Array()
var _synth_midi := PackedInt32Array()
# Beat index = step * DRUM_LANE_COUNT + lane_idx
var _beat_vel := PackedFloat32Array()

# Cached scale pitches for the 8 melodic rows (rebuilt only when scale/octave changes)
var _row_midis := PackedFloat32Array()
var _row_labels: Array[String] = []
var _cache_scale: int = -1
var _cache_octave: int = -99
var _cache_root: int = -1

# Internal transport tracking
var _free_step_accum: float = 0.0
var _last_beat_total_steps: int = -1
var _undo_stack: Array[Dictionary] = []
var _rec_snapshot_taken: bool = false


func _ready() -> void:
	_synth_vel.resize(MAX_STEPS * MELODY_ROWS)
	_synth_vel.fill(0.0)
	_synth_midi.resize(MAX_STEPS * MELODY_ROWS)
	_synth_midi.fill(-1)
	_beat_vel.resize(MAX_STEPS * DRUM_LANE_COUNT)
	_beat_vel.fill(0.0)
	_row_midis.resize(MELODY_ROWS)
	_row_labels.resize(MELODY_ROWS)
	_refresh_row_scale(true)


func get_total_steps() -> int:
	return clampi(bar_count, 1, MAX_BARS) * STEPS_PER_BAR


func get_current_bar() -> int:
	return int(current_step / STEPS_PER_BAR)


func _refresh_row_scale(force: bool = false) -> void:
	var sc := synth_engine.scale_mode if synth_engine != null else SynthPresets.ScaleMode.MINOR
	var oct := synth_engine.octave if synth_engine != null else 0
	var root := synth_engine.root_semitone if synth_engine != null else 0
	if not force and sc == _cache_scale and oct == _cache_octave and root == _cache_root:
		return
	_cache_scale = sc
	_cache_octave = oct
	_cache_root = root

	var eff_sc := sc if sc != SynthPresets.ScaleMode.FREE else SynthPresets.ScaleMode.MINOR
	var notes := SynthPresets.get_scale_notes(eff_sc, oct, root)
	var base := SynthPresets.BASE_MIDI + float(oct) * 12.0 + float(posmod(root, 12))
	for r in range(MELODY_ROWS):
		var m := base + float(r) * 2.0
		if not notes.is_empty():
			var idx := mini(r, notes.size() - 1)
			m = notes[idx]
		_row_midis[r] = m
		_row_labels[r] = SynthPresets.midi_to_note_name(m)


func get_row_midi(row: int) -> float:
	_refresh_row_scale()
	return _row_midis[clampi(row, 0, MELODY_ROWS - 1)]


func get_row_label(row: int) -> String:
	_refresh_row_scale()
	return _row_labels[clampi(row, 0, MELODY_ROWS - 1)]


func get_synth_cell(step_idx: int, row: int) -> float:
	var s := posmod(step_idx, MAX_STEPS)
	var r := clampi(row, 0, MELODY_ROWS - 1)
	return _synth_vel[s * MELODY_ROWS + r]


func get_synth_cell_midi(step_idx: int, row: int) -> int:
	var s := posmod(step_idx, MAX_STEPS)
	var r := clampi(row, 0, MELODY_ROWS - 1)
	var exact := _synth_midi[s * MELODY_ROWS + r]
	if exact >= 0:
		return clampi(exact, 0, 127)
	return clampi(int(round(get_row_midi(r))), 0, 127)


func set_synth_cell(step_idx: int, row: int, vel: float, exact_midi: int = -1) -> void:
	var s := posmod(step_idx, MAX_STEPS)
	var r := clampi(row, 0, MELODY_ROWS - 1)
	var idx := s * MELODY_ROWS + r
	_synth_vel[idx] = clampf(vel, 0.0, 1.0)
	_synth_midi[idx] = exact_midi if vel > 0.05 else -1
	pattern_modified.emit()


func toggle_synth_cell(step_idx: int, row: int) -> float:
	push_undo_snapshot()
	var cur := get_synth_cell(step_idx, row)
	var next_v := 0.0
	if cur < 0.05:
		next_v = 0.76
	elif cur < 0.90:
		next_v = 1.0
	else:
		next_v = 0.0
	set_synth_cell(step_idx, row, next_v, -1)
	return next_v


func get_beat_cell(step_idx: int, lane_idx: int) -> float:
	var s := posmod(step_idx, MAX_STEPS)
	var l := clampi(lane_idx, 0, DRUM_LANE_COUNT - 1)
	return _beat_vel[s * DRUM_LANE_COUNT + l]


func set_beat_cell(step_idx: int, lane_idx: int, vel: float) -> void:
	var s := posmod(step_idx, MAX_STEPS)
	var l := clampi(lane_idx, 0, DRUM_LANE_COUNT - 1)
	_beat_vel[s * DRUM_LANE_COUNT + l] = clampf(vel, 0.0, 1.0)
	pattern_modified.emit()


func toggle_beat_cell(step_idx: int, lane_idx: int) -> float:
	push_undo_snapshot()
	var cur := get_beat_cell(step_idx, lane_idx)
	var next_v := 0.0
	if cur < 0.05:
		next_v = 0.74
	elif cur < 0.90:
		next_v = 1.0
	else:
		next_v = 0.0
	set_beat_cell(step_idx, lane_idx, next_v)
	return next_v


func has_any_data() -> bool:
	var limit := get_total_steps()
	for s in range(limit):
		var sb := s * MELODY_ROWS
		for r in range(MELODY_ROWS):
			if _synth_vel[sb + r] > 0.05:
				return true
		var bb := s * DRUM_LANE_COUNT
		for l in range(DRUM_LANE_COUNT):
			if _beat_vel[bb + l] > 0.05:
				return true
	return false


func get_bar_density(bar_idx: int) -> int:
	var b := clampi(bar_idx, 0, MAX_BARS - 1)
	var start_s := b * STEPS_PER_BAR
	var count := 0
	for s in range(start_s, start_s + STEPS_PER_BAR):
		var sb := s * MELODY_ROWS
		for r in range(MELODY_ROWS):
			if _synth_vel[sb + r] > 0.05:
				count += 1
		var bb := s * DRUM_LANE_COUNT
		for l in range(DRUM_LANE_COUNT):
			if _beat_vel[bb + l] > 0.05:
				count += 1
	return count


func push_undo_snapshot() -> void:
	if _undo_stack.size() >= MAX_UNDO:
		_undo_stack.pop_front()
	_undo_stack.append({
		"synth_vel": _synth_vel.duplicate(),
		"synth_midi": _synth_midi.duplicate(),
		"beat_vel": _beat_vel.duplicate(),
	})


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func undo() -> bool:
	if _undo_stack.is_empty():
		return false
	var snap: Dictionary = _undo_stack.pop_back()
	_synth_vel = (snap["synth_vel"] as PackedFloat32Array).duplicate()
	_synth_midi = (snap["synth_midi"] as PackedInt32Array).duplicate()
	_beat_vel = (snap["beat_vel"] as PackedFloat32Array).duplicate()
	pattern_modified.emit()
	state_changed.emit()
	return true


func set_playing(enabled: bool) -> void:
	if enabled:
		if synth_engine != null:
			synth_engine.ensure_audio_started()
		if beat_engine != null:
			beat_engine.ensure_audio_started()
		if not playing:
			playing = true
			if beat_engine != null and beat_engine.playing:
				current_step = posmod(beat_engine.total_steps_elapsed, get_total_steps())
				_last_beat_total_steps = beat_engine.total_steps_elapsed
			else:
				current_step = 0
				_free_step_accum = 0.0
				_trigger_step(0)
	else:
		playing = false
		recording = false
		_rec_snapshot_taken = false
		step_phase = 0.0
	state_changed.emit()


func toggle_play() -> void:
	set_playing(not playing)


func toggle_record() -> void:
	if recording:
		recording = false
		_rec_snapshot_taken = false
	else:
		_rec_snapshot_taken = false
		recording = true
		if not playing:
			set_playing(true)
	state_changed.emit()


func cycle_bar_length() -> int:
	if bar_count == 1:
		bar_count = 2
	elif bar_count == 2:
		bar_count = 4
	else:
		bar_count = 1
	current_step = posmod(current_step, get_total_steps())
	state_changed.emit()
	return bar_count


func clear_synth() -> void:
	push_undo_snapshot()
	_synth_vel.fill(0.0)
	_synth_midi.fill(-1)
	pattern_modified.emit()
	state_changed.emit()


func clear_beat() -> void:
	push_undo_snapshot()
	_beat_vel.fill(0.0)
	pattern_modified.emit()
	state_changed.emit()


func clear_all() -> void:
	push_undo_snapshot()
	_synth_vel.fill(0.0)
	_synth_midi.fill(-1)
	_beat_vel.fill(0.0)
	pattern_modified.emit()
	state_changed.emit()


func seed_starter_groove() -> void:
	push_undo_snapshot()
	_synth_vel.fill(0.0)
	_synth_midi.fill(-1)
	_beat_vel.fill(0.0)

	# Musical 2-bar neon synthwave groove across both synth melody & beat lanes
	var mel_bar1 := [
		[0, 0, 1.0], [2, 2, 0.76], [3, 4, 0.78], [6, 2, 0.74],
		[8, 5, 0.96], [10, 4, 0.76], [12, 2, 0.80], [14, 7, 0.92],
	]
	var mel_bar2 := [
		[0, 0, 1.0], [2, 3, 0.76], [4, 5, 0.88], [7, 4, 0.74],
		[8, 6, 0.96], [10, 4, 0.78], [12, 2, 0.82], [14, 1, 0.76], [15, 4, 0.92],
	]
	for b in range(MAX_BARS):
		var off := b * STEPS_PER_BAR
		var mel := mel_bar1 if (b % 2 == 0) else mel_bar2
		for item in mel:
			var s := off + int(item[0])
			var r := int(item[1])
			_synth_vel[s * MELODY_ROWS + r] = float(item[2])
			_synth_midi[s * MELODY_ROWS + r] = -1

		# Punchy 16-step beat pattern
		for s_local in range(STEPS_PER_BAR):
			var s := off + s_local
			var bb := s * DRUM_LANE_COUNT
			# Kick on 0, 4, 8, 12 (+ syncopated 14 on bar 2)
			if s_local == 0 or s_local == 4 or s_local == 8 or s_local == 12:
				_beat_vel[bb + 0] = 1.0
			elif (b % 2 == 1) and s_local == 14:
				_beat_vel[bb + 0] = 0.76
			# Snare on 4, 12
			if s_local == 4 or s_local == 12:
				_beat_vel[bb + 1] = 0.95
			# Crisp offbeat hats
			if s_local % 2 == 0:
				_beat_vel[bb + 2] = 0.68
			elif s_local == 15:
				_beat_vel[bb + 2] = 0.96
			# Neon rim/perc accents
			if s_local == 3 or s_local == 10:
				_beat_vel[bb + 3] = 0.74
			elif (b % 2 == 1) and s_local == 13:
				_beat_vel[bb + 3] = 0.94

	pattern_modified.emit()
	if not playing:
		set_playing(true)
	else:
		state_changed.emit()


func _get_quantized_capture_step() -> int:
	var total := get_total_steps()
	var s := current_step
	if step_phase > 0.62:
		s = (s + 1) % total
	return posmod(s, total)


func capture_synth_note(midi: float, velocity: float = 0.85) -> void:
	if not recording:
		return
	if not _rec_snapshot_taken:
		push_undo_snapshot()
		_rec_snapshot_taken = true
	_refresh_row_scale()

	# Find nearest visual row in 0..MELODY_ROWS-1
	var best_row := 0
	var best_dist := 999.0
	for r in range(MELODY_ROWS):
		var d := absf(_row_midis[r] - midi)
		if d < best_dist:
			best_dist = d
			best_row = r

	var s := _get_quantized_capture_step()
	var idx := s * MELODY_ROWS + best_row
	_synth_vel[idx] = clampf(maxf(_synth_vel[idx], velocity), 0.55, 1.0)
	_synth_midi[idx] = clampi(int(round(midi)), 24, 108)
	pattern_modified.emit()


func capture_drum_hit(drum_id: String, velocity: float = 0.90) -> void:
	if not recording:
		return
	var lane := -1
	match drum_id:
		"kick":
			lane = 0
		"snare", "clap":
			lane = 1
		"hat", "hat_c", "hat_o":
			lane = 2
		"rim", "perc":
			lane = 3
	if lane < 0:
		return
	if not _rec_snapshot_taken:
		push_undo_snapshot()
		_rec_snapshot_taken = true
	var s := _get_quantized_capture_step()
	var idx := s * DRUM_LANE_COUNT + lane
	_beat_vel[idx] = clampf(maxf(_beat_vel[idx], velocity), 0.65, 1.0)
	pattern_modified.emit()


func set_clock_div(div_idx: int) -> void:
	clock_div = clampi(div_idx, 0, SynthPresets.ARP_RATE_NAMES.size() - 1)
	_free_step_accum = 0.0
	_last_beat_total_steps = beat_engine.total_steps_elapsed if beat_engine != null else -1
	state_changed.emit()


func set_gate_length(val: float) -> void:
	gate_length = clampf(val, 0.15, 0.98)


func set_swing(val: float) -> void:
	swing = clampf(val, 0.0, 0.35)


func cycle_midi_seq_mode() -> int:
	midi_seq_mode = (midi_seq_mode + 1) % MIDI_SEQ_MODE_NAMES.size()
	if midi_seq_mode == MidiSeqMode.RECORD_ONLY:
		midi_transpose = 0
	state_changed.emit()
	return midi_seq_mode


func get_midi_seq_mode_label() -> String:
	var base_lbl: String = MIDI_SEQ_MODE_NAMES[clampi(midi_seq_mode, 0, MIDI_SEQ_MODE_NAMES.size() - 1)]
	if midi_seq_mode != MidiSeqMode.RECORD_ONLY and midi_transpose != 0:
		return "MIDI:%s (%+d)" % [base_lbl, midi_transpose]
	return "MIDI:%s" % base_lbl


func handle_midi_note_on(midi_note: int, velocity: float = 0.85) -> bool:
	# Returns true if the step sequencer consumed the note as a sequence trigger (so synth shouldn't double-sound)
	if recording:
		capture_synth_note(float(midi_note), velocity)
	if midi_seq_mode == MidiSeqMode.TRANSPOSE:
		midi_transpose = clampi(midi_note - 60, -24, 24)
		state_changed.emit()
		return false
	if midi_seq_mode == MidiSeqMode.TRIGGER_TRANSPOSE:
		midi_transpose = clampi(midi_note - 60, -24, 24)
		if synth_engine != null:
			synth_engine.ensure_audio_started()
		if beat_engine != null:
			beat_engine.ensure_audio_started()
		playing = true
		current_step = 0
		_free_step_accum = 0.0
		_last_beat_total_steps = beat_engine.total_steps_elapsed if beat_engine != null else -1
		_trigger_step(0)
		state_changed.emit()
		return true
	return false


func handle_midi_transport(status_byte: int) -> void:
	match status_byte:
		0xFA:  # MIDI Start
			current_step = 0
			_free_step_accum = 0.0
			_last_beat_total_steps = beat_engine.total_steps_elapsed if beat_engine != null else -1
			if not playing:
				set_playing(true)
			else:
				_trigger_step(0)
				state_changed.emit()
		0xFB:  # MIDI Continue
			if not playing:
				set_playing(true)
		0xFC:  # MIDI Stop
			if playing:
				set_playing(false)


func _trigger_step(step_idx: int) -> void:
	_refresh_row_scale()
	var s := posmod(step_idx, MAX_STEPS)
	var bpm := beat_engine.bpm if beat_engine != null else 118.0
	var div_val: float = SynthPresets.ARP_RATE_DIVS[clampi(clock_div, 0, SynthPresets.ARP_RATE_DIVS.size() - 1)]
	var step_sec := (60.0 / maxf(bpm, 60.0)) / maxf(div_val, 0.5)
	var eff_gate := clampf(gate_length, 0.15, 0.98)
	var note_dur := clampf(step_sec * eff_gate, 0.035, 1.80)
	var xpose := midi_transpose if midi_seq_mode != MidiSeqMode.RECORD_ONLY else 0

	if not synth_muted and synth_engine != null:
		var sb := s * MELODY_ROWS
		var fired := 0
		for r in range(MELODY_ROWS):
			var v := _synth_vel[sb + r]
			if v > 0.05:
				var exact_m := _synth_midi[sb + r]
				var midi_val := float(exact_m) if exact_m >= 0 else _row_midis[r]
				midi_val = clampf(midi_val + float(xpose), 24.0, 108.0)
				# Gentle polyphonic velocity scaling when a chord stacks on one step
				var scaled_v := v * (0.86 if fired > 0 else 1.0)
				synth_engine.trigger_sequencer_note(midi_val, scaled_v, note_dur, r % SynthPresets.VOICE_COLORS.size())
				fired += 1
				if fired >= 4:
					break

	if not beat_muted and beat_engine != null:
		var rec_midi := midi_recorder != null and midi_recorder.recording
		var bb := s * DRUM_LANE_COUNT
		var kv := _beat_vel[bb + 0]
		if kv > 0.05:
			beat_engine.trigger_drum("kick", kv, true)
			if rec_midi:
				midi_recorder.record_drum_hit("kick", kv)
		var sv := _beat_vel[bb + 1]
		if sv > 0.05:
			beat_engine.trigger_drum("snare", sv, true)
			if rec_midi:
				midi_recorder.record_drum_hit("snare", sv)
			if sv >= 0.90:
				beat_engine.trigger_drum("clap", sv * 0.68, true)
				if rec_midi:
					midi_recorder.record_drum_hit("clap", sv * 0.68)
		var hv := _beat_vel[bb + 2]
		if hv > 0.05:
			var hid := "hat_o" if hv >= 0.92 else "hat_c"
			beat_engine.trigger_drum(hid, hv, true)
			if rec_midi:
				midi_recorder.record_drum_hit(hid, hv)
		var pv := _beat_vel[bb + 3]
		if pv > 0.05:
			var pid := "perc" if pv >= 0.90 else "rim"
			beat_engine.trigger_drum(pid, pv, true)
			if rec_midi:
				midi_recorder.record_drum_hit(pid, pv)

	step_advanced.emit(s)


func _process(delta: float) -> void:
	if not playing:
		return
	var dt := minf(delta, 0.05)
	var total := get_total_steps()

	if beat_engine != null and beat_engine.playing and clock_div == SynthPresets.ArpRate.SIXTEENTH:
		# Sample-locked to BeatEngine's master 16th-note transport!
		var b_steps := beat_engine.total_steps_elapsed
		step_phase = beat_engine.step_phase
		if b_steps != _last_beat_total_steps:
			_last_beat_total_steps = b_steps
			current_step = posmod(b_steps, total)
			_trigger_step(current_step)
	else:
		_last_beat_total_steps = -1
		var bpm := beat_engine.bpm if beat_engine != null else 118.0
		var div_val: float = SynthPresets.ARP_RATE_DIVS[clampi(clock_div, 0, SynthPresets.ARP_RATE_DIVS.size() - 1)]
		var base_step := (60.0 / maxf(bpm, 60.0)) / maxf(div_val, 0.5)
		var swing_val := clampf(swing, 0.0, 0.35)
		_free_step_accum += dt
		var guard := 0
		while guard < 2:
			var swing_scale := (1.0 + swing_val) if (current_step % 2 == 0) else (1.0 - swing_val)
			var step_dur := maxf(base_step * swing_scale, 0.025)
			if _free_step_accum >= step_dur:
				_free_step_accum -= step_dur
				current_step = (current_step + 1) % total
				_trigger_step(current_step)
				guard += 1
			else:
				step_phase = clampf(_free_step_accum / step_dur, 0.0, 0.999)
				break

	loop_phase = clampf((float(current_step) + step_phase) / float(total), 0.0, 0.9999)
