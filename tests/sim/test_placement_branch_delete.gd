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
		push_error("Branch delete test dependencies failed to load.")
		_runner.failures += 1
		return _result()

	_run_branch_delete_tests()
	_runner.summary("Branch delete tests")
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
	sim.placement.test_wire_inventory = 20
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
	return {
		"ok": branch_result.ok,
		"result": branch_result,
		"trunk_edge_id": trunk.edge_id,
	}


func _run_branch_delete_tests() -> void:
	_runner.run_case("branch_delete", func() -> void:
		var sim = _harness()
		var setup = _branch_setup(sim)
		_runner.assert_true(setup.ok, "BD1 branch commit succeeds")
		_runner.assert_true(sim.graph.validate_invariants().ok, "BD1 invariants after branch")
		_runner.assert_false(sim.binding.get_edge_wires(setup.trunk_edge_id).size() > 0, "BD1 old trunk binding cleared")

		var edge_ids: Array[int] = sim.graph.get_all_edge_ids()
		_runner.assert_eq(edge_ids.size(), 3, "BD1 three edges after branch")

		var upstream_id: int = sim.graph.find_interior_wire_cell_edge_id(Vector3i(1, 0, 0))
		var downstream_id: int = sim.graph.find_interior_wire_cell_edge_id(Vector3i(5, 0, 0))
		var branch_id: int = sim.graph.find_interior_wire_cell_edge_id(Vector3i(3, 1, 0))
		_runner.assert_true(upstream_id > 0, "BD2 upstream fragment resolved")
		_runner.assert_true(downstream_id > 0, "BD2 downstream fragment resolved")
		_runner.assert_true(branch_id > 0, "BD2 branch edge resolved")
		_runner.assert_true(upstream_id != downstream_id, "BD2 upstream and downstream differ")
		_runner.assert_true(branch_id != upstream_id, "BD2 branch differs from upstream")

		var inventory_before = sim.placement.test_wire_inventory
		var delete_preview = sim.placement.preview_deletion_at_cell(Vector3i(3, 1, 0))
		var branch_refund: int = 0
		var refund_map: Dictionary = sim.placement.calculate_wire_refund_for_edges(
			GraphOpResult.int_array_from(delete_preview.edge_ids)
		)
		for wire_type_key in refund_map.keys():
			branch_refund += int(refund_map[wire_type_key])
		var delete_branch = sim.placement.delete_connection_at_cell(Vector3i(3, 1, 0))
		_runner.assert_result_not_null(delete_branch, "BD3 delete branch returns result")
		_runner.assert_true(delete_branch.ok, "BD3 delete branch succeeds")
		_runner.assert_eq(
			sim.placement.test_wire_inventory,
			inventory_before + branch_refund,
			"BD3 branch delete refunds removed wire",
		)
		_runner.assert_true(branch_refund > 0, "BD3 branch refund positive")
		_runner.assert_eq(sim.graph.get_all_edge_ids().size(), 2, "BD3 two trunk fragments remain")

		var sim_b = _harness()
		_branch_setup(sim_b)
		var delete_upstream = sim_b.placement.delete_connection_at_cell(Vector3i(2, 0, 0))
		_runner.assert_true(delete_upstream.ok, "BD4 delete upstream fragment prunes orphans")
		_runner.assert_eq(sim_b.graph.get_all_edge_ids().size(), 0, "BD4 all branch fragments removed")

		var sim_c = _harness()
		_branch_setup(sim_c)
		var delete_downstream = sim_c.placement.delete_connection_at_cell(Vector3i(4, 0, 0))
		_runner.assert_true(delete_downstream.ok, "BD5 delete downstream fragment")
		_runner.assert_eq(sim_c.graph.get_all_edge_ids().size(), 2, "BD5 upstream and branch remain")

		var sim_d = _harness()
		_branch_setup(sim_d)
		sim_d.placement.delete_connection_at_cell(Vector3i(3, 1, 0))
		_runner.assert_eq(sim_d.graph.get_all_edge_ids().size(), 2, "BD6 branch-only delete leaves trunk fragments")

		var sim_e = _harness()
		_branch_setup(sim_e)
		sim_e.placement.delete_connection_at_cell(Vector3i(4, 0, 0))
		sim_e.placement.delete_connection_at_cell(Vector3i(3, 1, 0))
		_runner.assert_eq(sim_e.graph.get_all_edge_ids().size(), 0, "BD7 downstream-first delete prunes upstream")
		_runner.assert_true(sim_d.graph.validate_invariants().ok, "BD6 invariants hold")

		var sim_f = _harness()
		_branch_setup(sim_f)
		var junction_node = sim_f.graph.get_node_at_cell(Vector3i(3, 0, 0))
		_runner.assert_not_null(junction_node, "BD8 split cell is junction")
		var junction_delete = sim_f.placement.delete_connection_at_cell(Vector3i(3, 0, 0))
		_runner.assert_false(junction_delete.ok, "BD8 junction anchor delete rejected")
		_runner.assert_eq(junction_delete.code, GraphOpResult.Code.EDGE_NOT_FOUND, "BD8 junction delete code")
	)


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path
