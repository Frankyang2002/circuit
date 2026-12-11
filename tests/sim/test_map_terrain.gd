extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const MapTerrainValidator = preload("res://scripts/map/map_terrain_validator.gd")
const TerrainTypeScript = preload("res://scripts/map/terrain_type.gd")
const PlacementFailureReasonScript = preload("res://scripts/map/placement_failure_reason.gd")
const MapTerrainColoursScript = preload("res://autoloader/MapTerrainColours.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_bounds_tests()
	_run_terrain_query_tests()
	_run_river_tests()
	_run_placement_block_tests()
	_run_power_line_tests()
	_run_cleanup_tests()
	_runner.summary("Map terrain tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _require_map_runtime():
	var map_runtime = _map_runtime()
	if map_runtime == null:
		_runner.assert_true(false, "MapRuntime autoload unavailable at /root/MapRuntime")
		return null
	return map_runtime


func _map_runtime():
	var tree := Engine.get_main_loop()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("/root/MapRuntime")


func _load_river_map() -> void:
	var map_runtime = _require_map_runtime()
	if map_runtime == null:
		return
	map_runtime.load_map(MapPresets.river_divide())


func _load_open_map() -> void:
	var map_runtime = _require_map_runtime()
	if map_runtime == null:
		return
	map_runtime.load_map(MapPresets.small_open())


func _run_bounds_tests() -> void:
	_runner.run_case("inside_bounds_are_playable", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_open_map()
		_runner.assert_true(map_runtime.is_inside_playable_grid(Vector2i(0, 0)), "MT1 center playable")
		map_runtime.clear()
	)

	_runner.run_case("outside_bounds_rejected", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_open_map()
		_runner.assert_true(map_runtime.is_outside_playable_grid(Vector2i(99, 0)), "MT2 far outside")
		map_runtime.clear()
	)

	_runner.run_case("playable_ground_colour_constant", func() -> void:
		_runner.assert_eq(
			MapTerrainColoursScript.PLAYABLE_GROUND_COLOUR,
			Color("#303A49"),
			"MT3 ground colour",
		)
	)

	_runner.run_case("outside_colour_constant", func() -> void:
		_runner.assert_eq(
			MapTerrainColoursScript.OUTSIDE_COLOUR,
			Color("#0F1724"),
			"MT4 outside colour",
		)
	)


func _run_terrain_query_tests() -> void:
	_runner.run_case("ground_cells_placeable_by_terrain_type", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		_runner.assert_eq(
			map_runtime.get_terrain_type(Vector2i(-2, 0)),
			TerrainTypeScript.Type.GROUND,
			"MT5 ground type",
		)
		map_runtime.clear()
	)

	_runner.run_case("terrain_queries_ignore_atlas", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		_runner.assert_true(map_runtime.is_river(Vector2i(0, 0)), "MT6 river from data not visuals")
		map_runtime.clear()
	)


func _run_river_tests() -> void:
	_runner.run_case("one_river_cell_registers", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		_runner.assert_true(map_runtime.is_river(Vector2i(0, 0)), "MT7 single river cell")
		map_runtime.clear()
	)

	_runner.run_case("adjacent_river_cells_both_register", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		_runner.assert_true(map_runtime.is_river(Vector2i(0, 0)), "MT8 river a")
		_runner.assert_true(map_runtime.is_river(Vector2i(0, 1)), "MT8b river b")
		map_runtime.clear()
	)

	_runner.run_case("set_river_cell_rejects_outside", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_open_map()
		var result: Dictionary = map_runtime.set_river_cell(Vector2i(99, 0), true)
		_runner.assert_false(result.get("ok", true), "MT9 reject outside river edit")
		map_runtime.clear()
	)

	_runner.run_case("remove_river_cell_clears_data", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		map_runtime.set_river_cell(Vector2i(0, 0), false)
		_runner.assert_false(map_runtime.is_river(Vector2i(0, 0)), "MT10 river removed")
		map_runtime.clear()
	)


func _run_placement_block_tests() -> void:
	_runner.run_case("wire_rejected_on_river", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		_runner.assert_true(map_runtime.blocks_wire(Vector2i(0, 0)), "MT11 wire blocked river")
		map_runtime.clear()
	)

	_runner.run_case("wire_rejected_outside_bounds", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_open_map()
		_runner.assert_true(map_runtime.blocks_wire(Vector2i(50, 0)), "MT12 wire blocked outside")
		map_runtime.clear()
	)

	_runner.run_case("sink_spawn_rejected_on_river", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		_runner.assert_true(map_runtime.blocks_sink_spawn(Vector2i(0, 0)), "MT13 sink river")
		map_runtime.clear()
	)

	_runner.run_case("sink_spawn_rejected_outside", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_open_map()
		_runner.assert_true(map_runtime.blocks_sink_spawn(Vector2i(50, 0)), "MT14 sink outside")
		map_runtime.clear()
	)

	_runner.run_case("entity_rejected_on_river", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		_runner.assert_true(map_runtime.blocks_entity(Vector2i(0, 0)), "MT15 entity river")
		map_runtime.clear()
	)


func _run_power_line_tests() -> void:
	_runner.run_case("power_line_endpoint_rejected_on_river", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		_runner.assert_true(map_runtime.blocks_power_line_endpoint(Vector2i(0, 0)), "MT16 pl endpoint river")
		map_runtime.clear()
	)

	_runner.run_case("power_line_endpoint_rejected_outside", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_open_map()
		_runner.assert_true(map_runtime.blocks_power_line_endpoint(Vector2i(50, 0)), "MT17 pl endpoint outside")
		map_runtime.clear()
	)

	_runner.run_case("power_line_may_cross_river", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		var result: Dictionary = map_runtime.power_line_segment_blocked(Vector3i(-2, 0, 0), Vector3i(2, 0, 0))
		_runner.assert_true(result.get("ok", false), "MT18 crossing allowed")
		map_runtime.clear()
	)

	_runner.run_case("power_line_rejected_if_segment_leaves_bounds", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		var result: Dictionary = map_runtime.power_line_segment_blocked(Vector3i(-8, 0, 0), Vector3i(2, 0, 0))
		_runner.assert_false(result.get("ok", true), "MT19 leaves playable bounds")
		_runner.assert_eq(
			int(result.get("failure", -1)),
			PlacementFailureReasonScript.Reason.POWER_LINE_OUTSIDE_BOUNDS,
			"MT19b failure reason",
		)
		map_runtime.clear()
	)


func _run_cleanup_tests() -> void:
	_runner.run_case("changing_maps_clears_river_data", func() -> void:
		var map_runtime = _require_map_runtime()
		if map_runtime == null:
			return
		_load_river_map()
		map_runtime.clear()
		_runner.assert_false(map_runtime.active, "MT20 cleared active")
		_runner.assert_eq(map_runtime.get_river_cells().size(), 0, "MT20b no rivers")
	)

	_runner.run_case("terrain_validator_catches_river_outside", func() -> void:
		var map := MapPresets.small_open()
		map.river_cells.append(Vector2i(99, 0))
		var validation := MapTerrainValidator.validate(map)
		_runner.assert_false(validation.get("ok", true), "MT21 river outside validation")
	)
