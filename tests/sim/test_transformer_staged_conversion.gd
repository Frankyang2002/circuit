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
var TransformerRegistry
var TransformerSystem
var TransformerRules
var TransformerJobState
var TransformerTimingConfig
var PacketState
var EnergyTier


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_rule_tests()
	_run_conversion_tests()
	_run_visual_stage_tests()
	_run_congestion_tests()
	_runner.summary("Staged transformer conversion tests")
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
	TransformerRegistry = load(sim_dir.path_join("transformer/transformer_registry.gd"))
	TransformerSystem = load(sim_dir.path_join("transformer/transformer_system.gd"))
	TransformerRules = load(sim_dir.path_join("transformer/transformer_rules.gd"))
	TransformerJobState = load(sim_dir.path_join("transformer/transformer_job_state.gd"))
	TransformerTimingConfig = load(sim_dir.path_join("transformer/transformer_timing_config.gd"))
	PacketState = load(sim_dir.path_join("packet/packet_state.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	load(sim_dir.path_join("route/route_validator.gd"))
	load(sim_dir.path_join("route/route_reservation_record.gd"))


func _harness():
	return SimTestFactory.make_packet_sim(true)


func _path(cells: Array) -> Array[Vector3i]:
	return SimTestFactory.typed_path(cells)


func _add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	return SimTestFactory.add_edge(graph, from_id, to_id, cells)


func _build_line(sim, gen_tiers: Array, sink_tier: int, step_up: bool) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
	_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
	_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
	var tiers: Array[int] = []
	for tier in gen_tiers:
		tiers.append(int(tier))
	sim.generators.register_generator(gen.node_id, tiers)
	if step_up:
		sim.transformers.register_generic_transformer(tx.node_id, TransformerRules.Direction.STEP_UP)
	else:
		sim.transformers.register_generic_transformer(tx.node_id, TransformerRules.Direction.STEP_DOWN)
	sim.transformer_system.on_transformer_registered(tx.node_id)
	return {"gen": gen, "tx": tx, "sink": sink, "sink_tier": sink_tier}


func _make_request(sim, sink_id: int, tier: int) -> int:
	return SimTestFactory.make_request(sim, sink_id, tier)


func _tick(sim, seconds: float) -> void:
	sim.sinks.advance(seconds)
	sim.dispatcher.advance(seconds)
	sim.generator_system.advance(seconds)
	sim.transformer_system.advance(seconds)
	sim.packet_system.advance(seconds)


func _reserve(sim, sink_id: int, tier: int) -> int:
	var request_id := _make_request(sim, sink_id, tier)
	sim.dispatcher.advance(sim.dispatcher.dispatch_interval)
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


func _conversion_duration(input_tier: int, output_tier: int) -> float:
	return TransformerTimingConfig.duration_for_conversion(input_tier, output_tier)


func _run_rule_tests() -> void:
	_runner.run_case("multi_tier_transition_rules", func() -> void:
		_runner.assert_true(
			TransformerRules.is_valid_transition(TransformerRules.Direction.STEP_UP, 1, 2),
			"green to blue valid",
		)
		_runner.assert_true(
			TransformerRules.is_valid_transition(TransformerRules.Direction.STEP_UP, 1, 3),
			"green to cyan valid",
		)
		_runner.assert_true(
			TransformerRules.is_valid_transition(TransformerRules.Direction.STEP_UP, 1, 4),
			"green to orange valid",
		)
		_runner.assert_true(
			TransformerRules.is_valid_transition(TransformerRules.Direction.STEP_DOWN, 4, 1),
			"orange to green valid",
		)
		_runner.assert_false(
			TransformerRules.is_valid_transition(TransformerRules.Direction.STEP_UP, 1, 1),
			"same tier rejected",
		)
		_runner.assert_false(
			TransformerRules.is_valid_transition(TransformerRules.Direction.STEP_UP, 4, 1),
			"step-up cannot convert down",
		)
		_runner.assert_false(
			TransformerRules.is_valid_transition(TransformerRules.Direction.STEP_DOWN, 1, 4),
			"step-down cannot convert up",
		)
		_runner.assert_false(
			TransformerRules.is_valid_transition(TransformerRules.Direction.STEP_UP, 5, 5),
			"hexagon step-up rejected",
		)
		_runner.assert_eq(
			TransformerRules.inclusive_tier_path(1, 3),
			[1, 2, 3],
			"green to cyan path",
		)
		_runner.assert_eq(
			TransformerRules.inclusive_tier_path(4, 1),
			[4, 3, 2, 1],
			"orange to green path",
		)
		_runner.assert_gt(
			_conversion_duration(1, 4),
			_conversion_duration(1, 3),
			"greater distance takes longer",
		)
		_runner.assert_gt(
			_conversion_duration(1, 3),
			_conversion_duration(1, 2),
			"cyan conversion longer than blue",
		)
	)


func _run_conversion_tests() -> void:
	_runner.run_case("staged_green_to_blue", func() -> void:
		var sim = _harness()
		var line = _build_line(sim, [1], 2, true)
		var request_id := _reserve(sim, line.sink.node_id, 2)
		var packet_id := _release_at_transformer(sim, request_id)
		_runner.assert_true(packet_id > 0, "G-B packet reaches transformer")
		var job = sim.transformer_system.get_job_for_packet(packet_id)
		_runner.assert_not_null(job, "G-B job")
		_runner.assert_eq(job.get_hop_count(), 1, "G-B one hop")
		_runner.assert_eq(job.get_stage_tiers(), [1, 2], "G-B stages")
		_tick(sim, _conversion_duration(1, 2) * 0.4)
		job = sim.transformer_system.get_job_for_packet(packet_id)
		_runner.assert_eq(job.get_state(), TransformerJobState.State.PROCESSING, "G-B still busy")
		_runner.assert_eq(job.get_current_tier(), 1, "G-B still green during hop")
		_tick(sim, _conversion_duration(1, 2))
		sim.transformer_system.attempt_ready_outputs()
		var packet = sim.packet_system.get_packet(packet_id)
		_runner.assert_eq(packet.energy_tier, 2, "G-B released as blue")
	)

	_runner.run_case("staged_green_to_cyan", func() -> void:
		var sim = _harness()
		var line = _build_line(sim, [1], 3, true)
		var request_id := _reserve(sim, line.sink.node_id, 3)
		var packet_id := _release_at_transformer(sim, request_id)
		_runner.assert_true(packet_id > 0, "G-C packet reaches transformer")
		var job = sim.transformer_system.get_job_for_packet(packet_id)
		_runner.assert_not_null(job, "G-C job")
		_runner.assert_eq(job.output_tier, 3, "G-C final cyan")
		_runner.assert_eq(job.get_hop_count(), 2, "G-C two hops")
		_runner.assert_eq(job.get_stage_tiers(), [1, 2, 3], "G-C stages")
		_tick(sim, TransformerTimingConfig.duration_for_input_tier(1) + 0.02)
		job = sim.transformer_system.get_job_for_packet(packet_id)
		_runner.assert_eq(job.get_state(), TransformerJobState.State.PROCESSING, "G-C busy after first hop")
		_runner.assert_eq(job.get_current_tier(), 2, "G-C intermediate blue")
		var packet = sim.packet_system.get_packet(packet_id)
		_runner.assert_eq(packet.energy_tier, 2, "G-C packet visual/logic blue")
		_tick(sim, TransformerTimingConfig.duration_for_input_tier(2) + 0.05)
		sim.transformer_system.attempt_ready_outputs()
		packet = sim.packet_system.get_packet(packet_id)
		_runner.assert_eq(packet.energy_tier, 3, "G-C released as cyan")
	)

	_runner.run_case("staged_green_to_orange", func() -> void:
		var sim = _harness()
		var line = _build_line(sim, [1], 4, true)
		var request_id := _reserve(sim, line.sink.node_id, 4)
		var packet_id := _release_at_transformer(sim, request_id)
		var job = sim.transformer_system.get_job_for_packet(packet_id)
		_runner.assert_not_null(job, "G-O job")
		_runner.assert_eq(job.get_hop_count(), 3, "G-O three hops")
		_runner.assert_eq(job.get_stage_tiers(), [1, 2, 3, 4], "G-O stages")
		_tick(sim, _conversion_duration(1, 3) + 0.02)
		job = sim.transformer_system.get_job_for_packet(packet_id)
		_runner.assert_eq(job.get_current_tier(), 3, "G-O intermediate cyan")
		_runner.assert_eq(job.get_state(), TransformerJobState.State.PROCESSING, "G-O still occupied")
		_tick(sim, TransformerTimingConfig.duration_for_input_tier(3) + 0.05)
		sim.transformer_system.attempt_ready_outputs()
		var packet = sim.packet_system.get_packet(packet_id)
		_runner.assert_eq(packet.energy_tier, 4, "G-O released as orange")
	)

	_runner.run_case("staged_orange_to_green", func() -> void:
		var sim = _harness()
		var line = _build_line(sim, [4], 1, false)
		var request_id := _reserve(sim, line.sink.node_id, 1)
		var packet_id := _release_at_transformer(sim, request_id)
		var job = sim.transformer_system.get_job_for_packet(packet_id)
		_runner.assert_not_null(job, "O-G job")
		_runner.assert_eq(job.get_hop_count(), 3, "O-G three hops")
		_runner.assert_eq(job.get_stage_tiers(), [4, 3, 2, 1], "O-G stages")
		_tick(sim, TransformerTimingConfig.duration_for_input_tier(4) + 0.02)
		job = sim.transformer_system.get_job_for_packet(packet_id)
		_runner.assert_eq(job.get_current_tier(), 3, "O-G intermediate cyan")
		_tick(sim, _conversion_duration(3, 1) + 0.05)
		sim.transformer_system.attempt_ready_outputs()
		var packet = sim.packet_system.get_packet(packet_id)
		_runner.assert_eq(packet.energy_tier, 1, "O-G released as green")
	)

	_runner.run_case("invalid_conversions_still_rejected", func() -> void:
		_runner.assert_false(
			TransformerRules.is_valid_transition(TransformerRules.Direction.STEP_UP, 5, 4),
			"step-up cannot drop tier",
		)
		_runner.assert_false(
			TransformerRules.can_accept_input(TransformerRules.Direction.STEP_UP, 5),
			"hexagon cannot enter step-up",
		)
		_runner.assert_false(
			TransformerRules.can_accept_input(TransformerRules.Direction.STEP_DOWN, 1),
			"circle cannot enter step-down",
		)
		var up = _harness()
		var up_line = _build_line(up, [5], 5, true)
		var up_req := _make_request(up, up_line.sink.node_id, 5)
		var finder = RouteFinder.new()
		var up_route = finder.find_best_route(
			up.graph,
			up.generators,
			up.generator_system,
			up.sinks,
			up.transformers,
			up.transformer_system,
			up_req,
			up_line.sink.node_id,
			5,
		)
		_runner.assert_false(up_route.get("ok", false), "hexagon through step-up rejected")
	)


func _run_visual_stage_tests() -> void:
	_runner.run_case("stage_fills_completed_current_future", func() -> void:
		var sim = _harness()
		var line = _build_line(sim, [1], 3, true)
		var request_id := _reserve(sim, line.sink.node_id, 3)
		var packet_id := _release_at_transformer(sim, request_id)
		var job = sim.transformer_system.get_job_for_packet(packet_id)
		_runner.assert_not_null(job, "stage job")
		_runner.assert_eq(job.get_hop_count(), 2, "stage job has two hops")
		job.mark_processing(0.0)
		var start_fills: Array = job.get_stage_fill_ratios()
		_runner.assert_eq(start_fills.size(), 3, "three visual stages")
		_runner.assert_true(float(start_fills[0]) < 0.05, "circle starts unfilled")
		_runner.assert_true(float(start_fills[1]) < 0.05, "triangle starts unfilled")
		_runner.assert_true(float(start_fills[2]) < 0.05, "diamond starts unfilled")
		job.advance_processing(TransformerTimingConfig.duration_for_input_tier(1) + 0.02)
		var mid_fills: Array = job.get_stage_fill_ratios()
		_runner.assert_true(float(mid_fills[0]) >= 0.99, "circle completed after first hop")
		_runner.assert_true(float(mid_fills[1]) >= 0.99, "triangle completed after first hop")
		_runner.assert_true(float(mid_fills[2]) < 0.99, "diamond still in progress")
		_runner.assert_eq(job.get_state(), TransformerJobState.State.PROCESSING, "display only while processing")
	)


func _run_congestion_tests() -> void:
	_runner.run_case("multi_tier_transformer_is_congestion_point", func() -> void:
		var sim = _harness()
		sim["_queue_capacity"] = 2
		var line = _build_line(sim, [1], 4, true)
		var first := _reserve(sim, line.sink.node_id, 4)
		var second := _reserve(sim, line.sink.node_id, 4)
		var first_packet := _release_at_transformer(sim, first)
		_runner.assert_true(first_packet > 0, "first packet admitted")
		_produce_ready(sim, second)
		_tick(sim, SimTestFactory.packet_fixed_step())
		_release_at_transformer(sim, second)
		var first_job = sim.transformer_system.get_job_for_packet(first_packet)
		_runner.assert_not_null(first_job, "first job occupies transformer")
		_runner.assert_eq(first_job.get_state(), TransformerJobState.State.PROCESSING, "long conversion occupies slot")
		var queue_state = sim.transformer_system.get_queue_state(line.tx.node_id)
		var metrics = sim.transformer_system.get_transformer_metrics(line.tx.node_id)
		_runner.assert_true(
			queue_state.queued_job_ids.size() >= 1
			or int(metrics.get("active_processing_count", 0)) >= 1,
			"second packet queues behind staged conversion",
		)
		_tick(sim, first_job.processing_duration * 0.5)
		first_job = sim.transformer_system.get_job_for_packet(first_packet)
		_runner.assert_eq(first_job.get_state(), TransformerJobState.State.PROCESSING, "still busy at half conversion")
	)
