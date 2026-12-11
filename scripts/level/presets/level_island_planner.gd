extends RefCounted
## Campaign level preset: island_planner

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetIslandPlanner = preload("../../map/presets/map_island_planner.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	level.level_id = &"island_planner"
	level.display_name = "Island Planner"
	level.description = "An asymmetric archipelago with Green, Blue, Cyan, and Orange production already on the islands. Some generators sit off-colour, so routing is not local. Expand to open new routes and Orange demand."
	level.objective_hint = "Some generators sit on the wrong colour island. Bridge production to the sinks that need it, using short crossings and stepping stones."
	level.level_number = 9
	level.map_definition = MapPresetIslandPlanner.build()
	level.starting_wire_count = 50
	level.starting_power_line_count = 10
	level.starting_generator_tokens_t1 = 0
	level.starting_generator_tokens_t2 = 0
	level.starting_generator_tokens_t3 = 0
	level.starting_generator_tokens_t4 = 0
	level.star_1_score = 450
	level.star_2_score = 900
	level.star_3_score = 1400
	level.super_rewards_enabled = true
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(1, 0, 0),
		LevelPresetHelpers.dedicated_generator(2, 2, 5),
		LevelPresetHelpers.dedicated_generator(3, -7, -3),
		LevelPresetHelpers.dedicated_generator(4, 9, 2),
		LevelPresetHelpers.starting_sink(1, -8, -4, 30.0),
		LevelPresetHelpers.starting_sink(2, 9, 4, 30.0, 6.0),
	]
	level.chapter_title = "Zoning"
	level.mechanic_label = "Island power lines"
	level.menu_description = "Four coloured generators are already on the islands, some on the wrong colour land. Bridge them across uneven water and unlock new routes."
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"hub", &"grove", &"quay", &"spit", &"shoal", &"knoll"],
			"t1": 0.40,
			"t2": 0.35,
			"t3": 0.25,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.30,
			"deadline_mult": 1.35,
			"upgrades": LevelPresetHelpers.chapter_zoning_green_blue_cyan_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 70,
			"zones": [&"hub", &"grove", &"quay", &"spit", &"shoal", &"knoll", &"reef"],
			"t1": 0.35,
			"t2": 0.35,
			"t3": 0.30,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.10,
			"deadline_mult": 1.15,
			"upgrades": LevelPresetHelpers.chapter_zoning_green_blue_cyan_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 180,
			"zones": [&"hub", &"grove", &"quay", &"spit", &"shoal", &"knoll", &"reef", &"bar", &"ember"],
			"t1": 0.25,
			"t2": 0.25,
			"t3": 0.25,
			"t4": 0.25,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.00,
			"deadline_mult": 1.05,
			"upgrades": LevelPresetHelpers.chapter_zoning_four_tier_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_4",
			"begins_at": 340,
			"zones": [&"hub", &"grove", &"quay", &"spit", &"shoal", &"knoll", &"reef", &"bar", &"ember", &"span", &"hearth"],
			"t1": 0.20,
			"t2": 0.20,
			"t3": 0.25,
			"t4": 0.35,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.00,
			"upgrades": LevelPresetHelpers.chapter_zoning_four_tier_upgrades(),
			"continuous": true,
		}),
	]
	return level
