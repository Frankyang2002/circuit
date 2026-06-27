extends Entity
class_name Transformer

const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../../../scripts/visual/tier_visuals.gd")

var input_tier: int = 1
var output_tier: int = 2

@onready var sprite: Sprite2D = $Sprite2D
@onready var label: Label = get_node_or_null("Label")

var _sim = null
var _transformer_node_id: int = -1
var _debug_refresh_accum: float = 0.0

const DEBUG_REFRESH_INTERVAL: float = 0.25


func _ready() -> void:
	if sprite == null:
		sprite = get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	if label == null:
		label = get_node_or_null("Label") as Label
	entity_sprite = sprite
	VisualLayers.apply_building_root(self)
	_update_sprite()
	if label != null:
		VisualLayers.apply_debug_label(label)
	_refresh_debug_label()


func _process(delta: float) -> void:
	_debug_refresh_accum += delta
	if _debug_refresh_accum < DEBUG_REFRESH_INTERVAL:
		return
	_debug_refresh_accum = 0.0
	_refresh_debug_label()


func set_transformation(new_input_tier: int, new_output_tier: int) -> void:
	input_tier = new_input_tier
	output_tier = new_output_tier
	_update_sprite()
	_refresh_debug_label()


func bind_simulation_proxy(simulation, node_id: int) -> void:
	if simulation == null or node_id <= 0:
		return
	_sim = simulation
	_transformer_node_id = node_id
	_refresh_debug_label()


func _refresh_debug_label() -> void:
	if label == null:
		return
	if not _debug_labels_enabled():
		label.visible = false
		return
	label.visible = true
	if _sim == null or _transformer_node_id <= 0:
		label.text = "%d→%d" % [input_tier, output_tier]
		return
	var debug_state: Dictionary = {}
	if "transformer_system" in _sim and _sim.transformer_system != null:
		debug_state = _sim.transformer_system.get_transformer_debug_state(_transformer_node_id)
	var queue_length: int = int(debug_state.get("queue_length", 0))
	var buffer_length: int = int(debug_state.get("buffer_length", 0))
	var active_jobs: Array = debug_state.get("active_jobs", [])
	var remaining: float = 0.0
	if not active_jobs.is_empty():
		remaining = float(active_jobs[0].get("remaining", 0.0))
	label.text = "%d→%d q%d p%.1f b%d" % [
		input_tier,
		output_tier,
		queue_length,
		remaining,
		buffer_length,
	]


func _debug_labels_enabled() -> bool:
	var game_state = get_node_or_null("/root/GameState")
	return game_state != null and game_state.show_debug_ui


func _update_sprite() -> void:
	var is_upward: bool = output_tier > input_tier
	TierVisuals.apply_transformer_sprite(sprite, is_upward)
