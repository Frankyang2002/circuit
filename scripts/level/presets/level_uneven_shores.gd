extends RefCounted
## Campaign level preset: uneven_shores

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetUnevenShores = preload("../../map/presets/map_uneven_shores.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	# Identity
	level.level_id = &"uneven_shores"
	level.display_name = "Uneven Shores"
	level.description = "A narrow pocket and a wide shore are split by a winding river."
	level.objective_hint = "Export power across the river, or build generation on the larger shore."
	level.level_number = 5
	# Map geometry / zones / expansion: see the map preset below.
	level.map_definition = MapPresetUnevenShores.build()
	# Starting inventory (0 wire / lives inherit GameBalance)
	level.starting_wire_count = 46
	level.starting_power_line_count = 2
	# Star thresholds
	level.star_1_score = 220
	level.star_2_score = 440
	level.star_3_score = 700
	# Progression / rewards
	level.super_rewards_enabled = true
	# Starting entities
	level.starting_entities = [
		LevelPresetHelpers.universal_generator(-6, 0),
		LevelPresetHelpers.starting_sink(1, 2, -2, 30.0),
		LevelPresetHelpers.starting_sink(2, 2, 2, 30.0),
		LevelPresetHelpers.starting_sink(1, 0, 1, 30.0),
		LevelPresetHelpers.starting_sink(2, 0, -1, 30.0),
	]
	# Menu / chapter
	level.chapter_title = "Rivers and Power Lines"
	level.mechanic_label = "Centralise or decentralise"
	level.menu_description = "Export power from a constrained shore or build new generation across the river."
	# Phases: zone weights, demand multipliers, upgrade pool. Campaign spawn timing uses GameBalance.
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"small_shore", &"near_large"],
			"t1": 0.55,
			"t2": 0.45,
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
			"begins_at": 60,
			"zones": [&"large_shore", &"near_large"],
			"t1": 0.45,
			"t2": 0.55,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.05,
			"deadline_mult": 1.10,
			"upgrades": LevelPresetHelpers.chapter_green_blue_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 150,
			"zones": [&"small_shore", &"near_large", &"large_shore"],
			"t1": 0.35,
			"t2": 0.40,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.00,
			"upgrades": LevelPresetHelpers.chapter_green_blue_cyan_upgrades(),
			"continuous": true,
		}),
	]
	# Special rules: Generator-free zone on the large shore. Winding river. Asymmetric banks.
	return level
