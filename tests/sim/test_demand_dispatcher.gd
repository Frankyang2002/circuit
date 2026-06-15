extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var GridGraph
var GraphNodeKind
var GraphOpResult
var GeneratorRegistry
var SinkSystem
var DemandDispatcher
var DemandRequestState
var RouteScorer
var EnergyTier
var CommittedRoute
var RouteStep


var RouteFinder
var GeneratorSystem
var TransformerRegistry
var TransformerSystem


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	if DemandDispatcher == null:
		push_error("Dispatcher test dependencies failed to load.")
		_runner.failures += 1
		return _result()
	_run_dispatch_tests()
	_run_invalidation_tests()
	_run_tiebreak_and_timing_tests()
	_runner.summary("Demand dispatcher tests")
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
	GraphOpResult = load(graph_dir.path_join("graph_op_result.gd"))
	GeneratorRegistry = load(sim_dir.path_join("generator/generator_registry.gd"))
	GeneratorSystem = load(sim_dir.path_join("generator/generator_system.gd"))
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	RouteStep = load(sim_dir.path_join("route/route_step.gd"))
	CommittedRoute = load(sim_dir.path_join("route/committed_route.gd"))
	RouteScorer = load(sim_dir.path_join("route/route_scorer.gd"))
	RouteFinder = load(sim_dir.path_join("route/route_finder.gd"))
	GeneratorSystem = load(sim_dir.path_join("generator/generator_system.gd"))
	TransformerRegistry = load(sim_dir.path_join("transformer/transformer_registry.gd"))
	TransformerSystem = load(sim_dir.path_join("transformer/transformer_system.gd"))
	load(sim_dir.path_join("route/route_validator.gd"))
	load(sim_dir.path_join("route/route_reservation_record.gd"))
	DemandDispatcher = load(sim_dir.path_join("dispatch/demand_dispatcher.gd"))
	DemandRequestState = load(sim_dir.path_join("demand/demand_request_state.gd"))


func _harness():
	var graph = GridGraph.new()
	var generators = GeneratorRegistry.new()
	var sinks = SinkSystem.new()
	var sim = {
		"graph": graph,
		"generators": generators,
		"sinks": sinks,
		"binding": null,
		"placement": null,
	}
	var generator_system = GeneratorSystem.new()
	generator_system.configure(sim)
	sim["generator_system"] = generator_system
	var dispatcher = DemandDispatcher.new()
	dispatcher.configure(sim)
	sim["dispatcher"] = dispatcher
	sim["transformers"] = TransformerRegistry.new()
	var transformer_system = TransformerSystem.new()
	transformer_system.configure(sim)
	sim["transformer_system"] = transformer_system
	return sim


func _path(cells: Array) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for cell in cells:
		out.append(cell)
	return out


func _add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	var result = graph.add_edge(from_id, to_id, _path(cells))
	return result.edge_id


func _make_request(sim, sink_id: int, tier: int = 1) -> int:
	sim.sinks.register_sink(sink_id, tier, 0.1)
	sim.sinks.advance(0.2)
	return sim.sinks.get_active_request_id(sink_id)


func _dispatch(sim) -> void:
	sim.dispatcher.advance(sim.dispatcher.dispatch_interval)


func _advance_production(sim, seconds: float = -1.0) -> void:
	var delta = sim.dispatcher.dispatch_interval if seconds < 0.0 else seconds
	sim.generator_system.advance(delta)


func _run_dispatch_tests() -> void:
	_runner.run_case("dispatch_core", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(sim.graph, gen.node_id, sink.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		var request_id := _make_request(sim, sink.node_id, 1)
		_dispatch(sim)
		var request = sim.sinks.get_request(request_id)
		_runner.assert_eq(request.state, DemandRequestState.State.RESERVED, "D1 reserves connected request")

		var disconnected = _harness()
		var g2 = disconnected.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var s2 = disconnected.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		disconnected.generators.register_generator(g2.node_id, EnergyTier.all_tiers())
		var req2 := _make_request(disconnected, s2.node_id, 1)
		_dispatch(disconnected)
		_runner.assert_eq(
			disconnected.sinks.get_request(req2).state,
			DemandRequestState.State.UNASSIGNED,
			"D2 disconnected remains unassigned",
		)

		var directed = _harness()
		var g3 = directed.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var s3 = directed.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(directed.graph, g3.node_id, s3.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		directed.generators.register_generator(g3.node_id, EnergyTier.all_tiers())
		var req3 := _make_request(directed, s3.node_id, 1)
		_dispatch(directed)
		var route = directed.dispatcher.get_route_for_request(req3)
		_runner.assert_true(route.get_node_ids()[0] == g3.node_id, "D3 directed path from generator")

		var reverse = _harness()
		var g4 = reverse.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(2, 0, 0))
		var s4 = reverse.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, 0, 0))
		_add_edge(reverse.graph, s4.node_id, g4.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		reverse.generators.register_generator(g4.node_id, EnergyTier.all_tiers())
		var req4 := _make_request(reverse, s4.node_id, 1)
		_dispatch(reverse)
		_runner.assert_eq(reverse.sinks.get_request(req4).state, DemandRequestState.State.UNASSIGNED, "D4 reverse rejected")

		var tier_block = _harness()
		var g5 = tier_block.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var s5 = tier_block.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(tier_block.graph, g5.node_id, s5.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		tier_block.generators.register_generator(g5.node_id, [1, 2] as Array[int])
		var req5 := _make_request(tier_block, s5.node_id, 5)
		_dispatch(tier_block)
		_runner.assert_eq(tier_block.sinks.get_request(req5).state, DemandRequestState.State.UNASSIGNED, "D5 tier mismatch")

		for tier in EnergyTier.all_tiers():
			var all = _harness()
			var ga = all.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
			var sa = all.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
			_add_edge(all.graph, ga.node_id, sa.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
			all.generators.register_generator(ga.node_id, EnergyTier.all_tiers())
			var reqa := _make_request(all, sa.node_id, tier)
			_dispatch(all)
			_runner.assert_eq(all.sinks.get_request(reqa).state, DemandRequestState.State.RESERVED, "D6 tier %d" % tier)

		var once = _harness()
		var g7 = once.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var s7 = once.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(once.graph, g7.node_id, s7.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		once.generators.register_generator(g7.node_id, EnergyTier.all_tiers())
		var req7 := _make_request(once, s7.node_id, 1)
		_dispatch(once)
		_dispatch(once)
		_runner.assert_eq(once.sinks.get_reserved_request_ids().size(), 1, "D7 reserved once")
		_runner.assert_eq(once.dispatcher.get_route_for_request(req7).get_route_id(), 1, "D8 no duplicate routes")

		var route_shape = _harness()
		var g8 = route_shape.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var j8 = route_shape.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(1, 0, 0))
		var s8 = route_shape.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(route_shape.graph, g8.node_id, j8.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(route_shape.graph, j8.node_id, s8.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		route_shape.generators.register_generator(g8.node_id, EnergyTier.all_tiers())
		var req8 := _make_request(route_shape, s8.node_id, 2)
		_dispatch(route_shape)
		var r8 = route_shape.dispatcher.get_route_for_request(req8)
		_runner.assert_eq(r8.get_node_ids().size(), 3, "D9 route nodes")
		_runner.assert_eq(r8.get_edge_ids().size(), 2, "D9 route edges")
		_runner.assert_eq(r8.get_node_ids()[0], g8.node_id, "D10 starts at generator")
		_runner.assert_eq(r8.get_node_ids()[2], s8.node_id, "D10 ends at sink")
		for step in r8.get_steps():
			_runner.assert_eq(step.get_energy_tier(), 2, "D11 constant tier")

		var edge = sim.graph.get_edge(sim.dispatcher.get_route_for_request(request_id).get_edge_ids()[0])
		_runner.assert_eq(RouteScorer.edge_distance_cells(edge.get_grid_path()), 2, "D12 edge distance")

		var score_sim = _harness()
		var gs = score_sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var ss = score_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		var jm = score_sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(1, 0, 0))
		_add_edge(score_sim.graph, gs.node_id, jm.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(score_sim.graph, jm.node_id, ss.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_add_edge(
			score_sim.graph,
			gs.node_id,
			ss.node_id,
			[
				Vector3i(0, 0, 0),
				Vector3i(0, 1, 0),
				Vector3i(0, 2, 0),
				Vector3i(1, 2, 0),
				Vector3i(2, 2, 0),
				Vector3i(2, 1, 0),
				Vector3i(2, 0, 0),
			],
		)
		score_sim.generators.register_generator(gs.node_id, EnergyTier.all_tiers())
		var reqs := _make_request(score_sim, ss.node_id, 1)
		_dispatch(score_sim)
		var winner = score_sim.dispatcher.get_route_for_request(reqs)
		_runner.assert_eq(winner.get_edge_ids().size(), 2, "D13 shorter physical path wins")

		var multi = _harness()
		var gm = multi.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sm1 = multi.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		var sm2 = multi.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, 2, 0))
		_add_edge(multi.graph, gm.node_id, sm1.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_add_edge(multi.graph, gm.node_id, sm2.node_id, [Vector3i(0, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 2, 0)])
		multi.generators.register_generator(gm.node_id, EnergyTier.all_tiers())
		var r1 := _make_request(multi, sm1.node_id, 1)
		var r2 := _make_request(multi, sm2.node_id, 1)
		_dispatch(multi)
		_runner.assert_eq(multi.sinks.get_reserved_request_ids().size(), 2, "D16 multiple reserves")
		_runner.assert_true(
			multi.dispatcher.get_route_for_request(r1).get_generator_node_id()
			== multi.dispatcher.get_route_for_request(r2).get_generator_node_id(),
			"D16 same generator allowed",
		)
	)


func _run_invalidation_tests() -> void:
	_runner.run_case("invalidation", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		var edge_result = sim.graph.add_edge(
			gen.node_id,
			sink.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
		)
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		var request_id := _make_request(sim, sink.node_id, 1)
		_dispatch(sim)
		sim.graph.remove_edge(edge_result.edge_id)
		_dispatch(sim)
		_runner.assert_eq(sim.sinks.get_request(request_id).state, DemandRequestState.State.UNASSIGNED, "D18 invalidated")
		var deadline = sim.sinks.get_request(request_id).failure_deadline_sim_time
		_runner.assert_true(deadline > 0.0, "D19 deadline preserved")

		var gen_remove = _harness()
		var g = gen_remove.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var s = gen_remove.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(gen_remove.graph, g.node_id, s.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		gen_remove.generators.register_generator(g.node_id, EnergyTier.all_tiers())
		var reqg := _make_request(gen_remove, s.node_id, 1)
		_dispatch(gen_remove)
		gen_remove.generators.unregister_generator(g.node_id)
		_dispatch(gen_remove)
		_runner.assert_eq(gen_remove.sinks.get_request(reqg).state, DemandRequestState.State.UNASSIGNED, "D20 generator removed")

		var disable = _harness()
		var gd = disable.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sd = disable.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(disable.graph, gd.node_id, sd.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		disable.generators.register_generator(gd.node_id, EnergyTier.all_tiers())
		var reqd := _make_request(disable, sd.node_id, 1)
		_dispatch(disable)
		disable.generators.set_enabled(gd.node_id, false)
		_dispatch(disable)
		_runner.assert_eq(disable.sinks.get_request(reqd).state, DemandRequestState.State.UNASSIGNED, "D24 disabled")

		var tier_change = _harness()
		var gt = tier_change.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var st = tier_change.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(tier_change.graph, gt.node_id, st.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		tier_change.generators.register_generator(gt.node_id, EnergyTier.all_tiers())
		var reqt := _make_request(tier_change, st.node_id, 5)
		_dispatch(tier_change)
		tier_change.generators.set_producible_tiers(gt.node_id, [1, 2] as Array[int])
		_dispatch(tier_change)
		_runner.assert_eq(tier_change.sinks.get_request(reqt).state, DemandRequestState.State.UNASSIGNED, "D25 tier capability")

		var xfmr = _harness()
		var gx = xfmr.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx = xfmr.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sx = xfmr.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(xfmr.graph, gx.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(xfmr.graph, tx.node_id, sx.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		xfmr.generators.register_generator(gx.node_id, EnergyTier.all_tiers())
		var reqx := _make_request(xfmr, sx.node_id, 2)
		_dispatch(xfmr)
		_runner.assert_eq(xfmr.sinks.get_request(reqx).state, DemandRequestState.State.UNASSIGNED, "D26 transformer unregistered")

		var xfmr_ok = _harness()
		var gx2 = xfmr_ok.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx2 = xfmr_ok.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sx2 = xfmr_ok.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(xfmr_ok.graph, gx2.node_id, tx2.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(xfmr_ok.graph, tx2.node_id, sx2.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		xfmr_ok.generators.register_generator(gx2.node_id, EnergyTier.all_tiers())
		xfmr_ok.transformers.register_transformer(tx2.node_id, 1, 2)
		var reqx2 := _make_request(xfmr_ok, sx2.node_id, 2)
		_dispatch(xfmr_ok)
		_runner.assert_eq(xfmr_ok.sinks.get_request(reqx2).state, DemandRequestState.State.RESERVED, "D26 transformer registered")

		var retry = _harness()
		var gr = retry.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sr = retry.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		retry.generators.register_generator(gr.node_id, EnergyTier.all_tiers())
		var reqr := _make_request(retry, sr.node_id, 1)
		_dispatch(retry)
		var rev_before = retry.graph.get_topology_revision()
		_dispatch(retry)
		_dispatch(retry)
		_runner.assert_eq(retry.sinks.get_request(reqr).state, DemandRequestState.State.UNASSIGNED, "D19 no repeat search")
		_add_edge(retry.graph, gr.node_id, sr.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_runner.assert_true(retry.graph.get_topology_revision() > rev_before, "D18 topology changed")
		_dispatch(retry)
		_runner.assert_eq(retry.sinks.get_request(reqr).state, DemandRequestState.State.RESERVED, "D18 retry after connect")

		var deliver = _harness()
		var gd2 = deliver.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sd2 = deliver.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(deliver.graph, gd2.node_id, sd2.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		deliver.generators.register_generator(gd2.node_id, EnergyTier.all_tiers())
		var reqdel := _make_request(deliver, sd2.node_id, 1)
		_dispatch(deliver)
		_runner.assert_true(deliver.sinks.debug_deliver_request(reqdel), "D32 debug deliver reserved")
		_runner.assert_null(deliver.dispatcher.get_route_for_request(reqdel), "D29 route cleaned")

		var pause = _harness()
		var gp = pause.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sp = pause.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		pause.generators.register_generator(gp.node_id, EnergyTier.all_tiers())
		var reqp := _make_request(pause, sp.node_id, 1)
		pause.dispatcher.paused = true
		_dispatch(pause)
		_runner.assert_eq(pause.sinks.get_request(reqp).state, DemandRequestState.State.UNASSIGNED, "D33 paused")

		var immut = _harness()
		var gi = immut.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var si = immut.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(immut.graph, gi.node_id, si.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		immut.generators.register_generator(gi.node_id, EnergyTier.all_tiers())
		var reqi := _make_request(immut, si.node_id, 1)
		_dispatch(immut)
		var route = immut.dispatcher.get_route_for_request(reqi)
		var nodes = route.get_node_ids()
		nodes.append(99)
		_runner.assert_eq(route.get_node_ids().size(), 2, "D35 node array copy")
		var steps = route.get_steps()
		if not steps.is_empty():
			steps[0].duplicate_step()
		_runner.assert_eq(route.get_steps().size(), steps.size(), "D36 step copy")

		var terminal = _harness()
		var gt2 = terminal.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var st2 = terminal.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(terminal.graph, gt2.node_id, st2.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		terminal.generators.register_generator(gt2.node_id, EnergyTier.all_tiers())
		var reqf := _make_request(terminal, st2.node_id, 1)
		_dispatch(terminal)
		terminal.sinks.advance(terminal.sinks.timing.failure_countdown + 1.0)
		_runner.assert_eq(terminal.sinks.get_request(reqf).state, DemandRequestState.State.FAILED, "D30 failed terminal")
		_runner.assert_null(terminal.dispatcher.get_route_for_request(reqf), "D30 failed route cleaned")
	)


func _run_tiebreak_and_timing_tests() -> void:
	_runner.run_case("tiebreak_and_timing", func() -> void:
		var tie = _harness()
		var g1 = tie.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var g2 = tie.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(4, 0, 0))
		var sink = tie.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(tie.graph, g1.node_id, sink.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_add_edge(tie.graph, g2.node_id, sink.node_id, [Vector3i(4, 0, 0), Vector3i(3, 0, 0), Vector3i(2, 0, 0)])
		tie.generators.register_generator(g1.node_id, EnergyTier.all_tiers())
		tie.generators.register_generator(g2.node_id, EnergyTier.all_tiers())
		var req := _make_request(tie, sink.node_id, 1)
		_dispatch(tie)
		var route = tie.dispatcher.get_route_for_request(req)
		_runner.assert_eq(route.get_generator_node_id(), g1.node_id, "D14 equal-cost picks lower generator id")

		var relax = _harness()
		var gr = relax.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var branch_a = relax.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(1, 1, 0))
		var branch_b = relax.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(1, -1, 0))
		var merge = relax.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
		var sink_r = relax.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		var e_gen_a = _add_edge(
			relax.graph,
			gr.node_id,
			branch_a.node_id,
			[Vector3i(0, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0)],
		)
		var e_gen_b = _add_edge(
			relax.graph,
			gr.node_id,
			branch_b.node_id,
			[Vector3i(0, 0, 0), Vector3i(0, -1, 0), Vector3i(1, -1, 0)],
		)
		var e_a_merge = _add_edge(
			relax.graph,
			branch_a.node_id,
			merge.node_id,
			[Vector3i(1, 1, 0), Vector3i(2, 1, 0), Vector3i(2, 0, 0)],
		)
		var e_b_merge = _add_edge(
			relax.graph,
			branch_b.node_id,
			merge.node_id,
			[Vector3i(1, -1, 0), Vector3i(2, -1, 0), Vector3i(2, 0, 0)],
		)
		_add_edge(relax.graph, merge.node_id, sink_r.node_id, [Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		relax.generators.register_generator(gr.node_id, EnergyTier.all_tiers())
		var finder = RouteFinder.new()
		var found = finder.find_best_route(
			relax.graph,
			relax.generators,
			relax.generator_system,
			relax.sinks,
			null,
			null,
			1,
			sink_r.node_id,
			1,
		)
		_runner.assert_true(found.get("ok", false), "D15 route found")
		_runner.assert_eq(found["edge_ids"][0], e_gen_a, "D15 equal merge cost keeps lower edge-id branch")
		_runner.assert_eq(found["edge_ids"][1], e_a_merge, "D15 merge edge from preferred branch")

		var once = _harness()
		var go = once.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var so = once.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(once.graph, go.node_id, so.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		once.generators.register_generator(go.node_id, EnergyTier.all_tiers())
		var reqo := _make_request(once, so.node_id, 1)
		_dispatch(once)
		var route_id_before = once.dispatcher.get_route_for_request(reqo).get_route_id()
		_dispatch(once)
		_runner.assert_eq(once.dispatcher.get_route_for_request(reqo).get_route_id(), route_id_before, "D17 one reservation")

		var mutation = _harness()
		var gm = mutation.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sm = mutation.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(mutation.graph, gm.node_id, sm.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		mutation.generators.register_generator(gm.node_id, EnergyTier.all_tiers())
		var reqm := _make_request(mutation, sm.node_id, 1)
		_dispatch(mutation)
		mutation.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(5, 5, 0))
		_dispatch(mutation)
		_runner.assert_eq(mutation.sinks.get_request(reqm).state, DemandRequestState.State.RESERVED, "D28 unrelated revision keeps route")

		var cancel = _harness()
		var gc = cancel.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sc = cancel.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(cancel.graph, gc.node_id, sc.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		cancel.generators.register_generator(gc.node_id, EnergyTier.all_tiers())
		var reqc := _make_request(cancel, sc.node_id, 1)
		_dispatch(cancel)
		cancel.sinks.cancel_request(reqc)
		_runner.assert_null(cancel.dispatcher.get_route_for_request(reqc), "D31 cancelled route cleaned")
		_runner.assert_eq(cancel.sinks.get_request(reqc).state, DemandRequestState.State.CANCELLED, "D31 cancelled state")

		var interval = _harness()
		var gi = interval.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var si = interval.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		interval.generators.register_generator(gi.node_id, EnergyTier.all_tiers())
		var reqi := _make_request(interval, si.node_id, 1)
		interval.dispatcher.advance(0.49)
		_runner.assert_eq(interval.sinks.get_request(reqi).state, DemandRequestState.State.UNASSIGNED, "D34 interval not elapsed")
		interval.dispatcher.advance(0.01)
		_runner.assert_eq(interval.sinks.get_request(reqi).state, DemandRequestState.State.UNASSIGNED, "D34 still disconnected")
		_add_edge(interval.graph, gi.node_id, si.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		interval.dispatcher.advance(0.5)
		_runner.assert_eq(interval.sinks.get_request(reqi).state, DemandRequestState.State.RESERVED, "D34 interval dispatches")

		var detect = _harness()
		var gd = detect.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sd = detect.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 0, 0))
		_add_edge(detect.graph, gd.node_id, sd.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		detect.generators.register_generator(gd.node_id, EnergyTier.all_tiers())
		var reqd := _make_request(detect, sd.node_id, 1)
		_dispatch(detect)
		detect.graph.remove_edge(detect.graph.get_all_edge_ids()[0])
		_dispatch(detect)
		_runner.assert_eq(detect.sinks.get_request(reqd).state, DemandRequestState.State.UNASSIGNED, "D27 graph mutation detected")
	)


func _run_more_tests() -> void:
	pass
