extends RefCounted
class_name TutorialService

## Entry point for contextual tutorials. Instantiates TutorialPopup on demand.

const TutorialCatalogScript = preload("tutorial_catalog.gd")
const TutorialPopupScript = preload("tutorial_popup.gd")
const GameSettingsScript = preload("../settings/game_settings.gd")
const RunStateScript = preload("../run/run_state.gd")

## When true, gameplay call sites will not auto-present tutorials (test harness).
static var suppress_auto_present: bool = false
## Test-only: allow auto-present even when the SceneTree lives under res://tests/.
static var allow_auto_present_in_tests: bool = false

static var _active_popup = null
static var _paused_for_tutorial: bool = false
static var _saved_time_scale: float = 1.0
static var _pending_ids: Array[String] = []
static var _pre_run_offer_active: bool = false
static var _pre_run_finished: Callable = Callable()


static func is_open() -> bool:
	return _active_popup != null and is_instance_valid(_active_popup) and _active_popup.is_open()


## Pre-run entry: show once if unseen. Ignored once gameplay has started.
static func request_tutorial_if_unseen(tutorial_id: String) -> bool:
	if not _auto_present_allowed():
		return false
	if not _pre_run_offer_active:
		return false
	var settings = GameSettingsScript.get_settings()
	if settings.has_seen_tutorial(tutorial_id):
		return false
	if is_open():
		if not _pending_ids.has(tutorial_id):
			_pending_ids.append(tutorial_id)
		return false
	return show_tutorial_if_unseen(tutorial_id)


static func _auto_present_allowed() -> bool:
	if suppress_auto_present:
		return false
	## Headless / SceneTree test runners live under res://tests/.
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return false
	var script: Script = tree.get_script()
	if script != null:
		var path := String(script.resource_path).replace("\\", "/")
		if path.contains("/tests/") and not allow_auto_present_in_tests:
			return false
	return true


static func show_tutorial_if_unseen(tutorial_id: String) -> bool:
	var settings = GameSettingsScript.get_settings()
	if settings.has_seen_tutorial(tutorial_id):
		return false
	return show_tutorial(tutorial_id, true)


static func show_tutorial(tutorial_id: String, mark_seen_on_close: bool = true) -> bool:
	var definition = TutorialCatalogScript.get_definition(tutorial_id)
	if definition == null:
		push_warning("TutorialService: unknown tutorial id '%s'" % tutorial_id)
		return false
	_ensure_popup()
	if _active_popup == null:
		return false
	if _active_popup.is_open():
		_active_popup.close()
	_pause_gameplay_for_tutorial()
	_active_popup.show_tutorial(definition, mark_seen_on_close)
	return true


## Always opens, even if already seen (dev / debug). Does not mark seen on close.
static func force_show_tutorial(tutorial_id: String) -> bool:
	return show_tutorial(tutorial_id, false)


static func close_active() -> void:
	if _active_popup != null and is_instance_valid(_active_popup) and _active_popup.is_open():
		_active_popup.close()


static func clear_seen_tutorial(tutorial_id: String) -> void:
	var settings = GameSettingsScript.get_settings()
	settings.clear_seen_tutorial(tutorial_id)
	settings.save()


static func clear_all_seen_tutorials() -> void:
	var settings = GameSettingsScript.get_settings()
	settings.clear_all_seen_tutorials()
	settings.save()


static func has_seen(tutorial_id: String) -> bool:
	return GameSettingsScript.get_settings().has_seen_tutorial(tutorial_id)


static func offer_for_run(level_id: StringName, context: Dictionary = {}, on_finished: Callable = Callable()) -> void:
	_pre_run_finished = on_finished
	_pending_ids.clear()
	var tutorial_ids: Array[String] = TutorialCatalogScript.tutorials_for_run(level_id, context)
	if not _auto_present_allowed():
		_finish_pre_run_offer()
		return
	_pre_run_offer_active = true
	var settings = GameSettingsScript.get_settings()
	for tutorial_id in tutorial_ids:
		if settings.has_seen_tutorial(tutorial_id):
			continue
		if not _pending_ids.has(tutorial_id):
			_pending_ids.append(tutorial_id)
	if _pending_ids.is_empty():
		_finish_pre_run_offer()
		return
	_present_next_pending()


static func _ensure_popup() -> void:
	if _active_popup != null and is_instance_valid(_active_popup):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	_active_popup = TutorialPopupScript.new()
	_active_popup.name = "TutorialPopup"
	tree.root.add_child(_active_popup)
	if not _active_popup.closed.is_connected(_on_popup_closed):
		_active_popup.closed.connect(_on_popup_closed)


static func _on_popup_closed(_tutorial_id: String) -> void:
	_resume_gameplay_after_tutorial()
	if not _pre_run_offer_active:
		return
	if _pending_ids.is_empty():
		_finish_pre_run_offer()
		return
	_present_next_pending()


static func _present_next_pending() -> void:
	if suppress_auto_present:
		_pending_ids.clear()
		_finish_pre_run_offer()
		return
	while not _pending_ids.is_empty():
		var next_id: String = _pending_ids.pop_front()
		if show_tutorial_if_unseen(next_id):
			return
	if _pre_run_offer_active:
		_finish_pre_run_offer()


static func _finish_pre_run_offer() -> void:
	_pre_run_offer_active = false
	_pending_ids.clear()
	var callback: Callable = _pre_run_finished
	_pre_run_finished = Callable()
	if callback.is_valid():
		callback.call()


static func _pause_gameplay_for_tutorial() -> void:
	_paused_for_tutorial = false
	_saved_time_scale = Engine.time_scale
	Engine.time_scale = 1.0
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for hud in tree.get_nodes_in_group("run_hud"):
		if hud == null or not is_instance_valid(hud):
			continue
		if hud.has_method("pause_for_tutorial") and bool(hud.pause_for_tutorial()):
			_paused_for_tutorial = true
	for child in tree.root.get_children():
		if child == null or not child.has_method("get_run_director"):
			continue
		var director = child.get_run_director()
		if director == null or not director.has_method("player_pause"):
			continue
		if int(director.run_state) != RunStateScript.State.RUNNING:
			continue
		director.player_pause()
		_paused_for_tutorial = true


static func _resume_gameplay_after_tutorial() -> void:
	Engine.time_scale = _saved_time_scale
	if not _paused_for_tutorial:
		return
	_paused_for_tutorial = false
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for hud in tree.get_nodes_in_group("run_hud"):
		if hud == null or not is_instance_valid(hud):
			continue
		if hud.has_method("resume_from_tutorial"):
			hud.resume_from_tutorial()
	for child in tree.root.get_children():
		if child == null or not child.has_method("get_run_director"):
			continue
		var director = child.get_run_director()
		if director != null and director.has_method("player_resume"):
			director.player_resume()


static func _find_run_hud():
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.get_first_node_in_group("run_hud")
