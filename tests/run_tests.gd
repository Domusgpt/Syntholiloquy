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
	print("== main scene smoke (300 frames, no engine/script errors) ==")
	await _test_main_scene()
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
	scene.queue_free()
	await process_frame
