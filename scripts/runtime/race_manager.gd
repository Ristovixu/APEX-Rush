class_name RaceManager
extends Node

signal progress_changed(state: GameData.LoadingState)
signal state_changed(state: GameData.RaceState)
signal finished(result: GameData.RaceResult)
signal player_respawned(penalty: float)

class Driver:
	extends RefCounted
	var car: CarController
	var ai: RaceAI
	var index: int
	var grid: Transform3D
	var respawn: Transform3D
	var previous: Vector3
	var hint: float = -1.0
	var next_gate: int = 0
	var started: bool = false
	var completed_laps: int = 0
	var progress: float = -100.0
	var confirmed: float = 0.0
	var penalty: float = 0.0
	var lap_penalty: float = 0.0
	var lap_start: float = 0.0
	var best_lap: float = INF
	var done: bool = false
	var finish_time: float = 0.0
	var callback: Callable

var track: TrackBuilder
var drivers: Array[Driver] = []
var phase: StringName = &"Preparing"
var elapsed: float = 0.0
var countdown: float = 3.0
var _data: GameData
var _difficulty: Dictionary
var _player: Driver
var _ranking: Array[Driver] = []
var _publish: float = 0.0
var _paused_from: StringName
var _wrong_seconds: float = 0.0
var _snapshot := GameData.RaceState.new()
var _result := GameData.RaceResult.new()
var world: GameplayWorld
var effects: RaceEffects
var _track_multiplier: float = 1.0
var _map := PackedVector2Array()
var _map_cars := PackedVector2Array()
var _record: float = 0.0
var _last_tick: int = -1
var _track_revision: int = 1
var variant: String = "Classic"
var _root: Node


func _ready() -> void:
	process_physics_priority = -10
	set_physics_process(false)


func prepare(track_id: String, difficulty_id: String, variant_id: String = "Classic") -> void:
	variant = variant_id
	_data = load("res://resources/game_data.tres")
	_root = get_node("/root/GameRoot")
	_record = float(_root.record_snapshot(track_id).get("best_lap", 0.0))
	var definition: Dictionary
	for candidate: Dictionary in _data.tracks:
		if candidate["id"] == track_id:
			definition = candidate
	for candidate: Dictionary in _data.difficulties:
		if candidate["id"] == difficulty_id:
			_difficulty = candidate
	track = get_node("../TrackBuilder") as TrackBuilder
	var scene_path: String = str(definition.get("scene", ""))
	if ResourceLoader.exists(scene_path):
		var parent: Node = track.get_parent()
		parent.remove_child(track)
		track.queue_free()
		track = (load(scene_path) as PackedScene).instantiate() as TrackBuilder
		track.name = "TrackBuilder"
		parent.add_child(track)
	track.build_progress.connect(_on_track_progress)
	await track.build(definition)
	_track_revision = int(definition.get("revision", 1))
	_track_multiplier = float(definition["reward_multiplier"])
	_map = track.minimap_points()
	_map_cars.resize(6)
	track.build_progress.disconnect(_on_track_progress)
	var player: CarController = get_node("../Player") as CarController
	player.driving_enabled = false
	player.freeze = true
	for i: int in 6:
		var d := Driver.new()
		d.index = i
		d.grid = track.pose_at(TrackBuilder.START_M - (i + 1) * float(_data.physics["grid_spacing_m"]),
			(-1.0 if i % 2 == 0 else 1.0) * track.width_m * 0.22)
		if i == 5:
			d.car = player
			_player = d
		else:
			var car_scene: String = GameData.CAR_IDS[i % GameData.CAR_IDS.size()].to_snake_case()
			d.car = (load("res://scenes/cars/%s.tscn" % car_scene) as PackedScene).instantiate() as CarController
			d.car.name = "Opponent%d" % (i + 1)
			d.car.color_id = GameData.COLOR_IDS[i + 1]
			d.car.driving_enabled = false
			d.car.freeze = true
			d.car.transform = d.grid
			d.car.add_to_group("AICar")
			get_parent().add_child(d.car)
			d.ai = RaceAI.new()
			d.ai.name = "Driver"
			d.car.add_child(d.ai)
			d.ai.configure(d.car, track, _difficulty, _data, i, player._max_speed * 3.6)
		d.callback = _on_respawn.bind(d)
		d.car.respawned.connect(d.callback)
		drivers.append(d)
		_ranking.append(d)
		progress_changed.emit(GameData.LoadingState.new(0.82 + (i + 1) * 0.025, "Стартовая решётка %d/6" % (i + 1)))
		await get_tree().process_frame
	world = GameplayWorld.new()
	world.name = "GameplayWorld"
	get_parent().add_child(world)
	world.configure(self, _data)
	effects = RaceEffects.new()
	effects.name = "RaceEffects"
	get_parent().add_child(effects)
	effects.configure(self, _data)
	progress_changed.emit(GameData.LoadingState.new(0.99, "Подготовка физики"))
	await get_tree().physics_frame
	restart()


func _on_track_progress(value: float, message: String) -> void:
	progress_changed.emit(GameData.LoadingState.new(0.25 + value * 0.57, message))


func restart() -> void:
	elapsed = 0.0
	countdown = 3.0
	_wrong_seconds = 0.0
	_publish = 0.0
	_last_tick = -1
	_result = GameData.RaceResult.new()
	for d: Driver in drivers:
		d.car.visible = true
		d.car.collision_layer = CarController.layer_mask("Vehicle")
		d.car.collision_mask = CarController.layer_mask("Road") | CarController.layer_mask("Vehicle") | CarController.layer_mask("Barrier")
		d.car.reset_for_race(d.grid)
		d.respawn = d.grid
		d.previous = d.grid.origin
		d.hint = -1.0
		d.next_gate = 0
		d.started = false
		d.completed_laps = 0
		d.progress = -(d.index + 1) * float(_data.physics["grid_spacing_m"])
		d.confirmed = 0.0
		d.penalty = 0.0
		d.lap_penalty = 0.0
		d.lap_start = 0.0
		d.best_lap = INF
		d.done = false
		d.finish_time = 0.0
		if d.ai != null:
			d.ai.reset()
	if world != null:
		world.restart()
	if effects != null:
		effects.restart()
	phase = &"Countdown"
	set_physics_process(true)
	_emit_state()


func set_paused(paused_now: bool) -> void:
	if paused_now and phase in [&"Countdown", &"Running"]:
		_paused_from = phase
		phase = &"Paused"
	elif not paused_now and phase == &"Paused":
		phase = _paused_from
	_emit_state()


func snapshot() -> GameData.RaceState:
	return _snapshot


func result_snapshot() -> GameData.RaceResult:
	return _result


func _physics_process(dt: float) -> void:
	if phase == &"Countdown":
		countdown = maxf(0.0, countdown - dt)
		var tick: int = ceili(countdown)
		if tick != _last_tick:
			_last_tick = tick
			_root.play_cue(&"countdown" if tick > 0 else &"confirm")
		if countdown <= 0.0:
			phase = &"Running"
			for d: Driver in drivers:
				d.car.driving_enabled = true
				d.car.freeze = false
				if d.ai != null:
					d.ai.enabled = true
			_emit_state()
	elif phase == &"Running":
		elapsed += dt
		for d: Driver in drivers:
			if d.done:
				continue
			_advance(d)
			if phase == &"Finished":
				break
		if phase == &"Running":
			var forward: Vector3 = track.forward_at(_player.hint)
			var wrong: bool = _player.car.linear_velocity.dot(forward) < -2.0 or (
				(-_player.car.global_basis.z).dot(forward) < -0.25 and _player.car.speed_kph > 8.0)
			_wrong_seconds = _wrong_seconds + dt if wrong else 0.0
			_apply_rubber_band()
	_publish += dt
	if _publish >= 0.1:
		_publish = 0.0
		_emit_state()


func _advance(d: Driver) -> void:
	var current: Vector3 = d.car.global_position
	d.hint = track.project_distance(current, d.hint)
	if track.crossed_gate(d.next_gate, d.previous, current):
		_confirm_gate(d)
	d.previous = current
	if d.done:
		return
	var relative: float = d.hint - TrackBuilder.START_M
	if track.closed and relative < 0.0 and d.started:
		relative += track.length_m
	var upper: float = track.gate_distances[d.next_gate]
	if d.started and d.next_gate == 0:
		upper = track.length_m
	var offset: float = d.completed_laps * track.length_m if track.closed else 0.0
	d.progress = offset + clampf(relative, d.confirmed if d.started else -64.0, upper)


func _confirm_gate(d: Driver) -> void:
	var gate: int = d.next_gate
	if not d.started:
		d.started = true
		d.lap_start = elapsed
	elif (track.closed and gate == 0) or (not track.closed and gate == track.gates.size() - 1):
		var lap_time: float = elapsed - d.lap_start + d.lap_penalty
		d.best_lap = minf(d.best_lap, lap_time)
		if d == _player and world != null:
			world.complete_lap()
		d.completed_laps += 1
		d.lap_start = elapsed
		d.lap_penalty = 0.0
		if d.completed_laps >= track.laps:
			d.done = true
			d.finish_time = elapsed + d.penalty
			d.progress = track.length_m * track.laps if track.closed else track.gate_distances[-1]
			if d == _player:
				_finish_race()
			else:
				# A finished, parked bot must not obstruct the racing line.
				d.car.driving_enabled = false
				d.car.freeze = true
				d.car.visible = false
				d.car.collision_layer = 0
				d.car.collision_mask = 0
				d.ai.enabled = false
			return
	d.confirmed = track.gate_distances[gate]
	d.next_gate = (gate + 1) % track.gates.size()
	d.respawn = track.pose_at(TrackBuilder.START_M + d.confirmed + 3.0,
		(-1.0 if d.index % 2 == 0 else 1.0) * track.width_m * 0.18)
	d.car.set_respawn_transform(d.respawn)


func _on_respawn(penalty: float, d: Driver) -> void:
	if phase != &"Running" or d.done:
		return
	d.penalty += penalty
	d.lap_penalty += penalty
	d.previous = d.respawn.origin
	d.hint = track.project_distance(d.respawn.origin)
	if d.ai != null:
		d.ai.recovered()
	if d == _player:
		if world != null:
			world.mark_dirty()
		player_respawned.emit(penalty)
	_emit_state()


func _apply_rubber_band() -> void:
	for d: Driver in drivers:
		if d.ai == null or d.done:
			continue
		var gap: float = _player.progress - d.progress
		d.car.traction_multiplier = rubber_band_for_gap(gap, _data.ai)


static func rubber_band_for_gap(gap: float, settings: Dictionary) -> float:
	if absf(gap) <= float(settings["rubber_band_gap_m"]):
		return 1.0
	return float(settings["rubber_band_max"]) if gap > 0.0 else float(settings["rubber_band_min"])


func _rank_before(a: Driver, b: Driver) -> bool:
	if a.done != b.done:
		return a.done
	if a.done:
		return a.finish_time < b.finish_time
	if not is_equal_approx(a.progress, b.progress):
		return a.progress > b.progress
	return a.index < b.index


func _emit_state() -> void:
	if _player == null:
		return
	_ranking.sort_custom(_rank_before)
	for i: int in drivers.size():
		_map_cars[i] = track.minimap_position(drivers[i].car.global_position)
	_snapshot = GameData.RaceState.new({
		"phase": phase, "track": track.track_id, "difficulty": _difficulty["id"],
		"countdown": ceili(countdown), "go": phase == &"Running" and elapsed < 1.0,
		"place": _ranking.find(_player) + 1, "total": drivers.size(),
		"lap": mini(_player.completed_laps + 1, track.laps), "laps": track.laps,
		"time": elapsed + _player.penalty, "lap_time": elapsed - _player.lap_start + _player.lap_penalty,
		"best_lap": minf(_player.best_lap, _record) if _record > 0.0 else (_player.best_lap if is_finite(_player.best_lap) else 0.0),
		"penalty": _player.penalty, "wrong_way": _wrong_seconds > 0.6,
		"checkpoint": _player.next_gate, "checkpoints": track.gates.size(),
		"progress": _player.progress, "map": _map, "map_cars": _map_cars,
		"coins": world.coins if world != null else 0,
		"drift_score": int(world.drift_score) if world != null else 0,
		"drift_chain": int(world.drift_chain) if world != null else 0,
		"slipstream": _player.car.slipstream_active,
		"activity": world.activity_status() if world != null else "", "variant": variant,
		"challenge": world.challenge_status() if world != null else "",
		"distance_left": maxf(0, track.length_m * track.laps - _player.progress),
		"next_turn": rad_to_deg(track.forward_at(_player.hint + 10).signed_angle_to(track.forward_at(_player.hint + 65), Vector3.UP))
	})
	state_changed.emit(_snapshot)


func _finish_race() -> void:
	phase = &"Finished"
	_ranking.sort_custom(_rank_before)
	var rows: Array[Dictionary] = []
	for d: Driver in _ranking:
		rows.append({"name": "ВЫ" if d == _player else "AI %02d" % (d.index + 1),
			"time": d.finish_time, "finished": d.done, "penalty": d.penalty, "progress": d.progress})
		d.car.driving_enabled = false
		d.car.set_driver_input(0.0, 0.0, 0.0)
		d.car.freeze = true
		if d.ai != null:
			d.ai.enabled = false
	var place: int = _ranking.find(_player) + 1
	var rewards: Dictionary = world.reward_breakdown(place, float(_difficulty["reward_multiplier"]), _track_multiplier)
	_result = GameData.RaceResult.new({"place": place,
		"time": _player.finish_time, "best_lap": _player.best_lap, "penalty": _player.penalty,
		"track": track.track_id, "difficulty": _difficulty["id"], "rows": rows, "reward": rewards["total"],
		"rewards": rewards, "drift_score": int(world.drift_score), "coins_collected": world.coins_collected,
		"distance_m": _player.progress, "track_revision": _track_revision,
		"activities_completed": world.activities_completed})
	_emit_state()
	finished.emit(_result)


func _exit_tree() -> void:
	for d: Driver in drivers:
		if is_instance_valid(d.car) and d.car.respawned.is_connected(d.callback):
			d.car.respawned.disconnect(d.callback)
		d.callback = Callable()
	_ranking.clear()
	drivers.clear()
	_player = null
