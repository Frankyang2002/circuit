extends RefCounted
class_name TutorialCatalog

const TutorialDefinitionScript = preload("tutorial_definition.gd")

const ID_WIRE_BASICS := "wire_basics"
const ID_SINK_PATIENCE := "sink_patience"
const ID_ZONES := "zones"
const ID_GENERATOR_COLOURS := "generator_colours"
const ID_UNIVERSAL_GENERATOR := "universal_generator"
const ID_STEP_UP_TRANSFORMER := "step_up_transformer"
const ID_STEP_DOWN_TRANSFORMER := "step_down_transformer"
const ID_TRANSFORMER_NO_CHAIN := "transformer_no_chain"
const ID_POWER_LINE := "power_line"
const ID_GRID_DEVELOPMENT := "grid_development"
const ID_GENERATOR_FREE_ZONE := "generator_free_zone"
const ID_GENERATOR_LOAD := "generator_load"
const ID_SINK_LEVEL_UP := "sink_level_up"
const ID_POWER_TRAFFIC := "power_traffic"


static func get_definition(tutorial_id: String) -> TutorialDefinition:
	match tutorial_id:
		ID_WIRE_BASICS:
			return TutorialDefinitionScript.make(
				ID_WIRE_BASICS,
				"Connect generators to sinks with power wires.",
				TutorialDefinitionScript.DemoType.WIRE_BASICS,
			)
		ID_SINK_PATIENCE:
			return TutorialDefinitionScript.make(
				ID_SINK_PATIENCE,
				"Supply a sink before its indicator runs out.",
				TutorialDefinitionScript.DemoType.SINK_PATIENCE,
			)
		ID_ZONES:
			return TutorialDefinitionScript.make(
				ID_ZONES,
				"Coloured zones only allow matching-tier sinks to spawn there.",
				TutorialDefinitionScript.DemoType.ZONES,
			)
		ID_GENERATOR_COLOURS:
			return TutorialDefinitionScript.make(
				ID_GENERATOR_COLOURS,
				"Coloured generators produce only their matching power tier.",
				TutorialDefinitionScript.DemoType.GENERATOR_COLOURS,
			)
		ID_UNIVERSAL_GENERATOR:
			return TutorialDefinitionScript.make(
				ID_UNIVERSAL_GENERATOR,
				"Universal generators can produce every power type and produce power at 2× production speed.",
				TutorialDefinitionScript.DemoType.UNIVERSAL_GENERATOR,
			)
		ID_STEP_UP_TRANSFORMER:
			return TutorialDefinitionScript.make(
				ID_STEP_UP_TRANSFORMER,
				"Step-up transformers raise power by one tier.",
				TutorialDefinitionScript.DemoType.STEP_UP_TRANSFORMER,
			)
		ID_STEP_DOWN_TRANSFORMER:
			return TutorialDefinitionScript.make(
				ID_STEP_DOWN_TRANSFORMER,
				"Step-down transformers lower power by one tier.",
				TutorialDefinitionScript.DemoType.STEP_DOWN_TRANSFORMER,
			)
		ID_TRANSFORMER_NO_CHAIN:
			return TutorialDefinitionScript.make(
				ID_TRANSFORMER_NO_CHAIN,
				"Transformers cannot be chained. Route from a transformer's output around other transformers to the matching sinks.",
				TutorialDefinitionScript.DemoType.TRANSFORMER_NO_CHAIN,
			)
		ID_POWER_LINE:
			return TutorialDefinitionScript.make(
				ID_POWER_LINE,
				"Power Lines connect distant parts of the grid. Power lines take time to load and unload, but packets travel a little faster while on them.",
				TutorialDefinitionScript.DemoType.POWER_LINE,
			)
		ID_GRID_DEVELOPMENT:
			return TutorialDefinitionScript.make(
				ID_GRID_DEVELOPMENT,
				"Meet demand to develop the grid and unlock more space.",
				TutorialDefinitionScript.DemoType.GRID_DEVELOPMENT,
			)
		ID_GENERATOR_FREE_ZONE:
			return TutorialDefinitionScript.make(
				ID_GENERATOR_FREE_ZONE,
				"Generators and transformers cannot be built on striped yellow tiles. Wires can still pass through.",
				TutorialDefinitionScript.DemoType.GENERATOR_FREE_ZONE,
			)
		ID_GENERATOR_LOAD:
			return TutorialDefinitionScript.make(
				ID_GENERATOR_LOAD,
				"A stronger, faster pulse means the generator is under heavier load.",
				TutorialDefinitionScript.DemoType.GENERATOR_LOAD,
			)
		ID_SINK_LEVEL_UP:
			return TutorialDefinitionScript.make(
				ID_SINK_LEVEL_UP,
				"Higher-level sinks need multiple power deliveries. If one fails, you lose lives equal to its level.",
				TutorialDefinitionScript.DemoType.SINK_LEVEL_UP,
			)
		ID_POWER_TRAFFIC:
			return TutorialDefinitionScript.make(
				ID_POWER_TRAFFIC,
				"Power packets cannot overtake each other. A faster packet caught behind a slower packet can only move as fast as the packet in front. Plan your routes to avoid traffic.",
				TutorialDefinitionScript.DemoType.POWER_TRAFFIC,
				"Power Traffic",
			)
		_:
			return null


static func all_ids() -> Array[String]:
	return [
		ID_WIRE_BASICS,
		ID_SINK_PATIENCE,
		ID_ZONES,
		ID_GENERATOR_COLOURS,
		ID_UNIVERSAL_GENERATOR,
		ID_STEP_UP_TRANSFORMER,
		ID_STEP_DOWN_TRANSFORMER,
		ID_TRANSFORMER_NO_CHAIN,
		ID_POWER_LINE,
		ID_GRID_DEVELOPMENT,
		ID_GENERATOR_FREE_ZONE,
		ID_GENERATOR_LOAD,
		ID_SINK_LEVEL_UP,
		ID_POWER_TRAFFIC,
	]


## Tutorials to auto-offer when a campaign level starts (unseen only).
static func tutorials_for_level(level_id: StringName) -> Array[String]:
	match level_id:
		&"first_connection":
			return [
				ID_WIRE_BASICS,
				ID_SINK_PATIENCE,
				ID_GENERATOR_LOAD,
				ID_SINK_LEVEL_UP,
			]
		&"separate_supplies", &"shared_load":
			return [ID_GENERATOR_COLOURS, ID_POWER_TRAFFIC]
		&"growing_grid", &"across_the_divide":
			return [ID_UNIVERSAL_GENERATOR, ID_GRID_DEVELOPMENT]
		&"two_banks":
			return [ID_POWER_LINE]
		&"uneven_shores":
			return [ID_GENERATOR_FREE_ZONE]
		&"four_districts", &"marked_ground":
			return [ID_ZONES]
		&"converter_ring", &"first_steps":
			return [ID_STEP_UP_TRANSFORMER, ID_STEP_DOWN_TRANSFORMER, ID_TRANSFORMER_NO_CHAIN]
		_:
			return []


## Campaign mappings win. Unknown/free-play runs use feature flags from `context`.
static func tutorials_for_run(level_id: StringName, context: Dictionary = {}) -> Array[String]:
	var mapped: Array[String] = tutorials_for_level(level_id)
	if not mapped.is_empty():
		return mapped
	var ids: Array[String] = [
		ID_WIRE_BASICS,
		ID_SINK_PATIENCE,
		ID_GENERATOR_LOAD,
		ID_SINK_LEVEL_UP,
		ID_POWER_TRAFFIC,
	]
	if bool(context.get("has_coloured_generators", false)):
		_append_unique(ids, ID_GENERATOR_COLOURS)
	if bool(context.get("has_universal_generator", false)):
		_append_unique(ids, ID_UNIVERSAL_GENERATOR)
	if bool(context.get("has_grid_expansion", false)):
		_append_unique(ids, ID_GRID_DEVELOPMENT)
	if bool(context.get("has_power_lines", false)):
		_append_unique(ids, ID_POWER_LINE)
	if bool(context.get("has_generator_free_zone", false)):
		_append_unique(ids, ID_GENERATOR_FREE_ZONE)
	if bool(context.get("has_zones", false)):
		_append_unique(ids, ID_ZONES)
	if bool(context.get("has_transformers", false)):
		_append_unique(ids, ID_STEP_UP_TRANSFORMER)
		_append_unique(ids, ID_STEP_DOWN_TRANSFORMER)
		_append_unique(ids, ID_TRANSFORMER_NO_CHAIN)
	return ids


static func _append_unique(ids: Array[String], tutorial_id: String) -> void:
	if not ids.has(tutorial_id):
		ids.append(tutorial_id)
