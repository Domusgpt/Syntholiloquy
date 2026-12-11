class_name GyroController
extends Node

@export var enabled: bool = true
@export var sensitivity: float = 1.0

var has_hardware_sensor: bool = false
var web_sensor_active: bool = false
var permission_state: String = "unknown"  # unknown, prompt, granted, denied, unsupported
var tilt_x: float = 0.0          # -1.0 .. 1.0 (roll -> pitch bend)
var tilt_y: float = 0.0          # -1.0 .. 1.0 (pitch -> filter & echo/reverb depth)
var vibrato_amount: float = 0.0  # 0.0 .. 1.0 (gyro shake / Spacebar)

# Desktop fallback modulation state
var _desktop_bend: float = 0.0
var _desktop_filter: float = 0.0
var _desktop_vib: float = 0.0

# Calibration baseline for mobile web orientation (degrees)
var _baseline_roll_deg: float = 0.0
var _baseline_pitch_deg: float = 0.0
var _web_calibrated: bool = false
var _last_web_roll_deg: float = 0.0
var _last_web_pitch_deg: float = 0.0
var _web_bridge_ready: bool = false
var _js_gyro: JavaScriptObject = null
var _web_poll_accum: float = 0.0
var _last_web_data: Dictionary = {}

# Calibration baseline for native accelerometer/gravity
var _baseline_accel := Vector3(0.0, -9.8, 0.0)
var _native_calibrated: bool = false
var _smooth_gyro_energy: float = 0.0
var _smooth_hw_x: float = 0.0
var _smooth_hw_y: float = 0.0

const WEB_GYRO_JS := """
(function() {
  if (window.__neonGyro && window.__neonGyro._initialized) {
    return window.__neonGyro.perm;
  }
  var g = {
    _initialized: true,
    hasData: 0,
    rollDeg: 0,
    pitchDeg: 0,
    rotSpeed: 0,
    perm: 'unknown',
    listenersAttached: false,
    _lastRoll: 0,
    _lastPitch: 0,
    _lastOrientTs: 0,
    _motionRot: 0,
    _orientRot: 0,
    _promptedOnce: false,

    _getScreenAngle: function() {
      try {
        if (window.screen && window.screen.orientation && typeof window.screen.orientation.angle === 'number') {
          return window.screen.orientation.angle;
        }
      } catch (e) {}
      if (typeof window.orientation === 'number') {
        return window.orientation;
      }
      return 0;
    },

    _onOrient: function(e) {
      if (e.beta === null && e.gamma === null) return;
      var beta = (typeof e.beta === 'number' && isFinite(e.beta)) ? e.beta : 0;
      var gamma = (typeof e.gamma === 'number' && isFinite(e.gamma)) ? e.gamma : 0;
      var ang = g._getScreenAngle();
      var roll = gamma;
      var pitch = beta;
      if (ang === 90 || ang === -270) {
        roll = beta;
        pitch = -gamma;
      } else if (ang === -90 || ang === 270) {
        roll = -beta;
        pitch = gamma;
      } else if (ang === 180 || ang === -180) {
        roll = -gamma;
        pitch = -beta;
      }
      var now = performance.now();
      if (g._lastOrientTs > 0) {
        var dt = Math.max(0.008, (now - g._lastOrientTs) * 0.001);
        var dr = roll - g._lastRoll;
        if (dr > 180) dr -= 360;
        if (dr < -180) dr += 360;
        var dp = pitch - g._lastPitch;
        if (dp > 180) dp -= 360;
        if (dp < -180) dp += 360;
        // Convert deg/s to approx rad/s
        var degPerSec = Math.sqrt(dr * dr + dp * dp) / dt;
        g._orientRot = degPerSec * 0.0174533;
      }
      g._lastRoll = roll;
      g._lastPitch = pitch;
      g._lastOrientTs = now;
      g.rollDeg = roll;
      g.pitchDeg = pitch;
      g.rotSpeed = Math.max(g._motionRot, g._orientRot);
      g.hasData = 1;
      if (g.perm !== 'granted') g.perm = 'granted';
    },

    _onMotion: function(e) {
      var mag = 0;
      var rr = e.rotationRate;
      if (rr && (rr.alpha !== null || rr.beta !== null || rr.gamma !== null)) {
        var a = rr.alpha || 0;
        var b = rr.beta || 0;
        var c = rr.gamma || 0;
        // Web rotationRate is in deg/s -> convert to rad/s
        mag = Math.sqrt(a * a + b * b + c * c) * 0.0174533;
      } else if (e.acceleration && (e.acceleration.x !== null || e.acceleration.y !== null)) {
        var ax = e.acceleration.x || 0;
        var ay = e.acceleration.y || 0;
        var az = e.acceleration.z || 0;
        mag = Math.sqrt(ax * ax + ay * ay + az * az) * 0.35;
      }
      g._motionRot = mag;
      g.rotSpeed = Math.max(g._motionRot, g._orientRot);
      if (e.accelerationIncludingGravity && !g.hasData) {
        var ag = e.accelerationIncludingGravity;
        if (ag.x !== null && ag.y !== null && ag.z !== null) {
          var len = Math.sqrt(ag.x * ag.x + ag.y * ag.y + ag.z * ag.z);
          if (len > 2.0) {
            var ang = g._getScreenAngle();
            var gx = ag.x, gy = ag.y, gz = ag.z;
            var rx = gx, ry = gy;
            if (ang === 90 || ang === -270) { rx = -gy; ry = gx; }
            else if (ang === -90 || ang === 270) { rx = gy; ry = -gx; }
            else if (ang === 180 || ang === -180) { rx = -gx; ry = -gy; }
            g.rollDeg = Math.atan2(rx, Math.sqrt(ry * ry + gz * gz)) * 57.2958;
            g.pitchDeg = Math.atan2(ry, Math.sqrt(rx * rx + gz * gz)) * 57.2958;
            g.hasData = 1;
          }
        }
      }
    },

    attach: function() {
      if (g.listenersAttached) return;
      g.listenersAttached = true;
      window.addEventListener('deviceorientation', g._onOrient, true);
      window.addEventListener('devicemotion', g._onMotion, true);
    },

    requestPermission: function() {
      var hasOrientReq = (typeof DeviceOrientationEvent !== 'undefined' && typeof DeviceOrientationEvent.requestPermission === 'function');
      var hasMotionReq = (typeof DeviceMotionEvent !== 'undefined' && typeof DeviceMotionEvent.requestPermission === 'function');
      if (!hasOrientReq && !hasMotionReq) {
        g.attach();
        if (g.perm === 'unknown') g.perm = 'granted';
        return g.perm;
      }
      g._promptedOnce = true;
      try {
        if (hasOrientReq) {
          DeviceOrientationEvent.requestPermission().then(function(state) {
            if (state === 'granted') {
              g.perm = 'granted';
              g.attach();
            } else {
              g.perm = 'denied';
            }
          }).catch(function() {
            // Keep 'prompt' if called outside a valid user gesture so next tap retries
            if (g.perm !== 'granted') g.perm = 'prompt';
          });
        }
        if (hasMotionReq) {
          DeviceMotionEvent.requestPermission().then(function(state) {
            if (state === 'granted') {
              g.attach();
            }
          }).catch(function() {});
        }
      } catch (e) {
        if (g.perm !== 'granted') g.perm = 'prompt';
      }
      return g.perm;
    },

    poll: function() {
      // Decay orientRot gently when orientation events pause
      g._orientRot *= 0.90;
      g._motionRot *= 0.92;
      g.rotSpeed = Math.max(g._motionRot, g._orientRot);
      return g.hasData + ',' + g.rollDeg.toFixed(3) + ',' + g.pitchDeg.toFixed(3) + ',' + g.rotSpeed.toFixed(3) + ',' + g.perm;
    }
  };

  if (typeof DeviceOrientationEvent === 'undefined' && typeof DeviceMotionEvent === 'undefined') {
    g.perm = 'unsupported';
  } else if (typeof DeviceOrientationEvent !== 'undefined' && typeof DeviceOrientationEvent.requestPermission === 'function') {
    g.perm = 'prompt';
    // Capture first real DOM user gesture on iOS 13+ so requestPermission() runs synchronously in the gesture
    var onGesture = function() {
      if (g.perm === 'granted') {
        window.removeEventListener('touchend', onGesture, true);
        window.removeEventListener('pointerup', onGesture, true);
        window.removeEventListener('click', onGesture, true);
        return;
      }
      g.requestPermission();
    };
    window.addEventListener('touchend', onGesture, true);
    window.addEventListener('pointerup', onGesture, true);
    window.addEventListener('click', onGesture, true);
  } else {
    g.perm = 'granted';
    g.attach();
  }

  window.__neonGyro = g;
  return g.perm;
})();
"""


func _ready() -> void:
	if OS.has_feature("web"):
		_init_web_gyro()


func _init_web_gyro() -> void:
	var result: Variant = JavaScriptBridge.eval(WEB_GYRO_JS, true)
	_web_bridge_ready = true
	var win := JavaScriptBridge.get_interface("window")
	if win != null:
		var g: Variant = win.__neonGyro
		if g is JavaScriptObject:
			_js_gyro = g as JavaScriptObject
	if result is String and not (result as String).is_empty():
		permission_state = result as String


func request_web_permission() -> void:
	if not OS.has_feature("web"):
		return
	if not _web_bridge_ready:
		_init_web_gyro()
	var result: Variant = ""
	if _js_gyro != null:
		result = _js_gyro.requestPermission()
	else:
		result = JavaScriptBridge.eval("window.__neonGyro ? window.__neonGyro.requestPermission() : 'unsupported'", true)
	if result is String and not (result as String).is_empty():
		permission_state = result as String


func recenter() -> void:
	if web_sensor_active:
		_baseline_roll_deg = _last_web_roll_deg
		_baseline_pitch_deg = _last_web_pitch_deg
		_web_calibrated = true
	var accel := _read_gravity_or_accel()
	if accel.length() > 0.5:
		_baseline_accel = accel
		_native_calibrated = true
	_desktop_bend = 0.0
	_desktop_filter = 0.0
	_desktop_vib = 0.0
	_smooth_hw_x = 0.0
	_smooth_hw_y = 0.0
	_smooth_gyro_energy = 0.0


func nudge_desktop_filter(delta_amount: float) -> void:
	_desktop_filter = clampf(_desktop_filter + delta_amount, -1.0, 1.0)


func _read_gravity_or_accel() -> Vector3:
	var g := Input.get_gravity()
	if g.length() > 0.2:
		return g
	return Input.get_accelerometer()


func _angle_diff_deg(current_deg: float, baseline_deg: float) -> float:
	var d := current_deg - baseline_deg
	while d > 180.0:
		d -= 360.0
	while d < -180.0:
		d += 360.0
	return d


func _apply_deadzone(val: float, dz: float) -> float:
	if absf(val) <= dz:
		return 0.0
	return signf(val) * (absf(val) - dz) / (1.0 - dz)


func _poll_web_gyro() -> Dictionary:
	if not _web_bridge_ready:
		return {}
	var raw: Variant = ""
	if _js_gyro != null:
		raw = _js_gyro.poll()
	else:
		raw = JavaScriptBridge.eval("window.__neonGyro ? window.__neonGyro.poll() : ''", true)
	if not (raw is String):
		return {}
	var s := raw as String
	if s.is_empty():
		return {}
	var parts := s.split(",")
	if parts.size() < 5:
		return {}
	permission_state = parts[4]
	return {
		"has_data": parts[0] == "1",
		"roll_deg": float(parts[1]),
		"pitch_deg": float(parts[2]),
		"rot_speed": float(parts[3]),
	}


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)

	# 1. Hardware Gyroscope & Orientation (Web JavaScriptBridge first, native Godot Input fallback)
	var hw_x := 0.0
	var hw_y := 0.0
	var hw_vib := 0.0

	var used_web := false
	if OS.has_feature("web") and _web_bridge_ready:
		_web_poll_accum += dt
		if _web_poll_accum >= 0.032 or _last_web_data.is_empty():
			_web_poll_accum = 0.0
			_last_web_data = _poll_web_gyro()
		var web_data := _last_web_data
		if bool(web_data.get("has_data", false)):
			used_web = true
			web_sensor_active = true
			has_hardware_sensor = true
			var roll_deg: float = float(web_data["roll_deg"])
			var pitch_deg: float = float(web_data["pitch_deg"])
			var rot_speed: float = float(web_data["rot_speed"])
			_last_web_roll_deg = roll_deg
			_last_web_pitch_deg = pitch_deg

			if not _web_calibrated:
				_baseline_roll_deg = roll_deg
				_baseline_pitch_deg = pitch_deg
				_web_calibrated = true

			if enabled:
				# ~32 degrees of comfortable wrist tilt reaches full modulation at 1.0x sensitivity
				var d_roll := _angle_diff_deg(roll_deg, _baseline_roll_deg)
				var d_pitch := _angle_diff_deg(pitch_deg, _baseline_pitch_deg)
				var norm_x := _apply_deadzone(clampf(d_roll / 32.0, -1.0, 1.0), 0.04)
				# Tilting top of device up/back increases filter & ambient space (+Y)
				var norm_y := _apply_deadzone(clampf(-d_pitch / 32.0, -1.0, 1.0), 0.04)
				hw_x = clampf(norm_x * sensitivity, -1.0, 1.0)
				hw_y = clampf(norm_y * sensitivity, -1.0, 1.0)
				var gyro_mag := clampf((rot_speed - 0.18) * 0.36 * sensitivity, 0.0, 1.0)
				_smooth_gyro_energy = lerpf(_smooth_gyro_energy, gyro_mag, 1.0 - exp(-dt * 14.0))
				hw_vib = _smooth_gyro_energy
			else:
				_smooth_gyro_energy = lerpf(_smooth_gyro_energy, 0.0, 1.0 - exp(-dt * 11.0))

	if not used_web:
		var accel := _read_gravity_or_accel()
		var gyro := Input.get_gyroscope()
		if accel.length() > 0.5 or gyro.length() > 0.01:
			has_hardware_sensor = true
			if not _native_calibrated and accel.length() > 0.5:
				_baseline_accel = accel
				_native_calibrated = true

		if enabled and has_hardware_sensor:
			if accel.length() > 0.5:
				var diff := (accel - _baseline_accel) / 6.5
				hw_x = clampf(diff.x * sensitivity, -1.0, 1.0)
				hw_y = clampf(-diff.z * sensitivity, -1.0, 1.0)
				if absf(hw_y) < 0.04:
					hw_y = clampf(diff.y * sensitivity, -1.0, 1.0)
			var gyro_mag := clampf((gyro.length() - 0.15) * 0.42 * sensitivity, 0.0, 1.0)
			_smooth_gyro_energy = lerpf(_smooth_gyro_energy, gyro_mag, 1.0 - exp(-dt * 14.0))
			hw_vib = _smooth_gyro_energy
		else:
			_smooth_gyro_energy = lerpf(_smooth_gyro_energy, 0.0, 1.0 - exp(-dt * 11.0))

	var hw_smooth := 1.0 - exp(-dt * 15.0)
	_smooth_hw_x = lerpf(_smooth_hw_x, hw_x, hw_smooth)
	_smooth_hw_y = lerpf(_smooth_hw_y, hw_y, hw_smooth)

	# 2. Desktop Keyboard Fallback Modulation (Arrow keys + Spacebar)
	var bend_target := 0.0
	if Input.is_key_pressed(KEY_LEFT):
		bend_target -= 1.0
	if Input.is_key_pressed(KEY_RIGHT):
		bend_target += 1.0
	_desktop_bend = lerpf(_desktop_bend, bend_target, 1.0 - exp(-dt * 16.0))

	if Input.is_key_pressed(KEY_UP):
		_desktop_filter = clampf(_desktop_filter + dt * 1.4, -1.0, 1.0)
	elif Input.is_key_pressed(KEY_DOWN):
		_desktop_filter = clampf(_desktop_filter - dt * 1.4, -1.0, 1.0)

	var vib_target := 1.0 if Input.is_key_pressed(KEY_SPACE) else 0.0
	_desktop_vib = lerpf(_desktop_vib, vib_target, 1.0 - exp(-dt * 14.0))

	# Combine hardware + desktop smoothly
	tilt_x = clampf(_smooth_hw_x + _desktop_bend * sensitivity, -1.0, 1.0)
	tilt_y = clampf(_smooth_hw_y + _desktop_filter, -1.0, 1.0)
	vibrato_amount = clampf(maxf(hw_vib, _desktop_vib), 0.0, 1.0)
