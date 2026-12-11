extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const MapPresetHelpers = preload("res://scripts/map/map_preset_helpers.gd")
const MapTerrainValidator = preload("res://scripts/map/map_terrain_validator.gd")
const TerrainTypeScript = preload("res://scripts/map/terrain_type.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const RunConfigValidator = preload("res://scripts/run/run_config_validator.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const PathInterpolator = preload("res://scripts/sim/packet/path_interpolator.gd")
const GridGraphEdge = preload("res://scripts/sim/graph/grid_graph_edge.gd")
const GraphNodeKind = preload("res://scripts/sim/graph/graph_node_kind.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const StartingEntityPlacementScript = preload("res://scripts/map/starting_entity_placement.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_level7_tests()
	_run_level8_tests()
	_run_level9_tests()
	_run_chapter_shared_tests()
	_runner.summary("Campaign levels 7-9 tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_level7_tests() -> void:
	_runner.run_case("level7_colour_cycle_map", func() -> void:
		var map = MapPresets.colour_cycle()
		_runner.assert_eq(map.grid_width, 25, "CL7 map width")
		_runner.assert_eq(map.grid_height, 25, "CL7 map height")
		_runner.assert_eq(map.starting_grid_half_extents, Vector2i(7, 7), "CL7 square start")
		_runner.assert_eq(map.sink_spawn_zones.size(), 3, "CL7 three wedges")
		_runner.assert_true(map.river_cells.size() > 20, "CL7 radiating rivers")
		_runner.assert_true(map.tier_zone_cells.size() > 0, "CL7 authored tier zones")
		var terrain := MapTerrainValidator.validate(map)
		_runner.assert_true(terrain.get("ok", false), "CL7 terrain valid")
	)

	_runner.run_case("level7_cyclic_generators_and_inventory", func() -> void:
		var level = LevelPresets.colour_cycle()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(config.starting_power_line_count, 3, "CL7 three power lines")
		_runner.assert_eq(config.starting_power_line_links.size(), 3, "CL7 three authored power-line links")
		_runner.assert_eq(level.starting_entities.size(), 6, "CL7 gens and sinks")
		_runner.assert_eq(level.chapter_title, "Zoning", "CL7 chapter")
		_runner.assert_eq(level.level_number, 7, "CL7 number")
		var map = level.map_definition
		var gens: Dictionary = {}
		var sink_zones: Dictionary = {}
		for entity in level.starting_entities:
			var cell := Vector2i(entity.cell_x, entity.cell_y)
			_runner.assert_false(map.is_water_cell(cell), "CL7 entity on land %s" % str(cell))
			if int(entity.entity_type) == 0:
				gens[MapPresetHelpers.wedge_index(cell)] = int(entity.tier)
			else:
				sink_zones[int(entity.tier)] = map.get_zone_tier_at(cell)
		_runner.assert_eq(int(gens.get(0, -1)), 2, "CL7 green wedge has blue gen")
		_runner.assert_eq(int(gens.get(1, -1)), 3, "CL7 blue wedge has cyan gen")
		_runner.assert_eq(int(gens.get(2, -1)), 1, "CL7 cyan wedge has green gen")
		_runner.assert_eq(int(sink_zones.get(1, -1)), 1, "CL7 green sink zone")
		_runner.assert_eq(int(sink_zones.get(2, -1)), 2, "CL7 blue sink zone")
		_runner.assert_eq(int(sink_zones.get(3, -1)), 3, "CL7 cyan sink zone")
	)

	_runner.run_case("level7_rivers_continue_through_visual_padding", func() -> void:
		var map = MapPresets.colour_cycle()
		_runner.assert_true(map.visual_river_cells.size() > 0, "CL7 visual rivers")
		var visual := MapPresetHelpers.cell_lookup(map.visual_river_cells)
		_runner.assert_true(visual.has(Vector2i(0, 13)), "CL7 +Y river continues past max edge")
		_runner.assert_true(map.get_zone_tier_at(Vector2i(4, 13)) > 0, "CL7 wedge colour continues in padding")
		_runner.assert_true(map.get_zone_tier_at(Vector2i(-4, 13)) > 0, "CL7 opposite wedge continues in padding")
		var terrain := MapTerrainValidator.validate(map)
		_runner.assert_true(terrain.get("ok", false), "CL7 terrain still valid with visual rivers")
	)

	_runner.run_case("level7_rivers_block_outer_crossings", func() -> void:
		var map = MapPresets.colour_cycle()
		var inner := _land_gap_across_vertical(map, 4)
		var outer := _land_gap_across_vertical(map, 11)
		_runner.assert_true(inner > 0.0 and inner <= 5.0, "CL7 inner crossing %s" % str(inner))
		_runner.assert_true(outer > 5.0, "CL7 outer crossing blocked %s" % str(outer))
		_runner.assert_true(outer > inner, "CL7 rivers widen outward")
	)

	_runner.run_case("level7_zone_tier_rewards_excluded", func() -> void:
		var level = LevelPresets.colour_cycle()
		for upgrade_id in level.phases[0].allowed_upgrade_ids:
			var id_text := String(upgrade_id)
			_runner.assert_false(id_text.contains("transformer"), "CL7 no transformers")
			_runner.assert_false(id_text.contains("zone"), "CL7 no zone token rewards")
			_runner.assert_false(id_text.contains("t4"), "CL7 no orange rewards")
			_runner.assert_false(id_text.contains("t5"), "CL7 no red rewards")
	)

	_runner.run_case("level7_starting_power_line_triangle", func() -> void:
		var level = LevelPresets.colour_cycle()
		var map = level.map_definition
		var occupied: Dictionary = {}
		for entity in level.starting_entities:
			occupied[Vector2i(entity.cell_x, entity.cell_y)] = true
		_runner.assert_eq(level.starting_power_line_links.size(), 3, "CL7 triangle has three directed links")
		var poles: Dictionary = {}
		for link in level.starting_power_line_links:
			var from_cell := Vector2i(link.x, link.y)
			var to_cell := Vector2i(link.z, link.w)
			_runner.assert_false(map.is_water_cell(from_cell), "CL7 pole land %s" % str(from_cell))
			_runner.assert_false(map.is_water_cell(to_cell), "CL7 pole land %s" % str(to_cell))
			_runner.assert_false(occupied.has(from_cell), "CL7 pole misses buildings %s" % str(from_cell))
			_runner.assert_false(occupied.has(to_cell), "CL7 pole misses buildings %s" % str(to_cell))
			var span: float = PathInterpolator.edge_length_cells(
				[Vector3i(from_cell.x, from_cell.y, 0), Vector3i(to_cell.x, to_cell.y, 0)],
				GridGraphEdge.WireType.POWER_LINE,
			)
			_runner.assert_true(span > 0.0 and span <= 5.0, "CL7 link in range %s" % str(span))
			poles[from_cell] = true
			poles[to_cell] = true
		_runner.assert_eq(poles.size(), 3, "CL7 exactly three pole cells")
		_runner.assert_true(poles.has(Vector2i(1, -2)), "CL7 authored top pole is (1, -2)")
		_runner.assert_true(poles.has(Vector2i(-2, 2)), "CL7 bottom-left pole")
		_runner.assert_true(poles.has(Vector2i(2, 2)), "CL7 bottom-right pole")
		_runner.assert_false(poles.has(Vector2i(0, -2)), "CL7 top pole is not silently moved to (0, -2)")
		_runner.assert_eq(level.starting_power_line_links[0], Vector4i(1, -2, 2, 2), "CL7 Top -> Bottom Right")
		_runner.assert_eq(level.starting_power_line_links[1], Vector4i(2, 2, -2, 2), "CL7 Bottom Right -> Bottom Left")
		_runner.assert_eq(level.starting_power_line_links[2], Vector4i(-2, 2, 1, -2), "CL7 Bottom Left -> Top")
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(
			config.starting_power_line_links,
			level.starting_power_line_links,
			"CL7 RunConfig keeps exact pole cells",
		)
		_runner.assert_true(
			MapPresets.colour_cycle().is_water_cell(Vector2i(1, -2)),
			"CL7 raw map still has river at (1, -2)",
		)
		_runner.assert_false(map.is_water_cell(Vector2i(1, -2)), "CL7 level map clears river only at the authored top pole")

		var sim = _spawn_level(level)
		_runner.assert_not_null(sim, "CL7 spawn sim")
		if sim == null:
			return
		if sim.upgrade_service != null:
			_runner.assert_eq(
				sim.upgrade_service.get_power_line_available(),
				3,
				"CL7 authored links do not consume inventory",
			)
		var tower_ids: Array[int] = []
		var tower_cells: Dictionary = {}
		for node_id in sim.graph.get_all_node_ids():
			var node = sim.graph.get_node(node_id)
			if node == null or node.get_kind() != GraphNodeKind.Kind.POWER_LINE_TOWER:
				continue
			tower_ids.append(node_id)
			tower_cells[node.get_anchor_cell()] = node_id
		_runner.assert_eq(tower_ids.size(), 3, "CL7 starts with three poles")
		_runner.assert_true(tower_cells.has(Vector3i(1, -2, 0)), "CL7 instantiated top pole grid cell")
		_runner.assert_true(tower_cells.has(Vector3i(-2, 2, 0)), "CL7 instantiated bottom-left pole")
		_runner.assert_true(tower_cells.has(Vector3i(2, 2, 0)), "CL7 instantiated bottom-right pole")
		_runner.assert_false(tower_cells.has(Vector3i(0, -2, 0)), "CL7 instantiated top pole is not (0, -2)")
		_assert_pole_world_matches_cell(Vector3i(1, -2, 0), "CL7 top")
		_assert_pole_world_matches_cell(Vector3i(-2, 2, 0), "CL7 bottom-left")
		_assert_pole_world_matches_cell(Vector3i(2, 2, 0), "CL7 bottom-right")

		var pl_count := 0
		for edge_id in sim.graph.get_all_edge_ids():
			var edge = sim.graph.get_edge(edge_id)
			if edge != null and edge.get_wire_type() == GridGraphEdge.WireType.POWER_LINE:
				pl_count += 1
		_runner.assert_eq(pl_count, 3, "CL7 three directed power-line edges")
		_runner.assert_true(_is_directed_tower_cycle(sim.graph, tower_ids), "CL7 poles form a directed 3-cycle")

		var top_id: int = int(tower_cells.get(Vector3i(1, -2, 0), -1))
		var bl_id: int = int(tower_cells.get(Vector3i(-2, 2, 0), -1))
		var path: Array[int] = sim.graph.find_path_node_ids(top_id, bl_id)
		_runner.assert_true(path.size() >= 3, "CL7 path through triangle terminates")
		_runner.assert_eq(path[0], top_id, "CL7 path starts at top")
		_runner.assert_eq(path[path.size() - 1], bl_id, "CL7 path ends at bottom-left")
		var seen: Dictionary = {}
		for node_id in path:
			_runner.assert_false(seen.has(node_id), "CL7 path has no repeated nodes")
			seen[node_id] = true

		if sim.has_method("reapply_infrastructure_zones"):
			sim.reapply_infrastructure_zones()
		var towers_after := 0
		for node_id in sim.graph.get_all_node_ids():
			var node = sim.graph.get_node(node_id)
			if node != null and node.get_kind() == GraphNodeKind.Kind.POWER_LINE_TOWER:
				towers_after += 1
		_runner.assert_eq(towers_after, 3, "CL7 triangle survives zone reapply")
		_teardown_sim(sim)
	)


func _run_level8_tests() -> void:
	_runner.run_case("level8_four_districts_map", func() -> void:
		var map = MapPresets.four_districts()
		_runner.assert_eq(map.grid_width, 23, "CL8 map width")
		_runner.assert_eq(map.grid_height, 19, "CL8 map height")
		_runner.assert_eq(map.sink_spawn_zones.size(), 4, "CL8 four districts")
		_runner.assert_true(map.tier_zone_cells.size() > 0, "CL8 authored tier zones")
		var terrain := MapTerrainValidator.validate(map)
		_runner.assert_true(terrain.get("ok", false), "CL8 terrain valid")
	)

	_runner.run_case("level8_starting_inventory", func() -> void:
		var level = LevelPresets.four_districts()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(level.level_number, 8, "CL8 number")
		_runner.assert_eq(config.starting_power_line_count, 4, "CL8 power lines")
		_runner.assert_eq(level.chapter_title, "Zoning", "CL8 chapter")
		_runner.assert_eq(config.star_1_score, 320, "CL8 star 1")
	)

	_runner.run_case("level8_no_transformers_or_red", func() -> void:
		var level = LevelPresets.four_districts()
		for upgrade_id in level.phases[0].allowed_upgrade_ids:
			var id_text := String(upgrade_id)
			_runner.assert_false(id_text.contains("transformer"), "CL8 no transformers")
			_runner.assert_false(id_text.contains("t5"), "CL8 no red rewards")
	)


func _run_level9_tests() -> void:
	_runner.run_case("level9_island_map", func() -> void:
		var map = MapPresets.island_planner()
		_runner.assert_eq(map.grid_width, 31, "CL9 map width")
		_runner.assert_eq(map.grid_height, 31, "CL9 map height")
		_runner.assert_eq(map.base_terrain, TerrainTypeScript.Type.RIVER, "CL9 water base")
		_runner.assert_eq(map.ground_cells.size(), 208, "CL9 island land cells")
		_runner.assert_true(map.is_water_cell(Vector2i(3, 0)), "CL9 water channels")
		_runner.assert_eq(map.sink_spawn_zones.size(), 11, "CL9 eleven islands")
		_runner.assert_false(map.spawn_requires_placed_zone, "CL9 authored zones")
		var terrain := MapTerrainValidator.validate(map)
		_runner.assert_true(terrain.get("ok", false), "CL9 terrain valid")
	)

	_runner.run_case("level9_starting_inventory", func() -> void:
		var level = LevelPresets.island_planner()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(config.starting_zone_tokens_t1, 0, "CL9 no zone tokens")
		_runner.assert_eq(config.starting_generator_tokens_t1, 0, "CL9 no green tokens")
		_runner.assert_eq(config.starting_generator_tokens_t2, 0, "CL9 no blue tokens")
		_runner.assert_eq(config.starting_generator_tokens_t3, 0, "CL9 no cyan tokens")
		_runner.assert_eq(config.starting_generator_tokens_t4, 0, "CL9 no orange tokens")
		_runner.assert_eq(config.starting_power_line_count, 10, "CL9 power lines")
		_runner.assert_false(config.spawn_requires_placed_zone, "CL9 no placed zone requirement")
		_runner.assert_eq(level.phases.size(), 4, "CL9 four phases")
		_runner.assert_eq(config.phases[1].progress_threshold, 70, "CL9 p2 progress")
	)

	_runner.run_case("level9_four_colour_generators", func() -> void:
		var level = LevelPresets.island_planner()
		_runner.assert_eq(level.starting_entities.size(), 6, "CL9 starting entities")
		var gens: Dictionary = {}
		for entity in level.starting_entities:
			if entity == null or entity.is_universal:
				continue
			if entity.entity_type != StartingEntityPlacementScript.EntityType.GENERATOR:
				continue
			gens[entity.tier] = Vector2i(entity.cell_x, entity.cell_y)
		_runner.assert_eq(gens.size(), 4, "CL9 four dedicated generators")
		_runner.assert_eq(gens.get(1, Vector2i.ZERO), Vector2i(0, 0), "CL9 green hub")
		_runner.assert_eq(gens.get(2, Vector2i.ZERO), Vector2i(2, 5), "CL9 blue shoal")
		_runner.assert_eq(gens.get(3, Vector2i.ZERO), Vector2i(-7, -3), "CL9 cyan grove")
		_runner.assert_eq(gens.get(4, Vector2i.ZERO), Vector2i(9, 2), "CL9 orange quay")
	)


func _run_chapter_shared_tests() -> void:
	for level in [LevelPresets.colour_cycle(), LevelPresets.four_districts(), LevelPresets.island_planner()]:
		var label: String = String(level.level_id)
		_runner.run_case("validate_%s" % label, func() -> void:
			var validation := LevelValidator.validate(level)
			_runner.assert_true(validation.get("ok", false), "CL79 validate %s: %s" % [label, str(validation)])
			var bootstrap := RunBootstrap.from_level(level)
			_runner.assert_true(bootstrap.validation_ok, "CL79 bootstrap %s" % label)
			var config := bootstrap.run_config
			var half_w: int = level.map_definition.grid_width / 2
			var half_h: int = level.map_definition.grid_height / 2
			var run_validation := RunConfigValidator.validate(config, half_w, half_h)
			_runner.assert_true(run_validation.get("ok", false), "CL79 run config %s" % label)
		)

	_runner.run_case("menu_order_levels_7_to_9", func() -> void:
		var levels := LevelPresets.all_levels()
		_runner.assert_eq(levels[6].display_name, "Colour Cycle", "CL79 menu 7")
		_runner.assert_eq(levels[7].display_name, "Four Districts", "CL79 menu 8")
		_runner.assert_eq(levels[8].display_name, "Island Planner", "CL79 menu 9")
		_runner.assert_eq(levels[6].level_number, 7, "CL79 colour cycle first in chapter")
		_runner.assert_eq(levels[7].level_number, 8, "CL79 four districts second")
		_runner.assert_true(levels[6].is_playable, "CL79 level 7 playable")
	)

	_runner.run_case("chapter_reward_pools_exclude_transformers", func() -> void:
		for level in [LevelPresets.colour_cycle(), LevelPresets.four_districts(), LevelPresets.island_planner()]:
			for phase in level.phases:
				for upgrade_id in phase.allowed_upgrade_ids:
					_runner.assert_false(
						String(upgrade_id).contains("transformer"),
						"CL79 no transformers %s" % upgrade_id,
					)
		)

	_runner.run_case("chapter_zoning_super_rules", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		for level in [LevelPresets.colour_cycle(), LevelPresets.four_districts(), LevelPresets.island_planner()]:
			var ids: Array[StringName] = level.phases[0].allowed_upgrade_ids
			_runner.assert_true(ids.has(&"super_universal_generator"), "CL79 super universal allowed")
			var universal = registry.get_definition("super_universal_generator")
			_runner.assert_eq(int(universal.reward_type), int(RewardType.Type.SUPER), "CL79 universal is super")
	)

	_runner.run_case("retired_patchwork_still_resolves", func() -> void:
		_runner.assert_eq(LevelPresets.get_by_id(&"patchwork").level_id, &"patchwork", "CL79 patchwork id")
		_runner.assert_true(MapPresets.get_by_id(&"patchwork") != null, "CL79 patchwork map")
	)


func _land_gap_across_vertical(map, along_y: int) -> float:
	var left := Vector2i.ZERO
	var right := Vector2i.ZERO
	var found_left := false
	var found_right := false
	for x in range(-12, 0):
		var cell := Vector2i(x, along_y)
		if map.is_water_cell(cell):
			continue
		left = cell
		found_left = true
	for x in range(1, 13):
		var cell := Vector2i(x, along_y)
		if map.is_water_cell(cell):
			continue
		right = cell
		found_right = true
		break
	if not found_left or not found_right:
		return -1.0
	return PathInterpolator.edge_length_cells(
		[Vector3i(left.x, left.y, 0), Vector3i(right.x, right.y, 0)],
		GridGraphEdge.WireType.POWER_LINE,
	)


func _is_directed_tower_cycle(graph, tower_ids: Array[int]) -> bool:
	if tower_ids.size() != 3:
		return false
	var tower_set: Dictionary = {}
	for tower_id in tower_ids:
		tower_set[tower_id] = true
	var current: int = tower_ids[0]
	var start: int = current
	var seen: Dictionary = {}
	for _i in range(3):
		var next_ids: Array[int] = []
		for edge_id in graph.get_outgoing_edge_ids(current):
			var edge = graph.get_edge(edge_id)
			if edge == null or edge.get_wire_type() != GridGraphEdge.WireType.POWER_LINE:
				continue
			var to_id: int = edge.get_to_node_id()
			if tower_set.has(to_id):
				next_ids.append(to_id)
		if next_ids.size() != 1:
			return false
		current = next_ids[0]
		if seen.has(current):
			return false
		seen[current] = true
	return current == start and seen.size() == 3


func _assert_pole_world_matches_cell(cell: Vector3i, label: String) -> void:
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		_runner.assert_true(false, "%s world check missing scene tree" % label)
		return
	var grid = tree.root.get_node_or_null("GridManager")
	_runner.assert_not_null(grid, "%s GridManager" % label)
	if grid == null:
		return
	var expected: Vector2 = grid.grid_to_world(cell)
	var marker = grid.get_infrastructure(cell)
	_runner.assert_not_null(marker, "%s marker at %s" % [label, str(cell)])
	if marker == null:
		return
	_runner.assert_eq(marker.global_position, expected, "%s world position matches grid cell" % label)


func _spawn_level(level):
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	_purge_existing_level_simulations(tree)
	var grid = tree.root.get_node_or_null("GridManager")
	if grid != null and grid.has_method("clear_infrastructure"):
		grid.clear_infrastructure(null)
	var sim = load("res://scripts/sim/level_simulation.gd").new()
	sim.autostart_run = false
	sim.process_mode = Node.PROCESS_MODE_DISABLED
	sim.name = "TestColourCycleSimulation"
	tree.root.add_child(sim)
	if sim.run_director == null:
		sim.queue_free()
		return null
	var bootstrap = RunBootstrap.from_level(level)
	if not bootstrap.validation_ok:
		_teardown_sim(sim)
		return null
	if not sim.run_director.start_from_bootstrap(bootstrap):
		_teardown_sim(sim)
		return null
	return sim


func _purge_existing_level_simulations(tree: SceneTree) -> void:
	var grid = tree.root.get_node_or_null("GridManager")
	if grid != null:
		if grid.has_method("clear_infrastructure"):
			grid.clear_infrastructure(null)
		if grid.has_method("register_level_simulation"):
			grid.register_level_simulation(null)
	var stale: Array[Node] = []
	for child in tree.root.get_children():
		var script: Script = child.get_script()
		if script != null and String(script.resource_path).ends_with("level_simulation.gd"):
			stale.append(child)
	for node in stale:
		node.get_parent().remove_child(node)
		node.free()


func _teardown_sim(sim) -> void:
	if sim == null:
		return
	var tree: SceneTree = RunTestContext.scene_tree
	var grid = tree.root.get_node_or_null("GridManager") if tree != null and tree.root != null else null
	if grid != null and grid.has_method("clear_infrastructure"):
		grid.clear_infrastructure(sim)
	if sim.get_parent() != null:
		sim.get_parent().remove_child(sim)
	sim.free()
