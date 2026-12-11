extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")

var _runner: TestSuiteRunner

var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcher
var RouteFinder
var RouteValidator
var PacketSystem
var TransformerRegistry
var TransformerSystem
var EnergyTier
var DemandRequestState
var CommittedRoute
var ProductionTimingConfig


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_routing_tests()
	_run_integration_tests()
	_run_level_focus_tests()
	_runner.summary("Universal generator transformer routing tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	var graph_dir := root_dir.path_join("scripts/sim/graph/")
	var sim_dir := root_dir.path_join("scripts/sim/")
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	GeneratorRegistry = load(sim_dir.path_join("generator/generator_registry.gd"))
	GeneratorSystem = load(sim_dir.path_join("generator/generator_system.gd"))
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))
	DemandDispatcher = load(sim_dir.path_join("dispatch/demand_dispatcher.gd"))
	RouteFinder = load(sim_dir.path_join("route/route_finder.gd"))
	RouteValidator = load(sim_dir.path_join("route/route_validator.gd"))
	PacketSystem = load(sim_dir.path_join("packet/packet_system.gd"))
	TransformerRegistry = load(sim_dir.path_join("transformer/transformer_registry.gd"))
	TransformerSystem = load(sim_dir.path_join("transformer/transformer_system.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	DemandRequestState = load(sim_dir.path_join("demand/demand_request_state.gd"))
	CommittedRoute = load(sim_dir.path_join("route/committed_route.gd"))
	ProductionTimingConfig = load(sim_dir.path_join("generator/production_timing_config.gd"))
	load(sim_dir.path_join("route/route_reservation_record.gd"))


func _harness():
	return SimTestFactory.make_packet_sim(true)


func _path(cells: Array) -> Array[Vector3i]:
	return SimTestFactory.typed_path(cells)


func _add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	return SimTestFactory.add_edge(graph, from_id, to_id, cells)


func _make_request(sim, sink_id: int, tier: int = 1) -> int:
	return SimTestFactory.make_request(sim, sink_id, tier)


func _find_route(sim, request_id: int, sink_id: int, tier: int) -> Dictionary:
	var finder = RouteFinder.new()
	return finder.find_best_route(
		sim.graph,
		sim.generators,
		sim.generator_system,
		sim.sinks,
		sim.transformers,
		sim.transformer_system,
		request_id,
		sink_id,
		tier,
	)


func _dispatch(sim) -> void:
	SimTestFactory.dispatch(sim)


func _tick(sim, seconds: float) -> void:
	sim.sinks.advance(seconds)
	sim.dispatcher.advance(seconds)
	sim.generator_system.advance(seconds)
	sim.transformer_system.advance(seconds)
	sim.packet_system.advance(seconds)


func _register_universal(sim, node_id: int) -> void:
	sim.generators.register_universal_generator(node_id, true, 1)


func _run_routing_tests() -> void:
	_runner.run_case("universal_step_up_blue", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_register_universal(sim, gen.node_id)
		sim.transformers.register_transformer(tx.node_id, 1, 2)
		sim.transformer_system.on_transformer_registered(tx.node_id)
		var request_id := _make_request(sim, sink.node_id, 2)
		var result = _find_route(sim, request_id, sink.node_id, 2)
		_runner.assert_true(result.get("ok", false), "UTR1 route found")
		_runner.assert_eq(int(result.get("production_tier", 0)), 1, "UTR1 green production tier")
	)

	_runner.run_case("universal_two_step_up_cyan", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var t1 = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var t2 = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		_add_edge(sim.graph, gen.node_id, t1.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, t1.node_id, t2.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_add_edge(sim.graph, t2.node_id, sink.node_id, [Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		_register_universal(sim, gen.node_id)
		sim.transformers.register_transformer(t1.node_id, 1, 2)
		sim.transformers.register_transformer(t2.node_id, 2, 3)
		sim.transformer_system.on_transformer_registered(t1.node_id)
		sim.transformer_system.on_transformer_registered(t2.node_id)
		var request_id := _make_request(sim, sink.node_id, 3)
		var result = _find_route(sim, request_id, sink.node_id, 3)
		_runner.assert_true(result.get("ok", false), "UTR2 route found")
		_runner.assert_eq(int(result.get("production_tier", 0)), 1, "UTR2 green production tier")
	)

	_runner.run_case("universal_step_down_green", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_register_universal(sim, gen.node_id)
		sim.transformers.register_transformer(tx.node_id, 2, 1)
		sim.transformer_system.on_transformer_registered(tx.node_id)
		var request_id := _make_request(sim, sink.node_id, 1)
		var result = _find_route(sim, request_id, sink.node_id, 1)
		_runner.assert_true(result.get("ok", false), "UTR3 route found")
		_runner.assert_eq(int(result.get("production_tier", 0)), 2, "UTR3 blue production tier")
	)

	_runner.run_case("universal_vs_dedicated_cost", func() -> void:
		var sim = _harness()
		var uni = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var dedicated = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 2, 0))
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		_add_edge(sim.graph, uni.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)])
		_add_edge(sim.graph, dedicated.node_id, sink.node_id, [Vector3i(0, 2, 0), Vector3i(0, 1, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)])
		_register_universal(sim, uni.node_id)
		sim.generators.register_dedicated_generator(dedicated.node_id, 2, true, 1)
		sim.transformers.register_transformer(tx.node_id, 1, 2)
		sim.transformer_system.on_transformer_registered(tx.node_id)
		var request_id := _make_request(sim, sink.node_id, 2)
		var result = _find_route(sim, request_id, sink.node_id, 2)
		_runner.assert_true(result.get("ok", false), "UTR4 route found")
		_runner.assert_eq(int(result["generator_node_id"]), uni.node_id, "UTR4 shorter universal chosen")
	)

	_runner.run_case("impossible_chain_rejects", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_register_universal(sim, gen.node_id)
		sim.transformers.register_transformer(tx.node_id, 1, 2)
		sim.transformer_system.on_transformer_registered(tx.node_id)
		var request_id := _make_request(sim, sink.node_id, 4)
		var result = _find_route(sim, request_id, sink.node_id, 4)
		_runner.assert_false(result.get("ok", false), "UTR5 impossible chain rejected")
	)


func _run_integration_tests() -> void:
	_runner.run_case("universal_delivery_through_transformer", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_register_universal(sim, gen.node_id)
		sim.transformers.register_transformer(tx.node_id, 1, 2)
		sim.transformer_system.on_transformer_registered(tx.node_id)
		var request_id := _make_request(sim, sink.node_id, 2)
		_dispatch(sim)
		var route = sim.dispatcher.get_route_for_request(request_id)
		_runner.assert_not_null(route, "UTR6 route committed")
		_runner.assert_eq(route.get_production_tier(), 1, "UTR6 concrete production tier")
		_tick(sim, ProductionTimingConfig.duration_for_tier(1) + 0.5)
		var delivered := false
		for _i in range(600):
			_tick(sim, SimTestFactory.packet_fixed_step())
			var request = sim.sinks.get_request(request_id)
			if request != null and request.state == DemandRequestState.State.DELIVERED:
				delivered = true
				break
		_runner.assert_true(delivered, "UTR6 delivered through transformer")
	)

	_runner.run_case("restart_clears_universal_transformer_state", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_register_universal(sim, gen.node_id)
		sim.transformers.register_transformer(tx.node_id, 1, 2)
		sim.transformer_system.on_transformer_registered(tx.node_id)
		var request_id := _make_request(sim, sink.node_id, 2)
		_dispatch(sim)
		sim.generators.clear()
		sim.transformers.clear()
		sim.dispatcher.mark_generators_dirty()
		sim.dispatcher.mark_transformers_dirty()
		_dispatch(sim)
		var request = sim.sinks.get_request(request_id)
		_runner.assert_eq(request.state, DemandRequestState.State.UNASSIGNED, "UTR7 restart clears route")
	)


func _run_level_focus_tests() -> void:
	_runner.run_case("level10_converter_ring_transformers", func() -> void:
		var level = LevelPresets.converter_ring()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(config.starting_generators[0].tier, 1, "UTR8 L10 green generator")
		_runner.assert_eq(config.starting_step_up_transformer_tokens, 2, "UTR8 L10 step-up token")
		_runner.assert_eq(config.starting_step_down_transformer_tokens, 2, "UTR8 L10 step-down token")
		_runner.assert_eq(config.starting_transformers.size(), 0, "UTR8 L10 no fixed gate transformers")
	)

	_runner.run_case("level11_universal_token", func() -> void:
		var level = LevelPresets.five_demands()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(config.starting_step_up_transformer_tokens, 2, "UTR9 L11 step-up tokens")
		_runner.assert_eq(config.starting_generators.size(), 2, "UTR9 L11 west generators")
	)
