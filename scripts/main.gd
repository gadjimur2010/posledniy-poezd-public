extends Node3D
## "Последний Поезд" — a small first-person 3D horror game built in code.
## The station, train and props are assembled from primitives and real
## .glb models in res://assets/models/. Story beats:
##   1. Read the first note - something wakes up.
##   2. Collect 3 fuses, restore power in the north electrical panel.
##   3. Open the sealed door to the platform.
##   4. Run to the train while the Conductor hunts you by sound and sight.

const PlayerScript := preload("res://scripts/player.gd")
const MonsterScript := preload("res://scripts/monster.gd")
const JoystickScript := preload("res://scripts/virtual_joystick.gd")
const CutsceneScript := preload("res://scripts/cutscene.gd")

const MODEL_BRAIN := "res://assets/models/brain_stem.glb"
const MODEL_CONDUCTOR := "res://assets/models/generated/conductor_monster.glb"
const MODEL_PLATFORM_LANTERN := "res://assets/models/generated/platform_lantern.glb"
const MODEL_BROKEN_TRAIN := "res://assets/models/generated/broken_train.glb"
# --- v2: detailed textured Blender models ---
const MODEL_CONDUCTOR_V2 := "res://assets/models/generated/conductor_v2.glb"
const MODEL_TICKET_MACHINE := "res://assets/models/generated/ticket_machine.glb"
const MODEL_SUITCASE := "res://assets/models/generated/suitcase.glb"
const MODEL_BENCH_DETAIL := "res://assets/models/generated/bench_detailed.glb"
const MODEL_POSTER_EYE := "res://assets/models/generated/poster_eye.glb"
const MODEL_POSTER_TRAIN := "res://assets/models/generated/poster_train.glb"
const MODEL_POSTER_WARNING := "res://assets/models/generated/poster_warning.glb"
const MODEL_TRAIN_CAR := "res://assets/models/generated/train_car_textured.glb"
const MODEL_CLOCK := "res://assets/models/generated/wall_clock.glb"
const MODEL_FIGURE := "res://assets/models/cesium_man.glb"
const MODEL_LANTERN := "res://assets/models/lantern.glb"
const MODEL_CAMERA := "res://assets/models/antique_camera.glb"
const MODEL_BOOMBOX := "res://assets/models/boom_box.glb"

# --- world objects ---
var player = null
var monster = null
var station_light: OmniLight3D
var emergency_light: OmniLight3D
var puzzle_light: OmniLight3D
var door_body: StaticBody3D
var door_group: Node3D
var door_collision: CollisionShape3D
var door_sealed: bool = true
var door_opening: bool = false
var door_fraction: float = 0.0
var train_body: Node3D
var train_departing: bool = false
var train_hit_area: Area3D
var panel_lamp_mat: StandardMaterial3D

# --- game state ---
var game_started: bool = false
var game_over: bool = false
var won: bool = false
var win_pending: bool = false
var win_timer: float = 0.0
var lose_pending: bool = false
var lose_timer: float = 0.0
var elapsed: float = 0.0
var fuses_found: int = 0
var notes_read_count: int = 0
var power_restored: bool = false
var final_chase: bool = false
var monster_awake: bool = false
var monster_cooldown: float = 0.0
var sprint_held: bool = false
var nearest_note: int = -1
var note_open_index: int = -1
var note_open_timer: float = 0.0
var hint_timer: float = 0.0
var station_base_energy: float = 1.15
# --- v2: director ---
var director = null
var audio: Node = null
var scripted_events_done: Dictionary = {}
var scare_cooldown: float = 0.0
var intro_cutscene_done: bool = false
var scream_timer: float = 0.0
var scream_fired: bool = false
var _footstep_acc: float = 0.0
var train_whistle_timer: float = 0.0
var discovered_areas: Dictionary = {}

# --- pickup registries ---
var fuse_visuals: Array = []
var fuse_areas: Array = []
var battery_visuals: Array = []
var battery_areas: Array = []
var note_areas: Array = []
var note_visuals: Array = []
var notes_data: Array = []
var note_read_flags: Array = []

# --- materials ---
var mat_wall: StandardMaterial3D
var mat_wall_dark: StandardMaterial3D
var mat_floor: StandardMaterial3D
var mat_wood: StandardMaterial3D
var mat_wood_light: StandardMaterial3D
var mat_metal: StandardMaterial3D
var mat_rust: StandardMaterial3D
var mat_black: StandardMaterial3D
var mat_paper: StandardMaterial3D
var mat_brass: StandardMaterial3D
var mat_train: StandardMaterial3D
var mat_train_roof: StandardMaterial3D
var mat_window_warm: StandardMaterial3D
var mat_window_dim: StandardMaterial3D
var mat_red: StandardMaterial3D
var mat_dark_cloth: StandardMaterial3D
var mat_battery: StandardMaterial3D
var mat_battery_top: StandardMaterial3D

# --- UI ---
var health_bar: ProgressBar
var stamina_bar: ProgressBar
var battery_bar: ProgressBar
var fuse_label: Label
var objective_label: Label
var interact_label: Label
var hint_label: Label
var damage_flash: ColorRect
var blackout_rect: ColorRect
var note_panel: PanelContainer
var note_title_label: Label
var note_body_label: Label
var title_overlay: Control
var end_overlay: Control
var end_title_label: Label
var end_body_label: Label
var joystick = null


func _ready() -> void:
	randomize()
	notes_data = [
		{
			"title": "Записка кондуктора",
			"text": "Если ты читаешь это — поезд ещё не ушёл. Собери три предохранителя и вставь их в электрощит у северной стены.\n\nНе смотри на фигуры в углах. И не беги без нужды: он слышит шаги.",
		},
		{
			"title": "Журнал станции",
			"text": "03:12. Женщина в белом снова стоит у скамейки. Мы закрыли платформу, но она не уходит.\n\nКондуктор сказал: поезд заберёт только тех, кто сам включил свет.",
		},
		{
			"title": "Предупреждение",
			"text": "Он не любит фонарь, направленный прямо в лицо. Свет замедляет его, но батарея садится быстро.\n\nПрячься за колоннами и скамейками: когда ты вне вида, он идёт на звук.",
		},
		{
			"title": "Последняя запись",
			"text": "Если дверь на платформу открылась — беги к поезду и не оглядывайся.\n\nОн идёт за звуком шагов. Я слышу его уже за стеной.",
		},
		{
			"title": "Билет №357",
			"text": "Билет на последний поезд. Место 13.\n\nИмя пассажира вычеркнуто так сильно, что пробит картон. Под ним — другое имя. Твоё.",
		},
		{
			"title": "Расписание",
			"text": "03:07 — прибытие.\n03:07 — все поезда.\n03:07 — последняя запись.\n\nДальше в расписании пусто. Кондуктор сам дописал: «03:07 — ОН»",
		},
	]
	for i in notes_data.size():
		note_read_flags.append(false)

	_build_materials()
	_build_environment()
	_build_station()
	_build_train()
	_build_props()
	_build_puzzle()
	_build_player()
	_build_monster()
	_build_director()
	_build_triggers()
	_build_ui()
	_update_fuse_label()
	set_objective("Найдите записку на столе перед вами и прочитайте её (E).")
	show_hint("Вы просыпаетесь на пустой станции. Последний поезд ещё не ушёл...", 6.0)


# ------------------------------------------------------------------ helpers

func _mat(color: Color, roughness: float = 0.85, metallic: float = 0.0,
		emission_color: Color = Color(0, 0, 0), emission_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission_color
		m.emission_energy_multiplier = emission_energy
	return m


func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material,
		rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.position = pos
	inst.rotation_degrees = rot_deg
	if mat != null:
		inst.material_override = mat
	parent.add_child(inst)
	return inst


func _box_collider(parent: Node, size: Vector3, pos: Vector3,
		rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = rot_deg
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	return body


func _cyl(parent: Node, radius_top: float, radius_bottom: float, height: float,
		pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO,
		segments: int = 14) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius_top
	mesh.bottom_radius = radius_bottom
	mesh.height = height
	mesh.radial_segments = segments
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.position = pos
	inst.rotation_degrees = rot_deg
	if mat != null:
		inst.material_override = mat
	parent.add_child(inst)
	return inst


func _sphere(parent: Node, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.position = pos
	if mat != null:
		inst.material_override = mat
	parent.add_child(inst)
	return inst


func _load_glb(path: String, pos: Vector3, scale_vec: Vector3,
		rot_y_deg: float = 0.0) -> Node3D:
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		push_warning("Could not load GLB: " + path)
		return Node3D.new()
	var inst: Node3D = packed.instantiate() as Node3D
	if inst == null:
		push_warning("GLB root is not Node3D: " + path)
		return Node3D.new()
	inst.position = pos
	inst.scale = scale_vec
	inst.rotation_degrees.y = rot_y_deg
	add_child(inst)
	return inst


func _apply_material_deep(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_apply_material_deep(child, mat)


func _make_area(parent: Node, pos: Vector3, radius: float) -> Area3D:
	var area := Area3D.new()
	area.position = pos
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	col.shape = shape
	area.add_child(col)
	parent.add_child(area)
	return area


func _crate(pos: Vector3, size: Vector3, rot_y_deg: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos + Vector3(0.0, size.y * 0.5, 0.0)
	body.rotation_degrees.y = rot_y_deg
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat_wood
	body.add_child(mesh_inst)
	# decorative edge battens
	_box(body, Vector3(size.x, 0.08, size.z + 0.02), Vector3(0.0, size.y * 0.32, 0.0), mat_wood_light)
	_box(body, Vector3(size.x, 0.08, size.z + 0.02), Vector3(0.0, -size.y * 0.32, 0.0), mat_wood_light)
	add_child(body)
	return body


func _bench(pos: Vector3, rot_y_deg: float = 0.0) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	add_child(root)
	_box(root, Vector3(3.0, 0.1, 0.62), Vector3(0.0, 0.55, 0.0), mat_wood)
	_box(root, Vector3(3.0, 0.5, 0.08), Vector3(0.0, 0.95, -0.3), mat_wood)
	for sx in [-1.3, 1.3]:
		_box(root, Vector3(0.12, 0.55, 0.5), Vector3(sx, 0.27, 0.0), mat_metal)
	_box_collider(root, Vector3(3.1, 1.3, 0.8), Vector3(0.0, 0.65, 0.0))


# ------------------------------------------------------------------ building

func _build_materials() -> void:
	mat_wall = _mat(Color(0.16, 0.16, 0.18), 0.95)
	mat_wall_dark = _mat(Color(0.09, 0.09, 0.11), 0.95)
	mat_floor = _mat(Color(0.12, 0.12, 0.13), 0.9)
	# v2: procedural grime texture on the floor (noise + tile grid + stains)
	var floor_img := Image.create(512, 512, false, Image.FORMAT_RGB8)
	var frng := RandomNumberGenerator.new()
	frng.seed = 12345
	var tile := 64
	for y in 512:
		var ty: int = (y % (tile * 2)) / tile
		for x in 512:
			var tx: int = (x % (tile * 2)) / tile
			var checker: float = 0.92 if (tx + ty) % 2 == 0 else 1.05
			var n: float = 0.86 + frng.randf() * 0.28
			var stain: float = 0.72 + 0.28 * sin(float(x) * 0.021 + float(y) * 0.017)
			var v: float = checker * n * stain
			if x % tile == 0 or y % tile == 0:
				v *= 0.55
			floor_img.set_pixel(x, y, Color(0.16 * v, 0.16 * v, 0.175 * v))
	var floor_tex := ImageTexture.create_from_image(floor_img)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = floor_tex
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	floor_mat.uv1_scale = Vector3(6.0, 9.0, 1.0)
	floor_mat.roughness = 0.9
	mat_floor = floor_mat
	# v2: brick-ish plaster wall texture (rows of offset bricks, darkened)
	var wall_img := Image.create(512, 512, false, Image.FORMAT_RGB8)
	var wrng := RandomNumberGenerator.new()
	wrng.seed = 777
	for y in 512:
		var row: int = y / 32
		for x in 512:
			var off: int = 32 if row % 2 == 0 else 0
			var seg_dark: bool = ((x + off) % 64) < 3 or (y % 32) < 3
			var n2: float = 0.84 + wrng.randf() * 0.32
			var v2: float = n2 * (0.45 if seg_dark else 1.0)
			var grime: float = 1.0 - 0.45 * clampf(float(y) / 512.0, 0.0, 1.0)
			wall_img.set_pixel(x, y, Color(0.22 * v2 * grime, 0.21 * v2 * grime, 0.20 * v2 * grime))
	var wall_tex := ImageTexture.create_from_image(wall_img)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_texture = wall_tex
	wall_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	wall_mat.uv1_scale = Vector3(5.0, 1.2, 1.0)
	wall_mat.roughness = 0.95
	mat_wall = wall_mat
	mat_wood = _mat(Color(0.24, 0.16, 0.10), 0.85)
	mat_wood_light = _mat(Color(0.36, 0.25, 0.15), 0.8)
	mat_metal = _mat(Color(0.32, 0.34, 0.37), 0.45, 0.85)
	mat_rust = _mat(Color(0.30, 0.17, 0.11), 0.8, 0.3)
	mat_black = _mat(Color(0.05, 0.05, 0.06), 0.7, 0.2)
	mat_paper = _mat(Color(0.78, 0.71, 0.55), 0.9)
	mat_brass = _mat(Color(0.85, 0.62, 0.25), 0.32, 1.0)
	mat_train = _mat(Color(0.10, 0.16, 0.13), 0.5, 0.6)
	mat_train_roof = _mat(Color(0.07, 0.08, 0.09), 0.6, 0.5)
	mat_window_warm = _mat(Color(1.0, 0.80, 0.45), 0.4, 0.0, Color(1.0, 0.72, 0.35), 1.6)
	mat_window_dim = _mat(Color(0.35, 0.45, 0.60), 0.3, 0.1, Color(0.30, 0.42, 0.60), 0.7)
	mat_red = _mat(Color(0.48, 0.08, 0.07), 0.7)
	mat_dark_cloth = _mat(Color(0.045, 0.045, 0.06), 0.95)
	mat_battery = _mat(Color(0.08, 0.30, 0.12), 0.55)
	mat_battery_top = _mat(Color(0.85, 0.85, 0.80), 0.4, 0.6)


func _build_environment() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.012, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.10, 0.11, 0.16)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.03, 0.035, 0.05)
	env.fog_density = 0.012
	env.glow_enabled = true
	world_env.environment = env
	add_child(world_env)

	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	moon.light_color = Color(0.45, 0.55, 0.80)
	moon.light_energy = 0.22
	moon.shadow_enabled = false
	add_child(moon)

	station_light = OmniLight3D.new()
	station_light.position = Vector3(0.0, 4.1, 0.0)
	station_light.light_color = Color(1.0, 0.82, 0.58)
	station_light.light_energy = station_base_energy
	station_light.omni_range = 16.0
	station_light.omni_attenuation = 1.1
	add_child(station_light)

	emergency_light = OmniLight3D.new()
	emergency_light.position = Vector3(-7.0, 3.4, -9.0)
	emergency_light.light_color = Color(1.0, 0.18, 0.14)
	emergency_light.light_energy = 0.7
	emergency_light.omni_range = 11.0
	add_child(emergency_light)

	puzzle_light = OmniLight3D.new()
	puzzle_light.position = Vector3(6.0, 2.4, -15.8)
	puzzle_light.light_color = Color(0.65, 0.80, 1.0)
	puzzle_light.light_energy = 0.35
	puzzle_light.omni_range = 8.0
	add_child(puzzle_light)


func _build_station() -> void:
	var root := Node3D.new()
	root.name = "Station"
	add_child(root)

	# Floor (top surface at y = 0)
	_box(root, Vector3(24.0, 0.4, 38.0), Vector3(0.0, -0.2, 0.0), mat_floor)
	_box_collider(root, Vector3(24.0, 0.4, 38.0), Vector3(0.0, -0.2, 0.0))
	# floor seams
	for i in range(-8, 9):
		_box(root, Vector3(23.6, 0.02, 0.10), Vector3(0.0, 0.012, float(i) * 2.2), mat_wall_dark)

	# Ballast outside the east colonnade
	_box(root, Vector3(26.0, 0.3, 84.0), Vector3(25.0, -0.36, 0.0), _mat(Color(0.07, 0.07, 0.08), 1.0))

	# Walls: west, north (panel wall), south.
	_box(root, Vector3(0.5, 5.0, 38.0), Vector3(-11.25, 2.5, 0.0), mat_wall)
	_box_collider(root, Vector3(0.5, 5.0, 38.0), Vector3(-11.25, 2.5, 0.0))
	_box(root, Vector3(24.0, 5.0, 0.5), Vector3(0.0, 2.5, -18.25), mat_wall)
	_box_collider(root, Vector3(24.0, 5.0, 0.5), Vector3(0.0, 2.5, -18.25))
	_box(root, Vector3(24.0, 5.0, 0.5), Vector3(0.0, 2.5, 18.25), mat_wall_dark)
	_box_collider(root, Vector3(24.0, 5.0, 0.5), Vector3(0.0, 2.5, 18.25))

	# Ceiling and beams
	_box(root, Vector3(24.0, 0.35, 38.0), Vector3(0.0, 5.15, 0.0), mat_wall_dark)
	for bz in [-15.0, -9.0, -3.0, 3.0, 9.0, 15.0]:
		_box(root, Vector3(23.0, 0.35, 0.3), Vector3(0.0, 4.85, bz), mat_wood)

	# East wall segments with the sealed platform door gap at z in [-1.6, 1.6].
	_box(root, Vector3(0.5, 5.0, 16.4), Vector3(11.0, 2.5, -9.8), mat_wall)
	_box_collider(root, Vector3(0.5, 5.0, 16.4), Vector3(11.0, 2.5, -9.8))
	_box(root, Vector3(0.5, 5.0, 16.4), Vector3(11.0, 2.5, 9.8), mat_wall)
	_box_collider(root, Vector3(0.5, 5.0, 16.4), Vector3(11.0, 2.5, 9.8))
	_box(root, Vector3(0.5, 2.4, 3.2), Vector3(11.0, 3.8, 0.0), mat_wall)
	_box_collider(root, Vector3(0.5, 2.4, 3.2), Vector3(11.0, 3.8, 0.0))

	# Dim windows in the east wall
	for wz in [-8.0, 8.0]:
		_box(root, Vector3(0.08, 1.3, 2.2), Vector3(10.72, 2.6, wz), mat_window_dim)
		_box(root, Vector3(0.10, 0.12, 2.4), Vector3(10.72, 3.28, wz), mat_wood)
		_box(root, Vector3(0.10, 0.12, 2.4), Vector3(10.72, 1.92, wz), mat_wood)

	# Columns along the east side
	for cz in [-14.0, -6.0, 6.0, 14.0]:
		_cyl(root, 0.22, 0.26, 5.0, Vector3(10.4, 2.5, cz), mat_rust)
		_box_collider(root, Vector3(0.55, 5.0, 0.55), Vector3(10.4, 2.5, cz))

	# Hanging lamps
	for lz in [-10.0, 0.0, 10.0]:
		_cyl(root, 0.03, 0.03, 0.8, Vector3(0.0, 4.6, lz), mat_black)
		_sphere(root, 0.16, Vector3(0.0, 4.15, lz), mat_window_warm)

	# Posters on the west wall
	var poster_mats: Array = [mat_paper, mat_red, _mat(Color(0.20, 0.30, 0.45), 0.9)]
	var poster_zs: Array = [-6.0, 2.0, 10.0]
	for i in poster_zs.size():
		_box(root, Vector3(0.06, 1.7, 1.15), Vector3(-10.96, 2.4, poster_zs[i]), poster_mats[i])
		_box(root, Vector3(0.08, 0.10, 1.3), Vector3(-10.95, 3.3, poster_zs[i]), mat_wood)

	# Station clock on the north wall
	_cyl(root, 0.55, 0.55, 0.10, Vector3(0.0, 3.5, -17.9), mat_paper, Vector3(90.0, 0.0, 0.0), 24)
	_box(root, Vector3(0.06, 0.42, 0.04), Vector3(0.0, 3.62, -17.82), mat_black, Vector3(0.0, 0.0, 35.0))
	_box(root, Vector3(0.06, 0.34, 0.04), Vector3(0.10, 3.58, -17.82), mat_black, Vector3(0.0, 0.0, -70.0))

	# The big sign above the sealed door
	var sign := Label3D.new()
	sign.text = "ПОСЛЕДНИЙ ПОЕЗД"
	sign.font_size = 160
	sign.pixel_size = 0.0045
	sign.modulate = Color(0.95, 0.82, 0.50)
	sign.outline_size = 12
	sign.outline_modulate = Color(0.05, 0.04, 0.03)
	sign.position = Vector3(10.65, 3.15, 0.0)
	sign.rotation_degrees.y = -90.0
	root.add_child(sign)

	# Benches
	_bench(Vector3(-9.6, 0.0, -8.0), 90.0)
	_bench(Vector3(-9.6, 0.0, 0.0), 90.0)
	_bench(Vector3(-9.6, 0.0, 8.0), 90.0)
	_bench(Vector3(4.0, 0.0, -12.0), 0.0)

	# Ticket booth (south-west) with a counter
	_box(root, Vector3(3.2, 1.15, 1.3), Vector3(-8.6, 0.57, 13.2), mat_wood_light)
	_box_collider(root, Vector3(3.2, 1.15, 1.3), Vector3(-8.6, 0.57, 13.2))
	_box(root, Vector3(3.4, 0.09, 1.5), Vector3(-8.6, 1.20, 13.2), mat_wood)

	# Small table where the player wakes up (first note)
	_box(root, Vector3(1.7, 0.08, 0.95), Vector3(-5.0, 0.82, 10.0), mat_wood_light)
	for tx in [-5.65, -4.35]:
		for tz in [9.65, 10.35]:
			_box(root, Vector3(0.09, 0.8, 0.09), Vector3(tx, 0.4, tz), mat_wood)

	# Luggage piles
	_crate(Vector3(-9.8, 0.0, -14.5), Vector3(1.1, 0.8, 1.1), 15.0)
	_crate(Vector3(-9.7, 0.8, -14.4), Vector3(0.85, 0.65, 0.85), -10.0)
	_crate(Vector3(8.6, 0.0, 15.5), Vector3(1.2, 0.9, 1.0), 25.0)
	_crate(Vector3(-3.0, 0.0, 14.0), Vector3(1.0, 0.62, 0.9), 5.0)

	# The sealed platform door (slides down when opened)
	door_group = Node3D.new()
	door_group.position = Vector3(10.9, 0.0, 0.0)
	root.add_child(door_group)
	_box(door_group, Vector3(0.35, 2.6, 3.2), Vector3(0.0, 1.3, 0.0), mat_metal)
	for by in [0.75, 1.3, 1.85]:
		_box(door_group, Vector3(0.16, 0.18, 3.4), Vector3(-0.24, by, 0.0), mat_rust)
	_box(door_group, Vector3(0.10, 0.55, 0.7), Vector3(-0.26, 1.3, 0.0), mat_brass)

	door_body = StaticBody3D.new()
	door_body.position = Vector3(10.9, 1.3, 0.0)
	door_collision = CollisionShape3D.new()
	var door_shape := BoxShape3D.new()
	door_shape.size = Vector3(0.5, 2.6, 3.3)
	door_collision.shape = door_shape
	door_body.add_child(door_collision)
	root.add_child(door_body)

	# Crates near the electrical panel (fuse #3 spot)
	_crate(Vector3(7.6, 0.0, -16.6), Vector3(1.1, 0.85, 1.0), 8.0)
	_crate(Vector3(6.0, 0.0, -16.8), Vector3(1.0, 0.6, 0.9), -6.0)


func _build_train() -> void:
	# Tracks along Z at x = 15.7 / 17.3
	var tracks := Node3D.new()
	tracks.name = "Tracks"
	add_child(tracks)
	for rz in range(-70, 71, 2):
		_box(tracks, Vector3(3.4, 0.12, 0.55), Vector3(16.5, -0.14, float(rz)), mat_wood)
	for rx in [15.7, 17.3]:
		_box(tracks, Vector3(0.13, 0.18, 84.0), Vector3(rx, 0.02, 0.0), mat_metal)

	train_body = Node3D.new()
	train_body.name = "Train"
	train_body.position = Vector3(16.5, 0.0, 0.0)
	add_child(train_body)

	# v2: textured passenger car (drawn warm windows, rivets, grime) as the
	# main body. Falls back to the primitive-built car if the GLB is absent.
	var car := _load_glb(MODEL_TRAIN_CAR, Vector3(0.0, 0.0, 0.5), Vector3.ONE, 0.0)
	if car.get_child_count() > 0:
		train_body.remove_child(car)
		car.position = Vector3(0.0, 0.0, 0.5)
		train_body.add_child(car)
	else:
		_box(train_body, Vector3(3.1, 2.7, 18.0), Vector3(0.0, 2.05, 0.0), mat_train)
		_box(train_body, Vector3(2.9, 0.45, 17.0), Vector3(0.0, 3.6, 0.0), mat_train_roof)
		_box(train_body, Vector3(2.8, 0.6, 16.0), Vector3(0.0, 0.5, 0.0), mat_black)
		_box(train_body, Vector3(3.2, 0.25, 18.2), Vector3(0.0, 3.35, 0.0), mat_brass)
		for wz in [-7.5, -5.5, -3.5, 3.5, 5.5, 7.5]:
			_box(train_body, Vector3(0.07, 0.95, 1.35), Vector3(-1.58, 2.45, wz), mat_window_warm)
		for wz in [-6.5, -3.0, 3.0, 6.5]:
			for wx in [-1.35, 1.35]:
				_cyl(train_body, 0.48, 0.48, 0.22, Vector3(wx, 0.48, wz), mat_black, Vector3(0.0, 0.0, 90.0), 18)

	# the open doorway the player must reach (kept in code so the win
	# trigger and the glowing door always line up with the platform gap)
	_box(train_body, Vector3(0.08, 2.15, 1.35), Vector3(-1.60, 1.85, 0.0), mat_black)
	_box(train_body, Vector3(0.06, 2.0, 1.15), Vector3(-1.63, 1.85, 0.0), mat_window_warm)
	_box(train_body, Vector3(0.10, 2.3, 0.14), Vector3(-1.62, 1.85, -0.72), mat_brass)
	_box(train_body, Vector3(0.10, 2.3, 0.14), Vector3(-1.62, 1.85, 0.72), mat_brass)

	# locomotive front at the -Z end
	_cyl(train_body, 0.22, 0.34, 0.9, Vector3(0.0, 4.15, -7.6), mat_black)
	_sphere(train_body, 0.26, Vector3(0.0, 2.3, -9.05), mat_window_warm)
	var headlight := SpotLight3D.new()
	headlight.position = Vector3(0.0, 2.3, -9.1)
	headlight.light_color = Color(1.0, 0.88, 0.62)
	headlight.light_energy = 2.5
	headlight.spot_range = 26.0
	headlight.spot_angle = 28.0
	train_body.add_child(headlight)

	# Win trigger: the boarding apron between the door gap and the train
	train_hit_area = Area3D.new()
	train_hit_area.position = Vector3(12.9, 1.0, 0.0)
	var tcol := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.2, 2.4, 4.2)
	tcol.shape = tshape
	train_hit_area.add_child(tcol)
	add_child(train_hit_area)


func _build_props() -> void:
	# Antique camera on the ticket-booth counter (real GLB)
	_load_glb(MODEL_CAMERA, Vector3(-8.6, 1.25, 13.2), Vector3.ONE * 0.45, 35.0)
	# Lantern GLB on a west bench + a real point light to match
	_load_glb(MODEL_LANTERN, Vector3(-9.7, 0.62, -8.0), Vector3.ONE * 1.15, 20.0)
	var lantern_light := OmniLight3D.new()
	lantern_light.position = Vector3(-9.7, 1.0, -8.0)
	lantern_light.light_color = Color(1.0, 0.72, 0.38)
	lantern_light.light_energy = 0.8
	lantern_light.omni_range = 5.0
	add_child(lantern_light)
	# Boom box GLB near the spawn table
	_load_glb(MODEL_BOOMBOX, Vector3(-6.4, 0.05, 8.6), Vector3.ONE * 0.85, 65.0)
	# Motionless figures in the corners (real GLB, dark material)
	var spots: Array = [
		[Vector3(-9.9, 0.0, -12.5), 140.0],
		[Vector3(3.2, 0.0, -15.6), -35.0],
		[Vector3(-10.1, 0.0, 5.0), 95.0],
	]
	for spot in spots:
		var fig := _load_glb(MODEL_FIGURE, spot[0], Vector3.ONE * 0.95, spot[1])
		_apply_material_deep(fig, mat_dark_cloth)
	# A body lying by the south luggage — it does not move. Probably.
	var body_fig := _load_glb(MODEL_FIGURE, Vector3(-8.9, 0.32, 15.8), Vector3.ONE * 0.95, 20.0)
	body_fig.rotation_degrees = Vector3(-88.0, 20.0, 0.0)
	_apply_material_deep(body_fig, _mat(Color(0.16, 0.14, 0.13), 0.95))

	# Blender-generated platform lantern by the sealed door (emissive GLB),
	# with a small warm light to match it.
	_load_glb(MODEL_PLATFORM_LANTERN, Vector3(10.15, 0.0, 2.6), Vector3.ONE, 30.0)
	var gen_lantern_light := OmniLight3D.new()
	gen_lantern_light.position = Vector3(10.15, 0.95, 2.6)
	gen_lantern_light.light_color = Color(1.0, 0.78, 0.45)
	gen_lantern_light.light_energy = 0.7
	gen_lantern_light.omni_range = 5.0
	add_child(gen_lantern_light)

	# Khronos BrainStem as a dormant organic mass on the north-east crates.
	_load_glb(MODEL_BRAIN, Vector3(7.6, 0.85, -16.6), Vector3.ONE * 0.7, 40.0)

	# Blender-generated broken locomotive far down the tracks: a cold
	# silhouette you can see from the platform door. (The playable train
	# at the station is built in _build_train.)
	_load_glb(MODEL_BROKEN_TRAIN, Vector3(16.5, 0.0, -34.0), Vector3.ONE, 180.0)

	# --- v2: detailed textured Blender props ---
	# Ticket machine with a glowing phosphor screen, against the west wall.
	_load_glb(MODEL_TICKET_MACHINE, Vector3(-10.45, 0.0, 4.5), Vector3.ONE, 90.0)
	var tm_light := OmniLight3D.new()
	tm_light.position = Vector3(-10.0, 1.5, 4.5)
	tm_light.light_color = Color(0.45, 1.0, 0.55)
	tm_light.light_energy = 0.35
	tm_light.omni_range = 2.6
	add_child(tm_light)
	# Leather suitcases: by the spawn table, by the panel, on benches.
	_load_glb(MODEL_SUITCASE, Vector3(-6.2, 0.0, 9.2), Vector3.ONE, 35.0)
	_load_glb(MODEL_SUITCASE, Vector3(5.2, 0.0, -17.2), Vector3.ONE, -70.0)
	_load_glb(MODEL_SUITCASE, Vector3(-9.6, 0.62, 8.0), Vector3.ONE, 95.0)
	# Detailed slatted benches in place of the plain ones near the spawn.
	_load_glb(MODEL_BENCH_DETAIL, Vector3(-4.5, 0.0, 12.0), Vector3.ONE, -18.0)
	_load_glb(MODEL_BENCH_DETAIL, Vector3(2.5, 0.0, -6.0), Vector3.ONE, 84.0)
	# Horror posters on the west wall (replacing the plain colored boxes):
	_load_glb(MODEL_POSTER_EYE, Vector3(-10.9, 1.15, -6.0), Vector3.ONE, 90.0)
	_load_glb(MODEL_POSTER_TRAIN, Vector3(-10.9, 1.15, 2.0), Vector3.ONE, 90.0)
	_load_glb(MODEL_POSTER_WARNING, Vector3(-10.9, 1.15, 10.0), Vector3.ONE, 90.0)
	# Station clock frozen at 3:07 on the north wall (in the old clock's spot)
	_load_glb(MODEL_CLOCK, Vector3(0.0, 3.6, -17.85), Vector3.ONE, 0.0)


func _build_puzzle() -> void:
	# Electrical panel on the north wall
	var panel_root := Node3D.new()
	panel_root.position = Vector3(6.0, 0.0, -17.85)
	add_child(panel_root)
	_box(panel_root, Vector3(2.6, 2.3, 0.35), Vector3(0.0, 1.9, 0.0), mat_metal)
	_box(panel_root, Vector3(2.2, 1.9, 0.10), Vector3(0.0, 1.9, 0.16), mat_black)
	panel_lamp_mat = _mat(Color(0.5, 0.08, 0.06), 0.4, 0.0, Color(1.0, 0.1, 0.08), 2.0)
	for i in 3:
		var fx: float = -0.7 + float(i) * 0.7
		_cyl(panel_root, 0.13, 0.13, 0.42, Vector3(fx, 2.15, 0.28), mat_black, Vector3(90.0, 0.0, 0.0), 12)
		_sphere(panel_root, 0.07, Vector3(fx, 2.62, 0.24), panel_lamp_mat)
	_box(panel_root, Vector3(1.8, 0.5, 0.08), Vector3(0.0, 1.30, 0.24), mat_rust)
	_box_collider(panel_root, Vector3(2.6, 2.3, 0.6), Vector3(0.0, 1.9, 0.15))

	# Fuses
	_make_fuse(Vector3(-9.7, 0.70, -7.2), 0)
	_make_fuse(Vector3(9.2, 1.02, -16.4), 1)
	_make_fuse(Vector3(-2.9, 0.74, 13.8), 2)

	# Battery pickups
	_make_battery(Vector3(-8.6, 1.32, 12.6), 0, 25.0)
	_make_battery(Vector3(-9.6, 0.70, 0.4), 1, -15.0)
	_make_battery(Vector3(-9.7, 0.72, 8.6), 2, 40.0)
	_make_battery(Vector3(8.4, 0.16, -14.8), 3, 70.0)
	_make_battery(Vector3(4.2, 0.16, -11.2), 4, -50.0)

	# Notes
	_make_note(Vector3(-5.0, 0.90, 10.0), 0, 12.0)
	_make_note(Vector3(-9.7, 0.68, -8.9), 1, -30.0)
	_make_note(Vector3(6.05, 0.68, -16.7), 2, 55.0)
	_make_note(Vector3(8.65, 0.98, 15.4), 3, -12.0)
	# v2: ticket note by the machine, timetable by the eye poster
	_make_note(Vector3(-10.2, 0.78, 5.3), 4, 65.0)
	_make_note(Vector3(-10.7, 0.66, -4.2), 5, -48.0)


func _make_fuse(pos: Vector3, idx: int) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = float(idx * 40)
	add_child(root)
	var glass := _mat(Color(0.85, 0.92, 1.0, 0.45), 0.15)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cyl(root, 0.085, 0.085, 0.36, Vector3.ZERO, glass, Vector3(0.0, 0.0, 90.0), 12)
	_cyl(root, 0.028, 0.028, 0.40, Vector3.ZERO,
		_mat(Color(1.0, 0.62, 0.15), 0.35, 1.0, Color(1.0, 0.55, 0.12), 1.8), Vector3(0.0, 0.0, 90.0), 8)
	for sx in [-0.21, 0.21]:
		_cyl(root, 0.10, 0.10, 0.09, Vector3(sx, 0.0, 0.0), mat_brass, Vector3(0.0, 0.0, 90.0), 12)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.70, 0.30)
	glow.light_energy = 0.45
	glow.omni_range = 2.2
	root.add_child(glow)
	fuse_visuals.append(root)
	var area := _make_area(root, Vector3(0.0, 0.15, 0.0), 1.0)
	area.body_entered.connect(Callable(self, "_on_fuse_body_entered").bind(idx))
	fuse_areas.append(area)


func _make_battery(pos: Vector3, idx: int, rot_y_deg: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	add_child(root)
	_box(root, Vector3(0.52, 0.20, 0.32), Vector3(0.0, 0.10, 0.0), mat_battery)
	_box(root, Vector3(0.54, 0.07, 0.34), Vector3(0.0, 0.22, 0.0), mat_battery_top)
	for sx in [-0.15, 0.15]:
		_cyl(root, 0.05, 0.05, 0.08, Vector3(sx, 0.29, 0.0), mat_metal, Vector3.ZERO, 10)
	_box(root, Vector3(0.30, 0.05, 0.02), Vector3(0.0, 0.12, 0.175), mat_window_warm)
	battery_visuals.append(root)
	var area := _make_area(root, Vector3(0.0, 0.2, 0.0), 1.0)
	area.body_entered.connect(Callable(self, "_on_battery_body_entered").bind(idx))
	battery_areas.append(area)


func _make_note(pos: Vector3, idx: int, rot_y_deg: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	add_child(root)
	_box(root, Vector3(0.46, 0.02, 0.62), Vector3.ZERO, mat_paper)
	for i in 4:
		_box(root, Vector3(0.34, 0.012, 0.035), Vector3(0.0, 0.016, -0.18 + float(i) * 0.12), mat_wall_dark)
	note_visuals.append(root)
	var area := _make_area(root, Vector3(0.0, 0.2, 0.0), 1.1)
	note_areas.append(area)


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.set_script(PlayerScript)
	player.position = Vector3(-5.0, 0.1, 14.5)
	add_child(player)
	# Script _ready runs on entering the tree; disable input until START.
	player.controls_enabled = false
	player.set_physics_process(false)


func _build_monster() -> void:
	monster = CharacterBody3D.new()
	monster.set_script(MonsterScript)
	monster.position = Vector3(8.0, 0.0, -14.0)
	monster.rotation_degrees.y = 180.0
	add_child(monster)

	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.5
	capsule.height = 1.9
	col.shape = capsule
	col.position = Vector3(0.0, 0.95, 0.0)
	monster.add_child(col)

	var visual := Node3D.new()
	visual.name = "Visual"
	monster.add_child(visual)

	# v2: detailed textured Conductor (conductor_v2.glb) — cloth texture,
	# spine bumps, tattered coat, satchel, and a glowing hand lantern.
	# Falls back to the v1 model if the new GLB is missing.
	var conductor := _load_glb(MODEL_CONDUCTOR_V2, Vector3.ZERO, Vector3.ONE * 1.0, 0.0)
	if conductor.get_child_count() == 0:
		conductor = _load_glb(MODEL_CONDUCTOR, Vector3.ZERO, Vector3.ONE * 1.0, 0.0)
	monster.remove_child(conductor)
	visual.add_child(conductor)
	# Flickering lantern light in his hand (front-right of the model).
	var hand_light := OmniLight3D.new()
	hand_light.position = Vector3(0.55, 1.5, -0.3)
	hand_light.light_color = Color(1.0, 0.76, 0.42)
	hand_light.light_energy = 0.9
	hand_light.omni_range = 6.0
	visual.add_child(hand_light)

	monster.call("bind_visual", visual)
	monster.call("set_waypoints", [
		Vector3(8.0, 0.0, -14.0),
		Vector3(-8.0, 0.0, -10.0),
		Vector3(-8.0, 0.0, 10.0),
		Vector3(8.0, 0.0, 14.0),
		Vector3(0.0, 0.0, 0.0),
	])
	monster.set("target", player)


# ------------------------------------------------------------------ director

func _build_director() -> void:
	audio = Node.new()
	audio.name = "HorrorAudio"
	add_child(audio)

	director = Node.new()
	director.set_script(CutsceneScript)
	director.name = "CutsceneDirector"
	add_child(director)
	director.setup(player, player.camera)


func _build_triggers() -> void:
	_make_trigger("enter_machine_zone", Vector3(-9.4, 1.0, 4.5), 2.2, Callable(self, "_on_machine_zone")
	)
	_make_trigger("enter_eye_zone", Vector3(-9.2, 1.2, -6.0), 2.4, Callable(self, "_on_eye_zone"))
	_make_trigger("enter_panel_zone", Vector3(6.0, 1.2, -16.2), 2.6, Callable(self, "_on_panel_zone"))
	_make_trigger("enter_platform_zone", Vector3(11.8, 1.0, 0.0), 2.6, Callable(self, "_on_platform_zone"))


func _make_trigger(event_name: String, pos: Vector3, radius: float, callback: Callable) -> void:
	var area := _make_area(self, pos, radius)
	area.body_entered.connect(func(body: Node3D) -> void:
		if body.is_in_group("player"):
			callback.call()
	)
	area.set_meta("event_id", event_name)


func _once(event_name: String) -> bool:
	if bool(scripted_events_done.get(event_name, false)):
		return false
	scripted_events_done[event_name] = true
	return true


func _on_machine_zone() -> void:
	if not _once("machine_mini_scene"):
		return
	if director == null or not is_instance_valid(director) or bool(director.active):
		return
	play_siren_lights()
	var steps: Array = [
		{"type": "line", "who": "Вы", "text": "Экран автомата горит... «INSERT COIN». Монета на полке — как раз по размеру.", "dur": 4.5},
		{"type": "call", "fn": Callable(self, "_machine_coin_play")},
		{"type": "line", "who": "Автомат", "text": "БИП-БИП... БИЛЕТ 357. МЕСТО 13. ПОСАДКА ЗАКРЫТА.", "dur": 4.5},
		{"type": "cam", "pos": Vector3(-8.6, 1.8, 4.5), "look": Vector3(-10.4, 1.4, 4.5), "dur": 2.5},
		{"type": "line", "who": "Вы", "text": "Он печатает билет с вашим именем — и тут же его перечёркивает. Свет мигнул...", "dur": 4.5},
	]
	director.play_sequence(steps, Callable(self, "_after_machine_scene"))


func _machine_coin_play() -> void:
	play_ui_click()
	station_base_energy = 0.35
	if station_light != null:
		station_light.light_energy = 0.2
	show_hint("Автомат гудит... свет гаснет.", 3.0)


func _after_machine_scene() -> void:
	station_base_energy = 1.15
	if station_light != null:
		station_light.light_energy = 0.32
	show_hint("Свет вернулся. Билет исчез с лотка.", 4.0)


func _on_eye_zone() -> void:
	if not _once("eye_stare"):
		return
	if director != null and bool(director.active):
		return
	play_siren_lights()
	show_hint("Плакат с глазом... кажется, он моргнул.", 4.0)
	scare_cooldown = 6.0


func _on_panel_zone() -> void:
	if player == null:
		return
	if fuses_found >= 3 and not power_restored:
		restore_power()
	elif fuses_found > 0 and not power_restored:
		show_hint("Электрощит: не хватает предохранителей (%d из 3)." % fuses_found, 4.0)


func _on_platform_zone() -> void:
	if door_sealed:
		return
	if not _once("platform_whistle"):
		return
	play_train_whistle()
	show_hint("Свисток поезда! Он ждёт только вас...", 4.0)


func play_ui_click() -> void:
	if audio == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = _synth_tone(880.0, 0.12, 0.35)
	p.volume_db = -8.0
	audio.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func play_siren_lights() -> void:
	station_base_energy = 0.3
	if station_light != null:
		station_light.light_energy = 0.25
	scare_cooldown = 5.0
	if player != null:
		player.shake = maxf(float(player.shake), 0.3)


func play_train_whistle() -> void:
	if audio == null:
		return
	for freq in [659.0, 523.0]:
		var p := AudioStreamPlayer.new()
		p.stream = _synth_tone(freq, 0.9, 0.5)
		p.volume_db = -10.0
		audio.add_child(p)
		p.play()
		p.finished.connect(p.queue_free)


func _synth_tone(freq: float, duration: float, volume: float) -> AudioStreamWAV:
	var sample_rate: int = 22050
	var count: int = int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t: float = float(i) / float(sample_rate)
		var env: float = exp(-4.0 * t / duration)
		var s: float = sin(TAU * freq * t) * volume * env
		var v: int = int(clampf(s, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream


func play_footstep_sound() -> void:
	if audio == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = _synth_tone(140.0, 0.09, 0.22)
	p.volume_db = -14.0
	audio.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func _play_intro_cutscene() -> void:
	if director == null or intro_cutscene_done:
		return
	intro_cutscene_done = true
	var steps: Array = [
		{"type": "line", "who": "03:07. Станция «Последний Поезд».", "text": "Вы просыпаетесь на скамейке. Голова раскалывается. Вокруг — никого. Часы на стене стоят: 3:07.", "dur": 5.0},
		{"type": "cam", "pos": Vector3(-3.4, 2.4, 15.5), "look": Vector3(-5.0, 1.2, 10.0), "dur": 3.0},
		{"type": "line", "who": "Вы", "text": "Последний поезд ещё стоит на путях... а дверь на платформу заперта. И что-то ходит в темноте.", "dur": 5.0},
		{"type": "cam", "pos": Vector3(-8.5, 2.6, 13.0), "look": Vector3(10.0, 1.2, 0.0), "dur": 3.0},
		{"type": "line", "who": "Вы", "text": "Надо прочитать записку на столе. Он слышит шаги. Он слышит всё.", "dur": 5.0},
	]
	director.play_sequence(steps, Callable(self, "_after_intro_cutscene"))


func _after_intro_cutscene() -> void:
	set_objective("Найдите записку на столе перед вами и прочитайте её (E).")
	show_hint("Прочитайте записку на столе (E). Что-то уже ищет вас в темноте...", 5.0)


func play_finale_cutscene() -> void:
	if director == null:
		return
	won = false
	win_pending = false
	var steps: Array = [
		{"type": "line", "who": "Кондуктор", "text": "Билет, пожалуйста.", "dur": 3.5},
		{"type": "cam", "pos": Vector3(13.2, 2.0, 0.0), "look": Vector3(16.5, 1.8, 0.0), "dur": 2.5},
		{"type": "line", "who": "Вы", "text": "Двери захлопнулись. Поезд тронулся. В окне — его фигура. Он машет рукой. Он всегда машет рукой.", "dur": 5.0},
		{"type": "call", "fn": Callable(self, "_start_train_departure")},
	]
	director.play_sequence(steps, Callable(self, "_finale_finished"))


func _start_train_departure() -> void:
	train_departing = true
	play_train_whistle()


func _finale_finished() -> void:
	_show_end(true)


# ------------------------------------------------------------------ UI

func _full_rect(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0


func _bar(parent: Control, y: float, label_text: String, fill: Color) -> ProgressBar:
	var lab := Label.new()
	lab.text = label_text
	lab.position = Vector2(16.0, y)
	lab.add_theme_font_size_override("font_size", 14)
	lab.add_theme_color_override("font_color", Color(0.92, 0.90, 0.84))
	lab.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	lab.add_theme_constant_override("shadow_offset_x", 1)
	lab.add_theme_constant_override("shadow_offset_y", 1)
	parent.add_child(lab)
	var bar := ProgressBar.new()
	bar.position = Vector2(16.0, y + 20.0)
	bar.custom_minimum_size = Vector2(220.0, 16.0)
	bar.size = Vector2(220.0, 16.0)
	bar.max_value = 100.0
	bar.value = 100.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	bg.corner_radius_top_left = 4
	bg.corner_radius_top_right = 4
	bg.corner_radius_bottom_left = 4
	bg.corner_radius_bottom_right = 4
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.corner_radius_top_left = 4
	fg.corner_radius_top_right = 4
	fg.corner_radius_bottom_left = 4
	fg.corner_radius_bottom_right = 4
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	parent.add_child(bar)
	return bar


func _build_ui() -> void:
	var hud := Control.new()
	hud.name = "HUD"
	_full_rect(hud)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)

	objective_label = Label.new()
	objective_label.position = Vector2(16.0, 10.0)
	objective_label.custom_minimum_size = Vector2(560.0, 64.0)
	objective_label.size = Vector2(560.0, 64.0)
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.add_theme_font_size_override("font_size", 19)
	objective_label.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78))
	objective_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	objective_label.add_theme_constant_override("shadow_offset_x", 1)
	objective_label.add_theme_constant_override("shadow_offset_y", 1)
	hud.add_child(objective_label)

	fuse_label = Label.new()
	fuse_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	fuse_label.offset_left = -330.0
	fuse_label.offset_top = 10.0
	fuse_label.offset_right = -16.0
	fuse_label.offset_bottom = 44.0
	fuse_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fuse_label.add_theme_font_size_override("font_size", 20)
	fuse_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.50))
	fuse_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	fuse_label.add_theme_constant_override("shadow_offset_x", 1)
	fuse_label.add_theme_constant_override("shadow_offset_y", 1)
	hud.add_child(fuse_label)

	health_bar = _bar(hud, 588.0, "ЗДОРОВЬЕ", Color(0.75, 0.18, 0.16))
	stamina_bar = _bar(hud, 632.0, "ВЫНОСЛИВОСТЬ", Color(0.30, 0.65, 0.35))
	battery_bar = _bar(hud, 676.0, "БАТАРЕЯ ФОНАРЯ [F]", Color(0.95, 0.78, 0.35))

	var dot := Label.new()
	dot.text = "+"
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.offset_left = -12.0
	dot.offset_top = -16.0
	dot.offset_right = 12.0
	dot.offset_bottom = 16.0
	dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dot.add_theme_font_size_override("font_size", 24)
	dot.modulate = Color(1, 1, 1, 0.75)
	hud.add_child(dot)

	interact_label = Label.new()
	interact_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	interact_label.offset_left = -320.0
	interact_label.offset_top = -170.0
	interact_label.offset_right = 320.0
	interact_label.offset_bottom = -132.0
	interact_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interact_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	interact_label.add_theme_font_size_override("font_size", 22)
	interact_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.80))
	interact_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	interact_label.add_theme_constant_override("shadow_offset_x", 1)
	interact_label.add_theme_constant_override("shadow_offset_y", 2)
	hud.add_child(interact_label)

	hint_label = Label.new()
	hint_label.set_anchors_preset(Control.PRESET_CENTER)
	hint_label.offset_left = -460.0
	hint_label.offset_top = 70.0
	hint_label.offset_right = 460.0
	hint_label.offset_bottom = 150.0
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_font_size_override("font_size", 24)
	hint_label.add_theme_color_override("font_color", Color(0.98, 0.92, 0.80))
	hint_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	hint_label.add_theme_constant_override("shadow_offset_x", 1)
	hint_label.add_theme_constant_override("shadow_offset_y", 2)
	hint_label.modulate = Color(1, 1, 1, 0)
	hud.add_child(hint_label)

	# Touch controls (bottom-right). Also draggable with the mouse.
	joystick = Control.new()
	joystick.set_script(JoystickScript)
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	joystick.offset_left = -176.0
	joystick.offset_top = -176.0
	joystick.offset_right = -16.0
	joystick.offset_bottom = -16.0
	hud.add_child(joystick)

	var sprint_btn := Button.new()
	sprint_btn.text = "БЕГ"
	sprint_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	sprint_btn.offset_left = -272.0
	sprint_btn.offset_top = -104.0
	sprint_btn.offset_right = -184.0
	sprint_btn.offset_bottom = -40.0
	sprint_btn.add_theme_font_size_override("font_size", 20)
	sprint_btn.button_down.connect(func() -> void: sprint_held = true)
	sprint_btn.button_up.connect(func() -> void: sprint_held = false)
	hud.add_child(sprint_btn)

	var interact_btn := Button.new()
	interact_btn.text = "E"
	interact_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	interact_btn.offset_left = -272.0
	interact_btn.offset_top = -176.0
	interact_btn.offset_right = -184.0
	interact_btn.offset_bottom = -116.0
	interact_btn.add_theme_font_size_override("font_size", 24)
	interact_btn.pressed.connect(_on_interact_pressed)
	hud.add_child(interact_btn)

	var light_btn := Button.new()
	light_btn.text = "ФОНАРЬ [F]"
	light_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	light_btn.offset_left = -196.0
	light_btn.offset_top = 54.0
	light_btn.offset_right = -16.0
	light_btn.offset_bottom = 104.0
	light_btn.add_theme_font_size_override("font_size", 19)
	light_btn.pressed.connect(func() -> void:
		if player != null and game_started:
			player.toggle_light())
	hud.add_child(light_btn)

	# Note reading panel
	note_panel = PanelContainer.new()
	note_panel.set_anchors_preset(Control.PRESET_CENTER)
	note_panel.offset_left = -330.0
	note_panel.offset_top = -205.0
	note_panel.offset_right = 330.0
	note_panel.offset_bottom = 205.0
	note_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.13, 0.11, 0.09, 0.97)
	panel_style.border_color = Color(0.85, 0.75, 0.55)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(10)
	panel_style.content_margin_left = 28.0
	panel_style.content_margin_right = 28.0
	panel_style.content_margin_top = 24.0
	panel_style.content_margin_bottom = 24.0
	note_panel.add_theme_stylebox_override("panel", panel_style)
	note_panel.visible = false
	hud.add_child(note_panel)
	var note_vbox := VBoxContainer.new()
	note_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_vbox.add_theme_constant_override("separation", 14)
	note_panel.add_child(note_vbox)
	note_title_label = Label.new()
	note_title_label.add_theme_font_size_override("font_size", 28)
	note_title_label.add_theme_color_override("font_color", Color(0.98, 0.88, 0.62))
	note_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_vbox.add_child(note_title_label)
	note_body_label = Label.new()
	note_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_body_label.add_theme_font_size_override("font_size", 21)
	note_body_label.add_theme_color_override("font_color", Color(0.94, 0.90, 0.82))
	note_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_vbox.add_child(note_body_label)
	var note_hint := Label.new()
	note_hint.text = "[ E ] закрыть"
	note_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note_hint.add_theme_font_size_override("font_size", 16)
	note_hint.modulate = Color(1, 1, 1, 0.6)
	note_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_vbox.add_child(note_hint)

	# Damage vignette + blackout
	damage_flash = ColorRect.new()
	_full_rect(damage_flash)
	damage_flash.color = Color(0.55, 0.0, 0.0, 0.0)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(damage_flash)

	blackout_rect = ColorRect.new()
	_full_rect(blackout_rect)
	blackout_rect.color = Color(0, 0, 0, 0)
	blackout_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(blackout_rect)

	_build_title_overlay()
	_build_end_overlay()


func _build_title_overlay() -> void:
	title_overlay = Control.new()
	_full_rect(title_overlay)
	add_child(title_overlay)
	var bg := ColorRect.new()
	_full_rect(bg)
	bg.color = Color(0.01, 0.01, 0.03, 0.72)
	title_overlay.add_child(bg)
	var center := CenterContainer.new()
	_full_rect(center)
	title_overlay.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)

	var title := Label.new()
	title.text = "ПОСЛЕДНИЙ ПОЕЗД"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.55))
	vbox.add_child(title)

	var story := Label.new()
	story.text = "Вы просыпаетесь на пустой станции в 3 часа ночи. Последний поезд ещё ждёт на путях,\nно дверь на платформу заперта, а в темноте что-то ходит.\nНайдите три предохранителя, верните свет — и бегите, пока Кондуктор не нашёл вас."
	story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.custom_minimum_size = Vector2(720.0, 0.0)
	story.add_theme_font_size_override("font_size", 21)
	story.add_theme_color_override("font_color", Color(0.92, 0.90, 0.84))
	vbox.add_child(story)

	var controls := Label.new()
	controls.text = "WASD — движение   •   мышь — обзор   •   Shift — бег (шумно!)\nF — фонарь   •   E — действие   •   на телефоне: джойстик справа внизу,\nсвайп по экрану — обзор, кнопки БЕГ и E"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_theme_font_size_override("font_size", 18)
	controls.modulate = Color(1, 1, 1, 0.75)
	vbox.add_child(controls)

	var start_btn := Button.new()
	start_btn.text = "НАЧАТЬ"
	start_btn.custom_minimum_size = Vector2(300.0, 68.0)
	start_btn.size = Vector2(300.0, 68.0)
	start_btn.add_theme_font_size_override("font_size", 30)
	start_btn.pressed.connect(_on_start_pressed)
	var btn_center := CenterContainer.new()
	btn_center.add_child(start_btn)
	vbox.add_child(btn_center)


func _build_end_overlay() -> void:
	end_overlay = Control.new()
	_full_rect(end_overlay)
	end_overlay.visible = false
	add_child(end_overlay)
	var bg := ColorRect.new()
	_full_rect(bg)
	bg.color = Color(0.0, 0.0, 0.0, 0.78)
	end_overlay.add_child(bg)
	var center := CenterContainer.new()
	_full_rect(center)
	end_overlay.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)

	end_title_label = Label.new()
	end_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_title_label.add_theme_font_size_override("font_size", 52)
	end_title_label.add_theme_color_override("font_color", Color(0.98, 0.86, 0.55))
	vbox.add_child(end_title_label)

	end_body_label = Label.new()
	end_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_body_label.custom_minimum_size = Vector2(680.0, 0.0)
	end_body_label.add_theme_font_size_override("font_size", 21)
	end_body_label.add_theme_color_override("font_color", Color(0.94, 0.92, 0.88))
	vbox.add_child(end_body_label)

	var restart_btn := Button.new()
	restart_btn.text = "ИГРАТЬ СНОВА"
	restart_btn.custom_minimum_size = Vector2(300.0, 62.0)
	restart_btn.size = Vector2(300.0, 62.0)
	restart_btn.add_theme_font_size_override("font_size", 26)
	restart_btn.pressed.connect(func() -> void: get_tree().reload_current_scene())
	var btn_center := CenterContainer.new()
	btn_center.add_child(restart_btn)
	vbox.add_child(btn_center)


# ------------------------------------------------------------------ flow

func _on_start_pressed() -> void:
	if game_started:
		return
	game_started = true
	title_overlay.visible = false
	if player != null:
		player.controls_enabled = true
		player.set_physics_process(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	show_hint("...", 1.0)
	_play_intro_cutscene()


func set_objective(text: String) -> void:
	if objective_label != null:
		objective_label.text = "ЗАДАЧА: " + text


func show_hint(text: String, duration: float = 4.0) -> void:
	if hint_label == null:
		return
	hint_label.text = text
	hint_timer = duration
	hint_label.modulate = Color(1, 1, 1, 1)


func _update_fuse_label() -> void:
	if fuse_label != null:
		fuse_label.text = "Предохранители: %d / 3" % fuses_found


func wake_monster(first_reason: String) -> void:
	if monster_awake:
		return
	monster_awake = true
	if monster != null:
		monster.set("active", true)
	show_hint("Где-то в темноте что-то проснулось... " + first_reason, 5.0)


func _on_fuse_body_entered(body: Node3D, idx: int) -> void:
	if body == null or not body.is_in_group("player"):
		return
	if idx < 0 or idx >= fuse_visuals.size():
		return
	var vis: Node3D = fuse_visuals[idx]
	if not vis.visible:
		return
	vis.visible = false
	var area: Area3D = fuse_areas[idx]
	area.set_deferred("monitoring", false)
	fuses_found += 1
	_update_fuse_label()
	play_ui_click()
	wake_monster("Оно услышало, как вы взяли предохранитель.")
	show_hint("Предохранитель найден: %d из 3" % fuses_found, 3.5)
	if fuses_found >= 3 and not power_restored:
		restore_power()


func _on_battery_body_entered(body: Node3D, idx: int) -> void:
	if body == null or not body.is_in_group("player"):
		return
	if idx < 0 or idx >= battery_visuals.size():
		return
	var vis: Node3D = battery_visuals[idx]
	if not vis.visible:
		return
	vis.visible = false
	var area: Area3D = battery_areas[idx]
	area.set_deferred("monitoring", false)
	if player != null:
		player.add_battery(45.0)
	play_ui_click()
	show_hint("+45% батареи фонаря", 2.5)


func restore_power() -> void:
	power_restored = true
	station_base_energy = 2.1
	if panel_lamp_mat != null:
		panel_lamp_mat.albedo_color = Color(0.2, 0.9, 0.3)
		panel_lamp_mat.emission = Color(0.2, 1.0, 0.35)
	puzzle_light.light_color = Color(0.55, 1.0, 0.65)
	puzzle_light.light_energy = 1.2
	set_objective("Питание восстановлено! Идите к запертой двери на восточной стене и откройте её (E).")
	show_hint("Свет ожил. Дверь на платформу должна открыться.", 5.0)


func _nearest_note_index() -> int:
	if player == null:
		return -2
	var best: int = -1
	var best_dist: float = 2.4
	for i in note_visuals.size():
		var vis: Node3D = note_visuals[i]
		if vis == null:
			continue
		var d: float = player.global_position.distance_to(vis.global_position)
		if d < best_dist:
			best_dist = d
			best = i
	return best


func _door_distance() -> float:
	if player == null:
		return 999.0
	return player.global_position.distance_to(Vector3(10.4, 1.0, 0.0))


func _show_note(idx: int) -> void:
	if idx < 0 or idx >= notes_data.size():
		return
	# v2: the first note triggers a mini cutscene with the monitor voice.
	if idx == 0 and _once("first_note_scene") and director != null and not bool(director.active):
		var data0: Dictionary = notes_data[0]
		var steps0: Array = [
			{"type": "line", "who": str(data0.get("title", "Записка")), "text": str(data0.get("text", "")).replace("\n\n", " "), "dur": 7.0},
			{"type": "line", "who": "Голос из динамика", "text": "ПАССАЖИР 357... ТРИ ПРЕДОХРАНИТЕЛЯ. СВЕТ. ДВЕРЬ. ПОЕЗД. НЕ БЕГИ БЕЗ НУЖДЫ. ОН СЛЫШИТ.", "dur": 5.0},
		]
		director.play_sequence(steps0, Callable(self, "_after_first_note_scene"))
		if not bool(note_read_flags[idx]):
			note_read_flags[idx] = true
			notes_read_count += 1
		set_objective("Соберите 3 предохранителя (светится жёлтым) и отнесите их к электрощиту.")
		wake_monster("Вы прочитали записку вслух — а он услышал.")
		return
	var data: Dictionary = notes_data[idx]
	note_title_label.text = str(data.get("title", "Записка"))
	note_body_label.text = str(data.get("text", ""))
	note_panel.visible = true
	note_open_index = idx
	note_open_timer = 25.0
	if not bool(note_read_flags[idx]):
		note_read_flags[idx] = true
		notes_read_count += 1
	if idx == 0:
		set_objective("Соберите 3 предохранителя (светится жёлтым) и отнесите их к электрощиту.")
	elif idx == 2 and not power_restored:
		set_objective("Найдите все 3 предохранителя, затем вернитесь к электрощиту.")
	wake_monster("Вы прочитали записку вслух — а он услышал.")


func _after_first_note_scene() -> void:
	show_hint("Соберите 3 предохранителя. Он уже идёт на звук.", 4.0)


func _hide_note() -> void:
	note_panel.visible = false
	note_open_index = -1
	note_open_timer = 0.0


func try_interact() -> void:
	if not game_started or game_over:
		return
	if note_open_index >= 0:
		_hide_note()
		return
	if door_sealed and _door_distance() < 3.4:
		if power_restored:
			open_door()
		else:
			show_hint("Дверь заперта. Нужен свет: вставьте 3 предохранителя (%d из 3)." % fuses_found, 4.0)
			if player != null:
				player.shake = maxf(float(player.shake), 0.15)
		return
	var idx: int = _nearest_note_index()
	if idx >= 0:
		_show_note(idx)


func _on_interact_pressed() -> void:
	try_interact()


func open_door() -> void:
	if not door_sealed:
		return
	door_sealed = false
	door_opening = true
	final_chase = true
	if monster != null:
		monster.set("active", true)
		monster.set("rage", true)
	monster_awake = true
	set_objective("Дверь открыта! Бегите к поезду — он идёт за вами!")
	play_train_whistle()
	show_hint("Дверь открыта! БЕГИТЕ К ПОЕЗДУ!", 5.0)


func _apply_door() -> void:
	var drop: float = door_fraction * 2.35
	if door_group != null:
		door_group.position = Vector3(10.9, -drop, 0.0)
	if door_body != null:
		door_body.position = Vector3(10.9, 1.3 - drop, 0.0)
	if door_collision != null and door_fraction > 0.8:
		door_collision.disabled = true


func _win_game() -> void:
	if won or game_over:
		return
	won = true
	if monster != null:
		monster.set("active", false)
	# v2: finale mini-cutscene (Conductor's line, train departure), then the end screen.
	play_finale_cutscene()


func _lose_game() -> void:
	if game_over or won:
		return
	lose_pending = true
	lose_timer = 1.4
	if monster != null:
		monster.set("active", false)


func _show_end(won_game: bool) -> void:
	game_over = true
	win_pending = false
	lose_pending = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	end_overlay.visible = true
	var stats: String = "\n\nВремя: %s   •   Записок прочитано: %d / 6   •   Предохранителей: %d / 3" % [
		_format_time(elapsed), notes_read_count, fuses_found]
	if won_game:
		end_title_label.text = "ВЫ УЕХАЛИ"
		end_title_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.70))
		end_body_label.text = "Поезд уходит в рассвет, а Кондуктор остаётся на пустой станции и ждёт следующего пассажира.\n\nНекоторые фигуры так и стоят в углах. Пусть стоят." + stats
	else:
		end_title_label.text = "КОНДУКТОР НАШЁЛ ВАС"
		end_title_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.40))
		end_body_label.text = "Свет гаснет. Последнее, что вы видите, — красные глаза в темноте и табличку: «Последний поезд». Теперь вы — ещё одна фигура в углу станции." + stats


func _format_time(seconds: float) -> String:
	var total: int = int(seconds)
	return "%02d:%02d" % [total / 60, total % 60]


# ------------------------------------------------------------------ per-frame

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_E:
				try_interact()
			elif key.keycode == KEY_ESCAPE and game_started and not game_over:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				else:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if game_started and not game_over:
		elapsed += delta

	# --- v2: footsteps, heartbeat scream, ambient train whistle ---
	scream_timer -= delta
	train_whistle_timer -= delta
	scare_cooldown = maxf(scare_cooldown - delta, 0.0)
	if train_whistle_timer <= 0.0 and monster_awake and not won:
		train_whistle_timer = randf_range(25.0, 45.0)
		play_train_whistle()
	if player != null and bool(player.controls_enabled) and game_started and not game_over:
		var moving: bool = bool(player.is_moving())
		if moving:
			var step_interval: float = 0.32 if bool(player.is_sprinting()) else 0.48
			_footstep_acc += delta
			if _footstep_acc >= step_interval:
				_footstep_acc = 0.0
				play_footstep_sound()
		if not scream_fired and monster_awake and float(player.health) < 55.0:
			scream_fired = true
			scream_timer = 1.2
			play_train_whistle()
			if player != null:
				player.shake = maxf(float(player.shake), 0.45)
			show_hint("Он совсем рядом!", 3.0)

	# --- light flicker ---
	var t: float = elapsed
	var flicker: float = 0.86 + 0.10 * sin(t * 11.0) + 0.06 * sin(t * 23.7 + 1.7)
	if randf() < 0.012:
		flicker *= 0.35
	if station_light != null:
		station_light.light_energy = station_base_energy * flicker
	if emergency_light != null:
		var pulse_speed: float = 5.0 if final_chase else 2.2
		emergency_light.light_energy = 0.55 + 0.45 * (0.5 + 0.5 * sin(t * pulse_speed))
	if puzzle_light != null and not power_restored:
		puzzle_light.light_energy = 0.22 + 0.16 * absf(sin(t * 7.0)) + (0.25 if randf() < 0.05 else 0.0)

	# --- door opening ---
	if door_opening and door_fraction < 1.0:
		door_fraction = minf(door_fraction + delta * 0.45, 1.0)
		_apply_door()
		if door_fraction >= 1.0:
			door_opening = false
			show_hint("Путь к поезду свободен. БЕГИТЕ!", 4.0)

	# --- train departure ---
	if train_departing and train_body != null:
		train_body.position.z = move_toward(train_body.position.z, -46.0, delta * 7.0)

	# --- hint fade ---
	if hint_timer > 0.0:
		hint_timer -= delta
		var a: float = clampf(hint_timer, 0.0, 1.0)
		hint_label.modulate = Color(1, 1, 1, a)

	# --- note auto-close ---
	if note_open_index >= 0:
		note_open_timer -= delta
		if note_open_timer <= 0.0:
			_hide_note()

	# --- pending end states ---
	if win_pending:
		win_timer -= delta
		if win_timer <= 0.0:
			_show_end(true)
	if lose_pending:
		lose_timer -= delta
		blackout_rect.color = Color(0, 0, 0, clampf(1.0 - lose_timer / 1.4, 0.0, 1.0))
		if lose_timer <= 0.0:
			_show_end(false)

	# --- HUD ---
	if player != null:
		health_bar.value = float(player.health)
		stamina_bar.value = float(player.stamina)
		battery_bar.value = float(player.battery)
		var dmg_a: float = clampf(float(player.shake) * 0.45, 0.0, 0.4)
		if float(player.health) < 35.0 and not bool(player.dead):
			dmg_a = maxf(dmg_a, 0.22 + 0.10 * sin(t * 6.0))
		damage_flash.color = Color(0.55, 0.0, 0.0, dmg_a)


func _physics_process(delta: float) -> void:
	if player == null or not game_started:
		return

	# Touch controls -> player
	if joystick != null:
		player.touch_move = joystick.value
	player.touch_sprint = sprint_held

	if bool(player.dead):
		if not game_over and not won and not lose_pending:
			_lose_game()
		return

	# Win check
	if final_chase and not won and train_hit_area != null:
		if train_hit_area.overlaps_body(player):
			_win_game()
			return

	# Monster interaction: light slows it, proximity hurts
	if monster != null and monster_awake and not won:
		monster_cooldown = maxf(monster_cooldown - delta, 0.0)
		var mpos: Vector3 = (monster as Node3D).global_position
		var head_pos: Vector3 = mpos + Vector3(0.0, 1.5, 0.0)
		var dist: float = player.global_position.distance_to(mpos)
		var lit: bool = bool(player.flashlight_on) and float(player.battery) > 0.5 \
			and player.is_aiming_at(head_pos, 20.0, 40.0)
		monster.set("flash_slow", lit)
		if lit:
			if player.shake < 0.08:
				pass
		if dist < 4.5:
			player.shake = maxf(float(player.shake), clampf(1.0 - dist / 4.5, 0.0, 1.0) * 0.35)
		if dist < 1.7 and monster_cooldown <= 0.0:
			monster_cooldown = 1.3
			player.take_damage(24.0, mpos)
			if float(player.health) > 0.0:
				show_hint("Он коснулся вас! Не дайте ему коснуться снова!", 3.0)

	# Interact prompt
	nearest_note = _nearest_note_index()
	var prompt: String = ""
	if note_open_index >= 0:
		prompt = ""
	elif door_sealed and _door_distance() < 3.4:
		prompt = "[E] Открыть дверь" if power_restored else "Заперто. Нужны 3 предохранителя (%d из 3)" % fuses_found
	elif nearest_note >= 0:
		var data: Dictionary = notes_data[nearest_note]
		prompt = "[E] Читать: " + str(data.get("title", "записка"))
	interact_label.text = prompt
