extends RefCounted
## Campaign level preset: growing_grid

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetGrowingGrid = preload("../../map/presets/map_growing_grid.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	# Identity
	level.level_id = &"growing_grid"
	level.display_name = "Growing Grid"
	level.description = "One universal generator can supply every colour on the grid."
	level.objective_hint = "The universal generator can produce every available power type."
	level.level_number = 3
	# Map geometry / zones / expansion: see the map preset below.
	level.map_definition = MapPresetGrowingGrid.build()
	# Starting inventory (0 wire / lives inherit GameBalance)
	level.starting_wire_count = 32
	level.starting_power_line_count = 0
	# Star thresholds
	level.star_1_score = 130
	level.star_2_score = 260
	level.star_3_score = 420
	# Progression / rewards
	level.super_rewards_enabled = true
	# Starting entities
	level.starting_entities = [
		LevelPresetHelpers.universal_generator(0, 0),
		LevelPresetHelpers.starting_sink(1, -2, 0, 30.0),
		LevelPresetHelpers.starting_sink(2, 2, 0, 30.0),
		LevelPresetHelpers.starting_sink(1, 0, 2, 30.0),
		LevelPresetHelpers.starting_sink(2, 0, -2, 30.0),
	]
	# Menu / chapter
	level.chapter_title = "Basic Networks"
	level.mechanic_label = "Universal generation"
	level.menu_description = "Use a universal generator, then adapt as the grid grows in every direction."
	# Phases: zone weights, demand multipliers, upgrade pool. Campaign spawn timing uses GameBalance.
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"all"],
			"t1": 0.55,
			"t2": 0.45,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.25,
			"deadline_mult": 1.25,
			"upgrades": LevelPresetHelpers.level3_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 30,
			"zones": [&"all"],
			"t1": 0.50,
			"t2": 0.50,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.05,
			"deadline_mult": 1.10,
			"upgrades": LevelPresetHelpers.level3_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 75,
			"zones": [&"all"],
			"t1": 0.45,
			"t2": 0.55,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.00,
			"upgrades": LevelPresetHelpers.level3_upgrades(),
			"continuous": true,
		}),
	]
	# Special rules: Starting universal generator. Rectangular expansion from a small opening.
	return level
