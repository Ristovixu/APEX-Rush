class_name GameUI
extends Control

const INK := Color("#090a1b")
const PANEL := Color("#11132a")
const CYAN := Color("#00ffff")
const PINK := Color("#fb4c9b")
const WHITE := Color("#f5f1ff")
const MUTED := Color("#9a9bb9")

var _root: Node
var _screens: Dictionary = {}
var _settings_controls: Dictionary = {}
var _slider_labels: Dictionary = {}
var _first_focus: Dictionary = {}
var _catalog: Dictionary = {}
var _content: Control
var _notice: Label
var _notice_timer: Timer
var _credit_label: Label
var _loading_bar: ProgressBar
var _loading_text: Label
var _current: StringName = &"Loading"
var _shell: Control
var _drive_overlay: Control
var _drive_speed: Label
var _drive_gear: Label
var _drive_status: Label
var _drive_details: Label
var _drive_notice: Label
var _nitro_bar: ProgressBar
var _mph: bool = false
var _race_title: Label
var _countdown: Label
var _result_title: Label
var _track_option: OptionButton
var _difficulty_option: OptionButton
var _preview: TextureRect
var _garage_cards: Dictionary = {}
var _garage_views: Array[SubViewport] = []
var _race_extras: Label
var _reward_text: Label
var _minimap: bool = true
var _map_points := PackedVector2Array()
var _map_cars := PackedVector2Array()
var _activity_label: Label
var _garage_scroll: ScrollContainer
var _background: ColorRect
var _garage_backdrop: TextureRect
var _track_view: SubViewport
var _transition: Tween
var _reward_tween: Tween
var _drift_tween: Tween
var _result_cells: Array[Array] = []
var _result_stripes: Array[PanelContainer] = []
var _reward_counter: Label
var _drift_label: Label
var _speed_unit: Label
var _gauge: Control
var _rpm_fraction: float = 0.0
var _speed_fraction: float = 0.0
var _nitro_active: bool = false
var _last_drift: int = 0
var _last_countdown: String = ""
var _hover_time: int = 0
var _nitro_pulse: Tween
var _reward_target: int = 0
var _minimap_panel: StyleBoxFlat
var _menu_feature: Control
var _orbit_views: Dictionary = {}
var _orbit_active: String = ""
var _orbit_devices: Array[int] = []
var _selected_preview: String = "Vesper"
var _position_label: Label
var _lap_label: Label
var _turn_label: Label
var _challenge_label: Label
var _distance_label: Label
var _variant_option: OptionButton


func _ready() -> void:
	name = "GameUI"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = get_node("/root/GameRoot")
	_catalog = _root.catalog_snapshot()
	_orbit_devices = Input.get_connected_joypads()
	Input.joy_connection_changed.connect(_orbit_device_changed)
	theme = _make_theme()
	_build_backdrops()
	_build_shell()
	_build_main()
	_build_garage()
	_build_race_setup()
	_build_settings()
	_build_loading()
	_build_drive()
	_build_pause()
	_build_results()
	_wire_feedback(self)
	_root.ScreenChanged.connect(_show_screen)
	_root.LoadingChanged.connect(_on_loading)
	_root.SettingsChanged.connect(_sync_settings)
	_root.GarageChanged.connect(_sync_garage)
	_root.NoticeRaised.connect(_show_notice)
	_root.HudChanged.connect(_on_hud)
	_root.RaceStateChanged.connect(_on_race)
	_root.RaceFinished.connect(_on_result)
	resized.connect(queue_redraw)
	_sync_settings(_root.settings_snapshot())
	_sync_garage(_root.garage_snapshot())
	_on_loading(_root.loading_snapshot())
	_on_hud(_root.hud_snapshot())
	_show_screen(_root.current_screen)
	_minimap_panel = _style(Color(0.015, 0.025, 0.045, 0.12), Color(0.65, 0.9, 1, 0.12), 0)


func _build_shell() -> void:
	var margin := MarginContainer.new()
	_shell = margin
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 68)
	margin.add_theme_constant_override("margin_right", 68)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	top.add_child(_label("AR /", 28, CYAN))
	var brand := _label("  APEX RUSH", 18, WHITE)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(brand)
	_credit_label = _label("0 CR", 18, CYAN)
	top.add_child(_credit_label)
	top.add_child(_label("    //    АРКАДНЫЕ ГОНКИ", 15, MUTED))
	_content = Control.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_content)
	_notice = _label("", 15, CYAN)
	_notice.custom_minimum_size.y = 24
	_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_notice)
	var footer := HBoxContainer.new()
	column.add_child(footer)
	var guide := _label("↑ ↓  НАВИГАЦИЯ     ENTER  ВЫБОР     ESC  НАЗАД", 13, MUTED)
	guide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(guide)
	footer.add_child(_label("APEX / ГОРОД ПРИНАДЛЕЖИТ БЫСТРЫМ", 12, MUTED))
	_notice_timer = Timer.new()
	_notice_timer.one_shot = true
	_notice_timer.wait_time = 5.0
	_notice_timer.timeout.connect(_clear_notice)
	add_child(_notice_timer)


func _build_backdrops() -> void:
	_background = ColorRect.new()
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/ui_background.gdshader")
	_background.material = material
	add_child(_background)
	_garage_backdrop = TextureRect.new()
	_garage_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_garage_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_garage_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_garage_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var blur := ShaderMaterial.new()
	blur.shader = load("res://shaders/ui_blur.gdshader")
	_garage_backdrop.material = blur
	_garage_backdrop.visible = false
	add_child(_garage_backdrop)


func _prepare_garage_backdrop() -> void:
	if _track_view != null:
		return
	_track_view = SubViewport.new()
	_track_view.size = Vector2i(640, 360)
	_track_view.own_world_3d = true
	_track_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_track_view)
	var packed: PackedScene = load("res://scenes/tracks/sunset_loop.tscn")
	var source: Node3D = packed.instantiate() as Node3D
	var curve: Curve3D = (source.get_node("Route") as Path3D).curve
	# Read the shipped track into an isolated viewport; no race or physics services run here.
	for child: Node in source.get_children():
		if child is CollisionObject3D:
			source.remove_child(child)
			child.free()
	source.set_script(null)
	_track_view.add_child(source)
	var batch_nodes: Array[Node] = source.get_children()
	while not batch_nodes.is_empty():
		var child: Node = batch_nodes.pop_back()
		if child is MultiMeshInstance3D and child.has_meta("static_poses"):
			var poses: Array = child.get_meta("static_poses")
			for i: int in poses.size():
				(child as MultiMeshInstance3D).multimesh.set_instance_transform(i, poses[i])
		batch_nodes.append_array(child.get_children())
	var world := WorldEnvironment.new()
	world.environment = load("res://resources/rendering/race_environment.tres")
	_track_view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, -35, 0)
	sun.light_energy = 1.4
	_track_view.add_child(sun)
	var camera := Camera3D.new()
	var at: Vector3 = curve.sample_baked(210.0, true)
	var forward: Vector3 = (curve.sample_baked(220.0, true) - at).normalized()
	camera.position = at - forward * 14.0 + Vector3.UP * 5.5
	camera.fov = 62.0
	_track_view.add_child(camera)
	camera.look_at(at + forward * 25.0)
	_garage_backdrop.texture = _track_view.get_texture()
	await get_tree().process_frame
	await get_tree().process_frame
	_track_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _screen(id: StringName) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 14)
	column.visible = false
	_content.add_child(column)
	_screens[id] = column
	return column


func _build_main() -> void:
	var page: VBoxContainer = _screen(&"MainMenu")
	var space := Control.new()
	space.custom_minimum_size.y = 14
	page.add_child(space)
	page.add_child(_label("НЕОНОВЫЙ АСФАЛЬТ / БЕСКОНЕЧНЫЙ ЗАКАТ", 16, CYAN))
	var title := _label("APEX\nRUSH", 100, WHITE)
	title.add_theme_color_override("font_outline_color", Color(0, 0.85, 1, 0.5))
	title.add_theme_constant_override("outline_size", 3)
	title.add_theme_constant_override("line_spacing", -26)
	var logo := ShaderMaterial.new()
	logo.shader = load("res://shaders/ui_neon_text.gdshader")
	title.material = logo
	page.add_child(title)
	page.add_child(_label("НАЙДИ СВОЙ ПРЕДЕЛ.", 20, WHITE))
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.custom_minimum_size.x = 350
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.add_child(buttons)
	var play: Button = _button("ИГРАТЬ     →", &"navigate", &"RaceSetup", true)
	buttons.add_child(play)
	buttons.add_child(_button("ГАРАЖ", &"navigate", &"Garage"))
	buttons.add_child(_button("НАСТРОЙКИ", &"navigate", &"Settings"))
	var exit_button: Button = _button("ВЫХОД", &"quit")
	exit_button.custom_minimum_size.y = 40
	buttons.add_child(exit_button)
	_first_focus[&"MainMenu"] = play
	var note := _label("ПЕРВАЯ МАШИНА УЖЕ В ГАРАЖЕ. ОСТАЛЬНОЕ — НА ТРАССЕ.", 12, MUTED)
	page.add_child(note)
	var feature := VBoxContainer.new()
	_menu_feature = feature
	feature.position = Vector2(790, 115)
	feature.add_theme_constant_override("separation", 20)
	_content.add_child(feature)
	feature.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	feature.position = Vector2(790, 115)
	feature.add_child(_label("01  /  ГОРОД ПОСЛЕ ЗАКАТА", 15, CYAN))
	var motto := _label("ВРЕМЯ\nЖАТЬ НА ГАЗ.", 43, WHITE)
	motto.add_theme_constant_override("line_spacing", -8)
	feature.add_child(motto)
	feature.add_child(_label("5 МАШИН   /   2 ТРАССЫ\nРАДАРЫ  ·  ДРИФТ  ·  НИТРО", 15, MUTED))
	var divider := ColorRect.new()
	divider.color = CYAN
	divider.custom_minimum_size = Vector2(290, 2)
	feature.add_child(divider)


func _build_garage() -> void:
	var page: VBoxContainer = _screen(&"Garage")
	_page_header(page, "ГАРАЖ", "5 ХАРАКТЕРОВ / ХЭТЧ · КУПЕ · СУПЕРКАР · ТУРИНГ · РАЛЛИ")
	var scroll := ScrollContainer.new()
	_garage_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	page.add_child(scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(row)
	for definition: Dictionary in _catalog["cars"]:
		var panel: PanelContainer = _panel()
		panel.custom_minimum_size.x = 390
		var card_style: StyleBoxFlat = panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		card_style.content_margin_top = 14
		card_style.content_margin_bottom = 14
		panel.add_theme_stylebox_override("panel", card_style)
		var glass := ShaderMaterial.new()
		glass.shader = load("res://shaders/ui_glass.gdshader")
		panel.material = glass
		row.add_child(panel)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		panel.add_child(box)
		box.add_child(_label("КЛАСС %s / %s" % [definition["class"], definition["drive"]], 15, CYAN))
		var id: String = str(definition["id"])
		box.add_child(_label(id.to_upper(), 26, WHITE))
		box.add_child(_label(str(definition.get("description", "")), 13, CYAN))
		var model: ProceduralCar = _garage_model(box, id)
		var stats: Label = _label("", 14, MUTED)
		box.add_child(stats)
		var bars: Array[ProgressBar] = []
		for caption: String in ["СКОРОСТЬ", "РАЗГОН", "СЦЕПЛЕНИЕ"]:
			var stat_row := HBoxContainer.new()
			stat_row.add_child(_label(caption, 11, MUTED))
			var bar := ProgressBar.new()
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.custom_minimum_size = Vector2(140, 5)
			bar.max_value = 1.0
			bar.show_percentage = false
			var gradient := Gradient.new()
			gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
			gradient.colors = PackedColorArray([PINK, Color("#ffd167"), Color("#57f7ad")])
			var texture := GradientTexture2D.new()
			texture.gradient = gradient
			texture.width = 256
			texture.height = 4
			var fill := StyleBoxTexture.new()
			fill.texture = texture
			bar.add_theme_stylebox_override("fill", fill)
			stat_row.add_child(bar)
			box.add_child(stat_row)
			bars.append(bar)
		var choose := Button.new()
		choose.custom_minimum_size.y = 42
		choose.pressed.connect(_garage_choose.bind(id))
		box.add_child(choose)
		var upgrades: Dictionary = {}
		for pair: Array in [["Engine", "ДВИГАТЕЛЬ"], ["Tires", "ШИНЫ"], ["Nitro", "НИТРО"]]:
			var button := Button.new()
			button.custom_minimum_size.y = 30
			button.add_theme_font_size_override("font_size", 14)
			button.pressed.connect(_garage_upgrade.bind(id, str(pair[0])))
			box.add_child(button)
			upgrades[pair[0]] = button
		var colors := HBoxContainer.new()
		colors.add_theme_constant_override("separation", 4)
		box.add_child(colors)
		for color_id: String in GameData.COLOR_IDS:
			var swatch := Button.new()
			swatch.custom_minimum_size = Vector2(30, 28)
			swatch.tooltip_text = "Цвет кузова"
			swatch.add_theme_stylebox_override("normal", _style(_catalog["colors"][color_id], WHITE, 1))
			swatch.add_theme_stylebox_override("hover", _style(_catalog["colors"][color_id], CYAN, 3))
			swatch.pressed.connect(_garage_color.bind(id, color_id))
			colors.add_child(swatch)
		_garage_cards[id] = {"choose": choose, "upgrades": upgrades, "model": model, "stats": stats, "bars": bars}
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 16)
	page.add_child(actions)
	var back: Button = _button("←  В МЕНЮ", &"back")
	actions.add_child(back)
	actions.add_child(_button("НА СТАРТ    →", &"navigate", &"RaceSetup", true))
	for direction: int in [-1, 1]:
		var browse := Button.new()
		browse.text = "← АВТО" if direction < 0 else "АВТО →"
		browse.custom_minimum_size = Vector2(170, 48)
		browse.pressed.connect(_browse_garage.bind(direction))
		actions.add_child(browse)
	_first_focus[&"Garage"] = back


func _garage_model(parent: Control, id: String) -> ProceduralCar:
	var container := SubViewportContainer.new()
	container.custom_minimum_size = Vector2(280, 120)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_STOP
	container.tooltip_text = "ЛКМ + движение: вращение · правый стик: вращение"
	container.gui_input.connect(_orbit_input.bind(id))
	container.mouse_entered.connect(_orbit_focus.bind(id))
	container.mouse_exited.connect(_orbit_leave.bind(id))
	parent.add_child(container)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(340, 160)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(viewport)
	_garage_views.append(viewport)
	var scene := Node3D.new()
	viewport.add_child(scene)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 1.25
	scene.add_child(sun)
	var ambient := WorldEnvironment.new()
	ambient.environment = Environment.new()
	ambient.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambient.environment.ambient_light_color = Color("#acc7e2")
	ambient.environment.ambient_light_energy = 0.8
	scene.add_child(ambient)
	var model := ProceduralCar.new()
	model.car_id = id
	model.build(load("res://resources/game_data.tres"))
	model.rotation.y = -0.3
	scene.add_child(model)
	var camera := Camera3D.new()
	camera.position = Vector3(5.0, 2.3, -5.0)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 6.4
	scene.add_child(camera)
	camera.look_at(Vector3(0, 0.15, 0))
	_orbit_views[id] = {"camera": camera, "viewport": viewport, "yaw": 0.785, "pitch": 0.32, "drag": false}
	return model


func _orbit_focus(id: String) -> void:
	_orbit_active = id


func _orbit_leave(id: String) -> void:
	if _orbit_active == id and not bool(_orbit_views[id]["drag"]):
		_orbit_active = ""


func _orbit_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_orbit_views[id]["drag"] = (event as InputEventMouseButton).pressed
		_orbit_active = id
	elif event is InputEventMouseMotion and bool(_orbit_views[id]["drag"]):
		_rotate_preview(id, -(event as InputEventMouseMotion).relative.x * 0.009, (event as InputEventMouseMotion).relative.y * 0.007)


func _rotate_preview(id: String, yaw_delta: float, pitch_delta: float) -> void:
	if not _orbit_views.has(id):
		return
	var state: Dictionary = _orbit_views[id]
	state["yaw"] = float(state["yaw"]) + yaw_delta
	state["pitch"] = clampf(float(state["pitch"]) + pitch_delta, -0.06, 0.95)
	var camera: Camera3D = state["camera"]
	var pitch: float = state["pitch"]
	var yaw: float = state["yaw"]
	camera.position = Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * 7.2 + Vector3.UP * 0.15
	camera.look_at(Vector3(0, 0.15, 0))
	(state["viewport"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(dt: float) -> void:
	if _current != &"Garage":
		return
	if not _orbit_active.is_empty() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_orbit_views[_orbit_active]["drag"] = false
	if _orbit_devices.is_empty():
		return
	var stick := Vector2(Input.get_joy_axis(_orbit_devices[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(_orbit_devices[0], JOY_AXIS_RIGHT_Y))
	if stick.length() < 0.18:
		return
	var id: String = _orbit_active if not _orbit_active.is_empty() else _selected_preview
	_rotate_preview(id, -stick.x * dt * 2.2, stick.y * dt * 1.5)


func _orbit_device_changed(_device: int, _connected: bool) -> void:
	_orbit_devices = Input.get_connected_joypads()


func _browse_garage(direction: int) -> void:
	_garage_scroll.scroll_horizontal += direction * 410


func _garage_choose(id: String) -> void:
	var cars: Dictionary = _root.garage_snapshot().get_value(&"cars", {})
	_send(&"select" if cars[id]["owned"] else &"buy", StringName(id))


func _garage_upgrade(id: String, upgrade: String) -> void:
	_send(&"upgrade", StringName(id), upgrade)


func _garage_color(id: String, color_id: String) -> void:
	_send(&"color", StringName(id), color_id)


func _build_race_setup() -> void:
	var page: VBoxContainer = _screen(&"RaceSetup")
	_page_header(page, "НАСТРОЙКА ЗАЕЗДА", "МАРШРУТ И СЛОЖНОСТЬ / ОДИН ЭКРАН")
	var panel: PanelContainer = _panel()
	page.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	panel.add_child(row)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 22)
	row.add_child(box)
	box.add_child(_label("ТРАССА", 16, CYAN))
	var track := OptionButton.new()
	_track_option = track
	track.custom_minimum_size = Vector2(600, 58)
	for definition: Dictionary in _catalog["tracks"]:
		var format_text: String = "%s  /  %d М  /  %d КР." % [
			definition["name"], int(definition["length_m"]), int(definition["laps"])
		]
		track.add_item(format_text)
		track.set_item_metadata(track.item_count - 1, definition["id"])
	track.item_selected.connect(_on_race_option.bind(&"track"))
	box.add_child(track)
	box.add_child(_label("СЛОЖНОСТЬ", 16, CYAN))
	var difficulty := OptionButton.new()
	_difficulty_option = difficulty
	difficulty.custom_minimum_size.y = 58
	for definition: Dictionary in _catalog["difficulties"]:
		difficulty.add_item("%s  /  НАГРАДА ×%s" % [definition["label"], str(definition["reward_multiplier"])])
		difficulty.set_item_metadata(difficulty.item_count - 1, definition["id"])
	difficulty.select(1)
	difficulty.item_selected.connect(_on_race_option.bind(&"difficulty"))
	box.add_child(difficulty)
	_variant_option = OptionButton.new()
	_variant_option.custom_minimum_size.y = 46
	for entry: Array in [["КЛАССИКА · баланс", "Classic"], ["НИТРО-ШТОРМ · ускоренное восстановление", "NitroRush"], ["ТОЧНОСТЬ · двойной бонус дрифта", "Precision"]]:
		_variant_option.add_item(entry[0])
		_variant_option.set_item_metadata(_variant_option.item_count - 1, entry[1])
	_variant_option.item_selected.connect(_on_race_option.bind(&"variant"))
	box.add_child(_variant_option)
	box.add_child(_label("ВЫ + 5 СОПЕРНИКОВ  /  МАШИНА ИЗ ГАРАЖА\nR — ПОСЛЕДНИЙ ЧЕКПОИНТ (+2 С)", 17, MUTED))
	var start: Button = _button("НА СТАРТ    →", &"start_race", null, true)
	start.custom_minimum_size.y = 60
	box.add_child(start)
	_preview = TextureRect.new()
	_preview.custom_minimum_size = Vector2(384, 256)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_preview)
	_update_preview()
	var back: Button = _button("←  В МЕНЮ", &"back")
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.add_child(back)
	_first_focus[&"RaceSetup"] = track


func _build_settings() -> void:
	var page: VBoxContainer = _screen(&"Settings")
	_page_header(page, "НАСТРОЙКИ", "ПРИМЕНЯЮТСЯ СРАЗУ / СОХРАНЯЮТСЯ АВТОМАТИЧЕСКИ")
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(tabs)
	var sound: VBoxContainer = _settings_tab(tabs, "ЗВУК")
	for pair: Array in [
		["master", "ОБЩАЯ ГРОМКОСТЬ"], ["music", "МУЗЫКА"],
		["sfx", "ЭФФЕКТЫ"], ["engine", "ДВИГАТЕЛЬ"]
	]:
		_add_slider(sound, StringName(pair[0]), pair[1])
	sound.add_child(_label("Настройте музыку, эффекты и двигатель отдельно — баланс сохраняется автоматически.", 15, MUTED))
	var video: VBoxContainer = _settings_tab(tabs, "ГРАФИКА")
	video.add_child(_button("1920 × 1080 · ПОЛНЫЙ ЭКРАН", &"full_hd", null, true))
	_add_option(video, &"window_mode", "РЕЖИМ ЭКРАНА", ["ОКНО", "БЕЗ РАМКИ", "ПОЛНЫЙ ЭКРАН"], ["windowed", "borderless", "fullscreen"])
	_add_option(video, &"resolution", "РАЗРЕШЕНИЕ", ["ПО РАЗМЕРУ МОНИТОРА", "1152 × 648", "1280 × 720", "1366 × 768", "1600 × 900", "1920 × 1080", "2560 × 1440", "3840 × 2160"],
		["desktop", "1152x648", "1280x720", "1366x768", "1600x900", "1920x1080", "2560x1440", "3840x2160"])
	video.add_child(_label("F11 — окно / полный экран. Для более плавной гонки выберите среднее качество.\nВ полном экране разрешение определяет детализацию изображения, интерфейс остаётся чётким.", 15, MUTED))
	_add_option(video, &"quality", "КАЧЕСТВО", ["НИЗКОЕ", "СРЕДНЕЕ", "ВЫСОКОЕ"], [0, 1, 2])
	_add_check(video, &"vsync", "ВЕРТИКАЛЬНАЯ СИНХРОНИЗАЦИЯ")
	_add_option(video, &"fps_limit", "ЛИМИТ FPS", ["БЕЗ ЛИМИТА", "30", "60", "120", "144", "240"], [0, 30, 60, 120, 144, 240])
	_add_check(video, &"shadows", "ТЕНИ")
	_add_check(video, &"post", "ПОСТОБРАБОТКА")
	_add_check(video, &"motion_blur", "РАЗМЫТИЕ В ДВИЖЕНИИ")
	_add_check(video, &"shake", "ТРЯСКА КАМЕРЫ")
	var driving: VBoxContainer = _settings_tab(tabs, "УПРАВЛЕНИЕ")
	_add_check(driving, &"tc", "КОНТРОЛЬ ТЯГИ · TC")
	_add_check(driving, &"abs", "АНТИБЛОКИРОВОЧНАЯ СИСТЕМА · ABS")
	_add_option(driving, &"units", "СКОРОСТЬ", ["КМ/Ч", "MPH"], ["kmh", "mph"])
	_add_check(driving, &"minimap", "МИНИКАРТА")
	driving.add_child(_label("WASD / СТРЕЛКИ — РУЛЬ И ПЕДАЛИ\nПРОБЕЛ — РУЧНИК   SHIFT — НИТРО\nR — ВОЗВРАТ   C — КАМЕРА   ESC — ПАУЗА", 18, MUTED))
	driving.add_child(_label("Все параметры применяются сразу, в том числе во время паузы.", 15, MUTED))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 18)
	page.add_child(actions)
	var back: Button = _button("←  НАЗАД", &"back", null, true)
	actions.add_child(back)
	actions.add_child(_button("ПО УМОЛЧАНИЮ", &"reset_settings"))
	_first_focus[&"Settings"] = back


func _settings_tab(tabs: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)
	return box


func _add_slider(parent: VBoxContainer, key: StringName, title: String) -> void:
	var box := VBoxContainer.new()
	parent.add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	var label: Label = _label(title, 17, WHITE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var value_label: Label = _label("", 17, CYAN)
	row.add_child(value_label)
	_slider_labels[key] = value_label
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.custom_minimum_size.y = 28
	slider.value_changed.connect(_on_slider_changed.bind(key))
	box.add_child(slider)
	_settings_controls[key] = slider


func _add_check(parent: VBoxContainer, key: StringName, title: String) -> void:
	var check := CheckButton.new()
	check.text = title
	check.custom_minimum_size.y = 36
	check.toggled.connect(_on_check_changed.bind(key))
	parent.add_child(check)
	_settings_controls[key] = check


func _add_option(parent: VBoxContainer, key: StringName, title: String, labels: Array, values: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	parent.add_child(row)
	var label: Label = _label(title, 17, WHITE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(290, 42)
	for index: int in labels.size():
		option.add_item(labels[index])
		option.set_item_metadata(index, values[index])
	option.item_selected.connect(_on_option_changed.bind(key))
	row.add_child(option)
	_settings_controls[key] = option


func _build_loading() -> void:
	var page: VBoxContainer = _screen(&"Loading")
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(spacer)
	page.add_child(_label("APEX RUSH", 64, WHITE))
	_loading_text = _label("ЗАПУСК", 20, CYAN)
	page.add_child(_loading_text)
	_loading_bar = ProgressBar.new()
	_loading_bar.custom_minimum_size = Vector2(400, 12)
	_loading_bar.show_percentage = false
	page.add_child(_loading_bar)
	var lower := Control.new()
	lower.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(lower)


func _page_header(page: VBoxContainer, title: String, subtitle: String) -> void:
	page.add_child(_label(title, 40, WHITE))
	page.add_child(_label(subtitle, 15, CYAN))


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, action: StringName, value: Variant = null, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(300, 52)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if primary:
		button.add_theme_stylebox_override("normal", _style(CYAN, CYAN, 2))
		button.add_theme_stylebox_override("hover", _style(Color("#9cfff3"), WHITE, 2))
		button.add_theme_stylebox_override("pressed", _style(Color("#32bcb8"), WHITE, 2))
		button.add_theme_color_override("font_color", INK)
		button.add_theme_color_override("font_hover_color", INK)
		button.add_theme_color_override("font_pressed_color", INK)
		button.add_theme_color_override("font_focus_color", INK)
	button.pressed.connect(_on_button.bind(action, value))
	return button


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style: StyleBoxFlat = _style(Color(0.035, 0.045, 0.10, 0.65), Color(0.55, 0.75, 0.85, 0.20), 1)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _hud_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _style(Color(0.015, 0.025, 0.04, 0.20), Color(0.4, 0.9, 1, 0.38), 0)
	style.border_width_left = 2
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	style.set_corner_radius_all(6)
	style.shadow_size = 0
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _style(background: Color, border: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(width)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	if border.a > 0.0:
		style.shadow_color = Color(border, 0.08)
		style.shadow_size = 5
	return style


func _make_theme() -> Theme:
	var result: Theme = load("res://resources/ui/neon_theme.tres")
	return result


func _show_screen(screen: StringName) -> void:
	_current = screen
	_menu_feature.visible = screen == &"MainMenu"
	_background.visible = screen not in [&"RaceHUD", &"Pause"] and not (screen == &"Settings" and get_tree().paused)
	_garage_backdrop.visible = screen == &"Garage"
	if screen == &"Garage":
		_prepare_garage_backdrop()
	if screen != &"Results" and is_instance_valid(_reward_tween):
		_reward_tween.kill()
	for viewport: SubViewport in _garage_views:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if screen == &"Garage" else SubViewport.UPDATE_DISABLED
	_shell.visible = screen != &"RaceHUD"
	_drive_overlay.visible = screen == &"RaceHUD"
	if screen == &"RaceHUD":
		get_viewport().gui_release_focus()
		_on_race(_root.race_snapshot())
	elif screen == &"Results":
		_on_result(_root.result_snapshot())
	elif screen == &"RaceSetup":
		var config: Dictionary = _root.race_config_snapshot()
		for option: OptionButton in [_track_option, _difficulty_option, _variant_option]:
			var key: String = "track" if option == _track_option else ("variant" if option == _variant_option else "difficulty")
			for i: int in option.item_count:
				if option.get_item_metadata(i) == config[key]:
					option.select(i)
		_update_preview()
	queue_redraw()
	for key: StringName in _screens:
		_screens[key].visible = key == screen
	if _first_focus.has(screen):
		_first_focus[screen].call_deferred("grab_focus")
	if is_instance_valid(_transition):
		_transition.kill()
	for page: Control in _screens.values():
		page.modulate.a = 1.0
		page.position = Vector2.ZERO
	if _screens.has(screen):
		var page: Control = _screens[screen]
		page.modulate.a = 0.0
		page.position.x = 22.0
		_transition = create_tween().set_parallel(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_transition.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_transition.tween_property(page, "modulate:a", 1.0, 0.3)
		_transition.tween_property(page, "position:x", 0.0, 0.3)


func _sync_settings(state: GameData.SettingsData) -> void:
	_mph = state.get_value(&"units", "kmh") == "mph"
	_minimap = bool(state.get_value(&"minimap", true))
	queue_redraw()
	for key: StringName in _settings_controls:
		var control: Control = _settings_controls[key]
		var value: Variant = state.get_value(key)
		control.set_block_signals(true)
		if control is HSlider:
			control.value = float(value)
			_slider_labels[key].text = "%d%%" % roundi(float(value) * 100.0)
		elif control is CheckButton:
			control.button_pressed = bool(value)
		elif control is OptionButton:
			for index: int in control.item_count:
				if control.get_item_metadata(index) == value:
					control.select(index)
					break
		control.set_block_signals(false)
	_on_hud(_root.hud_snapshot())


func _sync_garage(state: GameData.GarageState) -> void:
	_selected_preview = str(state.get_value(&"selected_car", "Vesper"))
	_credit_label.text = "%d CR" % int(state.get_value(&"credits", 0))
	var cars: Dictionary = state.get_value(&"cars", {})
	var data: GameData = load("res://resources/game_data.tres")
	for viewport: SubViewport in _garage_views:
		if _current == &"Garage":
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	for id: String in _garage_cards:
		var card: Dictionary = _garage_cards[id]
		var owned: Dictionary = cars[id]
		var definition: Dictionary = data.car_definition(id)
		var button: Button = card["choose"]
		button.text = "ВЫБРАНА" if state.get_value(&"selected_car") == id else ("ВЫБРАТЬ" if owned["owned"] else "КУПИТЬ · %d CR" % int(definition["price"]))
		button.disabled = state.get_value(&"selected_car") == id
		(card["model"] as ProceduralCar).set_color(str(owned["color"]))
		var levels: Dictionary = owned["upgrades"]
		var bars: Array = card["bars"]
		(bars[0] as ProgressBar).value = float(definition["max_speed_kph"]) * (1.0 + int(levels["Engine"]) * 0.028) / 300.0
		(bars[1] as ProgressBar).value = clampf(1.0 - float(definition["zero_to_hundred"]) / (1.0 + int(levels["Engine"]) * 0.08) / 12.0, 0, 1)
		(bars[2] as ProgressBar).value = float(definition["grip"]) * (1.0 + int(levels["Tires"]) * 0.06)
		if bool(owned["owned"]) and not button.disabled:
			button.add_theme_stylebox_override("normal", _style(Color(0, 0.40, 0.47, 0.9), CYAN, 1))
		(card["stats"] as Label).text = "%d КМ/Ч  ·  0–100 %.1f С\nСЦЕПЛЕНИЕ %.2f  ·  %s" % [
			int(float(definition["max_speed_kph"]) * (1.0 + int(levels["Engine"]) * 0.028)),
			float(definition["zero_to_hundred"]) / (1.0 + int(levels["Engine"]) * 0.08),
			float(definition["grip"]) * (1.0 + int(levels["Tires"]) * 0.06), definition["drive"]]
		for key: String in card["upgrades"]:
			var level: int = int(levels[key])
			var upgrade_button: Button = card["upgrades"][key]
			var title: String = {"Engine": "ДВИГАТЕЛЬ", "Tires": "ШИНЫ", "Nitro": "НИТРО"}[key]
			upgrade_button.text = "%s %d/3 · %s" % [title, level, "МАКС." if level >= 3 else "%d CR" % SaveService.upgrade_cost(data, id, level)]
			upgrade_button.disabled = not owned["owned"] or level >= 3


func _on_loading(state: GameData.LoadingState) -> void:
	_loading_bar.value = state.progress * 100.0
	_loading_text.text = "%s   %d%%" % [state.message.to_upper(), roundi(state.progress * 100.0)]


func _on_button(action: StringName, value: Variant) -> void:
	_send(action, &"", value)


func _on_slider_changed(value: float, key: StringName) -> void:
	_send(&"setting", key, value)


func _on_check_changed(value: bool, key: StringName) -> void:
	_send(&"setting", key, value)


func _on_option_changed(index: int, key: StringName) -> void:
	var option: OptionButton = _settings_controls[key]
	_send(&"setting", key, option.get_item_metadata(index))


func _send(action: StringName, key: StringName = &"", value: Variant = null) -> void:
	_root.CommandRequested.emit(GameData.UICommand.new(action, key, value))


func _show_notice(message: String) -> void:
	_notice.text = message
	_drive_notice.text = message
	_notice_timer.start()
	if message.contains("Недостаточно") or message.contains("купите") or message.contains("ошиб"):
		_root.CommandRequested.emit(GameData.UICommand.new(&"ui_sound", &"error"))
		_notice.modulate = PINK
	else:
		_notice.modulate = CYAN


func _wire_feedback(node: Node) -> void:
	if node is BaseButton:
		var button := node as BaseButton
		button.mouse_entered.connect(_on_hover.bind(button))
		button.focus_entered.connect(_on_hover.bind(button))
		button.mouse_exited.connect(_on_unhover.bind(button))
		button.pressed.connect(_on_ui_click)
	for child: Node in node.get_children():
		_wire_feedback(child)


func _on_ui_click() -> void:
	_root.CommandRequested.emit(GameData.UICommand.new(&"ui_sound", &"ui"))


func _on_hover(button: BaseButton) -> void:
	if button.disabled or not button.is_visible_in_tree():
		return
	var now: int = Time.get_ticks_msec()
	if now - _hover_time > 65:
		_root.CommandRequested.emit(GameData.UICommand.new(&"ui_sound", &"hover"))
		_hover_time = now
	var tween: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(button, "self_modulate", Color(1.18, 1.18, 1.18), 0.14)


func _on_unhover(button: BaseButton) -> void:
	var tween: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(button, "self_modulate", Color.WHITE, 0.14)


func _clear_notice() -> void:
	_notice.text = ""
	_drive_notice.text = ""


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		if _current != &"MainMenu" and _current != &"Loading":
			_send(&"pause" if _current == &"RaceHUD" else &"back")
			get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_orbit_device_changed):
		Input.joy_connection_changed.disconnect(_orbit_device_changed)
	for tween: Tween in [_transition, _reward_tween, _drift_tween, _nitro_pulse]:
		if is_instance_valid(tween):
			tween.kill()
	if not is_instance_valid(_root):
		return
	_root.ScreenChanged.disconnect(_show_screen)
	_root.LoadingChanged.disconnect(_on_loading)
	_root.SettingsChanged.disconnect(_sync_settings)
	_root.GarageChanged.disconnect(_sync_garage)
	_root.NoticeRaised.disconnect(_show_notice)
	_root.HudChanged.disconnect(_on_hud)
	_root.RaceStateChanged.disconnect(_on_race)
	_root.RaceFinished.disconnect(_on_result)


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	if _current == &"RaceHUD":
		if _minimap and _map_points.size() > 1 and _minimap_panel != null:
			var scale_factor: Vector2 = size / Vector2(1600, 900)
			var offset := Vector2(1320, 110)
			draw_set_transform(Vector2.ZERO, 0.0, scale_factor)
			draw_style_box(_minimap_panel, Rect2(offset, Vector2(220, 220)))
			draw_set_transform(offset * scale_factor, 0.0, scale_factor)
			draw_polyline(_map_points, Color(0.015, 0.025, 0.04, 0.5), 7.0, true)
			draw_polyline(_map_points, Color(0.85, 0.95, 1, 0.85), 2.0, true)
			for i: int in _map_cars.size():
				if i == 5:
					draw_circle(_map_cars[i], 9.0, Color(0, 1, 1, 0.16))
				draw_circle(_map_cars[i], 4.8 if i == 5 else 3.2, CYAN if i == 5 else PINK)
		return
	if _current == &"Pause" or (_current == &"Settings" and get_tree().paused):
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.008, 0.016, 0.045, 0.87))


func _build_drive() -> void:
	_drive_overlay = Control.new()
	_drive_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drive_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_drive_overlay)
	var status: PanelContainer = _hud_panel()
	status.position = Vector2(42, 32)
	status.custom_minimum_size = Vector2(320, 120)
	_drive_overlay.add_child(status)
	var timing := VBoxContainer.new()
	timing.add_theme_constant_override("separation", 5)
	status.add_child(timing)
	var positions := HBoxContainer.new()
	positions.add_theme_constant_override("separation", 24)
	timing.add_child(positions)
	_position_label = _label("6 / 6", 36, WHITE)
	positions.add_child(_position_label)
	_lap_label = _label("КРУГ 1 / 3", 15, CYAN)
	_lap_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	positions.add_child(_lap_label)
	_race_title = _label("", 14, MUTED)
	timing.add_child(_race_title)
	_distance_label = _label("", 12, WHITE)
	timing.add_child(_distance_label)
	_turn_label = _label("", 20, WHITE)
	_turn_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_turn_label.offset_left = -250
	_turn_label.offset_right = 250
	_turn_label.offset_top = 42
	_turn_label.offset_bottom = 82
	_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drive_overlay.add_child(_turn_label)
	var pause_button: Button = _button("Ⅱ  ESC", &"pause")
	pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pause_button.offset_left = -166
	pause_button.offset_right = -42
	pause_button.offset_top = 32
	pause_button.offset_bottom = 76
	pause_button.custom_minimum_size = Vector2(124, 44)
	pause_button.add_theme_stylebox_override("normal", _style(Color(0.02, 0.03, 0.05, 0.16), Color(1, 1, 1, 0.2), 0))
	_drive_overlay.add_child(pause_button)
	_drive_notice = _label("", 17, PINK)
	_drive_notice.position = Vector2(50, 210)
	_drive_overlay.add_child(_drive_notice)
	_countdown = _label("", 86, WHITE)
	_countdown.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_countdown.offset_left = -300
	_countdown.offset_right = 300
	_countdown.offset_top = 145
	_countdown.offset_bottom = 260
	_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown.add_theme_color_override("font_outline_color", Color(0, 0.55, 0.65, 0.8))
	_countdown.add_theme_constant_override("outline_size", 6)
	_drive_overlay.add_child(_countdown)
	_drift_label = _label("", 38, CYAN)
	_drift_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_drift_label.offset_left = -340
	_drift_label.offset_right = 340
	_drift_label.offset_top = -160
	_drift_label.offset_bottom = -95
	_drift_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drift_label.add_theme_constant_override("outline_size", 5)
	_drift_label.add_theme_color_override("font_outline_color", Color("#0a1b2d"))
	_drive_overlay.add_child(_drift_label)
	var telemetry: PanelContainer = _hud_panel()
	telemetry.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	telemetry.offset_left = 42
	telemetry.offset_right = 580
	telemetry.offset_top = -135
	telemetry.offset_bottom = -32
	_drive_overlay.add_child(telemetry)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 8)
	telemetry.add_child(info)
	_race_extras = _label("", 13, CYAN)
	info.add_child(_race_extras)
	_activity_label = _label("", 14, WHITE)
	_activity_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_activity_label)
	_challenge_label = _label("", 11, MUTED)
	_challenge_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_challenge_label)
	var speed_panel: PanelContainer = _hud_panel()
	speed_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_panel.offset_left = -310
	speed_panel.offset_right = -42
	speed_panel.offset_top = -267
	speed_panel.offset_bottom = -32
	_drive_overlay.add_child(speed_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	speed_panel.add_child(box)
	_drive_status = _label("", 12, CYAN)
	box.add_child(_drive_status)
	_gauge = Control.new()
	_gauge.custom_minimum_size = Vector2(228, 130)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_gauge)
	_gauge.draw.connect(_draw_gauge)
	_drive_speed = _label("000", 64, WHITE)
	_drive_speed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drive_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drive_speed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_gauge.add_child(_drive_speed)
	_speed_unit = _label("КМ/Ч", 12, MUTED)
	_speed_unit.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_speed_unit.offset_left = -100
	_speed_unit.offset_right = 100
	_speed_unit.offset_top = -23
	_speed_unit.offset_bottom = -3
	_speed_unit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gauge.add_child(_speed_unit)
	_drive_gear = _label("1  /  900 RPM", 16, WHITE)
	_drive_gear.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_drive_gear)
	_nitro_bar = ProgressBar.new()
	_nitro_bar.max_value = 100
	_nitro_bar.show_percentage = false
	_nitro_bar.custom_minimum_size.y = 6
	box.add_child(_nitro_bar)
	_drive_details = _label("НИТРО 100 / АСФАЛЬТ", 12, MUTED)
	box.add_child(_drive_details)
	_style_hud_text(_drive_overlay)


func _style_hud_text(node: Node) -> void:
	if node is Label:
		(node as Label).add_theme_color_override("font_shadow_color", Color(0.005, 0.01, 0.02, 0.85))
		(node as Label).add_theme_constant_override("shadow_offset_x", 1)
		(node as Label).add_theme_constant_override("shadow_offset_y", 2)
	for child: Node in node.get_children():
		_style_hud_text(child)


func _draw_gauge() -> void:
	var center := Vector2(_gauge.size.x * 0.5, 65)
	var radius: float = 61.0
	var start: float = deg_to_rad(155)
	var finish: float = deg_to_rad(385)
	_gauge.draw_arc(center, radius, start, finish, 80, Color(0, 1, 1, 0.08), 14, true)
	_gauge.draw_arc(center, radius, start, finish, 80, Color("#21364c"), 4, true)
	if _speed_fraction > 0.0:
		_gauge.draw_arc(center, radius, start, lerpf(start, finish, _speed_fraction), 80, PINK if _rpm_fraction > 0.86 else CYAN, 5, true)
	for i: int in 16:
		var angle: float = lerpf(start, finish, i / 15.0)
		var direction := Vector2(cos(angle), sin(angle))
		_gauge.draw_line(center + direction * 69, center + direction * (74 if i % 3 == 0 else 71), MUTED, 1.0, true)


func _build_pause() -> void:
	var page: VBoxContainer = _screen(&"Pause")
	_page_header(page, "ПАУЗА", "APEX RUSH / ВРЕМЯ ОСТАНОВЛЕНО")
	var resume: Button = _button("ПРОДОЛЖИТЬ    →", &"resume", null, true)
	page.add_child(resume)
	page.add_child(_button("ЗАНОВО", &"restart"))
	page.add_child(_button("НАСТРОЙКИ", &"navigate", &"Settings"))
	page.add_child(_button("В ГЛАВНОЕ МЕНЮ", &"return_menu"))
	_first_focus[&"Pause"] = resume


func _on_hud(state: GameData.HudState) -> void:
	if _drive_speed == null:
		return
	var speed: int = roundi(state.speed_kph * (0.621371 if _mph else 1.0))
	_drive_speed.text = "%03d" % speed
	_speed_unit.text = "MPH" if _mph else "КМ/Ч"
	_rpm_fraction = clampf((state.rpm - 900.0) / 6600.0, 0, 1)
	_speed_fraction = clampf(state.speed_kph / 300.0, 0, 1)
	_gauge.queue_redraw()
	_drive_gear.text = "%s  /  %d RPM" % ["R" if state.gear < 0 else str(state.gear), roundi(state.rpm)]
	_drive_status.text = "НИТРО АКТИВНО" if state.boosting else ("ДРИФТ" if state.drifting else "APEX / ТЕЛЕМЕТРИЯ")
	_drive_status.modulate = PINK if state.drifting else WHITE
	_nitro_bar.value = state.nitro
	if state.boosting != _nitro_active:
		_nitro_active = state.boosting
		if is_instance_valid(_nitro_pulse):
			_nitro_pulse.kill()
		_nitro_bar.modulate = Color.WHITE
		if _nitro_active:
			_nitro_pulse = create_tween().set_loops()
			_nitro_pulse.tween_property(_nitro_bar, "modulate", Color(1.5, 1.5, 1.5), 0.22)
			_nitro_pulse.tween_property(_nitro_bar, "modulate", Color.WHITE, 0.22)
	var surface_name: String = "АСФАЛЬТ"
	match state.surface:
		&"Dirt": surface_name = "ГРУНТ"
		&"Grass": surface_name = "ТРАВА"
		&"Oil": surface_name = "МАСЛО"
	_drive_details.text = "НИТРО %d%%  ·  %s" % [roundi(state.nitro), surface_name]


func _on_race_option(index: int, key: StringName) -> void:
	var option: OptionButton = _track_option if key == &"track" else (_variant_option if key == &"variant" else _difficulty_option)
	_send(&"race_config", key, option.get_item_metadata(index))
	_update_preview()


func _update_preview() -> void:
	if _preview == null:
		return
	var definition: Dictionary = _catalog["tracks"][_track_option.selected]
	var path: String = str(definition.get("preview", ""))
	if ResourceLoader.exists(path):
		_preview.texture = load(path) as Texture2D


func _on_race(state: GameData.RaceState) -> void:
	_position_label.text = "%d / %d" % [int(state.get_value(&"place", 6)), int(state.get_value(&"total", 6))]
	_lap_label.text = "КРУГ %d / %d" % [int(state.get_value(&"lap", 1)), int(state.get_value(&"laps", 3))]
	_distance_label.text = "ДО ФИНИША %.2f КМ" % (float(state.get_value(&"distance_left", 0)) / 1000.0)
	_challenge_label.text = str(state.get_value(&"challenge", ""))
	var turn: float = float(state.get_value(&"next_turn", 0))
	_turn_label.text = ("‹  ЛЕВЫЙ ПОВОРОТ" if turn > 0 else "ПРАВЫЙ ПОВОРОТ  ›") if absf(turn) > 18 else "↑  ПРЯМАЯ"
	_activity_label.text = str(state.get_value(&"activity", ""))
	_map_points = state.get_value(&"map", PackedVector2Array())
	_map_cars = state.get_value(&"map_cars", PackedVector2Array())
	_race_extras.text = "%d CR   ·   ДРИФТ %d   ·   РЕКОРД %s%s" % [
		int(state.get_value(&"coins", 0)), int(state.get_value(&"drift_score", 0)),
		_time_text(float(state.get_value(&"best_lap", 0.0))),
		"   ·   СЛИПСТРИМ" if bool(state.get_value(&"slipstream", false)) else ""]
	var chain: int = int(state.get_value(&"drift_chain", 0))
	_drift_label.text = "ДРИФТ  +%d" % chain if chain > 0 else ""
	if chain > _last_drift:
		if is_instance_valid(_drift_tween):
			_drift_tween.kill()
		_drift_label.pivot_offset = _drift_label.size * 0.5
		_drift_label.scale = Vector2.ONE * 1.08
		_drift_tween = create_tween()
		_drift_tween.tween_property(_drift_label, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_last_drift = chain
	queue_redraw()
	_race_title.text = "%s\n%s  ·  КРУГ %s" % [
		{"SunsetLoop": "Sunset Loop", "HarborSprint": "Harbor Sprint"}.get(str(state.get_value(&"track", "")), ""),
		_time_text(float(state.get_value(&"time", 0.0))), _time_text(float(state.get_value(&"lap_time", 0.0)))]
	if state.phase == &"Countdown":
		_countdown.text = str(state.get_value(&"countdown", 3))
	elif bool(state.get_value(&"go", false)):
		_countdown.text = "МАРШ!"
	elif bool(state.get_value(&"wrong_way", false)):
		_countdown.text = "НЕ ТУДА!"
	else:
		_countdown.text = ""
	if _last_countdown != _countdown.text:
		_last_countdown = _countdown.text
		_countdown.pivot_offset = _countdown.size * 0.5
		_countdown.scale = Vector2.ONE * 1.12
		create_tween().tween_property(_countdown, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _build_results() -> void:
	var page: VBoxContainer = _screen(&"Results")
	_page_header(page, "ФИНИШ", "APEX RUSH / РЕЗУЛЬТАТ ЗАЕЗДА")
	_result_title = _label("", 28, CYAN)
	page.add_child(_result_title)
	var table := VBoxContainer.new()
	table.add_theme_constant_override("separation", 4)
	page.add_child(table)
	var header := HBoxContainer.new()
	table.add_child(header)
	for i: int in 4:
		var caption: Label = _label(["МЕСТО", "ПИЛОТ", "ВРЕМЯ", "ШТРАФ"][i], 12, MUTED)
		caption.custom_minimum_size.x = [110, 340, 330, 180][i]
		header.add_child(caption)
	for i: int in 6:
		var stripe := PanelContainer.new()
		stripe.add_theme_stylebox_override("panel", _style(Color("#0e1b30") if i % 2 else Color("#112339"), Color(0, 1, 1, 0.1), 1))
		table.add_child(stripe)
		_result_stripes.append(stripe)
		var row := HBoxContainer.new()
		stripe.add_child(row)
		var cells: Array = []
		for j: int in 4:
			var cell: Label = _label("", 16, WHITE)
			cell.custom_minimum_size.x = [90, 340, 330, 180][j]
			row.add_child(cell)
			cells.append(cell)
		_result_cells.append(cells)
	_reward_text = _label("", 14, MUTED)
	page.add_child(_reward_text)
	_reward_counter = _label("+0 CR", 34, CYAN)
	page.add_child(_reward_counter)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 20)
	page.add_child(buttons)
	var restart_button: Button = _button("↻  ЕЩЁ РАЗ", &"restart", null, true)
	buttons.add_child(restart_button)
	buttons.add_child(_button("◇  ГАРАЖ", &"results_garage"))
	buttons.add_child(_button("⌂  МЕНЮ", &"return_menu"))
	_first_focus[&"Results"] = restart_button


func _on_result(result: GameData.RaceResult) -> void:
	var rewards: Dictionary = result.get_value(&"rewards", {})
	_reward_text.text = "МЕСТО %d CR  +  МОНЕТЫ %d CR  +  ДРИФТ %d CR  +  ЧИСТЫЕ КРУГИ %d CR\nАКТИВНОСТИ +%d CR   ·   ПРОГРЕСС СОХРАНЁН" % [
		int(rewards.get("placement", 0)), int(rewards.get("coins", 0)), int(rewards.get("drift", 0)),
		int(rewards.get("clean", 0)), int(rewards.get("activities", 0))]
	_result_title.text = "МЕСТО %d/6   ·   %s   ·   ЛУЧШИЙ КРУГ %s   ·   +%.0f С" % [
		result.place, _time_text(float(result.get_value(&"time", 0.0))),
		_time_text(float(result.get_value(&"best_lap", 0.0))), result.get_value(&"penalty", 0.0)]
	var rows: Array = result.get_value(&"rows", [])
	for i: int in _result_stripes.size():
		_result_stripes[i].visible = i < rows.size()
		if i >= rows.size():
			continue
		var row: Dictionary = rows[i]
		var cells: Array = _result_cells[i]
		(cells[0] as Label).text = "%02d" % (i + 1)
		(cells[1] as Label).text = str(row["name"])
		(cells[2] as Label).text = _time_text(float(row["time"])) if row["finished"] else "В ГОНКЕ"
		(cells[3] as Label).text = "+%.0f С" % float(row["penalty"])
		_result_stripes[i].modulate = CYAN if str(row["name"]) == "ВЫ" else Color.WHITE
	_reward_target = result.reward
	if _current == &"Results":
		_animate_reward()


func _animate_reward() -> void:
	if is_instance_valid(_reward_tween):
		_reward_tween.kill()
	_reward_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_reward_tween.tween_method(_set_reward_count, 0.0, float(_reward_target), 1.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_reward_count(amount: float) -> void:
	_reward_counter.text = "+%d CR  /  ЗАЧИСЛЕНО" % roundi(amount)


func _time_text(seconds: float) -> String:
	var centiseconds: int = roundi(seconds * 100.0)
	return "%02d:%02d.%02d" % [centiseconds / 6000, (centiseconds / 100) % 60, centiseconds % 100]
