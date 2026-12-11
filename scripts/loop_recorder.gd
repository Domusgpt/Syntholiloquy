class_name LoopRecorder
extends Node

const MAX_EVENTS := 512

var synth_engine: SynthEngine
var beat_engine: BeatEngine

var bar_count: int = 4        # 4 or 8 bars
var recording: bool = false
var playing_loop: bool = false
var loop_phase: float = 0.0   # 0.0 .. 1.0 across full loop

# Recorded events: { "phase": float, "type": int (0=down/move, 1=up), "vid": String, "x": float, "y": float }
var _events: Array[Dictionary] = []
var _prev_phase: float = 0.0
var _free_phase: float = 0.0
var _active_loop_voices: Dictionary = {}  # loop_vid -> bool
var _last_record_pos: Dictionary = {}     # vid -> Vector2


func has_loop_data() -> bool:
	return not _events.is_empty()


func toggle_bar_length() -> int:
	bar_count = 8 if bar_count == 4 else 4
	return bar_count


func toggle_record() -> void:
	if recording:
		recording = false
		if not _events.is_empty():
			playing_loop = true
	else:
		recording = true
		playing_loop = not _events.is_empty()
		_last_record_pos.clear()
		if synth_engine != null:
			synth_engine.ensure_audio_started()


func toggle_play() -> void:
	if _events.is_empty():
		playing_loop = false
		return
	playing_loop = not playing_loop
	if not playing_loop:
		_release_all_loop_voices()


func clear_loop() -> void:
	recording = false
	playing_loop = false
	_events.clear()
	_last_record_pos.clear()
	_release_all_loop_voices()


func record_voice_event(vid: String, is_press: bool, norm_x: float, norm_y: float) -> void:
	if not recording:
		return
	if _events.size() >= MAX_EVENTS:
		return
	if is_press:
		# Throttle dense drag events so loop stays crisp and compact
		var p := Vector2(norm_x, norm_y)
		if _last_record_pos.has(vid):
			var prev: Vector2 = _last_record_pos[vid]
			if prev.distance_squared_to(p) < 0.0005:
				return
		_last_record_pos[vid] = p
	else:
		_last_record_pos.erase(vid)

	_events.append({
		"phase": loop_phase,
		"type": 0 if is_press else 1,
		"vid": "loop_%s" % vid,
		"x": clampf(norm_x, 0.0, 1.0),
		"y": clampf(norm_y, 0.0, 1.0),
	})


func _release_all_loop_voices() -> void:
	if synth_engine == null:
		_active_loop_voices.clear()
		return
	for vid in _active_loop_voices.keys():
		synth_engine.release_voice_direct(str(vid))
	_active_loop_voices.clear()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var bpm := beat_engine.bpm if beat_engine != null else 118.0
	var total_steps := float(bar_count * 16)

	if beat_engine != null and beat_engine.playing:
		var step_in_loop := float(beat_engine.total_steps_elapsed % (bar_count * 16)) + beat_engine.step_phase
		loop_phase = clampf(step_in_loop / total_steps, 0.0, 0.9999)
		_free_phase = loop_phase
	else:
		var loop_dur_sec := (60.0 / maxf(bpm, 60.0)) * 4.0 * float(bar_count)
		_free_phase = fmod(_free_phase + dt / maxf(loop_dur_sec, 0.5), 1.0)
		loop_phase = _free_phase

	if playing_loop and synth_engine != null and not _events.is_empty():
		var wrapped := loop_phase < _prev_phase
		for ev in _events:
			var ep: float = float(ev["phase"])
			var crossed := false
			if not wrapped:
				crossed = (ep >= _prev_phase and ep < loop_phase)
			else:
				crossed = (ep >= _prev_phase or ep < loop_phase)
			if crossed:
				var lvid: String = str(ev["vid"])
				if int(ev["type"]) == 0:
					_active_loop_voices[lvid] = true
					synth_engine.trigger_or_update_voice(lvid, float(ev["x"]), float(ev["y"]))
				else:
					_active_loop_voices.erase(lvid)
					synth_engine.release_voice_direct(lvid)

	_prev_phase = loop_phase
