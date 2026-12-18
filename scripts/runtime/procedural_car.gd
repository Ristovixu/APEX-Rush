@tool
class_name ProceduralCar
extends Node3D

@export var car_id: String = "Vesper"
@export var color_id: String = "Cyan"

var wheel_mounts: PackedVector3Array = []
var hood_position: Vector3
var wheel_radius: float = 0.32
var _wheels: Array[Node3D] = []
var _rolls: Array[Node3D] = []
var _paint: ShaderMaterial
var _brake_material: StandardMaterial3D
var _palette: Dictionary = {}
var _wheel_spin: float = 0.0
var imported_model: bool = false
var _imported_paints: Array[ShaderMaterial] = []
static var _model_cache: Dictionary = {}
static var _asset_profiles: Dictionary = {}


func _ready() -> void:
	if not Engine.is_editor_hint() and not imported_model:
		var file: String = "res://assets/models/cars/%s.glb" % car_id.to_lower()
		if _model_exists(file):
			for child: Node in get_children():
				remove_child(child)
				child.queue_free()
			build(load("res://resources/game_data.tres"))
	_cache_parts()


func build(data: GameData, allow_import: bool = true) -> void:
	if get_child_count() > 0:
		_cache_parts()
		return
	var definition: Dictionary = data.car_definition(car_id)
	if allow_import and _load_imported(data):
		return
	var body: Dictionary = definition["body"]
	var length: float = float(body["length"])
	var width: float = float(body["width"])
	var roof_y: float = float(body["height"]) - 0.58
	var belt: float = 0.20 if car_id == "Vortex" else (0.25 if car_id == "Kestrel" else 0.31)
	wheel_radius = float(data.physics["handling"]["wheel_radius_m"])
	_palette = data.colors
	_paint = _paint_material(data.colors.get(color_id, Color.CYAN))
	var dark: StandardMaterial3D = _material(Color("#111720"))
	var rubber: StandardMaterial3D = _material(Color("#171b22"))
	var glass: StandardMaterial3D = _material(Color("#233c4d"), 0.45)
	glass.roughness = 0.16
	var chrome: StandardMaterial3D = _material(Color("#aab9c5"), 0.82)
	chrome.roughness = 0.24
	var lamp: StandardMaterial3D = _material(Color("#e2f6ff"), 0.05, 1.3)
	_brake_material = _material(Color("#e31d3f"), 0.05, 0.6)
	_body_shell(length, width, belt, data)
	var front: float = -length * 0.17
	var roof_front: float = -length * 0.07
	var roof_rear: float = length * 0.23
	var rear: float = length * 0.37
	if car_id == "Vesper":
		roof_rear = length * 0.35
		rear = length * 0.43
	elif car_id == "Raptor":
		roof_rear = length * 0.34
		rear = length * 0.43
	elif car_id == "Kestrel":
		front = -length * 0.08
		roof_front = length * 0.035
		roof_rear = length * 0.16
		rear = length * 0.36
	elif car_id == "Vortex":
		front = -length * 0.27
		roof_front = -length * 0.10
		roof_rear = length * 0.11
		rear = length * 0.26
	elif car_id == "Meridian":
		front = -length * 0.22
		roof_front = -length * 0.10
		roof_rear = length * 0.21
		rear = length * 0.34
	var bottom_half: float = width * 0.43
	var top_half: float = width * (0.34 if car_id != "Vortex" else 0.33)
	var window_bottom: float = belt + 0.035
	_panel("Windshield", Vector3(-bottom_half, window_bottom, front), Vector3(bottom_half, window_bottom, front),
		Vector3(top_half, roof_y - 0.035, roof_front), Vector3(-top_half, roof_y - 0.035, roof_front), glass)
	_panel("RearWindow", Vector3(bottom_half, window_bottom, rear), Vector3(-bottom_half, window_bottom, rear),
		Vector3(-top_half, roof_y - 0.035, roof_rear), Vector3(top_half, roof_y - 0.035, roof_rear), glass)
	_box("Roof", Vector3(top_half * 2.0 + 0.035, 0.055, roof_rear - roof_front + 0.025),
		Vector3(0, roof_y, (roof_front + roof_rear) * 0.5), _paint)
	for side: float in [-1.0, 1.0]:
		var a := Vector3(side * bottom_half, window_bottom, front)
		var b := Vector3(side * top_half, roof_y - 0.015, roof_front)
		var c := Vector3(side * top_half, roof_y - 0.015, roof_rear)
		var d := Vector3(side * bottom_half, window_bottom, rear)
		_panel("SideGlass", a, b, c, d, glass)
		_beam("A_Pillar", a, b, 0.055, _paint)
		_beam("C_Pillar", c, d, 0.075 if car_id == "Vesper" else 0.055, _paint)
		_beam("WindowRail", a, d, 0.034, dark)
		var middle: float = lerpf(roof_front, roof_rear, 0.55)
		_beam("B_Pillar", Vector3(side * bottom_half, window_bottom, middle), Vector3(side * top_half, roof_y, middle), 0.055, dark)
		_box("SideSkirt", Vector3(0.09, 0.10, length * 0.43), Vector3(side * width * 0.50, -0.19, 0), dark)
		_box("DoorHandle", Vector3(0.03, 0.035, 0.14), Vector3(side * width * 0.496, belt - 0.055, length * 0.13), chrome)
		_beam("DoorSeam", Vector3(side * width * 0.496, belt - 0.02, length * 0.19), Vector3(side * width * 0.485, -0.18, length * 0.21), 0.012, dark)
		_beam("MirrorStem", Vector3(side * width * 0.43, belt + 0.09, front + 0.10), Vector3(side * width * 0.57, belt + 0.12, front + 0.13), 0.04, dark)
		_oval("MirrorHousing", Vector3(0.14, 0.085, 0.19), Vector3(side * width * 0.57, belt + 0.13, front + 0.15), _paint)
		_box("MirrorGlass", Vector3(0.17, 0.10, 0.015), Vector3(side * width * 0.57, belt + 0.135, front + 0.31), chrome)
		if car_id == "Meridian":
			_box("RearHandle", Vector3(0.03, 0.035, 0.14), Vector3(side * width * 0.496, belt - 0.055, length * 0.31), chrome)
			_beam("RearDoorSeam", Vector3(side * width * 0.493, belt, length * 0.33), Vector3(side * width * 0.485, -0.13, length * 0.32), 0.012, dark)
		if car_id == "Vortex":
			_panel("SideIntake", Vector3(side * width * 0.505, -0.08, length * 0.16), Vector3(side * width * 0.505, belt + 0.02, length * 0.25),
				Vector3(side * width * 0.505, belt, length * 0.34), Vector3(side * width * 0.505, -0.13, length * 0.31), dark)
		for axle: float in [-1.0, 1.0]:
			_fender(side, axle * length * float(data.physics["handling"]["wheelbase_ratio"]) * 0.5, width, data, _paint)
	_box("FrontSplitter", Vector3(width * 0.94, 0.045, 0.22), Vector3(0, -0.22, -length * 0.465), dark)
	_box("RearDiffuser", Vector3(width * 0.88, 0.12, 0.20), Vector3(0, -0.20, length * 0.47), dark)
	_box("Grille", Vector3(width * 0.63, 0.16, 0.035), Vector3(0, -0.055, -length * 0.507), dark)
	for i: int in 7:
		_box("GrilleFin", Vector3(0.025, 0.12, 0.04), Vector3((i - 3) * width * 0.075, -0.045, -length * 0.512), chrome if car_id == "Meridian" else rubber)
	for side: float in [-1.0, 1.0]:
		var x: float = side * width * 0.32
		if car_id == "Kestrel":
			for light_index: int in 2:
				_cylinder("Projector", 0.10, 0.025, Vector3(x + side * light_index * 0.23, 0.16, -length * 0.507), Vector3(PI * 0.5, 0, 0), lamp)
				_cylinder("RoundTail", 0.085, 0.025, Vector3(x + side * light_index * 0.21, 0.17, length * 0.507), Vector3(PI * 0.5, 0, 0), _brake_material)
		elif car_id == "Vortex":
			_panel("AngularLED", Vector3(x - 0.18, 0.145, -length * 0.487), Vector3(x + 0.15, 0.145, -length * 0.487),
				Vector3(x + 0.11, 0.205, -length * 0.465), Vector3(x - 0.13, 0.205, -length * 0.465), lamp)
		else:
			_box("HeadlightHousing", Vector3(width * 0.27, 0.13, 0.045), Vector3(x, 0.18, -length * 0.505), dark)
			_box("LEDSignature", Vector3(width * 0.245, 0.028, 0.05), Vector3(x, 0.22, -length * 0.511), lamp)
			_box("Projector", Vector3(width * 0.12, 0.055, 0.055), Vector3(x + side * 0.07, 0.145, -length * 0.511), lamp)
			_box("BrakeLight", Vector3(width * 0.26, 0.075, 0.045), Vector3(x, 0.19, length * 0.506), _brake_material)
			if car_id in ["Vesper", "Raptor"]:
				_box("TailVertical", Vector3(0.05, 0.15, 0.035), Vector3(x + side * width * 0.11, 0.23, length * 0.507), _brake_material)
		_cylinder("ExhaustTip", 0.055, 0.17, Vector3(side * width * 0.30, -0.20, length * 0.49), Vector3(PI * 0.5, 0, 0), chrome)
		_beam("Wiper", Vector3(side * 0.05, belt + 0.08, front - 0.01), Vector3(side * width * 0.30, belt + 0.14, front + 0.11), 0.016, dark)
	if car_id == "Vortex":
		_box("FullWidthTail", Vector3(width * 0.74, 0.035, 0.03), Vector3(0, 0.19, length * 0.508), _brake_material)
		for i: int in 6:
			_box("EngineLouver", Vector3(width * 0.56, 0.025, 0.045), Vector3(0, belt + 0.055, length * 0.27 + i * 0.10), dark)
		for i: int in 5:
			_box("DiffuserFin", Vector3(0.025, 0.12, 0.32), Vector3((i - 2) * 0.24, -0.23, length * 0.46), dark)
	if car_id in ["Vortex", "Raptor"]:
		var wing_y: float = roof_y * 0.85 if car_id == "Raptor" else belt + 0.33
		_box("AeroWing", Vector3(width * 1.03, 0.045, 0.26), Vector3(0, wing_y, length * 0.40), dark)
		for side: float in [-1.0, 1.0]:
			_box("WingStrut", Vector3(0.04, wing_y - belt, 0.06), Vector3(side * width * 0.28, (wing_y + belt) * 0.5, length * 0.40), chrome)
			_box("WingEndplate", Vector3(0.025, 0.15, 0.30), Vector3(side * width * 0.51, wing_y + 0.04, length * 0.40), _paint)
	if car_id == "Raptor":
		for i: int in 4:
			_cylinder("RallySpotlight", 0.13, 0.09, Vector3((i - 1.5) * 0.30, 0.26, -length * 0.51), Vector3(PI * 0.5, 0, 0), lamp)
		_box("RoofScoop", Vector3(0.36, 0.10, 0.35), Vector3(0, roof_y + 0.07, roof_front + 0.22), dark)
		for side: float in [-1.0, 1.0]:
			_box("RallyStripe", Vector3(0.13, 0.016, length * 0.20), Vector3(side * 0.20, belt + 0.046, -length * 0.32), _material(Color("#f4e6d4")))
			_box("Mudflap", Vector3(0.28, 0.29, 0.025), Vector3(side * width * 0.45, -0.33, length * 0.355), rubber)
	if car_id in ["Vesper", "Meridian", "Raptor"]:
		_beam("Antenna", Vector3(0, roof_y + 0.02, roof_rear - 0.08), Vector3(0, roof_y + 0.24, roof_rear + 0.02), 0.016, dark)
	_box("LicenseRecess", Vector3(0.48, 0.13, 0.025), Vector3(0, 0.04, length * 0.493), dark)
	_box("LicensePlate", Vector3(0.40, 0.095, 0.029), Vector3(0, 0.04, length * 0.499), _material(Color("#e0e3df")))
	var plate := Label3D.new()
	plate.name = "PlateText"
	plate.text = "APEX %02d" % (GameData.CAR_IDS.find(car_id) + 1)
	plate.font_size = 28
	plate.pixel_size = 0.0016
	plate.outline_size = 0
	plate.modulate = Color("#172333")
	plate.position = Vector3(0, 0.04, length * 0.505)
	add_child(plate)
	_build_wheels(data, width, length, rubber, chrome, dark)
	var hood := Marker3D.new()
	hood.name = "HoodCamera"
	hood.position = Vector3(0, float(body["height"]) * 0.68, -length * 0.24)
	add_child(hood)
	_cache_parts()


static func model_bounds(root: Node3D) -> AABB:
	var bounds := AABB()
	var found: bool = false
	var queue: Array[Node] = [root]
	while not queue.is_empty():
		var node: Node = queue.pop_back()
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mesh: MeshInstance3D = node as MeshInstance3D
			var transform_to_root: Transform3D = Transform3D.IDENTITY
			var cursor: Node3D = mesh
			while cursor != root:
				transform_to_root = cursor.transform * transform_to_root
				cursor = cursor.get_parent() as Node3D
			var box: AABB = transform_to_root * mesh.get_aabb()
			bounds = bounds.merge(box) if found else box
			found = true
		queue.append_array(node.get_children())
	return bounds


static func asset_profile(path: String) -> Dictionary:
	if _asset_profiles.has(path):
		return _asset_profiles[path]
	if not ResourceLoader.exists(path):
		return {}
	var packed: Resource = ResourceLoader.load(path)
	if not packed is PackedScene:
		return {}
	var root: Node3D = (packed as PackedScene).instantiate() as Node3D
	if root == null:
		return {}
	var bounds: AABB = model_bounds(root)
	if bounds.size.length_squared() < 0.001:
		root.free()
		return {}
	var combined := ArrayMesh.new()
	var nodes: Array[Node] = [root]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		if node is MeshInstance3D:
			var mesh := node as MeshInstance3D
			var local: Transform3D = _relative_transform(mesh, root)
			for i: int in mesh.mesh.get_surface_count():
				var tool := SurfaceTool.new()
				tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				tool.append_from(mesh.mesh, i, local)
				var material: Material = mesh.get_active_material(i)
				if material == null:
					var fallback := StandardMaterial3D.new()
					fallback.albedo_color = Color("#9ba49a")
					material = fallback
				tool.set_material(material)
				tool.commit(combined)
		nodes.append_array(node.get_children())
	root.free()
	var profile: Dictionary = {"mesh": combined, "bounds": bounds}
	_asset_profiles[path] = profile
	return profile


static func _model_exists(path: String) -> bool:
	# ResourceLoader can retain an editor cache entry after an optional file is removed.
	return ResourceLoader.exists(path) and (not OS.has_feature("editor") or FileAccess.file_exists(path))


static func asset_instance(path: String, height: float) -> Node3D:
	var profile: Dictionary = asset_profile(path)
	if profile.is_empty():
		return null
	var node := MeshInstance3D.new()
	node.mesh = profile["mesh"]
	var bounds: AABB = profile["bounds"]
	var factor: float = height / maxf(bounds.size.y, 0.01)
	node.scale = Vector3.ONE * factor
	node.position = Vector3(-bounds.get_center().x, -bounds.position.y, -bounds.get_center().z) * factor
	node.set_meta("asset_source", path)
	return node


func _load_imported(data: GameData) -> bool:
	var path: String = "res://assets/models/cars/%s.glb" % car_id.to_lower()
	if not _model_exists(path):
		return false
	if not _model_cache.has(path):
		var packed: Resource = ResourceLoader.load(path)
		if not packed is PackedScene:
			return false
		_model_cache[path] = packed
	var model: Node3D = (_model_cache[path] as PackedScene).instantiate() as Node3D
	if model == null:
		return false
	var raw: AABB = model_bounds(model)
	if raw.size.x < 0.01 or raw.size.y < 0.01 or raw.size.z < 0.01:
		model.free()
		return false
	var body: Dictionary = data.car_definition(car_id)["body"]
	var length: float = float(body["length"])
	var width: float = float(body["width"])
	var height: float = float(body["height"])
	var wrapper := Node3D.new()
	wrapper.name = "ImportedModel"
	add_child(wrapper)
	wrapper.add_child(model)
	var scale_vector := Vector3(width / raw.size.x, height / raw.size.y, length / raw.size.z)
	# Imported cars face +Z; the vehicle controller drives toward -Z.
	model.rotation.y = PI
	model.scale = scale_vector
	model.position = Vector3(raw.get_center().x * scale_vector.x,
		-float(data.physics["rest_m"]) - float(data.physics["handling"]["wheel_radius_m"]) - raw.position.y * scale_vector.y,
		raw.get_center().z * scale_vector.z)
	imported_model = true
	set_meta("model_source", path)
	_palette = data.colors
	wheel_radius = float(data.physics["handling"]["wheel_radius_m"])
	_imported_paints.clear()
	var wheels: Array[Node3D] = []
	var queue: Array[Node] = [model]
	while not queue.is_empty():
		var node: Node = queue.pop_back()
		if node is MeshInstance3D:
			var mesh := node as MeshInstance3D
			if String(mesh.name).begins_with("wheel-"):
				wheels.append(mesh)
			for surface_index: int in mesh.mesh.get_surface_count():
				var original: Material = mesh.get_active_material(surface_index)
				if original is StandardMaterial3D and (original as StandardMaterial3D).albedo_texture != null:
					var paint := ShaderMaterial.new()
					paint.shader = load("res://shaders/car_paint.gdshader")
					paint.set_shader_parameter("albedo_texture", (original as StandardMaterial3D).albedo_texture)
					paint.set_shader_parameter("is_body", not String(mesh.name).begins_with("wheel-"))
					if not String(mesh.name).begins_with("wheel-"):
						paint.set_shader_parameter("source_paint", _dominant_paint(mesh, (original as StandardMaterial3D).albedo_texture))
					mesh.set_surface_override_material(surface_index, paint)
					_imported_paints.append(paint)
		queue.append_array(node.get_children())
	var marker_names: PackedStringArray = ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]
	for index: int in 4:
		var side: float = -1.0 if index % 2 == 0 else 1.0
		var axle: float = -1.0 if index < 2 else 1.0
		var mount := Node3D.new()
		mount.name = "Wheel%d" % index
		mount.position = Vector3(side * width * float(data.physics["handling"]["track_width_ratio"]) * 0.5,
			-float(data.physics["rest_m"]), axle * length * float(data.physics["handling"]["wheelbase_ratio"]) * 0.5)
		add_child(mount)
		var roll := Node3D.new()
		roll.name = "Roll"
		mount.add_child(roll)
		for wheel: Node3D in wheels:
			var expected: String = "wheel-%s-%s" % ["front" if index < 2 else "back", "left" if index % 2 == 0 else "right"]
			if String(wheel.name) == expected:
				var relative: Transform3D = _relative_transform(wheel, self)
				mount.position.x = relative.origin.x
				mount.position.z = relative.origin.z
				wheel.owner = null
				wheel.get_parent().remove_child(wheel)
				roll.add_child(wheel)
				wheel.transform = mount.transform.affine_inverse() * relative
				wheel.position = Vector3.ZERO
				wheel.basis = relative.basis.orthonormalized().scaled(Vector3(0.8, wheel_radius / 0.3, wheel_radius / 0.3))
				break
		_marker(marker_names[index], mount.position)
	_marker("camera_mount", Vector3(0, height * 0.68, -length * 0.24))
	_marker("HoodCamera", Vector3(0, height * 0.68, -length * 0.24))
	for side: float in [-1.0, 1.0]:
		var suffix: String = "l" if side < 0 else "r"
		_marker("headlight_" + suffix, Vector3(side * width * 0.33, height * 0.1, -length * 0.49))
		_marker("taillight_" + suffix, Vector3(side * width * 0.33, height * 0.1, length * 0.49))
	_detail_imported(length, width, height)
	_cache_parts()
	set_color(color_id)
	return true


func _detail_imported(length: float, width: float, height: float) -> void:
	var dark: StandardMaterial3D = _material(Color("#101b26"), 0.3)
	var metal: StandardMaterial3D = _material(Color("#b2c4d2"), 0.85)
	metal.roughness = 0.22
	var light: StandardMaterial3D = _material(Color("#d8f5ff"), 0, 1.4)
	_brake_material = _material(Color("#fa334c"), 0, 0.5)
	var livery: StandardMaterial3D = _material(Color("#f1e7d2"), 0.1)
	_box("CarbonSplitter", Vector3(width * 0.94, 0.04, 0.20), Vector3(0, -0.35, -length * 0.49), dark)
	_box("RearDiffuser", Vector3(width * 0.81, 0.09, 0.25), Vector3(0, -0.34, length * 0.48), dark)
	for side: float in [-1.0, 1.0]:
		_box("AeroSkirt", Vector3(0.05, 0.065, length * 0.46), Vector3(side * width * 0.49, -0.32, 0), dark)
		_box("LEDHeadlight", Vector3(width * 0.24, 0.025, 0.018), Vector3(side * width * 0.31, -0.05, -length * 0.504), light)
		_box("LEDStop", Vector3(width * 0.23, 0.028, 0.02), Vector3(side * width * 0.31, -0.03, length * 0.504), _brake_material)
		_cylinder("TitaniumExhaust", 0.055, 0.14, Vector3(side * width * 0.30, -0.31, length * 0.505), Vector3(PI * 0.5, 0, 0), metal)
		_box("RacingSillStripe", Vector3(0.018, 0.035, length * 0.42), Vector3(side * width * 0.502, -0.18, 0), livery)
		var badge := Label3D.new()
		badge.name = "RaceNumber"
		badge.text = "%02d" % (GameData.CAR_IDS.find(car_id) * 11 + 7)
		badge.font_size = 84
		badge.pixel_size = 0.0035
		badge.outline_size = 0
		badge.position = Vector3(side * width * 0.505, 0.02, 0)
		badge.rotation.y = side * PI * 0.5
		add_child(badge)
	var plate := Label3D.new()
	plate.name = "RearBadge"
	plate.text = car_id.to_upper() + " / RS"
	plate.font_size = 32
	plate.pixel_size = 0.0025
	plate.position = Vector3(0, -0.18, length * 0.507)
	add_child(plate)
	for mount: Node3D in get_children().filter(func(n: Node) -> bool: return n is Node3D and String(n.name).begins_with("Wheel")):
		var roll: Node3D = mount.get_node("Roll")
		var side: float = signf(mount.position.x)
		var disc := TorusMesh.new()
		disc.inner_radius = 0.20
		disc.outer_radius = 0.235
		disc.rings = 24
		disc.ring_segments = 6
		var rim := MeshInstance3D.new()
		rim.mesh = disc
		rim.rotation.z = PI * 0.5
		rim.position.x = side * 0.23
		rim.material_override = metal
		roll.add_child(rim)
		for i: int in 5:
			var angle: float = i * TAU / 5
			var a := Vector3(side * 0.235, sin(angle) * 0.05, cos(angle) * 0.05)
			var b := Vector3(side * 0.235, sin(angle + 0.2) * 0.21, cos(angle + 0.2) * 0.21)
			var spoke := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(0.025, 0.035, a.distance_to(b))
			spoke.mesh = mesh
			spoke.material_override = metal
			spoke.transform = Transform3D(Basis.looking_at((b - a).normalized(), Vector3.RIGHT), (a + b) * 0.5)
			roll.add_child(spoke)
		_merge_detail_meshes(roll, true)
	_merge_detail_meshes(self, false)


func _merge_detail_meshes(parent: Node3D, wheel: bool) -> void:
	var by_material: Dictionary = {}
	var consumed: Array[MeshInstance3D] = []
	for node: Node in parent.get_children():
		if not node is MeshInstance3D:
			continue
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh.material_override == null or String(mesh.name) in ["LEDStop"] or String(mesh.name).begins_with("wheel-"):
			continue
		var material: Material = mesh.material_override
		if not by_material.has(material):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			tool.set_material(material)
			by_material[material] = tool
		for i: int in mesh.mesh.get_surface_count():
			(by_material[material] as SurfaceTool).append_from(mesh.mesh, i, mesh.transform)
		consumed.append(mesh)
	if consumed.size() < 2:
		return
	var combined := ArrayMesh.new()
	for tool: SurfaceTool in by_material.values():
		tool.commit(combined)
	for mesh: MeshInstance3D in consumed:
		parent.remove_child(mesh)
		mesh.queue_free()
	var result := MeshInstance3D.new()
	result.name = "WheelDetail" if wheel else "AeroDetail"
	result.mesh = combined
	parent.add_child(result)


static func _dominant_paint(mesh: MeshInstance3D, texture: Texture2D) -> Color:
	var image: Image = texture.get_image()
	if image == null:
		return Color.CYAN
	if image.is_compressed():
		image.decompress()
	var weights: Dictionary = {}
	var colors: Dictionary = {}
	for surface: int in mesh.mesh.get_surface_count():
		var arrays: Array = mesh.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if uv.is_empty():
			continue
		var count: int = indices.size() if not indices.is_empty() else vertices.size()
		for i: int in range(0, count - 2, 3):
			var a: int = indices[i] if not indices.is_empty() else i
			var b: int = indices[i + 1] if not indices.is_empty() else i + 1
			var c: int = indices[i + 2] if not indices.is_empty() else i + 2
			var tex: Vector2 = (uv[a] + uv[b] + uv[c]) / 3.0
			var color: Color = image.get_pixel(clampi(int(tex.x * image.get_width()), 0, image.get_width() - 1),
				clampi(int(tex.y * image.get_height()), 0, image.get_height() - 1))
			if color.s < 0.24 or color.v < 0.25:
				continue
			var key: String = "%d" % roundi(color.h * 18.0)
			var area: float = (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a]).length()
			weights[key] = float(weights.get(key, 0.0)) + area
			colors[key] = color
	var best: float = -1.0
	var result := Color.CYAN
	for key: String in weights:
		if float(weights[key]) > best:
			best = float(weights[key])
			result = colors[key]
	return result


static func _relative_transform(node: Node3D, root: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var cursor: Node3D = node
	while cursor != root:
		result = cursor.transform * result
		cursor = cursor.get_parent() as Node3D
	return result


func _marker(id: String, at: Vector3) -> void:
	if has_node(NodePath(id)):
		return
	var marker := Marker3D.new()
	marker.name = id
	marker.position = at
	add_child(marker)


func _body_shell(length: float, width: float, belt: float, data: GameData) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := PackedVector3Array()
	var axle: float = length * float(data.physics["handling"]["wheelbase_ratio"]) * 0.5
	for i: int in 65:
		var t: float = i / 64.0
		var z: float = lerpf(-length * 0.5, length * 0.5, t)
		var half: float = width * 0.5 * (0.84 + sin(t * PI) * 0.16)
		var top: float = belt - pow(absf(t - 0.5) * 2.0, 3.0) * 0.06
		var bottom: float = -0.27
		for wheel_z: float in [-axle, axle]:
			var delta: float = absf(z - wheel_z)
			if delta < 0.40:
				bottom = maxf(bottom, -float(data.physics["rest_m"]) + sqrt(0.16 - delta * delta))
		var ring := PackedVector3Array([
			Vector3(-half, bottom, z), Vector3(-half, top - 0.065, z), Vector3(-half * 0.84, top + 0.025, z),
			Vector3(0, top + 0.035, z), Vector3(half * 0.84, top + 0.025, z), Vector3(half, top - 0.065, z),
			Vector3(half, bottom, z), Vector3(0, -0.27, z)])
		if not previous.is_empty():
			for j: int in 8:
				_face(st, previous[j], ring[j], ring[(j + 1) % 8], previous[(j + 1) % 8])
		if i == 0 or i == 64:
			var center := Vector3(0, 0.01, z)
			for j: int in 8:
				_face(st, center, ring[j], ring[(j + 1) % 8], center)
		previous = ring
	var shell := MeshInstance3D.new()
	shell.name = "BodyShell"
	shell.mesh = st.commit()
	shell.material_override = _paint
	add_child(shell)


func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var normal: Vector3 = (b - a).cross(c - a).normalized()
	var center: Vector3 = (a + b + c + d) * 0.25
	if normal.dot(Vector3(center.x, center.y - 0.06, center.z * 0.1)) < 0.0:
		normal = -normal
	for point: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(normal)
		st.add_vertex(point)


func _panel(part: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_face(st, a, b, c, d)
	var mesh := MeshInstance3D.new()
	mesh.name = part
	mesh.mesh = st.commit()
	mesh.material_override = material
	add_child(mesh)


func _beam(part: String, a: Vector3, b: Vector3, thickness: float, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(thickness, thickness, a.distance_to(b))
	var node := MeshInstance3D.new()
	node.name = part
	node.mesh = mesh
	node.material_override = material
	var direction: Vector3 = (b - a).normalized()
	node.transform = Transform3D(Basis.looking_at(direction, Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.98 else Vector3.UP), (a + b) * 0.5)
	add_child(node)


func _oval(part: String, dimensions: Vector3, at: Vector3, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var node := MeshInstance3D.new()
	node.name = part
	node.mesh = mesh
	node.scale = dimensions
	node.position = at
	node.material_override = material
	add_child(node)


func _cylinder(part: String, radius: float, height: float, at: Vector3, angles: Vector3, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	var node := MeshInstance3D.new()
	node.name = part
	node.mesh = mesh
	node.position = at
	node.rotation = angles
	node.material_override = material
	add_child(node)


func _fender(side: float, axle_z: float, width: float, data: GameData, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x: float = side * width * 0.505
	var y: float = -float(data.physics["rest_m"])
	for i: int in 16:
		var a: float = lerpf(-0.10, PI + 0.10, i / 16.0)
		var b: float = lerpf(-0.10, PI + 0.10, (i + 1) / 16.0)
		_face(st, Vector3(x, y + sin(a) * 0.40, axle_z + cos(a) * 0.40),
			Vector3(x, y + sin(b) * 0.40, axle_z + cos(b) * 0.40),
			Vector3(x + side * 0.045, y + sin(b) * 0.44, axle_z + cos(b) * 0.44),
			Vector3(x + side * 0.045, y + sin(a) * 0.44, axle_z + cos(a) * 0.44))
	var node := MeshInstance3D.new()
	node.name = "WheelArch"
	node.mesh = st.commit()
	node.material_override = material
	add_child(node)


func _build_wheels(data: GameData, width: float, length: float, rubber: Material, chrome: Material, dark: Material) -> void:
	var handling: Dictionary = data.physics["handling"]
	var wheel_width: float = float(handling["wheel_width_m"])
	for index: int in 4:
		var side: float = -1.0 if index % 2 == 0 else 1.0
		var mount := Node3D.new()
		mount.name = "Wheel%d" % index
		mount.position = Vector3(side * width * float(handling["track_width_ratio"]) * 0.5, -float(data.physics["rest_m"]),
			(-1.0 if index < 2 else 1.0) * length * float(handling["wheelbase_ratio"]) * 0.5)
		add_child(mount)
		var roll := Node3D.new()
		roll.name = "Roll"
		mount.add_child(roll)
		var tire_mesh := CylinderMesh.new()
		tire_mesh.top_radius = wheel_radius
		tire_mesh.bottom_radius = wheel_radius
		tire_mesh.height = wheel_width
		tire_mesh.radial_segments = 32
		var tire := MeshInstance3D.new()
		tire.name = "Tire"
		tire.mesh = tire_mesh
		tire.rotation.z = PI * 0.5
		tire.material_override = rubber
		roll.add_child(tire)
		var rim_mesh := CylinderMesh.new()
		rim_mesh.top_radius = wheel_radius * 0.73
		rim_mesh.bottom_radius = wheel_radius * 0.73
		rim_mesh.height = 0.022
		rim_mesh.radial_segments = 28
		var rim := MeshInstance3D.new()
		rim.name = "Rim"
		rim.mesh = rim_mesh
		rim.rotation.z = PI * 0.5
		rim.position.x = side * wheel_width * 0.51
		rim.material_override = dark
		roll.add_child(rim)
		var spokes := MultiMesh.new()
		spokes.transform_format = MultiMesh.TRANSFORM_3D
		var spoke_mesh := BoxMesh.new()
		spoke_mesh.size = Vector3(0.025, 0.032, wheel_radius * 0.63)
		spoke_mesh.material = chrome
		spokes.mesh = spoke_mesh
		spokes.instance_count = 7 if car_id != "Raptor" else 10
		var spoke_poses: Array[Transform3D] = []
		for j: int in spokes.instance_count:
			var angle: float = j * TAU / spokes.instance_count
			var pose := Transform3D(Basis(Vector3.RIGHT, angle), Vector3(side * wheel_width * 0.58, -sin(angle) * 0.12, cos(angle) * 0.12))
			spoke_poses.append(pose)
			spokes.set_instance_transform(j, pose)
		var visible_spokes := MultiMeshInstance3D.new()
		visible_spokes.multimesh = spokes
		visible_spokes.set_meta("static_poses", spoke_poses)
		visible_spokes.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		roll.add_child(visible_spokes)
		var rim_ring := TorusMesh.new()
		rim_ring.inner_radius = wheel_radius * 0.68
		rim_ring.outer_radius = wheel_radius * 0.77
		rim_ring.rings = 24
		rim_ring.ring_segments = 8
		var ring := MeshInstance3D.new()
		ring.mesh = rim_ring
		ring.rotation.z = PI * 0.5
		ring.position.x = side * wheel_width * 0.58
		ring.material_override = chrome
		roll.add_child(ring)


func _cache_parts() -> void:
	_wheels.clear()
	_rolls.clear()
	wheel_mounts.clear()
	for index: int in 4:
		var wheel: Node3D = get_node_or_null("Wheel%d" % index)
		if wheel != null:
			_wheels.append(wheel)
			_rolls.append(wheel.get_node("Roll"))
			for child: Node in _rolls[-1].get_children():
				if child is MultiMeshInstance3D and child.has_meta("static_poses"):
					var poses: Array = child.get_meta("static_poses")
					for i: int in poses.size():
						(child as MultiMeshInstance3D).multimesh.set_instance_transform(i, poses[i])
			wheel_mounts.append(Vector3(wheel.position.x, 0, wheel.position.z))
	var hood: Marker3D = get_node_or_null("HoodCamera")
	if hood != null:
		hood_position = hood.position
	var shell: MeshInstance3D = get_node_or_null("BodyShell") as MeshInstance3D
	if shell != null:
		_paint = shell.material_override as ShaderMaterial
	var chassis: CSGBox3D = get_node_or_null("Chassis")
	if chassis != null:
		if chassis.material is ShaderMaterial:
			_paint = chassis.material as ShaderMaterial
		elif chassis.material is StandardMaterial3D:
			var old_material: Material = chassis.material
			_paint = _paint_material((old_material as StandardMaterial3D).albedo_color)
			for part: Node in get_children():
				if part is CSGShape3D and (part as CSGShape3D).material == old_material:
					(part as CSGShape3D).material = _paint
	for part_name: String in ["BrakeLight", "RoundTail", "FullWidthTail"]:
		var brake_light: Node = get_node_or_null(NodePath(part_name))
		if brake_light is MeshInstance3D:
			_brake_material = (brake_light as MeshInstance3D).material_override as StandardMaterial3D
			break
		elif brake_light is CSGBox3D:
			_brake_material = (brake_light as CSGBox3D).material as StandardMaterial3D
			break
	var data: GameData = load("res://resources/game_data.tres")
	_palette = data.colors
	wheel_radius = float(data.physics["handling"]["wheel_radius_m"])


func set_color(id: String) -> void:
	if imported_model and _palette.has(id):
		color_id = id
		for paint: ShaderMaterial in _imported_paints:
			paint.set_shader_parameter("paint_color", _palette[id])
	if _paint != null and _palette.has(id):
		color_id = id
		_paint.set_shader_parameter("paint_color", _palette[id])


func update_wheels(lengths: PackedFloat32Array, steer_angle: float, speed_mps: float,
		braking: bool, delta: float) -> void:
	_wheel_spin = fmod(_wheel_spin - speed_mps * delta / wheel_radius, TAU)
	for index: int in _wheels.size():
		_wheels[index].position.y = -lengths[index]
		_wheels[index].rotation.y = -steer_angle if index < 2 else 0.0
		_rolls[index].rotation.x = _wheel_spin
	if _brake_material != null:
		_brake_material.emission_energy_multiplier = 4.0 if braking else 0.8
	for paint: ShaderMaterial in _imported_paints:
		paint.set_shader_parameter("braking", braking)


func _box(part_name: String, dimensions: Vector3, at: Vector3, material: Material) -> void:
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	box.mesh = mesh
	box.name = part_name
	box.position = at
	box.material_override = material
	add_child(box)


func _material(color: Color, metallic: float = 0.0, emission: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_local_to_scene = true
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.65
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	return material


func _paint_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_local_to_scene = true
	material.shader = load("res://shaders/cel_shading.gdshader")
	material.set_shader_parameter("paint_color", color)
	return material
