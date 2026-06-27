extends RefCounted
class_name RunDefaults

const RunConfig = preload("run_config.gd")
const SinkTierConfig = preload("../sim/sink/sink_tier_config.gd")
const StartingSinkConfig = preload("starting_sink_config.gd")
const SpawnPhaseConfig = preload("spawn_phase_config.gd")

const MVP_CONFIG_PATH := "res://resources/run/mvp_run_config.tres"
const SINK_TIER_CONFIG_PATH := "res://resources/run/sink_tier_config.tres"


static func mvp_config() -> RunConfig:
	if ResourceLoader.exists(MVP_CONFIG_PATH):
		var loaded = load(MVP_CONFIG_PATH)
		if loaded is RunConfig:
			return (loaded as RunConfig).duplicate_config()
	return _build_fallback_mvp_config()


static func _build_fallback_mvp_config() -> RunConfig:
	var config := RunConfig.new()
	config.config_id = "mvp"
	config.failure_limit = 5
	config.starting_standard_wire = 20
	config.run_seed = 1337
	config.failed_sink_cleanup_delay = 2.0
	config.min_building_distance = 2
	config.min_starting_infrastructure_distance = 2
	config.final_progression_cycle_id = "cycle_02"
	config.sink_development_duration = 3.0
	config.starting_sink_grace_period = 0.0
	config.starting_generator_cell_x = 0
	config.starting_generator_cell_y = 0
	config.starting_generator_cell_layer = 0

	var sink_a := StartingSinkConfig.new()
	sink_a.tier = 1
	sink_a.cell_x = 3
	sink_a.cell_y = 0
	sink_a.cell_layer = 0
	sink_a.initial_powered_duration = 15.0

	var sink_b := StartingSinkConfig.new()
	sink_b.tier = 1
	sink_b.cell_x = -3
	sink_b.cell_y = 0
	sink_b.cell_layer = 0
	sink_b.initial_powered_duration = 15.0

	config.starting_sinks = [sink_a, sink_b]
	config.phases = [
		_build_phase_1(),
		_build_phase_2(),
		_build_phase_3(),
		_build_phase_4(),
	]
	config.sink_tier_config = _load_sink_tier_config()
	return config


static func _load_sink_tier_config() -> SinkTierConfig:
	if ResourceLoader.exists(SINK_TIER_CONFIG_PATH):
		var loaded = load(SINK_TIER_CONFIG_PATH)
		if loaded is SinkTierConfig:
			return (loaded as SinkTierConfig).duplicate_config()
	return SinkTierConfig.default_config()


static func _build_phase_1() -> SpawnPhaseConfig:
	var phase := SpawnPhaseConfig.new()
	phase.phase_id = "phase_01"
	phase.trigger_type = SpawnPhaseConfig.TriggerType.IMMEDIATE
	phase.tier_1_weight = 1.0
	phase.active_sink_cap = 6
	phase.spawn_interval_min = 10.0
	phase.spawn_interval_max = 16.0
	return phase


static func _build_phase_2() -> SpawnPhaseConfig:
	var phase := SpawnPhaseConfig.new()
	phase.phase_id = "phase_02"
	phase.trigger_type = SpawnPhaseConfig.TriggerType.PROGRESS
	phase.progress_threshold = 50
	phase.tier_1_weight = 0.7
	phase.tier_2_weight = 0.3
	phase.active_sink_cap = 8
	phase.spawn_interval_min = 8.0
	phase.spawn_interval_max = 14.0
	return phase


static func _build_phase_3() -> SpawnPhaseConfig:
	var phase := SpawnPhaseConfig.new()
	phase.phase_id = "phase_03"
	phase.trigger_type = SpawnPhaseConfig.TriggerType.CYCLE_INDEX
	phase.cycle_index_threshold = 1
	phase.tier_1_weight = 0.5
	phase.tier_2_weight = 0.3
	phase.tier_3_weight = 0.2
	phase.active_sink_cap = 10
	phase.spawn_interval_min = 7.0
	phase.spawn_interval_max = 12.0
	return phase


static func _build_phase_4() -> SpawnPhaseConfig:
	var phase := SpawnPhaseConfig.new()
	phase.phase_id = "phase_04"
	phase.trigger_type = SpawnPhaseConfig.TriggerType.PROGRESS
	phase.progress_threshold = 175
	phase.tier_1_weight = 0.35
	phase.tier_2_weight = 0.25
	phase.tier_3_weight = 0.2
	phase.tier_4_weight = 0.2
	phase.active_sink_cap = 12
	phase.spawn_interval_min = 6.0
	phase.spawn_interval_max = 11.0
	return phase
