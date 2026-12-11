extends RefCounted
## Campaign level preset: four_districts

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetFourDistricts = preload("../../map/presets/map_four_districts.gd")


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	# Identity
	level.level_id = &"four_districts"
	level.display_name = "Four Districts"
	level.description = "Four colour districts split by rivers. Starting generators sit away from matching demand — route them across the map."
	level.objective_hint = "Use the four starting generators to supply every district. Power lines cross the rivers."
	level.level_number = 8
	# Map geometry / zones / expansion: see the map preset below.
	level.map_definition = MapPresetFourDistricts.build()
	# Starting inventory (0 wire / lives inherit GameBalance)
	level.starting_wire_count = 54
	level.starting_power_line_count = 4
	# Star thresholds
	level.star_1_score = 320
	level.star_2_score = 640
	level.star_3_score = 1000
	# Progression / rewards
	level.super_rewards_enabled = true
	# Starting entities
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(1, 2, 2),
		LevelPresetHelpers.dedicated_generator(2, -2, -2),
		LevelPresetHelpers.dedicated_generator(3, 2, -2),
		LevelPresetHelpers.dedicated_generator(4, -2, 2),
	]
	# Menu / chapter
	level.chapter_title = "Zoning"
	level.mechanic_label = "District zoning"
	level.menu_description = "Four coloured districts constrain demand. Route the existing generators and connect across rivers."
	# Phases: zone weights, demand multipliers, upgrade pool. Campaign spawn timing uses GameBalance.
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"green_district", &"blue_district", &"cyan_district", &"orange_district"],
			"t1": 0.25,
			"t2": 0.25,
			"t3": 0.25,
			"t4": 0.25,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.20,
			"deadline_mult": 1.25,
			"upgrades": LevelPresetHelpers.chapter_zoning_four_tier_upgrades(),
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 80,
			"zones": [&"green_district", &"blue_district", &"cyan_district", &"orange_district"],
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
			"begins_at": 200,
			"zones": [&"green_district", &"blue_district", &"cyan_district", &"orange_district"],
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
	# Special rules: Four dedicated starting generators. Route them across the districts.
	return level
