class_name SaveService
extends RefCounted

signal failed(message: String)

const SAVE_PATH: String = "user://apex-rush-save.json"
const TEMP_PATH: String = SAVE_PATH + ".tmp"
const BACKUP_PATH: String = SAVE_PATH + ".bak"
const MAX_SAVE_BYTES: int = 4 * 1024 * 1024

var _data: Dictionary = {}
var _dirty: bool = false
var _read_only: bool = false
var status: String = ""


func load_data() -> void:
	_data = _defaults()
	var main: Dictionary = _read(SAVE_PATH)
	var backup: Dictionary = _read(BACKUP_PATH)
	# Never replace a save belonging to a newer game, even with an older backup.
	if _is_future(main) or _is_future(backup):
		_read_only = true
		status = "Сохранение из новой версии: запись отключена."
		return
	if _is_supported(main):
		_data = _normalize(main)
		return
	if _is_supported(backup):
		_data = _normalize(backup)
		_dirty = true
		status = "Прогресс восстановлен из резервной копии."
		return
	if FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(BACKUP_PATH):
		status = "Сохранение повреждено. Загружен новый профиль."
	_dirty = true


func snapshot() -> Dictionary:
	return _data.duplicate(true)


func settings_snapshot() -> Dictionary:
	return _data.get("settings", {}).duplicate(true)


func garage_snapshot() -> GameData.GarageState:
	return GameData.GarageState.new({
		"credits": _data.get("credits", 0),
		"selected_car": _data.get("selected_car", "Vesper"),
		"cars": _data.get("cars", {})
	})


func set_settings(values: Dictionary) -> void:
	if _data.get("settings", {}) == values:
		return
	_data["settings"] = values.duplicate(true)
	_dirty = true


func garage_action(action: StringName, id: String, value: String, catalog: GameData) -> String:
	if id not in GameData.CAR_IDS:
		return "Неизвестная машина."
	var car: Dictionary = _data["cars"][id]
	var definition: Dictionary = catalog.car_definition(id)
	if action == &"buy":
		if car["owned"]:
			return ""
		var price: int = int(definition["price"])
		if int(_data["credits"]) < price:
			return "Недостаточно CR."
		_data["credits"] -= price
		car["owned"] = true
		_data["selected_car"] = id
	elif not car["owned"]:
		return "Сначала купите машину."
	elif action == &"select":
		_data["selected_car"] = id
	elif action == &"color" and value in GameData.COLOR_IDS:
		car["color"] = value
	elif action == &"upgrade" and value in GameData.UPGRADE_IDS:
		var level: int = int(car["upgrades"][value])
		if level >= int(catalog.economy["upgrade_max_level"]):
			return "Максимальный уровень."
		var cost: int = upgrade_cost(catalog, id, level)
		if int(_data["credits"]) < cost:
			return "Недостаточно CR."
		_data["credits"] -= cost
		car["upgrades"][value] = level + 1
	else:
		return ""
	_dirty = true
	return ""


static func upgrade_cost(catalog: GameData, id: String, level: int) -> int:
	return roundi(float(catalog.economy["upgrade_base_cost"]) *
		pow(float(catalog.economy["upgrade_cost_growth"]), level) *
		float(catalog.car_definition(id)["class_multiplier"]))


func settle_race(result: GameData.RaceResult) -> void:
	_data["credits"] += int(result.get_value(&"reward", 0))
	var track: String = str(result.get_value(&"track", ""))
	var record: Dictionary = _data["records"].get(track, {"best_time": 0.0, "best_lap": 0.0})
	var revision: int = int(result.get_value(&"track_revision", 1))
	if int(record.get("revision", 1)) != revision:
		record = {"best_time": 0.0, "best_lap": 0.0}
	record["revision"] = revision
	for field: String in ["best_time", "best_lap"]:
		var time: float = float(result.get_value(&"time" if field == "best_time" else &"best_lap", 0.0))
		if time > 0.0 and is_finite(time) and (float(record[field]) <= 0.0 or time < float(record[field])):
			record[field] = time
	_data["records"][track] = record
	_data["statistics"]["races"] += 1
	if result.place == 1:
		_data["statistics"]["wins"] += 1
	_data["statistics"]["distance_m"] += float(result.get_value(&"distance_m", 0.0))
	_data["statistics"]["drift_score"] += int(result.get_value(&"drift_score", 0))
	_data["statistics"]["coins"] += int(result.get_value(&"coins_collected", 0))
	_dirty = true


func record_snapshot(track: String) -> Dictionary:
	return _data["records"].get(track, {}).duplicate(true)


func flush() -> Error:
	if not _dirty:
		return OK
	if _read_only:
		return _fail(ERR_UNAUTHORIZED, "Сохранение новой версии защищено от перезаписи.")
	var file: FileAccess = FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if file == null:
		return _fail(FileAccess.get_open_error(), "Не удалось открыть временный файл сохранения.")
	file.store_string(JSON.stringify(_data, "\t", true))
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		return _fail(write_error, "Ошибка записи сохранения. Прогресс остаётся в памяти.")
	if not _is_supported(_read(TEMP_PATH)):
		return _fail(ERR_FILE_CORRUPT, "Проверка временного сохранения не пройдена.")
	# Copy only a validated main file. A damaged main must never poison the backup.
	var backup_source: String = ""
	if _is_supported(_read(SAVE_PATH)):
		backup_source = SAVE_PATH
	elif not _is_supported(_read(BACKUP_PATH)):
		backup_source = TEMP_PATH
	if not backup_source.is_empty():
		var backup_temp: String = BACKUP_PATH + ".tmp"
		var copy_error: Error = DirAccess.copy_absolute(backup_source, backup_temp)
		if copy_error != OK:
			return _fail(copy_error, "Не удалось подготовить резервную копию.")
		var backup_error: Error = DirAccess.rename_absolute(backup_temp, BACKUP_PATH)
		if backup_error != OK:
			return _fail(backup_error, "Не удалось заменить резервную копию.")
	var replace_error: Error = DirAccess.rename_absolute(TEMP_PATH, SAVE_PATH)
	if replace_error != OK:
		return _fail(replace_error, "Не удалось заменить сохранение. Предыдущий файл сохранён.")
	_dirty = false
	return OK


func _fail(error: Error, message: String) -> Error:
	status = message
	failed.emit(message)
	return error


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_SAVE_BYTES:
		return {}
	var parser := JSON.new()
	var parse_error: Error = parser.parse(file.get_as_text())
	file.close()
	if parse_error != OK or not parser.data is Dictionary:
		return {}
	return parser.data


func _is_future(values: Dictionary) -> bool:
	var version: Variant = values.get("version", 0)
	return _is_number(version) and float(version) > GameData.VERSION


func _is_supported(values: Dictionary) -> bool:
	if not _is_number(values.get("version")):
		return false
	if float(values["version"]) != GameData.VERSION:
		return false
	if not _is_number(values.get("credits")) or float(values["credits"]) < 0.0:
		return false
	for key: String in ["cars", "settings", "records", "statistics"]:
		if not values.get(key) is Dictionary:
			return false
	return true


func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _defaults() -> Dictionary:
	var cars: Dictionary = {}
	for id: String in GameData.CAR_IDS:
		cars[id] = {
			"owned": id == "Vesper", "color": "Cyan",
			"upgrades": {"Engine": 0, "Tires": 0, "Nitro": 0}
		}
	return {
		"version": GameData.VERSION, "credits": 0, "selected_car": "Vesper",
		"cars": cars, "settings": {}, "records": {},
		"statistics": {"races": 0, "wins": 0, "distance_m": 0.0, "drift_score": 0, "coins": 0}
	}


func _normalize(source: Dictionary) -> Dictionary:
	var result: Dictionary = _defaults()
	result["credits"] = int(clampf(float(source["credits"]), 0.0, 1000000000000.0))
	var cars: Dictionary = source["cars"]
	for id: String in GameData.CAR_IDS:
		var record: Variant = cars.get(id, {})
		if not record is Dictionary:
			continue
		var target: Dictionary = result["cars"][id]
		target["owned"] = record.get("owned", false) == true or id == "Vesper"
		var color: Variant = record.get("color", "Cyan")
		target["color"] = color if color is String and color in GameData.COLOR_IDS else "Cyan"
		var upgrades: Variant = record.get("upgrades", {})
		if upgrades is Dictionary:
			for key: String in GameData.UPGRADE_IDS:
				var level: Variant = upgrades.get(key, 0)
				target["upgrades"][key] = clampi(int(level), 0, 3) if _is_number(level) else 0
	var selected: Variant = source.get("selected_car", "Vesper")
	if selected is String and selected in GameData.CAR_IDS and result["cars"][selected]["owned"]:
		result["selected_car"] = selected
	result["settings"] = source["settings"].duplicate(true)
	for key: Variant in source["records"]:
		var record: Variant = source["records"][key]
		if not key is String or not record is Dictionary:
			continue
		var clean: Dictionary = {}
		for field: String in ["best_time", "best_lap"]:
			var number: Variant = record.get(field, 0.0)
			clean[field] = maxf(0.0, float(number)) if _is_number(number) else 0.0
		var revision: Variant = record.get("revision", 1)
		clean["revision"] = maxi(1, int(revision)) if _is_number(revision) else 1
		result["records"][key] = clean
	for key: String in result["statistics"]:
		var number: Variant = source["statistics"].get(key, 0)
		if _is_number(number):
			result["statistics"][key] = maxf(0.0, float(number)) if key == "distance_m" else maxi(0, int(number))
	return result
