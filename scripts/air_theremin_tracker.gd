class_name AirThereminTracker
extends Node

enum Status {
	OFF,
	REQUESTING,
	LIVE_CAM,
	FALLBACK_DENIED,
	FALLBACK_UNAVAILABLE,
}

const CAM_W := 24
const CAM_H := 18
const SAMPLE_INTERVAL := 0.038

@export var smoothing: float = 11.0

var enabled: bool = false
var status: int = Status.OFF
var status_message: String = "AIR CAM OFF"
var using_fallback: bool = false
var is_tracking: bool = false

var raw_x: float = 0.5
var raw_y: float = 0.65
var hand_x: float = 0.5
var hand_y: float = 0.65
var motion_intensity: float = 0.0

var _prev_luma := PackedFloat32Array()
var _has_prev_frame: bool = false
var _sample_accum: float = 0.0
var _cam_hold_timer: float = 0.0
var _fallback_active: bool = false
var _fallback_last_pos := Vector2(0.5, 0.5)
var _time: float = 0.0

# WebRTC / Canvas JS references (strictly via get_interface / create_object / create_callback, zero eval)
var _js_stream: JavaScriptObject = null
var _js_video: JavaScriptObject = null
var _js_canvas: JavaScriptObject = null
var _js_ctx: JavaScriptObject = null
var _js_on_stream: JavaScriptObject = null
var _js_on_error: JavaScriptObject = null


func _ready() -> void:
	_prev_luma.resize(CAM_W * CAM_H)
	_prev_luma.fill(0.0)


func _exit_tree() -> void:
	_stop_camera_stream()


func set_enabled(enable: bool) -> void:
	if enabled == enable:
		return
	enabled = enable
	_has_prev_frame = false
	_sample_accum = 0.0
	_cam_hold_timer = 0.0
	_fallback_active = false
	motion_intensity = 0.0
	is_tracking = false

	if enabled:
		_start_camera_request()
	else:
		_stop_camera_stream()
		status = Status.OFF
		using_fallback = false
		status_message = "AIR CAM OFF"


func report_fallback_pointer(norm_x: float, norm_y: float, pointer_active: bool) -> void:
	if not enabled or not using_fallback:
		return
	var nx := clampf(norm_x, 0.0, 1.0)
	var ny := clampf(norm_y, 0.0, 1.0)
	if pointer_active:
		var delta_dist := Vector2(nx, ny).distance_to(_fallback_last_pos)
		_fallback_last_pos = Vector2(nx, ny)
		raw_x = nx
		raw_y = ny
		_fallback_active = true
		is_tracking = true
		motion_intensity = clampf(maxf(motion_intensity * 0.85, delta_dist * 14.0 + 0.22), 0.18, 1.0)
	else:
		_fallback_active = false
		is_tracking = false


func is_live_camera() -> bool:
	return enabled and status == Status.LIVE_CAM


func _start_camera_request() -> void:
	if not OS.has_feature("web"):
		status = Status.FALLBACK_UNAVAILABLE
		using_fallback = true
		status_message = "AIR CAM IS WEB-ONLY · HOVER / TOUCH FALLBACK"
		return

	var nav: Variant = JavaScriptBridge.get_interface("navigator")
	if nav == null or not (nav is JavaScriptObject):
		status = Status.FALLBACK_UNAVAILABLE
		using_fallback = true
		status_message = "CAM UNAVAILABLE · HOVER / TOUCH FALLBACK"
		return

	var nav_obj := nav as JavaScriptObject
	var media_devices: Variant = nav_obj.mediaDevices
	if media_devices == null or not (media_devices is JavaScriptObject):
		status = Status.FALLBACK_UNAVAILABLE
		using_fallback = true
		status_message = "CAM UNAVAILABLE · HOVER / TOUCH FALLBACK"
		return

	var md_obj := media_devices as JavaScriptObject
	status = Status.REQUESTING
	using_fallback = false
	status_message = "REQUESTING FRONT CAMERA..."

	var video_opts: Variant = JavaScriptBridge.create_object("Object")
	var constraints: Variant = JavaScriptBridge.create_object("Object")
	if not (video_opts is JavaScriptObject) or not (constraints is JavaScriptObject):
		status = Status.FALLBACK_UNAVAILABLE
		using_fallback = true
		status_message = "CAM UNAVAILABLE · HOVER / TOUCH FALLBACK"
		return

	(video_opts as JavaScriptObject).facingMode = "user"
	(video_opts as JavaScriptObject).width = 160
	(video_opts as JavaScriptObject).height = 120
	(constraints as JavaScriptObject).video = video_opts
	(constraints as JavaScriptObject).audio = false

	_js_on_stream = JavaScriptBridge.create_callback(_on_camera_granted)
	_js_on_error = JavaScriptBridge.create_callback(_on_camera_denied)

	var promise: Variant = md_obj.getUserMedia(constraints)
	if promise is JavaScriptObject:
		var p_obj := promise as JavaScriptObject
		var chained: Variant = p_obj.then(_js_on_stream)
		if chained is JavaScriptObject:
			(chained as JavaScriptObject).catch(_js_on_error)
		else:
			p_obj.catch(_js_on_error)
	else:
		status = Status.FALLBACK_UNAVAILABLE
		using_fallback = true
		status_message = "CAM UNAVAILABLE · HOVER / TOUCH FALLBACK"


func _on_camera_granted(args: Array) -> void:
	if not enabled:
		if not args.is_empty() and args[0] is JavaScriptObject:
			_stop_stream_tracks(args[0] as JavaScriptObject)
		return
	if args.is_empty() or not (args[0] is JavaScriptObject):
		status = Status.FALLBACK_UNAVAILABLE
		using_fallback = true
		status_message = "CAM UNAVAILABLE · HOVER / TOUCH FALLBACK"
		return

	_js_stream = args[0] as JavaScriptObject
	var doc: Variant = JavaScriptBridge.get_interface("document")
	if not (doc is JavaScriptObject):
		_stop_camera_stream()
		status = Status.FALLBACK_UNAVAILABLE
		using_fallback = true
		status_message = "CAM UNAVAILABLE · HOVER / TOUCH FALLBACK"
		return

	var doc_obj := doc as JavaScriptObject
	var vid: Variant = doc_obj.createElement("video")
	var cvs: Variant = doc_obj.createElement("canvas")
	if not (vid is JavaScriptObject) or not (cvs is JavaScriptObject):
		_stop_camera_stream()
		status = Status.FALLBACK_UNAVAILABLE
		using_fallback = true
		status_message = "CAM UNAVAILABLE · HOVER / TOUCH FALLBACK"
		return

	_js_video = vid as JavaScriptObject
	_js_video.autoplay = true
	_js_video.playsInline = true
	_js_video.muted = true
	_js_video.srcObject = _js_stream
	_js_video.play()

	_js_canvas = cvs as JavaScriptObject
	_js_canvas.width = CAM_W
	_js_canvas.height = CAM_H
	var ctx: Variant = _js_canvas.getContext("2d")
	if ctx is JavaScriptObject:
		_js_ctx = ctx as JavaScriptObject
		status = Status.LIVE_CAM
		using_fallback = false
		_has_prev_frame = false
		status_message = "AIR CAM LIVE · WAVE HAND (X=PITCH · Y=VOL)"
	else:
		_stop_camera_stream()
		status = Status.FALLBACK_UNAVAILABLE
		using_fallback = true
		status_message = "CAM UNAVAILABLE · HOVER / TOUCH FALLBACK"


func _on_camera_denied(_args: Array) -> void:
	_stop_camera_stream()
	if not enabled:
		return
	status = Status.FALLBACK_DENIED
	using_fallback = true
	status_message = "CAM DENIED · HOVER / TOUCH FALLBACK"


func _stop_stream_tracks(stream_obj: JavaScriptObject) -> void:
	if stream_obj == null:
		return
	var tracks: Variant = stream_obj.getTracks()
	if tracks is JavaScriptObject:
		var t_obj := tracks as JavaScriptObject
		var count := int(t_obj.length)
		for i in range(count):
			var tr: Variant = t_obj[str(i)]
			if tr is JavaScriptObject:
				(tr as JavaScriptObject).stop()


func _stop_camera_stream() -> void:
	if _js_stream != null:
		_stop_stream_tracks(_js_stream)
		_js_stream = null
	if _js_video != null:
		_js_video.srcObject = null
		_js_video = null
	_js_canvas = null
	_js_ctx = null


func _sample_camera_frame() -> void:
	if _js_video == null or _js_ctx == null:
		return
	var ready_state := int(_js_video.readyState)
	if ready_state < 2:
		return

	_js_ctx.drawImage(_js_video, 0, 0, CAM_W, CAM_H)
	var img_data: Variant = _js_ctx.getImageData(0, 0, CAM_W, CAM_H)
	if not (img_data is JavaScriptObject):
		return
	var data: Variant = (img_data as JavaScriptObject).data
	if not (data is JavaScriptObject):
		return
	var px := data as JavaScriptObject

	var sum_wx := 0.0
	var sum_wy := 0.0
	var sum_w := 0.0
	var idx := 0
	var inv_255 := 1.0 / 255.0

	for y in range(CAM_H):
		for x in range(CAM_W):
			var base := idx * 4
			var r := float(px[str(base)])
			var g := float(px[str(base + 1)])
			var luma := (r * 0.35 + g * 0.65) * inv_255
			if _has_prev_frame:
				var diff := absf(luma - _prev_luma[idx])
				if diff > 0.055:
					var w := diff * diff
					sum_wx += float(x) * w
					sum_wy += float(y) * w
					sum_w += w
			_prev_luma[idx] = luma
			idx += 1

	_has_prev_frame = true

	if sum_w > 0.042:
		# Mirror X so moving hand right moves pitch right (natural front-camera mirror)
		var cx := 1.0 - clampf((sum_wx / sum_w) / float(CAM_W - 1), 0.0, 1.0)
		var cy := clampf((sum_wy / sum_w) / float(CAM_H - 1), 0.0, 1.0)
		raw_x = cx
		raw_y = cy
		motion_intensity = lerpf(motion_intensity, clampf(sum_w * 2.4, 0.22, 1.0), 0.42)
		_cam_hold_timer = 1.6
		is_tracking = true


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt

	if not enabled:
		motion_intensity = lerpf(motion_intensity, 0.0, clampf(dt * 8.0, 0.0, 1.0))
		return

	if status == Status.LIVE_CAM:
		_sample_accum += dt
		if _sample_accum >= SAMPLE_INTERVAL:
			_sample_accum = 0.0
			_sample_camera_frame()
		if _cam_hold_timer > 0.0:
			_cam_hold_timer = maxf(0.0, _cam_hold_timer - dt)
			if _cam_hold_timer <= 0.0:
				is_tracking = false
		motion_intensity = lerpf(motion_intensity, 0.0, clampf(dt * 2.8, 0.0, 1.0))
	elif using_fallback:
		if not _fallback_active:
			motion_intensity = lerpf(motion_intensity, 0.0, clampf(dt * 4.5, 0.0, 1.0))

	# Smooth low-pass filter on tracked hand X/Y so pitch & volume glide smoothly without jitter
	var lp := clampf(dt * smoothing, 0.0, 1.0)
	hand_x = lerpf(hand_x, raw_x, lp)
	hand_y = lerpf(hand_y, raw_y, lp)
