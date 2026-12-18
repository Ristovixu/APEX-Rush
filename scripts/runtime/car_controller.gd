class_name CarController
extends RigidBody3D

signal respawned(penalty_seconds: float)

@export_enum("Vesper", "Kestrel", "Vortex", "Meridian", "Raptor") var car_id: String = "Vesper"
@export_enum("Cyan", "Magenta", "Orange", "Lime", "Violet", "Blue", "White", "Graphite") var color_id: String = "Cyan"

var speed_kph: float = 0.0
var rpm: float = 900.0
var gear: int = 1
var nitro_amount: float = 100.0
var nitro_active: bool = false
var drifting: bool = false
var slip: float = 0.0
var grounded_wheels: int = 0
var surface: StringName = &"Asphalt"
var traction_multiplier: float = 1.0
var tc_enabled: bool = true
var abs_enabled: bool = true
var driving_enabled: bool = true
var slipstream_active: bool = false
var boost_pad_seconds: float = 0.0
var oil_seconds: float = 0.0

var _data: GameData
var _definition: Dictionary
var _physics: Dictionary
var _handling: Dictionary
var _nitro: Dictionary
var _visual: ProceduralCar
var _queries: Array[PhysicsRayQueryParameters3D] = []
var _lengths := PackedFloat32Array([0.35, 0.35, 0.35, 0.35])
var _mounts: PackedVector3Array
var _gears: Array
var _steer: float = 0.0
var _throttle: float = 0.0
var _brake: float = 0.0
var _handbrake: bool = false
var _boost: bool = false
var _steer_angle: float = 0.0
var _signed_speed: float = 0.0
var _max_speed: float
var _drive_force: float
var _radius: float
var _shift_cooldown: float = 0.0
var _upside_seconds: float = 0.0
var _spawn: Transform3D
var _respawn_requested: bool = false
var _reverse: bool = false
var _nitro_locked: bool = false
var _root: Node


func _ready() -> void:
	_data = load("res://resources/game_data.tres")
	_root = get_node_or_null("/root/GameRoot")
	var upgrades: Dictionary = {}
	if is_in_group("Player") and _root != null:
		var garage: GameData.GarageState = _root.garage_snapshot()
		car_id = str(garage.get_value(&"selected_car", "Vesper"))
		var owned: Dictionary = garage.get_value(&"cars", {})[car_id]
		color_id = str(owned["color"])
		upgrades = owned["upgrades"]
	_definition = _data.car_definition(car_id)
	_physics = _data.physics
	_handling = _physics["handling"]
	_nitro = _data.nitro.duplicate()
	_definition["grip"] *= 1.0 + int(upgrades.get("Tires", 0)) * float(_data.economy["tire_gain_per_level"])
	_nitro["consumption_per_second"] /= 1.0 + int(upgrades.get("Nitro", 0)) * float(_data.economy["nitro_gain_per_level"])
	_gears = _physics["gears"]
	_radius = float(_handling["wheel_radius_m"])
	mass = float(_definition["mass_kg"])
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, float(_physics["center_of_mass_y"]), 0)
	continuous_cd = true
	can_sleep = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = float(_handling["linear_damping"])
	angular_damp = float(_handling["angular_damping"])
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	collision_layer = layer_mask("Vehicle")
	collision_mask = layer_mask("Road") | layer_mask("Vehicle") | layer_mask("Barrier")
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.15
	physics_material_override.bounce = 0.0
	_visual = get_node_or_null("Visual") as ProceduralCar
	if is_in_group("Player") and _visual != null and _visual.car_id != car_id:
		_visual.name = "PreviousVisual"
		_visual.visible = false
		_visual.queue_free()
		_visual = null
	if _visual == null:
		_visual = ProceduralCar.new()
		_visual.name = "Visual"
		_visual.car_id = car_id
		_visual.color_id = color_id
		_visual.build(_data)
		add_child(_visual)
	_visual.set_color(color_id)
	_mounts = _visual.wheel_mounts
	if get_node_or_null("BodyShape") == null:
		var shape := CollisionShape3D.new()
		shape.name = "BodyShape"
		var box := BoxShape3D.new()
		var body: Dictionary = _definition["body"]
		box.size = Vector3(float(body["width"]) * 0.90, float(body["height"]) * 0.48,
			float(body["length"]) * 0.9)
		shape.shape = box
		shape.position.y = float(body["height"]) * 0.18
		add_child(shape)
	var mask: int = layer_mask("Road") | layer_mask("Barrier") | layer_mask("Decoration")
	for index: int in 4:
		var query := PhysicsRayQueryParameters3D.new()
		query.collision_mask = mask
		query.exclude = [get_rid()]
		_queries.append(query)
	_spawn = global_transform
	nitro_amount = float(_nitro["capacity"])
	_max_speed = float(_definition["max_speed_kph"]) / 3.6
	_drive_force = mass * (100.0 / 3.6) / float(_definition["zero_to_hundred"])
	var engine_gain: float = 1.0 + int(upgrades.get("Engine", 0)) * float(_data.economy["engine_gain_per_level"])
	_drive_force *= engine_gain
	_max_speed *= 1.0 + (engine_gain - 1.0) * 0.35
	if _root != null:
		_root.SettingsChanged.connect(_apply_settings)
		_apply_settings(_root.settings_snapshot())


static func layer_mask(layer_name: String) -> int:
	for index: int in range(1, 33):
		if ProjectSettings.get_setting("layer_names/3d_physics/layer_%d" % index, "") == layer_name:
			return 1 << (index - 1)
	return 0


func set_driver_input(steer: float, throttle: float, brake: float,
		handbrake: bool = false, boost: bool = false) -> void:
	if not driving_enabled:
		steer = 0.0
		throttle = 0.0
		brake = 0.0
		handbrake = false
		boost = false
	_steer = clampf(steer, -1.0, 1.0)
	_throttle = clampf(throttle, 0.0, 1.0)
	_brake = clampf(brake, 0.0, 1.0)
	_handbrake = handbrake
	_boost = boost


func set_respawn_transform(at: Transform3D) -> void:
	_spawn = at.orthonormalized()


func request_respawn() -> void:
	if driving_enabled and not freeze:
		_respawn_requested = true


func reset_for_race(at: Transform3D) -> void:
	# Grid reset is not a recovery and must not emit a penalty.
	driving_enabled = false
	freeze = true
	global_transform = at
	set_respawn_transform(at)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_respawn_requested = false
	_upside_seconds = 0.0
	_steer_angle = 0.0
	_signed_speed = 0.0
	_shift_cooldown = 0.0
	_reverse = false
	_nitro_locked = false
	traction_multiplier = 1.0
	slipstream_active = false
	boost_pad_seconds = 0.0
	oil_seconds = 0.0
	gear = 1
	speed_kph = 0.0
	rpm = float(_physics["idle_rpm"])
	nitro_amount = float(_nitro["capacity"])
	nitro_active = false
	drifting = false
	slip = 0.0
	set_driver_input(0.0, 0.0, 0.0)
	reset_physics_interpolation()


func add_nitro(amount: float) -> void:
	nitro_amount = clampf(nitro_amount + amount, 0.0, float(_nitro["capacity"]))


func telemetry_snapshot() -> GameData.HudState:
	return GameData.HudState.new(speed_kph, rpm, gear, nitro_amount, nitro_active,
		drifting, slip, grounded_wheels, surface)


func _apply_settings(settings: GameData.SettingsData) -> void:
	tc_enabled = bool(settings.get_value(&"tc", true))
	abs_enabled = bool(settings.get_value(&"abs", true))


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _data == null:
		return
	var dt: float = state.step
	boost_pad_seconds = maxf(0.0, boost_pad_seconds - dt)
	oil_seconds = maxf(0.0, oil_seconds - dt)
	if _respawn_requested or state.transform.origin.y < float(_handling["fall_reset_y"]):
		_reset_body(state)
	var basis: Basis = state.transform.basis.orthonormalized()
	var up: Vector3 = basis.y
	var forward: Vector3 = -basis.z
	_signed_speed = state.linear_velocity.dot(forward)
	speed_kph = state.linear_velocity.length() * 3.6
	var speed: float = absf(_signed_speed)
	_upside_seconds = _upside_seconds + dt if up.dot(Vector3.UP) < 0.15 else 0.0
	if _upside_seconds >= float(_physics["anti_rollover_seconds"]):
		_reset_body(state)
		return
	var steer_max: float = deg_to_rad(lerpf(float(_physics["steer_low_deg"]),
		float(_physics["steer_high_deg"]), clampf(speed_kph / float(_physics["steer_high_speed_kph"]), 0.0, 1.0)))
	_steer_angle = move_toward(_steer_angle, _steer * steer_max,
		float(_handling["steering_rate_rad_s"]) * dt)
	_update_engine(speed, dt)
	_update_nitro(dt)
	var drive: float = _longitudinal_drive(speed)
	grounded_wheels = 0
	slip = 0.0
	var space: PhysicsDirectSpaceState3D = state.get_space_state()
	var origin: Vector3 = state.transform.origin
	# Godot raycasts return a hit Dictionary; query objects and excludes are reused.
	for index: int in 4:
		var mount: Vector3 = state.transform * _mounts[index]
		var query: PhysicsRayQueryParameters3D = _queries[index]
		query.from = mount
		query.to = mount - up * (float(_physics["rest_m"]) + float(_physics["travel_m"]) + _radius)
		var hit: Dictionary = space.intersect_ray(query)
		_lengths[index] = float(_physics["rest_m"]) + float(_physics["travel_m"])
		if hit.is_empty():
			continue
		var normal: Vector3 = hit["normal"]
		if normal.dot(up) < 0.25:
			continue
		var point: Vector3 = hit["position"]
		var length: float = clampf(mount.distance_to(point) - _radius,
			float(_physics["rest_m"]) - float(_physics["travel_m"]), _lengths[index])
		_lengths[index] = length
		var offset: Vector3 = point - origin
		var point_velocity: Vector3 = state.linear_velocity + state.angular_velocity.cross(
			offset - basis * center_of_mass)
		var compression: float = float(_physics["rest_m"]) - length
		var load_force: float = maxf(0.0, compression * float(_physics["spring"])
			- point_velocity.dot(up) * float(_physics["damper"]))
		load_force = minf(load_force, mass * float(_handling["suspension_max_g"]) * 9.81)
		state.apply_force(up * load_force, mount - origin)
		grounded_wheels += 1
		var collider: Object = hit["collider"]
		var surface_id: StringName = StringName(collider.get_meta("surface", "Asphalt"))
		if oil_seconds > 0.0:
			surface_id = &"Oil"
		surface = surface_id
		var wheel_forward: Vector3 = forward.rotated(up, -_steer_angle if index < 2 else 0.0)
		wheel_forward = wheel_forward.slide(normal).normalized()
		var wheel_right: Vector3 = wheel_forward.cross(normal).normalized()
		var lateral_speed: float = point_velocity.dot(wheel_right)
		var longitudinal_speed: float = point_velocity.dot(wheel_forward)
		var ratio: float = absf(lateral_speed) / maxf(absf(longitudinal_speed), float(_handling["slip_speed_floor"]))
		slip = maxf(slip, ratio)
		var mu: float = float(_definition["grip"]) * float(_handling["tire_mu_scale"])
		mu *= float(_physics["surfaces"].get(String(surface_id), 1.0))
		if index >= 2 and _handbrake:
			mu *= float(_physics["handbrake_rear_grip"])
		var max_friction: float = load_force * mu
		var driven: bool = _definition["drive"] == "AWD" or (
			_definition["drive"] == "FWD" and index < 2) or (_definition["drive"] == "RWD" and index >= 2)
		var longitudinal_force: float = drive / (4.0 if _definition["drive"] == "AWD" else 2.0) if driven else 0.0
		var braking: float = _brake if not _reverse else _throttle
		if _handbrake and index >= 2:
			braking = 1.0
		var brake_force: float = minf(braking * mass * float(_handling["brake_accel"]) * 0.25,
			absf(longitudinal_speed) * mass * 0.25 / dt)
		longitudinal_force -= signf(longitudinal_speed) * brake_force
		if _throttle < 0.01 and not _reverse:
			longitudinal_force -= signf(longitudinal_speed) * minf(
				float(_handling["engine_brake_accel"]) * mass * 0.25,
				absf(longitudinal_speed) * mass * 0.25 / dt)
		var lateral_scale: float = 1.0
		if not abs_enabled and brake_force > max_friction:
			lateral_scale *= float(_handling["locked_wheel_grip"])
		if not tc_enabled and driven and absf(longitudinal_force) > max_friction and braking < 0.01:
			lateral_scale *= float(_handling["wheelspin_grip"])
		var peak: float = float(_physics["peak_slip"])
		var grip_curve: float = minf(ratio / peak, 1.0)
		if ratio > peak:
			grip_curve *= lerpf(1.0, float(_physics["grip_falloff"]), clampf((ratio - peak) / (1.0 - peak), 0.0, 1.0))
		var lateral_force: float = -signf(lateral_speed) * max_friction * grip_curve * lateral_scale
		# Limit both axes together rather than creating extra traction while steering.
		var tire_force := Vector2(lateral_force, longitudinal_force).limit_length(max_friction)
		state.apply_force(wheel_right * tire_force.x + wheel_forward * tire_force.y, offset)
	drifting = grounded_wheels >= 2 and speed >= float(_handling["drift_min_speed_mps"]) and (
		slip > float(_handling["drift_min_slip"]) and slip < float(_handling["drift_max_slip"]))
	if grounded_wheels > 0:
		state.apply_central_force(-up * float(_physics["downforce_k"]) * speed * speed)
		var horizontal: Vector3 = state.linear_velocity.slide(Vector3.UP)
		state.apply_central_force(-horizontal * horizontal.length() * float(_handling["aero_drag"]))
		state.apply_central_force(-horizontal * float(_handling["rolling_drag"]))
	_visual.update_wheels(_lengths, _steer_angle, _signed_speed, _brake > 0.01 or _handbrake, dt)


func _update_engine(speed: float, dt: float) -> void:
	_shift_cooldown = maxf(0.0, _shift_cooldown - dt)
	_reverse = _brake > 0.01 and _throttle < 0.01 and (_signed_speed < 0.6 or _reverse)
	if _throttle > 0.01 and _signed_speed > -0.6:
		_reverse = false
	if _reverse:
		gear = -1
	else:
		gear = maxi(gear, 1)
	var ratio: float = float(_gears[clampi(gear - 1, 0, _gears.size() - 1)])
	var wheel_rpm: float = speed / (TAU * _radius) * 60.0
	rpm = clampf(wheel_rpm * ratio * float(_physics["final_drive"]),
		float(_physics["idle_rpm"]), float(_physics["max_rpm"]))
	if gear > 0 and _shift_cooldown <= 0.0:
		if rpm >= float(_physics["shift_up_rpm"]) and gear < _gears.size():
			gear += 1
			_shift_cooldown = float(_handling["shift_seconds"])
		elif rpm < float(_physics["shift_down_rpm"]) and gear > 1:
			gear -= 1
			_shift_cooldown = float(_handling["shift_seconds"])


func _longitudinal_drive(speed: float) -> float:
	if _reverse:
		return -_brake * mass * float(_handling["reverse_accel"]) * clampf(
			1.0 - speed / (float(_handling["reverse_max_kph"]) / 3.6), 0.0, 1.0)
	if _signed_speed < -0.6:
		return _throttle * mass * float(_handling["brake_accel"])
	var ratio: float = float(_gears[clampi(gear - 1, 0, _gears.size() - 1)])
	var rpm_fraction: float = rpm / float(_physics["max_rpm"])
	var torque_curve: float = lerpf(float(_handling["torque_low"]), 1.0, clampf(rpm_fraction / 0.65, 0.0, 1.0))
	if rpm_fraction > 0.65:
		torque_curve = lerpf(1.0, float(_handling["torque_high"]), (rpm_fraction - 0.65) / 0.35)
	var limit: float = _max_speed * (1.0 + float(_nitro["speed_bonus"]) if nitro_active or boost_pad_seconds > 0.0 else 1.0)
	var governor: float = clampf((limit - speed) / (limit * float(_handling["governor_band"])), 0.0, 1.0)
	var force: float = _drive_force * ratio / float(_handling["torque_reference_ratio"]) * torque_curve
	force *= _throttle * governor * clampf(traction_multiplier, 0.88, 1.10)
	if nitro_active:
		force *= 1.0 + float(_nitro["traction_bonus"])
	if boost_pad_seconds > 0.0:
		force *= 1.45
	if slipstream_active:
		force *= 1.08
	return force


func _update_nitro(dt: float) -> void:
	if not _boost:
		_nitro_locked = false
	nitro_active = _boost and not _nitro_locked and _throttle > 0.05 and not _reverse and nitro_amount > 0.0
	if nitro_active:
		nitro_amount = maxf(0.0, nitro_amount - float(_nitro["consumption_per_second"]) * dt)
		if nitro_amount <= 0.0:
			_nitro_locked = true
	else:
		add_nitro(float(_nitro["passive_gain_per_second"]) * dt)
	if drifting:
		add_nitro(float(_nitro["drift_gain_per_second"]) * dt)
	if slipstream_active:
		add_nitro(float(_nitro["slipstream_gain_per_second"]) * dt)


func _reset_body(state: PhysicsDirectBodyState3D) -> void:
	state.transform = _spawn
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO
	_respawn_requested = false
	_upside_seconds = 0.0
	_steer_angle = 0.0
	gear = 1
	_reverse = false
	reset_physics_interpolation()
	respawned.emit(float(_physics["respawn_penalty_seconds"]))


func _exit_tree() -> void:
	if is_instance_valid(_root) and _root.SettingsChanged.is_connected(_apply_settings):
		_root.SettingsChanged.disconnect(_apply_settings)
