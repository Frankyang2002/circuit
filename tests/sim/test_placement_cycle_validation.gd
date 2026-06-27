extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var GraphNodeKind
var GridGraph
var GraphOpResult
var PlacementDraft
var GridGraphBinding
var PlacementController


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	if GridGraph == null or PlacementController == null:
		push_error("Cycle validation test dependencies failed to load.")
		_runner.failures += 1
		return _result()

	_run_weak_component_no_cycle_tests()
	_run_directed_cycle_tests()
	_run_wire_midpoint_attachment_tests()
	_run_long_multicell_tests()
	_run_nearby_unconnected_tests()
	_run_wire_to_wire_connect_tests()

	_runner.summary("Placement cycle validation tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	var graph_dir := root_dir.path_join("scripts/sim/graph/")
	var sim_dir := root_dir.path_join("scripts/sim/")

	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	GraphOpResult = load(graph_dir.path_join("graph_op_result.gd"))
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	PlacementDraft = load(sim_dir.path_join("placement_draft.gd"))
	GridGraphBinding = load(sim_dir.path_join("grid_graph_binding.gd"))
	PlacementController = load(sim_dir.path_join("placement_controller.gd"))


func _harness():
	var sim = {
		"graph": GridGraph.new(),
		"binding": GridGraphBinding.new(),
	}
	sim.placement = PlacementController.new(sim)
	sim.placement.test_wire_inventory = 100
	sim.placement.test_spatial_grid = {}
	return sim


func _mark_wire_cells(sim, cells: Array) -> void:
	for cell in cells:
		sim.placement.test_spatial_grid[sim.placement._cell_key(cell)] = {"kind": "wire"}


func _draft_node_to_node(
	start_node_id: int,
	end_node_id: int,
	start_cell: Vector3i,
	end_cell: Vector3i,
	path_cells: Array,
) -> RefCounted:
	var draft = PlacementDraft.new()
	draft.is_active = true
	draft.layer = 0
	draft.start_kind = PlacementDraft.EndpointKind.NODE
	draft.end_kind = PlacementDraft.EndpointKind.NODE
	draft.start_node_id = start_node_id
	draft.end_node_id = end_node_id
	draft.start_cell = start_cell
	draft.end_cell = end_cell
	draft.draft_cells = _path(path_cells)
	return draft


func _run_weak_component_no_cycle_tests() -> void:
	_runner.run_case("weak_component_no_directed_cycle", func() -> void:
		var sim = _harness()
		var a = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 0, 0))
		var b = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
		var c = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 0, 0))
		sim.graph.add_edge(
			a.node_id,
			b.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
		)
		sim.graph.add_edge(
			b.node_id,
			c.node_id,
			_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
		)

		_runner.assert_true(
			sim.graph.are_in_same_weak_component(a.node_id, c.node_id),
			"CV1 endpoints share weak component",
		)

		var shortcut = sim.graph.validate_add_edge(
			a.node_id,
			c.node_id,
			_path([
				Vector3i(0, 0, 0),
				Vector3i(1, 1, 0),
				Vector3i(2, 1, 0),
				Vector3i(3, 1, 0),
				Vector3i(4, 0, 0),
			]),
		)
		_runner.assert_true(shortcut.ok, "CV1 geometric shortcut allowed without directed cycle")
		_runner.assert_true(
			shortcut.directed_reverse_node_path.is_empty(),
			"CV1 no directed reverse path",
		)

		var draft = _draft_node_to_node(
			a.node_id,
			c.node_id,
			Vector3i(0, 0, 0),
			Vector3i(4, 0, 0),
			[
				Vector3i(1, 1, 0),
				Vector3i(2, 1, 0),
				Vector3i(3, 1, 0),
				Vector3i(4, 0, 0),
			],
		)
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_true(preview.ok, "CV1 placement preview ok for geometric shortcut")
	)


func _run_directed_cycle_tests() -> void:
	_runner.run_case("directed_cycle_rejected", func() -> void:
		var sim = _harness()
		var a = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 0, 0))
		var b = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
		var c = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 0, 0))
		sim.graph.add_edge(
			a.node_id,
			b.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
		)
		sim.graph.add_edge(
			b.node_id,
			c.node_id,
			_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
		)

		var cycle = sim.graph.validate_add_edge(
			c.node_id,
			a.node_id,
			_path([
				Vector3i(4, 0, 0),
				Vector3i(4, 1, 0),
				Vector3i(0, 1, 0),
				Vector3i(0, 0, 0),
			]),
		)
		_runner.assert_true(cycle.ok, "CV2 directed cycle allowed in permissive placement")

		var draft = _draft_node_to_node(
			c.node_id,
			a.node_id,
			Vector3i(4, 0, 0),
			Vector3i(0, 0, 0),
			[
				Vector3i(4, 1, 0),
				Vector3i(3, 1, 0),
				Vector3i(2, 1, 0),
				Vector3i(1, 1, 0),
				Vector3i(0, 1, 0),
				Vector3i(0, 0, 0),
			],
		)
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_true(preview.ok, "CV2 placement preview allows directed cycle")
	)


func _run_wire_midpoint_attachment_tests() -> void:
	_runner.run_case("wire_midpoint_split_vs_occupied", func() -> void:
		var sim = _harness()
		var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var s = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
		var branch_sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 2, 0))
		var trunk = sim.graph.add_edge(
			g.node_id,
			s.node_id,
			_path([
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
				Vector3i(5, 0, 0),
				Vector3i(6, 0, 0),
			]),
		)
		_mark_wire_cells(
			sim,
			[
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
				Vector3i(5, 0, 0),
			],
		)

		var branch_draft = PlacementDraft.new()
		branch_draft.is_active = true
		branch_draft.layer = 0
		branch_draft.start_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
		branch_draft.end_kind = PlacementDraft.EndpointKind.NODE
		branch_draft.start_edge_id = trunk.edge_id
		branch_draft.start_cell = Vector3i(3, 0, 0)
		branch_draft.end_node_id = branch_sink.node_id
		branch_draft.end_cell = Vector3i(3, 2, 0)
		branch_draft.draft_cells = _path([
			Vector3i(3, 0, 0),
			Vector3i(3, 1, 0),
			Vector3i(3, 2, 0),
		])
		var split_preview = sim.placement.preview_commit(branch_draft)
		_runner.assert_true(split_preview.ok, "CV3 wire interior split attachment allowed")
		_runner.assert_true(
			split_preview.code != GraphOpResult.Code.CYCLE_DETECTED,
			"CV3 split is not a cycle rejection",
		)

		var occupied_draft = _draft_node_to_node(
			g.node_id,
			branch_sink.node_id,
			Vector3i(0, 0, 0),
			Vector3i(3, 2, 0),
			[
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(3, 1, 0),
				Vector3i(3, 2, 0),
			],
		)
		var occupied_preview = sim.placement.preview_commit(occupied_draft)
		_runner.assert_true(occupied_preview.ok, "CV3 routing through occupied interior allowed")
	)


func _run_long_multicell_tests() -> void:
	_runner.run_case("long_multicell_no_false_cycle", func() -> void:
		var sim = _harness()
		var start = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var end = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(10, 0, 0))
		var path_cells: Array = []
		for x in range(1, 11):
			path_cells.append(Vector3i(x, 0, 0))

		var draft = _draft_node_to_node(
			start.node_id,
			end.node_id,
			Vector3i(0, 0, 0),
			Vector3i(10, 0, 0),
			path_cells,
		)
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_true(preview.ok, "CV4 long multi-cell path accepted")
		_runner.assert_eq(preview.grid_path.size(), 11, "CV4 full grid path length")

		var commit = sim.placement.commit_draft(draft)
		_runner.assert_true(commit.ok, "CV4 long multi-cell path committed")
	)


func _run_nearby_unconnected_tests() -> void:
	_runner.run_case("nearby_unconnected_cells", func() -> void:
		var sim = _harness()
		var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var s1 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var s2 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 4, 0))
		var trunk = sim.graph.add_edge(
			g.node_id,
			s1.node_id,
			_path([
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
			]),
		)
		_mark_wire_cells(
			sim,
			[Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)],
		)

		var draft = _draft_node_to_node(
			g.node_id,
			s2.node_id,
			Vector3i(0, 0, 0),
			Vector3i(4, 4, 0),
			[
				Vector3i(0, 1, 0),
				Vector3i(0, 2, 0),
				Vector3i(0, 3, 0),
				Vector3i(0, 4, 0),
				Vector3i(1, 4, 0),
				Vector3i(2, 4, 0),
				Vector3i(3, 4, 0),
				Vector3i(4, 4, 0),
			],
		)
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_true(preview.ok, "CV5 nearby parallel wire path allowed")
		_runner.assert_true(
			preview.code != GraphOpResult.Code.CYCLE_DETECTED,
			"CV5 nearby path is not rejected as cycle",
		)
		_runner.assert_false(
			sim.graph.is_reachable(s2.node_id, g.node_id),
			"CV5 no directed path from new endpoint back to source",
		)
	)


func _run_wire_to_wire_connect_tests() -> void:
	_runner.run_case("wire_to_wire_connect", func() -> void:
		var sim = _harness()
		var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(-2, 0, 0))
		var s1 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var s2 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(-1, 2, 0))
		var edge_a = sim.graph.add_edge(
			g.node_id,
			s1.node_id,
			_path([
				Vector3i(-2, 0, 0),
				Vector3i(-1, 0, 0),
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
			]),
		)
		var edge_b = sim.graph.add_edge(
			g.node_id,
			s2.node_id,
			_path([
				Vector3i(-2, 0, 0),
				Vector3i(-1, 0, 0),
				Vector3i(-1, 1, 0),
				Vector3i(-1, 2, 0),
			]),
		)
		_runner.assert_true(edge_a.ok and edge_b.ok, "CV6 setup edges")

		var cross_draft = PlacementDraft.new()
		cross_draft.is_active = true
		cross_draft.layer = 0
		cross_draft.start_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
		cross_draft.end_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
		cross_draft.start_edge_id = edge_b.edge_id
		cross_draft.end_edge_id = edge_a.edge_id
		cross_draft.start_cell = Vector3i(-1, 0, 0)
		cross_draft.end_cell = Vector3i(1, 0, 0)
		cross_draft.draft_cells = _path([
			Vector3i(-1, 0, 0),
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
		])
		var cross_preview = sim.placement.preview_commit(cross_draft)
		_runner.assert_true(cross_preview.ok, "CV6 cross-wire interior connect allowed")

		var same_draft = PlacementDraft.new()
		same_draft.is_active = true
		same_draft.layer = 0
		same_draft.start_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
		same_draft.end_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
		same_draft.start_edge_id = edge_a.edge_id
		same_draft.end_edge_id = edge_a.edge_id
		same_draft.start_cell = Vector3i(1, 0, 0)
		same_draft.end_cell = Vector3i(2, 0, 0)
		same_draft.draft_cells = _path([
			Vector3i(1, 0, 0),
			Vector3i(2, 0, 0),
		])
		var same_preview = sim.placement.preview_commit(same_draft)
		_runner.assert_true(same_preview.ok, "CV6 same-wire interior connect allowed")
	)


func _path(cells: Array) -> Array[Vector3i]:
	var typed: Array[Vector3i] = []
	for cell in cells:
		typed.append(cell)
	return typed
