extends RefCounted
class_name DailyMapVariant

## Hand-authored Daily starting layout for one catalog map. Geometry stays on the map preset.

const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")
const DailyChallengeConfigScript = preload("daily_challenge_config.gd")

var variant_id: StringName = &""
var map_id: StringName = &""
var starting_entities: Array = []
## Geography floor for starting power lines. Applied after the archetype roll.
## Distinct from override_power_line_count, which forces an exact count.
var min_power_lines: int = 0
## Optional inventory overrides. -1 leaves the archetype loadout result.
var override_starting_wire: int = -1
var override_generator_tokens_t1: int = -1
var override_generator_tokens_t2: int = -1
var override_power_line_count: int = -1
var override_step_up_transformer_tokens: int = -1
var override_step_down_transformer_tokens: int = -1
var override_demolish_tokens: int = -1


func copy_starting_entities(sink_tier: int = -1) -> Array:
	var copies: Array = []
	for entity in starting_entities:
		var copied = DailyChallengeConfigScript.copy_starting_entity(entity)
		if copied == null:
			continue
		if (
			sink_tier >= 1
			and copied.entity_type == StartingEntityPlacementScript.EntityType.SINK
		):
			copied.tier = sink_tier
		copies.append(copied)
	return copies
