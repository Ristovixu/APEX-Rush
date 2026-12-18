class_name GameplayWorld
extends Node3D

signal activity_event(at: Vector3, color: Color, kind: StringName)

var coins: int = 0
var coins_collected: int = 0
var drift_score: float = 0.0
var drift_chain: float = 0.0
var clean_laps: int = 0
var activity_credits: int = 0
var activities_completed: int = 0
var ring_chain: int = 0
var _race: RaceManager
var _data: GameData
var _player: CarController
var _coin_positions := PackedVector3Array()
var _coin_values := PackedInt32Array()
var _taken := PackedByteArray()
var _coin_poses: Array[Transform3D] = []
var _coins: MultiMesh
var _pads: Array[Transform3D] = []
var _oils: Array[Transform3D] = []
var _cones: Array[RigidBody3D] = []
var _cone_poses: Array[Transform3D] = []
var _previous: Vector3
var _bank_delay: float = 0.0
var _clean: bool = true
var _cue: Node
var _pad_lock: float = 0.0
var _speed_gates: Array[Transform3D] = []
var _ring_poses: Array[Transform3D] = []
var _rings: Array[MeshInstance3D] = []
var _speed_mask: int = 0
var _ring_mask: int = 0
var _zone_mask: int = 0
var _zone_active: int = -1
var _zone_points: float = 0.0
var _last_ring_time: float = -100.0
var _message: String = ""
var _message_time: float = 0.0
var overtakes: int = 0
var near_misses: int = 0
var airtime: float = 0.0
var _air_seconds: float = 0.0
var _pass_armed := PackedByteArray([0, 0, 0, 0, 0])
var _pass_paid := PackedByteArray([0, 0, 0, 0, 0])
var _challenge_paid := PackedByteArray([0, 0, 0])
var _clean_run: float = 0.0
var _clean_stage: int = 0


func configure(race: RaceManager, data: GameData) -> void:
	_race = race
	_data = data
	_player = race.drivers[-1].car
	_cue = get_node("/root/GameRoot")
	var route: TrackBuilder = race.track
	var count: int = int(data.economy["coin_count"])
	_taken.resize(count)
	var coin_mesh := CylinderMesh.new()
	coin_mesh.top_radius = 0.48
	coin_mesh.bottom_radius = 0.48
	coin_mesh.height = 0.12
	coin_mesh.radial_segments = 12
	var coin_material: StandardMaterial3D = TrackBuilder.material(Color.WHITE)
	coin_material.vertex_color_use_as_albedo = true
	coin_mesh.material = coin_material
	_coins = MultiMesh.new()
	_coins.transform_format = MultiMesh.TRANSFORM_3D
	_coins.use_colors = true
	_coins.mesh = coin_mesh
	_coins.instance_count = count
	var visual := MultiMeshInstance3D.new()
	visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visual.multimesh = _coins
	add_child(visual)
	var available: float = route.length_m - TrackBuilder.START_M - 45.0
	for i: int in count:
		var d: float = TrackBuilder.START_M + 75.0 + i * available / count
		var pose: Transform3D = route.pose_at(d, sin(i * 0.74) * route.width_m * 0.26, 1.0)
		_coin_positions.append(pose.origin)
		pose.basis = pose.basis.rotated(pose.basis.x, PI * 0.5)
		_coin_poses.append(pose)
		_coins.set_instance_transform(i, pose)
		var tier: int = 2 if i % 17 == 0 else (1 if i % 5 == 0 else 0)
		_coin_values.append(int(data.economy["coin_values"][tier]))
		_coins.set_instance_color(i, [Color("#ffd354"), Color("#c3f6ff"), Color("#f692ff")][tier])
	for d: float in _distances(float(data.gameplay["pad_spacing"]), route.length_m - 80.0):
		var pose: Transform3D = route.pose_at(d, -route.width_m * 0.23, 0.03)
		_pads.append(pose)
		_box("BoostPad", Vector3(3.3, 0.05, 8.0), pose, Color("#3bf4cf"), 1.5)
		for j: int in 3:
			var arrow: Transform3D = pose.translated_local(Vector3(0, 0.04, j * 1.9 - 2.0))
			arrow.basis = arrow.basis.rotated(Vector3.UP, PI / 4)
			_box("BoostArrow", Vector3(1.2, 0.02, 1.2), arrow, Color("#183c63"))
	for d: float in _distances(float(data.gameplay["oil_spacing"]), route.length_m - 80.0):
		var pose: Transform3D = route.pose_at(d + 72.0, route.width_m * 0.22, 0.04)
		_oils.append(pose)
		var oil := CSGCylinder3D.new()
		oil.radius = 2.0
		oil.height = 0.018
		oil.sides = 16
		oil.transform = pose
		oil.material = TrackBuilder.material(Color("#151025"))
		add_child(oil)
	for i: int in int(data.gameplay["cone_count"]):
		var pose: Transform3D = route.pose_at(150.0 + i * available / int(data.gameplay["cone_count"]),
			(-1.0 if i % 2 == 0 else 1.0) * (route.width_m * 0.5 - 0.8), 0.45)
		var cone := RigidBody3D.new()
		cone.mass = 4.0
		cone.transform = pose
		cone.collision_layer = CarController.layer_mask("Barrier")
		cone.collision_mask = CarController.layer_mask("Road") | CarController.layer_mask("Vehicle")
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.28
		cylinder.height = 0.85
		shape.shape = cylinder
		cone.add_child(shape)
		var imported: Node3D = ProceduralCar.asset_instance("res://assets/models/props/pylon.glb", 0.85)
		if imported != null:
			imported.position.y -= 0.425
			cone.add_child(imported)
		else:
			var mesh := CSGCylinder3D.new()
			mesh.radius = 0.32
			mesh.height = 0.85
			mesh.cone = true
			mesh.sides = 8
			mesh.material = TrackBuilder.material(Color("#ff7c42"))
			cone.add_child(mesh)
		add_child(cone)
		_cones.append(cone)
		_cone_poses.append(pose)
	for i: int in 10:
		var pose: Transform3D = route.pose_at(TrackBuilder.START_M + 15 + i * (available / 10.0),
			(-1.0 if i % 2 == 0 else 1.0) * (route.width_m * 0.5 + 0.55), 0.48)
		var barrel := RigidBody3D.new()
		barrel.mass = 9.0
		barrel.transform = pose
		barrel.collision_layer = CarController.layer_mask("Barrier")
		barrel.collision_mask = CarController.layer_mask("Road") | CarController.layer_mask("Vehicle")
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.3
		cylinder.height = 0.9
		shape.shape = cylinder
		barrel.add_child(shape)
		var mesh := CSGCylinder3D.new()
		mesh.radius = 0.3
		mesh.height = 0.9
		mesh.sides = 16
		mesh.material = TrackBuilder.material(Color("#db704c"))
		barrel.add_child(mesh)
		for y: float in [-0.28, 0.28]:
			var band := CSGCylinder3D.new()
			band.radius = 0.309
			band.height = 0.06
			band.sides = 16
			band.position.y = y
			band.material = TrackBuilder.material(Color("#aaa9a0"))
			barrel.add_child(band)
		add_child(barrel)
		_cones.append(barrel)
		_cone_poses.append(pose)
	var kill := Area3D.new()
	kill.name = "KillZone"
	kill.add_to_group("KillZone")
	kill.collision_layer = CarController.layer_mask("Trigger")
	kill.collision_mask = CarController.layer_mask("Vehicle")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(16000, 4, 16000)
	shape.shape = box
	kill.position.y = -7.0
	kill.add_child(shape)
	kill.body_entered.connect(_kill_body)
	add_child(kill)
	_player.contact_monitor = true
	_player.max_contacts_reported = 6
	_player.body_entered.connect(_collision)
	_build_activities()
	restart()


func _build_activities() -> void:
	var route: TrackBuilder = _race.track
	var fractions: Array = _data.gameplay["speed_gate_fractions"]
	for i: int in fractions.size():
		var distance: float = route.length_m * float(fractions[i])
		var best_curve: float = INF
		var candidate: float = distance
		for offset: int in range(-60, 61, 10):
			var curvature: float = route.forward_at(distance + offset - 10).angle_to(route.forward_at(distance + offset + 10))
			if curvature < best_curve:
				best_curve = curvature
				candidate = distance + offset
		var pose: Transform3D = route.pose_at(candidate, 0, 0)
		_speed_gates.append(pose)
		for side: float in [-1.0, 1.0]:
			_box("SpeedGatePillar", Vector3(0.22, 3.8, 0.22), pose.translated_local(Vector3(side * (route.width_m * 0.5 + 0.5), 1.9, 0)), Color("#ffcd67"), 0.3)
		var label := Label3D.new()
		label.text = "РАДАР  %d КМ/Ч" % int(_data.gameplay["speed_gate_targets"][i])
		label.font_size = 64
		label.pixel_size = 0.014
		label.modulate = Color("#ffdb8d")
		label.transform = pose.translated_local(Vector3(0, 4.2, 0))
		add_child(label)
	for i: int in int(_data.gameplay["ring_count"]):
		var distance: float = TrackBuilder.START_M + 130.0 + i * (route.length_m - 260.0) / int(_data.gameplay["ring_count"])
		var pose: Transform3D = route.pose_at(distance, sin(i * 1.7) * route.width_m * 0.26, 1.35)
		_ring_poses.append(pose)
		var mesh := TorusMesh.new()
		mesh.inner_radius = 1.32
		mesh.outer_radius = 1.48
		mesh.rings = 28
		mesh.ring_segments = 8
		var ring := MeshInstance3D.new()
		ring.name = "NitroRing%d" % i
		ring.mesh = mesh
		ring.material_override = TrackBuilder.material(Color("#54efda"), 0.85)
		ring.transform = pose
		ring.basis = ring.basis.rotated(pose.basis.x, PI * 0.5)
		add_child(ring)
		_rings.append(ring)
	for fraction: Variant in _data.gameplay["drift_zone_fractions"]:
		var start: float = float(fraction) * route.length_m
		for d: float in _distances(12.0, float(_data.gameplay["drift_zone_length"])):
			for side: float in [-1.0, 1.0]:
				var pose: Transform3D = route.pose_at(start + d, side * (route.width_m * 0.5 - 0.30), 0.07)
				_box("DriftSectorMarker", Vector3(0.35, 0.10, 2.0), pose, Color("#c28aff"), 0.35)
		var label := Label3D.new()
		label.text = "ДРИФТ-СЕКТОР"
		label.font_size = 58
		label.pixel_size = 0.014
		label.modulate = Color("#d6adff")
		label.transform = route.pose_at(start, 0, 4.2)
		add_child(label)


func _distances(spacing: float, limit: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var distance: float = spacing
	while distance < limit:
		result.append(distance)
		distance += spacing
	return result


func _box(part: String, dimensions: Vector3, pose: Transform3D, color: Color, emission: float = 0.0) -> void:
	var box := CSGBox3D.new()
	box.name = part
	box.size = dimensions
	box.transform = pose
	box.material = TrackBuilder.material(color, emission)
	add_child(box)


func restart() -> void:
	coins = 0
	coins_collected = 0
	drift_score = 0.0
	drift_chain = 0.0
	clean_laps = 0
	_clean = true
	_bank_delay = 0.0
	_pad_lock = 0.0
	activity_credits = 0
	activities_completed = 0
	ring_chain = 0
	_last_ring_time = -100.0
	_speed_mask = 0
	_ring_mask = 0
	_zone_mask = 0
	_zone_active = -1
	_zone_points = 0.0
	_message = ""
	_message_time = 0.0
	overtakes = 0
	near_misses = 0
	airtime = 0
	_air_seconds = 0
	_pass_armed.fill(0)
	_pass_paid.fill(0)
	_challenge_paid.fill(0)
	_clean_run = 0
	_clean_stage = 0
	for ring: MeshInstance3D in _rings:
		ring.visible = true
	_previous = _player.global_position
	_taken.fill(0)
	for i: int in _coin_poses.size():
		_coins.set_instance_transform(i, _coin_poses[i])
	for i: int in _cones.size():
		_cones[i].global_transform = _cone_poses[i]
		_cones[i].linear_velocity = Vector3.ZERO
		_cones[i].angular_velocity = Vector3.ZERO
		_cones[i].reset_physics_interpolation()


func _physics_process(dt: float) -> void:
	if _race == null or _race.phase != &"Running":
		return
	var current: Vector3 = _player.global_position
	_update_bonus_actions(dt)
	var segment: Vector3 = current - _previous
	var length_sq: float = segment.length_squared()
	for i: int in _coin_positions.size():
		if _taken[i]:
			continue
		var t: float = clampf((_coin_positions[i] - _previous).dot(segment) / maxf(length_sq, 0.001), 0.0, 1.0)
		if length_sq < 400.0 and _coin_positions[i].distance_squared_to(_previous + segment * t) < pow(float(_data.gameplay["coin_radius"]), 2):
			_taken[i] = 1
			coins += _coin_values[i]
			coins_collected += 1
			_player.add_nitro(float(_data.nitro["coin_gain"]))
			_coins.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0, -500, 0)))
			_cue.play_cue(&"coin")
			activity_event.emit(_coin_positions[i], Color("#ffd75d"), &"coin")
	_update_activities(dt, _previous, current)
	_previous = current
	_pad_lock = maxf(0.0, _pad_lock - dt)
	for driver: RaceManager.Driver in _race.drivers:
		var car: CarController = driver.car
		if driver.done:
			continue
		for pose: Transform3D in _pads:
			var local: Vector3 = pose.affine_inverse() * car.global_position
			if absf(local.x) < 2.0 and absf(local.z) < 4.3 and absf(local.y) < 2.0:
				car.boost_pad_seconds = float(_data.gameplay["pad_duration"])
				if car == _player and _pad_lock <= 0.0:
					_cue.play_cue(&"boost")
					_pad_lock = 3.0
					activity_event.emit(car.global_position, Color("#5cf3e6"), &"boost")
		for pose: Transform3D in _oils:
			if car.global_position.distance_squared_to(pose.origin) < 6.0:
				car.oil_seconds = float(_data.gameplay["oil_duration"])
		car.slipstream_active = false
		if car.speed_kph < 35.0:
			continue
		for other: RaceManager.Driver in _race.drivers:
			if driver == other or other.done:
				continue
			var relative: Vector3 = car.global_basis.inverse() * (other.car.global_position - car.global_position)
			if relative.z < -4.0 and relative.z > -float(_data.gameplay["slipstream_distance"]) and absf(relative.x) < float(_data.gameplay["slipstream_width"]) and absf(relative.y) < 2.0:
				if (-car.global_basis.z).dot(-other.car.global_basis.z) > 0.8:
					car.slipstream_active = true
					break
	if _player.drifting:
		var points: float = dt * _player.speed_kph * clampf(_player.slip, 0.2, 1.0) * float(_data.gameplay["drift_score_rate"])
		drift_chain += points
		if _zone_active >= 0:
			_zone_points += points
		_bank_delay = float(_data.gameplay["drift_bank_delay"])
	elif _bank_delay > 0.0:
		_bank_delay -= dt
		if _bank_delay <= 0.0:
			bank_drift()


func _crossed(pose: Transform3D, before: Vector3, after: Vector3, half_width: float) -> bool:
	if before.distance_squared_to(after) > 400.0:
		return false
	var forward: Vector3 = -pose.basis.z
	var a: float = (before - pose.origin).dot(forward)
	var b: float = (after - pose.origin).dot(forward)
	if a >= 0.0 or b < 0.0 or b - a < 0.0001:
		return false
	var hit: Vector3 = before.lerp(after, -a / (b - a)) - pose.origin
	return absf(hit.dot(pose.basis.x)) < half_width and absf(hit.y) < 2.6


func _update_activities(dt: float, before: Vector3, current: Vector3) -> void:
	_message_time = maxf(0.0, _message_time - dt)
	if _race.elapsed - _last_ring_time > float(_data.gameplay["ring_chain_seconds"]):
		ring_chain = 0
	for i: int in _speed_gates.size():
		if _speed_mask & (1 << i) or not _crossed(_speed_gates[i], before, current, _race.track.width_m * 0.5):
			continue
		_speed_mask |= 1 << i
		if _player.speed_kph >= float(_data.gameplay["speed_gate_targets"][i]):
			_award(int(_data.gameplay["speed_gate_rewards"][i]), "РАДАР: %d КМ/Ч" % roundi(_player.speed_kph), current, Color("#ffcf70"), &"gate")
			_player.add_nitro(10.0)
		else:
			_message = "РАДАР: НУЖНО %d КМ/Ч" % int(_data.gameplay["speed_gate_targets"][i])
			_message_time = 2.0
	for i: int in _ring_poses.size():
		if _ring_mask & (1 << i) or not _crossed(_ring_poses[i], before, current, 1.65):
			continue
		_ring_mask |= 1 << i
		_rings[i].visible = false
		ring_chain = mini(ring_chain + 1, 3)
		_last_ring_time = _race.elapsed
		_player.add_nitro(float(_data.gameplay["ring_nitro"]))
		_award(int(_data.gameplay["ring_reward"]) * ring_chain, "НИТРО-КОЛЬЦО ×%d" % ring_chain, current, Color("#5ef7db"), &"ring")
	var active: int = -1
	var distance: float = _race.drivers[-1].hint
	var fractions: Array = _data.gameplay["drift_zone_fractions"]
	for i: int in fractions.size():
		var start: float = float(fractions[i]) * _race.track.length_m
		if distance >= start and distance < start + float(_data.gameplay["drift_zone_length"]) and not (_zone_mask & (1 << i)):
			active = i
			break
	if active != _zone_active:
		if _zone_active >= 0:
			_zone_mask |= 1 << _zone_active
			if _zone_points >= float(_data.gameplay["drift_zone_target"]):
				_award(int(_data.gameplay["drift_zone_reward"]), "ДРИФТ-СЕКТОР ПРОЙДЕН", current, Color("#c79aff"), &"drift")
				_player.add_nitro(15.0)
		_zone_points = 0.0
		_zone_active = active


func _award(credits: int, title: String, at: Vector3, color: Color, kind: StringName) -> void:
	activity_credits += credits
	activities_completed += 1
	_message = "%s  +%d CR" % [title, credits]
	_message_time = 3.0
	_cue.play_cue(&"boost" if kind == &"ring" else &"confirm")
	activity_event.emit(at, color, kind)


func _update_bonus_actions(dt: float) -> void:
	if _race.variant == "NitroRush":
		for d: RaceManager.Driver in _race.drivers:
			if not d.done:
				d.car.add_nitro(10 * dt)
	if _player.grounded_wheels == 0 and _player.speed_kph > 45:
		_air_seconds += dt
	else:
		if _air_seconds >= 0.4 and _air_seconds < 3.0:
			airtime += _air_seconds
			_award(int(_data.gameplay["airtime_reward"]), "ПОЛЁТ %.1f С" % _air_seconds, _player.global_position, Color("#f2c768"), &"air")
		_air_seconds = 0
	if _player.speed_kph > 65 and _player.surface == &"Asphalt":
		_clean_run += dt
	if int(_clean_run / 20.0) > _clean_stage and _clean_stage < 3:
		_clean_stage += 1
		_award(75, "ЧИСТАЯ ЛИНИЯ ×%d" % _clean_stage, _player.global_position, Color("#79ecc5"), &"clean")
	for i: int in 5:
		if _pass_paid[i]:
			continue
		var other: RaceManager.Driver = _race.drivers[i]
		if other.done:
			continue
		var gap: float = other.progress - _race.drivers[-1].progress
		if gap > 4.0 and gap < 22.0 and _pass_armed[i] == 0:
			_pass_armed[i] = 1
		if _pass_armed[i] and gap < -5 and _player.speed_kph > 45:
			_pass_paid[i] = 1
			overtakes += 1
			_award(int(_data.gameplay["overtake_reward"]), "ОБГОН +1", _player.global_position, Color("#76caff"), &"pass")
		var relative: Vector3 = _player.global_basis.inverse() * (other.car.global_position - _player.global_position)
		if _pass_armed[i] == 1 and absf(relative.z) < 2 and absf(relative.x) > 1.8 and absf(relative.x) < 3.0 and _player.speed_kph > 90:
			_pass_armed[i] = 2
			near_misses += 1
			_award(int(_data.gameplay["near_miss_reward"]), "БЛИЗКИЙ ПРОЕЗД", _player.global_position, Color("#f4b06c"), &"near")
	for i: int in 3:
		var reached: bool = coins_collected >= int(_data.gameplay["challenge_coin_target"]) if i == 0 else (
			drift_score + drift_chain >= float(_data.gameplay["challenge_drift_target"]) if i == 1 else overtakes >= int(_data.gameplay["challenge_overtake_target"]))
		if reached and not _challenge_paid[i]:
			_challenge_paid[i] = 1
			_award(int(_data.gameplay["challenge_reward"]), ["КОЛЛЕКЦИОНЕР", "МАСТЕР ДРИФТА", "ПРОРЫВ"][i], _player.global_position, Color("#deb4ff"), &"challenge")


func challenge_status() -> String:
	return "МОНЕТЫ %d/%d   ДРИФТ %d/%d   ОБГОНЫ %d/%d" % [
		mini(coins_collected, int(_data.gameplay["challenge_coin_target"])), int(_data.gameplay["challenge_coin_target"]),
		mini(int(drift_score + drift_chain), int(_data.gameplay["challenge_drift_target"])), int(_data.gameplay["challenge_drift_target"]),
		mini(overtakes, int(_data.gameplay["challenge_overtake_target"])), int(_data.gameplay["challenge_overtake_target"])]


func activity_status() -> String:
	if _message_time > 0.0:
		return _message
	if _zone_active >= 0:
		return "ДРИФТ-СЕКТОР  %d / %d" % [int(_zone_points), int(_data.gameplay["drift_zone_target"])]
	return "РАДАРЫ · ДРИФТ-СЕКТОРЫ · НИТРО-КОЛЬЦА   |   БОНУС %d CR" % activity_credits


func bank_drift() -> void:
	drift_score += drift_chain
	drift_chain = 0.0


func complete_lap() -> void:
	if _clean:
		clean_laps += 1
	_clean = true
	_speed_mask = 0
	_ring_mask = 0
	_zone_mask = 0
	_zone_active = -1
	_zone_points = 0.0
	for ring: MeshInstance3D in _rings:
		ring.visible = true


func mark_dirty() -> void:
	_clean = false
	drift_chain = 0.0
	_zone_points = 0.0
	_clean_run = _clean_stage * 20.0
	_air_seconds = 0


func _collision(body: Node) -> void:
	if _race.phase == &"Running" and body is CollisionObject3D and (body as CollisionObject3D).collision_layer & CarController.layer_mask("Road") == 0:
		mark_dirty()


func _kill_body(body: Node3D) -> void:
	if body is CarController:
		(body as CarController).request_respawn()


func reward_breakdown(place: int, difficulty_multiplier: float, track_multiplier: float) -> Dictionary:
	bank_drift()
	var placement: int = roundi(int(_data.economy["place_rewards"][clampi(place - 1, 0, 5)]) * difficulty_multiplier * track_multiplier)
	var drift: int = mini(int(drift_score / float(_data.economy["drift_points_per_credit"])), int(_data.economy["drift_reward_cap"]))
	if _race.variant == "Precision":
		drift *= 2
	var clean: int = clean_laps * int(_data.economy["clean_lap_reward"])
	return {"placement": placement, "coins": coins, "drift": drift, "clean": clean, "activities": activity_credits,
		"total": placement + coins + drift + clean + activity_credits}
