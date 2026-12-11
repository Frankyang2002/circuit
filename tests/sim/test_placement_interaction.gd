extends RefCounted

const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")
const GraphNodeKind = preload("res://scripts/sim/graph/graph_node_kind.gd")
const GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
const PlacementDraft = preload("res://scripts/sim/placement_draft.gd")
const PlacementSnap = preload("res://scripts/sim/placement_snap.gd")
const InputManagerScript = preload("res://autoloader/InputManager.gd")

var _failures: int = 0
var _tests_run: int = 0
var _tests_started: int = 0
var _tests_completed: int = 0


func run_all() -> Dictionary:
	_failures = 0
	_tests_run = 0
	_tests_started = 0
	_tests_completed = 0

	_run_case(Callable(self, "_run_draft_path_tests"))
	_run_case(Callable(self, "_run_path_context_tests"))
	_run_case(Callable(self, "_run_sink_start_tests"))
	_run_case(Callable(self, "_run_snap_tests"))
	_run_case(Callable(self, "_run_cardinal_step_tests"))
	_run_case(Callable(self, "_run_wire_drag_extension_tests"))
	_run_case(Callable(self, "_run_reset_preview_guard_tests"))

	print("Interaction tests: ran %d, failures %d." % [_tests_run, _failures])
	return {
		"failures": _failures,
		"tests_started": _tests_started,
		"tests_completed": _tests_completed,
	}


func _harness():
	return SimTestFactory.make_placement_sim(20, 0, false)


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
	_assert_eq(draft_b.get_ordered_path(), SimTestFactory.typed_path([Vector3i(1, 0, 0), Vector3i(2, 0, 0)]), "I2 backtrack removes final segment")
	_assert_false(draft_b.try_extend_to(Vector3i(4, 1, 0)), "I2 diagonal step rejected")


func _run_path_context_tests() -> void:
	var sim = _harness()
	var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var _s = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
	var grid_path = SimTestFactory.typed_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])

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
		SimTestFactory.typed_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0)]),
	)
	var branch_path = SimTestFactory.typed_path([Vector3i(3, 0, 0), Vector3i(3, 1, 0), Vector3i(3, 2, 0)])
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
	_assert_true(draft.is_active, "I6 sink drag start allowed")


func _run_case(method: Callable) -> void:
	_tests_started += 1
	method.call()
	_tests_completed += 1


func _run_snap_tests() -> void:
	var cell_center: Dictionary = PlacementSnap.resolve_grid_cell(
		Vector2(5 * 64.0, 0.0),
		Callable(self, "_world_to_grid"),
	)
	_assert_true(cell_center["snapped"], "I7 grid cell always snapped")
	_assert_eq(cell_center["cell"], Vector3i(5, 0, 0), "I7 cell under cursor center")

	var cell_corner: Dictionary = PlacementSnap.resolve_grid_cell(
		Vector2(5 * 64.0 + 31.0, 31.0),
		Callable(self, "_world_to_grid"),
	)
	_assert_eq(cell_corner["cell"], Vector3i(5, 0, 0), "I8 corner stays in same cell")

	var cell_far_corner: Dictionary = PlacementSnap.resolve_grid_cell(
		Vector2(5 * 64.0 + 32.0, 0.0),
		Callable(self, "_world_to_grid"),
	)
	_assert_eq(cell_far_corner["cell"], Vector3i(6, 0, 0), "I9 cell boundary selects adjacent cell")


func _run_cardinal_step_tests() -> void:
	var step: Vector2i = PlacementSnap.dominant_cardinal_step(Vector2(0, 0), Vector2(40, 10))
	_assert_eq(step, Vector2i(1, 0), "I11 diagonal mouse picks dominant cardinal x")
	var step_b: Vector2i = PlacementSnap.dominant_cardinal_step(Vector2(0, 0), Vector2(10, 40))
	_assert_eq(step_b, Vector2i(0, 1), "I11 diagonal mouse picks dominant cardinal y")


func _run_wire_drag_extension_tests() -> void:
	var sim = _harness()
	sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, -1, 0))
	sim.placement.placement_debug_free_wires = true

	var through_gen = sim.placement.begin_draft(Vector3i(0, -1, 0))
	_assert_true(through_gen.is_active, "I12 sink draft begins")
	_assert_true(sim.placement.extend_draft(through_gen, Vector3i(0, 0, 0)), "I12 one cardinal step onto generator allowed")
	_assert_eq(through_gen.get_ordered_path().size(), 2, "I12 path length 2 after stepping onto generator")
	_assert_false(sim.placement.extend_draft(through_gen, Vector3i(1, 0, 0)), "I12 cannot continue through generator")
	_assert_eq(through_gen.get_ordered_path().size(), 2, "I12 path stays on generator after blocked extend")

	var sink_to_gen = sim.placement.begin_draft(Vector3i(0, -1, 0))
	_assert_true(sim.placement.extend_draft(sink_to_gen, Vector3i(0, 0, 0)), "I12 sink step to generator")
	_assert_eq(sink_to_gen.get_ordered_path().size(), 2, "I12 sink->gen path length 2")
	var commit_sink = sim.placement.commit_draft(sink_to_gen)
	_assert_true(commit_sink.ok, "I12 commit sink-origin wire to generator")
	_assert_eq(sim.graph.get_outgoing_edge_ids(sink.node_id).size(), 1, "I12 edge from sink")

	var gen_sim = _harness()
	gen_sim.placement.placement_debug_free_wires = true
	var gen_node = gen_sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	gen_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, -1, 0))
	var gen_draft = gen_sim.placement.begin_draft(Vector3i(0, 0, 0))
	_assert_true(gen_sim.placement.extend_draft(gen_draft, Vector3i(0, -1, 0)), "I13 generator toward sink step")
	_assert_eq(gen_draft.get_ordered_path().size(), 2, "I13 generator path length 2")
	var commit_gen = gen_sim.placement.commit_draft(gen_draft)
	_assert_true(commit_gen.ok, "I13 commit generator-origin wire")
	_assert_eq(gen_sim.graph.get_outgoing_edge_ids(gen_node.node_id).size(), 1, "I13 edge from generator")


func _run_reset_preview_guard_tests() -> void:
	var input_mgr = InputManagerScript.new()
	input_mgr.is_dragging = true
	input_mgr._draft = PlacementDraft.new()
	input_mgr._draft.is_active = true
	input_mgr._draft.seed_start_cell(Vector3i(0, 0, 0))
	input_mgr.reset_previews_for_run()
	_assert_true(input_mgr.is_dragging, "I14 reset skipped during active drag")
	_assert_not_null(input_mgr._draft, "I14 draft preserved during drag")
	_assert_true(input_mgr._draft.is_active, "I14 draft still active during drag")
	input_mgr.is_dragging = false
	input_mgr.reset_previews_for_run()
	_assert_false(input_mgr.is_dragging, "I14 reset clears idle drag flag")
	_assert_null(input_mgr._draft, "I14 reset clears draft when idle")


func _assert_true(condition: bool, test_name: String) -> void:
	_tests_run += 1
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % test_name)


func _assert_false(condition: bool, test_name: String) -> void:
	_assert_true(not condition, test_name)


func _assert_not_null(value, test_name: String) -> void:
	_assert_true(value != null, test_name)


func _assert_null(value, test_name: String) -> void:
	_assert_true(value == null, test_name)


func _assert_eq(actual, expected, test_name: String) -> void:
	_tests_run += 1
	if actual == expected:
		return
	_failures += 1
	push_error("FAIL: %s (expected %s, got %s)" % [test_name, str(expected), str(actual)])
