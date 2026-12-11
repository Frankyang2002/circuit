extends RefCounted
## Campaign level preset: three_regions

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetThreeRegions = preload("../../map/presets/map_three_regions.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	# Identity
	level.level_id = &"three_regions"
	level.display_name = "Three Regions"
	level.description = "Rivers divide the map into three regions. Place generators and connect them."
	level.objective_hint = "Place your generators, then connect the regions with power lines."
	level.level_number = 6
	# Map geometry / zones / expansion: see the map preset below.
	level.map_definition = MapPresetThreeRegions.build()
	# Starting inventory (0 wire / lives inherit GameBalance)
	level.starting_wire_count = 52
	level.starting_power_line_count = 5
	level.starting_generator_tokens_t1 = 1
	level.starting_generator_tokens_t2 = 1
	level.starting_generator_tokens_t3 = 1
	# Star thresholds
	level.star_1_score = 260
	level.star_2_score = 520
	level.star_3_score = 850
	# Progression / rewards
	level.super_rewards_enabled = true
	# Starting entities
	level.starting_entities = [
		LevelPresetHelpers.starting_sink(1, 5, 0, 30.0),
		LevelPresetHelpers.starting_sink(2, -5, 0, 30.0),
		LevelPresetHelpers.starting_sink(3, 0, 0, 30.0),
	]
	# Menu / chapter
	level.chapter_title = "Rivers and Power Lines"
	level.mechanic_label = "Regional planning"
	level.menu_description = "Place three generators and build a grid across separated regions."
	# Phases: zone weights, demand multipliers, upgrade pool. Campaign spawn timing uses GameBalance.
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"west_region", &"middle_region"],
			"t1": 0.40,
			"t2": 0.35,
			"t3": 0.25,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.25,
			"deadline_mult": 1.30,
			"upgrades": LevelPresetHelpers.chapter_green_blue_cyan_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 70,
			"zones": [&"west_region", &"middle_region", &"east_region"],
			"t1": 0.35,
			"t2": 0.35,
			"t3": 0.30,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.05,
			"deadline_mult": 1.15,
			"upgrades": LevelPresetHelpers.chapter_green_blue_cyan_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 180,
			"zones": [&"west_region", &"middle_region", &"east_region"],
			"t1": 0.30,
			"t2": 0.35,
			"t3": 0.35,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.00,
			"upgrades": LevelPresetHelpers.chapter_green_blue_cyan_upgrades(),
			"continuous": true,
		}),
	]
	# Special rules: Three colour regions with dedicated starting sinks per region.
	return level
