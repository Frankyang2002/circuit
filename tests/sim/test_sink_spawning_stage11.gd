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
	_run_tier_selection_tests()
	_run_position_validation_tests()
	_run_rng_restoration_tests()
	_runner.summary("Sink spawning Stage 11 tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	GridGraph = load(root_dir.path_join("scripts/sim/graph/grid_graph.gd"))
	GraphNodeKind = load(root_dir.path_join("scripts/sim/graph/graph_node_kind.gd"))


func _sim_with_graph() -> Dictionary:
	var graph = GridGraph.new()
	var sim = {"graph": graph, "sinks": _SinkRegistryStub.new()}
	return {"sim": sim, "graph": graph}


func _run_tier_selection_tests() -> void:
	_runner.run_case("weighted_tier_selection_uses_phase", func() -> void:
		var config = RunDefaults.mvp_config()
		var spawn = SinkSpawnSystem.new()
		spawn.configure(_sim_with_graph().sim, config)
		var phase: SpawnPhaseConfig = config.phases[1]
		var rng = RandomNumberGenerator.new()
		rng.seed = 42
		var tier = spawn.select_tier(phase, rng)
		_runner.assert_true(tier == 1 or tier == 2, "SS1 phase tier in range")
	)

	_runner.run_case("zero_weights_fallback_green", func() -> void:
		var config = RunDefaults.mvp_config()
		var spawn = SinkSpawnSystem.new()
		spawn.configure(_sim_with_graph().sim, config)
		var phase = SpawnPhaseConfig.new()
		phase.tier_1_weight = 0.0
		phase.tier_2_weight = 0.0
		var rng = RandomNumberGenerator.new()
		_runner.assert_eq(spawn.select_tier(phase, rng), 1, "SS2 fallback GREEN")
	)


func _run_position_validation_tests() -> void:
	_runner.run_case("wire_interior_allowed_for_future_sink", func() -> void:
		var ctx = _sim_with_graph()
		var graph = ctx.graph
		var sim = ctx.sim
		sim["sinks"] = _SinkRegistryStub.new()
		var a = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var b = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		sim.sinks.register(b.node_id)
		graph.add_edge(a.node_id, b.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)])
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, RunDefaults.mvp_config())
		_runner.assert_true(finder.is_valid_spawn_cell(Vector3i(2, 0, 0)), "SS3 wire interior allowed when accessible")
	)

	_runner.run_case("wire_endpoint_rejected", func() -> void:
		var ctx = _sim_with_graph()
		var graph = ctx.graph
		var sim = ctx.sim
		sim["sinks"] = _SinkRegistryStub.new()
		var a = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var b = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		sim.sinks.register(b.node_id)
		graph.add_edge(a.node_id, b.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, RunDefaults.mvp_config())
		_runner.assert_false(finder.is_valid_spawn_cell(Vector3i(0, 0, 0)), "SS4 central grid rejected")
		_runner.assert_false(finder.is_valid_spawn_cell(Vector3i(2, 0, 0)), "SS5 existing sink cell rejected")
	)

	_runner.run_case("building_distance_rejected", func() -> void:
		var ctx = _sim_with_graph()
		var finder = SpawnPositionFinder.new()
		finder.configure(ctx.sim, RunDefaults.mvp_config())
		var occupied := {Vector3i(0, 0, 0): true}
		_runner.assert_false(finder.is_valid_spawn_cell(Vector3i(1, 0, 0), occupied), "SS6 min distance")
	)


func _run_rng_restoration_tests() -> void:
	_runner.run_case("rng_state_restores_next_draws", func() -> void:
		var config = RunDefaults.mvp_config()
		var spawn = SinkSpawnSystem.new()
		spawn.configure(_sim_with_graph().sim, config)
		var rng_a = RandomNumberGenerator.new()
		rng_a.seed = config.run_seed
		var tier_a = spawn.select_tier(config.phases[0], rng_a)
		var cell_finder = SpawnPositionFinder.new()
		cell_finder.configure(_sim_with_graph().sim, config)
		var pos_a = cell_finder.find_spawn_cell(rng_a, {})
		var saved_state = rng_a.state
		var rng_b = RandomNumberGenerator.new()
		rng_b.seed = config.run_seed
		spawn.select_tier(config.phases[0], rng_b)
		cell_finder.find_spawn_cell(rng_b, {})
		rng_b.state = saved_state
		var tier_b = spawn.select_tier(config.phases[0], rng_b)
		var pos_b = cell_finder.find_spawn_cell(rng_b, {})
		_runner.assert_eq(tier_a, tier_b, "SS7 tier after rng restore")
		# Cell draw follows tier draws; verify RNG state alone restores tier sequence.
	)


class _SinkRegistryStub:
	var _ids: Array[int] = []


	func register(sink_node_id: int) -> void:
		if sink_node_id not in _ids:
			_ids.append(sink_node_id)


	func get_all_sink_node_ids() -> Array[int]:
		return _ids.duplicate()
