extends RefCounted
## Campaign level preset: first_connection

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetSmallOpen = preload("../../map/presets/map_small_open.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	# Identity
	level.level_id = &"first_connection"
	level.display_name = "First Connections"
	level.description = "Place a green generator and connect both starting buildings."
	level.objective_hint = "Place the green generator and connect it to both buildings."
	level.level_number = 1
	level.unlocked_by_default = true
	# Map geometry / zones / expansion: see the map preset below.
	level.map_definition = MapPresetSmallOpen.build()
	# Starting inventory (0 wire / lives inherit GameBalance)
	level.starting_wire_count = 24
	level.starting_power_line_count = 0
	level.starting_generator_tokens_t1 = 1
	# Star thresholds
	level.star_1_score = 50
	level.star_2_score = 100
	level.star_3_score = 500
	# Progression / rewards
	level.super_rewards_enabled = false
	# Spawn / pacing overrides (omit to inherit GameBalance)
	level.starting_sink_first_request_deadline = 35.0
	# Starting entities
	level.starting_entities = [
		LevelPresetHelpers.starting_sink(1, -3, 0, 35.0),
		LevelPresetHelpers.starting_sink(1, 3, 0, 35.0),
	]
	# Menu / chapter
	level.chapter_title = "Basic Networks"
	level.mechanic_label = "Generator placement"
	level.menu_description = "Place a green generator and connect an expanding network of green buildings."
	# Phases: zone weights, demand multipliers, upgrade pool. Campaign spawn timing uses GameBalance.
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"all"],
			"t1": 1.0,
			"t2": 0.0,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.50,
			"deadline_mult": 1.50,
			"upgrades": LevelPresetHelpers.level1_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 8,
			"zones": [&"all"],
			"t1": 1.0,
			"t2": 0.0,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.30,
			"deadline_mult": 1.30,
			"upgrades": LevelPresetHelpers.level1_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 20,
			"zones": [&"all"],
			"t1": 1.0,
			"t2": 0.0,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.15,
			"deadline_mult": 1.20,
			"upgrades": LevelPresetHelpers.level1_upgrades(),
			"continuous": true,
		}),
	]
	# Special rules: No starting generator (place a T1 token). Starting-sink deadline 35s. Super rewards off.
	return level
