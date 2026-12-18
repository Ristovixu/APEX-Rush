class_name CarCamera
extends Node3D

@export_node_path("RigidBody3D") var target_path: NodePath = ^"../Player"

var hood_mode: bool = false
var _target: CarController
var _arm: SpringArm3D
var _camera: Camera3D
var _query: PhysicsRayQueryParameters3D
var _settings: Dictionary
var _hood_position: Vector3
var _yaw: float = 0.0
var _time: float = 0.0
var _snap: bool = true
var _shake: bool = true
var _root: Node


func _ready() -> void:
	_target = get_node(target_path) as CarController
	var data: GameData = load("res://resources/game_data.tres")
	_settings = data.camera
	var definition: Dictionary = data.car_definition(_target.car_id)
	_hood_position = Vector3(0, float(definition["body"]["height"]) * 0.68,
		-float(definition["body"]["length"]) * 0.24)
	if _target._visual != null and _target._visual.has_node("camera_mount"):
		_hood_position = (_target._visual.get_node("camera_mount") as Node3D).position
	_arm = SpringArm3D.new()
	_arm.name = "SpringArm3D"
	_arm.margin = float(_settings["collision_margin"])
	_arm.collision_mask = CarController.layer_mask("Road") | CarController.layer_mask("Barrier") | CarController.layer_mask("Decoration")
	_arm.add_excluded_object(_target.get_rid())
	var shape := SphereShape3D.new()
	shape.radius = float(_settings["collision_radius"])
	_arm.shape = shape
	add_child(_arm)
	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.current = true
	_camera.near = 0.08
	_camera.far = 1800.0
	_arm.add_child(_camera)
	_query = PhysicsRayQueryParameters3D.new()
	_query.collision_mask = _arm.collision_mask
	_query.exclude = [_target.get_rid()]
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_root = get_node("/root/GameRoot")
	_root.SettingsChanged.connect(_on_settings)
	_on_settings(_root.settings_snapshot())
	snap_to_target()


func switch_mode() -> void:
	hood_mode = not hood_mode
	_snap = true


func snap_to_target() -> void:
	_snap = true


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_target):
		return
	var at: Transform3D = _target.global_transform
	var flat_forward: Vector3 = -at.basis.z.slide(Vector3.UP).normalized()
	if flat_forward.length_squared() < 0.01:
		flat_forward = Vector3.FORWARD
	var target_yaw: float = atan2(-flat_forward.x, -flat_forward.z)
	var speed_fraction: float = clampf(_target.speed_kph / float(_settings["speed_reference_kph"]), 0.0, 1.0)
	var desired_fov: float = lerpf(float(_settings["fov_min"]), float(_settings["fov_max"]), speed_fraction)
	if _target.nitro_active:
		desired_fov += float(_settings["nitro_fov_bonus"])
	var position_weight: float = 1.0 - exp(-delta / float(_settings["position_damping"]))
	var rotation_weight: float = 1.0 - exp(-delta / float(_settings["rotation_damping"]))
	if _snap:
		position_weight = 1.0
		rotation_weight = 1.0
	_yaw = lerp_angle(_yaw, target_yaw, rotation_weight)
	var height: float = lerpf(float(_settings["height_min"]), float(_settings["height_max"]), speed_fraction)
	# Cancel steady-speed smoothing lag so chase distance stays 6–8 m, not 20 m.
	var desired_pivot: Vector3 = at.origin + Vector3.UP * height + _target.linear_velocity * float(_settings["position_damping"])
	global_position = global_position.lerp(desired_pivot, position_weight)
	global_rotation = Vector3(0, _yaw, 0)
	var distance: float = lerpf(float(_settings["distance_min"]), float(_settings["distance_max"]), speed_fraction)
	var focal: Vector3 = at.origin + Vector3.UP * float(_settings["look_height"]) + flat_forward * float(_settings["look_ahead"])
	if hood_mode:
		global_transform = Transform3D(at.basis.orthonormalized(), at * _hood_position)
		_arm.spring_length = 0.0
		_camera.position = Vector3.ZERO
		_camera.rotation = Vector3.ZERO
	else:
		var desired_eye: Vector3 = global_position + global_basis.z * distance
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		_query.from = focal
		_query.to = desired_eye
		var hit: Dictionary = space.intersect_ray(_query)
		if not hit.is_empty():
			var hit_point: Vector3 = hit["position"]
			var safe_eye: Vector3 = hit_point.move_toward(focal, float(_settings["collision_margin"]))
			distance = minf(distance, maxf(0.0, (safe_eye - global_position).dot(global_basis.z)))
		_arm.spring_length = distance
		# SpringArm performs its shape sweep in addition to this focus-to-eye ray.
		_camera.look_at(focal, Vector3.UP)
	_time += delta
	if _shake and _target.nitro_active:
		var strength: float = float(_settings["shake_radians"]) * speed_fraction
		_camera.rotation.x += sin(_time * 43.0) * strength
		_camera.rotation.z += sin(_time * 31.0) * strength * 0.5
	_camera.fov = lerpf(_camera.fov, desired_fov, rotation_weight)
	if _snap:
		reset_physics_interpolation()
		_camera.reset_physics_interpolation()
		_snap = false


func _on_settings(settings: GameData.SettingsData) -> void:
	_shake = bool(settings.get_value(&"shake", true))


func _exit_tree() -> void:
	if is_instance_valid(_root) and _root.SettingsChanged.is_connected(_on_settings):
		_root.SettingsChanged.disconnect(_on_settings)
