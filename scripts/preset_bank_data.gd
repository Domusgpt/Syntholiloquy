class_name PresetBankData
extends RefCounted

const USER_PRESETS_STORAGE_KEY := "user_presets_v1"
const USER_PRESETS_LOCAL_PATH := "user://user_presets_v1.json"

const CATEGORIES := [
	"BASS",
	"LEAD",
	"PAD",
	"PLUCK & HARP",
	"KEYS & CHORD",
	"ARP & SEQ",
	"AMBIENT & SPACE",
	"GLITCH & FX",
]

const CATEGORY_COLORS := {
	"BASS": Color(1.0, 0.28, 0.44),
	"LEAD": Color(0.14, 0.92, 1.0),
	"PAD": Color(0.68, 0.38, 1.0),
	"PLUCK & HARP": Color(0.14, 1.0, 0.74),
	"KEYS & CHORD": Color(1.0, 0.76, 0.24),
	"ARP & SEQ": Color(0.32, 0.72, 1.0),
	"AMBIENT & SPACE": Color(0.95, 0.28, 0.88),
	"GLITCH & FX": Color(1.0, 0.56, 0.14),
	"USER": Color(0.55, 1.0, 0.28),
}

static var _factory_cache: Array[Dictionary] = []


static func normalize_category(raw_cat: String) -> String:
	var c := raw_cat.strip_edges().to_upper()
	match c:
		"BASS":
			return "BASS"
		"LEAD":
			return "LEAD"
		"PAD":
			return "PAD"
		"PLUCK", "HARP", "PLUCK & HARP":
			return "PLUCK & HARP"
		"KEYS", "CHORD", "BRASS", "BELL", "KEYS & CHORD":
			return "KEYS & CHORD"
		"ARP", "SEQ", "ARP & SEQ":
			return "ARP & SEQ"
		"DRONE", "CHOIR", "AMBIENT", "SPACE", "AMBIENT & SPACE":
			return "AMBIENT & SPACE"
		"GLITCH", "FX", "GLITCH & FX":
			return "GLITCH & FX"
		_:
			return "LEAD"


static func get_category_color(category: String) -> Color:
	if CATEGORY_COLORS.has(category):
		return CATEGORY_COLORS[category]
	return Color(0.14, 0.92, 1.0)


static func get_factory_bank() -> Array[Dictionary]:
	if not _factory_cache.is_empty():
		return _factory_cache
	_factory_cache = _build_factory_bank()
	return _factory_cache


static func _cat_base(category: String) -> Dictionary:
	match category:
		"BASS":
			return {
				"waveform": SynthPresets.Waveform.SAWTOOTH,
				"scale_mode": SynthPresets.ScaleMode.MINOR,
				"octave": -1,
				"filter_mode": SynthPresets.FilterMode.LOWPASS,
				"filter_cutoff": 0.36,
				"filter_res": 0.44,
				"filter_env": 0.48,
				"sub_level": 0.62,
				"detune": 0.36,
				"overdrive": 0.46,
				"bitcrush": 0.0,
				"vinyl_enabled": false,
				"vinyl_warmth": 0.0,
				"vinyl_crackle": 0.0,
				"chorus_mix": 0.16,
				"reverb_mix": 0.14,
				"reverb_preset": SynthPresets.ReverbPreset.ROOM,
				"echo_enabled": false,
				"echo_mix": 0.18,
				"echo_time": 0.24,
				"echo_feedback": 0.26,
				"delay_sync_mode": 2,
				"delay_damping": 0.58,
				"delay_ping_pong": false,
				"lfo_depth": 0.24,
				"lfo_rate": 3.2,
				"lfo1_enabled": false,
				"lfo1_waveform": 0,
				"lfo1_sync": true,
				"lfo1_rate_hz": 2.0,
				"lfo1_sync_div": 2,
				"lfo1_to_cutoff": 0.22,
				"lfo1_to_pitch": 0.0,
				"lfo1_to_pan": 0.0,
				"lfo2_enabled": false,
				"lfo2_waveform": 1,
				"lfo2_sync": true,
				"lfo2_rate_hz": 0.6,
				"lfo2_sync_div": 1,
				"lfo2_to_cutoff": 0.0,
				"lfo2_to_pitch": 0.0,
				"lfo2_to_pan": 0.0,
				"glide": 0.24,
				"attack": 0.008,
				"decay": 0.22,
				"sustain": 0.72,
				"release": 0.14,
				"chord_mode": SynthPresets.ChordMode.OFF,
				"arp_enabled": false,
				"arp_mode": SynthPresets.ArpMode.UP,
				"arp_rate": SynthPresets.ArpRate.SIXTEENTH,
				"arp_octaves": 1,
				"drone": false,
			}
		"LEAD":
			return {
				"waveform": SynthPresets.Waveform.SAWTOOTH,
				"scale_mode": SynthPresets.ScaleMode.MINOR,
				"octave": 0,
				"filter_mode": SynthPresets.FilterMode.LOWPASS,
				"filter_cutoff": 0.68,
				"filter_res": 0.32,
				"filter_env": 0.36,
				"sub_level": 0.22,
				"detune": 0.52,
				"overdrive": 0.34,
				"bitcrush": 0.0,
				"vinyl_enabled": false,
				"vinyl_warmth": 0.0,
				"vinyl_crackle": 0.0,
				"chorus_mix": 0.38,
				"reverb_mix": 0.36,
				"reverb_preset": SynthPresets.ReverbPreset.HALL,
				"echo_enabled": true,
				"echo_mix": 0.42,
				"echo_time": 0.30,
				"echo_feedback": 0.46,
				"delay_sync_mode": 3,
				"delay_damping": 0.38,
				"delay_ping_pong": true,
				"lfo_depth": 0.22,
				"lfo_rate": 5.4,
				"lfo1_enabled": true,
				"lfo1_waveform": 0,
				"lfo1_sync": false,
				"lfo1_rate_hz": 5.2,
				"lfo1_sync_div": 2,
				"lfo1_to_cutoff": 0.10,
				"lfo1_to_pitch": 0.10,
				"lfo1_to_pan": 0.0,
				"lfo2_enabled": true,
				"lfo2_waveform": 1,
				"lfo2_sync": true,
				"lfo2_rate_hz": 0.8,
				"lfo2_sync_div": 1,
				"lfo2_to_cutoff": 0.0,
				"lfo2_to_pitch": 0.0,
				"lfo2_to_pan": 0.22,
				"glide": 0.34,
				"attack": 0.014,
				"decay": 0.24,
				"sustain": 0.84,
				"release": 0.24,
				"chord_mode": SynthPresets.ChordMode.OFF,
				"arp_enabled": false,
				"arp_mode": SynthPresets.ArpMode.UP,
				"arp_rate": SynthPresets.ArpRate.SIXTEENTH,
				"arp_octaves": 2,
				"drone": false,
			}
		"PAD":
			return {
				"waveform": SynthPresets.Waveform.SAWTOOTH,
				"scale_mode": SynthPresets.ScaleMode.MAJOR,
				"octave": 0,
				"filter_mode": SynthPresets.FilterMode.LOWPASS,
				"filter_cutoff": 0.50,
				"filter_res": 0.20,
				"filter_env": 0.22,
				"sub_level": 0.26,
				"detune": 0.68,
				"overdrive": 0.12,
				"bitcrush": 0.0,
				"vinyl_enabled": false,
				"vinyl_warmth": 0.0,
				"vinyl_crackle": 0.0,
				"chorus_mix": 0.64,
				"reverb_mix": 0.68,
				"reverb_preset": SynthPresets.ReverbPreset.HALL,
				"echo_enabled": true,
				"echo_mix": 0.44,
				"echo_time": 0.42,
				"echo_feedback": 0.54,
				"delay_sync_mode": 3,
				"delay_damping": 0.48,
				"delay_ping_pong": true,
				"lfo_depth": 0.22,
				"lfo_rate": 1.4,
				"lfo1_enabled": true,
				"lfo1_waveform": 0,
				"lfo1_sync": false,
				"lfo1_rate_hz": 0.55,
				"lfo1_sync_div": 0,
				"lfo1_to_cutoff": 0.24,
				"lfo1_to_pitch": 0.04,
				"lfo1_to_pan": 0.0,
				"lfo2_enabled": true,
				"lfo2_waveform": 1,
				"lfo2_sync": true,
				"lfo2_rate_hz": 0.4,
				"lfo2_sync_div": 0,
				"lfo2_to_cutoff": 0.0,
				"lfo2_to_pitch": 0.0,
				"lfo2_to_pan": 0.34,
				"glide": 0.42,
				"attack": 0.24,
				"decay": 0.48,
				"sustain": 0.86,
				"release": 0.78,
				"chord_mode": SynthPresets.ChordMode.TRIAD,
				"arp_enabled": false,
				"arp_mode": SynthPresets.ArpMode.UP,
				"arp_rate": SynthPresets.ArpRate.EIGHTH,
				"arp_octaves": 2,
				"drone": false,
			}
		"PLUCK & HARP":
			return {
				"waveform": SynthPresets.Waveform.TRIANGLE,
				"scale_mode": SynthPresets.ScaleMode.PENTATONIC,
				"octave": 0,
				"filter_mode": SynthPresets.FilterMode.LOWPASS,
				"filter_cutoff": 0.58,
				"filter_res": 0.28,
				"filter_env": 0.64,
				"sub_level": 0.14,
				"detune": 0.30,
				"overdrive": 0.14,
				"bitcrush": 0.0,
				"vinyl_enabled": false,
				"vinyl_warmth": 0.0,
				"vinyl_crackle": 0.0,
				"chorus_mix": 0.46,
				"reverb_mix": 0.52,
				"reverb_preset": SynthPresets.ReverbPreset.HALL,
				"echo_enabled": true,
				"echo_mix": 0.46,
				"echo_time": 0.28,
				"echo_feedback": 0.48,
				"delay_sync_mode": 3,
				"delay_damping": 0.34,
				"delay_ping_pong": true,
				"lfo_depth": 0.16,
				"lfo_rate": 3.4,
				"lfo1_enabled": false,
				"lfo1_waveform": 0,
				"lfo1_sync": false,
				"lfo1_rate_hz": 2.2,
				"lfo1_sync_div": 2,
				"lfo1_to_cutoff": 0.12,
				"lfo1_to_pitch": 0.0,
				"lfo1_to_pan": 0.0,
				"lfo2_enabled": true,
				"lfo2_waveform": 1,
				"lfo2_sync": true,
				"lfo2_rate_hz": 0.7,
				"lfo2_sync_div": 1,
				"lfo2_to_cutoff": 0.0,
				"lfo2_to_pitch": 0.0,
				"lfo2_to_pan": 0.28,
				"glide": 0.06,
				"attack": 0.006,
				"decay": 0.22,
				"sustain": 0.26,
				"release": 0.38,
				"chord_mode": SynthPresets.ChordMode.OFF,
				"arp_enabled": false,
				"arp_mode": SynthPresets.ArpMode.UP,
				"arp_rate": SynthPresets.ArpRate.SIXTEENTH,
				"arp_octaves": 2,
				"drone": false,
			}
		"KEYS & CHORD":
			return {
				"waveform": SynthPresets.Waveform.TRIANGLE,
				"scale_mode": SynthPresets.ScaleMode.MAJOR,
				"octave": 0,
				"filter_mode": SynthPresets.FilterMode.LOWPASS,
				"filter_cutoff": 0.60,
				"filter_res": 0.22,
				"filter_env": 0.44,
				"sub_level": 0.18,
				"detune": 0.42,
				"overdrive": 0.18,
				"bitcrush": 0.0,
				"vinyl_enabled": false,
				"vinyl_warmth": 0.0,
				"vinyl_crackle": 0.0,
				"chorus_mix": 0.54,
				"reverb_mix": 0.46,
				"reverb_preset": SynthPresets.ReverbPreset.HALL,
				"echo_enabled": true,
				"echo_mix": 0.34,
				"echo_time": 0.34,
				"echo_feedback": 0.42,
				"delay_sync_mode": 3,
				"delay_damping": 0.48,
				"delay_ping_pong": true,
				"lfo_depth": 0.18,
				"lfo_rate": 2.6,
				"lfo1_enabled": true,
				"lfo1_waveform": 0,
				"lfo1_sync": false,
				"lfo1_rate_hz": 1.4,
				"lfo1_sync_div": 2,
				"lfo1_to_cutoff": 0.10,
				"lfo1_to_pitch": 0.05,
				"lfo1_to_pan": 0.0,
				"lfo2_enabled": true,
				"lfo2_waveform": 1,
				"lfo2_sync": true,
				"lfo2_rate_hz": 0.6,
				"lfo2_sync_div": 1,
				"lfo2_to_cutoff": 0.0,
				"lfo2_to_pitch": 0.0,
				"lfo2_to_pan": 0.24,
				"glide": 0.08,
				"attack": 0.012,
				"decay": 0.36,
				"sustain": 0.54,
				"release": 0.40,
				"chord_mode": SynthPresets.ChordMode.SEVENTH,
				"arp_enabled": false,
				"arp_mode": SynthPresets.ArpMode.CHORD_STAB,
				"arp_rate": SynthPresets.ArpRate.EIGHTH,
				"arp_octaves": 1,
				"drone": false,
			}
		"ARP & SEQ":
			return {
				"waveform": SynthPresets.Waveform.SAWTOOTH,
				"scale_mode": SynthPresets.ScaleMode.MINOR,
				"octave": 0,
				"filter_mode": SynthPresets.FilterMode.LOWPASS,
				"filter_cutoff": 0.56,
				"filter_res": 0.38,
				"filter_env": 0.62,
				"sub_level": 0.28,
				"detune": 0.64,
				"overdrive": 0.28,
				"bitcrush": 0.0,
				"vinyl_enabled": false,
				"vinyl_warmth": 0.0,
				"vinyl_crackle": 0.0,
				"chorus_mix": 0.48,
				"reverb_mix": 0.42,
				"reverb_preset": SynthPresets.ReverbPreset.HALL,
				"echo_enabled": true,
				"echo_mix": 0.46,
				"echo_time": 0.25,
				"echo_feedback": 0.50,
				"delay_sync_mode": 3,
				"delay_damping": 0.34,
				"delay_ping_pong": true,
				"lfo_depth": 0.22,
				"lfo_rate": 4.2,
				"lfo1_enabled": true,
				"lfo1_waveform": 1,
				"lfo1_sync": true,
				"lfo1_rate_hz": 2.0,
				"lfo1_sync_div": 1,
				"lfo1_to_cutoff": 0.26,
				"lfo1_to_pitch": 0.0,
				"lfo1_to_pan": 0.0,
				"lfo2_enabled": true,
				"lfo2_waveform": 0,
				"lfo2_sync": true,
				"lfo2_rate_hz": 1.0,
				"lfo2_sync_div": 2,
				"lfo2_to_cutoff": 0.0,
				"lfo2_to_pitch": 0.0,
				"lfo2_to_pan": 0.32,
				"glide": 0.05,
				"attack": 0.006,
				"decay": 0.16,
				"sustain": 0.38,
				"release": 0.20,
				"chord_mode": SynthPresets.ChordMode.TRIAD,
				"arp_enabled": true,
				"arp_mode": SynthPresets.ArpMode.UP,
				"arp_rate": SynthPresets.ArpRate.SIXTEENTH,
				"arp_octaves": 2,
				"arp_rhythm_preset": 0,
				"drone": false,
			}
		"AMBIENT & SPACE":
			return {
				"waveform": SynthPresets.Waveform.SINE,
				"scale_mode": SynthPresets.ScaleMode.PENTATONIC,
				"octave": 0,
				"filter_mode": SynthPresets.FilterMode.LOWPASS,
				"filter_cutoff": 0.46,
				"filter_res": 0.22,
				"filter_env": 0.20,
				"sub_level": 0.32,
				"detune": 0.58,
				"overdrive": 0.10,
				"bitcrush": 0.0,
				"vinyl_enabled": false,
				"vinyl_warmth": 0.0,
				"vinyl_crackle": 0.0,
				"chorus_mix": 0.70,
				"reverb_mix": 0.84,
				"reverb_preset": SynthPresets.ReverbPreset.COSMIC,
				"echo_enabled": true,
				"echo_mix": 0.62,
				"echo_time": 0.48,
				"echo_feedback": 0.68,
				"delay_sync_mode": 3,
				"delay_damping": 0.30,
				"delay_ping_pong": true,
				"lfo_depth": 0.26,
				"lfo_rate": 0.8,
				"lfo1_enabled": true,
				"lfo1_waveform": 0,
				"lfo1_sync": false,
				"lfo1_rate_hz": 0.35,
				"lfo1_sync_div": 0,
				"lfo1_to_cutoff": 0.28,
				"lfo1_to_pitch": 0.04,
				"lfo1_to_pan": 0.0,
				"lfo2_enabled": true,
				"lfo2_waveform": 1,
				"lfo2_sync": false,
				"lfo2_rate_hz": 0.22,
				"lfo2_sync_div": 0,
				"lfo2_to_cutoff": 0.0,
				"lfo2_to_pitch": 0.0,
				"lfo2_to_pan": 0.52,
				"glide": 0.62,
				"attack": 0.34,
				"decay": 0.60,
				"sustain": 0.90,
				"release": 1.10,
				"chord_mode": SynthPresets.ChordMode.TRIAD,
				"arp_enabled": false,
				"arp_mode": SynthPresets.ArpMode.GENERATIVE,
				"arp_rate": SynthPresets.ArpRate.EIGHTH,
				"arp_octaves": 2,
				"drone": true,
			}
		_:  # GLITCH & FX
			return {
				"waveform": SynthPresets.Waveform.HYPER_FM,
				"scale_mode": SynthPresets.ScaleMode.PHRYGIAN,
				"octave": 0,
				"filter_mode": SynthPresets.FilterMode.BANDPASS,
				"filter_cutoff": 0.58,
				"filter_res": 0.66,
				"filter_env": 0.58,
				"sub_level": 0.16,
				"detune": 0.48,
				"overdrive": 0.54,
				"bitcrush": 0.38,
				"vinyl_enabled": false,
				"vinyl_warmth": 0.0,
				"vinyl_crackle": 0.0,
				"chorus_mix": 0.32,
				"reverb_mix": 0.36,
				"reverb_preset": SynthPresets.ReverbPreset.CAVERN,
				"echo_enabled": true,
				"echo_mix": 0.54,
				"echo_time": 0.16,
				"echo_feedback": 0.64,
				"delay_sync_mode": 4,
				"delay_damping": 0.24,
				"delay_ping_pong": true,
				"lfo_depth": 0.72,
				"lfo_rate": 10.5,
				"lfo1_enabled": true,
				"lfo1_waveform": 3,
				"lfo1_sync": false,
				"lfo1_rate_hz": 9.8,
				"lfo1_sync_div": 4,
				"lfo1_to_cutoff": 0.54,
				"lfo1_to_pitch": 0.24,
				"lfo1_to_pan": 0.0,
				"lfo2_enabled": true,
				"lfo2_waveform": 2,
				"lfo2_sync": true,
				"lfo2_rate_hz": 4.2,
				"lfo2_sync_div": 3,
				"lfo2_to_cutoff": 0.0,
				"lfo2_to_pitch": 0.0,
				"lfo2_to_pan": 0.48,
				"glide": 0.16,
				"attack": 0.008,
				"decay": 0.18,
				"sustain": 0.60,
				"release": 0.24,
				"chord_mode": SynthPresets.ChordMode.OFF,
				"arp_enabled": false,
				"arp_mode": SynthPresets.ArpMode.RANDOM,
				"arp_rate": SynthPresets.ArpRate.THIRTYSECOND,
				"arp_octaves": 2,
				"drone": false,
			}


static func _make_entry(id: String, name: String, category: String, subtitle: String, overrides: Dictionary) -> Dictionary:
	var entry: Dictionary = _cat_base(category).duplicate(true)
	entry["id"] = id
	entry["name"] = name
	entry["category"] = category
	entry["subtitle"] = subtitle
	entry["is_user"] = false
	entry["accent"] = get_category_color(category)
	for k in overrides.keys():
		entry[k] = overrides[k]
	return entry


static func _build_factory_bank() -> Array[Dictionary]:
	var bank: Array[Dictionary] = []

	# 1) Preserve all 16 original signature presets at indices 0..15 for full backwards compatibility
	for orig in SynthPresets.SOUND_BANK:
		var d: Dictionary = (orig as Dictionary).duplicate(true)
		d["category"] = normalize_category(str(d.get("category", "LEAD")))
		d["is_user"] = false
		bank.append(d)

	var W_SINE := SynthPresets.Waveform.SINE
	var W_TRI := SynthPresets.Waveform.TRIANGLE
	var W_SAW := SynthPresets.Waveform.SAWTOOTH
	var W_SQR := SynthPresets.Waveform.SQUARE
	var W_FM := SynthPresets.Waveform.HYPER_FM

	var F_LP := SynthPresets.FilterMode.LOWPASS
	var F_BP := SynthPresets.FilterMode.BANDPASS
	var F_HP := SynthPresets.FilterMode.HIGHPASS

	var S_FREE := SynthPresets.ScaleMode.FREE
	var S_PENTA := SynthPresets.ScaleMode.PENTATONIC
	var S_MIN := SynthPresets.ScaleMode.MINOR
	var S_MAJ := SynthPresets.ScaleMode.MAJOR
	var S_PHR := SynthPresets.ScaleMode.PHRYGIAN

	var R_ROOM := SynthPresets.ReverbPreset.ROOM
	var R_HALL := SynthPresets.ReverbPreset.HALL
	var R_CAV := SynthPresets.ReverbPreset.CAVERN
	var R_COS := SynthPresets.ReverbPreset.COSMIC

	var C_OFF := SynthPresets.ChordMode.OFF
	var C_PWR := SynthPresets.ChordMode.POWER
	var C_TRI := SynthPresets.ChordMode.TRIAD
	var C_7TH := SynthPresets.ChordMode.SEVENTH

	var A_UP := SynthPresets.ArpMode.UP
	var A_DN := SynthPresets.ArpMode.DOWN
	var A_UD := SynthPresets.ArpMode.UP_DOWN
	var A_RND := SynthPresets.ArpMode.RANDOM
	var A_CNV := SynthPresets.ArpMode.CONVERGENT
	var A_STB := SynthPresets.ArpMode.CHORD_STAB
	var A_GEN := SynthPresets.ArpMode.GENERATIVE

	var AR_4 := SynthPresets.ArpRate.QUARTER
	var AR_8 := SynthPresets.ArpRate.EIGHTH
	var AR_16 := SynthPresets.ArpRate.SIXTEENTH
	var AR_32 := SynthPresets.ArpRate.THIRTYSECOND

	# 2) BASS (18 additional -> 21 total)
	var bass_specs := [
		["neon_303", "Neon 303 Squelch", "Liquid resonant acid bass with snappy filter bite", {"waveform": W_SAW, "scale_mode": S_PHR, "filter_cutoff": 0.28, "filter_res": 0.82, "filter_env": 0.74, "overdrive": 0.66, "glide": 0.30, "accent": Color(0.55, 1.0, 0.20)}],
		["sub_quake", "Sub Quake 808", "Seismic pure sine sub bass with soft saturation", {"waveform": W_SINE, "octave": -2, "filter_cutoff": 0.30, "filter_res": 0.14, "sub_level": 0.92, "detune": 0.04, "overdrive": 0.32, "decay": 0.42, "sustain": 0.86, "release": 0.30, "accent": Color(0.70, 0.30, 1.0)}],
		["cyber_funk", "Cyber Funk Slap", "Punchy FM slap bass with bright transient bark", {"waveform": W_FM, "filter_cutoff": 0.44, "filter_res": 0.48, "filter_env": 0.78, "overdrive": 0.38, "decay": 0.16, "sustain": 0.34, "accent": Color(1.0, 0.42, 0.18)}],
		["velvet_moog", "Velvet Ladder Bass", "Creamy analog low-end with rich ladder warmth", {"waveform": W_SAW, "filter_cutoff": 0.34, "filter_res": 0.36, "filter_env": 0.52, "sub_level": 0.66, "detune": 0.24, "overdrive": 0.28, "chorus_mix": 0.22, "accent": Color(1.0, 0.62, 0.24)}],
		["neuro_growl", "Neuro Growl", "Snarling bandpass neuro bass with synced LFO teeth", {"waveform": W_FM, "filter_mode": F_BP, "filter_cutoff": 0.42, "filter_res": 0.74, "detune": 0.86, "overdrive": 0.76, "lfo1_enabled": true, "lfo1_to_cutoff": 0.58, "lfo1_sync_div": 2, "accent": Color(0.32, 1.0, 0.46)}],
		["outrun_drive", "Outrun Octave Bass", "Driving 80s retro synthwave octave bassline", {"waveform": W_SAW, "filter_cutoff": 0.48, "filter_res": 0.30, "filter_env": 0.60, "sub_level": 0.54, "detune": 0.48, "chorus_mix": 0.38, "decay": 0.18, "sustain": 0.48, "accent": Color(1.0, 0.18, 0.66)}],
		["hollow_donk", "Hollow UK Donk", "Hollow square-FM club bass with percussive knock", {"waveform": W_SQR, "filter_cutoff": 0.40, "filter_res": 0.56, "filter_env": 0.72, "sub_level": 0.44, "overdrive": 0.40, "decay": 0.14, "sustain": 0.24, "accent": Color(0.18, 0.96, 0.84)}],
		["dub_wobble", "Dubstep Wobble", "Heavy synced LFO lowpass wobble with deep sub", {"waveform": W_SAW, "octave": -2, "filter_cutoff": 0.26, "filter_res": 0.68, "sub_level": 0.84, "detune": 0.72, "overdrive": 0.68, "lfo1_enabled": true, "lfo1_sync": true, "lfo1_sync_div": 3, "lfo1_to_cutoff": 0.72, "accent": Color(0.76, 0.22, 1.0)}],
		["rubber_pluck", "Rubber Bass Pluck", "Elastic snappy triangle-sub bass for house grooves", {"waveform": W_TRI, "filter_cutoff": 0.38, "filter_res": 0.40, "filter_env": 0.66, "sub_level": 0.74, "detune": 0.12, "decay": 0.16, "sustain": 0.32, "accent": Color(0.24, 0.84, 1.0)}],
		["industrial_grind", "Industrial Grind", "Bitcrushed aggressive saw bass with dark cavern room", {"waveform": W_SAW, "scale_mode": S_PHR, "filter_cutoff": 0.52, "filter_res": 0.62, "overdrive": 0.84, "bitcrush": 0.32, "reverb_preset": R_CAV, "reverb_mix": 0.24, "accent": Color(1.0, 0.20, 0.28)}],
		["deep_house_organ", "Deep House Organ", "Classic percussive FM-organ bass with warm sub", {"waveform": W_FM, "filter_cutoff": 0.42, "filter_res": 0.24, "filter_env": 0.46, "sub_level": 0.64, "detune": 0.18, "decay": 0.20, "sustain": 0.42, "accent": Color(0.20, 0.78, 1.0)}],
		["acid_pwm", "Acid PWM Pulse", "Pulsating square bass with resonant filter sweep", {"waveform": W_SQR, "scale_mode": S_PHR, "filter_cutoff": 0.32, "filter_res": 0.76, "filter_env": 0.62, "detune": 0.34, "overdrive": 0.56, "lfo1_enabled": true, "lfo1_to_cutoff": 0.34, "accent": Color(0.66, 1.0, 0.18)}],
		["tape_sub", "Lo-Fi Tape Sub", "Warm saturated triangle sub with vintage vinyl dust", {"waveform": W_TRI, "octave": -2, "filter_cutoff": 0.30, "filter_res": 0.16, "sub_level": 0.86, "vinyl_enabled": true, "vinyl_warmth": 0.78, "vinyl_crackle": 0.26, "accent": Color(1.0, 0.56, 0.30)}],
		["plasma_reese", "Plasma Reese", "Wide detuned stereo saw bass with slow phase swirl", {"waveform": W_SAW, "filter_cutoff": 0.40, "filter_res": 0.46, "sub_level": 0.70, "detune": 0.96, "chorus_mix": 0.56, "overdrive": 0.54, "lfo2_enabled": true, "lfo2_to_pan": 0.34, "accent": Color(0.96, 0.24, 0.74)}],
		["modular_zap_bass", "Modular Zap Bass", "Fast envelope punch bass with ping-pong delay tail", {"waveform": W_SQR, "filter_cutoff": 0.34, "filter_res": 0.64, "filter_env": 0.86, "echo_enabled": true, "echo_mix": 0.30, "decay": 0.12, "sustain": 0.22, "accent": Color(0.14, 1.0, 0.64)}],
		["dark_techno_rumble", "Techno Rumble", "Cavernous distorted sub bass with hypnotic decay", {"waveform": W_SINE, "octave": -2, "filter_cutoff": 0.24, "filter_res": 0.38, "sub_level": 0.95, "overdrive": 0.64, "reverb_preset": R_CAV, "reverb_mix": 0.46, "release": 0.46, "accent": Color(0.88, 0.22, 0.38)}],
		["disco_octave", "Nu-Disco Octave", "Bright funky saw-square bass with chorus shimmer", {"waveform": W_SAW, "scale_mode": S_MAJ, "filter_cutoff": 0.54, "filter_res": 0.34, "filter_env": 0.56, "chorus_mix": 0.42, "overdrive": 0.24, "decay": 0.18, "sustain": 0.46, "accent": Color(1.0, 0.78, 0.22)}],
		["glitch_sub", "Glitch Bit Bass", "Stepped S&H modulated crushed sub-lead hybrid", {"waveform": W_SQR, "filter_cutoff": 0.46, "filter_res": 0.58, "bitcrush": 0.44, "overdrive": 0.60, "lfo1_enabled": true, "lfo1_waveform": 3, "lfo1_to_cutoff": 0.48, "accent": Color(1.0, 0.44, 0.14)}],
	]
	for sp in bass_specs:
		bank.append(_make_entry(sp[0], sp[1], "BASS", sp[2], sp[3]))

	# 3) LEAD (19 additional -> 21 total)
	var lead_specs := [
		["hyper_supersaw", "Hyper Supersaw", "Massive wide detuned festival lead with cosmic tail", {"waveform": W_SAW, "detune": 0.94, "filter_cutoff": 0.78, "chorus_mix": 0.68, "reverb_preset": R_COS, "reverb_mix": 0.52, "overdrive": 0.36, "accent": Color(0.18, 0.88, 1.0)}],
		["chiptune_hero", "8-Bit Chiptune", "Crisp arcade pulse lead with subtle bitcrush grit", {"waveform": W_SQR, "scale_mode": S_MAJ, "octave": 1, "filter_cutoff": 0.86, "detune": 0.08, "bitcrush": 0.26, "reverb_preset": R_ROOM, "reverb_mix": 0.18, "glide": 0.06, "accent": Color(0.45, 1.0, 0.28)}],
		["silk_portamento", "Silk Portamento", "Smooth gliding sine-triangle solo lead with vibrato", {"waveform": W_SINE, "scale_mode": S_FREE, "filter_cutoff": 0.72, "glide": 0.76, "lfo1_enabled": true, "lfo1_rate_hz": 5.8, "lfo1_to_pitch": 0.16, "reverb_mix": 0.48, "accent": Color(0.32, 0.96, 1.0)}],
		["blade_saw", "Vangelis Brass Lead", "Expressive slow-blooming sci-fi cinematic saw lead", {"waveform": W_SAW, "filter_cutoff": 0.56, "filter_res": 0.30, "filter_env": 0.54, "detune": 0.66, "attack": 0.09, "release": 0.58, "reverb_preset": R_COS, "reverb_mix": 0.68, "accent": Color(1.0, 0.58, 0.18)}],
		["fm_razor", "FM Razor Edge", "Cutting hyper-FM lead with metallic harmonic bite", {"waveform": W_FM, "filter_cutoff": 0.76, "filter_res": 0.44, "overdrive": 0.52, "detune": 0.36, "echo_mix": 0.46, "accent": Color(1.0, 0.22, 0.72)}],
		["neon_whistle", "Neon Air Whistle", "Pure high-octave flute-like sine lead in concert hall", {"waveform": W_SINE, "scale_mode": S_PENTA, "octave": 1, "filter_cutoff": 0.82, "detune": 0.14, "reverb_preset": R_HALL, "reverb_mix": 0.58, "glide": 0.44, "accent": Color(0.48, 1.0, 0.92)}],
		["acid_screamer", "Acid Screamer", "High-resonance squelchy saw lead with overdrive fire", {"waveform": W_SAW, "scale_mode": S_PHR, "filter_cutoff": 0.54, "filter_res": 0.84, "filter_env": 0.68, "overdrive": 0.74, "glide": 0.42, "accent": Color(0.62, 1.0, 0.16)}],
		["vapor_sax", "Vaporwave Solo", "Nostalgic warm lo-fi triangle lead with tape flutter", {"waveform": W_TRI, "scale_mode": S_PENTA, "filter_cutoff": 0.58, "vinyl_enabled": true, "vinyl_warmth": 0.74, "vinyl_crackle": 0.24, "chorus_mix": 0.58, "glide": 0.48, "accent": Color(1.0, 0.36, 0.82)}],
		["plasma_fifth", "Plasma Power Lead", "Power-chord stacked rock-synth lead with stadium delay", {"waveform": W_SAW, "chord_mode": C_PWR, "filter_cutoff": 0.72, "overdrive": 0.62, "detune": 0.64, "reverb_preset": R_COS, "reverb_mix": 0.46, "accent": Color(1.0, 0.30, 0.36)}],
		["crystal_theremin", "Crystal Theremin", "Glass-clear unquantized FM-sine lead for gliding vibrato", {"waveform": W_FM, "scale_mode": S_FREE, "octave": 1, "filter_cutoff": 0.64, "detune": 0.20, "glide": 0.68, "reverb_preset": R_COS, "reverb_mix": 0.64, "accent": Color(0.28, 0.96, 1.0)}],
		["square_sync", "Retro Square Sync", "Punchy classic square lead with snappy filter decay", {"waveform": W_SQR, "filter_cutoff": 0.64, "filter_res": 0.48, "filter_env": 0.58, "detune": 0.42, "overdrive": 0.38, "accent": Color(0.24, 0.76, 1.0)}],
		["sitar_laser", "Phrygian Laser", "Exotic Phrygian resonant bandpass lead with ping-pong", {"waveform": W_FM, "scale_mode": S_PHR, "filter_mode": F_BP, "filter_cutoff": 0.62, "filter_res": 0.66, "overdrive": 0.46, "glide": 0.38, "accent": Color(1.0, 0.68, 0.14)}],
		["trance_anthem", "Trance Anthem", "Euphoric bright supersaw lead with wide stereo chorus", {"waveform": W_SAW, "scale_mode": S_MIN, "octave": 1, "filter_cutoff": 0.82, "detune": 0.90, "chorus_mix": 0.72, "reverb_preset": R_COS, "reverb_mix": 0.58, "accent": Color(0.20, 0.68, 1.0)}],
		["velvet_tri", "Velvet Triangle", "Warm intimate solo triangle lead with gentle room echo", {"waveform": W_TRI, "scale_mode": S_MAJ, "filter_cutoff": 0.66, "filter_res": 0.18, "chorus_mix": 0.34, "reverb_preset": R_ROOM, "reverb_mix": 0.32, "glide": 0.28, "accent": Color(0.36, 1.0, 0.72)}],
		["cyber_violin", "Cyber Bowed Lead", "Slow-attack expressive bowed synth lead with deep hall", {"waveform": W_SAW, "scale_mode": S_FREE, "filter_mode": F_BP, "filter_cutoff": 0.60, "filter_res": 0.36, "attack": 0.14, "release": 0.44, "lfo1_to_pitch": 0.18, "reverb_preset": R_HALL, "reverb_mix": 0.62, "accent": Color(0.84, 0.34, 1.0)}],
		["highpass_siren", "Highpass Laser", "Airy highpass-filtered lead cutting through dense mixes", {"waveform": W_SAW, "filter_mode": F_HP, "filter_cutoff": 0.34, "filter_res": 0.54, "detune": 0.62, "echo_mix": 0.54, "accent": Color(0.12, 1.0, 0.90)}],
		["arcade_glide", "Arcade Glide", "Fast portamento chiptune-square lead with tight slapback", {"waveform": W_SQR, "scale_mode": S_PENTA, "octave": 1, "filter_cutoff": 0.78, "glide": 0.56, "bitcrush": 0.14, "echo_time": 0.14, "echo_mix": 0.38, "accent": Color(1.0, 0.86, 0.20)}],
		["dark_lead_fm", "Obsidian FM Lead", "Brooding low-octave FM lead with cavernous delay tail", {"waveform": W_FM, "octave": -1, "filter_cutoff": 0.46, "filter_res": 0.42, "overdrive": 0.58, "reverb_preset": R_CAV, "reverb_mix": 0.54, "accent": Color(0.76, 0.24, 1.0)}],
		["solar_flare_lead", "Solar Flare Lead", "Searing detuned saw-sub lead with blazing filter bloom", {"waveform": W_SAW, "filter_cutoff": 0.70, "filter_res": 0.50, "filter_env": 0.64, "sub_level": 0.46, "detune": 0.78, "overdrive": 0.60, "accent": Color(1.0, 0.48, 0.14)}],
	]
	for sp in lead_specs:
		bank.append(_make_entry(sp[0], sp[1], "LEAD", sp[2], sp[3]))

	# 4) PAD (18 additional -> 21 total)
	var pad_specs := [
		["aurora_swell", "Aurora Swell", "Lush detuned major-7th pad blooming through cosmic hall", {"waveform": W_SAW, "chord_mode": C_7TH, "filter_cutoff": 0.46, "detune": 0.80, "reverb_preset": R_COS, "reverb_mix": 0.80, "attack": 0.38, "release": 1.05, "accent": Color(0.24, 0.92, 1.0)}],
		["velvet_clouds", "Velvet Clouds", "Warm pillowy triangle triad pad with soft stereo pan", {"waveform": W_TRI, "chord_mode": C_TRI, "filter_cutoff": 0.42, "detune": 0.54, "chorus_mix": 0.68, "reverb_mix": 0.72, "attack": 0.30, "release": 0.92, "accent": Color(0.72, 0.48, 1.0)}],
		["dark_monolith", "Dark Monolith", "Deep ominous low-octave minor pad in dark cavern", {"waveform": W_SAW, "scale_mode": S_MIN, "octave": -1, "chord_mode": C_PWR, "filter_cutoff": 0.28, "filter_res": 0.34, "overdrive": 0.28, "reverb_preset": R_CAV, "reverb_mix": 0.78, "attack": 0.42, "accent": Color(0.86, 0.22, 0.48)}],
		["glass_cathedral", "Glass Cathedral", "Crystalline FM harmonic pad with long shimmering decay", {"waveform": W_FM, "scale_mode": S_MAJ, "octave": 1, "chord_mode": C_TRI, "filter_cutoff": 0.62, "reverb_preset": R_COS, "reverb_mix": 0.86, "attack": 0.26, "release": 1.15, "accent": Color(0.46, 0.96, 1.0)}],
		["sunset_analog", "Sunset Analog", "Classic warm 80s poly-saw pad with slow filter breathing", {"waveform": W_SAW, "scale_mode": S_MAJ, "chord_mode": C_TRI, "filter_cutoff": 0.48, "detune": 0.72, "chorus_mix": 0.74, "lfo1_to_cutoff": 0.32, "attack": 0.22, "accent": Color(1.0, 0.56, 0.24)}],
		["rainy_lofi_pad", "Rainy Lo-Fi Pad", "Dusty vinyl-warmed melancholic minor 7th pad", {"waveform": W_TRI, "scale_mode": S_MIN, "chord_mode": C_7TH, "filter_cutoff": 0.38, "vinyl_enabled": true, "vinyl_warmth": 0.88, "vinyl_crackle": 0.52, "reverb_preset": R_ROOM, "reverb_mix": 0.54, "accent": Color(1.0, 0.66, 0.36)}],
		["cyber_strings", "Cyber Ensemble", "Rich orchestral-style detuned synth strings in hall", {"waveform": W_SAW, "chord_mode": C_TRI, "filter_cutoff": 0.60, "detune": 0.84, "chorus_mix": 0.76, "reverb_preset": R_HALL, "reverb_mix": 0.66, "attack": 0.32, "release": 0.84, "accent": Color(0.32, 0.78, 1.0)}],
		["bandpass_mist", "Bandpass Mist", "Airy resonant bandpass pad floating on ping-pong echoes", {"waveform": W_SAW, "filter_mode": F_BP, "filter_cutoff": 0.52, "filter_res": 0.44, "lfo1_to_cutoff": 0.36, "reverb_preset": R_COS, "reverb_mix": 0.76, "accent": Color(0.24, 1.0, 0.82)}],
		["hollow_square_pad", "Hollow Pulse Pad", "Warm hollow square triad pad with gentle chorus wash", {"waveform": W_SQR, "chord_mode": C_TRI, "filter_cutoff": 0.40, "detune": 0.62, "chorus_mix": 0.70, "reverb_mix": 0.64, "attack": 0.28, "accent": Color(0.58, 0.42, 1.0)}],
		["astral_organ_pad", "Astral Organ Pad", "Sustained shimmering sine-FM cathedral swell", {"waveform": W_FM, "chord_mode": C_7TH, "filter_cutoff": 0.50, "detune": 0.46, "reverb_preset": R_HALL, "reverb_mix": 0.74, "attack": 0.18, "release": 0.90, "accent": Color(0.94, 0.34, 0.92)}],
		["nebula_bloom", "Nebula Bloom", "Slow-evolving cosmic pad with wide stereo LFO pan", {"waveform": W_SAW, "scale_mode": S_PENTA, "chord_mode": C_7TH, "filter_cutoff": 0.44, "lfo2_to_pan": 0.62, "reverb_preset": R_COS, "reverb_mix": 0.84, "attack": 0.46, "release": 1.20, "accent": Color(0.76, 0.28, 1.0)}],
		["ice_horizon", "Ice Horizon", "Highpass shimmering arctic pad with delicate sparkle", {"waveform": W_TRI, "octave": 1, "filter_mode": F_HP, "filter_cutoff": 0.30, "detune": 0.70, "reverb_preset": R_COS, "reverb_mix": 0.82, "attack": 0.28, "accent": Color(0.54, 0.96, 1.0)}],
		["warm_tape_brass", "Warm Tape Pad", "Vintage cassette brassy pad with gentle pitch drift", {"waveform": W_SAW, "filter_cutoff": 0.46, "vinyl_enabled": true, "vinyl_warmth": 0.76, "vinyl_crackle": 0.22, "lfo1_to_pitch": 0.08, "chorus_mix": 0.62, "accent": Color(1.0, 0.62, 0.28)}],
		["midnight_velour", "Midnight Velour", "Silky dark lowpass sine-sub pad for late-night chords", {"waveform": W_SINE, "scale_mode": S_MIN, "chord_mode": C_7TH, "filter_cutoff": 0.44, "sub_level": 0.48, "reverb_preset": R_HALL, "reverb_mix": 0.70, "attack": 0.26, "accent": Color(0.42, 0.36, 1.0)}],
		["phantom_choir_pad", "Phantom Choir", "Haunting formant-like bandpass FM vocal pad", {"waveform": W_FM, "scale_mode": S_MIN, "chord_mode": C_TRI, "filter_mode": F_BP, "filter_cutoff": 0.48, "filter_res": 0.40, "reverb_preset": R_CAV, "reverb_mix": 0.80, "attack": 0.36, "accent": Color(0.96, 0.24, 0.82)}],
		["golden_hour", "Golden Hour Pad", "Uplifting sunlit major pad with warm chorus bloom", {"waveform": W_SAW, "scale_mode": S_MAJ, "chord_mode": C_7TH, "filter_cutoff": 0.58, "detune": 0.64, "chorus_mix": 0.68, "reverb_preset": R_HALL, "reverb_mix": 0.66, "attack": 0.20, "accent": Color(1.0, 0.82, 0.26)}],
		["sub_ocean_pad", "Sub Ocean Swell", "Deep rolling underwater pad with slow filter waves", {"waveform": W_TRI, "octave": -1, "chord_mode": C_PWR, "filter_cutoff": 0.32, "sub_level": 0.64, "lfo1_rate_hz": 0.32, "lfo1_to_cutoff": 0.34, "reverb_preset": R_CAV, "reverb_mix": 0.78, "accent": Color(0.14, 0.72, 1.0)}],
		["bit_dream_pad", "Bit Dream Pad", "Lo-fi bitcrushed retro video-game cloud pad", {"waveform": W_SQR, "chord_mode": C_7TH, "filter_cutoff": 0.48, "bitcrush": 0.22, "chorus_mix": 0.58, "reverb_preset": R_HALL, "reverb_mix": 0.72, "attack": 0.24, "accent": Color(0.36, 1.0, 0.68)}],
	]
	for sp in pad_specs:
		bank.append(_make_entry(sp[0], sp[1], "PAD", sp[2], sp[3]))

	# 5) PLUCK & HARP (20 additional -> 21 total — expressive Laser Harp showcases!)
	var pluck_specs := [
		["celestial_harp", "Celestial Laser Harp", "Luminous concert laser harp with shimmering cosmic tail", {"waveform": W_TRI, "scale_mode": S_PENTA, "filter_cutoff": 0.68, "filter_env": 0.66, "chorus_mix": 0.54, "reverb_preset": R_COS, "reverb_mix": 0.66, "echo_mix": 0.48, "decay": 0.28, "sustain": 0.22, "release": 0.58, "accent": Color(0.14, 1.0, 0.82)}],
		["glass_koto", "Neon Glass Koto", "Crisp Asian-inspired FM plucked string with bright snap", {"waveform": W_FM, "scale_mode": S_PENTA, "filter_cutoff": 0.64, "filter_res": 0.36, "filter_env": 0.78, "decay": 0.18, "sustain": 0.16, "release": 0.36, "echo_mix": 0.42, "accent": Color(0.38, 0.96, 1.0)}],
		["cyber_kalimba", "Cyber Kalimba", "Warm percussive sine-bell thumb piano with stereo echo", {"waveform": W_SINE, "scale_mode": S_MAJ, "octave": 1, "filter_cutoff": 0.72, "filter_env": 0.54, "reverb_preset": R_HALL, "reverb_mix": 0.54, "decay": 0.20, "sustain": 0.14, "release": 0.42, "accent": Color(0.24, 1.0, 0.62)}],
		["velvet_nylon", "Velvet Nylon Harp", "Intimate warm classical harp tone in cozy wood room", {"waveform": W_TRI, "scale_mode": S_MAJ, "filter_cutoff": 0.52, "filter_res": 0.18, "filter_env": 0.48, "reverb_preset": R_ROOM, "reverb_mix": 0.44, "echo_enabled": false, "decay": 0.30, "sustain": 0.24, "release": 0.48, "accent": Color(1.0, 0.74, 0.34)}],
		["trance_pluck", "Euphoric Pluck", "Punchy detuned supersaw pluck with dotted-8th ping-pong", {"waveform": W_SAW, "scale_mode": S_MIN, "filter_cutoff": 0.56, "filter_res": 0.34, "filter_env": 0.80, "detune": 0.76, "chorus_mix": 0.56, "reverb_preset": R_COS, "reverb_mix": 0.56, "decay": 0.15, "sustain": 0.18, "accent": Color(0.22, 0.74, 1.0)}],
		["crystal_marimba", "Crystal Marimba", "Woody resonant FM mallet pluck with sparkling overtones", {"waveform": W_FM, "scale_mode": S_PENTA, "filter_cutoff": 0.62, "filter_res": 0.30, "filter_env": 0.64, "reverb_preset": R_HALL, "reverb_mix": 0.48, "decay": 0.16, "sustain": 0.12, "release": 0.34, "accent": Color(0.42, 1.0, 0.78)}],
		["starlight_harp", "Starlight Harp", "High-octave ethereal harp with cascading cosmic delay", {"waveform": W_SINE, "scale_mode": S_MAJ, "octave": 1, "filter_cutoff": 0.78, "detune": 0.38, "chorus_mix": 0.64, "reverb_preset": R_COS, "reverb_mix": 0.76, "echo_mix": 0.58, "echo_feedback": 0.62, "release": 0.72, "accent": Color(0.68, 0.94, 1.0)}],
		["phrygian_oud", "Phrygian Laser Oud", "Resonant exotic plucked string with warm overdrive body", {"waveform": W_SAW, "scale_mode": S_PHR, "filter_mode": F_BP, "filter_cutoff": 0.58, "filter_res": 0.52, "filter_env": 0.66, "overdrive": 0.32, "decay": 0.22, "sustain": 0.20, "accent": Color(1.0, 0.52, 0.20)}],
		["electric_harpsichord", "Cyber Harpsichord", "Snappy metallic FM-saw pluck with crisp baroque attack", {"waveform": W_FM, "scale_mode": S_MIN, "filter_cutoff": 0.74, "filter_res": 0.38, "filter_env": 0.70, "detune": 0.44, "decay": 0.24, "sustain": 0.22, "release": 0.26, "accent": Color(0.96, 0.36, 0.86)}],
		["lofi_music_box", "Lo-Fi Music Box", "Nostalgic delicate high chime pluck with warm vinyl dust", {"waveform": W_SINE, "scale_mode": S_MAJ, "octave": 1, "filter_cutoff": 0.66, "vinyl_enabled": true, "vinyl_warmth": 0.72, "vinyl_crackle": 0.38, "reverb_preset": R_ROOM, "reverb_mix": 0.52, "decay": 0.28, "sustain": 0.14, "release": 0.54, "accent": Color(1.0, 0.80, 0.42)}],
		["acid_pluck", "Acid Laser Pluck", "Squelchy high-resonance square pluck with snappy bite", {"waveform": W_SQR, "scale_mode": S_PHR, "filter_cutoff": 0.44, "filter_res": 0.74, "filter_env": 0.86, "overdrive": 0.48, "decay": 0.14, "sustain": 0.16, "accent": Color(0.56, 1.0, 0.20)}],
		["aqua_droplet", "Aqua Droplet", "Liquid resonant sine-filter blip with cavernous echo", {"waveform": W_SINE, "scale_mode": S_PENTA, "filter_cutoff": 0.54, "filter_res": 0.70, "filter_env": 0.76, "reverb_preset": R_CAV, "reverb_mix": 0.68, "echo_mix": 0.56, "decay": 0.12, "sustain": 0.10, "accent": Color(0.12, 0.90, 1.0)}],
		["neon_banjo", "Neon Electro Pluck", "Bright twangy square-saw pluck with punchy mid snap", {"waveform": W_SQR, "scale_mode": S_PENTA, "filter_cutoff": 0.64, "filter_res": 0.42, "filter_env": 0.74, "overdrive": 0.28, "decay": 0.15, "sustain": 0.16, "accent": Color(1.0, 0.64, 0.16)}],
		["aurora_bell_harp", "Aurora Bell Harp", "Hybrid laser harp and crystal bell with wide chorus", {"waveform": W_FM, "scale_mode": S_MAJ, "octave": 1, "filter_cutoff": 0.72, "detune": 0.42, "chorus_mix": 0.62, "reverb_preset": R_COS, "reverb_mix": 0.72, "decay": 0.34, "sustain": 0.20, "release": 0.68, "accent": Color(0.32, 1.0, 0.94)}],
		["bass_harp_pizz", "Deep Pizzicato", "Low-octave plucked bass string with warm room body", {"waveform": W_TRI, "scale_mode": S_MIN, "octave": -1, "filter_cutoff": 0.44, "filter_env": 0.62, "sub_level": 0.52, "reverb_preset": R_ROOM, "reverb_mix": 0.32, "decay": 0.22, "sustain": 0.16, "accent": Color(0.74, 0.38, 1.0)}],
		["quantum_harp", "Quantum Harp", "Shimmering stereo-panned harp with subtle LFO sparkle", {"waveform": W_TRI, "scale_mode": S_PENTA, "filter_cutoff": 0.66, "filter_env": 0.68, "lfo2_enabled": true, "lfo2_to_pan": 0.48, "reverb_preset": R_COS, "reverb_mix": 0.64, "echo_mix": 0.52, "release": 0.60, "accent": Color(0.18, 0.98, 0.76)}],
		["arcade_pluck", "Pixel Harp 16-Bit", "Crisp retro bitcrushed chiptune harp for fast strums", {"waveform": W_SQR, "scale_mode": S_MAJ, "octave": 1, "filter_cutoff": 0.76, "bitcrush": 0.24, "echo_mix": 0.38, "decay": 0.14, "sustain": 0.14, "accent": Color(0.42, 1.0, 0.34)}],
		["emerald_zither", "Emerald Zither", "Bright metallic resonant string with long shimmering tail", {"waveform": W_SAW, "scale_mode": S_PENTA, "filter_cutoff": 0.68, "filter_res": 0.44, "filter_env": 0.66, "detune": 0.52, "chorus_mix": 0.52, "reverb_preset": R_HALL, "reverb_mix": 0.62, "decay": 0.26, "release": 0.54, "accent": Color(0.12, 1.0, 0.58)}],
		["lunar_glock", "Lunar Glockenspiel", "Pure high-register crystalline chime with cosmic tail", {"waveform": W_FM, "scale_mode": S_MAJ, "octave": 2, "filter_cutoff": 0.84, "reverb_preset": R_COS, "reverb_mix": 0.74, "decay": 0.24, "sustain": 0.12, "release": 0.64, "accent": Color(0.76, 0.88, 1.0)}],
		["velvet_celtic_harp", "Celtic Neon Harp", "Warm lush major-scale harp tuned for sweeping glissandos", {"waveform": W_TRI, "scale_mode": S_MAJ, "filter_cutoff": 0.60, "filter_env": 0.56, "chorus_mix": 0.58, "reverb_preset": R_HALL, "reverb_mix": 0.64, "echo_mix": 0.40, "decay": 0.32, "sustain": 0.24, "release": 0.62, "accent": Color(0.22, 0.96, 0.72)}],
	]
	for sp in pluck_specs:
		bank.append(_make_entry(sp[0], sp[1], "PLUCK & HARP", sp[2], sp[3]))

	# 6) KEYS & CHORD (17 additional -> 20 total)
	var keys_specs := [
		["neon_rhodes", "Neon Electric Piano", "Warm glassy tine electric piano with stereo tremolo", {"waveform": W_SINE, "chord_mode": C_7TH, "filter_cutoff": 0.64, "filter_env": 0.46, "chorus_mix": 0.58, "lfo2_to_pan": 0.44, "decay": 0.40, "sustain": 0.48, "release": 0.46, "accent": Color(1.0, 0.78, 0.28)}],
		["fm_dx_tines", "FM Crystal Tines", "Classic 80s FM bell-tine electric keys with lush chorus", {"waveform": W_FM, "chord_mode": C_7TH, "filter_cutoff": 0.66, "filter_env": 0.52, "detune": 0.34, "chorus_mix": 0.68, "reverb_preset": R_HALL, "reverb_mix": 0.56, "decay": 0.42, "sustain": 0.42, "accent": Color(0.34, 0.92, 1.0)}],
		["house_piano_stab", "House Chord Stab", "Punchy rave minor triad stab with crisp filter snap", {"waveform": W_SAW, "scale_mode": S_MIN, "chord_mode": C_TRI, "filter_cutoff": 0.54, "filter_res": 0.38, "filter_env": 0.74, "overdrive": 0.32, "decay": 0.16, "sustain": 0.26, "release": 0.22, "accent": Color(1.0, 0.36, 0.68)}],
		["juno_poly_keys", "Retro Poly Keys", "Warm chorus-drenched analog polysynth keys", {"waveform": W_SAW, "chord_mode": C_TRI, "filter_cutoff": 0.58, "detune": 0.56, "chorus_mix": 0.74, "reverb_preset": R_HALL, "reverb_mix": 0.46, "decay": 0.34, "sustain": 0.58, "accent": Color(0.28, 0.84, 1.0)}],
		["gospel_organ", "Cyber B3 Organ", "Full harmonic rotary-chorus synth organ for rich chords", {"waveform": W_SQR, "chord_mode": C_7TH, "filter_cutoff": 0.66, "detune": 0.44, "overdrive": 0.26, "chorus_mix": 0.64, "attack": 0.008, "sustain": 0.92, "release": 0.18, "accent": Color(1.0, 0.62, 0.18)}],
		["synthwave_brass", "Synthwave Poly Brass", "Punchy retro brass chord stabs with filter swell", {"waveform": W_SAW, "chord_mode": C_TRI, "filter_cutoff": 0.56, "filter_res": 0.30, "filter_env": 0.62, "detune": 0.66, "attack": 0.035, "decay": 0.30, "sustain": 0.68, "accent": Color(1.0, 0.46, 0.22)}],
		["wurlitzer_warm", "Warm Reed Keys", "Gritty vintage reed electric piano with room ambience", {"waveform": W_TRI, "chord_mode": C_7TH, "filter_cutoff": 0.54, "overdrive": 0.34, "vinyl_enabled": true, "vinyl_warmth": 0.62, "vinyl_crackle": 0.16, "reverb_preset": R_ROOM, "reverb_mix": 0.36, "accent": Color(1.0, 0.70, 0.24)}],
		["chillhop_chords", "Chillhop Dusty Keys", "Mellow tape-saturated 7th chords with cozy vinyl crackle", {"waveform": W_TRI, "scale_mode": S_MIN, "chord_mode": C_7TH, "filter_cutoff": 0.44, "vinyl_enabled": true, "vinyl_warmth": 0.84, "vinyl_crackle": 0.44, "chorus_mix": 0.52, "reverb_preset": R_ROOM, "reverb_mix": 0.48, "accent": Color(1.0, 0.58, 0.34)}],
		["future_bass_stack", "Future Bass Supersaw", "Huge detuned 7th chord stack with bright filter envelope", {"waveform": W_SAW, "scale_mode": S_MAJ, "chord_mode": C_7TH, "filter_cutoff": 0.68, "filter_env": 0.72, "detune": 0.90, "chorus_mix": 0.64, "reverb_preset": R_COS, "reverb_mix": 0.54, "accent": Color(0.96, 0.28, 0.88)}],
		["dub_techno_chord", "Dub Techno Chord", "Deep dark minor chord stab drenched in ping-pong delay", {"waveform": W_SAW, "scale_mode": S_MIN, "chord_mode": C_TRI, "filter_cutoff": 0.36, "filter_res": 0.50, "filter_env": 0.66, "echo_mix": 0.66, "echo_feedback": 0.72, "reverb_preset": R_CAV, "reverb_mix": 0.64, "decay": 0.14, "sustain": 0.16, "accent": Color(0.24, 0.76, 0.96)}],
		["celesta_keys", "Starlight Celesta", "Delicate high-register crystalline bell keys", {"waveform": W_FM, "scale_mode": S_MAJ, "octave": 1, "chord_mode": C_TRI, "filter_cutoff": 0.78, "reverb_preset": R_COS, "reverb_mix": 0.66, "decay": 0.32, "sustain": 0.26, "release": 0.56, "accent": Color(0.62, 0.94, 1.0)}],
		["clavinet_funk", "Cyber Clavinet", "Snappy resonant funk keyboard with bright harmonic edge", {"waveform": W_SQR, "chord_mode": C_OFF, "filter_mode": F_BP, "filter_cutoff": 0.62, "filter_res": 0.48, "filter_env": 0.72, "overdrive": 0.38, "decay": 0.16, "sustain": 0.24, "accent": Color(1.0, 0.82, 0.18)}],
		["neon_piano", "Neon Grand Keys", "Crisp bright hybrid synth piano with balanced hall decay", {"waveform": W_TRI, "scale_mode": S_MAJ, "chord_mode": C_TRI, "filter_cutoff": 0.72, "filter_env": 0.56, "sub_level": 0.22, "reverb_preset": R_HALL, "reverb_mix": 0.50, "decay": 0.44, "sustain": 0.40, "release": 0.48, "accent": Color(0.32, 0.90, 1.0)}],
		["power_synth_stab", "Power Fifth Stab", "Aggressive stadium fifth-chord synth stab", {"waveform": W_SAW, "chord_mode": C_PWR, "filter_cutoff": 0.64, "filter_env": 0.68, "overdrive": 0.56, "detune": 0.70, "decay": 0.18, "sustain": 0.36, "accent": Color(1.0, 0.26, 0.42)}],
		["pastel_waltz_keys", "Pastel Synth Keys", "Dreamy pastel triangle-bell chords with soft echo", {"waveform": W_TRI, "scale_mode": S_MAJ, "chord_mode": C_7TH, "filter_cutoff": 0.60, "chorus_mix": 0.62, "echo_mix": 0.44, "reverb_preset": R_HALL, "reverb_mix": 0.58, "accent": Color(0.98, 0.52, 0.88)}],
		["dark_cathedral_organ", "Gothic Synth Organ", "Massive dark minor organ with cavernous hall resonance", {"waveform": W_SAW, "scale_mode": S_MIN, "octave": -1, "chord_mode": C_TRI, "filter_cutoff": 0.46, "sub_level": 0.56, "reverb_preset": R_CAV, "reverb_mix": 0.76, "sustain": 0.90, "release": 0.66, "accent": Color(0.72, 0.28, 1.0)}],
		["chime_chords", "Chime Chord Matrix", "Sparkling FM bell chords with shimmering stereo spread", {"waveform": W_FM, "scale_mode": S_PENTA, "chord_mode": C_7TH, "filter_cutoff": 0.70, "detune": 0.48, "reverb_preset": R_COS, "reverb_mix": 0.70, "decay": 0.38, "sustain": 0.32, "release": 0.64, "accent": Color(0.24, 1.0, 0.86)}],
	]
	for sp in keys_specs:
		bank.append(_make_entry(sp[0], sp[1], "KEYS & CHORD", sp[2], sp[3]))

	# 7) ARP & SEQ (18 additional -> 20 total)
	var arp_specs := [
		["cyber_runner", "Cyber Runner 1/16", "Driving minor 1/16th synthwave bass-arp sequence", {"waveform": W_SAW, "octave": -1, "arp_mode": A_UP, "arp_rate": AR_16, "arp_octaves": 2, "arp_rhythm_preset": 0, "filter_cutoff": 0.52, "filter_env": 0.70, "accent": Color(0.20, 0.84, 1.0)}],
		["euclid_pulse", "Euclidean Pulse", "Hypnotic Euclidean rhythmic square arp with ping-pong", {"waveform": W_SQR, "arp_mode": A_CNV, "arp_rate": AR_16, "arp_octaves": 2, "arp_rhythm_preset": 4, "filter_cutoff": 0.58, "filter_res": 0.48, "accent": Color(0.18, 1.0, 0.72)}],
		["trance_gate_arp", "Trance Gate 16", "Euphoric gated supersaw chord-arp with stadium wash", {"waveform": W_SAW, "chord_mode": C_TRI, "arp_mode": A_STB, "arp_rate": AR_16, "arp_octaves": 1, "arp_rhythm_preset": 2, "detune": 0.88, "reverb_preset": R_COS, "reverb_mix": 0.62, "accent": Color(0.32, 0.66, 1.0)}],
		["acid_seq_303", "Acid 303 Sequence", "Squelchy Phrygian 1/16th acid sequence with drive", {"waveform": W_SAW, "scale_mode": S_PHR, "octave": -1, "arp_mode": A_UP, "arp_rate": AR_16, "arp_octaves": 2, "arp_rhythm_preset": 1, "filter_cutoff": 0.38, "filter_res": 0.80, "overdrive": 0.62, "accent": Color(0.56, 1.0, 0.18)}],
		["crystal_cascade", "Crystal Cascade", "Sparkling high-octave FM falling arpeggio in cosmic space", {"waveform": W_FM, "scale_mode": S_MAJ, "octave": 1, "arp_mode": A_DN, "arp_rate": AR_16, "arp_octaves": 2, "filter_cutoff": 0.74, "reverb_preset": R_COS, "reverb_mix": 0.70, "accent": Color(0.46, 0.96, 1.0)}],
		["gallop_bass_arp", "Gallop Synthwave", "Classic rolling gallop rhythm octave bass arpeggiator", {"waveform": W_SAW, "octave": -1, "arp_mode": A_UP, "arp_rate": AR_16, "arp_octaves": 2, "arp_rhythm_preset": 3, "sub_level": 0.58, "filter_cutoff": 0.46, "accent": Color(1.0, 0.24, 0.62)}],
		["generative_spark", "Generative Spark", "Self-evolving generative melody arp with pentatonic chimes", {"waveform": W_TRI, "scale_mode": S_PENTA, "arp_mode": A_GEN, "arp_rate": AR_8, "arp_octaves": 2, "filter_cutoff": 0.68, "reverb_preset": R_COS, "reverb_mix": 0.66, "accent": Color(0.24, 1.0, 0.86)}],
		["chiptune_arp", "Arcade 1/32 Arp", "Lightning-fast 1/32nd retro video-game chord arpeggio", {"waveform": W_SQR, "scale_mode": S_MAJ, "octave": 1, "arp_mode": A_UP, "arp_rate": AR_32, "arp_octaves": 2, "bitcrush": 0.22, "reverb_preset": R_ROOM, "reverb_mix": 0.20, "accent": Color(0.48, 1.0, 0.28)}],
		["broken_beat_seq", "Broken Beat Seq", "Syncopated broken-rhythm FM pluck sequence", {"waveform": W_FM, "arp_mode": A_UD, "arp_rate": AR_16, "arp_octaves": 2, "arp_rhythm_preset": 6, "filter_cutoff": 0.62, "filter_res": 0.44, "accent": Color(1.0, 0.62, 0.16)}],
		["berlin_school", "Berlin School 8th", "Hypnotic 70s analog 1/8th sequence with warm delay", {"waveform": W_SAW, "scale_mode": S_MIN, "arp_mode": A_UD, "arp_rate": AR_8, "arp_octaves": 3, "arp_rhythm_preset": 0, "filter_cutoff": 0.48, "echo_mix": 0.56, "echo_feedback": 0.60, "accent": Color(1.0, 0.54, 0.22)}],
		["random_orbit", "Random Orbit Seq", "Playful randomized pentatonic synth bleeps in stereo", {"waveform": W_SINE, "scale_mode": S_PENTA, "octave": 1, "arp_mode": A_RND, "arp_rate": AR_16, "arp_octaves": 2, "lfo2_to_pan": 0.58, "reverb_preset": R_HALL, "reverb_mix": 0.56, "accent": Color(0.32, 0.94, 1.0)}],
		["glide_tie_seq", "Glide Tie Seq", "Legato tied portamento sequence with smooth filter sweep", {"waveform": W_SAW, "arp_mode": A_UP, "arp_rate": AR_16, "arp_octaves": 2, "arp_rhythm_preset": 5, "glide": 0.44, "filter_cutoff": 0.54, "lfo1_to_cutoff": 0.36, "accent": Color(0.76, 0.38, 1.0)}],
		["dark_ebm_seq", "Dark EBM Pulse", "Gritty industrial low-octave square sequence", {"waveform": W_SQR, "scale_mode": S_PHR, "octave": -1, "arp_mode": A_UP, "arp_rate": AR_16, "arp_octaves": 1, "overdrive": 0.66, "filter_cutoff": 0.42, "filter_res": 0.54, "accent": Color(1.0, 0.22, 0.34)}],
		["lofi_arp_keys", "Lo-Fi Arp Keys", "Dusty tape-warmed 1/8th chill arpeggio with cozy room", {"waveform": W_TRI, "scale_mode": S_MAJ, "arp_mode": A_UD, "arp_rate": AR_8, "arp_octaves": 2, "vinyl_enabled": true, "vinyl_warmth": 0.78, "vinyl_crackle": 0.36, "reverb_preset": R_ROOM, "reverb_mix": 0.46, "accent": Color(1.0, 0.72, 0.36)}],
		["converge_matrix", "Converge Matrix", "Converging octave FM arpeggio with metallic resonance", {"waveform": W_FM, "arp_mode": A_CNV, "arp_rate": AR_16, "arp_octaves": 3, "filter_cutoff": 0.66, "filter_res": 0.46, "echo_mix": 0.52, "accent": Color(0.18, 0.96, 0.92)}],
		["quarter_chord_pulse", "Quarter Chord Pulse", "Anthemic 1/4-note pumping chord pulse with wide chorus", {"waveform": W_SAW, "chord_mode": C_7TH, "arp_mode": A_STB, "arp_rate": AR_4, "arp_octaves": 1, "detune": 0.76, "chorus_mix": 0.66, "reverb_preset": R_HALL, "reverb_mix": 0.56, "accent": Color(0.92, 0.30, 0.90)}],
		["hyper_harp_arp", "Laser Harp Cascade", "Shimmering 3-octave harp cascade tuned for strumming", {"waveform": W_TRI, "scale_mode": S_PENTA, "arp_mode": A_UP, "arp_rate": AR_16, "arp_octaves": 3, "filter_cutoff": 0.72, "reverb_preset": R_COS, "reverb_mix": 0.72, "echo_mix": 0.54, "accent": Color(0.16, 1.0, 0.78)}],
		["syncop_fm_seq", "Syncopated FM Seq", "Groovy syncopated FM bass-lead hybrid arpeggio", {"waveform": W_FM, "octave": -1, "arp_mode": A_UP, "arp_rate": AR_16, "arp_octaves": 2, "arp_rhythm_preset": 1, "filter_cutoff": 0.50, "overdrive": 0.42, "accent": Color(0.36, 0.78, 1.0)}],
	]
	for sp in arp_specs:
		bank.append(_make_entry(sp[0], sp[1], "ARP & SEQ", sp[2], sp[3]))

	# 8) AMBIENT & SPACE (18 additional -> 20 total)
	var amb_specs := [
		["deep_void_drone", "Deep Void Drone", "Infinite sub-harmonic cosmic drone with cavern resonance", {"waveform": W_SINE, "octave": -1, "chord_mode": C_PWR, "sub_level": 0.76, "reverb_preset": R_CAV, "reverb_mix": 0.90, "filter_cutoff": 0.30, "attack": 0.48, "release": 1.30, "accent": Color(0.56, 0.28, 1.0)}],
		["solar_wind", "Solar Wind Wash", "Airy bandpass shimmer drifting across wide stereo space", {"waveform": W_SAW, "filter_mode": F_BP, "filter_cutoff": 0.56, "filter_res": 0.44, "lfo1_rate_hz": 0.24, "lfo1_to_cutoff": 0.42, "lfo2_to_pan": 0.68, "reverb_preset": R_COS, "reverb_mix": 0.90, "accent": Color(1.0, 0.56, 0.24)}],
		["celestial_choir", "Celestial Choir", "Angelic high-register FM vocal swell in endless hall", {"waveform": W_FM, "scale_mode": S_MAJ, "octave": 1, "chord_mode": C_TRI, "filter_mode": F_BP, "filter_cutoff": 0.58, "reverb_preset": R_COS, "reverb_mix": 0.88, "attack": 0.42, "accent": Color(0.96, 0.42, 0.94)}],
		["pulsar_orbit", "Pulsar Orbit", "Slow rhythmic pulsing space pad with hypnotic stereo pan", {"waveform": W_TRI, "chord_mode": C_7TH, "filter_cutoff": 0.48, "lfo1_sync": true, "lfo1_sync_div": 1, "lfo1_to_cutoff": 0.44, "lfo2_to_pan": 0.64, "reverb_preset": R_COS, "reverb_mix": 0.84, "accent": Color(0.20, 0.88, 1.0)}],
		["whale_song_fm", "Abyssal Whale Song", "Deep gliding underwater FM calls with cavernous echo", {"waveform": W_FM, "scale_mode": S_FREE, "octave": -1, "chord_mode": C_OFF, "filter_cutoff": 0.36, "glide": 0.88, "reverb_preset": R_CAV, "reverb_mix": 0.88, "echo_mix": 0.66, "drone": false, "accent": Color(0.12, 0.68, 1.0)}],
		["stardust_drift", "Stardust Drift", "Gentle generative ambient sparkles over warm cosmic tail", {"waveform": W_SINE, "scale_mode": S_PENTA, "octave": 1, "arp_enabled": true, "arp_mode": A_GEN, "arp_rate": AR_4, "arp_octaves": 2, "reverb_preset": R_COS, "reverb_mix": 0.90, "echo_mix": 0.68, "accent": Color(0.64, 0.92, 1.0)}],
		["monastery_hum", "Tibetan Bowl Drone", "Pure beating harmonic sine-FM meditation drone", {"waveform": W_FM, "scale_mode": S_PENTA, "chord_mode": C_PWR, "filter_cutoff": 0.38, "detune": 0.36, "reverb_preset": R_HALL, "reverb_mix": 0.86, "attack": 0.44, "accent": Color(1.0, 0.78, 0.28)}],
		["event_horizon", "Event Horizon", "Massive dark detuned saw-sub gravitational swell", {"waveform": W_SAW, "octave": -1, "chord_mode": C_PWR, "filter_cutoff": 0.26, "sub_level": 0.80, "detune": 0.86, "overdrive": 0.36, "reverb_preset": R_CAV, "reverb_mix": 0.92, "accent": Color(0.88, 0.20, 0.52)}],
		["lunar_mist", "Lunar Mist", "Soft highpass translucent cloud with delicate vibrato", {"waveform": W_TRI, "octave": 1, "filter_mode": F_HP, "filter_cutoff": 0.28, "lfo1_to_pitch": 0.08, "reverb_preset": R_COS, "reverb_mix": 0.88, "accent": Color(0.72, 0.84, 1.0)}],
		["tape_memory", "Tape Memory Loop", "Worn nostalgic cassette ambient drone with vinyl crackle", {"waveform": W_TRI, "chord_mode": C_7TH, "filter_cutoff": 0.40, "vinyl_enabled": true, "vinyl_warmth": 0.92, "vinyl_crackle": 0.56, "reverb_preset": R_HALL, "reverb_mix": 0.78, "accent": Color(1.0, 0.62, 0.38)}],
		["aurora_borealis", "Aurora Borealis", "Sweeping luminous stereo harmonic curtains", {"waveform": W_SAW, "scale_mode": S_MAJ, "chord_mode": C_7TH, "filter_cutoff": 0.52, "detune": 0.76, "chorus_mix": 0.78, "lfo2_to_pan": 0.72, "reverb_preset": R_COS, "reverb_mix": 0.88, "accent": Color(0.18, 1.0, 0.78)}],
		["zero_gravity", "Zero Gravity", "Weightless floating sine triads with infinite stadium echo", {"waveform": W_SINE, "scale_mode": S_MAJ, "chord_mode": C_TRI, "filter_cutoff": 0.60, "echo_mix": 0.72, "echo_feedback": 0.76, "reverb_preset": R_COS, "reverb_mix": 0.88, "accent": Color(0.36, 0.82, 1.0)}],
		["cavern_whisper", "Cavern Whisper", "Dark resonant bandpass echoes in subterranean space", {"waveform": W_FM, "filter_mode": F_BP, "filter_cutoff": 0.36, "filter_res": 0.56, "reverb_preset": R_CAV, "reverb_mix": 0.90, "echo_mix": 0.64, "accent": Color(0.46, 0.42, 1.0)}],
		["neon_rainscape", "Neon Rainscape", "Melancholic cyberpunk rainy night chord wash", {"waveform": W_SAW, "scale_mode": S_MIN, "chord_mode": C_7TH, "filter_cutoff": 0.42, "vinyl_enabled": true, "vinyl_warmth": 0.54, "vinyl_crackle": 0.48, "reverb_preset": R_HALL, "reverb_mix": 0.82, "accent": Color(0.18, 0.78, 1.0)}],
		["zen_garden", "Zen Garden", "Peaceful pentatonic triangle wash with soft room bloom", {"waveform": W_TRI, "scale_mode": S_PENTA, "chord_mode": C_TRI, "filter_cutoff": 0.50, "reverb_preset": R_HALL, "reverb_mix": 0.76, "attack": 0.36, "release": 1.10, "accent": Color(0.34, 1.0, 0.64)}],
		["cosmic_organ_drone", "Cosmic Organ", "Expansive swirling space-organ drone with stereo chorus", {"waveform": W_SQR, "chord_mode": C_7TH, "filter_cutoff": 0.44, "chorus_mix": 0.76, "reverb_preset": R_COS, "reverb_mix": 0.86, "accent": Color(0.92, 0.28, 0.86)}],
		["ice_cavern_glass", "Ice Cavern Glass", "Shimmering frozen high-register FM drone", {"waveform": W_FM, "octave": 1, "chord_mode": C_PWR, "filter_cutoff": 0.66, "reverb_preset": R_CAV, "reverb_mix": 0.88, "echo_mix": 0.62, "accent": Color(0.52, 0.96, 1.0)}],
		["horizon_dawn", "Horizon Dawn", "Warm uplifting sunrise ambient pad with gentle filter lift", {"waveform": W_SAW, "scale_mode": S_MAJ, "chord_mode": C_7TH, "filter_cutoff": 0.54, "lfo1_rate_hz": 0.18, "lfo1_to_cutoff": 0.30, "reverb_preset": R_COS, "reverb_mix": 0.84, "accent": Color(1.0, 0.74, 0.26)}],
	]
	for sp in amb_specs:
		bank.append(_make_entry(sp[0], sp[1], "AMBIENT & SPACE", sp[2], sp[3]))

	# 9) GLITCH & FX (20 entries -> 20 total)
	var glitch_specs := [
		["bit_shredder", "Bit Shredder", "Extreme lo-fi bitcrushed square-FM digital mayhem", {"waveform": W_SQR, "bitcrush": 0.74, "overdrive": 0.72, "filter_mode": F_LP, "filter_cutoff": 0.62, "lfo1_to_cutoff": 0.64, "accent": Color(1.0, 0.42, 0.14)}],
		["cyber_modem", "Cyber Modem Data", "Stepped S&H pitch-blasted FM sci-fi telemetry bursts", {"waveform": W_FM, "octave": 1, "lfo1_waveform": 3, "lfo1_rate_hz": 13.5, "lfo1_to_pitch": 0.68, "lfo1_to_cutoff": 0.52, "bitcrush": 0.34, "accent": Color(0.24, 1.0, 0.54)}],
		["laser_zap_fx", "Laser Blaster Zap", "Fast pitch-dive sci-fi laser zap with ping-pong bounce", {"waveform": W_SAW, "octave": 1, "filter_mode": F_LP, "filter_cutoff": 0.72, "filter_res": 0.78, "filter_env": 0.90, "lfo1_waveform": 2, "lfo1_rate_hz": 8.0, "lfo1_to_pitch": 0.58, "decay": 0.10, "sustain": 0.14, "accent": Color(0.14, 0.96, 1.0)}],
		["alien_transmission", "Alien Transmission", "Warped resonant bandpass FM warbles from deep space", {"waveform": W_FM, "scale_mode": S_FREE, "filter_mode": F_BP, "filter_cutoff": 0.54, "filter_res": 0.82, "lfo1_waveform": 0, "lfo1_rate_hz": 7.6, "lfo1_to_pitch": 0.44, "reverb_preset": R_COS, "reverb_mix": 0.66, "accent": Color(0.62, 1.0, 0.20)}],
		["broken_arcade", "Broken Arcade Chip", "Glitchy 1/32nd random chiptune circuit-bent madness", {"waveform": W_SQR, "octave": 1, "arp_enabled": true, "arp_mode": A_RND, "arp_rate": AR_32, "arp_octaves": 3, "bitcrush": 0.56, "echo_mix": 0.48, "accent": Color(1.0, 0.82, 0.18)}],
		["plasma_riser", "Plasma Riser FX", "Sweeping high-resonance highpass tension builder", {"waveform": W_SAW, "filter_mode": F_HP, "filter_cutoff": 0.42, "filter_res": 0.76, "lfo1_waveform": 2, "lfo1_rate_hz": 1.6, "lfo1_to_cutoff": 0.68, "reverb_preset": R_COS, "reverb_mix": 0.72, "accent": Color(1.0, 0.24, 0.72)}],
		["robot_talkbox", "Robot Talkbox", "Formant-like bandpass resonant FM vocal modulator", {"waveform": W_FM, "filter_mode": F_BP, "filter_cutoff": 0.50, "filter_res": 0.78, "overdrive": 0.58, "lfo1_rate_hz": 4.8, "lfo1_to_cutoff": 0.46, "accent": Color(0.28, 0.86, 1.0)}],
		["vinyl_ghost_fx", "Haunted Vinyl Static", "Cracked dusty tape artifact with eerie pitch wobble", {"waveform": W_TRI, "filter_mode": F_BP, "filter_cutoff": 0.44, "vinyl_enabled": true, "vinyl_warmth": 0.94, "vinyl_crackle": 0.88, "lfo1_rate_hz": 1.8, "lfo1_to_pitch": 0.34, "reverb_preset": R_CAV, "reverb_mix": 0.74, "accent": Color(1.0, 0.60, 0.34)}],
		["stutter_matrix", "Stutter Matrix", "Hard-gated square LFO chop FX synced to tempo", {"waveform": W_SAW, "chord_mode": C_PWR, "filter_mode": F_LP, "filter_cutoff": 0.64, "lfo1_waveform": 1, "lfo1_sync": true, "lfo1_sync_div": 4, "lfo1_to_cutoff": 0.82, "lfo2_to_pan": 0.66, "accent": Color(0.86, 0.28, 1.0)}],
		["quantum_ping", "Quantum Ping-Pong", "Metallic FM pings ricocheting across stereo delay", {"waveform": W_FM, "octave": 1, "filter_mode": F_BP, "filter_cutoff": 0.70, "filter_res": 0.66, "echo_mix": 0.74, "echo_feedback": 0.78, "echo_time": 0.14, "decay": 0.08, "sustain": 0.12, "accent": Color(0.16, 1.0, 0.82)}],
		["sub_drop_impact", "Sub Drop Impact", "Cinematic booming sub impact with distorted cavern tail", {"waveform": W_SINE, "octave": -2, "filter_mode": F_LP, "filter_cutoff": 0.34, "sub_level": 0.95, "overdrive": 0.72, "lfo1_waveform": 2, "lfo1_rate_hz": 0.8, "lfo1_to_pitch": 0.48, "reverb_preset": R_CAV, "reverb_mix": 0.78, "release": 0.90, "accent": Color(1.0, 0.22, 0.34)}],
		["cyber_siren", "Cyberpunk Siren", "Wailing high-energy pitch-swept FM alarm lead", {"waveform": W_FM, "scale_mode": S_FREE, "filter_mode": F_BP, "filter_cutoff": 0.66, "lfo1_waveform": 0, "lfo1_rate_hz": 2.4, "lfo1_to_pitch": 0.74, "overdrive": 0.60, "echo_mix": 0.56, "accent": Color(1.0, 0.20, 0.48)}],
		["static_pulse", "Electro Static Pulse", "Crushed highpass crackle-synth with rapid S&H pan", {"waveform": W_SQR, "filter_mode": F_HP, "filter_cutoff": 0.48, "bitcrush": 0.68, "lfo1_waveform": 3, "lfo1_rate_hz": 12.0, "lfo1_to_cutoff": 0.60, "lfo2_to_pan": 0.76, "accent": Color(0.32, 0.96, 1.0)}],
		["ring_mod_bell", "Ring-Mod Chaos", "Inharmonic metallic FM clang with cavernous decay", {"waveform": W_FM, "filter_mode": F_HP, "filter_cutoff": 0.36, "filter_res": 0.68, "detune": 0.88, "overdrive": 0.56, "reverb_preset": R_CAV, "reverb_mix": 0.68, "decay": 0.32, "sustain": 0.22, "accent": Color(0.96, 0.38, 0.84)}],
		["warp_drive", "Hyper Warp Drive", "Accelerating detuned saw-FM engine hum with stereo sweep", {"waveform": W_SAW, "octave": -1, "detune": 0.94, "filter_mode": F_BP, "filter_cutoff": 0.44, "filter_res": 0.72, "lfo1_rate_hz": 6.4, "lfo1_to_cutoff": 0.62, "lfo2_to_pan": 0.58, "accent": Color(0.46, 0.42, 1.0)}],
		["glitch_harp_fx", "Glitch Circuit Harp", "Crushed random-stepping laser harp FX for wild strums", {"waveform": W_FM, "scale_mode": S_PHR, "bitcrush": 0.46, "lfo1_waveform": 3, "lfo1_rate_hz": 11.0, "lfo1_to_cutoff": 0.58, "echo_mix": 0.62, "echo_time": 0.12, "decay": 0.14, "sustain": 0.14, "accent": Color(0.58, 1.0, 0.22)}],
		["sonar_beacon", "Deep Sonar Beacon", "Resonant underwater radar ping with dark cavern echo", {"waveform": W_SINE, "octave": 1, "filter_mode": F_BP, "filter_cutoff": 0.62, "filter_res": 0.86, "reverb_preset": R_CAV, "reverb_mix": 0.84, "echo_mix": 0.68, "echo_feedback": 0.76, "decay": 0.16, "sustain": 0.10, "accent": Color(0.14, 0.88, 1.0)}],
		["telemetry_arp", "Telemetry Burst", "Rapid randomized 1/32nd sci-fi computer bleeps", {"waveform": W_SINE, "octave": 1, "arp_enabled": true, "arp_mode": A_RND, "arp_rate": AR_32, "arp_octaves": 2, "filter_mode": F_BP, "filter_cutoff": 0.74, "bitcrush": 0.28, "echo_mix": 0.50, "accent": Color(0.20, 1.0, 0.66)}],
		["distorted_broadcast", "Distorted Broadcast", "Overdriven radio-bandpass lo-fi noise synth", {"waveform": W_SAW, "filter_mode": F_BP, "filter_cutoff": 0.52, "filter_res": 0.62, "overdrive": 0.88, "bitcrush": 0.42, "vinyl_enabled": true, "vinyl_warmth": 0.70, "vinyl_crackle": 0.66, "accent": Color(1.0, 0.50, 0.16)}],
		["time_warp_delay", "Time Warp Echoes", "High-feedback self-oscillating stereo delay playground", {"waveform": W_TRI, "filter_mode": F_LP, "filter_cutoff": 0.60, "echo_enabled": true, "echo_mix": 0.84, "echo_feedback": 0.84, "echo_time": 0.22, "delay_damping": 0.22, "reverb_preset": R_COS, "reverb_mix": 0.76, "accent": Color(0.92, 0.26, 0.96)}],
	]
	for sp in glitch_specs:
		bank.append(_make_entry(sp[0], sp[1], "GLITCH & FX", sp[2], sp[3]))

	# 10) STUDIO MASTER SIGNATURE COLLECTION (balanced, expressive patches tuned for the Master Bus Compressor)
	var studio_specs := [
		["studio_reese_glue", "Velvet Reese Bass", "BASS", "Deep stereo detuned saw-sub bass sculpted for tight bus glue", {"waveform": W_SAW, "octave": -1, "filter_cutoff": 0.38, "filter_res": 0.34, "filter_env": 0.42, "sub_level": 0.72, "detune": 0.58, "overdrive": 0.34, "chorus_mix": 0.22, "reverb_mix": 0.10, "glide": 0.32, "attack": 0.010, "release": 0.16, "accent": Color(1.0, 0.26, 0.46)}],
		["studio_neon_brass", "Midnight Synth Brass", "KEYS & CHORD", "Lush 80s analog poly-brass with warm filter bloom & chorus", {"waveform": W_SAW, "scale_mode": S_MIN, "chord_mode": C_7TH, "filter_cutoff": 0.46, "filter_res": 0.26, "filter_env": 0.56, "sub_level": 0.22, "detune": 0.54, "overdrive": 0.20, "chorus_mix": 0.58, "reverb_preset": R_HALL, "reverb_mix": 0.48, "echo_enabled": true, "echo_mix": 0.28, "attack": 0.045, "release": 0.42, "accent": Color(1.0, 0.72, 0.22)}],
		["studio_silk_lead", "Silk Horizon Lead", "LEAD", "Singing expressive mono-glide lead with silky vibrato & ping-pong", {"waveform": W_SAW, "scale_mode": S_PENTA, "filter_cutoff": 0.66, "filter_res": 0.28, "filter_env": 0.38, "sub_level": 0.24, "detune": 0.44, "overdrive": 0.24, "chorus_mix": 0.42, "reverb_preset": R_HALL, "reverb_mix": 0.38, "echo_enabled": true, "echo_mix": 0.36, "echo_feedback": 0.42, "lfo1_enabled": true, "lfo1_rate_hz": 5.4, "lfo1_to_pitch": 0.12, "glide": 0.38, "attack": 0.016, "release": 0.26, "accent": Color(0.14, 0.96, 1.0)}],
		["studio_glass_pluck", "Crystal Future Pluck", "PLUCK & HARP", "Snappy harmonic FM-saw pluck that punches cleanly through drums", {"waveform": W_FM, "scale_mode": S_PENTA, "filter_cutoff": 0.54, "filter_res": 0.32, "filter_env": 0.74, "sub_level": 0.18, "detune": 0.36, "overdrive": 0.16, "chorus_mix": 0.44, "reverb_preset": R_HALL, "reverb_mix": 0.44, "echo_enabled": true, "echo_mix": 0.42, "echo_feedback": 0.46, "attack": 0.005, "decay": 0.18, "sustain": 0.18, "release": 0.30, "accent": Color(0.16, 1.0, 0.76)}],
		["studio_warm_rhodes", "Warm Electric Keys", "KEYS & CHORD", "Intimate warm triangle-FM electric piano with gentle tape glow", {"waveform": W_TRI, "scale_mode": S_MAJ, "chord_mode": C_7TH, "filter_cutoff": 0.62, "filter_res": 0.18, "filter_env": 0.36, "sub_level": 0.16, "detune": 0.24, "vinyl_enabled": true, "vinyl_warmth": 0.44, "vinyl_crackle": 0.08, "chorus_mix": 0.46, "reverb_preset": R_ROOM, "reverb_mix": 0.36, "attack": 0.008, "decay": 0.34, "sustain": 0.48, "release": 0.44, "accent": Color(1.0, 0.78, 0.34)}],
		["studio_celestial_pad", "Celestial Glass Pad", "PAD", "Expansive breathing harmonic pad with slow stereo drift", {"waveform": W_FM, "scale_mode": S_MAJ, "chord_mode": C_7TH, "filter_cutoff": 0.52, "filter_res": 0.18, "filter_env": 0.24, "sub_level": 0.22, "detune": 0.64, "chorus_mix": 0.68, "reverb_preset": R_COS, "reverb_mix": 0.74, "echo_enabled": true, "echo_mix": 0.42, "lfo1_enabled": true, "lfo1_rate_hz": 0.35, "lfo1_to_cutoff": 0.26, "lfo2_enabled": true, "lfo2_to_pan": 0.40, "attack": 0.28, "release": 0.92, "accent": Color(0.68, 0.42, 1.0)}],
		["studio_cyber_arp", "Cyber Pulse Arp", "ARP & SEQ", "Tight 1/16th rhythmic saw arp locked to BPM with crisp stereo bounce", {"waveform": W_SAW, "scale_mode": S_MIN, "arp_enabled": true, "arp_mode": SynthPresets.ArpMode.UP_DOWN, "arp_rate": AR_16, "arp_octaves": 2, "filter_cutoff": 0.48, "filter_res": 0.40, "filter_env": 0.68, "sub_level": 0.26, "detune": 0.42, "overdrive": 0.26, "echo_enabled": true, "echo_mix": 0.38, "echo_feedback": 0.44, "reverb_preset": R_ROOM, "reverb_mix": 0.28, "attack": 0.005, "decay": 0.14, "sustain": 0.24, "release": 0.16, "accent": Color(0.32, 0.78, 1.0)}],
		["studio_nebula_wash", "Nebula Dreamscape", "AMBIENT & SPACE", "Weightless lush stereo wash with warm tape sheen & infinite tail", {"waveform": W_TRI, "scale_mode": S_PENTA, "chord_mode": C_7TH, "filter_cutoff": 0.56, "filter_res": 0.16, "detune": 0.72, "vinyl_enabled": true, "vinyl_warmth": 0.36, "vinyl_crackle": 0.04, "chorus_mix": 0.74, "reverb_preset": R_COS, "reverb_mix": 0.84, "echo_enabled": true, "echo_mix": 0.54, "echo_feedback": 0.62, "attack": 0.34, "release": 1.15, "drone": true, "accent": Color(0.95, 0.30, 0.88)}],
	]
	for sp in studio_specs:
		bank.append(_make_entry(sp[0], sp[1], sp[2], sp[3], sp[4]))

	return bank


static func _finite_float(val: Variant, fallback: float) -> float:
	if val is int or val is float:
		var f := float(val)
		if not is_nan(f) and not is_inf(f):
			return f
	return fallback


static func serialize_user_presets(user_presets: Array[Dictionary]) -> Array:
	var out: Array = []
	for p in user_presets:
		var d: Dictionary = {}
		for k in p.keys():
			var v: Variant = p[k]
			if v is Color:
				d[k] = "#" + (v as Color).to_html(false)
			else:
				d[k] = v
		d["is_user"] = true
		out.append(d)
	return out


static func deserialize_user_presets(raw_data: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (raw_data is Array):
		return out
	var arr: Array = raw_data as Array
	for item in arr:
		if not (item is Dictionary):
			continue
		var raw: Dictionary = item as Dictionary
		var pname := str(raw.get("name", "")).strip_edges()
		if pname.is_empty():
			continue
		var cat := str(raw.get("category", "USER")).strip_edges().to_upper()
		if cat != "USER" and not CATEGORIES.has(cat):
			cat = normalize_category(cat)
		var base_cat := "LEAD" if cat == "USER" else cat
		var entry: Dictionary = _cat_base(base_cat).duplicate(true)
		entry["id"] = str(raw.get("id", "user_%d" % out.size()))
		entry["name"] = pname.substr(0, 32)
		entry["category"] = cat
		entry["subtitle"] = str(raw.get("subtitle", "Custom User Patch")).substr(0, 72)
		entry["is_user"] = true

		# Accent color hydration
		var raw_acc: Variant = raw.get("accent", "")
		if raw_acc is Color:
			entry["accent"] = raw_acc
		elif raw_acc is String and Color.html_is_valid(str(raw_acc)):
			entry["accent"] = Color.html(str(raw_acc))
		else:
			entry["accent"] = get_category_color(cat)

		# Hydrate numeric and boolean synth fields safely
		for fk in [
			"filter_cutoff", "filter_res", "filter_env", "sub_level", "detune",
			"overdrive", "bitcrush", "vinyl_warmth", "vinyl_crackle", "chorus_mix",
			"reverb_mix", "echo_mix", "echo_time", "echo_feedback", "delay_damping",
			"lfo_depth", "lfo_rate", "lfo1_rate_hz", "lfo1_to_cutoff", "lfo1_to_pitch",
			"lfo1_to_pan", "lfo2_rate_hz", "lfo2_to_cutoff", "lfo2_to_pitch", "lfo2_to_pan",
			"glide", "attack", "decay", "sustain", "release", "arp_gate_length"
		]:
			if raw.has(fk):
				entry[fk] = _finite_float(raw[fk], float(entry.get(fk, 0.0)))

		for ik in [
			"waveform", "scale_mode", "octave", "filter_mode", "reverb_preset",
			"delay_sync_mode", "lfo1_waveform", "lfo1_sync_div", "lfo2_waveform",
			"lfo2_sync_div", "chord_mode", "arp_mode", "arp_rate", "arp_octaves",
			"arp_rhythm_preset", "arp_rhythm_length"
		]:
			if raw.has(ik):
				entry[ik] = int(_finite_float(raw[ik], float(entry.get(ik, 0))))

		for bk in [
			"vinyl_enabled", "echo_enabled", "delay_ping_pong", "lfo1_enabled",
			"lfo1_sync", "lfo2_enabled", "lfo2_sync", "arp_enabled", "drone"
		]:
			if raw.has(bk):
				entry[bk] = bool(raw[bk])

		out.append(entry)
	return out
