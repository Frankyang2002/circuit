extends Node
## Central scene transitions and pending run bootstrap for menu → gameplay flow.

const GAMEPLAY_SCENE := "res://scenes/main.tscn"
const MAIN_MENU_SCENE := "res://scenes/menu/main_menu.tscn"

const RunBootstrapScript = preload("res://scripts/run/run_bootstrap.gd")
const LevelDefinitionScript = preload("res://scripts/level/level_definition.gd")
const LevelPresetsScript = preload("res://scripts/level/level_presets.gd")
const LevelSelectLogicScript = preload("res://scripts/menu/level_select_logic.gd")
const MapDefinitionScript = preload("res://scripts/map/map_definition.gd")
const MapRegistryScript = preload("res://scripts/map/map_registry.gd")

var pending_bootstrap: RunBootstrap = null
var transition_in_progress: bool = false
## Retained for future persistence; not used for menu gating.
var unlocked_levels: Dictionary = {}
var level_best_scores: Dictionary = {}
var level_best_stars: Dictionary = {}
var level_has_record: Dictionary = {}
var last_campaign_level_id: StringName = &"first_connection"

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)


func is_level_unlocked(_level_id: StringName) -> bool:
	return true


func unlock_level(level_id: StringName) -> void:
	unlocked_levels[level_id] = true


func has_level_record(level_id: StringName) -> bool:
	return bool(level_has_record.get(String(level_id), false))


func record_campaign_level_result(level_id: StringName, score: int, stars: int) -> void:
	if level_id == &"":
		return
	var key := String(level_id)
	level_has_record[key] = true
	var previous_score: int = int(level_best_scores.get(key, 0))
	if score > previous_score:
		level_best_scores[key] = score
	var previous_stars: int = int(level_best_stars.get(key, 0))
	if stars > previous_stars:
		level_best_stars[key] = stars


func get_level_best_stars(level_id: StringName) -> int:
	return int(level_best_stars.get(String(level_id), 0))


func get_level_best_score(level_id: StringName) -> int:
	return int(level_best_scores.get(String(level_id), 0))


func get_last_campaign_level_id() -> StringName:
	return last_campaign_level_id


func set_last_campaign_level_id(level_id: StringName) -> void:
	if level_id != &"":
		last_campaign_level_id = level_id


func get_next_playable_level(from_level_id: StringName) -> LevelDefinition:
	return LevelSelectLogicScript.get_next_playable_level(from_level_id)


func start_campaign_level(level: LevelDefinition) -> void:
	if level != null and not level.is_playable:
		push_error("SceneManager: level is not playable yet.")
		return
	if not prepare_campaign_level(level):
		return
	launch_prepared_campaign_level()


func prepare_campaign_level(level: LevelDefinition) -> bool:
	if level == null:
		return false
	if not level.is_playable:
		push_error("SceneManager: level is not playable yet.")
		return false
	set_last_campaign_level_id(level.level_id)
	var bootstrap := RunBootstrapScript.from_level(level)
	if not bootstrap.validation_ok:
		push_error("SceneManager: level failed validation: %s" % bootstrap.validation_error)
		return false
	pending_bootstrap = bootstrap
	return true


func launch_prepared_campaign_level() -> void:
	if pending_bootstrap == null:
		push_error("SceneManager: no prepared campaign bootstrap.")
		return
	_clear_runtime_sinks_before_scene_change()
	change_scene_from_menu(GAMEPLAY_SCENE)


func change_scene_from_menu(scene_path: String) -> void:
	if transition_in_progress:
		return
	transition_in_progress = true
	get_tree().change_scene_to_file(scene_path)
	transition_in_progress = false


func _clear_runtime_sinks_before_scene_change() -> void:
	var grid = get_node_or_null("/root/GridManager")
	if grid == null:
		return
	var sim = grid.get_level_simulation()
	if sim != null and sim.has_method("clear_all_runtime_sinks"):
		sim.clear_all_runtime_sinks()
	elif grid.has_method("clear_all_runtime_sinks"):
		grid.clear_all_runtime_sinks(null)


func start_campaign_level_legacy_fade(level: LevelDefinition) -> void:
	if level != null and not level.is_playable:
		push_error("SceneManager: level is not playable yet.")
		return
	set_last_campaign_level_id(level.level_id)
	var bootstrap := RunBootstrapScript.from_level(level)
	if not bootstrap.validation_ok:
		push_error("SceneManager: level failed validation: %s" % bootstrap.validation_error)
		return
	pending_bootstrap = bootstrap
	change_scene(GAMEPLAY_SCENE)


func start_next_campaign_level(from_level_id: StringName) -> void:
	var next_level := get_next_playable_level(from_level_id)
	if next_level == null:
		return
	MapRuntime.clear()
	start_campaign_level(next_level)


func start_free_play(map_def: MapDefinition) -> void:
	var bootstrap := RunBootstrapScript.from_free_play(map_def)
	if not bootstrap.validation_ok:
		push_error("SceneManager: free play failed validation: %s" % bootstrap.validation_error)
		return
	pending_bootstrap = bootstrap
	_clear_runtime_sinks_before_scene_change()
	change_scene(GAMEPLAY_SCENE)


func return_to_main_menu() -> void:
	pending_bootstrap = null
	MapRuntime.clear()
	_clear_runtime_sinks_before_scene_change()
	change_scene(MAIN_MENU_SCENE)


func change_scene(scene_path: String) -> void:
	if transition_in_progress:
		return
	transition_in_progress = true
	await _fade_out()
	get_tree().change_scene_to_file(scene_path)
	await get_tree().process_frame
	await _fade_in()
	transition_in_progress = false


func consume_pending_bootstrap() -> RunBootstrap:
	var bootstrap := pending_bootstrap
	pending_bootstrap = null
	return bootstrap


func _fade_out(duration: float = 0.25) -> void:
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var tween := create_tween()
	tween.tween_property(_fade_rect, "color:a", 1.0, duration)
	await tween.finished


func _fade_in(duration: float = 0.25) -> void:
	var tween := create_tween()
	tween.tween_property(_fade_rect, "color:a", 0.0, duration)
	await tween.finished
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
