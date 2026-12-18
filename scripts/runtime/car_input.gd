class_name CarInput
extends Node

@export_node_path("RigidBody3D") var car_path: NodePath = ^"../Player"
@export_node_path("Node3D") var camera_path: NodePath = ^"../CarCamera"

var _car: CarController
var _camera: CarCamera
var _root: Node
var _enabled: bool = false


func _ready() -> void:
	_car = get_node(car_path) as CarController
	_camera = get_node(camera_path) as CarCamera
	_root = get_node("/root/GameRoot")
	_root.ScreenChanged.connect(_on_screen)
	_on_screen(_root.current_screen)


func _physics_process(_delta: float) -> void:
	if not _enabled:
		return
	_car.set_driver_input(Input.get_axis("steer_left", "steer_right"),
		Input.get_action_strength("throttle"), Input.get_action_strength("brake"),
		Input.is_action_pressed("handbrake"), Input.is_action_pressed("nitro"))


func _unhandled_key_input(event: InputEvent) -> void:
	if not _enabled or event.is_echo():
		return
	if event.is_action_pressed("respawn"):
		_car.request_respawn()
	elif event.is_action_pressed("camera_switch"):
		_camera.switch_mode()
	elif event.is_action_pressed("pause"):
		_root.CommandRequested.emit(GameData.UICommand.new(&"pause"))
	else:
		return
	get_viewport().set_input_as_handled()


func _on_screen(screen: StringName) -> void:
	_enabled = screen == &"RaceHUD" and is_instance_valid(_car)
	if is_instance_valid(_car):
		_car.set_driver_input(0.0, 0.0, 0.0, false, false)
	set_physics_process(_enabled)


func _exit_tree() -> void:
	if is_instance_valid(_car):
		_car.set_driver_input(0.0, 0.0, 0.0, false, false)
	if is_instance_valid(_root) and _root.ScreenChanged.is_connected(_on_screen):
		_root.ScreenChanged.disconnect(_on_screen)
