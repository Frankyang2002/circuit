extends RefCounted
class_name GameSettings

## Persistent player options. Single source of truth for Options menu + runtime apply.

const SAVE_PATH := "user://game_settings.save"
## Keep version stable; new keys merge with defaults via apply_dictionary.
const SAVE_VERSION: int = 1

const BuildConfigScript = preload("res://scripts/build/build_config.gd")

const BUS_MASTER := &"Master"
const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"

enum WindowMode {
	WINDOWED,
	BORDERLESS,
	FULLSCREEN,
}

enum ScreenShakeMode {
	OFF,
	LOW,
	NORMAL,
	HIGH,
}

enum GridVisibilityMode {
	LOW,
	NORMAL,
	HIGH,
}

enum FlowAnimationsMode {
	OFF,
	LOW,
	NORMAL,
	HIGH,
}

enum DefaultGameSpeed {
	SLOW,
	NORMAL,
	FAST,
}

const RESOLUTION_OPTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

const FPS_LIMIT_OPTIONS: Array[int] = [30, 60, 120, 144, 0] ## 0 = unlimited
const UI_SCALE_OPTIONS: Array[float] = [0.8, 0.9, 1.0, 1.1, 1.25]

var master_volume: float = 1.0
var music_volume: float = 0.9
var sfx_volume: float = 1.0

var window_mode: int = WindowMode.WINDOWED
var resolution_index: int = 2 ## 1920x1080
var vsync: bool = true
var fps_limit: int = 120
var ui_scale: float = 1.0
var screen_shake: int = ScreenShakeMode.NORMAL

var default_game_speed: int = DefaultGameSpeed.NORMAL
var grid_visibility: int = GridVisibilityMode.NORMAL
var flow_animations: int = FlowAnimationsMode.NORMAL
var pause_on_focus_loss: bool = true
var high_contrast_grid: bool = false
## Tutorial ids marked true once dismissed (merge-safe; missing keys = unseen).
var seen_tutorials: Dictionary = {}

## Legacy alias used by older tests / callers.
var fullscreen: bool:
	get:
		return window_mode == WindowMode.FULLSCREEN
	set(value):
		window_mode = WindowMode.FULLSCREEN if value else WindowMode.WINDOWED

static var _cached = null
static var save_path: String = SAVE_PATH


static func use_test_path(path: String = "user://game_settings_test.save") -> void:
	save_path = path
	_cached = null


static func restore_default_path() -> void:
	save_path = SAVE_PATH
	_cached = null


static func reset_for_tests() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	_cached = null


static func get_settings():
	if _cached == null:
		_cached = load_settings()
	return _cached


static func reset_cache() -> void:
	_cached = null


static func defaults():
	return new()


static func load_settings():
	var settings = defaults()
	if not FileAccess.file_exists(save_path):
		return settings
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return settings
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return settings
	var data: Dictionary = parsed
	if int(data.get("save_version", 0)) != SAVE_VERSION:
		return settings
	settings.apply_dictionary(data)
	return settings


func save() -> bool:
	var payload := to_dictionary()
	payload["save_version"] = SAVE_VERSION
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	_cached = self
	return true


func to_dictionary() -> Dictionary:
	return {
		"master_volume": master_volume,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"window_mode": _window_mode_key(window_mode),
		"fullscreen": fullscreen,
		"resolution_index": resolution_index,
		"vsync": vsync,
		"fps_limit": fps_limit,
		"ui_scale": ui_scale,
		"screen_shake": _screen_shake_key(screen_shake),
		"default_game_speed": _default_speed_key(default_game_speed),
		"grid_visibility": _grid_visibility_key(grid_visibility),
		"flow_animations": _flow_animations_key(flow_animations),
		"pause_on_focus_loss": pause_on_focus_loss,
		"high_contrast_grid": high_contrast_grid,
		"seen_tutorials": seen_tutorials.duplicate(true),
	}


func apply_dictionary(data: Dictionary) -> void:
	master_volume = clampf(float(data.get("master_volume", master_volume)), 0.0, 1.0)
	music_volume = clampf(float(data.get("music_volume", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(data.get("sfx_volume", sfx_volume)), 0.0, 1.0)

	if data.has("window_mode"):
		window_mode = _parse_window_mode(data.get("window_mode"))
	elif data.has("fullscreen"):
		window_mode = WindowMode.FULLSCREEN if bool(data.get("fullscreen")) else WindowMode.WINDOWED

	resolution_index = clampi(int(data.get("resolution_index", resolution_index)), 0, RESOLUTION_OPTIONS.size() - 1)
	vsync = bool(data.get("vsync", vsync))
	fps_limit = _normalize_fps_limit(int(data.get("fps_limit", fps_limit)))
	ui_scale = _nearest_ui_scale(float(data.get("ui_scale", ui_scale)))

	if data.has("screen_shake"):
		screen_shake = _parse_screen_shake(data.get("screen_shake"))
	screen_shake = clampi(screen_shake, ScreenShakeMode.OFF, ScreenShakeMode.HIGH)

	if data.has("default_game_speed"):
		default_game_speed = _parse_default_speed(data.get("default_game_speed"))
	default_game_speed = clampi(default_game_speed, DefaultGameSpeed.SLOW, DefaultGameSpeed.FAST)

	if data.has("grid_visibility"):
		grid_visibility = _parse_grid_visibility(data.get("grid_visibility"))
	grid_visibility = clampi(grid_visibility, GridVisibilityMode.LOW, GridVisibilityMode.HIGH)

	if data.has("flow_animations"):
		flow_animations = _parse_flow_animations(data.get("flow_animations"))
	flow_animations = clampi(flow_animations, FlowAnimationsMode.OFF, FlowAnimationsMode.HIGH)

	pause_on_focus_loss = bool(data.get("pause_on_focus_loss", pause_on_focus_loss))
	high_contrast_grid = bool(data.get("high_contrast_grid", high_contrast_grid))
	seen_tutorials = _parse_seen_tutorials(data.get("seen_tutorials", seen_tutorials))


func has_seen_tutorial(tutorial_id: String) -> bool:
	if tutorial_id.is_empty():
		return false
	return bool(seen_tutorials.get(tutorial_id, false))


func mark_tutorial_seen(tutorial_id: String) -> void:
	if tutorial_id.is_empty():
		return
	seen_tutorials[tutorial_id] = true


func clear_seen_tutorial(tutorial_id: String) -> void:
	if tutorial_id.is_empty():
		return
	seen_tutorials.erase(tutorial_id)


func clear_all_seen_tutorials() -> void:
	seen_tutorials.clear()


func reset_to_defaults() -> void:
	var fresh = defaults()
	master_volume = fresh.master_volume
	music_volume = fresh.music_volume
	sfx_volume = fresh.sfx_volume
	window_mode = fresh.window_mode
	resolution_index = fresh.resolution_index
	vsync = fresh.vsync
	fps_limit = fresh.fps_limit
	ui_scale = fresh.ui_scale
	screen_shake = fresh.screen_shake
	default_game_speed = fresh.default_game_speed
	grid_visibility = fresh.grid_visibility
	flow_animations = fresh.flow_animations
	pause_on_focus_loss = fresh.pause_on_focus_loss
	high_contrast_grid = fresh.high_contrast_grid
	seen_tutorials = fresh.seen_tutorials.duplicate(true)


func apply_all() -> void:
	apply_audio()
	apply_display()
	apply_ui_scale()
	notify_visual_settings_changed()


func apply_audio() -> void:
	_set_bus_volume(BUS_MASTER, master_volume)
	_set_bus_volume(BUS_MUSIC, music_volume)
	_set_bus_volume(BUS_SFX, sfx_volume)


func apply_display() -> void:
	match window_mode:
		WindowMode.FULLSCREEN:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		WindowMode.BORDERLESS:
			## Borderless fullscreen window covering the current display.
			var screen := DisplayServer.window_get_current_screen()
			var screen_pos := DisplayServer.screen_get_position(screen)
			var screen_size := DisplayServer.screen_get_size(screen)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_size(screen_size)
			DisplayServer.window_set_position(screen_pos)
		_:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var size := get_resolution_size()
			DisplayServer.window_set_size(size)
			var screen := DisplayServer.window_get_current_screen()
			var screen_size := DisplayServer.screen_get_size(screen)
			var origin := DisplayServer.screen_get_position(screen) + ((screen_size - size) / 2)
			DisplayServer.window_set_position(origin)

	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)
	## 0 disables the explicit FPS cap (unlimited).
	Engine.max_fps = 0 if fps_limit <= 0 else fps_limit


func apply_ui_scale() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	tree.call_group("ui_scale_root", "apply_ui_scale_factor", ui_scale)


func notify_visual_settings_changed() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	tree.call_group("settings_visual_listeners", "on_game_settings_changed", self)


func is_resolution_editable() -> bool:
	return window_mode == WindowMode.WINDOWED


func get_resolution_size() -> Vector2i:
	var index := clampi(resolution_index, 0, RESOLUTION_OPTIONS.size() - 1)
	return RESOLUTION_OPTIONS[index]


func get_screen_shake_multiplier() -> float:
	match screen_shake:
		ScreenShakeMode.OFF:
			return 0.0
		ScreenShakeMode.LOW:
			return 0.5
		ScreenShakeMode.HIGH:
			return 1.5
		_:
			return 1.0


func get_grid_visibility_multiplier() -> float:
	match grid_visibility:
		GridVisibilityMode.LOW:
			return 0.55
		GridVisibilityMode.HIGH:
			return 1.45
		_:
			return 1.0


func get_high_contrast_grid_multiplier() -> float:
	return 2.0 if high_contrast_grid else 1.0


func get_grid_line_colour(base: Color = Color(185.0 / 255.0, 200.0 / 255.0, 215.0 / 255.0, 0.10)) -> Color:
	## High contrast swaps the baseline colour; visibility multiplies alpha.
	var colour := (
		Color(200.0 / 255.0, 215.0 / 255.0, 230.0 / 255.0, 0.20)
		if high_contrast_grid
		else base
	)
	colour.a = clampf(colour.a * get_grid_visibility_multiplier(), 0.02, 0.55)
	return colour


func get_flow_style() -> Dictionary:
	match flow_animations:
		FlowAnimationsMode.OFF:
			return {"visible": false, "opacity": 0.0, "size": 1.0, "speed": 1.0, "spacing_mult": 1.0}
		FlowAnimationsMode.LOW:
			return {"visible": true, "opacity": 0.5, "size": 0.85, "speed": 0.8, "spacing_mult": 1.35}
		FlowAnimationsMode.HIGH:
			return {"visible": true, "opacity": 1.15, "size": 1.1, "speed": 1.15, "spacing_mult": 0.9}
		_:
			return {"visible": true, "opacity": 1.0, "size": 1.0, "speed": 1.0, "spacing_mult": 1.0}


func get_default_game_speed_enum() -> int:
	## Matches GameState.GameSpeed ordinals.
	return default_game_speed


func cycle_master_volume(step: int) -> void:
	master_volume = _cycle_volume(master_volume, step)
	apply_audio()
	save()


func cycle_music_volume(step: int) -> void:
	music_volume = _cycle_volume(music_volume, step)
	apply_audio()
	save()


func cycle_sfx_volume(step: int) -> void:
	sfx_volume = _cycle_volume(sfx_volume, step)
	apply_audio()
	save()


func cycle_window_mode(step: int) -> void:
	window_mode = posmod(window_mode + step, 3)
	apply_display()
	save()


## Legacy name kept for older callers/tests.
func cycle_fullscreen(step: int) -> void:
	cycle_window_mode(step)


func cycle_resolution(step: int) -> void:
	if not is_resolution_editable():
		return
	resolution_index = posmod(resolution_index + step, RESOLUTION_OPTIONS.size())
	apply_display()
	save()


func cycle_vsync(step: int) -> void:
	vsync = not vsync if step != 0 else vsync
	apply_display()
	save()


func cycle_fps_limit(step: int) -> void:
	var index := FPS_LIMIT_OPTIONS.find(fps_limit)
	if index < 0:
		index = 2
	index = posmod(index + step, FPS_LIMIT_OPTIONS.size())
	fps_limit = FPS_LIMIT_OPTIONS[index]
	apply_display()
	save()


func cycle_ui_scale(step: int) -> void:
	var index := _ui_scale_index(ui_scale)
	index = posmod(index + step, UI_SCALE_OPTIONS.size())
	ui_scale = UI_SCALE_OPTIONS[index]
	apply_ui_scale()
	save()


func cycle_screen_shake(step: int) -> void:
	screen_shake = posmod(screen_shake + step, 4)
	save()
	notify_visual_settings_changed()


func cycle_default_game_speed(step: int) -> void:
	default_game_speed = posmod(default_game_speed + step, 3)
	save()


func cycle_grid_visibility(step: int) -> void:
	grid_visibility = posmod(grid_visibility + step, 3)
	save()
	notify_visual_settings_changed()


func cycle_flow_animations(step: int) -> void:
	flow_animations = posmod(flow_animations + step, 4)
	save()
	notify_visual_settings_changed()


func cycle_pause_on_focus_loss(step: int) -> void:
	pause_on_focus_loss = not pause_on_focus_loss if step != 0 else pause_on_focus_loss
	save()


func cycle_high_contrast_grid(step: int) -> void:
	high_contrast_grid = not high_contrast_grid if step != 0 else high_contrast_grid
	save()
	notify_visual_settings_changed()


static func volume_label(value: float) -> String:
	return "%d%%" % int(round(value * 100.0))


static func on_off_label(enabled: bool) -> String:
	return "ON" if enabled else "OFF"


static func window_mode_label(mode: int) -> String:
	match mode:
		WindowMode.BORDERLESS:
			return "BORDERLESS"
		WindowMode.FULLSCREEN:
			return "FULLSCREEN"
		_:
			return "WINDOWED"


static func resolution_label(index: int) -> String:
	var size: Vector2i = RESOLUTION_OPTIONS[clampi(index, 0, RESOLUTION_OPTIONS.size() - 1)]
	return "%d x %d" % [size.x, size.y]


static func fps_limit_label(limit: int) -> String:
	if limit <= 0:
		return "UNLIMITED"
	return str(limit)


static func ui_scale_label(scale: float) -> String:
	return "%d%%" % int(round(scale * 100.0))


static func screen_shake_label(mode: int) -> String:
	match mode:
		ScreenShakeMode.OFF:
			return "OFF"
		ScreenShakeMode.LOW:
			return "LOW"
		ScreenShakeMode.HIGH:
			return "HIGH"
		_:
			return "NORMAL"


static func default_game_speed_label(mode: int) -> String:
	match mode:
		DefaultGameSpeed.SLOW:
			return "0.5x"
		DefaultGameSpeed.FAST:
			return BuildConfigScript.fast_speed_label()
		_:
			return BuildConfigScript.normal_speed_label()


static func grid_visibility_label(mode: int) -> String:
	match mode:
		GridVisibilityMode.LOW:
			return "LOW"
		GridVisibilityMode.HIGH:
			return "HIGH"
		_:
			return "NORMAL"


static func flow_animations_label(mode: int) -> String:
	match mode:
		FlowAnimationsMode.OFF:
			return "OFF"
		FlowAnimationsMode.LOW:
			return "LOW"
		FlowAnimationsMode.HIGH:
			return "HIGH"
		_:
			return "NORMAL"


static func _cycle_volume(current: float, step: int) -> float:
	var percent: int = int(round(current * 100.0))
	percent = clampi(percent + step * 5, 0, 100)
	return float(percent) / 100.0


static func _set_bus_volume(bus_name: StringName, linear: float) -> void:
	var index: int = AudioServer.get_bus_index(String(bus_name))
	if index < 0:
		return
	var clamped: float = clampf(linear, 0.0, 1.0)
	if clamped <= 0.0001:
		AudioServer.set_bus_mute(index, true)
		AudioServer.set_bus_volume_db(index, -80.0)
	else:
		AudioServer.set_bus_mute(index, false)
		AudioServer.set_bus_volume_db(index, linear_to_db(clamped))


static func _window_mode_key(mode: int) -> String:
	match mode:
		WindowMode.BORDERLESS:
			return "borderless"
		WindowMode.FULLSCREEN:
			return "fullscreen"
		_:
			return "windowed"


static func _parse_window_mode(value) -> int:
	if typeof(value) == TYPE_STRING:
		match String(value):
			"borderless":
				return WindowMode.BORDERLESS
			"fullscreen":
				return WindowMode.FULLSCREEN
			_:
				return WindowMode.WINDOWED
	return clampi(int(value), WindowMode.WINDOWED, WindowMode.FULLSCREEN)


static func _screen_shake_key(mode: int) -> String:
	match mode:
		ScreenShakeMode.OFF:
			return "off"
		ScreenShakeMode.LOW:
			return "low"
		ScreenShakeMode.HIGH:
			return "high"
		_:
			return "normal"


static func _parse_screen_shake(value) -> int:
	if typeof(value) == TYPE_STRING:
		match String(value):
			"off":
				return ScreenShakeMode.OFF
			"low", "reduced":
				return ScreenShakeMode.LOW
			"high":
				return ScreenShakeMode.HIGH
			_:
				return ScreenShakeMode.NORMAL
	## Legacy int: OFF=0, REDUCED/LOW=1, NORMAL=2, (new) HIGH=3
	return clampi(int(value), ScreenShakeMode.OFF, ScreenShakeMode.HIGH)


static func _default_speed_key(mode: int) -> String:
	match mode:
		DefaultGameSpeed.SLOW:
			return "0.5x"
		DefaultGameSpeed.FAST:
			return "2x"
		_:
			return "1x"


static func _parse_default_speed(value) -> int:
	if typeof(value) == TYPE_STRING:
		match String(value):
			"0.5x", "slow":
				return DefaultGameSpeed.SLOW
			"2x", "fast":
				return DefaultGameSpeed.FAST
			_:
				return DefaultGameSpeed.NORMAL
	return clampi(int(value), DefaultGameSpeed.SLOW, DefaultGameSpeed.FAST)


static func _grid_visibility_key(mode: int) -> String:
	match mode:
		GridVisibilityMode.LOW:
			return "low"
		GridVisibilityMode.HIGH:
			return "high"
		_:
			return "normal"


static func _parse_grid_visibility(value) -> int:
	if typeof(value) == TYPE_STRING:
		match String(value):
			"low":
				return GridVisibilityMode.LOW
			"high":
				return GridVisibilityMode.HIGH
			_:
				return GridVisibilityMode.NORMAL
	return clampi(int(value), GridVisibilityMode.LOW, GridVisibilityMode.HIGH)


static func _flow_animations_key(mode: int) -> String:
	match mode:
		FlowAnimationsMode.OFF:
			return "off"
		FlowAnimationsMode.LOW:
			return "low"
		FlowAnimationsMode.HIGH:
			return "high"
		_:
			return "normal"


static func _parse_flow_animations(value) -> int:
	if typeof(value) == TYPE_STRING:
		match String(value):
			"off":
				return FlowAnimationsMode.OFF
			"low":
				return FlowAnimationsMode.LOW
			"high":
				return FlowAnimationsMode.HIGH
			_:
				return FlowAnimationsMode.NORMAL
	return clampi(int(value), FlowAnimationsMode.OFF, FlowAnimationsMode.HIGH)


static func _normalize_fps_limit(value: int) -> int:
	if value <= 0:
		return 0
	if value in FPS_LIMIT_OPTIONS:
		return value
	## Snap to nearest curated option.
	var best := 120
	var best_delta := 9999
	for option in FPS_LIMIT_OPTIONS:
		if option <= 0:
			continue
		var delta := absi(option - value)
		if delta < best_delta:
			best_delta = delta
			best = option
	return best


static func _nearest_ui_scale(value: float) -> float:
	var best: float = 1.0
	var best_delta := 999.0
	for option in UI_SCALE_OPTIONS:
		var delta := absf(option - value)
		if delta < best_delta:
			best_delta = delta
			best = option
	return best


static func _ui_scale_index(value: float) -> int:
	var nearest := _nearest_ui_scale(value)
	var index := UI_SCALE_OPTIONS.find(nearest)
	return index if index >= 0 else 2


static func _parse_seen_tutorials(value) -> Dictionary:
	var result: Dictionary = {}
	if typeof(value) != TYPE_DICTIONARY:
		return result
	for key in value.keys():
		result[String(key)] = bool(value[key])
	return result
