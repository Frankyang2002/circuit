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
	if PlacementController == null:
		push_error("Orphan prune test dependencies failed to load.")
		_runner.failures += 1
		return _result()

	_run_split_context_tests()
	_run_orphan_prune_tests()
	_runner.summary("Orphan prune tests")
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


func _harness(inventory: int = 20):
	var sim = {
		"graph": GridGraph.new(),
		"binding": GridGraphBinding.new(),
	}
	sim.placement = PlacementController.new(sim)
	sim.placement.test_wire_inventory = inventory
	sim.placement.test_spatial_grid = {}
	return sim


func _branch_setup(sim) -> Dictionary:
	var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var s1 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
	var s2 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 2, 0))
	var trunk = sim.graph.add_edge(
		g.node_id,
		s1.node_id,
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
	for cell in [Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0)]:
		sim.placement.test_spatial_grid[sim.placement._cell_key(cell)] = {"kind": "wire"}
	sim.binding.bind_edge_wires(trunk.edge_id, [])

	var branch_draft = PlacementDraft.new()
	branch_draft.is_active = true
	branch_draft.layer = 0
	branch_draft.start_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
	branch_draft.end_kind = PlacementDraft.EndpointKind.NODE
	branch_draft.start_edge_id = trunk.edge_id
	branch_draft.start_cell = Vector3i(3, 0, 0)
	branch_draft.end_node_id = s2.node_id
	branch_draft.end_cell = Vector3i(3, 2, 0)
	branch_draft.draft_cells = _path([Vector3i(3, 0, 0), Vector3i(3, 1, 0), Vector3i(3, 2, 0)])
	var branch_result = sim.placement.commit_draft(branch_draft)
	var junction = sim.graph.get_node_at_cell(Vector3i(3, 0, 0))
	var junction_id: int = -1
	if junction != null:
		junction_id = junction.get_id()
	return {
		"ok": branch_result.ok,
		"result": branch_result,
		"junction_id": junction_id,
		"junction_cell": Vector3i(3, 0, 0),
		"edge_ids": sim.graph.get_all_edge_ids(),
	}


func _run_split_context_tests() -> void:
	_runner.run_case("split_context", func() -> void:
		var sim = _harness()
		var setup = _branch_setup(sim)
		_runner.assert_true(setup.ok, "OP1 branch commit succeeds")
		var junction_cell: Vector3i = setup.junction_cell

		var upstream_id: int = sim.graph.find_interior_wire_cell_edge_id(Vector3i(2, 0, 0))
		var downstream_id: int = sim.graph.find_interior_wire_cell_edge_id(Vector3i(4, 0, 0))
		var branch_id: int = sim.graph.find_interior_wire_cell_edge_id(Vector3i(3, 1, 0))
		_runner.assert_true(upstream_id > 0, "OP1 upstream edge resolved")
		_runner.assert_true(downstream_id > 0, "OP1 downstream edge resolved")
		_runner.assert_true(branch_id > 0, "OP1 branch edge resolved")

		var upstream_contexts: Array = sim.placement.wire_path_contexts_for_edge(upstream_id)
		_runner.assert_true(not upstream_contexts.is_empty(), "OP2 upstream contexts populated")
		_runner.assert_eq(
			upstream_contexts[upstream_contexts.size() - 1]["next"],
			junction_cell,
			"OP2 upstream points into junction",
		)

		var downstream_contexts: Array = sim.placement.wire_path_contexts_for_edge(downstream_id)
		_runner.assert_eq(
			downstream_contexts[0]["prev"],
			junction_cell,
			"OP3 downstream points out of junction",
		)

		var branch_contexts: Array = sim.placement.wire_path_contexts_for_edge(branch_id)
		_runner.assert_eq(
			branch_contexts[0]["prev"],
			junction_cell,
			"OP4 branch points out of junction",
		)

		_runner.assert_true(sim.graph.validate_invariants().ok, "OP5 split invariants hold")
	)


func _run_orphan_prune_tests() -> void:
	_runner.run_case("orphan_prune", func() -> void:
		var sim = _harness()
		var setup = _branch_setup(sim)
		_runner.assert_true(setup.ok, "OP6 branch setup")

		var upstream_id: int = sim.graph.find_interior_wire_cell_edge_id(Vector3i(2, 0, 0))
		var preview = sim.placement.preview_deletion_at_cell(Vector3i(2, 0, 0))
		_runner.assert_true(preview.ok, "OP7 deletion preview succeeds")
		_runner.assert_true(preview.edge_ids.size() >= 2, "OP7 preview includes orphan edges")
		_runner.assert_true(upstream_id in preview.edge_ids, "OP7 preview includes selected edge")

		var inventory_before = sim.placement.test_wire_inventory
		var delete_preview = sim.placement.preview_deletion_at_cell(Vector3i(2, 0, 0))
		var refund_total: int = 0
		var refund_map: Dictionary = sim.placement.calculate_wire_refund_for_edges(
			GraphOpResult.int_array_from(delete_preview.edge_ids)
		)
		for wire_type_key in refund_map.keys():
			refund_total += int(refund_map[wire_type_key])
		var delete_upstream = sim.placement.delete_connection_at_cell(Vector3i(2, 0, 0))
		_runner.assert_true(delete_upstream.ok, "OP8 upstream delete succeeds")
		_runner.assert_eq(sim.graph.get_all_edge_ids().size(), 0, "OP8 upstream delete prunes sink fragments")
		_runner.assert_eq(
			sim.placement.test_wire_inventory,
			inventory_before + refund_total,
			"OP8 inventory refunded on delete",
		)

		var sim_b = _harness()
		var g = sim_b.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var g2 = sim_b.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 2, 0))
		var sink = sim_b.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 1, 0))
		var junction = sim_b.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 1, 0))
		var edge_a = sim_b.graph.add_edge(
			g.node_id,
			junction.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(2, 1, 0)]),
		)
		var edge_b = sim_b.graph.add_edge(
			g2.node_id,
			junction.node_id,
			_path([Vector3i(0, 2, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0), Vector3i(2, 1, 0)]),
		)
		var edge_c = sim_b.graph.add_edge(
			junction.node_id,
			sink.node_id,
			_path([Vector3i(2, 1, 0), Vector3i(3, 1, 0), Vector3i(4, 1, 0)]),
		)
		for cell in [Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(3, 1, 0)]:
			sim_b.placement.test_spatial_grid[sim_b.placement._cell_key(cell)] = {"kind": "wire"}

		var delete_one_source = sim_b.placement.delete_connection_at_cell(Vector3i(1, 0, 0))
		_runner.assert_true(delete_one_source.ok, "OP9 alternate source keeps route")
		_runner.assert_true(sim_b.graph.has_edge(edge_c.edge_id), "OP9 sink path remains with second generator")
		_runner.assert_false(sim_b.graph.has_edge(edge_a.edge_id), "OP9 deleted source edge removed")

		var sim_c = _harness(10)
		var gen = sim_c.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var orphan_sink = sim_c.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var junction_c = sim_c.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
		sim_c.graph.add_edge(
			gen.node_id,
			junction_c.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
		)
		var dangling = sim_c.graph.add_edge(
			junction_c.node_id,
			orphan_sink.node_id,
			_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
		)
		sim_c.placement.test_spatial_grid[sim_c.placement._cell_key(Vector3i(1, 0, 0))] = {"kind": "wire"}
		sim_c.placement.test_spatial_grid[sim_c.placement._cell_key(Vector3i(3, 0, 0))] = {"kind": "wire"}
		var delete_source = sim_c.placement.delete_connection_at_cell(Vector3i(1, 0, 0))
		_runner.assert_true(delete_source.ok, "OP10 generator unreachable prune")
		_runner.assert_false(sim_c.graph.has_edge(dangling.edge_id), "OP10 sink-only fragment pruned")
		_runner.assert_false(sim_c.graph.has_node(junction_c.node_id), "OP11 degree-zero junction removed")
	)


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path
