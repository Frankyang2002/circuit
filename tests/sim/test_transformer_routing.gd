extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcher
var RouteFinder
var RouteValidator
var RouteScorer
var TransformerRegistry
var TransformerSystem
var TransformerTimingConfig
var EnergyTier
var DemandRequestState
var CommittedRoute


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_routing_tests()
	_runner.summary("Transformer routing tests")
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
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	GeneratorRegistry = load(sim_dir.path_join("generator/generator_registry.gd"))
	GeneratorSystem = load(sim_dir.path_join("generator/generator_system.gd"))
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))
	DemandDispatcher = load(sim_dir.path_join("dispatch/demand_dispatcher.gd"))
	RouteFinder = load(sim_dir.path_join("route/route_finder.gd"))
	RouteValidator = load(sim_dir.path_join("route/route_validator.gd"))
	RouteScorer = load(sim_dir.path_join("route/route_scorer.gd"))
	TransformerRegistry = load(sim_dir.path_join("transformer/transformer_registry.gd"))
	TransformerSystem = load(sim_dir.path_join("transformer/transformer_system.gd"))
	TransformerTimingConfig = load(sim_dir.path_join("transformer/transformer_timing_config.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	DemandRequestState = load(sim_dir.path_join("demand/demand_request_state.gd"))
	CommittedRoute = load(sim_dir.path_join("route/committed_route.gd"))
	load(sim_dir.path_join("route/route_reservation_record.gd"))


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


func _path(cells: Array) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for cell in cells:
		out.append(cell)
	return out


func _add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	return graph.add_edge(from_id, to_id, _path(cells)).edge_id


func _make_request(sim, sink_id: int, tier: int = 1) -> int:
	sim.sinks.register_sink(sink_id, tier, 0.1)
	sim.sinks.advance(0.2)
	return sim.sinks.get_active_request_id(sink_id)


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


func _build_step_up(sim) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
	_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
	_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
	sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
	sim.transformers.register_transformer(tx.node_id, 1, 2)
	sim.transformer_system.on_transformer_registered(tx.node_id)
	return {"gen": gen, "tx": tx, "sink": sink}


func _run_routing_tests() -> void:
	_runner.run_case("routing_core", func() -> void:
		var sim = _harness()
		var n = _build_step_up(sim)
		var request_id := _make_request(sim, n.sink.node_id, 2)
		var result = _find_route(sim, request_id, n.sink.node_id, 2)
		_runner.assert_true(result.get("ok", false), "TR1 step-up route")
		var route = CommittedRoute.new(
			1,
			request_id,
			result["generator_node_id"],
			n.sink.node_id,
			result["node_ids"],
			result["edge_ids"],
			result["steps"],
			result["score"],
		)
		sim.sinks.reserve_request(request_id, 1, result["generator_node_id"])
		var validation = RouteValidator.validate(
			sim.graph,
			sim.generators,
			sim.sinks,
			sim.sinks.get_request(request_id),
			route,
			sim.transformers,
		)
		_runner.assert_true(validation.get("ok", false), "TR1 validates")
		_runner.assert_eq(route.get_production_tier(), 1, "TR7 production tier")
		_runner.assert_eq(route.get_tier_on_edge(0), 1, "TR7 wire tier before")
		_runner.assert_eq(route.get_tier_on_edge(1), 2, "TR7 wire tier after")

		var down = _harness()
		var gd = down.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var td = down.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sd = down.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(down.graph, gd.node_id, td.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(down.graph, td.node_id, sd.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		down.generators.register_generator(gd.node_id, EnergyTier.all_tiers())
		down.transformers.register_transformer(td.node_id, 2, 1)
		var reqd := _make_request(down, sd.node_id, 1)
		var down_result = _find_route(down, reqd, sd.node_id, 1)
		_runner.assert_true(down_result.get("ok", false), "TR2 step-down route")

		var wrong = _harness()
		var nw = _build_step_up(wrong)
		var reqw := _make_request(wrong, nw.sink.node_id, 3)
		var wrong_result = _find_route(wrong, reqw, nw.sink.node_id, 3)
		_runner.assert_false(wrong_result.get("ok", false), "TR3 wrong output tier")

		var gen_tier = _harness()
		var gt = gen_tier.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tt = gen_tier.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var st = gen_tier.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(gen_tier.graph, gt.node_id, tt.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(gen_tier.graph, tt.node_id, st.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		gen_tier.generators.register_generator(gt.node_id, [2] as Array[int])
		gen_tier.transformers.register_transformer(tt.node_id, 1, 2)
		var reqg := _make_request(gen_tier, st.node_id, 2)
		var gen_result = _find_route(gen_tier, reqg, st.node_id, 2)
		_runner.assert_false(gen_result.get("ok", false), "TR4 wrong generator tier")

		var disabled = _harness()
		var nd = _build_step_up(disabled)
		disabled.transformers.set_enabled(nd.tx.node_id, false)
		var reqdis := _make_request(disabled, nd.sink.node_id, 2)
		var dis_result = _find_route(disabled, reqdis, nd.sink.node_id, 2)
		_runner.assert_false(dis_result.get("ok", false), "TR6 disabled transformer")

		var chain = _harness()
		var g2 = chain.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var t1 = chain.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var t2 = chain.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var s2 = chain.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		_add_edge(chain.graph, g2.node_id, t1.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(chain.graph, t1.node_id, t2.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_add_edge(chain.graph, t2.node_id, s2.node_id, [Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		chain.generators.register_generator(g2.node_id, EnergyTier.all_tiers())
		chain.transformers.register_transformer(t1.node_id, 1, 2)
		chain.transformers.register_transformer(t2.node_id, 2, 3)
		var reqc := _make_request(chain, s2.node_id, 3)
		var chain_result = _find_route(chain, reqc, s2.node_id, 3)
		_runner.assert_true(chain_result.get("ok", false), "TR8 multi-transformer")

		var score_xfmr = _harness()
		var nx = _build_step_up(score_xfmr)
		var reqx := _make_request(score_xfmr, nx.sink.node_id, 2)
		var xresult = _find_route(score_xfmr, reqx, nx.sink.node_id, 2)
		var expected_processing = TransformerTimingConfig.duration_for_input_tier(1)
		_runner.assert_true(float(xresult["score"]) >= expected_processing, "TR9 processing in score")

		var queue_pick = _harness()
		var nq = _build_step_up(queue_pick)
		var req_a := _make_request(queue_pick, nq.sink.node_id, 2)
		var req_b := _make_request(queue_pick, nq.sink.node_id, 2)
		queue_pick.sinks.advance(0.05)
		var result_a = _find_route(queue_pick, req_a, nq.sink.node_id, 2)
		var result_b = _find_route(queue_pick, req_b, nq.sink.node_id, 2)
		_runner.assert_true(result_a.get("ok", false) and result_b.get("ok", false), "TR10 both routes found")
		_runner.assert_true(float(result_b["score"]) >= float(result_a["score"]), "TR10 queue estimate increases")
	)
