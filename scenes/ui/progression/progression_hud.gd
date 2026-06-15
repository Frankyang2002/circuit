extends CanvasLayer
class_name ProgressionHud

const ProgressionBarScene = preload("res://scenes/ui/progression/progression_bar.tscn")
const RewardSelectionScene = preload("res://scenes/ui/rewards/reward_selection.tscn")

var _sim = null
var _progression_bar: ProgressionBar
var _reward_selection: RewardSelection


func _ready() -> void:
	layer = 15
	_progression_bar = ProgressionBarScene.instantiate() as ProgressionBar
	add_child(_progression_bar)
	_reward_selection = RewardSelectionScene.instantiate() as RewardSelection
	add_child(_reward_selection)
	_reward_selection.choice_selected.connect(_on_reward_choice_selected)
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
	_on_snapshot_changed(progression.get_snapshot())


func _on_snapshot_changed(snapshot: Dictionary) -> void:
	if _progression_bar != null:
		_progression_bar.apply_snapshot(snapshot)


func _on_reward_ready(entry) -> void:
	if _reward_selection != null:
		_reward_selection.show_for_entry(entry)


func _on_reward_choice_selected(choice_index: int) -> void:
	if _sim == null or _sim.progression_system == null:
		return
	_sim.progression_system.resolve_current_reward(choice_index)
