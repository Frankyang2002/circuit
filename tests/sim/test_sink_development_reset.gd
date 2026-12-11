extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const SinkDevelopmentSystem = preload("res://scripts/run/sink_development_system.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")

var _runner: TestSuiteRunner
var GridGraph
var GraphNodeKind


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_sink_development_reset_tests()
	_runner.summary("Sink development reset tests")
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


func _make_system(run_generation: int = 1) -> SinkDevelopmentSystem:
	var config = RunDefaults.mvp_config()
	var sim = _sim_stub([Vector3i(3, 0, 0)])
	var system = SinkDevelopmentSystem.new()
	system.configure(sim, config, 9, 5)
	system.reset_for_run(run_generation)
	return system


func _run_sink_development_reset_tests() -> void:
	_runner.run_case("restart_clears_preview_and_records", func() -> void:
		var system = _make_system(1)
		var cell := Vector3i(-3, 0, 0)
		var dev_id: int = system.begin_sink_development(cell, 1, 5.0)
		_runner.assert_true(dev_id >= 0, "SDR1 development started")
		_runner.assert_eq(system.get_reserved_cells().size(), 1, "SDR1 one reserved cell")
		system.reset_for_run(2)
		_runner.assert_eq(system.get_reserved_cells().size(), 0, "SDR1 no reserved after reset")
		_runner.assert_eq(system.get_run_generation(), 2, "SDR1 generation advanced")
	)

	_runner.run_case("stale_completion_ignored_after_reset", func() -> void:
		var system = _make_system(1)
		var dev_id: int = system.begin_sink_development(Vector3i(-3, 0, 0), 1, 5.0)
		system.reset_for_run(2)
		var completed: bool = system.complete_sink_development(dev_id)
		_runner.assert_false(completed, "SDR2 stale completion rejected")
	)

	_runner.run_case("stale_advance_ignored_after_reset", func() -> void:
		var system = _make_system(1)
		system.begin_sink_development(Vector3i(-3, 0, 0), 1, 0.01)
		system.reset_for_run(2)
		var completed_emitted: bool = false
		system.construction_completed.connect(func(_id, _cell, _tier) -> void:
			completed_emitted = true
		)
		system.advance(1.0)
		_runner.assert_false(completed_emitted, "SDR3 stale timer ignored")
	)

	_runner.run_case("new_preview_after_reset", func() -> void:
		var system = _make_system(1)
		system.begin_sink_development(Vector3i(-3, 0, 0), 1, 5.0)
		system.reset_for_run(2)
		var dev_id: int = system.begin_sink_development(Vector3i(-2, 0, 0), 1, 5.0)
		_runner.assert_true(dev_id >= 0, "SDR4 new development after reset")
		_runner.assert_eq(system.get_reserved_cells().size(), 1, "SDR4 one active reservation")
	)

	_runner.run_case("generation_mismatch_cancels_on_complete", func() -> void:
		var system = _make_system(1)
		var cell := Vector3i(-3, 0, 0)
		var dev_id: int = system.begin_sink_development(cell, 1, 5.0)
		_runner.assert_true(dev_id >= 0, "SDR5 development started")
		var record = system._entries[dev_id]
		record.run_generation = 0
		var completed: bool = system.complete_sink_development(dev_id)
		_runner.assert_false(completed, "SDR5 stale completion rejected")
		_runner.assert_false(system.get_reserved_cells().has(cell), "SDR5 reservation cleared")
	)
