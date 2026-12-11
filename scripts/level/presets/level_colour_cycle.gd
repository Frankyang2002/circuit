extends RefCounted
## Campaign level preset: colour_cycle

const LevelDefinition = preload("../level_definition.gd")
const LevelPresetHelpers = preload("../level_preset_helpers.gd")
const MapPresetColourCycle = preload("../../map/presets/map_colour_cycle.gd")
const MapPresetHelpers = preload("../../map/map_preset_helpers.gd")

const TOP_POLE := Vector2i(0, -3)
const BOTTOM_LEFT_POLE := Vector2i(-2, 1)
const BOTTOM_RIGHT_POLE := Vector2i(2, 1)


static func build() -> LevelDefinition:
	var level := LevelDefinition.new()
	level.level_id = &"colour_cycle"
	level.display_name = "Colour Cycle"
	level.description = "Three colour wedges produce the next region's power. Shared clockwise crossings carry the traffic."
	level.objective_hint = "Each wedge makes a neighbour's colour. Route the clockwise loop and keep the core crossings clear."
	level.level_number = 7
	level.map_definition = MapPresetColourCycle.build()
	var map = level.map_definition
	var green_gen := MapPresetColourCycle.nearest_land(map, Vector2i(-4, 2), 0)
	var blue_gen := MapPresetColourCycle.nearest_land(map, Vector2i(0, -4), 1)
	var cyan_gen := MapPresetColourCycle.nearest_land(map, Vector2i(4, 2), 2)
	var green_sink := MapPresetColourCycle.nearest_land(map, Vector2i(-6, 3), 0, [green_gen], 2)
	var blue_sink := MapPresetColourCycle.nearest_land(map, Vector2i(0, -6), 1, [blue_gen], 2)
	var cyan_sink := MapPresetColourCycle.nearest_land(map, Vector2i(6, 3), 2, [cyan_gen], 2)
	level.starting_wire_count = 50
	level.star_1_score = 280
	level.star_2_score = 560
	level.star_3_score = 880
	level.super_rewards_enabled = true
	level.starting_entities = [
		LevelPresetHelpers.dedicated_generator(2, green_gen.x, green_gen.y),
		LevelPresetHelpers.dedicated_generator(3, blue_gen.x, blue_gen.y),
		LevelPresetHelpers.dedicated_generator(1, cyan_gen.x, cyan_gen.y),
		LevelPresetHelpers.starting_sink(1, green_sink.x, green_sink.y, 30.0),
		LevelPresetHelpers.starting_sink(2, blue_sink.x, blue_sink.y, 30.0, 6.0),
		LevelPresetHelpers.starting_sink(3, cyan_sink.x, cyan_sink.y, 30.0, 12.0),
	]
	## Exact cells. Do not run nearest_land here: that helper silently relocates
	## onto neighbouring land when the authored cell is river/occupied.
	level.starting_power_line_links = [
		LevelPresetHelpers.power_line_link(TOP_POLE, BOTTOM_RIGHT_POLE),
		LevelPresetHelpers.power_line_link(BOTTOM_RIGHT_POLE, BOTTOM_LEFT_POLE),
		LevelPresetHelpers.power_line_link(BOTTOM_LEFT_POLE, TOP_POLE),
	]
	level.chapter_title = "Zoning"
	level.mechanic_label = "Cyclic traffic"
	level.menu_description = "Three zoned wedges and a clockwise power-line loop. Congestion comes from shared crossings."
	var upgrades: Array[StringName] = LevelPresetHelpers.chapter_green_blue_cyan_upgrades()
	level.phases = [
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_1",
			"begins_at": 0,
			"zones": [&"green_wedge", &"blue_wedge", &"cyan_wedge"],
			"t1": 0.34,
			"t2": 0.33,
			"t3": 0.33,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.25,
			"deadline_mult": 1.30,
			"upgrades": upgrades,
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_2",
			"begins_at": 90,
			"zones": [&"green_wedge", &"blue_wedge", &"cyan_wedge"],
			"t1": 0.34,
			"t2": 0.33,
			"t3": 0.33,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.10,
			"deadline_mult": 1.15,
			"upgrades": upgrades,
			"continuous": true,
		}),
		LevelPresetHelpers.spawn_phase({
			"id": &"phase_3",
			"begins_at": 220,
			"zones": [&"green_wedge", &"blue_wedge", &"cyan_wedge"],
			"t1": 0.34,
			"t2": 0.33,
			"t3": 0.33,
			"t4": 0.0,
			"t5": 0.0,
			"max_sinks": 256,
			"powered_mult": 1.00,
			"deadline_mult": 1.05,
			"upgrades": upgrades,
			"continuous": true,
		}),
	]
	return level
