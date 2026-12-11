extends Resource
class_name LevelPhaseDefinition

@export var phase_id: StringName = &""
## Score / progress at which this phase becomes active. Compared to ProgressionSystem.total_progress.
@export var begins_at_progress: int = 0

@export var active_zone_ids: Array[StringName] = []

@export var tier_1_weight: float = 1.0
@export var tier_2_weight: float = 0.0
@export var tier_3_weight: float = 0.0
@export var tier_4_weight: float = 0.0
@export var tier_5_weight: float = 0.0

@export var allowed_upgrade_ids: Array[StringName] = []

@export var maximum_active_sinks: int = 10
## When true, gameplay sink caps are ignored; only RunDirector.EMERGENCY_ACTIVE_SINK_CAP applies.
@export var continuous_sink_spawning: bool = false
@export var powered_duration_multiplier: float = 1.0
@export var request_deadline_multiplier: float = 1.0


func get_tier_weights() -> Dictionary:
	return {
		1: tier_1_weight,
		2: tier_2_weight,
		3: tier_3_weight,
		4: tier_4_weight,
		5: tier_5_weight,
	}


func duplicate_phase() -> LevelPhaseDefinition:
	var copy := LevelPhaseDefinition.new()
	copy.phase_id = phase_id
	copy.begins_at_progress = begins_at_progress
	copy.active_zone_ids = active_zone_ids.duplicate()
	copy.tier_1_weight = tier_1_weight
	copy.tier_2_weight = tier_2_weight
	copy.tier_3_weight = tier_3_weight
	copy.tier_4_weight = tier_4_weight
	copy.tier_5_weight = tier_5_weight
	copy.allowed_upgrade_ids = allowed_upgrade_ids.duplicate()
	copy.maximum_active_sinks = maximum_active_sinks
	copy.continuous_sink_spawning = continuous_sink_spawning
	copy.powered_duration_multiplier = powered_duration_multiplier
	copy.request_deadline_multiplier = request_deadline_multiplier
	return copy
