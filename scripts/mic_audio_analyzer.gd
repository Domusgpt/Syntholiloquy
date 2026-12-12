class_name MicAudioAnalyzer
extends Node

signal state_changed
signal permission_failed(reason: String)
signal bpm_locked(bpm: float, confidence: float)
signal key_locked(root_semitone: int, scale_mode: int, confidence: float)

enum Status {
	OFF,
	REQUESTING,
	LISTENING,
	LOCKED,
	DENIED,
	UNAVAILABLE,
}

const FFT_SIZE := 4096
const SAMPLE_HZ := 30.0
const SAMPLE_INTERVAL := 1.0 / SAMPLE_HZ
const FLUX_WINDOW := 180  # 6.0 seconds at 30 Hz
const MIN_BPM := 65.0
const MAX_BPM := 180.0
const BPM_EVAL_INTERVAL := 0.40
const KEY_EVAL_INTERVAL := 0.50
const NOISE_FLOOR := 0.042

# Krumhansl-Schmuckler perceptual key profiles (C=0 .. B=11)
const MAJOR_PROFILE: Array[float] = [
	6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88
]
const MINOR_PROFILE: Array[float] = [
	6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17
]
const PENTA_PROFILE: Array[float] = [
	5.60, 0.35, 3.70, 0.35, 4.70, 0.45, 0.35, 5.10, 0.35, 3.90, 0.35, 0.35
]
const DORIAN_PROFILE: Array[float] = [
	6.10, 1.40, 3.60, 5.10, 1.40, 3.70, 1.50, 4.90, 1.60, 4.20, 3.40, 1.50
]
const MIXOLYDIAN_PROFILE: Array[float] = [
	6.15, 1.35, 3.50, 1.50, 4.55, 3.85, 1.45, 5.05, 1.50, 3.60, 4.10, 1.40
]
const LYDIAN_PROFILE: Array[float] = [
	6.15, 1.35, 3.55, 1.45, 4.65, 1.50, 4.25, 5.10, 1.45, 3.65, 1.45, 3.30
]
const PHRYGIAN_PROFILE: Array[float] = [
	6.15, 4.35, 1.40, 4.95, 1.50, 3.75, 1.45, 4.90, 3.85, 1.50, 3.45, 1.45
]
const HARM_MIN_PROFILE: Array[float] = [
	6.20, 1.45, 3.45, 5.15, 1.45, 3.65, 1.45, 4.95, 4.05, 1.45, 1.55, 4.35
]

var enabled: bool = false
var auto_track: bool = true               # true = continuously track & calibrate; false = locked snapshot
var status: int = Status.OFF
var status_message: String = "MIC OFF"

# Live reactive telemetry
var mic_level: float = 0.0                # 0..1 smoothed input level
var mic_beat_pulse: float = 0.0           # 0..1 fast onset pulse
var spectral_centroid: float = 0.35       # 0..1 normalized spectral brightness
var filter_brightness_offset: float = 0.0 # subtle non-destructive cutoff nudge (-0.10 .. +0.16)
var has_signal: bool = false

# Detected musical state
var detected_bpm: float = 0.0
var bpm_confidence: float = 0.0
var detected_root: int = -1               # 0..11 pitch class, -1 = unlocked
var detected_scale: int = SynthPresets.ScaleMode.MINOR
var key_confidence: float = 0.0

# Internal DSP buffers
var _sample_rate: float = 48000.0
var _min_bin: int = 5
var _max_bin: int = 320
var _prev_mags := PackedFloat32Array()
var _bin_pc := PackedInt32Array()
var _bin_chroma_w := PackedFloat32Array()
var _bin_flux_w := PackedFloat32Array()
var _bin_freq_norm := PackedFloat32Array()

var _flux_ring := PackedFloat32Array()
var _flux_head: int = 0
var _flux_count: int = 0
var _flux_mean: float = 0.0
var _flux_var: float = 0.001
var _bpm_history: Array[float] = []
var _last_emitted_bpm: float = 0.0

var _chroma_accum := PackedFloat32Array()
var _chroma_energy_frames: int = 0
var _cand_root: int = -1
var _cand_scale: int = SynthPresets.ScaleMode.MINOR
var _cand_streak: int = 0
var _last_emitted_root: int = -1
var _last_emitted_scale: int = -1

var _sample_accum: float = 0.0
var _bpm_eval_accum: float = 0.0
var _key_eval_accum: float = 0.0
var _retried_simple_constraints: bool = false

# Web Audio / MediaDevices JS references (zero eval, strictly get_interface / create_object / create_callback)
var _js_stream: JavaScriptObject = null
var _js_audio_ctx: JavaScriptObject = null
var _js_source: JavaScriptObject = null
var _js_analyser: JavaScriptObject = null
var _js_freq_data: JavaScriptObject = null
var _js_on_stream: JavaScriptObject = null
var _js_on_error: JavaScriptObject = null

# --- Native capture (Android APK, desktop builds with input enabled) --------
# The browser path reads an AnalyserNode. Native builds get the same per-bin
# magnitudes from Godot's AudioEffectSpectrumAnalyzer on a muted bus fed by an
# AudioStreamMicrophone (effects run before the mute, so nothing reaches the
# speakers). Magnitudes are converted to the AnalyserNode's 0..1 byte scale so
# the shared analysis below needs no per-platform tuning.
const WEB_MIN_DB := -85.0
const WEB_MAX_DB := -15.0
const WEB_SMOOTHING := 0.25
const NATIVE_BUS_NAME := "SyntholiloquyMicIn"
## FFT_SIZE_2048 = 2048 bins up to Nyquist (a 4096-sample transform), the same
## bin spacing as the AnalyserNode's fftSize 4096.
const NATIVE_FFT_SIZE := AudioEffectSpectrumAnalyzer.FFT_SIZE_2048
## A bin-centred sine of amplitude A reads 0.5*A from Godot 4.5's analyzer
## (Hann window, magnitude / fft_size) and 0.21*A from the AnalyserNode
## (Blackman, magnitude / N): 20*log10(0.21 / 0.5) dB brings them level.
const NATIVE_DB_OFFSET := -7.535
const NATIVE_PERMISSION_WAIT := 60.0
## Seconds of exact digital silence (no FFT frame at all) before giving up:
## covers a capture that never started and Android's mic privacy toggle.
const NATIVE_NO_INPUT_WAIT := 4.0

var _native_player: AudioStreamPlayer = null
var _native_spectrum: AudioEffectSpectrumAnalyzerInstance = null
var _native_smoothed := PackedFloat32Array()
var _native_active: bool = false
var _native_paused: bool = false
var _native_silent_time: float = 0.0
var _awaiting_permission: bool = false
var _permission_wait: float = 0.0
var _frame_mags := PackedFloat32Array()


func _ready() -> void:
	_flux_ring.resize(FLUX_WINDOW)
	_flux_ring.fill(0.0)
	_chroma_accum.resize(12)
	_chroma_accum.fill(0.0)


func _exit_tree() -> void:
	_stop_mic_stream()


func set_enabled(enable: bool) -> void:
	if enabled == enable:
		return
	enabled = enable
	_reset_analysis_state()

	if enabled:
		_retried_simple_constraints = false
		_start_mic_request(false)
	else:
		_stop_mic_stream()
		_native_paused = false
		status = Status.OFF
		status_message = "MIC OFF"
		state_changed.emit()
		_track_state("off", "web" if OS.has_feature("web") else "native")


func set_auto_track(track: bool) -> void:
	auto_track = track
	state_changed.emit()


func force_recalibrate() -> void:
	if not enabled:
		return
	_reset_analysis_state()
	if status == Status.LOCKED:
		status = Status.LISTENING
	status_message = "RECALIBRATING..."
	state_changed.emit()


func is_listening() -> bool:
	return enabled and (status == Status.LISTENING or status == Status.LOCKED)


func is_locked() -> bool:
	return enabled and status == Status.LOCKED and (detected_bpm > 0.0 or detected_root >= 0)


func get_detected_key_short() -> String:
	if detected_root < 0 or detected_root >= SynthPresets.NOTE_NAMES.size():
		return ""
	var root_name: String = SynthPresets.NOTE_NAMES[detected_root]
	var sc_idx := clampi(detected_scale, 0, SynthPresets.SCALE_NAMES.size() - 1)
	var scale_tag: String = SynthPresets.SCALE_NAMES[sc_idx]
	return "%s %s" % [root_name, scale_tag]


func get_lock_badge_text() -> String:
	if not enabled:
		return "MIC OFF"
	if status == Status.REQUESTING:
		return "MIC REQUESTING..."
	var parts: Array[String] = []
	if detected_bpm > 0.0:
		parts.append("%d BPM (%d%%)" % [int(round(detected_bpm)), int(round(clampf(bpm_confidence, 0.0, 1.0) * 100.0))])
	var key_txt := get_detected_key_short()
	if not key_txt.is_empty():
		parts.append("%s (%d%%)" % [key_txt, int(round(clampf(key_confidence, 0.0, 1.0) * 100.0))])
	if not parts.is_empty():
		var prefix := "TRACK · " if auto_track else "LOCKED · "
		return prefix + " · ".join(parts)
	return "MIC LISTENING..." if has_signal else "MIC LISTENING (PLAY MUSIC)"


func get_telemetry() -> Dictionary:
	return {
		"enabled": enabled,
		"auto_track": auto_track,
		"status": status,
		"status_message": status_message,
		"has_signal": has_signal,
		"mic_level": snappedf(mic_level, 0.01),
		"detected_bpm": snappedf(detected_bpm, 0.1),
		"bpm_confidence": snappedf(bpm_confidence, 0.01),
		"detected_root": detected_root,
		"detected_key": get_detected_key_short(),
		"detected_scale": SynthPresets.SCALE_NAMES[clampi(detected_scale, 0, SynthPresets.SCALE_NAMES.size() - 1)],
		"key_confidence": snappedf(key_confidence, 0.01),
	}


func _reset_analysis_state() -> void:
	mic_level = 0.0
	mic_beat_pulse = 0.0
	spectral_centroid = 0.35
	filter_brightness_offset = 0.0
	has_signal = false
	detected_bpm = 0.0
	bpm_confidence = 0.0
	detected_root = -1
	detected_scale = SynthPresets.ScaleMode.MINOR
	key_confidence = 0.0
	_flux_ring.fill(0.0)
	_flux_head = 0
	_flux_count = 0
	_flux_mean = 0.0
	_flux_var = 0.001
	_bpm_history.clear()
	_last_emitted_bpm = 0.0
	_chroma_accum.fill(0.0)
	_chroma_energy_frames = 0
	_cand_root = -1
	_cand_scale = SynthPresets.ScaleMode.MINOR
	_cand_streak = 0
	_last_emitted_root = -1
	_last_emitted_scale = -1
	_sample_accum = 0.0
	_bpm_eval_accum = 0.0
	_key_eval_accum = 0.0
	if _prev_mags.size() > 0:
		_prev_mags.fill(0.0)


func _fail_and_disable(new_status: int, reason: String) -> void:
	_stop_mic_stream()
	enabled = false
	status = new_status
	status_message = reason
	_reset_analysis_state()
	state_changed.emit()
	_track_state("denied" if new_status == Status.DENIED else "unavailable", "web" if OS.has_feature("web") else "native")
	permission_failed.emit(reason)


func _start_mic_request(simple_constraints: bool) -> void:
	if not OS.has_feature("web"):
		_start_native_mic()
		return

	var nav: Variant = JavaScriptBridge.get_interface("navigator")
	if nav == null or not (nav is JavaScriptObject):
		_fail_and_disable(Status.UNAVAILABLE, "MICROPHONE UNAVAILABLE IN THIS BROWSER")
		return

	var nav_obj := nav as JavaScriptObject
	var media_devices: Variant = nav_obj.mediaDevices
	if media_devices == null or not (media_devices is JavaScriptObject):
		_fail_and_disable(Status.UNAVAILABLE, "MICROPHONE API UNAVAILABLE (HTTPS REQUIRED)")
		return

	var md_obj := media_devices as JavaScriptObject
	var constraints: Variant = JavaScriptBridge.create_object("Object")
	if not (constraints is JavaScriptObject):
		_fail_and_disable(Status.UNAVAILABLE, "COULD NOT INITIALIZE MICROPHONE REQUEST")
		return

	var c_obj := constraints as JavaScriptObject
	c_obj.video = false
	if simple_constraints:
		c_obj.audio = true
	else:
		var audio_opts: Variant = JavaScriptBridge.create_object("Object")
		if audio_opts is JavaScriptObject:
			var a_obj := audio_opts as JavaScriptObject
			a_obj.echoCancellation = false
			a_obj.noiseSuppression = false
			a_obj.autoGainControl = false
			c_obj.audio = a_obj
		else:
			c_obj.audio = true

	status = Status.REQUESTING
	status_message = "REQUESTING MICROPHONE..."
	state_changed.emit()

	_js_on_stream = JavaScriptBridge.create_callback(_on_mic_granted)
	_js_on_error = JavaScriptBridge.create_callback(_on_mic_error)

	var promise: Variant = null
	var reflect: Variant = JavaScriptBridge.get_interface("Reflect")
	var gum_fn: Variant = md_obj["getUserMedia"]
	if reflect is JavaScriptObject and gum_fn is JavaScriptObject:
		var js_args: Variant = JavaScriptBridge.create_object("Array")
		if js_args is JavaScriptObject:
			(js_args as JavaScriptObject).push(c_obj)
			promise = (reflect as JavaScriptObject).apply(gum_fn, md_obj, js_args)
	if not (promise is JavaScriptObject):
		promise = md_obj.getUserMedia(c_obj)
	if promise is JavaScriptObject:
		var p_obj := promise as JavaScriptObject
		var chained: Variant = p_obj.then(_js_on_stream)
		if chained is JavaScriptObject:
			(chained as JavaScriptObject).catch(_js_on_error)
		else:
			p_obj.catch(_js_on_error)
	else:
		_fail_and_disable(Status.UNAVAILABLE, "MICROPHONE ACCESS NOT SUPPORTED")


func _on_mic_granted(args: Array) -> void:
	if not enabled:
		if not args.is_empty() and args[0] is JavaScriptObject:
			_stop_stream_tracks(args[0] as JavaScriptObject)
		return
	if args.is_empty() or not (args[0] is JavaScriptObject):
		_fail_and_disable(Status.UNAVAILABLE, "MICROPHONE STREAM FAILED TO START")
		return

	_js_stream = args[0] as JavaScriptObject

	var ctx: Variant = JavaScriptBridge.create_object("AudioContext")
	if not (ctx is JavaScriptObject):
		ctx = JavaScriptBridge.create_object("webkitAudioContext")
	if not (ctx is JavaScriptObject):
		_fail_and_disable(Status.UNAVAILABLE, "WEB AUDIO CONTEXT UNAVAILABLE")
		return

	_js_audio_ctx = ctx as JavaScriptObject
	var ctx_state := str(_js_audio_ctx.state)
	if ctx_state == "suspended":
		_js_audio_ctx.resume()

	var sr := float(_js_audio_ctx.sampleRate)
	_sample_rate = sr if (sr >= 8000.0 and sr <= 192000.0) else 48000.0

	var src: Variant = _js_audio_ctx.createMediaStreamSource(_js_stream)
	var anl: Variant = _js_audio_ctx.createAnalyser()
	if not (src is JavaScriptObject) or not (anl is JavaScriptObject):
		_fail_and_disable(Status.UNAVAILABLE, "COULD NOT CREATE MIC ANALYSER")
		return

	_js_source = src as JavaScriptObject
	_js_analyser = anl as JavaScriptObject
	_js_analyser.fftSize = FFT_SIZE
	_js_analyser.smoothingTimeConstant = WEB_SMOOTHING
	_js_analyser.minDecibels = WEB_MIN_DB
	_js_analyser.maxDecibels = WEB_MAX_DB

	# Route ONLY into AnalyserNode (never connected to destination -> zero feedback/echo)
	if not _js_invoke_method(_js_source, "connect", _js_analyser):
		_fail_and_disable(Status.UNAVAILABLE, "COULD NOT CONNECT MIC ANALYSER")
		return

	var bin_count := int(_js_analyser.frequencyBinCount)
	if bin_count <= 0:
		bin_count = FFT_SIZE / 2
	var buf: Variant = JavaScriptBridge.create_object("Uint8Array", bin_count)
	if not (buf is JavaScriptObject):
		_fail_and_disable(Status.UNAVAILABLE, "COULD NOT ALLOCATE FFT BUFFER")
		return
	_js_freq_data = buf as JavaScriptObject

	_build_frequency_luts(bin_count)

	status = Status.LISTENING
	status_message = "MIC LISTENING..."
	state_changed.emit()
	_track_state("listening", "web")


# =============================================================================
# NATIVE CAPTURE
# =============================================================================

func _start_native_mic() -> void:
	if not bool(ProjectSettings.get_setting_with_override("audio/driver/enable_input")):
		_fail_and_disable(Status.UNAVAILABLE, "MIC INPUT IS NOT ENABLED IN THIS BUILD")
		return
	status = Status.REQUESTING
	status_message = "REQUESTING MICROPHONE..."
	state_changed.emit()
	if OS.has_feature("android") and not OS.request_permission("RECORD_AUDIO"):
		# The system prompt is showing; the answer arrives on on_request_permissions_result.
		_awaiting_permission = true
		_permission_wait = 0.0
		status_message = "ALLOW MICROPHONE FOR MIC SYNC..."
		state_changed.emit()
		var tree := get_tree()
		if tree != null and not tree.on_request_permissions_result.is_connected(_on_permission_result):
			tree.on_request_permissions_result.connect(_on_permission_result)
		return
	_begin_native_capture(AudioStreamMicrophone.new())


func _on_permission_result(permission: String, granted: bool) -> void:
	if not _awaiting_permission or not permission.ends_with("RECORD_AUDIO"):
		return
	_awaiting_permission = false
	if not enabled:
		return
	if granted:
		_begin_native_capture(AudioStreamMicrophone.new())
	else:
		_fail_and_disable(Status.DENIED, "MIC PERMISSION DENIED  ·  ALLOW MICROPHONE ACCESS TO SYNC")


## Feeds `source` through the muted analysis bus. Production passes an
## AudioStreamMicrophone; tests pass a generated tone.
func _begin_native_capture(source: AudioStream) -> void:
	_stop_native_capture()
	var bus_idx := _ensure_native_bus()
	_native_spectrum = AudioServer.get_bus_effect_instance(bus_idx, 0) as AudioEffectSpectrumAnalyzerInstance
	if _native_spectrum == null:
		_fail_and_disable(Status.UNAVAILABLE, "COULD NOT CREATE MIC ANALYSER")
		return

	_native_player = AudioStreamPlayer.new()
	_native_player.name = "NativeMicPlayer"
	_native_player.stream = source
	_native_player.bus = NATIVE_BUS_NAME
	add_child(_native_player)
	_native_player.play()

	var sr := AudioServer.get_mix_rate()
	_sample_rate = sr if (sr >= 8000.0 and sr <= 192000.0) else 48000.0
	_build_frequency_luts(FFT_SIZE / 2)
	_native_smoothed.resize(_prev_mags.size())
	_native_smoothed.fill(0.0)
	_native_active = true
	_native_paused = false
	_native_silent_time = 0.0

	status = Status.LISTENING
	status_message = "MIC LISTENING..."
	state_changed.emit()
	_track_state("listening", "native")


func _ensure_native_bus() -> int:
	var idx := AudioServer.get_bus_index(NATIVE_BUS_NAME)
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, NATIVE_BUS_NAME)
		AudioServer.set_bus_send(idx, "Master")
	# A fresh analyzer per capture: an instance whose input stops replays its
	# old FFT history, which would read as signal from a dead microphone.
	while AudioServer.get_bus_effect_count(idx) > 0:
		AudioServer.remove_bus_effect(idx, 0)
	var fx := AudioEffectSpectrumAnalyzer.new()
	fx.fft_size = NATIVE_FFT_SIZE
	fx.buffer_length = 0.5
	AudioServer.add_bus_effect(idx, fx, 0)
	# Analysis only: never audible, whatever happens to the bus later.
	AudioServer.set_bus_mute(idx, true)
	return idx


func _stop_native_capture() -> void:
	_native_active = false
	_native_spectrum = null
	if _native_player != null:
		_native_player.stop()
		_native_player.queue_free()
		_native_player = null


## Fills _frame_mags (span bins, AnalyserNode byte scale / 255) from whichever
## source is live. Returns false when there is nothing to analyse.
func _fetch_frame_mags(span: int) -> bool:
	if _frame_mags.size() != span:
		_frame_mags.resize(span)
	if _native_active:
		if _native_spectrum == null:
			return false
		var bin_hz := _sample_rate / float(FFT_SIZE)
		var db_span := WEB_MAX_DB - WEB_MIN_DB
		var any_input := false
		for i in range(span):
			# The bin centre maps back to exactly bin (_min_bin + i) inside the analyzer.
			var hz := (float(_min_bin + i) + 0.5) * bin_hz
			var m: Vector2 = _native_spectrum.get_magnitude_for_frequency_range(hz, hz, AudioEffectSpectrumAnalyzerInstance.MAGNITUDE_MAX)
			var lin := maxf(m.x, m.y)
			if lin > 0.0:
				any_input = true
			var sm := WEB_SMOOTHING * _native_smoothed[i] + (1.0 - WEB_SMOOTHING) * lin
			_native_smoothed[i] = sm
			var db := 20.0 * log(maxf(sm, 1e-9)) / log(10.0) + NATIVE_DB_OFFSET
			_frame_mags[i] = clampf((db - WEB_MIN_DB) / db_span, 0.0, 1.0)
		if any_input:
			_native_silent_time = 0.0
		else:
			_native_silent_time += SAMPLE_INTERVAL
		return true
	if _js_analyser == null or _js_freq_data == null:
		return false
	_js_analyser.getByteFrequencyData(_js_freq_data)
	var inv_255 := 1.0 / 255.0
	for i in range(span):
		_frame_mags[i] = float(_js_freq_data[str(_min_bin + i)]) * inv_255
	return true


func _notification(what: int) -> void:
	# Release the microphone while the app is in the background; reopen on return.
	if OS.has_feature("web") or not enabled:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED and _native_active:
		_stop_native_capture()
		_native_paused = true
		status = Status.REQUESTING
		status_message = "MIC PAUSED"
		state_changed.emit()
	elif what == NOTIFICATION_APPLICATION_RESUMED and _native_paused:
		_native_paused = false
		_reset_analysis_state()
		_start_native_mic()


func _track_state(state: String, source: String) -> void:
	var tel := get_node_or_null("/root/AppTelemetry")
	if tel != null:
		tel.track("mic_sync", {"state": state, "source": source})


func _js_invoke_method(target: JavaScriptObject, method_name: String, arg: Variant = null) -> bool:
	if target == null:
		return false
	var reflect: Variant = JavaScriptBridge.get_interface("Reflect")
	if not (reflect is JavaScriptObject):
		return false
	var fn: Variant = target[method_name]
	if not (fn is JavaScriptObject):
		return false
	var js_args: Variant = JavaScriptBridge.create_object("Array")
	if not (js_args is JavaScriptObject):
		return false
	if arg != null:
		(js_args as JavaScriptObject).push(arg)
	(reflect as JavaScriptObject).apply(fn, target, js_args)
	return true


func _on_mic_error(args: Array) -> void:
	if not enabled:
		return
	var err_name := ""
	if not args.is_empty() and args[0] is JavaScriptObject:
		var err_obj := args[0] as JavaScriptObject
		err_name = str(err_obj.name)

	if err_name == "NotAllowedError" or err_name == "PermissionDeniedError" or err_name == "SecurityError":
		_fail_and_disable(Status.DENIED, "MIC PERMISSION DENIED  ·  ALLOW MICROPHONE ACCESS TO SYNC")
		return
	if err_name == "NotFoundError" or err_name == "DevicesNotFoundError":
		_fail_and_disable(Status.UNAVAILABLE, "NO MICROPHONE DETECTED  ·  CONNECT AN AUDIO INPUT")
		return

	# Retry once with plain { audio: true } in case browser rejected raw audio constraints
	if not _retried_simple_constraints:
		_retried_simple_constraints = true
		_start_mic_request(true)
		return

	_fail_and_disable(Status.UNAVAILABLE, "MICROPHONE UNAVAILABLE  ·  COULD NOT OPEN AUDIO INPUT")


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


func _stop_mic_stream() -> void:
	_stop_native_capture()
	_awaiting_permission = false
	if _js_source != null:
		_js_invoke_method(_js_source, "disconnect")
		_js_source = null
	if _js_analyser != null:
		_js_invoke_method(_js_analyser, "disconnect")
		_js_analyser = null
	if _js_stream != null:
		_stop_stream_tracks(_js_stream)
		_js_stream = null
	if _js_audio_ctx != null:
		if str(_js_audio_ctx.state) != "closed":
			_js_audio_ctx.close()
		_js_audio_ctx = null
	_js_freq_data = null


func _build_frequency_luts(bin_count: int) -> void:
	var bin_hz := _sample_rate / float(FFT_SIZE)
	_min_bin = clampi(int(floor(55.0 / bin_hz)), 1, bin_count - 2)
	_max_bin = clampi(int(ceil(3600.0 / bin_hz)), _min_bin + 16, bin_count - 1)
	var span := _max_bin - _min_bin + 1

	_prev_mags.resize(span)
	_prev_mags.fill(0.0)
	_bin_pc.resize(span)
	_bin_chroma_w.resize(span)
	_bin_flux_w.resize(span)
	_bin_freq_norm.resize(span)

	var inv_log2 := 1.0 / log(2.0)
	for i in range(span):
		var b := _min_bin + i
		var freq := float(b) * bin_hz
		_bin_freq_norm[i] = clampf((freq - 55.0) / (3600.0 - 55.0), 0.0, 1.0)

		# Rhythmic onset weighting: favor kick/bass (55-260 Hz) and snare/mid (260-1800 Hz)
		if freq <= 260.0:
			_bin_flux_w[i] = 1.65
		elif freq <= 1800.0:
			_bin_flux_w[i] = 1.0
		else:
			_bin_flux_w[i] = 0.35

		# Chromagram mapping: 65 Hz (C2) .. 2200 Hz (C#7), peaking in harmonic core (130..1100 Hz)
		if freq >= 65.0 and freq <= 2200.0:
			var midi_f := 69.0 + 12.0 * log(freq / 440.0) * inv_log2
			var nearest := int(round(midi_f))
			var err := absf(midi_f - float(nearest))
			var tune_w := exp(-err * err * 10.0)
			var band_w := 1.0
			if freq < 130.0:
				band_w = clampf((freq - 65.0) / 65.0, 0.25, 1.0)
			elif freq > 1200.0:
				band_w = clampf(1.0 - (freq - 1200.0) / 1000.0, 0.2, 1.0)
			_bin_pc[i] = posmod(nearest, 12)
			_bin_chroma_w[i] = tune_w * band_w
		else:
			_bin_pc[i] = -1
			_bin_chroma_w[i] = 0.0


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)

	if _awaiting_permission:
		_permission_wait += dt
		if _permission_wait >= NATIVE_PERMISSION_WAIT:
			_fail_and_disable(Status.DENIED, "NO MICROPHONE ANSWER  ·  TAP MIC TO TRY AGAIN")
			return
	if _native_active and _native_silent_time >= NATIVE_NO_INPUT_WAIT:
		_fail_and_disable(Status.UNAVAILABLE, "NO MICROPHONE INPUT  ·  CHECK MIC ACCESS IN SYSTEM SETTINGS")
		return

	if not is_listening():
		mic_level = lerpf(mic_level, 0.0, clampf(dt * 8.0, 0.0, 1.0))
		mic_beat_pulse = lerpf(mic_beat_pulse, 0.0, clampf(dt * 10.0, 0.0, 1.0))
		filter_brightness_offset = lerpf(filter_brightness_offset, 0.0, clampf(dt * 6.0, 0.0, 1.0))
		return

	mic_beat_pulse = maxf(0.0, mic_beat_pulse - dt * 4.5)

	_sample_accum += dt
	if _sample_accum >= SAMPLE_INTERVAL:
		_sample_accum = fmod(_sample_accum, SAMPLE_INTERVAL)
		_analyze_frame()

	_bpm_eval_accum += dt
	if _bpm_eval_accum >= BPM_EVAL_INTERVAL:
		_bpm_eval_accum = 0.0
		_evaluate_bpm()

	_key_eval_accum += dt
	if _key_eval_accum >= KEY_EVAL_INTERVAL:
		_key_eval_accum = 0.0
		_evaluate_key()


func _analyze_frame() -> void:
	var span := _prev_mags.size()
	if span <= 0 or not _fetch_frame_mags(span):
		return

	var energy_sum := 0.0
	var centroid_num := 0.0
	var centroid_den := 0.0001
	var flux_sum := 0.0

	var frame_chroma: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

	for i in range(span):
		var mag := _frame_mags[i]
		var prev := _prev_mags[i]
		_prev_mags[i] = mag

		energy_sum += mag
		centroid_num += mag * _bin_freq_norm[i]
		centroid_den += mag

		var diff := mag - prev
		if diff > 0.012:
			flux_sum += diff * _bin_flux_w[i]

		var pc := _bin_pc[i]
		if pc >= 0 and mag > 0.06:
			var cw := _bin_chroma_w[i]
			frame_chroma[pc] += (mag * mag) * cw

	var avg_energy := energy_sum / float(span)
	var level_norm := clampf((avg_energy - 0.02) * 2.8, 0.0, 1.0)
	mic_level = lerpf(mic_level, level_norm, 0.35)
	has_signal = avg_energy >= NOISE_FLOOR

	if has_signal:
		var inst_centroid := clampf(centroid_num / centroid_den, 0.0, 1.0)
		spectral_centroid = lerpf(spectral_centroid, inst_centroid, 0.16)
		var target_bright := clampf((spectral_centroid - 0.32) * 0.24 + (mic_level - 0.25) * 0.08, -0.10, 0.16)
		filter_brightness_offset = lerpf(filter_brightness_offset, target_bright, 0.10)
	else:
		filter_brightness_offset = lerpf(filter_brightness_offset, 0.0, 0.08)

	# Push spectral flux into rolling 6s ring buffer
	var flux_val := flux_sum / float(span) * 18.0 if has_signal else 0.0
	_flux_ring[_flux_head] = flux_val
	_flux_head = (_flux_head + 1) % FLUX_WINDOW
	if _flux_count < FLUX_WINDOW:
		_flux_count += 1

	# Fast onset pulse detector for visual breathing
	_flux_mean = lerpf(_flux_mean, flux_val, 0.08)
	var dev := flux_val - _flux_mean
	_flux_var = lerpf(_flux_var, dev * dev, 0.08)
	var thresh := _flux_mean + maxf(sqrt(_flux_var) * 1.45, 0.14)
	if has_signal and flux_val > thresh:
		mic_beat_pulse = clampf(maxf(mic_beat_pulse, (flux_val - thresh) * 2.2 + 0.45), 0.0, 1.0)

	# Rolling chromagram accumulation (~2.4s time constant at 30 Hz)
	if has_signal:
		var decay := 0.986
		for p in range(12):
			_chroma_accum[p] = _chroma_accum[p] * decay + frame_chroma[p]
		_chroma_energy_frames += 1
	else:
		for p in range(12):
			_chroma_accum[p] *= 0.992


func _evaluate_bpm() -> void:
	if _flux_count < 75:  # Need at least 2.5 seconds of audio
		return

	# Linearize ring buffer in chronological order
	var n := _flux_count
	var start := (_flux_head - n + FLUX_WINDOW) % FLUX_WINDOW
	var sig := PackedFloat32Array()
	sig.resize(n)
	var total_e := 0.0
	for i in range(n):
		var v := _flux_ring[(start + i) % FLUX_WINDOW]
		sig[i] = v
		total_e += v

	var mean_v := total_e / float(n)
	if mean_v < 0.035:
		bpm_confidence = maxf(0.0, bpm_confidence - 0.08)
		return

	# Adaptive mean subtraction, half-wave rectification & light 3-tap smoothing (prevents fractional-lag peak loss)
	var raw_w := PackedFloat32Array()
	raw_w.resize(n)
	for i in range(n):
		raw_w[i] = maxf(0.0, sig[i] - mean_v * 0.85)
	var energy_sq := 0.0
	for i in range(n):
		var prev_v := raw_w[i - 1] if i > 0 else raw_w[i]
		var next_v := raw_w[i + 1] if i < n - 1 else raw_w[i]
		var wv := 0.22 * prev_v + 0.56 * raw_w[i] + 0.22 * next_v
		sig[i] = wv
		energy_sq += wv * wv
	if energy_sq < 0.01:
		return

	var min_lag := maxi(int(floor(60.0 * SAMPLE_HZ / MAX_BPM)) - 1, 6)
	var max_lag := mini(int(ceil(60.0 * SAMPLE_HZ / MIN_BPM)) + 1, n / 2 - 2)
	if max_lag <= min_lag + 2:
		return

	# Compute normalized autocorrelation for candidate lags + binary beat multiples (2x, 4x)
	var max_ac_lag := mini(max_lag * 4, n - 10)
	var ac := PackedFloat32Array()
	ac.resize(max_ac_lag + 1)
	ac.fill(0.0)

	for lag in range(min_lag - 1, max_ac_lag + 1):
		if lag <= 0 or lag >= n:
			continue
		var sum_xy := 0.0
		var lim := n - lag
		for i in range(lim):
			sum_xy += sig[i] * sig[i + lag]
		ac[lag] = sum_xy / (energy_sq * (float(lim) / float(n)))

	var best_lag := -1
	var best_score := 0.0
	var second_score := 0.0

	for lag in range(min_lag, max_lag + 1):
		var raw_bpm := 60.0 * SAMPLE_HZ / float(lag)
		if raw_bpm < MIN_BPM or raw_bpm > MAX_BPM:
			continue
		# Binary rhythmic reinforcement (1x, 2x, 4x beat periods — avoids 2/3 dotted-tempo false locks)
		var s := ac[lag]
		if lag * 2 <= max_ac_lag:
			s += 0.55 * ac[lag * 2]
		if lag * 4 <= max_ac_lag:
			s += 0.30 * ac[lag * 4]
		# Gentle musical tempo prior centered around 120 BPM
		var log_dist := log(raw_bpm / 120.0)
		var prior := 0.78 + 0.22 * exp(-log_dist * log_dist * 2.6)
		s *= prior

		if s > best_score:
			if best_lag >= 0 and abs(lag - best_lag) > 2:
				second_score = best_score
			best_score = s
			best_lag = lag
		elif abs(lag - best_lag) > 2 and s > second_score:
			second_score = s

	if best_lag < min_lag or best_score < 0.22:
		return

	# Parabolic interpolation around best_lag for sub-BPM precision
	var y_m1 := ac[best_lag - 1]
	var y_0 := ac[best_lag]
	var y_p1 := ac[best_lag + 1]
	var denom := y_m1 - 2.0 * y_0 + y_p1
	var offset := 0.0
	if absf(denom) > 0.0001:
		offset = clampf(0.5 * (y_m1 - y_p1) / denom, -0.5, 0.5)
	var refined_lag := float(best_lag) + offset
	var cand_bpm := clampf(60.0 * SAMPLE_HZ / refined_lag, MIN_BPM, MAX_BPM)

	var margin := clampf((best_score - second_score) / maxf(best_score, 0.001), 0.0, 1.0)
	var conf := clampf(best_score * 0.72 + margin * 0.45, 0.0, 1.0)
	bpm_confidence = lerpf(bpm_confidence, conf, 0.35)

	if conf < 0.34:
		return

	_bpm_history.append(cand_bpm)
	if _bpm_history.size() > 5:
		_bpm_history.pop_front()
	if _bpm_history.size() < 2:
		return

	var sorted_hist := _bpm_history.duplicate()
	sorted_hist.sort()
	var med_bpm: float = float(sorted_hist[sorted_hist.size() / 2])

	# Require reasonable consistency among recent estimates
	var spread := absf(float(sorted_hist[sorted_hist.size() - 1]) - float(sorted_hist[0]))
	if spread > 12.0 and _bpm_history.size() >= 3:
		return

	var rounded_bpm := roundf(med_bpm)
	if detected_bpm <= 0.0:
		detected_bpm = rounded_bpm
	else:
		# Smoothly track tempo changes without erratic jumps
		detected_bpm = lerpf(detected_bpm, rounded_bpm, 0.38)
		if absf(detected_bpm - rounded_bpm) < 0.6:
			detected_bpm = rounded_bpm

	if status != Status.LOCKED:
		status = Status.LOCKED
		status_message = get_lock_badge_text()
		state_changed.emit()

	if _last_emitted_bpm <= 0.0 or absf(detected_bpm - _last_emitted_bpm) >= 1.2:
		_last_emitted_bpm = detected_bpm
		status_message = get_lock_badge_text()
		bpm_locked.emit(detected_bpm, bpm_confidence)


func _evaluate_key() -> void:
	if _chroma_energy_frames < 24:  # Need ~0.8s of pitched audio
		return

	var sum_c := 0.0
	for p in range(12):
		sum_c += _chroma_accum[p]
	if sum_c < 0.25:
		return

	var mean_c := sum_c / 12.0
	var norm_c := PackedFloat32Array()
	norm_c.resize(12)
	var var_c := 0.0
	for p in range(12):
		var d := _chroma_accum[p] - mean_c
		norm_c[p] = d
		var_c += d * d
	if var_c < 0.0001:
		return
	var std_c := sqrt(var_c)

	var best_corr := -2.0
	var second_corr := -2.0
	var best_root := 0
	var best_scale := SynthPresets.ScaleMode.MINOR

	var modal_candidates := [
		[DORIAN_PROFILE, SynthPresets.ScaleMode.DORIAN, 0.94],
		[MIXOLYDIAN_PROFILE, SynthPresets.ScaleMode.MIXOLYDIAN, 0.94],
		[LYDIAN_PROFILE, SynthPresets.ScaleMode.LYDIAN, 0.94],
		[PHRYGIAN_PROFILE, SynthPresets.ScaleMode.PHRYGIAN, 0.94],
		[HARM_MIN_PROFILE, SynthPresets.ScaleMode.HARMONIC_MINOR, 0.94],
	]

	for root in range(12):
		var maj_r := _correlate_profile(norm_c, std_c, MAJOR_PROFILE, root)
		if maj_r > best_corr:
			second_corr = best_corr
			best_corr = maj_r
			best_root = root
			best_scale = SynthPresets.ScaleMode.MAJOR
		elif maj_r > second_corr:
			second_corr = maj_r

		var min_r := _correlate_profile(norm_c, std_c, MINOR_PROFILE, root)
		if min_r > best_corr:
			second_corr = best_corr
			best_corr = min_r
			best_root = root
			best_scale = SynthPresets.ScaleMode.MINOR
		elif min_r > second_corr:
			second_corr = min_r

		for mc in modal_candidates:
			var prof: Array[float] = mc[0]
			var sm: int = int(mc[1])
			var bias: float = float(mc[2])
			var mr := _correlate_profile(norm_c, std_c, prof, root) * bias
			if mr > best_corr:
				second_corr = best_corr
				best_corr = mr
				best_root = root
				best_scale = sm
			elif mr > second_corr:
				second_corr = mr

		# Only consider Pentatonic when >84% of chroma energy sits strictly on the 5 pentatonic degrees
		var penta_sum := (
			_chroma_accum[root]
			+ _chroma_accum[(root + 2) % 12]
			+ _chroma_accum[(root + 4) % 12]
			+ _chroma_accum[(root + 7) % 12]
			+ _chroma_accum[(root + 9) % 12]
		)
		if (penta_sum / sum_c) > 0.84:
			var pen_r := _correlate_profile(norm_c, std_c, PENTA_PROFILE, root) * 1.02
			if pen_r > best_corr:
				second_corr = best_corr
				best_corr = pen_r
				best_root = root
				best_scale = SynthPresets.ScaleMode.PENTATONIC
			elif pen_r > second_corr:
				second_corr = pen_r

	if best_corr < 0.44:
		return

	var margin := clampf(best_corr - second_corr, 0.0, 1.0)
	key_confidence = clampf(best_corr * 0.78 + margin * 1.2, 0.0, 1.0)

	if best_root == _cand_root and best_scale == _cand_scale:
		_cand_streak += 1
	else:
		_cand_root = best_root
		_cand_scale = best_scale
		_cand_streak = 1

	# Require stability (3 consecutive evaluations ~1.5s, or very strong correlation > 0.74)
	if _cand_streak < 3 and best_corr < 0.74:
		return

	detected_root = best_root
	detected_scale = best_scale

	if status != Status.LOCKED:
		status = Status.LOCKED
		status_message = get_lock_badge_text()
		state_changed.emit()

	if detected_root != _last_emitted_root or detected_scale != _last_emitted_scale:
		_last_emitted_root = detected_root
		_last_emitted_scale = detected_scale
		status_message = get_lock_badge_text()
		key_locked.emit(detected_root, detected_scale, key_confidence)


func _correlate_profile(norm_c: PackedFloat32Array, std_c: float, profile: Array[float], root: int) -> float:
	var mean_p := 0.0
	for i in range(12):
		mean_p += profile[i]
	mean_p /= 12.0

	var dot := 0.0
	var var_p := 0.0
	for i in range(12):
		var dp := profile[i] - mean_p
		var_p += dp * dp
		dot += norm_c[(root + i) % 12] * dp
	if var_p < 0.0001:
		return 0.0
	return dot / (std_c * sqrt(var_p))
