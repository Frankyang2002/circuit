extends RefCounted
class_name LevelRunBuilder

const RunConfig = preload("../run/run_config.gd")
const SpawnPhaseConfig = preload("../run/spawn_phase_config.gd")
const StartingSinkConfig = preload("../run/starting_sink_config.gd")
const StartingGeneratorConfig = preload("../run/starting_generator_config.gd")
const RunDefaults = preload("../run/run_defaults.gd")
const LevelDefinitionScript = preload("level_definition.gd")
const LevelPhaseDefinitionScript = preload("level_phase_definition.gd")
const MapDefinitionScript = preload("../map/map_definition.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")


static func build_run_config(level: LevelDefinition) -> RunConfig:
	var config := RunConfig.new()
	config.config_id = String(level.level_id)
	config.failure_limit = level.failed_sink_limit
	config.starting_standard_wire = level.starting_wire_count
	config.starting_power_line_count = level.starting_power_line_count
	config.target_power_delivered = 0
	config.star_1_score = level.star_1_score
	config.star_2_score = level.star_2_score
	config.star_3_score = level.star_3_score
	config.campaign_level_id = String(level.level_id)
	config.objective_hint = level.objective_hint
	config.packet_speed_multiplier = level.packet_speed_multiplier
	config.run_seed = hash(String(level.level_id)) & 0x7fffffff
	config.final_progression_cycle_id = ""
	config.sink_tier_config = RunDefaults._load_sink_tier_config()
	config.super_rewards_enabled = level.super_rewards_enabled
	config.spawn_requires_placed_zone = level.spawn_requires_placed_zone
	if level.map_definition != null and level.map_definition.spawn_requires_placed_zone:
		config.spawn_requires_placed_zone = true
	if level.dynamic_sink_initial_powered_duration >= 0.0:
		config.dynamic_sink_initial_powered_duration = level.dynamic_sink_initial_powered_duration
	config.dynamic_sink_first_request_deadline = level.dynamic_sink_first_request_deadline
	config.starting_sink_first_request_deadline = level.starting_sink_first_request_deadline
	_apply_starting_token_inventory(level, config)
	config.phases = _build_phases(level.phases)
	_apply_starting_entities(level, config)
	return config


static func build_free_play_config(map_def: MapDefinition) -> RunConfig:
	var config := RunConfig.new()
	config.config_id = "free_play_%s" % String(map_def.map_id)
	config.failure_limit = 5
	config.starting_standard_wire = 30
	config.starting_power_line_count = 0
	config.target_power_delivered = 0
	config.run_seed = hash(String(map_def.map_id)) & 0x7fffffff
	config.final_progression_cycle_id = "cycle_04"
	config.sink_tier_config = RunDefaults._load_sink_tier_config()
	config.phases = []
	var mvp := RunDefaults.mvp_config()
	for phase in mvp.phases:
		if phase is SpawnPhaseConfig:
			config.phases.append(phase.duplicate_config())
	var generator := StartingEntityPlacementScript.new()
	generator.entity_type = StartingEntityPlacementScript.EntityType.GENERATOR
	generator.cell_x = 0
	generator.cell_y = 0
	var sink_a := StartingEntityPlacementScript.new()
	sink_a.entity_type = StartingEntityPlacementScript.EntityType.SINK
	sink_a.tier = 1
	sink_a.cell_x = 3
	sink_a.cell_y = 0
	var sink_b := StartingEntityPlacementScript.new()
	sink_b.entity_type = StartingEntityPlacementScript.EntityType.SINK
	sink_b.tier = 1
	sink_b.cell_x = -3
	sink_b.cell_y = 0
	_apply_entities_to_config([generator, sink_a, sink_b], config)
	return config


static func _build_phases(phases: Array[LevelPhaseDefinition]) -> Array[SpawnPhaseConfig]:
	var result: Array[SpawnPhaseConfig] = []
	for index in range(phases.size()):
		var phase: LevelPhaseDefinition = phases[index]
		var spawn := SpawnPhaseConfig.new()
		spawn.phase_id = String(phase.phase_id)
		if index == 0:
			spawn.trigger_type = SpawnPhaseConfig.TriggerType.IMMEDIATE
		else:
			spawn.trigger_type = SpawnPhaseConfig.TriggerType.PROGRESS
			spawn.progress_threshold = phase.begins_at_power_delivered
		spawn.tier_1_weight = phase.tier_1_weight
		spawn.tier_2_weight = phase.tier_2_weight
		spawn.tier_3_weight = phase.tier_3_weight
		spawn.tier_4_weight = phase.tier_4_weight
		spawn.tier_5_weight = phase.tier_5_weight
		spawn.active_sink_cap = phase.maximum_active_sinks
		spawn.continuous_sink_spawning = phase.continuous_sink_spawning
		spawn.spawn_interval_min = phase.sink_spawn_interval
		if phase.sink_spawn_interval_max > 0.0:
			spawn.spawn_interval_max = phase.sink_spawn_interval_max
		else:
			spawn.spawn_interval_max = phase.sink_spawn_interval * 1.25
		spawn.sink_powered_duration_multiplier = _phase_powered_multiplier(phase)
		spawn.request_deadline_multiplier = _phase_deadline_multiplier(phase)
		result.append(spawn)
	return result


static func _phase_powered_multiplier(phase: LevelPhaseDefinition) -> float:
	if not is_equal_approx(phase.powered_duration_multiplier, 1.0):
		return phase.powered_duration_multiplier
	if not is_equal_approx(phase.demand_multiplier, 1.0):
		return phase.demand_multiplier
	return 1.0


static func _phase_deadline_multiplier(phase: LevelPhaseDefinition) -> float:
	if not is_equal_approx(phase.request_deadline_multiplier, 1.0):
		return phase.request_deadline_multiplier
	if not is_equal_approx(phase.demand_multiplier, 1.0):
		return phase.demand_multiplier
	return 1.0


static func _apply_starting_token_inventory(level: LevelDefinition, config: RunConfig) -> void:
	config.starting_generator_tokens_t1 = level.starting_generator_tokens_t1
	config.starting_generator_tokens_t2 = level.starting_generator_tokens_t2
	config.starting_generator_tokens_t3 = level.starting_generator_tokens_t3
	config.starting_generator_tokens_t4 = level.starting_generator_tokens_t4
	config.starting_generator_tokens_t5 = level.starting_generator_tokens_t5
	config.starting_universal_generator_tokens = level.starting_universal_generator_tokens
	config.starting_step_up_transformer_tokens = level.starting_step_up_transformer_tokens
	config.starting_step_down_transformer_tokens = level.starting_step_down_transformer_tokens
	config.starting_zone_tokens_t1 = level.starting_zone_tokens_t1
	config.starting_zone_tokens_t2 = level.starting_zone_tokens_t2
	config.starting_zone_tokens_t3 = level.starting_zone_tokens_t3
	config.starting_zone_tokens_t4 = level.starting_zone_tokens_t4
	config.starting_zone_tokens_t5 = level.starting_zone_tokens_t5


static func _apply_starting_entities(level: LevelDefinition, config: RunConfig) -> void:
	_apply_entities_to_config(level.starting_entities, config)


static func _apply_entities_to_config(entities: Array[StartingEntityPlacement], config: RunConfig) -> void:
	config.starting_sinks.clear()
	config.starting_generators.clear()
	config.has_starting_generator = false
	for entity in entities:
		if entity == null:
			continue
		match entity.entity_type:
			StartingEntityPlacementScript.EntityType.GENERATOR:
				var gen = StartingGeneratorConfig.new()
				var gen_cell: Vector3i = entity.get_cell()
				gen.tier = entity.tier
				gen.cell_x = gen_cell.x
				gen.cell_y = gen_cell.y
				gen.cell_layer = gen_cell.z
				gen.is_universal = entity.is_universal
				config.starting_generators.append(gen)
				config.has_starting_generator = true
				config.starting_generator_cell_x = gen_cell.x
				config.starting_generator_cell_y = gen_cell.y
				config.starting_generator_cell_layer = gen_cell.z
			StartingEntityPlacementScript.EntityType.SINK:
				var sink := StartingSinkConfig.new()
				var sink_cell: Vector3i = entity.get_cell()
				sink.tier = entity.tier
				sink.cell_x = sink_cell.x
				sink.cell_y = sink_cell.y
				sink.cell_layer = sink_cell.z
				sink.initial_powered_duration = entity.initial_powered_duration
				sink.initial_request_deadline = entity.initial_request_deadline
				sink.initial_demand_delay = entity.initial_demand_delay
				config.starting_sinks.append(sink)
