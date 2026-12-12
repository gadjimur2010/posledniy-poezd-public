extends Node
## Scripted mini cutscenes: letterboxed dialog with camera moves.
## The main scene calls play_sequence(id) with an array of steps:
##   {"type":"line","who":"...","text":"...","dur":4.0}
##   {"type":"cam","pos":Vector3,"look":Vector3,"dur":3.0,"ease":0.5}
##   {"type":"call","fn":Callable}
##   {"type":"wait","dur":2.0}
## While a sequence plays, the player's controls are disabled.

var active: bool = false

var _player = null
var _camera: Camera3D = null
var _steps: Array = []
var _step_index: int = 0
var _step_time: float = 0.0
var _cam_from_pos: Vector3 = Vector3.ZERO
var _cam_from_rot: Vector3 = Vector3.ZERO
var _cam_to_pos: Vector3 = Vector3.ZERO
var _cam_to_rot: Vector3 = Vector3.ZERO
var _cam_dur: float = 0.0
var _cam_t: float = 0.0
var _line_dur: float = 0.0
var _wait_left: float = 0.0
var _finished: Callable = Callable()
var _skip_held: bool = false

var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _who_label: Label
var _text_label: Label
var _hint_label: Label
var _root: Control


func setup(player, camera: Camera3D) -> void:
	_player = player
	_camera = camera
	set_process(false)


func build_ui(parent: Control) -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	parent.add_child(_root)

	_bar_top = ColorRect.new()
	_bar_top.color = Color(0, 0, 0, 0.92)
	_bar_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bar_top.custom_minimum_size = Vector2(0, 74)
	_bar_top.offset_bottom = 74
	_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bar_top)

	_bar_bottom = ColorRect.new()
	_bar_bottom.color = Color(0, 0, 0, 0.92)
	_bar_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar_bottom.offset_top = -150
	_bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bar_bottom)

	_who_label = Label.new()
	_who_label.position = Vector2(48, 0)
	_who_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_who_label.offset_left = 48
	_who_label.offset_top = -138
	_who_label.offset_right = -48
	_who_label.offset_bottom = -108
	_who_label.add_theme_font_size_override("font_size", 20)
	_who_label.add_theme_color_override("font_color", Color(0.98, 0.84, 0.52))
	_who_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_who_label)

	_text_label = Label.new()
	_text_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_text_label.offset_left = 48
	_text_label.offset_top = -106
	_text_label.offset_right = -48
	_text_label.offset_bottom = -24
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.add_theme_font_size_override("font_size", 24)
	_text_label.add_theme_color_override("font_color", Color(0.96, 0.93, 0.86))
	_text_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_text_label.add_theme_constant_override("shadow_offset_x", 1)
	_text_label.add_theme_constant_override("shadow_offset_y", 1)
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_text_label)

	_hint_label = Label.new()
	_hint_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.offset_left = -220
	_hint_label.offset_top = -188
	_hint_label.offset_right = 220
	_hint_label.offset_bottom = -158
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.text = "Пробел / E — дальше"
	_hint_label.add_theme_font_size_override("font_size", 16)
	_hint_label.modulate = Color(1, 1, 1, 0.55)
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint_label)


func play_sequence(steps: Array, on_finished: Callable = Callable()) -> void:
	if active:
		return
	active = true
	_finished = on_finished
	_steps = steps.duplicate()
	_step_index = 0
	_step_time = 0.0
	_skip_held = false
	if _root != null:
		_root.visible = true
	if _player != null:
		_player.controls_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_process(true)
	_start_step()


func skip_to_end() -> void:
	if not active:
		return
	# Run any remaining "call" steps so story state stays consistent.
	while _step_index < _steps.size():
		var step: Dictionary = _steps[_step_index]
		if str(step.get("type", "")) == "call":
			var fn: Callable = step.get("fn", Callable())
			if fn.is_valid():
				fn.call()
		_step_index += 1
	_finish()


func advance_line() -> void:
	if not active or _step_index >= _steps.size():
		return
	var step: Dictionary = _steps[_step_index]
	if str(step.get("type", "")) == "line":
		_step_time = 999.0


func _start_step() -> void:
	_step_time = 0.0
	_who_label.text = ""
	_text_label.text = ""
	if _step_index >= _steps.size():
		_finish()
		return
	var step: Dictionary = _steps[_step_index]
	var kind: String = str(step.get("type", "wait"))
	match kind:
		"line":
			_who_label.text = str(step.get("who", ""))
			_text_label.text = str(step.get("text", ""))
			_line_dur = float(step.get("dur", 4.0))
		"cam":
			_setup_camera_move(step)
		"call":
			var fn: Callable = step.get("fn", Callable())
			if fn.is_valid():
				fn.call()
			_step_index += 1
			_start_step()
		"wait":
			_wait_left = float(step.get("dur", 1.0))


func _setup_camera_move(step: Dictionary) -> void:
	if _camera == null or _player == null:
		_cam_dur = 0.0
		return
	_cam_dur = float(step.get("dur", 3.0))
	_cam_t = 0.0
	_cam_from_pos = _camera.global_position
	_cam_from_rot = _camera.global_rotation
	var to_pos: Vector3 = step.get("pos", _camera.global_position)
	var to_look: Vector3 = step.get("look", _camera.global_position)
	_cam_to_pos = to_pos
	# Compute target rotation via a temporary look-at transform.
	var basis: Basis = Basis.looking_at((to_look - to_pos).normalized(), Vector3.UP)
	_cam_to_rot = basis.get_euler()
	_reparent_camera(true)


func _reparent_camera(to_world: bool) -> void:
	if _camera == null or _player == null:
		return
	var head: Node3D = _player.head as Node3D
	if head == null:
		return
	var cur_parent: Node = _camera.get_parent()
	if to_world and cur_parent != _camera.get_tree().current_scene:
		var gp: Vector3 = _camera.global_position
		var gr: Vector3 = _camera.global_rotation
		cur_parent.remove_child(_camera)
		_camera.get_tree().current_scene.add_child(_camera)
		_camera.global_position = gp
		_camera.global_rotation = gr
	elif not to_world and cur_parent != head:
		var gp: Vector3 = _camera.global_position
		var gr: Vector3 = _camera.global_rotation
		cur_parent.remove_child(_camera)
		head.add_child(_camera)
		_camera.global_position = gp
		_camera.global_rotation = gr


func _restore_camera() -> void:
	if _camera == null or _player == null:
		return
	_reparent_camera(false)
	_camera.h_offset = 0.0
	_camera.v_offset = 0.0
	# Snap back to the player's view direction.
	_camera.position = Vector3.ZERO
	_camera.rotation = Vector3.ZERO


func _finish() -> void:
	active = false
	set_process(false)
	if _root != null:
		_root.visible = false
	_restore_camera()
	if _player != null:
		_player.controls_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_steps.clear()
	_step_index = 0
	if _finished.is_valid():
		var cb: Callable = _finished
		_finished = Callable()
		cb.call()


func _process(delta: float) -> void:
	if not active or _step_index >= _steps.size():
		return
	var step: Dictionary = _steps[_step_index]
	var kind: String = str(step.get("type", "wait"))
	_step_time += delta

	match kind:
		"line":
			if _skip_held:
				_step_time = 999.0
			if _step_time >= _line_dur:
				_step_index += 1
				_start_step()
		"cam":
			_cam_t += delta
			var t: float = clampf(_cam_t / maxf(_cam_dur, 0.01), 0.0, 1.0)
			var eased: float = t * t * (3.0 - 2.0 * t)
			if _camera != null:
				_camera.global_position = _cam_from_pos.lerp(_cam_to_pos, eased)
				_camera.global_rotation = _cam_from_rot.lerp(_cam_to_rot, eased)
			if t >= 1.0:
				_step_index += 1
				_start_step()
		"wait":
			_wait_left -= delta
			if _wait_left <= 0.0:
				_step_index += 1
				_start_step()


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		match key.keycode:
			KEY_SPACE, KEY_E:
				if key.pressed and not key.echo:
					_skip_held = true
					advance_line()
				elif not key.pressed:
					_skip_held = false
			KEY_ESCAPE:
				if key.pressed and not key.echo:
					skip_to_end()
	elif event is InputEventMouseButton:
		var btn := event as InputEventMouseButton
		if btn.pressed and btn.button_index == MOUSE_BUTTON_LEFT:
			advance_line()
