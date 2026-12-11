extends Resource
class_name RunConfig

## Resolved snapshot for one run. Designer defaults live on GameBalance;
## this object stores the values after level/mode overrides are applied.
## Mutable play values (lives remaining, score, inventory, elapsed time)
## live on RunDirector / those systems — not here.

const SinkTierConfig = preload("../sim/sink/sink_tier_config.gd")
const StartingGeneratorConfig = preload("starting_generator_config.gd")
const StartingTransformerConfig = preload("starting_transformer_config.gd")

@export var config_id: String = "mvp"
@export var starting_lives: int = 0
@export var starting_standard_wire: int = 0
@export var starting_power_line_count: int = 0
@export var starting_power_line_links: Array[Vector4i] = []
@export var star_1_score: int = 0
@export var star_2_score: int = 0
@export var star_3_score: int = 0
@export var campaign_level_id: String = ""
@export_multiline var objective_hint: String = ""
@export var packet_speed_multiplier_override: float = 1.0
@export var run_seed: int = 0
@export var failed_sink_cleanup_delay: float = 0.0
@export var min_building_distance: int = 0
@export var min_starting_infrastructure_distance: int = 0
@export var final_progression_cycle_id: String = "cycle_06"
## When false the run never triggers victory (Free Play / endless campaign).
@export var has_victory_condition: bool = true
@export var free_play_map_id: String = ""
@export var unlimited_lives: bool = false
@export var grid_fully_open: bool = false
@export var free_play_settings: Dictionary = {}
@export var run_modifiers: Array[int] = []
@export var sink_development_duration: float = 0.0
@export var starting_sink_grace_period: float = 0.0
## Negative values use SinkTimingConfig.powered_duration.
@export var dynamic_sink_initial_powered_duration: float = -1.0
@export var dynamic_sink_first_request_deadline: float = 0.0
@export var starting_sink_first_request_deadline: float = 0.0
@export var spawn_retry_delay: float = 0.0
@export var super_rewards_enabled: bool = true
@export var spawn_requires_placed_zone: bool = false
@export var has_starting_generator: bool = true
@export var initial_sink_count: int = 0
@export var initial_sink_spawn_delay: float = 0.0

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
@export var starting_demolish_tokens: int = 0

@export var starting_generator_cell_x: int = 0
@export var starting_generator_cell_y: int = 0
@export var starting_generator_cell_layer: int = 0

@export var starting_sinks: Array[StartingSinkConfig] = []
@export var starting_generators: Array = []
@export var starting_transformers: Array[StartingTransformerConfig] = []
@export var phases: Array[SpawnPhaseConfig] = []
@export var sink_tier_config: SinkTierConfig


static var _fresh_seed_counter: int = 0


func _init() -> void:
	var balance = GameBalance.load_default()
	if balance != null:
		balance.apply_to_run_config(self)


## Time-mixed seed for ordinary new campaign / free-play runs. Not used by Daily Challenge.
static func generate_fresh_seed() -> int:
	_fresh_seed_counter += 1
	var mixer := RandomNumberGenerator.new()
	mixer.seed = hash(
		"%d:%d:%d"
		% [Time.get_ticks_usec(), _fresh_seed_counter, OS.get_process_id()]
	)
	return maxi(1, mixer.randi() & 0x7fffffff)


func get_starting_generator_cell() -> Vector3i:
	return Vector3i(
		starting_generator_cell_x,
		starting_generator_cell_y,
		starting_generator_cell_layer,
	)


## True when a starting generator is configured at this cell (not token inventory).
func is_starting_infrastructure_cell(cell: Vector3i) -> bool:
	for generator in starting_generators:
		if generator != null and generator.get_cell() == cell:
			return true
	if has_starting_generator and cell == get_starting_generator_cell():
		return true
	for transformer in starting_transformers:
		if transformer != null and transformer.get_cell() == cell:
			return true
	return false


func duplicate_config() -> RunConfig:
	var copy := RunConfig.new()
	copy.config_id = config_id
	copy.starting_lives = starting_lives
	copy.starting_standard_wire = starting_standard_wire
	copy.starting_power_line_count = starting_power_line_count
	copy.starting_power_line_links = starting_power_line_links.duplicate()
	copy.star_1_score = star_1_score
	copy.star_2_score = star_2_score
	copy.star_3_score = star_3_score
	copy.campaign_level_id = campaign_level_id
	copy.objective_hint = objective_hint
	copy.packet_speed_multiplier_override = packet_speed_multiplier_override
	copy.run_seed = run_seed
	copy.failed_sink_cleanup_delay = failed_sink_cleanup_delay
	copy.min_building_distance = min_building_distance
	copy.min_starting_infrastructure_distance = min_starting_infrastructure_distance
	copy.final_progression_cycle_id = final_progression_cycle_id
	copy.has_victory_condition = has_victory_condition
	copy.free_play_map_id = free_play_map_id
	copy.unlimited_lives = unlimited_lives
	copy.grid_fully_open = grid_fully_open
	copy.free_play_settings = free_play_settings.duplicate(true)
	copy.run_modifiers = run_modifiers.duplicate()
	copy.sink_development_duration = sink_development_duration
	copy.starting_sink_grace_period = starting_sink_grace_period
	copy.dynamic_sink_initial_powered_duration = dynamic_sink_initial_powered_duration
	copy.dynamic_sink_first_request_deadline = dynamic_sink_first_request_deadline
	copy.starting_sink_first_request_deadline = starting_sink_first_request_deadline
	copy.spawn_retry_delay = spawn_retry_delay
	copy.super_rewards_enabled = super_rewards_enabled
	copy.spawn_requires_placed_zone = spawn_requires_placed_zone
	copy.has_starting_generator = has_starting_generator
	copy.initial_sink_count = initial_sink_count
	copy.initial_sink_spawn_delay = initial_sink_spawn_delay
	copy.starting_generator_tokens_t1 = starting_generator_tokens_t1
	copy.starting_generator_tokens_t2 = starting_generator_tokens_t2
	copy.starting_generator_tokens_t3 = starting_generator_tokens_t3
	copy.starting_generator_tokens_t4 = starting_generator_tokens_t4
	copy.starting_generator_tokens_t5 = starting_generator_tokens_t5
	copy.starting_universal_generator_tokens = starting_universal_generator_tokens
	copy.starting_step_up_transformer_tokens = starting_step_up_transformer_tokens
	copy.starting_step_down_transformer_tokens = starting_step_down_transformer_tokens
	copy.starting_zone_tokens_t1 = starting_zone_tokens_t1
	copy.starting_zone_tokens_t2 = starting_zone_tokens_t2
	copy.starting_zone_tokens_t3 = starting_zone_tokens_t3
	copy.starting_zone_tokens_t4 = starting_zone_tokens_t4
	copy.starting_zone_tokens_t5 = starting_zone_tokens_t5
	copy.starting_demolish_tokens = starting_demolish_tokens
	copy.starting_generator_cell_x = starting_generator_cell_x
	copy.starting_generator_cell_y = starting_generator_cell_y
	copy.starting_generator_cell_layer = starting_generator_cell_layer
	for sink in starting_sinks:
		if sink is StartingSinkConfig:
			copy.starting_sinks.append(sink.duplicate_config())
	for generator in starting_generators:
		if generator != null:
			copy.starting_generators.append(generator.duplicate_config())
	for transformer in starting_transformers:
		if transformer != null:
			copy.starting_transformers.append(transformer.duplicate_config())
	for phase in phases:
		if phase is SpawnPhaseConfig:
			copy.phases.append(phase.duplicate_config())
	if sink_tier_config != null:
		copy.sink_tier_config = sink_tier_config.duplicate_config()
	return copy
