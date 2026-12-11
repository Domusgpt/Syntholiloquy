extends Node
## Persistent per-player JSON storage (synced into games by Pillowfort).
##
## Registered as the `PillowfortStorage` autoload singleton. Survives reloads,
## browser restarts, and game updates. Direct `user://` files live in memory
## only in the sandboxed web player and reset on reload.
## Limits: <= 64 KB JSON per key, up to 64 keys, <= 256 KB total per player.
##
## Every async method returns a Dictionary:
##   `{ "ok": true, "data": <Variant>, "error": "" }` on success, or
##   `{ "ok": false, "data": null, "error": "<message>" }` on failure.
## Outside the browser (such as headless checks), calls safely fall back to
## defaults without crashing.
##
## Syntholiloquy standalone builds: when no host bridge is present (Android,
## desktop, or a web page without the bridge), the same API is served by a
## local JSON store at `user://pillowfort_storage.json` with the same limits and
## the same auto-save contract (interval + app pause/close/blur). The web build's
## own page (platform/web/shell.html) provides the bridge, backed by
## localStorage, so the Pillowfort-hosted and standalone paths share one API.

const _BRIDGE_GLOBAL := "pillowfortGodotBridge"
const _LOCAL_STORE_PATH := "user://pillowfort_storage.json"
const _LOCAL_MAX_VALUE_BYTES := 64 * 1024
const _LOCAL_MAX_KEYS := 64
const _LOCAL_MAX_TOTAL_BYTES := 256 * 1024
const _LOCAL_DEFAULT_INTERVAL_MS := 10000
const _LOCAL_MIN_INTERVAL_MS := 1000

var _bridge: JavaScriptObject
var _bridge_checked := false
var _next_request_id := 1
var _pending_callbacks: Dictionary = {}
var _auto_save_callbacks: Dictionary = {}

# Local (bridge-less) backend state.
var _local_loaded := false
var _local_data: Dictionary = {}
var _local_dirty := false
var _local_next_sub_id := 1
var _local_subs: Dictionary = {}  # sub_id -> {"callback": Callable, "key": String, "timer": Timer}


class _PendingRequest extends RefCounted:
	signal completed(result: Dictionary)
	var done := false
	var result: Dictionary = {}

	func resolve(res: Dictionary) -> void:
		if done:
			return
		done = true
		result = res
		completed.emit(res)


func _exit_tree() -> void:
	var bridge := _get_bridge()
	if bridge != null:
		for sub_id in _auto_save_callbacks.keys():
			bridge.storageUnsubscribeAutoSave(sub_id)
	_auto_save_callbacks.clear()
	_pending_callbacks.clear()
	for sub in _local_subs.values():
		var t: Timer = sub.get("timer")
		if t != null and is_instance_valid(t):
			t.queue_free()
	_local_subs.clear()


func _notification(what: int) -> void:
	# Local backend: flush auto-save subscribers when the app is backgrounded,
	# closed, or loses focus (Android pause / back button, desktop close).
	if _local_subs.is_empty():
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_local_run_auto_save("pause")
		NOTIFICATION_WM_CLOSE_REQUEST:
			_local_run_auto_save("close")
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_local_run_auto_save("back")
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_local_run_auto_save("blur")


## Reads stored JSON for `key`, returning `default_value` in `data` when unset
## (or outside the browser).
func get_value(key: String, default_value: Variant = null) -> Dictionary:
	var bridge := _get_bridge()
	if bridge == null:
		return _local_get(key, default_value)
	return await _call_bridge("get", {"key": key, "defaultValue": default_value})


## Saves JSON-serializable `value` under `key` to host cache + cloud.
func set_value(key: String, value: Variant) -> Dictionary:
	var bridge := _get_bridge()
	if bridge == null:
		return _local_set(key, value)
	return await _call_bridge("set", {"key": key, "value": value})


## Deletes a single stored key.
func delete_key(key: String) -> Dictionary:
	var bridge := _get_bridge()
	if bridge == null:
		return _local_delete(key)
	return await _call_bridge("delete", {"key": key})


## Clears all stored keys for this player and game.
func clear() -> Dictionary:
	var bridge := _get_bridge()
	if bridge == null:
		return _local_clear()
	return await _call_bridge("clear", {})


## Lists stored keys (`data` is an Array of String).
func keys() -> Dictionary:
	var bridge := _get_bridge()
	if bridge == null:
		return _local_keys()
	return await _call_bridge("keys", {})


## Runs `callback(reason: String)` synchronously on tab hide/close, host flush,
## and every `intervalMs` (default 10000, min 1000; 0 disables timer).
## Return a Dictionary of `{ key: value }` entries (or a single value when
## `options["key"]` is set), or `null` to skip saving. Must not `await`.
## Returns a `Callable` that unsubscribes the listener.
func on_auto_save(callback: Callable, options: Dictionary = {}) -> Callable:
	if not callback.is_valid():
		return func() -> void: pass
	var bridge := _get_bridge()
	if bridge == null:
		return _local_subscribe_auto_save(callback, options)
	var js_cb := JavaScriptBridge.create_callback(func(js_args: Array) -> void:
		if not callback.is_valid():
			return
		var raw_reason: Variant = js_args[0] if js_args.size() > 0 else null
		var reason := str(raw_reason) if raw_reason != null else ""
		var payload: Variant = callback.call(reason)
		if payload == null:
			return
		var json := JSON.stringify(payload)
		if js_args.size() > 1 and js_args[1] != null:
			js_args[1].submit(json)
	)
	var sub_id := int(bridge.storageSubscribeAutoSave(JSON.stringify(options), js_cb))
	if sub_id == 0:
		return func() -> void: pass
	_auto_save_callbacks[sub_id] = js_cb
	return func() -> void:
		if not _auto_save_callbacks.has(sub_id):
			return
		_auto_save_callbacks.erase(sub_id)
		var current_bridge := _get_bridge()
		if current_bridge != null:
			current_bridge.storageUnsubscribeAutoSave(sub_id)


func _get_bridge() -> JavaScriptObject:
	if _bridge_checked:
		return _bridge
	_bridge_checked = true
	if OS.has_feature("web"):
		_bridge = JavaScriptBridge.get_interface(_BRIDGE_GLOBAL)
	return _bridge


func _call_bridge(method: String, args: Dictionary) -> Dictionary:
	var bridge := _get_bridge()
	if bridge == null:
		return {"ok": false, "data": null, "error": "Storage bridge unavailable"}
	var req := _PendingRequest.new()
	var req_id := _next_request_id
	_next_request_id += 1
	var cb := JavaScriptBridge.create_callback(func(js_args: Array) -> void:
		_pending_callbacks.erase(req_id)
		var raw_arg: Variant = js_args[0] if js_args.size() > 0 else null
		var raw := str(raw_arg) if raw_arg != null else ""
		req.resolve(_parse_result(raw))
	)
	_pending_callbacks[req_id] = cb
	bridge.storageCall(method, JSON.stringify(args), cb)
	if not req.done:
		await req.completed
	return req.result


func _parse_result(raw: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(raw) if not raw.is_empty() else null
	if parsed is Dictionary:
		return {
			"ok": bool(parsed.get("ok", false)),
			"data": parsed.get("data", null),
			"error": str(parsed.get("error", "")),
		}
	return {"ok": false, "data": null, "error": "Malformed storage bridge response"}


# --- Local (bridge-less) backend -------------------------------------------

func _ok(data: Variant) -> Dictionary:
	return {"ok": true, "data": data, "error": ""}


func _fail(message: String) -> Dictionary:
	return {"ok": false, "data": null, "error": message}


func _local_ensure_loaded() -> void:
	if _local_loaded:
		return
	_local_loaded = true
	_local_data = {}
	if not FileAccess.file_exists(_LOCAL_STORE_PATH):
		return
	var f := FileAccess.open(_LOCAL_STORE_PATH, FileAccess.READ)
	if f == null:
		push_warning("PillowfortStorage: cannot read %s (%s)" % [_LOCAL_STORE_PATH, error_string(FileAccess.get_open_error())])
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_local_data = parsed
	else:
		push_warning("PillowfortStorage: %s is not a JSON object; starting empty" % _LOCAL_STORE_PATH)


func _local_flush() -> bool:
	if not _local_dirty:
		return true
	# Write to a temp file, then swap it in, so a crash mid-write never
	# corrupts the previous good copy.
	var tmp_path := _LOCAL_STORE_PATH + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_warning("PillowfortStorage: cannot write %s (%s)" % [tmp_path, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(JSON.stringify(_local_data))
	f.close()
	var err := DirAccess.rename_absolute(tmp_path, _LOCAL_STORE_PATH)
	if err != OK:
		push_warning("PillowfortStorage: cannot replace %s (%s)" % [_LOCAL_STORE_PATH, error_string(err)])
		return false
	_local_dirty = false
	return true


func _local_total_bytes(exclude_key: String = "") -> int:
	var total := 0
	for k in _local_data.keys():
		if str(k) == exclude_key:
			continue
		total += JSON.stringify(_local_data[k]).to_utf8_buffer().size()
	return total


func _local_get(key: String, default_value: Variant) -> Dictionary:
	_local_ensure_loaded()
	if _local_data.has(key):
		return _ok(_local_data[key])
	return _ok(default_value)


func _local_set(key: String, value: Variant) -> Dictionary:
	_local_ensure_loaded()
	if key.is_empty():
		return _fail("Key must be a non-empty string")
	var json := JSON.stringify(value)
	var size := json.to_utf8_buffer().size()
	if size > _LOCAL_MAX_VALUE_BYTES:
		return _fail("Value for '%s' is %d bytes; limit is %d" % [key, size, _LOCAL_MAX_VALUE_BYTES])
	if not _local_data.has(key) and _local_data.size() >= _LOCAL_MAX_KEYS:
		return _fail("Key limit reached (%d)" % _LOCAL_MAX_KEYS)
	if _local_total_bytes(key) + size > _LOCAL_MAX_TOTAL_BYTES:
		return _fail("Total storage limit reached (%d bytes)" % _LOCAL_MAX_TOTAL_BYTES)
	# Store the JSON round-trip so values read back this session have the same
	# types as values read after a restart (numbers become floats, as on web).
	var stored: Variant = JSON.parse_string(json) if json != "null" else null
	_local_data[key] = stored
	_local_dirty = true
	if not _local_flush():
		return _fail("Could not write local storage")
	return _ok(stored)


func _local_delete(key: String) -> Dictionary:
	_local_ensure_loaded()
	if _local_data.erase(key):
		_local_dirty = true
		if not _local_flush():
			return _fail("Could not write local storage")
	return _ok(null)


func _local_clear() -> Dictionary:
	_local_ensure_loaded()
	_local_data.clear()
	_local_dirty = true
	if not _local_flush():
		return _fail("Could not write local storage")
	return _ok(null)


func _local_keys() -> Dictionary:
	_local_ensure_loaded()
	var out: Array = []
	for k in _local_data.keys():
		out.append(str(k))
	return _ok(out)


func _local_subscribe_auto_save(callback: Callable, options: Dictionary) -> Callable:
	var sub_id := _local_next_sub_id
	_local_next_sub_id += 1
	var interval_ms := int(options.get("intervalMs", _LOCAL_DEFAULT_INTERVAL_MS))
	var timer: Timer = null
	if interval_ms > 0:
		timer = Timer.new()
		timer.wait_time = float(maxi(interval_ms, _LOCAL_MIN_INTERVAL_MS)) / 1000.0
		timer.one_shot = false
		timer.autostart = true
		timer.timeout.connect(func() -> void: _local_run_one(sub_id, "interval"))
		add_child(timer)
	_local_subs[sub_id] = {
		"callback": callback,
		"key": str(options.get("key", "")),
		"timer": timer,
	}
	return func() -> void:
		if not _local_subs.has(sub_id):
			return
		var t: Timer = _local_subs[sub_id].get("timer")
		if t != null and is_instance_valid(t):
			t.queue_free()
		_local_subs.erase(sub_id)


func _local_run_auto_save(reason: String) -> void:
	for sub_id in _local_subs.keys():
		_local_run_one(int(sub_id), reason)


func _local_run_one(sub_id: int, reason: String) -> void:
	if not _local_subs.has(sub_id):
		return
	var sub: Dictionary = _local_subs[sub_id]
	var cb: Callable = sub.get("callback")
	if not cb.is_valid():
		return
	var payload: Variant = cb.call(reason)
	if payload == null:
		return
	var single_key := str(sub.get("key", ""))
	if not single_key.is_empty():
		var r := _local_set(single_key, payload)
		if not bool(r.get("ok", false)):
			push_warning("PillowfortStorage auto-save '%s': %s" % [single_key, r.get("error", "")])
		return
	if payload is Dictionary:
		for k in (payload as Dictionary).keys():
			var r2 := _local_set(str(k), payload[k])
			if not bool(r2.get("ok", false)):
				push_warning("PillowfortStorage auto-save '%s': %s" % [str(k), r2.get("error", "")])
