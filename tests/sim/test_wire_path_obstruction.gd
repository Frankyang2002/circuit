extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")
const GraphNodeKind = preload("res://scripts/sim/graph/graph_node_kind.gd")
const PlacementDraft = preload("res://scripts/sim/placement_draft.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_obstruction_tests()
	_run_preview_tests()
	_run_intersection_tests()
	_runner.summary("Wire path obstruction tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _harness():
	return SimTestFactory.make_placement_sim(20, 0, false)


func _draft_node_to_node(sim, start_id: int, end_id: int, cells: Array) -> PlacementDraft:
	var start_node = sim.graph.get_node(start_id)
	var end_node = sim.graph.get_node(end_id)
	var draft = PlacementDraft.new()
	draft.is_active = true
	draft.layer = 0
	draft.start_kind = PlacementDraft.EndpointKind.NODE
	draft.end_kind = PlacementDraft.EndpointKind.NODE
	draft.start_node_id = start_id
	draft.end_node_id = end_id
	draft.start_cell = start_node.get_anchor_cell()
	draft.end_cell = end_node.get_anchor_cell()
	draft.draft_cells = SimTestFactory.typed_path(cells)
	return draft


func _run_obstruction_tests() -> void:
	_runner.run_case("wire_cannot_pass_through_sink", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var _mid_sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		var target = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var draft = _draft_node_to_node(
			sim,
			gen.node_id,
			target.node_id,
			[Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)],
		)
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_false(preview.ok, "WPO1 pass-through sink rejected")
	)

	_runner.run_case("wire_cannot_pass_through_transformer", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var _tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var draft = _draft_node_to_node(
			sim,
			gen.node_id,
			sink.node_id,
			[Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)],
		)
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_false(preview.ok, "WPO2 pass-through transformer rejected")
	)

	_runner.run_case("wire_cannot_pass_through_generator", func() -> void:
		var sim = _harness()
		var gen_a = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var _gen_b = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(2, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var draft = _draft_node_to_node(
			sim,
			gen_a.node_id,
			sink.node_id,
			[Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)],
		)
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_false(preview.ok, "WPO3 pass-through generator rejected")
	)

	_runner.run_case("wire_can_terminate_on_transformer", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var draft = _draft_node_to_node(sim, gen.node_id, tx.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_true(preview.ok, "WPO4 direct transformer connection allowed")
	)

	_runner.run_case("second_wire_can_start_at_transformer", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		sim.graph.add_edge(gen.node_id, tx.node_id, SimTestFactory.typed_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]))
		var draft = _draft_node_to_node(sim, tx.node_id, sink.node_id, [Vector3i(3, 0, 0), Vector3i(4, 0, 0)])
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_true(preview.ok, "WPO5 transformer to sink allowed")
	)

	_runner.run_case("invalid_pass_through_consumes_no_wire_inventory", func() -> void:
		var sim = _harness()
		SimTestFactory.set_wire_length(sim, 2)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var _tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var draft = _draft_node_to_node(
			sim,
			gen.node_id,
			sink.node_id,
			[Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)],
		)
		var before: int = SimTestFactory.wire_length(sim)
		var commit = sim.placement.commit_draft(draft)
		_runner.assert_false(commit.ok, "WPO7 commit rejected")
		_runner.assert_eq(SimTestFactory.wire_length(sim), before, "WPO7 inventory unchanged")
	)


func _run_preview_tests() -> void:
	_runner.run_case("preview_blocks_at_first_obstruction", func() -> void:
		var sim = _harness()
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var draft = sim.placement.begin_draft(Vector3i(0, 0, 0))
		_runner.assert_true(sim.placement.extend_draft(draft, Vector3i(1, 0, 0)), "WPO8 reach cell before transformer")
		_runner.assert_true(sim.placement.extend_draft(draft, Vector3i(2, 0, 0)), "WPO8 may terminate on transformer")
		var preview_state = sim.placement.get_draft_preview_state(draft, Vector3i(3, 0, 0))
		_runner.assert_true(
			preview_state.get("blocked_by_obstruction", false),
			"WPO8 preview blocked beyond transformer",
		)
		_runner.assert_eq(preview_state.get("blocked_endpoint"), Vector3i(3, 0, 0), "WPO8 blocked endpoint is cell past transformer")
	)

	_runner.run_case("extend_draft_stops_at_obstruction", func() -> void:
		var sim = _harness()
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var draft = sim.placement.begin_draft(Vector3i(0, 0, 0))
		_runner.assert_true(sim.placement.extend_draft(draft, Vector3i(1, 0, 0)), "WPO8b reach cell before transformer")
		_runner.assert_true(sim.placement.extend_draft(draft, Vector3i(2, 0, 0)), "WPO8b may terminate on transformer")
		var cells_before: int = draft.draft_cells.size()
		var extended: bool = sim.placement.extend_draft(draft, Vector3i(3, 0, 0))
		_runner.assert_false(extended, "WPO8b cannot extend through transformer")
		_runner.assert_eq(draft.draft_cells.size(), cells_before, "WPO8b draft unchanged after blocked extend")
	)


func _run_intersection_tests() -> void:
	_runner.run_case("perpendicular_wire_intersection_still_allowed", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		sim.graph.add_edge(
			gen.node_id,
			sink.node_id,
			SimTestFactory.typed_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
		)
		var branch_gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(2, -2, 0))
		var branch_sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 2, 0))
		var draft = _draft_node_to_node(
			sim,
			branch_gen.node_id,
			branch_sink.node_id,
			[Vector3i(2, -1, 0), Vector3i(2, 0, 0), Vector3i(2, 1, 0), Vector3i(2, 2, 0)],
		)
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_true(preview.ok, "WPO9 perpendicular intersection allowed")
		_runner.assert_eq(preview.message, "auto_junctions", "WPO9 auto-junction transaction")
		var commit = sim.placement.commit_draft(draft)
		_runner.assert_true(commit.ok, "WPO9 perpendicular intersection commits")
		var junction = sim.graph.get_node_at_cell(Vector3i(2, 0, 0))
		_runner.assert_true(junction != null, "WPO9 junction exists at crossing")
		_runner.assert_eq(junction.get_kind(), GraphNodeKind.Kind.JUNCTION, "WPO9 crossing is a junction node")
		_runner.assert_eq(
			sim.graph.find_interior_wire_cell_edge_id(Vector3i(2, 0, 0)),
			-1,
			"WPO9 crossing is no longer an interior cell",
		)
		_runner.assert_eq(sim.graph.get_all_edge_ids().size(), 4, "WPO9 original split plus two new edges")
		_runner.assert_true(
			sim.graph.get_outgoing_edge_ids(junction.get_id()).size() >= 2,
			"WPO9 junction has outgoing routes",
		)
		_runner.assert_true(
			sim.graph.get_incoming_edge_ids(junction.get_id()).size() >= 2,
			"WPO9 junction has incoming routes",
		)
	)

	_runner.run_case("drag_along_existing_wire_creates_entry_and_exit_junctions", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		sim.graph.add_edge(
			gen.node_id,
			sink.node_id,
			SimTestFactory.typed_path([
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
			]),
		)
		var branch_gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(2, -2, 0))
		var branch_sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 2, 0))
		var draft = _draft_node_to_node(
			sim,
			branch_gen.node_id,
			branch_sink.node_id,
			[
				Vector3i(2, -1, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(3, 1, 0),
				Vector3i(3, 2, 0),
			],
		)
		var commit = sim.placement.commit_draft(draft)
		_runner.assert_true(commit.ok, "WPO10 follow-existing commit")
		var entry = sim.graph.get_node_at_cell(Vector3i(2, 0, 0))
		var exit = sim.graph.get_node_at_cell(Vector3i(3, 0, 0))
		_runner.assert_true(entry != null and exit != null, "WPO10 entry and exit junctions")
		_runner.assert_eq(entry.get_kind(), GraphNodeKind.Kind.JUNCTION, "WPO10 entry is junction")
		_runner.assert_eq(exit.get_kind(), GraphNodeKind.Kind.JUNCTION, "WPO10 exit is junction")
		var connecting: int = 0
		for edge_id in sim.graph.get_outgoing_edge_ids(entry.get_id()):
			var edge = sim.graph.get_edge(edge_id)
			if edge != null and edge.get_to_node_id() == exit.get_id():
				connecting += 1
		_runner.assert_eq(connecting, 1, "WPO10 no duplicate overlapping segment")
	)
