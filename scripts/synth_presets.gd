class_name SynthPresets
extends RefCounted

enum Waveform {
	SINE = 0,
	TRIANGLE = 1,
	SAWTOOTH = 2,
	SQUARE = 3,
	HYPER_FM = 4,
}

enum ScaleMode {
	FREE = 0,
	PENTATONIC = 1,
	MINOR = 2,
	MAJOR = 3,
	PHRYGIAN = 4,
	DORIAN = 5,
	MIXOLYDIAN = 6,
	LYDIAN = 7,
	HARMONIC_MINOR = 8,
	WHOLE_TONE = 9,
	BLUES = 10,
}

enum FilterMode {
	LOWPASS = 0,
	BANDPASS = 1,
	HIGHPASS = 2,
}

enum ChordMode {
	OFF = 0,
	POWER = 1,
	TRIAD = 2,
	SEVENTH = 3,
}

enum ArpMode {
	UP = 0,
	DOWN = 1,
	UP_DOWN = 2,
	RANDOM = 3,
	CONVERGENT = 4,
	CHORD_STAB = 5,
	GENERATIVE = 6,
	DIVERGENT = 7,
	ORDER = 8,
}

enum ArpRate {
	QUARTER = 0,           # 1/4
	EIGHTH = 1,            # 1/8
	EIGHTH_TRIPLET = 2,    # 1/8T
	SIXTEENTH = 3,         # 1/16
	SIXTEENTH_TRIPLET = 4, # 1/16T
	THIRTYSECOND = 5,      # 1/32
}

enum ReverbPreset {
	ROOM = 0,
	HALL = 1,
	CAVERN = 2,
	COSMIC = 3,
	OFF = 4,
}

const WAVEFORM_NAMES := ["SINE", "TRI", "SAW", "SQR", "FM"]
const SCALE_NAMES := [
	"FREE", "PENTA", "MIN", "MAJ", "PHRYG",
	"DORIAN", "MIXO", "LYDIAN", "HARM MIN", "WHOLE", "BLUES",
]
const SCALE_FULL_NAMES := [
	"Free (Chromatic)", "Pentatonic", "Minor (Aeolian)", "Major (Ionian)", "Phrygian",
	"Dorian", "Mixolydian", "Lydian", "Harmonic Minor", "Whole Tone", "Blues",
]
const FILTER_NAMES := ["LP", "BP", "HP"]
const CHORD_NAMES := ["OFF", "PWR", "TRIAD", "7TH"]
const ARP_MODE_NAMES := ["UP", "DN", "U-D", "RND", "CNV", "STB", "GEN", "DIV", "ORD"]
const ARP_RATE_NAMES := ["1/4", "1/8", "1/8T", "1/16", "1/16T", "1/32"]
const ARP_RATE_DIVS := [1.0, 2.0, 3.0, 4.0, 6.0, 8.0]  # steps per quarter-note beat
const NOTE_NAMES := ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

# Programmable Arpeggiator Rhythm/Gate Step Presets (0=REST, 1=PLAY, 2=ACCENT, 3=TIE)
const ARP_RHYTHM_PRESETS := [
	{
		"id": "straight",
		"name": "STRAIGHT",
		"length": 8,
		"gate": 0.72,
		"steps": [2, 1, 1, 1, 2, 1, 1, 1, 2, 1, 1, 1, 2, 1, 1, 1],
	},
	{
		"id": "syncop",
		"name": "SYNCOP",
		"length": 8,
		"gate": 0.62,
		"steps": [2, 1, 0, 2, 1, 3, 0, 1, 2, 0, 1, 2, 0, 1, 3, 1],
	},
	{
		"id": "trance",
		"name": "TRANCE",
		"length": 16,
		"gate": 0.68,
		"steps": [2, 1, 1, 2, 1, 1, 2, 1, 0, 2, 1, 1, 2, 1, 0, 1],
	},
	{
		"id": "gallop",
		"name": "GALLOP",
		"length": 8,
		"gate": 0.56,
		"steps": [2, 0, 1, 1, 2, 0, 1, 1, 2, 0, 1, 1, 2, 1, 0, 1],
	},
	{
		"id": "euclid",
		"name": "EUCLID",
		"length": 16,
		"gate": 0.64,
		"steps": [2, 0, 1, 0, 1, 2, 0, 1, 0, 1, 2, 0, 1, 0, 1, 0],
	},
	{
		"id": "glide_tie",
		"name": "TIES",
		"length": 8,
		"gate": 0.82,
		"steps": [2, 3, 1, 0, 2, 1, 3, 1, 2, 3, 1, 1, 0, 2, 3, 0],
	},
	{
		"id": "broken",
		"name": "BROKEN",
		"length": 16,
		"gate": 0.52,
		"steps": [2, 1, 0, 1, 0, 2, 1, 0, 1, 0, 0, 2, 1, 3, 0, 1],
	},
]

const REVERB_PRESETS := [
	{
		"id": "room",
		"name": "ROOM",
		"full_name": "Warm Room Reflections",
		"subtitle": "WARM ROOM",
		"room_size": 0.32,
		"damping": 0.68,
		"stereo_width": 0.85,
		"spread": 0.58,
		"hipass": 0.16,
		"predelay_msec": 20.0,
		"predelay_feedback": 0.06,
		"wet_scale": 0.44,
		"dry_duck": 0.10,
		"chorus_boost": -0.04,
		"delay_tone": 0.34,
		"echo_fb_bias": -0.06,
		"viz_bloom": 0.72,
		"viz_tail": 0.65,
		"accent": Color(1.0, 0.58, 0.22),
	},
	{
		"id": "hall",
		"name": "HALL",
		"full_name": "Concert Hall",
		"subtitle": "CONCERT HALL",
		"room_size": 0.72,
		"damping": 0.42,
		"stereo_width": 1.25,
		"spread": 0.92,
		"hipass": 0.14,
		"predelay_msec": 32.0,
		"predelay_feedback": 0.16,
		"wet_scale": 0.56,
		"dry_duck": 0.18,
		"chorus_boost": 0.0,
		"delay_tone": 0.42,
		"echo_fb_bias": 0.0,
		"viz_bloom": 1.0,
		"viz_tail": 1.0,
		"accent": Color(0.18, 0.88, 1.0),
	},
	{
		"id": "cavern",
		"name": "CAVERN",
		"full_name": "Cavernous Echoes",
		"subtitle": "DEEP CAVERN",
		"room_size": 0.94,
		"damping": 0.74,
		"stereo_width": 1.50,
		"spread": 0.86,
		"hipass": 0.04,
		"predelay_msec": 95.0,
		"predelay_feedback": 0.48,
		"wet_scale": 0.72,
		"dry_duck": 0.24,
		"chorus_boost": 0.05,
		"delay_tone": 0.24,
		"echo_fb_bias": 0.10,
		"viz_bloom": 1.28,
		"viz_tail": 1.32,
		"accent": Color(0.56, 0.32, 1.0),
	},
	{
		"id": "cosmic",
		"name": "COSMIC",
		"full_name": "Cosmic Stadium Delay",
		"subtitle": "COSMIC STADIUM",
		"room_size": 0.98,
		"damping": 0.12,
		"stereo_width": 1.85,
		"spread": 1.0,
		"hipass": 0.26,
		"predelay_msec": 210.0,
		"predelay_feedback": 0.62,
		"wet_scale": 0.78,
		"dry_duck": 0.26,
		"chorus_boost": 0.24,
		"delay_tone": 0.60,
		"echo_fb_bias": 0.14,
		"viz_bloom": 1.48,
		"viz_tail": 1.55,
		"accent": Color(0.96, 0.28, 0.90),
	},
	{
		"id": "off",
		"name": "OFF",
		"full_name": "Reverb Bypassed (Dry)",
		"subtitle": "DRY · BYPASSED",
		"room_size": 0.10,
		"damping": 0.85,
		"stereo_width": 1.00,
		"spread": 0.50,
		"hipass": 0.20,
		"predelay_msec": 10.0,
		"predelay_feedback": 0.0,
		"wet_scale": 0.0,
		"dry_duck": 0.0,
		"chorus_boost": 0.0,
		"delay_tone": 0.42,
		"echo_fb_bias": 0.0,
		"viz_bloom": 0.35,
		"viz_tail": 0.30,
		"accent": Color(0.55, 0.64, 0.78),
	},
]

# Curated Sub-Setting & Effect Module Presets (every module includes an explicit OFF/BYPASS preset)
const OSC_FLT_PRESETS := [
	{"name": "FLT: OFF (RAW)", "filter_mode": FilterMode.LOWPASS, "cutoff": 1.0, "res": 0.0, "fenv": 0.0, "sub": 0.0, "detune": 0.0, "glide": 0.0, "attack": 0.008, "release": 0.14},
	{"name": "WARM LP", "filter_mode": FilterMode.LOWPASS, "cutoff": 0.52, "res": 0.22, "fenv": 0.25, "sub": 0.26, "detune": 0.20, "glide": 0.30, "attack": 0.025, "release": 0.28},
	{"name": "ACID 303", "filter_mode": FilterMode.LOWPASS, "cutoff": 0.34, "res": 0.78, "fenv": 0.68, "sub": 0.38, "detune": 0.14, "glide": 0.28, "attack": 0.006, "release": 0.14},
	{"name": "PLUCK", "filter_mode": FilterMode.LOWPASS, "cutoff": 0.42, "res": 0.36, "fenv": 0.76, "sub": 0.20, "detune": 0.44, "glide": 0.10, "attack": 0.005, "release": 0.16},
	{"name": "LUSH PAD", "filter_mode": FilterMode.LOWPASS, "cutoff": 0.58, "res": 0.18, "fenv": 0.20, "sub": 0.30, "detune": 0.68, "glide": 0.52, "attack": 0.24, "release": 0.85},
	{"name": "AIRY HP", "filter_mode": FilterMode.HIGHPASS, "cutoff": 0.46, "res": 0.28, "fenv": 0.22, "sub": 0.0, "detune": 0.54, "glide": 0.32, "attack": 0.09, "release": 0.56},
	{"name": "VOCAL BP", "filter_mode": FilterMode.BANDPASS, "cutoff": 0.54, "res": 0.52, "fenv": 0.36, "sub": 0.15, "detune": 0.40, "glide": 0.35, "attack": 0.04, "release": 0.34},
]

const LFO_PRESETS := [
	{"name": "LFO: OFF", "l1_on": false, "l1_wf": 0, "l1_sync": false, "l1_hz": 2.0, "l1_div": 2, "l1_cut": 0.0, "l1_pit": 0.0, "l1_pan": 0.0, "l2_on": false, "l2_wf": 1, "l2_sync": true, "l2_hz": 0.75, "l2_div": 1, "l2_cut": 0.0, "l2_pit": 0.0, "l2_pan": 0.0},
	{"name": "SUBTLE DRIFT", "l1_on": true, "l1_wf": 0, "l1_sync": false, "l1_hz": 0.65, "l1_div": 2, "l1_cut": 0.16, "l1_pit": 0.04, "l1_pan": 0.0, "l2_on": true, "l2_wf": 1, "l2_sync": true, "l2_hz": 0.75, "l2_div": 1, "l2_cut": 0.0, "l2_pit": 0.0, "l2_pan": 0.22},
	{"name": "WOBBLE 1/8", "l1_on": true, "l1_wf": 0, "l1_sync": true, "l1_hz": 4.0, "l1_div": 4, "l1_cut": 0.76, "l1_pit": 0.0, "l1_pan": 0.0, "l2_on": false, "l2_wf": 1, "l2_sync": true, "l2_hz": 0.75, "l2_div": 1, "l2_cut": 0.0, "l2_pit": 0.0, "l2_pan": 0.0},
	{"name": "AUTO-PAN", "l1_on": false, "l1_wf": 0, "l1_sync": false, "l1_hz": 2.0, "l1_div": 2, "l1_cut": 0.0, "l1_pit": 0.0, "l1_pan": 0.0, "l2_on": true, "l2_wf": 0, "l2_sync": true, "l2_hz": 1.0, "l2_div": 2, "l2_cut": 0.0, "l2_pit": 0.0, "l2_pan": 0.82},
	{"name": "VIBRATO", "l1_on": true, "l1_wf": 0, "l1_sync": false, "l1_hz": 5.6, "l1_div": 4, "l1_cut": 0.0, "l1_pit": 0.28, "l1_pan": 0.0, "l2_on": true, "l2_wf": 1, "l2_sync": true, "l2_hz": 0.75, "l2_div": 0, "l2_cut": 0.14, "l2_pit": 0.0, "l2_pan": 0.16},
	{"name": "GLITCH S&H", "l1_on": true, "l1_wf": 4, "l1_sync": true, "l1_hz": 6.0, "l1_div": 6, "l1_cut": 0.62, "l1_pit": 0.12, "l1_pan": 0.45, "l2_on": true, "l2_wf": 2, "l2_sync": true, "l2_hz": 1.5, "l2_div": 2, "l2_cut": 0.22, "l2_pit": 0.0, "l2_pan": 0.30},
]

const ARP_MODULE_PRESETS := [
	{"name": "ARP: OFF", "arp_on": false, "mode": ArpMode.UP, "rate": ArpRate.SIXTEENTH, "oct": 2, "rhythm": 0, "chord": ChordMode.OFF, "smart": false, "prog": 0, "swing": 0.0, "gate": 0.72},
	{"name": "CLASSIC 16", "arp_on": true, "mode": ArpMode.UP, "rate": ArpRate.SIXTEENTH, "oct": 2, "rhythm": 0, "chord": ChordMode.OFF, "smart": false, "prog": 0, "swing": 0.0, "gate": 0.72},
	{"name": "SYNTHWAVE", "arp_on": true, "mode": ArpMode.UP_DOWN, "rate": ArpRate.EIGHTH, "oct": 2, "rhythm": 1, "chord": ChordMode.POWER, "smart": false, "prog": 0, "swing": 0.10, "gate": 0.64},
	{"name": "TRIPLET 8T", "arp_on": true, "mode": ArpMode.DIVERGENT, "rate": ArpRate.EIGHTH_TRIPLET, "oct": 2, "rhythm": 0, "chord": ChordMode.TRIAD, "smart": false, "prog": 0, "swing": 0.0, "gate": 0.70},
	{"name": "SHUFFLE 16", "arp_on": true, "mode": ArpMode.CONVERGENT, "rate": ArpRate.SIXTEENTH, "oct": 2, "rhythm": 1, "chord": ChordMode.SEVENTH, "smart": false, "prog": 0, "swing": 0.22, "gate": 0.58},
	{"name": "TRANCE GATE", "arp_on": true, "mode": ArpMode.CHORD_STAB, "rate": ArpRate.SIXTEENTH, "oct": 1, "rhythm": 2, "chord": ChordMode.TRIAD, "smart": false, "prog": 0, "swing": 0.0, "gate": 0.68},
	{"name": "GEN AI", "arp_on": true, "mode": ArpMode.GENERATIVE, "rate": ArpRate.SIXTEENTH, "oct": 2, "rhythm": 4, "chord": ChordMode.SEVENTH, "smart": false, "prog": 0, "swing": 0.08, "gate": 0.64},
	{"name": "1-TCH CHORD", "arp_on": false, "mode": ArpMode.UP, "rate": ArpRate.SIXTEENTH, "oct": 2, "rhythm": 0, "chord": ChordMode.OFF, "smart": true, "prog": 4, "swing": 0.0, "gate": 0.72},
]

const DELAY_PRESETS := [
	{"name": "DLY: OFF", "enabled": false, "sync": 3, "pp": true, "mix": 0.0, "fdbk": 0.0, "damp": 0.42, "time": 0.34},
	{"name": "PING 1/8D", "enabled": true, "sync": 3, "pp": true, "mix": 0.48, "fdbk": 0.52, "damp": 0.42, "time": 0.34},
	{"name": "SLAPBACK", "enabled": true, "sync": 0, "pp": false, "mix": 0.30, "fdbk": 0.18, "damp": 0.56, "time": 0.11},
	{"name": "DUB TAPE", "enabled": true, "sync": 1, "pp": true, "mix": 0.58, "fdbk": 0.72, "damp": 0.78, "time": 0.48},
	{"name": "SHIMMER 16", "enabled": true, "sync": 4, "pp": true, "mix": 0.42, "fdbk": 0.62, "damp": 0.16, "time": 0.14},
]

const VINYL_PRESETS := [
	{"name": "VINYL: OFF", "enabled": false, "warmth": 0.0, "crackle": 0.0},
	{"name": "WARM TAPE", "enabled": true, "warmth": 0.48, "crackle": 0.12},
	{"name": "LO-FI VINYL", "enabled": true, "warmth": 0.74, "crackle": 0.42},
	{"name": "DUSTY VHS", "enabled": true, "warmth": 0.92, "crackle": 0.76},
]

const RES_SWEEP_PRESETS := [
	{"name": "SWP: OFF", "enabled": false, "rate": 0.45, "depth": 0.0},
	{"name": "SLOW BREATHE", "enabled": true, "rate": 0.22, "depth": 0.55},
	{"name": "LIQUID Q", "enabled": true, "rate": 0.65, "depth": 0.72},
	{"name": "ACID PULSE", "enabled": true, "rate": 2.40, "depth": 0.88},
	{"name": "HYPER SWEEP", "enabled": true, "rate": 5.50, "depth": 0.95},
]

const SIDECHAIN_PRESETS := [
	{"name": "OFF", "enabled": false, "depth": 0.0, "release": 0.22},
	{"name": "SUBTLE", "enabled": true, "depth": 0.38, "release": 0.16},
	{"name": "PUMP", "enabled": true, "depth": 0.68, "release": 0.22},
	{"name": "HEAVY", "enabled": true, "depth": 0.92, "release": 0.32},
]

const SPATIAL_PRESETS := [
	{"name": "OFF", "x": 0.0, "z": 0.0, "width": 1.0, "auto": false},
	{"name": "WIDE", "x": 0.0, "z": 0.25, "width": 1.65, "auto": false},
	{"name": "ORBIT", "x": 0.0, "z": 0.0, "width": 1.40, "auto": true},
	{"name": "DEEP", "x": 0.0, "z": -0.78, "width": 1.25, "auto": false},
	{"name": "MONO", "x": 0.0, "z": 0.0, "width": 0.0, "auto": false},
]

const BUS_COMP_PRESETS := [
	{"name": "COMP: OFF", "enabled": false, "thresh_db": -12.0, "ratio": 2.5, "attack_ms": 12.0, "release_ms": 120.0, "makeup_db": 0.0},
	{"name": "GLUE", "enabled": true, "thresh_db": -12.0, "ratio": 2.5, "attack_ms": 12.0, "release_ms": 120.0, "makeup_db": 2.0},
	{"name": "PUNCH", "enabled": true, "thresh_db": -16.0, "ratio": 4.0, "attack_ms": 22.0, "release_ms": 85.0, "makeup_db": 4.5},
	{"name": "WARM PAD", "enabled": true, "thresh_db": -18.0, "ratio": 2.0, "attack_ms": 6.0, "release_ms": 240.0, "makeup_db": 3.0},
	{"name": "CRUSH", "enabled": true, "thresh_db": -26.0, "ratio": 8.0, "attack_ms": 1.5, "release_ms": 60.0, "makeup_db": 9.0},
]

const MASTER_OUT_PRESETS := [
	{"name": "MSTR: OFF", "limiter": false, "tube": 0.0, "gain_db": 0.0, "ceil_db": -0.3},
	{"name": "CLEAN SAFE", "limiter": true, "tube": 0.0, "gain_db": 0.0, "ceil_db": -0.3},
	{"name": "WARM TUBE", "limiter": true, "tube": 0.24, "gain_db": 1.5, "ceil_db": -0.3},
	{"name": "PUNCHY MIX", "limiter": true, "tube": 0.44, "gain_db": 3.5, "ceil_db": -0.2},
	{"name": "HOT DRIVE", "limiter": true, "tube": 0.72, "gain_db": 6.5, "ceil_db": -0.1},
	{"name": "LO-FI CRUSH", "limiter": true, "tube": 0.96, "gain_db": 8.0, "ceil_db": -1.5},
]

const SCALE_INTERVALS := {
	ScaleMode.FREE: [],
	ScaleMode.PENTATONIC: [0, 2, 4, 7, 9],
	ScaleMode.MINOR: [0, 2, 3, 5, 7, 8, 10],
	ScaleMode.MAJOR: [0, 2, 4, 5, 7, 9, 11],
	ScaleMode.PHRYGIAN: [0, 1, 3, 5, 7, 8, 10],
	ScaleMode.DORIAN: [0, 2, 3, 5, 7, 9, 10],
	ScaleMode.MIXOLYDIAN: [0, 2, 4, 5, 7, 9, 10],
	ScaleMode.LYDIAN: [0, 2, 4, 6, 7, 9, 11],
	ScaleMode.HARMONIC_MINOR: [0, 2, 3, 5, 7, 8, 11],
	ScaleMode.WHOLE_TONE: [0, 2, 4, 6, 8, 10],
	ScaleMode.BLUES: [0, 3, 5, 6, 7, 10],
}

# Two-octave playfield span starting at C3 (MIDI 48) when octave == 0
const BASE_MIDI := 48.0
const SPAN_SEMITONES := 24.0

const PRESETS := [
	{
		"id": "cosmic",
		"name": "COSMIC",
		"full_name": "Cosmic Theremin",
		"waveform": Waveform.SINE,
		"scale_mode": ScaleMode.FREE,
		"octave": 0,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.78,
		"filter_res": 0.16,
		"filter_env": 0.18,
		"sub_level": 0.18,
		"detune": 0.16,
		"overdrive": 0.12,
		"bitcrush": 0.0,
		"chorus_mix": 0.32,
		"reverb_mix": 0.40,
		"reverb_preset": ReverbPreset.COSMIC,
		"echo_enabled": true,
		"echo_mix": 0.46,
		"echo_time": 0.34,
		"echo_feedback": 0.50,
		"lfo_depth": 0.22,
		"lfo_rate": 5.2,
		"glide": 0.44,
		"attack": 0.028,
		"decay": 0.24,
		"sustain": 0.86,
		"release": 0.28,
		"chord_mode": ChordMode.OFF,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.SIXTEENTH,
		"arp_octaves": 2,
		"drone": false,
		"accent": Color(0.10, 0.92, 1.0),
	},
	{
		"id": "acid",
		"name": "ACID",
		"full_name": "Acid Bass",
		"waveform": Waveform.SAWTOOTH,
		"scale_mode": ScaleMode.PHRYGIAN,
		"octave": -1,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.42,
		"filter_res": 0.68,
		"filter_env": 0.62,
		"sub_level": 0.46,
		"detune": 0.16,
		"overdrive": 0.52,
		"bitcrush": 0.0,
		"chorus_mix": 0.14,
		"reverb_mix": 0.14,
		"reverb_preset": ReverbPreset.ROOM,
		"echo_enabled": true,
		"echo_mix": 0.26,
		"echo_time": 0.22,
		"echo_feedback": 0.36,
		"lfo_depth": 0.54,
		"lfo_rate": 4.0,
		"glide": 0.26,
		"attack": 0.008,
		"decay": 0.18,
		"sustain": 0.56,
		"release": 0.12,
		"chord_mode": ChordMode.OFF,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.SIXTEENTH,
		"arp_octaves": 1,
		"drone": false,
		"accent": Color(0.55, 1.0, 0.20),
	},
	{
		"id": "choir",
		"name": "CHOIR",
		"full_name": "Cyber Choir",
		"waveform": Waveform.HYPER_FM,
		"scale_mode": ScaleMode.MINOR,
		"octave": 0,
		"filter_mode": FilterMode.BANDPASS,
		"filter_cutoff": 0.56,
		"filter_res": 0.24,
		"filter_env": 0.24,
		"sub_level": 0.22,
		"detune": 0.44,
		"overdrive": 0.16,
		"bitcrush": 0.0,
		"chorus_mix": 0.58,
		"reverb_mix": 0.64,
		"reverb_preset": ReverbPreset.CAVERN,
		"echo_enabled": true,
		"echo_mix": 0.54,
		"echo_time": 0.48,
		"echo_feedback": 0.58,
		"lfo_depth": 0.30,
		"lfo_rate": 2.4,
		"glide": 0.60,
		"attack": 0.16,
		"decay": 0.40,
		"sustain": 0.88,
		"release": 0.64,
		"chord_mode": ChordMode.TRIAD,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP_DOWN,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 2,
		"drone": true,
		"accent": Color(0.95, 0.25, 0.88),
	},
	{
		"id": "glitch",
		"name": "GLITCH",
		"full_name": "Glitch Lead",
		"waveform": Waveform.SQUARE,
		"scale_mode": ScaleMode.PENTATONIC,
		"octave": 1,
		"filter_mode": FilterMode.HIGHPASS,
		"filter_cutoff": 0.44,
		"filter_res": 0.46,
		"filter_env": 0.48,
		"sub_level": 0.12,
		"detune": 0.34,
		"overdrive": 0.42,
		"bitcrush": 0.20,
		"chorus_mix": 0.26,
		"reverb_mix": 0.28,
		"reverb_preset": ReverbPreset.ROOM,
		"echo_enabled": true,
		"echo_mix": 0.48,
		"echo_time": 0.18,
		"echo_feedback": 0.52,
		"lfo_depth": 0.72,
		"lfo_rate": 9.5,
		"glide": 0.12,
		"attack": 0.006,
		"decay": 0.14,
		"sustain": 0.72,
		"release": 0.10,
		"chord_mode": ChordMode.OFF,
		"arp_enabled": false,
		"arp_mode": ArpMode.RANDOM,
		"arp_rate": ArpRate.THIRTYSECOND,
		"arp_octaves": 2,
		"drone": false,
		"accent": Color(1.0, 0.62, 0.12),
	},
	{
		"id": "cyber_lead",
		"name": "CYBER",
		"full_name": "Cyber Lead",
		"waveform": Waveform.SAWTOOTH,
		"scale_mode": ScaleMode.MINOR,
		"octave": 0,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.68,
		"filter_res": 0.34,
		"filter_env": 0.44,
		"sub_level": 0.34,
		"detune": 0.68,
		"overdrive": 0.34,
		"bitcrush": 0.0,
		"chorus_mix": 0.50,
		"reverb_mix": 0.36,
		"reverb_preset": ReverbPreset.HALL,
		"echo_enabled": true,
		"echo_mix": 0.36,
		"echo_time": 0.28,
		"echo_feedback": 0.42,
		"lfo_depth": 0.20,
		"lfo_rate": 5.8,
		"glide": 0.28,
		"attack": 0.012,
		"decay": 0.24,
		"sustain": 0.80,
		"release": 0.22,
		"chord_mode": ChordMode.POWER,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.SIXTEENTH,
		"arp_octaves": 2,
		"drone": false,
		"accent": Color(0.22, 0.72, 1.0),
	},
	{
		"id": "sub_bass",
		"name": "SUB",
		"full_name": "Sub Bass",
		"waveform": Waveform.TRIANGLE,
		"scale_mode": ScaleMode.MINOR,
		"octave": -2,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.42,
		"filter_res": 0.20,
		"filter_env": 0.26,
		"sub_level": 0.88,
		"detune": 0.08,
		"overdrive": 0.32,
		"bitcrush": 0.0,
		"chorus_mix": 0.04,
		"reverb_mix": 0.05,
		"reverb_preset": ReverbPreset.ROOM,
		"echo_enabled": false,
		"echo_mix": 0.10,
		"echo_time": 0.25,
		"echo_feedback": 0.18,
		"lfo_depth": 0.10,
		"lfo_rate": 3.0,
		"glide": 0.32,
		"attack": 0.008,
		"decay": 0.28,
		"sustain": 0.88,
		"release": 0.14,
		"chord_mode": ChordMode.OFF,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 1,
		"drone": false,
		"accent": Color(0.68, 0.36, 1.0),
	},
	{
		"id": "pluck_arp",
		"name": "PLUCK",
		"full_name": "Pluck Arp",
		"waveform": Waveform.SAWTOOTH,
		"scale_mode": ScaleMode.PENTATONIC,
		"octave": 0,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.50,
		"filter_res": 0.40,
		"filter_env": 0.74,
		"sub_level": 0.22,
		"detune": 0.44,
		"overdrive": 0.18,
		"bitcrush": 0.0,
		"chorus_mix": 0.36,
		"reverb_mix": 0.42,
		"reverb_preset": ReverbPreset.HALL,
		"echo_enabled": true,
		"echo_mix": 0.44,
		"echo_time": 0.26,
		"echo_feedback": 0.46,
		"lfo_depth": 0.14,
		"lfo_rate": 4.5,
		"glide": 0.05,
		"attack": 0.005,
		"decay": 0.16,
		"sustain": 0.22,
		"release": 0.18,
		"chord_mode": ChordMode.TRIAD,
		"arp_enabled": true,
		"arp_mode": ArpMode.UP_DOWN,
		"arp_rate": ArpRate.SIXTEENTH,
		"arp_octaves": 2,
		"drone": false,
		"accent": Color(0.18, 1.0, 0.68),
	},
	{
		"id": "vapor_pad",
		"name": "VAPOR",
		"full_name": "Vapor Pad",
		"waveform": Waveform.HYPER_FM,
		"scale_mode": ScaleMode.MAJOR,
		"octave": 0,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.56,
		"filter_res": 0.18,
		"filter_env": 0.28,
		"sub_level": 0.26,
		"detune": 0.66,
		"overdrive": 0.12,
		"bitcrush": 0.0,
		"chorus_mix": 0.70,
		"reverb_mix": 0.74,
		"reverb_preset": ReverbPreset.COSMIC,
		"echo_enabled": true,
		"echo_mix": 0.50,
		"echo_time": 0.44,
		"echo_feedback": 0.56,
		"lfo_depth": 0.26,
		"lfo_rate": 1.8,
		"glide": 0.56,
		"attack": 0.24,
		"decay": 0.45,
		"sustain": 0.86,
		"release": 0.78,
		"chord_mode": ChordMode.SEVENTH,
		"arp_enabled": false,
		"arp_mode": ArpMode.CHORD_STAB,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 1,
		"drone": true,
		"accent": Color(1.0, 0.42, 0.72),
	},
]

const VOICE_COLORS := [
	Color(0.08, 0.95, 1.0),   # Neon Cyan
	Color(1.0, 0.18, 0.78),   # Hot Magenta
	Color(0.62, 1.0, 0.16),   # Electric Lime
	Color(0.72, 0.36, 1.0),   # Hyper Violet
	Color(1.0, 0.64, 0.12),   # Solar Amber
	Color(0.18, 1.0, 0.68),   # Mint Laser
]


static func get_reverb_preset(idx: int) -> Dictionary:
	return REVERB_PRESETS[clampi(idx, 0, REVERB_PRESETS.size() - 1)]


static func is_major_third_scale(scale_mode: int) -> bool:
	return (
		scale_mode == ScaleMode.MAJOR
		or scale_mode == ScaleMode.MIXOLYDIAN
		or scale_mode == ScaleMode.LYDIAN
		or scale_mode == ScaleMode.WHOLE_TONE
	)


static func get_chord_semitones(chord_mode: int, scale_mode: int) -> Array[float]:
	match chord_mode:
		ChordMode.POWER:
			return [0.0, 7.0]
		ChordMode.TRIAD:
			if scale_mode == ScaleMode.WHOLE_TONE:
				return [0.0, 4.0, 8.0]
			if is_major_third_scale(scale_mode):
				return [0.0, 4.0, 7.0]
			return [0.0, 3.0, 7.0]
		ChordMode.SEVENTH:
			if scale_mode == ScaleMode.WHOLE_TONE:
				return [0.0, 4.0, 8.0, 10.0]
			if scale_mode == ScaleMode.MIXOLYDIAN:
				return [0.0, 4.0, 7.0, 10.0]
			if scale_mode == ScaleMode.MAJOR or scale_mode == ScaleMode.LYDIAN:
				return [0.0, 4.0, 7.0, 11.0]
			if scale_mode == ScaleMode.HARMONIC_MINOR:
				return [0.0, 3.0, 7.0, 11.0]
			return [0.0, 3.0, 7.0, 10.0]
		_:
			return [0.0]


static func midi_to_freq(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


static func freq_to_midi(freq: float) -> float:
	if freq <= 1.0:
		return 0.0
	return 69.0 + 12.0 * (log(freq / 440.0) / log(2.0))


static func midi_to_note_name(midi: float) -> String:
	var rounded := int(round(midi))
	var idx := posmod(rounded, 12)
	var oct := int(floor(float(rounded) / 12.0)) - 1
	return "%s%d" % [NOTE_NAMES[idx], oct]


static func note_name_to_midi(text: String, fallback_midi: float = 60.0) -> float:
	var s := text.strip_edges().to_upper()
	if s.is_empty():
		return fallback_midi
	if s.is_valid_float():
		var val := float(s)
		if val > 127.0:
			return clampf(freq_to_midi(val), 12.0, 115.0)
		return clampf(val, 12.0, 115.0)
	var letter := s.substr(0, 1)
	var base_pc := -1
	match letter:
		"C": base_pc = 0
		"D": base_pc = 2
		"E": base_pc = 4
		"F": base_pc = 5
		"G": base_pc = 7
		"A": base_pc = 9
		"B": base_pc = 11
		_: return fallback_midi
	var pos := 1
	if pos < s.length():
		var acc := s.substr(pos, 1)
		if acc == "#" or acc == "♯":
			base_pc += 1
			pos += 1
		elif acc == "B" or acc == "♭":
			base_pc -= 1
			pos += 1
	var oct := 4
	if pos < s.length():
		var oct_str := s.substr(pos)
		if oct_str.is_valid_int():
			oct = int(oct_str)
	return clampf(float((oct + 1) * 12 + base_pc), 12.0, 115.0)


static func get_scale_notes(scale_mode: int, octave: int, root_semitone: int = 0) -> Array[float]:
	var notes: Array[float] = []
	var root := posmod(root_semitone, 12)
	var base := BASE_MIDI + float(octave) * 12.0 + float(root)
	var intervals: Array = SCALE_INTERVALS.get(scale_mode, [])
	if intervals.is_empty():
		return notes
	for oct_idx in range(3):
		for iv in intervals:
			var semitone := float(oct_idx * 12 + int(iv))
			if semitone <= SPAN_SEMITONES + 0.01:
				notes.append(base + semitone)
	return notes


static func norm_x_to_midi(norm_x: float, scale_mode: int, octave: int, root_semitone: int = 0) -> float:
	var nx := clampf(norm_x, 0.0, 1.0)
	var root := posmod(root_semitone, 12)
	var base := BASE_MIDI + float(octave) * 12.0 + float(root)
	if scale_mode == ScaleMode.FREE:
		return base + nx * SPAN_SEMITONES
	var notes := get_scale_notes(scale_mode, octave, root)
	if notes.is_empty():
		return base + nx * SPAN_SEMITONES
	var idx := clampi(int(round(nx * float(notes.size() - 1))), 0, notes.size() - 1)
	return notes[idx]


static func snap_midi_to_scale(midi_note: float, scale_mode: int, root_semitone: int = 0) -> float:
	if scale_mode == ScaleMode.FREE:
		return clampf(midi_note, 12.0, 115.0)
	var intervals: Array = SCALE_INTERVALS.get(scale_mode, [])
	if intervals.is_empty():
		return clampf(midi_note, 12.0, 115.0)
	var root := posmod(root_semitone, 12)
	var rounded := int(round(midi_note))
	var rel := rounded - root
	var oct_base := int(floor(float(rel) / 12.0)) * 12
	var best_midi := float(rounded)
	var best_dist := 999.0
	for oct_off in [-12, 0, 12]:
		for iv_var in intervals:
			var cand := float(root + oct_base + oct_off + int(iv_var))
			var d := absf(cand - midi_note)
			if d < best_dist:
				best_dist = d
				best_midi = cand
	return clampf(best_midi, 12.0, 115.0)


static func get_guide_positions(scale_mode: int, octave: int, root_semitone: int = 0) -> Array[Dictionary]:
	var guides: Array[Dictionary] = []
	var root := posmod(root_semitone, 12)
	var base := BASE_MIDI + float(octave) * 12.0 + float(root)
	if scale_mode == ScaleMode.FREE:
		var markers := [0, 7, 12, 19, 24]
		for m in markers:
			var midi := base + float(m)
			guides.append({
				"norm_x": float(m) / SPAN_SEMITONES,
				"label": midi_to_note_name(midi),
				"is_root": (m % 12) == 0,
			})
		return guides

	var notes := get_scale_notes(scale_mode, octave, root)
	var count := notes.size()
	if count <= 1:
		return guides
	for i in range(count):
		var midi := notes[i]
		guides.append({
			"norm_x": float(i) / float(count - 1),
			"label": midi_to_note_name(midi),
			"is_root": posmod(int(round(midi)) - root, 12) == 0,
		})
	return guides


static func get_harp_beams(scale_mode: int, octave: int, root_semitone: int = 0) -> Array[Dictionary]:
	var beams: Array[Dictionary] = []
	var root := posmod(root_semitone, 12)
	var base := BASE_MIDI + float(octave) * 12.0 + float(root)
	var midis: Array[float] = []

	if scale_mode == ScaleMode.FREE:
		# 12 chromatic beams across one full octave
		for s in range(12):
			midis.append(base + float(s))
	elif scale_mode == ScaleMode.PENTATONIC:
		# 11 beams spanning two full pentatonic octaves
		midis = get_scale_notes(scale_mode, octave, root)
	else:
		# 10 beams for 7-note scales (comfortable spacing on mobile & desktop)
		var all_notes := get_scale_notes(scale_mode, octave, root)
		var beam_count := mini(10, all_notes.size())
		for i in range(beam_count):
			midis.append(all_notes[i])

	var count := midis.size()
	if count <= 1:
		return beams
	for i in range(count):
		var midi := midis[i]
		beams.append({
			"index": i,
			"norm_x": float(i) / float(count - 1),
			"midi": midi,
			"label": midi_to_note_name(midi),
			"is_root": posmod(int(round(midi)) - root, 12) == 0,
		})
	return beams


static func get_harp_arp_notes(base_midi: float, scale_mode: int, arp_mode: int, arp_octaves: int, arp_enabled: bool, root_semitone: int = 0) -> Array[float]:
	var intervals: Array = SCALE_INTERVALS.get(scale_mode, [])
	var chord_pool: Array[float] = [base_midi]
	var root := posmod(root_semitone, 12)

	if intervals.is_empty():
		# FREE mode: lush minor/major triad + octave arpeggio
		chord_pool.append(base_midi + 4.0)
		chord_pool.append(base_midi + 7.0)
		if arp_octaves >= 2 or arp_enabled:
			chord_pool.append(base_midi + 12.0)
		if arp_octaves >= 3 and arp_enabled:
			chord_pool.append(base_midi + 16.0)
	else:
		# Build diatonic scale tones above base_midi so every arpeggiated note stays strictly in scale
		var base_int := int(round(base_midi))
		var root_oct := int(floor(float(base_int - root) / 12.0)) * 12 + root
		var scale_ladder: Array[float] = []
		for oct_off in range(-1, 4):
			for iv in intervals:
				var candidate := float(root_oct + oct_off * 12 + int(iv))
				if candidate >= base_midi - 0.1 and candidate <= base_midi + 36.1:
					scale_ladder.append(candidate)
		if scale_ladder.is_empty():
			scale_ladder = [base_midi, base_midi + 3.0, base_midi + 7.0, base_midi + 12.0]

		# Pick scale degrees: root (0), 3rd (2), 5th (4), and octave/upper harmonic
		var deg_indices := [0, 2, 4]
		if arp_octaves >= 2 or arp_enabled:
			deg_indices.append(mini(intervals.size(), scale_ladder.size() - 1))
		if arp_octaves >= 3 and arp_enabled and scale_ladder.size() > intervals.size() + 2:
			deg_indices.append(intervals.size() + 2)

		chord_pool.clear()
		for di in deg_indices:
			var idx := clampi(di, 0, scale_ladder.size() - 1)
			var note := scale_ladder[idx]
			if chord_pool.is_empty() or absf(note - chord_pool[chord_pool.size() - 1]) > 0.1:
				chord_pool.append(note)

	if chord_pool.size() <= 1:
		return [base_midi]

	var seq: Array[float] = []
	match arp_mode:
		ArpMode.UP:
			seq = chord_pool.duplicate()
		ArpMode.DOWN:
			# Start on plucked beam note so immediate touch matches pitch, then cascade down
			seq.append(chord_pool[0])
			for k in range(chord_pool.size() - 1, 0, -1):
				seq.append(chord_pool[k] - 12.0)
		ArpMode.UP_DOWN:
			seq = chord_pool.duplicate()
			if chord_pool.size() >= 3:
				seq.append(chord_pool[chord_pool.size() - 2])
		ArpMode.RANDOM:
			seq.append(chord_pool[0])
			var extras := chord_pool.slice(1)
			extras.shuffle()
			for n in extras:
				seq.append(n)
		ArpMode.CHORD_STAB:
			seq = chord_pool.slice(0, mini(3, chord_pool.size()))
		ArpMode.GENERATIVE:
			seq.append(chord_pool[0])
			if chord_pool.size() >= 3:
				seq.append(chord_pool[2])
				seq.append(chord_pool[1])
				for k in range(3, chord_pool.size()):
					seq.append(chord_pool[k])
			else:
				seq = chord_pool.duplicate()
		_:
			seq = chord_pool.duplicate()

	return seq


const CHORD_PROGRESSIONS := [
	{
		"id": "off",
		"name": "OFF",
		"full_name": "Manual Harmony (No Progression)",
		"chords": [],
	},
	{
		"id": "major",
		"name": "MAJOR",
		"full_name": "Lush Major (Cmaj9 · G6/9 · Am9 · Fmaj9)",
		"chords": [
			{"label": "Cmaj9", "root":  0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "G6/9",  "root": -5.0, "semis": [0.0, 4.0, 7.0, 9.0, 14.0]},
			{"label": "Am9",   "root": -3.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Fmaj9", "root": -7.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
		],
	},
	{
		"id": "minor",
		"name": "MINOR",
		"full_name": "Lush Minor (Am9 · Fmaj7 · Cmaj9 · Em7)",
		"chords": [
			{"label": "Am9",   "root": -3.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Fmaj7", "root": -7.0, "semis": [0.0, 4.0, 7.0, 11.0]},
			{"label": "Cmaj9", "root":  0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Em7",   "root": -8.0, "semis": [0.0, 3.0, 7.0, 10.0]},
		],
	},
	{
		"id": "jazz",
		"name": "JAZZ",
		"full_name": "Jazz Voicings (Dm9 · G13 · Cmaj9 · F#m7b5)",
		"chords": [
			{"label": "Dm9",    "root":  2.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "G13",    "root": -5.0, "semis": [0.0, 4.0, 10.0, 14.0, 21.0]},
			{"label": "Cmaj9",  "root":  0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "F#m7b5", "root": -6.0, "semis": [0.0, 3.0, 6.0, 10.0]},
		],
	},
	{
		"id": "cyberpunk",
		"name": "CYBER",
		"full_name": "Cyberpunk Noir (Cm9 · Abmaj7#11 · Fm9 · Gsus4)",
		"chords": [
			{"label": "Cm9",    "root":  0.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Abmaj7", "root": -4.0, "semis": [0.0, 4.0, 7.0, 11.0, 18.0]},
			{"label": "Fm9",    "root": -7.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Gsus4",  "root": -5.0, "semis": [0.0, 5.0, 7.0, 10.0, 14.0]},
		],
	},
	{
		"id": "dream_pop",
		"name": "DREAM",
		"full_name": "Dream Pop (Fmaj7 · G6 · Em7 · Am7)",
		"chords": [
			{"label": "Fmaj7", "root":  5.0, "semis": [0.0, 4.0, 7.0, 11.0]},
			{"label": "G6",    "root":  7.0, "semis": [0.0, 4.0, 7.0, 9.0]},
			{"label": "Em7",   "root":  4.0, "semis": [0.0, 3.0, 7.0, 10.0]},
			{"label": "Am7",   "root":  9.0, "semis": [0.0, 3.0, 7.0, 10.0]},
		],
	},
	{
		"id": "cosmic_pad",
		"name": "COSMIC",
		"full_name": "Cosmic Pad (Cmaj9 · Em9 · Fmaj9 · Gsus4)",
		"chords": [
			{"label": "Cmaj9", "root": 0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Em9",   "root": 4.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Fmaj9", "root": 5.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Gsus4", "root": 7.0, "semis": [0.0, 5.0, 7.0, 12.0]},
		],
	},
]

# Curated multi-variation smart progression pools per style for the Smart Chord Progression Generator
const SMART_PROG_VARIATIONS := {
	"major": [
		[
			{"label": "Cmaj9", "root":  0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "G6/9",  "root": -5.0, "semis": [0.0, 4.0, 7.0, 9.0, 14.0]},
			{"label": "Am9",   "root": -3.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Fmaj9", "root": -7.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
		],
		[
			{"label": "Cmaj7", "root":  0.0, "semis": [0.0, 4.0, 7.0, 11.0]},
			{"label": "Em7",   "root":  4.0, "semis": [0.0, 3.0, 7.0, 10.0]},
			{"label": "Fmaj9", "root":  5.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Gadd9", "root":  7.0, "semis": [0.0, 4.0, 7.0, 14.0]},
		],
		[
			{"label": "Fmaj9", "root":  5.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "G6",    "root":  7.0, "semis": [0.0, 4.0, 7.0, 9.0]},
			{"label": "Cmaj9", "root":  0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Am11",  "root": -3.0, "semis": [0.0, 3.0, 7.0, 10.0, 17.0]},
		],
	],
	"minor": [
		[
			{"label": "Am9",   "root": -3.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Fmaj7", "root": -7.0, "semis": [0.0, 4.0, 7.0, 11.0]},
			{"label": "Cmaj9", "root":  0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Em7",   "root": -8.0, "semis": [0.0, 3.0, 7.0, 10.0]},
		],
		[
			{"label": "Cm9",   "root":  0.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Fm9",   "root": -7.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Bbmaj7","root": -2.0, "semis": [0.0, 4.0, 7.0, 11.0]},
			{"label": "Ebmaj9","root":  3.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
		],
		[
			{"label": "Am7",   "root": -3.0, "semis": [0.0, 3.0, 7.0, 10.0]},
			{"label": "Dm9",   "root":  2.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "G7sus4","root": -5.0, "semis": [0.0, 5.0, 7.0, 10.0]},
			{"label": "Em9",   "root": -8.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
		],
	],
	"jazz": [
		[
			{"label": "Dm9",    "root":  2.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "G13",    "root": -5.0, "semis": [0.0, 4.0, 10.0, 14.0, 21.0]},
			{"label": "Cmaj9",  "root":  0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "F#m7b5", "root": -6.0, "semis": [0.0, 3.0, 6.0, 10.0]},
		],
		[
			{"label": "Fm9",    "root":  5.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Bb13",   "root": -2.0, "semis": [0.0, 4.0, 10.0, 14.0, 21.0]},
			{"label": "Ebmaj9", "root":  3.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Am7b5",  "root": -3.0, "semis": [0.0, 3.0, 6.0, 10.0]},
		],
		[
			{"label": "Cmaj9",  "root":  0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "A7b9",   "root": -3.0, "semis": [0.0, 4.0, 7.0, 10.0, 13.0]},
			{"label": "Dm9",    "root":  2.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "G7#5",   "root": -5.0, "semis": [0.0, 4.0, 8.0, 10.0]},
		],
	],
	"cyberpunk": [
		[
			{"label": "Cm9",    "root":  0.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Abmaj7", "root": -4.0, "semis": [0.0, 4.0, 7.0, 11.0, 18.0]},
			{"label": "Fm9",    "root": -7.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Gsus4",  "root": -5.0, "semis": [0.0, 5.0, 7.0, 10.0, 14.0]},
		],
		[
			{"label": "Cm(add9)","root": 0.0, "semis": [0.0, 3.0, 7.0, 14.0]},
			{"label": "Dbmaj7",  "root": 1.0, "semis": [0.0, 4.0, 7.0, 11.0]},
			{"label": "Ebsus2",  "root": 3.0, "semis": [0.0, 2.0, 7.0, 12.0]},
			{"label": "G7b9",    "root": -5.0,"semis": [0.0, 4.0, 7.0, 10.0, 13.0]},
		],
		[
			{"label": "Dm9",     "root":  2.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Bbmaj7",  "root": -2.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "C5sus4",  "root":  0.0, "semis": [0.0, 5.0, 7.0, 12.0]},
			{"label": "A7sus4",  "root": -3.0, "semis": [0.0, 5.0, 7.0, 10.0]},
		],
	],
	"dream_pop": [
		[
			{"label": "Fmaj7", "root":  5.0, "semis": [0.0, 4.0, 7.0, 11.0]},
			{"label": "G6",    "root":  7.0, "semis": [0.0, 4.0, 7.0, 9.0]},
			{"label": "Em7",   "root":  4.0, "semis": [0.0, 3.0, 7.0, 10.0]},
			{"label": "Am7",   "root":  9.0, "semis": [0.0, 3.0, 7.0, 10.0]},
		],
		[
			{"label": "Cmaj9", "root":  0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Fmaj9", "root":  5.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Dm9",   "root":  2.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Gsus4", "root":  7.0, "semis": [0.0, 5.0, 7.0, 12.0]},
		],
	],
	"cosmic_pad": [
		[
			{"label": "Cmaj9", "root": 0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Em9",   "root": 4.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Fmaj9", "root": 5.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Gsus4", "root": 7.0, "semis": [0.0, 5.0, 7.0, 12.0]},
		],
		[
			{"label": "Am9",   "root": -3.0, "semis": [0.0, 3.0, 7.0, 10.0, 14.0]},
			{"label": "Cmaj9", "root":  0.0, "semis": [0.0, 4.0, 7.0, 11.0, 14.0]},
			{"label": "Gsus2", "root": -5.0, "semis": [0.0, 2.0, 7.0, 12.0]},
			{"label": "Fmaj7", "root": -7.0, "semis": [0.0, 4.0, 7.0, 11.0, 18.0]},
		],
	],
}


static func get_chord_progression(idx: int) -> Dictionary:
	return CHORD_PROGRESSIONS[clampi(idx, 0, CHORD_PROGRESSIONS.size() - 1)]


static func get_chord_progression_variation(idx: int, variation: int) -> Array:
	var prog := get_chord_progression(idx)
	var pid := str(prog.get("id", "off"))
	if SMART_PROG_VARIATIONS.has(pid):
		var pool: Array = SMART_PROG_VARIATIONS[pid]
		if not pool.is_empty():
			return pool[posmod(variation, pool.size())] as Array
	return prog.get("chords", []) as Array


static func build_generative_chord(scale_mode: int, bar_idx: int, velocity: float, tilt_x: float, tilt_y: float) -> Dictionary:
	# Always stay locked to the active scale (FREE defaults to natural minor for lush cohesion)
	var eff_scale := scale_mode if scale_mode != ScaleMode.FREE else ScaleMode.MINOR
	var ivs: Array = SCALE_INTERVALS.get(eff_scale, [0, 2, 3, 5, 7, 8, 10])
	var n := ivs.size()
	if n < 3:
		return {"label": "Cm", "root": 0.0, "semis": [0.0, 3.0, 7.0], "passing": [2.0, 5.0]}

	# Base 4-bar diatonic progression degrees; tilt_x morphs smoothly to related chords (ii/III/vi/VII)
	var base_degs: Array = [0, 5, 3, 4] if n >= 7 else [0, 3, 2, 4]
	var deg_shift := 0
	if tilt_x > 0.38:
		deg_shift = 2 if tilt_x > 0.72 else 1
	elif tilt_x < -0.38:
		deg_shift = -2 if tilt_x < -0.72 else -1

	var root_deg := posmod(int(base_degs[posmod(bar_idx, base_degs.size())]) + deg_shift, n)
	var root_semi := int(ivs[root_deg])
	if root_semi > 7:
		root_semi -= 12

	var get_deg_semi := func(offset_deg: int) -> float:
		var raw_deg := root_deg + offset_deg
		var oct_add := int(floor(float(raw_deg) / float(n))) * 12
		var wrap_deg := posmod(raw_deg, n)
		return float(int(ivs[wrap_deg]) + oct_add - int(ivs[root_deg]))

	var s_third: float = get_deg_semi.call(2)
	var s_fifth: float = get_deg_semi.call(4)
	var s_second: float = get_deg_semi.call(1)
	var s_fourth: float = get_deg_semi.call(3)
	var s_seventh: float = get_deg_semi.call(6) if n >= 7 else (s_fifth + 3.0)
	var s_ninth: float = s_second + 12.0

	var semis: Array[float] = [0.0]
	var quality := ""
	var vel := clampf(velocity, 0.0, 1.0)

	# Tilt Y controls harmonic brightness/tension (sus2 / triad / sus4 / 7th / 9th)
	if tilt_y < -0.32 and vel < 0.55:
		# Warm grounded sus2 voicing
		semis.append(s_second)
		semis.append(s_fifth)
		quality = "sus2"
	elif tilt_y > 0.35 and vel < 0.50:
		# Suspended bright sus4 voicing
		semis.append(s_fourth)
		semis.append(s_fifth)
		quality = "sus4"
	else:
		semis.append(s_third)
		semis.append(s_fifth)
		quality = "" if int(round(s_third)) == 4 else "m"

	# Touch velocity & positive tilt unlock richer harmonic extensions (7ths, 9ths)
	var richness := clampf(vel + maxf(tilt_y, 0.0) * 0.32, 0.0, 1.0)
	if richness >= 0.36:
		semis.append(s_seventh)
		if quality == "":
			quality = "maj7" if int(round(s_seventh)) == 11 else "7"
		elif quality == "m":
			quality = "m7"
		else:
			quality = quality + "7"
	if richness >= 0.68:
		semis.append(s_ninth)
		if quality == "maj7":
			quality = "maj9"
		elif quality == "m7":
			quality = "m9"
		elif quality == "7":
			quality = "9"
		else:
			quality = quality + "/9"

	# Tilt X also shifts voicing inversion cleanly for smooth voice-leading
	var inv_tag := ""
	if tilt_x > 0.45 and semis.size() >= 3:
		semis[0] += 12.0
		inv_tag = " i1"
	elif tilt_x < -0.45 and semis.size() >= 4:
		semis[0] += 12.0
		semis[1] += 12.0
		inv_tag = " i2"

	# Sort voicing tones ascending
	semis.sort()

	var passing: Array[float] = [s_second, s_fourth]
	var note_name: String = str(NOTE_NAMES[posmod(int(ivs[root_deg]), 12)])
	return {
		"label": "%s%s%s" % [note_name, quality, inv_tag],
		"root": float(root_semi),
		"semis": semis,
		"passing": passing,
	}


# Curated Preset Sound Bank: 16 classic electronic synth patches & soundscapes
const SOUND_BANK := [
	{
		"id": "cyberpunk_bass",
		"category": "BASS",
		"name": "Cyberpunk Bass",
		"quick_id": "acid",
		"subtitle": "Gritty detuned saw + heavy sub & resonant LP pulse",
		"waveform": Waveform.SAWTOOTH,
		"scale_mode": ScaleMode.PHRYGIAN,
		"octave": -1,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.42,
		"filter_res": 0.64,
		"filter_env": 0.66,
		"sub_level": 0.72,
		"detune": 0.46,
		"overdrive": 0.68,
		"bitcrush": 0.08,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.22,
		"reverb_mix": 0.16,
		"reverb_preset": ReverbPreset.ROOM,
		"echo_enabled": true,
		"echo_mix": 0.24,
		"echo_time": 0.22,
		"echo_feedback": 0.32,
		"delay_sync_mode": 4,
		"delay_damping": 0.56,
		"delay_ping_pong": true,
		"lfo_depth": 0.44,
		"lfo_rate": 4.2,
		"lfo1_enabled": true,
		"lfo1_waveform": 2,
		"lfo1_sync": true,
		"lfo1_rate_hz": 3.5,
		"lfo1_sync_div": 4,
		"lfo1_to_cutoff": 0.34,
		"lfo1_to_pitch": 0.0,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 0,
		"lfo2_sync": true,
		"lfo2_rate_hz": 1.0,
		"lfo2_sync_div": 1,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.14,
		"glide": 0.22,
		"attack": 0.008,
		"decay": 0.20,
		"sustain": 0.62,
		"release": 0.14,
		"chord_mode": ChordMode.OFF,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.SIXTEENTH,
		"arp_octaves": 1,
		"drone": false,
		"accent": Color(1.0, 0.18, 0.78),
	},
	{
		"id": "ambient_pad",
		"category": "PAD",
		"name": "Ambient Pad",
		"quick_id": "vapor_pad",
		"subtitle": "Lush slow-bloom Hyper-FM pad with cosmic stereo wash",
		"waveform": Waveform.HYPER_FM,
		"scale_mode": ScaleMode.MAJOR,
		"octave": 0,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.54,
		"filter_res": 0.18,
		"filter_env": 0.26,
		"sub_level": 0.30,
		"detune": 0.76,
		"overdrive": 0.10,
		"bitcrush": 0.0,
		"vinyl_enabled": true,
		"vinyl_warmth": 0.32,
		"vinyl_crackle": 0.10,
		"chorus_mix": 0.74,
		"reverb_mix": 0.84,
		"reverb_preset": ReverbPreset.COSMIC,
		"echo_enabled": true,
		"echo_mix": 0.58,
		"echo_time": 0.48,
		"echo_feedback": 0.66,
		"delay_sync_mode": 3,
		"delay_damping": 0.48,
		"delay_ping_pong": true,
		"lfo_depth": 0.24,
		"lfo_rate": 1.4,
		"lfo1_enabled": true,
		"lfo1_waveform": 0,
		"lfo1_sync": false,
		"lfo1_rate_hz": 0.35,
		"lfo1_sync_div": 0,
		"lfo1_to_cutoff": 0.30,
		"lfo1_to_pitch": 0.04,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 1,
		"lfo2_sync": true,
		"lfo2_rate_hz": 0.4,
		"lfo2_sync_div": 0,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.42,
		"glide": 0.64,
		"attack": 0.32,
		"decay": 0.50,
		"sustain": 0.90,
		"release": 0.95,
		"chord_mode": ChordMode.TRIAD,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP_DOWN,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 2,
		"drone": true,
		"accent": Color(0.14, 0.86, 1.0),
	},
	{
		"id": "glitch_lead",
		"category": "LEAD",
		"name": "Glitch Lead",
		"quick_id": "glitch",
		"subtitle": "Bitcrushed square lead with S&H LFO stutter & crisp echo",
		"waveform": Waveform.SQUARE,
		"scale_mode": ScaleMode.PENTATONIC,
		"octave": 1,
		"filter_mode": FilterMode.HIGHPASS,
		"filter_cutoff": 0.36,
		"filter_res": 0.52,
		"filter_env": 0.48,
		"sub_level": 0.12,
		"detune": 0.36,
		"overdrive": 0.52,
		"bitcrush": 0.28,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.26,
		"reverb_mix": 0.28,
		"reverb_preset": ReverbPreset.ROOM,
		"echo_enabled": true,
		"echo_mix": 0.54,
		"echo_time": 0.16,
		"echo_feedback": 0.58,
		"delay_sync_mode": 4,
		"delay_damping": 0.26,
		"delay_ping_pong": true,
		"lfo_depth": 0.78,
		"lfo_rate": 9.5,
		"lfo1_enabled": true,
		"lfo1_waveform": 4,
		"lfo1_sync": true,
		"lfo1_rate_hz": 8.0,
		"lfo1_sync_div": 6,
		"lfo1_to_cutoff": 0.42,
		"lfo1_to_pitch": 0.18,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 3,
		"lfo2_sync": true,
		"lfo2_rate_hz": 4.0,
		"lfo2_sync_div": 4,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.52,
		"glide": 0.10,
		"attack": 0.005,
		"decay": 0.14,
		"sustain": 0.72,
		"release": 0.10,
		"chord_mode": ChordMode.OFF,
		"arp_enabled": false,
		"arp_mode": ArpMode.RANDOM,
		"arp_rate": ArpRate.THIRTYSECOND,
		"arp_octaves": 2,
		"drone": false,
		"accent": Color(1.0, 0.62, 0.12),
	},
	{
		"id": "neon_pluck",
		"category": "PLUCK",
		"name": "Neon Pluck",
		"quick_id": "pluck_arp",
		"subtitle": "Snappy resonant saw pluck with stereo ping-pong echo",
		"waveform": Waveform.SAWTOOTH,
		"scale_mode": ScaleMode.PENTATONIC,
		"octave": 0,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.34,
		"filter_res": 0.46,
		"filter_env": 0.78,
		"sub_level": 0.24,
		"detune": 0.48,
		"overdrive": 0.24,
		"bitcrush": 0.0,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.38,
		"reverb_mix": 0.44,
		"reverb_preset": ReverbPreset.HALL,
		"echo_enabled": true,
		"echo_mix": 0.48,
		"echo_time": 0.26,
		"echo_feedback": 0.50,
		"delay_sync_mode": 3,
		"delay_damping": 0.34,
		"delay_ping_pong": true,
		"lfo_depth": 0.16,
		"lfo_rate": 4.2,
		"lfo1_enabled": true,
		"lfo1_waveform": 0,
		"lfo1_sync": false,
		"lfo1_rate_hz": 1.6,
		"lfo1_sync_div": 2,
		"lfo1_to_cutoff": 0.14,
		"lfo1_to_pitch": 0.0,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 1,
		"lfo2_sync": true,
		"lfo2_rate_hz": 1.0,
		"lfo2_sync_div": 2,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.28,
		"glide": 0.04,
		"attack": 0.005,
		"decay": 0.16,
		"sustain": 0.20,
		"release": 0.18,
		"chord_mode": ChordMode.TRIAD,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP_DOWN,
		"arp_rate": ArpRate.SIXTEENTH,
		"arp_octaves": 2,
		"drone": false,
		"accent": Color(0.18, 1.0, 0.68),
	},
	{
		"id": "submerged_drone",
		"category": "DRONE",
		"name": "Submerged Drone",
		"quick_id": "sub_bass",
		"subtitle": "Deep abyssal cavern drone with warm analog tape drift",
		"waveform": Waveform.TRIANGLE,
		"scale_mode": ScaleMode.MINOR,
		"octave": -1,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.30,
		"filter_res": 0.44,
		"filter_env": 0.18,
		"sub_level": 0.86,
		"detune": 0.56,
		"overdrive": 0.26,
		"bitcrush": 0.0,
		"vinyl_enabled": true,
		"vinyl_warmth": 0.58,
		"vinyl_crackle": 0.16,
		"chorus_mix": 0.46,
		"reverb_mix": 0.78,
		"reverb_preset": ReverbPreset.CAVERN,
		"echo_enabled": true,
		"echo_mix": 0.44,
		"echo_time": 0.56,
		"echo_feedback": 0.62,
		"delay_sync_mode": 1,
		"delay_damping": 0.72,
		"delay_ping_pong": true,
		"lfo_depth": 0.36,
		"lfo_rate": 1.2,
		"lfo1_enabled": true,
		"lfo1_waveform": 0,
		"lfo1_sync": false,
		"lfo1_rate_hz": 0.24,
		"lfo1_sync_div": 0,
		"lfo1_to_cutoff": 0.38,
		"lfo1_to_pitch": 0.03,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 1,
		"lfo2_sync": false,
		"lfo2_rate_hz": 0.18,
		"lfo2_sync_div": 0,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.36,
		"glide": 0.72,
		"attack": 0.38,
		"decay": 0.60,
		"sustain": 0.94,
		"release": 1.10,
		"chord_mode": ChordMode.POWER,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 1,
		"drone": true,
		"accent": Color(0.56, 0.34, 1.0),
	},
	{
		"id": "acid_arp",
		"category": "ARP",
		"name": "Acid Arp",
		"quick_id": "acid",
		"subtitle": "Squelchy 303-style phrygian 1/16 arpeggio with drive",
		"waveform": Waveform.SAWTOOTH,
		"scale_mode": ScaleMode.PHRYGIAN,
		"octave": -1,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.38,
		"filter_res": 0.78,
		"filter_env": 0.74,
		"sub_level": 0.44,
		"detune": 0.16,
		"overdrive": 0.64,
		"bitcrush": 0.0,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.14,
		"reverb_mix": 0.18,
		"reverb_preset": ReverbPreset.ROOM,
		"echo_enabled": true,
		"echo_mix": 0.36,
		"echo_time": 0.24,
		"echo_feedback": 0.44,
		"delay_sync_mode": 3,
		"delay_damping": 0.46,
		"delay_ping_pong": true,
		"lfo_depth": 0.56,
		"lfo_rate": 4.6,
		"lfo1_enabled": true,
		"lfo1_waveform": 1,
		"lfo1_sync": true,
		"lfo1_rate_hz": 2.0,
		"lfo1_sync_div": 2,
		"lfo1_to_cutoff": 0.38,
		"lfo1_to_pitch": 0.0,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 0,
		"lfo2_sync": true,
		"lfo2_rate_hz": 1.0,
		"lfo2_sync_div": 1,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.22,
		"glide": 0.16,
		"attack": 0.006,
		"decay": 0.14,
		"sustain": 0.32,
		"release": 0.10,
		"chord_mode": ChordMode.OFF,
		"arp_enabled": true,
		"arp_mode": ArpMode.UP_DOWN,
		"arp_rate": ArpRate.SIXTEENTH,
		"arp_octaves": 2,
		"drone": false,
		"accent": Color(0.55, 1.0, 0.20),
	},
	{
		"id": "vapor_choir",
		"category": "CHOIR",
		"name": "Vapor Choir",
		"quick_id": "choir",
		"subtitle": "Dreamy formant bandpass choir with lush tape chorus",
		"waveform": Waveform.HYPER_FM,
		"scale_mode": ScaleMode.MINOR,
		"octave": 0,
		"filter_mode": FilterMode.BANDPASS,
		"filter_cutoff": 0.52,
		"filter_res": 0.30,
		"filter_env": 0.24,
		"sub_level": 0.22,
		"detune": 0.52,
		"overdrive": 0.16,
		"bitcrush": 0.0,
		"vinyl_enabled": true,
		"vinyl_warmth": 0.44,
		"vinyl_crackle": 0.14,
		"chorus_mix": 0.66,
		"reverb_mix": 0.74,
		"reverb_preset": ReverbPreset.CAVERN,
		"echo_enabled": true,
		"echo_mix": 0.56,
		"echo_time": 0.46,
		"echo_feedback": 0.62,
		"delay_sync_mode": 2,
		"delay_damping": 0.52,
		"delay_ping_pong": true,
		"lfo_depth": 0.30,
		"lfo_rate": 2.2,
		"lfo1_enabled": true,
		"lfo1_waveform": 0,
		"lfo1_sync": false,
		"lfo1_rate_hz": 0.55,
		"lfo1_sync_div": 1,
		"lfo1_to_cutoff": 0.24,
		"lfo1_to_pitch": 0.06,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 1,
		"lfo2_sync": true,
		"lfo2_rate_hz": 0.5,
		"lfo2_sync_div": 0,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.34,
		"glide": 0.60,
		"attack": 0.22,
		"decay": 0.42,
		"sustain": 0.88,
		"release": 0.72,
		"chord_mode": ChordMode.SEVENTH,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP_DOWN,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 2,
		"drone": true,
		"accent": Color(0.95, 0.25, 0.88),
	},
	{
		"id": "cosmic_bell",
		"category": "BELL",
		"name": "Cosmic Bell",
		"quick_id": "cosmic",
		"subtitle": "Crystalline Hyper-FM chimes in a shimmering stadium",
		"waveform": Waveform.HYPER_FM,
		"scale_mode": ScaleMode.PENTATONIC,
		"octave": 1,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.72,
		"filter_res": 0.24,
		"filter_env": 0.56,
		"sub_level": 0.08,
		"detune": 0.34,
		"overdrive": 0.08,
		"bitcrush": 0.0,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.48,
		"reverb_mix": 0.76,
		"reverb_preset": ReverbPreset.COSMIC,
		"echo_enabled": true,
		"echo_mix": 0.60,
		"echo_time": 0.38,
		"echo_feedback": 0.64,
		"delay_sync_mode": 3,
		"delay_damping": 0.22,
		"delay_ping_pong": true,
		"lfo_depth": 0.18,
		"lfo_rate": 4.8,
		"lfo1_enabled": true,
		"lfo1_waveform": 0,
		"lfo1_sync": false,
		"lfo1_rate_hz": 3.2,
		"lfo1_sync_div": 2,
		"lfo1_to_cutoff": 0.12,
		"lfo1_to_pitch": 0.04,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 0,
		"lfo2_sync": true,
		"lfo2_rate_hz": 0.8,
		"lfo2_sync_div": 1,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.48,
		"glide": 0.06,
		"attack": 0.005,
		"decay": 0.46,
		"sustain": 0.26,
		"release": 0.85,
		"chord_mode": ChordMode.OFF,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 2,
		"drone": false,
		"accent": Color(0.10, 0.92, 1.0),
	},
	{
		"id": "synthwave_brass",
		"category": "BRASS",
		"name": "Synthwave Brass",
		"quick_id": "cyber_lead",
		"subtitle": "Fat 80s detuned saw power brass with analog warmth",
		"waveform": Waveform.SAWTOOTH,
		"scale_mode": ScaleMode.MINOR,
		"octave": 0,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.46,
		"filter_res": 0.32,
		"filter_env": 0.58,
		"sub_level": 0.38,
		"detune": 0.78,
		"overdrive": 0.34,
		"bitcrush": 0.0,
		"vinyl_enabled": true,
		"vinyl_warmth": 0.38,
		"vinyl_crackle": 0.08,
		"chorus_mix": 0.56,
		"reverb_mix": 0.44,
		"reverb_preset": ReverbPreset.HALL,
		"echo_enabled": true,
		"echo_mix": 0.34,
		"echo_time": 0.30,
		"echo_feedback": 0.42,
		"delay_sync_mode": 2,
		"delay_damping": 0.44,
		"delay_ping_pong": true,
		"lfo_depth": 0.22,
		"lfo_rate": 5.4,
		"lfo1_enabled": true,
		"lfo1_waveform": 0,
		"lfo1_sync": false,
		"lfo1_rate_hz": 4.8,
		"lfo1_sync_div": 2,
		"lfo1_to_cutoff": 0.12,
		"lfo1_to_pitch": 0.06,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 1,
		"lfo2_sync": true,
		"lfo2_rate_hz": 0.8,
		"lfo2_sync_div": 1,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.22,
		"glide": 0.24,
		"attack": 0.045,
		"decay": 0.32,
		"sustain": 0.82,
		"release": 0.28,
		"chord_mode": ChordMode.POWER,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.SIXTEENTH,
		"arp_octaves": 2,
		"drone": false,
		"accent": Color(1.0, 0.42, 0.72),
	},
	{
		"id": "deep_sub_808",
		"category": "BASS",
		"name": "Deep Sub 808",
		"quick_id": "sub_bass",
		"subtitle": "Sub-octave triangle punch with warm saturation & glide",
		"waveform": Waveform.TRIANGLE,
		"scale_mode": ScaleMode.MINOR,
		"octave": -2,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.36,
		"filter_res": 0.20,
		"filter_env": 0.28,
		"sub_level": 0.94,
		"detune": 0.08,
		"overdrive": 0.40,
		"bitcrush": 0.0,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.04,
		"reverb_mix": 0.06,
		"reverb_preset": ReverbPreset.ROOM,
		"echo_enabled": false,
		"echo_mix": 0.10,
		"echo_time": 0.25,
		"echo_feedback": 0.18,
		"delay_sync_mode": 2,
		"delay_damping": 0.65,
		"delay_ping_pong": false,
		"lfo_depth": 0.10,
		"lfo_rate": 2.5,
		"lfo1_enabled": false,
		"lfo1_waveform": 0,
		"lfo1_sync": false,
		"lfo1_rate_hz": 2.0,
		"lfo1_sync_div": 2,
		"lfo1_to_cutoff": 0.0,
		"lfo1_to_pitch": 0.0,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": false,
		"lfo2_waveform": 1,
		"lfo2_sync": true,
		"lfo2_rate_hz": 0.5,
		"lfo2_sync_div": 1,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.0,
		"glide": 0.36,
		"attack": 0.006,
		"decay": 0.30,
		"sustain": 0.88,
		"release": 0.16,
		"chord_mode": ChordMode.OFF,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 1,
		"drone": false,
		"accent": Color(0.68, 0.36, 1.0),
	},
	{
		"id": "laser_theremin",
		"category": "LEAD",
		"name": "Laser Theremin",
		"quick_id": "cosmic",
		"subtitle": "Silky continuous sine lead with expressive vibrato & echo",
		"waveform": Waveform.SINE,
		"scale_mode": ScaleMode.FREE,
		"octave": 0,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.66,
		"filter_res": 0.20,
		"filter_env": 0.14,
		"sub_level": 0.14,
		"detune": 0.14,
		"overdrive": 0.14,
		"bitcrush": 0.0,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.32,
		"reverb_mix": 0.42,
		"reverb_preset": ReverbPreset.COSMIC,
		"echo_enabled": true,
		"echo_mix": 0.52,
		"echo_time": 0.34,
		"echo_feedback": 0.54,
		"delay_sync_mode": 3,
		"delay_damping": 0.38,
		"delay_ping_pong": true,
		"lfo_depth": 0.28,
		"lfo_rate": 5.6,
		"lfo1_enabled": true,
		"lfo1_waveform": 0,
		"lfo1_sync": false,
		"lfo1_rate_hz": 5.4,
		"lfo1_sync_div": 2,
		"lfo1_to_cutoff": 0.08,
		"lfo1_to_pitch": 0.14,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 1,
		"lfo2_sync": true,
		"lfo2_rate_hz": 0.6,
		"lfo2_sync_div": 1,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.26,
		"glide": 0.52,
		"attack": 0.035,
		"decay": 0.24,
		"sustain": 0.86,
		"release": 0.28,
		"chord_mode": ChordMode.OFF,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.SIXTEENTH,
		"arp_octaves": 2,
		"drone": false,
		"accent": Color(0.10, 0.92, 1.0),
	},
	{
		"id": "dark_reese",
		"category": "BASS",
		"name": "Dark Reese",
		"quick_id": "cyber_lead",
		"subtitle": "Wide detuned unison saw bass with menacing LFO wobble",
		"waveform": Waveform.SAWTOOTH,
		"scale_mode": ScaleMode.MINOR,
		"octave": -1,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.34,
		"filter_res": 0.48,
		"filter_env": 0.36,
		"sub_level": 0.68,
		"detune": 0.92,
		"overdrive": 0.58,
		"bitcrush": 0.0,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.44,
		"reverb_mix": 0.24,
		"reverb_preset": ReverbPreset.CAVERN,
		"echo_enabled": false,
		"echo_mix": 0.18,
		"echo_time": 0.28,
		"echo_feedback": 0.26,
		"delay_sync_mode": 2,
		"delay_damping": 0.60,
		"delay_ping_pong": true,
		"lfo_depth": 0.54,
		"lfo_rate": 2.6,
		"lfo1_enabled": true,
		"lfo1_waveform": 0,
		"lfo1_sync": true,
		"lfo1_rate_hz": 1.8,
		"lfo1_sync_div": 1,
		"lfo1_to_cutoff": 0.46,
		"lfo1_to_pitch": 0.0,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 1,
		"lfo2_sync": true,
		"lfo2_rate_hz": 0.6,
		"lfo2_sync_div": 0,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.18,
		"glide": 0.48,
		"attack": 0.025,
		"decay": 0.35,
		"sustain": 0.88,
		"release": 0.24,
		"chord_mode": ChordMode.OFF,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 1,
		"drone": false,
		"accent": Color(1.0, 0.22, 0.42),
	},
	{
		"id": "dream_keys",
		"category": "KEYS",
		"name": "Dream Keys",
		"quick_id": "vapor_pad",
		"subtitle": "Warm lo-fi 7th electric keys with subtle vinyl crackle",
		"waveform": Waveform.TRIANGLE,
		"scale_mode": ScaleMode.MAJOR,
		"octave": 0,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.56,
		"filter_res": 0.22,
		"filter_env": 0.40,
		"sub_level": 0.18,
		"detune": 0.42,
		"overdrive": 0.14,
		"bitcrush": 0.0,
		"vinyl_enabled": true,
		"vinyl_warmth": 0.66,
		"vinyl_crackle": 0.32,
		"chorus_mix": 0.62,
		"reverb_mix": 0.54,
		"reverb_preset": ReverbPreset.HALL,
		"echo_enabled": true,
		"echo_mix": 0.40,
		"echo_time": 0.36,
		"echo_feedback": 0.46,
		"delay_sync_mode": 3,
		"delay_damping": 0.58,
		"delay_ping_pong": true,
		"lfo_depth": 0.20,
		"lfo_rate": 2.4,
		"lfo1_enabled": true,
		"lfo1_waveform": 0,
		"lfo1_sync": false,
		"lfo1_rate_hz": 1.2,
		"lfo1_sync_div": 2,
		"lfo1_to_cutoff": 0.12,
		"lfo1_to_pitch": 0.07,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 1,
		"lfo2_sync": true,
		"lfo2_rate_hz": 0.7,
		"lfo2_sync_div": 1,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.30,
		"glide": 0.08,
		"attack": 0.014,
		"decay": 0.38,
		"sustain": 0.52,
		"release": 0.42,
		"chord_mode": ChordMode.SEVENTH,
		"arp_enabled": false,
		"arp_mode": ArpMode.CHORD_STAB,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 1,
		"drone": false,
		"accent": Color(1.0, 0.76, 0.24),
	},
	{
		"id": "hyper_trance",
		"category": "ARP",
		"name": "Hyper Trance",
		"quick_id": "pluck_arp",
		"subtitle": "Euphoric supersaw 1/16 trance arpeggio with stadium echo",
		"waveform": Waveform.SAWTOOTH,
		"scale_mode": ScaleMode.MINOR,
		"octave": 0,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.62,
		"filter_res": 0.34,
		"filter_env": 0.68,
		"sub_level": 0.30,
		"detune": 0.88,
		"overdrive": 0.28,
		"bitcrush": 0.0,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.64,
		"reverb_mix": 0.58,
		"reverb_preset": ReverbPreset.COSMIC,
		"echo_enabled": true,
		"echo_mix": 0.50,
		"echo_time": 0.26,
		"echo_feedback": 0.56,
		"delay_sync_mode": 3,
		"delay_damping": 0.28,
		"delay_ping_pong": true,
		"lfo_depth": 0.20,
		"lfo_rate": 4.0,
		"lfo1_enabled": true,
		"lfo1_waveform": 1,
		"lfo1_sync": true,
		"lfo1_rate_hz": 2.0,
		"lfo1_sync_div": 0,
		"lfo1_to_cutoff": 0.28,
		"lfo1_to_pitch": 0.0,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 0,
		"lfo2_sync": true,
		"lfo2_rate_hz": 1.0,
		"lfo2_sync_div": 2,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.36,
		"glide": 0.04,
		"attack": 0.006,
		"decay": 0.16,
		"sustain": 0.36,
		"release": 0.22,
		"chord_mode": ChordMode.TRIAD,
		"arp_enabled": true,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.SIXTEENTH,
		"arp_octaves": 2,
		"arp_rhythm_preset": 2,
		"drone": false,
		"accent": Color(0.22, 0.72, 1.0),
	},
	{
		"id": "lofi_tape_pad",
		"category": "PAD",
		"name": "Lo-Fi Tape Pad",
		"quick_id": "vapor_pad",
		"subtitle": "Nostalgic dusty tape pad with wow/flutter & warm room",
		"waveform": Waveform.TRIANGLE,
		"scale_mode": ScaleMode.PENTATONIC,
		"octave": 0,
		"filter_mode": FilterMode.LOWPASS,
		"filter_cutoff": 0.44,
		"filter_res": 0.16,
		"filter_env": 0.20,
		"sub_level": 0.28,
		"detune": 0.50,
		"overdrive": 0.18,
		"bitcrush": 0.05,
		"vinyl_enabled": true,
		"vinyl_warmth": 0.84,
		"vinyl_crackle": 0.46,
		"chorus_mix": 0.54,
		"reverb_mix": 0.48,
		"reverb_preset": ReverbPreset.ROOM,
		"echo_enabled": true,
		"echo_mix": 0.36,
		"echo_time": 0.40,
		"echo_feedback": 0.44,
		"delay_sync_mode": 2,
		"delay_damping": 0.78,
		"delay_ping_pong": false,
		"lfo_depth": 0.26,
		"lfo_rate": 1.6,
		"lfo1_enabled": true,
		"lfo1_waveform": 0,
		"lfo1_sync": false,
		"lfo1_rate_hz": 0.65,
		"lfo1_sync_div": 1,
		"lfo1_to_cutoff": 0.18,
		"lfo1_to_pitch": 0.10,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 1,
		"lfo2_sync": false,
		"lfo2_rate_hz": 0.32,
		"lfo2_sync_div": 0,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.26,
		"glide": 0.45,
		"attack": 0.24,
		"decay": 0.45,
		"sustain": 0.84,
		"release": 0.68,
		"chord_mode": ChordMode.SEVENTH,
		"arp_enabled": false,
		"arp_mode": ArpMode.UP,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 1,
		"drone": true,
		"accent": Color(1.0, 0.56, 0.32),
	},
	{
		"id": "crystal_shimmer",
		"category": "PAD",
		"name": "Crystal Shimmer",
		"quick_id": "cosmic",
		"subtitle": "High-octave ethereal FM shimmer with generative arp",
		"waveform": Waveform.HYPER_FM,
		"scale_mode": ScaleMode.MAJOR,
		"octave": 1,
		"filter_mode": FilterMode.HIGHPASS,
		"filter_cutoff": 0.26,
		"filter_res": 0.28,
		"filter_env": 0.36,
		"sub_level": 0.24,
		"detune": 0.64,
		"overdrive": 0.08,
		"bitcrush": 0.0,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.72,
		"reverb_mix": 0.86,
		"reverb_preset": ReverbPreset.COSMIC,
		"echo_enabled": true,
		"echo_mix": 0.64,
		"echo_time": 0.42,
		"echo_feedback": 0.68,
		"delay_sync_mode": 3,
		"delay_damping": 0.18,
		"delay_ping_pong": true,
		"lfo_depth": 0.22,
		"lfo_rate": 2.8,
		"lfo1_enabled": true,
		"lfo1_waveform": 0,
		"lfo1_sync": false,
		"lfo1_rate_hz": 0.45,
		"lfo1_sync_div": 0,
		"lfo1_to_cutoff": 0.24,
		"lfo1_to_pitch": 0.05,
		"lfo1_to_pan": 0.0,
		"lfo2_enabled": true,
		"lfo2_waveform": 0,
		"lfo2_sync": true,
		"lfo2_rate_hz": 0.5,
		"lfo2_sync_div": 1,
		"lfo2_to_cutoff": 0.0,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.56,
		"glide": 0.38,
		"attack": 0.14,
		"decay": 0.42,
		"sustain": 0.78,
		"release": 0.92,
		"chord_mode": ChordMode.TRIAD,
		"arp_enabled": true,
		"arp_mode": ArpMode.GENERATIVE,
		"arp_rate": ArpRate.EIGHTH,
		"arp_octaves": 2,
		"drone": false,
		"accent": Color(0.46, 0.98, 1.0),
	},
]

# Custom Glowing Color Palette Preset Themes
const COLOR_PALETTES := [
	{
		"id": "patch_auto",
		"name": "Patch Auto",
		"auto": true,
		"primary": Color(0.10, 0.92, 1.0),
		"secondary": Color(0.24, 0.52, 1.0),
		"tertiary": Color(0.95, 0.22, 0.88),
		"bg_tint": Color(1.0, 1.0, 1.0),
	},
	{
		"id": "cosmic_cyan",
		"name": "Cosmic Cyan",
		"auto": false,
		"primary": Color(0.08, 0.94, 1.0),
		"secondary": Color(0.18, 0.48, 1.0),
		"tertiary": Color(0.68, 0.28, 1.0),
		"bg_tint": Color(0.84, 0.98, 1.12),
	},
	{
		"id": "cyberpunk_magenta",
		"name": "Cyberpunk Magenta",
		"auto": false,
		"primary": Color(1.0, 0.16, 0.86),
		"secondary": Color(0.64, 0.18, 1.0),
		"tertiary": Color(0.12, 0.92, 1.0),
		"bg_tint": Color(1.14, 0.80, 1.08),
	},
	{
		"id": "acid_green",
		"name": "Acid Green",
		"auto": false,
		"primary": Color(0.48, 1.0, 0.16),
		"secondary": Color(0.08, 0.94, 0.58),
		"tertiary": Color(0.92, 1.0, 0.20),
		"bg_tint": Color(0.82, 1.12, 0.86),
	},
	{
		"id": "solar_amber",
		"name": "Solar Amber",
		"auto": false,
		"primary": Color(1.0, 0.62, 0.12),
		"secondary": Color(1.0, 0.28, 0.36),
		"tertiary": Color(1.0, 0.90, 0.28),
		"bg_tint": Color(1.16, 0.92, 0.78),
	},
	{
		"id": "hyper_violet",
		"name": "Hyper Violet",
		"auto": false,
		"primary": Color(0.68, 0.30, 1.0),
		"secondary": Color(0.32, 0.24, 1.0),
		"tertiary": Color(1.0, 0.24, 0.76),
		"bg_tint": Color(0.96, 0.82, 1.18),
	},
	{
		"id": "laser_mint",
		"name": "Laser Mint",
		"auto": false,
		"primary": Color(0.12, 1.0, 0.72),
		"secondary": Color(0.08, 0.78, 1.0),
		"tertiary": Color(0.52, 1.0, 0.34),
		"bg_tint": Color(0.80, 1.12, 1.04),
	},
	{
		"id": "crimson_pulse",
		"name": "Crimson Pulse",
		"auto": false,
		"primary": Color(1.0, 0.18, 0.38),
		"secondary": Color(1.0, 0.44, 0.14),
		"tertiary": Color(1.0, 0.22, 0.82),
		"bg_tint": Color(1.16, 0.80, 0.86),
	},
]


static func get_sound_bank_entry(idx: int) -> Dictionary:
	return SOUND_BANK[clampi(idx, 0, SOUND_BANK.size() - 1)]


static func get_color_palette(idx: int) -> Dictionary:
	return COLOR_PALETTES[clampi(idx, 0, COLOR_PALETTES.size() - 1)]




