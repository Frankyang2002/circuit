extends RefCounted

var _failures: int = 0
var _tests_run: int = 0
var _tests_started: int = 0
var _tests_completed: int = 0

var GraphNodeKind
var GridGraph
var GraphOpResult
var PlacementDraft
var GridGraphBinding
var PlacementController


func run_all() -> Dictionary:
	_load_scripts()
	if GridGraph == null or PlacementController == null:
		push_error("Placement test dependencies failed to load.")
		return {"failures": 1, "tests_started": 1, "tests_completed": 0}
	_failures = 0
	_tests_run = 0
	_tests_started = 0
	_tests_completed = 0

	_run_case(Callable(self, "_run_node_to_node_tests"))
	_run_case(Callable(self, "_run_wire_endpoint_tests"))
	_run_case(Callable(self, "_run_rejection_tests"))
	_run_case(Callable(self, "_run_delete_and_junction_tests"))
	_run_case(Callable(self, "_run_binding_tests"))
	_run_case(Callable(self, "_run_base_only_tests"))

	print("Placement tests: ran %d, failures %d." % [_tests_run, _failures])
	return {
		"failures": _failures,
		"tests_started": _tests_started,
		"tests_completed": _tests_completed,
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


func _run_node_to_node_tests() -> void:
	var sim = _harness()
	var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var s = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
	var draft = PlacementDraft.new()
	draft.is_active = true
	draft.layer = 0
	draft.start_kind = PlacementDraft.EndpointKind.NODE
	draft.end_kind = PlacementDraft.EndpointKind.NODE
	draft.start_node_id = g.node_id
	draft.end_node_id = s.node_id
	draft.start_cell = Vector3i(0, 0, 0)
	draft.end_cell = Vector3i(3, 0, 0)
	draft.draft_cells = _path([Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])

	var result = sim.placement.commit_draft(draft)
	_assert_true(result.ok, "P1 node to node commit")
	_assert_eq(sim.graph.get_all_edge_ids().size(), 1, "P1 one logical edge")
	_assert_eq(sim.placement.test_wire_inventory, 18, "P1 inventory decremented once per interior cell")


func _run_wire_endpoint_tests() -> void:
	var sim = _harness()
	var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var s1 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
	var s2 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 2, 0))
	var trunk = sim.graph.add_edge(
		g.node_id,
		s1.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0)]),
	)
	for cell in [Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0)]:
		sim.placement.test_spatial_grid[sim.placement._cell_key(cell)] = {"kind": "wire"}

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
	_assert_true(branch_result.ok, "P2 wire interior to node")
	_assert_eq(sim.graph.get_all_edge_ids().size(), 3, "P2 split plus branch edges")

	var sim_b = _harness()
	var gen = sim_b.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = sim_b.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
	var gen2 = sim_b.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 2, 0))
	var edge = sim_b.graph.add_edge(
		gen.node_id,
		sink.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0)]),
	)
	for cell in [Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0)]:
		sim_b.placement.test_spatial_grid[sim_b.placement._cell_key(cell)] = {"kind": "wire"}

	var merge_draft = PlacementDraft.new()
	merge_draft.is_active = true
	merge_draft.layer = 0
	merge_draft.start_kind = PlacementDraft.EndpointKind.NODE
	merge_draft.end_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
	merge_draft.start_node_id = gen2.node_id
	merge_draft.end_edge_id = edge.edge_id
	merge_draft.start_cell = Vector3i(0, 2, 0)
	merge_draft.end_cell = Vector3i(3, 0, 0)
	merge_draft.draft_cells = _path([Vector3i(0, 2, 0), Vector3i(1, 2, 0), Vector3i(2, 2, 0), Vector3i(3, 2, 0), Vector3i(3, 1, 0), Vector3i(3, 0, 0)])
	var merge_result = sim_b.placement.commit_draft(merge_draft)
	_assert_true(merge_result.ok, "P3 node to wire interior")


func _run_rejection_tests() -> void:
	var sim = _harness()
	var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var s1 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	var s2 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 2, 0))
	var edge = sim.graph.add_edge(
		g.node_id,
		s1.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
	)
	for cell in [Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]:
		sim.placement.test_spatial_grid[sim.placement._cell_key(cell)] = {"kind": "wire"}

	var interior_draft = PlacementDraft.new()
	interior_draft.is_active = true
	interior_draft.layer = 0
	interior_draft.start_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
	interior_draft.end_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
	interior_draft.start_edge_id = edge.edge_id
	interior_draft.end_edge_id = edge.edge_id
	interior_draft.start_cell = Vector3i(1, 0, 0)
	interior_draft.end_cell = Vector3i(3, 0, 0)
	interior_draft.draft_cells = _path([Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
	var reject = sim.placement.commit_draft(interior_draft)
	_assert_false(reject.ok, "P4 wire interior to wire interior rejected")
	_assert_eq(
		reject.code,
		GraphOpResult.Code.WIRE_INTERIOR_TO_WIRE_INTERIOR,
		"P4 wire interior code",
	)
	_assert_eq(sim.graph.get_all_edge_ids().size(), 1, "P4 graph unchanged")
	_assert_eq(sim.placement.test_wire_inventory, 20, "P4 inventory unchanged")

	var before_edges = sim.graph.get_all_edge_ids().size()
	var before_grid = sim.placement.test_spatial_grid.duplicate()
	var failed_branch = sim.graph.split_and_add_edge(
		edge.edge_id,
		Vector3i(9, 9, 0),
		GridGraph.SplitDirection.BRANCH_OUT,
		s2.node_id,
		_path([Vector3i(9, 9, 0), Vector3i(9, 10, 0), Vector3i(2, 2, 0)]),
	)
	_assert_false(failed_branch.ok, "P5 failed branch rejected")
	_assert_eq(sim.graph.get_all_edge_ids().size(), before_edges, "P5 graph unchanged on failed branch")
	_assert_eq(sim.placement.test_spatial_grid, before_grid, "P5 visuals unchanged on failed branch")


func _run_delete_and_junction_tests() -> void:
	var sim = _harness()
	var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var s = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	var edge = sim.graph.add_edge(
		g.node_id,
		s.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
	)
	for cell in [Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]:
		sim.placement.test_spatial_grid[sim.placement._cell_key(cell)] = {"kind": "wire"}
	sim.binding.bind_edge_wires(edge.edge_id, [])

	sim.placement.highlight_logical_edge(edge.edge_id)
	var delete_result = sim.placement.delete_connection_at_cell(Vector3i(2, 0, 0))
	_assert_true(delete_result.ok, "P7 delete interior cell removes edge")
	_assert_eq(sim.graph.get_all_edge_ids().size(), 0, "P7 graph edge removed")
	_assert_eq(sim.placement.test_wire_inventory, 23, "P7 inventory restored")

	var sim_b = _harness()
	var gen = sim_b.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var junction = sim_b.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
	var sink = sim_b.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	sim_b.graph.add_edge(
		gen.node_id,
		junction.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
	)
	var edge_b = sim_b.graph.add_edge(
		junction.node_id,
		sink.node_id,
		_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
	)
	sim_b.placement.test_spatial_grid[sim_b.placement._cell_key(Vector3i(2, 0, 0))] = {"kind": "junction"}
	sim_b.placement.delete_connection_at_cell(Vector3i(3, 0, 0))
	sim_b.placement.delete_connection_at_cell(Vector3i(1, 0, 0))
	_assert_false(sim_b.graph.has_node(junction.node_id), "P9 degree-zero junction removed")


func _run_binding_tests() -> void:
	var binding = GridGraphBinding.new()
	var EntityScript = load(ProjectSettings.globalize_path("res://").path_join("../scenes/Entities/entity.gd"))
	var node = Node2D.new()
	node.set_script(EntityScript)
	binding.bind_node(1, node)
	_assert_eq(binding.get_entity(1), node, "P8 bind node")
	node.free()
	binding.prune_dead_refs()
	_assert_null(binding.get_entity(1), "P8 weak ref cleaned")


func _run_base_only_tests() -> void:
	var sim = _harness()
	var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var s = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
	var draft = PlacementDraft.new()
	draft.is_active = true
	draft.layer = 1
	draft.start_kind = PlacementDraft.EndpointKind.NODE
	draft.end_kind = PlacementDraft.EndpointKind.NODE
	draft.start_node_id = g.node_id
	draft.end_node_id = s.node_id
	draft.draft_cells = _path([Vector3i(1, 1, 0)])
	var reject = sim.placement.commit_draft(draft)
	_assert_false(reject.ok, "P10 non-base layer rejected")
	_assert_eq(reject.code, GraphOpResult.Code.UNSUPPORTED_LAYER, "P10 unsupported layer code")
	_assert_eq(sim.placement.test_wire_inventory, 20, "P10 inventory unchanged")


func _run_case(method: Callable) -> void:
	_tests_started += 1
	method.call()
	_tests_completed += 1


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path


func _assert_true(condition: bool, test_name: String) -> void:
	_tests_run += 1
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % test_name)


func _assert_false(condition: bool, test_name: String) -> void:
	_assert_true(not condition, test_name)


func _assert_eq(actual, expected, test_name: String) -> void:
	_tests_run += 1
	if actual == expected:
		return
	_failures += 1
	push_error("FAIL: %s (expected %s, got %s)" % [test_name, str(expected), str(actual)])


func _assert_null(value, test_name: String) -> void:
	_assert_true(value == null, test_name)
