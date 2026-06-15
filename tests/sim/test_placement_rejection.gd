extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")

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
		push_error("Placement rejection test dependencies failed to load.")
		_runner.failures += 1
		return _result()

	_run_cycle_typing_tests()
	_run_incomplete_draft_tests()
	_run_rejection_code_tests()
	_run_inventory_change_tests()

	_runner.summary("Rejection tests")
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


func _run_cycle_typing_tests() -> void:
	_runner.run_case("cycle_typing", func() -> void:
		var graph = GridGraph.new()
		var junction_a = graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 0, 0))
		var junction_b = graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
		var junction_c = graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 0, 0))
		graph.add_edge(
			junction_a.node_id,
			junction_b.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
		)
		graph.add_edge(
			junction_b.node_id,
			junction_c.node_id,
			_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
		)

		var cycle_info = graph.get_cycle_if_edge_added(junction_c.node_id, junction_a.node_id)
		_runner.assert_result_not_null(cycle_info, "RJ1 cycle info returns result")
		_runner.assert_false(cycle_info.ok, "RJ1 cycle info not ok")
		_runner.assert_eq(cycle_info.code, GraphOpResult.Code.CYCLE_DETECTED, "RJ1 cycle code")
		_runner.assert_typed_int_array(cycle_info.node_ids, "RJ1 cycle node_ids typed")
		_runner.assert_typed_int_array(cycle_info.cycle_edge_ids, "RJ1 cycle_edge_ids typed")
		_runner.assert_true(cycle_info.node_ids.size() >= 2, "RJ1 cycle node ring populated")
		_runner.assert_true(cycle_info.cycle_edge_ids.size() >= 2, "RJ1 cycle edges populated")

		var self_loop = graph.get_cycle_if_edge_added(junction_a.node_id, junction_a.node_id)
		_runner.assert_result_not_null(self_loop, "RJ2 self-loop returns result")
		_runner.assert_false(self_loop.ok, "RJ2 self-loop rejected")
		_runner.assert_typed_int_array(self_loop.node_ids, "RJ2 self-loop node_ids typed")
	)


func _run_incomplete_draft_tests() -> void:
	_runner.run_case("incomplete_draft", func() -> void:
		var sim = _harness()
		var generator = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))

		var draft = sim.placement.begin_draft(Vector3i(0, 0, 0))
		_runner.assert_true(draft.is_active, "RJ3 generator draft active")
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_result_not_null(preview, "RJ3 preview returns result")
		_runner.assert_false(preview.ok, "RJ3 click-release without movement rejected")
		_runner.assert_eq(
			preview.code,
			GraphOpResult.Code.INCOMPLETE_DRAFT,
			"RJ3 incomplete draft code",
		)
		_runner.assert_eq(
			sim.placement.last_rejection_code,
			GraphOpResult.Code.INCOMPLETE_DRAFT,
			"RJ3 controller tracks incomplete draft",
		)

		var inactive = PlacementDraft.new()
		inactive.is_active = false
		var inactive_preview = sim.placement.preview_commit(inactive)
		_runner.assert_result_not_null(inactive_preview, "RJ4 inactive preview returns result")
		_runner.assert_false(inactive_preview.ok, "RJ4 inactive draft rejected")
		_runner.assert_eq(
			inactive_preview.code,
			GraphOpResult.Code.INCOMPLETE_DRAFT,
			"RJ4 inactive draft code",
		)

		var same_endpoint = PlacementDraft.new()
		same_endpoint.is_active = true
		same_endpoint.layer = 0
		same_endpoint.start_kind = PlacementDraft.EndpointKind.NODE
		same_endpoint.end_kind = PlacementDraft.EndpointKind.NODE
		same_endpoint.start_node_id = generator.node_id
		same_endpoint.end_node_id = generator.node_id
		same_endpoint.start_cell = Vector3i(0, 0, 0)
		same_endpoint.end_cell = Vector3i(0, 0, 0)
		same_endpoint.seed_start_cell(Vector3i(0, 0, 0))
		var same_preview = sim.placement.preview_commit(same_endpoint)
		_runner.assert_result_not_null(same_preview, "RJ5 same endpoint preview returns result")
		_runner.assert_false(same_preview.ok, "RJ5 same endpoint rejected")
		_runner.assert_eq(
			same_preview.code,
			GraphOpResult.Code.INCOMPLETE_DRAFT,
			"RJ5 no-movement same node is incomplete draft",
		)
	)


func _run_rejection_code_tests() -> void:
	_runner.run_case("rejection_codes", func() -> void:
		var sim = _harness()
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))

		var sink_draft = sim.placement.begin_draft(Vector3i(3, 0, 0))
		_runner.assert_false(sink_draft.is_active, "RJ6 sink start inactive")
		_runner.assert_eq(
			sink_draft.reject_code,
			GraphOpResult.Code.PORT_VIOLATION,
			"RJ6 sink port violation code",
		)

		var diagonal = PlacementDraft.new()
		diagonal.is_active = true
		diagonal.layer = 0
		diagonal.start_kind = PlacementDraft.EndpointKind.NODE
		diagonal.start_node_id = sim.graph.get_all_node_ids()[0]
		diagonal.start_cell = Vector3i(0, 0, 0)
		diagonal.seed_start_cell(Vector3i(0, 0, 0))
		diagonal.draft_cells = _path([Vector3i(0, 0, 0), Vector3i(1, 1, 0)])
		diagonal.end_kind = PlacementDraft.EndpointKind.NODE
		diagonal.end_node_id = sim.graph.get_all_node_ids()[1]
		diagonal.end_cell = Vector3i(3, 0, 0)
		var diagonal_preview = sim.placement.preview_commit(diagonal)
		_runner.assert_result_not_null(diagonal_preview, "RJ7 diagonal preview returns result")
		_runner.assert_false(diagonal_preview.ok, "RJ7 diagonal path rejected")
		_runner.assert_eq(
			diagonal_preview.code,
			GraphOpResult.Code.NON_CARDINAL_STEP,
			"RJ7 non-cardinal step code",
		)

		var unsupported = PlacementDraft.new()
		unsupported.is_active = true
		unsupported.layer = 1
		unsupported.start_kind = PlacementDraft.EndpointKind.NODE
		unsupported.end_kind = PlacementDraft.EndpointKind.NODE
		unsupported.start_node_id = sim.graph.get_all_node_ids()[0]
		unsupported.end_node_id = sim.graph.get_all_node_ids()[1]
		unsupported.draft_cells = _path([Vector3i(1, 1, 0)])
		var layer_preview = sim.placement.preview_commit(unsupported)
		_runner.assert_result_not_null(layer_preview, "RJ8 layer preview returns result")
		_runner.assert_false(layer_preview.ok, "RJ8 unsupported layer rejected")
		_runner.assert_eq(
			layer_preview.code,
			GraphOpResult.Code.UNSUPPORTED_LAYER,
			"RJ8 unsupported layer code",
		)
	)


func _run_inventory_change_tests() -> void:
	_runner.run_case("inventory_changes", func() -> void:
		var sim = _harness()
		var generator = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		var before = sim.placement.test_wire_inventory

		var rejected = PlacementDraft.new()
		rejected.is_active = true
		rejected.layer = 0
		rejected.start_kind = PlacementDraft.EndpointKind.NODE
		rejected.end_kind = PlacementDraft.EndpointKind.NODE
		rejected.start_node_id = generator.node_id
		rejected.end_node_id = sink.node_id
		rejected.start_cell = Vector3i(0, 0, 0)
		rejected.end_cell = Vector3i(3, 0, 0)
		rejected.draft_cells = _path([Vector3i(1, 1, 0)])
		var reject_preview = sim.placement.preview_commit(rejected)
		_runner.assert_result_not_null(reject_preview, "RJ9 reject preview returns result")
		_runner.assert_false(reject_preview.ok, "RJ9 reject preview not ok")
		_runner.assert_eq(sim.placement.test_wire_inventory, before, "RJ9 inventory unchanged on reject")

		var draft = PlacementDraft.new()
		draft.is_active = true
		draft.layer = 0
		draft.start_kind = PlacementDraft.EndpointKind.NODE
		draft.end_kind = PlacementDraft.EndpointKind.NODE
		draft.start_node_id = generator.node_id
		draft.end_node_id = sink.node_id
		draft.start_cell = Vector3i(0, 0, 0)
		draft.end_cell = Vector3i(3, 0, 0)
		draft.draft_cells = _path([Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		var commit = sim.placement.commit_draft(draft)
		_runner.assert_result_not_null(commit, "RJ10 commit returns result")
		_runner.assert_true(commit.ok, "RJ10 commit succeeds")
		_runner.assert_eq(sim.placement.test_wire_inventory, before - 2, "RJ10 inventory decremented on commit")

		var edge_id = commit.edge_id
		var delete_result = sim.placement.delete_connection_at_cell(Vector3i(1, 0, 0))
		_runner.assert_result_not_null(delete_result, "RJ11 delete returns result")
		_runner.assert_true(delete_result.ok, "RJ11 delete succeeds")
		_runner.assert_eq(sim.placement.test_wire_inventory, before, "RJ11 inventory restored on delete")
		_runner.assert_eq(delete_result.edge_id, edge_id, "RJ11 deleted edge id tracked")
	)


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path
