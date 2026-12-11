extends Resource
class_name SpawnPhaseConfig

enum TriggerType {
	IMMEDIATE,
	PROGRESS,
	CYCLE_INDEX,
}

@export var phase_id: String = ""
@export var trigger_type: TriggerType = TriggerType.IMMEDIATE
@export var progress_threshold: int = 0
@export var cycle_index_threshold: int = 0
@export var min_duration: float = 0.0

@export var tier_1_weight: float = 1.0
@export var tier_2_weight: float = 0.0
@export var tier_3_weight: float = 0.0
@export var tier_4_weight: float = 0.0
@export var tier_5_weight: float = 0.0

@export var active_sink_cap: int = 99
## When true, active_sink_cap is a safety guard only; spawning continues until emergency cap.
@export var continuous_sink_spawning: bool = false
## Free Play / Daily random interval. Campaign ignores these and uses GameBalance.sink_spawn_intervals.
@export var spawn_interval_min: float = 10.0
@export var spawn_interval_max: float = 15.0
@export var sink_powered_duration_multiplier: float = 1.0
@export var request_deadline_multiplier: float = 1.0


func get_tier_weights() -> Dictionary:
	return {
		1: tier_1_weight,
		2: tier_2_weight,
		3: tier_3_weight,
		4: tier_4_weight,
		5: tier_5_weight,
	}


func duplicate_config() -> SpawnPhaseConfig:
	var copy := SpawnPhaseConfig.new()
	copy.phase_id = phase_id
	copy.trigger_type = trigger_type
	copy.progress_threshold = progress_threshold
	copy.cycle_index_threshold = cycle_index_threshold
	copy.min_duration = min_duration
	copy.tier_1_weight = tier_1_weight
	copy.tier_2_weight = tier_2_weight
	copy.tier_3_weight = tier_3_weight
	copy.tier_4_weight = tier_4_weight
	copy.tier_5_weight = tier_5_weight
	copy.active_sink_cap = active_sink_cap
	copy.continuous_sink_spawning = continuous_sink_spawning
	copy.spawn_interval_min = spawn_interval_min
	copy.spawn_interval_max = spawn_interval_max
	copy.sink_powered_duration_multiplier = sink_powered_duration_multiplier
	copy.request_deadline_multiplier = request_deadline_multiplier
	return copy
