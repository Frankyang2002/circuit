extends RefCounted
## Campaign level preset: separate_supplies

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetSeparateSupplies = preload("../../map/presets/map_separate_supplies.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	# Identity
	level.level_id = &"separate_supplies"
	level.display_name = "Separate Supplies"
	level.description = "Green and blue buildings need matching dedicated generators."
	level.objective_hint = "Green and blue buildings require matching power."
	level.level_number = 2
	# Map geometry / zones / expansion: see the map preset below.
	level.map_definition = MapPresetSeparateSupplies.build()
	# Starting inventory (0 wire / lives inherit GameBalance)
	level.starting_wire_count = 28
	level.starting_power_line_count = 0
	# Star thresholds
	level.star_1_score = 80
	level.star_2_score = 160
	level.star_3_score = 260
	# Progression / rewards
	level.super_rewards_enabled = false
	# Starting entities
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(1, -5, 0),
		LevelPresetHelpers.dedicated_generator(2, 5, 0),
		LevelPresetHelpers.starting_sink(1, -2, -1, 30.0),
		LevelPresetHelpers.starting_sink(2, 2, 1, 30.0, 6.0),
	]
	# Menu / chapter
	level.chapter_title = "Basic Networks"
	level.mechanic_label = "Specialised power"
	level.menu_description = "Manage separate green and blue generation while both networks expand."
	# Phases: zone weights, demand multipliers, upgrade pool. Campaign spawn timing uses GameBalance.
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"all"],
			"t1": 0.50,
			"t2": 0.50,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.35,
			"deadline_mult": 1.35,
			"upgrades": LevelPresetHelpers.level2_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 18,
			"zones": [&"all"],
			"t1": 0.50,
			"t2": 0.50,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.15,
			"deadline_mult": 1.20,
			"upgrades": LevelPresetHelpers.level2_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 45,
			"zones": [&"all"],
			"t1": 0.45,
			"t2": 0.55,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.00,
			"deadline_mult": 1.10,
			"upgrades": LevelPresetHelpers.level2_upgrades(),
			"continuous": true,
		}),
	]
	# Special rules: Two dedicated generators (green + blue). Super rewards off.
	return level
