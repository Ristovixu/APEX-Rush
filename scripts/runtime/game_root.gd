extends Node

signal CommandRequested(command: GameData.UICommand)
signal ScreenChanged(screen: StringName)
signal LoadingChanged(state: GameData.LoadingState)
signal SettingsChanged(state: GameData.SettingsData)
signal GarageChanged(state: GameData.GarageState)
signal RaceStateChanged(state: GameData.RaceState)
signal HudChanged(state: GameData.HudState)
signal RaceFinished(result: GameData.RaceResult)
signal NoticeRaised(message: String)

var _data: GameData
var _save: SaveService
var _settings: SettingsService
var _audio: AudioService
var _loader: SceneLoader
var _save_timer: Timer
var _screen: StringName = &"Loading"
var _settings_return: StringName = &"MainMenu"
var _loading := GameData.LoadingState.new(0.0, "Запуск")
var _environment: Environment
var _drive_car: CarController
var _drive_camera: CarCamera
var _drive_sun: DirectionalLight3D
var _drive_timer: Timer
var _hud_state := GameData.HudState.new()
var _race: RaceManager
var _track_id: String = "SunsetLoop"
var _difficulty_id: String = "Normal"
var _variant_id: String = "Classic"
var _after_menu_screen: StringName = &"MainMenu"

var current_screen: StringName:
	get:
		return _screen


func _ready() -> void:
	if "res://addons/apex_setup/run_setup.gd" in OS.get_cmdline_args():
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	_data = load("res://resources/game_data.tres") as GameData
	if _data == null or not _data.validate().is_empty():
		push_error("GameData отсутствует или повреждён. Запустите APEX RUSH — Setup.")
		return
	_environment = load("res://resources/rendering/race_environment.tres") as Environment
	_save = SaveService.new()
	_save.failed.connect(_on_error)
	_save.load_data()
	_settings = SettingsService.new()
	_settings.configure(_save.settings_snapshot(), get_viewport(), _environment)
	if "--full-hd" in OS.get_cmdline_user_args():
		_settings.full_hd()
	_settings.changed.connect(_on_settings_changed)
	_save.set_settings(_settings.snapshot().to_dictionary())
	_save_timer = Timer.new()
	_save_timer.name = "SaveDebounce"
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.45
	_save_timer.timeout.connect(_flush)
	add_child(_save_timer)
	_audio = AudioService.new()
	_audio.name = "AudioService"
	add_child(_audio)
	_audio.configure(_data)
	_loader = SceneLoader.new()
	_loader.name = "SceneLoader"
	add_child(_loader)
	_loader.progress_changed.connect(_on_loading)
	_loader.scene_ready.connect(_on_scene_ready)
	_loader.failed.connect(_on_error)
	_drive_timer = Timer.new()
	_drive_timer.name = "DriveTelemetry"
	_drive_timer.wait_time = 0.1
	_drive_timer.timeout.connect(_update_drive_state)
	add_child(_drive_timer)
	_drive_timer.start()
	CommandRequested.connect(_on_command)
	var layer := CanvasLayer.new()
	layer.name = "UI"
	layer.layer = 10
	add_child(layer)
	var script: GDScript = load("res://scripts/runtime/game_ui.gd")
	var ui: Control = script.new()
	layer.add_child(ui)
	call_deferred("_start_boot")


func catalog_snapshot() -> Dictionary:
	return {
		"cars": _data.cars.duplicate(true), "tracks": _data.tracks.duplicate(true),
		"difficulties": _data.difficulties.duplicate(true), "colors": _data.colors.duplicate(true)
	}


func settings_snapshot() -> GameData.SettingsData:
	return _settings.snapshot()


func garage_snapshot() -> GameData.GarageState:
	return _save.garage_snapshot()


func loading_snapshot() -> GameData.LoadingState:
	return _loading


func hud_snapshot() -> GameData.HudState:
	return _hud_state


func race_snapshot() -> GameData.RaceState:
	return _race.snapshot() if is_instance_valid(_race) else GameData.RaceState.new()


func race_config_snapshot() -> Dictionary:
	return {"track": _track_id, "difficulty": _difficulty_id, "variant": _variant_id}


func result_snapshot() -> GameData.RaceResult:
	return _race.result_snapshot() if is_instance_valid(_race) else GameData.RaceResult.new()


func record_snapshot(track: String) -> Dictionary:
	var record: Dictionary = _save.record_snapshot(track)
	for definition: Dictionary in _data.tracks:
		if str(definition["id"]) == track and int(record.get("revision", 1)) != int(definition.get("revision", 1)):
			return {}
	return record


func play_cue(cue: StringName) -> void:
	_audio.play(cue)


func _start_boot() -> void:
	_flush()
	var current: Node = get_tree().current_scene
	if current != null and current.scene_file_path == "res://scenes/race.tscn":
		_on_scene_ready(current.scene_file_path)
		return
	var error: Error = _loader.load_scene("res://scenes/menu.tscn")
	if error != OK:
		_set_screen(&"MainMenu")
		_on_error("Не удалось открыть меню. Запустите Setup.")


func _on_command(command: GameData.UICommand) -> void:
	match command.action:
		&"full_hd":
			_settings.full_hd()
			_flush()
			NoticeRaised.emit("Full HD · полный экран. F11 — окно / полный экран")
		&"ui_sound":
			if command.key in [&"hover", &"ui", &"error"]:
				_audio.play(command.key)
		&"results_garage":
			if _screen == &"Results" and not _loader.busy:
				_after_menu_screen = &"Garage"
				_on_command(GameData.UICommand.new(&"return_menu"))
		&"buy", &"select", &"color", &"upgrade":
			if _screen != &"Garage":
				return
			var message: String = _save.garage_action(command.action, String(command.key), str(command.value), _data)
			if not message.is_empty():
				NoticeRaised.emit(message)
			else:
				_audio.play(&"confirm")
			_flush()
			GarageChanged.emit(_save.garage_snapshot())
		&"navigate":
			var target: StringName = StringName(str(command.value))
			if _loader.busy or target not in [&"MainMenu", &"Garage", &"RaceSetup", &"Settings"]:
				return
			if target == &"Settings":
				_settings_return = _screen
			elif is_instance_valid(_drive_car):
				return
			_audio.play(&"ui")
			_flush()
			_set_screen(target)
		&"back":
			_audio.play(&"ui")
			_flush()
			if _screen == &"Settings":
				_set_screen(_settings_return)
			elif _screen == &"Pause":
				_resume_drive()
			elif _screen == &"RaceHUD":
				_pause_drive()
			elif _screen == &"Results":
				_on_command(GameData.UICommand.new(&"return_menu"))
			else:
				_set_screen(&"MainMenu")
		&"setting":
			_settings.set_value(command.key, command.value)
		&"reset_settings":
			for key: String in SettingsService.DEFAULTS:
				_settings.set_value(StringName(key), SettingsService.DEFAULTS[key])
			_audio.play(&"confirm")
		&"start_race":
			_audio.play(&"ui")
			if _screen == &"RaceSetup" and not _loader.busy:
				_set_screen(&"Loading")
				_loader.load_scene("res://scenes/race.tscn")
		&"race_config":
			if _screen != &"RaceSetup" or _loader.busy:
				return
			if command.key == &"track" and str(command.value) in GameData.TRACK_IDS:
				_track_id = str(command.value)
			elif command.key == &"difficulty" and str(command.value) in GameData.DIFFICULTY_IDS:
				_difficulty_id = str(command.value)
			elif command.key == &"variant" and str(command.value) in ["Classic", "NitroRush", "Precision"]:
				_variant_id = str(command.value)
		&"restart":
			if _screen in [&"Pause", &"Results"] and is_instance_valid(_race):
				_restore_time()
				_race.restart()
				_drive_camera.snap_to_target()
				_set_screen(&"RaceHUD")
		&"pause":
			_pause_drive()
		&"resume":
			_resume_drive()
		&"return_menu":
			if not _loader.busy:
				_release_drive()
				_restore_time()
				_flush()
				_set_screen(&"Loading")
				_loader.load_scene("res://scenes/menu.tscn")
		&"quit":
			_quit()


func _set_screen(screen: StringName) -> void:
	if screen not in GameData.SCREEN_IDS:
		return
	_screen = screen
	ScreenChanged.emit(screen)
	if screen == &"Garage":
		GarageChanged.emit(_save.garage_snapshot())


func _on_settings_changed(state: GameData.SettingsData) -> void:
	_save.set_settings(state.to_dictionary())
	_save_timer.start()
	if is_instance_valid(_drive_sun):
		_drive_sun.shadow_enabled = bool(state.get_value(&"shadows", true))
	SettingsChanged.emit(state)


func _on_loading(state: GameData.LoadingState) -> void:
	_loading = state
	LoadingChanged.emit(state)


func _on_scene_ready(path: String) -> void:
	if path == "res://scenes/race.tscn":
		var scene: Node = get_tree().current_scene
		_drive_car = scene.get_node_or_null("Player") as CarController
		_drive_camera = scene.get_node_or_null("CarCamera") as CarCamera
		_drive_sun = scene.get_node_or_null("Sun") as DirectionalLight3D
		_race = scene.get_node_or_null("RaceManager") as RaceManager
		if not is_instance_valid(_drive_car) or not is_instance_valid(_race):
			_loader.abort_preparation("Нет Player/RaceManager в Race. Запустите APEX RUSH — Setup.")
			return
		_set_screen(&"Loading")
		_race.progress_changed.connect(_loader.report_preparation)
		_race.state_changed.connect(_on_race_state)
		_race.finished.connect(_on_race_finished)
		_race.player_respawned.connect(_on_respawned)
		if is_instance_valid(_drive_sun):
			_drive_sun.shadow_enabled = bool(_settings.get_value(&"shadows"))
		await _race.prepare(_track_id, _difficulty_id, _variant_id)
		_loader.complete_preparation()
		_drive_camera.snap_to_target()
		_set_screen(&"RaceHUD")
		_update_drive_state()
	else:
		_set_screen(_after_menu_screen)
		_after_menu_screen = &"MainMenu"
	if not _save.status.is_empty():
		NoticeRaised.emit(_save.status)


func _pause_drive() -> void:
	if _screen != &"RaceHUD":
		return
	if is_instance_valid(_race):
		_race.set_paused(true)
	get_tree().paused = true
	_audio.update_engine(0.0, 0.0, false)
	_set_screen(&"Pause")


func _resume_drive() -> void:
	if _screen != &"Pause":
		return
	_restore_time()
	if is_instance_valid(_race):
		_race.set_paused(false)
	_set_screen(&"RaceHUD")


func _update_drive_state() -> void:
	if _screen != &"RaceHUD" or not is_instance_valid(_drive_car):
		return
	_hud_state = _drive_car.telemetry_snapshot()
	HudChanged.emit(_hud_state)
	_audio.update_engine((_hud_state.rpm - float(_data.physics["idle_rpm"])) /
		(float(_data.physics["max_rpm"]) - float(_data.physics["idle_rpm"])),
		_hud_state.slip, true)


func _on_respawned(penalty: float) -> void:
	if is_instance_valid(_drive_camera):
		_drive_camera.snap_to_target()
	NoticeRaised.emit("Последний чекпоинт · +%.0f с" % penalty)


func _on_race_state(state: GameData.RaceState) -> void:
	RaceStateChanged.emit(state)


func _on_race_finished(result: GameData.RaceResult) -> void:
	_audio.update_engine(0.0, 0.0, false)
	_save.settle_race(result)
	_flush()
	GarageChanged.emit(_save.garage_snapshot())
	RaceFinished.emit(result)
	_set_screen(&"Results")


func _release_drive() -> void:
	if is_instance_valid(_race):
		if _race.state_changed.is_connected(_on_race_state):
			_race.state_changed.disconnect(_on_race_state)
			_race.finished.disconnect(_on_race_finished)
			_race.player_respawned.disconnect(_on_respawned)
			_race.progress_changed.disconnect(_loader.report_preparation)
	_race = null
	_drive_car = null
	_drive_camera = null
	_drive_sun = null
	_audio.update_engine(0.0, 0.0, false)


func _on_error(message: String) -> void:
	NoticeRaised.emit(message)
	if _screen == &"Loading":
		_release_drive()
		_restore_time()
		_set_screen(&"MainMenu")


func _flush() -> void:
	if _save != null:
		_save.flush()


func _quit() -> void:
	_flush()
	_restore_time()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pause_drive()
		_flush()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.is_echo() and (event as InputEventKey).physical_keycode == KEY_F11:
		_settings.set_value(&"window_mode", "windowed" if _settings.get_value(&"window_mode") != "windowed" else "fullscreen")
		get_viewport().set_input_as_handled()


func _restore_time() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false


func _exit_tree() -> void:
	_flush()
	if _audio != null:
		_release_drive()
	_restore_time()
	if CommandRequested.is_connected(_on_command):
		CommandRequested.disconnect(_on_command)
	if _settings != null and _settings.changed.is_connected(_on_settings_changed):
		_settings.changed.disconnect(_on_settings_changed)
	if _save != null and _save.failed.is_connected(_on_error):
		_save.failed.disconnect(_on_error)
	if is_instance_valid(_loader):
		_loader.progress_changed.disconnect(_on_loading)
		_loader.scene_ready.disconnect(_on_scene_ready)
		_loader.failed.disconnect(_on_error)
