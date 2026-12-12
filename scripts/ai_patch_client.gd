class_name AiPatchClient
extends Node

## Natural-language patch requests: sends a short request plus the synth's
## current state to the Syntholiloquy AI service (deploy/ai-proxy, a Hugging
## Face Space that calls an open model through HF Inference Providers) and
## hands back validated AI-bridge commands for LlmBridge.execute_command().
##
## Endpoint: project setting `syntholiloquy/ai/endpoint`.
## Telemetry: `ai_request` {ok, ms, n_commands, error_kind, attempts}; the
## request text and state are never put in telemetry.

signal request_started
signal request_finished(result: Dictionary)

const SETTING := "syntholiloquy/ai/endpoint"
const DEFAULT_ENDPOINT := "https://gen-rl-millz-syntholiloquy-ai.hf.space/v1/patch"
const MAX_PROMPT := 500
const TIMEOUT_S := 45.0
## A sleeping Space answers with its own 503/HTML page while it boots.
const MAX_ATTEMPTS := 6
const RETRY_DELAY_S := 5.0

var endpoint: String = DEFAULT_ENDPOINT
var retry_delay_s: float = RETRY_DELAY_S
var busy: bool = false

var _http: HTTPRequest
var _body: String = ""
var _attempt: int = 0
var _t0_ms: int = 0


func _ready() -> void:
	endpoint = str(ProjectSettings.get_setting(SETTING, DEFAULT_ENDPOINT))
	_http = HTTPRequest.new()
	_http.timeout = TIMEOUT_S
	_http.use_threads = not OS.has_feature("web")
	_http.request_completed.connect(_on_completed)
	add_child(_http)


## Starts a request. Returns false (and does nothing) if one is running or the
## prompt is empty.
func ask(prompt: String, state: Dictionary) -> bool:
	var p := prompt.strip_edges().substr(0, MAX_PROMPT)
	if busy or p.is_empty() or _http == null:
		return false
	busy = true
	_attempt = 0
	_t0_ms = Time.get_ticks_msec()
	_body = JSON.stringify({"prompt": p, "state": state, "client": client_info()})
	request_started.emit()
	_send()
	return true


func cancel() -> void:
	if busy and _http != null:
		_http.cancel_request()
		_finish({"ok": false, "error_kind": "cancelled", "message": "Cancelled"})


static func client_info() -> Dictionary:
	return {
		"app": "Syntholiloquy",
		"version": str(ProjectSettings.get_setting("application/config/version", "")),
		"platform": OS.get_name(),
	}


func _send() -> void:
	_attempt += 1
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"X-Client: Syntholiloquy/%s (%s)" % [client_info()["version"], OS.get_name()],
	])
	var err := _http.request(endpoint, headers, HTTPClient.METHOD_POST, _body)
	if err != OK:
		_finish({"ok": false, "error_kind": "network", "message": "Could not reach the AI service (%s)" % error_string(err)})


func _on_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not busy:
		return
	var parsed := parse_response(result, code, body)
	if bool(parsed.get("retryable", false)) and _attempt < MAX_ATTEMPTS:
		await get_tree().create_timer(retry_delay_s).timeout
		if busy:
			_send()
		return
	_finish(parsed)


func _finish(res: Dictionary) -> void:
	busy = false
	res["ms"] = Time.get_ticks_msec() - _t0_ms
	res["attempts"] = _attempt
	var tel := get_node_or_null("/root/AppTelemetry")
	if tel != null:
		tel.track("ai_request", {
			"ok": bool(res.get("ok", false)),
			"ms": int(res["ms"]),
			"n_commands": (res.get("commands", []) as Array).size(),
			"error_kind": str(res.get("error_kind", "")),
			"attempts": _attempt,
		})
	request_finished.emit(res)


## Turns an HTTPRequest completion into
## {ok, say, commands, model, error_kind, message, retryable}.
static func parse_response(result: int, code: int, body: PackedByteArray) -> Dictionary:
	if result == HTTPRequest.RESULT_TIMEOUT:
		return {"ok": false, "error_kind": "timeout", "message": "The AI service took too long. Try again.", "retryable": false}
	if result != HTTPRequest.RESULT_SUCCESS:
		# In a browser a waking Space's 503 page has no CORS headers, so it
		# surfaces here as a connection error: worth a few bounded retries.
		return {"ok": false, "error_kind": "network", "message": "No connection to the AI service.", "retryable": true}
	# JSON.new().parse() reports failure quietly (parse_string() would log an
	# engine error for every HTML page a waking Space serves).
	var json := JSON.new()
	var data: Variant = json.data if json.parse(body.get_string_from_utf8()) == OK else null
	if not (data is Dictionary) or not (data as Dictionary).has("ok"):
		# Not our JSON: the Space is waking up or a proxy answered.
		var waking := code in [502, 503, 504]
		return {
			"ok": false, "error_kind": "waking" if waking else "bad_reply",
			"message": "The AI service is waking up…" if waking else "Unexpected reply from the AI service (HTTP %d)." % code,
			"retryable": waking,
		}
	var d := data as Dictionary
	if code == 200 and bool(d.get("ok", false)) and d.get("commands") is Array and not (d["commands"] as Array).is_empty():
		return {
			"ok": true,
			"say": str(d.get("say", "")).substr(0, 160),
			"commands": d["commands"],
			"model": str(d.get("model", "")),
			"request_id": str(d.get("request_id", "")),
			"retryable": false,
		}
	var e: Variant = d.get("error", {})
	var kind := str((e as Dictionary).get("kind", "error")) if e is Dictionary else "error"
	var msg := str((e as Dictionary).get("message", "")) if e is Dictionary else ""
	return {
		"ok": false, "error_kind": kind,
		"message": msg if not msg.is_empty() else "The AI service could not make a patch (HTTP %d)." % code,
		"retryable": false,
	}
