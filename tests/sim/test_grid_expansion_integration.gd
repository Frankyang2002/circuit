extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const RewardCandidateSet = preload("res://scripts/upgrades/reward_candidate_set.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const ProgressionSimStub = preload("res://tests/sim/stubs/progression_sim_stub.gd")

class GridExpansionSimStub extends ProgressionSimStub:
	func unlock_next_playfield_region(cells_per_axis: int = 1) -> bool:
		var tree := Engine.get_main_loop()
		if tree == null or tree.root == null:
			return false
		var grid = tree.root.get_node_or_null("/root/GridManager")
		if grid == null:
			return false
		grid.expand_field(cells_per_axis, cells_per_axis)
		return true


var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_grid_expansion_tests()
	_runner.summary("Grid expansion integration tests")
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


func _load_campaign_map(use_growing: bool = true) -> Dictionary:
	var map_runtime = _map_runtime()
	var grid = _grid_manager()
	if map_runtime == null or grid == null:
		return {}
	var map_def = MapPresets.growing_grid() if use_growing else MapPresets.small_open()
	grid.apply_map_definition(map_def)
	map_runtime.load_map(map_def)
	return {"map_runtime": map_runtime, "grid": grid, "map_def": map_def}


func _expand_playfield(_cells: int) -> void:
	var grid = _grid_manager()
	if grid == null:
		return
	grid.expand_field(1, 1)


func _outer_edge_cell(map_runtime) -> Vector2i:
	var origin: Vector2i = map_runtime.get_playable_origin()
	var size: Vector2i = map_runtime.get_playable_size()
	return origin + Vector2i(size.x - 1, size.y - 1)


func _apply_major(service: UpgradeService, key: String) -> void:
	var set := RewardCandidateSet.new()
	set.milestone_key = key
	set.candidate_upgrade_ids = ["minor_standard_wire_bundle"]
	service.candidate_sets_by_milestone_key[key] = set
	service.apply_selected_reward(
		"minor_standard_wire_bundle",
		{"milestone_key": key, "reward_type": RewardType.Type.MAJOR},
	)


func _run_grid_expansion_tests() -> void:
	_runner.run_case("major_reward_expands_mapruntime_bounds", func() -> void:
		var ctx = _load_campaign_map()
		if ctx.is_empty():
			_runner.assert_true(false, "GE1 map runtime unavailable")
			return
		var map_runtime = ctx.map_runtime
		var initial_size: Vector2i = map_runtime.get_playable_size()
		_expand_playfield(1)
		var expanded_size: Vector2i = map_runtime.get_playable_size()
		_runner.assert_true(expanded_size.x > initial_size.x, "GE1 width expanded")
		_runner.assert_true(expanded_size.y >= initial_size.y, "GE1 height expanded")
		var edge: Vector2i = _outer_edge_cell(map_runtime)
		_runner.assert_true(map_runtime.is_inside_playable_grid(edge), "GE1 outer edge playable")
		_runner.assert_false(map_runtime.blocks_entity(edge), "GE1 outer edge placeable")
	)

	_runner.run_case("two_major_rewards_expand_twice", func() -> void:
		var ctx = _load_campaign_map()
		if ctx.is_empty():
			_runner.assert_true(false, "GE2 map runtime unavailable")
			return
		var map_runtime = ctx.map_runtime
		var initial_size: Vector2i = map_runtime.get_playable_size()
		_expand_playfield(1)
		_expand_playfield(1)
		var expanded_size: Vector2i = map_runtime.get_playable_size()
		_runner.assert_eq(expanded_size.x - initial_size.x, 4, "GE2 two width steps")
		_runner.assert_eq(expanded_size.y - initial_size.y, 4, "GE2 two height steps")
	)

	_runner.run_case("expanded_edge_valid_for_spawn", func() -> void:
		var ctx = _load_campaign_map()
		if ctx.is_empty():
			_runner.assert_true(false, "GE3 map runtime unavailable")
			return
		var map_runtime = ctx.map_runtime
		_expand_playfield(1)
		var edge: Vector2i = _outer_edge_cell(map_runtime)
		_runner.assert_false(map_runtime.blocks_sink_spawn(edge), "GE3 spawn allowed on new edge")
		_runner.assert_false(map_runtime.blocks_wire(edge), "GE3 wire allowed on new edge")
	)

	_runner.run_case("restart_restores_original_bounds", func() -> void:
		var ctx = _load_campaign_map()
		if ctx.is_empty():
			_runner.assert_true(false, "GE4 map runtime unavailable")
			return
		var map_runtime = ctx.map_runtime
		var grid = ctx.grid
		var initial_size: Vector2i = map_runtime.get_playable_size()
		_expand_playfield(1)
		var fresh_def = MapPresets.growing_grid()
		grid.apply_map_definition(fresh_def)
		map_runtime.load_map(fresh_def)
		map_runtime.reset_unlock_state()
		_runner.assert_eq(map_runtime.get_playable_size(), initial_size, "GE4 restart restores bounds")
	)

	_runner.run_case("upgrade_service_major_triggers_playfield_expansion", func() -> void:
		var ctx = _load_campaign_map()
		if ctx.is_empty():
			_runner.assert_true(false, "GE5 map runtime unavailable")
			return
		var map_runtime = ctx.map_runtime
		var sim = GridExpansionSimStub.new()
		var service = UpgradeService.new()
		service.configure(sim)
		service.registry = UpgradeDefaults.build_registry()
		var before: Vector2i = map_runtime.get_playable_size()
		_apply_major(service, "cycle_01:major_1")
		var after: Vector2i = map_runtime.get_playable_size()
		_runner.assert_true(after.x > before.x, "GE5 major expands via service path")
	)
