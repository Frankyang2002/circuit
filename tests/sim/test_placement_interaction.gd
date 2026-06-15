extends RefCounted

var _failures: int = 0
var _tests_run: int = 0
var _tests_started: int = 0
var _tests_completed: int = 0

var GraphNodeKind
var GridGraph
var GraphOpResult
var PlacementDraft
var PlacementSnap
var PlacementController


func run_all() -> Dictionary:
	_load_scripts()
	if PlacementController == null:
		push_error("Interaction test dependencies failed to load.")
		return {"failures": 1, "tests_started": 1, "tests_completed": 0}
	_failures = 0
	_tests_run = 0
	_tests_started = 0
	_tests_completed = 0

	_run_case(Callable(self, "_run_draft_path_tests"))
	_run_case(Callable(self, "_run_path_context_tests"))
	_run_case(Callable(self, "_run_sink_start_tests"))
	_run_case(Callable(self, "_run_snap_tests"))
	_run_case(Callable(self, "_run_cardinal_step_tests"))

	print("Interaction tests: ran %d, failures %d." % [_tests_run, _failures])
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
	PlacementSnap = load(sim_dir.path_join("placement_snap.gd"))
	PlacementController = load(sim_dir.path_join("placement_controller.gd"))


func _harness():
	var sim = {
		"graph": GridGraph.new(),
		"binding": null,
	}
	sim.placement = PlacementController.new(sim)
	return sim


func _grid_to_world(cell: Vector3i) -> Vector2:
	return Vector2(cell.x * 64.0, cell.y * 64.0)


func _world_to_grid(pos: Vector2) -> Vector3i:
	return Vector3i(int(floor(pos.x / 64.0 + 0.5)), int(floor(pos.y / 64.0 + 0.5)), 0)


func _run_draft_path_tests() -> void:
	var draft = PlacementDraft.new()
	draft.seed_start_cell(Vector3i(0, 0, 0))
	_assert_true(draft.try_extend_to(Vector3i(1, 0, 0)), "I1 extend to 1")
	_assert_true(draft.try_extend_to(Vector3i(2, 0, 0)), "I1 extend to 2")
	_assert_true(draft.try_extend_to(Vector3i(3, 0, 0)), "I1 extend to 3")
	_assert_eq(draft.preview_segment_count(), 3, "I1 preview retains three segments")

	var draft_b = PlacementDraft.new()
	draft_b.seed_start_cell(Vector3i(1, 0, 0))
	draft_b.try_extend_to(Vector3i(2, 0, 0))
	draft_b.try_extend_to(Vector3i(3, 0, 0))
	_assert_true(draft_b.try_extend_to(Vector3i(2, 0, 0)), "I2 backtrack to 2")
	_assert_eq(draft_b.get_ordered_path(), _path([Vector3i(1, 0, 0), Vector3i(2, 0, 0)]), "I2 backtrack removes final segment")
	_assert_false(draft_b.try_extend_to(Vector3i(4, 1, 0)), "I2 diagonal step rejected")


func _run_path_context_tests() -> void:
	var sim = _harness()
	var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var s = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
	var grid_path = _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])

	var first_ctx = sim.placement.path_context_at_index(grid_path, 1)
	_assert_eq(first_ctx["prev"], Vector3i(0, 0, 0), "I3 first interior prev is source anchor")
	_assert_eq(first_ctx["next"], Vector3i(2, 0, 0), "I3 first interior next")

	var last_ctx = sim.placement.path_context_at_index(grid_path, 2)
	_assert_eq(last_ctx["next"], Vector3i(3, 0, 0), "I4 last interior next is sink anchor")

	var branch_sim = _harness()
	var gen = branch_sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = branch_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
	var branch_sink = branch_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 2, 0))
	var trunk = branch_sim.graph.add_edge(
		gen.node_id,
		sink.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0)]),
	)
	var branch_path = _path([Vector3i(3, 0, 0), Vector3i(3, 1, 0), Vector3i(3, 2, 0)])
	var split_add = branch_sim.graph.split_and_add_edge(
		trunk.edge_id,
		Vector3i(3, 0, 0),
		GridGraph.SplitDirection.BRANCH_OUT,
		branch_sink.node_id,
		branch_path,
	)
	_assert_true(split_add.ok, "I5 branch setup")
	var branch_edge = branch_sim.graph.get_edge(split_add.edge_id)
	var branch_ctx = branch_sim.placement.path_context_at_index(branch_edge.get_grid_path(), 1)
	_assert_eq(branch_ctx["prev"], Vector3i(3, 0, 0), "I5 branch first interior prev is junction anchor")


func _run_sink_start_tests() -> void:
	var sim = _harness()
	sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
	var draft = sim.placement.begin_draft(Vector3i(3, 0, 0))
	_assert_false(draft.is_active, "I6 sink drag start rejected")
	_assert_eq(
		draft.reject_code,
		GraphOpResult.Code.PORT_VIOLATION,
		"I6 sink reject code",
	)


func _run_case(method: Callable) -> void:
	_tests_started += 1
	method.call()
	_tests_completed += 1


func _run_snap_tests() -> void:
	var sim = _harness()
	sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(5, 0, 0))
	sim.graph.add_edge(
		sim.graph.get_all_node_ids()[0],
		sim.graph.get_all_node_ids()[1],
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0)]),
	)

	var near_sink: Dictionary = PlacementSnap.resolve_endpoint(
		Vector2(5 * 64.0 + 10.0, 0.0),
		sim.graph,
		Callable(self, "_grid_to_world"),
		Callable(self, "_world_to_grid"),
		26.0,
	)
	_assert_true(near_sink["snapped"], "I7 snaps to nearby sink")
	_assert_eq(near_sink["cell"], Vector3i(5, 0, 0), "I7 sink cell selected")

	var far: Dictionary = PlacementSnap.resolve_endpoint(
		Vector2(5 * 64.0 + 40.0, 40.0),
		sim.graph,
		Callable(self, "_grid_to_world"),
		Callable(self, "_world_to_grid"),
		26.0,
	)
	_assert_false(far["snapped"], "I8 no snap outside threshold")

	var near_interior: Dictionary = PlacementSnap.resolve_endpoint(
		Vector2(2 * 64.0 + 8.0, 0.0),
		sim.graph,
		Callable(self, "_grid_to_world"),
		Callable(self, "_world_to_grid"),
		26.0,
	)
	_assert_true(near_interior["snapped"], "I9 snaps to interior wire")
	_assert_eq(near_interior["kind"], "interior", "I9 interior kind")

	sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
	var node_priority: Dictionary = PlacementSnap.resolve_endpoint(
		Vector2(3 * 64.0 - 10.0, 5.0),
		sim.graph,
		Callable(self, "_grid_to_world"),
		Callable(self, "_world_to_grid"),
		26.0,
	)
	_assert_eq(node_priority["kind"], "node", "I10 node priority over empty grid")


func _run_cardinal_step_tests() -> void:
	var step: Vector2i = PlacementSnap.dominant_cardinal_step(Vector2(0, 0), Vector2(40, 10))
	_assert_eq(step, Vector2i(1, 0), "I11 diagonal mouse picks dominant cardinal x")
	var step_b: Vector2i = PlacementSnap.dominant_cardinal_step(Vector2(0, 0), Vector2(10, 40))
	_assert_eq(step_b, Vector2i(0, 1), "I11 diagonal mouse picks dominant cardinal y")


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
