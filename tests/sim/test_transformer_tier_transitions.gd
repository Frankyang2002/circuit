extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const ProductionTimingConfig = preload("res://scripts/sim/generator/production_timing_config.gd")
const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")

var _runner: TestSuiteRunner

var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcher
var PacketSystem
var RouteFinder
var RouteValidator
var TransformerRegistry
var TransformerSystem
var TransformerRules
var TransformerJobState
var TransformerTimingConfig
var EnergyTier
var PacketState
var DemandRequestState


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_transition_rules_tests()
	_run_step_down_rules_tests()
	_run_routing_tests()
	_run_step_down_routing_tests()
	_run_system_tests()
	_run_step_down_system_tests()
	_run_indicator_tests()
	_runner.summary("Transformer tier transition tests")
	return _result()


func _result() -> Dictionary:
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
	PacketSystem = load(sim_dir.path_join("packet/packet_system.gd"))
	RouteFinder = load(sim_dir.path_join("route/route_finder.gd"))
	RouteValidator = load(sim_dir.path_join("route/route_validator.gd"))
	TransformerRegistry = load(sim_dir.path_join("transformer/transformer_registry.gd"))
	TransformerSystem = load(sim_dir.path_join("transformer/transformer_system.gd"))
	TransformerRules = load(sim_dir.path_join("transformer/transformer_rules.gd"))
	TransformerJobState = load(sim_dir.path_join("transformer/transformer_job_state.gd"))
	TransformerTimingConfig = load(sim_dir.path_join("transformer/transformer_timing_config.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	PacketState = load(sim_dir.path_join("packet/packet_state.gd"))
	DemandRequestState = load(sim_dir.path_join("demand/demand_request_state.gd"))
	load(sim_dir.path_join("route/route_reservation_record.gd"))


func _harness():
	return SimTestFactory.make_packet_sim(true)


func _path(cells: Array) -> Array[Vector3i]:
	return SimTestFactory.typed_path(cells)


func _add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	return SimTestFactory.add_edge(graph, from_id, to_id, cells)


func _make_request(sim, sink_id: int, tier: int) -> int:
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


func _reserve(sim, sink_id: int, tier: int) -> int:
	var request_id := _make_request(sim, sink_id, tier)
	_dispatch(sim)
	return request_id


func _produce_ready(sim, request_id: int) -> void:
	var job = sim.generator_system.get_job_for_request(request_id)
	if job == null:
		return
	_tick(sim, ProductionTimingConfig.duration_for_tier(job.get_required_energy_tier()) + 0.1)


func _release_at_transformer(sim, request_id: int) -> int:
	_produce_ready(sim, request_id)
	var packet = sim.packet_system.get_packet_for_request(request_id)
	if packet == null:
		_tick(sim, SimTestFactory.packet_fixed_step())
		packet = sim.packet_system.get_packet_for_request(request_id)
	if packet == null:
		return -1
	while packet.state == PacketState.State.MOVING:
		_tick(sim, SimTestFactory.packet_fixed_step())
		packet = sim.packet_system.get_packet(packet.packet_id)
		if packet == null:
			return -1
	return packet.packet_id


func _build_generic_line(sim, input_tier: int, output_tier: int) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
	_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
	_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
	sim.generators.register_generator(gen.node_id, [input_tier] as Array[int])
	_register_generic_step_up(sim, tx.node_id)
	return {"gen": gen, "tx": tx, "sink": sink, "output_tier": output_tier}


func _register_generic_step_up(sim, node_id: int) -> void:
	sim.transformers.register_generic_transformer(node_id, TransformerRules.Direction.STEP_UP)
	sim.transformer_system.on_transformer_registered(node_id)


func _register_generic_step_down(sim, node_id: int) -> void:
	sim.transformers.register_generic_transformer(node_id, TransformerRules.Direction.STEP_DOWN)
	sim.transformer_system.on_transformer_registered(node_id)


func _build_generic_step_down_line(sim, input_tier: int, output_tier: int) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
	_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
	_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
	sim.generators.register_generator(gen.node_id, [input_tier] as Array[int])
	_register_generic_step_down(sim, tx.node_id)
	return {"gen": gen, "tx": tx, "sink": sink, "output_tier": output_tier}


func _build_step_down_chain(sim, transformer_count: int, sink_tier: int, source_tier: int) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var nodes: Array = [gen]
	var x: int = 1
	for i in range(transformer_count):
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(x, 0, 0))
		_add_edge(
			sim.graph,
			nodes[nodes.size() - 1].node_id,
			tx.node_id,
			[Vector3i(x - 1, 0, 0), Vector3i(x, 0, 0)],
		)
		_register_generic_step_down(sim, tx.node_id)
		nodes.append(tx)
		x += 1
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(x, 0, 0))
	_add_edge(
		sim.graph,
		nodes[nodes.size() - 1].node_id,
		sink.node_id,
		[Vector3i(x - 1, 0, 0), Vector3i(x, 0, 0)],
	)
	sim.generators.register_generator(gen.node_id, [source_tier] as Array[int])
	return {"gen": gen, "transformers": nodes.slice(1), "sink": sink}


func _build_chain(sim, transformer_count: int, sink_tier: int) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var nodes: Array = [gen]
	var x: int = 1
	for i in range(transformer_count):
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(x, 0, 0))
		_add_edge(
			sim.graph,
			nodes[nodes.size() - 1].node_id,
			tx.node_id,
			[Vector3i(x - 1, 0, 0), Vector3i(x, 0, 0)],
		)
		_register_generic_step_up(sim, tx.node_id)
		nodes.append(tx)
		x += 1
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(x, 0, 0))
	_add_edge(
		sim.graph,
		nodes[nodes.size() - 1].node_id,
		sink.node_id,
		[Vector3i(x - 1, 0, 0), Vector3i(x, 0, 0)],
	)
	sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
	return {"gen": gen, "transformers": nodes.slice(1), "sink": sink}


func _tiers_from_steps(steps: Array) -> Array[int]:
	var tiers: Array[int] = []
	for step in steps:
		if step.has_method("is_transformer") and step.is_transformer():
			if int(step.get_tier_before()) not in tiers:
				tiers.append(int(step.get_tier_before()))
			if int(step.get_tier_after()) not in tiers:
				tiers.append(int(step.get_tier_after()))
	return tiers


func _run_transition_rules_tests() -> void:
	_runner.run_case("step_up_rules", func() -> void:
		_runner.assert_eq(TransformerRules.get_step_up_output(1), 2, "T1 circle to triangle")
		_runner.assert_eq(TransformerRules.get_step_up_output(2), 3, "T2 triangle to diamond")
		_runner.assert_eq(TransformerRules.get_step_up_output(3), 4, "T3 diamond to pentagon")
		_runner.assert_eq(TransformerRules.get_step_up_output(4), 5, "T4 pentagon to hexagon")
		_runner.assert_eq(
			TransformerRules.get_step_up_output(5),
			TransformerRules.INVALID_TIER,
			"T5 hexagon invalid",
		)
		_runner.assert_eq(
			TransformerRules.get_step_up_output(99),
			TransformerRules.INVALID_TIER,
			"T15 invalid tier handled",
		)
	)


func _run_step_down_rules_tests() -> void:
	_runner.run_case("step_down_rules", func() -> void:
		_runner.assert_eq(TransformerRules.get_step_down_output(5), 4, "SD1 hexagon to pentagon")
		_runner.assert_eq(TransformerRules.get_step_down_output(4), 3, "SD2 pentagon to diamond")
		_runner.assert_eq(TransformerRules.get_step_down_output(3), 2, "SD3 diamond to triangle")
		_runner.assert_eq(TransformerRules.get_step_down_output(2), 1, "SD4 triangle to circle")
		_runner.assert_eq(
			TransformerRules.get_step_down_output(1),
			TransformerRules.INVALID_TIER,
			"SD5 circle invalid",
		)
		_runner.assert_eq(
			TransformerRules.get_output_tier(TransformerRules.Direction.STEP_DOWN, 5),
			4,
			"SD shared output tier",
		)
	)


func _run_step_down_routing_tests() -> void:
	_runner.run_case("step_down_routing", func() -> void:
		var one = _harness()
		var line = _build_step_down_chain(one, 1, 4, 5)
		var req_one := _make_request(one, line.sink.node_id, 4)
		var one_result = _find_route(one, req_one, line.sink.node_id, 4)
		_runner.assert_true(one_result.get("ok", false), "SD6 hex to pent sink")

		var two = _harness()
		var two_line = _build_generic_step_down_line(two, 5, 3)
		var req_two := _make_request(two, two_line.sink.node_id, 3)
		var two_result = _find_route(two, req_two, two_line.sink.node_id, 3)
		_runner.assert_true(two_result.get("ok", false), "SD7 hex to diamond sink via one transformer")

		var three = _harness()
		var three_line = _build_generic_step_down_line(three, 3, 1)
		var req_three := _make_request(three, three_line.sink.node_id, 1)
		var three_result = _find_route(three, req_three, three_line.sink.node_id, 1)
		_runner.assert_true(three_result.get("ok", false), "SD8 diamond to circle sink via one transformer")

		var invalid = _harness()
		var gen_i = invalid.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx_i = invalid.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sink_i = invalid.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(invalid.graph, gen_i.node_id, tx_i.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(invalid.graph, tx_i.node_id, sink_i.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		invalid.generators.register_generator(gen_i.node_id, [1] as Array[int])
		_register_generic_step_down(invalid, tx_i.node_id)
		var invalid_req := _make_request(invalid, sink_i.node_id, 4)
		var invalid_result = _find_route(invalid, invalid_req, sink_i.node_id, 4)
		_runner.assert_false(invalid_result.get("ok", false), "SD9 impossible step-down route rejected")
	)


func _run_step_down_system_tests() -> void:
	_runner.run_case("step_down_processing", func() -> void:
		for input_tier in [5, 4, 3, 2]:
			var output_tier: int = TransformerRules.get_step_down_output(input_tier)
			var sim = _harness()
			var line = _build_generic_step_down_line(sim, input_tier, output_tier)
			var request_id := _reserve(sim, line.sink.node_id, output_tier)
			var packet_id := _release_at_transformer(sim, request_id)
			_runner.assert_true(packet_id > 0, "SD packet reaches transformer tier %d" % input_tier)
			var job = sim.transformer_system.get_job_for_packet(packet_id)
			_runner.assert_not_null(job, "SD job created tier %d" % input_tier)
			_runner.assert_eq(job.input_tier, input_tier, "SD job input tier %d" % input_tier)
			_runner.assert_eq(job.output_tier, output_tier, "SD job output tier %d" % input_tier)
			var duration: float = TransformerTimingConfig.duration_for_input_tier(input_tier)
			_tick(sim, duration + 0.01)
			sim.transformer_system.attempt_ready_outputs()
			var packet = sim.packet_system.get_packet(packet_id)
			_runner.assert_eq(packet.energy_tier, output_tier, "SD packet mutated tier %d" % input_tier)

		var reject = _harness()
		var reject_line = _build_generic_step_down_line(reject, 1, 0)
		var reject_req := _reserve(reject, reject_line.sink.node_id, 1)
		var circle_packet_id := _release_at_transformer(reject, reject_req)
		# Circle cannot step down, so routing must not send a convertible job.
		if circle_packet_id > 0:
			_runner.assert_false(
				reject.transformer_system.try_admit_packet(circle_packet_id),
				"SD13 circle input rejected",
			)
		else:
			_runner.assert_eq(
				TransformerRules.get_step_down_output(1),
				TransformerRules.INVALID_TIER,
				"SD13 circle step-down is invalid so no packet is routed",
			)
	)

	_runner.run_case("step_down_indicator_uses_output_tier", func() -> void:
		var sim = _harness()
		var line = _build_generic_step_down_line(sim, 5, 4)
		var request_id := _reserve(sim, line.sink.node_id, 4)
		var packet_id := _release_at_transformer(sim, request_id)
		var job = sim.transformer_system.get_job_for_packet(packet_id)
		_runner.assert_not_null(job, "SD11 indicator job")
		_runner.assert_eq(job.output_tier, 4, "SD11 pentagon indicator tier")
	)


func _run_routing_tests() -> void:
	_runner.run_case("generic_routing", func() -> void:
		var cases: Array = [
			{"count": 1, "sink_tier": 2},
			{"count": 1, "sink_tier": 3},
			{"count": 1, "sink_tier": 4},
			{"count": 1, "sink_tier": 5},
			{"count": 2, "sink_tier": 3},
		]
		for entry in cases:
			var sim = _harness()
			var n
			if int(entry["count"]) == 1:
				n = _build_generic_line(sim, 1, int(entry["sink_tier"]))
			else:
				n = _build_chain(sim, int(entry["count"]), int(entry["sink_tier"]))
			var request_id := _make_request(sim, n.sink.node_id, int(entry["sink_tier"]))
			var result = _find_route(sim, request_id, n.sink.node_id, int(entry["sink_tier"]))
			_runner.assert_true(result.get("ok", false), "route tier %d ok" % int(entry["sink_tier"]))
			_runner.assert_eq(int(result.get("production_tier", 0)), 1, "produces T1 for sink %d" % int(entry["sink_tier"]))

		var tri_pent = _harness()
		var g = tri_pent.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var t1 = tri_pent.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var t2 = tri_pent.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var s = tri_pent.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		_add_edge(tri_pent.graph, g.node_id, t1.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(tri_pent.graph, t1.node_id, t2.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_add_edge(tri_pent.graph, t2.node_id, s.node_id, [Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		tri_pent.generators.register_generator(g.node_id, [2] as Array[int])
		_register_generic_step_up(tri_pent, t1.node_id)
		_register_generic_step_up(tri_pent, t2.node_id)
		var req_tri := _make_request(tri_pent, s.node_id, 4)
		var tri_result = _find_route(tri_pent, req_tri, s.node_id, 4)
		_runner.assert_true(tri_result.get("ok", false), "triangle to pentagon route")

		var dia_hex = _harness()
		var gd = dia_hex.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var td1 = dia_hex.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var td2 = dia_hex.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var sd = dia_hex.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		_add_edge(dia_hex.graph, gd.node_id, td1.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(dia_hex.graph, td1.node_id, td2.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_add_edge(dia_hex.graph, td2.node_id, sd.node_id, [Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		dia_hex.generators.register_generator(gd.node_id, [3] as Array[int])
		_register_generic_step_up(dia_hex, td1.node_id)
		_register_generic_step_up(dia_hex, td2.node_id)
		var req_dia := _make_request(dia_hex, sd.node_id, 5)
		var dia_result = _find_route(dia_hex, req_dia, sd.node_id, 5)
		_runner.assert_true(dia_result.get("ok", false), "diamond to hexagon route")

		var pent_route = _harness()
		var pent_chain = _build_chain(pent_route, 3, 4)
		var req_pent := _make_request(pent_route, pent_chain.sink.node_id, 4)
		var pent_result = _find_route(pent_route, req_pent, pent_chain.sink.node_id, 4)
		_runner.assert_true(pent_result.get("ok", false), "circle to pentagon route")

		var hex_route = _harness()
		var hex_chain = _build_chain(hex_route, 4, 5)
		var req_hex := _make_request(hex_route, hex_chain.sink.node_id, 5)
		var hex_result = _find_route(hex_route, req_hex, hex_chain.sink.node_id, 5)
		_runner.assert_true(hex_result.get("ok", false), "circle to hexagon route")
	)


func _run_system_tests() -> void:
	_runner.run_case("generic_processing", func() -> void:
		for input_tier in [1, 2, 3, 4]:
			var output_tier: int = TransformerRules.get_step_up_output(input_tier)
			var sim = _harness()
			var line = _build_generic_line(sim, input_tier, output_tier)
			var request_id := _reserve(sim, line.sink.node_id, output_tier)
			var packet_id := _release_at_transformer(sim, request_id)
			_runner.assert_true(packet_id > 0, "packet reaches transformer tier %d" % input_tier)
			var packet = sim.packet_system.get_packet(packet_id)
			_runner.assert_eq(packet.energy_tier, input_tier, "packet starts at tier %d" % input_tier)
			var job = sim.transformer_system.get_job_for_packet(packet_id)
			_runner.assert_not_null(job, "job created for tier %d" % input_tier)
			_runner.assert_eq(job.input_tier, input_tier, "job input tier %d" % input_tier)
			_runner.assert_eq(job.output_tier, output_tier, "job output tier %d" % input_tier)
			var duration: float = TransformerTimingConfig.duration_for_input_tier(input_tier)
			_tick(sim, duration + 0.01)
			sim.transformer_system.attempt_ready_outputs()
			packet = sim.packet_system.get_packet(packet_id)
			_runner.assert_eq(
				packet.energy_tier,
				output_tier,
				"packet tier after transform %d" % input_tier,
			)

		var reject = _harness()
		var reject_line = _build_generic_line(reject, 5, 5)
		var reject_req := _reserve(reject, reject_line.sink.node_id, 5)
		var hex_packet_id := _release_at_transformer(reject, reject_req)
		# Hexagon cannot step up; routing must not admit a conversion job.
		if hex_packet_id > 0:
			_runner.assert_false(
				reject.transformer_system.try_admit_packet(hex_packet_id),
				"step-up rejects hexagon",
			)
		_runner.assert_eq(
			TransformerRules.get_step_up_output(5),
			TransformerRules.INVALID_TIER,
			"hexagon step-up rule invalid",
		)
	)


func _run_indicator_tests() -> void:
	_runner.run_case("indicator_jobs", func() -> void:
		var sim = _harness()
		var diamond_line = _build_generic_line(sim, 3, 4)
		var diamond_req := _reserve(sim, diamond_line.sink.node_id, 4)
		var diamond_packet_id := _release_at_transformer(sim, diamond_req)
		_runner.assert_true(diamond_packet_id > 0, "diamond packet for indicator test")
		var diamond_job = sim.transformer_system.get_job_for_packet(diamond_packet_id)
		_runner.assert_not_null(diamond_job, "primary job for diamond input")
		_runner.assert_eq(diamond_job.output_tier, 4, "diamond input shows pentagon indicator tier")

		var pent_sim = _harness()
		var pent_line = _build_generic_line(pent_sim, 4, 5)
		var pent_req := _reserve(pent_sim, pent_line.sink.node_id, 5)
		var pent_packet_id := _release_at_transformer(pent_sim, pent_req)
		_runner.assert_true(pent_packet_id > 0, "pentagon packet for indicator test")
		var pent_job = pent_sim.transformer_system.get_job_for_packet(pent_packet_id)
		_runner.assert_not_null(pent_job, "primary job for pentagon input")
		_runner.assert_eq(pent_job.output_tier, 5, "pentagon input shows hexagon indicator tier")
	)
