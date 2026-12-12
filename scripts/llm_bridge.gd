class_name LlmBridge
extends Node

## Deterministic JavaScript & JSON Control Bridge for Syntholiloquy.
## Exposes `window.SyntholiloquyLLM` (plus the upstream name `window.NeonWaveLLM`
## as an alias) and a `window.postMessage` listener in Web builds
## (strictly zero JavaScriptBridge.eval() — uses only get_interface / create_object / create_callback).
## Allows external LLMs, scripts, or the built-in AI BRIDGE modal to inspect schema/state,
## tweak any synth/FX/arp/chord/chord-memory/beat/visual parameter, create/load/list presets,
## trigger notes & chords, and control transport cleanly.

signal command_executed(ok: bool, summary: String, response_json: String)

var main_controller: Node
var synth_engine: SynthEngine
var beat_engine: BeatEngine
var step_sequencer: StepSequencer
var launch_engine: LaunchPadEngine
var chord_memory: ChordMemoryEngine
var mic_analyzer: MicAudioAnalyzer

## Global name of the JS API, and the names it also answers to (the upstream
## Neon Wave Synth name, so scripts written against it keep working).
const API_NAME := "SyntholiloquyLLM"
const API_ALIASES: Array[String] = ["NeonWaveLLM"]

var web_bridge_active: bool = false
var _usage_reported: bool = false
var last_response: Dictionary = {}

# Keep JavaScriptObject callbacks alive for the lifetime of the node
var _js_api: JavaScriptObject = null
var _js_callbacks: Array[JavaScriptObject] = []


func setup(main_node: Node, synth: SynthEngine, beat: BeatEngine, seq: StepSequencer, launch: LaunchPadEngine, cm: ChordMemoryEngine, mic: MicAudioAnalyzer) -> void:
	main_controller = main_node
	synth_engine = synth
	beat_engine = beat
	step_sequencer = seq
	launch_engine = launch
	chord_memory = cm
	mic_analyzer = mic
	_install_web_bridge()


func _exit_tree() -> void:
	_js_callbacks.clear()
	_js_api = null


func _install_web_bridge() -> void:
	if not OS.has_feature("web"):
		web_bridge_active = false
		return

	var win: Variant = JavaScriptBridge.get_interface("window")
	if not (win is JavaScriptObject):
		web_bridge_active = false
		return
	var win_obj := win as JavaScriptObject

	var api_obj: Variant = JavaScriptBridge.create_object("Object")
	if not (api_obj is JavaScriptObject):
		web_bridge_active = false
		return
	_js_api = api_obj as JavaScriptObject
	_js_callbacks.clear()

	_bind_js_method("getSchema", _js_get_schema)
	_bind_js_method("getState", _js_get_state)
	_bind_js_method("setParams", _js_set_params)
	_bind_js_method("createPreset", _js_create_preset)
	_bind_js_method("loadPreset", _js_load_preset)
	_bind_js_method("listPresets", _js_list_presets)
	_bind_js_method("triggerNote", _js_trigger_note)
	_bind_js_method("triggerChord", _js_trigger_chord)
	_bind_js_method("setTransport", _js_set_transport)
	_bind_js_method("setChordMemory", _js_set_chord_memory)
	_bind_js_method("executeCommand", _js_execute_command)
	_bind_js_method("getSystemPrompt", _js_get_system_prompt)
	_js_api.version = "1.0.0"
	_js_api.ready = true

	# Godot 4.5 drops the return value of JavaScriptBridge callbacks, so every
	# method also leaves its result in `lastResult` (read it after the call).
	win_obj[API_NAME] = _js_api
	for alias in API_ALIASES:
		win_obj[alias] = _js_api

	# Install window.postMessage listener for external iframes / harnesses
	var msg_cb := JavaScriptBridge.create_callback(_on_window_message)
	_js_callbacks.append(msg_cb)
	win_obj.addEventListener("message", msg_cb)
	web_bridge_active = true


func _bind_js_method(method_name: String, callable_ref: Callable) -> void:
	var cb := JavaScriptBridge.create_callback(callable_ref)
	_js_callbacks.append(cb)
	_js_api[method_name] = cb


func _to_js_value(val: Variant) -> Variant:
	if not OS.has_feature("web"):
		return val
	var json_iface: Variant = JavaScriptBridge.get_interface("JSON")
	if json_iface is JavaScriptObject:
		return (json_iface as JavaScriptObject).parse(JSON.stringify(val))
	return JSON.stringify(val)


## Converts a result for JS and leaves it in the core's `lastResult` slot
## (the callback's own return value never reaches JS in Godot 4.5).
func _js_ret(val: Variant) -> Variant:
	var v: Variant = _to_js_value(val)
	if _js_api != null:
		_js_api.lastResult = v
	return v


func _from_js_arg(arg: Variant) -> Variant:
	if arg is String:
		var s := (arg as String).strip_edges()
		if s.begins_with("{") or s.begins_with("["):
			var parsed: Variant = JSON.parse_string(s)
			if parsed != null:
				return parsed
		return s
	if arg is JavaScriptObject and OS.has_feature("web"):
		var json_iface: Variant = JavaScriptBridge.get_interface("JSON")
		if json_iface is JavaScriptObject:
			var serialized: Variant = (json_iface as JavaScriptObject).stringify(arg)
			if serialized is String:
				var parsed_obj: Variant = JSON.parse_string(serialized as String)
				if parsed_obj != null:
					return parsed_obj
	return arg


func _js_get_schema(_args: Array) -> Variant:
	return _js_ret(get_schema())


func _js_get_state(_args: Array) -> Variant:
	return _js_ret(get_state())


func _js_set_params(args: Array) -> Variant:
	var raw: Variant = _from_js_arg(args[0]) if not args.is_empty() else {}
	var res := set_params(raw if raw is Dictionary else {})
	return _js_ret(res)


func _js_create_preset(args: Array) -> Variant:
	var raw: Variant = _from_js_arg(args[0]) if not args.is_empty() else {}
	var res := create_preset(raw if raw is Dictionary else {})
	return _js_ret(res)


func _js_load_preset(args: Array) -> Variant:
	var key_arg: Variant = _from_js_arg(args[0]) if not args.is_empty() else ""
	return _js_ret(load_preset(key_arg))


func _js_list_presets(args: Array) -> Variant:
	var cat := str(_from_js_arg(args[0])) if not args.is_empty() else ""
	return _js_ret(list_presets(cat))


func _js_trigger_note(args: Array) -> Variant:
	var note_arg: Variant = _from_js_arg(args[0]) if args.size() >= 1 else 60
	var vel: float = float(args[1]) if args.size() >= 2 and (args[1] is int or args[1] is float) else 0.85
	var dur: float = float(args[2]) if args.size() >= 3 and (args[2] is int or args[2] is float) else 450.0
	return _js_ret(trigger_note(note_arg, vel, dur))


func _js_trigger_chord(args: Array) -> Variant:
	var notes_arg: Variant = _from_js_arg(args[0]) if args.size() >= 1 else []
	var dur: float = float(args[1]) if args.size() >= 2 and (args[1] is int or args[1] is float) else 800.0
	var vel: float = float(args[2]) if args.size() >= 3 and (args[2] is int or args[2] is float) else 0.85
	var strum: float = float(args[3]) if args.size() >= 4 and (args[3] is int or args[3] is float) else 16.0
	return _js_ret(trigger_chord(notes_arg, dur, vel, strum))


func _js_set_transport(args: Array) -> Variant:
	var raw: Variant = _from_js_arg(args[0]) if not args.is_empty() else {}
	return _js_ret(set_transport(raw if raw is Dictionary else {}))


func _js_set_chord_memory(args: Array) -> Variant:
	var raw: Variant = _from_js_arg(args[0]) if not args.is_empty() else {}
	return _js_ret(set_chord_memory(raw if raw is Dictionary else {}))


func _js_execute_command(args: Array) -> Variant:
	var raw: Variant = _from_js_arg(args[0]) if not args.is_empty() else {}
	return _js_ret(execute_command(raw))


func _js_get_system_prompt(_args: Array) -> Variant:
	return _js_ret(get_llm_system_prompt())


func _on_window_message(args: Array) -> void:
	if args.is_empty() or not (args[0] is JavaScriptObject):
		return
	var ev := args[0] as JavaScriptObject
	var raw_data: Variant = _from_js_arg(ev.data)
	if not (raw_data is Dictionary):
		return
	var msg: Dictionary = raw_data as Dictionary
	var msg_source := str(msg.get("source", ""))
	if msg_source != API_NAME and not API_ALIASES.has(msg_source):
		return
	var req_id: Variant = msg.get("id", null)
	var cmd_payload: Variant = msg.get("command", msg)
	if msg.has("action") and not msg.has("command"):
		cmd_payload = msg
	var resp: Dictionary = execute_command(cmd_payload)
	var reply := {
		"source": msg_source + "_Response",
		"id": req_id,
		"ok": bool(resp.get("ok", false)),
		"result": resp.get("result", null),
		"error": resp.get("error", ""),
	}
	# Reply only to the sender's origin (state never goes to whoever else holds
	# a reference to the sender's window). Opaque origins ("null": sandboxed
	# frames, file://) cannot be targeted by name, so they get "*".
	var origin := str(ev.origin) if ev.origin != null else ""
	var target_origin := origin if (not origin.is_empty() and origin != "null") else "*"
	var ev_src: Variant = ev.source
	if ev_src is JavaScriptObject:
		(ev_src as JavaScriptObject).postMessage(_to_js_value(reply), target_origin)


# =============================================================================
# PUBLIC SCHEMA, STATE & COMMAND EXECUTION API
# =============================================================================

func get_schema() -> Dictionary:
	var palette_names: Array[String] = []
	for pal in SynthPresets.COLOR_PALETTES:
		palette_names.append(str((pal as Dictionary).get("name", "")))
	var beat_names: Array[String] = []
	for bp in BeatPresets.PATTERNS:
		beat_names.append(str((bp as Dictionary).get("name", "")))
	var rev_names: Array[String] = []
	for rp in SynthPresets.REVERB_PRESETS:
		rev_names.append(str((rp as Dictionary).get("name", "")))

	return {
		"name": API_NAME,
		"aliases": API_ALIASES,
		"version": "1.0.0",
		"commands": [
			"getSchema", "getState", "setParams", "createPreset",
			"loadPreset", "listPresets", "triggerNote", "triggerChord",
			"setTransport", "setChordMemory",
		],
		"enums": {
			"key": SynthPresets.NOTE_NAMES,
			"scale": SynthPresets.SCALE_NAMES,
			"scale_full": SynthPresets.SCALE_FULL_NAMES,
			"waveform": SynthPresets.WAVEFORM_NAMES,
			"filter_mode": SynthPresets.FILTER_NAMES,
			"chord_mode": SynthPresets.CHORD_NAMES,
			"arp_mode": SynthPresets.ARP_MODE_NAMES,
			"arp_rate": SynthPresets.ARP_RATE_NAMES,
			"reverb_preset": rev_names,
			"delay_sync_mode": SynthEngine.DELAY_SYNC_NAMES,
			"lfo_waveform": SynthEngine.LFO_WAVE_NAMES,
			"lfo_sync_div": SynthEngine.LFO_SYNC_NAMES,
			"chord_memory_quantize": ChordMemoryEngine.QUANTIZE_NAMES,
			"chord_memory_bank": ChordMemoryEngine.BANK_NAMES,
			"beat_pattern": beat_names,
			"theme": palette_names,
			"preset_category": PresetBankData.CATEGORIES,
			"tab": ["SYNTH", "BEAT_PAD", "SEQ", "LAUNCH"],
		},
		"parameters": {
			"key": {"type": "enum|int", "range": [0, 11], "values": SynthPresets.NOTE_NAMES},
			"scale": {"type": "enum|int", "range": [0, 10], "values": SynthPresets.SCALE_NAMES},
			"octave": {"type": "int", "range": [-2, 2]},
			"bpm": {"type": "float", "range": [60.0, 180.0]},
			"waveform": {"type": "enum|int", "range": [0, 4], "values": SynthPresets.WAVEFORM_NAMES},
			"filter_mode": {"type": "enum|int", "range": [0, 2], "values": SynthPresets.FILTER_NAMES},
			"filter_cutoff": {"type": "float", "range": [0.0, 1.0]},
			"filter_res": {"type": "float", "range": [0.0, 1.0]},
			"filter_env": {"type": "float", "range": [0.0, 1.0]},
			"sub_level": {"type": "float", "range": [0.0, 1.0]},
			"detune": {"type": "float", "range": [0.0, 1.0]},
			"glide": {"type": "float", "range": [0.0, 1.0]},
			"attack": {"type": "float", "range": [0.005, 0.60]},
			"decay": {"type": "float", "range": [0.02, 1.20]},
			"sustain": {"type": "float", "range": [0.05, 1.0]},
			"release": {"type": "float", "range": [0.04, 1.40]},
			"overdrive": {"type": "float", "range": [0.0, 1.0]},
			"bitcrush": {"type": "float", "range": [0.0, 1.0]},
			"vinyl_enabled": {"type": "bool"},
			"vinyl_warmth": {"type": "float", "range": [0.0, 1.0]},
			"vinyl_crackle": {"type": "float", "range": [0.0, 1.0]},
			"chorus_mix": {"type": "float", "range": [0.0, 1.0]},
			"reverb_enabled": {"type": "bool"},
			"reverb_preset": {"type": "enum|int", "range": [0, 4], "values": rev_names},
			"reverb_mix": {"type": "float", "range": [0.0, 1.0]},
			"reverb_room_size": {"type": "float", "range": [0.0, 1.0]},
			"reverb_damping": {"type": "float", "range": [0.0, 1.0]},
			"echo_enabled": {"type": "bool"},
			"echo_mix": {"type": "float", "range": [0.0, 1.0]},
			"echo_feedback": {"type": "float", "range": [0.0, 0.86]},
			"echo_time": {"type": "float", "range": [0.08, 1.0]},
			"delay_sync_mode": {"type": "enum|int", "range": [0, 4], "values": SynthEngine.DELAY_SYNC_NAMES},
			"delay_ping_pong": {"type": "bool"},
			"lfo1_enabled": {"type": "bool"},
			"lfo1_waveform": {"type": "enum|int", "range": [0, 4]},
			"lfo1_sync": {"type": "bool"},
			"lfo1_rate_hz": {"type": "float", "range": [0.1, 16.0]},
			"lfo1_to_cutoff": {"type": "float", "range": [0.0, 1.0]},
			"lfo1_to_pitch": {"type": "float", "range": [0.0, 1.0]},
			"lfo1_to_pan": {"type": "float", "range": [0.0, 1.0]},
			"lfo2_enabled": {"type": "bool"},
			"lfo2_waveform": {"type": "enum|int", "range": [0, 4]},
			"lfo2_sync": {"type": "bool"},
			"lfo2_rate_hz": {"type": "float", "range": [0.1, 16.0]},
			"lfo2_to_cutoff": {"type": "float", "range": [0.0, 1.0]},
			"lfo2_to_pitch": {"type": "float", "range": [0.0, 1.0]},
			"lfo2_to_pan": {"type": "float", "range": [0.0, 1.0]},
			"arp_enabled": {"type": "bool"},
			"arp_mode": {"type": "enum|int", "range": [0, 8], "values": SynthPresets.ARP_MODE_NAMES},
			"arp_rate": {"type": "enum|int", "range": [0, 5], "values": SynthPresets.ARP_RATE_NAMES},
			"arp_octaves": {"type": "int", "range": [1, 3]},
			"arp_gate": {"type": "float", "range": [0.15, 0.98]},
			"arp_swing": {"type": "float", "range": [0.0, 0.35]},
			"arp_latch": {"type": "bool"},
			"chord_mode": {"type": "enum|int", "range": [0, 3], "values": SynthPresets.CHORD_NAMES},
			"drone": {"type": "bool"},
			"sidechain_enabled": {"type": "bool"},
			"sidechain_depth": {"type": "float", "range": [0.0, 1.0]},
			"stereo_width": {"type": "float", "range": [0.0, 2.0]},
			"beat_playing": {"type": "bool"},
			"beat_pattern": {"type": "enum|int", "range": [0, maxi(beat_names.size() - 1, 0)]},
			"theme": {"type": "enum|int", "range": [0, maxi(palette_names.size() - 1, 0)]},
		},
		"command_examples": [
			{"action": "setParams", "params": {"key": "A", "scale": "DORIAN", "bpm": 122, "waveform": "SAW", "filter_cutoff": 0.58, "arp_enabled": true, "arp_mode": "U-D"}},
			{"action": "createPreset", "name": "Midnight Glass", "category": "PAD", "description": "Lush detuned cosmic pad", "load": true, "params": {"waveform": "FM", "filter_cutoff": 0.52, "reverb_preset": "COSMIC", "reverb_mix": 0.78, "attack": 0.28, "release": 0.95}},
			{"action": "setChordMemory", "enabled": true, "bank": "CYBER NOIR", "quantize": "1-BAR", "voice_leading": true, "bass_double": true, "strum_ms": 18, "auto_cycle": true},
			{"action": "triggerChord", "notes": ["C3", "G3", "B3", "D4", "E4"], "duration_ms": 1200, "velocity": 0.85, "strum_ms": 22},
		],
	}


func get_state() -> Dictionary:
	if synth_engine == null:
		return {}
	var key_idx := posmod(synth_engine.root_semitone, 12)
	var sc_idx := clampi(synth_engine.scale_mode, 0, SynthPresets.SCALE_NAMES.size() - 1)
	var wf_idx := clampi(synth_engine.waveform, 0, SynthPresets.WAVEFORM_NAMES.size() - 1)
	var fm_idx := clampi(synth_engine.filter_mode, 0, SynthPresets.FILTER_NAMES.size() - 1)
	var preset_meta := {}
	if main_controller != null and main_controller.has_method("llm_get_active_preset_meta"):
		preset_meta = main_controller.call("llm_get_active_preset_meta") as Dictionary

	return {
		"key": SynthPresets.NOTE_NAMES[key_idx],
		"root_semitone": key_idx,
		"scale": SynthPresets.SCALE_NAMES[sc_idx],
		"scale_mode": sc_idx,
		"octave": synth_engine.octave,
		"bpm": snappedf(beat_engine.bpm, 0.1) if beat_engine != null else 118.0,
		"preset": preset_meta,
		"osc": {
			"waveform": SynthPresets.WAVEFORM_NAMES[wf_idx],
			"sub_level": snappedf(synth_engine.sub_level, 0.01),
			"detune": snappedf(synth_engine.detune, 0.01),
			"glide": snappedf(synth_engine.glide_amount, 0.01),
			"attack": snappedf(synth_engine.env_attack, 0.001),
			"decay": snappedf(synth_engine.env_decay, 0.01),
			"sustain": snappedf(synth_engine.env_sustain, 0.01),
			"release": snappedf(synth_engine.env_release, 0.01),
		},
		"filter": {
			"mode": SynthPresets.FILTER_NAMES[fm_idx],
			"cutoff": snappedf(synth_engine.filter_cutoff, 0.01),
			"res": snappedf(synth_engine.filter_res, 0.01),
			"env": snappedf(synth_engine.filter_env_amt, 0.01),
		},
		"lfo": {
			"lfo1_enabled": synth_engine.lfo1_enabled,
			"lfo1_waveform": SynthEngine.LFO_WAVE_NAMES[clampi(synth_engine.lfo1_waveform, 0, 4)],
			"lfo1_sync": synth_engine.lfo1_sync,
			"lfo1_rate_hz": snappedf(synth_engine.lfo1_rate_hz, 0.05),
			"lfo1_to_cutoff": snappedf(synth_engine.lfo1_to_cutoff, 0.01),
			"lfo1_to_pitch": snappedf(synth_engine.lfo1_to_pitch, 0.01),
			"lfo1_to_pan": snappedf(synth_engine.lfo1_to_pan, 0.01),
			"lfo2_enabled": synth_engine.lfo2_enabled,
			"lfo2_waveform": SynthEngine.LFO_WAVE_NAMES[clampi(synth_engine.lfo2_waveform, 0, 4)],
			"lfo2_sync": synth_engine.lfo2_sync,
			"lfo2_rate_hz": snappedf(synth_engine.lfo2_rate_hz, 0.05),
			"lfo2_to_cutoff": snappedf(synth_engine.lfo2_to_cutoff, 0.01),
			"lfo2_to_pitch": snappedf(synth_engine.lfo2_to_pitch, 0.01),
			"lfo2_to_pan": snappedf(synth_engine.lfo2_to_pan, 0.01),
		},
		"fx": {
			"overdrive": snappedf(synth_engine.overdrive, 0.01),
			"bitcrush": snappedf(synth_engine.bitcrush, 0.01),
			"vinyl_enabled": synth_engine.vinyl_enabled,
			"vinyl_warmth": snappedf(synth_engine.vinyl_warmth, 0.01),
			"vinyl_crackle": snappedf(synth_engine.vinyl_crackle, 0.01),
			"chorus_mix": snappedf(synth_engine.chorus_mix, 0.01),
			"reverb_enabled": synth_engine.reverb_enabled,
			"reverb_preset": str(SynthPresets.get_reverb_preset(synth_engine.reverb_preset).get("name", "HALL")),
			"reverb_mix": snappedf(synth_engine.reverb_mix, 0.01),
			"echo_enabled": synth_engine.echo_enabled,
			"echo_mix": snappedf(synth_engine.echo_mix, 0.01),
			"echo_feedback": snappedf(synth_engine.echo_feedback, 0.01),
			"delay_sync_mode": SynthEngine.DELAY_SYNC_NAMES[clampi(synth_engine.delay_sync_mode, 0, 4)],
			"delay_ping_pong": synth_engine.delay_ping_pong,
			"sidechain_enabled": synth_engine.sidechain_enabled,
			"sidechain_depth": snappedf(synth_engine.sidechain_depth, 0.01),
			"stereo_width": snappedf(synth_engine.stereo_width, 0.01),
		},
		"arp": {
			"enabled": synth_engine.arp_enabled,
			"mode": SynthPresets.ARP_MODE_NAMES[clampi(synth_engine.arp_mode, 0, SynthPresets.ARP_MODE_NAMES.size() - 1)],
			"rate": SynthPresets.ARP_RATE_NAMES[clampi(synth_engine.arp_rate, 0, SynthPresets.ARP_RATE_NAMES.size() - 1)],
			"octaves": synth_engine.arp_octaves,
			"gate": snappedf(synth_engine.arp_gate_length, 0.01),
			"swing": snappedf(synth_engine.arp_swing, 0.01),
			"latch": synth_engine.arp_latch,
			"chord_mode": SynthPresets.CHORD_NAMES[clampi(synth_engine.chord_mode, 0, SynthPresets.CHORD_NAMES.size() - 1)],
			"drone": synth_engine.drone_hold,
		},
		"chord_memory": chord_memory.export_state() if chord_memory != null else {},
		"beat": {
			"playing": beat_engine.playing if beat_engine != null else false,
			"pattern_index": beat_engine.pattern_index if beat_engine != null else 0,
			"kit_index": beat_engine.kit_index if beat_engine != null else 0,
		},
		"mic": mic_analyzer.get_telemetry() if mic_analyzer != null else {},
	}


func _resolve_enum(val: Variant, names: Array, fallback: int) -> int:
	if val is int or val is float:
		return clampi(int(round(float(val))), 0, maxi(names.size() - 1, 0))
	var s := str(val).strip_edges().to_upper().replace("-", "_").replace(" ", "_")
	if s.is_empty():
		return fallback
	for i in range(names.size()):
		var n := str(names[i]).strip_edges().to_upper().replace("-", "_").replace(" ", "_")
		if n == s:
			return i
	for i in range(names.size()):
		var n := str(names[i]).strip_edges().to_upper().replace("-", "_").replace(" ", "_")
		if n.begins_with(s) or s.begins_with(n):
			return i
	return fallback


func _resolve_scale(val: Variant, fallback: int) -> int:
	if val is int or val is float:
		return clampi(int(round(float(val))), 0, SynthPresets.SCALE_NAMES.size() - 1)
	var s := str(val).strip_edges().to_upper().replace("_", " ").replace("-", " ")
	match s:
		"FREE", "CHROMATIC", "OFF": return SynthPresets.ScaleMode.FREE
		"PENTA", "PENTATONIC", "MAJOR PENTATONIC": return SynthPresets.ScaleMode.PENTATONIC
		"MIN", "MINOR", "AEOLIAN", "NATURAL MINOR": return SynthPresets.ScaleMode.MINOR
		"MAJ", "MAJOR", "IONIAN": return SynthPresets.ScaleMode.MAJOR
		"PHRYG", "PHRYGIAN": return SynthPresets.ScaleMode.PHRYGIAN
		"DORIAN", "DOR": return SynthPresets.ScaleMode.DORIAN
		"MIXO", "MIXOLYDIAN": return SynthPresets.ScaleMode.MIXOLYDIAN
		"LYDIAN", "LYD": return SynthPresets.ScaleMode.LYDIAN
		"HARM MIN", "HARMONIC MINOR", "HARMONIC": return SynthPresets.ScaleMode.HARMONIC_MINOR
		"WHOLE", "WHOLE TONE": return SynthPresets.ScaleMode.WHOLE_TONE
		"BLUES": return SynthPresets.ScaleMode.BLUES
	return _resolve_enum(val, SynthPresets.SCALE_NAMES, fallback)


func _resolve_key(val: Variant, fallback: int) -> int:
	if val is int or val is float:
		return posmod(int(round(float(val))), 12)
	var s := str(val).strip_edges().to_upper()
	match s:
		"C": return 0
		"C#", "DB": return 1
		"D": return 2
		"D#", "EB": return 3
		"E": return 4
		"F": return 5
		"F#", "GB": return 6
		"G": return 7
		"G#", "AB": return 8
		"A": return 9
		"A#", "BB": return 10
		"B": return 11
	return fallback


func set_params(patch: Dictionary) -> Dictionary:
	if synth_engine == null:
		return {"ok": false, "error": "SynthEngine unavailable"}
	var applied: Array[String] = []
	var pitch_dirty := false

	for raw_k in patch.keys():
		var k := str(raw_k).strip_edges().to_lower()
		var v: Variant = patch[raw_k]
		match k:
			"key", "root", "root_semitone":
				synth_engine.root_semitone = _resolve_key(v, synth_engine.root_semitone)
				pitch_dirty = true
				applied.append(k)
			"scale", "scale_mode", "modality":
				synth_engine.scale_mode = _resolve_scale(v, synth_engine.scale_mode)
				pitch_dirty = true
				applied.append(k)
			"octave":
				synth_engine.octave = clampi(int(round(float(v))), -2, 2)
				pitch_dirty = true
				applied.append(k)
			"bpm":
				if beat_engine != null:
					beat_engine.bpm = clampf(float(v), 60.0, 180.0)
					applied.append(k)
			"waveform", "wave":
				synth_engine.waveform = _resolve_enum(v, SynthPresets.WAVEFORM_NAMES, synth_engine.waveform)
				applied.append(k)
			"filter_mode":
				synth_engine.filter_mode = _resolve_enum(v, SynthPresets.FILTER_NAMES, synth_engine.filter_mode)
				applied.append(k)
			"filter_cutoff", "cutoff":
				synth_engine.filter_cutoff = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"filter_res", "res", "resonance":
				synth_engine.filter_res = clampf(float(v), 0.0, 0.95)
				applied.append(k)
			"filter_env", "filter_env_amt":
				synth_engine.filter_env_amt = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"sub_level", "sub":
				synth_engine.sub_level = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"detune", "unison":
				synth_engine.detune = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"glide", "glide_amount":
				synth_engine.glide_amount = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"attack", "env_attack":
				synth_engine.env_attack = clampf(float(v), 0.005, 0.60)
				applied.append(k)
			"decay", "env_decay":
				synth_engine.env_decay = clampf(float(v), 0.02, 1.20)
				applied.append(k)
			"sustain", "env_sustain":
				synth_engine.env_sustain = clampf(float(v), 0.05, 1.0)
				applied.append(k)
			"release", "env_release":
				synth_engine.env_release = clampf(float(v), 0.04, 1.40)
				applied.append(k)
			"overdrive", "drive":
				synth_engine.overdrive = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"bitcrush", "crush":
				synth_engine.bitcrush = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"vinyl_enabled":
				synth_engine.vinyl_enabled = bool(v)
				applied.append(k)
			"vinyl_warmth":
				synth_engine.vinyl_warmth = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"vinyl_crackle":
				synth_engine.vinyl_crackle = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"chorus_mix", "chorus":
				synth_engine.chorus_mix = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"reverb_enabled":
				synth_engine.reverb_enabled = bool(v)
				applied.append(k)
			"reverb_mix", "reverb":
				synth_engine.reverb_mix = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"reverb_room_size":
				synth_engine.reverb_room_size = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"reverb_damping":
				synth_engine.reverb_damping = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"reverb_preset":
				var rnames: Array = []
				for rp in SynthPresets.REVERB_PRESETS:
					rnames.append(str((rp as Dictionary).get("name", "")))
				var r_idx := _resolve_enum(v, rnames, synth_engine.reverb_preset)
				synth_engine.apply_reverb_preset(r_idx)
				applied.append(k)
			"echo_enabled", "delay_enabled":
				synth_engine.echo_enabled = bool(v)
				applied.append(k)
			"echo_mix", "delay_mix":
				synth_engine.echo_mix = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"echo_feedback", "delay_feedback":
				synth_engine.echo_feedback = clampf(float(v), 0.0, 0.86)
				applied.append(k)
			"echo_time", "delay_time":
				synth_engine.echo_time = clampf(float(v), 0.08, 1.0)
				applied.append(k)
			"delay_sync_mode":
				synth_engine.delay_sync_mode = _resolve_enum(v, SynthEngine.DELAY_SYNC_NAMES, synth_engine.delay_sync_mode)
				applied.append(k)
			"delay_ping_pong":
				synth_engine.delay_ping_pong = bool(v)
				applied.append(k)
			"lfo1_enabled":
				synth_engine.lfo1_enabled = bool(v)
				applied.append(k)
			"lfo1_waveform":
				synth_engine.lfo1_waveform = _resolve_enum(v, SynthEngine.LFO_WAVE_NAMES, synth_engine.lfo1_waveform)
				applied.append(k)
			"lfo1_sync":
				synth_engine.lfo1_sync = bool(v)
				applied.append(k)
			"lfo1_rate_hz":
				synth_engine.lfo1_rate_hz = clampf(float(v), 0.1, 16.0)
				applied.append(k)
			"lfo1_to_cutoff":
				synth_engine.lfo1_to_cutoff = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"lfo1_to_pitch":
				synth_engine.lfo1_to_pitch = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"lfo1_to_pan":
				synth_engine.lfo1_to_pan = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"lfo2_enabled":
				synth_engine.lfo2_enabled = bool(v)
				applied.append(k)
			"lfo2_waveform":
				synth_engine.lfo2_waveform = _resolve_enum(v, SynthEngine.LFO_WAVE_NAMES, synth_engine.lfo2_waveform)
				applied.append(k)
			"lfo2_sync":
				synth_engine.lfo2_sync = bool(v)
				applied.append(k)
			"lfo2_rate_hz":
				synth_engine.lfo2_rate_hz = clampf(float(v), 0.1, 16.0)
				applied.append(k)
			"lfo2_to_cutoff":
				synth_engine.lfo2_to_cutoff = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"lfo2_to_pitch":
				synth_engine.lfo2_to_pitch = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"lfo2_to_pan":
				synth_engine.lfo2_to_pan = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"arp_enabled":
				synth_engine.arp_enabled = bool(v)
				applied.append(k)
			"arp_mode":
				synth_engine.arp_mode = _resolve_enum(v, SynthPresets.ARP_MODE_NAMES, synth_engine.arp_mode)
				applied.append(k)
			"arp_rate":
				synth_engine.arp_rate = _resolve_enum(v, SynthPresets.ARP_RATE_NAMES, synth_engine.arp_rate)
				applied.append(k)
			"arp_octaves":
				synth_engine.arp_octaves = clampi(int(round(float(v))), 1, 3)
				applied.append(k)
			"arp_gate", "arp_gate_length":
				synth_engine.arp_gate_length = clampf(float(v), 0.15, 0.98)
				applied.append(k)
			"arp_swing":
				synth_engine.arp_swing = clampf(float(v), 0.0, 0.35)
				applied.append(k)
			"arp_latch":
				synth_engine.arp_latch = bool(v)
				applied.append(k)
			"chord_mode":
				synth_engine.chord_mode = _resolve_enum(v, SynthPresets.CHORD_NAMES, synth_engine.chord_mode)
				applied.append(k)
			"drone", "drone_hold":
				synth_engine.drone_hold = bool(v)
				applied.append(k)
			"sidechain_enabled":
				synth_engine.sidechain_enabled = bool(v)
				applied.append(k)
			"sidechain_depth":
				synth_engine.sidechain_depth = clampf(float(v), 0.0, 1.0)
				applied.append(k)
			"stereo_width":
				synth_engine.stereo_width = clampf(float(v), 0.0, 2.0)
				applied.append(k)
			"beat_playing":
				if beat_engine != null:
					beat_engine.set_playing(bool(v))
					applied.append(k)
			"beat_pattern":
				if beat_engine != null:
					var bnames: Array = []
					for bp in BeatPresets.PATTERNS:
						bnames.append(str((bp as Dictionary).get("name", "")))
					var b_idx := _resolve_enum(v, bnames, beat_engine.pattern_index)
					beat_engine.set_pattern(b_idx)
					applied.append(k)
			"theme", "palette":
				if main_controller != null and main_controller.has_method("llm_set_palette"):
					var pnames: Array = []
					for pal in SynthPresets.COLOR_PALETTES:
						pnames.append(str((pal as Dictionary).get("name", "")))
					var p_idx := _resolve_enum(v, pnames, 0)
					main_controller.call("llm_set_palette", p_idx)
					applied.append(k)

	if pitch_dirty:
		synth_engine.refresh_voice_pitches()
	if main_controller != null and main_controller.has_method("llm_sync_ui"):
		main_controller.call("llm_sync_ui")

	return {"ok": true, "applied": applied, "state": get_state()}


func create_preset(spec: Dictionary) -> Dictionary:
	var pname := str(spec.get("name", "AI Patch")).strip_edges().substr(0, 30)
	if pname.is_empty():
		pname = "AI Patch"
	var cat := str(spec.get("category", "LEAD")).strip_edges().to_upper()
	var desc := str(spec.get("description", spec.get("subtitle", "Created via LLM Bridge"))).strip_edges().substr(0, 72)
	var params: Variant = spec.get("params", {})
	var should_load := bool(spec.get("load", true))

	if params is Dictionary and not (params as Dictionary).is_empty():
		set_params(params as Dictionary)

	if main_controller != null and main_controller.has_method("llm_create_preset"):
		var res: Dictionary = main_controller.call("llm_create_preset", pname, cat, desc, should_load) as Dictionary
		return res
	return {"ok": false, "error": "Preset creation unavailable"}


func load_preset(name_or_id: Variant) -> Dictionary:
	if main_controller != null and main_controller.has_method("llm_load_preset"):
		return main_controller.call("llm_load_preset", name_or_id) as Dictionary
	return {"ok": false, "error": "Preset loader unavailable"}


func list_presets(category_filter: String = "") -> Array:
	if main_controller != null and main_controller.has_method("llm_list_presets"):
		return main_controller.call("llm_list_presets", category_filter) as Array
	return []


func trigger_note(note_or_freq: Variant, velocity: float = 0.85, duration_ms: float = 450.0) -> Dictionary:
	if synth_engine == null:
		return {"ok": false, "error": "SynthEngine unavailable"}
	var midi := 60.0
	if note_or_freq is int or note_or_freq is float:
		var num := float(note_or_freq)
		midi = SynthPresets.freq_to_midi(num) if num > 127.0 else clampf(num, 24.0, 108.0)
	elif note_or_freq is String:
		midi = SynthPresets.note_name_to_midi(note_or_freq as String, 60.0)
	elif note_or_freq is Dictionary:
		var d := note_or_freq as Dictionary
		if d.has("freq"):
			midi = SynthPresets.freq_to_midi(float(d["freq"]))
		elif d.has("note"):
			midi = SynthPresets.note_name_to_midi(str(d["note"]), 60.0)
	synth_engine.trigger_timed_midi_note(midi, velocity, duration_ms, "llm")
	return {
		"ok": true,
		"midi": snappedf(midi, 0.01),
		"note": SynthPresets.midi_to_note_name(midi),
		"duration_ms": duration_ms,
	}


func trigger_chord(notes_arg: Variant, duration_ms: float = 800.0, velocity: float = 0.85, strum_ms: float = 16.0) -> Dictionary:
	if synth_engine == null:
		return {"ok": false, "error": "SynthEngine unavailable"}
	var midis: Array[float] = []

	if notes_arg is int or notes_arg is float:
		if chord_memory != null:
			midis = chord_memory.compute_slot_midis(int(round(float(notes_arg))))
	elif notes_arg is Dictionary and (notes_arg as Dictionary).has("slot") and chord_memory != null:
		midis = chord_memory.compute_slot_midis(int((notes_arg as Dictionary)["slot"]))
	elif notes_arg is Array:
		for n in (notes_arg as Array):
			if n is int or n is float:
				var num := float(n)
				midis.append(SynthPresets.freq_to_midi(num) if num > 127.0 else clampf(num, 24.0, 108.0))
			elif n is String:
				midis.append(SynthPresets.note_name_to_midi(n as String, 60.0))

	if midis.is_empty():
		return {"ok": false, "error": "No valid notes provided for triggerChord"}

	var count := mini(midis.size(), 6)
	var names: Array[String] = []
	for i in range(count):
		var m := midis[i]
		names.append(SynthPresets.midi_to_note_name(m))
		synth_engine.trigger_timed_midi_note(m, clampf(velocity * (1.0 - float(i) * 0.03), 0.15, 1.0), duration_ms + float(i) * strum_ms, "llmc")
	return {"ok": true, "notes": names, "duration_ms": duration_ms}


func set_transport(opts: Dictionary) -> Dictionary:
	if beat_engine != null:
		if opts.has("bpm"):
			beat_engine.bpm = clampf(float(opts["bpm"]), 60.0, 180.0)
		if opts.has("playing") or opts.has("beatEnabled") or opts.has("beat_enabled"):
			var p: Variant = opts.get("beatEnabled", opts.get("beat_enabled", opts.get("playing", false)))
			beat_engine.set_playing(bool(p))
	if synth_engine != null:
		if opts.has("arpEnabled") or opts.has("arp_enabled"):
			synth_engine.arp_enabled = bool(opts.get("arpEnabled", opts.get("arp_enabled", false)))
	if step_sequencer != null and (opts.has("seqPlaying") or opts.has("seq_playing")):
		step_sequencer.set_playing(bool(opts.get("seqPlaying", opts.get("seq_playing", false))))
	if chord_memory != null and (opts.has("chordMemAuto") or opts.has("chord_mem_auto")):
		chord_memory.set_auto_cycle(bool(opts.get("chordMemAuto", opts.get("chord_mem_auto", false))))
	if main_controller != null and main_controller.has_method("llm_sync_ui"):
		main_controller.call("llm_sync_ui")
	return {"ok": true, "bpm": beat_engine.bpm if beat_engine != null else 118.0, "beat_playing": beat_engine.playing if beat_engine != null else false, "arp_enabled": synth_engine.arp_enabled if synth_engine != null else false}


func set_chord_memory(opts: Dictionary) -> Dictionary:
	if chord_memory == null:
		return {"ok": false, "error": "ChordMemoryEngine unavailable"}
	if opts.has("bank"):
		var b_idx := _resolve_enum(opts["bank"], ChordMemoryEngine.BANK_NAMES, chord_memory.bank_index)
		chord_memory.load_bank(b_idx, false)
	if opts.has("enabled"):
		chord_memory.enabled = bool(opts["enabled"])
	if opts.has("quantize") or opts.has("quantize_mode"):
		var qv: Variant = opts.get("quantize", opts.get("quantize_mode", 0))
		chord_memory.quantize_mode = _resolve_enum(qv, ChordMemoryEngine.QUANTIZE_NAMES, chord_memory.quantize_mode)
	if opts.has("voice_leading"):
		chord_memory.voice_leading = bool(opts["voice_leading"])
	if opts.has("bass_double"):
		chord_memory.bass_double = bool(opts["bass_double"])
	if opts.has("key_follow"):
		chord_memory.key_follow = bool(opts["key_follow"])
	if opts.has("strum_ms"):
		chord_memory.strum_ms = clampf(float(opts["strum_ms"]), 0.0, 65.0)
	if opts.has("inversion"):
		chord_memory.global_inversion = clampi(int(round(float(opts["inversion"]))), 0, 3)
	if opts.has("slots") and opts["slots"] is Array:
		var slot_arr: Array = opts["slots"] as Array
		for idx in range(mini(slot_arr.size(), ChordMemoryEngine.SLOT_COUNT)):
			if slot_arr[idx] is Dictionary:
				var sd: Dictionary = slot_arr[idx] as Dictionary
				var s_i := clampi(int(sd.get("index", idx)), 0, ChordMemoryEngine.SLOT_COUNT - 1)
				var s_root := _resolve_key(sd.get("root", 0), 0)
				var s_ivs: Array = sd.get("intervals", [0.0, 4.0, 7.0]) if sd.get("intervals") is Array else [0.0, 4.0, 7.0]
				chord_memory.set_slot_custom(s_i, str(sd.get("label", "")), s_root, s_ivs, int(sd.get("inversion", 0)), int(sd.get("octave", 0)))
	if opts.has("auto_cycle"):
		chord_memory.set_auto_cycle(bool(opts["auto_cycle"]))
	if opts.has("trigger_slot"):
		chord_memory.trigger_slot(clampi(int(opts["trigger_slot"]), 0, ChordMemoryEngine.SLOT_COUNT - 1), bool(opts.get("immediate", true)))
	if bool(opts.get("stop", false)):
		chord_memory.stop_all()
	chord_memory.state_changed.emit()
	if main_controller != null and main_controller.has_method("llm_sync_ui"):
		main_controller.call("llm_sync_ui")
	return {"ok": true, "chord_memory": chord_memory.export_state()}


func execute_command(cmd_or_json: Variant) -> Dictionary:
	var payload: Variant = cmd_or_json
	if cmd_or_json is String:
		var raw_s := (cmd_or_json as String).strip_edges()
		if raw_s.is_empty():
			return _finish_cmd(false, null, "Empty JSON command")
		payload = JSON.parse_string(raw_s)
		if payload == null:
			return _finish_cmd(false, null, "Invalid JSON syntax")

	if payload is Array:
		var results: Array = []
		for item in (payload as Array):
			var r := _exec_single(item)
			results.append(r)
			if not bool(r.get("ok", false)):
				return _finish_cmd(false, results, str(r.get("error", "Command failed")))
		return _finish_cmd(true, results, "")

	var single := _exec_single(payload)
	return _finish_cmd(bool(single.get("ok", false)), single.get("result", single), str(single.get("error", "")))


func _exec_single(item: Variant) -> Dictionary:
	if not (item is Dictionary):
		return {"ok": false, "error": "Command must be a JSON object or array of objects"}
	var d := item as Dictionary
	var action := str(d.get("action", d.get("command", ""))).strip_edges()

	# Convenience: if user pastes raw params object without "action", treat as setParams (or createPreset if "name" + "params")
	if action.is_empty():
		if d.has("name") and d.has("params"):
			action = "createPreset"
		else:
			var r := set_params(d)
			return {"ok": bool(r.get("ok", false)), "result": r, "error": str(r.get("error", ""))}

	match action.to_lower():
		"getschema", "get_schema", "schema":
			return {"ok": true, "result": get_schema()}
		"getstate", "get_state", "state":
			return {"ok": true, "result": get_state()}
		"setparams", "set_params", "patch", "params":
			var p: Variant = d.get("params", d)
			var r := set_params(p if p is Dictionary else {})
			return {"ok": bool(r.get("ok", false)), "result": r, "error": str(r.get("error", ""))}
		"createpreset", "create_preset", "savepreset":
			var r := create_preset(d)
			return {"ok": bool(r.get("ok", false)), "result": r, "error": str(r.get("error", ""))}
		"loadpreset", "load_preset":
			var target: Variant = d.get("id", d.get("name", d.get("preset", "")))
			var r := load_preset(target)
			return {"ok": bool(r.get("ok", false)), "result": r, "error": str(r.get("error", ""))}
		"listpresets", "list_presets":
			return {"ok": true, "result": list_presets(str(d.get("category", "")))}
		"triggernote", "trigger_note", "note":
			var n: Variant = d.get("note", d.get("midi", d.get("freq", 60)))
			var r := trigger_note(n, float(d.get("velocity", 0.85)), float(d.get("duration_ms", d.get("durationMs", 450.0))))
			return {"ok": bool(r.get("ok", false)), "result": r, "error": str(r.get("error", ""))}
		"triggerchord", "trigger_chord", "chord":
			var ns: Variant = d.get("notes", d.get("slot", []))
			var r := trigger_chord(ns, float(d.get("duration_ms", d.get("durationMs", 800.0))), float(d.get("velocity", 0.85)), float(d.get("strum_ms", 16.0)))
			return {"ok": bool(r.get("ok", false)), "result": r, "error": str(r.get("error", ""))}
		"settransport", "set_transport", "transport":
			var r := set_transport(d)
			return {"ok": bool(r.get("ok", false)), "result": r, "error": str(r.get("error", ""))}
		"setchordmemory", "set_chord_memory", "chord_memory", "chordmemory":
			var r := set_chord_memory(d)
			return {"ok": bool(r.get("ok", false)), "result": r, "error": str(r.get("error", ""))}
		_:
			return {"ok": false, "error": "Unknown action: '%s'" % action}


func _finish_cmd(ok: bool, result: Variant, err: String) -> Dictionary:
	var resp := {"ok": ok, "result": result, "error": err}
	last_response = resp
	var summary := "OK" if ok else ("ERR: " + err)
	command_executed.emit(ok, summary, JSON.stringify(resp, "  "))
	if not _usage_reported:
		# Once per session: whether the bridge is used at all. No commands or values.
		_usage_reported = true
		var tel := get_node_or_null("/root/AppTelemetry")
		if tel != null:
			tel.track("ai_bridge_used", {"web": web_bridge_active})
	return resp


func get_llm_system_prompt() -> String:
	var schema_json := JSON.stringify(get_schema(), "  ")
	return (
		"You are an expert sound designer and electronic musician controlling Syntholiloquy via JSON commands.\n"
		+ "Respond with valid JSON (a single command object or an array of commands) that can be pasted directly into the AI BRIDGE modal or passed to window.%s.executeCommand(...).\n" % API_NAME
		+ "Available actions: setParams, createPreset, loadPreset, listPresets, triggerNote, triggerChord, setTransport, setChordMemory, getState, getSchema.\n"
		+ "Schema:\n"
		+ schema_json
	)
