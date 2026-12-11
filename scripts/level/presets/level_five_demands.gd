extends RefCounted
## Campaign level preset: five_demands (Transformer Spine)

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetFiveDemands = preload("../../map/presets/map_five_demands.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	level.level_id = &"five_demands"
	level.display_name = "Transformer Spine"
	level.description = "West generation and east demand share a narrow transformer corridor."
	level.objective_hint = "Decide how much corridor capacity each colour gets. Loading time and efficiency both matter."
	level.level_number = 11
	level.map_definition = MapPresetFiveDemands.build()
	level.starting_wire_count = 64
	level.starting_power_line_count = 2
	level.starting_step_up_transformer_tokens = 2
	level.starting_step_down_transformer_tokens = 1
	level.star_1_score = 560
	level.star_2_score = 1120
	level.star_3_score = 1750
	level.super_rewards_enabled = true
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(1, -7, 2),
		LevelPresetHelpers.dedicated_generator(2, -7, -2),
		LevelPresetHelpers.starting_sink(3, 7, 1, 30.0, 4.0),
		LevelPresetHelpers.starting_sink(3, 7, -1, 30.0, 10.0),
	]
	level.chapter_title = "Transformers"
	level.mechanic_label = "Corridor throughput"
	level.menu_description = "A shared transformer spine is the only efficient path from generation to high-tier demand."
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"west_bank", &"east_bank"],
			"t1": 0.35,
			"t2": 0.35,
			"t3": 0.30,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.20,
			"deadline_mult": 1.25,
			"upgrades": LevelPresetHelpers.chapter_transformer_green_blue_cyan_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 130,
			"zones": [&"west_bank", &"spine", &"east_bank"],
			"t1": 0.20,
			"t2": 0.20,
			"t3": 0.25,
			"t4": 0.20,
			"t5": 0.15,
			"max_sinks": 256,
			"powered_mult": 1.05,
			"deadline_mult": 1.10,
			"upgrades": LevelPresetHelpers.chapter_transformer_full_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 350,
			"zones": [&"west_bank", &"spine", &"east_bank"],
			"t1": 0.15,
			"t2": 0.15,
			"t3": 0.20,
			"t4": 0.25,
			"t5": 0.25,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.00,
			"upgrades": LevelPresetHelpers.chapter_transformer_full_upgrades(),
			"continuous": true,
		}),
	]
	return level
