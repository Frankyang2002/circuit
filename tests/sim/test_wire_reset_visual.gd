extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
const GridGraphBinding = preload("res://scripts/sim/grid_graph_binding.gd")
const PlacementController = preload("res://scripts/sim/placement_controller.gd")
const GraphNodeKind = preload("res://scripts/sim/graph/graph_node_kind.gd")
const EdgeDirectConnector = preload("res://scripts/sim/edge_direct_connector.gd")
const PowerLineVisual = preload("res://scripts/sim/power_line_visual.gd")
const WireFlowVisualScript = preload("res://scripts/visual/wire_flow_visual.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_cleanup_tests()
	_runner.summary("Wire reset visual tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _harness():
	var sim = {
		"graph": GridGraph.new(),
		"binding": GridGraphBinding.new(),
	}
	sim.placement = PlacementController.new(sim)
	return sim


func _run_cleanup_tests() -> void:
	_runner.run_case("standard_wire_registers_flow_pellets", func() -> void:
		var flow = _make_flow_visual()
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		var path: Array[Vector3i] = [
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(2, 0, 0),
			Vector3i(3, 0, 0),
		]
		var edge = sim.graph.add_edge(gen.node_id, sink.node_id, path)
		_runner.assert_true(edge.ok, "WRV3 edge ok")
		flow.bind_simulation(sim)
		flow._sync_network_routes(true)
		_runner.assert_gt(flow._routes.size(), 0, "WRV3 flow segments")
		_runner.assert_gt(flow._pellets.size(), 0, "WRV3 pellet count")
		var start_pos: Vector2 = flow._pellets[0].position
		flow._process(0.75)
		_runner.assert_ne(flow._pellets[0].position, start_pos, "WRV3 pellets move")
		flow.queue_free()
	)

	_runner.run_case("reset_rebind_tracks_new_edges", func() -> void:
		var flow = _make_flow_visual()
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		var path: Array[Vector3i] = [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]
		var edge = sim.graph.add_edge(gen.node_id, sink.node_id, path)
		_runner.assert_true(edge.ok, "WRV4 edge ok")
		flow.reset_for_run()
		flow.bind_simulation(sim)
		flow.set_process(true)
		flow._sync_network_routes(true)
		_runner.assert_gt(flow._routes.size(), 0, "WRV4 segments after rebind")
		_runner.assert_gt(flow._pellets.size(), 0, "WRV4 pellets after rebind")
		sim.graph.remove_edge(edge.edge_id)
		flow._sync_network_routes(true)
		_runner.assert_eq(flow._routes.size(), 0, "WRV4 segments cleared on delete")
		flow.queue_free()
	)

	_runner.run_case("clear_all_run_visuals_frees_wires_and_bindings", func() -> void:
		var grid = _grid_manager()
		if grid == null or grid.WireScene == null:
			_runner.assert_true(false, "WRV1 grid manager")
			return
		_clear_grid(grid)
		var sim = _harness()
		var wire_a = grid.WireScene.instantiate()
		wire_a.set_path_context(Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		grid.add_entity(Vector3i(1, 0, 0), wire_a)
		var wire_b = grid.WireScene.instantiate()
		wire_b.set_path_context(Vector3i(2, 0, 0), Vector3i(4, 0, 0))
		grid.add_entity(Vector3i(3, 0, 0), wire_b)
		sim.binding.bind_edge_wires(1, [wire_a, wire_b])
		var connector := EdgeDirectConnector.new()
		grid.add_child(connector)
		sim.binding.bind_edge_direct_connector(2, connector)
		_runner.assert_eq(_count_live_wires(grid), 2, "WRV1 wire visuals")
		_runner.assert_eq(sim.binding.get_bound_edge_ids().size(), 2, "WRV1 bindings")
		sim.placement.clear_all_run_visuals()
		sim.binding.clear_all()
		_runner.assert_eq(_count_live_wires(grid), 0, "WRV1 wires cleared")
		_runner.assert_eq(_count_live_connectors(grid), 0, "WRV1 connectors cleared")
		_runner.assert_eq(sim.binding.get_bound_edge_ids().size(), 0, "WRV1 bindings cleared")
		_clear_grid(grid)
	)

	_runner.run_case("restart_style_cleanup_twice_clears_flow_and_bindings", func() -> void:
		var grid = _grid_manager()
		if grid == null or grid.WireScene == null:
			_runner.assert_true(false, "WRV2 grid manager")
			return
		var flow = _wire_flow_visual()
		for pass_index in range(2):
			_clear_grid(grid)
			var sim = _harness()
			var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
			var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
			var path: Array[Vector3i] = [
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
			]
			var edge = sim.graph.add_edge(gen.node_id, sink.node_id, path)
			_runner.assert_true(edge.ok, "WRV2 edge pass %d" % pass_index)
			var wire = grid.WireScene.instantiate()
			wire.set_path_context(Vector3i(1, 0, 0), Vector3i(2, 0, 0))
			grid.add_entity(Vector3i(1, 0, 0), wire)
			var wire2 = grid.WireScene.instantiate()
			wire2.set_path_context(Vector3i(2, 0, 0), Vector3i(3, 0, 0))
			grid.add_entity(Vector3i(2, 0, 0), wire2)
			sim.binding.bind_edge_wires(edge.edge_id, [wire, wire2])
			if flow != null:
				flow.bind_simulation(sim)
				flow._sync_network_routes(true)
				_runner.assert_gt(flow._routes.size(), 0, "WRV2 flow before pass %d" % pass_index)
			_apply_restart_visual_cleanup(sim, flow)
			_runner.assert_eq(sim.graph.get_all_edge_ids().size(), 0, "WRV2 graph pass %d" % pass_index)
			_runner.assert_eq(sim.binding.get_bound_edge_ids().size(), 0, "WRV2 binding pass %d" % pass_index)
			_runner.assert_eq(_count_live_wires(grid), 0, "WRV2 wires pass %d" % pass_index)
			if flow != null:
				_runner.assert_eq(flow._routes.size(), 0, "WRV2 flow pass %d" % pass_index)
				_runner.assert_eq(flow._pellets.size(), 0, "WRV2 pellets pass %d" % pass_index)
		_clear_grid(grid)
	)


func _apply_restart_visual_cleanup(sim, flow) -> void:
	if sim.placement != null:
		sim.placement.clear_all_run_visuals()
	if sim.binding != null:
		sim.binding.clear_all()
	if sim.graph != null:
		sim.graph.clear()
	if flow != null:
		flow.reset_for_run()


func _count_live_wires(grid) -> int:
	var count := 0
	for child in grid.get_children():
		if is_instance_valid(child) and child.has_method("set_path_context"):
			count += 1
	return count


func _count_live_connectors(grid) -> int:
	var count := 0
	for child in grid.get_children():
		if not is_instance_valid(child):
			continue
		if child is EdgeDirectConnector or child is PowerLineVisual:
			count += 1
	return count


func _grid_manager():
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GridManager")


func _wire_flow_visual():
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	var main = tree.root.get_node_or_null("Main")
	if main == null:
		return null
	return main.get_node_or_null("WireFlowVisual")


func _make_flow_visual():
	var flow = WireFlowVisualScript.new()
	var tree: SceneTree = RunTestContext.scene_tree
	if tree != null and tree.root != null:
		tree.root.add_child(flow)
	return flow


func _clear_grid(grid) -> void:
	if grid != null and grid.has_method("clear_infrastructure"):
		grid.clear_infrastructure(null)
