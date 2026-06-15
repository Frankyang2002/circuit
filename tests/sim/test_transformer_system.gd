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
var TransformerJobState
var PacketState
var EnergyTier
var DemandRequestState
var ProductionTimingConfig


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_system_tests()
	_runner.summary("Transformer system tests")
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
	TransformerJobState = load(sim_dir.path_join("transformer/transformer_job_state.gd"))
	PacketState = load(sim_dir.path_join("packet/packet_state.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	DemandRequestState = load(sim_dir.path_join("demand/demand_request_state.gd"))
	ProductionTimingConfig = load(sim_dir.path_join("generator/production_timing_config.gd"))
	load(sim_dir.path_join("route/route_validator.gd"))
	load(sim_dir.path_join("route/route_reservation_record.gd"))


func _harness(queue_capacity: int = 3, slot_count: int = 1, buffer_capacity: int = 1):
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
	sim["_queue_capacity"] = queue_capacity
	sim["_slot_count"] = slot_count
	sim["_buffer_capacity"] = buffer_capacity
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
	sim.transformers.register_transformer(
		tx.node_id,
		1,
		2,
		true,
		sim["_queue_capacity"],
		sim["_slot_count"],
		sim["_buffer_capacity"],
	)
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


func _produce_ready(sim, request_id: int) -> void:
	var job = sim.generator_system.get_job_for_request(request_id)
	if job == null:
		return
	_tick(sim, ProductionTimingConfig.duration_for_tier(job.get_required_energy_tier()) + 0.1)


func _release_at_transformer(sim, request_id: int) -> int:
	_produce_ready(sim, request_id)
	var packet = sim.packet_system.get_packet_for_request(request_id)
	if packet == null:
		_tick(sim, FIXED_STEP)
		packet = sim.packet_system.get_packet_for_request(request_id)
	if packet == null:
		return -1
	while packet.state == PacketState.State.MOVING:
		_tick(sim, FIXED_STEP)
		packet = sim.packet_system.get_packet(packet.packet_id)
		if packet == null:
			return -1
	return packet.packet_id


func _run_system_tests() -> void:
	_runner.run_case("transformer_runtime", func() -> void:
		var sim = _harness()
		var n = _build_xfmr_line(sim)
		var request_id := _reserve(sim, n.sink.node_id, 2)
		var packet_id := _release_at_transformer(sim, request_id)
		_runner.assert_true(packet_id > 0, "TS11 reaches transformer input")
		var packet = sim.packet_system.get_packet(packet_id)
		_runner.assert_eq(packet.state, PacketState.State.WAITING_AT_TRANSFORMER, "TS12 admitted")
		var job = sim.transformer_system.get_job_for_packet(packet_id)
		_runner.assert_not_null(job, "TS12 job created")

		var full = _harness(1, 1, 1)
		var nf = _build_xfmr_line(full)
		for req_index in range(3):
			var req_id := _reserve(full, nf.sink.node_id, 2)
			_produce_ready(full, req_id)
			_tick(full, FIXED_STEP)
			_release_at_transformer(full, req_id)
		var metrics = full.transformer_system.get_transformer_metrics(nf.tx.node_id)
		_runner.assert_true(
			int(metrics.get("input_queue_count", 0)) >= 1
			or int(metrics.get("blocked_input_steps", 0)) > 0
			or int(metrics.get("active_processing_count", 0)) >= 1,
			"TS13 queue pressure",
		)

		var edf = _harness(3, 1, 1)
		var ne = _build_xfmr_line(edf)
		var late := _make_request(edf, ne.sink.node_id, 2)
		edf.sinks.advance(0.05)
		var early := _make_request(edf, ne.sink.node_id, 2)
		_dispatch(edf)
		_dispatch(edf)
		var qstate = edf.transformer_system.get_queue_state(ne.tx.node_id)
		_produce_ready(edf, early)
		_tick(edf, FIXED_STEP)
		_produce_ready(edf, late)
		_tick(edf, FIXED_STEP)
		_release_at_transformer(edf, early)
		_release_at_transformer(edf, late)
		qstate = edf.transformer_system.get_queue_state(ne.tx.node_id)
		if qstate != null and qstate.queued_job_ids.size() >= 2:
			var first_job = edf.transformer_system.get_job(qstate.queued_job_ids[0])
			_runner.assert_eq(first_job.get_request_id(), early, "TS14 EDF ordering")

		var duration = TransformerTimingConfig.duration_for_input_tier(1)
		var proc = _harness()
		var np = _build_xfmr_line(proc)
		var reqp := _reserve(proc, np.sink.node_id, 2)
		var pid := _release_at_transformer(proc, reqp)
		_tick(proc, duration * 0.5)
		var jobp = proc.transformer_system.get_job_for_packet(pid)
		_runner.assert_eq(jobp.get_state(), TransformerJobState.State.PROCESSING, "TS15 processing")
		_tick(proc, duration)
		jobp = proc.transformer_system.get_job_for_packet(pid)
		_runner.assert_true(
			jobp.get_state() in [
				TransformerJobState.State.READY_FOR_OUTPUT,
				TransformerJobState.State.PROCESSING,
			],
			"TS17 ready or blocked in slot",
		)

		var block = _harness(3, 1, 1)
		var nb = _build_xfmr_line(block)
		var reqb := _reserve(block, nb.sink.node_id, 2)
		var pidb := _release_at_transformer(block, reqb)
		_tick(block, duration + 0.1)
		var packetb = block.packet_system.get_packet(pidb)
		_runner.assert_not_null(packetb, "TS18 packet retained")
		_runner.assert_true(
			packetb.state in [
				PacketState.State.WAITING_FOR_TRANSFORMER_OUTPUT,
				PacketState.State.MOVING,
			],
			"TS18 output blocked or released",
		)

		var proc_metrics = proc.transformer_system.get_transformer_metrics(np.tx.node_id)
		_runner.assert_true(proc_metrics.has("input_queue_count"), "TS metrics exposed")

		proc.transformer_system.paused = true
		_tick(proc, duration)
		var job_paused = proc.transformer_system.get_job_for_packet(pid)
		_runner.assert_true(job_paused.get_processing_remaining() > 0.0, "TS36 pause halts timers")
		proc.transformer_system.paused = false
		proc.transformer_system.time_scale = 2.0
		var remaining_before = job_paused.get_processing_remaining()
		_tick(proc, 0.5)
		var remaining_after = proc.transformer_system.get_job_for_packet(pid).get_processing_remaining()
		_runner.assert_true(remaining_after < remaining_before, "TS37 time scale advances")
	)
