@tool
class_name TrackBuilder
extends Node3D

signal build_progress(value: float, message: String)

const START_M: float = 64.0
const SAMPLE_M: float = 4.0
var path: Path3D
var length_m: float
var width_m: float
var closed: bool
var laps: int
var track_id: String
var gate_distances := PackedFloat32Array()
var gates: Array[Transform3D] = []
var _points := PackedVector3Array()
var _rights := PackedVector3Array()
var _step: float
var _sample_count: int
var _map_center := Vector2.ZERO
var _map_scale: float = 1.0
var _water_center := Vector3.INF
var _water_radius: float = 0.0
var _ocean_edge: float = INF
var _decor_materials: Dictionary = {}


class Checkpoint:
	extends Area3D
	var gate_index: int


static func make_curve(definition: Dictionary) -> Curve3D:
	var points: PackedVector3Array = definition["control_points"]
	var loop: bool = definition["closed"]
	var curve := Curve3D.new()
	curve.bake_interval = 0.5
	var count: int = points.size()
	for i: int in count + (1 if loop else 0):
		var k: int = i % count
		var before: Vector3 = points[(k - 1 + count) % count] if loop else points[maxi(k - 1, 0)]
		var after: Vector3 = points[(k + 1) % count] if loop else points[mini(k + 1, count - 1)]
		var handle: Vector3 = (after - before) / 6.0
		curve.add_point(points[k], -handle, handle)
	# Broad crests, not sharp ramps: preserve steering/braking on the racing line.
	if int(definition.get("revision", 1)) >= 3:
		for i: int in curve.point_count:
			var point: Vector3 = curve.get_point_position(i)
			var t: float = float(i) / maxf(curve.point_count - 1, 1)
			point.y += sin(t * TAU * 2.0) * 3.5 * pow(sin(t * PI), 2)
			curve.set_point_position(i, point)
	# Normalize both anchors and handles; a second pass removes bake quantization error.
	for pass_index: int in 2:
		var scale_factor: float = float(definition["length_m"]) / curve.get_baked_length()
		for i: int in curve.point_count:
			curve.set_point_position(i, curve.get_point_position(i) * scale_factor)
			curve.set_point_in(i, curve.get_point_in(i) * scale_factor)
			curve.set_point_out(i, curve.get_point_out(i) * scale_factor)
	return curve


func build(definition: Dictionary) -> void:
	track_id = definition["id"]
	width_m = definition["width_m"]
	closed = definition["closed"]
	laps = definition["laps"]
	path = get_node_or_null("Route") as Path3D
	var prebuilt: bool = path != null
	if not prebuilt:
		path = Path3D.new()
		path.name = "Route"
		path.curve = make_curve(definition)
		add_child(path)
	length_m = path.curve.get_baked_length()
	_sample_count = ceili(length_m / SAMPLE_M)
	_step = length_m / _sample_count
	for i: int in _sample_count + 1:
		var d: float = i * _step
		_points.append(position_at(d))
		_rights.append(forward_at(d).cross(Vector3.UP).normalized())
	build_progress.emit(0.12, "Маршрут Curve3D")
	await get_tree().process_frame
	if prebuilt:
		_restore_batches()
		spawn_props_along_track()
		_detail_surfaces()
		_cache_map()
		_build_gates(false)
		build_progress.emit(1.0, "Трасса и коллайдеры готовы")
		await get_tree().physics_frame
		return
	_strip("Asphalt", -width_m * 0.5, width_m * 0.5, 0.0, Color("#2a2a2a"), true)
	var asphalt: StandardMaterial3D = material(Color("#2a2a2a"))
	asphalt.roughness = 0.8
	asphalt.albedo_texture = surface_texture("asphalt")
	asphalt.uv1_triplanar = true
	asphalt.uv1_world_triplanar = true
	asphalt.uv1_scale = Vector3.ONE * 0.3
	_path_solid("CSGRoad", -width_m * 0.5, width_m * 0.5, 0.0, -0.18, asphalt)
	_strip("LeftShoulder", -width_m * 0.5 - 3.0, -width_m * 0.5, -0.04, Color("#69534d"), true, "Dirt")
	_strip("RightShoulder", width_m * 0.5, width_m * 0.5 + 3.0, -0.04, Color("#69534d"), true, "Dirt")
	build_progress.emit(0.38, "Дорога и коллайдеры")
	await get_tree().process_frame
	for side: float in [-1.0, 1.0]:
		var edge: float = side * (width_m * 0.5 - 0.18)
		_strip("EdgeLine", edge - 0.075, edge + 0.075, 0.014, Color.WHITE, false)
		var curb_edge: float = side * (width_m * 0.5 + 0.38)
		var curb_material: StandardMaterial3D = material(Color.WHITE)
		curb_material.albedo_texture = surface_texture("curb")
		_path_solid("CSGCurb", curb_edge - 0.38, curb_edge + 0.38, 0.035, -0.10, curb_material)
		_barrier(side)
		var barrier_edge: float = side * (width_m * 0.5 + 1.3)
		_path_solid("CSGGuardrail", barrier_edge - 0.10, barrier_edge + 0.10, 0.79, 0.57, material(Color("#aebdc3")))
		_path_solid("CSGLowerRail", barrier_edge - 0.09, barrier_edge + 0.09, 0.40, 0.25, material(Color("#899da7")))
	_ground_and_decor()
	_lane_markings()
	_cache_map()
	build_progress.emit(0.65, "Барьеры и окружение")
	await get_tree().process_frame
	_build_gates()
	_start_finish()
	spawn_props_along_track()
	_detail_surfaces()
	build_progress.emit(1.0, "Чекпоинты готовы")
	await get_tree().physics_frame


func _cache_map() -> void:
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for point: Vector3 in _points:
		minimum = minimum.min(Vector2(point.x, point.z))
		maximum = maximum.max(Vector2(point.x, point.z))
	_map_center = (minimum + maximum) * 0.5
	_map_scale = 176.0 / maxf(maximum.x - minimum.x, maximum.y - minimum.y)


func _detail_surfaces() -> void:
	var road := ShaderMaterial.new()
	road.shader = load("res://shaders/road_surface.gdshader")
	road.set_shader_parameter("aggregate", surface_texture("asphalt"))
	var materials: Dictionary = {}
	var nodes: Array[Node] = get_children()
	while not nodes.is_empty():
		var child: Node = nodes.pop_back()
		nodes.append_array(child.get_children())
		var part := String(child.name)
		if part.begins_with("CSGRoad") and child is CSGPolygon3D:
			(child as CSGPolygon3D).material = road
			continue
		if not child is GeometryInstance3D:
			continue
		var kind: int = -1
		if part == "Landscape": kind = 0
		elif part.begins_with("VillageHouse") or part.begins_with("DistrictBuilding") or part.begins_with("Chimney"): kind = 1
		elif part.begins_with("Warehouse") or part.begins_with("ShipCargo") or part.begins_with("Containers"): kind = 2
		elif part.begins_with("DockApron") or part.begins_with("GrandstandStep"): kind = 3
		if kind < 0: continue
		var geometry := child as GeometryInstance3D
		var previous := geometry.material_override as StandardMaterial3D
		if previous == null: continue
		var key: String = str(kind) + previous.albedo_color.to_html()
		if not materials.has(key):
			var detail := ShaderMaterial.new()
			detail.shader = load("res://shaders/scenic_surface.gdshader")
			detail.set_shader_parameter("tint", previous.albedo_color)
			detail.set_shader_parameter("surface_kind", kind)
			detail.set_shader_parameter("detail_noise", surface_texture("asphalt"))
			materials[key] = detail
		geometry.material_override = materials[key]
	_build_roadside_details()
	_build_festival_details()


func _build_festival_details() -> void:
	if has_node("FestivalDetails"): return
	var parent := Node3D.new()
	parent.name = "FestivalDetails"
	add_child(parent)
	var batches: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 2461 if closed else 2462
	var blades: Array[Transform3D] = []
	for i: int in int(length_m / 2.5):
		var d: float = i * 2.5
		for side: float in [-1.0, 1.0]:
			var pose: Transform3D = _land_pose(d, side * (width_m * 0.5 + rng.randf_range(4.0, 8.0)))
			if pose.origin.y < -0.6 or _distance_from_road(pose.origin) < width_m * 0.5 + 3.0: continue
			pose.origin.y += 0.16
			pose.basis = pose.basis.scaled(Vector3(rng.randf_range(0.12, 0.25), rng.randf_range(0.2, 0.45), 0.15))
			blades.append(pose)
	for i: int in int(length_m / 105.0):
		var d: float = 55 + i * 105.0
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var base: Transform3D = _land_pose(d, side * (width_m * 0.5 + 13.0))
		if not _clear_footprint(base, Vector3(12, 5, 16), 2.0) or base.origin.y < -0.5: continue
		_queue_prop(batches, "res://assets/models/props/tentRoofDouble.glb", base, 3.7, int(d / 140), false)
		var parked: Transform3D = _land_pose(d + 10, side * (width_m * 0.5 + 10.0))
		_queue_prop(batches, "res://assets/models/props/raceCarOrange.glb" if i % 2 else "res://assets/models/props/raceCarWhite.glb", parked, 1.25, int(d / 140), false)
		for j: int in 3:
			var fence: Transform3D = _land_pose(d - 5 + j * 4, side * (width_m * 0.5 + 4.2))
			_queue_prop(batches, "res://assets/models/props/fenceStraight.glb", fence, 1.1, int(d / 140), false)
		var tower: Transform3D = _land_pose(d - 9, side * (width_m * 0.5 + 8.0))
		_queue_prop(batches, "res://assets/models/props/bannerTowerGreen.glb" if i % 2 else "res://assets/models/props/bannerTowerRed.glb", tower, 5.5, int(d / 140), false)
	for key: String in batches:
		var entry: Dictionary = batches[key]
		_spawn_prop_batch(parent, entry["path"], entry["poses"], float(entry["height"]), false)
	var blade := CylinderMesh.new()
	blade.top_radius = 0.0
	blade.bottom_radius = 1.0
	blade.height = 1.0
	blade.radial_segments = 3
	_batch("VergeGrass", blade, blades, material(Color("#66824b")))
	if not blades.is_empty():
		(get_child(get_child_count() - 1) as GeometryInstance3D).visibility_range_end = 65.0


func _build_roadside_details() -> void:
	if has_node("RoadsideDetails"): return
	var marker := Node3D.new()
	marker.name = "RoadsideDetails"
	add_child(marker)
	var seams: Array[Transform3D] = []
	var reflectors: Array[Transform3D] = []
	var paving: Array[Transform3D] = []
	for i: int in int(length_m / 8.0):
		var d: float = i * 8.0
		for side: float in [-1.0, 1.0]:
			var pose: Transform3D = pose_at(d, side * (width_m * 0.5 + 1.25), 0.9)
			pose.basis = pose.basis.scaled(Vector3(0.13, 0.10, 0.3))
			reflectors.append(pose)
			if not closed or i % 5 < 2:
				pose = pose_at(d, side * (width_m * 0.5 + 2.4), -0.03)
				pose.basis = pose.basis.scaled(Vector3(1.1, 0.08, 7.8))
				paving.append(pose)
		if i % 7 == 0:
			var pose: Transform3D = pose_at(d, 0.0, 0.008)
			pose.basis = pose.basis.scaled(Vector3(width_m * 0.98, 0.006, 0.025))
			seams.append(pose)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_batch("RoadJoints", box, seams, material(Color("#20232a")))
	_batch("RailReflectors", box, reflectors, material(Color("#f6dfaa"), 0.5))
	_batch("RoadsidePaving", box, paving, material(Color("#8b8c88")))


func _restore_batches() -> void:
	# The headless renderer does not serialize GPU MultiMesh buffers.
	var nodes: Array[Node] = get_children()
	while not nodes.is_empty():
		var child: Node = nodes.pop_back()
		if child is MultiMeshInstance3D and child.has_meta("static_poses"):
			var poses: Array = child.get_meta("static_poses")
			var instances: MultiMesh = (child as MultiMeshInstance3D).multimesh
			for i: int in poses.size():
				instances.set_instance_transform(i, poses[i])
		nodes.append_array(child.get_children())


func spawn_props_along_track() -> void:
	if has_node("TrackScenery"):
		return
	var tree_models: PackedStringArray = ["tree_pineDefaultA", "tree_oak", "tree_palmDetailedTall", "tree_default", "tree_pineTallB"]
	var building_models: PackedStringArray = ["pitsGarage", "pitsOffice", "pitsGarageClosed", "grandStandCovered", "grandStandAwning"]
	var root := Node3D.new()
	root.name = "TrackScenery"
	add_child(root)
	var batches: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 8603 if closed else 8604
	var trees_available: bool = not ProceduralCar.asset_profile("res://assets/models/nature/tree_oak.glb").is_empty()
	var lamps_available: bool = not ProceduralCar.asset_profile("res://assets/models/props/lightPostModern.glb").is_empty()
	if trees_available:
		for id: String in ["TreeTrunks", "Pines", "Broadleaves", "RoadsideShrubs"]:
			var fallback: Node3D = get_node_or_null(NodePath(id)) as Node3D
			if fallback != null:
				fallback.visible = false
	if lamps_available:
		var fallback: Node3D = get_node_or_null("StreetLamps") as Node3D
		if fallback != null:
			fallback.visible = false
	for i: int in ceili(length_m / 18.0):
		var distance: float = 12.0 + i * 18.0
		for side: float in [-1.0, 1.0]:
			var pose: Transform3D = _land_pose(distance, side * (width_m * 0.5 + rng.randf_range(8.0, 15.0)))
			if _distance_from_road(pose.origin) < width_m * 0.5 + 7.0 or pose.origin.y < -0.6:
				continue
			pose.basis = Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.8, 1.2))
			var model: String = tree_models[(i + int(side + 1)) % tree_models.size()]
			_queue_prop(batches, "res://assets/models/nature/%s.glb" % model, pose, 7.2, int(distance / 140), true)
			for band: int in 2:
				var grove: Transform3D = _land_pose(distance + band * 8, side * (width_m * 0.5 + 22 + band * 16 + rng.randf_range(-4, 4)))
				grove.basis = Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.85, 1.2))
				_queue_prop(batches, "res://assets/models/nature/%s.glb" % tree_models[(i + band + 2) % 5], grove, 8.0, int(distance / 140), true)
			if i % 3 == 0:
				_queue_prop(batches, "res://assets/models/nature/plant_bushDetailed.glb", pose.translated(Vector3(2.5, 0, 2)), 1.0, int(distance / 140), true)
			if i % 5 == 0:
				_queue_prop(batches, "res://assets/models/nature/rock_largeA.glb", pose.translated(Vector3(-2.5, 0, 2)), 1.3, int(distance / 140), true)
	for i: int in ceili(length_m / 24.0):
		var distance: float = 10 + i * 24.0
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var pose: Transform3D = _land_pose(distance, side * (width_m * 0.5 + 3.5))
		pose.basis = Basis(Vector3.UP, pose.basis.get_euler().y + side * PI * 0.5)
		_queue_prop(batches, "res://assets/models/props/lightPostModern.glb", pose, 6.0, int(distance / 140), false)
		if lamps_available:
			var light := OmniLight3D.new()
			light.name = "LampLight%03d" % i
			light.position = pose.origin + Vector3.UP * 5.7
			light.omni_range = 8.0
			light.light_energy = 2.0
			light.light_color = Color("#ffdd88")
			light.shadow_enabled = false
			light.distance_fade_enabled = true
			light.distance_fade_begin = 35.0
			light.distance_fade_length = 12.0
			root.add_child(light)
	for i: int in ceili(length_m / 52.0):
		var distance: float = 35 + i * 52.0
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var pose: Transform3D = _land_pose(distance, side * (width_m * 0.5 + rng.randf_range(20, 35)))
		if _distance_from_road(pose.origin) < width_m * 0.5 + 16 or pose.origin.y < -0.5:
			continue
		pose.basis = Basis(Vector3.UP, pose.basis.get_euler().y + (PI * 0.5 if side < 0 else -PI * 0.5))
		var height: float = rng.randf_range(4.5, 7.0)
		var model: String = "res://assets/models/props/%s.glb" % building_models[i % building_models.size()]
		_queue_prop(batches, model, pose, height, int(distance / 140), false)
		var profile: Dictionary = ProceduralCar.asset_profile(model)
		if not profile.is_empty():
			var bounds: AABB = profile["bounds"]
			var factor: float = height / bounds.size.y
			var occluder := OccluderInstance3D.new()
			var box := BoxOccluder3D.new()
			box.size = bounds.size * factor * 0.65
			occluder.occluder = box
			occluder.transform = pose.translated_local(Vector3(0, height * 0.4, 0))
			root.add_child(occluder)
		if i % 3 == 0:
			_queue_prop(batches, "res://assets/models/props/billboard.glb", pose.translated_local(Vector3(9, 0, 0)), 4.5, int(distance / 140), false)
	for i: int in range(8, _sample_count - 8, 3):
		var distance: float = i * _step
		var angle: float = forward_at(distance - 14).signed_angle_to(forward_at(distance + 14), Vector3.UP)
		if absf(angle) < 0.3:
			continue
		var side: float = 1.0 if angle > 0 else -1.0
		var pose: Transform3D = pose_at(distance, side * (width_m * 0.5 + 1.0), 0)
		_queue_prop(batches, "res://assets/models/props/barrierRed.glb", pose, 0.85, int(distance / 140), false)
	for key: String in batches:
		var entry: Dictionary = batches[key]
		_spawn_prop_batch(root, entry["path"], entry["poses"], float(entry["height"]), bool(entry["tree"]))
	root.set_meta("asset_batches", batches.size())
	_build_districts()


func _queue_prop(batches: Dictionary, path_to_model: String, pose: Transform3D, height: float, chunk: int, tree: bool) -> void:
	var profile: Dictionary = ProceduralCar.asset_profile(path_to_model)
	if profile.is_empty() or pose.origin.y < -0.65:
		return
	var bounds: AABB = profile["bounds"]
	var size: Vector3 = bounds.size * (height / maxf(bounds.size.y, 0.01))
	size *= pose.basis.get_scale()
	if not _clear_footprint(pose, size, 1.5):
		return
	var key: String = "%s/%d" % [path_to_model, chunk]
	if not batches.has(key):
		batches[key] = {"path": path_to_model, "poses": [], "height": height, "tree": tree}
	batches[key]["poses"].append(pose)


func _spawn_prop_batch(parent: Node3D, path_to_model: String, placements: Array, height: float, tree: bool) -> void:
	var profile: Dictionary = ProceduralCar.asset_profile(path_to_model)
	if profile.is_empty():
		return
	var bounds: AABB = profile["bounds"]
	var scale_factor: float = height / maxf(bounds.size.y, 0.01)
	var normalize := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_factor),
		Vector3(-bounds.get_center().x, -bounds.position.y, -bounds.get_center().z) * scale_factor)
	var center := Vector3.ZERO
	for pose: Transform3D in placements:
		center += pose.origin
	center /= placements.size()
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = profile["mesh"]
	instances.instance_count = placements.size()
	var poses: Array[Transform3D] = []
	for i: int in placements.size():
		var transform_to_chunk: Transform3D = Transform3D(Basis.IDENTITY, -center) * placements[i] * normalize
		poses.append(transform_to_chunk)
		instances.set_instance_transform(i, transform_to_chunk)
	var batch := MultiMeshInstance3D.new()
	batch.name = path_to_model.get_file().get_basename()
	batch.multimesh = instances
	batch.position = center
	batch.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	batch.set_meta("static_poses", poses)
	batch.set_meta("asset_source", path_to_model)
	batch.visibility_range_end = 180.0 if tree else 300.0
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.visibility_range_end_margin = 20.0
	parent.add_child(batch)
	if tree and path_to_model.get_file().begins_with("tree"):
		batch.visibility_range_end = 95.0
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not profile.has("distant_mesh"):
			var crown := SphereMesh.new()
			crown.radius = 1.0
			crown.height = 2.0
			crown.radial_segments = 8
			crown.rings = 4
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			var crown_pose := Transform3D(Basis.IDENTITY.scaled(bounds.size * Vector3(0.5, 0.33, 0.5)),
				bounds.get_center() + Vector3.UP * bounds.size.y * 0.15)
			tool.append_from(crown, 0, crown_pose)
			tool.set_material(material(Color("#4a7a3a")))
			var low: ArrayMesh = tool.commit()
			var trunk := CylinderMesh.new()
			trunk.top_radius = bounds.size.x * 0.035
			trunk.bottom_radius = bounds.size.x * 0.05
			trunk.height = bounds.size.y * 0.6
			trunk.radial_segments = 5
			tool = SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			tool.append_from(trunk, 0, Transform3D(Basis.IDENTITY, bounds.position + bounds.size * Vector3(0.5, 0.3, 0.5)))
			tool.set_material(material(Color("#5a3a2a")))
			tool.commit(low)
			profile["distant_mesh"] = low
		var far_instances := MultiMesh.new()
		far_instances.transform_format = MultiMesh.TRANSFORM_3D
		far_instances.mesh = profile["distant_mesh"]
		far_instances.instance_count = poses.size()
		for i: int in poses.size():
			far_instances.set_instance_transform(i, poses[i])
		var distant := MultiMeshInstance3D.new()
		distant.multimesh = far_instances
		distant.position = center
		distant.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		distant.visibility_range_begin = 95.0
		distant.visibility_range_begin_margin = 10.0
		distant.visibility_range_end = 190.0
		distant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		distant.lod_bias = 0.3
		distant.set_meta("asset_source", path_to_model)
		distant.set_meta("static_poses", poses)
		parent.add_child(distant)


func position_at(distance: float) -> Vector3:
	var d: float = fposmod(distance, length_m) if closed and length_m > 0.0 else clampf(distance, 0.0, length_m)
	# During initial sampling length_m is already assigned.
	return path.curve.sample_baked(d, true)


func minimap_position(point: Vector3) -> Vector2:
	return (Vector2(point.x, point.z) - _map_center) * _map_scale + Vector2(110, 110)


func minimap_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in range(0, _points.size(), 3):
		points.append(minimap_position(_points[i]))
	if closed:
		points.append(points[0])
	else:
		points.append(minimap_position(_points[-1]))
	return points


func forward_at(distance: float) -> Vector3:
	var d: float = distance if closed else clampf(distance, 0.5, length_m - 0.5)
	return (position_at(d + 0.5) - position_at(d - 0.5)).normalized()


func pose_at(distance: float, lateral: float = 0.0, height: float = 0.85) -> Transform3D:
	var forward: Vector3 = forward_at(distance)
	var basis := Basis.looking_at(forward, Vector3.UP)
	return Transform3D(basis, position_at(distance) + basis.x * lateral + Vector3.UP * height)


func project_distance(point: Vector3, hint: float = -1.0) -> float:
	# Cached line segments, not get_closest_offset() over the entire spline each physics tick.
	var best: float = INF
	var result: float = 0.0
	var center: int = roundi(hint / _step)
	var local_search: bool = hint >= 0.0
	var first: int = center - 24 if local_search else 0
	var last: int = center + 25 if local_search else _sample_count
	for raw: int in range(first, last):
		var i: int = posmod(raw, _sample_count) if closed else clampi(raw, 0, _sample_count - 1)
		var a: Vector3 = _points[i]
		var segment: Vector3 = _points[i + 1] - a
		var t: float = clampf((point - a).dot(segment) / segment.length_squared(), 0.0, 1.0)
		var error: float = point.distance_squared_to(a + segment * t)
		if error < best:
			best = error
			result = (i + t) * _step
	return result


func crossed_gate(index: int, before: Vector3, after: Vector3) -> bool:
	if before.distance_squared_to(after) > 400.0:
		return false # Teleports never confirm a checkpoint.
	var gate: Transform3D = gates[index]
	var forward: Vector3 = -gate.basis.z
	var a: float = (before - gate.origin).dot(forward)
	var b: float = (after - gate.origin).dot(forward)
	if a >= 0.0 or b < 0.0 or b - a < 0.0001:
		return false
	var crossing: Vector3 = before.lerp(after, -a / (b - a)) - gate.origin
	return absf(crossing.dot(gate.basis.x)) <= width_m * 0.5 + 0.7 and absf(crossing.y) < 3.0


func _build_gates(create_nodes: bool = true) -> void:
	var racing_length: float = length_m if closed else length_m - START_M - 10.0
	var sectors: int = ceili(racing_length / 160.0)
	var count: int = sectors if closed else sectors + 1
	for i: int in count:
		var relative: float = racing_length * i / sectors
		gate_distances.append(relative)
		var gate: Transform3D = pose_at(START_M + relative, 0.0, 0.0)
		gates.append(gate)
		if not create_nodes:
			var existing: Node = get_node_or_null("Checkpoint%02d" % i)
			if existing != null:
				existing.add_to_group("Checkpoint")
			continue
		var area := Checkpoint.new()
		area.name = "Checkpoint%02d" % i
		area.gate_index = i
		area.transform = gate
		area.collision_layer = CarController.layer_mask("Trigger")
		area.collision_mask = CarController.layer_mask("Vehicle")
		area.monitoring = false # Swept plane detection is authoritative, including high speeds.
		area.add_to_group("Checkpoint", true)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(width_m, 5.0, 0.4)
		shape.shape = box
		shape.position.y = 2.0
		area.add_child(shape)
		add_child(area)
		if i > 0:
			for side: float in [-1.0, 1.0]:
				var marker := CSGCylinder3D.new()
				marker.radius = 0.14
				marker.height = 3.5
				marker.material = material(Color("#58f5e6"), 1.1)
				marker.position = gate.origin + gate.basis.x * side * (width_m * 0.5 + 0.8) + Vector3.UP * 1.75
				add_child(marker)


func _strip(part: String, left: float, right: float, height: float, color: Color,
		collision: bool, surface_id: String = "Asphalt") -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in _sample_count:
		var a: Vector3 = _points[i] + _rights[i] * left + Vector3.UP * height
		var b: Vector3 = _points[i] + _rights[i] * right + Vector3.UP * height
		var c: Vector3 = _points[i + 1] + _rights[i + 1] * left + Vector3.UP * height
		var d: Vector3 = _points[i + 1] + _rights[i + 1] * right + Vector3.UP * height
		# Godot uses clockwise front faces; keep the lit face on the driving side.
		for vertex: Vector3 in [a, c, b, b, c, d]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(vertex.x, vertex.z) * 0.2)
			st.set_color((Color("#fff5d9") if i % 2 == 0 else Color("#f76a65")) if part == "Curb" else Color.WHITE)
			st.add_vertex(vertex)
	var mesh: ArrayMesh = st.commit()
	var mat: StandardMaterial3D = material(color, 0.3 if part == "EdgeLine" else 0.0)
	if part == "Curb":
		mat.vertex_color_use_as_albedo = true
	if part == "Asphalt":
		mat.albedo_texture = surface_texture("asphalt")
	_mesh_part(part, mesh, mat, collision, surface_id, "Road")


func _barrier(side: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge: float = side * (width_m * 0.5 + 1.3)
	for i: int in _sample_count:
		var a: Vector3 = _points[i] + _rights[i] * edge
		var b: Vector3 = _points[i + 1] + _rights[i + 1] * edge
		var c: Vector3 = a + Vector3.UP * 0.85
		var d: Vector3 = b + Vector3.UP * 0.85
		for vertex: Vector3 in [a, c, b, b, c, d]:
			st.set_normal(-_rights[i] * side)
			st.add_vertex(vertex)
	_mesh_part("Barrier", st.commit(), material(Color("#a7a7bd")), true, "Asphalt", "Barrier")


func _mesh_part(part: String, mesh: ArrayMesh, mat: Material, collision: bool,
		surface_id: String, layer: String) -> void:
	var instance := MeshInstance3D.new()
	instance.name = part
	instance.mesh = mesh
	instance.material_override = mat
	instance.visible = part != "Asphalt" and part != "Barrier"
	add_child(instance)
	if collision:
		var body := StaticBody3D.new()
		body.name = part + "Body"
		body.collision_layer = CarController.layer_mask(layer)
		body.collision_mask = CarController.layer_mask("Vehicle")
		body.set_meta("surface", surface_id)
		var shape := CollisionShape3D.new()
		var trimesh: ConcavePolygonShape3D = mesh.create_trimesh_shape()
		trimesh.backface_collision = true
		shape.shape = trimesh
		body.add_child(shape)
		add_child(body)


func _path_solid(part: String, left: float, right: float, top: float, bottom: float, mat: Material) -> void:
	var solid := CSGPolygon3D.new()
	solid.name = part
	solid.mode = CSGPolygon3D.MODE_PATH
	solid.polygon = PackedVector2Array([
		Vector2(left, top), Vector2(right, top), Vector2(right, bottom), Vector2(left, bottom)])
	solid.path_interval = SAMPLE_M
	solid.path_joined = closed
	solid.path_rotation = CSGPolygon3D.PATH_ROTATION_PATH_FOLLOW
	solid.path_u_distance = 8.0
	solid.path_continuous_u = true
	solid.material = mat
	add_child(solid)
	solid.path_node = solid.get_path_to(path)


func _lane_markings() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.15, 0.012, 3.0)
	mesh.material = material(Color("#ffd34d"), 0.3)
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = int(length_m / 5.0)
	var poses: Array[Transform3D] = []
	for i: int in instances.instance_count:
		var pose: Transform3D = pose_at(i * 5.0 + 2.5, 0.0, 0.024)
		poses.append(pose)
		instances.set_instance_transform(i, pose)
	var markings := MultiMeshInstance3D.new()
	markings.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	markings.multimesh = instances
	markings.set_meta("static_poses", poses)
	add_child(markings)


func _ground_and_decor() -> void:
	var bounds := AABB(_points[0], Vector3.ZERO)
	for point: Vector3 in _points:
		bounds = bounds.expand(point)
	var nearest: float = INF
	_water_center = bounds.get_center()
	_water_center.y = -0.9
	for point: Vector3 in _points:
		nearest = minf(nearest, Vector2(point.x - _water_center.x, point.z - _water_center.z).length())
	_water_radius = minf(65.0, nearest - 24.0) if closed else 65.0
	if not closed:
		var highest: Vector3 = _points[0]
		for point: Vector3 in _points:
			if point.y > highest.y:
				highest = point
		_water_center = Vector3(highest.x, -0.9, highest.z)
	_ocean_edge = bounds.end.x - 25.0 if not closed else INF
	_build_terrain(bounds)
	var water_material: ShaderMaterial = ShaderMaterial.new()
	water_material.shader = load("res://shaders/scenic_water.gdshader")
	if closed and _water_radius > 12.0:
		var lake := CSGCylinder3D.new()
		lake.name = "ScenicLake"
		lake.radius = _water_radius
		lake.height = 0.05
		lake.sides = 48
		lake.position = _water_center
		lake.material = water_material
		add_child(lake)
		var dock_pose := Transform3D(Basis.IDENTITY, _water_center + Vector3(_water_radius - 6, 0.32, 0))
		_prop_box("LakesidePier", Vector3(16, 0.25, 3.5), dock_pose, Color("#9c7659"))
	elif not closed:
		var water := CSGBox3D.new()
		water.name = "HarborWater"
		water.size = Vector3(330, 0.05, bounds.size.z + 400)
		water.position = Vector3(_ocean_edge + 165, -0.9, bounds.get_center().z)
		water.material = water_material
		add_child(water)
		var canal := CSGCylinder3D.new()
		canal.name = "BridgeCanal"
		canal.radius = _water_radius
		canal.height = 0.05
		canal.sides = 48
		canal.position = _water_center
		canal.material = water_material
		add_child(canal)
		_build_bridge()
		_build_cargo_ship(Vector3(_ocean_edge + 110, -0.2, bounds.get_center().z))
	_scenery_batches()
	_corner_signs()
	_spectator_stands(START_M + 35.0, -1.0)
	_spectator_stands(length_m * 0.61, 1.0)
	if closed:
		for i: int in 11:
			var pose: Transform3D = _land_pose(length_m * (i + 0.25) / 11.0, (-1.0 if i % 2 == 0 else 1.0) * (width_m + 22.0))
			if _distance_from_road(pose.origin) < 16.0:
				continue
			_village_house(pose, i)
		for i: int in 7:
			var angle: float = i * TAU / 7.0
			var origin: Vector3 = bounds.get_center() + Vector3(cos(angle) * (bounds.size.x * 0.6 + 140), 0, sin(angle) * (bounds.size.z * 0.6 + 140))
			_mountain(origin - Vector3.UP * 20, 90 + i * 7, 100 + posmod(i * 19, 70), i)
		_service_area(length_m * 0.72)
	else:
		for i: int in 8:
			var pose: Transform3D = _land_pose(length_m * (i + 0.4) / 8.0, width_m + 28)
			pose.origin.y = maxf(pose.origin.y, 0.1)
			_prop_box("DockApron", Vector3(60, 1.6, 70), pose.translated_local(Vector3(-10, -0.85, 0)), Color("#8e9797"))
			_port_crane(pose)
			var warehouse: Transform3D = pose.translated_local(Vector3(30, 5, 0))
			_prop_box("Warehouse", Vector3(24, 10, 33), warehouse, Color("#8d9baa"))
			_prop_box("WarehouseRoof", Vector3(26, 0.4, 35), warehouse.translated(Vector3.UP * 5), Color("#496679"))


func _distance_from_road(point: Vector3) -> float:
	var distance: float = project_distance(point)
	var nearest: Vector3 = position_at(distance)
	return Vector2(point.x - nearest.x, point.z - nearest.z).length()


func _terrain_height(point: Vector3) -> float:
	var index: int = 0
	var error: float = INF
	for i: int in range(0, _points.size(), 3):
		var delta := Vector2(point.x - _points[i].x, point.z - _points[i].z)
		var e: float = delta.length_squared()
		if e < error:
			error = e
			index = i
	var distance: float = project_distance(point, index * _step)
	var road: Vector3 = position_at(distance)
	var lateral: float = Vector2(point.x - road.x, point.z - road.z).length()
	var blend: float = smoothstep(width_m * 0.5 + 5.0, 65.0, lateral)
	var waves: float = sin(point.x * 0.019 + point.z * 0.011) * 5.0 + cos(point.z * 0.027) * 3.0
	var height: float = road.y - 0.8 + waves * blend
	var lake_distance: float = Vector2(point.x - _water_center.x, point.z - _water_center.z).length()
	if _water_radius > 12.0 and (closed or road.y > 5.0):
		var cut: float = 1.0 - smoothstep(_water_radius - 3.0, _water_radius + 18.0, lake_distance)
		height = lerpf(height, -1.7, cut)
	if point.x > _ocean_edge - 10.0:
		height = lerpf(height, -1.7, smoothstep(_ocean_edge - 10.0, _ocean_edge + 4.0, point.x))
	return height


func _build_terrain(bounds: AABB) -> void:
	var origin: Vector3 = bounds.position - Vector3(170, 0, 170)
	var size: Vector3 = bounds.size + Vector3(340, 0, 340)
	var nx: int = ceili(size.x / 9.0)
	var nz: int = ceili(size.z / 9.0)
	var vertices := PackedVector3Array()
	vertices.resize((nx + 1) * (nz + 1))
	for z: int in nz + 1:
		for x: int in nx + 1:
			var point := Vector3(origin.x + x * size.x / nx, 0, origin.z + z * size.z / nz)
			point.y = _terrain_height(point)
			vertices[z * (nx + 1) + x] = point
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: int in nz:
		for x: int in nx:
			var i: int = z * (nx + 1) + x
			var a: Vector3 = vertices[i]
			var b: Vector3 = vertices[i + 1]
			var c: Vector3 = vertices[i + nx + 1]
			var d: Vector3 = vertices[i + nx + 2]
			var normal: Vector3 = (c - a).cross(b - a).normalized()
			if normal.y < 0.0: normal = -normal
			var shade: float = 0.94 + sin(x * 2.4 + z * 1.3) * 0.06
			for point: Vector3 in [a, c, b, b, c, d]:
				st.set_normal(normal)
				st.set_uv(Vector2(point.x, point.z) * 0.035)
				st.set_color(Color(shade, shade, shade))
				st.add_vertex(point)
	var mat: StandardMaterial3D = material(Color("#3a5f3a"))
	mat.albedo_texture = surface_texture("grass")
	mat.vertex_color_use_as_albedo = true
	_mesh_part("Landscape", st.commit(), mat, true, "Grass", "Road")


func _land_pose(distance: float, lateral: float) -> Transform3D:
	var pose: Transform3D = pose_at(distance, lateral, 0)
	pose.basis = Basis(Vector3.UP, pose.basis.get_euler().y)
	pose.origin.y = _terrain_height(pose.origin)
	return pose


func _decor_material(color: Color) -> StandardMaterial3D:
	var key: String = color.to_html()
	if not _decor_materials.has(key):
		_decor_materials[key] = material(color)
	return _decor_materials[key]


func _prop_box(part: String, dimensions: Vector3, pose: Transform3D, color: Color) -> void:
	if part not in ["BridgeCrossbeam", "BridgePier", "CraneBeam", "StandRoof"] and not _clear_footprint(pose, dimensions, 1.0):
		return
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var node := MeshInstance3D.new()
	node.name = part
	node.mesh = mesh
	node.material_override = _decor_material(color)
	node.transform = pose
	node.visibility_range_end = 240.0 if dimensions.length() > 30 else 165.0
	node.visibility_range_end_margin = 20.0
	if part in ["HouseWindow", "DistrictBuilding", "CraneCable", "FestivalPole", "RoofCoping"]:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _clear_footprint(pose: Transform3D, size: Vector3, margin: float = 1.5) -> bool:
	var flat: Basis = Basis(Vector3.UP, pose.basis.get_euler().y)
	var inverse: Basis = flat.inverse()
	var half_x: float = size.x * 0.5 + width_m * 0.5 + margin
	var half_z: float = size.z * 0.5 + width_m * 0.5 + margin
	for point: Vector3 in _points:
		var local: Vector3 = inverse * (point - pose.origin)
		if absf(local.x) < half_x and absf(local.z) < half_z:
			return false
	return true


func _build_districts() -> void:
	if has_node("FestivalDistricts"):
		return
	var marker := Node3D.new()
	marker.name = "FestivalDistricts"
	add_child(marker)
	var rng := RandomNumberGenerator.new()
	rng.seed = 550 if closed else 551
	var windows: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	var flags: Array[Transform3D] = []
	for i: int in int(length_m / 32.0):
		var d: float = 28 + i * 32.0
		for side: float in [-1.0, 1.0]:
			var pose: Transform3D = _land_pose(d, side * (width_m * 0.5 + 15 + rng.randf_range(0, 8)))
			var height: float = rng.randf_range(5, 12) if closed else rng.randf_range(9, 22)
			var dimensions := Vector3(9, height, 13)
			if not _clear_footprint(pose, dimensions, 2) or pose.origin.y < -0.5:
				continue
			if not closed or i % 3 == 0:
				var wall_color: Color = [Color("#b8b6b3"), Color("#8e9bab"), Color("#d4b6a1"), Color("#708997")][i % 4]
				_prop_box("DistrictBuilding", dimensions, pose.translated(Vector3.UP * height * 0.5), wall_color)
				_prop_box("RoofCoping", Vector3(9.5, 0.25, 13.5), pose.translated(Vector3.UP * height), Color("#445668"))
				for floor_index: int in int(height / 2.8):
					for col: int in 4:
						var window_pose: Transform3D = pose.translated_local(Vector3(-side * 4.53, 1.7 + floor_index * 2.8, col * 2.8 - 4.2))
						window_pose.basis = window_pose.basis.scaled(Vector3(0.04, 1.3, 1.8))
						windows.append(window_pose)
			else:
				_village_house(pose, i)
			for j: int in 4:
				var at: Transform3D = _land_pose(d + j * 6, side * (width_m * 0.5 + 4.5))
				if _clear_footprint(at, Vector3(1, 1, 1), 0.5):
					at.origin.y += 0.5
					at.basis = at.basis.scaled(Vector3(1.4, 0.8, 1.4))
					shrubs.append(at)
		if i % 3 == 0:
			var pose: Transform3D = pose_at(d, width_m * 0.5 + 3.5, 0)
			_prop_box("FestivalPole", Vector3(0.08, 5, 0.08), pose.translated(Vector3.UP * 2.5), Color("#7f91a4"))
			var flag: Transform3D = pose.translated_local(Vector3(0, 3.8, 0))
			flag.basis = flag.basis.scaled(Vector3(0.07, 2.0, 1.1))
			flags.append(flag)
			var sign := Label3D.new()
			sign.name = "Sponsor"
			sign.text = ["APEX / MOTORSPORT", "RUSH ENERGY", "NOVA // TIRES", "ТВОЯ ЛИНИЯ. ТВОЙ ГОРОД."][i % 4]
			sign.font_size = 48
			sign.pixel_size = 0.012
			sign.modulate = Color("#c5edeb")
			sign.transform = pose_at(d, -(width_m * 0.5 + 4), 2.5)
			add_child(sign)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_batch("DistrictWindows", box, windows, material(Color("#8ab8ce"), 0.25))
	_batch("FestivalFlags", box, flags, material(Color("#ed6d85"), 0.1))
	var leaf := SphereMesh.new()
	leaf.radius = 1
	leaf.height = 2
	leaf.radial_segments = 8
	leaf.rings = 4
	_batch("RoadsidePlanters", leaf, shrubs, material(Color("#4c8667")))


func _batch(part: String, mesh: Mesh, poses: Array[Transform3D], mat: Material) -> void:
	if poses.is_empty(): return
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = poses.size()
	for i: int in poses.size(): instances.set_instance_transform(i, poses[i])
	var node := MultiMeshInstance3D.new()
	node.name = part
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.multimesh = instances
	node.set_meta("static_poses", poses)
	node.material_override = mat
	if part in ["DistrictWindows", "FestivalFlags", "RoadsidePlanters", "RoadJoints", "RailReflectors", "RoadsidePaving", "VergeGrass"]:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _scenery_batches() -> void:
	var trunks: Array[Transform3D] = []
	var leaves_a: Array[Transform3D] = []
	var leaves_b: Array[Transform3D] = []
	var containers_a: Array[Transform3D] = []
	var containers_b: Array[Transform3D] = []
	var container_ribs: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var lights: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 861 if closed else 862
	for i: int in range(0, _sample_count, 6):
		for side: float in [-1.0, 1.0]:
			var rail_pose: Transform3D = pose_at(i * _step, side * (width_m * 0.5 + 1.3), 0.40)
			posts.append(Transform3D(rail_pose.basis.scaled(Vector3(0.14, 0.80, 0.16)), rail_pose.origin))
			var pose: Transform3D = _land_pose(i * _step, side * (width_m * 0.5 + rng.randf_range(10, 32)))
			if _distance_from_road(pose.origin) < 11.0 or pose.origin.y < -0.8: continue
			var shrub_pose: Transform3D = pose.translated_local(Vector3(2.8, 0.65, 1.7))
			shrub_pose.basis = shrub_pose.basis.scaled(Vector3(1.6, 1.1, 1.4))
			shrubs.append(shrub_pose)
			if i % 12 == 0:
				var rock: Transform3D = pose.translated_local(Vector3(-1.5, 0.6, -3.8))
				rock.basis = rock.basis.scaled(Vector3(2.2, 1.6, 1.8))
				rocks.append(rock)
			if closed and i > _sample_count / 4 and i < _sample_count / 2 and side > 0.0:
				var rock: Transform3D = pose.translated_local(Vector3(4, 3.5, 2))
				rock.basis = rock.basis.scaled(Vector3(4.5, 6.0, 5.0))
				rocks.append(rock)
			if closed or i % 18 == 0:
				var height: float = rng.randf_range(5.5, 10.0)
				trunks.append(Transform3D(pose.basis.scaled(Vector3(0.28, height * 0.65, 0.28)), pose.origin + Vector3.UP * height * 0.325))
				var crown := Transform3D(pose.basis.scaled(Vector3(height * 0.31, height * 0.80, height * 0.31)), pose.origin + Vector3.UP * height * 0.69)
				if i % 12 == 0: leaves_a.append(crown)
				else:
					crown.basis = pose.basis.scaled(Vector3(height * 0.31, height * 0.40, height * 0.31))
					crown.origin = pose.origin + Vector3.UP * height * 0.78
					leaves_b.append(crown)
			elif i % 12 == 0:
				for stack: int in 1 + posmod(i, 3):
					var cargo: Transform3D = pose.translated(Vector3.UP * (1.5 + stack * 3.05))
					cargo.basis = cargo.basis.scaled(Vector3(3, 3, 9))
					if i % 24 == 0: containers_a.append(cargo)
					else: containers_b.append(cargo)
					for rib: int in 9:
						var rib_pose: Transform3D = pose.translated_local(Vector3(side * 1.53, 1.5 + stack * 3.05, rib - 4))
						rib_pose.basis = rib_pose.basis.scaled(Vector3(0.05, 2.8, 0.055))
						container_ribs.append(rib_pose)
		if i % 24 == 0:
			var pole: Transform3D = pose_at(i * _step, width_m * 0.5 + 3, 4)
			posts.append(Transform3D(pole.basis.scaled(Vector3(0.14, 8, 0.14)), pole.origin))
			lights.append(Transform3D(pole.basis.scaled(Vector3(1.4, 0.15, 0.35)), pole.origin + Vector3.UP * 4))
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.7
	trunk.bottom_radius = 1.0
	trunk.height = 1.0
	trunk.radial_segments = 7
	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.0
	crown_mesh.bottom_radius = 1.0
	crown_mesh.height = 1.0
	crown_mesh.radial_segments = 9
	var broadleaf := SphereMesh.new()
	broadleaf.radius = 1.0
	broadleaf.height = 1.7
	broadleaf.radial_segments = 9
	broadleaf.rings = 5
	var foliage_a := ShaderMaterial.new()
	foliage_a.shader = load("res://shaders/foliage.gdshader")
	foliage_a.set_shader_parameter("leaf_color", Color("#458165"))
	var foliage_b: ShaderMaterial = foliage_a.duplicate() as ShaderMaterial
	foliage_b.set_shader_parameter("leaf_color", Color("#659b6c"))
	_batch("TreeTrunks", trunk, trunks, _decor_material(Color("#765543")))
	_batch("Pines", crown_mesh, leaves_a, foliage_a)
	_batch("Broadleaves", broadleaf, leaves_b, foliage_b)
	_batch("CargoOrange", box, containers_a, _decor_material(Color("#dc864b")))
	_batch("CargoBlue", box, containers_b, _decor_material(Color("#427b99")))
	_batch("CargoRibs", box, container_ribs, _decor_material(Color("#a3b1b8")))
	_batch("GuardrailPosts", box, posts, _decor_material(Color("#687d8c")))
	_batch("StreetLamps", box, lights, material(Color("#ffe8ab"), 0.7))
	_batch("RoadsideShrubs", broadleaf, shrubs, _decor_material(Color("#518565")))
	_batch("RockOutcrops", broadleaf, rocks, _decor_material(Color("#969389")))


func _mountain(at: Vector3, radius: float, height: float, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + index
	var rings: Array[PackedVector3Array] = []
	for level: int in 4:
		var ring := PackedVector3Array()
		for i: int in 11:
			var angle: float = i * TAU / 11.0
			var r: float = radius * float([1.0, 0.76, 0.34, 0.035][level]) * rng.randf_range(0.78, 1.18)
			var y: float = height * float([0.0, 0.30, 0.66, 1.0][level]) + rng.randf_range(-0.07, 0.07) * height
			ring.append(Vector3(cos(angle) * r + level * radius * 0.08, y, sin(angle) * r))
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for level: int in 3:
		for i: int in 11:
			var a: Vector3 = rings[level][i]
			var b: Vector3 = rings[level][(i + 1) % 11]
			var c: Vector3 = rings[level + 1][i]
			var d: Vector3 = rings[level + 1][(i + 1) % 11]
			var normal: Vector3 = (c - a).cross(b - a).normalized()
			var center: Vector3 = (a + b + c + d) * 0.25
			if normal.dot(Vector3(center.x, 0.4 * height, center.z)) < 0: normal = -normal
			var tint: float = rng.randf_range(0.86, 1.04)
			for point: Vector3 in [a, c, b, b, c, d]:
				st.set_normal(normal)
				st.set_color(Color(tint, tint, tint))
				st.add_vertex(point)
	var node := MeshInstance3D.new()
	node.name = "MountainRidge"
	node.mesh = st.commit()
	node.position = at
	var mat: StandardMaterial3D = material(Color("#8e9c94") if index % 2 else Color("#b4a293"))
	mat.vertex_color_use_as_albedo = true
	node.material_override = mat
	add_child(node)


func _corner_signs() -> void:
	for i: int in range(12, _sample_count - 12, 12):
		var distance: float = i * _step
		var before: Vector3 = forward_at(distance - 16)
		var after: Vector3 = forward_at(distance + 16)
		var angle: float = before.signed_angle_to(after, Vector3.UP)
		if absf(angle) < 0.28: continue
		var side: float = 1.0 if angle > 0 else -1.0
		var pose: Transform3D = pose_at(distance - 8, side * (width_m * 0.5 + 2.3), 1.45)
		_prop_box("ChevronBoard", Vector3(2.7, 1.0, 0.12), pose, Color("#273949"))
		var text := Label3D.new()
		text.text = "‹‹‹" if angle > 0 else "›››"
		text.font_size = 72
		text.pixel_size = 0.012
		text.modulate = Color("#ffd064")
		text.transform = pose.translated_local(Vector3(0, 0, 0.08))
		add_child(text)


func _village_house(pose: Transform3D, index: int) -> void:
	var walls: Color = [Color("#e4c8a2"), Color("#dca788"), Color("#bbc9bd")][index % 3]
	_prop_box("VillageHouse", Vector3(11, 5.6, 9), pose.translated_local(Vector3(0, 2.8, 0)), walls)
	var roof := CSGPolygon3D.new()
	roof.name = "TiledRoof"
	roof.polygon = PackedVector2Array([Vector2(-6, 0), Vector2(6, 0), Vector2(0, 3)])
	roof.depth = 10.0
	roof.transform = pose.translated_local(Vector3(0, 5.6, 5))
	roof.material = _decor_material(Color("#b36f58"))
	add_child(roof)
	for side: float in [-1.0, 1.0]:
		for floor_index: int in 2:
			_prop_box("HouseWindow", Vector3(1.5, 1.25, 0.08), pose.translated_local(Vector3(side * 2.8, 1.5 + floor_index * 2.5, 4.55)), Color("#416476"))
	_prop_box("Door", Vector3(1.25, 2.2, 0.1), pose.translated_local(Vector3(0, 1.1, 4.55)), Color("#765444"))
	_prop_box("Chimney", Vector3(1.1, 2.4, 1.1), pose.translated_local(Vector3(2.8, 7.5, 1.5)), Color("#9d816c"))


func _spectator_stands(distance: float, side: float) -> void:
	var pose: Transform3D = _land_pose(distance, side * (width_m * 0.5 + 12.5))
	for step_index: int in 4:
		_prop_box("GrandstandStep", Vector3(20, 0.6, 3), pose.translated_local(Vector3(0, 0.3 + step_index * 0.65, side * step_index * 2.3)), Color("#5d7489"))
	var bodies: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	for row: int in 3:
		for spectator: int in 15:
			var at: Vector3 = pose * Vector3(spectator * 1.15 - 8, 1.1 + row * 0.65, side * row * 2.3)
			bodies.append(Transform3D(pose.basis.scaled(Vector3(0.42, 0.64, 0.32)), at))
			heads.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.22), at + Vector3.UP * 0.51))
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var head := SphereMesh.new()
	head.radius = 1.0
	head.height = 2.0
	head.radial_segments = 6
	head.rings = 4
	_batch("SpectatorShirts", box, bodies, _decor_material(Color("#e26b69")))
	_batch("SpectatorHeads", head, heads, _decor_material(Color("#e1b89b")))
	_prop_box("StandRoof", Vector3(22, 0.3, 10), pose.translated_local(Vector3(0, 6.3, side * 2)), Color("#d3b495"))
	for x: float in [-10.0, 10.0]:
		_prop_box("StandPillar", Vector3(0.3, 6.3, 0.3), pose.translated_local(Vector3(x, 3.15, side * 5.5)), Color("#52677c"))


func _service_area(distance: float) -> void:
	var pose: Transform3D = _land_pose(distance, -(width_m * 0.5 + 35))
	_prop_box("ServiceCanopy", Vector3(19, 0.5, 12), pose.translated_local(Vector3(0, 5.5, 0)), Color("#e8765b"))
	for x: float in [-7.0, 7.0]:
		_prop_box("CanopyPillar", Vector3(0.4, 5.5, 0.4), pose.translated_local(Vector3(x, 2.75, 0)), Color("#d4c8ac"))
	for x: float in [-4.0, 0.0, 4.0]:
		_prop_box("ServicePump", Vector3(0.9, 1.6, 0.7), pose.translated_local(Vector3(x, 0.8, 0)), Color("#3b859b"))


func _port_crane(pose: Transform3D) -> void:
	for x: float in [-8.0, 8.0]:
		_prop_box("CraneTower", Vector3(0.8, 27, 0.8), pose.translated_local(Vector3(x, 13.5, 0)), Color("#dfa956"))
	_prop_box("CraneBeam", Vector3(30, 0.8, 0.8), pose.translated_local(Vector3(2, 26, 0)), Color("#e5b55d"))
	_prop_box("CraneCable", Vector3(0.04, 19, 0.04), pose.translated_local(Vector3(13, 16, 0)), Color("#526474"))
	_prop_box("CraneHook", Vector3(1.3, 0.4, 0.8), pose.translated_local(Vector3(13, 6.5, 0)), Color("#e5b55d"))


func _build_bridge() -> void:
	for i: int in range(0, _sample_count, 8):
		if _points[i].y < 7.0: continue
		var pose: Transform3D = pose_at(i * _step, 0, -0.55)
		_prop_box("BridgeCrossbeam", Vector3(width_m + 1.6, 0.7, 0.8), pose, Color("#81949d"))
		for side: float in [-1.0, 1.0]:
			var at: Vector3 = pose.origin + pose.basis.x * side * width_m * 0.37
			_prop_box("BridgePier", Vector3(1.0, at.y + 1.7, 1.1), Transform3D(Basis.IDENTITY, Vector3(at.x, (at.y - 1.7) * 0.5, at.z)), Color("#87999c"))


func _build_cargo_ship(at: Vector3) -> void:
	var pose := Transform3D(Basis.IDENTITY, at)
	_prop_box("CargoHull", Vector3(25, 5, 78), pose.translated(Vector3.UP * 2), Color("#2c4a67"))
	_prop_box("ShipDeck", Vector3(24, 0.4, 74), pose.translated(Vector3.UP * 4.7), Color("#9da898"))
	for row: int in 4:
		for column: int in 3:
			_prop_box("ShipCargo", Vector3(6.5, 5, 13), pose.translated(Vector3((column - 1) * 7, 7.2, (row - 1.7) * 14)), Color("#d28d60") if column % 2 == 0 else Color("#488797"))
	_prop_box("Wheelhouse", Vector3(17, 11, 9), pose.translated(Vector3(0, 10, 29)), Color("#d4d8cf"))
	_prop_box("BridgeWindows", Vector3(15, 1.4, 0.15), pose.translated(Vector3(0, 13, 24.4)), Color("#355a70"))


func _start_finish() -> void:
	for distance: float in [START_M, length_m - 10.0] if not closed else [START_M]:
		var pose: Transform3D = pose_at(distance, 0.0, 0.0)
		for side: float in [-1.0, 1.0]:
			var post := CSGBox3D.new()
			post.size = Vector3(0.45, 6.5, 0.45)
			post.material = material(Color("#fb4c9b"), 0.5)
			post.transform = pose
			post.position += pose.basis.x * side * (width_m * 0.5 + 0.9) + Vector3.UP * 3.25
			add_child(post)
		var banner := CSGBox3D.new()
		banner.size = Vector3(width_m + 2.2, 0.65, 0.4)
		var banner_material: StandardMaterial3D = material(Color.WHITE, 0.12)
		banner_material.albedo_texture = surface_texture("checker")
		banner.material = banner_material
		banner.transform = pose
		banner.position.y += 6.1
		add_child(banner)
		for i: int in int(width_m * 2):
			for row: int in 2:
				var tile := CSGBox3D.new()
				tile.size = Vector3(0.5, 0.012, 0.5)
				tile.material = material(Color.WHITE if (i + row) % 2 == 0 else Color("#101121"))
				tile.transform = pose
				tile.position += pose.basis.x * ((i + 0.5) * 0.5 - width_m * 0.5) + pose.basis.z * (row - 0.5) * 0.5 + Vector3.UP * 0.025
				add_child(tile)


static func material(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	return mat


static func surface_texture(kind: String, save_to_disk: bool = false) -> Texture2D:
	var target: String = "res://resources/textures/%s.png" % kind
	if ResourceLoader.exists(target) and not save_to_disk:
		return load(target) as Texture2D
	var size: int = 512
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 86
	noise.frequency = 0.35
	var broad := FastNoiseLite.new()
	broad.seed = 97
	broad.frequency = 0.026
	var rng := RandomNumberGenerator.new()
	rng.seed = 86
	for x: int in size:
		for y: int in size:
			var value: float = clampf(0.69 + noise.get_noise_2d(x, y) * 0.24 + broad.get_noise_2d(x, y) * 0.18 + rng.randf_range(-0.10, 0.10), 0.35, 1.0)
			var color := Color(value, value, value)
			if kind == "checker" or kind == "curb":
				color = Color.WHITE if (x / (size / 4) + (y / (size / 4) if kind == "checker" else 0)) % 2 == 0 else (Color("#151b2b") if kind == "checker" else Color("#d52b35"))
			elif kind == "grass":
				color = Color(value * 0.89, value, value * 0.77)
			elif kind == "asphalt" and rng.randf() < 0.06:
				color = Color(value + 0.18, value + 0.18, value + 0.18)
			image.set_pixel(x, y, color)
	if save_to_disk:
		image.save_png(target)
	return ImageTexture.create_from_image(image)


static func save_preview(definition: Dictionary, target: String) -> Error:
	var curve: Curve3D = make_curve(definition)
	var samples: PackedVector3Array = curve.get_baked_points()
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for point: Vector3 in samples:
		minimum = minimum.min(Vector2(point.x, point.z))
		maximum = maximum.max(Vector2(point.x, point.z))
	var scale_factor: float = 220.0 / maxf((maximum - minimum).x, (maximum - minimum).y)
	var center: Vector2 = (minimum + maximum) * 0.5
	var image := Image.create(384, 256, false, Image.FORMAT_RGBA8)
	image.fill(Color("#11132a"))
	for i: int in samples.size():
		var p: Vector2 = (Vector2(samples[i].x, samples[i].z) - center) * scale_factor + Vector2(192, 128)
		var color := Color("#58f5e6") if i > 25 else Color("#fb4c9b")
		for x: int in range(-2, 3):
			for y: int in range(-2, 3):
				image.set_pixel(clampi(roundi(p.x) + x, 0, 383), clampi(roundi(p.y) + y, 0, 255), color)
	return image.save_png(target)
