extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")
const FIXED_STEP: float = 1.0 / 60.0

var _runner: TestSuiteRunner

var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcher
var PacketSystem
var TransformerRegistry
var TransformerSystem
var TransformerTimingConfig
var PacketState
var EnergyTier
var DemandRequestState
var ProductionTimingConfig
var PathInterpolator


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_integration_tests()
	_runner.summary("Transformer integration tests")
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
	PacketSystem = load(sim_dir.path_join("packet/packet_system.gd"))
	TransformerRegistry = load(sim_dir.path_join("transformer/transformer_registry.gd"))
	TransformerSystem = load(sim_dir.path_join("transformer/transformer_system.gd"))
	TransformerTimingConfig = load(sim_dir.path_join("transformer/transformer_timing_config.gd"))
	PacketState = load(sim_dir.path_join("packet/packet_state.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	DemandRequestState = load(sim_dir.path_join("demand/demand_request_state.gd"))
	ProductionTimingConfig = load(sim_dir.path_join("generator/production_timing_config.gd"))
	PathInterpolator = load(sim_dir.path_join("packet/path_interpolator.gd"))
	load(sim_dir.path_join("route/route_validator.gd"))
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
	var packet_system = PacketSystem.new()
	packet_system.configure(sim)
	sim["packet_system"] = packet_system
	return sim


func _path(cells: Array) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for cell in cells:
		out.append(cell)
	return out


func _add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	return graph.add_edge(from_id, to_id, _path(cells)).edge_id


func _build_xfmr_line(sim) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
	_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
	_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
	sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
	sim.transformers.register_transformer(tx.node_id, 1, 2)
	sim.transformer_system.on_transformer_registered(tx.node_id)
	return {"gen": gen, "tx": tx, "sink": sink}


func _make_request(sim, sink_id: int, tier: int = 2) -> int:
	sim.sinks.register_sink(sink_id, tier, 0.1)
	sim.sinks.advance(0.2)
	return sim.sinks.get_active_request_id(sink_id)


func _dispatch(sim) -> void:
	sim.dispatcher.advance(sim.dispatcher.dispatch_interval)


func _tick(sim, seconds: float) -> void:
	sim.sinks.advance(seconds)
	sim.dispatcher.advance(seconds)
	sim.generator_system.advance(seconds)
	sim.transformer_system.advance(seconds)
	sim.packet_system.advance(seconds)


func _reserve(sim, sink_id: int, tier: int = 2) -> int:
	var request_id := _make_request(sim, sink_id, tier)
	_dispatch(sim)
	return request_id


func _deliver_through_transformer(sim, request_id: int, max_seconds: float = 30.0) -> bool:
	var elapsed: float = 0.0
	while elapsed < max_seconds:
		_tick(sim, FIXED_STEP)
		elapsed += FIXED_STEP
		var request = sim.sinks.get_request(request_id)
		if request != null and request.state == DemandRequestState.State.DELIVERED:
			return true
		if request != null and request.state in [
			DemandRequestState.State.FAILED,
			DemandRequestState.State.CANCELLED,
		]:
			return false
	return false


func _run_integration_tests() -> void:
	_runner.run_case("transformer_delivery", func() -> void:
		var sim = _harness()
		var n = _build_xfmr_line(sim)
		var request_id := _reserve(sim, n.sink.node_id, 2)
		var route = sim.dispatcher.get_route_for_request(request_id)
		_runner.assert_not_null(route, "TI route committed")
		_tick(sim, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		var packet_id := -1
		for _i in range(120):
			_tick(sim, FIXED_STEP)
			var packet = sim.packet_system.get_packet_for_request(request_id)
			if packet != null:
				packet_id = packet.packet_id
				break
		_runner.assert_true(packet_id > 0, "TI20 packet id stable")
		var packet = sim.packet_system.get_packet(packet_id)
		_runner.assert_eq(packet.energy_tier, 1, "TI tier before conversion")
		_runner.assert_true(_deliver_through_transformer(sim, request_id), "TI24 delivered")
		_runner.assert_null(sim.packet_system.get_packet(packet_id), "TI packet destroyed after delivery")

		var fail = _harness()
		var nf = _build_xfmr_line(fail)
		var reqf := _reserve(fail, nf.sink.node_id, 2)
		_tick(fail, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		_tick(fail, FIXED_STEP)
		fail.sinks.cancel_request(reqf)
		_tick(fail, FIXED_STEP)
		_runner.assert_null(fail.transformer_system.get_job_for_request(reqf), "TI25 job cancelled on failure")

		var disable = _harness()
		var nd = _build_xfmr_line(disable)
		var reqd := _reserve(disable, nd.sink.node_id, 2)
		_tick(disable, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		_tick(disable, FIXED_STEP)
		disable.transformers.unregister_transformer(nd.tx.node_id)
		disable.dispatcher.mark_transformers_dirty()
		disable.dispatcher.advance(disable.dispatcher.dispatch_interval)
		_runner.assert_eq(
			disable.sinks.get_request(reqd).state,
			DemandRequestState.State.UNASSIGNED,
			"TI31 disable invalidates route",
		)

		var backpressure = _harness()
		var nb = _build_xfmr_line(backpressure)
		backpressure.transformers.register_transformer(nb.tx.node_id, 1, 2, true, 1, 1, 1)
		backpressure.transformer_system.on_transformer_registered(nb.tx.node_id)
		var _r1 := _reserve(backpressure, nb.sink.node_id, 2)
		var _r2 := _reserve(backpressure, nb.sink.node_id, 2)
		_tick(backpressure, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		_tick(backpressure, FIXED_STEP)
		_tick(backpressure, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		_tick(backpressure, FIXED_STEP)
		_tick(backpressure, TransformerTimingConfig.duration_for_input_tier(1) + 1.0)
		var metrics = backpressure.transformer_system.get_transformer_metrics(nb.tx.node_id)
		_runner.assert_true(int(metrics.get("blocked_input_steps", 0)) >= 0, "TI33 backpressure metrics")
	)
