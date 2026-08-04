extends RefCounted
class_name LevelPresets

const LevelDefinitionScript = preload("level_definition.gd")
const LevelPhaseDefinitionScript = preload("level_phase_definition.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")
const MapPresets = preload("../map/map_presets.gd")


static func first_connection() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"first_connection"
	level.display_name = "First Connections"
	level.description = "Place a green generator and connect both starting buildings."
	level.objective_hint = "Place the green generator and connect it to both buildings."
	level.level_number = 1
	level.unlocked_by_default = true
	level.map_definition = MapPresets.small_open()
	level.starting_wire_count = 24
	level.starting_power_line_count = 0
	level.starting_generator_tokens_t1 = 1
	level.star_1_score = 35
	level.star_2_score = 70
	level.star_3_score = 120
	level.target_power_delivered = 0
	level.failed_sink_limit = 5
	level.super_rewards_enabled = false
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 35.0
	level.starting_entities = [
		_starting_sink(1, -3, 0, 35.0),
		_starting_sink(1, 3, 0, 35.0),
	]
	_apply_menu_metadata(
		level,
		"Basic Networks",
		"Generator placement",
		"Place a green generator and connect an expanding network of green buildings.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"all"],
			1.0, 0.0, 0.0, 0.0, 0.0,
			16.0, 20.0, 256,
			1.50, 1.50,
			_level1_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 8, [&"all"],
			1.0, 0.0, 0.0, 0.0, 0.0,
			12.0, 16.0, 256,
			1.30, 1.30,
			_level1_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 20, [&"all"],
			1.0, 0.0, 0.0, 0.0, 0.0,
			9.0, 13.0, 256,
			1.15, 1.20,
			_level1_upgrades(),
			true,
		),
	]
	return level


static func separate_supplies() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"separate_supplies"
	level.display_name = "Separate Supplies"
	level.description = "Green and blue buildings need matching dedicated generators."
	level.objective_hint = "Green and blue buildings require matching power."
	level.level_number = 2
	level.unlocked_by_default = false
	level.map_definition = MapPresets.separate_supplies()
	level.starting_wire_count = 28
	level.starting_power_line_count = 0
	level.packet_speed_multiplier = 1.0
	level.star_1_score = 80
	level.star_2_score = 160
	level.star_3_score = 260
	level.target_power_delivered = 0
	level.failed_sink_limit = 4
	level.super_rewards_enabled = false
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 30.0
	level.starting_entities = [
		_dedicated_generator(1, -5, 0),
		_dedicated_generator(2, 5, 0),
		_starting_sink(1, -2, -1, 30.0),
		_starting_sink(2, 2, 1, 30.0, 6.0),
	]
	_apply_menu_metadata(
		level,
		"Basic Networks",
		"Specialised power",
		"Manage separate green and blue generation while both networks expand.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"all"],
			0.50, 0.50, 0.0, 0.0, 0.0,
			14.0, 18.0, 256,
			1.35, 1.35,
			_level2_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 18, [&"all"],
			0.50, 0.50, 0.0, 0.0, 0.0,
			10.0, 14.0, 256,
			1.15, 1.20,
			_level2_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 45, [&"all"],
			0.45, 0.55, 0.0, 0.0, 0.0,
			8.0, 11.0, 256,
			1.00, 1.10,
			_level2_upgrades(),
			true,
		),
	]
	return level


static func growing_grid() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"growing_grid"
	level.display_name = "Growing Grid"
	level.description = "One universal generator can supply every colour on the grid."
	level.objective_hint = "The universal generator can produce every available power type."
	level.level_number = 3
	level.unlocked_by_default = false
	level.map_definition = MapPresets.growing_grid()
	level.starting_wire_count = 32
	level.starting_power_line_count = 0
	level.star_1_score = 130
	level.star_2_score = 260
	level.star_3_score = 420
	level.target_power_delivered = 0
	level.failed_sink_limit = 4
	level.super_rewards_enabled = true
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 30.0
	level.starting_entities = [
		_universal_generator(0, 0),
		_starting_sink(1, -2, 0, 30.0),
		_starting_sink(2, 2, 0, 30.0),
	]
	_apply_menu_metadata(
		level,
		"Basic Networks",
		"Universal generation",
		"Use a universal generator, then adapt as the grid grows in every direction.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"all"],
			0.55, 0.45, 0.0, 0.0, 0.0,
			13.0, 17.0, 256,
			1.25, 1.25,
			_level3_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 30, [&"all"],
			0.50, 0.50, 0.0, 0.0, 0.0,
			9.0, 13.0, 256,
			1.05, 1.10,
			_level3_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 75, [&"all"],
			0.45, 0.55, 0.0, 0.0, 0.0,
			7.0, 10.0, 256,
			0.95, 1.00,
			_level3_upgrades(),
			true,
		),
	]
	return level


static func two_banks() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"two_banks"
	level.display_name = "Two Banks"
	level.description = "A river splits the grid. Use power lines to reach both shores."
	level.objective_hint = "Use power lines to carry electricity across the river."
	level.level_number = 4
	level.unlocked_by_default = false
	level.map_definition = MapPresets.two_banks()
	level.starting_wire_count = 40
	level.starting_power_line_count = 2
	level.star_1_score = 150
	level.star_2_score = 300
	level.star_3_score = 500
	level.target_power_delivered = 0
	level.failed_sink_limit = 4
	level.super_rewards_enabled = true
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 30.0
	level.starting_entities = [
		_dedicated_generator(1, -5, 0),
		_dedicated_generator(2, 5, 0),
		_starting_sink(1, -3, -1, 30.0),
		_starting_sink(2, 3, 1, 30.0),
	]
	_apply_menu_metadata(
		level,
		"Rivers and Power Lines",
		"River crossings",
		"Power both riverbanks and use power lines when demand crosses the water.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"west"],
			0.50, 0.50, 0.0, 0.0, 0.0,
			16.0, 20.0, 256,
			1.20, 1.25,
			_chapter_green_blue_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 40, [&"west", &"east"],
			0.50, 0.50, 0.0, 0.0, 0.0,
			12.0, 16.0, 256,
			1.05, 1.15,
			_chapter_green_blue_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 100, [&"west", &"east"],
			0.45, 0.55, 0.0, 0.0, 0.0,
			9.0, 13.0, 256,
			0.95, 1.00,
			_chapter_green_blue_upgrades(),
			true,
		),
	]
	return level


static func uneven_shores() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"uneven_shores"
	level.display_name = "Uneven Shores"
	level.description = "A narrow pocket and a wide shore are split by a winding river."
	level.objective_hint = "Export power across the river, or build generation on the larger shore."
	level.level_number = 5
	level.unlocked_by_default = false
	level.map_definition = MapPresets.uneven_shores()
	level.starting_wire_count = 46
	level.starting_power_line_count = 2
	level.star_1_score = 220
	level.star_2_score = 440
	level.star_3_score = 700
	level.target_power_delivered = 0
	level.failed_sink_limit = 4
	level.super_rewards_enabled = true
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 30.0
	level.starting_entities = [
		_universal_generator(-6, 0),
		_starting_sink(1, -5, -1, 30.0),
		_starting_sink(2, -5, 1, 30.0),
	]
	_apply_menu_metadata(
		level,
		"Rivers and Power Lines",
		"Centralise or decentralise",
		"Export power from a constrained shore or build new generation across the river.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"small_shore", &"near_large"],
			0.55, 0.45, 0.0, 0.0, 0.0,
			17.0, 21.0, 256,
			1.20, 1.25,
			_chapter_green_blue_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 60, [&"large_shore", &"near_large"],
			0.45, 0.55, 0.0, 0.0, 0.0,
			12.0, 16.0, 256,
			1.05, 1.10,
			_chapter_green_blue_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 150, [&"small_shore", &"near_large", &"large_shore"],
			0.35, 0.40, 0.25, 0.0, 0.0,
			9.0, 13.0, 256,
			0.95, 1.00,
			_chapter_green_blue_cyan_upgrades(),
			true,
		),
	]
	return level


static func three_regions() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"three_regions"
	level.display_name = "Three Regions"
	level.description = "Rivers divide the map into three regions. Place generators and connect them."
	level.objective_hint = "Place your generators, then connect the regions with power lines."
	level.level_number = 6
	level.unlocked_by_default = false
	level.map_definition = MapPresets.three_regions()
	level.starting_wire_count = 52
	level.starting_power_line_count = 5
	level.starting_generator_tokens_t1 = 1
	level.starting_generator_tokens_t2 = 1
	level.starting_generator_tokens_t3 = 1
	level.star_1_score = 260
	level.star_2_score = 520
	level.star_3_score = 850
	level.target_power_delivered = 0
	level.failed_sink_limit = 4
	level.super_rewards_enabled = true
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 30.0
	level.starting_entities = []
	_apply_menu_metadata(
		level,
		"Rivers and Power Lines",
		"Regional planning",
		"Place three generators and build a grid across separated regions.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"west_region", &"middle_region"],
			0.40, 0.35, 0.25, 0.0, 0.0,
			20.0, 24.0, 256,
			1.25, 1.30,
			_chapter_green_blue_cyan_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 70, [&"west_region", &"middle_region", &"east_region"],
			0.35, 0.35, 0.30, 0.0, 0.0,
			14.0, 18.0, 256,
			1.05, 1.15,
			_chapter_green_blue_cyan_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 180, [&"west_region", &"middle_region", &"east_region"],
			0.30, 0.35, 0.35, 0.0, 0.0,
			9.0, 13.0, 256,
			0.95, 1.00,
			_chapter_green_blue_cyan_upgrades(),
			true,
		),
	]
	return level


static func four_districts() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"four_districts"
	level.display_name = "Four Districts"
	level.description = "Four colour districts split by rivers. Each district only spawns matching demand."
	level.objective_hint = "Place a generator in each district and link them with power lines."
	level.level_number = 7
	level.map_definition = MapPresets.four_districts()
	level.starting_wire_count = 54
	level.starting_power_line_count = 4
	level.starting_generator_tokens_t1 = 1
	level.starting_generator_tokens_t2 = 1
	level.starting_generator_tokens_t3 = 1
	level.starting_generator_tokens_t4 = 1
	level.star_1_score = 320
	level.star_2_score = 640
	level.star_3_score = 1000
	level.target_power_delivered = 0
	level.failed_sink_limit = 4
	level.super_rewards_enabled = true
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 30.0
	level.starting_entities = []
	_apply_menu_metadata(
		level,
		"Zoning",
		"District zoning",
		"Four coloured districts constrain demand. Place generators and connect across rivers.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"green_district", &"blue_district", &"cyan_district", &"orange_district"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			20.0, 25.0, 256,
			1.20, 1.25,
			_chapter_zoning_four_tier_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 80, [&"green_district", &"blue_district", &"cyan_district", &"orange_district"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			14.0, 18.0, 256,
			1.05, 1.10,
			_chapter_zoning_four_tier_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 200, [&"green_district", &"blue_district", &"cyan_district", &"orange_district"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			10.0, 14.0, 256,
			0.95, 1.00,
			_chapter_zoning_four_tier_upgrades(),
			true,
		),
	]
	return level


static func patchwork() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"patchwork"
	level.display_name = "Patchwork"
	level.description = "Disconnected colour patches cover the grid. Match generators to each patch."
	level.objective_hint = "Route power to scattered zone patches as every colour appears."
	level.level_number = 8
	level.map_definition = MapPresets.patchwork()
	level.starting_wire_count = 60
	level.starting_power_line_count = 0
	level.starting_generator_tokens_t1 = 1
	level.starting_generator_tokens_t2 = 1
	level.starting_generator_tokens_t3 = 1
	level.starting_generator_tokens_t4 = 1
	level.star_1_score = 380
	level.star_2_score = 760
	level.star_3_score = 1200
	level.target_power_delivered = 0
	level.failed_sink_limit = 4
	level.super_rewards_enabled = true
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 30.0
	level.starting_entities = []
	_apply_menu_metadata(
		level,
		"Zoning",
		"Patchwork zones",
		"Disconnected colour patches demand careful routing across open ground.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"all"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			18.0, 23.0, 256,
			1.20, 1.25,
			_chapter_zoning_four_tier_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 100, [&"all"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			13.0, 17.0, 256,
			1.05, 1.10,
			_chapter_zoning_four_tier_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 250, [&"all"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			9.0, 13.0, 256,
			0.95, 1.00,
			_chapter_zoning_four_tier_upgrades(),
			true,
		),
	]
	return level


static func island_planner() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"island_planner"
	level.display_name = "Island Planner"
	level.description = "Zone outer islands before demand arrives across the water."
	level.objective_hint = "Paint zones on outer islands, then link them with power lines."
	level.level_number = 9
	level.map_definition = MapPresets.island_planner()
	level.starting_wire_count = 62
	level.starting_power_line_count = 6
	level.starting_zone_tokens_t1 = 10
	level.starting_zone_tokens_t2 = 10
	level.starting_zone_tokens_t3 = 10
	level.starting_zone_tokens_t4 = 10
	level.spawn_requires_placed_zone = true
	level.star_1_score = 450
	level.star_2_score = 900
	level.star_3_score = 1400
	level.target_power_delivered = 0
	level.failed_sink_limit = 4
	level.super_rewards_enabled = true
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 30.0
	level.starting_entities = [
		_universal_generator(0, 0),
	]
	_apply_menu_metadata(
		level,
		"Zoning",
		"Island planning",
		"Use zone tokens to prepare outer islands before continuous demand begins.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"center", &"north", &"south", &"east", &"west", &"ne", &"nw", &"se"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			30.0, 35.0, 256,
			1.30, 1.35,
			_chapter_zoning_four_tier_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 60, [&"center", &"north", &"south", &"east", &"west", &"ne", &"nw", &"se"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			18.0, 22.0, 256,
			1.10, 1.15,
			_chapter_zoning_four_tier_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 170, [&"center", &"north", &"south", &"east", &"west", &"ne", &"nw", &"se"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			13.0, 17.0, 256,
			1.00, 1.05,
			_chapter_zoning_four_tier_upgrades(),
			true,
		),
		_phase(
			&"phase_4", 330, [&"center", &"north", &"south", &"east", &"west", &"ne", &"nw", &"se"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			9.0, 13.0, 256,
			0.95, 1.00,
			_chapter_zoning_four_tier_upgrades(),
			true,
		),
	]
	return level


static func converter_ring() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"converter_ring"
	level.display_name = "Converter Ring"
	level.description = "A river ring surrounds the generator. Route power through four gates."
	level.objective_hint = "Use transformers at the ring gates to reach every tier."
	level.level_number = 10
	level.map_definition = MapPresets.converter_ring()
	level.starting_wire_count = 48
	level.starting_power_line_count = 0
	level.starting_step_up_transformer_tokens = 4
	level.starting_step_down_transformer_tokens = 1
	level.star_1_score = 420
	level.star_2_score = 840
	level.star_3_score = 1300
	level.target_power_delivered = 0
	level.failed_sink_limit = 4
	level.super_rewards_enabled = true
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 30.0
	level.starting_entities = [
		_universal_generator(0, 0),
	]
	_apply_menu_metadata(
		level,
		"Transformers",
		"Ring gates",
		"Step packets through four ring gates to supply every colour beyond the river.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"all"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			20.0, 25.0, 256,
			1.20, 1.25,
			_chapter_transformer_green_blue_cyan_orange_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 100, [&"all"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			14.0, 18.0, 256,
			1.05, 1.10,
			_chapter_transformer_green_blue_cyan_orange_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 260, [&"all"],
			0.25, 0.25, 0.25, 0.25, 0.0,
			10.0, 14.0, 256,
			0.95, 1.00,
			_chapter_transformer_green_blue_cyan_orange_upgrades(),
			true,
		),
	]
	return level


static func five_demands() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"five_demands"
	level.display_name = "Five Demands"
	level.description = "Five starting buildings introduce every tier across the map."
	level.objective_hint = "Meet staggered demand from green through red using transformers."
	level.level_number = 11
	level.map_definition = MapPresets.five_demands()
	level.starting_wire_count = 64
	level.starting_power_line_count = 1
	level.starting_universal_generator_tokens = 1
	level.starting_step_up_transformer_tokens = 4
	level.starting_step_down_transformer_tokens = 2
	level.star_1_score = 560
	level.star_2_score = 1120
	level.star_3_score = 1750
	level.target_power_delivered = 0
	level.failed_sink_limit = 4
	level.super_rewards_enabled = true
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 30.0
	level.starting_entities = [
		_starting_sink(1, -8, -4, 30.0, 0.0),
		_starting_sink(2, 7, 3, 30.0, 6.0),
		_starting_sink(3, -5, 5, 30.0, 12.0),
		_starting_sink(4, 8, -3, 30.0, 20.0),
		_starting_sink(5, 0, 5, 30.0, 30.0),
	]
	_apply_menu_metadata(
		level,
		"Transformers",
		"Five tiers",
		"Every tier demands power at once. Step up and down to reach them all.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"all"],
			0.50, 0.50, 0.0, 0.0, 0.0,
			22.0, 27.0, 256,
			1.20, 1.25,
			_chapter_transformer_green_blue_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 130, [&"all"],
			0.20, 0.20, 0.20, 0.20, 0.20,
			16.0, 20.0, 256,
			1.05, 1.10,
			_chapter_transformer_full_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 350, [&"all"],
			0.20, 0.20, 0.20, 0.20, 0.20,
			10.0, 14.0, 256,
			0.95, 1.00,
			_chapter_transformer_full_upgrades(),
			true,
		),
	]
	return level


static func open_grid() -> LevelDefinition:
	var level := LevelDefinitionScript.new()
	level.level_id = &"open_grid"
	level.display_name = "Open Grid"
	level.description = "A wide open grid with every tier arriving in waves."
	level.objective_hint = "Build from scratch as green through red demand escalates."
	level.level_number = 12
	level.map_definition = MapPresets.open_grid()
	level.starting_wire_count = 72
	level.starting_power_line_count = 0
	level.starting_universal_generator_tokens = 1
	level.starting_step_up_transformer_tokens = 3
	level.starting_step_down_transformer_tokens = 2
	level.star_1_score = 750
	level.star_2_score = 1500
	level.star_3_score = 2400
	level.target_power_delivered = 0
	level.failed_sink_limit = 3
	level.super_rewards_enabled = true
	level.dynamic_sink_first_request_deadline = 25.0
	level.starting_sink_first_request_deadline = 30.0
	level.starting_entities = []
	_apply_menu_metadata(
		level,
		"Transformers",
		"Open mastery",
		"Place everything yourself on a wide open grid as all five tiers arrive.",
	)
	level.phases = [
		_phase(
			&"phase_1", 0, [&"all"],
			0.60, 0.40, 0.0, 0.0, 0.0,
			22.0, 27.0, 256,
			1.30, 1.30,
			_chapter_transformer_green_blue_upgrades(),
			true,
		),
		_phase(
			&"phase_2", 130, [&"all"],
			0.30, 0.30, 0.25, 0.15, 0.0,
			16.0, 20.0, 256,
			1.05, 1.15,
			_chapter_transformer_green_blue_cyan_orange_upgrades(),
			true,
		),
		_phase(
			&"phase_3", 360, [&"all"],
			0.20, 0.20, 0.20, 0.20, 0.20,
			12.0, 16.0, 256,
			0.95, 1.05,
			_chapter_transformer_full_upgrades(),
			true,
		),
		_phase(
			&"phase_4", 650, [&"all"],
			0.15, 0.20, 0.20, 0.20, 0.25,
			8.0, 12.0, 256,
			0.85, 0.95,
			_chapter_transformer_full_upgrades(),
			true,
		),
	]
	return level


static func marked_ground() -> LevelDefinition:
	return four_districts()


static func split_demand() -> LevelDefinition:
	return patchwork()


static func zoned_grid() -> LevelDefinition:
	return island_planner()


static func first_steps() -> LevelDefinition:
	return converter_ring()


static func tier_bridge() -> LevelDefinition:
	return five_demands()


static func full_spectrum() -> LevelDefinition:
	return open_grid()


static func get_by_id(level_id: StringName) -> LevelDefinition:
	match level_id:
		&"first_connection":
			return first_connection()
		&"separate_supplies", &"shared_load":
			return separate_supplies()
		&"growing_grid", &"across_the_divide":
			return growing_grid()
		&"two_banks":
			return two_banks()
		&"uneven_shores":
			return uneven_shores()
		&"three_regions":
			return three_regions()
		&"four_districts", &"marked_ground":
			return four_districts()
		&"patchwork", &"split_demand":
			return patchwork()
		&"island_planner", &"zoned_grid":
			return island_planner()
		&"converter_ring", &"first_steps":
			return converter_ring()
		&"five_demands", &"tier_bridge":
			return five_demands()
		&"open_grid", &"full_spectrum":
			return open_grid()
		_:
			for level in all_levels():
				if level.level_id == level_id:
					return level
			return null


static func get_playable_level_by_number(level_number: int) -> LevelDefinition:
	for level in all_levels():
		if level.is_playable and level.level_number == level_number:
			return level
	return null


static func all_levels() -> Array[LevelDefinition]:
	return [
		first_connection(),
		separate_supplies(),
		growing_grid(),
		two_banks(),
		uneven_shores(),
		three_regions(),
		four_districts(),
		patchwork(),
		island_planner(),
		converter_ring(),
		five_demands(),
		open_grid(),
	]


static func _apply_menu_metadata(
	level: LevelDefinition,
	chapter: String,
	mechanic: String,
	menu_desc: String,
) -> void:
	level.chapter_title = chapter
	level.mechanic_label = mechanic
	level.menu_description = menu_desc


static func _universal_generator(x: int, y: int) -> StartingEntityPlacement:
	var entity := StartingEntityPlacementScript.new()
	entity.entity_type = StartingEntityPlacementScript.EntityType.GENERATOR
	entity.is_universal = true
	entity.cell_x = x
	entity.cell_y = y
	return entity


static func _dedicated_generator(tier: int, x: int, y: int) -> StartingEntityPlacement:
	var entity := StartingEntityPlacementScript.new()
	entity.entity_type = StartingEntityPlacementScript.EntityType.GENERATOR
	entity.tier = tier
	entity.is_universal = false
	entity.cell_x = x
	entity.cell_y = y
	return entity


static func _starting_sink(
	tier: int,
	x: int,
	y: int,
	first_deadline: float,
	demand_delay: float = 0.0,
) -> StartingEntityPlacement:
	var entity := StartingEntityPlacementScript.new()
	entity.entity_type = StartingEntityPlacementScript.EntityType.SINK
	entity.tier = tier
	entity.cell_x = x
	entity.cell_y = y
	entity.initial_powered_duration = 0.0
	entity.initial_request_deadline = first_deadline
	entity.initial_demand_delay = demand_delay
	return entity


static func _sink(tier: int, x: int, y: int, grace: float = 15.0) -> StartingEntityPlacement:
	var entity := StartingEntityPlacementScript.new()
	entity.entity_type = StartingEntityPlacementScript.EntityType.SINK
	entity.tier = tier
	entity.cell_x = x
	entity.cell_y = y
	entity.initial_powered_duration = grace
	return entity


static func _phase(
	phase_id: StringName,
	begins_at: int,
	zones: Array[StringName],
	t1: float, t2: float, t3: float, t4: float, t5: float,
	spawn_min: float,
	spawn_max: float,
	max_sinks: int,
	powered_mult: float,
	deadline_mult: float,
	upgrades: Array[StringName],
	continuous_spawning: bool = false,
) -> LevelPhaseDefinition:
	var phase := LevelPhaseDefinitionScript.new()
	phase.phase_id = phase_id
	phase.begins_at_power_delivered = begins_at
	phase.active_zone_ids = zones.duplicate()
	phase.tier_1_weight = t1
	phase.tier_2_weight = t2
	phase.tier_3_weight = t3
	phase.tier_4_weight = t4
	phase.tier_5_weight = t5
	phase.sink_spawn_interval = spawn_min
	phase.sink_spawn_interval_max = spawn_max
	phase.maximum_active_sinks = max_sinks
	phase.continuous_sink_spawning = continuous_spawning
	phase.powered_duration_multiplier = powered_mult
	phase.request_deadline_multiplier = deadline_mult
	phase.allowed_upgrade_ids = upgrades.duplicate()
	return phase


static func _level1_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_duration_t1",
		&"minor_demolish_token",
		&"major_generator_t1",
	]


static func _level2_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_packet_speed_t2",
		&"minor_tier_duration_t1",
		&"minor_tier_duration_t2",
		&"minor_demolish_token",
		&"major_generator_t1",
		&"major_generator_t2",
	]


static func _level3_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_packet_speed_t2",
		&"minor_tier_duration_t1",
		&"minor_tier_duration_t2",
		&"minor_demolish_token",
		&"major_generator_t1",
		&"major_generator_t2",
		&"super_global_production_speed",
		&"super_global_packet_speed",
		&"super_universal_generator",
	]


static func _chapter_green_blue_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_packet_speed_t2",
		&"minor_tier_duration_t1",
		&"minor_tier_duration_t2",
		&"minor_demolish_token",
		&"minor_power_line_bundle",
		&"major_generator_t1",
		&"major_generator_t2",
		&"super_global_production_speed",
		&"super_global_packet_speed",
		&"super_universal_generator",
	]


static func _chapter_green_blue_cyan_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_packet_speed_t2",
		&"minor_tier_packet_speed_t3",
		&"minor_tier_duration_t1",
		&"minor_tier_duration_t2",
		&"minor_tier_duration_t3",
		&"minor_demolish_token",
		&"minor_power_line_bundle",
		&"major_generator_t1",
		&"major_generator_t2",
		&"major_generator_t3",
		&"super_global_production_speed",
		&"super_global_packet_speed",
		&"super_universal_generator",
	]


static func _chapter_zoning_four_tier_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_packet_speed_t2",
		&"minor_tier_packet_speed_t3",
		&"minor_tier_packet_speed_t4",
		&"minor_tier_duration_t1",
		&"minor_tier_duration_t2",
		&"minor_tier_duration_t3",
		&"minor_tier_duration_t4",
		&"minor_demolish_token",
		&"minor_power_line_bundle",
		&"major_generator_t1",
		&"major_generator_t2",
		&"major_generator_t3",
		&"major_generator_t4",
		&"super_global_production_speed",
		&"super_global_packet_speed",
		&"super_universal_generator",
	]


static func _chapter_zoning_green_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_duration_t1",
		&"minor_demolish_token",
		&"major_zone_t1",
		&"major_generator_t1",
		&"super_global_production_speed",
		&"super_global_packet_speed",
		&"super_universal_generator",
	]


static func _chapter_zoning_green_blue_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_packet_speed_t2",
		&"minor_tier_duration_t1",
		&"minor_tier_duration_t2",
		&"minor_demolish_token",
		&"major_zone_t1",
		&"major_zone_t2",
		&"major_generator_t1",
		&"major_generator_t2",
		&"super_global_production_speed",
		&"super_global_packet_speed",
		&"super_universal_generator",
	]


static func _chapter_zoning_green_blue_cyan_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_packet_speed_t2",
		&"minor_tier_packet_speed_t3",
		&"minor_tier_duration_t1",
		&"minor_tier_duration_t2",
		&"minor_tier_duration_t3",
		&"minor_demolish_token",
		&"major_zone_t1",
		&"major_zone_t2",
		&"major_zone_t3",
		&"major_generator_t1",
		&"major_generator_t2",
		&"major_generator_t3",
		&"super_global_production_speed",
		&"super_global_packet_speed",
		&"super_universal_generator",
	]


static func _chapter_transformer_green_blue_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_packet_speed_t2",
		&"minor_tier_duration_t1",
		&"minor_tier_duration_t2",
		&"minor_demolish_token",
		&"major_transformer_pair",
		&"major_generator_t1",
		&"major_generator_t2",
		&"super_global_production_speed",
		&"super_global_packet_speed",
		&"super_universal_generator",
	]


static func _chapter_transformer_green_blue_cyan_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_packet_speed_t2",
		&"minor_tier_packet_speed_t3",
		&"minor_tier_duration_t1",
		&"minor_tier_duration_t2",
		&"minor_tier_duration_t3",
		&"minor_demolish_token",
		&"major_transformer_pair",
		&"major_generator_t1",
		&"major_generator_t2",
		&"major_generator_t3",
		&"super_global_production_speed",
		&"super_global_packet_speed",
		&"super_universal_generator",
	]


static func _chapter_transformer_green_blue_cyan_orange_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_packet_speed_t2",
		&"minor_tier_packet_speed_t3",
		&"minor_tier_packet_speed_t4",
		&"minor_tier_duration_t1",
		&"minor_tier_duration_t2",
		&"minor_tier_duration_t3",
		&"minor_tier_duration_t4",
		&"minor_demolish_token",
		&"minor_power_line_bundle",
		&"major_transformer_pair",
		&"major_generator_t1",
		&"major_generator_t2",
		&"major_generator_t3",
		&"major_generator_t4",
		&"super_global_production_speed",
		&"super_global_packet_speed",
		&"super_universal_generator",
	]


static func _chapter_transformer_full_upgrades() -> Array[StringName]:
	return [
		&"minor_standard_wire_bundle",
		&"minor_tier_packet_speed_t1",
		&"minor_tier_packet_speed_t2",
		&"minor_tier_packet_speed_t3",
		&"minor_tier_packet_speed_t4",
		&"minor_tier_packet_speed_t5",
		&"minor_tier_duration_t1",
		&"minor_tier_duration_t2",
		&"minor_tier_duration_t3",
		&"minor_tier_duration_t4",
		&"minor_tier_duration_t5",
		&"minor_demolish_token",
		&"minor_power_line_bundle",
		&"major_transformer_pair",
		&"major_generator_t1",
		&"major_generator_t2",
		&"major_generator_t3",
		&"major_generator_t4",
		&"major_generator_t5",
		&"super_global_production_speed",
		&"super_global_packet_speed",
		&"super_universal_generator",
	]
