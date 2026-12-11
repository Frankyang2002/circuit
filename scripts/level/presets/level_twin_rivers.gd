extends RefCounted
## Campaign level preset: twin_rivers

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetTwinRivers = preload("../../map/presets/map_twin_rivers.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	# Identity
	level.level_id = &"twin_rivers"
	level.display_name = "Rivers Transformed"
	level.description = "Rivers and restricted generators, need transformers!"
	level.objective_hint = "Balance corridor congestion against power-line shortcuts."
	level.level_number = 13
	# Map geometry / zones / expansion: see the map preset below.
	level.map_definition = MapPresetTwinRivers.build()
	# Starting inventory (0 wire / lives inherit GameBalance)
	level.starting_wire_count = 70
	level.starting_power_line_count = 4
	level.starting_step_up_transformer_tokens = 4
	# Star thresholds
	level.star_1_score = 900
	level.star_2_score = 1800
	level.star_3_score = 2900
	# Progression / rewards
	level.super_rewards_enabled = true
	# Starting entities
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(1, 0, 0),
		LevelPresetHelpers.starting_sink(3, 0, -4, 30.0),
		LevelPresetHelpers.starting_sink(3, 0, 4, 30.0, 10.0),
	]
	# Menu / chapter
	level.chapter_title = "Challenge"
	level.mechanic_label = level.display_name
	level.menu_description = level.description
	# Phases: zone weights, demand multipliers, upgrade pool. Campaign spawn timing uses GameBalance.
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"corridor", &"west_outer"],
			"t1": 0.30,
			"t2": 0.30,
			"t3": 0.20,
			"t4": 0.10,
			"t5": 0.10,
			"max_sinks": 256,
			"powered_mult": 1.25,
			"deadline_mult": 1.30,
			"upgrades": LevelPresetHelpers.chapter_green_red_gen_only(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 140,
			"zones": [&"corridor", &"west_outer", &"east_outer"],
			"t1": 0.20,
			"t2": 0.20,
			"t3": 0.20,
			"t4": 0.20,
			"t5": 0.20,
			"max_sinks": 256,
			"powered_mult": 1.05,
			"deadline_mult": 1.15,
			"upgrades": LevelPresetHelpers.chapter_green_red_gen_only(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 380,
			"zones": [&"corridor", &"west_outer", &"east_outer"],
			"t1": 0.20,
			"t2": 0.20,
			"t3": 0.20,
			"t4": 0.20,
			"t5": 0.20,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.05,
			"upgrades": LevelPresetHelpers.chapter_green_red_gen_only(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_4",
			"begins_at": 650,
			"zones": [&"corridor", &"west_outer", &"east_outer"],
			"t1": 0.15,
			"t2": 0.20,
			"t3": 0.20,
			"t4": 0.20,
			"t5": 0.25,
			"max_sinks": 256,
			"powered_mult": 0.85,
			"deadline_mult": 0.95,
			"upgrades": LevelPresetHelpers.chapter_green_red_gen_only(),
			"continuous": true,
		}),
	]
	# Special rules: Two parallel rivers. High transformer-token count.
	return level
