extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")
const GraphNodeKind = preload("res://scripts/sim/graph/graph_node_kind.gd")
const GraphOpResult = preload("res://scripts/sim/graph/graph_op_result.gd")
const GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
const PlacementController = preload("res://scripts/sim/placement_controller.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_reverse_overlap_tests()
	_runner.summary("Reverse wire overlap tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _harness(free_wires: bool = true, wire_inventory: int = -1):
	var wires: int = wire_inventory if wire_inventory >= 0 else 0
	var sim = SimTestFactory.make_placement_sim(wires, 0, false)
	sim.placement.placement_debug_free_wires = free_wires
	return sim


func _add_edge(sim, from_cell: Vector3i, to_cell: Vector3i, path: Array) -> void:
	var from_node = sim.graph.get_node_at_cell(from_cell)
	var to_node = sim.graph.get_node_at_cell(to_cell)
	var grid_path: Array[Vector3i] = []
	for cell in path:
		grid_path.append(cell)
	var result = sim.graph.add_edge(from_node.get_id(), to_node.get_id(), grid_path)
	_runner.assert_true(result.ok, "setup edge %s->%s" % [str(from_cell), str(to_cell)])


func _run_reverse_overlap_tests() -> void:
	_runner.run_case("graph_full_reverse_path_detected", func() -> void:
		var sim = _harness()
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		_add_edge(sim, Vector3i(0, 0, 0), Vector3i(3, 0, 0), [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		var reverse_path: Array[Vector3i] = [Vector3i(3, 0, 0), Vector3i(2, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 0, 0)]
		_runner.assert_true(sim.graph.path_has_reverse_wire_overlap(reverse_path), "RWO1 graph reverse path")
	)

	_runner.run_case("partial_reverse_overlap_rejected", func() -> void:
		var sim = _harness()
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		_add_edge(
			sim,
			Vector3i(0, 0, 0),
			Vector3i(4, 0, 0),
			[Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)],
		)
		var draft = sim.placement.begin_draft(Vector3i(4, 0, 0))
		_runner.assert_false(sim.placement.extend_draft(draft, Vector3i(3, 0, 0)), "RWO2 reverse step blocked")
		_runner.assert_eq(
			sim.placement.last_rejection_code,
			GraphOpResult.Code.REVERSE_WIRE_OVERLAP,
			"RWO2 extend rejection code",
		)
	)

	_runner.run_case("forward_overlap_not_reverse_overlap", func() -> void:
		var sim = _harness()
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		var grid_path: Array[Vector3i] = [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]
		_add_edge(sim, Vector3i(0, 0, 0), Vector3i(2, 0, 0), grid_path)
		_runner.assert_false(sim.graph.path_has_reverse_wire_overlap(grid_path), "RWO3 forward path not reverse")
		var from_node = sim.graph.get_node_at_cell(Vector3i(0, 0, 0))
		var to_node = sim.graph.get_node_at_cell(Vector3i(2, 0, 0))
		var duplicate = sim.graph.add_edge(from_node.get_id(), to_node.get_id(), grid_path.duplicate())
		_runner.assert_true(duplicate.ok, "RWO3 forward duplicate follows existing policy")
	)

	_runner.run_case("perpendicular_crossing_allowed", func() -> void:
		var sim = _harness()
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(-1, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, -1, 0))
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 1, 0))
		_add_edge(sim, Vector3i(-1, 0, 0), Vector3i(1, 0, 0), [Vector3i(-1, 0, 0), Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		var cross_path: Array[Vector3i] = [Vector3i(0, -1, 0), Vector3i(0, 0, 0), Vector3i(0, 1, 0)]
		_runner.assert_false(sim.graph.path_has_reverse_wire_overlap(cross_path), "RWO4 perpendicular crossing")
		var cross = sim.graph.validate_add_edge(
			sim.graph.get_node_at_cell(Vector3i(0, -1, 0)).get_id(),
			sim.graph.get_node_at_cell(Vector3i(0, 1, 0)).get_id(),
			cross_path,
		)
		_runner.assert_true(cross.ok, "RWO4 crossing edge valid")
	)

	_runner.run_case("shared_endpoint_allowed", func() -> void:
		var sim = _harness()
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, 2, 0))
		_add_edge(sim, Vector3i(0, 0, 0), Vector3i(2, 0, 0), [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		var branch_path: Array[Vector3i] = [Vector3i(0, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 2, 0)]
		_runner.assert_false(sim.graph.path_has_reverse_wire_overlap(branch_path), "RWO5 shared endpoint path")
	)

	_runner.run_case("branch_from_wire_allowed", func() -> void:
		var sim = _harness()
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 2, 0))
		_add_edge(sim, Vector3i(0, 0, 0), Vector3i(3, 0, 0), [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		var branch_path: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(1, 1, 0), Vector3i(1, 2, 0)]
		_runner.assert_false(sim.graph.path_has_reverse_wire_overlap(branch_path), "RWO6 branch path")
	)

	_runner.run_case("merge_into_wire_allowed", func() -> void:
		var sim = _harness()
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(1, 2, 0))
		_add_edge(sim, Vector3i(0, 0, 0), Vector3i(3, 0, 0), [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		var merge_path: Array[Vector3i] = [Vector3i(1, 2, 0), Vector3i(1, 1, 0), Vector3i(1, 0, 0)]
		_runner.assert_false(sim.graph.path_has_reverse_wire_overlap(merge_path), "RWO7 merge path")
	)

	_runner.run_case("rejected_reverse_consumes_no_inventory", func() -> void:
		var sim = _harness(false, 5)
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(sim, Vector3i(0, 0, 0), Vector3i(2, 0, 0), [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		var before: int = sim.upgrade_service.get_wire_length_available()
		var draft = sim.placement.begin_draft(Vector3i(2, 0, 0))
		_runner.assert_false(sim.placement.extend_draft(draft, Vector3i(1, 0, 0)), "RWO8 reverse extend blocked")
		_runner.assert_eq(sim.upgrade_service.get_wire_length_available(), before, "RWO8 inventory unchanged")
	)

	_runner.run_case("preview_state_reports_reverse_overlap", func() -> void:
		var sim = _harness()
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(sim, Vector3i(0, 0, 0), Vector3i(2, 0, 0), [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		var draft = sim.placement.begin_draft(Vector3i(2, 0, 0))
		var state: Dictionary = sim.placement.get_draft_preview_state(draft, Vector3i(1, 0, 0))
		_runner.assert_true(state.get("blocked_by_reverse_overlap", false), "RWO9 preview blocked flag")
		_runner.assert_eq(
			int(state.get("preview_rejection_code", GraphOpResult.Code.OK)),
			GraphOpResult.Code.REVERSE_WIRE_OVERLAP,
			"RWO9 preview rejection code",
		)
	)
