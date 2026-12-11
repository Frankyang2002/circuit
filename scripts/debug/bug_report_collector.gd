extends RefCounted
## Gathers bug-report metadata from existing runtime/config sources.
## Missing optional values are omitted rather than invented.
class_name BugReportCollector

const GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
const LevelPresetsScript = preload("res://scripts/level/level_presets.gd")
const RunStateScript = preload("res://scripts/run/run_state.gd")


static func collect(sources: Dictionary = {}) -> Dictionary:
	if sources.has("metadata") and sources["metadata"] is Dictionary:
		return (sources["metadata"] as Dictionary).duplicate(true)

	var data: Dictionary = {}
	var timestamp := _timestamp(sources)
	if not timestamp.is_empty():
		data["timestamp"] = timestamp

	var version := _game_version(sources)
	if not version.is_empty():
		data["version"] = version

	var director = sources.get("director", _find_director())
	if director != null and not is_instance_valid(director):
		director = null
	var mode := _mode_name(director)
	if not mode.is_empty():
		data["mode"] = mode

	_add_run_fields(data, director, sources)
	_add_map_and_grid(data, sources, director)
	_add_display_fields(data, sources)

	var os_name := _os_name(sources)
	if not os_name.is_empty():
		data["os"] = os_name
	return data


static func _timestamp(sources: Dictionary) -> String:
	if sources.has("timestamp"):
		return String(sources["timestamp"])
	return Time.get_datetime_string_from_system()


static func _game_version(sources: Dictionary) -> String:
	if sources.has("version"):
		return String(sources["version"])
	return String(ProjectSettings.get_setting("application/config/version", ""))


static func _os_name(sources: Dictionary) -> String:
	if sources.has("os"):
		return String(sources["os"])
	return OS.get_name()


static func _mode_name(director) -> String:
	if director == null:
		return "menu"
	if director.has_method("is_daily_run") and director.is_daily_run():
		return "daily"
	if director.has_method("is_free_play_run") and director.is_free_play_run():
		return "free_play"
	var config = director.get("config")
	if config != null and not String(config.get("campaign_level_id")).is_empty():
		return "campaign"
	return "run"


static func _add_run_fields(data: Dictionary, director, sources: Dictionary) -> void:
	if director == null:
		return
	var config = director.get("config")
	if config != null:
		var seed_value: int = int(config.get("run_seed"))
		if seed_value != 0:
			data["seed"] = seed_value
		var campaign_id := String(config.get("campaign_level_id"))
		if not campaign_id.is_empty():
			var level = LevelPresetsScript.get_by_id(StringName(campaign_id))
			if level != null:
				data["level"] = int(level.level_number)
	var elapsed = director.get("total_elapsed")
	if elapsed != null:
		data["run_time_seconds"] = int(elapsed)
	if director.get("run_state") != null:
		data["paused"] = int(director.run_state) == RunStateScript.State.PAUSED
	_add_game_speed(data, sources)


static func _add_map_and_grid(data: Dictionary, sources: Dictionary, director) -> void:
	var map_runtime = sources.get("map_runtime", _find_map_runtime())
	if map_runtime != null and not is_instance_valid(map_runtime):
		map_runtime = null
	var map_id := ""
	var map_name := ""
	if map_runtime != null and bool(map_runtime.get("active")):
		var map_def = map_runtime.get("map_definition")
		if map_def != null:
			map_id = String(map_def.get("map_id"))
			map_name = String(map_def.get("display_name"))
		var grid := _grid_from_map_runtime(map_runtime)
		if not grid.is_empty():
			data["grid"] = grid
	if map_id.is_empty() and director != null:
		var config = director.get("config")
		if config != null:
			map_id = String(config.get("free_play_map_id"))
			if map_id.is_empty():
				map_id = String(config.get("campaign_level_id"))
	if not map_name.is_empty():
		data["map"] = map_name
	if not map_id.is_empty():
		data["map_id"] = map_id
	if data.has("grid"):
		return
	var grid_manager = sources.get("grid_manager", _find_grid_manager())
	if grid_manager != null and not is_instance_valid(grid_manager):
		grid_manager = null
	var grid_fallback := _grid_from_grid_manager(grid_manager)
	if not grid_fallback.is_empty():
		data["grid"] = grid_fallback


static func _grid_from_map_runtime(map_runtime) -> Dictionary:
	if map_runtime == null or not map_runtime.has_method("get_playable_size"):
		return {}
	var current: Vector2i = map_runtime.get_playable_size()
	if current.x <= 0 or current.y <= 0:
		return {}
	var grid: Dictionary = {
		"current_width": current.x,
		"current_height": current.y,
	}
	if map_runtime.has_method("get_maximum_half_extents"):
		var max_half: Vector2i = map_runtime.get_maximum_half_extents()
		if max_half.x >= 0 and max_half.y >= 0:
			grid["final_width"] = max_half.x * 2 + 1
			grid["final_height"] = max_half.y * 2 + 1
	return grid


static func _grid_from_grid_manager(grid_manager) -> Dictionary:
	if grid_manager == null:
		return {}
	var sim = grid_manager.get_level_simulation() if grid_manager.has_method("get_level_simulation") else null
	if sim == null:
		return {}
	if not grid_manager.has_method("get_half_extents"):
		return {}
	var current_half: Vector2i = grid_manager.get_half_extents()
	var grid: Dictionary = {
		"current_width": current_half.x * 2 + 1,
		"current_height": current_half.y * 2 + 1,
	}
	if grid_manager.has_method("get_maximum_half_extents"):
		var max_half: Vector2i = grid_manager.get_maximum_half_extents()
		grid["final_width"] = max_half.x * 2 + 1
		grid["final_height"] = max_half.y * 2 + 1
	return grid


static func _add_game_speed(data: Dictionary, sources: Dictionary) -> void:
	if sources.has("game_speed"):
		data["game_speed"] = float(sources["game_speed"])
		return
	var game_state = sources.get("game_state", _find_game_state())
	if game_state == null or not is_instance_valid(game_state):
		return
	if game_state.has_method("get_time_scale_for_speed") and game_state.get("game_speed") != null:
		data["game_speed"] = float(game_state.get_time_scale_for_speed(game_state.game_speed))


static func _add_display_fields(data: Dictionary, sources: Dictionary) -> void:
	var resolution := _resolution_label(sources)
	if not resolution.is_empty():
		data["resolution"] = resolution
	var window_mode := _window_mode_label(sources)
	if not window_mode.is_empty():
		data["window_mode"] = window_mode


static func _resolution_label(sources: Dictionary) -> String:
	if sources.has("resolution"):
		return String(sources["resolution"])
	var size: Vector2i = DisplayServer.window_get_size()
	if size.x <= 0 or size.y <= 0:
		return ""
	return "%d x %d" % [size.x, size.y]


static func _window_mode_label(sources: Dictionary) -> String:
	if sources.has("window_mode"):
		return String(sources["window_mode"])
	var settings = sources.get("settings", GameSettingsScript.get_settings())
	if settings == null:
		return ""
	return GameSettingsScript.window_mode_label(int(settings.window_mode))


static func _find_director():
	var grid = _find_grid_manager()
	if grid == null or not grid.has_method("get_level_simulation"):
		return null
	var sim = grid.get_level_simulation()
	if sim == null:
		return null
	if sim.has_method("get_run_director"):
		return sim.get_run_director()
	return sim.get("run_director")


static func _find_grid_manager():
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("/root/GridManager")


static func _find_game_state():
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("/root/GameState")


static func _find_map_runtime():
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("/root/MapRuntime")
