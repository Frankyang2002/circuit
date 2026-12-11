extends RefCounted
class_name DailyChallengeConfig

## Resolved, fixed Daily Challenge for a single date. Not player-editable.

const FreePlaySettingsScript = preload("free_play_settings.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")

var challenge_id: StringName = &""
var date_key: String = ""
var display_name: String = "GRIDLOCK"
var template_id: StringName = &"standard"
var map_id: StringName = &"small_open"
var seed: int = 1
var demand_preset: int = FreePlaySettingsScript.DemandPreset.NORMAL
var resource_preset: int = FreePlaySettingsScript.ResourcePreset.NORMAL
var lives_mode: int = FreePlaySettingsScript.LivesMode.FIVE
var grid_mode: int = FreePlaySettingsScript.GridMode.PROGRESSIVE
## Starting sink tier for preview / FreePlayMapConfig entities (1–3). Functional.
var starting_sink_tier: int = 1
## Optional wire override after resource preset; -1 keeps resolver result. v1 path.
var override_starting_wire: int = -1
var rule_lines: Array[String] = []
var leaderboard_id: String = ""

var generator_version: int = 1
var archetype_id: StringName = &"standard"
var map_variant_id: StringName = &""
## Final starting wire for v2 after resolve; -1 inherits Free Play resource preset.
var starting_wire: int = -1
var starting_generator_tokens_t1: int = -1
var starting_generator_tokens_t2: int = -1
var starting_generator_tokens_t3: int = -1
var starting_generator_tokens_t4: int = -1
var starting_generator_tokens_t5: int = -1
var starting_step_up_transformer_tokens: int = -1
var starting_step_down_transformer_tokens: int = -1
var starting_power_line_count: int = -1
var starting_demolish_tokens: int = -1
var starting_entities: Array = []
var colour_mapping_id: StringName = &"identity"
var colour_map: Array[int] = [1, 2, 3, 4, 5]
## Inventory tokens added after colour remap so starting sinks are solvable.
var starting_state_additions: Array = []


func to_free_play_settings():
	var settings = FreePlaySettingsScript.new()
	settings.map_id = map_id
	settings.demand_preset = demand_preset
	settings.resource_preset = resource_preset
	settings.lives_mode = lives_mode
	settings.grid_mode = grid_mode
	settings.modifiers.clear()
	return settings


func copy_starting_entities() -> Array:
	var copies: Array = []
	for entity in starting_entities:
		var copied = copy_starting_entity(entity)
		if copied != null:
			copies.append(copied)
	return copies


static func copy_starting_entity(entity):
	if entity == null:
		return null
	var entity_copy = StartingEntityPlacementScript.new()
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


func to_dictionary() -> Dictionary:
	var entities: Array = []
	for entity in starting_entities:
		if entity == null:
			continue
		entities.append({
			"entity_type": int(entity.entity_type),
			"tier": int(entity.tier),
			"cell_x": int(entity.cell_x),
			"cell_y": int(entity.cell_y),
			"cell_layer": int(entity.cell_layer),
			"is_universal": bool(entity.is_universal),
			"initial_powered_duration": float(entity.initial_powered_duration),
			"initial_request_deadline": float(entity.initial_request_deadline),
			"initial_demand_delay": float(entity.initial_demand_delay),
			"transformer_direction": int(entity.transformer_direction),
			"is_fixed_infrastructure": bool(entity.is_fixed_infrastructure),
		})
	return {
		"challenge_id": String(challenge_id),
		"date_key": date_key,
		"display_name": display_name,
		"template_id": String(template_id),
		"map_id": String(map_id),
		"seed": seed,
		"demand_preset": demand_preset,
		"resource_preset": resource_preset,
		"lives_mode": lives_mode,
		"grid_mode": grid_mode,
		"starting_sink_tier": starting_sink_tier,
		"override_starting_wire": override_starting_wire,
		"rule_lines": rule_lines.duplicate(),
		"leaderboard_id": leaderboard_id,
		"generator_version": generator_version,
		"archetype_id": String(archetype_id),
		"map_variant_id": String(map_variant_id),
		"starting_wire": starting_wire,
		"starting_generator_tokens_t1": starting_generator_tokens_t1,
		"starting_generator_tokens_t2": starting_generator_tokens_t2,
		"starting_generator_tokens_t3": starting_generator_tokens_t3,
		"starting_generator_tokens_t4": starting_generator_tokens_t4,
		"starting_generator_tokens_t5": starting_generator_tokens_t5,
		"starting_step_up_transformer_tokens": starting_step_up_transformer_tokens,
		"starting_step_down_transformer_tokens": starting_step_down_transformer_tokens,
		"starting_power_line_count": starting_power_line_count,
		"starting_demolish_tokens": starting_demolish_tokens,
		"starting_entities": entities,
		"colour_mapping_id": String(colour_mapping_id),
		"colour_map": colour_map.duplicate(),
		"starting_state_additions": starting_state_additions.duplicate(true),
	}


func selection_fingerprint() -> String:
	var data: Dictionary = to_dictionary()
	data.erase("date_key")
	data.erase("challenge_id")
	data.erase("leaderboard_id")
	data.erase("seed")
	data.erase("starting_state_additions")
	return JSON.stringify(data)


func duplicate_config() -> DailyChallengeConfig:
	var copy := DailyChallengeConfig.new()
	copy.challenge_id = challenge_id
	copy.date_key = date_key
	copy.display_name = display_name
	copy.template_id = template_id
	copy.map_id = map_id
	copy.seed = seed
	copy.demand_preset = demand_preset
	copy.resource_preset = resource_preset
	copy.lives_mode = lives_mode
	copy.grid_mode = grid_mode
	copy.starting_sink_tier = starting_sink_tier
	copy.override_starting_wire = override_starting_wire
	copy.rule_lines = rule_lines.duplicate()
	copy.leaderboard_id = leaderboard_id
	copy.generator_version = generator_version
	copy.archetype_id = archetype_id
	copy.map_variant_id = map_variant_id
	copy.starting_wire = starting_wire
	copy.starting_generator_tokens_t1 = starting_generator_tokens_t1
	copy.starting_generator_tokens_t2 = starting_generator_tokens_t2
	copy.starting_generator_tokens_t3 = starting_generator_tokens_t3
	copy.starting_generator_tokens_t4 = starting_generator_tokens_t4
	copy.starting_generator_tokens_t5 = starting_generator_tokens_t5
	copy.starting_step_up_transformer_tokens = starting_step_up_transformer_tokens
	copy.starting_step_down_transformer_tokens = starting_step_down_transformer_tokens
	copy.starting_power_line_count = starting_power_line_count
	copy.starting_demolish_tokens = starting_demolish_tokens
	copy.starting_entities = copy_starting_entities()
	copy.colour_mapping_id = colour_mapping_id
	copy.colour_map = colour_map.duplicate()
	copy.starting_state_additions = starting_state_additions.duplicate(true)
	return copy
