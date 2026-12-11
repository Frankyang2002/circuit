extends RefCounted
## Campaign level preset: two_banks

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetTwoBanks = preload("../../map/presets/map_two_banks.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	# Identity
	level.level_id = &"two_banks"
	level.display_name = "Two Banks"
	level.description = "A river splits the grid. Use power lines to reach both shores."
	level.objective_hint = "Use power lines to carry electricity across the river."
	level.level_number = 4
	# Map geometry / zones / expansion: see the map preset below.
	level.map_definition = MapPresetTwoBanks.build()
	# Starting inventory (0 wire / lives inherit GameBalance)
	level.starting_wire_count = 40
	level.starting_power_line_count = 2
	# Star thresholds
	level.star_1_score = 150
	level.star_2_score = 300
	level.star_3_score = 500
	# Progression / rewards
	level.super_rewards_enabled = true
	# Starting entities
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(1, -5, 0),
		LevelPresetHelpers.dedicated_generator(2, 5, 0),
		LevelPresetHelpers.starting_sink(1, -3, -1, 30.0),
		LevelPresetHelpers.starting_sink(2, 3, 1, 30.0),
		LevelPresetHelpers.starting_sink(2, -3, 1, 30.0),
		LevelPresetHelpers.starting_sink(1, 3, -1, 30.0),
	]
	# Menu / chapter
	level.chapter_title = "Rivers and Power Lines"
	level.mechanic_label = "River crossings"
	level.menu_description = "Power both riverbanks and use power lines when demand crosses the water."
	# Phases: zone weights, demand multipliers, upgrade pool. Campaign spawn timing uses GameBalance.
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"west"],
			"t1": 0.50,
			"t2": 0.50,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.20,
			"deadline_mult": 1.25,
			"upgrades": LevelPresetHelpers.chapter_green_blue_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 40,
			"zones": [&"west", &"east"],
			"t1": 0.50,
			"t2": 0.50,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.05,
			"deadline_mult": 1.15,
			"upgrades": LevelPresetHelpers.chapter_green_blue_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 100,
			"zones": [&"west", &"east"],
			"t1": 0.45,
			"t2": 0.55,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.00,
			"upgrades": LevelPresetHelpers.chapter_green_blue_upgrades(),
			"continuous": true,
		}),
	]
	# Special rules: River split; power lines start in inventory. West/east spawn zones.
	return level
