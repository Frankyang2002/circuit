extends Entity
class_name Transformer

const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../../../scripts/visual/tier_visuals.gd")
const TransformerRules = preload("../../../scripts/sim/transformer/transformer_rules.gd")
const EnergyTier = preload("../../../scripts/sim/energy/energy_tier.gd")
const TransformerStageDisplayScript = preload("../../../scripts/visual/transformer_stage_display.gd")
const TransformerJobState = preload("../../../scripts/sim/transformer/transformer_job_state.gd")

var input_tier: int = 1
var output_tier: int = 2
var is_generic: bool = false
var direction: int = TransformerRules.Direction.STEP_UP

@onready var sprite: Sprite2D = $Sprite2D
@onready var label: Label = get_node_or_null("Label")
@onready var production_indicator_anchor: Control = get_node_or_null("ProductionIndicatorAnchor") as Control
@onready var production_indicator_root: Control = (
	get_node_or_null("ProductionIndicatorAnchor/ProductionIndicator") as Control
)

var _sim = null
var _transformer_node_id: int = -1
var _debug_refresh_accum: float = 0.0
var _stage_display: Control = null
var _tracked_job_id: int = -1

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
	_ensure_production_indicator()
	_update_sprite()
	if label != null:
		VisualLayers.apply_debug_label(label)
	_refresh_debug_label()


func _process(delta: float) -> void:
	if _sim != null and _transformer_node_id > 0:
		_refresh_production_indicator()
	_debug_refresh_accum += delta
	if _debug_refresh_accum < DEBUG_REFRESH_INTERVAL:
		return
	_debug_refresh_accum = 0.0
	_refresh_debug_label()


func set_transformation(new_input_tier: int, new_output_tier: int) -> void:
	is_generic = false
	input_tier = new_input_tier
	output_tier = new_output_tier
	direction = TransformerRules.direction_from_tiers(input_tier, output_tier)
	_update_sprite()
	_refresh_debug_label()


func configure_generic_step_up() -> void:
	is_generic = true
	direction = TransformerRules.Direction.STEP_UP
	input_tier = 1
	output_tier = 2
	_update_sprite()
	_refresh_debug_label()


func configure_generic_step_down() -> void:
	is_generic = true
	direction = TransformerRules.Direction.STEP_DOWN
	input_tier = 2
	output_tier = 1
	_update_sprite()
	_refresh_debug_label()


func infrastructure_zone_tier() -> int:
	return EnergyTier.TRANSFORMER_ZONE_TIER


func bind_simulation_proxy(simulation, node_id: int) -> void:
	if simulation == null or node_id <= 0:
		return
	_sim = simulation
	_transformer_node_id = node_id
	set_process(true)
	_refresh_debug_label()
	_refresh_production_indicator()


func prepare_for_removal() -> void:
	reset_production_indicator()


func reset_production_indicator() -> void:
	_tracked_job_id = -1
	if _stage_display != null and _stage_display.has_method("reset"):
		_stage_display.reset()


func _refresh_production_indicator() -> void:
	_ensure_production_indicator()
	if _stage_display == null or _sim == null or _transformer_node_id <= 0:
		reset_production_indicator()
		return
	if _sim.transformer_system == null:
		reset_production_indicator()
		return
	var job = _sim.transformer_system.get_primary_processing_job(_transformer_node_id)
	if job == null or job.get_state() != TransformerJobState.State.PROCESSING:
		reset_production_indicator()
		return
	var stage_state: Dictionary = {}
	if _sim.transformer_system.has_method("get_stage_progress_state"):
		stage_state = _sim.transformer_system.get_stage_progress_state(job)
	var stage_tiers: Array = stage_state.get("stage_tiers", job.get_stage_tiers())
	var fills: Array = stage_state.get("fills", job.get_stage_fill_ratios())
	_tracked_job_id = job.get_job_id()
	_stage_display.set_stage_progress(stage_tiers, fills)


func _ensure_production_indicator() -> void:
	if production_indicator_anchor == null:
		production_indicator_anchor = get_node_or_null("ProductionIndicatorAnchor") as Control
	if production_indicator_anchor == null:
		production_indicator_anchor = Control.new()
		production_indicator_anchor.name = "ProductionIndicatorAnchor"
		production_indicator_anchor.position = Vector2(0.0, -46.0)
		add_child(production_indicator_anchor)
	production_indicator_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if production_indicator_root == null:
		production_indicator_root = (
			production_indicator_anchor.get_node_or_null("ProductionIndicator") as Control
		)
	if production_indicator_root == null:
		production_indicator_root = Control.new()
		production_indicator_root.name = "ProductionIndicator"
		production_indicator_anchor.add_child(production_indicator_root)
	production_indicator_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _stage_display == null:
		_stage_display = TransformerStageDisplayScript.new()
		_stage_display.name = "StageDisplay"
		production_indicator_root.add_child(_stage_display)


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
	var tree := Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		var game_state = tree.root.get_node_or_null("GameState")
		return game_state != null and game_state.show_debug_ui
	return false


func _update_sprite() -> void:
	var is_upward: bool = output_tier > input_tier
	TierVisuals.apply_transformer_sprite(sprite, is_upward)
