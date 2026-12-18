@tool
extends RefCounted

const DATA_PATH: String = "res://resources/game_data.tres"
const BUS_PATH: String = "res://resources/audio/default_bus_layout.tres"
const ENVIRONMENT_PATH: String = "res://resources/rendering/race_environment.tres"
const FOLDERS: PackedStringArray = [
	"scenes/cars", "scenes/tracks", "scripts/runtime", "resources/audio", "resources/rendering",
	"resources/materials", "resources/textures", "resources/meshes",
	"resources/previews", "shaders", "builds/windows",
	"assets/models/cars", "assets/models/props", "assets/models/nature", "assets/textures"
]


static func setup_project() -> Error:
	for folder: String in FOLDERS:
		var error: Error = DirAccess.make_dir_recursive_absolute("res://" + folder)
		if error != OK:
			return error
	var data: Resource = load(DATA_PATH)
	if data == null or not data.has_method("validate"):
		push_error("Не найден полный каталог GameData: " + DATA_PATH)
		return ERR_INVALID_DATA
	var problems: PackedStringArray = data.call("validate")
	if not problems.is_empty():
		push_error("\n".join(problems))
		return ERR_INVALID_DATA
	_configure_project()
	_configure_input()
	_configure_layers()
	var bus_error: Error = _create_buses()
	if bus_error != OK:
		return bus_error
	var environment_error: Error = _create_environment()
	if environment_error != OK:
		return environment_error
	for pair: Array in [
		["res://scenes/boot.tscn", "Boot"],
		["res://scenes/menu.tscn", "Menu"],
		["res://scenes/race.tscn", "Race"]
	]:
		var scene_error: Error = _create_scene(pair[0], pair[1])
		if scene_error != OK:
			return scene_error
	var car_error: Error = _create_cars(data as GameData)
	if car_error != OK:
		return car_error
	var pad_error: Error = _create_driving_pad()
	if pad_error != OK:
		return pad_error
	for kind: String in ["asphalt", "grass", "checker", "curb"]:
		TrackBuilder.surface_texture(kind, true)
	for definition: Dictionary in (data as GameData).tracks:
		var preview_error: Error = TrackBuilder.save_preview(definition, str(definition["preview"] ))
		if preview_error != OK:
			return preview_error
		var track_error: Error = await _create_track_scene(definition)
		if track_error != OK:
			return track_error
	_create_export_preset()
	var save_error: Error = ProjectSettings.save()
	if save_error == OK:
		print("APEX_SETUP_OK | runtime:16 | cars:5 | buses:4 | tracks:2 | Windows Desktop")
	return save_error


static func _configure_project() -> void:
	var required: Dictionary = {
		"application/config/name": "APEX RUSH",
		"application/run/main_scene": "res://scenes/boot.tscn",
		"application/config/use_custom_user_dir": true,
		"application/config/custom_user_dir_name": "APEX RUSH",
		"autoload/GameRoot": "*res://scripts/runtime/game_root.gd",
		"audio/default_bus_layout": BUS_PATH,
		"physics/common/physics_ticks_per_second": 60,
		"physics/common/physics_interpolation": true,
		"rendering/occlusion_culling/use_occlusion_culling": true
	}
	for key: String in required:
		ProjectSettings.set_setting(key, required[key])
	var defaults: Dictionary = {
		"display/window/size/viewport_width": 1600,
		"display/window/size/viewport_height": 900,
		"display/window/size/window_width_override": 1280,
		"display/window/size/window_height_override": 720,
		"display/window/size/min_width": 1152,
		"display/window/size/min_height": 648,
		"display/window/stretch/mode": "canvas_items",
		"rendering/environment/defaults/default_clear_color": Color("#090a1b"),
		"rendering/textures/default_filters/use_nearest_mipmap_filter": false
	}
	for key: String in defaults:
		if not ProjectSettings.has_setting(key):
			ProjectSettings.set_setting(key, defaults[key])
	# Display size settings have engine defaults even in an empty project.
	if int(ProjectSettings.get_setting("display/window/size/viewport_width", 0)) <= 0:
		ProjectSettings.set_setting("display/window/size/viewport_width", 1600)
		ProjectSettings.set_setting("display/window/size/viewport_height", 900)
	if int(ProjectSettings.get_setting("display/window/size/window_width_override", 0)) <= 0:
		ProjectSettings.set_setting("display/window/size/window_width_override", 1280)
		ProjectSettings.set_setting("display/window/size/window_height_override", 720)
	var plugins: PackedStringArray = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
	if not plugins.has("res://addons/apex_setup/plugin.cfg"):
		plugins.append("res://addons/apex_setup/plugin.cfg")
	ProjectSettings.set_setting("editor_plugins/enabled", plugins)


static func _configure_input() -> void:
	var bindings: Dictionary = {
		"steer_left": [KEY_A, KEY_LEFT], "steer_right": [KEY_D, KEY_RIGHT],
		"throttle": [KEY_W, KEY_UP], "brake": [KEY_S, KEY_DOWN],
		"handbrake": [KEY_SPACE], "nitro": [KEY_SHIFT], "respawn": [KEY_R],
		"camera_switch": [KEY_C], "pause": [KEY_ESCAPE],
		"ui_up": [KEY_UP, KEY_W], "ui_down": [KEY_DOWN, KEY_S],
		"ui_left": [KEY_LEFT, KEY_A], "ui_right": [KEY_RIGHT, KEY_D],
		"ui_accept": [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE], "ui_cancel": [KEY_ESCAPE]
	}
	for action: String in bindings:
		var setting: String = "input/" + action
		var specification: Dictionary = ProjectSettings.get_setting(setting, {
			"deadzone": 0.2, "events": InputMap.action_get_events(action) if InputMap.has_action(action) else []
		}).duplicate(true)
		var events: Array = specification.get("events", [])
		for code: int in bindings[action]:
			var found: bool = false
			for event: InputEvent in events:
				if event is InputEventKey and event.physical_keycode == code:
					found = true
					break
			if not found:
				var key := InputEventKey.new()
				key.physical_keycode = code
				events.append(key)
		specification["events"] = events
		ProjectSettings.set_setting(setting, specification)


static func _configure_layers() -> void:
	for layer_name: String in ["Road", "Vehicle", "Barrier", "Pickup", "Trigger", "Decoration"]:
		var present: bool = false
		var free_index: int = -1
		for index: int in range(1, 33):
			var key: String = "layer_names/3d_physics/layer_%d" % index
			var current: String = str(ProjectSettings.get_setting(key, ""))
			if current == layer_name:
				present = true
				break
			if current.is_empty() and free_index < 0:
				free_index = index
		if not present and free_index > 0:
			ProjectSettings.set_setting("layer_names/3d_physics/layer_%d" % free_index, layer_name)


static func _create_buses() -> Error:
	if ResourceLoader.exists(BUS_PATH):
		return OK
	var layout := AudioBusLayout.new()
	for index: int in range(1, 4):
		layout.set("bus/%d/name" % index, [&"Master", &"Music", &"SFX", &"Engine"][index])
		layout.set("bus/%d/send" % index, &"Master")
	return ResourceSaver.save(layout, BUS_PATH)


static func _create_environment() -> Error:
	if ResourceLoader.exists(ENVIRONMENT_PATH):
		return OK
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = load("res://shaders/gradient_sky.gdshader")
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#4a3a5a")
	environment.ambient_light_energy = 0.3
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.glow_enabled = true
	environment.glow_intensity = 0.6
	environment.glow_hdr_threshold = 1.1
	environment.glow_strength = 0.8
	environment.fog_enabled = true
	environment.fog_light_color = Color("#8b6f47")
	environment.fog_density = 0.015
	if "fog_depth_begin" in environment:
		environment.set("fog_depth_begin", 50.0)
		environment.set("fog_depth_end", 200.0)
	return ResourceSaver.save(environment, ENVIRONMENT_PATH)


static func _create_scene(path: String, scene_name: String) -> Error:
	if ResourceLoader.exists(path):
		return OK
	var root: Node = Node.new() if scene_name == "Boot" else Node3D.new()
	root.name = scene_name
	if root is Node3D:
		var world := WorldEnvironment.new()
		world.name = "WorldEnvironment"
		world.environment = load(ENVIRONMENT_PATH) as Environment
		root.add_child(world)
		world.owner = root
	var packed := PackedScene.new()
	var pack_error: Error = packed.pack(root)
	root.free()
	if pack_error != OK:
		return pack_error
	return ResourceSaver.save(packed, path)


static func _create_cars(data: GameData) -> Error:
	for id: String in GameData.CAR_IDS:
		var path: String = "res://scenes/cars/%s.tscn" % id.to_snake_case()
		var model_hash: String = (id + var_to_str(data.car_definition(id)["body"])).sha256_text()
		if ResourceLoader.exists(path):
			var state: SceneState = (load(path) as PackedScene).get_state()
			var current_model: bool = false
			var same_definition: bool = false
			for i: int in state.get_node_property_count(0):
				if state.get_node_property_name(0, i) == "metadata/model_revision" and int(state.get_node_property_value(0, i)) >= 4:
					current_model = true
				if state.get_node_property_name(0, i) == "metadata/model_hash" and str(state.get_node_property_value(0, i)) == model_hash:
					same_definition = true
			if current_model and same_definition:
				continue
		var car := RigidBody3D.new()
		car.set_script(load("res://scripts/runtime/car_controller.gd"))
		car.name = id
		car.set_meta("model_revision", 4)
		car.set_meta("model_hash", model_hash)
		car.set("car_id", id)
		var visual := ProceduralCar.new()
		visual.name = "Visual"
		visual.car_id = id
		visual.build(data, false)
		car.add_child(visual)
		_assign_owner(car, car)
		var packed := PackedScene.new()
		var error: Error = packed.pack(car)
		car.free()
		if error != OK:
			return error
		error = ResourceSaver.save(packed, path)
		if error != OK:
			return error
	return OK


static func _create_driving_pad() -> Error:
	const PATH: String = "res://scenes/race.tscn"
	const M2_HASH: String = "6ee4d3bc7212e8271cf8c7ea027239ea3a10667b73b29faa7582668cf3d052ef"
	var existing: PackedScene = load(PATH) as PackedScene
	if existing != null:
		var probe: Node = existing.instantiate()
		var is_stub: bool = probe.get_child_count() == 1 and probe.get_child(0) is WorldEnvironment
		var is_m3: bool = probe.has_node("RaceManager") and probe.has_node("TrackBuilder")
		var is_final: bool = str(probe.get_meta("milestone", "")) == "M5"
		probe.free()
		if is_final:
			return OK
		if not is_stub and not is_m3 and FileAccess.get_sha256(PATH) != M2_HASH:
			push_warning("Race изменена вручную; Setup не заменяет сцену. M3 ожидает Player/TrackBuilder/RaceManager.")
			return OK
	var root := Node3D.new()
	root.name = "Race"
	root.set_meta("milestone", "M5")
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = load(ENVIRONMENT_PATH) as Environment
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color("#ffb07a")
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 65.0
	sun.rotation_degrees = Vector3(-30, -45, 0)
	root.add_child(sun)
	var track := TrackBuilder.new()
	track.name = "TrackBuilder"
	root.add_child(track)
	var player := RigidBody3D.new()
	player.set_script(load("res://scripts/runtime/car_controller.gd"))
	player.name = "Player"
	player.position = Vector3(0, 0.85, 0)
	player.freeze = true
	player.add_to_group("Player", true)
	root.add_child(player)
	var camera := Node3D.new()
	camera.set_script(load("res://scripts/runtime/car_camera.gd"))
	camera.name = "CarCamera"
	root.add_child(camera)
	var input := Node.new()
	input.set_script(load("res://scripts/runtime/car_input.gd"))
	input.name = "CarInput"
	root.add_child(input)
	var manager := Node.new()
	manager.set_script(load("res://scripts/runtime/race_manager.gd"))
	manager.name = "RaceManager"
	root.add_child(manager)
	_assign_owner(root, root)
	var packed := PackedScene.new()
	var pack_error: Error = packed.pack(root)
	root.free()
	if pack_error != OK:
		return pack_error
	return ResourceSaver.save(packed, PATH)


static func _create_track_scene(definition: Dictionary) -> Error:
	var target: String = str(definition["scene"])
	var layout_hash: String = var_to_str(definition).sha256_text()
	if FileAccess.file_exists(target):
		var state: SceneState = (load(target) as PackedScene).get_state()
		var generator_version: int = -1
		var same_definition: bool = false
		for i: int in state.get_node_property_count(0):
			if state.get_node_property_name(0, i) == "metadata/apex_generated":
				generator_version = int(state.get_node_property_value(0, i))
			if state.get_node_property_name(0, i) == "metadata/layout_hash":
				same_definition = str(state.get_node_property_value(0, i)) == layout_hash
		if generator_version < 0 or (generator_version >= 16 and same_definition):
			return OK
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var builder := TrackBuilder.new()
	builder.name = "TrackBuilder"
	builder.set_meta("apex_generated", 16)
	builder.set_meta("layout_hash", layout_hash)
	tree.root.add_child(builder)
	await builder.build(definition)
	_assign_owner(builder, builder)
	var packed := PackedScene.new()
	var error: Error = packed.pack(builder)
	if error == OK:
		error = ResourceSaver.save(packed, target)
	builder.queue_free()
	await tree.process_frame
	return error


static func _create_export_preset() -> void:
	if FileAccess.file_exists("res://export_presets.cfg"):
		return
	var config := ConfigFile.new()
	var values: Dictionary = {
		"name": "Windows Desktop", "platform": "Windows Desktop", "runnable": true,
		"export_filter": "all_resources", "include_filter": "", "exclude_filter": "ApexRush/*,builds/*,*.log",
		"export_path": "builds/windows/APEX RUSH.exe"
	}
	for key: String in values:
		config.set_value("preset.0", key, values[key])
	config.set_value("preset.0.options", "binary_format/architecture", "x86_64")
	config.set_value("preset.0.options", "binary_format/embed_pck", true)
	config.set_value("preset.0.options", "debug/export_console_wrapper", 0)
	config.set_value("preset.0.options", "application/company_name", "APEX")
	config.set_value("preset.0.options", "application/product_name", "APEX RUSH")
	config.set_value("preset.0.options", "application/file_version", "1.0.0.0")
	config.set_value("preset.0.options", "application/product_version", "1.0.0.0")
	config.save("res://export_presets.cfg")

static func _assign_owner(node: Node, owner: Node) -> void:
	for child: Node in node.get_children():
		child.owner = owner
		_assign_owner(child, owner)


static func _pad_material(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	return material


static func _pad_box(parent: Node3D, part_name: String, dimensions: Vector3, at: Vector3,
		material: Material, surface_id: String = "", layer_name: String = "Road") -> void:
	var box := CSGBox3D.new()
	box.name = part_name
	box.size = dimensions
	box.position = at
	box.material = material
	if not surface_id.is_empty():
		box.use_collision = true
		box.collision_layer = CarController.layer_mask(layer_name)
		box.collision_mask = CarController.layer_mask("Vehicle")
		box.set_meta("surface", surface_id)
	parent.add_child(box)
