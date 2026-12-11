extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const PlacementFailureReason = preload("res://scripts/map/placement_failure_reason.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_unlock_tests()
	_runner.summary("Map unlock system tests")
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


func _grid_manager():
	var tree := Engine.get_main_loop()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("/root/GridManager")


func _load_growing_map() -> Dictionary:
	var map_runtime = _map_runtime()
	var grid = _grid_manager()
	if map_runtime == null or grid == null:
		return {}
	var map_def = MapPresets.growing_grid()
	grid.apply_map_definition(map_def)
	map_runtime.load_map(map_def)
	return {"map_runtime": map_runtime, "grid": grid, "map_def": map_def}


func _run_unlock_tests() -> void:
	_runner.run_case("unlock_system", func() -> void:
		var ctx = _load_growing_map()
		if ctx.is_empty():
			_runner.assert_true(false, "MU1 map unavailable")
			return
		var map_runtime = ctx.map_runtime
		var grid = ctx.grid
		var max_half: Vector2i = map_runtime.get_maximum_half_extents()
		var start_half: Vector2i = map_runtime.get_unlocked_half_extents()
		_runner.assert_eq(start_half, Vector2i(5, 3), "MU1 starting unlocked half extents")
		_runner.assert_true(map_runtime.is_cell_in_maximum_map(Vector2i(max_half.x, 0)), "MU2 max map exists")
		_runner.assert_false(map_runtime.is_cell_unlocked(Vector2i(max_half.x, 0)), "MU2 edge locked at start")
		var locked_cell := Vector2i(max_half.x, 0)
		_runner.assert_eq(
			map_runtime.placement_failure_for_cell(locked_cell),
			PlacementFailureReason.Reason.LOCKED_REGION,
			"MU4 locked cell rejects placement",
		)
		var grid_size_before: int = grid.grid.size()
		_runner.assert_true(map_runtime.unlock_next_region(1), "MU5 first unlock")
		_runner.assert_eq(grid.grid.size(), grid_size_before, "MU6 unlock does not create grid cells")
		var unlocked_edge := Vector2i(start_half.x + 1, 0)
		_runner.assert_true(map_runtime.is_cell_unlocked(unlocked_edge), "MU7 newly unlocked cell")
		_runner.assert_false(map_runtime.blocks_sink_spawn(unlocked_edge), "MU8 unlocked cell spawn candidate")
		while not map_runtime.is_maximum_area_unlocked():
			map_runtime.unlock_next_region(1)
		_runner.assert_eq(map_runtime.get_unlocked_half_extents(), max_half, "MU9 final unlock reaches max")
		_runner.assert_false(map_runtime.unlock_next_region(1), "MU10 no unlock beyond max")
		map_runtime.reset_unlock_state()
		_runner.assert_eq(map_runtime.get_unlocked_half_extents(), start_half, "MU11 restart restores starting unlock")
	)

	_runner.run_case("river_visible_in_locked_region", func() -> void:
		var map_runtime = _map_runtime()
		var grid = _grid_manager()
		if map_runtime == null or grid == null:
			_runner.assert_true(false, "MU12 map unavailable")
			return
		var map_def = MapPresets.growing_grid().duplicate_map()
		for y in range(-4, 5):
			map_def.river_cells.append(Vector2i(6, y))
		grid.apply_map_definition(map_def)
		map_runtime.load_map(map_def)
		_runner.assert_true(map_runtime.is_river(Vector2i(6, 0)), "MU12 river in max map")
		_runner.assert_false(map_runtime.is_cell_unlocked(Vector2i(6, 0)), "MU12 river cell locked at start")
	)

	_runner.run_case("max_unlock_blocks_further_region_growth", func() -> void:
		var ctx = _load_growing_map()
		if ctx.is_empty():
			_runner.assert_true(false, "MU13 map unavailable")
			return
		var map_runtime = ctx.map_runtime
		while not map_runtime.is_maximum_area_unlocked():
			map_runtime.unlock_next_region(1)
		var size_at_max: Vector2i = map_runtime.get_playable_size()
		_runner.assert_false(map_runtime.unlock_next_region(1), "MU13 no unlock past max")
		_runner.assert_eq(map_runtime.get_playable_size(), size_at_max, "MU13 size unchanged at max")
	)
