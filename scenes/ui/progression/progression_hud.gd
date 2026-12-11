extends CanvasLayer
class_name ProgressionHud

const ProgressionBarScene = preload("res://scenes/ui/progression/progression_bar.tscn")
const RewardSelectionScene = preload("res://scenes/ui/rewards/reward_selection.tscn")
const UpgradeToolsPanelScene = preload("res://scenes/ui/upgrades/upgrade_tools_panel.tscn")
const RunHudScene = preload("res://scenes/ui/run/run_hud.tscn")
const InventoryBarScene = preload("res://scenes/ui/inventory/inventory_bar.tscn")

var _sim = null
var _progression_bar: ProgressionBar
var _reward_selection: RewardSelection
var _upgrade_tools: CanvasLayer
var _run_hud: RunHud
var _inventory_bar: InventoryBar


func _ready() -> void:
	layer = 15
	_run_hud = RunHudScene.instantiate() as RunHud
	add_child(_run_hud)
	_progression_bar = ProgressionBarScene.instantiate() as ProgressionBar
	if _run_hud != null and _run_hud.has_method("mount_progression_bar"):
		_run_hud.mount_progression_bar(_progression_bar)
	else:
		add_child(_progression_bar)
	_reward_selection = RewardSelectionScene.instantiate() as RewardSelection
	add_child(_reward_selection)
	_reward_selection.choice_selected.connect(_on_reward_choice_selected)
	_upgrade_tools = UpgradeToolsPanelScene.instantiate() as CanvasLayer
	add_child(_upgrade_tools)
	_upgrade_tools.visible = false
	_inventory_bar = InventoryBarScene.instantiate() as InventoryBar
	add_child(_inventory_bar)
	_bind_simulation()


func _bind_simulation() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var main = tree.root.get_node_or_null("Main")
	if main == null:
		return
	_sim = main.get_node_or_null("LevelSimulation")
	if _sim == null or _sim.progression_system == null:
		return
	var progression = _sim.progression_system
	if not progression.snapshot_changed.is_connected(_on_snapshot_changed):
		progression.snapshot_changed.connect(_on_snapshot_changed)
	if not progression.reward_ready.is_connected(_on_reward_ready):
		progression.reward_ready.connect(_on_reward_ready)
	if _upgrade_tools != null and _upgrade_tools.has_method("bind_simulation"):
		_upgrade_tools.bind_simulation(_sim)
	if _inventory_bar != null and _inventory_bar.has_method("bind_simulation"):
		_inventory_bar.bind_simulation(_sim)
	if _run_hud != null and _run_hud.has_method("bind_simulation"):
		_run_hud.bind_simulation(_sim)
	_on_snapshot_changed(progression.get_snapshot())


func _on_snapshot_changed(snapshot: Dictionary) -> void:
	if _progression_bar != null:
		_progression_bar.apply_snapshot(snapshot)


func _on_reward_ready(entry) -> void:
	if _reward_selection == null or _sim == null or not ("upgrade_service" in _sim) or _sim.upgrade_service == null:
		return
	var candidates: Array = _sim.upgrade_service.get_candidates_for_entry(entry)
	_reward_selection.show_for_entry(
		entry,
		candidates,
		_sim.upgrade_service.registry,
		{
			"balance": _sim.upgrade_service.balance,
			"state": _sim.upgrade_service.state,
			"modifiers": _sim.upgrade_service.modifiers,
			"inventory": _sim.upgrade_service.inventory,
		},
	)


func _on_reward_choice_selected(upgrade_id: String) -> void:
	if _sim == null or _sim.progression_system == null:
		return
	var result: Dictionary = _sim.progression_system.resolve_current_reward_by_upgrade_id(upgrade_id)
	if not result.get("ok", false):
		var failed_entry = _sim.progression_system.peek_current_reward_entry()
		if failed_entry != null:
			_on_reward_ready(failed_entry)
		return
	_sync_reward_selection_after_resolve()


func _sync_reward_selection_after_resolve() -> void:
	if _sim == null or _sim.progression_system == null:
		if _reward_selection != null:
			_reward_selection.hide_selection()
		return
	var next_entry = _sim.progression_system.peek_current_reward_entry()
	if next_entry != null:
		_on_reward_ready(next_entry)
		return
	if _reward_selection != null:
		_reward_selection.hide_selection()
