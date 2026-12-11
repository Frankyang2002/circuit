extends RefCounted
## Campaign level preset: patchwork

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetPatchwork = preload("../../map/presets/map_patchwork.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	# Identity
	level.level_id = &"patchwork"
	level.display_name = "Patchwork"
	level.description = "Alternating 3×3 colour patches split by a central river."
	level.objective_hint = "Plan routes across repeating demand regions and the river crossing."
	level.level_number = 8
	# Map geometry / zones / expansion: see the map preset below.
	level.map_definition = MapPresetPatchwork.build()
	# Starting inventory (0 wire / lives inherit GameBalance)
	level.starting_wire_count = 60
	level.starting_power_line_count = 2
	level.starting_generator_tokens_t1 = 1
	level.starting_generator_tokens_t2 = 1
	level.starting_generator_tokens_t3 = 1
	level.starting_generator_tokens_t4 = 1
	# Star thresholds
	level.star_1_score = 380
	level.star_2_score = 760
	level.star_3_score = 1200
	# Progression / rewards
	level.super_rewards_enabled = true
	# Starting entities
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(1, -4, 0),
		LevelPresetHelpers.starting_sink(1, -2, 2, 30.0),
		LevelPresetHelpers.starting_sink(2, 3, -2, 30.0, 6.0),
	]
	# Menu / chapter
	level.chapter_title = "Zoning"
	level.mechanic_label = "Regional patches"
	level.menu_description = "Alternating 3×3 zone patches teach regional demand planning across a river."
	# Phases: zone weights, demand multipliers, upgrade pool. Campaign spawn timing uses GameBalance.
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"west", &"center"],
			"t1": 0.35,
			"t2": 0.35,
			"t3": 0.30,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.20,
			"deadline_mult": 1.25,
			"upgrades": LevelPresetHelpers.chapter_zoning_four_tier_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 90,
			"zones": [&"west", &"center", &"east"],
			"t1": 0.25,
			"t2": 0.25,
			"t3": 0.25,
			"t4": 0.25,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.05,
			"deadline_mult": 1.10,
			"upgrades": LevelPresetHelpers.chapter_zoning_four_tier_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 220,
			"zones": [&"west", &"center", &"east"],
			"t1": 0.25,
			"t2": 0.25,
			"t3": 0.25,
			"t4": 0.25,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 0.95,
			"deadline_mult": 1.00,
			"upgrades": LevelPresetHelpers.chapter_zoning_four_tier_upgrades(),
			"continuous": true,
		}),
	]
	# Special rules: 3x3 colour patches on the map. Zone-restricted demand.
	return level
