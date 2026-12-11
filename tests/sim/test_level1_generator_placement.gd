extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const GraphNodeKind = preload("res://scripts/sim/graph/graph_node_kind.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_integration_tests()
	_runner.summary("Level 1 generator placement integration")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_integration_tests() -> void:
	_runner.run_case("level1_inventory_token_place_at_origin_integration", func() -> void:
		var sim = _spawn_level1_sim()
		_runner.assert_not_null(sim, "L1GP sim spawned")
		if sim == null:
			return

		_runner.assert_eq(
			sim.upgrade_service.inventory.get_generator_token_count(1),
			1,
			"L1GP one green token at start",
		)
		_runner.assert_eq(_count_graph_nodes(sim, GraphNodeKind.Kind.GENERATOR), 0, "L1GP no starting generator")
		_runner.assert_eq(_count_graph_nodes(sim, GraphNodeKind.Kind.SINK), 2, "L1GP two starting sinks")

		_runner.assert_true(
			sim.upgrade_service.begin_inventory_slot("generator_t1"),
			"L1GP select activates placement",
		)
		_runner.assert_true(sim.upgrade_service.is_building_placement_mode(), "L1GP building mode active")
		_runner.assert_false(sim.upgrade_service.demolish_mode_active, "L1GP not delete mode")

		var cell := Vector3i(0, 0, 0)
		_runner.assert_true(
			sim.upgrade_service.can_apply_inventory_to_cell("generator_t1", cell),
			"L1GP origin is valid",
		)
		var result: Dictionary = sim.upgrade_service.try_apply_inventory_to_cell("generator_t1", cell)
		_runner.assert_true(result.get("ok", false), "L1GP placement succeeds via inventory path")
		_runner.assert_eq(
			sim.upgrade_service.inventory.get_generator_token_count(1),
			0,
			"L1GP token consumed",
		)
		_runner.assert_eq(_count_graph_nodes(sim, GraphNodeKind.Kind.GENERATOR), 1, "L1GP generator registered")

		var placed = _find_generator_at_cell(cell)
		_runner.assert_not_null(placed, "L1GP generator entity on grid")
		if placed != null:
			_runner.assert_false(placed.is_universal, "L1GP dedicated generator")
			_runner.assert_eq(placed.visual_tier, 1, "L1GP tier 1 visual")

		var node = sim.graph.get_node_at_cell(cell)
		_runner.assert_not_null(node, "L1GP graph node at origin")
		if node != null:
			_runner.assert_eq(node.get_kind(), GraphNodeKind.Kind.GENERATOR, "L1GP graph node kind")
			_runner.assert_true(
				sim.generators.can_produce(node.get_id(), 1),
				"L1GP generator can serve green tier",
			)

		_assert_sinks_can_route_to_generator(sim, node.get_id() if node != null else -1)

		_teardown_sim(sim)
	)


func _assert_sinks_can_route_to_generator(sim, generator_node_id: int) -> void:
	if generator_node_id <= 0:
		_runner.assert_true(false, "L1GP missing generator for routing")
		return
	var gen_node = sim.graph.get_node(generator_node_id)
	_runner.assert_not_null(gen_node, "L1GP generator node for routing")
	if gen_node == null:
		return
	var gen_cell: Vector3i = gen_node.get_anchor_cell()
	var sink_ids: Array[int] = sim.sinks.get_all_sink_node_ids()
	_runner.assert_eq(sink_ids.size(), 2, "L1GP two sink ids for routing")
	for sink_id in sink_ids:
		var sink_node = sim.graph.get_node(sink_id)
		_runner.assert_not_null(sink_node, "L1GP sink node exists")
		if sink_node == null:
			continue
		var sink_cell: Vector3i = sink_node.get_anchor_cell()
		var grid_path: Array[Vector3i] = _orthogonal_path(gen_cell, sink_cell)
		var edge_result = sim.graph.add_edge(generator_node_id, sink_id, grid_path)
		_runner.assert_true(edge_result.ok, "L1GP wire gen->sink %d" % sink_id)
		var path: Array[int] = sim.graph.find_path_node_ids(generator_node_id, sink_id)
		_runner.assert_false(path.is_empty(), "L1GP path gen->sink %d" % sink_id)
		if not path.is_empty():
			_runner.assert_eq(path[0], generator_node_id, "L1GP path starts at generator")
			_runner.assert_eq(path[path.size() - 1], sink_id, "L1GP path ends at sink")


func _orthogonal_path(from_cell: Vector3i, to_cell: Vector3i) -> Array[Vector3i]:
	var path: Array[Vector3i] = [from_cell]
	var x: int = from_cell.x
	var y: int = from_cell.y
	while x != to_cell.x:
		x += signi(to_cell.x - x)
		path.append(Vector3i(x, y, from_cell.z))
	while y != to_cell.y:
		y += signi(to_cell.y - y)
		path.append(Vector3i(x, y, from_cell.z))
	return path


func _spawn_level1_sim():
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	_purge_existing_level_simulations(tree)
	var grid = tree.root.get_node_or_null("GridManager")
	if grid != null and grid.has_method("clear_infrastructure"):
		grid.clear_infrastructure(null)

	var level_simulation_script = load("res://scripts/sim/level_simulation.gd")
	if level_simulation_script == null:
		return null
	var sim = level_simulation_script.new()
	sim.autostart_run = false
	sim.process_mode = Node.PROCESS_MODE_DISABLED
	sim.name = "TestLevel1Simulation"
	tree.root.add_child(sim)
	if sim.run_director == null:
		sim.queue_free()
		return null

	var run_bootstrap_script = load("res://scripts/run/run_bootstrap.gd")
	var run_state_script = load("res://scripts/run/run_state.gd")
	var bootstrap = run_bootstrap_script.from_level(LevelPresets.first_connection())
	_runner.assert_true(bootstrap.validation_ok, "L1GP bootstrap valid")
	if not bootstrap.validation_ok:
		_teardown_sim(sim)
		return null
	_runner.assert_true(sim.run_director.start_from_bootstrap(bootstrap), "L1GP run started")
	_runner.assert_eq(sim.run_director.run_state, run_state_script.State.RUNNING, "L1GP running")
	return sim


func _purge_existing_level_simulations(tree: SceneTree) -> void:
	var grid = tree.root.get_node_or_null("GridManager")
	if grid != null:
		if grid.has_method("clear_infrastructure"):
			grid.clear_infrastructure(null)
		if grid.has_method("register_level_simulation"):
			grid.register_level_simulation(null)
	var stale: Array[Node] = []
	for child in tree.root.get_children():
		var script: Script = child.get_script()
		if script != null and script.resource_path.ends_with("level_simulation.gd"):
			stale.append(child)
	for node in stale:
		node.get_parent().remove_child(node)
		node.free()


func _teardown_sim(sim) -> void:
	if sim == null:
		return
	var tree: SceneTree = RunTestContext.scene_tree
	var grid = tree.root.get_node_or_null("GridManager") if tree != null and tree.root != null else null
	if grid != null and grid.has_method("clear_infrastructure"):
		grid.clear_infrastructure(sim)
	if sim.get_parent() != null:
		sim.get_parent().remove_child(sim)
	sim.free()


func _count_graph_nodes(sim, kind: int) -> int:
	var count: int = 0
	for node_id in sim.graph.get_all_node_ids():
		var node = sim.graph.get_node(node_id)
		if node != null and node.get_kind() == kind:
			count += 1
	return count


func _find_generator_at_cell(cell: Vector3i):
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	var grid = tree.root.get_node_or_null("GridManager")
	if grid == null:
		return null
	var entity = grid.get_infrastructure(cell)
	if entity != null and entity.has_method("configure_generator_visual"):
		return entity
	return null
