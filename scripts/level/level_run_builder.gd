extends RefCounted
class_name LevelRunBuilder

const RunConfig = preload("../run/run_config.gd")
const SpawnPhaseConfig = preload("../run/spawn_phase_config.gd")
const StartingSinkConfig = preload("../run/starting_sink_config.gd")
const StartingGeneratorConfig = preload("../run/starting_generator_config.gd")
const StartingTransformerConfig = preload("../run/starting_transformer_config.gd")
const RunDefaults = preload("../run/run_defaults.gd")
const LevelDefinitionScript = preload("level_definition.gd")
const LevelPhaseDefinitionScript = preload("level_phase_definition.gd")
const MapDefinitionScript = preload("../map/map_definition.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")
const FreePlayConfigScript = preload("../run/free_play_config.gd")
const FreePlayMapConfigScript = preload("../run/free_play_map_config.gd")
const MapCatalog = preload("../map/map_catalog.gd")


static func build_run_config(level: LevelDefinition) -> RunConfig:
	var config := RunConfig.new()
	level.apply_overrides_to_run_config(config)
	config.run_seed = RunConfig.generate_fresh_seed()
	config.final_progression_cycle_id = ""
	config.has_victory_condition = false
	config.sink_tier_config = RunDefaults._load_sink_tier_config()
	config.phases = _build_phases(level.phases)
	_apply_entities_to_config(level.starting_entities, config)
	return config


static func build_free_play_config(
	map_config: FreePlayMapConfig,
	play_config: FreePlayConfig = null,
) -> RunConfig:
	var map_def: MapDefinition = map_config.map_definition if map_config != null else null
	var config_source: FreePlayConfig = (
		play_config.duplicate_config() if play_config != null
		else FreePlayConfigScript.load_default().duplicate_config()
	)
	var config := RunConfig.new()
	config.config_id = "free_play_%s" % String(map_def.map_id if map_def != null else "unknown")
	if config_source.starting_lives > 0:
		config.starting_lives = config_source.starting_lives
	if map_config != null and map_config.override_starting_wire >= 0:
		config.starting_standard_wire = map_config.override_starting_wire
	else:
		config.starting_standard_wire = config_source.starting_standard_wire
	config.starting_power_line_count = config_source.starting_power_line_count
	config.run_seed = RunConfig.generate_fresh_seed()
	config.final_progression_cycle_id = ""
	config.has_victory_condition = false
	config.free_play_map_id = String(map_config.map_id if map_config != null else "")
	config.sink_tier_config = RunDefaults._load_sink_tier_config()
	if config_source.dynamic_sink_first_request_deadline >= 0.0:
		config.dynamic_sink_first_request_deadline = config_source.dynamic_sink_first_request_deadline
	if config_source.starting_sink_first_request_deadline >= 0.0:
		config.starting_sink_first_request_deadline = config_source.starting_sink_first_request_deadline
	config.starting_generator_tokens_t1 = config_source.starting_generator_tokens_t1
	config.phases = config_source.build_spawn_phases()
	var entities: Array[StartingEntityPlacement] = []
	if map_config != null and not map_config.starting_entities.is_empty():
		entities = map_config.starting_entities
	else:
		entities = MapCatalog.default_free_play_starting_entities()
	_apply_entities_to_config(entities, config)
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
			spawn.progress_threshold = phase.begins_at_progress
		spawn.tier_1_weight = phase.tier_1_weight
		spawn.tier_2_weight = phase.tier_2_weight
		spawn.tier_3_weight = phase.tier_3_weight
		spawn.tier_4_weight = phase.tier_4_weight
		spawn.tier_5_weight = phase.tier_5_weight
		spawn.active_sink_cap = phase.maximum_active_sinks
		spawn.continuous_sink_spawning = phase.continuous_sink_spawning
		## Campaign cadence uses GameBalance.sink_spawn_intervals, not phase min/max.
		spawn.spawn_interval_min = 0.0
		spawn.spawn_interval_max = 0.0
		spawn.sink_powered_duration_multiplier = phase.powered_duration_multiplier
		spawn.request_deadline_multiplier = phase.request_deadline_multiplier
		result.append(spawn)
	return result


static func _apply_entities_to_config(entities: Array[StartingEntityPlacement], config: RunConfig) -> void:
	config.starting_sinks.clear()
	config.starting_generators.clear()
	config.starting_transformers.clear()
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
			StartingEntityPlacementScript.EntityType.TRANSFORMER:
				var transformer: StartingTransformerConfig = StartingTransformerConfig.new()
				var tx_cell: Vector3i = entity.get_cell()
				transformer.cell_x = tx_cell.x
				transformer.cell_y = tx_cell.y
				transformer.cell_layer = tx_cell.z
				transformer.direction = entity.transformer_direction
				transformer.is_fixed = entity.is_fixed_infrastructure
				config.starting_transformers.append(transformer)
