class_name SettingsService
extends RefCounted

signal changed(state: GameData.SettingsData)

const DEFAULTS: Dictionary = {
	"master": 0.8, "music": 0.45, "sfx": 0.8, "engine": 0.75,
	"quality": 2, "vsync": true, "fps_limit": 120, "shadows": true,
	"post": true, "motion_blur": true, "shake": true,
	"tc": true, "abs": true, "units": "kmh", "minimap": true,
	"resolution": "1280x720", "window_mode": "windowed"
}
const BUSES: Dictionary = {"master": "Master", "music": "Music", "sfx": "SFX", "engine": "Engine"}
const FPS_VALUES: Array[int] = [0, 30, 60, 120, 144, 240]
const RESOLUTIONS: PackedStringArray = ["desktop", "1152x648", "1280x720", "1366x768", "1600x900", "1920x1080", "2560x1440", "3840x2160"]
const WINDOW_MODES: PackedStringArray = ["windowed", "borderless", "fullscreen"]

var _values: Dictionary = {}
var _viewport: Viewport
var _environment: Environment
var _display_signature: String = ""
var _render_ratio: float = 1.0


func full_hd() -> void:
	_values["resolution"] = "1920x1080"
	_values["window_mode"] = "fullscreen"
	_values["quality"] = 2
	_display_signature = ""
	apply_all()
	changed.emit(snapshot())


func configure(saved: Dictionary, viewport: Viewport, environment: Environment) -> void:
	_viewport = viewport
	_environment = environment
	ensure_buses()
	_values = normalize(saved)
	apply_all()


static func ensure_buses() -> void:
	for bus_name: String in ["Music", "SFX", "Engine"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var index: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")


static func normalize(saved: Dictionary) -> Dictionary:
	var values: Dictionary = DEFAULTS.duplicate()
	for key: String in DEFAULTS:
		var value: Variant = saved.get(key, DEFAULTS[key])
		if key in BUSES:
			if (value is float or value is int) and is_finite(float(value)):
				values[key] = clampf(float(value), 0.0, 1.0)
		elif key == "quality":
			if value is float or value is int:
				values[key] = clampi(int(value), 0, 2)
		elif key == "fps_limit":
			if value is float or value is int:
				var limit: int = int(value)
				if limit in FPS_VALUES:
					values[key] = limit
		elif key == "units":
			if value == "kmh" or value == "mph":
				values[key] = value
		elif key == "resolution":
			if value is String and value in RESOLUTIONS:
				values[key] = value
		elif key == "window_mode":
			if value is String and value in WINDOW_MODES:
				values[key] = value
		elif value is bool:
			values[key] = value
	return values


func snapshot() -> GameData.SettingsData:
	return GameData.SettingsData.new(_values)


func get_value(key: StringName) -> Variant:
	return _values.get(String(key))


func set_value(key: StringName, value: Variant) -> void:
	if not DEFAULTS.has(String(key)):
		return
	var candidate: Dictionary = _values.duplicate()
	candidate[String(key)] = value
	var clean: Dictionary = normalize(candidate)
	if clean == _values:
		return
	_values = clean
	apply_all()
	changed.emit(snapshot())


func apply_all() -> void:
	for key: String in BUSES:
		var index: int = AudioServer.get_bus_index(BUSES[key])
		var volume: float = float(_values[key])
		AudioServer.set_bus_mute(index, volume <= 0.0001)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.0001)))
	Engine.max_fps = int(_values["fps_limit"])
	if DisplayServer.get_name() != "headless":
		_apply_display()
		var mode: DisplayServer.VSyncMode = DisplayServer.VSYNC_ENABLED if _values["vsync"] else DisplayServer.VSYNC_DISABLED
		DisplayServer.window_set_vsync_mode(mode)
	if is_instance_valid(_viewport):
		var quality: int = int(_values["quality"])
		_viewport.scaling_3d_scale = clampf(float([0.7, 0.85, 1.0][quality]) * _render_ratio, 0.25, 2.0)
		_viewport.msaa_3d = Viewport.MSAA_DISABLED
		_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if quality > 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	if _environment != null:
		_environment.glow_enabled = bool(_values["post"])
		_environment.tonemap_mode = Environment.TONE_MAPPER_ACES if _values["post"] else Environment.TONE_MAPPER_LINEAR


func _apply_display() -> void:
	var signature: String = str(_values["resolution"]) + "/" + str(_values["window_mode"])
	if signature == _display_signature:
		return
	_display_signature = signature
	var screen: int = DisplayServer.window_get_current_screen()
	var desktop: Vector2i = DisplayServer.screen_get_size(screen)
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	var requested: Vector2i = desktop
	if _values["resolution"] != "desktop":
		var components: PackedStringArray = str(_values["resolution"]).split("x")
		requested = Vector2i(int(components[0]), int(components[1]))
	if "--wid" in OS.get_cmdline_args():
		# An embedded editor window cannot become a standalone fullscreen window.
		# Launch the same project without --wid; preserve the saved display preferences.
		if _values["window_mode"] != "windowed":
			OS.create_process(OS.get_executable_path(), PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--", "--full-hd"]))
			if is_instance_valid(_viewport):
				_viewport.get_tree().call_deferred("quit")
		_render_ratio = 1.0
		return
	var mode: String = str(_values["window_mode"])
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, mode == "borderless")
	var actual: Vector2i
	if mode == "fullscreen":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		actual = desktop
	elif mode == "borderless":
		actual = desktop
		DisplayServer.window_set_size(actual)
		DisplayServer.window_set_position(DisplayServer.screen_get_position(screen))
	else:
		var maximum: Vector2i = (usable.size - Vector2i(24, 52)).max(Vector2i(640, 360))
		var fit: float = minf(1.0, minf(float(maximum.x) / requested.x, float(maximum.y) / requested.y))
		actual = Vector2i(Vector2(requested) * fit)
		DisplayServer.window_set_size(actual)
		DisplayServer.window_set_position(usable.position + (usable.size - actual) / 2)
	_render_ratio = minf(1.0, float(requested.y) / maxf(float(actual.y), 1.0))
