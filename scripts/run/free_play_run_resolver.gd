extends RefCounted
class_name FreePlayRunResolver

const RunConfig = preload("run_config.gd")
const SpawnPhaseConfig = preload("spawn_phase_config.gd")
const FreePlayConfigScript = preload("free_play_config.gd")
const FreePlaySettingsScript = preload("free_play_settings.gd")
const FreePlayMapConfigScript = preload("free_play_map_config.gd")
const LevelRunBuilder = preload("../level/level_run_builder.gd")
const RunModifier = preload("run_modifier.gd")

const RELAXED_SPAWN_MULTIPLIER: float = 1.25
const FAST_SPAWN_MULTIPLIER: float = 0.82
const RELAXED_ENDLESS_MULTIPLIER: float = 0.75
const FAST_ENDLESS_MULTIPLIER: float = 1.35

const SCARCE_WIRE_MULTIPLIER: float = 0.7
const GENEROUS_WIRE_MULTIPLIER: float = 1.35


class ResolvedRun:
	var run_config: RunConfig
	var free_play_config: FreePlayConfig
	var settings: FreePlaySettings
	var grid_fully_open: bool = false
	var unlimited_lives: bool = false
	var modifiers: Array[int] = []


static func resolve(map_config: FreePlayMapConfig, settings: FreePlaySettings) -> ResolvedRun:
	var resolved := ResolvedRun.new()
	resolved.settings = settings.duplicate_settings() if settings != null else FreePlaySettingsScript.standard_defaults()
	if map_config != null:
		resolved.settings.map_id = map_config.map_id
	var base_config: FreePlayConfig = FreePlayConfigScript.load_default().duplicate_config()
	_apply_demand_preset(base_config, resolved.settings.demand_preset)
	var run_config := LevelRunBuilder.build_free_play_config(map_config, base_config)
	_apply_resource_preset(run_config, resolved.settings.resource_preset)
	_apply_lives(run_config, resolved.settings)
	resolved.run_config = run_config
	resolved.free_play_config = base_config
	resolved.grid_fully_open = resolved.settings.grid_mode == FreePlaySettingsScript.GridMode.FULLY_OPEN
	resolved.unlimited_lives = resolved.settings.is_unlimited_lives()
	resolved.modifiers = RunModifier.normalize_list(resolved.settings.modifiers)
	run_config.unlimited_lives = resolved.unlimited_lives
	run_config.grid_fully_open = resolved.grid_fully_open
	run_config.free_play_settings = resolved.settings.to_dictionary()
	run_config.run_modifiers = resolved.modifiers.duplicate()
	return resolved


static func _apply_demand_preset(config: FreePlayConfig, demand_preset: int) -> void:
	var spawn_multiplier: float = 1.0
	var endless_multiplier: float = 1.0
	match demand_preset:
		FreePlaySettingsScript.DemandPreset.RELAXED:
			spawn_multiplier = RELAXED_SPAWN_MULTIPLIER
			endless_multiplier = RELAXED_ENDLESS_MULTIPLIER
		FreePlaySettingsScript.DemandPreset.FAST:
			spawn_multiplier = FAST_SPAWN_MULTIPLIER
			endless_multiplier = FAST_ENDLESS_MULTIPLIER
	_apply_spawn_multiplier(config, spawn_multiplier)
	config.endless_spawn_interval_reduction *= endless_multiplier
	config.endless_sink_cap_increment = maxi(
		1,
		int(round(float(config.endless_sink_cap_increment) * endless_multiplier)),
	)


static func _apply_spawn_multiplier(config: FreePlayConfig, multiplier: float) -> void:
	config.phase_1_spawn_interval_min *= multiplier
	config.phase_1_spawn_interval_max *= multiplier
	config.phase_2_spawn_interval_min *= multiplier
	config.phase_2_spawn_interval_max *= multiplier
	config.phase_3_spawn_interval_min *= multiplier
	config.phase_3_spawn_interval_max *= multiplier
	config.phase_4_spawn_interval_min *= multiplier
	config.phase_4_spawn_interval_max *= multiplier
	config.phase_5_spawn_interval_min *= multiplier
	config.phase_5_spawn_interval_max *= multiplier


static func _apply_resource_preset(run_config: RunConfig, resource_preset: int) -> void:
	match resource_preset:
		FreePlaySettingsScript.ResourcePreset.SCARCE:
			run_config.starting_standard_wire = maxi(
				8,
				int(round(float(run_config.starting_standard_wire) * SCARCE_WIRE_MULTIPLIER)),
			)
		FreePlaySettingsScript.ResourcePreset.GENEROUS:
			run_config.starting_standard_wire = int(
				round(float(run_config.starting_standard_wire) * GENEROUS_WIRE_MULTIPLIER),
			)


static func _apply_lives(run_config: RunConfig, settings: FreePlaySettings) -> void:
	if settings.is_unlimited_lives():
		run_config.unlimited_lives = true
		run_config.starting_lives = 9999
	else:
		run_config.unlimited_lives = false
		run_config.starting_lives = maxi(1, settings.lives_mode)
