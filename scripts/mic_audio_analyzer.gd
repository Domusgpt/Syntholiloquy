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
const FLUX_WINDOW := 240  # 8.0 seconds at 30 Hz
const MIN_BPM := 70.0
const MAX_BPM := 180.0
## Tempo comes from a comb over the onset autocorrelation: for each candidate
## tempo, the mean autocorrelation at 1..COMB_MULTIPLES beat periods (fractional
## lags, interpolated), so the period is measured over many beats rather than
## from one integer lag (one lag step is ~8 BPM near 120 at 30 Hz).
const COMB_MIN_BPM := 60.0
const COMB_MAX_BPM := 190.0
const COMB_STEP_BPM := 0.5
const COMB_MULTIPLES := 8
const COMB_MAX_LAG := 150
const ONSET_SMOOTH_SIGMA := 2.0
## Octave choice (62 vs 124 vs 248 share one beat grid): comb strength times a
## log-normal prior around 120 BPM, half an octave wide.
const TEMPO_PRIOR_BPM := 120.0
const TEMPO_PRIOR_OCTAVES := 0.5
## A tempo is accepted when the two halves of the window agree with each other
## and with the whole (random onsets agree ~4% of the time, music ~60%) and the
## comb peak stands well above the comb's average.
const TEMPO_LOCK_CONFIDENCE := 0.55
const TEMPO_AGREE_TOLERANCE := 0.04
## The onset signal is a per-frame spectrum snapshot. Below ~13 analysed frames
## a second the beat's harmonics alias into the tempo range (a 110 BPM track
## measured as 116), so tempo holds rather than report a wrong value.
const TEMPO_MIN_ANALYSIS_HZ := 13.0
## Key: the chroma integrates over ~15 s so it is the song's pitch content,
## not the chord or note playing now.
const KEY_CHROMA_DECAY := 0.99778  # per 30 Hz step: exp(-1 / (30 * 15))
## A key needs pitch variety: the chroma must spread over at least this many
## pitch classes (exp of its entropy). One held note reads ~4 (its harmonics
## add the fifth and third, which looks like a major chord on that note); a
## song reads 9-11.
const KEY_MIN_PITCH_VARIETY := 6.0
## Moving a locked key: the new key must beat the locked one by this much
## correlation, net, over KEY_SWITCH_EVALS evaluations (~8 s or more; songs
## rarely change key, and RE-CAL starts over at once for a new song), and
## the last ~3 s must themselves have pitch variety (KEY_MIN_PITCH_VARIETY):
## a drone, a held note or one long chord cannot move the key.
const KEY_SWITCH_MARGIN := 0.05
const KEY_SWITCH_EVALS := 16
const KEY_RECENT_DECAY := 0.98895  # per 30 Hz step: exp(-1 / (30 * 3))
## Same notes, new tonic (A MIN -> C MAJ): evaluations in a row (~5 s).
const KEY_TONIC_EVALS := 10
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
var pitch_variety: float = 0.0           # effective pitch classes in the chroma (see KEY_MIN_PITCH_VARIETY)
var recent_pitch_variety: float = 0.0    # the same over the last ~3 s
var _chroma_recent := PackedFloat32Array()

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
var _rhythm_evidence: float = 0.0
var _bpm_eval_phase: int = 0
var _halves := Vector2.ZERO  # tempo of the older and newer half of the window
var _onset_kernel := PackedFloat32Array()
var _steps_ema: float = 1.0
## False while the frame rate is too low to measure tempo (see TEMPO_MIN_ANALYSIS_HZ).
var tempo_frame_rate_ok: bool = true

var _chroma_accum := PackedFloat32Array()
var _chroma_energy_frames: int = 0
var _cand_streak: int = 0
var _tonic_root: int = -1
var _cand_mask: int = -1
var _switch_evidence: float = 0.0
var _tonic_scale: int = -1
var _tonic_streak: int = 0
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
	_chroma_recent.resize(12)
	_chroma_recent.fill(0.0)
	var radius := int(ONSET_SMOOTH_SIGMA * 3.0) + 1
	_onset_kernel.resize(radius * 2 + 1)
	var ksum := 0.0
	for j in range(radius * 2 + 1):
		var u := float(j - radius) / ONSET_SMOOTH_SIGMA
		_onset_kernel[j] = exp(-0.5 * u * u)
		ksum += _onset_kernel[j]
	for j in range(radius * 2 + 1):
		_onset_kernel[j] /= ksum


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
	var low_fps := "TEMPO NEEDS 15+ FPS"
	if not parts.is_empty():
		var prefix := "TRACK · " if auto_track else "LOCKED · "
		if detected_bpm <= 0.0 and not tempo_frame_rate_ok:
			parts.append(low_fps)
		return prefix + " · ".join(parts)
	if not tempo_frame_rate_ok:
		return "MIC LISTENING · " + low_fps
	return "MIC LISTENING..." if has_signal else "MIC LISTENING (PLAY MUSIC)"


## Analysed onset frames per second (30 at 30+ fps, the frame rate below that).
func analysis_rate_hz() -> float:
	return SAMPLE_HZ / maxf(_steps_ema, 1.0)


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
		"analysis_hz": snappedf(analysis_rate_hz(), 0.1),
		"tempo_frame_rate_ok": tempo_frame_rate_ok,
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
	pitch_variety = 0.0
	recent_pitch_variety = 0.0
	_chroma_recent.fill(0.0)
	_flux_ring.fill(0.0)
	_flux_head = 0
	_flux_count = 0
	_flux_mean = 0.0
	_flux_var = 0.001
	_bpm_history.clear()
	_last_emitted_bpm = 0.0
	_rhythm_evidence = 0.0
	_bpm_eval_phase = 0
	_halves = Vector2.ZERO
	_steps_ema = 1.0
	tempo_frame_rate_ok = true
	_chroma_accum.fill(0.0)
	_chroma_energy_frames = 0
	_cand_streak = 0
	_tonic_root = -1
	_cand_mask = -1
	_switch_evidence = 0.0
	_tonic_scale = -1
	_tonic_streak = 0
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

	# The onset signal lives on a fixed 30 Hz time grid whatever the frame
	# rate: one analysis per frame, plus empty slots for the grid steps a slow
	# frame spanned. (Sampling once per frame at an assumed 30 Hz read tempo
	# 3.3x too fast at 9 fps, i.e. 180 BPM for a 124 BPM track.)
	_sample_accum += minf(delta, 0.5)
	if _sample_accum >= SAMPLE_INTERVAL:
		var steps := int(_sample_accum / SAMPLE_INTERVAL)
		_sample_accum -= float(steps) * SAMPLE_INTERVAL
		_steps_ema = lerpf(_steps_ema, float(steps), 0.05)
		_analyze_frame(steps)

	# Tempo work alternates between the window's halves and the whole window,
	# one per half interval, so no single frame pays for all three.
	_bpm_eval_accum += dt
	if _bpm_eval_accum >= BPM_EVAL_INTERVAL * 0.5:
		_bpm_eval_accum = 0.0
		_bpm_eval_phase = 1 - _bpm_eval_phase
		if _bpm_eval_phase == 0:
			_measure_window_halves()
		else:
			_evaluate_bpm()

	_key_eval_accum += dt
	if _key_eval_accum >= KEY_EVAL_INTERVAL:
		_key_eval_accum = 0.0
		_evaluate_key()


func _analyze_frame(steps: int = 1) -> void:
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

		# Chroma from spectral peaks only: a tone's window leakage into the
		# neighbouring bins (which at low frequencies belong to the neighbouring
		# semitones) otherwise smears every note into its neighbours.
		var pc := _bin_pc[i]
		if pc >= 0 and mag > 0.06 and i > 0 and i < span - 1 and mag >= _frame_mags[i - 1] and mag >= _frame_mags[i + 1]:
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
	# This frame's onset goes in the current slot; slots a slow frame skipped
	# stay empty, which keeps lag -> BPM exact.
	var span_slots := clampi(steps, 1, FLUX_WINDOW)
	for k in range(span_slots):
		# The onset happened somewhere in the span: its middle is the best guess.
		_flux_ring[_flux_head] = flux_val if k == (span_slots - 1) / 2 else 0.0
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

	# Rolling chromagram accumulation, ~15 s time constant: long enough to span
	# a chord progression, so the key is the song's and not the current chord's.
	if has_signal:
		var decay := pow(KEY_CHROMA_DECAY, float(steps))
		var decay_recent := pow(KEY_RECENT_DECAY, float(steps))
		for p in range(12):
			_chroma_accum[p] = _chroma_accum[p] * decay + frame_chroma[p] * float(steps)
			_chroma_recent[p] = _chroma_recent[p] * decay_recent + frame_chroma[p] * float(steps)
		_chroma_energy_frames += steps
	else:
		var fade := pow(0.992, float(steps))
		for p in range(12):
			_chroma_accum[p] *= fade
			_chroma_recent[p] *= fade


func _evaluate_bpm() -> void:
	if _flux_count < 75:  # Need at least 2.5 seconds of audio
		return
	var fps_ok := analysis_rate_hz() >= TEMPO_MIN_ANALYSIS_HZ
	if fps_ok != tempo_frame_rate_ok:
		tempo_frame_rate_ok = fps_ok
		status_message = get_lock_badge_text()
		state_changed.emit()
	if not tempo_frame_rate_ok:
		bpm_confidence = maxf(0.0, bpm_confidence - 0.08)
		return

	var sig := _onset_window()
	if sig.is_empty():
		bpm_confidence = maxf(0.0, bpm_confidence - 0.08)
		_rhythm_evidence *= 0.7
		return

	var whole := _tempo_from(sig, 0, sig.size())
	if whole.x <= 0.0:
		return
	var agree := _halves.x > 0.0 and _halves.y > 0.0 and _same_tempo(_halves.x, _halves.y) and _same_tempo(whole.x, _halves.y)
	_rhythm_evidence = lerpf(_rhythm_evidence, 1.0 if agree else 0.0, 0.3)
	var conf := 0.5 * _rhythm_evidence + 0.5 * clampf((whole.y - 1.3) / 1.2, 0.0, 1.0)
	bpm_confidence = lerpf(bpm_confidence, conf, 0.35)
	if conf < TEMPO_LOCK_CONFIDENCE:
		return

	_bpm_history.append(whole.x)
	if _bpm_history.size() > 5:
		_bpm_history.pop_front()
	if _bpm_history.size() < 3:
		return
	var sorted_hist := _bpm_history.duplicate()
	sorted_hist.sort()
	var med_bpm: float = float(sorted_hist[sorted_hist.size() / 2])
	# The three latest accepted estimates must agree within 4%.
	var recent := _bpm_history.slice(_bpm_history.size() - 3)
	if recent.max() - recent.min() > 0.04 * med_bpm:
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

	# Whole-BPM changes reach the synth (a 1.2 threshold left it 1 BPM off).
	if _last_emitted_bpm <= 0.0 or absf(detected_bpm - _last_emitted_bpm) >= 0.95:
		_last_emitted_bpm = detected_bpm
		bpm_locked.emit(detected_bpm, bpm_confidence)
	status_message = get_lock_badge_text()


## The onset ring in chronological order, or empty when it is too quiet to use.
func _onset_window() -> PackedFloat32Array:
	var n := _flux_count
	var start := (_flux_head - n + FLUX_WINDOW) % FLUX_WINDOW
	var sig := PackedFloat32Array()
	sig.resize(n)
	var total_e := 0.0
	for i in range(n):
		var v := _flux_ring[(start + i) % FLUX_WINDOW]
		sig[i] = v
		total_e += v
	if n == 0 or total_e / float(n) < 0.035:
		return PackedFloat32Array()
	return sig


## Tempo of each half of the window, for the agreement test in _evaluate_bpm.
func _measure_window_halves() -> void:
	if _flux_count < 75 or analysis_rate_hz() < TEMPO_MIN_ANALYSIS_HZ:
		return
	var sig := _onset_window()
	if sig.is_empty():
		_halves = Vector2.ZERO
		return
	var half := sig.size() / 2
	_halves = Vector2(_tempo_from(sig, 0, half).x, _tempo_from(sig, half, sig.size()).x)


## Tempo of sig[from, to): Vector2(bpm, comb peak / comb mean), or ZERO.
func _tempo_from(sig: PackedFloat32Array, from: int, to: int) -> Vector2:
	var n := to - from
	if n < 24:
		return Vector2.ZERO
	# Gaussian smoothing (absorbs the onset timing jitter of a frame grid),
	# then mean removal and half-wave rectification.
	var taps := _onset_kernel.size()
	var radius := taps / 2
	var x := PackedFloat32Array()
	x.resize(n)
	var total := 0.0
	for i in range(n):
		var acc := 0.0
		for j in range(taps):
			var src := i + j - radius
			if src >= 0 and src < n:
				acc += sig[from + src] * _onset_kernel[j]
		x[i] = acc
		total += acc
	var mean_x := total / float(n)
	var energy := 0.0
	for i in range(n):
		var v := maxf(0.0, x[i] - mean_x)
		x[i] = v
		energy += v * v
	if energy <= 1e-9:
		return Vector2.ZERO

	# Unbiased autocorrelation, normalised to lag 0.
	var lmax := mini(int(float(n) * 0.75), COMB_MAX_LAG)
	var ac := PackedFloat32Array()
	ac.resize(lmax + 2)
	var a0 := energy / float(n)
	var min_lag := int(60.0 * SAMPLE_HZ / COMB_MAX_BPM)
	for lag in range(min_lag, lmax + 2):
		var s := 0.0
		for i in range(n - lag):
			s += x[i] * x[i + lag]
		ac[lag] = s / float(n - lag) / a0

	var count := int(round((COMB_MAX_BPM - COMB_MIN_BPM) / COMB_STEP_BPM)) + 1
	var sal := PackedFloat32Array()
	sal.resize(count)
	var best_i := 0
	var sum_s := 0.0
	for c in range(count):
		var sv := _comb_salience(ac, lmax, COMB_MIN_BPM + COMB_STEP_BPM * float(c))
		sal[c] = sv
		sum_s += sv
		if sv > sal[best_i]:
			best_i = c
	if sal[best_i] <= 0.0:
		return Vector2.ZERO
	var peak_bpm := COMB_MIN_BPM + COMB_STEP_BPM * float(best_i)
	if best_i > 0 and best_i < count - 1:
		var d := sal[best_i - 1] - 2.0 * sal[best_i] + sal[best_i + 1]
		if absf(d) > 1e-9:
			peak_bpm += COMB_STEP_BPM * clampf(0.5 * (sal[best_i - 1] - sal[best_i + 1]) / d, -0.5, 0.5)

	var best_bpm := 0.0
	var best_score := -1.0
	for m: float in [0.5, 1.0, 2.0]:
		var cand := peak_bpm * m
		if cand < MIN_BPM or cand > MAX_BPM:
			continue
		var octaves := log(cand / TEMPO_PRIOR_BPM) / log(2.0) / TEMPO_PRIOR_OCTAVES
		var score := _comb_salience(ac, lmax, cand) * exp(-0.5 * octaves * octaves)
		if score > best_score:
			best_score = score
			best_bpm = cand
	if best_bpm <= 0.0:
		return Vector2.ZERO
	return Vector2(best_bpm, sal[best_i] / maxf(sum_s / float(count), 1e-6))


## Mean autocorrelation at 1..COMB_MULTIPLES beat periods of a tempo.
func _comb_salience(ac: PackedFloat32Array, lmax: int, bpm: float) -> float:
	var period := 60.0 * SAMPLE_HZ / bpm
	var s := 0.0
	var used := 0
	for k in range(1, COMB_MULTIPLES + 1):
		var lag := period * float(k)
		if lag > float(lmax):
			break
		var i0 := int(lag)
		var f := lag - float(i0)
		s += ac[i0] * (1.0 - f) + ac[i0 + 1] * f
		used += 1
	return s / float(used) if used > 0 else 0.0


static func _same_tempo(a: float, b: float) -> bool:
	for m: float in [0.5, 1.0, 2.0]:
		if absf(a * m - b) / b <= TEMPO_AGREE_TOLERANCE:
			return true
	return false


func _evaluate_key() -> void:
	if _chroma_energy_frames < 120:  # Need ~4 s of pitched audio
		return

	var sum_c := 0.0
	for p in range(12):
		sum_c += _chroma_accum[p]
	if sum_c < 0.25:
		return
	# One note (or a bare interval) is not a key: hold whatever is locked.
	pitch_variety = _pitch_variety(_chroma_accum)
	recent_pitch_variety = _pitch_variety(_chroma_recent)
	if pitch_variety < KEY_MIN_PITCH_VARIETY:
		_cand_streak = 0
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

	var plain_root := -1
	var plain_scale := SynthPresets.ScaleMode.MINOR
	var plain_best := -2.0
	for root in range(12):
		var maj_r := _correlate_profile(norm_c, std_c, MAJOR_PROFILE, root)
		if maj_r > plain_best:
			plain_best = maj_r
			plain_root = root
			plain_scale = SynthPresets.ScaleMode.MAJOR
		if maj_r > best_corr:
			second_corr = best_corr
			best_corr = maj_r
			best_root = root
			best_scale = SynthPresets.ScaleMode.MAJOR
		elif maj_r > second_corr:
			second_corr = maj_r

		var min_r := _correlate_profile(norm_c, std_c, MINOR_PROFILE, root)
		if min_r > plain_best:
			plain_best = min_r
			plain_root = root
			plain_scale = SynthPresets.ScaleMode.MINOR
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

	# Same notes, different centre: prefer the plain major/minor reading unless
	# the mode is clearly stronger (by 0.10). An A minor progression with a
	# loud E minor chord otherwise reads as E Phrygian and moves the root to E.
	if best_scale != SynthPresets.ScaleMode.MAJOR and best_scale != SynthPresets.ScaleMode.MINOR:
		var mode_mask := scale_pitch_mask(best_root, best_scale)
		var plain_corr := -2.0
		for r in range(12):
			for sc: int in [SynthPresets.ScaleMode.MAJOR, SynthPresets.ScaleMode.MINOR]:
				if scale_pitch_mask(r, sc) != mode_mask:
					continue
				var cr := _correlate_profile(norm_c, std_c, MAJOR_PROFILE if sc == SynthPresets.ScaleMode.MAJOR else MINOR_PROFILE, r)
				if cr >= best_corr - 0.10 and cr > plain_corr:
					plain_corr = cr
					best_root = r
					best_scale = sc

	var margin := clampf(best_corr - second_corr, 0.0, 1.0)
	key_confidence = clampf(best_corr * 0.78 + margin * 1.2, 0.0, 1.0)

	var best_mask := scale_pitch_mask(best_root, best_scale)
	if detected_root < 0:
		# First lock: the same set of notes on 4 evaluations in a row (~2 s), or
		# at once on a very strong correlation.
		if best_mask == _cand_mask:
			_cand_streak += 1
		else:
			_cand_mask = best_mask
			_cand_streak = 1
		if _cand_streak < 4 and best_corr < 0.80:
			return
	elif best_mask == scale_pitch_mask(detected_root, detected_scale):
		# Same set of notes as the lock (A MIN vs C MAJ vs E PHRYG): the notes
		# the synth plays are right already. Only the tonic may move, and only
		# when the new reading holds for KEY_TONIC_EVALS evaluations of varied
		# music (after a key change the old song's tonic lingers in the window).
		_switch_evidence = maxf(0.0, _switch_evidence - 1.0)
		if best_root == detected_root and best_scale == detected_scale:
			_tonic_streak = 0
			return
		if best_root == _tonic_root and best_scale == _tonic_scale and recent_pitch_variety >= KEY_MIN_PITCH_VARIETY:
			_tonic_streak += 1
		else:
			_tonic_root = best_root
			_tonic_scale = best_scale
			_tonic_streak = 1 if recent_pitch_variety >= KEY_MIN_PITCH_VARIETY else 0
		if _tonic_streak < KEY_TONIC_EVALS:
			return
		_tonic_streak = 0
	else:
		# A different set of notes. Songs rarely change key, so this takes
		# lasting evidence: the best major/minor reading must beat the locked key
		# by KEY_SWITCH_MARGIN while the last ~3 s have pitch variety (a held
		# note or a drone never counts). Evidence is counted per set of notes
		# (D MIN and A PHRYG are one set) and leaks rather than resets, so one
		# wobbly evaluation does not wipe it.
		var plain_mask := scale_pitch_mask(plain_root, plain_scale)
		var beats := recent_pitch_variety >= KEY_MIN_PITCH_VARIETY and plain_best >= _key_correlation(norm_c, std_c, detected_root, detected_scale) + KEY_SWITCH_MARGIN
		if plain_mask == _cand_mask:
			_switch_evidence = _switch_evidence + 1.0 if beats else maxf(0.0, _switch_evidence - 1.0)
		else:
			_switch_evidence = maxf(0.0, _switch_evidence - 1.0)
			if _switch_evidence <= 0.0:
				_cand_mask = plain_mask
				_switch_evidence = 1.0 if beats else 0.0
		if _switch_evidence < float(KEY_SWITCH_EVALS):
			return
		_switch_evidence = 0.0
		best_root = plain_root
		best_scale = plain_scale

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


## Effective number of pitch classes in a chroma: exp of its entropy (1..12).
static func _pitch_variety(chroma: PackedFloat32Array) -> float:
	var total := 0.0
	for p in range(12):
		total += chroma[p]
	if total <= 0.0:
		return 0.0
	var entropy := 0.0
	for p in range(12):
		var q := chroma[p] / total
		if q > 0.0:
			entropy -= q * log(q)
	return exp(entropy)


## Correlation of the chroma with a key, with the same mode bias the search uses.
func _key_correlation(norm_c: PackedFloat32Array, std_c: float, root: int, scale_mode: int) -> float:
	match scale_mode:
		SynthPresets.ScaleMode.MAJOR:
			return _correlate_profile(norm_c, std_c, MAJOR_PROFILE, root)
		SynthPresets.ScaleMode.MINOR:
			return _correlate_profile(norm_c, std_c, MINOR_PROFILE, root)
		SynthPresets.ScaleMode.DORIAN:
			return _correlate_profile(norm_c, std_c, DORIAN_PROFILE, root) * 0.94
		SynthPresets.ScaleMode.MIXOLYDIAN:
			return _correlate_profile(norm_c, std_c, MIXOLYDIAN_PROFILE, root) * 0.94
		SynthPresets.ScaleMode.LYDIAN:
			return _correlate_profile(norm_c, std_c, LYDIAN_PROFILE, root) * 0.94
		SynthPresets.ScaleMode.PHRYGIAN:
			return _correlate_profile(norm_c, std_c, PHRYGIAN_PROFILE, root) * 0.94
		SynthPresets.ScaleMode.HARMONIC_MINOR:
			return _correlate_profile(norm_c, std_c, HARM_MIN_PROFILE, root) * 0.94
		SynthPresets.ScaleMode.PENTATONIC:
			return _correlate_profile(norm_c, std_c, PENTA_PROFILE, root) * 1.02
	return -2.0


## 12-bit set of the pitch classes in a key (bit n = pitch class n).
static func scale_pitch_mask(root: int, scale_mode: int) -> int:
	var mask := 0
	for iv in SynthPresets.SCALE_INTERVALS.get(scale_mode, []):
		mask |= 1 << posmod(root + int(iv), 12)
	return mask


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
