extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const SinkSpawnSystem = preload("res://scripts/run/sink_spawn_system.gd")
const SpawnPositionFinder = preload("res://scripts/run/spawn_position_finder.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")

var _runner: TestSuiteRunner
var GridGraph
var GraphNodeKind


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_performance_tests()
	_runner.summary("Sink spawn performance tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	GridGraph = load(root_dir.path_join("scripts/sim/graph/grid_graph.gd"))
	GraphNodeKind = load(root_dir.path_join("scripts/sim/graph/graph_node_kind.gd"))


func _sim_with_generators(cells: Array) -> Dictionary:
	var graph = GridGraph.new()
	var generators := _GeneratorStub.new()
	for cell in cells:
		var node = graph.add_node(GraphNodeKind.Kind.GENERATOR, cell)
		generators.register(node.node_id)
	return {
		"graph": graph,
		"sinks": _SinkRegistryStub.new(),
		"generators": generators,
	}


func _green_phase() -> SpawnPhaseConfig:
	var phase := SpawnPhaseConfig.new()
	phase.tier_1_weight = 1.0
	return phase


func _run_performance_tests() -> void:
	_runner.run_case("one_bfs_for_large_candidate_set", func() -> void:
		var sim = _sim_with_generators([Vector3i(0, 0, 0)])
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 1
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, config, 5, 3)
		finder.reset_debug_metrics()
		var occupied := {Vector3i(0, 0, 0): true}
		var attempts: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, occupied, {})
		_runner.assert_true(attempts.size() >= 20, "SP1 many candidates (%d)" % attempts.size())
		_runner.assert_eq(finder.debug_bfs_calls, 1, "SP1 one flood fill")
		_runner.assert_true(
			finder.debug_path_lookups == finder.debug_candidates_considered,
			"SP1 path checks are lookups not searches",
		)
		_runner.assert_true(
			finder.debug_bfs_calls * 8 < finder.debug_candidates_considered,
			"SP1 not one search per candidate",
		)
	)

	_runner.run_case("many_generators_do_not_multiply_traversals", func() -> void:
		var sim = _sim_with_generators([
			Vector3i(0, 0, 0),
			Vector3i(4, 0, 0),
			Vector3i(-4, 0, 0),
			Vector3i(0, 2, 0),
			Vector3i(0, -2, 0),
		])
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 1
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, config, 5, 3)
		finder.reset_debug_metrics()
		var occupied := {
			Vector3i(0, 0, 0): true,
			Vector3i(4, 0, 0): true,
			Vector3i(-4, 0, 0): true,
			Vector3i(0, 2, 0): true,
			Vector3i(0, -2, 0): true,
		}
		var attempts: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, occupied, {})
		_runner.assert_true(attempts.size() >= 8, "SP2 still finds cells")
		_runner.assert_eq(finder.debug_bfs_calls, 1, "SP2 one multi-source traversal")
		_runner.assert_true(
			finder.debug_bfs_calls < attempts.size(),
			"SP2 traversals do not scale with candidates",
		)
	)

	_runner.run_case("disconnected_topology_only_accepts_accessible_as_reachable", func() -> void:
		var sim = _sim_with_generators([Vector3i(0, 0, 0)])
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, RunDefaults.mvp_config(), 5, 3)
		var reachable_cell := Vector3i(2, 0, 0)
		var pocket_a := Vector3i(4, 1, 0)
		var pocket_b := Vector3i(4, 2, 0)
		var extra_blocked: Dictionary = {}
		for x in range(-5, 6):
			for y in range(-3, 4):
				var cell := Vector3i(x, y, 0)
				if cell in [Vector3i(0, 0, 0), Vector3i(1, 0, 0), reachable_cell, pocket_a, pocket_b]:
					continue
				extra_blocked[cell] = true
		var attempts: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, {}, extra_blocked)
		var by_cell: Dictionary = {}
		for attempt in attempts:
			by_cell[attempt.get("cell")] = attempt
		_runner.assert_true(bool(by_cell.get(reachable_cell, {}).get("reachable", false)), "SP3 corridor reachable")
		_runner.assert_true(by_cell.has(pocket_b), "SP3 pocket still occupiable")
		_runner.assert_false(bool(by_cell.get(pocket_b, {}).get("reachable", true)), "SP3 pocket not generator-reachable")
	)

	_runner.run_case("reuse_cached_attempts_until_topology_changes", func() -> void:
		var sim = _sim_with_generators([Vector3i(0, 0, 0)])
		var graph = sim.graph
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, RunDefaults.mvp_config(), 5, 3)
		var occupied := {Vector3i(0, 0, 0): true}
		finder.reset_debug_metrics()
		var first: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, occupied, {})
		_runner.assert_eq(finder.debug_bfs_calls, 1, "SP4 first search")
		var second: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, occupied, {})
		_runner.assert_eq(finder.debug_bfs_calls, 1, "SP4 cached second search")
		_runner.assert_eq(finder.debug_attempt_cache_hits, 1, "SP4 attempt cache hit")
		_runner.assert_eq(first.size(), second.size(), "SP4 same candidate count")
		var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		sim.sinks.register(sink.node_id)
		var after_node: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, occupied, {})
		_runner.assert_eq(finder.debug_bfs_calls, 2, "SP4 topology invalidates cache")
		var found_sink := false
		for attempt in after_node:
			if attempt.get("cell") == Vector3i(3, 0, 0):
				found_sink = true
		_runner.assert_false(found_sink, "SP4 sink cell is no longer a candidate")
	)

	_runner.run_case("wire_and_transformer_changes_invalidate_cache", func() -> void:
		var sim = _sim_with_generators([Vector3i(0, 0, 0)])
		var graph = sim.graph
		var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		sim.sinks.register(sink.node_id)
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, RunDefaults.mvp_config(), 5, 3)
		var occupied := {Vector3i(0, 0, 0): true, Vector3i(4, 0, 0): true}
		finder.reset_debug_metrics()
		finder.collect_prioritized_spawn_attempts(1, occupied, {})
		_runner.assert_eq(finder.debug_bfs_calls, 1, "SP5 baseline search")
		var wire_path: Array[Vector3i] = [
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(2, 0, 0),
			Vector3i(3, 0, 0),
			Vector3i(4, 0, 0),
		]
		var gen_node = graph.get_node_at_cell(Vector3i(0, 0, 0))
		var edge = graph.add_edge(gen_node.get_id(), sink.node_id, wire_path)
		_runner.assert_true(bool(edge.ok), "SP5 wire added")
		finder.collect_prioritized_spawn_attempts(1, occupied, {})
		_runner.assert_eq(finder.debug_bfs_calls, 2, "SP5 wire topology miss")
		graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(0, 2, 0))
		var after_xf: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, occupied, {})
		_runner.assert_eq(finder.debug_bfs_calls, 3, "SP5 transformer topology miss")
		var found_xf := false
		for attempt in after_xf:
			if attempt.get("cell") == Vector3i(0, 2, 0):
				found_xf = true
		_runner.assert_false(found_xf, "SP5 transformer cell is not a candidate")
		graph.add_node(GraphNodeKind.Kind.POWER_LINE_TOWER, Vector3i(-3, 2, 0))
		finder.collect_prioritized_spawn_attempts(1, occupied, {})
		_runner.assert_eq(finder.debug_bfs_calls, 4, "SP5 power-line topology miss")
	)

	_runner.run_case("new_generator_opens_disconnected_pocket", func() -> void:
		var sim = _sim_with_generators([Vector3i(0, 0, 0)])
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 1
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, config, 5, 3)
		var pocket := Vector3i(4, 2, 0)
		var pocket_gen := Vector3i(4, 1, 0)
		var extra_blocked: Dictionary = {}
		for x in range(-5, 6):
			for y in range(-3, 4):
				var cell := Vector3i(x, y, 0)
				if cell in [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), pocket_gen, pocket]:
					continue
				extra_blocked[cell] = true
		var before: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, {}, extra_blocked)
		var pocket_before: Dictionary = {}
		for attempt in before:
			if attempt.get("cell") == pocket:
				pocket_before = attempt
		_runner.assert_false(bool(pocket_before.get("reachable", true)), "SP6 pocket starts unreachable")
		var new_gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, pocket_gen)
		sim.generators.register(new_gen.node_id)
		var after: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, {}, extra_blocked)
		var pocket_after: Dictionary = {}
		for attempt in after:
			if attempt.get("cell") == pocket:
				pocket_after = attempt
		_runner.assert_true(bool(pocket_after.get("reachable", false)), "SP6 pocket reachable from new generator")
	)

	_runner.run_case("spawn_does_not_repeat_search_after_collect", func() -> void:
		var sim = _sim_with_generators([Vector3i(0, 0, 0)])
		var spawn = SinkSpawnSystem.new()
		spawn.configure(sim, RunDefaults.mvp_config())
		spawn._position_finder.reset_debug_metrics()
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var result: Dictionary = spawn.try_spawn_dynamic_sink(_green_phase(), rng, {Vector3i(0, 0, 0): true}, {})
		_runner.assert_true(bool(result.get("ok", false)), "SP7 spawn ok")
		_runner.assert_eq(spawn._position_finder.debug_bfs_calls, 1, "SP7 spawn uses one traversal")
	)

	_runner.run_case("large_expanded_grid_stays_one_traversal", func() -> void:
		var tree := Engine.get_main_loop()
		if not (tree is SceneTree) or tree.root == null:
			_runner.assert_true(false, "SP8 scene tree missing")
			return
		var grid = tree.root.get_node_or_null("/root/GridManager")
		if grid == null:
			_runner.assert_true(false, "SP8 GridManager missing")
			return
		var original_range: Vector2i = grid.draw_range
		grid.draw_range = Vector2i(41, 25)
		grid.initialize_grid()
		var sim = _sim_with_generators([Vector3i(0, 0, 0)])
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 1
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, config)
		finder.reset_debug_metrics()
		var occupied := {Vector3i(0, 0, 0): true}
		var attempts: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, occupied, {})
		_runner.assert_true(attempts.size() >= 200, "SP8 large candidate set (%d)" % attempts.size())
		_runner.assert_eq(finder.debug_bfs_calls, 1, "SP8 one flood fill on large map")
		_runner.assert_true(
			finder.debug_path_lookups <= finder.debug_candidates_considered,
			"SP8 cheap lookup per legal cell",
		)
		finder.collect_prioritized_spawn_attempts(1, occupied, {})
		_runner.assert_eq(finder.debug_bfs_calls, 1, "SP8 second collect is cached")
		grid.draw_range = original_range
		grid.initialize_grid()
	)


class _GeneratorStub:
	var _ids: Array[int] = []
	var _revision: int = 1


	func register(node_id: int) -> void:
		if node_id not in _ids:
			_ids.append(node_id)
			_revision += 1


	func get_generator_node_ids() -> Array[int]:
		return _ids.duplicate()


	func can_produce(_node_id: int, _tier: int) -> bool:
		return true


	func get_revision() -> int:
		return _revision


class _SinkRegistryStub:
	var _ids: Array[int] = []

	func register(node_id: int) -> void:
		if node_id not in _ids:
			_ids.append(node_id)

	func get_all_sink_node_ids() -> Array[int]:
		return _ids
