class_name MidiInputManager
extends Node

## Live Web MIDI API & Native Desktop MIDI Input Manager for Neon Wave Synth.
## Supports USB / Bluetooth hardware MIDI keyboards & controllers with hot-plugging,
## device & channel filtering, velocity curves, Pitch Bend, Mod Wheel (CC1),
## Sustain Pedal (CC64), Filter Cutoff (CC74), Resonance (CC71), and Panic (CC120/123).

signal state_changed
signal devices_changed
signal midi_activity(kind: String, summary: String)
signal cc_param_changed(param_key: String, norm_val: float)

enum Status {
	OFF = 0,
	REQUESTING = 1,
	READY = 2,
	NO_DEVICES = 3,
	DENIED = 4,
	UNAVAILABLE = 5,
}

enum VelocityCurve {
	LINEAR = 0,
	SOFT = 1,
	HARD = 2,
	FIXED = 3,
}

const VELOCITY_CURVE_NAMES := ["LINEAR", "SOFT", "HARD", "FIXED"]
const PITCH_BEND_RANGES: Array[float] = [2.0, 7.0, 12.0]

var synth_engine: SynthEngine
var midi_recorder: MidiRecorder
var step_sequencer: StepSequencer
var chord_memory: ChordMemoryEngine

var status: int = Status.OFF
var status_message: String = "MIDI NOT INITIALIZED"

# Connected input devices: Array of { "id": String, "name": String, "manufacturer": String }
var devices: Array[Dictionary] = []
var selected_device_id: String = ""  # "" = ALL connected devices
var channel_filter: int = 0          # 0 = ALL (1-16), 1..16 = specific MIDI channel
var velocity_curve: int = VelocityCurve.LINEAR
var pitch_bend_range: float = 2.0    # Semitones (+/-2 default, matching MidiRecorder)

# Live incoming telemetry for UI monitor & LEDs
var activity_flash: float = 0.0      # 0..1 fast flash on any incoming MIDI message
var last_message_text: String = "WAITING FOR MIDI INPUT..."
var last_message_kind: String = ""   # "note", "cc", "bend", "panic"
var last_note_name: String = "---"
var last_velocity: int = 0
var cc1_mod: float = 0.0             # 0..1 Mod Wheel
var cc64_sustain: bool = false       # Sustain Pedal active
var cc74_cutoff: float = -1.0        # 0..1 (-1 = untouched)
var cc71_res: float = -1.0           # 0..1 (-1 = untouched)
var pitch_bend_norm: float = 0.0     # -1..1
var active_midi_note_count: int = 0

# Note & Sustain Pedal state tracking
# key = "m_%d_%d" % [channel, note] -> { "note": int, "channel": int, "device_id": String }
var _held_keys: Dictionary = {}
var _sustained_keys: Dictionary = {}
var _native_poll_accum: float = 0.0
var _native_device_names: PackedStringArray = PackedStringArray()
var _native_midi_opened: bool = false

# Web MIDI JavaScriptBridge references (zero eval, strictly get_interface/create_object/create_callback)
var _js_midi_access: JavaScriptObject = null
var _js_bound_ports: Array[JavaScriptObject] = []
var _js_on_access_ok: JavaScriptObject = null
var _js_on_access_err: JavaScriptObject = null
var _js_on_state_change: JavaScriptObject = null
var _js_on_midi_message: JavaScriptObject = null


func _ready() -> void:
	call_deferred("_auto_init_midi")


func _exit_tree() -> void:
	_unbind_web_ports()
	if _js_midi_access != null:
		_js_midi_access.onstatechange = null
		_js_midi_access = null
	if _native_midi_opened and not OS.has_feature("web"):
		OS.close_midi_inputs()
		_native_midi_opened = false


func _auto_init_midi() -> void:
	if not is_inside_tree():
		return
	request_access()


func is_connected_any() -> bool:
	return status == Status.READY and not devices.is_empty()


func get_device_count() -> int:
	return devices.size()


func get_selected_device_name() -> String:
	if selected_device_id.is_empty():
		return "All Devices (%d)" % devices.size() if not devices.is_empty() else "All Devices"
	for d in devices:
		if str(d.get("id", "")) == selected_device_id:
			return str(d.get("name", "MIDI Device"))
	return "All Devices"


func get_status_badge_text() -> String:
	match status:
		Status.REQUESTING:
			return "SCANNING..."
		Status.READY:
			var n := devices.size()
			return "READY · %d %s" % [n, "DEV" if n == 1 else "DEVS"]
		Status.NO_DEVICES:
			return "NO DEVICES"
		Status.DENIED:
			return "DENIED"
		Status.UNAVAILABLE:
			return "UNAVAILABLE"
		_:
			return "IDLE"


func request_access() -> void:
	if OS.has_feature("web"):
		_request_web_midi_access()
	else:
		_init_native_midi()


func _init_native_midi() -> void:
	if DisplayServer.get_name() == "headless":
		status = Status.NO_DEVICES
		status_message = "Connect a USB or Bluetooth MIDI keyboard (Web MIDI active in browser)."
		devices.clear()
		devices_changed.emit()
		state_changed.emit()
		return
	if OS.has_feature("linux") and not FileAccess.file_exists("/dev/snd/seq"):
		status = Status.NO_DEVICES
		status_message = "No MIDI subsystem detected. Connect a USB/Bluetooth MIDI controller in browser."
		devices.clear()
		devices_changed.emit()
		state_changed.emit()
		return
	if not _native_midi_opened:
		OS.open_midi_inputs()
		_native_midi_opened = true
	_refresh_native_devices(true)


func _refresh_native_devices(force_emit: bool = false) -> void:
	var raw_names := OS.get_connected_midi_inputs()
	if not force_emit and raw_names == _native_device_names:
		return
	_native_device_names = raw_names
	devices.clear()
	for i in range(raw_names.size()):
		var dev_name := str(raw_names[i]).strip_edges()
		if dev_name.is_empty():
			dev_name = "MIDI Input %d" % (i + 1)
		devices.append({
			"id": "native_%d" % i,
			"name": dev_name,
			"manufacturer": "",
		})
	_validate_selected_device()
	if devices.is_empty():
		status = Status.NO_DEVICES
		status_message = "Connect a USB or Bluetooth MIDI controller, then click SCAN."
	else:
		status = Status.READY
		status_message = "%d MIDI input %s connected and ready." % [devices.size(), "device" if devices.size() == 1 else "devices"]
	devices_changed.emit()
	state_changed.emit()


func _request_web_midi_access() -> void:
	# If already have access object, just rescan ports cleanly
	if _js_midi_access != null:
		_refresh_web_midi_devices()
		return

	var nav: Variant = JavaScriptBridge.get_interface("navigator")
	if nav == null or not (nav is JavaScriptObject):
		status = Status.UNAVAILABLE
		status_message = "Web MIDI API is unavailable in this browser."
		state_changed.emit()
		return

	var nav_obj := nav as JavaScriptObject
	var req_fn: Variant = nav_obj["requestMIDIAccess"]
	if req_fn == null or not (req_fn is JavaScriptObject):
		status = Status.UNAVAILABLE
		status_message = "Web MIDI is not supported by this browser (use Chrome, Edge, or Firefox over HTTPS)."
		state_changed.emit()
		return

	var opts: Variant = JavaScriptBridge.create_object("Object")
	if opts is JavaScriptObject:
		(opts as JavaScriptObject).sysex = false

	status = Status.REQUESTING
	status_message = "Requesting Web MIDI access..."
	state_changed.emit()

	_js_on_access_ok = JavaScriptBridge.create_callback(_on_web_midi_granted)
	_js_on_access_err = JavaScriptBridge.create_callback(_on_web_midi_error)
	_js_on_state_change = JavaScriptBridge.create_callback(_on_web_midi_state_change)
	_js_on_midi_message = JavaScriptBridge.create_callback(_on_web_midi_message)

	var promise: Variant = null
	var reflect: Variant = JavaScriptBridge.get_interface("Reflect")
	if reflect is JavaScriptObject:
		var js_args: Variant = JavaScriptBridge.create_object("Array")
		if js_args is JavaScriptObject:
			if opts is JavaScriptObject:
				(js_args as JavaScriptObject).push(opts)
			promise = (reflect as JavaScriptObject).apply(req_fn, nav_obj, js_args)

	if promise is JavaScriptObject:
		var p_obj := promise as JavaScriptObject
		var chained: Variant = p_obj.then(_js_on_access_ok)
		if chained is JavaScriptObject:
			(chained as JavaScriptObject).catch(_js_on_access_err)
		else:
			p_obj.catch(_js_on_access_err)
	else:
		status = Status.UNAVAILABLE
		status_message = "Web MIDI access could not be initialized."
		state_changed.emit()


func _on_web_midi_granted(args: Array) -> void:
	if args.is_empty() or not (args[0] is JavaScriptObject):
		status = Status.UNAVAILABLE
		status_message = "Web MIDI returned an invalid access handle."
		state_changed.emit()
		return

	_js_midi_access = args[0] as JavaScriptObject
	_js_midi_access.onstatechange = _js_on_state_change
	_refresh_web_midi_devices()


func _on_web_midi_error(args: Array) -> void:
	var err_name := ""
	if not args.is_empty() and args[0] is JavaScriptObject:
		var err_obj := args[0] as JavaScriptObject
		err_name = str(err_obj.name)

	if err_name == "SecurityError" or err_name == "NotAllowedError":
		status = Status.DENIED
		status_message = "MIDI permission denied. Allow MIDI access in your browser and press SCAN."
	else:
		status = Status.UNAVAILABLE
		status_message = "Web MIDI unavailable in this environment (%s)." % (err_name if not err_name.is_empty() else "blocked")
	devices.clear()
	devices_changed.emit()
	state_changed.emit()


func _on_web_midi_state_change(args: Array) -> void:
	if not args.is_empty() and args[0] is JavaScriptObject:
		var ev := args[0] as JavaScriptObject
		var port: Variant = ev.port
		if port is JavaScriptObject:
			var p_obj := port as JavaScriptObject
			if str(p_obj.type) == "input" and str(p_obj.state) == "disconnected":
				_release_notes_for_device(str(p_obj.id))
	_refresh_web_midi_devices()


func _unbind_web_ports() -> void:
	for p in _js_bound_ports:
		if p != null:
			p.onmidimessage = null
	_js_bound_ports.clear()


func _refresh_web_midi_devices() -> void:
	if _js_midi_access == null:
		return

	_unbind_web_ports()
	devices.clear()

	var inputs_map: Variant = _js_midi_access.inputs
	var array_ctor: Variant = JavaScriptBridge.get_interface("Array")
	if inputs_map is JavaScriptObject and array_ctor is JavaScriptObject:
		var values_iter: Variant = (inputs_map as JavaScriptObject).values()
		var ports_arr: Variant = (array_ctor as JavaScriptObject).from(values_iter)
		if ports_arr is JavaScriptObject:
			var arr_obj := ports_arr as JavaScriptObject
			var count := int(arr_obj.length)
			for i in range(count):
				var port_v: Variant = arr_obj[str(i)]
				if not (port_v is JavaScriptObject):
					continue
				var port := port_v as JavaScriptObject
				if str(port.state) != "connected":
					continue
				var pid := str(port.id)
				var pname := str(port.name).strip_edges()
				var pman := str(port.manufacturer).strip_edges()
				if pname.is_empty():
					pname = "MIDI Input %d" % (devices.size() + 1)
				devices.append({
					"id": pid,
					"name": pname,
					"manufacturer": pman,
				})
				port.onmidimessage = _js_on_midi_message
				_js_bound_ports.append(port)

	_validate_selected_device()
	if devices.is_empty():
		status = Status.NO_DEVICES
		status_message = "Web MIDI ready — connect a USB or Bluetooth MIDI keyboard."
	else:
		status = Status.READY
		status_message = "%d MIDI input %s connected (hot-plug active)." % [devices.size(), "device" if devices.size() == 1 else "devices"]
	devices_changed.emit()
	state_changed.emit()


func _validate_selected_device() -> void:
	if selected_device_id.is_empty():
		return
	for d in devices:
		if str(d.get("id", "")) == selected_device_id:
			return
	# Previously selected device was disconnected -> gracefully fall back to All Devices
	selected_device_id = ""


func _on_web_midi_message(args: Array) -> void:
	if args.is_empty() or not (args[0] is JavaScriptObject):
		return
	var ev := args[0] as JavaScriptObject
	var dev_id := ""
	var dev_name := "MIDI"
	var target: Variant = ev.currentTarget
	if not (target is JavaScriptObject):
		target = ev.target
	if target is JavaScriptObject:
		var t_obj := target as JavaScriptObject
		dev_id = str(t_obj.id)
		dev_name = str(t_obj.name)

	var data: Variant = ev.data
	if not (data is JavaScriptObject):
		return
	var d_obj := data as JavaScriptObject
	var d_len := int(d_obj.length)
	if d_len < 1:
		return
	var status_b := int(d_obj["0"]) & 0xFF
	var data1 := (int(d_obj["1"]) & 0x7F) if d_len >= 2 else 0
	var data2 := (int(d_obj["2"]) & 0x7F) if d_len >= 3 else 0
	_handle_raw_midi(status_b, data1, data2, dev_id, dev_name)


func _input(event: InputEvent) -> void:
	if OS.has_feature("web"):
		return
	if event is InputEventMIDI:
		var me := event as InputEventMIDI
		var ch := clampi(me.channel, 0, 15)
		var msg := me.message
		var status_b := 0
		var d1 := 0
		var d2 := 0
		match msg:
			MIDI_MESSAGE_NOTE_ON:
				status_b = 0x90 | ch
				d1 = me.pitch & 0x7F
				d2 = me.velocity & 0x7F
			MIDI_MESSAGE_NOTE_OFF:
				status_b = 0x80 | ch
				d1 = me.pitch & 0x7F
				d2 = me.velocity & 0x7F
			MIDI_MESSAGE_CONTROL_CHANGE:
				status_b = 0xB0 | ch
				d1 = me.controller_number & 0x7F
				d2 = me.controller_value & 0x7F
			MIDI_MESSAGE_PITCH_BEND:
				status_b = 0xE0 | ch
				var pb := clampi(me.pitch, 0, 16383)
				d1 = pb & 0x7F
				d2 = (pb >> 7) & 0x7F
			_:
				return
		_handle_raw_midi(status_b, d1, d2, "native_0", "MIDI Input")


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	if activity_flash > 0.0:
		activity_flash = maxf(0.0, activity_flash - dt * 3.8)
	if _native_midi_opened and not OS.has_feature("web"):
		_native_poll_accum += dt
		if _native_poll_accum >= 2.0:
			_native_poll_accum = 0.0
			_refresh_native_devices(false)


func set_selected_device(device_id: String) -> void:
	if selected_device_id == device_id:
		return
	panic_all_notes_off(false)
	selected_device_id = device_id
	state_changed.emit()


func set_channel_filter(ch: int) -> void:
	var next_ch := clampi(ch, 0, 16)
	if channel_filter == next_ch:
		return
	panic_all_notes_off(false)
	channel_filter = next_ch
	state_changed.emit()


func set_velocity_curve(curve: int) -> void:
	velocity_curve = clampi(curve, 0, VELOCITY_CURVE_NAMES.size() - 1)
	state_changed.emit()


func cycle_velocity_curve() -> void:
	set_velocity_curve((velocity_curve + 1) % VELOCITY_CURVE_NAMES.size())


func set_pitch_bend_range(semi: float) -> void:
	pitch_bend_range = clampf(semi, 1.0, 24.0)
	if synth_engine != null:
		synth_engine.midi_pitch_bend = pitch_bend_norm * pitch_bend_range
	state_changed.emit()


func cycle_pitch_bend_range() -> void:
	var idx := 0
	for i in range(PITCH_BEND_RANGES.size()):
		if absf(PITCH_BEND_RANGES[i] - pitch_bend_range) < 0.25:
			idx = i
			break
	set_pitch_bend_range(PITCH_BEND_RANGES[(idx + 1) % PITCH_BEND_RANGES.size()])


func inject_midi_message(status_byte: int, data1: int, data2: int = 0, device_id: String = "virtual", device_name: String = "Virtual MIDI") -> void:
	_handle_raw_midi(status_byte & 0xFF, data1 & 0x7F, data2 & 0x7F, device_id, device_name)


func _apply_velocity_curve(raw_vel: int) -> float:
	var lin := clampf(float(clampi(raw_vel, 1, 127)) / 127.0, 0.01, 1.0)
	match velocity_curve:
		VelocityCurve.SOFT:
			return pow(lin, 0.62)
		VelocityCurve.HARD:
			return pow(lin, 1.65)
		VelocityCurve.FIXED:
			return 0.92
		_:
			return lin


func _handle_raw_midi(status_byte: int, data1: int, data2: int, device_id: String, _device_name: String) -> void:
	# Handle MIDI Real-Time Transport Start / Continue / Stop (0xFA..0xFC); ignore clock pulses & active sensing
	if status_byte >= 0xF0:
		if status_byte == 0xFA or status_byte == 0xFB or status_byte == 0xFC:
			if step_sequencer != null:
				step_sequencer.handle_midi_transport(status_byte)
			var t_lbl := "MIDI START" if status_byte == 0xFA else ("MIDI CONTINUE" if status_byte == 0xFB else "MIDI STOP")
			_record_activity("cc", "%s · SEQ SYNC" % t_lbl)
		return

	# Device filter
	if not selected_device_id.is_empty() and not device_id.is_empty() and device_id != selected_device_id:
		return

	var msg_type := status_byte & 0xF0
	var ch_num := (status_byte & 0x0F) + 1  # 1..16

	# Channel filter (0 = ALL)
	if channel_filter > 0 and ch_num != channel_filter:
		return

	if synth_engine != null:
		synth_engine.ensure_audio_started()

	match msg_type:
		0x90:  # Note On (or Note Off when velocity == 0)
			if data2 > 0:
				_handle_note_on(ch_num, data1, data2, device_id)
			else:
				_handle_note_off(ch_num, data1)
		0x80:  # Note Off
			_handle_note_off(ch_num, data1)
		0xE0:  # Pitch Bend (14-bit: LSB=data1, MSB=data2)
			var raw_pb := ((data2 & 0x7F) << 7) | (data1 & 0x7F)
			var norm_pb := clampf((float(raw_pb) - 8192.0) / 8192.0, -1.0, 1.0)
			if absf(norm_pb) < 0.004:
				norm_pb = 0.0
			pitch_bend_norm = norm_pb
			var semi := norm_pb * pitch_bend_range
			if synth_engine != null:
				synth_engine.midi_pitch_bend = semi
			_record_activity("bend", "BEND %+.2fst · CH %d" % [semi, ch_num])
		0xB0:  # Control Change
			_handle_control_change(ch_num, data1, data2)


func _handle_note_on(ch_num: int, note: int, vel: int, device_id: String) -> void:
	var key := "midi_%d_%d" % [ch_num, note]
	_sustained_keys.erase(key)
	_held_keys[key] = {
		"note": note,
		"channel": ch_num,
		"device_id": device_id,
	}
	active_midi_note_count = _held_keys.size() + _sustained_keys.size()

	var vel_norm := _apply_velocity_curve(vel)
	var note_label := SynthPresets.midi_to_note_name(float(note))
	last_note_name = note_label
	last_velocity = vel

	var seq_consumed := false
	if step_sequencer != null:
		var eff_note := note
		if synth_engine != null:
			eff_note = clampi(int(round(SynthPresets.snap_midi_to_scale(float(note + synth_engine.octave * 12), synth_engine.scale_mode, synth_engine.root_semitone))), 0, 127)
		seq_consumed = step_sequencer.handle_midi_note_on(eff_note, vel_norm)

	var cm_consumed := false
	if not seq_consumed and chord_memory != null:
		var eff_cm_note := float(note + (synth_engine.octave * 12 if synth_engine != null else 0))
		if synth_engine != null and synth_engine.scale_mode != SynthPresets.ScaleMode.FREE:
			eff_cm_note = SynthPresets.snap_midi_to_scale(eff_cm_note, synth_engine.scale_mode, synth_engine.root_semitone)
		cm_consumed = chord_memory.handle_single_note_on(key, eff_cm_note, vel_norm)

	if synth_engine != null and not seq_consumed and not cm_consumed:
		synth_engine.trigger_midi_note(key, note, vel_norm)

	var suffix := " [SEQ TRIG]" if seq_consumed else (" [CHORD MEM]" if cm_consumed else (" [ARP]" if (synth_engine != null and synth_engine.arp_enabled) else ""))
	_record_activity("note", "NOTE ON %s (%d)%s · VEL %d · CH %d" % [note_label, note, suffix, vel, ch_num])


func _handle_note_off(ch_num: int, note: int) -> void:
	var key := "midi_%d_%d" % [ch_num, note]
	var info: Dictionary = {}
	if _held_keys.has(key):
		info = _held_keys[key] as Dictionary
		_held_keys.erase(key)

	if cc64_sustain:
		if not info.is_empty():
			_sustained_keys[key] = info
		else:
			_sustained_keys[key] = {"note": note, "channel": ch_num, "device_id": ""}
	else:
		_sustained_keys.erase(key)
		var cm_released := false
		if chord_memory != null:
			cm_released = chord_memory.handle_single_note_off(key)
		if synth_engine != null and not cm_released:
			synth_engine.release_midi_note(key, false)

	active_midi_note_count = _held_keys.size() + _sustained_keys.size()
	var note_label := SynthPresets.midi_to_note_name(float(note))
	_record_activity("note", "NOTE OFF %s (%d)%s · CH %d" % [note_label, note, " [SUS]" if cc64_sustain else "", ch_num])


func _handle_control_change(ch_num: int, cc_num: int, val: int) -> void:
	var norm := clampf(float(val) / 127.0, 0.0, 1.0)
	match cc_num:
		1:  # Mod Wheel -> Vibrato & LFO depth
			cc1_mod = norm
			if synth_engine != null:
				synth_engine.midi_mod_wheel = norm
			_record_activity("cc", "CC1 MOD %d%% · CH %d" % [int(round(norm * 100.0)), ch_num])
		64:  # Sustain Pedal
			var down := val >= 64
			var was_down := cc64_sustain
			cc64_sustain = down
			if was_down and not down:
				_release_sustained_notes()
			_record_activity("cc", "CC64 SUSTAIN %s · CH %d" % ["ON" if down else "OFF", ch_num])
		74:  # Brightness / Filter Cutoff
			cc74_cutoff = norm
			var mapped_cut := clampf(lerpf(0.02, 0.98, norm), 0.02, 0.98)
			if synth_engine != null:
				synth_engine.filter_cutoff = mapped_cut
			cc_param_changed.emit("cutoff", mapped_cut)
			_record_activity("cc", "CC74 CUTOFF %d%% · CH %d" % [int(round(norm * 100.0)), ch_num])
		71:  # Resonance
			cc71_res = norm
			var mapped_res := clampf(norm * 0.94, 0.0, 0.94)
			if synth_engine != null:
				synth_engine.filter_res = mapped_res
			cc_param_changed.emit("res", mapped_res)
			_record_activity("cc", "CC71 RES %d%% · CH %d" % [int(round(norm * 100.0)), ch_num])
		120, 123:  # All Sound Off / All Notes Off
			panic_all_notes_off(true)
			_record_activity("panic", "CC%d ALL NOTES OFF · CH %d" % [cc_num, ch_num])
		_:
			_record_activity("cc", "CC%d = %d · CH %d" % [cc_num, val, ch_num])


func _release_sustained_notes() -> void:
	var keys := _sustained_keys.keys()
	_sustained_keys.clear()
	for k_var in keys:
		var k := str(k_var)
		if not _held_keys.has(k) and synth_engine != null:
			synth_engine.release_midi_note(k, false)
	active_midi_note_count = _held_keys.size()


func _release_notes_for_device(device_id: String) -> void:
	if device_id.is_empty():
		return
	var held_keys := _held_keys.keys()
	for k_var in held_keys:
		var k := str(k_var)
		var info: Dictionary = _held_keys[k] as Dictionary
		if str(info.get("device_id", "")) == device_id:
			_held_keys.erase(k)
			if synth_engine != null:
				synth_engine.release_midi_note(k, true)
	var sus_keys := _sustained_keys.keys()
	for k_var in sus_keys:
		var k := str(k_var)
		var info: Dictionary = _sustained_keys[k] as Dictionary
		if str(info.get("device_id", "")) == device_id:
			_sustained_keys.erase(k)
			if synth_engine != null:
				synth_engine.release_midi_note(k, true)
	active_midi_note_count = _held_keys.size() + _sustained_keys.size()


func panic_all_notes_off(emit_monitor: bool = true) -> void:
	_held_keys.clear()
	_sustained_keys.clear()
	cc64_sustain = false
	cc1_mod = 0.0
	pitch_bend_norm = 0.0
	active_midi_note_count = 0
	if synth_engine != null:
		synth_engine.midi_pitch_bend = 0.0
		synth_engine.midi_mod_wheel = 0.0
		synth_engine.release_all_midi_voices()
	if emit_monitor:
		_record_activity("panic", "PANIC · ALL MIDI NOTES RELEASED")
	state_changed.emit()


func _record_activity(kind: String, summary: String) -> void:
	activity_flash = 1.0
	last_message_kind = kind
	last_message_text = summary
	midi_activity.emit(kind, summary)
