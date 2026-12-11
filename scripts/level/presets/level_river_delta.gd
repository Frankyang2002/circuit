extends RefCounted
## Campaign level preset: river_delta (Tier Cascade)

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetRiverDelta = preload("../../map/presets/map_river_delta.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	level.level_id = &"river_delta"
	level.display_name = "Tier Cascade"
	level.description = "Higher-tier rings sit behind gated moats. Choose a shared conversion chain or several parallel routes."
	level.objective_hint = "Place intermediate transformers where the rings meet. Central chains are tight; extra routes cost more."
	level.level_number = 12
	level.map_definition = MapPresetRiverDelta.build()
	level.starting_wire_count = 60
	level.starting_power_line_count = 6
	level.starting_step_up_transformer_tokens = 3
	level.starting_step_down_transformer_tokens = 1
	level.star_1_score = 300
	level.star_2_score = 500
	level.star_3_score = 800
	level.super_rewards_enabled = true
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(1, 0, 0),
		LevelPresetHelpers.starting_sink(1, 2, 1, 30.0),
		LevelPresetHelpers.starting_sink(2, 6, 1, 30.0, 8.0),
	]
	level.chapter_title = "Transformers"
	level.mechanic_label = "Multi-stage conversion"
	level.menu_description = "Green through red demand is layered outward. Design the transformer network, not just one gate."
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"inner_core"],
			"t1": 0.55,
			"t2": 0.45,
			"t3": 0.0,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.25,
			"deadline_mult": 1.30,
			"upgrades": LevelPresetHelpers.chapter_transformer_green_blue_cyan_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 120,
			"zones": [&"inner_core", &"middle_ring"],
			"t1": 0.30,
			"t2": 0.30,
			"t3": 0.25,
			"t4": 0.15,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.05,
			"deadline_mult": 1.15,
			"upgrades": LevelPresetHelpers.chapter_transformer_green_blue_cyan_orange_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 320,
			"zones": [&"inner_core", &"middle_ring", &"outer_ring"],
			"t1": 0.20,
			"t2": 0.20,
			"t3": 0.25,
			"t4": 0.25,
			"t5": 0.10,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.05,
			"upgrades": LevelPresetHelpers.chapter_transformer_full_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_4",
			"begins_at": 580,
			"zones": [&"inner_core", &"middle_ring", &"outer_ring"],
			"t1": 0.15,
			"t2": 0.20,
			"t3": 0.25,
			"t4": 0.25,
			"t5": 0.15,
			"max_sinks": 256,
			"powered_mult": 0.85,
			"deadline_mult": 0.95,
			"upgrades": LevelPresetHelpers.chapter_transformer_full_upgrades(),
			"continuous": true,
		}),
	]
	return level
