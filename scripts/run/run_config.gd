extends Resource
class_name RunConfig

const SinkTierConfig = preload("../sim/sink/sink_tier_config.gd")

@export var config_id: String = "mvp"
@export var failure_limit: int = 5
@export var starting_standard_wire: int = 20
@export var run_seed: int = randi()%1337+1
@export var failed_sink_cleanup_delay: float = 2.0
@export var min_building_distance: int = 2
@export var min_starting_infrastructure_distance: int = 2
@export var final_progression_cycle_id: String = "cycle_04"
@export var sink_development_duration: float = 3.0
@export var starting_sink_grace_period: float = 0.0

@export var starting_generator_cell_x: int = 0
@export var starting_generator_cell_y: int = 0
@export var starting_generator_cell_layer: int = 0

@export var starting_sinks: Array[StartingSinkConfig] = []
@export var phases: Array[SpawnPhaseConfig] = []
@export var sink_tier_config: SinkTierConfig


func get_starting_generator_cell() -> Vector3i:
	return Vector3i(
		starting_generator_cell_x,
		starting_generator_cell_y,
		starting_generator_cell_layer,
	)


func duplicate_config() -> RunConfig:
	var copy := RunConfig.new()
	copy.config_id = config_id
	copy.failure_limit = failure_limit
	copy.starting_standard_wire = starting_standard_wire
	copy.run_seed = run_seed
	copy.failed_sink_cleanup_delay = failed_sink_cleanup_delay
	copy.min_building_distance = min_building_distance
	copy.min_starting_infrastructure_distance = min_starting_infrastructure_distance
	copy.final_progression_cycle_id = final_progression_cycle_id
	copy.sink_development_duration = sink_development_duration
	copy.starting_sink_grace_period = starting_sink_grace_period
	copy.starting_generator_cell_x = starting_generator_cell_x
	copy.starting_generator_cell_y = starting_generator_cell_y
	copy.starting_generator_cell_layer = starting_generator_cell_layer
	for sink in starting_sinks:
		if sink is StartingSinkConfig:
			copy.starting_sinks.append(sink.duplicate_config())
	for phase in phases:
		if phase is SpawnPhaseConfig:
			copy.phases.append(phase.duplicate_config())
	if sink_tier_config != null:
		copy.sink_tier_config = sink_tier_config.duplicate_config()
	return copy
