class_name MidiRecorder
extends Node

signal state_changed

const TPQ: int = 480
const STEP_TICKS: int = 120          # 16th note = TPQ / 4
const MELODY_GATE_TICKS: int = 102   # ~85% gate length for crisp sequenced notes
const DRUM_GATE_TICKS: int = 96      # ~80% 16th-note gate for drum hits
const MAX_EVENTS: int = 16384
const PITCH_BEND_RANGE_SEMI: float = 2.0
const CC_MIN_INTERVAL_SEC: float = 0.035

# General MIDI Percussion Map (MIDI Channel 10 / 0-indexed channel 9)
const GM_DRUM_NOTES := {
	"kick": 36,   # Bass Drum 1
	"snare": 38,  # Acoustic Snare
	"clap": 39,   # Hand Clap
	"rim": 37,    # Side Stick / Rimshot
	"hat": 42,    # Closed Hi-Hat
	"hat_c": 42,  # Closed Hi-Hat
	"hat_o": 46,  # Open Hi-Hat
	"perc": 50,   # High Tom
}

var synth_engine: SynthEngine
var beat_engine: BeatEngine

var recording: bool = false
var recorded_note_count: int = 0
var recorded_drum_count: int = 0
var recorded_cc_count: int = 0
var elapsed_seconds: float = 0.0
var last_export_path: String = ""

# SMF Type 1 multi-track event queues:
# Each event: { "tick": int, "order": int, "bytes": PackedByteArray }
var _tempo_events: Array[Dictionary] = []
var _synth_events: Array[Dictionary] = []
var _drum_events: Array[Dictionary] = []
var _event_seq: int = 0
var _elapsed_ticks: float = 0.0
var _last_bpm: float = 118.0
var _export_counter: int = 0

# Active note tracking: source_key -> Array[int] (MIDI notes currently sounding for this source)
var _source_notes: Dictionary = {}
# Refcount per MIDI note (0..127) so overlapping sources don't prematurely cut off held notes
var _note_refcounts: PackedInt32Array = PackedInt32Array()
# Pending drum Note-Off index per GM drum note so rapid 1/16 rolls never produce overlapping Note-Offs
var _drum_pending_off_idx: Dictionary = {}  # gm_note -> index in _drum_events

# Continuous modulation / CC throttle state
var _last_pb_val: int = 8192
var _last_pb_time: float = -10.0
var _last_cc_vals: Dictionary = {}   # cc_num -> int
var _last_cc_times: Dictionary = {}  # cc_num -> float


func _ready() -> void:
	_note_refcounts.resize(128)
	_note_refcounts.fill(0)


func has_midi_data() -> bool:
	return (recorded_note_count > 0 or recorded_drum_count > 0) and (not _synth_events.is_empty() or not _drum_events.is_empty())


func get_total_event_count() -> int:
	return recorded_note_count + recorded_drum_count


func get_current_tick() -> int:
	return maxi(int(round(_elapsed_ticks)), 0)


func get_status_summary() -> String:
	var parts: Array[String] = []
	if recorded_note_count > 0:
		parts.append("%d NOTES" % recorded_note_count)
	if recorded_drum_count > 0:
		parts.append("%d DRUMS" % recorded_drum_count)
	if recorded_cc_count > 0:
		parts.append("%d CC/BEND" % recorded_cc_count)
	return " · ".join(parts) if not parts.is_empty() else "EMPTY"


func start_recording() -> void:
	_tempo_events.clear()
	_synth_events.clear()
	_drum_events.clear()
	_event_seq = 0
	_elapsed_ticks = 0.0
	elapsed_seconds = 0.0
	recorded_note_count = 0
	recorded_drum_count = 0
	recorded_cc_count = 0
	_source_notes.clear()
	_note_refcounts.fill(0)
	_drum_pending_off_idx.clear()
	_last_pb_val = 8192
	_last_pb_time = -10.0
	_last_cc_vals.clear()
	_last_cc_times.clear()

	_last_bpm = _get_bpm()
	recording = true

	# Track 0 (Conductor): Track Name, Initial Tempo, Time Signature 4/4
	_append_meta_text(_tempo_events, 0, 0x03, "Neon Wave Live")
	_append_tempo_event(_tempo_events, 0, _last_bpm)
	_append_event(_tempo_events, 0, PackedByteArray([0xFF, 0x58, 0x04, 0x04, 0x02, 0x18, 0x08]))

	# Track 1 (Synth — Channel 1): Track Name, GM Program Change, RPN 0,0 Pitch Bend Range (+/-2st), centered Pitch Bend & initial CCs
	_append_meta_text(_synth_events, 0, 0x03, "Neon Wave Synth")
	var gm_prog := synth_engine.get_gm_program_for_patch() if synth_engine != null else 81
	_append_event(_synth_events, 0, PackedByteArray([0xC0, clampi(gm_prog, 0, 127)]))
	# RPN 0,0: Pitch Bend Sensitivity = +/-2 semitones, 0 cents (standard GM/DAW calibration)
	var pb_semi_int := clampi(int(round(PITCH_BEND_RANGE_SEMI)), 1, 24)
	_append_event(_synth_events, 0, PackedByteArray([0xB0, 101, 0]))
	_append_event(_synth_events, 0, PackedByteArray([0xB0, 100, 0]))
	_append_event(_synth_events, 0, PackedByteArray([0xB0, 6, pb_semi_int]))
	_append_event(_synth_events, 0, PackedByteArray([0xB0, 38, 0]))
	_append_event(_synth_events, 0, PackedByteArray([0xB0, 101, 127]))
	_append_event(_synth_events, 0, PackedByteArray([0xB0, 100, 127]))
	_append_event(_synth_events, 0, PackedByteArray([0xE0, 0x00, 0x40]))
	if synth_engine != null:
		var init_mod := clampi(int(round(synth_engine.get_effective_midi_mod_norm() * 127.0)), 0, 127)
		var init_res := clampi(int(round(synth_engine.get_effective_resonance_norm() * 127.0)), 0, 127)
		var init_cut := clampi(int(round(synth_engine.get_effective_midi_cutoff_norm() * 127.0)), 0, 127)
		var init_rev := clampi(int(round(synth_engine.get_effective_reverb_norm() * 127.0)), 0, 127)
		var init_cho := clampi(int(round(synth_engine.get_effective_chorus_norm() * 127.0)), 0, 127)
		_append_event(_synth_events, 0, PackedByteArray([0xB0, 1, init_mod]))
		_append_event(_synth_events, 0, PackedByteArray([0xB0, 11, 127]))
		_append_event(_synth_events, 0, PackedByteArray([0xB0, 71, init_res]))
		_append_event(_synth_events, 0, PackedByteArray([0xB0, 74, init_cut]))
		_append_event(_synth_events, 0, PackedByteArray([0xB0, 91, init_rev]))
		_append_event(_synth_events, 0, PackedByteArray([0xB0, 93, init_cho]))
		_last_cc_vals[1] = init_mod
		_last_cc_vals[11] = 127
		_last_cc_vals[71] = init_res
		_last_cc_vals[74] = init_cut
		_last_cc_vals[91] = init_rev
		_last_cc_vals[93] = init_cho
		synth_engine.ensure_audio_started()
		# Immediately capture any already-held Drone, Synth, Theremin, or Launch Pad chord voices at tick 0
		synth_engine.capture_active_voices_for_midi()

	# Track 2 (Drums — Channel 10): Track Name (only written to file if drums are recorded)
	_append_meta_text(_drum_events, 0, 0x03, "Neon Wave Drums")

	state_changed.emit()


func stop_recording() -> void:
	if not recording:
		return
	var end_tick := get_current_tick()
	# Flush all active notes so exported MIDI has zero hanging notes
	var keys := _source_notes.keys()
	for k in keys:
		release_source_notes(str(k), end_tick)
	# Reset pitch bend to center if displaced
	if _last_pb_val != 8192:
		_append_event(_synth_events, end_tick, PackedByteArray([0xE0, 0x00, 0x40]))
		_last_pb_val = 8192
	recording = false
	state_changed.emit()


func toggle_record() -> void:
	if recording:
		stop_recording()
	else:
		start_recording()


func clear_recording() -> void:
	recording = false
	_tempo_events.clear()
	_synth_events.clear()
	_drum_events.clear()
	_event_seq = 0
	_elapsed_ticks = 0.0
	elapsed_seconds = 0.0
	recorded_note_count = 0
	recorded_drum_count = 0
	recorded_cc_count = 0
	_source_notes.clear()
	_note_refcounts.fill(0)
	_drum_pending_off_idx.clear()
	state_changed.emit()


func _get_bpm() -> float:
	if beat_engine != null:
		return clampf(beat_engine.bpm, 40.0, 240.0)
	return 118.0


func _process(delta: float) -> void:
	if not recording:
		return
	var dt := minf(delta, 0.05)
	var bpm := _get_bpm()
	elapsed_seconds += dt
	_elapsed_ticks += dt * (bpm / 60.0) * float(TPQ)

	# Record tempo change meta event if player adjusts BPM mid-session
	if absf(bpm - _last_bpm) >= 0.5:
		_last_bpm = bpm
		_append_tempo_event(_tempo_events, get_current_tick(), bpm)

	# Authoritative unified sampling of live Pitch Bend & expressive CCs (Gyro, Theremin, Harp, XY Pad, LFO, Macros)
	if synth_engine != null:
		var pb_semi := synth_engine.get_effective_midi_pitch_bend_semitones()
		record_pitch_bend(pb_semi)
		var mod_cc := clampi(int(round(synth_engine.get_effective_midi_mod_norm() * 127.0)), 0, 127)
		record_cc(1, mod_cc)   # CC 1: Modulation Wheel (Gyro vibrato + LFO + Harp vibrato)
		var expr_cc := clampi(int(round(synth_engine.get_effective_midi_expression_norm() * 127.0)), 0, 127)
		record_cc(11, expr_cc) # CC 11: Expression (Theremin volume / touch dynamics)
		var res_cc := clampi(int(round(synth_engine.get_effective_resonance_norm() * 127.0)), 0, 127)
		record_cc(71, res_cc)  # CC 71: Filter Resonance / Harmonic Content
		var cut_cc := clampi(int(round(synth_engine.get_effective_midi_cutoff_norm() * 127.0)), 0, 127)
		record_cc(74, cut_cc)  # CC 74: Filter Cutoff / Brightness
		var rev_cc := clampi(int(round(synth_engine.get_effective_reverb_norm() * 127.0)), 0, 127)
		record_cc(91, rev_cc)  # CC 91: Reverb Depth (includes Gyro/XY/Space modulation)
		var cho_cc := clampi(int(round(synth_engine.get_effective_chorus_norm() * 127.0)), 0, 127)
		record_cc(93, cho_cc)  # CC 93: Chorus Depth


func record_source_notes(source_key: String, midi_notes: Array[int], velocity_norm: float, tick_override: int = -1) -> void:
	if not recording or _synth_events.size() >= MAX_EVENTS:
		return
	var tick := tick_override if tick_override >= 0 else get_current_tick()
	var vel := clampi(int(round(clampf(velocity_norm, 0.08, 1.0) * 127.0)), 1, 127)

	# Deduplicate and clamp requested notes
	var next_notes: Array[int] = []
	for n in midi_notes:
		var cn := clampi(n, 0, 127)
		if not next_notes.has(cn):
			next_notes.append(cn)

	var prev_notes: Array = _source_notes.get(source_key, [])
	# Release notes no longer in this source's chord/pitch
	for old_n_var in prev_notes:
		var old_n := int(old_n_var)
		if not next_notes.has(old_n):
			_emit_note_off(old_n, tick)

	# Trigger newly entered notes
	for new_n in next_notes:
		if not prev_notes.has(new_n):
			_emit_note_on(new_n, vel, tick)

	_source_notes[source_key] = next_notes


func retrigger_source_notes(source_key: String, midi_notes: Array[int], velocity_norm: float, tick_override: int = -1) -> void:
	if not recording or _synth_events.size() >= MAX_EVENTS:
		return
	var tick := tick_override if tick_override >= 0 else get_current_tick()
	release_source_notes(source_key, tick)
	record_source_notes(source_key, midi_notes, velocity_norm, tick)


func release_source_notes(source_key: String, tick_override: int = -1) -> void:
	if not _source_notes.has(source_key):
		return
	var tick := tick_override if tick_override >= 0 else get_current_tick()
	var prev_notes: Array = _source_notes[source_key]
	for old_n_var in prev_notes:
		_emit_note_off(int(old_n_var), tick)
	_source_notes.erase(source_key)


func record_drum_hit(drum_id: String, velocity_norm: float = 0.90, tick_override: int = -1) -> void:
	if not recording or _drum_events.size() >= MAX_EVENTS:
		return
	var gm_note := int(GM_DRUM_NOTES.get(drum_id, -1))
	if gm_note < 0:
		return
	var tick := tick_override if tick_override >= 0 else get_current_tick()
	var vel := clampi(int(round(clampf(velocity_norm, 0.12, 1.0) * 127.0)), 1, 127)
	# Clamp any overlapping pending Note-Off for the same drum note so rapid 1/16 rolls never cross Note-Offs
	if _drum_pending_off_idx.has(gm_note):
		var prev_off_i := int(_drum_pending_off_idx[gm_note])
		if prev_off_i >= 0 and prev_off_i < _drum_events.size():
			var prev_ev: Dictionary = _drum_events[prev_off_i]
			if int(prev_ev["tick"]) > tick:
				prev_ev["tick"] = tick
	recorded_drum_count += 1
	# Channel 10 (0-indexed 9): 0x99 Note On, 0x89 Note Off
	_append_event(_drum_events, tick, PackedByteArray([0x99, gm_note, vel]))
	_append_event(_drum_events, tick + DRUM_GATE_TICKS, PackedByteArray([0x89, gm_note, 0x00]))
	_drum_pending_off_idx[gm_note] = _drum_events.size() - 1


func record_pitch_bend(semitones: float, tick_override: int = -1) -> void:
	if not recording or _synth_events.size() >= MAX_EVENTS:
		return
	var norm := clampf(semitones / PITCH_BEND_RANGE_SEMI, -1.0, 1.0)
	var val := clampi(int(round(8192.0 + norm * 8191.0)), 0, 16383)
	if abs(val - _last_pb_val) < 40 and not (val == 8192 and _last_pb_val != 8192):
		return
	if (elapsed_seconds - _last_pb_time) < CC_MIN_INTERVAL_SEC and val != 8192:
		return
	_last_pb_val = val
	_last_pb_time = elapsed_seconds
	recorded_cc_count += 1
	var lsb := val & 0x7F
	var msb := (val >> 7) & 0x7F
	var tick := tick_override if tick_override >= 0 else get_current_tick()
	_append_event(_synth_events, tick, PackedByteArray([0xE0, lsb, msb]))


func record_cc(cc_num: int, value: int, tick_override: int = -1) -> void:
	if not recording or _synth_events.size() >= MAX_EVENTS:
		return
	var cc := clampi(cc_num, 0, 127)
	var v := clampi(value, 0, 127)
	var prev_v: int = int(_last_cc_vals.get(cc, -999))
	if abs(v - prev_v) < 2:
		return
	var prev_t: float = float(_last_cc_times.get(cc, -10.0))
	if (elapsed_seconds - prev_t) < CC_MIN_INTERVAL_SEC:
		return
	_last_cc_vals[cc] = v
	_last_cc_times[cc] = elapsed_seconds
	recorded_cc_count += 1
	var tick := tick_override if tick_override >= 0 else get_current_tick()
	_append_event(_synth_events, tick, PackedByteArray([0xB0, cc, v]))


func _emit_note_on(midi_note: int, velocity: int, tick: int) -> void:
	var n := clampi(midi_note, 0, 127)
	var vel := clampi(velocity, 1, 127)
	if _note_refcounts[n] > 0:
		# Re-articulate cleanly if same note is already held
		_append_event(_synth_events, tick, PackedByteArray([0x80, n, 0x00]))
	_note_refcounts[n] += 1
	recorded_note_count += 1
	_append_event(_synth_events, tick, PackedByteArray([0x90, n, vel]))


func _emit_note_off(midi_note: int, tick: int) -> void:
	var n := clampi(midi_note, 0, 127)
	if _note_refcounts[n] <= 0:
		return
	_note_refcounts[n] -= 1
	if _note_refcounts[n] == 0:
		_append_event(_synth_events, tick, PackedByteArray([0x80, n, 0x00]))


func _append_event(target: Array[Dictionary], tick: int, bytes: PackedByteArray) -> void:
	if target.size() >= MAX_EVENTS:
		return
	_event_seq += 1
	target.append({
		"tick": maxi(tick, 0),
		"order": _event_seq,
		"bytes": bytes,
	})


func _append_tempo_event(target: Array[Dictionary], tick: int, bpm: float) -> void:
	var us_per_q := clampi(int(round(60000000.0 / maxf(bpm, 30.0))), 200000, 2000000)
	_append_event(target, tick, PackedByteArray([
		0xFF, 0x51, 0x03,
		(us_per_q >> 16) & 0xFF,
		(us_per_q >> 8) & 0xFF,
		us_per_q & 0xFF,
	]))


func _append_meta_text(target: Array[Dictionary], tick: int, meta_type: int, text: String) -> void:
	var utf8 := text.to_utf8_buffer()
	var buf := PackedByteArray()
	buf.append(0xFF)
	buf.append(meta_type & 0x7F)
	_write_vlq(buf, utf8.size())
	buf.append_array(utf8)
	_append_event(target, tick, buf)


static func _write_vlq(buf: PackedByteArray, value: int) -> void:
	var v := maxi(value, 0)
	var stack: Array[int] = [v & 0x7F]
	v >>= 7
	while v > 0:
		stack.append((v & 0x7F) | 0x80)
		v >>= 7
	for i in range(stack.size() - 1, -1, -1):
		buf.append(stack[i])


static func _write_u16_be(buf: PackedByteArray, v: int) -> void:
	buf.append((v >> 8) & 0xFF)
	buf.append(v & 0xFF)


static func _write_u32_be(buf: PackedByteArray, v: int) -> void:
	buf.append((v >> 24) & 0xFF)
	buf.append((v >> 16) & 0xFF)
	buf.append((v >> 8) & 0xFF)
	buf.append(v & 0xFF)


static func _encode_track_chunk(events: Array[Dictionary], min_end_tick: int = 0) -> PackedByteArray:
	var sorted := events.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := int(a["tick"])
		var tb := int(b["tick"])
		if ta != tb:
			return ta < tb
		return int(a["order"]) < int(b["order"])
	)

	var track := PackedByteArray()
	var prev_tick: int = 0
	for ev in sorted:
		var t := maxi(int(ev["tick"]), prev_tick)
		var delta_t := t - prev_tick
		prev_tick = t
		_write_vlq(track, delta_t)
		track.append_array(ev["bytes"] as PackedByteArray)

	# Pad End-of-Track to exact loop length when min_end_tick is requested
	var end_delta := maxi(min_end_tick - prev_tick, 0)
	_write_vlq(track, end_delta)
	track.append_array(PackedByteArray([0xFF, 0x2F, 0x00]))

	var chunk := PackedByteArray()
	chunk.append_array(PackedByteArray([0x4D, 0x54, 0x72, 0x6B]))  # "MTrk"
	_write_u32_be(chunk, track.size())
	chunk.append_array(track)
	return chunk


static func _assemble_smf_type1(track_chunks: Array[PackedByteArray]) -> PackedByteArray:
	var out := PackedByteArray()
	out.append_array(PackedByteArray([0x4D, 0x54, 0x68, 0x64]))  # "MThd"
	_write_u32_be(out, 6)                                        # Header length = 6
	_write_u16_be(out, 1)                                        # Format 1 (multi-track synchronous)
	_write_u16_be(out, track_chunks.size())                      # Number of MTrk chunks
	_write_u16_be(out, TPQ)                                      # 480 ticks per quarter note
	for chunk in track_chunks:
		out.append_array(chunk)
	return out


func build_midi_bytes() -> PackedByteArray:
	var tracks: Array[PackedByteArray] = []
	tracks.append(_encode_track_chunk(_tempo_events))
	if recorded_note_count > 0 or recorded_drum_count == 0:
		tracks.append(_encode_track_chunk(_synth_events))
	if recorded_drum_count > 0:
		tracks.append(_encode_track_chunk(_drum_events))
	return _assemble_smf_type1(tracks)


func build_sequencer_midi_data(step_seq: StepSequencer) -> Dictionary:
	if step_seq == null or not step_seq.has_any_data():
		return {"ok": false, "message": "NO STEPS"}

	var total_steps := step_seq.get_total_steps()
	var total_ticks := total_steps * STEP_TICKS
	var bpm := _get_bpm()
	var swing_val := beat_engine.swing if beat_engine != null else 0.0
	var bars := step_seq.bar_count

	# Determine which lanes have data and respect mute unless muting leaves nothing
	var include_synth := not step_seq.synth_muted
	var include_beat := not step_seq.beat_muted
	var synth_has_notes := false
	var beat_has_hits := false
	for s in range(total_steps):
		for r in range(StepSequencer.MELODY_ROWS):
			if step_seq.get_synth_cell(s, r) > 0.05:
				synth_has_notes = true
				break
		for l in range(StepSequencer.DRUM_LANE_COUNT):
			if step_seq.get_beat_cell(s, l) > 0.05:
				beat_has_hits = true
				break
		if synth_has_notes and beat_has_hits:
			break

	if (not include_synth or not synth_has_notes) and (not include_beat or not beat_has_hits):
		include_synth = synth_has_notes
		include_beat = beat_has_hits

	var seq_counter := 0
	var make_ev := func(tick: int, bytes: PackedByteArray) -> Dictionary:
		seq_counter += 1
		return {"tick": maxi(tick, 0), "order": seq_counter, "bytes": bytes}

	# Track 0: Conductor (Tempo + 4/4 Time Signature)
	var t_tempo: Array[Dictionary] = []
	var title_utf8 := ("Neon Wave SEQ %dB" % bars).to_utf8_buffer()
	var title_buf := PackedByteArray([0xFF, 0x03])
	_write_vlq(title_buf, title_utf8.size())
	title_buf.append_array(title_utf8)
	t_tempo.append(make_ev.call(0, title_buf))

	var us_per_q := clampi(int(round(60000000.0 / maxf(bpm, 30.0))), 200000, 2000000)
	t_tempo.append(make_ev.call(0, PackedByteArray([
		0xFF, 0x51, 0x03,
		(us_per_q >> 16) & 0xFF,
		(us_per_q >> 8) & 0xFF,
		us_per_q & 0xFF,
	])))
	t_tempo.append(make_ev.call(0, PackedByteArray([0xFF, 0x58, 0x04, 0x04, 0x02, 0x18, 0x08])))

	# Track 1: Melody (Channel 1 / 0x90 & 0x80)
	var t_melody: Array[Dictionary] = []
	var mel_name := "Neon Wave Melody".to_utf8_buffer()
	var mel_name_buf := PackedByteArray([0xFF, 0x03])
	_write_vlq(mel_name_buf, mel_name.size())
	mel_name_buf.append_array(mel_name)
	t_melody.append(make_ev.call(0, mel_name_buf))
	var seq_prog := synth_engine.get_gm_program_for_patch() if synth_engine != null else 81
	t_melody.append(make_ev.call(0, PackedByteArray([0xC0, clampi(seq_prog, 0, 127)])))
	t_melody.append(make_ev.call(0, PackedByteArray([0xE0, 0x00, 0x40])))
	if synth_engine != null:
		var cut_cc := clampi(int(round(clampf(synth_engine.filter_cutoff, 0.0, 1.0) * 127.0)), 0, 127)
		var res_cc := clampi(int(round(clampf(synth_engine.filter_res, 0.0, 1.0) * 127.0)), 0, 127)
		var rev_cc := clampi(int(round(clampf(synth_engine.reverb_mix, 0.0, 1.0) * 127.0)), 0, 127)
		t_melody.append(make_ev.call(0, PackedByteArray([0xB0, 71, res_cc])))
		t_melody.append(make_ev.call(0, PackedByteArray([0xB0, 74, cut_cc])))
		t_melody.append(make_ev.call(0, PackedByteArray([0xB0, 91, rev_cc])))

	# Track 2: Drums (Channel 10 / 0x99 & 0x89)
	var t_drums: Array[Dictionary] = []
	var drm_name := "Neon Wave Drums".to_utf8_buffer()
	var drm_name_buf := PackedByteArray([0xFF, 0x03])
	_write_vlq(drm_name_buf, drm_name.size())
	drm_name_buf.append_array(drm_name)
	t_drums.append(make_ev.call(0, drm_name_buf))

	var note_count := 0
	var drum_count := 0

	for s in range(total_steps):
		var swing_offset := int(round(swing_val * float(STEP_TICKS))) if (s % 2 == 1) else 0
		var start_tick := clampi(s * STEP_TICKS + swing_offset, 0, total_ticks - 12)

		if include_synth and synth_has_notes:
			var end_tick := mini(start_tick + MELODY_GATE_TICKS, total_ticks)
			var fired := 0
			for r in range(StepSequencer.MELODY_ROWS):
				var v := step_seq.get_synth_cell(s, r)
				if v > 0.05:
					var midi_n := step_seq.get_synth_cell_midi(s, r)
					var scaled_v := v * (0.86 if fired > 0 else 1.0)
					var vel := clampi(int(round(clampf(scaled_v, 0.10, 1.0) * 127.0)), 1, 127)
					t_melody.append(make_ev.call(start_tick, PackedByteArray([0x90, midi_n, vel])))
					t_melody.append(make_ev.call(end_tick, PackedByteArray([0x80, midi_n, 0x00])))
					note_count += 1
					fired += 1
					if fired >= 4:
						break

		if include_beat and beat_has_hits:
			var drum_end := mini(start_tick + DRUM_GATE_TICKS, total_ticks)
			var kv := step_seq.get_beat_cell(s, 0)
			if kv > 0.05:
				var kvel := clampi(int(round(clampf(kv, 0.12, 1.0) * 127.0)), 1, 127)
				t_drums.append(make_ev.call(start_tick, PackedByteArray([0x99, int(GM_DRUM_NOTES["kick"]), kvel])))
				t_drums.append(make_ev.call(drum_end, PackedByteArray([0x89, int(GM_DRUM_NOTES["kick"]), 0x00])))
				drum_count += 1
			var sv := step_seq.get_beat_cell(s, 1)
			if sv > 0.05:
				var svel := clampi(int(round(clampf(sv, 0.12, 1.0) * 127.0)), 1, 127)
				t_drums.append(make_ev.call(start_tick, PackedByteArray([0x99, int(GM_DRUM_NOTES["snare"]), svel])))
				t_drums.append(make_ev.call(drum_end, PackedByteArray([0x89, int(GM_DRUM_NOTES["snare"]), 0x00])))
				drum_count += 1
				if sv >= 0.90:
					var cvel := clampi(int(round(clampf(sv * 0.68, 0.12, 1.0) * 127.0)), 1, 127)
					t_drums.append(make_ev.call(start_tick, PackedByteArray([0x99, int(GM_DRUM_NOTES["clap"]), cvel])))
					t_drums.append(make_ev.call(drum_end, PackedByteArray([0x89, int(GM_DRUM_NOTES["clap"]), 0x00])))
					drum_count += 1
			var hv := step_seq.get_beat_cell(s, 2)
			if hv > 0.05:
				var hvel := clampi(int(round(clampf(hv, 0.12, 1.0) * 127.0)), 1, 127)
				var h_note := int(GM_DRUM_NOTES["hat_o"]) if hv >= 0.92 else int(GM_DRUM_NOTES["hat_c"])
				t_drums.append(make_ev.call(start_tick, PackedByteArray([0x99, h_note, hvel])))
				t_drums.append(make_ev.call(drum_end, PackedByteArray([0x89, h_note, 0x00])))
				drum_count += 1
			var pv := step_seq.get_beat_cell(s, 3)
			if pv > 0.05:
				var pvel := clampi(int(round(clampf(pv, 0.12, 1.0) * 127.0)), 1, 127)
				var p_note := int(GM_DRUM_NOTES["perc"]) if pv >= 0.90 else int(GM_DRUM_NOTES["rim"])
				t_drums.append(make_ev.call(start_tick, PackedByteArray([0x99, p_note, pvel])))
				t_drums.append(make_ev.call(drum_end, PackedByteArray([0x89, p_note, 0x00])))
				drum_count += 1

	if note_count == 0 and drum_count == 0:
		return {"ok": false, "message": "NO STEPS"}

	var tracks: Array[PackedByteArray] = []
	tracks.append(_encode_track_chunk(t_tempo, total_ticks))
	if note_count > 0:
		tracks.append(_encode_track_chunk(t_melody, total_ticks))
	if drum_count > 0:
		tracks.append(_encode_track_chunk(t_drums, total_ticks))

	var bytes := _assemble_smf_type1(tracks)
	return {
		"ok": true,
		"bytes": bytes,
		"notes": note_count,
		"drums": drum_count,
		"bars": bars,
		"bpm": int(round(bpm)),
	}


func _save_or_download_midi(bytes: PackedByteArray, filename: String, extra: Dictionary) -> Dictionary:
	var result := extra.duplicate()
	result["ok"] = true
	result["filename"] = filename
	result["byte_count"] = bytes.size()

	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, filename, "audio/midi")
		last_export_path = filename
		return result

	var dir_path := "user://midi_exports"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var full_path := "%s/%s" % [dir_path, filename]
	var f := FileAccess.open(full_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "message": "SAVE ERR"}
	f.store_buffer(bytes)
	f.close()
	last_export_path = full_path
	result["path"] = full_path
	return result


func export_midi() -> Dictionary:
	if recording:
		stop_recording()
	if not has_midi_data():
		return {"ok": false, "message": "NO NOTES"}

	var bytes := build_midi_bytes()
	_export_counter += 1
	var bpm_int := int(round(_get_bpm()))
	var filename := "neon_wave_live_%dbpm_%02d.mid" % [bpm_int, _export_counter]
	return _save_or_download_midi(bytes, filename, {
		"kind": "live",
		"notes": recorded_note_count,
		"drums": recorded_drum_count,
		"cc": recorded_cc_count,
	})


func export_step_sequencer(step_seq: StepSequencer) -> Dictionary:
	var built := build_sequencer_midi_data(step_seq)
	if not bool(built.get("ok", false)):
		return built
	var bytes: PackedByteArray = built["bytes"] as PackedByteArray
	_export_counter += 1
	var bars := int(built.get("bars", 2))
	var bpm_int := int(built.get("bpm", 118))
	var filename := "neon_wave_seq_%dbars_%dbpm_%02d.mid" % [bars, bpm_int, _export_counter]
	return _save_or_download_midi(bytes, filename, {
		"kind": "seq",
		"notes": int(built.get("notes", 0)),
		"drums": int(built.get("drums", 0)),
		"bars": bars,
	})
