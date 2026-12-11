extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const RewardCandidateSet = preload("res://scripts/upgrades/reward_candidate_set.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const ProgressionSimStub = preload("res://tests/sim/stubs/progression_sim_stub.gd")

class ExpansionSimStub extends ProgressionSimStub:
	func unlock_next_playfield_region(cells_per_axis: int = 1) -> bool:
		playfield_expansions.append(cells_per_axis)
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
	_run_restart_tests()
	_runner.summary("Restart map and seed tests")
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


func _load_level_map() -> Dictionary:
	var map_runtime = _map_runtime()
	var grid = _grid_manager()
	if map_runtime == null or grid == null:
		return {}
	var bootstrap = RunBootstrap.from_level(LevelPresets.growing_grid())
	var map_def = bootstrap.duplicate_authored_map()
	map_runtime.load_map(map_def)
	grid.apply_map_definition(map_def)
	return {
		"map_runtime": map_runtime,
		"grid": grid,
		"bootstrap": bootstrap,
		"initial_size": map_runtime.get_playable_size(),
	}


func _apply_reward_expansions() -> void:
	var sim = ExpansionSimStub.new()
	var service = UpgradeService.new()
	service.configure(sim)
	service.registry = UpgradeDefaults.build_registry()
	for key in ["cycle_01:major_1", "cycle_02:major_1", "cycle_03:super"]:
		var set := RewardCandidateSet.new()
		set.milestone_key = key
		set.candidate_upgrade_ids = ["minor_standard_wire_bundle"]
		service.candidate_sets_by_milestone_key[key] = set
		var reward_type = RewardType.Type.SUPER if key.contains("super") else RewardType.Type.MAJOR
		service.apply_selected_reward(
			"minor_standard_wire_bundle",
			{"milestone_key": key, "reward_type": reward_type},
		)


func _run_restart_tests() -> void:
	_runner.run_case("restart_restores_authored_bounds_after_expansion", func() -> void:
		var ctx = _load_level_map()
		if ctx.is_empty():
			_runner.assert_true(false, "RMS1 map unavailable")
			return
		var initial_size: Vector2i = ctx.initial_size
		_apply_reward_expansions()
		_runner.assert_true(ctx.map_runtime.get_playable_size().x > initial_size.x, "RMS1 expanded")
		var fresh = ctx.bootstrap.duplicate_authored_map()
		ctx.grid.apply_map_definition(fresh)
		ctx.map_runtime.load_map(fresh)
		_runner.assert_eq(ctx.map_runtime.get_playable_size(), initial_size, "RMS1 restored size")
		var edge: Vector2i = ctx.map_runtime.get_playable_origin() + ctx.map_runtime.get_playable_size() - Vector2i.ONE
		_runner.assert_true(ctx.map_runtime.is_cell_unlocked(edge), "RMS1 edge still inside unlocked area")
	)

	_runner.run_case("double_restart_keeps_authored_bounds", func() -> void:
		var ctx = _load_level_map()
		if ctx.is_empty():
			_runner.assert_true(false, "RMS2 map unavailable")
			return
		var initial_size: Vector2i = ctx.initial_size
		for repeat in range(2):
			_apply_reward_expansions()
			var fresh = ctx.bootstrap.duplicate_authored_map()
			ctx.grid.apply_map_definition(fresh)
			ctx.map_runtime.load_map(fresh)
		_runner.assert_eq(ctx.map_runtime.get_playable_size(), initial_size, "RMS2 double restart bounds")
	)

	_runner.run_case("bootstrap_preserves_authored_map_after_runtime_mutation", func() -> void:
		var bootstrap = RunBootstrap.from_level(LevelPresets.first_connection())
		var authored: Vector2i = bootstrap.authored_map_definition.playable_size
		var grid = _grid_manager()
		var map_runtime = _map_runtime()
		if grid == null or map_runtime == null:
			_runner.assert_true(false, "RMS3 runtime unavailable")
			return
		grid.expand_field(2, 2)
		_runner.assert_eq(bootstrap.authored_map_definition.playable_size, authored, "RMS3 authored unchanged")
	)

	_runner.run_case("restart_seed_differs_from_authored", func() -> void:
		var bootstrap = RunBootstrap.from_level(LevelPresets.first_connection())
		var authored_seed: int = bootstrap.authored_run_seed
		var config = bootstrap.run_config.duplicate_config()
		var director_script = load("res://scripts/run/run_director.gd")
		var director = director_script.new()
		director.summary.restart_count = 1
		var new_seed: int = director.call("_generate_restart_seed")
		_runner.assert_ne(new_seed, authored_seed, "RMS4 restart seed differs")
	)

	_runner.run_case("consecutive_restart_seeds_differ", func() -> void:
		var director_script = load("res://scripts/run/run_director.gd")
		var director = director_script.new()
		director.summary.restart_count = 1
		var first: int = director.call("_generate_restart_seed")
		var second: int = director.call("_generate_restart_seed")
		_runner.assert_ne(first, second, "RMS5 consecutive restart seeds differ")
	)

	_runner.run_case("explicit_test_seed_unchanged", func() -> void:
		var built = preload("res://scripts/level/level_run_builder.gd").build_run_config(
			LevelPresets.first_connection()
		)
		built.run_seed = 424242
		var copy = built.duplicate_config()
		_runner.assert_eq(copy.run_seed, 424242, "RMS6 explicit seed preserved")
	)

	_runner.run_case("new_campaign_runs_do_not_reuse_level_hash_seed", func() -> void:
		var first = preload("res://scripts/level/level_run_builder.gd").build_run_config(
			LevelPresets.first_connection()
		)
		var second = preload("res://scripts/level/level_run_builder.gd").build_run_config(
			LevelPresets.first_connection()
		)
		_runner.assert_ne(first.run_seed, second.run_seed, "RMS7 new runs differ")
		var hashed: int = hash(String(LevelPresets.first_connection().level_id)) & 0x7fffffff
		_runner.assert_true(
			first.run_seed != hashed or second.run_seed != hashed,
			"RMS7 not stuck on level-id hash",
		)
	)
