extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const SinkAccessibilityValidator = preload("res://scripts/run/sink_accessibility_validator.gd")
const SpawnPositionFinder = preload("res://scripts/run/spawn_position_finder.gd")

var _runner: TestSuiteRunner
var GridGraph
var GraphNodeKind


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_accessibility_tests()
	_runner.summary("Sink accessibility tests")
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


func _sim_with_sinks(sink_cells: Array) -> Dictionary:
	var graph = GridGraph.new()
	var sim = {"graph": graph, "sinks": _SinkRegistryStub.new()}
	var gen = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	for cell in sink_cells:
		var sink_node = graph.add_node(GraphNodeKind.Kind.SINK, cell)
		sim.sinks.register(sink_node.node_id)
	return {"sim": sim, "graph": graph}


func _run_accessibility_tests() -> void:
	var config = RunDefaults.mvp_config()

	_runner.run_case("reachable_candidate_accepted", func() -> void:
		var ctx = _sim_with_sinks([Vector3i(3, 0, 0)])
		var validator = SinkAccessibilityValidator.new()
		validator.configure(ctx.sim, config, 9, 5)
		_runner.assert_true(validator.is_valid_sink_spawn(Vector3i(-3, 0, 0)), "SA1 reachable candidate accepted")
	)

	_runner.run_case("unreachable_candidate_rejected", func() -> void:
		var ctx = _sim_with_sinks([
			Vector3i(0, 5, 0),
			Vector3i(-1, 5, 0),
			Vector3i(1, 5, 0),
			Vector3i(0, 6, 0),
		])
		var validator = SinkAccessibilityValidator.new()
		validator.configure(ctx.sim, config, 9, 5)
		_runner.assert_false(validator.is_valid_sink_spawn(Vector3i(0, 4, 0)), "SA2 isolating candidate rejected")
	)

	_runner.run_case("enclosing_candidate_rejected", func() -> void:
		var ctx = _sim_with_sinks([
			Vector3i(0, 3, 0),
			Vector3i(1, 3, 0),
			Vector3i(-1, 3, 0),
			Vector3i(0, 4, 0),
		])
		var validator = SinkAccessibilityValidator.new()
		validator.configure(ctx.sim, config, 9, 5)
		_runner.assert_false(validator.is_valid_sink_spawn(Vector3i(0, 2, 0)), "SA3 enclosing candidate rejected")
	)

	_runner.run_case("final_square_sink_rejected", func() -> void:
		var ctx = _sim_with_sinks([
			Vector3i(0, 4, 0),
			Vector3i(1, 4, 0),
			Vector3i(-1, 4, 0),
			Vector3i(0, 5, 0),
		])
		var validator = SinkAccessibilityValidator.new()
		validator.configure(ctx.sim, config, 9, 5)
		_runner.assert_false(validator.is_valid_sink_spawn(Vector3i(0, 3, 0)), "SA4 final square sink rejected")
	)

	_runner.run_case("wires_not_permanent_blockers", func() -> void:
		var graph = GridGraph.new()
		var sim = {"graph": graph, "sinks": _SinkRegistryStub.new()}
		var gen = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		sim.sinks.register(sink.node_id)
		graph.add_edge(
			gen.node_id,
			sink.node_id,
			[_cell(0, 0, 0), _cell(1, 0, 0), _cell(2, 0, 0), _cell(3, 0, 0), _cell(4, 0, 0)],
		)
		var validator = SinkAccessibilityValidator.new()
		validator.configure(sim, config, 9, 5)
		_runner.assert_true(validator.is_valid_sink_spawn(_cell(2, 0, 0)), "SA5 wire interior traversable")
	)

	_runner.run_case("spawn_finder_rejects_reserved_cell", func() -> void:
		var ctx = _sim_with_sinks([Vector3i(3, 0, 0)])
		var finder = SpawnPositionFinder.new()
		finder.configure(ctx.sim, config, 9, 5)
		var reserved := {Vector3i(-3, 0, 0): true}
		_runner.assert_false(
			finder.is_valid_spawn_cell(Vector3i(-3, 0, 0), {}, reserved),
			"SA6 reserved development cell rejected",
		)
	)

	_runner.run_case("validation_checks_all_existing_sinks", func() -> void:
		var ctx = _sim_with_sinks([
			Vector3i(0, 5, 0),
			Vector3i(-1, 5, 0),
			Vector3i(1, 5, 0),
			Vector3i(0, 6, 0),
		])
		var validator = SinkAccessibilityValidator.new()
		validator.configure(ctx.sim, config, 9, 5)
		_runner.assert_false(validator.is_valid_sink_spawn(Vector3i(0, 4, 0)), "SA7 isolates victim sink")
	)

	_runner.run_case("spawn_finder_allows_unpathed_occupiable_cell", func() -> void:
		var ctx = _sim_with_sinks([])
		var finder = SpawnPositionFinder.new()
		finder.configure(ctx.sim, config, 5, 3)
		var walled := Vector3i(4, 2, 0)
		var extra_blocked: Dictionary = {}
		for x in range(-5, 6):
			for y in range(-3, 4):
				var cell := Vector3i(x, y, 0)
				if cell == Vector3i(0, 0, 0) or cell == walled:
					continue
				extra_blocked[cell] = true
		_runner.assert_true(
			finder.is_valid_spawn_cell(walled, {}, extra_blocked),
			"SA8 occupancy valid behind wall",
		)
		_runner.assert_false(
			finder._has_potential_generator_path(walled, {}, extra_blocked, 1),
			"SA8 walled cell is not reachable from generator",
		)
	)


func _cell(x: int, y: int, z: int) -> Vector3i:
	return Vector3i(x, y, z)


class _SinkRegistryStub:
	var _ids: Array[int] = []


	func register(sink_node_id: int) -> void:
		if sink_node_id not in _ids:
			_ids.append(sink_node_id)


	func get_all_sink_node_ids() -> Array[int]:
		return _ids.duplicate()
