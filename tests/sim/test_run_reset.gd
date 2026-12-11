extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const LevelSimulation = preload("res://scripts/sim/level_simulation.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const RunState = preload("res://scripts/run/run_state.gd")

var _runner: TestSuiteRunner
var GeneratorRegistry
var TransformerRegistry
var DemandDispatcher
var SinkSystem
var GridGraph
var GridGraphBinding
var UpgradeService
var PlacementController
var GraphNodeKind


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_registry_reset_tests()
	_run_subsystem_reset_tests()
	_run_integration_reset_tests()
	_runner.summary("Run reset tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root := ProjectSettings.globalize_path("res://")
	var sim := root.path_join("scripts/sim/")
	GeneratorRegistry = load(sim.path_join("generator/generator_registry.gd"))
	TransformerRegistry = load(sim.path_join("transformer/transformer_registry.gd"))
	DemandDispatcher = load(sim.path_join("dispatch/demand_dispatcher.gd"))
	SinkSystem = load(sim.path_join("sink/sink_system.gd"))
	GridGraph = load(sim.path_join("graph/grid_graph.gd"))
	GridGraphBinding = load(sim.path_join("grid_graph_binding.gd"))
	UpgradeService = load(root.path_join("scripts/upgrades/upgrade_service.gd"))
	PlacementController = load(sim.path_join("placement_controller.gd"))
	GraphNodeKind = load(sim.path_join("graph/graph_node_kind.gd"))


func _harness():
	var graph = GridGraph.new()
	var binding = GridGraphBinding.new()
	var generators = GeneratorRegistry.new()
	var transformers = TransformerRegistry.new()
	var sinks = SinkSystem.new()
	var sim = {
		"graph": graph,
		"binding": binding,
		"generators": generators,
		"transformers": transformers,
		"sinks": sinks,
		"placement": PlacementController.new({"graph": graph, "binding": binding}),
	}
	generators.register_universal_generator(1, true, 1)
	transformers.register_transformer(2, 1, 2)
	return sim


func _run_registry_reset_tests() -> void:
	_runner.run_case("registry_clear_keeps_instance", func() -> void:
		var sim = _harness()
		var generators = sim.generators
		generators.clear()
		_runner.assert_eq(generators.get_generator_node_ids().size(), 0, "RR1 generators cleared")
	)

	_runner.run_case("transformer_registry_clear", func() -> void:
		var sim = _harness()
		var transformers = sim.transformers
		transformers.clear()
		_runner.assert_eq(transformers.get_transformer_node_ids().size(), 0, "RR2 transformers cleared")
	)

	_runner.run_case("consumers_keep_same_registry_reference", func() -> void:
		var sim = _harness()
		var dispatcher = DemandDispatcher.new()
		dispatcher.configure(sim)
		var generators_ref = sim.generators
		generators_ref.clear()
		_runner.assert_eq(sim.generators, generators_ref, "RR3 same registry instance")
	)


func _run_subsystem_reset_tests() -> void:
	_runner.run_case("sink_system_reset_clears_state", func() -> void:
		var sinks = SinkSystem.new()
		sinks.register_sink(1, 1)
		sinks.reset_for_run()
		_runner.assert_eq(sinks.get_all_sink_node_ids().size(), 0, "RR4 sink reset")
	)

	_runner.run_case("graph_and_binding_clear", func() -> void:
		var graph = GridGraph.new()
		var binding = GridGraphBinding.new()
		graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		binding.clear_all()
		graph.clear()
		_runner.assert_eq(graph.get_all_node_ids().size(), 0, "RR5 graph clear")
	)

	_runner.run_case("upgrade_reset_clears_inventory_grant_flag", func() -> void:
		var service = UpgradeService.new()
		var sim = _harness()
		service.configure(sim)
		service.set_starting_inventory(20, 0)
		service.reset_for_run()
		_runner.assert_eq(service.inventory.standard_wire_length, 0, "RR6 inventory cleared on reset")
	)


func _run_integration_reset_tests() -> void:
	_runner.run_case("autostart_disabled_leaves_pre_run", func() -> void:
		var sim = _spawn_sim(false)
		_runner.assert_eq(sim.run_director.run_state, RunState.State.PRE_RUN, "RR7 autostart off")
		_teardown_sim(sim)
	)

	_runner.run_case("manual_start_places_starter_infrastructure", func() -> void:
		var sim = _spawn_sim(false)
		_runner.assert_not_null(sim, "RR8 sim spawned")
		if sim == null:
			return
		sim.run_director.start_new_run(RunDefaults.mvp_config())
		_assert_starter_invariants(sim, "RR8")
		_teardown_sim(sim)
	)

	_runner.run_case("three_restarts_preserve_single_starter", func() -> void:
		var sim = _spawn_sim(false)
		_runner.assert_not_null(sim, "RR9 sim spawned")
		if sim == null:
			return
		sim.run_director.start_new_run(RunDefaults.mvp_config())
		for _i in range(3):
			sim.run_director.restart_run()
		_assert_starter_invariants(sim, "RR9")
		_runner.assert_eq(sim.run_director.summary.restart_count, 3, "RR10 restart count")
		_teardown_sim(sim)
	)

	_runner.run_case("delivery_and_failure_counters_once", func() -> void:
		var sim = _spawn_sim(false)
		_runner.assert_not_null(sim, "RR11 sim spawned")
		if sim == null:
			return
		sim.run_director.start_new_run(RunDefaults.mvp_config())
		var before_d: int = sim.run_director.summary.demands_delivered
		var before_f: int = sim.run_director.failure_count
		sim.run_director._on_delivery_completed(1, 1)
		sim.run_director._on_delivery_completed(1, 1)
		var extra = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(8, 8, 0))
		sim.sinks.paused = false
		sim.sinks.register_sink(extra.node_id, 1, 0.05)
		# One tick drains the short powered window; the next tick can expire the request.
		sim.sinks.advance(0.1)
		sim.sinks.advance(sim.sinks.timing.failure_countdown + 1.0)
		_runner.assert_eq(sim.run_director.summary.demands_delivered, before_d + 1, "RR11 delivery once")
		_runner.assert_eq(sim.run_director.failure_count, before_f + 1, "RR12 failure once per dead sink")
		_teardown_sim(sim)
	)


func _grid_manager():
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GridManager")


func _game_state():
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameState")


func _spawn_sim(autostart: bool):
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	var grid = _grid_manager()
	if grid != null:
		grid.clear_infrastructure(null)
	var sim = LevelSimulation.new()
	sim.autostart_run = autostart
	sim.process_mode = Node.PROCESS_MODE_DISABLED
	sim.name = "TestLevelSimulation"
	tree.root.add_child(sim)
	return sim


func _teardown_sim(sim) -> void:
	if sim == null:
		return
	if sim.run_director != null and sim.run_director.is_resetting() == false:
		sim.run_director._disconnect_run_signals()
	var grid = _grid_manager()
	if grid != null:
		grid.clear_infrastructure(sim)
	sim.queue_free()


func _assert_starter_invariants(sim, prefix: String) -> void:
	_runner.assert_eq(_count_graph_nodes(sim, GraphNodeKind.Kind.GENERATOR), 1, "%s one generator" % prefix)
	_runner.assert_eq(_count_graph_nodes(sim, GraphNodeKind.Kind.SINK), 2, "%s two sinks" % prefix)
	var source = _find_generator_on_grid()
	_runner.assert_not_null(source, "%s starter generator visual" % prefix)
	_runner.assert_true(source.is_universal, "%s universal" % prefix)
	_runner.assert_eq(source.production_slot_count, 1, "%s one slot" % prefix)
	_runner.assert_eq(sim.upgrade_service.inventory.standard_wire_length, 30, "%s wire" % prefix)
	_runner.assert_eq(sim.run_director.failure_count, 0, "%s failures" % prefix)
	_runner.assert_eq(sim.run_director.phase_index, 0, "%s phase" % prefix)
	_runner.assert_eq(sim.progression_system.total_progress, 0, "%s progress" % prefix)
	_runner.assert_true(sim.progression_system.peek_current_reward_entry() == null, "%s no reward" % prefix)


func _count_graph_nodes(sim, kind: int) -> int:
	var count := 0
	for node_id in sim.graph.get_all_node_ids():
		var node = sim.graph.get_node(node_id)
		if node != null and node.get_kind() == kind:
			count += 1
	return count


func _find_generator_on_grid() -> PowerSource:
	var grid = _grid_manager()
	if grid == null:
		return null
	for cell in grid.grid.keys():
		var entity = grid.get_infrastructure(cell)
		if entity is PowerSource:
			return entity
	return null
