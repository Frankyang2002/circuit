extends Resource
class_name FreePlayConfig

const SpawnPhaseConfig = preload("spawn_phase_config.gd")

## 0 inherits GameBalance.starting_lives. Free Play settings still override at resolve.
@export var starting_lives: int = 0
@export var starting_standard_wire: int = 24
@export var starting_power_line_count: int = 0
@export var starting_generator_tokens_t1: int = 1
## Negative values inherit GameBalance.
@export var dynamic_sink_first_request_deadline: float = -1.0
@export var starting_sink_first_request_deadline: float = 35.0

@export_group("Tier Unlock Progress")
@export var tier_2_unlock_progress: int = 50
@export var tier_3_unlock_progress: int = 175
@export var tier_4_unlock_progress: int = 400
@export var tier_5_unlock_progress: int = 750

@export_group("Spawn Pressure")
@export var phase_1_active_sink_cap: int = 6
@export var phase_1_spawn_interval_min: float = 12.0
@export var phase_1_spawn_interval_max: float = 18.0
@export var phase_2_active_sink_cap: int = 8
@export var phase_2_spawn_interval_min: float = 10.0
@export var phase_2_spawn_interval_max: float = 15.0
@export var phase_3_active_sink_cap: int = 10
@export var phase_3_spawn_interval_min: float = 9.0
@export var phase_3_spawn_interval_max: float = 13.0
@export var phase_4_active_sink_cap: int = 12
@export var phase_4_spawn_interval_min: float = 8.0
@export var phase_4_spawn_interval_max: float = 12.0
@export var phase_5_active_sink_cap: int = 14
@export var phase_5_spawn_interval_min: float = 7.0
@export var phase_5_spawn_interval_max: float = 11.0
@export var final_phase_continuous_spawning: bool = true

@export_group("Endless Scaling")
## Cycle index (0-based) at which post-tier-5 spawn pressure begins increasing.
@export var endless_scaling_start_cycle_index: int = 4
@export var endless_sink_cap_increment: int = 1
@export var endless_sink_cap_max: int = 48
@export var endless_spawn_interval_reduction: float = 0.12
@export var endless_spawn_interval_min_floor: float = 4.5
@export var endless_spawn_interval_max_floor: float = 7.5

const DEFAULT_PATH := "res://resources/run/free_play_config.tres"

static var _cached: FreePlayConfig = null


static func load_default() -> FreePlayConfig:
	if _cached != null:
		return _cached
	if ResourceLoader.exists(DEFAULT_PATH):
		_cached = load(DEFAULT_PATH) as FreePlayConfig
	if _cached == null:
		_cached = FreePlayConfig.new()
	return _cached


func duplicate_config() -> FreePlayConfig:
	var copy := FreePlayConfig.new()
	copy.starting_lives = starting_lives
	copy.starting_standard_wire = starting_standard_wire
	copy.starting_power_line_count = starting_power_line_count
	copy.starting_generator_tokens_t1 = starting_generator_tokens_t1
	copy.dynamic_sink_first_request_deadline = dynamic_sink_first_request_deadline
	copy.starting_sink_first_request_deadline = starting_sink_first_request_deadline
	copy.tier_2_unlock_progress = tier_2_unlock_progress
	copy.tier_3_unlock_progress = tier_3_unlock_progress
	copy.tier_4_unlock_progress = tier_4_unlock_progress
	copy.tier_5_unlock_progress = tier_5_unlock_progress
	copy.phase_1_active_sink_cap = phase_1_active_sink_cap
	copy.phase_1_spawn_interval_min = phase_1_spawn_interval_min
	copy.phase_1_spawn_interval_max = phase_1_spawn_interval_max
	copy.phase_2_active_sink_cap = phase_2_active_sink_cap
	copy.phase_2_spawn_interval_min = phase_2_spawn_interval_min
	copy.phase_2_spawn_interval_max = phase_2_spawn_interval_max
	copy.phase_3_active_sink_cap = phase_3_active_sink_cap
	copy.phase_3_spawn_interval_min = phase_3_spawn_interval_min
	copy.phase_3_spawn_interval_max = phase_3_spawn_interval_max
	copy.phase_4_active_sink_cap = phase_4_active_sink_cap
	copy.phase_4_spawn_interval_min = phase_4_spawn_interval_min
	copy.phase_4_spawn_interval_max = phase_4_spawn_interval_max
	copy.phase_5_active_sink_cap = phase_5_active_sink_cap
	copy.phase_5_spawn_interval_min = phase_5_spawn_interval_min
	copy.phase_5_spawn_interval_max = phase_5_spawn_interval_max
	copy.final_phase_continuous_spawning = final_phase_continuous_spawning
	copy.endless_scaling_start_cycle_index = endless_scaling_start_cycle_index
	copy.endless_sink_cap_increment = endless_sink_cap_increment
	copy.endless_sink_cap_max = endless_sink_cap_max
	copy.endless_spawn_interval_reduction = endless_spawn_interval_reduction
	copy.endless_spawn_interval_min_floor = endless_spawn_interval_min_floor
	copy.endless_spawn_interval_max_floor = endless_spawn_interval_max_floor
	return copy


func build_spawn_phases() -> Array[SpawnPhaseConfig]:
	var phases: Array[SpawnPhaseConfig] = []
	phases.append(_make_phase(
		"free_play_phase_01",
		SpawnPhaseConfig.TriggerType.IMMEDIATE,
		0,
		0,
		1.0, 0.0, 0.0, 0.0, 0.0,
		phase_1_active_sink_cap,
		phase_1_spawn_interval_min,
		phase_1_spawn_interval_max,
		false,
	))
	phases.append(_make_phase(
		"free_play_phase_02",
		SpawnPhaseConfig.TriggerType.PROGRESS,
		tier_2_unlock_progress,
		0,
		0.7, 0.3, 0.0, 0.0, 0.0,
		phase_2_active_sink_cap,
		phase_2_spawn_interval_min,
		phase_2_spawn_interval_max,
		false,
	))
	phases.append(_make_phase(
		"free_play_phase_03",
		SpawnPhaseConfig.TriggerType.PROGRESS,
		tier_3_unlock_progress,
		0,
		0.5, 0.25, 0.25, 0.0, 0.0,
		phase_3_active_sink_cap,
		phase_3_spawn_interval_min,
		phase_3_spawn_interval_max,
		false,
	))
	phases.append(_make_phase(
		"free_play_phase_04",
		SpawnPhaseConfig.TriggerType.PROGRESS,
		tier_4_unlock_progress,
		0,
		0.35, 0.25, 0.2, 0.2, 0.0,
		phase_4_active_sink_cap,
		phase_4_spawn_interval_min,
		phase_4_spawn_interval_max,
		false,
	))
	phases.append(_make_phase(
		"free_play_phase_05",
		SpawnPhaseConfig.TriggerType.PROGRESS,
		tier_5_unlock_progress,
		0,
		0.25, 0.2, 0.2, 0.18, 0.17,
		phase_5_active_sink_cap,
		phase_5_spawn_interval_min,
		phase_5_spawn_interval_max,
		final_phase_continuous_spawning,
	))
	return phases


func _make_phase(
	phase_id: String,
	trigger_type: SpawnPhaseConfig.TriggerType,
	progress_threshold: int,
	cycle_index_threshold: int,
	t1: float, t2: float, t3: float, t4: float, t5: float,
	active_sink_cap: int,
	spawn_min: float,
	spawn_max: float,
	continuous: bool,
) -> SpawnPhaseConfig:
	var phase := SpawnPhaseConfig.new()
	phase.phase_id = phase_id
	phase.trigger_type = trigger_type
	phase.progress_threshold = progress_threshold
	phase.cycle_index_threshold = cycle_index_threshold
	phase.tier_1_weight = t1
	phase.tier_2_weight = t2
	phase.tier_3_weight = t3
	phase.tier_4_weight = t4
	phase.tier_5_weight = t5
	phase.active_sink_cap = active_sink_cap
	phase.spawn_interval_min = spawn_min
	phase.spawn_interval_max = spawn_max
	phase.continuous_sink_spawning = continuous
	phase.sink_powered_duration_multiplier = 1.0
	phase.request_deadline_multiplier = 1.0
	return phase
