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
	if PlacementController == null:
		push_error("Direct connector test dependencies failed to load.")
		_runner.failures += 1
		return _result()

	_run_direct_connector_tests()
	_run_segment_selection_tests()
	_run_split_mix_tests()
	_run_preview_match_tests()
	_runner.summary("Direct connector tests")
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


func _harness(inventory: int = 20):
	var sim = {
		"graph": GridGraph.new(),
		"binding": GridGraphBinding.new(),
	}
	sim.placement = PlacementController.new(sim)
	sim.placement.test_wire_inventory = inventory
	sim.placement.test_spatial_grid = {}
	return sim


func _world(cell: Vector3i) -> Vector2:
	return Vector2(cell.x * 64.0, cell.y * 64.0)


func _midpoint(a: Vector3i, b: Vector3i) -> Vector2:
	return (_world(a) + _world(b)) * 0.5


func _junction_adjacent_sink_setup(sim) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
	var junction = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(1, 0, 0))
	var trunk_edge = sim.graph.add_edge(
		gen.node_id,
		junction.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0)]),
	)
	var sink_edge = sim.graph.add_edge(
		junction.node_id,
		sink.node_id,
		_path([Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
	)
	sim.placement.refresh_edge_visuals_for_tests([trunk_edge.edge_id, sink_edge.edge_id])
	return {
		"gen": gen,
		"sink": sink,
		"junction": junction,
		"trunk_edge_id": trunk_edge.edge_id,
		"sink_edge_id": sink_edge.edge_id,
	}


func _junction_adjacent_generator_setup(sim) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var junction = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(1, 0, 0))
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
	var gen_edge = sim.graph.add_edge(
		gen.node_id,
		junction.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0)]),
	)
	var sink_edge = sim.graph.add_edge(
		junction.node_id,
		sink.node_id,
		_path([Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
	)
	sim.placement.refresh_edge_visuals_for_tests([gen_edge.edge_id, sink_edge.edge_id])
	return {
		"gen_edge_id": gen_edge.edge_id,
		"sink_edge_id": sink_edge.edge_id,
		"junction_cell": Vector3i(1, 0, 0),
	}


func _near_split_setup(sim) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink1 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
	var sink2 = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 2, 0))
	var trunk = sim.graph.add_edge(
		gen.node_id,
		sink1.node_id,
		_path([
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(2, 0, 0),
		]),
	)
	sim.placement.test_spatial_grid[sim.placement._cell_key(Vector3i(1, 0, 0))] = {"kind": "wire"}

	var branch_draft = PlacementDraft.new()
	branch_draft.is_active = true
	branch_draft.layer = 0
	branch_draft.start_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
	branch_draft.end_kind = PlacementDraft.EndpointKind.NODE
	branch_draft.start_edge_id = trunk.edge_id
	branch_draft.start_cell = Vector3i(1, 0, 0)
	branch_draft.end_node_id = sink2.node_id
	branch_draft.end_cell = Vector3i(1, 2, 0)
	branch_draft.draft_cells = _path([Vector3i(1, 0, 0), Vector3i(1, 1, 0), Vector3i(1, 2, 0)])
	var branch_result = sim.placement.commit_draft(branch_draft)
	var edge_ids: Array[int] = sim.graph.get_all_edge_ids()
	return {
		"ok": branch_result.ok,
		"edge_ids": edge_ids,
		"junction_cell": Vector3i(1, 0, 0),
	}


func _run_direct_connector_tests() -> void:
	_runner.run_case("direct_connector", func() -> void:
		var sim = _harness()
		var setup = _junction_adjacent_sink_setup(sim)

		var sink_edge = sim.graph.get_edge(setup.sink_edge_id)
		_runner.assert_not_null(sink_edge, "DC1 sink edge exists in graph")
		_runner.assert_eq(sink_edge.get_grid_path().size(), 2, "DC1 junction-to-sink path size is 2")
		_runner.assert_eq(sim.placement.edge_interior_count(setup.sink_edge_id), 0, "DC1 zero interior cells")
		_runner.assert_true(sim.graph.has_edge(setup.sink_edge_id), "DC2 edge remains in GridGraph")
		_runner.assert_true(
			sim.placement.edge_has_direct_connector(setup.sink_edge_id),
			"DC3 sink edge receives direct connector",
		)
		_runner.assert_true(
			sim.placement.edge_has_direct_connector(setup.trunk_edge_id),
			"DC3 trunk edge receives direct connector",
		)

		sim.placement.highlight_logical_edge(setup.sink_edge_id)
		_runner.assert_true(sim.graph.has_edge(setup.sink_edge_id), "DC4 highlight keeps graph edge")

		var sim_gen = _harness()
		var gen_setup = _junction_adjacent_generator_setup(sim_gen)
		_runner.assert_eq(
			sim_gen.placement.edge_interior_count(gen_setup.gen_edge_id),
			0,
			"DC8 generator-adjacent junction edge has zero interior",
		)
		_runner.assert_true(
			sim_gen.placement.edge_has_direct_connector(gen_setup.gen_edge_id),
			"DC8 generator-adjacent edge receives direct connector",
		)
	)


func _run_segment_selection_tests() -> void:
	_runner.run_case("segment_selection", func() -> void:
		var sim = _harness()
		var setup = _junction_adjacent_sink_setup(sim)

		var sink_mid := _midpoint(Vector3i(1, 0, 0), Vector3i(2, 0, 0))
		var sink_selection: Dictionary = sim.placement.resolve_delete_selection(sink_mid)
		_runner.assert_eq(
			sink_selection.get("edge_id", -1),
			setup.sink_edge_id,
			"DC5 segment hit selects junction-to-sink edge",
		)
		_runner.assert_eq(
			sink_selection.get("selection_mode", ""),
			"segment",
			"DC5 sink edge selected by segment mode",
		)

		var branch_mid := _midpoint(Vector3i(0, 0, 0), Vector3i(1, 0, 0))
		var trunk_selection: Dictionary = sim.placement.resolve_delete_selection(branch_mid)
		_runner.assert_eq(
			trunk_selection.get("edge_id", -1),
			setup.trunk_edge_id,
			"DC7 direct trunk edge selected exactly",
		)

		var junction_cursor := _world(Vector3i(1, 0, 0)) + Vector2(0, 8)
		var near_junction: Dictionary = sim.placement.resolve_delete_selection(junction_cursor)
		_runner.assert_true(
			near_junction.get("edge_id", -1) in [setup.trunk_edge_id, setup.sink_edge_id],
			"DC6 junction-adjacent selection stays incident",
		)
		_runner.assert_true(near_junction.get("edge_id", -1) != -1, "DC6 junction click selects nearest incident edge")
	)


func _run_split_mix_tests() -> void:
	_runner.run_case("split_mix", func() -> void:
		var sim = _harness()
		var setup = _near_split_setup(sim)
		_runner.assert_true(setup.ok, "DC10 near split commit succeeds")

		var zero_interior_count := 0
		var normal_interior_count := 0
		for edge_id in setup.edge_ids:
			var interior_count: int = sim.placement.edge_interior_count(edge_id)
			if interior_count == 0:
				zero_interior_count += 1
				_runner.assert_true(
					sim.placement.edge_has_direct_connector(edge_id),
					"DC10 zero-interior split fragment has direct connector",
				)
			else:
				normal_interior_count += 1

		_runner.assert_true(zero_interior_count >= 1, "DC10 includes zero-interior split fragment")
		_runner.assert_true(normal_interior_count >= 1, "DC10 includes normal split fragment")
	)


func _run_preview_match_tests() -> void:
	_runner.run_case("preview_match", func() -> void:
		var sim = _harness()
		var setup = _junction_adjacent_sink_setup(sim)

		var sink_mid := _midpoint(Vector3i(1, 0, 0), Vector3i(2, 0, 0))
		var selection: Dictionary = sim.placement.resolve_delete_selection(sink_mid)
		var preview = sim.placement.preview_deletion_selection(selection)
		_runner.assert_true(preview.ok, "DC11 preview succeeds")
		_runner.assert_true(setup.sink_edge_id in preview.edge_ids, "DC11 preview includes selected edge")

		var delete_result = sim.placement.delete_connection_selection(selection)
		_runner.assert_true(delete_result.ok, "DC11 delete succeeds")
		for edge_id in preview.edge_ids:
			_runner.assert_true(edge_id in delete_result.edge_ids, "DC11 removed set matches preview")

		var sim_b = _harness()
		var gen = sim_b.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var junction = sim_b.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
		var sink = sim_b.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var source_edge = sim_b.graph.add_edge(
			gen.node_id,
			junction.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
		)
		var direct_edge = sim_b.graph.add_edge(
			junction.node_id,
			sink.node_id,
			_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
		)
		sim_b.placement.test_spatial_grid[sim_b.placement._cell_key(Vector3i(1, 0, 0))] = {"kind": "wire"}
		sim_b.placement.test_spatial_grid[sim_b.placement._cell_key(Vector3i(3, 0, 0))] = {"kind": "wire"}
		sim_b.binding.bind_edge_wires(direct_edge.edge_id, [])

		var primary_ids: Array[int] = [source_edge.edge_id]
		var orphans: Array[int] = sim_b.graph.collect_orphan_edge_ids_after_removing(primary_ids)
		_runner.assert_true(direct_edge.edge_id in orphans, "DC9 topology prunes visually-unbound edge")
		_runner.assert_false(
			sim_b.binding.has_edge_direct_connector(direct_edge.edge_id),
			"DC9 empty wire binding does not block orphan detection",
		)
	)


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path
