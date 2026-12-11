class_name ParticleSwarmVisualizer
extends Control

enum SwarmMode {
	SWIRL = 0,
	ATTRACT = 1,
	REPEL = 2,
	OFF = 3,
}

const MODE_NAMES := ["SWIRL", "ATTRACT", "REPEL", "OFF"]
const PARTICLE_COUNT := 64
const MAX_LINKS := 28
const LINK_DIST_SQ := 115.0 * 115.0

var spectrum_viz: SpectrumVisualizer
var synth_engine: SynthEngine
var beat_engine: BeatEngine
var gyro_controller: GyroController

var swarm_mode: int = SwarmMode.SWIRL
var primary_color: Color = Color(0.10, 0.92, 1.0)
var secondary_color: Color = Color(0.24, 0.52, 1.0)
var tertiary_color: Color = Color(0.95, 0.22, 0.88)

# Pre-allocated SoA particle buffers (zero per-frame heap allocations)
var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _band := PackedInt32Array()      # 0 = bass, 1 = mid, 2 = high
var _base_size := PackedFloat32Array()
var _phase := PackedFloat32Array()
var _energy := PackedFloat32Array()

# Active touch / mouse interaction attractors
var _touches: Dictionary = {}        # touch_index -> Vector2 (viewport coords)
var _mouse_pos: Vector2 = Vector2(-9999.0, -9999.0)
var _mouse_down: bool = false
var _mouse_active_timer: float = 0.0
var _attractors := PackedVector2Array()
var _attractor_strength := PackedFloat32Array()
var _att_count_cached: int = 0

var _glow_tex: GradientTexture2D
var _time: float = 0.0
var _initialized_size: Vector2 = Vector2.ZERO
var _smooth_bass: float = 0.0
var _smooth_mid: float = 0.0
var _smooth_high: float = 0.0
var _smooth_kick: float = 0.0
var _cur_primary: Color = Color(0.10, 0.92, 1.0)
var _cur_secondary: Color = Color(0.24, 0.52, 1.0)
var _cur_tertiary: Color = Color(0.95, 0.22, 0.88)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.30, 0.68, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.55),
		Color(1.0, 1.0, 1.0, 0.14),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_glow_tex = GradientTexture2D.new()
	_glow_tex.gradient = grad
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(1.0, 0.5)
	_glow_tex.width = 32
	_glow_tex.height = 32

	_pos.resize(PARTICLE_COUNT)
	_vel.resize(PARTICLE_COUNT)
	_band.resize(PARTICLE_COUNT)
	_base_size.resize(PARTICLE_COUNT)
	_phase.resize(PARTICLE_COUNT)
	_energy.resize(PARTICLE_COUNT)
	_attractors.resize(10)
	_attractor_strength.resize(10)

	_seed_particles(Vector2(1280.0, 720.0))


func set_palette(primary: Color, secondary: Color, tertiary: Color) -> void:
	primary_color = primary
	secondary_color = secondary
	tertiary_color = tertiary


func set_swarm_mode(mode: int) -> void:
	swarm_mode = clampi(mode, 0, MODE_NAMES.size() - 1)
	visible = (swarm_mode != SwarmMode.OFF)
	if visible:
		queue_redraw()


func _seed_particles(bounds: Vector2) -> void:
	var w := maxf(bounds.x, 320.0)
	var h := maxf(bounds.y, 240.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x57A9F013
	for i in range(PARTICLE_COUNT):
		_pos[i] = Vector2(rng.randf_range(0.0, w), rng.randf_range(0.0, h))
		var ang := rng.randf_range(0.0, TAU)
		var spd := rng.randf_range(12.0, 42.0)
		_vel[i] = Vector2(cos(ang), sin(ang)) * spd
		var b := 0 if i < 18 else (1 if i < 42 else 2)
		_band[i] = b
		_base_size[i] = rng.randf_range(4.4, 7.8) if b == 0 else (rng.randf_range(3.0, 5.4) if b == 1 else rng.randf_range(2.0, 3.8))
		_phase[i] = rng.randf_range(0.0, TAU)
		_energy[i] = 0.0
	_initialized_size = Vector2(w, h)


func _input(event: InputEvent) -> void:
	if swarm_mode == SwarmMode.OFF:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_down = mb.pressed
			_mouse_pos = mb.position
			_mouse_active_timer = 1.6 if mb.pressed else 0.7
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_mouse_pos = mm.position
		_mouse_active_timer = 1.1


func _process(delta: float) -> void:
	if swarm_mode == SwarmMode.OFF:
		return
	if size.x < 20.0 or size.y < 20.0:
		return
	if _initialized_size.distance_squared_to(size) > 900.0 and _initialized_size.x > 0.0:
		var sx := size.x / maxf(_initialized_size.x, 1.0)
		var sy := size.y / maxf(_initialized_size.y, 1.0)
		for i in range(PARTICLE_COUNT):
			_pos[i] = Vector2(_pos[i].x * sx, _pos[i].y * sy)
		_initialized_size = size

	var dt := minf(delta, 0.05)
	_time += dt
	if _mouse_active_timer > 0.0 and not _mouse_down:
		_mouse_active_timer = maxf(0.0, _mouse_active_timer - dt)

	# Smooth palette transitions
	var col_lerp := clampf(dt * 6.5, 0.0, 1.0)
	_cur_primary = _cur_primary.lerp(primary_color, col_lerp)
	_cur_secondary = _cur_secondary.lerp(secondary_color, col_lerp)
	_cur_tertiary = _cur_tertiary.lerp(tertiary_color, col_lerp)

	# Sample live frequency band energies from SpectrumVisualizer + BeatEngine kick
	var raw_bass := 0.0
	var raw_mid := 0.0
	var raw_high := 0.0
	if spectrum_viz != null:
		raw_bass = clampf(spectrum_viz.energy_sub * 0.65 + spectrum_viz.energy_bass * 0.55, 0.0, 1.2)
		raw_mid = clampf(spectrum_viz.energy_mid * 1.15, 0.0, 1.2)
		raw_high = clampf(spectrum_viz.energy_high * 1.30, 0.0, 1.2)
	var raw_kick := beat_engine.kick_env if (beat_engine != null and beat_engine.playing) else 0.0

	var e_lerp := clampf(dt * 15.0, 0.0, 1.0)
	_smooth_bass = lerpf(_smooth_bass, raw_bass, e_lerp)
	_smooth_mid = lerpf(_smooth_mid, raw_mid, e_lerp)
	_smooth_high = lerpf(_smooth_high, raw_high, e_lerp)
	_smooth_kick = lerpf(_smooth_kick, raw_kick, clampf(dt * 20.0, 0.0, 1.0))

	# Gather active attractors without allocating .keys()
	var att_count := 0
	for k in _touches:
		if att_count >= _attractors.size():
			break
		_attractors[att_count] = _touches[k]
		_attractor_strength[att_count] = 1.0
		att_count += 1
	if att_count < _attractors.size() and (_mouse_down or _mouse_active_timer > 0.01):
		if _mouse_pos.x >= 0.0 and _mouse_pos.x <= size.x and _mouse_pos.y >= 0.0 and _mouse_pos.y <= size.y:
			_attractors[att_count] = _mouse_pos
			_attractor_strength[att_count] = 1.0 if _mouse_down else clampf(_mouse_active_timer * 0.45, 0.12, 0.45)
			att_count += 1
	_att_count_cached = att_count

	var tilt_x := gyro_controller.tilt_x if (gyro_controller != null and gyro_controller.enabled) else 0.0
	var tilt_y := gyro_controller.tilt_y if (gyro_controller != null and gyro_controller.enabled) else 0.0

	var w := size.x
	var h := size.y
	var cx := w * 0.5
	var cy := h * 0.50
	var damp := exp(-dt * 2.15)
	var radius_inf := minf(w, h) * 0.48
	var radius_inf_sq := radius_inf * radius_inf
	var eng_lerp := clampf(dt * 12.0, 0.0, 1.0)

	for i in range(PARTICLE_COUNT):
		var p := _pos[i]
		var v := _vel[i]
		var b := _band[i]
		var ph := _phase[i]

		var band_e := _smooth_bass if b == 0 else (_smooth_mid if b == 1 else _smooth_high)
		if b == 0:
			band_e = maxf(band_e, _smooth_kick * 0.95)
		_energy[i] = lerpf(_energy[i], band_e, eng_lerp)

		# Organic curl-like flow field modulated by audio band energy & gyro tilt
		var flow_freq := 0.0038 if b == 0 else (0.0052 if b == 1 else 0.0074)
		var flow_ang := sin(p.y * flow_freq + _time * (0.45 + band_e * 1.4) + ph) * 1.8 \
			+ cos(p.x * flow_freq - _time * (0.35 + _smooth_mid * 1.1) + ph * 0.5) * 1.6
		var flow_spd := (24.0 + band_e * 135.0) if b == 0 else ((32.0 + band_e * 155.0) if b == 1 else (42.0 + band_e * 210.0))
		v += Vector2(cos(flow_ang), sin(flow_ang)) * flow_spd * dt
		v += Vector2(tilt_x * 90.0, tilt_y * 65.0) * dt

		# Bass kick radial pulse from center
		if b == 0 and (_smooth_kick > 0.08 or _smooth_bass > 0.25):
			var from_c := p - Vector2(cx, cy)
			var c_len := maxf(from_c.length(), 16.0)
			var pulse_f := (_smooth_kick * 170.0 + _smooth_bass * 85.0)
			v += (from_c / c_len) * pulse_f * dt

		# Interactive touch / mouse forces
		for a_idx in range(att_count):
			var target := _attractors[a_idx]
			var strength := _attractor_strength[a_idx]
			var delta_p := target - p
			var dist_sq := delta_p.length_squared()
			if dist_sq < radius_inf_sq and dist_sq > 1.0:
				var dist := sqrt(dist_sq)
				var falloff := (1.0 - dist / radius_inf)
				var falloff2 := falloff * falloff * strength
				var dir := delta_p / dist
				var tangent := Vector2(-dir.y, dir.x)
				var audio_boost := 1.0 + band_e * 1.15
				if swarm_mode == SwarmMode.SWIRL:
					var radial_pull := 260.0 if dist > 58.0 else -190.0
					v += (dir * radial_pull + tangent * 430.0) * falloff2 * audio_boost * dt
				elif swarm_mode == SwarmMode.ATTRACT:
					var radial_a := 420.0 if dist > 36.0 else -140.0
					v += (dir * radial_a + tangent * 120.0) * falloff2 * audio_boost * dt
				elif swarm_mode == SwarmMode.REPEL:
					v -= (dir * 540.0 - tangent * 90.0) * falloff2 * audio_boost * dt

		v *= damp
		var max_spd := 220.0 + band_e * 260.0
		var spd_sq := v.length_squared()
		if spd_sq > max_spd * max_spd:
			v = v * (max_spd / sqrt(spd_sq))

		p += v * dt
		if p.x < -18.0:
			p.x = w + 16.0
		elif p.x > w + 18.0:
			p.x = -16.0
		if p.y < -18.0:
			p.y = h + 16.0
		elif p.y > h + 18.0:
			p.y = -16.0

		_pos[i] = p
		_vel[i] = v

	queue_redraw()


func _draw() -> void:
	if swarm_mode == SwarmMode.OFF or _glow_tex == null:
		return

	# 1. Subtle interactive constellation links near active touch/mouse pointer
	if _att_count_cached > 0:
		var links_drawn := 0
		var focus := _attractors[0]
		var focus_r_sq := 220.0 * 220.0
		var lc := _cur_primary.lerp(_cur_tertiary, 0.35)
		var base_la := 0.14 + _smooth_mid * 0.16
		for i in range(PARTICLE_COUNT):
			if links_drawn >= MAX_LINKS:
				break
			var pi := _pos[i]
			if pi.distance_squared_to(focus) > focus_r_sq:
				continue
			for j in range(i + 1, mini(i + 12, PARTICLE_COUNT)):
				var pj := _pos[j]
				var d2 := pi.distance_squared_to(pj)
				if d2 < LINK_DIST_SQ:
					var alpha := (1.0 - sqrt(d2) / 115.0) * base_la
					draw_line(pi, pj, Color(lc.r, lc.g, lc.b, alpha), 1.1, true)
					links_drawn += 1
					if links_drawn >= MAX_LINKS:
						break

	# 2. Glowing audio-reactive particles + crisp velocity streaks
	var mid_col := _cur_secondary.lerp(_cur_primary, 0.30)
	for i in range(PARTICLE_COUNT):
		var p := _pos[i]
		var v := _vel[i]
		var b := _band[i]
		var e := _energy[i]

		var col: Color
		if b == 0:
			col = _cur_primary
		elif b == 1:
			col = mid_col
		else:
			col = _cur_tertiary.lerp(Color(0.95, 0.98, 1.0), clampf(e * 0.45, 0.0, 0.45))

		var r := _base_size[i] * (1.0 + e * 1.15)
		var glow_r := r * (2.6 + e * 1.6)
		var glow_a := clampf(0.11 + e * 0.34, 0.08, 0.52)
		var core_a := clampf(0.28 + e * 0.54, 0.22, 0.86)

		var spd_sq := v.length_squared()
		if spd_sq > 2800.0:
			var tail := p - v * clampf(0.042 + e * 0.032, 0.035, 0.075)
			draw_line(tail, p, Color(col.r, col.g, col.b, glow_a * 0.72), maxf(1.1, r * 0.42), true)

		draw_texture_rect(
			_glow_tex,
			Rect2(p.x - glow_r, p.y - glow_r, glow_r * 2.0, glow_r * 2.0),
			false,
			Color(col.r, col.g, col.b, glow_a)
		)
		var cr := maxf(1.3, r * 0.44)
		draw_circle(p, cr, Color(lerpf(col.r, 1.0, 0.55), lerpf(col.g, 1.0, 0.55), lerpf(col.b, 1.0, 0.55), core_a))
