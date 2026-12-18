class_name RaceAI
extends Node

var car: CarController
var track: TrackBuilder
var enabled: bool = false
var target_speed: float = 0.0
var recovery_count: int = 0
var _settings: Dictionary
var _skill: float
var _vmax: float
var _grip: float
var _wheelbase: float
var _physics: Dictionary
var _hint: float = -1.0
var _lane: float = 0.0
var _desired_lane: float = 0.0
var _preferred_lane: float = 0.0
var _decision: float = 0.0
var _stuck: float = 0.0
var _reverse: float = 0.0
var _integral: float = 0.0
var _last_error: float = 0.0
var _queries: Array[PhysicsRayQueryParameters3D] = []
var _clearances := PackedFloat32Array([0, 0, 0, 0, 0])
var _offsets := PackedFloat32Array([0, 0, 0, 0, 0])


func configure(vehicle: CarController, route: TrackBuilder, difficulty: Dictionary,
		data: GameData, index: int, speed_cap_kph: float = 0.0) -> void:
	car = vehicle
	track = route
	_settings = data.ai
	_physics = data.physics
	_skill = float(difficulty["skill"])
	var definition: Dictionary = data.car_definition(car.car_id)
	_vmax = float(definition["max_speed_kph"]) / 3.6 * float(difficulty["speed_multiplier"])
	if speed_cap_kph > 0.0:
		_vmax = minf(_vmax, speed_cap_kph / 3.6 * float(difficulty["speed_multiplier"]))
	_grip = float(definition["grip"]) * float(data.physics["handling"]["tire_mu_scale"])
	_wheelbase = float(definition["body"]["length"]) * float(data.physics["handling"]["wheelbase_ratio"])
	var lane_limit: float = track.width_m * 0.5 - 1.7
	for i: int in 5:
		_offsets[i] = lerpf(-lane_limit, lane_limit, i / 4.0)
		var query := PhysicsRayQueryParameters3D.new()
		query.exclude = [car.get_rid()]
		query.collision_mask = CarController.layer_mask("Vehicle") | CarController.layer_mask("Barrier")
		_queries.append(query)
	_preferred_lane = _offsets[(index * 2 + 1) % 5] * 0.65
	reset()


func reset() -> void:
	enabled = false
	_hint = -1.0
	_lane = _preferred_lane
	_desired_lane = _lane
	_decision = 0.0
	_stuck = 0.0
	_reverse = 0.0
	_integral = 0.0
	_last_error = 0.0
	recovery_count = 0


func recovered() -> void:
	_hint = -1.0
	_stuck = 0.0
	_reverse = 0.0
	_integral = 0.0
	_last_error = 0.0


func _physics_process(dt: float) -> void:
	if not enabled or not is_instance_valid(car) or not car.driving_enabled:
		return
	var speed: float = car.linear_velocity.length()
	_hint = track.project_distance(car.global_position, _hint)
	_stuck = _stuck + dt if speed < float(_settings["stuck_speed_mps"]) else 0.0
	if _reverse > 0.0:
		_reverse -= dt
		car.set_driver_input(-0.5 if _lane >= 0.0 else 0.5, 0.0, 1.0)
		if _reverse <= 0.0:
			recovery_count += 1
			car.request_respawn()
			_stuck = 0.0
		return
	if _stuck >= float(_settings["stuck_seconds"]):
		_reverse = float(_settings["reverse_seconds"])
		_stuck = 0.0
		return
	var lookahead: float = clampf(speed * float(_settings["lookahead_factor"]),
		float(_settings["lookahead_min_m"]), float(_settings["lookahead_max_m"]))
	_decision -= dt
	if _decision <= 0.0:
		_decision = 0.25
		_choose_lane(speed, lookahead)
	_lane = move_toward(_lane, _desired_lane, dt * 1.5)
	var target: Vector3 = track.pose_at(_hint + lookahead, _lane, 0.7).origin
	var local_target: Vector3 = car.global_transform.affine_inverse() * target
	var curvature: float = 2.0 * local_target.x / maxf(local_target.x * local_target.x + local_target.z * local_target.z, 1.0)
	var steer_angle: float = atan(_wheelbase * curvature)
	var steer_limit: float = deg_to_rad(lerpf(float(_physics["steer_low_deg"]), float(_physics["steer_high_deg"]),
		clampf(speed * 3.6 / float(_physics["steer_high_speed_kph"]), 0.0, 1.0)))
	var steer: float = clampf(steer_angle / steer_limit * 1.35, -1.0, 1.0)
	# Physics-derived corner speed, including braking distance to future corners.
	var a_lat: float = 9.81 * _grip * lerpf(0.43, 0.62, _skill)
	target_speed = _vmax
	for preview: int in 8:
		var ahead: float = preview * 12.0
		var d: float = _hint + ahead
		var angle: float = track.forward_at(d - 6.0).angle_to(track.forward_at(d + 6.0))
		var radius: float = 12.0 / maxf(angle, 0.0001)
		var corner_speed: float = sqrt(a_lat * radius)
		target_speed = minf(target_speed, sqrt(corner_speed * corner_speed + 2.0 * 7.0 * maxf(ahead - 8.0, 0.0)))
	var center: Transform3D = track.pose_at(_hint, 0.0, 0.0)
	var lateral: float = absf((car.global_position - center.origin).dot(center.basis.x))
	if lateral > track.width_m * 0.5 - 1.0:
		target_speed = minf(target_speed, 12.0)
	if local_target.z > 0.0:
		target_speed = minf(target_speed, 7.0)
	var front: float = _front_clearance()
	if front < 14.0:
		target_speed = minf(target_speed, maxf(3.0, front * 1.3))
	var error: float = target_speed - speed
	_integral = clampf(_integral + error * dt, -3.0, 3.0)
	var derivative: float = (error - _last_error) / dt
	_last_error = error
	var output: float = error * 0.36 + _integral * 0.025 + derivative * 0.015
	car.set_driver_input(steer, clampf(output, 0.0, 1.0), clampf(-output, 0.0, 1.0))


func _choose_lane(speed: float, lookahead: float) -> void:
	var space: PhysicsDirectSpaceState3D = car.get_world_3d().direct_space_state
	var center: Transform3D = track.pose_at(_hint, 0.0, 0.75)
	var best_score: float = -INF
	for i: int in 5:
		var query: PhysicsRayQueryParameters3D = _queries[i]
		query.from = center.origin + center.basis.x * _offsets[i]
		query.to = track.pose_at(_hint + maxf(lookahead, speed * 1.1 + 10.0), _offsets[i], 0.75).origin
		var hit: Dictionary = space.intersect_ray(query)
		_clearances[i] = query.from.distance_to(hit["position"]) if not hit.is_empty() else 100.0
		var score: float = minf(_clearances[i], 35.0) - absf(_offsets[i] - _lane) * 1.2 - absf(_offsets[i] - _preferred_lane) * 0.35
		if score > best_score:
			best_score = score
			_desired_lane = _offsets[i]


func _front_clearance() -> float:
	var closest: int = 0
	for i: int in 5:
		if absf(_offsets[i] - _lane) < absf(_offsets[closest] - _lane):
			closest = i
	return _clearances[closest]
