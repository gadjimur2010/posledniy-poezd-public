extends CharacterBody3D
## The Conductor: patrols the station, chases the player, hates bright light.

var target: Node3D = null
var waypoints: Array = []
var visual: Node3D = null
var active: bool = false
var rage: bool = false
var flash_slow: bool = false

var _waypoint_index: int = 0
var _anim_player: AnimationPlayer = null
var _time: float = 0.0

const PATROL_SPEED := 1.7
const CHASE_SPEED := 3.6
const SIGHT_RANGE := 10.0
const HEARING_RANGE := 13.0


func _ready() -> void:
	floor_snap_length = 0.5


func bind_visual(node: Node3D) -> void:
	visual = node
	_anim_player = _find_animation_player(node)
	_play_animation()


func set_waypoints(points: Array) -> void:
	waypoints = points.duplicate()
	if waypoints.size() > 0:
		_waypoint_index = 0


func get_visual_height() -> float:
	return 2.6


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found: AnimationPlayer = _find_animation_player(child)
		if found != null:
			return found
	return null


func _play_animation() -> void:
	if _anim_player == null:
		return
	var animations: PackedStringArray = _anim_player.get_animation_list()
	if animations.size() > 0:
		_anim_player.play(animations[0])
		_anim_player.speed_scale = 0.6


func _physics_process(delta: float) -> void:
	_time += delta

	if visual != null and not active:
		# Dormant statue: only a slow, wrong sway.
		visual.rotation.z = sin(_time * 0.7) * 0.02
		visual.position.y = sin(_time * 1.1) * 0.015
		return

	if target == null or waypoints.is_empty():
		return

	var player_pos: Vector3 = target.global_position
	var to_player: Vector3 = player_pos - global_position
	to_player.y = 0.0
	var distance: float = to_player.length()

	var chasing: bool = false
	if active:
		# It can hear sprinting from farther away than it can see in the dark.
		var player_sprinting: bool = false
		if target.has_method("is_sprinting"):
			player_sprinting = bool(target.call("is_sprinting"))
		var hearing: float = HEARING_RANGE if player_sprinting else SIGHT_RANGE
		chasing = distance < hearing

	var destination: Vector3
	var speed: float = PATROL_SPEED
	if chasing:
		destination = player_pos
		speed = CHASE_SPEED * (1.25 if rage else 1.0)
	else:
		destination = waypoints[_waypoint_index]
		if global_position.distance_to(destination) < 1.2:
			_waypoint_index = (_waypoint_index + 1) % waypoints.size()
			destination = waypoints[_waypoint_index]

	if flash_slow and chasing:
		speed *= 0.35

	var dir: Vector3 = destination - global_position
	dir.y = 0.0
	if dir.length() > 0.05:
		dir = dir.normalized()
		# Godot faces -Z; look_at handles the yaw for us.
		var look_target: Vector3 = global_position + dir
		look_target.y = global_position.y
		if global_position.distance_squared_to(look_target) > 0.0001:
			look_at(look_target, Vector3.UP)
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
	else:
		velocity.x = 0.0
		velocity.z = 0.0

	if is_on_floor():
		velocity.y = -1.5
	else:
		velocity.y -= 24.0 * delta

	move_and_slide()

	if _anim_player != null:
		_anim_player.speed_scale = 1.5 if chasing else 0.7

	if visual != null:
		visual.position.y = absf(sin(_time * (6.0 if chasing else 3.0))) * 0.05
