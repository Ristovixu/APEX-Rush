class_name RaceEffects
extends Node3D

var _race: RaceManager
var _data: GameData
var _skids: MultiMesh
var _cursor: int = 0
var _smoke: Array[GPUParticles3D] = []
var _flame: Array[GPUParticles3D] = []
var _last_marks: Array[Vector3] = []
var _sparks: GPUParticles3D
var _root: Node
var _post: ShaderMaterial
var _post_layer: CanvasLayer
var _blur: bool = true
var _post_enabled: bool = true
var _last_boost: bool = false
var _dust: Array[GPUParticles3D] = []
var _bursts: Array[GPUParticles3D] = []
var _burst_index: int = 0
var _trails: MultiMesh
var _trail_life := PackedFloat32Array()
var _trail_cursor: int = 0
var _trail_last: Array[Vector3] = []
var _car_lengths := PackedFloat32Array()
var _flash: float = 0.0
var _flash_color := Color("#5aefda")


func configure(race: RaceManager, data: GameData) -> void:
	_race = race
	_data = data
	_root = get_node("/root/GameRoot")
	_skids = MultiMesh.new()
	_skids.transform_format = MultiMesh.TRANSFORM_3D
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.24, 0.012, 0.8)
	mesh.material = TrackBuilder.material(Color("#272c3b"))
	_skids.mesh = mesh
	_skids.instance_count = int(data.gameplay["skid_capacity"])
	var marks := MultiMeshInstance3D.new()
	marks.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	marks.multimesh = _skids
	add_child(marks)
	for d: RaceManager.Driver in race.drivers:
		_last_marks.append(Vector3.INF)
		var smoke: GPUParticles3D = _particles(Color(0.82, 0.86, 0.92, 0.42), 36, 1.1, 1.6, 0.42)
		add_child(smoke)
		_smoke.append(smoke)
		var flame: GPUParticles3D = _particles(Color("#57eaff"), 24, 0.2, 4.0, 0.14)
		add_child(flame)
		_flame.append(flame)
		var dust: GPUParticles3D = _particles(Color(0.72, 0.58, 0.40, 0.45), 28, 0.9, 1.9, 0.42)
		add_child(dust)
		_dust.append(dust)
		_trail_last.append(Vector3.INF)
		_car_lengths.append(float(data.car_definition(d.car.car_id)["body"]["length"]))
	_sparks = _particles(Color("#ffd461"), 24, 0.35, 6.0, 0.055)
	_sparks.one_shot = true
	add_child(_sparks)
	for i: int in 4:
		var burst: GPUParticles3D = _particles(Color.WHITE, 30, 0.65, 5.0, 0.10)
		burst.one_shot = true
		burst.explosiveness = 0.9
		(burst.process_material as ParticleProcessMaterial).spread = 180.0
		(burst.process_material as ParticleProcessMaterial).gravity = Vector3(0, -2, 0)
		add_child(burst)
		_bursts.append(burst)
	race.world.activity_event.connect(_on_activity)
	_trails = MultiMesh.new()
	_trails.transform_format = MultiMesh.TRANSFORM_3D
	_trails.use_colors = true
	var trail_mesh := BoxMesh.new()
	trail_mesh.size = Vector3(0.06, 0.05, 1.6)
	var trail_material := StandardMaterial3D.new()
	trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.vertex_color_use_as_albedo = true
	trail_material.albedo_color = Color("#73eeff")
	trail_mesh.material = trail_material
	_trails.mesh = trail_mesh
	_trails.instance_count = 192
	_trail_life.resize(192)
	var trails_node := MultiMeshInstance3D.new()
	trails_node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	trails_node.multimesh = _trails
	add_child(trails_node)
	race.drivers[-1].car.body_entered.connect(_on_contact)
	_post_layer = CanvasLayer.new()
	_post_layer.layer = 3
	add_child(_post_layer)
	var rectangle := ColorRect.new()
	rectangle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rectangle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_post = ShaderMaterial.new()
	_post.shader = load("res://shaders/speed_post.gdshader")
	rectangle.material = _post
	_post_layer.add_child(rectangle)
	_root.SettingsChanged.connect(_settings)
	_settings(_root.settings_snapshot())
	restart()


func _particles(color: Color, count: int, lifetime: float, velocity: float, scale_value: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = count
	particles.lifetime = lifetime
	particles.emitting = false
	particles.local_coords = false
	particles.visibility_aabb = AABB(Vector3(-100, -10, -100), Vector3(200, 40, 200))
	var material := ParticleProcessMaterial.new()
	material.direction = Vector3(0, 0.5, 1)
	material.spread = 32.0
	material.initial_velocity_min = velocity * 0.5
	material.initial_velocity_max = velocity
	material.gravity = Vector3(0, 0.35, 0)
	material.scale_min = scale_value * 0.5
	material.scale_max = scale_value
	material.color = color
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	material.color_ramp = texture
	particles.process_material = material
	var mesh := SphereMesh.new()
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.radius = 0.5
	mesh.height = 1.0
	var draw_material := StandardMaterial3D.new()
	draw_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw_material.vertex_color_use_as_albedo = true
	draw_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw_material.albedo_color = color
	mesh.material = draw_material
	particles.draw_pass_1 = mesh
	return particles


func restart() -> void:
	_cursor = 0
	_last_boost = false
	_flash = 0.0
	_trail_life.fill(0.0)
	for i: int in _trails.instance_count:
		_trails.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0, -300, 0)))
	for i: int in _skids.instance_count:
		_skids.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0, -300, 0)))
	for i: int in _last_marks.size():
		_last_marks[i] = Vector3.INF
		_smoke[i].emitting = false
		_flame[i].emitting = false
		_dust[i].emitting = false
		_trail_last[i] = Vector3.INF
	for burst: GPUParticles3D in _bursts:
		burst.emitting = false


func _physics_process(dt: float) -> void:
	if _race == null:
		return
	var running: bool = _race.phase == &"Running"
	_post_layer.visible = running or _race.phase == &"Countdown"
	var player: CarController = _race.drivers[-1].car
	_flash = maxf(0.0, _flash - dt * 0.65)
	if _post_layer.visible:
		_post.set_shader_parameter("strength", clampf((player.speed_kph - 75.0) / 180.0, 0, 0.7) if _blur else 0.0)
		_post.set_shader_parameter("post_enabled", 1.0 if _post_enabled else 0.0)
		_post.set_shader_parameter("speed_fraction", clampf((player.speed_kph - 85.0) / 160.0, 0, 1) if _post_enabled else 0.0)
		_post.set_shader_parameter("boosting", 1.0 if player.nitro_active else 0.0)
		_post.set_shader_parameter("pulse_color", Color(_flash_color, _flash if _post_enabled else 0.0))
	if player.nitro_active and not _last_boost:
		_root.play_cue(&"boost")
	_last_boost = player.nitro_active
	for i: int in _race.drivers.size():
		var car: CarController = _race.drivers[i].car
		var tire_smoke: bool = running and car.drifting and car.grounded_wheels >= 2
		var exhaust: Transform3D = car.global_transform.translated_local(Vector3(0, -0.18, _car_lengths[i] * 0.51))
		_smoke[i].global_transform = exhaust
		_flame[i].global_transform = exhaust
		_smoke[i].emitting = tire_smoke
		_flame[i].emitting = running and (car.nitro_active or car.boost_pad_seconds > 0.0)
		_dust[i].global_transform = exhaust
		_dust[i].emitting = running and car.speed_kph > 22.0 and car.grounded_wheels > 1 and car.surface in [&"Dirt", &"Grass"]
		if _flame[i].emitting and car.global_position.distance_to(_trail_last[i]) > 0.8:
			_trail_last[i] = car.global_position
			for side: float in [-0.45, 0.45]:
				var trail_pose: Transform3D = exhaust.translated_local(Vector3(side, 0, 0.5))
				_trails.set_instance_transform(_trail_cursor, trail_pose)
				_trails.set_instance_color(_trail_cursor, Color(0.5, 0.9, 1.0, 0.8))
				_trail_life[_trail_cursor] = 0.40
				_trail_cursor = (_trail_cursor + 1) % _trails.instance_count
		if tire_smoke and car.global_position.distance_to(_last_marks[i]) > float(_data.gameplay["skid_spacing"]):
			_last_marks[i] = car.global_position
			for side: float in [-0.7, 0.7]:
				var pose: Transform3D = car.global_transform
				pose.origin = car.global_position + car.global_basis.x * side + car.global_basis.z * 1.15
				pose.origin.y = _race.track.position_at(_race.drivers[i].hint).y + 0.025
				pose.basis = _race.track.pose_at(_race.drivers[i].hint).basis
				_skids.set_instance_transform(_cursor, pose)
				_cursor = (_cursor + 1) % _skids.instance_count
	for i: int in _trail_life.size():
		if _trail_life[i] <= 0.0:
			continue
		_trail_life[i] = maxf(0.0, _trail_life[i] - dt)
		_trails.set_instance_color(i, Color(0.5, 0.9, 1.0, _trail_life[i] * 1.8))


func _on_contact(body: Node) -> void:
	if _race.phase != &"Running" or (body is CollisionObject3D and (body as CollisionObject3D).collision_layer & CarController.layer_mask("Road") != 0):
		return
	if _race.drivers[-1].car.speed_kph > 20.0:
		_sparks.global_position = _race.drivers[-1].car.global_position
		_sparks.restart()
		_sparks.emitting = true
		_flash_color = Color("#ffbd6d")
		_flash = 0.12


func _on_activity(at: Vector3, color: Color, kind: StringName) -> void:
	var burst: GPUParticles3D = _bursts[_burst_index]
	_burst_index = (_burst_index + 1) % _bursts.size()
	burst.global_position = at + Vector3.UP * 0.6
	(burst.process_material as ParticleProcessMaterial).color = color
	burst.restart()
	burst.emitting = true
	if kind != &"coin":
		_flash_color = color
		_flash = 0.10


func _settings(state: GameData.SettingsData) -> void:
	_blur = bool(state.get_value(&"motion_blur", true))
	_post_enabled = bool(state.get_value(&"post", true))


func _exit_tree() -> void:
	if is_instance_valid(_root) and _root.SettingsChanged.is_connected(_settings):
		_root.SettingsChanged.disconnect(_settings)
