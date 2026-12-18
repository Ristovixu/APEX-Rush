class_name SceneLoader
extends Node

signal progress_changed(state: GameData.LoadingState)
signal scene_ready(path: String)
signal failed(message: String)

var _path: String = ""
var _progress: Array = []
var _last_percent: int = -1
var busy: bool:
	get:
		return not _path.is_empty()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func load_scene(path: String) -> Error:
	if busy:
		return ERR_BUSY
	if not ResourceLoader.exists(path, "PackedScene"):
		failed.emit("Сцена не найдена: " + path)
		return ERR_FILE_NOT_FOUND
	var error: Error = ResourceLoader.load_threaded_request(path, "PackedScene")
	if error != OK:
		failed.emit("Не удалось начать загрузку сцены.")
		return error
	_path = path
	_last_percent = -1
	_progress.clear()
	progress_changed.emit(GameData.LoadingState.new(0.0, "Загрузка ресурсов"))
	set_process(true)
	return OK


func _process(_delta: float) -> void:
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(_path, _progress)
	if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_path = ""
		set_process(false)
		failed.emit("Ошибка фоновой загрузки сцены.")
		return
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if not _progress.is_empty():
			var percent: int = int(float(_progress[0]) * 20.0)
			if percent != _last_percent:
				_last_percent = percent
				progress_changed.emit(GameData.LoadingState.new(percent / 100.0, "Загрузка ресурсов"))
		return
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		return
	var path: String = _path
	var packed: PackedScene = ResourceLoader.load_threaded_get(path) as PackedScene
	set_process(false)
	if packed == null:
		_path = ""
		failed.emit("Ресурс не является сценой.")
		return
	progress_changed.emit(GameData.LoadingState.new(0.22, "Создание сцены"))
	var scene: Node = packed.instantiate()
	if scene == null:
		_path = ""
		failed.emit("Не удалось создать сцену.")
		return
	var tree: SceneTree = get_tree()
	var previous: Node = tree.current_scene
	tree.root.add_child(scene)
	tree.current_scene = scene
	if is_instance_valid(previous):
		previous.queue_free()
	if path != "res://scenes/race.tscn":
		complete_preparation()
	scene_ready.emit(path)


func report_preparation(state: GameData.LoadingState) -> void:
	progress_changed.emit(state)


func complete_preparation() -> void:
	_path = ""
	progress_changed.emit(GameData.LoadingState.new(1.0, "Готово"))


func abort_preparation(message: String) -> void:
	_path = ""
	set_process(false)
	failed.emit(message)
