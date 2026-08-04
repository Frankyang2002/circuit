extends Resource
class_name RunConfig

const SinkTierConfig = preload("../sim/sink/sink_tier_config.gd")
const StartingGeneratorConfig = preload("starting_generator_config.gd")

@export var config_id: String = "mvp"
@export var failure_limit: int = 5
@export var starting_standard_wire: int = 20
@export var starting_power_line_count: int = 0
@export var target_power_delivered: int = 0
@export var star_1_score: int = 0
@export var star_2_score: int = 0
@export var star_3_score: int = 0
@export var campaign_level_id: String = ""
@export_multiline var objective_hint: String = ""
@export var packet_speed_multiplier: float = 1.0
@export var run_seed: int = randi()%1337+1
@export var failed_sink_cleanup_delay: float = 2.0
@export var min_building_distance: int = 2
@export var min_starting_infrastructure_distance: int = 2
@export var final_progression_cycle_id: String = "cycle_04"
@export var sink_development_duration: float = 3.0
@export var starting_sink_grace_period: float = 0.0
## Negative values use SinkTimingConfig.powered_duration.
@export var dynamic_sink_initial_powered_duration: float = -1.0
## First demand deadline for dynamically spawned sinks after construction (seconds).
@export var dynamic_sink_first_request_deadline: float = 25.0
## Fallback first-request deadline for starting sinks when per-sink value is unset.
@export var starting_sink_first_request_deadline: float = 30.0
## Short retry when no valid spawn cell is found (seconds).
@export var spawn_retry_delay: float = 2.0
@export var super_rewards_enabled: bool = true
@export var spawn_requires_placed_zone: bool = false
@export var has_starting_generator: bool = true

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

@export var starting_generator_cell_x: int = 0
@export var starting_generator_cell_y: int = 0
@export var starting_generator_cell_layer: int = 0

@export var starting_sinks: Array[StartingSinkConfig] = []
@export var starting_generators: Array = []
@export var phases: Array[SpawnPhaseConfig] = []
@export var sink_tier_config: SinkTierConfig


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
	return false


func duplicate_config() -> RunConfig:
	var copy := RunConfig.new()
	copy.config_id = config_id
	copy.failure_limit = failure_limit
	copy.starting_standard_wire = starting_standard_wire
	copy.starting_power_line_count = starting_power_line_count
	copy.target_power_delivered = target_power_delivered
	copy.star_1_score = star_1_score
	copy.star_2_score = star_2_score
	copy.star_3_score = star_3_score
	copy.campaign_level_id = campaign_level_id
	copy.objective_hint = objective_hint
	copy.packet_speed_multiplier = packet_speed_multiplier
	copy.run_seed = run_seed
	copy.failed_sink_cleanup_delay = failed_sink_cleanup_delay
	copy.min_building_distance = min_building_distance
	copy.min_starting_infrastructure_distance = min_starting_infrastructure_distance
	copy.final_progression_cycle_id = final_progression_cycle_id
	copy.sink_development_duration = sink_development_duration
	copy.starting_sink_grace_period = starting_sink_grace_period
	copy.dynamic_sink_initial_powered_duration = dynamic_sink_initial_powered_duration
	copy.dynamic_sink_first_request_deadline = dynamic_sink_first_request_deadline
	copy.starting_sink_first_request_deadline = starting_sink_first_request_deadline
	copy.spawn_retry_delay = spawn_retry_delay
	copy.super_rewards_enabled = super_rewards_enabled
	copy.spawn_requires_placed_zone = spawn_requires_placed_zone
	copy.has_starting_generator = has_starting_generator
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
	copy.starting_generator_cell_x = starting_generator_cell_x
	copy.starting_generator_cell_y = starting_generator_cell_y
	copy.starting_generator_cell_layer = starting_generator_cell_layer
	for sink in starting_sinks:
		if sink is StartingSinkConfig:
			copy.starting_sinks.append(sink.duplicate_config())
	for generator in starting_generators:
		if generator != null:
			copy.starting_generators.append(generator.duplicate_config())
	for phase in phases:
		if phase is SpawnPhaseConfig:
			copy.phases.append(phase.duplicate_config())
	if sink_tier_config != null:
		copy.sink_tier_config = sink_tier_config.duplicate_config()
	return copy
