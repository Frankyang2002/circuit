extends RefCounted
## Proves the shared runtime reset contract that keeps suites independent.
##
## These cases call TestRuntimeReset.reset() directly rather than relying on
## having run after territory_expansion, so the contract holds regardless of
## suite order.

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const TestRuntimeReset = preload("res://tests/test_runtime_reset.gd")
const MapDefinition = preload("res://scripts/map/map_definition.gd")

var _runner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_field_reset_tests()
	_run_entity_reset_tests()
	_runner.summary("Runtime reset isolation tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _grid() -> Node:
	return TestRuntimeReset.grid_manager()


## A map definition large enough that its cells fall outside the canonical grid.
func _wide_map_definition() -> MapDefinition:
	var map_def := MapDefinition.new()
	map_def.grid_width = 31
	map_def.grid_height = 21
	map_def.playable_origin = Vector2i.ZERO
	map_def.playable_size = Vector2i(31, 21)
	return map_def


func _run_field_reset_tests() -> void:
	_runner.run_case("grid_starts_at_canonical_field", func() -> void:
		var grid := _grid()
		if grid == null:
			_runner.assert_true(false, "RI1 GridManager missing")
			return
		TestRuntimeReset.reset()
		_runner.assert_eq(grid.draw_range, grid.DEFAULT_DRAW_RANGE, "RI1 canonical draw range")
		_runner.assert_eq(grid.cell_size, grid.DEFAULT_CELL_SIZE, "RI1 canonical cell size")
		_runner.assert_eq(
			grid.effective_radius, grid.DEFAULT_EFFECTIVE_RADIUS, "RI1 canonical radius"
		)
		_runner.assert_eq(
			grid.grid.size(), TestRuntimeReset.canonical_cell_count(grid), "RI1 canonical cell count"
		)
	)

	_runner.run_case("expanding_territory_changes_the_field", func() -> void:
		var grid := _grid()
		if grid == null:
			_runner.assert_true(false, "RI2 GridManager missing")
			return
		TestRuntimeReset.reset()
		var canonical: Vector2i = grid.draw_range
		var canonical_cells: int = grid.grid.size()
		grid.expand_field(8, 8)
		_runner.assert_true(grid.draw_range.x > canonical.x, "RI2 draw range widened")
		_runner.assert_true(grid.draw_range.y > canonical.y, "RI2 draw range heightened")
		_runner.assert_true(grid.grid.size() > canonical_cells, "RI2 grid gained cells")
	)

	_runner.run_case("applying_a_wide_map_changes_the_field", func() -> void:
		var grid := _grid()
		if grid == null:
			_runner.assert_true(false, "RI3 GridManager missing")
			return
		TestRuntimeReset.reset()
		grid.apply_map_definition(_wide_map_definition())
		_runner.assert_eq(grid.draw_range, Vector2i(31, 21), "RI3 map definition sets draw range")
		_runner.assert_true(grid.has_cell(Vector3i(-11, -5, GameState.BASE)), "RI3 wide cell exists")
	)

	_runner.run_case("reset_restores_the_canonical_field", func() -> void:
		var grid := _grid()
		if grid == null:
			_runner.assert_true(false, "RI4 GridManager missing")
			return
		grid.apply_map_definition(_wide_map_definition())
		grid.expand_field(6, 6)
		TestRuntimeReset.reset()
		_runner.assert_eq(grid.draw_range, grid.DEFAULT_DRAW_RANGE, "RI4 draw range restored")
		_runner.assert_eq(
			grid.grid.size(), TestRuntimeReset.canonical_cell_count(grid), "RI4 cell count restored"
		)
	)

	_runner.run_case("cells_outside_the_canonical_grid_are_ineligible", func() -> void:
		var grid := _grid()
		if grid == null:
			_runner.assert_true(false, "RI5 GridManager missing")
			return
		grid.apply_map_definition(_wide_map_definition())
		var far := Vector3i(-11, -5, GameState.BASE)
		_runner.assert_true(grid.has_cell(far), "RI5 far cell exists while wide")
		TestRuntimeReset.reset()
		_runner.assert_false(grid.has_cell(far), "RI5 far cell gone after reset")
		_runner.assert_false(grid.is_cell_unlocked(far), "RI5 far cell locked after reset")
		_runner.assert_false(grid.is_base_cell_in_bounds(far), "RI5 far cell out of bounds")
		_runner.assert_true(
			grid.is_base_cell_in_bounds(Vector3i(3, 0, GameState.BASE)), "RI5 near cell still valid"
		)
	)

	_runner.run_case("reset_is_idempotent", func() -> void:
		var grid := _grid()
		if grid == null:
			_runner.assert_true(false, "RI6 GridManager missing")
			return
		grid.apply_map_definition(_wide_map_definition())
		TestRuntimeReset.reset()
		var first_range: Vector2i = grid.draw_range
		var first_cells: int = grid.grid.size()
		var first_children: int = TestRuntimeReset.runtime_child_count(grid)
		TestRuntimeReset.reset()
		_runner.assert_eq(grid.draw_range, first_range, "RI6 second reset keeps draw range")
		_runner.assert_eq(grid.grid.size(), first_cells, "RI6 second reset keeps cell count")
		_runner.assert_eq(
			TestRuntimeReset.runtime_child_count(grid), first_children, "RI6 second reset keeps children"
		)
	)


func _run_entity_reset_tests() -> void:
	_runner.run_case("reset_clears_entities_and_occupied_cells", func() -> void:
		var grid := _grid()
		if grid == null:
			_runner.assert_true(false, "RI7 GridManager missing")
			return
		TestRuntimeReset.reset()
		var wire = grid.WireScene.instantiate()
		wire.set_path_context(Vector3i(0, 0, GameState.BASE), Vector3i(2, 0, GameState.BASE))
		grid.add_entity(Vector3i(1, 0, GameState.BASE), wire)
		_runner.assert_eq(TestRuntimeReset.occupied_cell_count(grid), 1, "RI7 cell occupied")
		_runner.assert_true(TestRuntimeReset.runtime_child_count(grid) > 0, "RI7 entity parented")
		TestRuntimeReset.reset()
		_runner.assert_eq(TestRuntimeReset.occupied_cell_count(grid), 0, "RI7 no occupied cells")
		_runner.assert_eq(TestRuntimeReset.runtime_child_count(grid), 0, "RI7 no runtime children")
		_runner.assert_null(
			grid.get_infrastructure(Vector3i(1, 0, GameState.BASE)), "RI7 infrastructure cleared"
		)
	)

	_runner.run_case("reset_clears_the_level_simulation_reference", func() -> void:
		var grid := _grid()
		if grid == null:
			_runner.assert_true(false, "RI8 GridManager missing")
			return
		grid.register_level_simulation(RefCounted.new())
		_runner.assert_not_null(grid.get_level_simulation(), "RI8 simulation registered")
		TestRuntimeReset.reset()
		_runner.assert_null(grid.get_level_simulation(), "RI8 simulation reference cleared")
	)

	_runner.run_case("reset_drops_orphaned_field_expanded_listeners", func() -> void:
		var grid := _grid()
		if grid == null:
			_runner.assert_true(false, "RI9 GridManager missing")
			return
		TestRuntimeReset.reset()
		var before: int = grid.field_expanded.get_connections().size()
		var orphan := Node.new()
		orphan.set_script(preload("res://tests/sim/stubs/field_expanded_listener.gd"))
		grid.field_expanded.connect(orphan._on_field_expanded)
		_runner.assert_eq(
			grid.field_expanded.get_connections().size(), before + 1, "RI9 listener connected"
		)
		TestRuntimeReset.reset()
		_runner.assert_eq(
			grid.field_expanded.get_connections().size(), before, "RI9 orphan listener dropped"
		)
		orphan.free()
	)

	_runner.run_case("map_runtime_is_cleared_before_the_grid", func() -> void:
		var runtime := TestRuntimeReset.map_runtime()
		var grid := _grid()
		if runtime == null or grid == null:
			_runner.assert_true(false, "RI10 autoloads missing")
			return
		runtime.load_map(_wide_map_definition())
		_runner.assert_true(runtime.active, "RI10 map runtime active")
		TestRuntimeReset.reset()
		_runner.assert_false(runtime.active, "RI10 map runtime cleared")
		_runner.assert_eq(
			grid.get_half_extents(),
			Vector2i(grid.DEFAULT_DRAW_RANGE.x / 2, grid.DEFAULT_DRAW_RANGE.y / 2),
			"RI10 bounds fall back to canonical draw range",
		)
	)
