extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const SinkDevelopmentSystem = preload("res://scripts/run/sink_development_system.gd")
const SinkState = preload("res://scripts/sim/sink/sink_state.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")

var _runner: TestSuiteRunner
var GridGraph
var GraphNodeKind


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_development_tests()
	_run_sink_state_tests()
	_runner.summary("Sink development and state tests")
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


func _sim_stub(sink_cells: Array = []) -> Dictionary:
	var graph = GridGraph.new()
	graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sinks = SinkSystem.new()
	var sim = {
		"graph": graph,
		"sinks": sinks,
		"placement": null,
	}
	for cell in sink_cells:
		var sink_node = graph.add_node(GraphNodeKind.Kind.SINK, cell)
		sinks.register_sink(sink_node.node_id, 1, 10.0)
	return sim


func _run_development_tests() -> void:
	var config = RunDefaults.mvp_config()

	_runner.run_case("development_reserves_location", func() -> void:
		var sim = _sim_stub([Vector3i(3, 0, 0)])
		var development = SinkDevelopmentSystem.new()
		development.configure(sim, config, 9, 5)
		var development_id = development.begin_sink_development(Vector3i(-3, 0, 0), 1, 2.0)
		_runner.assert_true(development_id > 0, "SD1 development started")
		_runner.assert_true(development.get_reserved_cells().has(Vector3i(-3, 0, 0)), "SD1 reserved cell")
	)

	_runner.run_case("development_serializes", func() -> void:
		var sim = _sim_stub([Vector3i(3, 0, 0)])
		var development = SinkDevelopmentSystem.new()
		development.configure(sim, config, 9, 5)
		development.begin_sink_development(Vector3i(-3, 0, 0), 2, 2.5)
		var data = development.to_dictionary()
		var restored = SinkDevelopmentSystem.new()
		restored.configure(sim, config, 9, 5)
		restored.load_from_dictionary(data)
		_runner.assert_eq(restored.get_reserved_cells_vector3().size(), 1, "SD2 restored one development")
	)

	_runner.run_case("paused_development_does_not_tick", func() -> void:
		var sim = _sim_stub([Vector3i(3, 0, 0)])
		var development = SinkDevelopmentSystem.new()
		development.configure(sim, config, 9, 5)
		var development_id = development.begin_sink_development(Vector3i(-3, 0, 0), 1, 1.0)
		development.paused = true
		development.advance(2.0)
		_runner.assert_true(development.get_reserved_cells().has(Vector3i(-3, 0, 0)), "SD3 still developing when paused")
		development.paused = false
		development.advance(2.0)
		_runner.assert_false(development.get_reserved_cells().has(Vector3i(-3, 0, 0)), "SD3 completes after unpause")
	)


func _run_sink_state_tests() -> void:
	_runner.run_case("starting_sink_demands_on_run_start", func() -> void:
		var sinks = SinkSystem.new()
		sinks.register_sink(1, 1, 15.0, {"start_demanding_on_run_start": true})
		var runtime = sinks.get_runtime_state(1)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.UNPOWERED), "SSU1 waiting for run")
		_runner.assert_eq(runtime.active_request_id, -1, "SSU1 no request before run")
		sinks.set_run_grace_active(true)
		runtime = sinks.get_runtime_state(1)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.REQUESTING), "SSU1 demanding after run")
		_runner.assert_true(runtime.active_request_id > 0, "SSU1 request created")
	)

	_runner.run_case("grace_waits_for_run_active", func() -> void:
		var sinks = SinkSystem.new()
		sinks.register_sink(2, 1, 15.0, {"grace_period": 5.0})
		sinks.advance(2.0)
		var runtime = sinks.get_runtime_state(2)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.UNPOWERED), "SSU2 grace frozen before run")
		sinks.set_run_grace_active(true)
		sinks.advance(6.0)
		runtime = sinks.get_runtime_state(2)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.POWERED), "SSU2 powered after grace")
	)

	_runner.run_case("failed_sink_stays_registered", func() -> void:
		var sinks = SinkSystem.new()
		sinks.timing.failure_countdown = 0.05
		sinks.register_sink(3, 1, 0.05)
		sinks.advance(0.1)
		sinks.advance(0.1)
		var runtime = sinks.get_runtime_state(3)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.FAILED), "SSU3 failed")
		_runner.assert_true(3 in sinks.get_all_sink_node_ids(), "SSU3 remains in registry")
	)

	_runner.run_case("spawn_animation_gate", func() -> void:
		var sinks = SinkSystem.new()
		sinks.register_sink(4, 1, -1.0, {
			"start_state": SinkState.State.SPAWN_ANIMATING,
			"spawn_animation_complete": false,
		})
		sinks.advance(5.0)
		var runtime = sinks.get_runtime_state(4)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.SPAWN_ANIMATING), "SSU4 still animating")
		sinks.activate_sink_after_spawn(4, 2.0)
		runtime = sinks.get_runtime_state(4)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.REQUESTING), "SSU4 demanding after animation")
		_runner.assert_true(runtime.active_request_id > 0, "SSU4 request created")
		_runner.assert_true(runtime.spawn_animation_complete, "SSU4 animation complete flag")
	)

	_runner.run_case("failed_sink_not_counted_for_cap", func() -> void:
		var sinks = SinkSystem.new()
		sinks.timing.failure_countdown = 0.05
		sinks.register_sink(1, 1, 0.05)
		sinks.advance(0.1)
		sinks.advance(0.1)
		_runner.assert_eq(int(sinks.get_runtime_state(1).state), int(SinkState.State.FAILED), "SSU6 first failed")
		sinks.register_sink(2, 1, 5.0)
		_runner.assert_eq(int(sinks.get_dead_sink_count()), 1, "SSU6 one dead sink")
	)

	_runner.run_case("failed_state_serializes", func() -> void:
		var sinks = SinkSystem.new()
		sinks.timing.failure_countdown = 0.05
		sinks.register_sink(5, 1, 0.05)
		sinks.advance(0.1)
		sinks.advance(0.1)
		var data = sinks.runtime_to_dictionary(5)
		var restored = SinkSystem.new()
		restored.load_runtime_from_dictionary(data)
		var runtime = restored.get_runtime_state(5)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.FAILED), "SSU5 failed restored")
	)
