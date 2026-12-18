@tool
class_name GameData
extends Resource

const VERSION: int = 1
const CAR_IDS: PackedStringArray = ["Vesper", "Kestrel", "Vortex", "Meridian", "Raptor"]
const TRACK_IDS: PackedStringArray = ["SunsetLoop", "HarborSprint"]
const DIFFICULTY_IDS: PackedStringArray = ["Easy", "Normal", "Hard"]
const COLOR_IDS: PackedStringArray = [
	"Cyan", "Magenta", "Orange", "Lime", "Violet", "Blue", "White", "Graphite"
]
const UPGRADE_IDS: PackedStringArray = ["Engine", "Tires", "Nitro"]
const SCREEN_IDS: PackedStringArray = [
	"MainMenu", "Garage", "RaceSetup", "Loading", "RaceHUD", "Pause", "Results", "Settings"
]

@export var cars: Array[Dictionary] = []
@export var tracks: Array[Dictionary] = []
@export var difficulties: Array[Dictionary] = []
@export var colors: Dictionary = {}
@export var physics: Dictionary = {}
@export var nitro: Dictionary = {}
@export var ai: Dictionary = {}
@export var economy: Dictionary = {}
@export var camera: Dictionary = {}
@export var visual: Dictionary = {}
@export var audio: Dictionary = {}
@export var gameplay: Dictionary = {}


class UICommand:
	extends RefCounted
	var action: StringName
	var key: StringName
	var value: Variant

	func _init(p_action: StringName, p_key: StringName = &"", p_value: Variant = null) -> void:
		action = p_action
		key = p_key
		value = p_value


class SettingsData:
	extends RefCounted
	var _values: Dictionary

	func _init(values: Dictionary = {}) -> void:
		_values = values.duplicate(true)
		_values.make_read_only()

	func get_value(key: StringName, fallback: Variant = null) -> Variant:
		return _values.get(String(key), fallback)

	func to_dictionary() -> Dictionary:
		return _values.duplicate(true)


class GarageState:
	extends RefCounted
	var _values: Dictionary

	func _init(values: Dictionary = {}) -> void:
		_values = values.duplicate(true)
		for entry: Variant in _values.values():
			if entry is Dictionary or entry is Array:
				entry.make_read_only()
		_values.make_read_only()

	func get_value(key: StringName, fallback: Variant = null) -> Variant:
		var value: Variant = _values.get(String(key), fallback)
		if value is Dictionary or value is Array:
			return value.duplicate(true)
		return value


class LoadingState:
	extends RefCounted
	var _progress: float
	var _message: String
	var progress: float:
		get:
			return _progress
	var message: String:
		get:
			return _message

	func _init(p_progress: float = 0.0, p_message: String = "") -> void:
		_progress = clampf(p_progress, 0.0, 1.0)
		_message = p_message


class RaceState:
	extends RefCounted
	var _values: Dictionary
	var phase: StringName:
		get: return StringName(_values.get("phase", "Preparing"))

	func _init(values: Dictionary = {}) -> void:
		_values = values.duplicate(true)
		_values.make_read_only()

	func get_value(key: StringName, fallback: Variant = null) -> Variant:
		return _values.get(String(key), fallback)


class HudState:
	extends RefCounted
	var _speed: float
	var _rpm: float
	var _gear: int
	var _nitro: float
	var _boosting: bool
	var _drifting: bool
	var _slip: float
	var _grounded: int
	var _surface: StringName
	var speed_kph: float:
		get: return _speed
	var rpm: float:
		get: return _rpm
	var gear: int:
		get: return _gear
	var nitro: float:
		get: return _nitro
	var boosting: bool:
		get: return _boosting
	var drifting: bool:
		get: return _drifting
	var slip: float:
		get: return _slip
	var grounded: int:
		get: return _grounded
	var surface: StringName:
		get: return _surface

	func _init(speed: float = 0.0, engine_rpm: float = 900.0, current_gear: int = 1,
			nitro_amount: float = 100.0, boosting_now: bool = false, drifting_now: bool = false,
			tire_slip: float = 0.0, wheels_grounded: int = 0, surface_id: StringName = &"Asphalt") -> void:
		_speed = speed
		_rpm = engine_rpm
		_gear = current_gear
		_nitro = nitro_amount
		_boosting = boosting_now
		_drifting = drifting_now
		_slip = tire_slip
		_grounded = wheels_grounded
		_surface = surface_id


class RaceResult:
	extends RefCounted
	var _values: Dictionary
	var place: int:
		get: return int(_values.get("place", 0))
	var reward: int:
		get: return int(_values.get("reward", 0))

	func _init(values: Dictionary = {}) -> void:
		_values = values.duplicate(true)
		_values.make_read_only()

	func get_value(key: StringName, fallback: Variant = null) -> Variant:
		var value: Variant = _values.get(String(key), fallback)
		if value is Array or value is Dictionary:
			return value.duplicate(true)
		return value


class SaveData:
	extends RefCounted
	var values: Dictionary = {}


class OwnedCarData:
	extends RefCounted
	var owned: bool = false
	var color: String = "Cyan"
	var upgrades: Dictionary = {"Engine": 0, "Tires": 0, "Nitro": 0}


class TrackRecordData:
	extends RefCounted
	var best_time: float = 0.0
	var best_lap: float = 0.0


class StatisticsData:
	extends RefCounted
	var races: int = 0
	var wins: int = 0
	var distance_m: float = 0.0
	var drift_score: int = 0
	var coins: int = 0


func car_definition(id: String) -> Dictionary:
	for definition: Dictionary in cars:
		if definition.get("id", "") == id:
			return definition.duplicate(true)
	return {}


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	for id: String in CAR_IDS:
		if car_definition(id).is_empty():
			problems.append("Не найдена машина: " + id)
	if tracks.size() != 2 or difficulties.size() != 3 or colors.size() != 8:
		problems.append("Неполный каталог трасс, сложностей или цветов.")
	for id: String in TRACK_IDS:
		var found: bool = false
		for definition: Dictionary in tracks:
			if definition.get("id", "") != id:
				continue
			found = true
			var points: PackedVector3Array = definition.get("control_points", PackedVector3Array())
			var extent: float = 0.0
			for i: int in range(1, points.size()):
				extent += points[i].distance_to(points[i - 1])
			if points.size() < 4 or extent < 1.0 or float(definition.get("length_m", 0.0)) <= 0.0:
				problems.append("Некорректный маршрут Curve3D: " + id)
		if not found:
			problems.append("Не найдена трасса: " + id)
	for section: Dictionary in [physics, nitro, ai, economy, camera, visual, audio]:
		if section.is_empty():
			problems.append("Отсутствует раздел настроек GameData.")
	return problems
