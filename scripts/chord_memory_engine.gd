class_name ChordMemoryEngine
extends Node

## BPM-Locked Chord Memory & Multi-Pad Trigger System for Neon Wave Synth.
## Stores 8 programmable lush chord slots with inversions, extensions, bass-root doubling,
## strum/humanize spread, smart voice-leading smoothing, and tight BPM quantization
## (1-BAR, 1/2-BAR, 1-BEAT, or FREE). Feeds directly into SynthEngine, Arpeggiator,
## Sidechain, Step Sequencer, Launch Pads, and MIDI IN.

signal state_changed
signal slot_triggered(slot_idx: int, label: String, midis: Array[float])
signal slot_captured(slot_idx: int, label: String)

const SLOT_COUNT := 8

enum QuantizeMode {
	BAR = 0,       # 1-BAR (16 sixteenth steps)
	HALF_BAR = 1,  # 1/2-BAR (8 sixteenth steps)
	BEAT = 2,      # 1-BEAT (4 sixteenth steps)
	FREE = 3,      # Immediate
}

const QUANTIZE_NAMES := ["1-BAR", "1/2-BAR", "1-BEAT", "FREE"]
const QUANTIZE_STEPS := [16, 8, 4, 1]

const BANK_NAMES := ["CYBER NOIR", "SYNTHWAVE", "DREAM POP", "NEO SOUL", "DIATONIC KEY"]

const STRUM_PRESETS_MS: Array[float] = [0.0, 14.0, 28.0, 48.0]

const SLOT_COLORS := [
	Color(0.10, 0.92, 1.0),  # Cyan
	Color(0.98, 0.24, 0.86), # Magenta
	Color(0.68, 0.34, 1.0),  # Violet
	Color(1.0, 0.62, 0.14),  # Amber
	Color(0.14, 1.0, 0.72),  # Mint
	Color(0.45, 1.0, 0.24),  # Lime
	Color(1.0, 0.28, 0.44),  # Crimson
	Color(0.38, 0.78, 1.0),  # Ice Blue
]

# Reference engines (wired by Main)
var synth_engine: SynthEngine
var beat_engine: BeatEngine
var step_sequencer: StepSequencer
var midi_recorder: MidiRecorder

# Global Chord Memory Controls
var enabled: bool = false
var learn_armed: bool = false
var auto_cycle: bool = false
var voice_leading: bool = true
var bass_double: bool = true
var key_follow: bool = true
var quantize_mode: int = QuantizeMode.BAR
var strum_ms: float = 14.0
var global_inversion: int = 0  # 0..3
var bank_index: int = 0

# 8 Programmable Chord Memory Slots
# Each slot: { "label": String, "root": int (0..11 relative to key), "intervals": Array[float],
#              "inversion": int, "octave": int, "color_idx": int, "is_custom": bool }
var slots: Array[Dictionary] = []
var selected_slot: int = 0
var active_slot: int = -1
var queued_slot: int = -1
var active_chord_label: String = ""
var last_voiced_midis: Array[float] = []

# Hold / single-touch tracking
var _active_touch_sources: Dictionary = {}  # source_id -> { "slot": int, "midis": Array[float] }
var _learn_buffer_midis: Array[int] = []
var _last_root_semitone: int = -1
var _last_scale_mode: int = -1

# BPM-Locked 16th-note clock (locked to BeatEngine when playing, free-running at BeatEngine.bpm otherwise)
var current_step: int = 0
var _free_step_accum: float = 0.0
var _last_beat_total_steps: int = -1
var _auto_cycle_steps_accum: int = 0
var _auto_source_active: bool = false


func _ready() -> void:
	load_bank(0, false)


func load_bank(idx: int, emit_sig: bool = true) -> void:
	bank_index = clampi(idx, 0, BANK_NAMES.size() - 1)
	slots.clear()

	match bank_index:
		0:  # CYBER NOIR
			slots.append(_make_slot("Cm9",      0,  [0.0, 3.0, 7.0, 10.0, 14.0], 0, 0, 0))
			slots.append(_make_slot("Abmaj7",   8,  [0.0, 4.0, 7.0, 11.0],       0, -1, 1))
			slots.append(_make_slot("Fm11",     5,  [0.0, 3.0, 7.0, 10.0, 17.0], 0, -1, 2))
			slots.append(_make_slot("G7sus4",   7,  [0.0, 5.0, 7.0, 10.0, 14.0], 0, -1, 3))
			slots.append(_make_slot("Ebmaj9",   3,  [0.0, 4.0, 7.0, 11.0, 14.0], 0, 0, 4))
			slots.append(_make_slot("Dbmaj7",   1,  [0.0, 4.0, 7.0, 11.0],       0, 0, 5))
			slots.append(_make_slot("Bbsus2",   10, [0.0, 2.0, 7.0, 12.0],       0, -1, 6))
			slots.append(_make_slot("G7b9",     7,  [0.0, 4.0, 7.0, 10.0, 13.0], 0, -1, 7))
		1:  # SYNTHWAVE
			slots.append(_make_slot("Am9",      9,  [0.0, 3.0, 7.0, 10.0, 14.0], 0, -1, 0))
			slots.append(_make_slot("Fmaj9",    5,  [0.0, 4.0, 7.0, 11.0, 14.0], 0, -1, 1))
			slots.append(_make_slot("Cmaj9",    0,  [0.0, 4.0, 7.0, 11.0, 14.0], 0, 0, 2))
			slots.append(_make_slot("Gadd9",    7,  [0.0, 4.0, 7.0, 14.0],       0, -1, 3))
			slots.append(_make_slot("Dm9",      2,  [0.0, 3.0, 7.0, 10.0, 14.0], 0, 0, 4))
			slots.append(_make_slot("Em7",      4,  [0.0, 3.0, 7.0, 10.0],       0, 0, 5))
			slots.append(_make_slot("F6/9",     5,  [0.0, 4.0, 7.0, 9.0, 14.0],  0, -1, 6))
			slots.append(_make_slot("Esus4",    4,  [0.0, 5.0, 7.0, 10.0],       0, 0, 7))
		2:  # DREAM POP
			slots.append(_make_slot("Fmaj7",    5,  [0.0, 4.0, 7.0, 11.0],       0, -1, 0))
			slots.append(_make_slot("G6",       7,  [0.0, 4.0, 7.0, 9.0],        0, -1, 1))
			slots.append(_make_slot("Em9",      4,  [0.0, 3.0, 7.0, 10.0, 14.0], 0, 0, 2))
			slots.append(_make_slot("Am11",     9,  [0.0, 3.0, 7.0, 10.0, 17.0], 0, -1, 3))
			slots.append(_make_slot("Cmaj9",    0,  [0.0, 4.0, 7.0, 11.0, 14.0], 0, 0, 4))
			slots.append(_make_slot("Dm11",     2,  [0.0, 3.0, 7.0, 10.0, 17.0], 0, 0, 5))
			slots.append(_make_slot("Gsus2",    7,  [0.0, 2.0, 7.0, 12.0],       0, -1, 6))
			slots.append(_make_slot("Cmaj7#11", 0,  [0.0, 4.0, 7.0, 11.0, 18.0], 0, 0, 7))
		3:  # NEO SOUL
			slots.append(_make_slot("Dm9",      2,  [0.0, 3.0, 7.0, 10.0, 14.0], 0, 0, 0))
			slots.append(_make_slot("G13",      7,  [0.0, 4.0, 10.0, 14.0, 21.0],0, -1, 1))
			slots.append(_make_slot("Cmaj9",    0,  [0.0, 4.0, 7.0, 11.0, 14.0], 0, 0, 2))
			slots.append(_make_slot("A7b13",    9,  [0.0, 4.0, 8.0, 10.0, 14.0], 0, -1, 3))
			slots.append(_make_slot("Fm9",      5,  [0.0, 3.0, 7.0, 10.0, 14.0], 0, -1, 4))
			slots.append(_make_slot("Bb13",     10, [0.0, 4.0, 10.0, 14.0, 21.0],0, -1, 5))
			slots.append(_make_slot("Ebmaj9",   3,  [0.0, 4.0, 7.0, 11.0, 14.0], 0, 0, 6))
			slots.append(_make_slot("G7#9",     7,  [0.0, 4.0, 7.0, 10.0, 15.0], 0, -1, 7))
		_:  # DIATONIC KEY (built dynamically from current master Key & Modality/Scale!)
			_build_diatonic_slots()

	selected_slot = clampi(selected_slot, 0, slots.size() - 1)
	if emit_sig:
		state_changed.emit()


func _build_diatonic_slots() -> void:
	slots.clear()
	var sc_mode := synth_engine.scale_mode if synth_engine != null else SynthPresets.ScaleMode.MINOR
	var eff_scale := sc_mode if sc_mode != SynthPresets.ScaleMode.FREE else SynthPresets.ScaleMode.MINOR
	var ivs: Array = SynthPresets.SCALE_INTERVALS.get(eff_scale, [0, 2, 3, 5, 7, 8, 10])
	var n := ivs.size()
	if n < 3:
		ivs = [0, 2, 3, 5, 7, 8, 10]
		n = 7

	for deg in range(SLOT_COUNT):
		var d0 := deg % n
		var oct_shift := 1 if deg >= n else 0
		var r_semi := int(ivs[d0])
		var get_step := func(off: int) -> float:
			var raw := d0 + off
			var o_add := int(floor(float(raw) / float(n))) * 12
			return float(int(ivs[posmod(raw, n)]) + o_add - r_semi)
		var s3: float = get_step.call(2)
		var s5: float = get_step.call(4)
		var s7: float = get_step.call(6) if n >= 7 else (s5 + 3.0)
		var s9: float = get_step.call(1) + 12.0
		var chord_ivs: Array[float] = [0.0, s3, s5, s7]
		if deg % 2 == 0 and s9 <= 16.0:
			chord_ivs.append(s9)
		var qual := _infer_chord_suffix(chord_ivs)
		var root_name: String = SynthPresets.NOTE_NAMES[posmod(r_semi, 12)]
		var oct_off := -1 if r_semi >= 8 else (0 + oct_shift)
		slots.append(_make_slot("%s%s" % [root_name, qual], r_semi, chord_ivs, 0, clampi(oct_off, -1, 1), deg % SLOT_COLORS.size()))


func _make_slot(lbl: String, root_semi: int, ivs: Array, inv: int, oct_off: int, col_idx: int, custom: bool = false) -> Dictionary:
	var f_ivs: Array[float] = []
	for v in ivs:
		f_ivs.append(float(v))
	return {
		"label": lbl,
		"root": posmod(root_semi, 12),
		"intervals": f_ivs,
		"inversion": clampi(inv, 0, 3),
		"octave": clampi(oct_off, -1, 1),
		"color_idx": col_idx % SLOT_COLORS.size(),
		"is_custom": custom,
	}


func get_slot_display_label(slot_idx: int) -> String:
	if slot_idx < 0 or slot_idx >= slots.size():
		return "---"
	var slot: Dictionary = slots[slot_idx]
	var base_lbl := str(slot.get("label", "CHORD"))
	if not key_follow or synth_engine == null:
		return base_lbl
	var key_off := posmod(synth_engine.root_semitone, 12)
	if key_off == 0:
		return base_lbl
	# Transpose display root name cleanly
	var eff_root := posmod(int(slot.get("root", 0)) + key_off, 12)
	var ivs: Array = slot.get("intervals", [0.0, 4.0, 7.0])
	var qual := _infer_chord_suffix(ivs)
	return "%s%s" % [SynthPresets.NOTE_NAMES[eff_root], qual]


func _infer_chord_suffix(ivs: Array) -> String:
	if ivs.size() <= 1:
		return ""
	var has_m3 := false
	var has_M3 := false
	var has_d5 := false
	var has_p5 := false
	var has_a5 := false
	var has_m7 := false
	var has_M7 := false
	var has_sus2 := false
	var has_sus4 := false
	var has_9 := false
	var has_11 := false
	var has_6 := false
	for v in ivs:
		var iv := int(round(float(v)))
		if iv == 2:
			has_sus2 = true
		elif iv == 3:
			has_m3 = true
		elif iv == 4:
			has_M3 = true
		elif iv == 5:
			has_sus4 = true
		elif iv == 6:
			has_d5 = true
		elif iv == 7:
			has_p5 = true
		elif iv == 8:
			has_a5 = true
		elif iv == 9:
			has_6 = true
		elif iv == 10:
			has_m7 = true
		elif iv == 11:
			has_M7 = true
		elif iv == 14:
			has_9 = true
		elif iv == 17:
			has_11 = true

	if has_m3:
		if has_d5 and has_m7:
			return "m7b5"
		if has_d5:
			return "dim"
		if has_11:
			return "m11"
		if has_9 and has_m7:
			return "m9"
		if has_m7:
			return "m7"
		if has_M7:
			return "mM7"
		return "m"
	if has_M3:
		if has_a5:
			return "aug"
		if has_M7 and has_9:
			return "maj9"
		if has_M7:
			return "maj7"
		if has_m7 and has_9:
			return "9"
		if has_m7:
			return "7"
		if has_9:
			return "add9"
		if has_6:
			return "6"
		return ""
	if has_sus4:
		return "7sus4" if has_m7 else "sus4"
	if has_sus2:
		return "sus2"
	if has_p5:
		return "5"
	return "ch"


func compute_slot_midis(slot_idx: int, transpose_midi_override: float = -1.0) -> Array[float]:
	if slot_idx < 0 or slot_idx >= slots.size():
		return []
	var slot: Dictionary = slots[slot_idx]
	var raw_ivs: Array = slot.get("intervals", [0.0, 4.0, 7.0])
	var ivs: Array[float] = []
	for v in raw_ivs:
		ivs.append(float(v))
	if ivs.is_empty():
		ivs = [0.0, 4.0, 7.0]

	var synth_oct := synth_engine.octave if synth_engine != null else 0
	var key_off := posmod(synth_engine.root_semitone, 12) if (key_follow and synth_engine != null) else 0
	var slot_oct := int(slot.get("octave", 0))
	var root_midi := 48.0 + float((synth_oct + slot_oct) * 12) + float(posmod(int(slot.get("root", 0)) + key_off, 12))
	if transpose_midi_override >= 12.0:
		root_midi = transpose_midi_override

	# Apply inversion (slot inversion + global inversion)
	var eff_inv := posmod(int(slot.get("inversion", 0)) + global_inversion, maxi(ivs.size(), 1))
	var voiced: Array[float] = []
	for i in range(ivs.size()):
		var note := root_midi + ivs[i]
		if i < eff_inv:
			note += 12.0
		voiced.append(note)

	# Smart Voice-Leading Smoothing: fold upper notes into nearest octave relative to previous chord centroid
	if voice_leading and not last_voiced_midis.is_empty() and voiced.size() >= 2:
		var prev_sum := 0.0
		for pm in last_voiced_midis:
			prev_sum += pm
		var prev_center := prev_sum / float(last_voiced_midis.size())
		for i in range(voiced.size()):
			var best := voiced[i]
			var best_d := absf(best - prev_center)
			for shift_v in [-12.0, 12.0]:
				var cand: float = voiced[i] + float(shift_v)
				if cand >= 40.0 and cand <= 88.0:
					var d := absf(cand - prev_center)
					if d < best_d - 1.5:
						best_d = d
						best = cand
			voiced[i] = best

	voiced.sort()

	# Bass-Root Doubling: add a solid root an octave below the lowest voicing root
	if bass_double:
		var bass_note := root_midi - 12.0
		while bass_note < 32.0:
			bass_note += 12.0
		while bass_note > 52.0:
			bass_note -= 12.0
		var already_has := false
		for m in voiced:
			if absf(m - bass_note) < 0.5:
				already_has = true
				break
		if not already_has:
			voiced.push_front(bass_note)

	# Clamp to playable MIDI range and cap at 6 notes for clean polyphony
	var out: Array[float] = []
	for m in voiced:
		var cm := clampf(m, 24.0, 108.0)
		if out.size() < 6:
			out.append(cm)
	return out


func trigger_slot(slot_idx: int, immediate: bool = false, velocity: float = 0.85, source_id: String = "cm_pad") -> void:
	if slot_idx < 0 or slot_idx >= slots.size():
		return
	selected_slot = slot_idx
	if immediate or quantize_mode == QuantizeMode.FREE or (beat_engine != null and not beat_engine.playing and not auto_cycle):
		queued_slot = -1
		_fire_slot_now(slot_idx, velocity, source_id)
	else:
		queued_slot = slot_idx
		state_changed.emit()


func stop_all() -> void:
	queued_slot = -1
	active_slot = -1
	active_chord_label = ""
	_auto_source_active = false
	if synth_engine != null:
		synth_engine.release_chord_memory_source("cm_pad")
		synth_engine.release_chord_memory_source("cm_auto")
		for src in _active_touch_sources.keys():
			synth_engine.release_chord_memory_source(str(src))
	_active_touch_sources.clear()
	state_changed.emit()


func _fire_slot_now(slot_idx: int, velocity: float, source_id: String, transpose_midi: float = -1.0) -> void:
	if synth_engine == null or slot_idx < 0 or slot_idx >= slots.size():
		return
	var midis := compute_slot_midis(slot_idx, transpose_midi)
	if midis.is_empty():
		return
	last_voiced_midis = midis.duplicate()
	active_slot = slot_idx
	selected_slot = slot_idx
	active_chord_label = get_slot_display_label(slot_idx)

	synth_engine.trigger_chord_memory_notes(source_id, midis, velocity, strum_ms)

	if step_sequencer != null and step_sequencer.recording:
		for m in midis:
			step_sequencer.capture_synth_note(m, velocity)

	slot_triggered.emit(slot_idx, active_chord_label, midis)
	state_changed.emit()


## Single-touch / Single-MIDI trigger when Chord Memory is enabled
func handle_single_note_on(source_id: String, raw_midi: float, velocity: float) -> bool:
	if learn_armed:
		var m_int := clampi(int(round(raw_midi)), 12, 115)
		if not _learn_buffer_midis.has(m_int):
			_learn_buffer_midis.append(m_int)
			_learn_buffer_midis.sort()
		return false  # Let normal synth sound while learning notes!

	if not enabled or slots.is_empty():
		return false

	# Transpose the currently selected Chord Memory slot to the pressed note!
	var slot_i := clampi(selected_slot, 0, slots.size() - 1)
	var midis := compute_slot_midis(slot_i, raw_midi)
	if midis.is_empty():
		return false
	last_voiced_midis = midis.duplicate()
	active_slot = slot_i
	var root_name: String = SynthPresets.NOTE_NAMES[posmod(int(round(raw_midi)), 12)]
	var ivs: Array = slots[slot_i].get("intervals", [0.0, 4.0, 7.0])
	active_chord_label = "%s%s" % [root_name, _infer_chord_suffix(ivs)]
	_active_touch_sources[source_id] = {"slot": slot_i, "midis": midis}

	if synth_engine != null:
		synth_engine.trigger_chord_memory_notes(source_id, midis, velocity, strum_ms)
	if step_sequencer != null and step_sequencer.recording:
		for m in midis:
			step_sequencer.capture_synth_note(m, velocity)

	slot_triggered.emit(slot_i, active_chord_label, midis)
	state_changed.emit()
	return true


func handle_single_note_off(source_id: String) -> bool:
	if learn_armed and _learn_buffer_midis.size() >= 2:
		capture_midis_to_slot(selected_slot, _learn_buffer_midis)
		_learn_buffer_midis.clear()
		learn_armed = false
		return false
	if not _active_touch_sources.has(source_id):
		return false
	_active_touch_sources.erase(source_id)
	if synth_engine != null:
		synth_engine.release_chord_memory_source(source_id)
	if _active_touch_sources.is_empty() and not _auto_source_active:
		active_slot = -1
		state_changed.emit()
	return true


## Capture currently held synth voices (or explicit MIDI array) into a Chord Memory slot
func capture_held_or_buffer(slot_idx: int = -1) -> Dictionary:
	var target_slot := clampi(slot_idx if slot_idx >= 0 else selected_slot, 0, SLOT_COUNT - 1)
	var collected: Array[int] = []

	if _learn_buffer_midis.size() >= 2:
		collected = _learn_buffer_midis.duplicate()
	elif synth_engine != null:
		var voices := synth_engine.get_visual_voices()
		for v in voices:
			if bool(v.get("active", false)) or bool(v.get("drone", false)):
				var f := float(v.get("freq", 0.0))
				if f > 25.0:
					var m := clampi(int(round(SynthPresets.freq_to_midi(f))), 12, 115)
					if not collected.has(m):
						collected.append(m)

	if collected.size() < 2:
		return {"ok": false, "error": "Hold 2+ notes on synth or MIDI keyboard to capture"}

	return capture_midis_to_slot(target_slot, collected)


func capture_midis_to_slot(slot_idx: int, raw_midis: Array) -> Dictionary:
	var target_slot := clampi(slot_idx, 0, SLOT_COUNT - 1)
	var sorted_m: Array[int] = []
	for mv in raw_midis:
		var mi := clampi(int(round(float(mv))), 12, 115)
		if not sorted_m.has(mi):
			sorted_m.append(mi)
	sorted_m.sort()
	if sorted_m.is_empty():
		return {"ok": false, "error": "No notes to capture"}

	var base_m := sorted_m[0]
	var key_off := posmod(synth_engine.root_semitone, 12) if (key_follow and synth_engine != null) else 0
	var rel_root := posmod(base_m - key_off, 12)
	var ivs: Array[float] = []
	for m in sorted_m:
		var diff := float(m - base_m)
		if diff <= 24.0 and ivs.size() < 6:
			ivs.append(diff)
	if ivs.is_empty():
		ivs = [0.0]

	var root_name: String = SynthPresets.NOTE_NAMES[posmod(base_m, 12)]
	var lbl := "%s%s" % [root_name, _infer_chord_suffix(ivs)]
	var oct_off := clampi(int(floor(float(base_m) / 12.0)) - 4, -1, 1)
	slots[target_slot] = _make_slot(lbl, rel_root, ivs, 0, oct_off, target_slot % SLOT_COLORS.size(), true)
	selected_slot = target_slot
	_learn_buffer_midis.clear()
	learn_armed = false
	slot_captured.emit(target_slot, lbl)
	state_changed.emit()
	return {"ok": true, "slot": target_slot, "label": lbl, "intervals": ivs}


func set_slot_custom(slot_idx: int, label: String, root_semi: int, intervals: Array, inversion: int = 0, octave_off: int = 0) -> void:
	if slot_idx < 0 or slot_idx >= SLOT_COUNT:
		return
	var clean_ivs: Array[float] = []
	for iv in intervals:
		clean_ivs.append(clampf(float(iv), -12.0, 36.0))
	if clean_ivs.is_empty():
		clean_ivs = [0.0, 4.0, 7.0]
	var lbl := label.strip_edges()
	if lbl.is_empty():
		lbl = "%s%s" % [SynthPresets.NOTE_NAMES[posmod(root_semi, 12)], _infer_chord_suffix(clean_ivs)]
	slots[slot_idx] = _make_slot(lbl, root_semi, clean_ivs, inversion, octave_off, slot_idx % SLOT_COLORS.size(), true)
	state_changed.emit()


func set_auto_cycle(on: bool) -> void:
	if auto_cycle == on:
		return
	auto_cycle = on
	_auto_cycle_steps_accum = 0
	if auto_cycle:
		_auto_source_active = true
		var start_idx := selected_slot if selected_slot >= 0 else 0
		_fire_slot_now(start_idx, 0.84, "cm_auto")
	else:
		_auto_source_active = false
		if synth_engine != null:
			synth_engine.release_chord_memory_source("cm_auto")
		active_slot = -1
	state_changed.emit()


func _process(delta: float) -> void:
	# Keep DIATONIC KEY bank synced automatically whenever master Key or Modality changes!
	if synth_engine != null:
		if synth_engine.root_semitone != _last_root_semitone or synth_engine.scale_mode != _last_scale_mode:
			_last_root_semitone = synth_engine.root_semitone
			_last_scale_mode = synth_engine.scale_mode
			if bank_index == 4:
				_build_diatonic_slots()
			state_changed.emit()

	# Advance BPM-locked 16th-note clock
	var bpm := beat_engine.bpm if beat_engine != null else 118.0
	var step_dur := (60.0 / maxf(bpm, 40.0)) * 0.25

	if beat_engine != null and beat_engine.playing:
		var bt := beat_engine.total_steps_elapsed
		if _last_beat_total_steps != bt:
			_last_beat_total_steps = bt
			current_step = posmod(beat_engine.current_step, 16)
			_on_clock_step(current_step)
	else:
		_last_beat_total_steps = -1
		if auto_cycle or queued_slot >= 0:
			_free_step_accum += minf(delta, 0.05)
			if _free_step_accum >= step_dur:
				_free_step_accum = fmod(_free_step_accum, step_dur)
				current_step = (current_step + 1) % 16
				_on_clock_step(current_step)


func _on_clock_step(step_16: int) -> void:
	var q_div: int = QUANTIZE_STEPS[clampi(quantize_mode, 0, QUANTIZE_STEPS.size() - 1)]
	var on_boundary := (q_div <= 1) or (step_16 % q_div == 0)
	if not on_boundary:
		return

	if queued_slot >= 0:
		var next_q := queued_slot
		queued_slot = -1
		_fire_slot_now(next_q, 0.86, "cm_auto" if auto_cycle else "cm_pad")
		return

	if auto_cycle and not slots.is_empty():
		var next_idx := (active_slot + 1) % slots.size()
		_auto_source_active = true
		_fire_slot_now(next_idx, 0.84, "cm_auto")


func export_state() -> Dictionary:
	var slot_list: Array = []
	for i in range(slots.size()):
		var s: Dictionary = slots[i]
		slot_list.append({
			"index": i,
			"label": get_slot_display_label(i),
			"root": int(s.get("root", 0)),
			"intervals": s.get("intervals", []),
			"inversion": int(s.get("inversion", 0)),
			"octave": int(s.get("octave", 0)),
			"is_custom": bool(s.get("is_custom", false)),
		})
	return {
		"enabled": enabled,
		"learn_armed": learn_armed,
		"auto_cycle": auto_cycle,
		"voice_leading": voice_leading,
		"bass_double": bass_double,
		"key_follow": key_follow,
		"quantize_mode": QUANTIZE_NAMES[clampi(quantize_mode, 0, QUANTIZE_NAMES.size() - 1)],
		"strum_ms": strum_ms,
		"inversion": global_inversion,
		"bank": BANK_NAMES[clampi(bank_index, 0, BANK_NAMES.size() - 1)],
		"selected_slot": selected_slot,
		"active_slot": active_slot,
		"active_chord": active_chord_label,
		"slots": slot_list,
	}
