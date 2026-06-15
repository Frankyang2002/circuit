extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var GraphNodeKind
var GridGraph
var GraphOpResult
var PlacementDraft
var PlacementController


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	if PlacementController == null:
		push_error("Inventory test dependencies failed to load.")
		_runner.failures += 1
		return _result()

	_run_inventory_preview_tests()
	_runner.summary("Inventory preview tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var tests_dir := ProjectSettings.globalize_path("res://")
	var root_dir := tests_dir.path_join("../")
	var graph_dir := root_dir.path_join("scripts/sim/graph/")
	var sim_dir := root_dir.path_join("scripts/sim/")

	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	GraphOpResult = load(graph_dir.path_join("graph_op_result.gd"))
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	PlacementDraft = load(sim_dir.path_join("placement_draft.gd"))
	PlacementController = load(sim_dir.path_join("placement_controller.gd"))


func _harness(inventory: int = 2):
	var sim = {
		"graph": GridGraph.new(),
		"binding": null,
	}
	sim.placement = PlacementController.new(sim)
	sim.placement.test_wire_inventory = inventory
	sim.placement.test_spatial_grid = {}
	sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	return sim


func _run_inventory_preview_tests() -> void:
	_runner.run_case("inventory_preview", func() -> void:
		var sim = _harness(2)
		var draft = sim.placement.begin_draft(Vector3i(0, 0, 0))
		_runner.assert_true(sim.placement.extend_draft(draft, Vector3i(1, 0, 0)), "IV1 first cell extends")
		_runner.assert_true(sim.placement.extend_draft(draft, Vector3i(2, 0, 0)), "IV1 second cell extends at limit")
		_runner.assert_false(sim.placement.extend_draft(draft, Vector3i(3, 0, 0)), "IV1 third cell blocked")
		_runner.assert_eq(
			sim.placement.last_rejection_code,
			GraphOpResult.Code.INSUFFICIENT_WIRE,
			"IV1 blocked code",
		)
		_runner.assert_eq(sim.placement.draft_wire_cost(draft), 2, "IV1 draft cost at limit")

		var preview_state: Dictionary = sim.placement.get_draft_preview_state(draft, Vector3i(3, 0, 0))
		_runner.assert_true(preview_state.get("blocked_by_inventory", false), "IV2 preview blocked at limit")
		_runner.assert_eq(preview_state["proposed_endpoint"], Vector3i.ZERO, "IV2 preview omits blocked endpoint")

		_runner.assert_true(sim.placement.extend_draft(draft, Vector3i(1, 0, 0)), "IV3 backtrack frees capacity")
		_runner.assert_true(sim.placement.extend_draft(draft, Vector3i(2, 0, 0)), "IV3 re-extend after backtrack")
		_runner.assert_false(sim.placement.extend_draft(draft, Vector3i(3, 0, 0)), "IV3 still blocked at limit")

		var sim_b = _harness(20)
		var g = sim_b.graph.get_all_node_ids()[0]
		var s1 = sim_b.graph.get_all_node_ids()[1]
		var s2 = sim_b.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 2, 0))
		var trunk = sim_b.graph.add_edge(
			g,
			s1,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
		)
		for cell in [Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]:
			sim_b.placement.test_spatial_grid[sim_b.placement._cell_key(cell)] = {"kind": "wire"}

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
		_runner.assert_eq(sim_b.placement.draft_wire_cost(branch_draft), 1, "IV4 branch charges only new cell")

		var sim_c = _harness(1)
		var generator = sim_c.graph.get_all_node_ids()[0]
		var sink = sim_c.graph.get_all_node_ids()[1]
		var over_limit = PlacementDraft.new()
		over_limit.is_active = true
		over_limit.layer = 0
		over_limit.start_kind = PlacementDraft.EndpointKind.NODE
		over_limit.end_kind = PlacementDraft.EndpointKind.NODE
		over_limit.start_node_id = generator
		over_limit.end_node_id = sink
		over_limit.start_cell = Vector3i(0, 0, 0)
		over_limit.end_cell = Vector3i(4, 0, 0)
		over_limit.draft_cells = _path([Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		var reject = sim_c.placement.preview_commit(over_limit)
		_runner.assert_result_not_null(reject, "IV5 over-limit preview returns result")
		_runner.assert_false(reject.ok, "IV5 over-limit preview rejected")
		_runner.assert_eq(reject.code, GraphOpResult.Code.INSUFFICIENT_WIRE, "IV5 over-limit code")
		_runner.assert_eq(sim_c.placement.test_wire_inventory, 1, "IV5 inventory unchanged on reject")
		_runner.assert_eq(sim_c.graph.get_all_edge_ids().size(), 0, "IV5 graph unchanged on reject")
	)


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path
