extends Control
## Minimal virtual joystick for touch devices. Desktop testing with the
## mouse works too. The owner reads `value` every physics frame.

var value: Vector2 = Vector2.ZERO

var _drag_id: int = -1
var _radius: float = 52.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _drag_id == -1:
			_drag_id = touch.index
			_update_value(touch.position)
		elif not touch.pressed and touch.index == _drag_id:
			_drag_id = -1
			value = Vector2.ZERO
			queue_redraw()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _drag_id:
			_update_value(drag.position)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				_drag_id = -2
				_update_value(button.position)
			elif _drag_id == -2:
				_drag_id = -1
				value = Vector2.ZERO
				queue_redraw()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _drag_id == -2:
			_update_value(motion.position)


func _update_value(screen_position: Vector2) -> void:
	var center: Vector2 = size * 0.5
	var offset: Vector2 = screen_position - center
	if offset.length() > _radius:
		offset = offset.normalized() * _radius
	value = offset / _radius
	if value.length() < 0.12:
		value = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	draw_circle(center, _radius + 10.0, Color(1.0, 1.0, 1.0, 0.07))
	draw_circle(center, _radius + 10.0, Color(1.0, 1.0, 1.0, 0.0))
	draw_arc(center, _radius + 10.0, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.25), 2.0)
	draw_circle(center + value * _radius, 26.0, Color(1.0, 1.0, 1.0, 0.28))
