extends Node
## Central scene transitions and pending run bootstrap for menu → gameplay flow.

const GAMEPLAY_SCENE := "res://scenes/main.tscn"
const MAIN_MENU_SCENE := "res://scenes/menu/main_menu.tscn"

const BuildConfigScript = preload("res://scripts/build/build_config.gd")
const RunBootstrapScript = preload("res://scripts/run/run_bootstrap.gd")
const LevelDefinitionScript = preload("res://scripts/level/level_definition.gd")
const LevelPresetsScript = preload("res://scripts/level/level_presets.gd")
const LevelSelectLogicScript = preload("res://scripts/menu/level_select_logic.gd")
const MapDefinitionScript = preload("res://scripts/map/map_definition.gd")
const FreePlayMapConfigScript = preload("res://scripts/run/free_play_map_config.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")
const FreePlaySaveDataScript = preload("res://scripts/run/free_play_save_data.gd")
const FreePlaySettingsScript = preload("res://scripts/run/free_play_settings.gd")
const DailyChallengeSaveDataScript = preload("res://scripts/run/daily_challenge_save_data.gd")
const CampaignProgressSaveDataScript = preload("res://scripts/run/campaign_progress_save_data.gd")
const CampaignAutosaveStore = preload("res://scripts/run/campaign_autosave_store.gd")
const GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
const MapRuntimeAccess = preload("res://scripts/map/map_runtime_access.gd")

var pending_bootstrap: RunBootstrap = null
var transition_in_progress: bool = false
var is_changing_level: bool = false
## Manual unlock overrides (chapter-capacitor gating is primary; DEV unlocks all at query time).
var unlocked_levels: Dictionary = {}
var level_best_scores: Dictionary = {}
var level_best_stars: Dictionary = {}
var level_has_record: Dictionary = {}
var last_campaign_level_id: StringName = &"first_connection"
var pending_menu_screen: StringName = &""
var pending_campaign_resume: bool = false
var free_play_scores: Dictionary = {}
var daily_challenge_scores: Dictionary = {}

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _focus_loss_pause_active: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	free_play_scores = FreePlaySaveDataScript.load_scores()
	daily_challenge_scores = DailyChallengeSaveDataScript.load_scores()
	load_campaign_progress()
	var settings = GameSettingsScript.get_settings()
	settings.apply_all()
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_handle_application_focus_out()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_handle_application_focus_in()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_active_campaign_autosave()


func _handle_application_focus_out() -> void:
	var settings = GameSettingsScript.get_settings()
	if settings == null or not settings.pause_on_focus_loss:
		return
	var hud = get_tree().get_first_node_in_group("run_hud") if get_tree() != null else null
	if hud != null and hud.has_method("pause_for_focus_loss"):
		_focus_loss_pause_active = bool(hud.pause_for_focus_loss())


func _handle_application_focus_in() -> void:
	if not _focus_loss_pause_active:
		return
	var hud = get_tree().get_first_node_in_group("run_hud") if get_tree() != null else null
	if hud != null and hud.has_method("resume_from_focus_loss"):
		hud.resume_from_focus_loss()
	_focus_loss_pause_active = false


func is_level_unlocked(level_id: StringName) -> bool:
	var level: LevelDefinition = LevelPresetsScript.get_by_id(level_id)
	if level == null:
		return false
	if not BuildConfigScript.allows_campaign_level_number(level.level_number):
		return false
	if BuildConfigScript.unlocks_all_campaign_levels():
		return true
	if BuildConfigScript.is_demo():
		return true
	if level.unlocked_by_default:
		return true
	var chapter: int = LevelSelectLogicScript.get_chapter_number(level.level_number)
	return LevelSelectLogicScript.is_chapter_unlocked(chapter, get_total_capacitors())


func get_total_capacitors() -> int:
	var total: int = 0
	for level in LevelPresetsScript.get_all_levels():
		if level == null:
			continue
		total += get_level_best_stars(level.level_id)
	return total


func get_chapter_total_stars(chapter_number: int) -> int:
	var level_range: Vector2i = LevelSelectLogicScript.get_chapter_level_range(chapter_number)
	var total: int = 0
	for level_number in range(level_range.x, level_range.y + 1):
		var level: LevelDefinition = LevelPresetsScript.get_playable_level_by_number(level_number)
		if level == null:
			continue
		total += get_level_best_stars(level.level_id)
	return total


func unlock_level(level_id: StringName) -> void:
	unlocked_levels[level_id] = true


func has_level_record(level_id: StringName) -> bool:
	return bool(level_has_record.get(String(level_id), false))


func load_campaign_progress() -> void:
	_apply_campaign_progress(CampaignProgressSaveDataScript.load_progress())


func _apply_campaign_progress(levels: Dictionary) -> void:
	level_best_scores.clear()
	level_best_stars.clear()
	level_has_record.clear()
	for key in levels.keys():
		var entry = levels[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id := String(key)
		level_best_scores[id] = maxi(0, int(entry.get("best_score", 0)))
		level_best_stars[id] = clampi(int(entry.get("best_stars", 0)), 0, 3)
		level_has_record[id] = bool(entry.get("has_record", true))


func _persist_campaign_progress() -> void:
	var levels: Dictionary = {}
	var keys: Dictionary = {}
	for key in level_best_stars.keys():
		keys[String(key)] = true
	for key in level_best_scores.keys():
		keys[String(key)] = true
	for key in level_has_record.keys():
		keys[String(key)] = true
	for key in keys.keys():
		var id := String(key)
		levels[id] = {
			"best_stars": int(level_best_stars.get(id, 0)),
			"best_score": int(level_best_scores.get(id, 0)),
			"has_record": bool(level_has_record.get(id, false)),
		}
	CampaignProgressSaveDataScript.save_progress(levels)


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
	_persist_campaign_progress()


func get_level_best_stars(level_id: StringName) -> int:
	return int(level_best_stars.get(String(level_id), 0))


## Menu display stars follow saved results; DEV unlocks do not fake ratings.
func get_level_display_stars(level_id: StringName) -> int:
	return get_level_best_stars(level_id)


func get_level_best_score(level_id: StringName) -> int:
	return int(level_best_scores.get(String(level_id), 0))


func get_free_play_best_score(map_id: StringName) -> int:
	return FreePlaySaveDataScript.get_best_score(map_id, free_play_scores)


func record_free_play_result(
	map_id: StringName,
	score: int,
	elapsed_time: float,
	peak_active_sinks: int,
	settings: Dictionary = {},
) -> Dictionary:
	var record: Dictionary = FreePlaySaveDataScript.record_result(
		map_id,
		score,
		elapsed_time,
		peak_active_sinks,
		settings,
	)
	free_play_scores = FreePlaySaveDataScript.load_scores()
	return record


func get_daily_best_score(challenge_id: StringName) -> int:
	return DailyChallengeSaveDataScript.get_best_score(challenge_id, daily_challenge_scores)


func record_daily_result(
	challenge_id: StringName,
	score: int,
	elapsed_time: float,
	peak_active_sinks: int,
	meta: Dictionary = {},
	leaderboard_eligible: bool = true,
) -> Dictionary:
	var record: Dictionary = DailyChallengeSaveDataScript.record_result(
		challenge_id,
		score,
		elapsed_time,
		peak_active_sinks,
		meta,
		leaderboard_eligible,
	)
	daily_challenge_scores = DailyChallengeSaveDataScript.load_scores()
	## Official submission is gated by the run's stored eligibility flag, not UI context.
	if leaderboard_eligible and bool(record.get("is_new_official_best", false)):
		_try_submit_daily_leaderboard_score(meta, score)
	return record


func _try_submit_daily_leaderboard_score(meta: Dictionary, score: int) -> bool:
	var leaderboard_id := String(meta.get("leaderboard_id", ""))
	if leaderboard_id.is_empty():
		return false
	## Provider is offline/placeholder today; eligibility was already checked by the caller.
	var service = preload("res://scripts/run/daily_leaderboard_service.gd").create_default()
	if service == null:
		return false
	return bool(service.submit_score_if_eligible(leaderboard_id, score, true))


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
	pending_campaign_resume = false
	if not prepare_campaign_level(level):
		return
	launch_prepared_campaign_level()


func resume_campaign_autosave() -> bool:
	var metadata: Dictionary = CampaignAutosaveStore.get_metadata()
	if not bool(metadata.get("has_active_run", false)):
		return false
	var level: LevelDefinition = LevelPresetsScript.get_by_id(StringName(String(metadata.get("level_id", ""))))
	if level == null:
		return false
	if not prepare_campaign_level(level):
		return false
	pending_campaign_resume = true
	launch_prepared_campaign_level()
	return true


func consume_pending_campaign_resume() -> bool:
	var resume := pending_campaign_resume
	pending_campaign_resume = false
	return resume


func save_active_campaign_autosave() -> bool:
	var grid = get_node_or_null("/root/GridManager")
	if grid == null or not grid.has_method("get_level_simulation"):
		return false
	var sim = grid.get_level_simulation()
	if sim == null or sim.run_director == null:
		return false
	if sim.run_director.has_method("save_campaign_autosave_on_quit"):
		return bool(sim.run_director.save_campaign_autosave_on_quit())
	return false


func prepare_campaign_level(level: LevelDefinition) -> bool:
	if level != null and not is_level_unlocked(level.level_id):
		push_error("SceneManager: level is locked: %s" % String(level.level_id))
		return false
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
	_clear_runtime_objects_before_scene_change()
	change_scene_from_menu(GAMEPLAY_SCENE)


func change_scene_from_menu(scene_path: String) -> void:
	if transition_in_progress:
		return
	transition_in_progress = true
	get_tree().change_scene_to_file(scene_path)
	transition_in_progress = false


func _clear_runtime_objects_before_scene_change() -> void:
	var grid = get_node_or_null("/root/GridManager")
	if grid == null:
		return
	var sim = grid.get_level_simulation()
	if sim != null and is_instance_valid(sim) and sim.has_method("clear_all_runtime_objects"):
		sim.clear_all_runtime_objects()
	elif grid.has_method("clear_all_runtime_objects"):
		grid.clear_all_runtime_objects(null)
	elif sim != null and is_instance_valid(sim) and sim.has_method("clear_all_runtime_sinks"):
		sim.clear_all_runtime_sinks()
	elif grid.has_method("clear_all_runtime_sinks"):
		grid.clear_all_runtime_sinks(null)
	if grid.has_method("clear_level_simulation_reference"):
		grid.clear_level_simulation_reference()


func start_next_campaign_level(from_level_id: StringName) -> void:
	if is_changing_level or transition_in_progress:
		return
	pending_campaign_resume = false
	var next_level := get_next_playable_level(from_level_id)
	if next_level == null:
		return
	is_changing_level = true
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null:
		map_runtime.clear()
	_clear_runtime_objects_before_scene_change()
	if not prepare_campaign_level(next_level):
		is_changing_level = false
		return
	launch_prepared_campaign_level()
	is_changing_level = false


func start_free_play(map_def: MapDefinition) -> void:
	var map_config := MapCatalog.free_play_map_config(map_def.map_id if map_def != null else &"")
	if map_config == null:
		map_config = FreePlayMapConfigScript.new()
		map_config.map_definition = map_def
		if map_def != null:
			map_config.map_id = map_def.map_id
	start_free_play_map(map_config)


func start_free_play_map(map_config: FreePlayMapConfig) -> void:
	start_free_play_with_settings(FreePlaySettingsScript.standard_defaults(), map_config)


func start_free_play_with_settings(
	settings: FreePlaySettings,
	map_config: FreePlayMapConfig = null,
) -> void:
	pending_campaign_resume = false
	if settings == null:
		settings = FreePlaySettingsScript.standard_defaults()
	if map_config == null:
		map_config = MapCatalog.free_play_map_config(settings.map_id)
	if map_config == null:
		push_error("SceneManager: unknown free play map %s" % String(settings.map_id))
		return
	settings.map_id = map_config.map_id
	var bootstrap := RunBootstrapScript.from_free_play_settings(map_config, settings)
	if not bootstrap.validation_ok:
		push_error("SceneManager: free play failed validation: %s" % bootstrap.validation_error)
		return
	pending_bootstrap = bootstrap
	_clear_runtime_objects_before_scene_change()
	change_scene(GAMEPLAY_SCENE)


func start_daily_challenge(challenge_config) -> void:
	pending_campaign_resume = false
	if challenge_config == null:
		push_error("SceneManager: daily challenge config is null")
		return
	var bootstrap := RunBootstrapScript.from_daily(challenge_config)
	if not bootstrap.validation_ok:
		push_error("SceneManager: daily challenge failed validation: %s" % bootstrap.validation_error)
		return
	pending_bootstrap = bootstrap
	_clear_runtime_objects_before_scene_change()
	change_scene(GAMEPLAY_SCENE)


func return_to_main_menu() -> void:
	pending_bootstrap = null
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null:
		map_runtime.clear()
	_clear_runtime_objects_before_scene_change()
	change_scene(MAIN_MENU_SCENE)


func return_to_free_play_map_select() -> void:
	pending_menu_screen = &"free_play"
	return_to_main_menu()


func return_to_level_select() -> void:
	pending_menu_screen = &"level_select"
	return_to_main_menu()


func return_to_daily_challenge() -> void:
	pending_menu_screen = &"daily"
	return_to_main_menu()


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


func consume_pending_menu_screen() -> StringName:
	var screen := pending_menu_screen
	pending_menu_screen = &""
	return screen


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
