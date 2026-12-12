extends SceneTree
## Headless test suite for the Syntholiloquy platform layer.
## Run: godot --headless --path . -s res://tests/run_tests.gd
## Exit code 0 = all passed, 1 = failures (printed as FAIL lines).

const STORAGE_SCRIPT := "res://pillowfort/storage.gd"
const STORE_FILE := "user://pillowfort_storage.json"

var _failures := 0
var _passes := 0


class _ErrorCounter extends Logger:
	var _m := Mutex.new()
	var errors: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		# error_type 1 = warning; count errors, script errors and shader errors.
		if error_type == 1:
			return
		_m.lock()
		errors.append("%s:%d %s" % [file.get_file(), line, rationale if not rationale.is_empty() else code])
		_m.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("  ok   ", label)
	else:
		_failures += 1
		printerr("  FAIL ", label)


func _new_storage() -> Node:
	var st: Node = load(STORAGE_SCRIPT).new()
	root.add_child(st)
	return st


func _run() -> void:
	print("== storage: local backend ==")
	await _test_storage()
	print("== storage: auto-save contract ==")
	await _test_auto_save()
	print("== export sink ==")
	_test_export_sink()
	print("== telemetry ==")
	await _test_telemetry()
	print("== AIR CAM (native camera path) ==")
	await _test_air_cam()
	print("== MIC SYNC (native capture path) ==")
	await _test_mic_sync()
	print("== ASK AI (patch client + schema sync) ==")
	await _test_ai_client()
	print("== main scene smoke (300 frames, no engine/script errors) ==")
	await _test_main_scene()
	print("== touch text entry (phones: typing into text fields) ==")
	await _test_touch_text_entry()
	print("\n%d passed, %d failed" % [_passes, _failures])
	quit(1 if _failures > 0 else 0)


func _test_storage() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STORE_FILE))
	var st := _new_storage()
	var r: Dictionary = await st.get_value("missing", 42)
	_check(r.ok and r.data == 42, "get_value returns default when unset")
	r = await st.set_value("patch", {"a": 1, "b": [1, 2, 3], "c": "x"})
	_check(r.ok, "set_value ok")
	r = await st.get_value("patch", null)
	_check(r.ok and r.data is Dictionary and r.data["c"] == "x", "round-trips dictionary")
	_check(typeof(r.data["a"]) == TYPE_FLOAT, "numbers read back as floats (same as web bridge)")
	r = await st.keys()
	_check(r.ok and "patch" in r.data, "keys lists stored key")

	var big := "x".repeat(70 * 1024)
	r = await st.set_value("too_big", big)
	_check(not r.ok and str(r.error).contains("limit"), "rejects value over 64 KB")

	for i in range(63):
		await st.set_value("k%d" % i, i)
	r = await st.set_value("one_too_many", 1)
	_check(not r.ok and str(r.error).contains("Key limit"), "rejects 65th key")
	await st.clear()
	for i in range(4):
		await st.set_value("chunk%d" % i, "y".repeat(60 * 1024))
	r = await st.set_value("chunk4", "y".repeat(60 * 1024))
	_check(not r.ok and str(r.error).contains("Total"), "rejects writes past 256 KB total")
	await st.clear()

	await st.set_value("persist_me", {"v": 7})
	st.queue_free()
	await process_frame
	var st2 := _new_storage()
	r = await st2.get_value("persist_me", null)
	_check(r.ok and r.data is Dictionary and int(r.data["v"]) == 7, "value survives a new instance (file-backed)")
	r = await st2.delete_key("persist_me")
	r = await st2.get_value("persist_me", "gone")
	_check(r.data == "gone", "delete_key removes value")
	st2.queue_free()
	await process_frame


func _test_auto_save() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STORE_FILE))
	var st := _new_storage()
	var calls := [0]
	var unsub: Callable = st.on_auto_save(func(_reason: String) -> Dictionary:
		calls[0] += 1
		return {"auto_a": {"n": calls[0]}, "auto_b": [calls[0]]}
	, {"intervalMs": 1000})
	_check(unsub.is_valid(), "on_auto_save returns an unsubscribe callable")
	st.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var r: Dictionary = await st.get_value("auto_a", null)
	_check(calls[0] == 1 and r.data is Dictionary and int(r.data["n"]) == 1, "app pause flushes dictionary payload")
	await create_timer(1.25).timeout
	_check(calls[0] >= 2, "interval timer fires (intervalMs=1000)")
	var single_calls := [0]
	st.on_auto_save(func(_reason: String) -> Variant:
		single_calls[0] += 1
		return [1, 2, 3]
	, {"key": "single", "intervalMs": 0})
	st.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	r = await st.get_value("single", null)
	_check(r.data is Array and r.data.size() == 3, "options.key stores single value on close")
	unsub.call()
	var before: int = calls[0]
	st.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(calls[0] == before, "unsubscribe stops callbacks")
	st.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STORE_FILE))


func _test_export_sink() -> void:
	var bytes := PackedByteArray([77, 84, 104, 100])
	var res := ExportSink.save_bytes(bytes, "unit_test.mid", "audio/midi", "test_exports")
	_check(res.ok, "save_bytes ok on desktop")
	_check(FileAccess.file_exists(str(res.path)), "file exists at returned path")
	_check(FileAccess.get_file_as_bytes(str(res.path)) == bytes, "bytes match")
	_check(res.location == "user", "desktop location is user://")
	_check(ExportSink.describe_location({"path": "/storage/emulated/0/Download/Syntholiloquy/stem_exports/a.wav"}) == "Download/Syntholiloquy/stem_exports", "describe_location shortens Android paths")
	var empty := ExportSink.save_bytes(PackedByteArray(), "x.wav", "audio/wav", "test_exports")
	_check(not empty.ok, "rejects empty payload")
	DirAccess.remove_absolute(str(res.path))


func _test_telemetry() -> void:
	var tel: Node = root.get_node_or_null("AppTelemetry")
	if tel == null:
		tel = load("res://app/telemetry.gd").new()
		tel.name = "AppTelemetry"
		root.add_child(tel)
		await process_frame
	var n0: int = tel.get_recent_events().size()
	tel.track("unit_test", {"k": 1})
	var evs: Array = tel.get_recent_events()
	_check(evs.size() == mini(n0 + 1, 120), "track appends to ring buffer")
	var last: Dictionary = evs[evs.size() - 1]
	_check(last.name == "unit_test" and last.schema == 1 and str(last.sid).length() == 16, "event shape: name, schema, 16-hex session id")
	var log_text := FileAccess.get_file_as_string("user://telemetry/events.jsonl")
	_check(log_text.contains("\"unit_test\""), "native sink appends JSONL")
	push_error("telemetry_error_tap_probe")
	await process_frame
	await process_frame
	var found := false
	for e in tel.get_recent_events():
		if e.name == "engine_error" and str(e.props.get("msg", "")).contains("telemetry_error_tap_probe"):
			found = true
	_check(found, "Logger tap records engine errors as engine_error events")


func _test_air_cam() -> void:
	var T := AirThereminTracker
	# Camera mode choice: smallest mode >= 160x120, YUV preferred.
	_check(T.pick_native_format([
		{"width": 1920, "height": 1080, "format": "YUV_420_888"},
		{"width": 176, "height": 144, "format": "YUV_420_888"},
		{"width": 320, "height": 240, "format": "YUV_420_888"},
	]) == 2, "camera mode: smallest 64-aligned YUV mode (320x240 over 176x144)")
	_check(T.pick_native_format([
		{"width": 640, "height": 480, "format": "YUV_420_888"},
		{"width": 320, "height": 240, "format": "YUV_420_888"},
	]) == 1, "camera mode: smallest usable YUV mode")
	_check(T.pick_native_format([
		{"width": 640, "height": 480, "format": "RGBA_8888"},
		{"width": 1280, "height": 720, "format": "YUV_420_888"},
	]) == 1, "camera mode: prefers YUV (brightness plane)")
	_check(T.pick_native_format([{"width": 96, "height": 72, "format": "YUV_420_888"}]) == 0, "camera mode: falls back to a tiny mode")
	_check(T.pick_native_format([]) == -1, "camera mode: none listed")

	# Frame -> 24x18 brightness grid: Y plane (R8) with a bright top-left block.
	var y_plane := Image.create(176, 132, false, Image.FORMAT_R8)
	y_plane.fill(Color(0, 0, 0))
	y_plane.fill_rect(Rect2i(0, 0, 44, 33), Color(1, 0, 0))
	var g0 := T.luma_grid_from_image(y_plane, true, 0.0)
	_check(g0.size() == T.CAM_W * T.CAM_H, "grid is 24x18")
	_check(g0[0] > 0.9 and g0[T.CAM_W - 1] < 0.1, "Y plane: block stays top-left at 0 deg")
	var g180 := T.luma_grid_from_image(y_plane, true, PI)
	_check(g180[T.CAM_W * T.CAM_H - 1] > 0.9 and g180[0] < 0.1, "180 deg sensor rotation flips the frame")
	_check(T.luma_grid_from_image(y_plane, true, PI / 2.0).size() == T.CAM_W * T.CAM_H, "90 deg rotation keeps 24x18")
	var rgba := Image.create(160, 120, false, Image.FORMAT_RGBA8)
	rgba.fill(Color(1, 1, 1))
	var grgb := T.luma_grid_from_image(rgba, false, 0.0)
	_check(absf(grgb[100] - 1.0) < 0.01, "RGB frame: white reads as full brightness")

	# Motion centroid: a blob appearing top-right of the (unmirrored) frame is
	# the user's left, so with the front-camera mirror pitch goes low.
	var tracker := AirThereminTracker.new()
	root.add_child(tracker)
	var blank := PackedFloat32Array()
	blank.resize(T.CAM_W * T.CAM_H)
	tracker._analyze_luma(blank)
	var moved := blank.duplicate()
	for yy in range(2, 5):
		for xx in range(18, 22):
			moved[yy * T.CAM_W + xx] = 0.9
	tracker._analyze_luma(moved)
	_check(tracker.is_tracking, "motion between frames is tracked")
	_check(tracker.raw_x < 0.25 and tracker.raw_y < 0.3, "centroid mirrored for the front camera (x %.2f, y %.2f)" % [tracker.raw_x, tracker.raw_y])

	# No camera here: turning AIR CAM on must fall back to touch, not hang.
	tracker.is_tracking = false
	tracker.set_enabled(true)
	for i in range(80):
		tracker._process(0.05)
	_check(tracker.using_fallback and tracker.status == AirThereminTracker.Status.FALLBACK_UNAVAILABLE, "no camera: falls back to touch (%s)" % tracker.status_message)
	tracker.set_enabled(false)
	_check(tracker.status == AirThereminTracker.Status.OFF and not CameraServer.monitoring_feeds, "turning off releases the camera server")
	var tel := root.get_node_or_null("AppTelemetry")
	var air_events: Array = []
	if tel != null:
		for ev in tel.get_recent_events():
			if ev.get("name", "") == "air_cam":
				air_events.append(ev)
	_check(not air_events.is_empty() and air_events[-1].get("props", {}).get("source", "") == "native", "air_cam telemetry records the native fallback")
	tracker.queue_free()
	await process_frame


## One 4096-sample loop (= the analyzer's transform length, so it repeats
## seamlessly) of sines sitting exactly on analysis bins near `freqs_hz`.
func _bin_tone(freqs_hz: Array, amp: float) -> AudioStreamWAV:
	var n := 4096
	var bin_hz := AudioServer.get_mix_rate() / float(n)
	var bins: Array[int] = []
	for f in freqs_hz:
		bins.append(int(round(float(f) / bin_hz)))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var v := 0.0
		for b in bins:
			v += sin(TAU * float(b) * float(i) / float(n))
		data.encode_s16(i * 2, int(round(clampf(amp * v, -1.0, 1.0) * 32767.0)))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(AudioServer.get_mix_rate())
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w


## Music for MIC sync: i-iv-v-i in A minor (Am, Dm, Em, Am) over a kick on
## every beat, a clap on 2 and 4 and off-beat hats, at the given tempo.
## A held note (harmonics 1..8 at 1/n), as a synth pad or a sung note sounds.
func _held_note(midi: int, seconds: float) -> AudioStreamWAV:
	var sr := 22050
	var n := int(sr * seconds)
	var f0 := 440.0 * pow(2.0, (float(midi) - 69.0) / 12.0)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / sr
		var v := 0.0
		for h in range(1, 9):
			if f0 * h < sr * 0.45:
				v += sin(TAU * f0 * h * t) / float(h)
		data.encode_s16(i * 2, int(clampf(v * 0.3, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = sr
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w


func _music_loop(bpm: float, seconds: float, level: float = 0.8, transpose: int = 0) -> AudioStreamWAV:
	var sr := 22050
	var n := int(sr * seconds)
	var beat := 60.0 / bpm
	var bar := beat * 4.0
	var prog := [[57, 60, 64, 45], [62, 65, 69, 50], [64, 67, 71, 52], [57, 60, 64, 45]]
	var buf := PackedFloat32Array()
	buf.resize(n)
	var freqs: Array = []
	for chord in prog:
		var f: Array[float] = []
		for m in chord:
			f.append(440.0 * pow(2.0, (float(m + transpose) - 69.0) / 12.0))
		freqs.append(f)
	for i in range(n):
		var t := float(i) / sr
		var v := 0.0
		for f: float in freqs[int(t / bar) % 4]:
			v += 0.10 * sin(TAU * f * t) + 0.03 * sin(TAU * 2.0 * f * t)
		buf[i] = v
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var k := 0
	while k * beat < seconds:
		var st := int(k * beat * sr)
		for j in range(int(0.25 * sr)):
			if st + j >= n:
				break
			var tt := float(j) / sr
			buf[st + j] += 0.9 * sin(TAU * (50.0 * tt + 90.0 * (1.0 - exp(-tt * 30.0)) / 30.0)) * exp(-tt * 9.0)
		if k % 2 == 1:
			for j in range(int(0.12 * sr)):
				if st + j < n:
					buf[st + j] += 0.25 * rng.randf_range(-1.0, 1.0) * exp(-float(j) / sr * 30.0)
		var hs := int((k * beat + beat * 0.5) * sr)
		for j in range(int(0.04 * sr)):
			if hs + j < n:
				buf[hs + j] += 0.10 * rng.randf_range(-1.0, 1.0) * exp(-float(j) / sr * 90.0)
		k += 1
	var peak := 0.0001
	for x in buf:
		peak = maxf(peak, absf(x))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		data.encode_s16(i * 2, int(clampf(buf[i] / peak * level, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = sr
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w


## Runs music through the native MIC path at a frame-rate cap and returns
## {bpm, root, scale, key_changes, fps_ok, badge, lock_s} once tempo (if the
## frame rate allows it) and key have locked, after at least min_s seconds.
func _mic_music_run(mic: MicAudioAnalyzer, music: AudioStreamWAV, fps: int, min_s: float = 12.0, max_s: float = 20.0) -> Dictionary:
	var keys: Array = []
	var cb := func(root: int, sc: int, _c: float) -> void: keys.append([root, sc])
	mic.key_locked.connect(cb)
	Engine.max_fps = fps
	mic._reset_analysis_state()
	mic.enabled = true
	mic._begin_native_capture(music)
	# The headless audio driver does not play in exact real time (its rate
	# differs by machine), and the analyzer measures tempo in real time: report
	# how fast the music actually played.
	var player: AudioStreamPlayer = mic._native_player
	await process_frame
	var u0 := Time.get_ticks_usec()
	var p0 := player.get_playback_position() + AudioServer.get_time_since_last_mix()
	var t0 := Time.get_ticks_msec()
	var lock_s := -1.0
	while Time.get_ticks_msec() - t0 < int(max_s * 1000.0):
		await process_frame
		var tempo_done := mic.detected_bpm > 0.0 or not mic.tempo_frame_rate_ok
		if lock_s < 0.0 and mic.detected_bpm > 0.0:
			lock_s = (Time.get_ticks_msec() - t0) / 1000.0
		if tempo_done and mic.detected_root >= 0 and Time.get_ticks_msec() - t0 > int(min_s * 1000.0):
			break
	var rate := (player.get_playback_position() + AudioServer.get_time_since_last_mix() - p0) / ((Time.get_ticks_usec() - u0) / 1e6)
	Engine.max_fps = 0
	mic.key_locked.disconnect(cb)
	return {"rate": rate, "bpm": mic.detected_bpm, "root": mic.detected_root, "scale": mic.detected_scale, "key_changes": keys.size(),
		"fps_ok": mic.tempo_frame_rate_ok, "badge": mic.get_lock_badge_text(), "lock_s": lock_s}


## Plays [stream, seconds] segments in a row through the native MIC path at
## 60 fps without resetting the analysis; a segment ends early once the key's
## notes equal stop_mask. Returns {root, scale, changes, variety, switch_s}.
func _mic_key_script(mic: MicAudioAnalyzer, segments: Array, stop_mask: int = -1) -> Dictionary:
	var keys: Array = []
	var cb := func(r: int, sc: int, _c: float) -> void: keys.append([r, sc])
	mic.key_locked.connect(cb)
	Engine.max_fps = 60
	mic._reset_analysis_state()
	mic.enabled = true
	var switch_s := -1.0
	for seg: Array in segments:
		mic._begin_native_capture(seg[0])
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < int(float(seg[1]) * 1000.0):
			await process_frame
			if stop_mask >= 0 and seg == segments.back() and mic.detected_root >= 0 and MicAudioAnalyzer.scale_pitch_mask(mic.detected_root, mic.detected_scale) == stop_mask and mic.detected_scale <= SynthPresets.ScaleMode.MAJOR and mic._tonic_streak == 0 and Time.get_ticks_msec() - t0 > 20000:
				switch_s = (Time.get_ticks_msec() - t0) / 1000.0
				break
	Engine.max_fps = 0
	mic.key_locked.disconnect(cb)
	return {"root": mic.detected_root, "scale": mic.detected_scale, "changes": keys.size(), "variety": mic.pitch_variety, "switch_s": switch_s}


func _key_name(r: Dictionary) -> String:
	if int(r.root) < 0:
		return "no key"
	return "%s %s" % [SynthPresets.NOTE_NAMES[int(r.root)], SynthPresets.SCALE_NAMES[int(r.scale)]]


func _test_mic_sync() -> void:
	var M := MicAudioAnalyzer
	_check(ProjectSettings.get_setting_with_override_and_custom_features("audio/driver/enable_input", PackedStringArray(["android"])) == true, "project: audio input enabled for Android")
	_check(not bool(ProjectSettings.get_setting_with_override("audio/driver/enable_input")), "project: audio input stays off elsewhere (web keeps getUserMedia)")

	var mic: MicAudioAnalyzer = M.new()
	root.add_child(mic)
	mic.set_enabled(true)
	_check(not mic.enabled and mic.status == M.Status.UNAVAILABLE, "desktop build without input: MIC reports unavailable instead of hanging")

	# Calibration: one bin-centred sine through the real muted analysis bus.
	var bin_hz := AudioServer.get_mix_rate() / float(M.FFT_SIZE)
	var a5 := int(round(880.0 / bin_hz))
	mic.enabled = true
	mic._begin_native_capture(_bin_tone([880.0], 0.5))
	var bus := AudioServer.get_bus_index(M.NATIVE_BUS_NAME)
	_check(bus >= 0 and AudioServer.is_bus_mute(bus), "analysis bus exists and is muted (mic never audible)")
	await create_timer(1.5).timeout
	var k := a5 - mic._min_bin
	# AnalyserNode scale for a bin-centred sine, amplitude 0.5: 20*log10(0.21*0.5) dB on -85..-15.
	var expect := (20.0 * log(0.21 * 0.5) / log(10.0) - M.WEB_MIN_DB) / (M.WEB_MAX_DB - M.WEB_MIN_DB)
	var got: float = mic._frame_mags[k]
	_check(absf(got - expect) < 0.03, "calibrated to the browser analyser scale (%.3f vs %.3f)" % [got, expect])
	var far := int(round(2400.0 / bin_hz)) - mic._min_bin
	_check(mic._frame_mags[far] < 0.1, "no energy far from the tone (%.3f at 2.4 kHz)" % mic._frame_mags[far])

	# Music-like input: an A major voicing with octave doubling (A dominant).
	mic._reset_analysis_state()
	mic._begin_native_capture(_bin_tone([220.0, 440.0, 880.0, 1760.0, 330.0, 660.0, 554.4], 0.1))
	await create_timer(2.5).timeout
	_check(mic.is_listening() and mic.has_signal and mic.mic_level > 0.05, "chord through native path reads as signal (level %.2f, %s)" % [mic.mic_level, mic.get_lock_badge_text()])
	var best := 0
	for p in range(12):
		if mic._chroma_accum[p] > mic._chroma_accum[best]:
			best = p
	_check(best == 9, "chromagram peaks on A (pitch class %d)" % best)
	var tel := root.get_node_or_null("AppTelemetry")
	var saw_listen := false
	if tel != null:
		for ev: Dictionary in tel.get_recent_events():
			if ev.get("name") == "mic_sync" and (ev.get("props", {}) as Dictionary).get("source") == "native":
				saw_listen = true
	_check(saw_listen, "mic_sync telemetry: native listening event")

	# Music: tempo and key lock at a phone's 60 fps and a slow 20 fps; at 9 fps
	# (software rendering) tempo is withheld rather than wrong, key still locks.
	var a_minor := M.scale_pitch_mask(9, SynthPresets.ScaleMode.MINOR)
	for track: Array in [[124.0, 60], [97.0, 20], [140.0, 60], [124.0, 9]]:
		var bpm: float = track[0]
		var fps: int = track[1]
		var r := await _mic_music_run(mic, _music_loop(bpm, 24.0), fps, 12.0 if fps >= 15 else 8.0)
		var tag := "%d BPM track at %d fps" % [int(bpm), fps]
		var played := bpm * float(r.rate)
		if fps >= 15:
			_check(absf(float(r.rate) - 1.0) < 0.05 and absf(float(r.bpm) - played) <= 2.0, "MIC tempo, %s: %.0f BPM for %.1f as played (audio clock x%.3f; locked after %.1f s)" % [tag, float(r.bpm), played, float(r.rate), float(r.lock_s)])
		else:
			_check(float(r.bpm) == 0.0 and not bool(r.fps_ok) and String(r.badge).contains("15+ FPS"), "MIC tempo, %s: withheld, says so (%s)" % [tag, r.badge])
		_check(int(r.root) == 9 and int(r.scale) == SynthPresets.ScaleMode.MINOR, "MIC key, %s: %s (an A minor song)" % [tag, _key_name(r)])
		_check(int(r.key_changes) <= 1, "MIC key, %s: holds steady (%d key change%s)" % [tag, int(r.key_changes), "" if int(r.key_changes) == 1 else "s"])

	# Key means the song's key, not the note playing now.
	var held := await _mic_key_script(mic, [[_held_note(62, 10.0), 9.0]])
	_check(int(held.root) < 0, "MIC key: one held note (D) is not a key (no lock; pitch variety %.1f)" % float(held.variety))
	var stay := await _mic_key_script(mic, [[_music_loop(124.0, 24.0), 14.0], [_held_note(62, 12.0), 10.0]])
	_check(int(stay.root) == 9 and int(stay.changes) == 1, "MIC key: A minor song, then a held D for 10 s: stays %s (%d key change%s)" % [_key_name(stay), int(stay.changes), "" if int(stay.changes) == 1 else "s"])
	var d_minor := M.scale_pitch_mask(2, SynthPresets.ScaleMode.MINOR)
	var moved := await _mic_key_script(mic, [[_music_loop(124.0, 24.0), 14.0], [_music_loop(124.0, 24.0, 0.8, 5), 45.0]], d_minor)
	var plain_d := (int(moved.root) == 2 and int(moved.scale) == SynthPresets.ScaleMode.MINOR) or (int(moved.root) == 5 and int(moved.scale) == SynthPresets.ScaleMode.MAJOR)
	_check(plain_d and int(moved.changes) <= 3, "MIC key: song moves from A minor to D minor: follows to %s (%d key changes)" % [_key_name(moved), int(moved.changes)])

	# Digital silence (dead capture / OS privacy toggle) gives up after NATIVE_NO_INPUT_WAIT.
	mic._begin_native_capture(_bin_tone([880.0], 0.0))
	await create_timer(M.NATIVE_NO_INPUT_WAIT + 1.0).timeout
	_check(not mic.enabled and mic.status == M.Status.UNAVAILABLE, "silent input falls back with a clear message")
	_check(mic.get_node_or_null("NativeMicPlayer") == null or mic.get_node("NativeMicPlayer").is_queued_for_deletion(), "capture player released after fallback")

	# Turning MIC off releases the capture.
	mic.enabled = true
	mic._begin_native_capture(_bin_tone([880.0], 0.5))
	await create_timer(0.3).timeout
	mic.set_enabled(false)
	_check(mic.status == M.Status.OFF and not mic._native_active, "MIC off stops native capture")
	mic.queue_free()
	await process_frame


## Minimal HTTP/1.1 server on 127.0.0.1 that answers queued responses, so the
## real HTTPRequest path (headers, body, retries) runs without the network.
class _FakeHttp extends RefCounted:
	var server := TCPServer.new()
	var port := 0
	var responses: Array = []
	var requests: Array[String] = []
	var _conns: Array[StreamPeerTCP] = []
	var _bufs := {}

	func start() -> bool:
		for p in range(18730, 18790):
			if server.listen(p, "127.0.0.1") == OK:
				port = p
				return true
		return false

	func poll() -> void:
		while server.is_connection_available():
			_conns.append(server.take_connection())
		for c: StreamPeerTCP in _conns.duplicate():
			c.poll()
			if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				_conns.erase(c)
				continue
			var n := c.get_available_bytes()
			if n <= 0:
				continue
			var id := c.get_instance_id()
			var buf: String = str(_bufs.get(id, "")) + c.get_utf8_string(n)
			_bufs[id] = buf
			var hdr_end := buf.find("\r\n\r\n")
			if hdr_end < 0:
				continue
			var clen := 0
			for line in buf.substr(0, hdr_end).split("\r\n"):
				if line.to_lower().begins_with("content-length:"):
					clen = int(line.get_slice(":", 1).strip_edges())
			if buf.length() - hdr_end - 4 < clen:
				continue
			requests.append(buf)
			var r: Array = responses.pop_front() if not responses.is_empty() else [500, "text/plain", "no response queued"]
			var body := str(r[2]).to_utf8_buffer()
			var head := "HTTP/1.1 %d X\r\nContent-Type: %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [int(r[0]), str(r[1]), body.size()]
			c.put_data(head.to_utf8_buffer())
			c.put_data(body)
			c.disconnect_from_host()
			_conns.erase(c)
			_bufs.erase(id)

	func stop() -> void:
		for c in _conns:
			c.disconnect_from_host()
		server.stop()


func _ask_and_wait(client: AiPatchClient, fake: _FakeHttp, prompt: String, state: Dictionary) -> Dictionary:
	var box: Array = []
	var cb := func(res: Dictionary) -> void: box.append(res)
	client.request_finished.connect(cb)
	var started := client.ask(prompt, state)
	var t0 := Time.get_ticks_msec()
	while started and box.is_empty() and Time.get_ticks_msec() - t0 < 15000:
		fake.poll()
		await process_frame
	client.request_finished.disconnect(cb)
	return box[0] if not box.is_empty() else {"ok": false, "error_kind": "test_timeout"}


func _test_ai_client() -> void:
	var C := AiPatchClient
	# Response parsing.
	var ok_body := JSON.stringify({"ok": true, "say": "Dark bass.", "model": "m", "request_id": "r1",
		"commands": [{"action": "setParams", "params": {"bpm": 131, "waveform": "SAW"}}]}).to_utf8_buffer()
	var p_ok := C.parse_response(HTTPRequest.RESULT_SUCCESS, 200, ok_body)
	_check(p_ok.ok and p_ok.say == "Dark bass." and (p_ok.commands as Array).size() == 1, "parse: success carries say + commands")
	var p_wake := C.parse_response(HTTPRequest.RESULT_SUCCESS, 503, "<html>Space is starting</html>".to_utf8_buffer())
	_check(not p_wake.ok and p_wake.error_kind == "waking" and p_wake.retryable, "parse: a booting Space's HTML 503 is retried")
	var p_lim := C.parse_response(HTTPRequest.RESULT_SUCCESS, 429, JSON.stringify({"ok": false, "error": {"kind": "rate_limited", "message": "Too many requests"}}).to_utf8_buffer())
	_check(not p_lim.ok and p_lim.error_kind == "rate_limited" and p_lim.message == "Too many requests" and not p_lim.retryable, "parse: service errors pass their kind and message through")
	var p_empty := C.parse_response(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"ok": true, "commands": []}).to_utf8_buffer())
	_check(not p_empty.ok, "parse: an empty command list is not a success")
	_check(C.parse_response(HTTPRequest.RESULT_TIMEOUT, 0, PackedByteArray()).error_kind == "timeout", "parse: timeout")
	_check(str(ProjectSettings.get_setting(C.SETTING)) == C.DEFAULT_ENDPOINT, "project: AI endpoint setting points at the AI Space")

	# Real HTTPRequest against a local fake service: wake-up retry, then success.
	var fake := _FakeHttp.new()
	if not fake.start():
		_check(false, "fake AI service could not listen on localhost")
		return
	var client: AiPatchClient = C.new()
	root.add_child(client)
	client.endpoint = "http://127.0.0.1:%d/v1/patch" % fake.port
	client.retry_delay_s = 0.1
	fake.responses = [[503, "text/html", "<html>Space is starting</html>"], [200, "application/json", ok_body.get_string_from_utf8()]]
	var res := await _ask_and_wait(client, fake, "dark rolling bass", {"bpm": 118})
	_check(res.get("ok", false) and int(res.get("attempts", 0)) == 2, "client: retries a waking service, then succeeds (%s)" % str(res.get("error_kind", "ok")))
	var req: String = fake.requests[-1] if not fake.requests.is_empty() else ""
	var req_body: Variant = JSON.parse_string(req.substr(req.find("\r\n\r\n") + 4))
	_check(req.begins_with("POST /v1/patch") and req_body is Dictionary and req_body.prompt == "dark rolling bass" and int((req_body.state as Dictionary).bpm) == 118
		and (req_body.client as Dictionary).version == ProjectSettings.get_setting("application/config/version"), "client: posts prompt, state and app version as JSON")
	_check(req.to_lower().contains("content-type: application/json"), "client: JSON content type")
	_check(not client.ask("", {}), "client: empty prompt is refused")

	fake.responses = [[429, "application/json", JSON.stringify({"ok": false, "error": {"kind": "rate_limited", "message": "Too many requests"}})]]
	var lim := await _ask_and_wait(client, fake, "pad", {})
	_check(not lim.get("ok", true) and lim.get("error_kind") == "rate_limited" and int(lim.get("attempts", 0)) == 1, "client: rate limit is reported, not retried")

	var tel := root.get_node_or_null("AppTelemetry")
	var ai_events: Array = []
	if tel != null:
		for ev: Dictionary in tel.get_recent_events():
			if ev.get("name") == "ai_request":
				ai_events.append(ev)
	_check(ai_events.size() >= 2 and bool((ai_events[0].props as Dictionary).ok) and not JSON.stringify(ai_events).contains("rolling bass"), "telemetry: ai_request events without the request text")
	client.queue_free()
	fake.stop()

	# The proxy builds its prompt from a copy of the schema: it must match the app.
	var bridge := LlmBridge.new()
	var live := JSON.stringify(bridge.get_schema(), "  ", false) + "\n"
	bridge.free()
	var on_disk := FileAccess.get_file_as_string("res://deploy/ai-proxy/schema.json")
	_check(live == on_disk, "AI proxy schema.json matches LlmBridge.get_schema() (re-run tools/ai/export_schema.gd)")
	await process_frame


func _test_main_scene() -> void:
	var counter := _ErrorCounter.new()
	OS.add_logger(counter)
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in range(300):
		await process_frame
	OS.remove_logger(counter)
	_check(counter.errors.is_empty(), "no errors while running main scene" + ("" if counter.errors.is_empty() else ": " + "; ".join(counter.errors.slice(0, 5))))
	var synth := scene.get_node_or_null("SynthEngine")
	_check(synth != null and synth.get_audio_health().playing, "synth audio generator is playing")
	var bridge := scene.get_node_or_null("LlmBridge") as LlmBridge
	_check(bridge != null and bridge.get_llm_system_prompt().contains("window.SyntholiloquyLLM.executeCommand"), "AI bridge: system prompt names window.SyntholiloquyLLM")
	_check(bridge != null and bridge.get_schema().get("name") == "SyntholiloquyLLM" and (bridge.get_schema().get("aliases", []) as Array).has("NeonWaveLLM"), "AI bridge: schema name + NeonWaveLLM alias")
	var st_resp: Dictionary = bridge.execute_command({"action": "getState"}) if bridge != null else {}
	_check(bool(st_resp.get("ok", false)) and st_resp.get("result") is Dictionary, "AI bridge: getState answers")
	# ASK AI result → modal applies it through the bridge and shows it.
	var modal: LlmBridgeModal = null
	for child in scene.get_children():
		if child is LlmBridgeModal:
			modal = child
	_check(modal != null and modal.get_node_or_null("AiPatchClient") is AiPatchClient, "AI BRIDGE modal owns the ASK AI client")
	if modal != null and bridge != null:
		modal._on_ai_finished({"ok": true, "say": "Test patch.", "ms": 1200, "commands": [
			{"action": "setParams", "params": {"bpm": 131.0, "waveform": "SQR", "filter_cutoff": 0.27}},
			{"action": "triggerChord", "notes": ["A2", "E3", "A3"], "duration_ms": 300, "velocity": 0.6, "strum_ms": 10}]})
		var st2 := bridge.get_state()
		_check(is_equal_approx(float(st2.bpm), 131.0) and str((st2.osc as Dictionary).waveform) == "SQR" and is_equal_approx(float((st2.filter as Dictionary).cutoff), 0.27), "ASK AI result is applied to the synth")
		_check(modal._result_label.text.begins_with("AI: Test patch.") and modal._editor.text.contains("\"bpm\": 131"), "ASK AI shows what it applied")
		modal._on_ai_finished({"ok": false, "error_kind": "upstream_auth", "message": "The AI service's inference token was rejected"})
		_check(modal._result_label.text.contains("token was rejected"), "ASK AI shows service errors")
	scene.queue_free()
	await process_frame
	# Let the audio thread drop the generators' playbacks before the process exits.
	await create_timer(0.25).timeout


# ---------------------------------------------------------------- touch text entry

func _center_of(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size * 0.5)


# A finger tap as the engine delivers it: the touch, then the mouse events it
# emulates from that touch (device -1).
func _finger(pos: Vector2, pressed: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = pos
	t.pressed = pressed
	root.push_input(t, true)
	var mb := InputEventMouseButton.new()
	mb.device = InputEvent.DEVICE_ID_EMULATION
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.position = pos
	mb.global_position = pos
	mb.pressed = pressed
	mb.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(mb, true)


func _tap(pos: Vector2) -> void:
	_finger(pos, true)
	await process_frame
	_finger(pos, false)
	await process_frame
	await process_frame


func _mouse_click(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	mm.relative = Vector2(3, 0)
	root.push_input(mm, true)
	for pressed in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.position = pos
		mb.global_position = pos
		mb.pressed = pressed
		mb.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(mb, true)
		await process_frame


func _key(keycode: Key, unicode: int = 0) -> void:
	for pressed in [true, false]:
		var k := InputEventKey.new()
		k.keycode = keycode
		k.physical_keycode = keycode
		k.unicode = unicode
		k.pressed = pressed
		root.push_input(k, true)


# One key per frame, as a person types (LineEdit batches text_changed per frame).
func _type(text: String) -> void:
	for i in text.length():
		_key(KEY_NONE, text.unicode_at(i))
		await process_frame


func _test_touch_text_entry() -> void:
	var counter := _ErrorCounter.new()
	OS.add_logger(counter)
	var tte: Node = root.get_node_or_null("TouchTextEntry")
	if tte == null:
		tte = load("res://app/touch_text_entry.gd").new()
		tte.name = "TouchTextEntry"
		root.add_child(tte)
		await process_frame
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in range(30):
		await process_frame
	var mood := scene.get("_mood_input") as LineEdit
	_check(mood != null and mood.is_visible_in_tree(), "MOOD field is on screen")
	if mood == null:
		OS.remove_logger(counter)
		return
	var changes := [0]
	var submits: Array[String] = []
	mood.text_changed.connect(func(_t: String) -> void: changes[0] += 1)
	mood.text_submitted.connect(func(t: String) -> void: submits.append(t))
	mood.text = ""
	var tone_before := str(scene.get("_mood_label_text"))

	# A finger tap opens the sheet; the canvas field never takes focus.
	await _tap(_center_of(mood))
	await process_frame
	_check(tte.is_open() and tte.get_active() == mood and tte.get_backend() == "native", "tap on MOOD opens the entry sheet for it")
	_check(tte.touch_mode and mood.focus_mode == Control.FOCUS_NONE and not mood.has_focus(), "touch: the canvas field does not take keyboard focus")
	_check(tte._line.has_focus() and tte._title.text == "MOOD" and tte._done_btn.text == "MORPH", "sheet field has focus, titled MOOD, action MORPH")
	var sheet_rect: Rect2 = tte._panel.get_global_rect()
	_check(sheet_rect.position.y <= 1.0 and sheet_rect.size.x >= root.get_visible_rect().size.x - 1.0, "sheet spans the top of the screen (above an on-screen keyboard)")

	# What is typed reaches the field live.
	await _type("dreamy rain")
	_check(mood.text == "dreamy rain" and changes[0] >= 11, "typed text is mirrored into MOOD live (text_changed per keystroke)")
	# Enter commits: MOOD morphs, as if Enter was pressed in the field.
	_key(KEY_ENTER)
	await process_frame
	_check(not tte.is_open() and not tte._layer.visible and not tte._line.has_focus(), "Enter closes the sheet and drops the keyboard")
	_check(submits == ["dreamy rain"] and str(scene.get("_mood_label_text")) != tone_before, "Enter submits MOOD: the morph runs")

	# ✕ / Escape restores the original text.
	await _tap(_center_of(mood))
	_check(tte.is_open() and tte.sheet_text() == "dreamy rain", "reopening shows the field's current text")
	await _type(" x")
	_check(mood.text == "dreamy rain x", "edit mirrored")
	_key(KEY_ESCAPE)
	await process_frame
	_check(not tte.is_open() and mood.text == "dreamy rain" and submits.size() == 1, "Escape cancels: original text back, nothing submitted")

	# Tapping outside keeps the text without submitting.
	await _tap(_center_of(mood))
	await _type("!")
	await _tap(Vector2(root.get_visible_rect().size.x * 0.5, root.get_visible_rect().size.y - 12.0))
	_check(not tte.is_open() and mood.text == "dreamy rain!" and submits.size() == 1, "tap outside keeps the text, does not submit")

	# The field's own clear button still clears on touch.
	var right_edge := mood.get_global_transform_with_canvas() * Vector2(mood.size.x - 6.0, mood.size.y * 0.5)
	await _tap(right_edge)
	_check(mood.text.is_empty() and not tte.is_open(), "touch on the field's × clears it (no sheet)")

	# A finger dragging across the field (scrolling past it) does not open it.
	var c0 := _center_of(mood)
	_finger(c0, true)
	await process_frame
	_finger(c0 + Vector2(120, 0), false)
	await process_frame
	await process_frame
	_check(not tte.is_open(), "a drag across the field does not open the sheet")

	# Programmatic focus while touch: the sheet, not the canvas field.
	tte.focus_field(mood)
	await process_frame
	_check(tte.is_open() and tte.get_active() == mood and not mood.has_focus(), "focus_field() on touch opens the sheet")
	tte.finish("close")

	# Multi-line fields (the AI JSON editor) get a multi-line sheet.
	var te := TextEdit.new()
	te.size = Vector2(300, 120)
	te.position = Vector2(200, 200)
	var te_changes := [0]
	te.text_changed.connect(func() -> void: te_changes[0] += 1)
	root.add_child(te)
	await process_frame
	await _tap(_center_of(te))
	_check(tte.is_open() and tte._area.visible and not tte._line.visible, "TextEdit opens a multi-line sheet")
	await _type("ab")
	_check(te.text == "ab" and te_changes[0] >= 1, "multi-line text mirrored with text_changed")
	tte.finish("commit")
	te.queue_free()
	await process_frame

	# A real mouse switches back: fields focus and type as before, no sheet.
	await _mouse_click(_center_of(mood))
	await process_frame
	_check(not tte.touch_mode and mood.focus_mode == Control.FOCUS_ALL, "mouse use restores normal focus on text fields")
	_check(mood.has_focus() and not tte.is_open(), "mouse click focuses MOOD directly (no sheet)")
	await _type("ok")
	_check(mood.text == "ok", "hardware keyboard types into the focused field")
	mood.release_focus()

	var tel: Node = root.get_node_or_null("AppTelemetry")
	var seen := {}
	if tel != null:
		for e in tel.get_recent_events():
			if e.name == "text_entry":
				seen[str(e.props.action)] = e.props
	_check(seen.has("open") and seen.has("commit") and seen.has("cancel") and seen.has("close"), "telemetry: text_entry open/commit/cancel/close")
	_check(not seen.has("commit") or (int(seen.commit.chars) >= 0 and not (seen.commit as Dictionary).has("text")), "telemetry carries a length, never the text")

	OS.remove_logger(counter)
	_check(counter.errors.is_empty(), "no errors during touch text entry" + ("" if counter.errors.is_empty() else ": " + "; ".join(counter.errors.slice(0, 5))))
	scene.queue_free()
	await process_frame
	await create_timer(0.25).timeout
