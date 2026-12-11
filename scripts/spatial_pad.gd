class_name SpatialPad
extends Control

signal position_changed(x: float, z: float)
signal manual_drag_started
signal manual_drag_ended

var spatial_x: float = 0.0       # -1.0 (Left) .. 1.0 (Right)
var spatial_z: float = 0.0       # -1.0 (Rear/Deep) .. 1.0 (Front/Near)
var stereo_width: float = 1.0    # 0.0 (Mono) .. 2.0 (Ultra-Wide)
var auto_pan_active: bool = false
var accent_color: Color = Color(0.10, 0.92, 1.0)

var _dragging: bool = false
var _touch_idx: int = -1
var _last_click_msec: int = 0
var _trail: Array[Vector2] = []


func _ready() -> void:
	custom_minimum_size = Vector2(78.0, 68.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "3D Soundstage Pad · Drag X (L/R) & Y (Front/Rear) · Double-Tap to Center"


func set_spatial_state(x: float, z: float, width: float, auto_on: bool, col: Color) -> void:
	var nx := clampf(x, -1.0, 1.0)
	var nz := clampf(z, -1.0, 1.0)
	var changed := (
		absf(nx - spatial_x) > 0.001
		or absf(nz - spatial_z) > 0.001
		or absf(width - stereo_width) > 0.002
		or auto_on != auto_pan_active
		or col != accent_color
	)
	spatial_x = nx
	spatial_z = nz
	stereo_width = clampf(width, 0.0, 2.0)
	auto_pan_active = auto_on
	accent_color = col
	if changed:
		if auto_pan_active or _dragging:
			_trail.append(Vector2(spatial_x, spatial_z))
			if _trail.size() > 14:
				_trail.pop_front()
		elif not _trail.is_empty():
			_trail.clear()
		queue_redraw()


func _update_from_local_pos(local_pos: Vector2) -> void:
	var c := size * 0.5
	var rx := maxf(size.x * 0.42, 1.0)
	var ry := maxf(size.y * 0.40, 1.0)
	var nx := clampf((local_pos.x - c.x) / rx, -1.0, 1.0)
	var nz := clampf(-(local_pos.y - c.y) / ry, -1.0, 1.0)
	# Keep within circular/elliptical 3D soundstage boundary
	var v := Vector2(nx, nz)
	if v.length() > 1.0:
		v = v.normalized()
	spatial_x = v.x
	spatial_z = v.y
	position_changed.emit(spatial_x, spatial_z)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			var now := Time.get_ticks_msec()
			if now - _last_click_msec < 280:
				_last_click_msec = 0
				spatial_x = 0.0
				spatial_z = 0.0
				manual_drag_started.emit()
				position_changed.emit(0.0, 0.0)
				manual_drag_ended.emit()
				queue_redraw()
				accept_event()
				return
			_last_click_msec = now
			_dragging = true
			_touch_idx = st.index
			manual_drag_started.emit()
			_update_from_local_pos(st.position)
		elif st.index == _touch_idx:
			_dragging = false
			_touch_idx = -1
			manual_drag_ended.emit()
		accept_event()
		return

	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _dragging and sd.index == _touch_idx:
			_update_from_local_pos(sd.position)
			accept_event()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if mb.double_click:
					spatial_x = 0.0
					spatial_z = 0.0
					manual_drag_started.emit()
					position_changed.emit(0.0, 0.0)
					manual_drag_ended.emit()
					queue_redraw()
				else:
					_dragging = true
					manual_drag_started.emit()
					_update_from_local_pos(mb.position)
			else:
				if _dragging:
					_dragging = false
					manual_drag_ended.emit()
			accept_event()
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			_update_from_local_pos(mm.position)
			accept_event()


func _draw() -> void:
	var c := size * 0.5
	var rx := maxf(size.x * 0.42, 8.0)
	var ry := maxf(size.y * 0.40, 8.0)
	var r := minf(rx, ry)

	var bg_rect := Rect2(Vector2.ZERO, size)
	draw_rect(bg_rect, Color(0.04, 0.06, 0.13, 0.94), true)
	draw_rect(bg_rect, Color(accent_color.r, accent_color.g, accent_color.b, 0.42), false, 1.2)

	# Concentric 3D soundstage depth rings
	var ring_col := Color(accent_color.r, accent_color.g, accent_color.b, 0.24)
	draw_arc(c, r, 0.0, TAU, 32, Color(accent_color.r, accent_color.g, accent_color.b, 0.52), 1.4, true)
	draw_arc(c, r * 0.62, 0.0, TAU, 24, ring_col, 1.0, true)
	draw_arc(c, r * 0.28, 0.0, TAU, 18, Color(accent_color.r, accent_color.g, accent_color.b, 0.18), 1.0, true)

	# Crosshairs (L-R & Front-Rear axes)
	draw_line(Vector2(c.x - rx, c.y), Vector2(c.x + rx, c.y), ring_col, 1.0)
	draw_line(Vector2(c.x, c.y - ry), Vector2(c.x, c.y + ry), ring_col, 1.0)

	# Stereo width spread arcs around listener
	var width_norm := clampf(stereo_width * 0.5, 0.0, 1.0)  # 0..1 for 0%..200%
	var spread_half := lerpf(0.08, PI * 0.48, width_norm)
	var spread_col := Color(0.96, 0.30, 0.88, 0.30 + width_norm * 0.48) if stereo_width > 1.05 else Color(accent_color.r, accent_color.g, accent_color.b, 0.34 + width_norm * 0.38)
	draw_arc(c, r * (0.42 + width_norm * 0.46), -PI * 0.5 - spread_half, -PI * 0.5 + spread_half, 18, spread_col, 2.0, true)

	# Listener head silhouette in center
	draw_circle(c, 3.2, Color(0.75, 0.88, 1.0, 0.55))
	draw_line(c + Vector2(0.0, -3.2), c + Vector2(0.0, -6.0), Color(0.75, 0.88, 1.0, 0.62), 1.2)

	# Orbit / drag motion trail
	if _trail.size() > 1:
		for i in range(1, _trail.size()):
			var a := float(i) / float(_trail.size())
			var p0 := c + Vector2(_trail[i - 1].x * rx, -_trail[i - 1].y * ry)
			var p1 := c + Vector2(_trail[i].x * rx, -_trail[i].y * ry)
			var t_col := Color(0.98, 0.32, 0.88, a * 0.55) if auto_pan_active else Color(accent_color.r, accent_color.g, accent_color.b, a * 0.50)
			draw_line(p0, p1, t_col, 1.6)

	# Active 3D sound source orb (larger when near/front, smaller & dimmer when deep/rear)
	var orb_pos := c + Vector2(spatial_x * rx, -spatial_z * ry)
	var depth_scale := lerpf(0.72, 1.24, (spatial_z + 1.0) * 0.5)
	var orb_col := Color(0.98, 0.34, 0.88) if auto_pan_active else accent_color
	draw_line(c, orb_pos, Color(orb_col.r, orb_col.g, orb_col.b, 0.52), 1.4)
	draw_circle(orb_pos, 7.5 * depth_scale, Color(orb_col.r, orb_col.g, orb_col.b, 0.28))
	draw_circle(orb_pos, 4.4 * depth_scale, Color(orb_col.r, orb_col.g, orb_col.b, 0.88))
	draw_circle(orb_pos, 2.1 * depth_scale, Color(0.98, 1.0, 1.0, 0.98))

	# Minimal corner axis tags (L / R / 3D)
	var font := ThemeDB.fallback_font
	if font != null:
		var lbl_col := Color(0.72, 0.86, 0.98, 0.65)
		draw_string(font, Vector2(3.0, c.y + 3.5), "L", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, lbl_col)
		draw_string(font, Vector2(size.x - 9.0, c.y + 3.5), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, lbl_col)
		draw_string(font, Vector2(c.x - 6.0, 10.0), "3D", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(orb_col.r, orb_col.g, orb_col.b, 0.82))
