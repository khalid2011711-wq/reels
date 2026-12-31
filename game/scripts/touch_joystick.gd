extends Control

@export var base_radius: float = 80.0
@export var knob_radius: float = 34.0

var _touch_index: int = -1
var _mouse_active: bool = false
var _value: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()


func get_vector() -> Vector2:
	if _value.length() < 0.15:
		return Vector2.ZERO
	return _value.limit_length(1.0)


func set_button_size(value: float) -> void:
	base_radius = clampf(value, 50.0, 100.0)
	knob_radius = clampf(base_radius * 0.42, 20.0, 50.0)
	size = Vector2(base_radius * 2.0 + 40.0, base_radius * 2.0 + 40.0)
	_reset_pointer()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var touch_point := _local_point(touch.position)
		if touch.pressed:
			if _touch_index == -1 and _is_inside(touch_point):
				_touch_index = touch.index
				_mouse_active = false
				_update_value(touch_point)
				get_viewport().set_input_as_handled()
		elif touch.index == _touch_index:
			_reset_pointer()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			_update_value(_local_point(drag.position))
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index != MOUSE_BUTTON_LEFT:
			return
		var mouse_point := _local_point(mouse_button.position)
		if mouse_button.pressed:
			if _touch_index == -1 and not _mouse_active and _is_inside(mouse_point):
				_mouse_active = true
				_update_value(mouse_point)
				get_viewport().set_input_as_handled()
		elif _mouse_active:
			_reset_pointer()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _mouse_active and _touch_index == -1:
		_update_value(_local_point((event as InputEventMouseMotion).position))
		get_viewport().set_input_as_handled()


func _local_point(point: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse().xform(point)


func _is_inside(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point)


func _update_value(point: Vector2) -> void:
	var center := size * 0.5
	var travel: float = maxf(base_radius - knob_radius, 1.0)
	_value = ((point - center) / travel).limit_length(1.0)
	queue_redraw()


func _reset_pointer() -> void:
	_touch_index = -1
	_mouse_active = false
	_value = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	draw_circle(center, base_radius, Color(0.03, 0.08, 0.12, 0.48))
	draw_arc(center, base_radius, 0.0, TAU, 48, Color(0.95, 0.95, 0.85, 0.9), 3.0, true)
	var knob_center := center + _value * (base_radius - knob_radius)
	draw_circle(knob_center, knob_radius, Color(0.98, 0.78, 0.25, 0.9))
	draw_arc(knob_center, knob_radius, 0.0, TAU, 32, Color.WHITE, 2.0, true)
