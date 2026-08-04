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
@export var starting_wire_count: int = 25
@export var starting_power_line_count: int = 0
@export var starting_transformer_count: int = 0
@export var starting_junction_count: int = 0

@export_group("Starting State")
@export var starting_entities: Array[StartingEntityPlacement] = []
@export var initial_sink_count: int = 2

@export_group("Objective")
@export var target_power_delivered: int = 30
@export var star_1_score: int = 0
@export var star_2_score: int = 0
@export var star_3_score: int = 0
@export var failed_sink_limit: int = 3
@export_multiline var objective_hint: String = ""
@export var packet_speed_multiplier: float = 1.0
## Negative values inherit RunConfig default (-1 → normal powered duration).
@export var dynamic_sink_initial_powered_duration: float = -1.0
@export var dynamic_sink_first_request_deadline: float = 25.0
@export var starting_sink_first_request_deadline: float = 30.0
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
@export var spawn_requires_placed_zone: bool = false
