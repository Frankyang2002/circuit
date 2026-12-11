extends RefCounted
## Campaign level preset: river_labyrinth (Spiral Grid)

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetRiverLabyrinth = preload("../../map/presets/map_river_labyrinth.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	level.level_id = &"river_labyrinth"
	level.display_name = "Spiral Grid"
	level.description = "A spiralling river divides the grid. Power lines jump layers; wires follow the long land route."
	level.objective_hint = "Choose where limited power-line shortcuts matter most as the spiral opens outward."
	level.level_number = 15
	level.map_definition = MapPresetRiverLabyrinth.build()
	var map = level.map_definition
	var gen_t1 := MapPresetRiverLabyrinth.nearest_land(map, Vector2i(-3, 2))
	var gen_t2 := MapPresetRiverLabyrinth.nearest_land(map, Vector2i(4, -3), [gen_t1], 3)
	var gen_t3 := MapPresetRiverLabyrinth.nearest_land(map, Vector2i(5, 3), [gen_t1, gen_t2], 3)
	var gen_t4 := MapPresetRiverLabyrinth.nearest_land(map, Vector2i(-6, -4), [gen_t1, gen_t2, gen_t3], 3)
	var tx_a := MapPresetRiverLabyrinth.nearest_land(map, Vector2i(1, -6), [gen_t1, gen_t2, gen_t3, gen_t4], 2)
	var tx_b := MapPresetRiverLabyrinth.nearest_land(map, Vector2i(-6, 3), [gen_t1, gen_t2, gen_t3, gen_t4, tx_a], 2)
	var sink_t1 := MapPresetRiverLabyrinth.nearest_land(map, Vector2i(-5, 1), [gen_t1, gen_t2, gen_t3, gen_t4, tx_a, tx_b], 2, 1)
	var sink_t2 := MapPresetRiverLabyrinth.nearest_land(map, Vector2i(6, -1), [gen_t1, gen_t2, gen_t3, gen_t4, tx_a, tx_b, sink_t1], 2, 2)
	var sink_t3 := MapPresetRiverLabyrinth.nearest_land(map, Vector2i(3, 5), [gen_t1, gen_t2, gen_t3, gen_t4, tx_a, tx_b, sink_t1, sink_t2], 2, 3)
	level.starting_wire_count = 60
	level.starting_power_line_count = 8
	level.starting_generator_tokens_t5 = 1
	level.starting_generator_tokens_t1 = 1
	level.starting_step_up_transformer_tokens = 4
	level.starting_step_down_transformer_tokens = 4
	level.star_1_score = 500
	level.star_2_score = 800
	level.star_3_score = 1200
	level.super_rewards_enabled = true
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(1, gen_t1.x, gen_t1.y),
		LevelPresetHelpers.dedicated_generator(2, gen_t2.x, gen_t2.y),
		LevelPresetHelpers.dedicated_generator(3, gen_t3.x, gen_t3.y),
		LevelPresetHelpers.dedicated_generator(4, gen_t4.x, gen_t4.y),
		LevelPresetHelpers.starting_step_up_transformer(tx_a.x, tx_a.y),
		LevelPresetHelpers.starting_step_up_transformer(tx_b.x, tx_b.y),
		LevelPresetHelpers.starting_sink(1, sink_t1.x, sink_t1.y, 30.0),
		LevelPresetHelpers.starting_sink(2, sink_t2.x, sink_t2.y, 30.0, 8.0),
		LevelPresetHelpers.starting_sink(3, sink_t3.x, sink_t3.y, 30.0, 16.0),
	]
	level.chapter_title = "Challenge"
	level.mechanic_label = "Spiral grid"
	level.menu_description = "A spiralling river, power-line shortcuts, and every system operating together."
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"inner_core"],
			"t1": 0.40,
			"t2": 0.35,
			"t3": 0.25,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.20,
			"deadline_mult": 1.25,
			"upgrades": LevelPresetHelpers.chapter_transformer_green_blue_cyan_orange_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 160,
			"zones": [&"inner_core", &"mid_arm"],
			"t1": 0.25,
			"t2": 0.25,
			"t3": 0.25,
			"t4": 0.25,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.05,
			"deadline_mult": 1.15,
			"upgrades": LevelPresetHelpers.chapter_transformer_full_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 420,
			"zones": [&"inner_core", &"mid_arm", &"outer_rim"],
			"t1": 0.18,
			"t2": 0.20,
			"t3": 0.22,
			"t4": 0.22,
			"t5": 0.18,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.05,
			"upgrades": LevelPresetHelpers.chapter_transformer_full_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_4",
			"begins_at": 780,
			"zones": [&"inner_core", &"mid_arm", &"outer_rim", &"high_tier_outer"],
			"t1": 0.12,
			"t2": 0.15,
			"t3": 0.20,
			"t4": 0.25,
			"t5": 0.28,
			"max_sinks": 256,
			"powered_mult": 0.90,
			"deadline_mult": 1.00,
			"upgrades": LevelPresetHelpers.chapter_transformer_full_upgrades(),
			"continuous": true,
		}),
	]
	return level
