extends RefCounted
## Campaign level preset: converter_ring

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetConverterRing = preload("../../map/presets/map_converter_ring.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	# Identity
	level.level_id = &"converter_ring"
	level.display_name = "Converter Ring"
	level.description = "A river moat rings a green inner basin. Land gaps in the ring are the short crossings; convert outward for higher-tier demand."
	level.objective_hint = "Place transformers to convert inner green power for outer demand. Cross the moat at the land gaps or with power lines."
	level.level_number = 10
	# Map geometry / zones / expansion: see the map preset below.
	level.map_definition = MapPresetConverterRing.build()
	# Starting inventory (0 wire / lives inherit GameBalance)
	level.starting_wire_count = 50
	level.starting_power_line_count = 2
	level.starting_step_up_transformer_tokens = 2
	level.starting_step_down_transformer_tokens = 2
	# Star thresholds
	level.star_1_score = 150
	level.star_2_score = 300
	level.star_3_score = 600
	# Progression / rewards
	level.super_rewards_enabled = true
	# Starting entities
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(1, 0, 0),
		LevelPresetHelpers.starting_sink(1, -1, 1, 30.0),
		LevelPresetHelpers.starting_sink(1, 1, -1, 30.0, 8.0),
	]
	# Menu / chapter
	level.chapter_title = "Transformers"
	level.mechanic_label = "Moat conversion"
	level.menu_description = "A green inner ring sits behind a river moat. Convert production to reach outer-tier demand."
	# Phases: zone weights, demand multipliers, upgrade pool. Campaign spawn timing uses GameBalance.
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"inner", &"outer"],
			"t1": 0.20,
			"t2": 0.45,
			"t3": 0.30,
			"t4": 0.05,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.20,
			"deadline_mult": 1.25,
			"upgrades": LevelPresetHelpers.chapter_transformer_green_blue_cyan_orange_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 80,
			"zones": [&"inner", &"outer"],
			"t1": 0.20,
			"t2": 0.40,
			"t3": 0.25,
			"t4": 0.15,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.05,
			"deadline_mult": 1.10,
			"upgrades": LevelPresetHelpers.chapter_transformer_green_blue_cyan_orange_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 220,
			"zones": [&"inner", &"outer"],
			"t1": 0.10,
			"t2": 0.25,
			"t3": 0.35,
			"t4": 0.30,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.00,
			"upgrades": LevelPresetHelpers.chapter_transformer_green_blue_cyan_orange_upgrades(),
			"continuous": true,
		}),
	]
	# Special rules: Inner green basin, river moat with land gaps. Player-placed transformers convert outward.
	return level
