extends RefCounted
class_name RunBootstrap

enum Mode {
	CAMPAIGN,
	FREE_PLAY,
	DAILY,
}

const LevelDefinitionScript = preload("res://scripts/level/level_definition.gd")
const MapDefinitionScript = preload("res://scripts/map/map_definition.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const RunConfig = preload("res://scripts/run/run_config.gd")
const LevelPhaseDefinitionScript = preload("res://scripts/level/level_phase_definition.gd")
const FreePlayMapConfigScript = preload("res://scripts/run/free_play_map_config.gd")
const FreePlaySettingsScript = preload("res://scripts/run/free_play_settings.gd")
const FreePlayConfigScript = preload("res://scripts/run/free_play_config.gd")
const FreePlayRunResolver = preload("res://scripts/run/free_play_run_resolver.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")
const StartingEntityPlacementScript = preload("res://scripts/map/starting_entity_placement.gd")
const DailyChallengeGeneratorScript = preload("res://scripts/run/daily_challenge_generator.gd")
const DailyColourMappingScript = preload("res://scripts/run/daily_colour_mapping.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")

var mode: Mode = Mode.CAMPAIGN
var level_definition: LevelDefinition = null
var map_definition: MapDefinition = null
## Immutable authored map bounds; runtime expansion must never mutate this copy.
var authored_map_definition: MapDefinition = null
var run_config: RunConfig = null
var authored_run_seed: int = 0
var validation_ok: bool = false
var validation_error: String = ""
var current_phase_index: int = 0
var allowed_upgrade_ids: Array[StringName] = []
var active_zone_ids: Array[StringName] = []
var free_play_map_id: StringName = &""
var free_play_settings: FreePlaySettings = null
var resolved_free_play_config: FreePlayConfig = null
var daily_challenge_config = null
var daily_challenge_id: StringName = &""
var daily_date_key: String = ""
var daily_started_at_date_key: String = ""
var leaderboard_eligible: bool = false


static func from_level(level: LevelDefinition) -> RunBootstrap:
	var bootstrap := RunBootstrap.new()
	bootstrap.mode = Mode.CAMPAIGN
	bootstrap.level_definition = level
	if level == null:
		bootstrap.validation_error = "level_is_null"
		return bootstrap
	if level.map_definition != null:
		bootstrap.authored_map_definition = level.map_definition.duplicate_map()
		bootstrap.map_definition = bootstrap.authored_map_definition
	var validation: Dictionary = LevelValidator.validate(level)
	if not validation.get("ok", false):
		bootstrap.validation_error = String(validation.get("reason", "invalid_level"))
		return bootstrap
	bootstrap.run_config = LevelRunBuilder.build_run_config(level)
	bootstrap.authored_run_seed = bootstrap.run_config.run_seed
	bootstrap.validation_ok = true
	bootstrap.apply_phase(0)
	return bootstrap


static func from_free_play(map_def: MapDefinition) -> RunBootstrap:
	var map_config := FreePlayMapConfigScript.new()
	map_config.map_definition = map_def
	if map_def != null:
		map_config.map_id = map_def.map_id
	return from_free_play_map(map_config)


static func from_free_play_map(
	map_config: FreePlayMapConfig,
	settings: FreePlaySettings = null,
) -> RunBootstrap:
	return from_free_play_settings(
		map_config,
		settings if settings != null else FreePlaySettingsScript.standard_defaults(),
	)


static func from_free_play_settings(
	map_config: FreePlayMapConfig,
	settings: FreePlaySettings,
) -> RunBootstrap:
	var bootstrap := RunBootstrap.new()
	bootstrap.mode = Mode.FREE_PLAY
	if map_config == null or map_config.map_definition == null:
		bootstrap.validation_error = "map_is_null"
		return bootstrap
	var resolved = FreePlayRunResolver.resolve(map_config, settings)
	bootstrap.authored_map_definition = map_config.map_definition.duplicate_map()
	bootstrap.map_definition = bootstrap.authored_map_definition
	bootstrap.free_play_map_id = map_config.map_id
	bootstrap.free_play_settings = resolved.settings
	bootstrap.resolved_free_play_config = resolved.free_play_config
	bootstrap.run_config = resolved.run_config
	bootstrap.authored_run_seed = bootstrap.run_config.run_seed
	bootstrap.validation_ok = true
	bootstrap.allowed_upgrade_ids.clear()
	bootstrap.active_zone_ids.clear()
	return bootstrap


static func from_daily(challenge_config, started_at_override: Dictionary = {}) -> RunBootstrap:
	var bootstrap := RunBootstrap.new()
	bootstrap.mode = Mode.DAILY
	if challenge_config == null:
		bootstrap.validation_error = "daily_config_is_null"
		return bootstrap
	var map_config = MapCatalog.config_from_entry(MapCatalog.get_entry(challenge_config.map_id))
	if map_config == null or map_config.map_definition == null:
		bootstrap.validation_error = "map_is_null"
		return bootstrap
	map_config = map_config.duplicate_config()
	var generator_version: int = int(challenge_config.generator_version)
	if generator_version >= 2:
		DailyColourMappingScript.apply_to_map(
			map_config.map_definition,
			DailyColourMappingScript.copy_tiers(challenge_config.colour_map),
		)
	if generator_version >= 2 and not challenge_config.starting_entities.is_empty():
		_apply_challenge_starting_entities(map_config, challenge_config.starting_entities)
	else:
		_apply_daily_starting_entities(map_config, int(challenge_config.starting_sink_tier))
		if int(challenge_config.override_starting_wire) >= 0:
			map_config.override_starting_wire = int(challenge_config.override_starting_wire)
	var settings = challenge_config.to_free_play_settings()
	var resolved = FreePlayRunResolver.resolve(map_config, settings)
	bootstrap.authored_map_definition = map_config.map_definition.duplicate_map()
	bootstrap.map_definition = bootstrap.authored_map_definition
	bootstrap.free_play_map_id = map_config.map_id
	bootstrap.free_play_settings = resolved.settings
	bootstrap.resolved_free_play_config = resolved.free_play_config
	bootstrap.run_config = resolved.run_config
	bootstrap.run_config.run_seed = maxi(1, int(challenge_config.seed))
	if generator_version >= 2:
		_apply_daily_inventory_overrides(bootstrap.run_config, challenge_config)
	bootstrap.authored_run_seed = bootstrap.run_config.run_seed
	bootstrap.daily_challenge_config = (
		challenge_config.duplicate_config()
		if challenge_config.has_method("duplicate_config")
		else challenge_config
	)
	bootstrap.daily_challenge_id = challenge_config.challenge_id
	bootstrap.daily_date_key = String(challenge_config.date_key)
	## Eligibility is fixed at run start from challenge date vs local calendar day.
	## Midnight rollover during play must not change this.
	var started_at: Dictionary = (
		started_at_override
		if not started_at_override.is_empty()
		else DailyChallengeGeneratorScript.local_date_dict()
	)
	bootstrap.daily_started_at_date_key = DailyChallengeGeneratorScript.date_key_from_dict(started_at)
	var challenge_date: Dictionary = DailyChallengeGeneratorScript.date_dict_from_key(
		bootstrap.daily_date_key
	)
	if challenge_date.is_empty():
		challenge_date = {
			"year": int(started_at.get("year", 1970)),
			"month": int(started_at.get("month", 1)),
			"day": int(started_at.get("day", 1)),
		}
	bootstrap.leaderboard_eligible = DailyChallengeGeneratorScript.is_leaderboard_eligible(
		challenge_date,
		started_at,
	)
	if bootstrap.run_config.free_play_settings is Dictionary:
		bootstrap.run_config.free_play_settings["daily_challenge_id"] = String(challenge_config.challenge_id)
		bootstrap.run_config.free_play_settings["daily_date_key"] = bootstrap.daily_date_key
		bootstrap.run_config.free_play_settings["daily_started_at_date_key"] = (
			bootstrap.daily_started_at_date_key
		)
		bootstrap.run_config.free_play_settings["leaderboard_eligible"] = bootstrap.leaderboard_eligible
	bootstrap.validation_ok = true
	bootstrap.allowed_upgrade_ids.clear()
	bootstrap.active_zone_ids.clear()
	return bootstrap


static func _apply_daily_starting_entities(map_config: FreePlayMapConfig, sink_tier: int) -> void:
	var tier: int = EnergyTier.clamp_energy_tier(sink_tier)
	for entity in map_config.starting_entities:
		if entity == null:
			continue
		if entity.entity_type == StartingEntityPlacementScript.EntityType.SINK:
			entity.tier = tier


static func _apply_challenge_starting_entities(map_config: FreePlayMapConfig, entities: Array) -> void:
	map_config.starting_entities.clear()
	for entity in entities:
		var entity_copy = _copy_daily_starting_entity(entity)
		if entity_copy != null:
			map_config.starting_entities.append(entity_copy)


static func _copy_daily_starting_entity(entity):
	if entity == null:
		return null
	var entity_copy := StartingEntityPlacementScript.new()
	entity_copy.entity_type = entity.entity_type
	entity_copy.tier = entity.tier
	entity_copy.cell_x = entity.cell_x
	entity_copy.cell_y = entity.cell_y
	entity_copy.cell_layer = entity.cell_layer
	entity_copy.is_universal = entity.is_universal
	entity_copy.initial_powered_duration = entity.initial_powered_duration
	entity_copy.initial_request_deadline = entity.initial_request_deadline
	entity_copy.initial_demand_delay = entity.initial_demand_delay
	entity_copy.transformer_direction = entity.transformer_direction
	entity_copy.is_fixed_infrastructure = entity.is_fixed_infrastructure
	return entity_copy


static func _apply_daily_inventory_overrides(run_config: RunConfig, challenge_config) -> void:
	if run_config == null or challenge_config == null:
		return
	if int(challenge_config.starting_wire) >= 0:
		run_config.starting_standard_wire = int(challenge_config.starting_wire)
	if int(challenge_config.starting_generator_tokens_t1) >= 0:
		run_config.starting_generator_tokens_t1 = int(challenge_config.starting_generator_tokens_t1)
	if int(challenge_config.starting_generator_tokens_t2) >= 0:
		run_config.starting_generator_tokens_t2 = int(challenge_config.starting_generator_tokens_t2)
	if int(challenge_config.starting_generator_tokens_t3) >= 0:
		run_config.starting_generator_tokens_t3 = int(challenge_config.starting_generator_tokens_t3)
	if int(challenge_config.starting_generator_tokens_t4) >= 0:
		run_config.starting_generator_tokens_t4 = int(challenge_config.starting_generator_tokens_t4)
	if int(challenge_config.starting_generator_tokens_t5) >= 0:
		run_config.starting_generator_tokens_t5 = int(challenge_config.starting_generator_tokens_t5)
	if int(challenge_config.starting_step_up_transformer_tokens) >= 0:
		run_config.starting_step_up_transformer_tokens = int(
			challenge_config.starting_step_up_transformer_tokens
		)
	if int(challenge_config.starting_step_down_transformer_tokens) >= 0:
		run_config.starting_step_down_transformer_tokens = int(
			challenge_config.starting_step_down_transformer_tokens
		)
	if int(challenge_config.starting_power_line_count) >= 0:
		run_config.starting_power_line_count = int(challenge_config.starting_power_line_count)
	if int(challenge_config.starting_demolish_tokens) >= 0:
		run_config.starting_demolish_tokens = int(challenge_config.starting_demolish_tokens)


func apply_phase(phase_index: int) -> void:
	var clamped_index: int = phase_index
	if level_definition != null and not level_definition.phases.is_empty():
		clamped_index = clampi(phase_index, 0, level_definition.phases.size() - 1)
	current_phase_index = clamped_index
	allowed_upgrade_ids.clear()
	active_zone_ids.clear()
	if level_definition == null:
		return
	if clamped_index < 0 or clamped_index >= level_definition.phases.size():
		return
	var phase: LevelPhaseDefinition = level_definition.phases[clamped_index]
	allowed_upgrade_ids = phase.allowed_upgrade_ids.duplicate()
	active_zone_ids = phase.active_zone_ids.duplicate()


func is_campaign() -> bool:
	return mode == Mode.CAMPAIGN


func is_free_play() -> bool:
	return mode == Mode.FREE_PLAY


func is_daily() -> bool:
	return mode == Mode.DAILY


func has_victory_condition() -> bool:
	if run_config == null:
		return false
	return run_config.has_victory_condition


func is_endless() -> bool:
	if is_free_play() or is_daily():
		return true
	return is_campaign() and run_config != null and not has_victory_condition()


## In-place campaign → Free Play continuation. Does not re-resolve a new RunConfig
## (inventory, map, and live session stay). Only drops victory and campaign lock-in.
func convert_to_free_play_continuation(live_config: RunConfig) -> void:
	mode = Mode.FREE_PLAY
	level_definition = null
	allowed_upgrade_ids.clear()
	active_zone_ids.clear()
	if live_config == null:
		return
	live_config.campaign_level_id = ""
	live_config.objective_hint = ""
	live_config.final_progression_cycle_id = ""
	live_config.has_victory_condition = false
	if run_config != null and run_config != live_config:
		run_config.campaign_level_id = ""
		run_config.objective_hint = ""
		run_config.final_progression_cycle_id = ""
		run_config.has_victory_condition = false


func allows_endless_rewards() -> bool:
	return is_endless()


func allows_endless_difficulty_scaling() -> bool:
	return is_free_play() or is_daily()


func duplicate_authored_map() -> MapDefinition:
	if authored_map_definition != null:
		return authored_map_definition.duplicate_map()
	if map_definition != null:
		return map_definition.duplicate_map()
	return null


func get_phase_definition(phase_index: int) -> LevelPhaseDefinition:
	if level_definition == null:
		return null
	if phase_index < 0 or phase_index >= level_definition.phases.size():
		return null
	return level_definition.phases[phase_index]
