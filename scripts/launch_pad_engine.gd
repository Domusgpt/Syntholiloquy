class_name LaunchPadEngine
extends Node

signal state_changed
signal pad_triggered(pad_idx: int, color: Color)
signal pad_stopped(pad_idx: int)
signal clock_tick(step_16: int)

const PAD_COUNT := 16
const STEPS_PER_BAR := 16

enum PadRole {
	CHORD = 0,
	LOOP = 1,
}

enum QuantizeMode {
	BAR = 0,
	BEAT = 1,
	FREE = 2,
}

enum ChordPlayMode {
	SINGLE = 0,
	PROGRESSION = 1,
}

const QUANTIZE_NAMES := ["1-BAR", "1-BEAT", "FREE"]
const NOTE_NAMES := ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

const CHORD_QUALITIES := [
	{"id": "maj",   "name": "Maj",   "suffix": "",      "semis": [0.0, 4.0, 7.0]},
	{"id": "min",   "name": "Min",   "suffix": "m",     "semis": [0.0, 3.0, 7.0]},
	{"id": "7th",   "name": "7th",   "suffix": "7",     "semis": [0.0, 4.0, 7.0, 10.0]},
	{"id": "maj7",  "name": "Maj7",  "suffix": "maj7",  "semis": [0.0, 4.0, 7.0, 11.0]},
	{"id": "min7",  "name": "Min7",  "suffix": "m7",    "semis": [0.0, 3.0, 7.0, 10.0]},
	{"id": "sus4",  "name": "Sus4",  "suffix": "sus4",  "semis": [0.0, 5.0, 7.0, 12.0]},
	{"id": "dim",   "name": "Dim",   "suffix": "dim7",  "semis": [0.0, 3.0, 6.0, 9.0]},
	{"id": "add9",  "name": "Add9",  "suffix": "add9",  "semis": [0.0, 4.0, 7.0, 14.0]},
	{"id": "min9",  "name": "Min9",  "suffix": "m9",    "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
	{"id": "cyber", "name": "Cyber", "suffix": "m11",   "semis": [0.0, 3.0, 7.0, 10.0, 17.0]},
]

const PROG_PRESETS := [
	{
		"id": "cyber_noir",
		"name": "CYBER NOIR",
		"chords": [
			{"label": "Cm9",    "root": 0,  "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Abmaj7", "root": -4, "semis": [0.0, 4.0, 7.0, 11.0]},
			{"label": "Fm9",    "root": -7, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Gsus4",  "root": -5, "semis": [0.0, 5.0, 7.0, 10.0]},
		],
	},
	{
		"id": "synthwave",
		"name": "SYNTHWAVE",
		"chords": [
			{"label": "Am7",   "root": -3, "semis": [0.0, 3.0, 7.0, 10.0]},
			{"label": "Fmaj7", "root": -7, "semis": [0.0, 4.0, 7.0, 11.0]},
			{"label": "Cmaj9", "root": 0,  "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Gadd9", "root": -5, "semis": [0.0, 4.0, 7.0, 14.0]},
		],
	},
	{
		"id": "dream_pop",
		"name": "DREAM POP",
		"chords": [
			{"label": "Fmaj7", "root": 5,  "semis": [0.0, 4.0, 7.0, 11.0]},
			{"label": "G6",    "root": 7,  "semis": [0.0, 4.0, 7.0, 9.0]},
			{"label": "Em7",   "root": 4,  "semis": [0.0, 3.0, 7.0, 10.0]},
			{"label": "Am9",   "root": 9,  "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
		],
	},
	{
		"id": "jazz_251",
		"name": "JAZZ 2-5-1",
		"chords": [
			{"label": "Dm9",    "root": 2,  "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "G13",    "root": -5, "semis": [0.0, 4.0, 10.0, 14.0]},
			{"label": "Cmaj9",  "root": 0,  "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "A7b9",   "root": -3, "semis": [0.0, 4.0, 7.0, 10.0, 13.0]},
		],
	},
	{
		"id": "neon_pulse",
		"name": "NEON PULSE",
		"chords": [
			{"label": "Cm",     "root": 0,  "semis": [0.0, 3.0, 7.0, 12.0]},
			{"label": "Eb",     "root": 3,  "semis": [0.0, 4.0, 7.0, 12.0]},
			{"label": "Bb",     "root": -2, "semis": [0.0, 4.0, 7.0, 12.0]},
			{"label": "Fm7",    "root": -7, "semis": [0.0, 3.0, 7.0, 10.0]},
		],
	},
	{
		"id": "cosmic_drift",
		"name": "COSMIC",
		"chords": [
			{"label": "Cmaj9",  "root": 0,  "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Em9",    "root": 4,  "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
		],
	},
]

const LOOP_PRESETS := [
	{"id": "cyber_beat",   "name": "CYBER BEAT",  "category": "DRUMS", "beat_idx": 0},
	{"id": "house_pump",   "name": "HOUSE PUMP",  "category": "DRUMS", "beat_idx": 1},
	{"id": "break_drive",  "name": "BREAKBEAT",   "category": "DRUMS", "beat_idx": 2},
	{"id": "trap_half",    "name": "TRAP HALF",   "category": "DRUMS", "beat_idx": 3},
	{"id": "techno_peak",  "name": "TECHNO",      "category": "DRUMS", "beat_idx": 6},
	{"id": "sub_bass",     "name": "SUB BASS",    "category": "BASS",  "notes": [
		[0, 36, 0.95], [2, 36, 0.65], [4, 36, 0.85], [6, 39, 0.78],
		[8, 43, 0.92], [10, 41, 0.72], [12, 39, 0.86], [14, 38, 0.78],
	]},
	{"id": "acid_line",    "name": "ACID LINE",   "category": "BASS",  "notes": [
		[0, 36, 1.0], [1, 48, 0.72], [3, 39, 0.88], [4, 36, 0.76],
		[6, 43, 0.95], [7, 46, 0.74], [8, 36, 0.96], [10, 41, 0.84],
		[11, 48, 0.78], [12, 39, 0.90], [14, 43, 0.86], [15, 46, 0.72],
	]},
	{"id": "neon_arp",     "name": "NEON ARP",    "category": "ARP",   "notes": [
		[0, 60, 0.88], [1, 63, 0.70], [2, 67, 0.82], [3, 70, 0.74],
		[4, 72, 0.92], [5, 70, 0.68], [6, 67, 0.80], [7, 63, 0.72],
		[8, 60, 0.88], [9, 65, 0.72], [10, 67, 0.84], [11, 72, 0.78],
		[12, 75, 0.94], [13, 72, 0.70], [14, 67, 0.82], [15, 63, 0.74],
	]},
	{"id": "synth_stabs",  "name": "CHORD STAB",  "category": "SYNTH", "notes": [
		[0, 60, 0.85], [0, 63, 0.78], [0, 67, 0.80],
		[3, 60, 0.74], [3, 63, 0.70], [3, 67, 0.72],
		[6, 65, 0.86], [6, 68, 0.78], [6, 72, 0.82],
		[10, 62, 0.82], [10, 67, 0.76], [10, 70, 0.78],
		[14, 63, 0.88], [14, 67, 0.80], [14, 70, 0.84],
	]},
	{"id": "custom_seq",   "name": "CUSTOM SEQ",  "category": "CAPTURED", "custom": true},
]

const PAD_COLORS := [
	Color(0.10, 0.92, 1.0),  # 0 Cyan
	Color(0.98, 0.24, 0.86), # 1 Magenta
	Color(0.45, 1.0, 0.24),  # 2 Lime
	Color(1.0, 0.62, 0.14),  # 3 Amber
	Color(0.68, 0.34, 1.0),  # 4 Violet
	Color(0.14, 1.0, 0.72),  # 5 Mint
	Color(1.0, 0.24, 0.42),  # 6 Crimson
	Color(0.38, 0.78, 1.0),  # 7 Ice Blue
]

var synth_engine: SynthEngine
var beat_engine: BeatEngine
var step_sequencer: StepSequencer
var midi_recorder: MidiRecorder

var quantize_mode: int = QuantizeMode.BAR
var chord_solo_mode: bool = true  # Exclusive chord-pad switching for clean harmonic transitions

var pads: Array[Dictionary] = []

# Runtime playback states per pad (index 0..15)
var _pad_active: Array[bool] = []
var _pad_queued_action: Array[int] = []   # 0=none, 1=queue_start, -1=queue_stop
var _pad_prog_step: Array[int] = []
var _pad_voice_ids: Array[Array] = []
var _pad_pulse: Array[float] = []         # Visual trigger/beat flash 0..1
var _pad_held: Array[bool] = []

# Master 16th-note clock (locked to BeatEngine when playing, free-running at BeatEngine.bpm otherwise)
var current_step: int = 0
var step_phase: float = 0.0
var beat_phase: float = 0.0
var bar_phase: float = 0.0
var total_steps_elapsed: int = 0
var _free_step_accum: float = 0.0
var _last_beat_total_steps: int = -1
var _active_chord_label: String = ""


func _ready() -> void:
	_pad_active.resize(PAD_COUNT)
	_pad_queued_action.resize(PAD_COUNT)
	_pad_prog_step.resize(PAD_COUNT)
	_pad_voice_ids.resize(PAD_COUNT)
	_pad_pulse.resize(PAD_COUNT)
	_pad_held.resize(PAD_COUNT)
	for i in range(PAD_COUNT):
		_pad_active[i] = false
		_pad_queued_action[i] = 0
		_pad_prog_step[i] = 0
		_pad_voice_ids[i] = []
		_pad_pulse[i] = 0.0
		_pad_held[i] = false
	reset_default_pads()


func reset_default_pads() -> void:
	stop_all()
	pads.clear()
	# Row 0 (Pads 0-3): Individual Lush Chords (C minor / cyberpunk palette)
	pads.append(_make_chord_pad("Cm9",    0, 8, 0, ChordPlayMode.SINGLE, 0, true, 0))   # Cm9 (Cyan)
	pads.append(_make_chord_pad("Abmaj7", 8, 3, -1, ChordPlayMode.SINGLE, 0, true, 1))  # Abmaj7 (Magenta)
	pads.append(_make_chord_pad("Fm9",    5, 8, -1, ChordPlayMode.SINGLE, 0, true, 4))  # Fm9 (Violet)
	pads.append(_make_chord_pad("Gsus4",  7, 5, -1, ChordPlayMode.SINGLE, 0, true, 3))  # Gsus4 (Amber)

	# Row 1 (Pads 4-7): Mini 2-4 Chord Progressions (auto-cycle on bar!)
	pads.append(_make_chord_pad("CYBER PROG", 0, 8, 0, ChordPlayMode.PROGRESSION, 0, true, 0))
	pads.append(_make_chord_pad("SYNTHWAVE",  0, 4, 0, ChordPlayMode.PROGRESSION, 1, true, 1))
	pads.append(_make_chord_pad("DREAM POP",  0, 3, 0, ChordPlayMode.PROGRESSION, 2, true, 5))
	pads.append(_make_chord_pad("JAZZ 2-5-1", 0, 4, 0, ChordPlayMode.PROGRESSION, 3, true, 3))

	# Row 2 (Pads 8-11): Drum Backing Loops
	pads.append(_make_loop_pad("CYBER BEAT", 0, 2))  # Lime
	pads.append(_make_loop_pad("HOUSE PUMP", 1, 5))  # Mint
	pads.append(_make_loop_pad("TRAP HALF",  3, 6))  # Crimson
	pads.append(_make_loop_pad("TECHNO",     4, 3))  # Amber

	# Row 3 (Pads 12-15): Bass, Acid, Arp & Seq Backing Loops
	pads.append(_make_loop_pad("SUB BASS",   5, 7))  # Ice Blue
	pads.append(_make_loop_pad("ACID LINE",  6, 2))  # Lime
	pads.append(_make_loop_pad("NEON ARP",   7, 4))  # Violet
	pads.append(_make_loop_pad("CHORD STAB", 8, 1))  # Magenta

	state_changed.emit()


func _make_chord_pad(lbl: String, root_note: int, qual_idx: int, oct_off: int, play_mode: int, prog_idx: int, latch: bool, col_idx: int) -> Dictionary:
	return {
		"role": PadRole.CHORD,
		"label": lbl,
		"custom_label": false,
		"color_idx": col_idx % PAD_COLORS.size(),
		"chord_mode": play_mode,
		"root": posmod(root_note, 12),
		"quality": clampi(qual_idx, 0, CHORD_QUALITIES.size() - 1),
		"octave": clampi(oct_off, -1, 1),
		"prog_preset": clampi(prog_idx, 0, PROG_PRESETS.size() - 1),
		"latch": latch,
		"loop_preset": 0,
		"custom_loop": {},
	}


func _make_loop_pad(lbl: String, loop_idx: int, col_idx: int) -> Dictionary:
	return {
		"role": PadRole.LOOP,
		"label": lbl,
		"custom_label": false,
		"color_idx": col_idx % PAD_COLORS.size(),
		"chord_mode": ChordPlayMode.SINGLE,
		"root": 0,
		"quality": 4,
		"octave": 0,
		"prog_preset": 0,
		"latch": true,
		"loop_preset": clampi(loop_idx, 0, LOOP_PRESETS.size() - 1),
		"custom_loop": {},
	}


func get_pad(idx: int) -> Dictionary:
	return pads[clampi(idx, 0, PAD_COUNT - 1)]


func get_pad_color(idx: int) -> Color:
	var p := get_pad(idx)
	return PAD_COLORS[clampi(int(p.get("color_idx", 0)), 0, PAD_COLORS.size() - 1)]


func is_pad_active(idx: int) -> bool:
	return _pad_active[clampi(idx, 0, PAD_COUNT - 1)]


func get_pad_queued(idx: int) -> int:
	return _pad_queued_action[clampi(idx, 0, PAD_COUNT - 1)]


func get_pad_pulse(idx: int) -> float:
	return _pad_pulse[clampi(idx, 0, PAD_COUNT - 1)]


func get_pad_prog_step(idx: int) -> int:
	return _pad_prog_step[clampi(idx, 0, PAD_COUNT - 1)]


func get_active_chord_label() -> String:
	return _active_chord_label


func has_any_active_or_queued() -> bool:
	for i in range(PAD_COUNT):
		if _pad_active[i] or _pad_queued_action[i] != 0:
			return true
	return false


func get_quantize_countdown_progress() -> float:
	if quantize_mode == QuantizeMode.FREE:
		return 1.0
	if quantize_mode == QuantizeMode.BEAT:
		return clampf(beat_phase, 0.0, 1.0)
	return clampf(bar_phase, 0.0, 1.0)


func compute_auto_label(pad: Dictionary) -> String:
	var role := int(pad.get("role", PadRole.CHORD))
	if role == PadRole.CHORD:
		var cm := int(pad.get("chord_mode", ChordPlayMode.SINGLE))
		if cm == ChordPlayMode.PROGRESSION:
			var pi := clampi(int(pad.get("prog_preset", 0)), 0, PROG_PRESETS.size() - 1)
			return str(PROG_PRESETS[pi].get("name", "PROG"))
		var r_idx := posmod(int(pad.get("root", 0)), 12)
		var q_idx := clampi(int(pad.get("quality", 0)), 0, CHORD_QUALITIES.size() - 1)
		return "%s%s" % [NOTE_NAMES[r_idx], str(CHORD_QUALITIES[q_idx].get("suffix", ""))]
	var li := clampi(int(pad.get("loop_preset", 0)), 0, LOOP_PRESETS.size() - 1)
	if li == LOOP_PRESETS.size() - 1 and not (pad.get("custom_loop", {}) as Dictionary).is_empty():
		return str((pad["custom_loop"] as Dictionary).get("name", "CAPTURED"))
	return str(LOOP_PRESETS[li].get("name", "LOOP"))


func get_pad_subtitle(idx: int) -> String:
	var p := get_pad(idx)
	var role := int(p.get("role", PadRole.CHORD))
	if role == PadRole.CHORD:
		var cm := int(p.get("chord_mode", ChordPlayMode.SINGLE))
		if cm == ChordPlayMode.PROGRESSION:
			var pi := clampi(int(p.get("prog_preset", 0)), 0, PROG_PRESETS.size() - 1)
			var chords: Array = PROG_PRESETS[pi].get("chords", [])
			if chords.is_empty():
				return "4-BAR PROG"
			if _pad_active[idx]:
				var st := posmod(_pad_prog_step[idx], chords.size())
				return "NOW: %s (%d/%d)" % [str((chords[st] as Dictionary).get("label", "")), st + 1, chords.size()]
			var parts: Array[String] = []
			for c in chords:
				parts.append(str((c as Dictionary).get("label", "")))
			return "·".join(parts)
		var q_idx := clampi(int(p.get("quality", 0)), 0, CHORD_QUALITIES.size() - 1)
		var trig_tag := "LATCH" if bool(p.get("latch", true)) else "HOLD"
		return "%s · %s" % [str(CHORD_QUALITIES[q_idx].get("name", "")).to_upper(), trig_tag]
	var li := clampi(int(p.get("loop_preset", 0)), 0, LOOP_PRESETS.size() - 1)
	var lp: Dictionary = LOOP_PRESETS[li]
	if bool(lp.get("custom", false)):
		var cl: Dictionary = p.get("custom_loop", {})
		if cl.is_empty():
			return "TAP CAPTURE"
		return "%d-BAR CAPTURED" % int(cl.get("bars", 1))
	return "%s LOOP" % str(lp.get("category", "GROOVE"))


func set_pad_field(idx: int, key: String, value: Variant) -> void:
	var i := clampi(idx, 0, PAD_COUNT - 1)
	var p := pads[i]
	var was_active := _pad_active[i]
	if key == "role" and int(value) != int(p.get("role", PadRole.CHORD)) and was_active:
		_deactivate_pad_now(i)
	p[key] = value
	if key == "label":
		p["custom_label"] = not str(value).strip_edges().is_empty()
		if not p["custom_label"]:
			p["label"] = compute_auto_label(p)
	elif key in ["role", "chord_mode", "root", "quality", "prog_preset", "loop_preset"]:
		if not bool(p.get("custom_label", false)):
			p["label"] = compute_auto_label(p)
	if was_active and int(p.get("role", PadRole.CHORD)) == PadRole.CHORD and key in ["root", "quality", "octave", "chord_mode", "prog_preset"]:
		_retrigger_chord_pad_notes(i)
	state_changed.emit()


func capture_current_to_pad(idx: int) -> String:
	var i := clampi(idx, 0, PAD_COUNT - 1)
	var p := pads[i]
	var role := int(p.get("role", PadRole.CHORD))
	if role == PadRole.CHORD:
		if synth_engine != null and synth_engine.is_smart_chord_active():
			var mapped_prog := clampi(synth_engine.chord_prog_index - 1, 0, PROG_PRESETS.size() - 1)
			p["chord_mode"] = ChordPlayMode.PROGRESSION
			p["prog_preset"] = mapped_prog
			p["custom_label"] = false
			p["label"] = compute_auto_label(p)
			state_changed.emit()
			return "CAPTURED %s" % str(p["label"])
		var root_n := 0
		if synth_engine != null and synth_engine.primary_freq > 20.0:
			var midi := int(round(SynthPresets.freq_to_midi(synth_engine.primary_freq)))
			root_n = posmod(midi, 12)
		var q_idx := 4  # Min7 default
		if synth_engine != null:
			var is_maj := SynthPresets.is_major_third_scale(synth_engine.scale_mode)
			if is_maj:
				q_idx = 3  # Maj7
			elif synth_engine.chord_mode == SynthPresets.ChordMode.TRIAD:
				q_idx = 0 if is_maj else 1
			elif synth_engine.chord_mode == SynthPresets.ChordMode.SEVENTH:
				q_idx = 3 if is_maj else 4
		p["chord_mode"] = ChordPlayMode.SINGLE
		p["root"] = root_n
		p["quality"] = q_idx
		p["octave"] = clampi(synth_engine.octave if synth_engine != null else 0, -1, 1)
		p["custom_label"] = false
		p["label"] = compute_auto_label(p)
		if _pad_active[i]:
			_retrigger_chord_pad_notes(i)
		state_changed.emit()
		return "CAPTURED %s" % str(p["label"])

	# Capture LOOP pad: prefer StepSequencer if it has data, else snapshot BeatEngine pattern!
	if step_sequencer != null and step_sequencer.has_any_data():
		var bars := clampi(step_sequencer.bar_count, 1, 4)
		var total := bars * STEPS_PER_BAR
		var notes_list: Array = []
		var drums_list: Array = []
		for s in range(total):
			for r in range(StepSequencer.MELODY_ROWS):
				var v := step_sequencer.get_synth_cell(s, r)
				if v > 0.05:
					notes_list.append([s, step_sequencer.get_synth_cell_midi(s, r), snappedf(v, 0.05)])
			for l in range(StepSequencer.DRUM_LANE_COUNT):
				var dv := step_sequencer.get_beat_cell(s, l)
				if dv > 0.05:
					drums_list.append([s, StepSequencer.DRUM_LANES[l], snappedf(dv, 0.05)])
		p["loop_preset"] = LOOP_PRESETS.size() - 1
		p["custom_loop"] = {
			"name": "SEQ %dB" % bars,
			"bars": bars,
			"notes": notes_list,
			"drums": drums_list,
		}
		p["custom_label"] = false
		p["label"] = "SEQ %dB" % bars
		state_changed.emit()
		return "CAPTURED SEQ %dB" % bars

	if beat_engine != null:
		var pat_name := beat_engine.get_pattern_name()
		var drums_list: Array = []
		for s in range(STEPS_PER_BAR):
			for lane in ["kick", "snare", "hat", "perc"]:
				var dv := beat_engine.get_lane_step_value(lane, s)
				if dv > 0.05:
					drums_list.append([s, lane, snappedf(dv, 0.05)])
		p["loop_preset"] = LOOP_PRESETS.size() - 1
		p["custom_loop"] = {
			"name": "%s BEAT" % pat_name,
			"bars": 1,
			"notes": [],
			"drums": drums_list,
		}
		p["custom_label"] = false
		p["label"] = "%s BEAT" % pat_name
		state_changed.emit()
		return "CAPTURED %s" % pat_name

	return "NOTHING TO CAPTURE"


func press_pad(idx: int) -> void:
	var i := clampi(idx, 0, PAD_COUNT - 1)
	if synth_engine != null:
		synth_engine.ensure_audio_started()
	if beat_engine != null:
		beat_engine.ensure_audio_started()

	_pad_held[i] = true
	var p := pads[i]
	var role := int(p.get("role", PadRole.CHORD))

	# Momentary HOLD chord pads always fire immediately & release on lift
	if role == PadRole.CHORD and not bool(p.get("latch", true)):
		_activate_pad_now(i)
		state_changed.emit()
		return

	# Latched Chord or Loop pad: toggle with quantization
	if _pad_active[i]:
		if _pad_queued_action[i] == -1:
			_pad_queued_action[i] = 0  # Cancel pending stop
		elif quantize_mode == QuantizeMode.FREE or not _is_any_clock_running():
			_deactivate_pad_now(i)
		else:
			_pad_queued_action[i] = -1
	else:
		if _pad_queued_action[i] == 1:
			_pad_queued_action[i] = 0  # Cancel pending launch
		elif quantize_mode == QuantizeMode.FREE or not _is_any_clock_running():
			_activate_pad_now(i)
		else:
			# If chord solo mode is on, cancel other queued chord launches
			if role == PadRole.CHORD and chord_solo_mode:
				for j in range(PAD_COUNT):
					if j != i and int(pads[j].get("role", PadRole.CHORD)) == PadRole.CHORD and _pad_queued_action[j] == 1:
						_pad_queued_action[j] = 0
			_pad_queued_action[i] = 1
	state_changed.emit()


func release_pad(idx: int) -> void:
	var i := clampi(idx, 0, PAD_COUNT - 1)
	_pad_held[i] = false
	var p := pads[i]
	if int(p.get("role", PadRole.CHORD)) == PadRole.CHORD and not bool(p.get("latch", true)):
		if _pad_active[i]:
			_deactivate_pad_now(i)
			state_changed.emit()


func release_momentary_pads() -> void:
	var changed := false
	for i in range(PAD_COUNT):
		if _pad_held[i]:
			_pad_held[i] = false
			if int(pads[i].get("role", PadRole.CHORD)) == PadRole.CHORD and not bool(pads[i].get("latch", true)):
				if _pad_active[i]:
					_deactivate_pad_now(i)
					changed = true
	if changed:
		state_changed.emit()


func stop_all() -> void:
	for i in range(PAD_COUNT):
		_pad_queued_action[i] = 0
		_pad_held[i] = false
		if _pad_active[i]:
			_deactivate_pad_now(i)
	_active_chord_label = ""
	state_changed.emit()


func _is_any_clock_running() -> bool:
	if beat_engine != null and beat_engine.playing:
		return true
	if step_sequencer != null and step_sequencer.playing:
		return true
	for i in range(PAD_COUNT):
		if _pad_active[i]:
			return true
	return false


func _activate_pad_now(idx: int) -> void:
	var p := pads[idx]
	var role := int(p.get("role", PadRole.CHORD))

	# Exclusive chord handoff so progressions sound lush and never muddy
	if role == PadRole.CHORD and chord_solo_mode:
		for j in range(PAD_COUNT):
			if j != idx and int(pads[j].get("role", PadRole.CHORD)) == PadRole.CHORD and _pad_active[j]:
				_deactivate_pad_now(j)

	# Exclusive drum-loop handoff so two drum kits don't clash
	if role == PadRole.LOOP and _is_drum_loop_pad(p):
		for j in range(PAD_COUNT):
			if j != idx and int(pads[j].get("role", PadRole.CHORD)) == PadRole.LOOP and _pad_active[j] and _is_drum_loop_pad(pads[j]):
				_deactivate_pad_now(j)

	var was_running := _is_any_clock_running()
	_pad_active[idx] = true
	_pad_queued_action[idx] = 0
	_pad_prog_step[idx] = 0
	_pad_pulse[idx] = 1.0

	if not was_running:
		current_step = 0
		total_steps_elapsed = 0
		_free_step_accum = 0.0
		step_phase = 0.0
		beat_phase = 0.0
		bar_phase = 0.0

	if role == PadRole.CHORD:
		_retrigger_chord_pad_notes(idx)
	else:
		# Fire step 0 immediately when starting fresh
		if not was_running:
			_fire_loop_pad_step(idx, 0)

	pad_triggered.emit(idx, get_pad_color(idx))


func _deactivate_pad_now(idx: int) -> void:
	_pad_active[idx] = false
	_pad_queued_action[idx] = 0
	_release_pad_voices(idx)
	_refresh_active_chord_label()
	pad_stopped.emit(idx)


func _release_pad_voices(idx: int) -> void:
	var vids: Array = _pad_voice_ids[idx]
	if synth_engine != null:
		for vid in vids:
			synth_engine.release_voice_direct(str(vid))
	vids.clear()


func _retrigger_chord_pad_notes(idx: int) -> void:
	_release_pad_voices(idx)
	if synth_engine == null:
		return
	var p := pads[idx]
	var cm := int(p.get("chord_mode", ChordPlayMode.SINGLE))
	var base_oct := int(p.get("octave", 0)) + synth_engine.octave
	var base_midi := SynthPresets.BASE_MIDI + float(clampi(base_oct, -2, 2)) * 12.0
	var root_midi := base_midi + float(posmod(int(p.get("root", 0)), 12))
	var semis: Array = [0.0, 3.0, 7.0]
	var c_label := str(p.get("label", "CHORD"))

	if cm == ChordPlayMode.PROGRESSION:
		var pi := clampi(int(p.get("prog_preset", 0)), 0, PROG_PRESETS.size() - 1)
		var chords: Array = PROG_PRESETS[pi].get("chords", [])
		if not chords.is_empty():
			var c_dict: Dictionary = chords[posmod(_pad_prog_step[idx], chords.size())]
			root_midi = base_midi + float(posmod(synth_engine.root_semitone, 12)) + float(c_dict.get("root", 0.0))
			semis = c_dict.get("semis", [0.0, 3.0, 7.0])
			c_label = str(c_dict.get("label", c_label))
	else:
		var q_idx := clampi(int(p.get("quality", 0)), 0, CHORD_QUALITIES.size() - 1)
		semis = CHORD_QUALITIES[q_idx].get("semis", [0.0, 3.0, 7.0])

	var n_count := mini(semis.size(), 5)
	var col_idx := clampi(int(p.get("color_idx", 0)), 0, SynthPresets.VOICE_COLORS.size() - 1)
	var vids: Array = _pad_voice_ids[idx]
	var vel := clampf(0.84 - float(maxi(n_count - 3, 0)) * 0.06, 0.62, 0.86)
	for k in range(n_count):
		var m := clampf(root_midi + float(semis[k]), 28.0, 96.0)
		var pan := lerpf(-0.42, 0.42, float(k) / float(maxi(n_count - 1, 1))) if n_count > 1 else 0.0
		var vid := "lpad_%d_%d" % [idx, k]
		synth_engine.trigger_pad_note(vid, m, vel, pan, col_idx)
		vids.append(vid)

	_active_chord_label = c_label
	_pad_pulse[idx] = 1.0


func _refresh_active_chord_label() -> void:
	_active_chord_label = ""
	for i in range(PAD_COUNT):
		if _pad_active[i] and int(pads[i].get("role", PadRole.CHORD)) == PadRole.CHORD:
			var p := pads[i]
			if int(p.get("chord_mode", ChordPlayMode.SINGLE)) == ChordPlayMode.PROGRESSION:
				var pi := clampi(int(p.get("prog_preset", 0)), 0, PROG_PRESETS.size() - 1)
				var chords: Array = PROG_PRESETS[pi].get("chords", [])
				if not chords.is_empty():
					_active_chord_label = str((chords[posmod(_pad_prog_step[i], chords.size())] as Dictionary).get("label", ""))
					return
			_active_chord_label = str(p.get("label", ""))
			return


func _is_drum_loop_pad(p: Dictionary) -> bool:
	var li := clampi(int(p.get("loop_preset", 0)), 0, LOOP_PRESETS.size() - 1)
	return str(LOOP_PRESETS[li].get("category", "")) == "DRUMS"


func _fire_loop_pad_step(idx: int, step_total: int) -> void:
	var p := pads[idx]
	var li := clampi(int(p.get("loop_preset", 0)), 0, LOOP_PRESETS.size() - 1)
	var lp: Dictionary = LOOP_PRESETS[li]
	var bpm := beat_engine.bpm if beat_engine != null else 118.0
	var step_sec := 60.0 / (maxf(bpm, 60.0) * 4.0)
	var note_dur := clampf(step_sec * 0.88, 0.055, 0.28)
	var col_idx := clampi(int(p.get("color_idx", 0)), 0, SynthPresets.VOICE_COLORS.size() - 1)
	var hit_any := false

	var rec_midi := midi_recorder != null and midi_recorder.recording

	if bool(lp.get("custom", false)):
		var cl: Dictionary = p.get("custom_loop", {})
		if cl.is_empty():
			return
		var bars := clampi(int(cl.get("bars", 1)), 1, 4)
		var s_mod := posmod(step_total, bars * STEPS_PER_BAR)
		var notes_arr: Array = cl.get("notes", [])
		for n_item in notes_arr:
			if int(n_item[0]) == s_mod and synth_engine != null:
				synth_engine.trigger_sequencer_note(float(n_item[1]), float(n_item[2]), note_dur, col_idx)
				hit_any = true
		var drums_arr: Array = cl.get("drums", [])
		for d_item in drums_arr:
			if int(d_item[0]) == s_mod and beat_engine != null:
				var did := str(d_item[1])
				var norm_did := "hat_c" if did == "hat" else did
				var dvel := float(d_item[2])
				beat_engine.trigger_drum(norm_did, dvel, true)
				if rec_midi:
					midi_recorder.record_drum_hit(norm_did, dvel)
				hit_any = true
	elif lp.has("beat_idx"):
		var s16 := posmod(step_total, STEPS_PER_BAR)
		var pat: Dictionary = BeatPresets.get_pattern(int(lp["beat_idx"]))
		var steps_d: Dictionary = pat.get("steps", {})
		if beat_engine != null:
			for key_name in ["kick", "snare", "clap", "hat_c", "hat_o", "rim", "perc"]:
				var arr: Array = steps_d.get(key_name, [])
				if s16 < arr.size() and float(arr[s16]) > 0.05:
					var dvel := float(arr[s16])
					beat_engine.trigger_drum(key_name, dvel, true)
					if rec_midi:
						midi_recorder.record_drum_hit(key_name, dvel)
					hit_any = true
	elif lp.has("notes"):
		var s16 := posmod(step_total, STEPS_PER_BAR)
		var oct_shift := float(synth_engine.octave if synth_engine != null else 0) * 12.0
		var lp_cat := str(lp.get("category", ""))
		var stem_hint := 1 if lp_cat == "BASS" else (2 if lp_cat == "SYNTH" else 0)
		var notes_arr: Array = lp["notes"]
		for n_item in notes_arr:
			if int(n_item[0]) == s16 and synth_engine != null:
				var m := clampf(float(n_item[1]) + oct_shift, 24.0, 96.0)
				synth_engine.trigger_sequencer_note(m, float(n_item[2]), note_dur, col_idx, stem_hint)
				hit_any = true

	if hit_any:
		_pad_pulse[idx] = maxf(_pad_pulse[idx], 0.85 if (step_total % 4 == 0) else 0.52)


func _on_step_tick(step_total: int) -> void:
	var s16 := posmod(step_total, STEPS_PER_BAR)
	var is_beat_boundary := (s16 % 4 == 0)
	var is_bar_boundary := (s16 == 0)

	# Process quantized launches/stops on boundary
	var should_flush := (
		(quantize_mode == QuantizeMode.BAR and is_bar_boundary)
		or (quantize_mode == QuantizeMode.BEAT and is_beat_boundary)
	)
	var changed := false
	if should_flush:
		for i in range(PAD_COUNT):
			if _pad_queued_action[i] == -1:
				_deactivate_pad_now(i)
				changed = true
		for i in range(PAD_COUNT):
			if _pad_queued_action[i] == 1:
				_activate_pad_now(i)
				changed = true

	# Advance chord progressions on bar boundaries & trigger active loop pads on every 16th
	for i in range(PAD_COUNT):
		if not _pad_active[i]:
			continue
		var p := pads[i]
		var role := int(p.get("role", PadRole.CHORD))
		if role == PadRole.CHORD:
			if is_bar_boundary and int(p.get("chord_mode", ChordPlayMode.SINGLE)) == ChordPlayMode.PROGRESSION:
				var pi := clampi(int(p.get("prog_preset", 0)), 0, PROG_PRESETS.size() - 1)
				var chords: Array = PROG_PRESETS[pi].get("chords", [])
				if chords.size() > 1:
					_pad_prog_step[i] = (_pad_prog_step[i] + 1) % chords.size()
					_retrigger_chord_pad_notes(i)
					changed = true
			elif is_beat_boundary:
				_pad_pulse[i] = maxf(_pad_pulse[i], 0.48)
		else:
			_fire_loop_pad_step(i, step_total)

	clock_tick.emit(s16)
	if changed:
		state_changed.emit()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	for i in range(PAD_COUNT):
		if _pad_pulse[i] > 0.0:
			_pad_pulse[i] = maxf(0.0, _pad_pulse[i] - dt * 3.4)

	# Sync to BeatEngine master clock when playing; otherwise run internal BPM clock
	if beat_engine != null and beat_engine.playing:
		var bt := beat_engine.total_steps_elapsed
		if _last_beat_total_steps < 0:
			_last_beat_total_steps = bt
		elif bt != _last_beat_total_steps:
			var steps_diff := clampi(bt - _last_beat_total_steps, 1, 4)
			for k in range(1, steps_diff + 1):
				total_steps_elapsed = _last_beat_total_steps + k
				current_step = posmod(total_steps_elapsed, STEPS_PER_BAR)
				_on_step_tick(total_steps_elapsed)
			_last_beat_total_steps = bt
		step_phase = beat_engine.step_phase
		beat_phase = beat_engine.beat_phase
		bar_phase = beat_engine.bar_phase
	else:
		_last_beat_total_steps = -1
		var bpm := beat_engine.bpm if beat_engine != null else 118.0
		var step_sec := 60.0 / (maxf(bpm, 60.0) * 4.0)
		_free_step_accum += dt
		var safety := 0
		while _free_step_accum >= step_sec and safety < 4:
			_free_step_accum -= step_sec
			total_steps_elapsed += 1
			current_step = posmod(total_steps_elapsed, STEPS_PER_BAR)
			_on_step_tick(total_steps_elapsed)
			safety += 1
		step_phase = clampf(_free_step_accum / maxf(step_sec, 0.01), 0.0, 1.0)
		beat_phase = clampf((float(current_step % 4) + step_phase) * 0.25, 0.0, 1.0)
		bar_phase = clampf((float(current_step) + step_phase) / float(STEPS_PER_BAR), 0.0, 1.0)


func serialize_state() -> Dictionary:
	var pad_arr: Array = []
	for p in pads:
		pad_arr.append({
			"role": int(p.get("role", PadRole.CHORD)),
			"label": str(p.get("label", "")),
			"custom_label": bool(p.get("custom_label", false)),
			"color_idx": int(p.get("color_idx", 0)),
			"chord_mode": int(p.get("chord_mode", ChordPlayMode.SINGLE)),
			"root": int(p.get("root", 0)),
			"quality": int(p.get("quality", 0)),
			"octave": int(p.get("octave", 0)),
			"prog_preset": int(p.get("prog_preset", 0)),
			"latch": bool(p.get("latch", true)),
			"loop_preset": int(p.get("loop_preset", 0)),
			"custom_loop": p.get("custom_loop", {}),
		})
	return {
		"quantize_mode": quantize_mode,
		"chord_solo_mode": chord_solo_mode,
		"pads": pad_arr,
	}


func deserialize_state(d: Dictionary) -> void:
	if d.is_empty():
		return
	quantize_mode = clampi(int(d.get("quantize_mode", QuantizeMode.BAR)), 0, QUANTIZE_NAMES.size() - 1)
	chord_solo_mode = bool(d.get("chord_solo_mode", true))
	var saved_pads: Variant = d.get("pads", null)
	if saved_pads is Array and (saved_pads as Array).size() == PAD_COUNT:
		var arr: Array = saved_pads
		for i in range(PAD_COUNT):
			if arr[i] is Dictionary:
				var sp: Dictionary = arr[i]
				var p := pads[i]
				p["role"] = clampi(int(sp.get("role", p["role"])), 0, 1)
				p["color_idx"] = clampi(int(sp.get("color_idx", p["color_idx"])), 0, PAD_COLORS.size() - 1)
				p["chord_mode"] = clampi(int(sp.get("chord_mode", p["chord_mode"])), 0, 1)
				p["root"] = posmod(int(sp.get("root", p["root"])), 12)
				p["quality"] = clampi(int(sp.get("quality", p["quality"])), 0, CHORD_QUALITIES.size() - 1)
				p["octave"] = clampi(int(sp.get("octave", p["octave"])), -1, 1)
				p["prog_preset"] = clampi(int(sp.get("prog_preset", p["prog_preset"])), 0, PROG_PRESETS.size() - 1)
				p["latch"] = bool(sp.get("latch", p["latch"]))
				p["loop_preset"] = clampi(int(sp.get("loop_preset", p["loop_preset"])), 0, LOOP_PRESETS.size() - 1)
				p["custom_label"] = bool(sp.get("custom_label", false))
				p["label"] = str(sp.get("label", compute_auto_label(p)))
				if sp.get("custom_loop") is Dictionary:
					p["custom_loop"] = sp["custom_loop"]
	state_changed.emit()


func sync_from_chord_memory(cm: ChordMemoryEngine) -> void:
	if cm == null or cm.slots.is_empty():
		return
	var key_off := posmod(synth_engine.root_semitone, 12) if (cm.key_follow and synth_engine != null) else 0
	for i in range(mini(8, cm.slots.size())):
		var s: Dictionary = cm.slots[i]
		var eff_root := posmod(int(s.get("root", 0)) + key_off, 12)
		var lbl := cm.get_slot_display_label(i)
		var ivs: Array = s.get("intervals", [0.0, 4.0, 7.0])
		var q_idx := 4
		if ivs.size() >= 3:
			var third := int(round(float(ivs[1])))
			if third == 4:
				q_idx = 3 if ivs.size() >= 4 else 0
			elif third == 3:
				q_idx = 8 if ivs.size() >= 5 else (4 if ivs.size() >= 4 else 1)
			elif third == 5:
				q_idx = 5
		pads[i] = _make_chord_pad(lbl, eff_root, q_idx, int(s.get("octave", 0)), ChordPlayMode.SINGLE, 0, true, i % PAD_COLORS.size())
		pads[i]["custom_label"] = true
		pads[i]["label"] = lbl
	state_changed.emit()
