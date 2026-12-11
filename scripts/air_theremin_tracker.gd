class_name AirThereminTracker
extends Node
## AIR CAM: front-camera hand tracking for the theremin. Frames are reduced to a
## 24x18 brightness grid in memory; the motion centroid between frames drives
## pitch (X) and volume (Y). Nothing is recorded, stored or sent.
##
## Sources:
##   - Web: getUserMedia via JavaScriptBridge (no eval), sampled through a canvas.
##   - Native (Android and desktop): Godot's CameraServer. On Android this is the
##     Camera2 NDK feed; CAMERA is requested at runtime only when AIR CAM is
##     turned on. Frames are read back from the feed's CameraTexture.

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
const NATIVE_MIN_PIXELS := 160 * 120   # smallest camera mode we accept (cheap readback, enough detail)
const NATIVE_FEED_WAIT := 3.0          # seconds to wait for CameraServer to list feeds
const NATIVE_PERMISSION_WAIT := 60.0   # seconds to wait for the Android permission answer
const NATIVE_FRAME_WAIT := 4.0         # live but no usable frame for this long -> fall back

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

# Native CameraServer feed
var _native_feed: CameraFeed = null
var _native_tex: CameraTexture = null
var _native_monitoring: bool = false
var _awaiting_permission: bool = false
var _awaiting_feeds: bool = false
var _native_wait: float = 0.0
var _mirror_x: bool = true  # front cameras: mirror so moving right raises pitch
var _native_mode: String = ""
var _native_frame_wait: float = 0.0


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
		_mirror_x = true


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
		_start_native_camera()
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
		_mirror_x = true
		status_message = "AIR CAM LIVE · WAVE HAND (X=PITCH · Y=VOL)"
		_track_state("live", "web")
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
	_track_state("denied", "web")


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
	_stop_native_camera()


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

	var luma := PackedFloat32Array()
	luma.resize(CAM_W * CAM_H)
	var inv_255 := 1.0 / 255.0
	for i in range(CAM_W * CAM_H):
		var base := i * 4
		luma[i] = (float(px[str(base)]) * 0.35 + float(px[str(base + 1)]) * 0.65) * inv_255
	_analyze_luma(luma)


## Motion centroid between this 24x18 brightness grid and the previous one.
## Shared by the web and native sources so both track identically.
func _analyze_luma(luma: PackedFloat32Array) -> void:
	if luma.size() != CAM_W * CAM_H:
		return
	var sum_wx := 0.0
	var sum_wy := 0.0
	var sum_w := 0.0
	var idx := 0
	for y in range(CAM_H):
		for x in range(CAM_W):
			var l := luma[idx]
			if _has_prev_frame:
				var diff := absf(l - _prev_luma[idx])
				if diff > 0.055:
					var w := diff * diff
					sum_wx += float(x) * w
					sum_wy += float(y) * w
					sum_w += w
			_prev_luma[idx] = l
			idx += 1

	_has_prev_frame = true

	if sum_w > 0.042:
		# Mirror X for front cameras so moving the hand right moves pitch right
		var nx := clampf((sum_wx / sum_w) / float(CAM_W - 1), 0.0, 1.0)
		var cx := 1.0 - nx if _mirror_x else nx
		var cy := clampf((sum_wy / sum_w) / float(CAM_H - 1), 0.0, 1.0)
		raw_x = cx
		raw_y = cy
		motion_intensity = lerpf(motion_intensity, clampf(sum_w * 2.4, 0.22, 1.0), 0.42)
		_cam_hold_timer = 1.6
		is_tracking = true


# --- Native camera (CameraServer) -------------------------------------------

func _start_native_camera() -> void:
	status = Status.REQUESTING
	using_fallback = false
	status_message = "REQUESTING CAMERA..."
	if OS.has_feature("android") and not OS.request_permission("CAMERA"):
		# The system prompt is showing; the answer arrives on on_request_permissions_result.
		_awaiting_permission = true
		_native_wait = 0.0
		status_message = "ALLOW CAMERA FOR AIR CAM..."
		var tree := get_tree()
		if tree != null and not tree.on_request_permissions_result.is_connected(_on_permission_result):
			tree.on_request_permissions_result.connect(_on_permission_result)
		return
	_begin_native_feeds()


func _on_permission_result(permission: String, granted: bool) -> void:
	if not _awaiting_permission or not permission.ends_with("CAMERA"):
		return
	_awaiting_permission = false
	if not enabled:
		return
	if granted:
		_begin_native_feeds()
	else:
		_native_fallback(Status.FALLBACK_DENIED, "CAM DENIED · HOVER / TOUCH FALLBACK", "denied")


func _begin_native_feeds() -> void:
	CameraServer.monitoring_feeds = true
	_native_monitoring = true
	_awaiting_feeds = true
	_native_wait = 0.0
	_try_open_native_feed()


func _try_open_native_feed() -> void:
	var feed := _pick_native_feed()
	if feed == null:
		if _native_wait >= NATIVE_FEED_WAIT:
			_native_fallback(Status.FALLBACK_UNAVAILABLE, "NO CAMERA FOUND · HOVER / TOUCH FALLBACK", "unavailable")
		return
	_awaiting_feeds = false

	var formats := feed.get_formats()
	var fmt := pick_native_format(formats)
	_native_mode = ""
	if fmt >= 0:
		feed.set_format(fmt, {})
		var fd: Dictionary = formats[fmt]
		_native_mode = "%dx%d %s" % [int(fd.get("width", 0)), int(fd.get("height", 0)), str(fd.get("format", ""))]
	feed.feed_is_active = true
	if not feed.feed_is_active:
		_native_fallback(Status.FALLBACK_UNAVAILABLE, "CAM UNAVAILABLE · HOVER / TOUCH FALLBACK", "unavailable")
		return

	_native_feed = feed
	_native_tex = CameraTexture.new()
	_native_tex.camera_feed_id = feed.get_id()
	_native_tex.which_feed = CameraServer.FEED_RGBA_IMAGE  # index 0: RGB, Y plane or interleaved YCbCr
	_mirror_x = feed.get_position() != CameraFeed.FEED_BACK
	_has_prev_frame = false
	_native_frame_wait = 0.0
	status = Status.LIVE_CAM
	using_fallback = false
	status_message = "AIR CAM LIVE · WAVE HAND (X=PITCH · Y=VOL)"
	_track_state("live", "native")


func _pick_native_feed() -> CameraFeed:
	var best: CameraFeed = null
	for i in range(CameraServer.get_feed_count()):
		var f := CameraServer.get_feed(i)
		if f == null:
			continue
		if best == null or (f.get_position() == CameraFeed.FEED_FRONT and best.get_position() != CameraFeed.FEED_FRONT):
			best = f
	return best


## Index of the smallest mode with at least NATIVE_MIN_PIXELS, preferring YUV
## (its Y plane is already brightness) and widths that are a multiple of 64:
## Godot 4.5's Android feed copies the Y plane without its row padding, so a
## padded width (e.g. 176) can yield no usable frames on some devices.
## -1 if the feed lists no modes.
static func pick_native_format(formats: Array) -> int:
	var best := -1
	var best_score := INF
	for i in range(formats.size()):
		var f: Variant = formats[i]
		if not (f is Dictionary):
			continue
		var px := int(f.get("width", 0)) * int(f.get("height", 0))
		if px <= 0:
			continue
		var score := float(px) if px >= NATIVE_MIN_PIXELS else 1.0e9 - float(px)
		if not str(f.get("format", "")).to_upper().contains("YUV"):
			score += 5.0e8
		if int(f.get("width", 0)) % 64 != 0:
			score += 2.5e8
		if score < best_score:
			best_score = score
			best = i
	return best


func _sample_native_frame() -> void:
	if _native_feed == null or _native_tex == null:
		return
	if not _native_feed.feed_is_active:
		# Camera taken by another app or disconnected.
		_native_fallback(Status.FALLBACK_UNAVAILABLE, "CAM DISCONNECTED · HOVER / TOUCH FALLBACK", "disconnected")
		return
	var datatype := _native_feed.get_datatype()
	var img: Image = null
	if datatype != CameraFeed.FEED_NOIMAGE:
		img = _native_tex.get_image()
	if img == null or img.is_empty():
		_native_frame_wait += SAMPLE_INTERVAL
		if _native_frame_wait >= NATIVE_FRAME_WAIT:
			_native_fallback(Status.FALLBACK_UNAVAILABLE, "CAM SENT NO FRAMES · HOVER / TOUCH FALLBACK", "no_frames")
		return
	_native_frame_wait = 0.0
	var luma_in_red := datatype == CameraFeed.FEED_YCBCR or datatype == CameraFeed.FEED_YCBCR_SEP
	_analyze_luma(luma_grid_from_image(img, luma_in_red, _native_feed.feed_transform.get_rotation()))


## Reduce a camera frame to the CAM_W x CAM_H brightness grid, upright.
## luma_in_red: the frame is a Y plane or YCbCr (brightness in the red channel).
static func luma_grid_from_image(src: Image, luma_in_red: bool, rotation_rad: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if src == null or src.is_empty() or src.is_compressed():
		return out
	var im := src.duplicate() as Image
	if im.get_format() != Image.FORMAT_RGBA8:
		im.convert(Image.FORMAT_RGBA8)
	var quarter_turns := posmod(roundi(rad_to_deg(rotation_rad) / 90.0), 4)
	if quarter_turns % 2 == 1:
		im.resize(CAM_H, CAM_W, Image.INTERPOLATE_BILINEAR)
		im.rotate_90(CLOCKWISE if quarter_turns == 1 else COUNTERCLOCKWISE)
	else:
		im.resize(CAM_W, CAM_H, Image.INTERPOLATE_BILINEAR)
		if quarter_turns == 2:
			im.rotate_180()
	var data := im.get_data()
	out.resize(CAM_W * CAM_H)
	var inv_255 := 1.0 / 255.0
	for i in range(CAM_W * CAM_H):
		var r := float(data[i * 4])
		out[i] = r * inv_255 if luma_in_red else (r * 0.35 + float(data[i * 4 + 1]) * 0.65) * inv_255
	return out


func _native_fallback(fallback_status: int, message: String, state: String) -> void:
	_stop_native_camera()
	if not enabled:
		return
	status = fallback_status
	using_fallback = true
	status_message = message
	_track_state(state, "native")


func _stop_native_camera() -> void:
	_awaiting_permission = false
	_awaiting_feeds = false
	if _native_feed != null:
		_native_feed.feed_is_active = false
		_native_feed = null
	_native_tex = null
	if _native_monitoring:
		CameraServer.monitoring_feeds = false
		_native_monitoring = false


func _notification(what: int) -> void:
	# Release the camera while the app is in the background; reopen on return.
	if OS.has_feature("web") or not enabled:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED and (status == Status.LIVE_CAM or _awaiting_feeds):
		_stop_native_camera()
		status = Status.REQUESTING
		status_message = "CAMERA PAUSED"
	elif what == NOTIFICATION_APPLICATION_RESUMED and status == Status.REQUESTING and not _awaiting_permission:
		_start_native_camera()


func _track_state(state: String, source: String) -> void:
	var tel := get_node_or_null("/root/AppTelemetry")
	if tel != null:
		var props := {"state": state, "source": source}
		if source == "native" and not _native_mode.is_empty():
			props["mode"] = _native_mode  # camera resolution/format, for device diagnostics
		tel.track("air_cam", props)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt

	if not enabled:
		motion_intensity = lerpf(motion_intensity, 0.0, clampf(dt * 8.0, 0.0, 1.0))
		return

	if _awaiting_permission:
		_native_wait += dt
		if _native_wait >= NATIVE_PERMISSION_WAIT:
			_native_fallback(Status.FALLBACK_DENIED, "NO CAMERA PERMISSION · HOVER / TOUCH FALLBACK", "denied")
	elif _awaiting_feeds:
		_native_wait += dt
		_try_open_native_feed()

	if status == Status.LIVE_CAM:
		_sample_accum += dt
		if _sample_accum >= SAMPLE_INTERVAL:
			_sample_accum = 0.0
			if _native_feed != null:
				_sample_native_frame()
			else:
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
