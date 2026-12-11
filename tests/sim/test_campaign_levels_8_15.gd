extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelSelectLogic = preload("res://scripts/menu/level_select_logic.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const MapTerrainValidator = preload("res://scripts/map/map_terrain_validator.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const RunConfigValidator = preload("res://scripts/run/run_config_validator.gd")
const StartingEntityPlacementScript = preload("res://scripts/map/starting_entity_placement.gd")
const TransformerRules = preload("res://scripts/sim/transformer/transformer_rules.gd")
const PathInterpolator = preload("res://scripts/sim/packet/path_interpolator.gd")
const GridGraphEdge = preload("res://scripts/sim/graph/grid_graph_edge.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_level8_tests()
	_run_level9_tests()
	_run_level10_tests()
	_run_river_level_tests()
	_run_shared_tests()
	_runner.summary("Campaign levels 8-15 tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_level8_tests() -> void:
	_runner.run_case("level8_four_districts_campaign_slot", func() -> void:
		var level = LevelPresets.four_districts()
		_runner.assert_eq(level.level_number, 8, "CL815 L8 number")
		_runner.assert_eq(level.display_name, "Four Districts", "CL815 L8 name")
		_runner.assert_eq(level.map_definition.sink_spawn_zones.size(), 4, "CL815 L8 districts")
		_runner.assert_eq(level.starting_entities.size(), 4, "CL815 L8 four starting gens")
		_runner.assert_false(level.objective_hint.contains("Place a generator in each"), "CL815 L8 no place-token hint")
		_runner.assert_true(level.objective_hint.contains("starting generators"), "CL815 L8 routes existing gens")
	)


func _run_level9_tests() -> void:
	_runner.run_case("level9_islands_are_asymmetric_archipelago", func() -> void:
		var map = MapPresets.island_planner()
		_runner.assert_eq(map.sink_spawn_zones.size(), 11, "CL815 L9 eleven islands")
		var sizes: Dictionary = {}
		for zone in map.sink_spawn_zones:
			sizes[zone.cells.size()] = true
			_runner.assert_true(zone.cells.size() >= 12, "CL815 L9 %s too small" % String(zone.zone_id))
		_runner.assert_true(sizes.size() >= 4, "CL815 L9 mixed footprints")
	)

	_runner.run_case("level9_river_gaps_are_uneven", func() -> void:
		var map = MapPresets.island_planner()
		var hub_grove := _min_horizontal_gap(_zone_cells(map, &"grove"), _zone_cells(map, &"hub"))
		var hub_spit := _min_horizontal_gap(_zone_cells(map, &"hub"), _zone_cells(map, &"spit"))
		_runner.assert_eq(hub_grove, 2, "CL815 L9 hub-grove short gap")
		_runner.assert_eq(hub_spit, 4, "CL815 L9 hub-spit long gap")
		_runner.assert_true(hub_spit > hub_grove, "CL815 L9 uneven gaps")
	)

	_runner.run_case("level9_crossings_within_power_line_range", func() -> void:
		var map = MapPresets.island_planner()
		var hub := _zone_cells(map, &"hub")
		var spit := _zone_cells(map, &"spit")
		var distance := 999.0
		for from_cell in hub:
			for to_cell in spit:
				distance = minf(
					distance,
					PathInterpolator.edge_length_cells(
						[Vector3i(from_cell.x, from_cell.y, 0), Vector3i(to_cell.x, to_cell.y, 0)],
						GridGraphEdge.WireType.POWER_LINE,
					),
				)
		_runner.assert_true(distance <= 5.0, "CL815 L9 long crossing %f" % distance)
	)


func _run_level10_tests() -> void:
	_runner.run_case("level10_land_gaps_not_fixed_transformers", func() -> void:
		var level = LevelPresets.converter_ring()
		var gate_cells: Array[Vector2i] = [
			Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 0), Vector2i(-2, 0),
		]
		var tx_count := 0
		for entity in level.starting_entities:
			if entity == null:
				continue
			if entity.entity_type != StartingEntityPlacementScript.EntityType.TRANSFORMER:
				continue
			tx_count += 1
		_runner.assert_eq(tx_count, 0, "CL815 L10 no starting transformers")
		var map = level.map_definition
		for cell in gate_cells:
			_runner.assert_false(map.is_water_cell(cell), "CL815 L10 land gap %s" % str(cell))
		_runner.assert_false(level.description.contains("Fixed step-up"), "CL815 L10 copy has no fixed gates")
		_runner.assert_false(level.objective_hint.contains("ring gates"), "CL815 L10 hint has no ring gates")
	)

	_runner.run_case("level10_inner_green_zone", func() -> void:
		var map = MapPresets.converter_ring()
		for x in range(-1, 2):
			for y in range(-1, 2):
				var cell := Vector2i(x, y)
				if cell in [Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 0), Vector2i(-2, 0)]:
					continue
				var tier := _tier_at(map, cell)
				if tier >= 0:
					_runner.assert_eq(tier, 1, "CL815 L10 inner green %s" % str(cell))
	)

	_runner.run_case("level10_transformer_inventory", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.converter_ring())
		_runner.assert_eq(config.starting_step_up_transformer_tokens, 2, "CL815 L10 two step-up")
		_runner.assert_eq(config.starting_step_down_transformer_tokens, 2, "CL815 L10 two step-down")
		_runner.assert_eq(config.starting_transformers.size(), 0, "CL815 L10 no fixed transformers")
	)


func _run_river_level_tests() -> void:
	_runner.run_case("level12_cascade_rings", func() -> void:
		var map = MapPresets.river_delta()
		_runner.assert_true(map.river_cells.size() >= 20, "CL815 L12 ring cells")
		var terrain := MapTerrainValidator.validate(map)
		_runner.assert_true(terrain.get("ok", false), "CL815 L12 terrain")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(0, 0)), 1, "CL815 L12 core green")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(6, 6)), 4, "CL815 L12 middle corner orange")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(10, 0)), 4, "CL815 L12 outer side orange")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(11, 11)), 5, "CL815 L12 outer corner red")
	)

	_runner.run_case("level13_twin_parallel_rivers", func() -> void:
		var map = MapPresets.twin_rivers()
		var left_count := 0
		var right_count := 0
		for cell in map.river_cells:
			if cell.x == -2:
				left_count += 1
			if cell.x == 2:
				right_count += 1
		_runner.assert_true(left_count >= 5, "CL815 L13 left river")
		_runner.assert_true(right_count >= 5, "CL815 L13 right river")
	)

	_runner.run_case("level14_crossflow_regions", func() -> void:
		var map = MapPresets.concentric_moats()
		_runner.assert_eq(map.display_name, "Crossflow", "CL815 L14 name")
		_runner.assert_true(map.sink_spawn_zones.size() >= 4, "CL815 L14 regions")
		var ids: Dictionary = {}
		for zone in map.sink_spawn_zones:
			ids[zone.zone_id] = zone.cells.size()
		_runner.assert_true(int(ids.get(&"north_west", 0)) > 0, "CL815 L14 NW")
		_runner.assert_true(int(ids.get(&"south_east", 0)) > 0, "CL815 L14 SE")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(6, 6)), 1, "CL815 L14 SE green")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(-6, 6)), 2, "CL815 L14 SW blue")
	)

	_runner.run_case("level13_15_challenge_chapter", func() -> void:
		for level_id in [&"twin_rivers", &"concentric_moats", &"river_labyrinth"]:
			var level = LevelPresets.get_by_id(level_id)
			_runner.assert_not_null(level, "CL815 challenge level %s" % String(level_id))
			_runner.assert_eq(level.chapter_title, "Challenge", "CL815 chapter %s" % String(level_id))
			_runner.assert_eq(
				LevelSelectLogic.get_chapter_number(level.level_number),
				5,
				"CL815 chapter number %s" % String(level_id),
			)
	)

	_runner.run_case("level15_spiral_grid", func() -> void:
		var map = MapPresets.river_labyrinth()
		_runner.assert_eq(map.display_name, "Spiral Grid", "CL815 L15 name")
		_runner.assert_eq(map.grid_width, 27, "CL815 L15 square")
		_runner.assert_eq(map.grid_height, 27, "CL815 L15 square height")
		_runner.assert_true(map.river_cells.size() >= 80, "CL815 L15 spiral river")
		_runner.assert_true(map.visual_river_cells.size() > 0, "CL815 L15 visual continuation")
		var tiers_seen: Dictionary = {}
		var purple := 0
		for tier_cell in map.tier_zone_cells:
			if tier_cell == null:
				continue
			var tier: int = int(tier_cell.tier)
			tiers_seen[tier] = true
			if tier == EnergyTier.TRANSFORMER_ZONE_TIER:
				purple += 1
		for tier in [1, 2, 3, 4, 5]:
			_runner.assert_true(tiers_seen.has(tier), "CL815 L15 tier %d pocket" % tier)
		_runner.assert_eq(purple, 0, "CL815 L15 no authored purple")
		_runner.assert_false(tiers_seen.has(EnergyTier.TRANSFORMER_ZONE_TIER), "CL815 L15 no transformer-zone enum")
		_runner.assert_eq(_land_tier_in_blob(map, Vector2i(1, -6), 1), 4, "CL815 L15 former purple is orange")
		_runner.assert_eq(_land_tier_in_blob(map, Vector2i(-6, 3), 1), 4, "CL815 L15 west pocket orange")
		_runner.assert_eq(_land_tier_in_blob(map, Vector2i(7, -2), 1), 4, "CL815 L15 east pocket orange")
		_runner.assert_true(map.sink_spawn_zones.size() >= 4, "CL815 L15 spiral districts")
		var jumps := _count_spiral_power_line_jumps(map)
		_runner.assert_true(jumps >= 4, "CL815 L15 some power-line jumps %d" % jumps)
		_runner.assert_true(jumps < 80, "CL815 L15 jumps are limited %d" % jumps)
	)

	_runner.run_case("level15_starting_generation_is_distributed", func() -> void:
		var level = LevelPresets.river_labyrinth()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(level.display_name, "Spiral Grid", "CL815 L15 level name")
		_runner.assert_eq(config.starting_power_line_count, 8, "CL815 L15 power lines")
		_runner.assert_eq(config.starting_generator_tokens_t5, 1, "CL815 L15 red token")
		var gen_cells: Array[Vector2i] = []
		var tiers: Dictionary = {}
		var universal := 0
		var transformers := 0
		for entity in level.starting_entities:
			if entity == null:
				continue
			if entity.entity_type == StartingEntityPlacementScript.EntityType.GENERATOR:
				var cell := Vector2i(entity.cell_x, entity.cell_y)
				gen_cells.append(cell)
				if bool(entity.is_universal):
					universal += 1
				else:
					tiers[int(entity.tier)] = true
			elif entity.entity_type == StartingEntityPlacementScript.EntityType.TRANSFORMER:
				transformers += 1
		_runner.assert_eq(universal, 0, "CL815 L15 no starting universal")
		_runner.assert_eq(level.starting_universal_generator_tokens, 0, "CL815 L15 no universal tokens")
		for tier in [1, 2, 3, 4]:
			_runner.assert_true(tiers.has(tier), "CL815 L15 starting T%d" % tier)
		_runner.assert_true(transformers >= 2, "CL815 L15 starting transformers")
		_runner.assert_eq(gen_cells.size(), 4, "CL815 L15 four dedicated gens")
		_runner.assert_eq(config.starting_generators.size(), 4, "CL815 L15 config gens")
		_runner.assert_eq(config.starting_transformers.size(), 2, "CL815 L15 two starting transformers")
		_runner.assert_eq(config.starting_sinks.size(), 3, "CL815 L15 three delayed sinks")
		var spread := 0
		for i in range(gen_cells.size()):
			for j in range(i + 1, gen_cells.size()):
				spread = maxi(spread, absi(gen_cells[i].x - gen_cells[j].x) + absi(gen_cells[i].y - gen_cells[j].y))
		_runner.assert_true(spread >= 6, "CL815 L15 gens spread around spiral")
	)

	_runner.run_case("level15_starting_entities_on_valid_land", func() -> void:
		var level = LevelPresets.river_labyrinth()
		var map = level.map_definition
		var occupied: Dictionary = {}
		var delayed_sinks := 0
		for entity in level.starting_entities:
			if entity == null:
				continue
			var cell := Vector2i(entity.cell_x, entity.cell_y)
			var key := "%d,%d" % [cell.x, cell.y]
			_runner.assert_false(occupied.has(key), "CL815 L15 overlap %s" % key)
			occupied[key] = true
			_runner.assert_false(map.is_water_cell(cell), "CL815 L15 land %s" % key)
			_runner.assert_true(
				MapTerrainValidator.validate_starting_entity(map, cell).get("ok", false),
				"CL815 L15 playable %s" % key,
			)
			if entity.entity_type == StartingEntityPlacementScript.EntityType.SINK:
				if entity.initial_demand_delay > 0.0:
					delayed_sinks += 1
		_runner.assert_eq(delayed_sinks, 2, "CL815 L15 two delayed sinks plus one immediate")
		var validation := LevelValidator.validate(level)
		_runner.assert_true(validation.get("ok", false), "CL815 L15 entities validate: %s" % validation.get("reason", ""))
	)


func _run_shared_tests() -> void:
	var levels := [
		LevelPresets.colour_cycle(),
		LevelPresets.island_planner(),
		LevelPresets.converter_ring(),
		LevelPresets.river_delta(),
		LevelPresets.twin_rivers(),
		LevelPresets.concentric_moats(),
		LevelPresets.river_labyrinth(),
	]
	for level in levels:
		var label: String = String(level.level_id)
		_runner.run_case("validate_%s" % label, func() -> void:
			var validation := LevelValidator.validate(level)
			_runner.assert_true(validation.get("ok", false), "CL815 validate %s: %s" % [label, validation.get("reason", "")])
			var bootstrap := RunBootstrap.from_level(level)
			_runner.assert_true(bootstrap.validation_ok, "CL815 bootstrap %s" % label)
			var config := bootstrap.run_config
			var half_w: int = level.map_definition.grid_width / 2
			var half_h: int = level.map_definition.grid_height / 2
			var run_validation := RunConfigValidator.validate(config, half_w, half_h)
			_runner.assert_true(run_validation.get("ok", false), "CL815 run config %s" % label)
		)

	_runner.run_case("campaign_has_fifteen_levels", func() -> void:
		_runner.assert_eq(LevelPresets.all_levels().size(), 15, "CL815 fifteen levels")
	)

	_runner.run_case("level11_transformer_spine_role", func() -> void:
		var level = LevelPresets.five_demands()
		_runner.assert_eq(level.display_name, "Transformer Spine", "CL815 L11 spine")
		_runner.assert_eq(level.starting_entities.size(), 4, "CL815 L11 gens and sinks")
		_runner.assert_true(level.map_definition.generator_free_zone_cells.size() > 0, "CL815 L11 GFZ")
		_runner.assert_true(level.map_definition.is_generator_free_zone(Vector2i(7, 1)), "CL815 L11 east GFZ")
		_runner.assert_false(level.map_definition.is_generator_free_zone(Vector2i(-7, 2)), "CL815 L11 west not GFZ")
		_runner.assert_false(level.map_definition.is_water_cell(Vector2i(0, 0)), "CL815 L11 origin land")
	)


func _tier_at(map, cell: Vector2i) -> int:
	for tier_cell in map.tier_zone_cells:
		if tier_cell == null:
			continue
		if int(tier_cell.cell_x) == cell.x and int(tier_cell.cell_y) == cell.y:
			return int(tier_cell.tier)
	return -1


func _land_tier_in_blob(map, center: Vector2i, radius: int) -> int:
	for x in range(center.x - radius, center.x + radius + 1):
		for y in range(center.y - radius, center.y + radius + 1):
			if maxi(absi(x - center.x), absi(y - center.y)) > radius:
				continue
			var cell := Vector2i(x, y)
			if map.is_water_cell(cell):
				continue
			return map.get_zone_tier_at(cell)
	return map.get_zone_tier_at(center)


func _component_bounds(cells: Array) -> Dictionary:
	var min_x := 999
	var max_x := -999
	var min_y := 999
	var max_y := -999
	for cell in cells:
		var vec: Vector2i = cell if cell is Vector2i else Vector2i.ZERO
		min_x = mini(min_x, vec.x)
		max_x = maxi(max_x, vec.x)
		min_y = mini(min_y, vec.y)
		max_y = maxi(max_y, vec.y)
	return {"min_x": min_x, "max_x": max_x, "min_y": min_y, "max_y": max_y}


func _zone_cells(map, zone_id: StringName) -> Array:
	for zone in map.sink_spawn_zones:
		if zone != null and zone.zone_id == zone_id:
			return zone.cells
	return []


func _min_horizontal_gap(left_cells: Array, right_cells: Array) -> int:
	var max_left_x := -999
	for cell in left_cells:
		max_left_x = maxi(max_left_x, cell.x)
	var min_right_x := 999
	for cell in right_cells:
		min_right_x = mini(min_right_x, cell.x)
	return min_right_x - max_left_x - 1


func _eastmost_cell(cells: Array) -> Vector2i:
	var best: Vector2i = cells[0]
	for cell in cells:
		if cell.x > best.x:
			best = cell
	return best


func _westmost_cell(cells: Array) -> Vector2i:
	var best: Vector2i = cells[0]
	for cell in cells:
		if cell.x < best.x:
			best = cell
	return best


func _count_spiral_power_line_jumps(map) -> int:
	var rivers: Dictionary = {}
	for cell in map.river_cells:
		rivers[cell] = true
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	var jumps := 0
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var a := Vector2i(x, y)
			if rivers.has(a):
				continue
			for dx in range(0, 6):
				for dy in range(-5, 6):
					if dx == 0 and dy <= 0:
						continue
					var dist: float = sqrt(float(dx * dx + dy * dy))
					if dist < 3.2 or dist > 5.0:
						continue
					var b := Vector2i(x + dx, y + dy)
					if absi(b.x) > half_w or absi(b.y) > half_h:
						continue
					if rivers.has(b):
						continue
					var mid := Vector2i(x + dx / 2, y + dy / 2)
					if rivers.has(mid) and mid != a and mid != b:
						jumps += 1
	return jumps
