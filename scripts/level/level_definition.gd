extends Resource
class_name LevelDefinition

const MapDefinitionScript = preload("../map/map_definition.gd")
const LevelPhaseDefinitionScript = preload("level_phase_definition.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")

@export_group("Identity")
@export var level_id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var chapter_title: String = ""
@export_multiline var menu_description: String = ""
@export var mechanic_label: String = ""
@export var level_number: int = 1
@export var unlocked_by_default: bool = false
@export var is_playable: bool = true

@export_group("Map")
@export var map_definition: MapDefinition

@export_group("Phases")
@export var phases: Array[LevelPhaseDefinition] = []

@export_group("Starting Inventory")
## 0 inherits GameBalance.starting_standard_wire_length.
@export var starting_wire_count: int = 0
@export var starting_power_line_count: int = 0

@export_group("Starting State")
@export var starting_entities: Array[StartingEntityPlacement] = []
## Directed power-line connections placed at run start as infrastructure, not inventory.
## Each Vector4i is (from_x, from_y, to_x, to_y) on layer 0.
@export var starting_power_line_links: Array[Vector4i] = []
## Negative values inherit GameBalance.
@export var initial_sink_count: int = -1
@export var initial_sink_spawn_delay: float = -1.0

@export_group("Objective")
@export var star_1_score: int = 0
@export var star_2_score: int = 0
@export var star_3_score: int = 0
## HUD lives at run start. 0 inherits GameBalance.starting_lives.
@export var starting_lives: int = 0
@export_multiline var objective_hint: String = ""
@export var packet_speed_multiplier_override: float = 1.0
## Negative values inherit GameBalance (or SinkTimingConfig powered duration).
@export var dynamic_sink_initial_powered_duration: float = -1.0
@export var dynamic_sink_first_request_deadline: float = -1.0
@export var starting_sink_first_request_deadline: float = -1.0
## Negative values inherit GameBalance.sink_development_duration.
@export var sink_development_duration_override: float = -1.0
@export var super_rewards_enabled: bool = true

@export_group("Starting Token Inventory")
@export var starting_generator_tokens_t1: int = 0
@export var starting_generator_tokens_t2: int = 0
@export var starting_generator_tokens_t3: int = 0
@export var starting_generator_tokens_t4: int = 0
@export var starting_generator_tokens_t5: int = 0
@export var starting_universal_generator_tokens: int = 0
@export var starting_step_up_transformer_tokens: int = 0
@export var starting_step_down_transformer_tokens: int = 0
@export var starting_zone_tokens_t1: int = 0
@export var starting_zone_tokens_t2: int = 0
@export var starting_zone_tokens_t3: int = 0
@export var starting_zone_tokens_t4: int = 0
@export var starting_zone_tokens_t5: int = 0


## Copy this level's identity, inventory, and any explicit overrides onto a
## RunConfig that already has GameBalance defaults applied.
func apply_overrides_to_run_config(config: RunConfig) -> void:
	if config == null:
		return
	config.config_id = String(level_id)
	config.campaign_level_id = String(level_id)
	config.objective_hint = objective_hint
	config.star_1_score = star_1_score
	config.star_2_score = star_2_score
	config.star_3_score = star_3_score
	config.packet_speed_multiplier_override = packet_speed_multiplier_override
	config.super_rewards_enabled = super_rewards_enabled
	if map_definition != null:
		config.spawn_requires_placed_zone = map_definition.spawn_requires_placed_zone
	config.starting_power_line_count = starting_power_line_count
	config.starting_power_line_links = starting_power_line_links.duplicate()
	if starting_lives > 0:
		config.starting_lives = starting_lives
	if starting_wire_count > 0:
		config.starting_standard_wire = starting_wire_count
	if initial_sink_count >= 0:
		config.initial_sink_count = initial_sink_count
	if initial_sink_spawn_delay >= 0.0:
		config.initial_sink_spawn_delay = initial_sink_spawn_delay
	if dynamic_sink_initial_powered_duration >= 0.0:
		config.dynamic_sink_initial_powered_duration = dynamic_sink_initial_powered_duration
	if dynamic_sink_first_request_deadline >= 0.0:
		config.dynamic_sink_first_request_deadline = dynamic_sink_first_request_deadline
	if starting_sink_first_request_deadline >= 0.0:
		config.starting_sink_first_request_deadline = starting_sink_first_request_deadline
	if sink_development_duration_override >= 0.0:
		config.sink_development_duration = sink_development_duration_override
	config.starting_generator_tokens_t1 = starting_generator_tokens_t1
	config.starting_generator_tokens_t2 = starting_generator_tokens_t2
	config.starting_generator_tokens_t3 = starting_generator_tokens_t3
	config.starting_generator_tokens_t4 = starting_generator_tokens_t4
	config.starting_generator_tokens_t5 = starting_generator_tokens_t5
	config.starting_universal_generator_tokens = starting_universal_generator_tokens
	config.starting_step_up_transformer_tokens = starting_step_up_transformer_tokens
	config.starting_step_down_transformer_tokens = starting_step_down_transformer_tokens
	config.starting_zone_tokens_t1 = starting_zone_tokens_t1
	config.starting_zone_tokens_t2 = starting_zone_tokens_t2
	config.starting_zone_tokens_t3 = starting_zone_tokens_t3
	config.starting_zone_tokens_t4 = starting_zone_tokens_t4
	config.starting_zone_tokens_t5 = starting_zone_tokens_t5
