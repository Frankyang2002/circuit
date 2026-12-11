extends RefCounted
## Campaign level preset: concentric_moats (Crossflow)

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetConcentricMoats = preload("../../map/presets/map_concentric_moats.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	level.level_id = &"concentric_moats"
	level.display_name = "Crossflow"
	level.description = "Four regions around a widening river cross. Important routes share a handful of inner crossings."
	level.objective_hint = "Diagonal demand crosses at the core. Use power lines to bypass, but watch loading queues."
	level.level_number = 14
	level.map_definition = MapPresetConcentricMoats.build()
	level.starting_wire_count = 74
	level.starting_power_line_count = 4
	level.starting_step_up_transformer_tokens = 3
	level.starting_step_down_transformer_tokens = 3
	level.star_1_score = 400
	level.star_2_score = 700
	level.star_3_score = 1000
	level.super_rewards_enabled = true
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(1, -4, -4),
		LevelPresetHelpers.dedicated_generator(2, 4, -4),
		LevelPresetHelpers.starting_sink(1, 6, 6, 30.0),
		LevelPresetHelpers.starting_sink(2, -6, 6, 30.0, 8.0),
	]
	level.chapter_title = "Challenge"
	level.mechanic_label = "Intersecting traffic"
	level.menu_description = "Opposite regions need each other's power. Flows meet at a few constrained crossings."
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"north_west", &"north_east", &"south_west", &"south_east"],
			"t1": 0.30,
			"t2": 0.30,
			"t3": 0.20,
			"t4": 0.20,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.20,
			"deadline_mult": 1.25,
			"upgrades": LevelPresetHelpers.chapter_transformer_green_blue_cyan_orange_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 160,
			"zones": [&"north_west", &"north_east", &"south_west", &"south_east"],
			"t1": 0.25,
			"t2": 0.25,
			"t3": 0.25,
			"t4": 0.25,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.05,
			"deadline_mult": 1.15,
			"upgrades": LevelPresetHelpers.chapter_transformer_full_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 420,
			"zones": [&"north_west", &"north_east", &"south_west", &"south_east", &"outer_open"],
			"t1": 0.15,
			"t2": 0.20,
			"t3": 0.25,
			"t4": 0.25,
			"t5": 0.15,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.05,
			"upgrades": LevelPresetHelpers.chapter_transformer_full_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_4",
			"begins_at": 720,
			"zones": [&"north_west", &"north_east", &"south_west", &"south_east", &"outer_open"],
			"t1": 0.10,
			"t2": 0.15,
			"t3": 0.20,
			"t4": 0.25,
			"t5": 0.30,
			"max_sinks": 256,
			"powered_mult": 0.85,
			"deadline_mult": 0.95,
			"upgrades": LevelPresetHelpers.chapter_transformer_full_upgrades(),
			"continuous": true,
		}),
	]
	return level
