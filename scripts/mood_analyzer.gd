class_name MoodAnalyzer
extends RefCounted

const MOOD_PROFILES := [
	{
		"id": "melancholic",
		"name": "MELANCHOLIC",
		"subtitle": "Wistful minor haze · warm lowpass · tape drift",
		"accent": Color(0.28, 0.56, 1.0),
		"keywords": [
			"sad", "melanchol", "lonely", "alone", "rain", "tears", "cry", "sorrow",
			"grief", "heartbreak", "blue", "cold", "winter", "gray", "grey", "mourn",
			"longing", "empty", "miss", "lost", "weep", "sigh", "broken", "melancholy",
			"somber", "gloomy", "bittersweet", "ache", "fading", "farewell", "mist"
		],
		"waveform": SynthPresets.Waveform.TRIANGLE,
		"scale_mode": SynthPresets.ScaleMode.MINOR,
		"octave": 0,
		"filter_mode": SynthPresets.FilterMode.LOWPASS,
		"filter_cutoff": 0.34,
		"filter_res": 0.24,
		"filter_env_amt": 0.22,
		"sub_level": 0.24,
		"detune": 0.32,
		"glide_amount": 0.58,
		"env_attack": 0.14,
		"env_release": 0.72,
		"overdrive": 0.10,
		"bitcrush": 0.0,
		"vinyl_enabled": true,
		"vinyl_warmth": 0.52,
		"vinyl_crackle": 0.18,
		"chorus_mix": 0.42,
		"reverb_mix": 0.62,
		"reverb_preset": SynthPresets.ReverbPreset.CAVERN,
		"echo_enabled": true,
		"delay_sync_mode": SynthEngine.DelaySyncMode.DOTTED_EIGHTH,
		"delay_ping_pong": true,
		"echo_mix": 0.44,
		"echo_feedback": 0.50,
		"delay_damping": 0.68,
		"arp_enabled": false,
		"arp_mode": SynthPresets.ArpMode.DOWN,
		"arp_rate": SynthPresets.ArpRate.EIGHTH,
		"lfo1_waveform": SynthEngine.LfoWaveform.SINE,
		"lfo1_sync": false,
		"lfo1_rate_hz": 0.55,
		"lfo1_sync_div": 0,
		"lfo1_to_cutoff": 0.28,
		"lfo1_to_pitch": 0.08,
		"lfo1_to_pan": 0.12,
		"lfo2_waveform": SynthEngine.LfoWaveform.TRIANGLE,
		"lfo2_sync": true,
		"lfo2_rate_hz": 0.35,
		"lfo2_sync_div": 0,
		"lfo2_to_cutoff": 0.10,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.34,
		"bpm": 86.0,
	},
	{
		"id": "euphoric",
		"name": "EUPHORIC",
		"subtitle": "Radiant major unison · soaring shimmer · bright lift",
		"accent": Color(1.0, 0.78, 0.20),
		"keywords": [
			"euphori", "happy", "joy", "bliss", "ecsta", "sunrise", "sun", "bright",
			"uplift", "love", "hope", "glory", "triumph", "smile", "celebrat", "radiant",
			"heaven", "shine", "golden", "summer", "free", "fly", "soar", "wonder",
			"elated", "alive", "cheer", "delight", "victory", "bloom", "sparkle"
		],
		"waveform": SynthPresets.Waveform.SAWTOOTH,
		"scale_mode": SynthPresets.ScaleMode.MAJOR,
		"octave": 0,
		"filter_mode": SynthPresets.FilterMode.LOWPASS,
		"filter_cutoff": 0.78,
		"filter_res": 0.26,
		"filter_env_amt": 0.42,
		"sub_level": 0.22,
		"detune": 0.54,
		"glide_amount": 0.22,
		"env_attack": 0.025,
		"env_release": 0.38,
		"overdrive": 0.18,
		"bitcrush": 0.0,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.08,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.55,
		"reverb_mix": 0.52,
		"reverb_preset": SynthPresets.ReverbPreset.COSMIC,
		"echo_enabled": true,
		"delay_sync_mode": SynthEngine.DelaySyncMode.EIGHTH,
		"delay_ping_pong": true,
		"echo_mix": 0.46,
		"echo_feedback": 0.48,
		"delay_damping": 0.24,
		"arp_enabled": true,
		"arp_mode": SynthPresets.ArpMode.UP,
		"arp_rate": SynthPresets.ArpRate.SIXTEENTH,
		"lfo1_waveform": SynthEngine.LfoWaveform.SINE,
		"lfo1_sync": true,
		"lfo1_rate_hz": 3.2,
		"lfo1_sync_div": 4,
		"lfo1_to_cutoff": 0.32,
		"lfo1_to_pitch": 0.04,
		"lfo1_to_pan": 0.18,
		"lfo2_waveform": SynthEngine.LfoWaveform.TRIANGLE,
		"lfo2_sync": true,
		"lfo2_rate_hz": 1.4,
		"lfo2_sync_div": 2,
		"lfo2_to_cutoff": 0.12,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.44,
		"bpm": 128.0,
	},
	{
		"id": "aggressive",
		"name": "AGGRESSIVE",
		"subtitle": "Searing Phrygian drive · acid resonance · fierce edge",
		"accent": Color(1.0, 0.22, 0.32),
		"keywords": [
			"aggress", "angry", "anger", "rage", "fury", "furious", "heavy", "metal",
			"cyberpunk", "industrial", "fierce", "chaos", "chaotic", "destroy", "war",
			"fight", "battle", "brutal", "harsh", "acid", "venom", "fire", "burn",
			"storm", "thunder", "riot", "violent", "intense", "rebel", "glitch", "punk"
		],
		"waveform": SynthPresets.Waveform.SAWTOOTH,
		"scale_mode": SynthPresets.ScaleMode.PHRYGIAN,
		"octave": -1,
		"filter_mode": SynthPresets.FilterMode.LOWPASS,
		"filter_cutoff": 0.62,
		"filter_res": 0.78,
		"filter_env_amt": 0.68,
		"sub_level": 0.56,
		"detune": 0.34,
		"glide_amount": 0.12,
		"env_attack": 0.008,
		"env_release": 0.14,
		"overdrive": 0.82,
		"bitcrush": 0.26,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.18,
		"reverb_mix": 0.18,
		"reverb_preset": SynthPresets.ReverbPreset.ROOM,
		"echo_enabled": true,
		"delay_sync_mode": SynthEngine.DelaySyncMode.SIXTEENTH,
		"delay_ping_pong": false,
		"echo_mix": 0.28,
		"echo_feedback": 0.42,
		"delay_damping": 0.30,
		"arp_enabled": true,
		"arp_mode": SynthPresets.ArpMode.RANDOM,
		"arp_rate": SynthPresets.ArpRate.SIXTEENTH,
		"lfo1_waveform": SynthEngine.LfoWaveform.SAW,
		"lfo1_sync": true,
		"lfo1_rate_hz": 7.5,
		"lfo1_sync_div": 6,
		"lfo1_to_cutoff": 0.62,
		"lfo1_to_pitch": 0.16,
		"lfo1_to_pan": 0.22,
		"lfo2_waveform": SynthEngine.LfoWaveform.SQUARE,
		"lfo2_sync": true,
		"lfo2_rate_hz": 4.0,
		"lfo2_sync_div": 4,
		"lfo2_to_cutoff": 0.24,
		"lfo2_to_pitch": 0.08,
		"lfo2_to_pan": 0.38,
		"bpm": 142.0,
	},
	{
		"id": "dreamy",
		"name": "DREAMY",
		"subtitle": "Velvet clouds · lush cosmic echo · weightless drift",
		"accent": Color(0.84, 0.38, 1.0),
		"keywords": [
			"dream", "ethereal", "float", "cloud", "sleep", "haze", "hazy", "velvet",
			"lullaby", "soft", "whisper", "fairy", "magic", "misty", "pastel", "silk",
			"shimmer", "glow", "twilight", "moon", "lunar", "serene", "gentle", "angel",
			"fantasy", "aurora", "drift", "feather", "lucid", "surreal"
		],
		"waveform": SynthPresets.Waveform.SINE,
		"scale_mode": SynthPresets.ScaleMode.PENTATONIC,
		"octave": 0,
		"filter_mode": SynthPresets.FilterMode.LOWPASS,
		"filter_cutoff": 0.56,
		"filter_res": 0.22,
		"filter_env_amt": 0.18,
		"sub_level": 0.16,
		"detune": 0.46,
		"glide_amount": 0.66,
		"env_attack": 0.22,
		"env_release": 0.96,
		"overdrive": 0.08,
		"bitcrush": 0.0,
		"vinyl_enabled": true,
		"vinyl_warmth": 0.36,
		"vinyl_crackle": 0.08,
		"chorus_mix": 0.62,
		"reverb_mix": 0.74,
		"reverb_preset": SynthPresets.ReverbPreset.COSMIC,
		"echo_enabled": true,
		"delay_sync_mode": SynthEngine.DelaySyncMode.DOTTED_EIGHTH,
		"delay_ping_pong": true,
		"echo_mix": 0.58,
		"echo_feedback": 0.62,
		"delay_damping": 0.46,
		"arp_enabled": false,
		"arp_mode": SynthPresets.ArpMode.UP_DOWN,
		"arp_rate": SynthPresets.ArpRate.EIGHTH,
		"lfo1_waveform": SynthEngine.LfoWaveform.SINE,
		"lfo1_sync": false,
		"lfo1_rate_hz": 0.42,
		"lfo1_sync_div": 0,
		"lfo1_to_cutoff": 0.30,
		"lfo1_to_pitch": 0.06,
		"lfo1_to_pan": 0.36,
		"lfo2_waveform": SynthEngine.LfoWaveform.TRIANGLE,
		"lfo2_sync": true,
		"lfo2_rate_hz": 0.28,
		"lfo2_sync_div": 0,
		"lfo2_to_cutoff": 0.16,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.52,
		"bpm": 84.0,
	},
	{
		"id": "dark",
		"name": "DARK",
		"subtitle": "Deep obsidian sub · brooding cavern · ominous pulse",
		"accent": Color(0.56, 0.20, 0.96),
		"keywords": [
			"dark", "ominous", "haunt", "shadow", "void", "abyss", "dystopi", "noir",
			"night", "midnight", "horror", "eerie", "creepy", "ghost", "phantom", "sinister",
			"doom", "obsidian", "eclipse", "dungeon", "crypt", "curse", "dread", "fear",
			"brood", "grim", "black", "deep", "underworld", "mystery", "mysterious"
		],
		"waveform": SynthPresets.Waveform.SQUARE,
		"scale_mode": SynthPresets.ScaleMode.PHRYGIAN,
		"octave": -1,
		"filter_mode": SynthPresets.FilterMode.LOWPASS,
		"filter_cutoff": 0.28,
		"filter_res": 0.56,
		"filter_env_amt": 0.36,
		"sub_level": 0.68,
		"detune": 0.36,
		"glide_amount": 0.52,
		"env_attack": 0.12,
		"env_release": 0.68,
		"overdrive": 0.44,
		"bitcrush": 0.08,
		"vinyl_enabled": true,
		"vinyl_warmth": 0.32,
		"vinyl_crackle": 0.12,
		"chorus_mix": 0.34,
		"reverb_mix": 0.68,
		"reverb_preset": SynthPresets.ReverbPreset.CAVERN,
		"echo_enabled": true,
		"delay_sync_mode": SynthEngine.DelaySyncMode.QUARTER,
		"delay_ping_pong": true,
		"echo_mix": 0.46,
		"echo_feedback": 0.58,
		"delay_damping": 0.76,
		"arp_enabled": false,
		"arp_mode": SynthPresets.ArpMode.DOWN,
		"arp_rate": SynthPresets.ArpRate.EIGHTH,
		"lfo1_waveform": SynthEngine.LfoWaveform.TRIANGLE,
		"lfo1_sync": false,
		"lfo1_rate_hz": 0.68,
		"lfo1_sync_div": 1,
		"lfo1_to_cutoff": 0.44,
		"lfo1_to_pitch": 0.12,
		"lfo1_to_pan": 0.20,
		"lfo2_waveform": SynthEngine.LfoWaveform.SAMPLE_HOLD,
		"lfo2_sync": true,
		"lfo2_rate_hz": 1.1,
		"lfo2_sync_div": 2,
		"lfo2_to_cutoff": 0.22,
		"lfo2_to_pitch": 0.05,
		"lfo2_to_pan": 0.42,
		"bpm": 98.0,
	},
	{
		"id": "ambient",
		"name": "AMBIENT",
		"subtitle": "Pure tranquil horizon · slow breath · infinite space",
		"accent": Color(0.14, 0.96, 0.78),
		"keywords": [
			"ambient", "calm", "peace", "zen", "ocean", "sea", "wave", "forest",
			"nature", "meditat", "still", "quiet", "tranquil", "chill", "relax", "breathe",
			"breeze", "wind", "river", "mountain", "garden", "sanctuary", "minimal", "pure",
			"slow", "horizon", "dawn", "water", "crystal", "heal", "serene"
		],
		"waveform": SynthPresets.Waveform.SINE,
		"scale_mode": SynthPresets.ScaleMode.FREE,
		"octave": 0,
		"filter_mode": SynthPresets.FilterMode.LOWPASS,
		"filter_cutoff": 0.48,
		"filter_res": 0.14,
		"filter_env_amt": 0.12,
		"sub_level": 0.18,
		"detune": 0.28,
		"glide_amount": 0.78,
		"env_attack": 0.34,
		"env_release": 1.18,
		"overdrive": 0.04,
		"bitcrush": 0.0,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.18,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.50,
		"reverb_mix": 0.80,
		"reverb_preset": SynthPresets.ReverbPreset.HALL,
		"echo_enabled": true,
		"delay_sync_mode": SynthEngine.DelaySyncMode.DOTTED_EIGHTH,
		"delay_ping_pong": true,
		"echo_mix": 0.52,
		"echo_feedback": 0.64,
		"delay_damping": 0.56,
		"arp_enabled": false,
		"arp_mode": SynthPresets.ArpMode.UP,
		"arp_rate": SynthPresets.ArpRate.QUARTER,
		"lfo1_waveform": SynthEngine.LfoWaveform.SINE,
		"lfo1_sync": false,
		"lfo1_rate_hz": 0.22,
		"lfo1_sync_div": 0,
		"lfo1_to_cutoff": 0.24,
		"lfo1_to_pitch": 0.03,
		"lfo1_to_pan": 0.42,
		"lfo2_waveform": SynthEngine.LfoWaveform.SINE,
		"lfo2_sync": false,
		"lfo2_rate_hz": 0.14,
		"lfo2_sync_div": 0,
		"lfo2_to_cutoff": 0.14,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.30,
		"bpm": 76.0,
	},
	{
		"id": "energetic",
		"name": "ENERGETIC",
		"subtitle": "High-voltage pulse · 1/16 neon arp · kinetic groove",
		"accent": Color(0.42, 1.0, 0.24),
		"keywords": [
			"energ", "hype", "electric", "party", "neon", "fast", "pulse", "rave",
			"dance", "club", "laser", "turbo", "rush", "speed", "adrenaline", "pump",
			"hyper", "power", "volt", "spark", "flash", "kinetic", "groovy", "funky",
			"upbeat", "arcade", "run", "sprint", "active", "vivid", "exciting"
		],
		"waveform": SynthPresets.Waveform.SQUARE,
		"scale_mode": SynthPresets.ScaleMode.PENTATONIC,
		"octave": 0,
		"filter_mode": SynthPresets.FilterMode.LOWPASS,
		"filter_cutoff": 0.72,
		"filter_res": 0.46,
		"filter_env_amt": 0.58,
		"sub_level": 0.36,
		"detune": 0.38,
		"glide_amount": 0.14,
		"env_attack": 0.010,
		"env_release": 0.18,
		"overdrive": 0.36,
		"bitcrush": 0.08,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.0,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.34,
		"reverb_mix": 0.26,
		"reverb_preset": SynthPresets.ReverbPreset.HALL,
		"echo_enabled": true,
		"delay_sync_mode": SynthEngine.DelaySyncMode.EIGHTH,
		"delay_ping_pong": true,
		"echo_mix": 0.38,
		"echo_feedback": 0.44,
		"delay_damping": 0.26,
		"arp_enabled": true,
		"arp_mode": SynthPresets.ArpMode.UP_DOWN,
		"arp_rate": SynthPresets.ArpRate.SIXTEENTH,
		"lfo1_waveform": SynthEngine.LfoWaveform.SAW,
		"lfo1_sync": true,
		"lfo1_rate_hz": 4.4,
		"lfo1_sync_div": 4,
		"lfo1_to_cutoff": 0.48,
		"lfo1_to_pitch": 0.05,
		"lfo1_to_pan": 0.24,
		"lfo2_waveform": SynthEngine.LfoWaveform.SINE,
		"lfo2_sync": true,
		"lfo2_rate_hz": 2.2,
		"lfo2_sync_div": 2,
		"lfo2_to_cutoff": 0.14,
		"lfo2_to_pitch": 0.0,
		"lfo2_to_pan": 0.46,
		"bpm": 134.0,
	},
	{
		"id": "nostalgic",
		"name": "NOSTALGIC",
		"subtitle": "Warm analog cassette · dusty vinyl · golden memory",
		"accent": Color(1.0, 0.56, 0.22),
		"keywords": [
			"nostalg", "retro", "vintage", "memory", "memories", "tape", "cassette",
			"sunset", "lofi", "lo-fi", "autumn", "fall", "warm", "analog", "vinyl",
			"old", "past", "childhood", "vhs", "80s", "90s", "synthwave", "sunset",
			"cozy", "coffee", "fireplace", "amber", "sepia", "polaroid", "classic"
		],
		"waveform": SynthPresets.Waveform.TRIANGLE,
		"scale_mode": SynthPresets.ScaleMode.MAJOR,
		"octave": 0,
		"filter_mode": SynthPresets.FilterMode.LOWPASS,
		"filter_cutoff": 0.44,
		"filter_res": 0.26,
		"filter_env_amt": 0.28,
		"sub_level": 0.26,
		"detune": 0.40,
		"glide_amount": 0.38,
		"env_attack": 0.045,
		"env_release": 0.48,
		"overdrive": 0.20,
		"bitcrush": 0.04,
		"vinyl_enabled": true,
		"vinyl_warmth": 0.78,
		"vinyl_crackle": 0.42,
		"chorus_mix": 0.48,
		"reverb_mix": 0.44,
		"reverb_preset": SynthPresets.ReverbPreset.ROOM,
		"echo_enabled": true,
		"delay_sync_mode": SynthEngine.DelaySyncMode.DOTTED_EIGHTH,
		"delay_ping_pong": true,
		"echo_mix": 0.42,
		"echo_feedback": 0.46,
		"delay_damping": 0.72,
		"arp_enabled": false,
		"arp_mode": SynthPresets.ArpMode.UP,
		"arp_rate": SynthPresets.ArpRate.EIGHTH,
		"lfo1_waveform": SynthEngine.LfoWaveform.SINE,
		"lfo1_sync": false,
		"lfo1_rate_hz": 0.85,
		"lfo1_sync_div": 1,
		"lfo1_to_cutoff": 0.22,
		"lfo1_to_pitch": 0.14,
		"lfo1_to_pan": 0.18,
		"lfo2_waveform": SynthEngine.LfoWaveform.TRIANGLE,
		"lfo2_sync": false,
		"lfo2_rate_hz": 0.35,
		"lfo2_sync_div": 0,
		"lfo2_to_cutoff": 0.14,
		"lfo2_to_pitch": 0.04,
		"lfo2_to_pan": 0.32,
		"bpm": 94.0,
	},
	{
		"id": "cosmic",
		"name": "COSMIC",
		"subtitle": "Hyper-FM nebula · stereo S&H orbit · vast starfield",
		"accent": Color(0.10, 0.92, 1.0),
		"keywords": [
			"cosmic", "space", "astral", "galaxy", "nebula", "scifi", "sci-fi", "alien",
			"star", "starlight", "quantum", "orbit", "planet", "universe", "cosmos",
			"comet", "meteor", "future", "futuristic", "cyber", "matrix", "portal",
			"interstellar", "celestial", "gravity", "supernova", "void", "plasma", "hyper"
		],
		"waveform": SynthPresets.Waveform.HYPER_FM,
		"scale_mode": SynthPresets.ScaleMode.MINOR,
		"octave": 0,
		"filter_mode": SynthPresets.FilterMode.BANDPASS,
		"filter_cutoff": 0.60,
		"filter_res": 0.38,
		"filter_env_amt": 0.34,
		"sub_level": 0.28,
		"detune": 0.48,
		"glide_amount": 0.56,
		"env_attack": 0.09,
		"env_release": 0.78,
		"overdrive": 0.18,
		"bitcrush": 0.0,
		"vinyl_enabled": false,
		"vinyl_warmth": 0.10,
		"vinyl_crackle": 0.0,
		"chorus_mix": 0.64,
		"reverb_mix": 0.76,
		"reverb_preset": SynthPresets.ReverbPreset.COSMIC,
		"echo_enabled": true,
		"delay_sync_mode": SynthEngine.DelaySyncMode.DOTTED_EIGHTH,
		"delay_ping_pong": true,
		"echo_mix": 0.60,
		"echo_feedback": 0.64,
		"delay_damping": 0.30,
		"arp_enabled": true,
		"arp_mode": SynthPresets.ArpMode.GENERATIVE,
		"arp_rate": SynthPresets.ArpRate.EIGHTH,
		"lfo1_waveform": SynthEngine.LfoWaveform.SINE,
		"lfo1_sync": false,
		"lfo1_rate_hz": 1.35,
		"lfo1_sync_div": 2,
		"lfo1_to_cutoff": 0.42,
		"lfo1_to_pitch": 0.08,
		"lfo1_to_pan": 0.38,
		"lfo2_waveform": SynthEngine.LfoWaveform.SAMPLE_HOLD,
		"lfo2_sync": true,
		"lfo2_rate_hz": 2.0,
		"lfo2_sync_div": 4,
		"lfo2_to_cutoff": 0.26,
		"lfo2_to_pitch": 0.06,
		"lfo2_to_pan": 0.54,
		"bpm": 116.0,
	},
]

const CONTINUOUS_KEYS := [
	"filter_cutoff", "filter_res", "filter_env_amt", "sub_level", "detune",
	"glide_amount", "env_attack", "env_release", "overdrive", "bitcrush",
	"vinyl_warmth", "vinyl_crackle", "chorus_mix", "reverb_mix", "echo_mix",
	"echo_feedback", "delay_damping", "lfo1_rate_hz", "lfo1_to_cutoff",
	"lfo1_to_pitch", "lfo1_to_pan", "lfo2_rate_hz", "lfo2_to_cutoff",
	"lfo2_to_pitch", "lfo2_to_pan", "bpm",
]


static func analyze_text(raw_text: String) -> Dictionary:
	var cleaned := raw_text.strip_edges().to_lower()
	if cleaned.is_empty():
		return _build_result(MOOD_PROFILES[8], null, 0.0, 0)

	# Tokenize words (letters, numbers, hyphens)
	var tokens: Array[String] = []
	var cur := ""
	for i in range(cleaned.length()):
		var ch := cleaned.substr(i, 1)
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "-":
			cur += ch
		else:
			if not cur.is_empty():
				tokens.append(cur)
				cur = ""
	if not cur.is_empty():
		tokens.append(cur)

	var scores: Array[float] = []
	scores.resize(MOOD_PROFILES.size())
	scores.fill(0.0)

	var matched_hits := 0
	for p_idx in range(MOOD_PROFILES.size()):
		var prof: Dictionary = MOOD_PROFILES[p_idx]
		var kws: Array = prof["keywords"]
		for tok in tokens:
			for kw_v in kws:
				var kw := str(kw_v)
				if tok == kw:
					scores[p_idx] += 3.0
					matched_hits += 1
				elif tok.begins_with(kw) or (kw.length() >= 4 and tok.contains(kw)):
					scores[p_idx] += 2.0
					matched_hits += 1
				elif tok.length() >= 4 and kw.begins_with(tok):
					scores[p_idx] += 1.4
					matched_hits += 1

	# Deterministic text hash fallback & subtle organic variation so any phrase produces a musical mood
	var h: int = 2166136261
	for i in range(cleaned.length()):
		h = int(((h ^ cleaned.unicode_at(i)) * 16777619) & 0x7FFFFFFF)

	var best_idx := 0
	var best_score := -1.0
	var second_idx := -1
	var second_score := 0.0

	if matched_hits == 0:
		best_idx = h % MOOD_PROFILES.size()
		second_idx = ((h >> 5) + 3) % MOOD_PROFILES.size()
		if second_idx == best_idx:
			second_idx = (best_idx + 1) % MOOD_PROFILES.size()
		return _build_result(MOOD_PROFILES[best_idx], MOOD_PROFILES[second_idx], 0.26, h)

	for i in range(scores.size()):
		var sc := scores[i]
		if sc > best_score:
			second_score = best_score
			second_idx = best_idx
			best_score = sc
			best_idx = i
		elif sc > second_score:
			second_score = sc
			second_idx = i

	var blend := 0.0
	var sec_prof: Variant = null
	if second_idx >= 0 and second_idx != best_idx and second_score > 0.5:
		blend = clampf(second_score / maxf(best_score + second_score, 0.001), 0.0, 0.45)
		sec_prof = MOOD_PROFILES[second_idx]

	return _build_result(MOOD_PROFILES[best_idx], sec_prof, blend, h)


static func _build_result(primary: Dictionary, secondary: Variant, blend: float, text_hash: int) -> Dictionary:
	var out := primary.duplicate(true)
	var label := str(primary["name"])
	var col: Color = primary["accent"]

	if secondary is Dictionary and blend > 0.08:
		var sec: Dictionary = secondary
		label = "%s · %s" % [str(primary["name"]), str(sec["name"])]
		col = col.lerp(sec["accent"], blend)
		for k in CONTINUOUS_KEYS:
			out[k] = lerpf(float(primary[k]), float(sec[k]), blend)

	# Subtle deterministic micro-variation from phrase hash so similar phrases still feel alive & unique
	var v1 := (float(text_hash & 0xFF) / 255.0 - 0.5) * 0.08
	var v2 := (float((text_hash >> 8) & 0xFF) / 255.0 - 0.5) * 0.08
	out["filter_cutoff"] = clampf(float(out["filter_cutoff"]) + v1, 0.08, 0.94)
	out["filter_res"] = clampf(float(out["filter_res"]) + v2 * 0.6, 0.05, 0.88)
	out["bpm"] = clampf(roundf(float(out["bpm"]) + v1 * 40.0), 66.0, 158.0)

	out["label"] = label
	out["accent"] = col
	return out
