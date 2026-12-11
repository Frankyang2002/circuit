extends RefCounted

var _failures: int = 0
var _tests_run: int = 0
var _tests_started: int = 0
var _tests_completed: int = 0

var GraphNodeKind
var GridGraph
var GraphOpResult
var GridGraphEdge


func run_all() -> Dictionary:
	_load_graph_scripts()
	if GridGraph == null:
		push_error("GridGraph failed to load; aborting tests.")
		return {"failures": 1, "tests_started": 1, "tests_completed": 0}
	_failures = 0
	_tests_run = 0
	_tests_started = 0
	_tests_completed = 0

	_run_case(Callable(self, "_run_node_lifecycle_tests"))
	_run_case(Callable(self, "_run_port_tests"))
	_run_case(Callable(self, "_run_path_validation_tests"))
	_run_case(Callable(self, "_run_cycle_tests"))
	_run_case(Callable(self, "_run_parallel_edge_tests"))
	_run_case(Callable(self, "_run_reachability_tests"))
	_run_case(Callable(self, "_run_split_tests"))
	_run_case(Callable(self, "_run_immutability_tests"))
	_run_case(Callable(self, "_run_id_clear_tests"))
	_run_case(Callable(self, "_run_query_tests"))
	_run_case(Callable(self, "_run_invariant_tests"))
	_run_case(Callable(self, "_run_stage1_regression_tests"))
	_run_case(Callable(self, "_run_split_and_add_tests"))

	print("Ran %d tests. Failures: %d." % [_tests_run, _failures])
	return {
		"failures": _failures,
		"tests_started": _tests_started,
		"tests_completed": _tests_completed,
	}


func _load_graph_scripts() -> void:
	var graph_dir := ProjectSettings.globalize_path("res://scripts/sim/graph/")
	var script_files := [
		"graph_node_kind.gd",
		"graph_op_result.gd",
		"grid_graph_node.gd",
		"grid_graph_edge.gd",
		"grid_graph.gd",
	]
	for script_file in script_files:
		var script_path := graph_dir.path_join(script_file)
		if load(script_path) == null:
			push_error("Failed to load graph script: %s" % script_path)

	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	GraphOpResult = load(graph_dir.path_join("graph_op_result.gd"))
	GridGraphEdge = load(graph_dir.path_join("grid_graph_edge.gd"))
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	if GridGraph == null:
		push_error("GridGraph script failed to load.")


func _graph():
	return GridGraph.new()


func _run_node_lifecycle_tests() -> void:
	var graph = _graph()

	var generator = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	_assert_true(generator.ok, "A1 generator add")
	var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	_assert_true(sink.ok, "A1 sink add")
	var transformer = graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
	_assert_true(transformer.ok, "A1 transformer add")
	var junction = graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 5, 0))
	_assert_true(junction.ok, "A1 junction add")
	_assert_eq(graph.get_all_node_ids().size(), 4, "A1 node count")
	_assert_eq(graph.get_node(generator.node_id).get_kind(), GraphNodeKind.Kind.GENERATOR, "A1 generator kind")

	var duplicate = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, 0, 0))
	_assert_false(duplicate.ok, "A2 duplicate cell rejected")
	_assert_eq(duplicate.code, GraphOpResult.Code.DUPLICATE_NODE_CELL, "A2 duplicate code")

	_assert_true(
		graph.add_edge(
			generator.node_id,
			transformer.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
		).ok,
		"A3 first edge added",
	)
	_assert_true(
		graph.add_edge(
			transformer.node_id,
			sink.node_id,
			_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
		).ok,
		"A3 second edge added",
	)
	var remove = graph.remove_node(transformer.node_id)
	_assert_true(remove.ok, "A3 remove transformer")
	_assert_eq(graph.get_all_edge_ids().size(), 0, "A3 incident edges removed")
	_assert_null(graph.get_node(transformer.node_id), "A3 removed node missing")

	var at_cell = graph.get_node_at_cell(Vector3i(0, 0, 0))
	_assert_not_null(at_cell, "A4 node at cell")
	_assert_null(graph.get_node_at_cell(Vector3i(9, 9, 0)), "A4 missing cell")


func _run_port_tests() -> void:
	## Graph `add_edge` is "permissive" for port direction, cycles, duplicates, and parallel
	## routes — it does not enforce generator/sink port invariants at commit time.
	## Both graph `_validate_path` and placement obstruction checks still reject paths that
	## pass through unrelated infrastructure (`PATH_THROUGH_INFRASTRUCTURE`).
	var graph = _graph()
	var generator = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	var transformer = graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(0, 3, 0))
	var junction = graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(3, 0, 0))

	## Route around the junction at (3, 0); permissive here means incoming-to-generator ports.
	var into_generator = graph.add_edge(
		sink.node_id,
		generator.node_id,
		_path([
			Vector3i(4, 0, 0),
			Vector3i(4, 1, 0),
			Vector3i(3, 1, 0),
			Vector3i(2, 1, 0),
			Vector3i(1, 1, 0),
			Vector3i(0, 1, 0),
			Vector3i(0, 0, 0),
		]),
	)
	_assert_true(into_generator.ok, "B1 edge into generator allowed in permissive placement")

	var out_of_sink = graph.add_edge(
		sink.node_id,
		junction.node_id,
		_path([Vector3i(4, 0, 0), Vector3i(3, 0, 0)]),
	)
	_assert_true(out_of_sink.ok, "B2 edge out of sink allowed in permissive placement")

	var transformer_path = graph.add_edge(
		generator.node_id,
		transformer.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 2, 0), Vector3i(0, 3, 0)]),
	)
	_assert_true(transformer_path.ok, "B4 transformer incoming allowed")
	var transformer_out = graph.add_edge(
		transformer.node_id,
		sink.node_id,
		_path([Vector3i(0, 3, 0), Vector3i(1, 2, 0), Vector3i(2, 1, 0), Vector3i(3, 1, 0), Vector3i(4, 0, 0)]),
	)
	_assert_true(transformer_out.ok, "B4 transformer outgoing allowed")
	var junction_in = graph.add_edge(
		generator.node_id,
		junction.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
	)
	_assert_true(junction_in.ok, "B4 junction incoming allowed")


func _run_path_validation_tests() -> void:
	var graph = _graph()
	var generator = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))

	var empty = graph.add_edge(generator.node_id, sink.node_id, _path([]))
	_assert_false(empty.ok, "C1 empty path rejected")

	var wrong_endpoints = graph.add_edge(
		generator.node_id,
		sink.node_id,
		_path([Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
	)
	_assert_false(wrong_endpoints.ok, "C1 wrong start rejected")

	var non_adjacent = graph.add_edge(
		generator.node_id,
		sink.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
	)
	_assert_false(non_adjacent.ok, "C1 non-adjacent rejected")

	var first = graph.add_edge(
		generator.node_id,
		sink.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
	)
	_assert_true(first.ok, "C2 first edge added")

	var conflict = graph.add_edge(
		generator.node_id,
		sink.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 1, 0), Vector3i(3, 0, 0)]),
	)
	_assert_true(conflict.ok, "C2 overlapping interior path allowed in permissive placement")

	var graph_b = _graph()
	var generator_b = graph_b.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var junction = graph_b.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
	var sink_b = graph_b.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	graph_b.add_edge(
		generator_b.node_id,
		junction.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
	)
	var shared_junction = graph_b.add_edge(
		junction.node_id,
		sink_b.node_id,
		_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
	)
	_assert_true(shared_junction.ok, "C3 shared junction endpoint allowed")

	var graph_c = _graph()
	var g = graph_c.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var s = graph_c.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	var path_a = _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)])
	var path_b = _path([Vector3i(0, 0, 0), Vector3i(1, 1, 0), Vector3i(2, 1, 0), Vector3i(3, 1, 0), Vector3i(4, 0, 0)])
	_assert_true(graph_c.add_edge(g.node_id, s.node_id, path_a).ok, "C4 geometric crossing path A")
	_assert_true(graph_c.add_edge(g.node_id, s.node_id, path_b).ok, "C4 geometric crossing path B")
	_assert_eq(graph_c.get_all_edge_ids().size(), 2, "C4 both geometric-crossing edges allowed")


func _run_cycle_tests() -> void:
	var graph = _graph()
	var junction_a = graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 0, 0))
	var junction_b = graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
	var junction_c = graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 0, 0))
	_assert_true(
		graph.add_edge(
			junction_a.node_id,
			junction_b.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
		).ok,
		"D setup edge ab",
	)
	_assert_true(
		graph.add_edge(
			junction_b.node_id,
			junction_c.node_id,
			_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
		).ok,
		"D setup edge bc",
	)

	var shortcut_graph = _graph()
	var shortcut_a = shortcut_graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 0, 0))
	var shortcut_b = shortcut_graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
	var shortcut_c = shortcut_graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 0, 0))
	shortcut_graph.add_edge(
		shortcut_a.node_id,
		shortcut_b.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
	)
	shortcut_graph.add_edge(
		shortcut_b.node_id,
		shortcut_c.node_id,
		_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
	)
	var shortcut = shortcut_graph.add_edge(
		shortcut_a.node_id,
		shortcut_c.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 1, 0), Vector3i(2, 1, 0), Vector3i(3, 1, 0), Vector3i(4, 0, 0)]),
	)
	_assert_true(shortcut.ok, "D1 distinct shortcut does not create cycle")

	var reverse = graph.add_edge(
		junction_c.node_id,
		junction_a.node_id,
		_path([Vector3i(4, 0, 0), Vector3i(4, 1, 0), Vector3i(3, 1, 0), Vector3i(2, 1, 0), Vector3i(1, 1, 0), Vector3i(0, 1, 0), Vector3i(0, 0, 0)]),
	)
	_assert_true(reverse.ok, "D2 reverse edge allowed in permissive placement")
	_assert_true(graph.would_create_cycle(junction_c.node_id, junction_a.node_id), "D4 would_create_cycle")

	var cycle_info = graph.get_cycle_if_edge_added(junction_c.node_id, junction_a.node_id)
	_assert_false(cycle_info.ok, "D5 cycle info not ok")
	_assert_true(cycle_info.node_ids.size() >= 3, "D5 cycle node ring")
	_assert_true(cycle_info.cycle_edge_ids.size() >= 2, "D5 existing cycle edges")
	_assert_false(_array_contains(cycle_info.cycle_edge_ids, GridGraph.NOT_FOUND_ID), "D6 no sentinel in cycle edges")

	var self_loop = graph.add_edge(
		junction_a.node_id,
		junction_a.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 0, 0)]),
	)
	_assert_true(self_loop.ok, "D7 self-loop allowed in permissive placement")


func _run_parallel_edge_tests() -> void:
	var graph = _graph()
	var generator = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
	var path_a = _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
	var path_b = _path([Vector3i(0, 0, 0), Vector3i(1, 1, 0), Vector3i(2, 1, 0), Vector3i(3, 0, 0)])

	_assert_true(graph.add_edge(generator.node_id, sink.node_id, path_a).ok, "E1 parallel path A")
	_assert_true(graph.add_edge(generator.node_id, sink.node_id, path_b).ok, "E1 parallel path B")

	var duplicate = graph.add_edge(generator.node_id, sink.node_id, path_a.duplicate())
	_assert_true(duplicate.ok, "E2 duplicate edge allowed in permissive placement")
	_assert_eq(graph.get_all_edge_ids().size(), 3, "E2 duplicate edge added")


func _run_reachability_tests() -> void:
	var graph = _graph()
	var generator = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var junction = graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
	var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	var edge_a = graph.add_edge(
		generator.node_id,
		junction.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
	)
	_assert_true(edge_a.ok, "F1 edge a added")
	var edge_b = graph.add_edge(
		junction.node_id,
		sink.node_id,
		_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
	)
	_assert_true(edge_b.ok, "F1 edge b added")

	_assert_true(graph.is_reachable(generator.node_id, sink.node_id), "F1 reachable")
	_assert_eq(
		graph.find_path_node_ids(generator.node_id, sink.node_id),
		[generator.node_id, junction.node_id, sink.node_id],
		"F1 path nodes",
	)
	_assert_false(graph.is_reachable(sink.node_id, generator.node_id), "F2 not reverse reachable")

	graph.remove_edge(edge_b.edge_id)
	_assert_false(graph.is_reachable(generator.node_id, sink.node_id), "F3 reachability after removal")
	_assert_eq(graph.find_interior_wire_cell_edge_id(Vector3i(1, 0, 0)), edge_a.edge_id, "F3 interior lookup")


func _run_split_tests() -> void:
	var graph = _graph()
	var generator = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	var edge = graph.add_edge(
		generator.node_id,
		sink.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
	)

	var split = graph.split_edge_at_cell(edge.edge_id, Vector3i(2, 0, 0))
	_assert_true(split.ok, "G1 split succeeds")
	_assert_eq(split.edge_ids.size(), 2, "G1 two replacement edges")
	_assert_false(graph.has_edge(edge.edge_id), "G1 original edge removed")

	var edge_a = graph.get_edge(split.edge_ids[0])
	var edge_b = graph.get_edge(split.edge_ids[1])
	_assert_eq(edge_a.get_grid_path()[-1], edge_b.get_grid_path()[0], "G5 shared junction cell")
	_assert_eq(graph.get_node(split.junction_id).get_kind(), GraphNodeKind.Kind.JUNCTION, "G1 junction kind")

	var endpoint_split = graph.split_edge_at_cell(split.edge_ids[0], Vector3i(0, 0, 0))
	_assert_false(endpoint_split.ok, "G3 endpoint split rejected")
	_assert_eq(endpoint_split.code, GraphOpResult.Code.SPLIT_AT_ENDPOINT, "G3 endpoint code")
	_assert_true(graph.has_edge(split.edge_ids[0]), "G3 original edge remains")

	var unknown_split = graph.split_edge_at_cell(split.edge_ids[0], Vector3i(9, 9, 0))
	_assert_false(unknown_split.ok, "G4 unknown split rejected")
	_assert_eq(unknown_split.code, GraphOpResult.Code.SPLIT_AT_UNKNOWN_CELL, "G4 unknown code")

	var graph_b = _graph()
	var g = graph_b.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var junction = graph_b.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
	var s = graph_b.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	graph_b.add_edge(
		g.node_id,
		junction.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
	)
	## Shares interior wire cell (1, 0) with the trunk but routes around junction (2, 0).
	var long_edge = graph_b.add_edge(
		g.node_id,
		s.node_id,
		_path([
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(1, 1, 0),
			Vector3i(2, 1, 0),
			Vector3i(3, 1, 0),
			Vector3i(4, 1, 0),
			Vector3i(4, 0, 0),
		]),
	)
	_assert_true(long_edge.ok, "G5 parallel interior path allowed in permissive placement")

	var graph_c = _graph()
	var gen = graph_c.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var snk = graph_c.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	var trunk = graph_c.add_edge(
		gen.node_id,
		snk.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
	)
	var before_count = graph_c.get_all_edge_ids().size()
	var before_edge_id = trunk.edge_id
	var failed_split = graph_c.split_edge_at_cell(trunk.edge_id, Vector3i(9, 9, 0))
	_assert_false(failed_split.ok, "G5 failed split rejected")
	_assert_eq(graph_c.get_all_edge_ids().size(), before_count, "G5 graph unchanged on failed split")
	_assert_true(graph_c.has_edge(before_edge_id), "G5 original edge preserved")

	var graph_d = _graph()
	var gen_d = graph_d.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var snk_d = graph_d.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
	var trunk_d = graph_d.add_edge(
		gen_d.node_id,
		snk_d.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0)]),
	)
	var branch_split = graph_d.split_edge_at_cell(trunk_d.edge_id, Vector3i(3, 0, 0))
	_assert_true(branch_split.ok, "G6 branch split")
	var branch_sink = graph_d.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 2, 0))
	var branch_edge = graph_d.add_edge(
		branch_split.junction_id,
		branch_sink.node_id,
		_path([Vector3i(3, 0, 0), Vector3i(3, 1, 0), Vector3i(3, 2, 0)]),
	)
	_assert_true(branch_edge.ok, "G6 branch edge added")
	_assert_true(graph_d.validate_invariants().ok, "G6 invariants hold")


func _run_immutability_tests() -> void:
	var graph = _graph()
	var generator = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
	var original_path = _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
	var edge = graph.add_edge(generator.node_id, sink.node_id, original_path)

	var returned_path = graph.get_edge(edge.edge_id).get_grid_path()
	returned_path[1] = Vector3i(9, 9, 0)
	_assert_eq(graph.get_edge(edge.edge_id).get_grid_path()[1], Vector3i(1, 0, 0), "H1 returned path copy")

	var input_path = _path([Vector3i(0, 0, 0), Vector3i(1, 1, 0), Vector3i(2, 0, 0)])
	graph.add_edge(generator.node_id, sink.node_id, input_path)
	input_path[1] = Vector3i(8, 8, 0)
	var latest_edge = graph.get_edge(graph.get_all_edge_ids()[-1])
	_assert_eq(latest_edge.get_grid_path()[1], Vector3i(1, 1, 0), "H2 input path copy stored")


func _run_id_clear_tests() -> void:
	var graph = _graph()
	var first = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var second = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
	_assert_true(second.node_id > first.node_id, "I1 monotonic node ids")

	var stale_generator = graph.get_node(first.node_id)
	var stale_sink = graph.get_node(second.node_id)
	graph.clear()

	_assert_eq(graph.get_all_node_ids().size(), 0, "I3 graph empty after clear")
	_assert_null(graph.get_node(first.node_id), "I3 stale node id missing")
	_assert_null(graph.get_node(second.node_id), "I3 stale sink id missing")
	_assert_null(graph.get_node_at_cell(stale_generator.get_anchor_cell()), "I3 stale anchor unmapped")
	_assert_null(graph.get_node_at_cell(stale_sink.get_anchor_cell()), "I3 stale sink anchor unmapped")

	var fresh = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(10, 10, 0))
	_assert_eq(fresh.node_id, 1, "I2 counters reset after clear")


func _run_query_tests() -> void:
	var graph = _graph()
	var generator = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
	var edge = graph.add_edge(
		generator.node_id,
		sink.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
	)
	_assert_true(edge.ok, "J1 edge added")

	_assert_eq(graph.get_outgoing_edge_ids(generator.node_id), [edge.edge_id], "J1 outgoing")
	_assert_eq(graph.get_incoming_edge_ids(sink.node_id), [edge.edge_id], "J1 incoming")
	_assert_eq(graph.find_edge_ids_containing_cell(Vector3i(1, 0, 0)), [edge.edge_id], "J2 contains cell")
	graph.remove_edge(edge.edge_id)
	_assert_eq(graph.find_edge_ids_containing_cell(Vector3i(1, 0, 0)).size(), 0, "J2 removed cell mapping")
	_assert_eq(graph.find_interior_wire_cell_edge_id(Vector3i(1, 0, 0)), GridGraph.NOT_FOUND_ID, "J2 interior not found")


func _run_invariant_tests() -> void:
	var graph = _graph()
	var generator = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
	graph.add_edge(
		generator.node_id,
		sink.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
	)
	var invariant_result = graph.validate_invariants()
	_assert_true(invariant_result.ok, "validate_invariants on valid graph: %s" % invariant_result.message)


	_assert_true(invariant_result.ok, "validate_invariants on valid graph: %s" % invariant_result.message)


func _run_stage1_regression_tests() -> void:
	var graph = _graph()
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

	var reverse = graph.add_edge(
		junction_c.node_id,
		junction_a.node_id,
		_path([Vector3i(4, 0, 0), Vector3i(4, 1, 0), Vector3i(3, 1, 0), Vector3i(2, 1, 0), Vector3i(1, 1, 0), Vector3i(0, 1, 0), Vector3i(0, 0, 0)]),
	)
	_assert_true(reverse.ok, "R1 reverse edge allowed")

	var cycle_info = graph.get_cycle_if_edge_added(junction_c.node_id, junction_a.node_id)
	_assert_result_not_null(cycle_info, "R2 cycle info returns result")
	_assert_false(cycle_info.ok, "R2 cycle info not ok")
	_assert_true(cycle_info.cycle_edge_ids.size() >= 2, "R2 cycle edge ids populated")

	var graph_b = _graph()
	var generator = graph_b.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = graph_b.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	var edge = graph_b.add_edge(
		generator.node_id,
		sink.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
	)
	var split = graph_b.split_edge_at_cell(edge.edge_id, Vector3i(2, 0, 0))
	_assert_result_not_null(split, "R3 split returns result")
	_assert_true(split.ok, "R3 split succeeds")
	_assert_eq(split.edge_ids.size(), 2, "R3 split edge ids typed")


func _run_split_and_add_tests() -> void:
	var graph = _graph()
	var generator = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
	var branch_sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 2, 0))
	var trunk = graph.add_edge(
		generator.node_id,
		sink.node_id,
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
	var branch_path = _path([Vector3i(3, 0, 0), Vector3i(3, 1, 0), Vector3i(3, 2, 0)])
	var validate = graph.validate_split_and_add_edge(
		trunk.edge_id,
		Vector3i(3, 0, 0),
		GridGraph.SplitDirection.BRANCH_OUT,
		branch_sink.node_id,
		branch_path,
	)
	_assert_true(validate.ok, "S1 validate branch out")

	var before_edges = graph.get_all_edge_ids().size()
	var commit = graph.split_and_add_edge(
		trunk.edge_id,
		Vector3i(3, 0, 0),
		GridGraph.SplitDirection.BRANCH_OUT,
		branch_sink.node_id,
		branch_path,
	)
	_assert_true(commit.ok, "S1 split and add branch")
	_assert_eq(graph.get_all_edge_ids().size(), before_edges + 2, "S1 edge count after split and add")
	_assert_true(graph.validate_invariants().ok, "S1 invariants after split and add")

	var graph_b = _graph()
	var g = graph_b.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var s = graph_b.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	var edge = graph_b.add_edge(
		g.node_id,
		s.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
	)
	var inv_before = graph_b.get_all_edge_ids().size()
	var failed = graph_b.split_and_add_edge(
		edge.edge_id,
		Vector3i(9, 9, 0),
		GridGraph.SplitDirection.BRANCH_OUT,
		s.node_id,
		_path([Vector3i(9, 9, 0), Vector3i(9, 10, 0), Vector3i(4, 0, 0)]),
	)
	_assert_false(failed.ok, "S2 failed split and add rejected")
	_assert_eq(graph_b.get_all_edge_ids().size(), inv_before, "S2 graph unchanged on failed split and add")


func _run_case(method: Callable) -> void:
	_tests_started += 1
	method.call()
	_tests_completed += 1


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path


func _array_contains(array: Array, value) -> bool:
	for item in array:
		if item == value:
			return true
	return false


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


func _assert_not_null(value, test_name: String) -> void:
	_assert_true(value != null, test_name)


func _assert_result_not_null(value, test_name: String) -> void:
	_tests_run += 1
	if value != null:
		return
	_failures += 1
	push_error("FAIL: %s (result was null)" % test_name)
