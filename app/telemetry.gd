extends Node
## AppTelemetry: privacy-first runtime telemetry for Syntholiloquy.
##
## Records (schema 1):
##   session_start  app version, platform, engine, renderer, screen/window size,
##                  touch support, UI language, audio mix rate + output latency
##   health         every 15 s: fps, process ms, static memory, and for each audio
##                  engine the generator underruns since the last sample and the
##                  adaptive buffer lead it settled on
##   engine_error   errors/warnings raised by the engine or scripts (rate-limited)
##   file_exported, app_paused, app_resumed, session_end
##   text_entry     (app/touch_text_entry.gd) open/commit/close/cancel, field,
##                  backend, character count; never the text
## Never recorded: audio, performances, presets, names, or any stable identifier.
## The session id is random per launch.
##
## Sinks:
##   Web:    forwarded to the page host (window.syntholiloquyHost.telemetry). The
##           page keeps a ring buffer (window.syntholiloquy.diagnostics()) and only
##           sends it off-device if an endpoint is configured in the page AND the
##           browser does not signal Do-Not-Track / Global Privacy Control.
##   Native: appended to user://telemetry/events.jsonl (rotated at 256 KB, one
##           backup). Native builds never send telemetry over the network.
## Disable entirely with the user argument `--no-telemetry`
## (godot -- --no-telemetry) or by setting `enabled = false`.

const SCHEMA := 1
const SAMPLE_INTERVAL_SEC := 15.0
const RING_SIZE := 120
const MAX_ERRORS_PER_SESSION := 40
const LOG_DIR := "user://telemetry"
const LOG_PATH := "user://telemetry/events.jsonl"
const MAX_LOG_BYTES := 256 * 1024
const HOST_GLOBAL := "syntholiloquyHost"

var enabled := true
var session_id := ""

var _start_ms := 0
var _ring: Array[Dictionary] = []
var _sample_accum := 0.0
var _prev_skips: Dictionary = {}
var _host: JavaScriptObject
var _host_checked := false
var _error_tap: _ErrorTap
var _errors_reported := 0


## Thread-safe error interceptor: the engine may log from any thread, so the
## logger only queues compact records; the main thread drains them.
class _ErrorTap extends Logger:
	var _mutex := Mutex.new()
	var _pending: Array[Dictionary] = []
	var dropped := 0

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var msg := rationale if not rationale.is_empty() else code
		_mutex.lock()
		if _pending.size() < 16:
			_pending.append({
				"type": ["error", "warning", "script", "shader"][clampi(error_type, 0, 3)],
				"where": "%s:%d" % [file.get_file(), line],
				"fn": function.left(64),
				"msg": msg.left(200),
			})
		else:
			dropped += 1
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func drain() -> Array[Dictionary]:
		_mutex.lock()
		var out := _pending.duplicate()
		_pending.clear()
		_mutex.unlock()
		return out


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if "--no-telemetry" in OS.get_cmdline_user_args():
		enabled = false
	_start_ms = Time.get_ticks_msec()
	session_id = _random_id()
	if not enabled:
		return
	_error_tap = _ErrorTap.new()
	OS.add_logger(_error_tap)
	# Defer so the main scene (and its audio engines) exist for the first sample.
	call_deferred("_emit_session_start")


func _exit_tree() -> void:
	if _error_tap != null:
		OS.remove_logger(_error_tap)
		_error_tap = null


func _notification(what: int) -> void:
	if not enabled:
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			track("app_paused", {})
		NOTIFICATION_APPLICATION_RESUMED:
			track("app_resumed", {})
		NOTIFICATION_WM_CLOSE_REQUEST:
			track("session_end", {"duration_s": int((Time.get_ticks_msec() - _start_ms) / 1000)})


func _process(delta: float) -> void:
	if not enabled:
		return
	if _error_tap != null:
		for rec in _error_tap.drain():
			if _errors_reported >= MAX_ERRORS_PER_SESSION:
				break
			_errors_reported += 1
			track("engine_error", rec)
	_sample_accum += delta
	if _sample_accum >= SAMPLE_INTERVAL_SEC:
		_sample_accum = 0.0
		track("health", _health_snapshot())


## Records an app event. `props` must be JSON-serialisable and free of
## personal data.
func track(event_name: String, props: Dictionary = {}) -> void:
	if not enabled:
		return
	var ev := {
		"schema": SCHEMA,
		"sid": session_id,
		"t_ms": Time.get_ticks_msec() - _start_ms,
		"name": event_name,
		"props": props,
	}
	_ring.append(ev)
	if _ring.size() > RING_SIZE:
		_ring.pop_front()
	_sink(ev)


## Most recent events (newest last), for diagnostics screens and tests.
func get_recent_events() -> Array[Dictionary]:
	return _ring.duplicate()


func _emit_session_start() -> void:
	var screen := DisplayServer.screen_get_size()
	var win := DisplayServer.window_get_size()
	track("session_start", {
		"app_version": str(ProjectSettings.get_setting("application/config/version", "0")),
		"platform": OS.get_name(),
		"web_mobile": OS.has_feature("web_android") or OS.has_feature("web_ios"),
		"engine": Engine.get_version_info().get("string", ""),
		"renderer": RenderingServer.get_current_rendering_method(),
		"gpu": RenderingServer.get_video_adapter_name().left(80),
		"screen": [screen.x, screen.y],
		"window": [win.x, win.y],
		"touch": DisplayServer.is_touchscreen_available(),
		"lang": OS.get_locale_language(),
		"mix_rate": int(AudioServer.get_mix_rate()),
		"output_latency_ms": int(round(AudioServer.get_output_latency() * 1000.0)),
	})


func _health_snapshot() -> Dictionary:
	var snap := {
		"fps": int(Engine.get_frames_per_second()),
		"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		"mem_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
	}
	var scene := get_tree().current_scene
	if scene != null:
		for engine_name: String in ["SynthEngine", "BeatEngine"]:
			var eng := scene.get_node_or_null(engine_name)
			if eng == null or not eng.has_method("get_audio_health"):
				continue
			var h: Dictionary = eng.get_audio_health()
			var skips := int(h.get("skips", 0))
			var key := engine_name.to_snake_case()
			snap[key] = {
				"underruns": maxi(skips - int(_prev_skips.get(key, 0)), 0),
				"lead_ms": int(h.get("lead_ms", 0)),
				"playing": bool(h.get("playing", false)),
			}
			_prev_skips[key] = skips
	if _error_tap != null and _error_tap.dropped > 0:
		snap["errors_dropped"] = _error_tap.dropped
	return snap


func _sink(ev: Dictionary) -> void:
	var line := JSON.stringify(ev)
	if OS.has_feature("web"):
		var host := _get_host()
		if host != null:
			host.telemetry(line)
		return
	_append_native(line)


func _append_native(line: String) -> void:
	DirAccess.make_dir_recursive_absolute(LOG_DIR)
	if FileAccess.file_exists(LOG_PATH):
		var probe := FileAccess.open(LOG_PATH, FileAccess.READ)
		var size := probe.get_length() if probe != null else 0
		if probe != null:
			probe.close()
		if size > MAX_LOG_BYTES:
			DirAccess.rename_absolute(LOG_PATH, LOG_PATH + ".1")
	var f: FileAccess
	if FileAccess.file_exists(LOG_PATH):
		f = FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
		if f != null:
			f.seek_end()
	else:
		f = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_line(line)
	f.close()


func _get_host() -> JavaScriptObject:
	if _host_checked:
		return _host
	_host_checked = true
	_host = JavaScriptBridge.get_interface(HOST_GLOBAL)
	return _host


func _random_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(8)
	return bytes.hex_encode()
