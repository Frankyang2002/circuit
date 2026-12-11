extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")

var _runner: TestSuiteRunner

var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var SinkState
var DemandDispatcher
var TransformerRegistry
var TransformerSystem
var TransformerRules
var EnergyTier
var DemandRequestState


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_route_warning_tests()
	_run_indicator_tests()
	_run_life_tests()
	_runner.summary("Sink gameplay rules tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var sim_dir := "res://scripts/sim/"
	GridGraph = load(sim_dir + "graph/grid_graph.gd")
	GraphNodeKind = load(sim_dir + "graph/graph_node_kind.gd")
	GeneratorRegistry = load(sim_dir + "generator/generator_registry.gd")
	GeneratorSystem = load(sim_dir + "generator/generator_system.gd")
	SinkSystem = load(sim_dir + "sink/sink_system.gd")
	SinkState = load(sim_dir + "sink/sink_state.gd")
	DemandDispatcher = load(sim_dir + "dispatch/demand_dispatcher.gd")
	TransformerRegistry = load(sim_dir + "transformer/transformer_registry.gd")
	TransformerSystem = load(sim_dir + "transformer/transformer_system.gd")
	TransformerRules = load(sim_dir + "transformer/transformer_rules.gd")
	EnergyTier = load(sim_dir + "energy/energy_tier.gd")
	DemandRequestState = load(sim_dir + "demand/demand_request_state.gd")
	load(sim_dir + "route/route_validator.gd")
	load(sim_dir + "route/route_reservation_record.gd")
	load(sim_dir + "route/route_finder.gd")


func _harness():
	var graph = GridGraph.new()
	var generators = GeneratorRegistry.new()
	var sinks = SinkSystem.new()
	var transformers = TransformerRegistry.new()
	var sim = {
		"graph": graph,
		"generators": generators,
		"sinks": sinks,
		"transformers": transformers,
		"binding": null,
		"placement": null,
	}
	var generator_system = GeneratorSystem.new()
	generator_system.configure(sim)
	sim["generator_system"] = generator_system
	var transformer_system = TransformerSystem.new()
	transformer_system.configure(sim)
	sim["transformer_system"] = transformer_system
	var dispatcher = DemandDispatcher.new()
	dispatcher.configure(sim)
	sim["dispatcher"] = dispatcher
	return sim


func _add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	var result = graph.add_edge(from_id, to_id, path)
	if result == null:
		return -1
	return int(result.edge_id)


func _start_demand(sim, sink_id: int, tier: int) -> void:
	sim.sinks.register_sink(sink_id, tier, 0.05)
	sim.sinks.advance(0.2)


func _run_route_warning_tests() -> void:
	_runner.run_case("nearby_wire_without_valid_route_is_disconnected", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		## Reverse-direction wire: physically nearby, not a valid supply path.
		_add_edge(
			sim.graph,
			sink.node_id,
			gen.node_id,
			[Vector3i(3, 0, 0), Vector3i(2, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 0, 0)],
		)
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		_start_demand(sim, sink.node_id, 1)
		_runner.assert_false(
			sim.dispatcher.has_valid_supply_route(sink.node_id),
			"SGR1 reverse wire is not a valid route",
		)
	)

	_runner.run_case("connecting_valid_route_clears_warning", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		_start_demand(sim, sink.node_id, 1)
		_runner.assert_false(sim.dispatcher.has_valid_supply_route(sink.node_id), "SGR2 starts disconnected")
		_add_edge(
			sim.graph,
			gen.node_id,
			sink.node_id,
			[Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)],
		)
		_runner.assert_true(sim.dispatcher.has_valid_supply_route(sink.node_id), "SGR2 valid route found")
	)

	_runner.run_case("transformer_path_is_recognised", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		sim.generators.register_dedicated_generator(gen.node_id, 1)
		sim.generator_system.on_generator_registered(gen.node_id, 1)
		sim.transformers.register_generic_transformer(tx.node_id, TransformerRules.Direction.STEP_UP)
		sim.transformer_system.on_transformer_registered(tx.node_id)
		_start_demand(sim, sink.node_id, 2)
		var finder = load("res://scripts/sim/route/route_finder.gd").new()
		var routed: Dictionary = finder.find_best_route(
			sim.graph,
			sim.generators,
			sim.generator_system,
			sim.sinks,
			sim.transformers,
			sim.transformer_system,
			sim.sinks.get_active_request_id(sink.node_id),
			sink.node_id,
			2,
		)
		_runner.assert_true(
			bool(routed.get("ok", false)),
			"SGR3 transformer path supplies T2 reason=%s" % String(routed.get("reason", "")),
		)
		_runner.assert_true(
			sim.dispatcher.has_valid_supply_route(sink.node_id),
			"SGR3 dispatcher agrees transformer path is valid",
		)
		var missing = _harness()
		var g2 = missing.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var s2 = missing.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(
			missing.graph,
			g2.node_id,
			s2.node_id,
			[Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)],
		)
		missing.generators.register_dedicated_generator(g2.node_id, 1)
		missing.generator_system.on_generator_registered(g2.node_id, 1)
		_start_demand(missing, s2.node_id, 2)
		_runner.assert_false(
			missing.dispatcher.has_valid_supply_route(s2.node_id),
			"SGR3 T1 generator cannot supply T2 without transformer",
		)
	)

	_runner.run_case("disconnected_glow_activates_and_clears_with_route", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		_start_demand(sim, sink.node_id, 1)
		var PowerSink = load("res://scenes/Entities/PowerSink/power_sink.gd")
		var view = PowerSink.new()
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null:
			_runner.assert_true(false, "SGR-GLOW scene tree missing")
			return
		var anchor := Control.new()
		var indicators := HBoxContainer.new()
		indicators.custom_minimum_size = Vector2(32.0, 12.0)
		anchor.add_child(indicators)
		view.add_child(anchor)
		tree.root.add_child(view)
		view.demand_indicator_anchor = anchor
		view.demand_indicators = indicators
		view.demand_tier = 1
		view.visual_tier = 1
		view._sim = sim
		view._sink_node_id = sink.node_id
		view._rebuild_indicators()
		view._refresh_indicators()
		view._update_route_warning(0.0)
		view.advance_route_warning_visuals(0.25)
		_runner.assert_true(view.has_disconnected_route_warning(), "SGR-GLOW warning when no route")
		_runner.assert_true(view.has_patience_route_warning_visual(), "SGR-GLOW exclamation marks shown")
		_runner.assert_true(view.get_route_warning_outline_alpha() > 0.0, "SGR-GLOW marks have alpha")
		var alpha_high: float = view.get_route_warning_outline_alpha()
		view.advance_route_warning_visuals(0.65)
		var alpha_low: float = view.get_route_warning_outline_alpha()
		_runner.assert_true(alpha_high > alpha_low, "SGR-GLOW mark opacity fades")
		_runner.assert_true(alpha_high >= 0.9, "SGR-GLOW bright pulse is opaque")
		_runner.assert_eq(view.demand_indicator_anchor.position.y, -41.0, "SGR-GLOW indicator sits lower")
		_runner.assert_null(anchor.get_node_or_null("RouteWarningGlow"), "SGR-GLOW no rectangle glow")
		_runner.assert_eq(view._route_warning_left.text, "!", "SGR-GLOW left !")
		_runner.assert_eq(view._route_warning_right.text, "!", "SGR-GLOW right !")
		_runner.assert_true(view._route_warning_left.visible, "SGR-GLOW left visible")
		_runner.assert_true(view._route_warning_right.visible, "SGR-GLOW right visible")
		var edge_id: int = _add_edge(
			sim.graph,
			gen.node_id,
			sink.node_id,
			[Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)],
		)
		view._refresh_indicators()
		view._update_route_warning(0.0)
		_runner.assert_false(view.has_disconnected_route_warning(), "SGR-GLOW clears when route exists")
		var reconnect_alpha: float = view.get_route_warning_outline_alpha()
		view.advance_route_warning_visuals(0.05)
		_runner.assert_true(
			view.get_route_warning_outline_alpha() < reconnect_alpha,
			"SGR-GLOW fades out instead of popping off",
		)
		view.advance_route_warning_visuals(0.25)
		_runner.assert_false(view.has_patience_route_warning_visual(), "SGR-GLOW overlay clears")
		sim.graph.remove_edge(edge_id)
		view._refresh_indicators()
		view._update_route_warning(0.0)
		_runner.assert_true(view.has_disconnected_route_warning(), "SGR-GLOW warning returns after disconnect")
		view.advance_route_warning_visuals(0.25)
		_runner.assert_true(view.has_patience_route_warning_visual(), "SGR-GLOW marks return after disconnect")
		view.queue_free()
	)


func _run_indicator_tests() -> void:
	_runner.run_case("indicator_modes_fill_left_to_right", func() -> void:
		var sinks = SinkSystem.new()
		sinks.register_sink(4, 1, 0.0, {"start_state": SinkState.State.UNPOWERED})
		var runtime = sinks.get_runtime_state(4)
		runtime.visual_tier = 3
		sinks._begin_demand_cycle(runtime)
		var PowerSink = load("res://scenes/Entities/PowerSink/power_sink.gd")
		var sink = PowerSink.new()
		_assert_modes(sink, runtime, ["empty", "empty", "empty"], "SGR4 0/3")
		sinks.debug_deliver_active_request_for_sink(4)
		_assert_modes(sink, runtime, ["powered", "empty", "empty"], "SGR4 1/3")
		sinks.debug_deliver_active_request_for_sink(4)
		_assert_modes(sink, runtime, ["powered", "powered", "empty"], "SGR4 2/3")
		sinks.debug_deliver_active_request_for_sink(4)
		_assert_modes(sink, runtime, ["powered", "powered", "powered"], "SGR4 3/3")
	)


func _assert_modes(sink, runtime, expected: Array, label: String) -> void:
	var modes: Array[String] = []
	for slot_index in range(3):
		modes.append(
			sink._display_mode_for_slot(
				runtime.state,
				slot_index,
				runtime.received_power,
				false,
			)
		)
	_runner.assert_eq(modes.size(), expected.size(), "%s count" % label)
	for index in range(expected.size()):
		_runner.assert_eq(str(modes[index]), str(expected[index]), "%s slot %d" % [label, index])


func _run_life_tests() -> void:
	_runner.run_case("all_campaign_levels_start_with_five_lives", func() -> void:
		var levels: Array = LevelPresets.all_levels()
		_runner.assert_eq(levels.size(), 15, "SGR5 fifteen levels")
		for level in levels:
			var config = LevelRunBuilder.build_run_config(level)
			_runner.assert_eq(int(config.starting_lives), 5, "SGR5 %s run lives" % String(level.level_id))
	)

	_runner.run_case("large_sink_overflow_reaches_zero_and_game_over", func() -> void:
		var sim = _spawn_run_sim()
		if sim == null:
			_runner.assert_true(false, "SGR6 sim unavailable")
			return
		sim.sinks.paused = false
		sim.run_director.run_state = RunState.State.RUNNING
		sim.run_director.config.starting_lives = 2
		sim.sinks.register_sink(9, 1, 0.05)
		var runtime = sim.sinks.get_runtime_state(9)
		runtime.visual_tier = 3
		sim.sinks._fail_sink(runtime)
		sim.run_director._on_sink_failed(9, 1)
		_runner.assert_eq(sim.sinks.get_failure_life_loss(), 3, "SGR6 three lives lost")
		_runner.assert_eq(
			maxi(0, sim.run_director.config.starting_lives - sim.run_director.failure_count),
			0,
			"SGR6 remaining clamped to 0",
		)
		_runner.assert_eq(sim.run_director.run_state, RunState.State.LOST, "SGR6 game over")
		_teardown_run_sim(sim)
	)


func _spawn_run_sim():
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	var LevelSimulation = load("res://scripts/sim/level_simulation.gd")
	var sim = LevelSimulation.new()
	sim.autostart_run = false
	sim.process_mode = Node.PROCESS_MODE_DISABLED
	sim.name = "TestSinkGameplaySimulation"
	tree.root.add_child(sim)
	sim.run_director.start_new_run(RunDefaults.mvp_config())
	return sim


func _teardown_run_sim(sim) -> void:
	if sim == null:
		return
	if sim.run_director != null:
		sim.run_director._disconnect_run_signals()
	sim.queue_free()
