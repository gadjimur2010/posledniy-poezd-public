extends CharacterBody3D
## First-person player built entirely in code: camera, flashlight, movement.

var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D

var health: float = 100.0
var battery: float = 100.0
var stamina: float = 100.0
var flashlight_on: bool = true
var dead: bool = false
var controls_enabled: bool = true
var _sprinting_flag: bool = false

var touch_move: Vector2 = Vector2.ZERO
var touch_sprint: bool = false
var shake: float = 0.0

var _regen_delay: float = 0.0
var _knockback: Vector3 = Vector3.ZERO

const WALK_SPEED := 4.3
const SPRINT_SPEED := 6.8
const GRAVITY := 24.0
const BATTERY_DRAIN_TIME := 240.0


func _ready() -> void:
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	collision.shape = capsule
	collision.position = Vector3(0.0, 0.9, 0.0)
	add_to_group("player")
	add_child(collision)

	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 1.58, 0.0)
	add_child(head)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.current = true
	camera.fov = 75.0
	camera.near = 0.05
	camera.far = 80.0
	head.add_child(camera)

	flashlight = SpotLight3D.new()
	flashlight.name = "Flashlight"
	flashlight.position = Vector3(0.22, -0.16, -0.15)
	flashlight.light_color = Color(1.0, 0.93, 0.78)
	flashlight.light_energy = 3.2
	flashlight.spot_range = 22.0
	flashlight.spot_angle = 33.0
	flashlight.spot_attenuation = 0.9
	flashlight.shadow_enabled = true
	camera.add_child(flashlight)

	floor_snap_length = 0.45


func toggle_light() -> void:
	if dead or not controls_enabled:
		return
	if flashlight_on:
		flashlight_on = false
		flashlight.visible = false
	else:
		if battery <= 0.5:
			shake = maxf(shake, 0.12)
			return
		flashlight_on = true
		flashlight.visible = true


func add_battery(amount: float) -> void:
	battery = clampf(battery + amount, 0.0, 100.0)
	if battery > 0.5 and flashlight_on:
		flashlight.visible = true


func is_sprinting() -> bool:
	return _sprinting_flag


func is_moving() -> bool:
	var hv: Vector2 = Vector2(velocity.x, velocity.z)
	return hv.length() > 0.6 and controls_enabled


func health_norm() -> float:
	return clampf(health / 100.0, 0.0, 1.0)


func battery_norm() -> float:
	return clampf(battery / 100.0, 0.0, 1.0)


func stamina_norm() -> float:
	return clampf(stamina / 100.0, 0.0, 1.0)


func take_damage(amount: float, from_position: Vector3) -> void:
	if dead:
		return
	health -= amount
	_regen_delay = 6.0
	shake = maxf(shake, 0.65)
	var away: Vector3 = global_position - from_position
	away.y = 0.0
	if away.length() > 0.01:
		_knockback = away.normalized() * 7.0
	if health <= 0.0:
		health = 0.0
		dead = true
		flashlight_on = false
		flashlight.visible = false
		velocity = Vector3.ZERO
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func is_aiming_at(target_position: Vector3, max_distance: float, angle_degrees: float) -> bool:
	if camera == null:
		return false
	var to_target: Vector3 = target_position - camera.global_position
	var distance: float = to_target.length()
	if distance > max_distance or distance < 0.01:
		return false
	var forward: Vector3 = -camera.global_transform.basis.z
	var cosine: float = forward.dot(to_target / distance)
	return cosine >= cos(deg_to_rad(angle_degrees))


func _unhandled_input(event: InputEvent) -> void:
	if dead or not controls_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_rotate_view(motion.relative * 0.0022)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		# Touch-look is handled here so GUI controls (joystick/buttons) win first.
		_rotate_view(drag.relative * 0.0042)
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_F:
			toggle_light()
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _rotate_view(amount: Vector2) -> void:
	rotate_y(-amount.x)
	head.rotation.x = clampf(head.rotation.x - amount.y, -1.35, 1.35)


func _physics_process(delta: float) -> void:
	if dead:
		velocity = Vector3.ZERO
		return

	# --- movement input (keyboard + touch joystick) ---
	var input_vec := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		input_vec.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		input_vec.y += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		input_vec.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		input_vec.x += 1.0
	input_vec += touch_move
	if input_vec.length() > 1.0:
		input_vec = input_vec.normalized()

	var wants_sprint: bool = Input.is_physical_key_pressed(KEY_SHIFT) or touch_sprint
	var sprinting: bool = wants_sprint and stamina > 1.0 and input_vec.length() > 0.1
	_sprinting_flag = sprinting
	if sprinting:
		stamina = clampf(stamina - 26.0 * delta, 0.0, 100.0)
	else:
		stamina = clampf(stamina + 16.0 * delta, 0.0, 100.0)

	var speed: float = SPRINT_SPEED if sprinting else WALK_SPEED
	var yaw_basis := Basis(Vector3.UP, rotation.y)
	var move_dir: Vector3 = yaw_basis * Vector3(input_vec.x, 0.0, input_vec.y)

	velocity.x = move_dir.x * speed + _knockback.x
	velocity.z = move_dir.z * speed + _knockback.z
	_knockback = _knockback.move_toward(Vector3.ZERO, 30.0 * delta)

	if is_on_floor():
		velocity.y = -1.5
	else:
		velocity.y -= GRAVITY * delta

	move_and_slide()

	# --- flashlight battery ---
	if flashlight_on:
		battery = clampf(battery - delta * (100.0 / BATTERY_DRAIN_TIME), 0.0, 100.0)
		if battery <= 0.0:
			flashlight_on = false
			flashlight.visible = false

	# --- health regeneration after a quiet period ---
	if _regen_delay > 0.0:
		_regen_delay -= delta
	elif health > 0.0 and health < 100.0:
		health = clampf(health + 2.5 * delta, 0.0, 100.0)

	# --- camera shake ---
	if shake > 0.001:
		shake = move_toward(shake, 0.0, delta * 1.4)
		camera.h_offset = randf_range(-shake, shake) * 0.045
		camera.v_offset = randf_range(-shake, shake) * 0.045
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
