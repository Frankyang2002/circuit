extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const MapDefinition = preload("res://scripts/map/map_definition.gd")
const MapCellRules = preload("res://scripts/map/map_cell_rules.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const TutorialCatalog = preload("res://scripts/tutorial/tutorial_catalog.gd")
const TutorialDefinition = preload("res://scripts/tutorial/tutorial_definition.gd")
const GameSettings = preload("res://scripts/settings/game_settings.gd")
const RunConfig = preload("res://scripts/run/run_config.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_rule_tests()
	_run_placement_tests()
	_run_wire_and_sink_tests()
	_run_level5_tests()
	_run_tutorial_tests()
	_runner.summary("Generator-free zone tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _map_runtime():
	var tree := Engine.get_main_loop()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("/root/MapRuntime")


func _require_map_runtime():
	var map_runtime = _map_runtime()
	if map_runtime == null:
		_runner.assert_true(false, "MapRuntime autoload unavailable")
		return null
	return map_runtime


func _make_test_map(gfz_cells: Array[Vector2i]) -> MapDefinition:
	var map := MapPresets.small_open()
	map.generator_free_zone_cells = gfz_cells.duplicate()
	return map


func _run_rule_tests() -> void:
	_runner.run_case("blocks_infrastructure_on_gfz_cell", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		var map := _make_test_map([Vector2i(1, 0)])
		map_runtime.load_map(map)
		_runner.assert_true(map_runtime.blocks_infrastructure(Vector2i(1, 0)), "GFZ1 blocks infrastructure")
		_runner.assert_false(map_runtime.blocks_entity(Vector2i(1, 0)), "GFZ1 does not block entities")
		_runner.assert_false(map_runtime.blocks_wire(Vector2i(1, 0)), "GFZ1 allows wires")
		_runner.assert_false(map_runtime.blocks_sink_spawn(Vector2i(1, 0)), "GFZ1 allows sinks")
		map_runtime.clear()
	)

	_runner.run_case("outside_gfz_allows_infrastructure", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		var map := _make_test_map([Vector2i(1, 0)])
		map_runtime.load_map(map)
		_runner.assert_false(map_runtime.blocks_infrastructure(Vector2i(2, 0)), "GFZ2 adjacent open")
		map_runtime.clear()
	)

	_runner.run_case("map_definition_merges_rules", func() -> void:
		var map := _make_test_map([Vector2i(0, 0)])
		var rules := map.get_cell_rules_at(Vector2i(0, 0))
		_runner.assert_not_null(rules, "GFZ3 rules exist")
		_runner.assert_true(rules.blocks_infrastructure, "GFZ3 infrastructure flag")
		_runner.assert_false(rules.blocks_entities, "GFZ3 entities allowed")
	)


func _run_placement_tests() -> void:
	_runner.run_case("generator_rejected_on_gfz", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		var map := _make_test_map([Vector2i(1, 0)])
		map_runtime.load_map(map)
		var sim := _building_sim(Vector3i(1, 0, 0))
		_runner.assert_false(
			sim.upgrade_service.can_apply_inventory_to_cell("generator_t1", Vector3i(1, 0, 0)),
			"GFZ4 generator rejected",
		)
		map_runtime.clear()
	)

	_runner.run_case("transformer_rejected_on_gfz", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		var map := _make_test_map([Vector2i(1, 0)])
		map_runtime.load_map(map)
		var sim := _building_sim(Vector3i(1, 0, 0))
		_runner.assert_false(
			sim.upgrade_service.can_apply_inventory_to_cell("transformer_up", Vector3i(1, 0, 0)),
			"GFZ5 transformer rejected",
		)
		map_runtime.clear()
	)

	_runner.run_case("generator_allowed_outside_gfz", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		var map := _make_test_map([Vector2i(1, 0)])
		map_runtime.load_map(map)
		var sim := _building_sim(Vector3i(2, 0, 0))
		_runner.assert_true(
			sim.upgrade_service.can_apply_inventory_to_cell("generator_t1", Vector3i(2, 0, 0)),
			"GFZ6 generator outside",
		)
		map_runtime.clear()
	)

	_runner.run_case("transformer_allowed_outside_gfz", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		var map := _make_test_map([Vector2i(1, 0)])
		map_runtime.load_map(map)
		var sim := _building_sim(Vector3i(2, 0, 0))
		_runner.assert_true(
			sim.upgrade_service.can_apply_inventory_to_cell("transformer_up", Vector3i(2, 0, 0)),
			"GFZ7 transformer outside",
		)
		map_runtime.clear()
	)


func _run_wire_and_sink_tests() -> void:
	_runner.run_case("wire_may_cross_gfz", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		var map := _make_test_map([Vector2i(1, 0)])
		map_runtime.load_map(map)
		_runner.assert_false(map_runtime.blocks_wire(Vector2i(1, 0)), "GFZ8 wire crosses GFZ")
		_runner.assert_false(map_runtime.path_blocked_by_wires([
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(2, 0, 0),
		]), "GFZ8 wire path through GFZ")
		map_runtime.clear()
	)

	_runner.run_case("sink_spawn_allowed_on_gfz", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		var map := _make_test_map([Vector2i(1, 0)])
		map_runtime.load_map(map)
		_runner.assert_false(
			map_runtime.blocks_sink_spawn(Vector2i(1, 0)),
			"GFZ9 sink spawn allowed",
		)
		map_runtime.clear()
	)


func _run_level5_tests() -> void:
	_runner.run_case("level5_contains_gfz_data", func() -> void:
		var map = MapPresets.uneven_shores()
		_runner.assert_true(map.generator_free_zone_cells.size() >= 10, "GFZ10 level5 has GFZ strip")
		for cell in map.generator_free_zone_cells:
			_runner.assert_false(map.is_water_cell(cell), "GFZ10 cell on land %s" % str(cell))
		var level = LevelPresets.uneven_shores()
		var validation := LevelValidator.validate(level)
		_runner.assert_true(validation.get("ok", false), "GFZ10 level5 still valid")
	)


func _run_tutorial_tests() -> void:
	_runner.run_case("tutorial_catalog_and_level_mapping", func() -> void:
		var def = TutorialCatalog.get_definition(TutorialCatalog.ID_GENERATOR_FREE_ZONE)
		_runner.assert_not_null(def, "GFZ11 tutorial def")
		_runner.assert_eq(def.demo_type, TutorialDefinition.DemoType.GENERATOR_FREE_ZONE, "GFZ11 demo type")
		_runner.assert_true(def.description.contains("striped yellow"), "GFZ11 description")
		_runner.assert_eq(
			TutorialCatalog.tutorials_for_level(&"uneven_shores"),
			[TutorialCatalog.ID_GENERATOR_FREE_ZONE],
			"GFZ11 level5 tutorial",
		)
	)

	_runner.run_case("tutorial_seen_persistence", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.get_settings()
		settings.clear_seen_tutorial(TutorialCatalog.ID_GENERATOR_FREE_ZONE)
		_runner.assert_false(
			settings.has_seen_tutorial(TutorialCatalog.ID_GENERATOR_FREE_ZONE),
			"GFZ12 unseen initially",
		)
		settings.mark_tutorial_seen(TutorialCatalog.ID_GENERATOR_FREE_ZONE)
		settings.save()
		_runner.assert_true(
			settings.has_seen_tutorial(TutorialCatalog.ID_GENERATOR_FREE_ZONE),
			"GFZ12 marked seen",
		)
		GameSettings.reset_cache()
		var reloaded = GameSettings.get_settings()
		_runner.assert_true(
			reloaded.has_seen_tutorial(TutorialCatalog.ID_GENERATOR_FREE_ZONE),
			"GFZ12 persists in settings",
		)
		reloaded.clear_seen_tutorial(TutorialCatalog.ID_GENERATOR_FREE_ZONE)
		GameSettings.reset_cache()
	)


func _building_sim(cell: Vector3i) -> Dictionary:
	var upgrade_service = load("res://scripts/upgrades/upgrade_service.gd").new()
	var building_placement = load("res://scripts/sim/building_placement_service.gd").new()
	var graph = load("res://scripts/sim/graph/grid_graph.gd").new()
	var test_grid = _BuildingTestGrid.new()
	test_grid.seed_cell(cell, false)
	var sim := {
		"graph": graph,
		"run_director": {"config": RunConfig.new()},
		"test_grid_manager": test_grid,
		"binding": null,
	}
	upgrade_service.configure(sim)
	upgrade_service.inventory.generator_tokens_by_tier[1] = 1
	upgrade_service.inventory.generic_step_up_tokens = 1
	sim.upgrade_service = upgrade_service
	building_placement.configure(sim)
	sim.building_placement = building_placement
	return sim


class _BuildingTestGrid:
	var grid: Dictionary = {}

	func seed_cell(cell: Vector3i, occupied: bool) -> void:
		grid[cell] = {} if occupied else null
		for x in range(-5, 6):
			for y in range(-3, 4):
				var base := Vector3i(x, y, 0)
				if not grid.has(base):
					grid[base] = null

	func is_base_cell_in_bounds(_cell: Vector3i) -> bool:
		return true

	func get_infrastructure(cell: Vector3i):
		return grid.get(cell)

	func add_entity(cell: Vector3i, entity) -> void:
		grid[cell] = entity
