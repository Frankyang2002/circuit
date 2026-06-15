extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")
const FIXED_STEP: float = 1.0 / 60.0
const MIN_SPACING: float = 0.5

var _runner: TestSuiteRunner

var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcherScript
var PacketSystemScript
var SinkState
var ProductionTimingConfig
var MovementConfig
var PathInterpolatorScript
var EdgeOccupancyScript
var EnergyTier
var DemandRequestState
var ProductionJobState


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_release_tests()
	_run_movement_tests()
	_run_delivery_tests()
	_run_failure_tests()
	_run_misc_tests()
	_runner.summary("Packet system tests")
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
	DemandDispatcherScript = load(sim_dir.path_join("dispatch/demand_dispatcher.gd"))
	MovementConfig = load(sim_dir.path_join("packet/packet_movement_config.gd"))
	load(sim_dir.path_join("packet/packet_state.gd"))
	PathInterpolatorScript = load(sim_dir.path_join("packet/path_interpolator.gd"))
	EdgeOccupancyScript = load(sim_dir.path_join("packet/edge_occupancy.gd"))
	PacketSystemScript = load(sim_dir.path_join("packet/packet_system.gd"))
	DemandRequestState = load(sim_dir.path_join("demand/demand_request_state.gd"))
	ProductionJobState = load(sim_dir.path_join("generator/production_job_state.gd"))
	ProductionTimingConfig = load(sim_dir.path_join("generator/production_timing_config.gd"))
	SinkState = load(sim_dir.path_join("sink/sink_state.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	load(sim_dir.path_join("route/route_validator.gd"))
	load(sim_dir.path_join("route/route_reservation_record.gd"))


func _harness(slot_count: int = 1):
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
	var dispatcher = DemandDispatcherScript.new()
	dispatcher.configure(sim)
	sim["dispatcher"] = dispatcher
	var packet_system = PacketSystemScript.new()
	packet_system.configure(sim)
	sim["packet_system"] = packet_system
	return sim


func _path(cells: Array) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for cell in cells:
		out.append(cell)
	return out


func _grid_to_world(cell: Vector3i) -> Vector2:
	return Vector2(cell.x * 64.0, cell.y * 64.0)


func _add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	return graph.add_edge(from_id, to_id, _path(cells)).edge_id


func _connect(sim, gen_cell: Vector3i, sink_cell: Vector3i, slot_count: int = 1) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, gen_cell)
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, sink_cell)
	_add_edge(
		sim.graph,
		gen.node_id,
		sink.node_id,
		[gen_cell, Vector3i((gen_cell.x + sink_cell.x) / 2, gen_cell.y, 0), sink_cell],
	)
	sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers(), true, slot_count)
	sim.generator_system.on_generator_registered(gen.node_id, slot_count)
	return {"gen": gen, "sink": sink}


func _make_request(sim, sink_id: int, tier: int = 1) -> int:
	sim.sinks.register_sink(sink_id, tier, 0.1)
	sim.sinks.advance(0.2)
	return sim.sinks.get_active_request_id(sink_id)


func _tick(sim, seconds: float) -> void:
	sim.sinks.advance(seconds)
	sim.dispatcher.advance(seconds)
	sim.generator_system.advance(seconds)
	sim.packet_system.advance(seconds)


func _tick_no_packets(sim, seconds: float) -> void:
	sim.sinks.advance(seconds)
	sim.dispatcher.advance(seconds)
	sim.generator_system.advance(seconds)


func _tick_one_packet_step(sim) -> void:
	sim.packet_system.advance(FIXED_STEP)


func _reserve(sim, sink_id: int, tier: int = 1) -> int:
	var request_id := _make_request(sim, sink_id, tier)
	_tick_no_packets(sim, 0.5)
	return request_id


func _produce_ready(sim, request_id: int) -> int:
	var job = sim.generator_system.get_job_for_request(request_id)
	if job == null:
		return -1
	_tick_no_packets(sim, ProductionTimingConfig.duration_for_tier(job.get_required_energy_tier()) + 0.1)
	return job.get_job_id()


func _release_packet(sim, request_id: int) -> int:
	_produce_ready(sim, request_id)
	_tick_one_packet_step(sim)
	var packet = sim.packet_system.get_packet_for_request(request_id)
	return packet.get_packet_id() if packet != null else -1


func _run_release_tests() -> void:
	_runner.run_case("packet_release", func() -> void:
		var sim = _harness()
		var n = _connect(sim, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var request_id := _reserve(sim, n.sink.node_id, 1)
		_produce_ready(sim, request_id)
		_tick_one_packet_step(sim)
		var packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_not_null(packet, "P1 one packet")
		_runner.assert_eq(sim.sinks.get_request(request_id).state, DemandRequestState.State.IN_TRANSIT, "P3 in transit")
		_runner.assert_null(sim.generator_system.get_job_for_request(request_id), "P4 job consumed")
		_runner.assert_eq(packet.get_edge_progress(), 0.0, "P9 progress zero")
		_runner.assert_eq(packet.get_route_edge_index(), 0, "P9 first edge")

		_tick_one_packet_step(sim)
		_runner.assert_eq(sim.packet_system.get_packet_for_request(request_id).get_packet_id(), packet.get_packet_id(), "P2 no duplicate")
		var progress_after: float = sim.packet_system.get_packet_for_request(request_id).get_edge_progress()
		_runner.assert_true(progress_after > 0.0, "P10 moves next step")

		var meta = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_eq(meta.get_request_id(), request_id, "P8 request")
		_runner.assert_eq(meta.get_sink_node_id(), n.sink.node_id, "P8 sink")
		_runner.assert_eq(meta.get_generator_node_id(), n.gen.node_id, "P8 generator")
		_runner.assert_eq(meta.get_energy_tier(), 1, "P8 tier")

		var blocked = _harness()
		var b = _connect(blocked, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_b := _reserve(blocked, b.sink.node_id, 1)
		var job_b := _produce_ready(blocked, req_b)
		blocked.packet_system.debug_release_fail_after = "begin_transit"
		_tick_one_packet_step(blocked)
		blocked.packet_system.debug_release_fail_after = ""
		_runner.assert_eq(blocked.sinks.get_request(req_b).state, DemandRequestState.State.PRODUCING, "P5 rollback producing")
		_runner.assert_not_null(blocked.generator_system.get_job(job_b), "P5 job remains")

		var spacing = _harness()
		var gen = spacing.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var mid = spacing.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(1, 0, 0))
		var sink_a = spacing.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var sink_b = spacing.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 4, 0))
		_add_edge(spacing.graph, gen.node_id, mid.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(spacing.graph, mid.node_id, sink_a.node_id, [
			Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0),
		])
		_add_edge(spacing.graph, mid.node_id, sink_b.node_id, [
			Vector3i(1, 0, 0), Vector3i(1, 1, 0), Vector3i(1, 2, 0), Vector3i(1, 3, 0), Vector3i(1, 4, 0),
		])
		spacing.generators.register_generator(gen.node_id, EnergyTier.all_tiers(), true, 1)
		spacing.generator_system.on_generator_registered(gen.node_id, 1)
		var req1 := _reserve(spacing, sink_a.node_id, 1)
		_produce_ready(spacing, req1)
		_tick_one_packet_step(spacing)
		var req2 := _reserve(spacing, sink_b.node_id, 1)
		_produce_ready(spacing, req2)
		_tick_one_packet_step(spacing)
		_runner.assert_null(spacing.packet_system.get_packet_for_request(req2), "P6 blocked second release")
		for _i in range(70):
			_tick_one_packet_step(spacing)
		_runner.assert_not_null(spacing.packet_system.get_packet_for_request(req2), "P7 clears when spacing allows")
	)


func _run_movement_tests() -> void:
	_runner.run_case("packet_movement", func() -> void:
		var straight: Array[Vector3i] = _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_runner.assert_eq(PathInterpolatorScript.edge_length_cells(straight), 2.0, "P11 edge length")
		_runner.assert_eq(PathInterpolatorScript.edge_length_cells(_path([Vector3i(0, 0, 0)])), -1.0, "P12 malformed path")

		var corner: Array[Vector3i] = _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(1, 1, 0)])
		var mid_corner: Vector2 = PathInterpolatorScript.position_along_path(corner, 1.0, Callable(self, "_grid_to_world"))
		_runner.assert_eq(mid_corner, Vector2(64, 0), "P14 corner midpoint")
		var mid_straight: Vector2 = PathInterpolatorScript.position_along_path(straight, 1.5, Callable(self, "_grid_to_world"))
		_runner.assert_eq(mid_straight, Vector2(96, 0), "P13 straight interpolation")

		var direct: Array[Vector3i] = _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_runner.assert_eq(PathInterpolatorScript.edge_length_cells(direct), 1.0, "P15 direct connector length")
		var direct_mid: Vector2 = PathInterpolatorScript.position_along_path(direct, 0.5, Callable(self, "_grid_to_world"))
		_runner.assert_eq(direct_mid, Vector2(32, 0), "P15 direct interpolation")

		var occupancy = EdgeOccupancyScript.new(1)
		var progress := {1: 0.2, 2: 1.0}
		occupancy.insert_packet(1, progress)
		occupancy.insert_packet(2, progress)
		_runner.assert_eq(occupancy.packet_ids[0], 1, "P21 entrance ordering")
		_runner.assert_eq(occupancy.get_packet_ahead(1), 2, "P21 ahead packet")
		_runner.assert_false(occupancy.can_enter(progress, 0.0), "P20 entry spacing")

		var sim = _harness()
		var n = _connect(sim, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var request_id := _reserve(sim, n.sink.node_id, 1)
		_release_packet(sim, request_id)
		var tier1_speed: float = MovementConfig.speed_cells_per_second(1) * FIXED_STEP
		var before: float = sim.packet_system.get_packet_for_request(request_id).get_edge_progress()
		_tick_one_packet_step(sim)
		var after_t1: float = sim.packet_system.get_packet_for_request(request_id).get_edge_progress()
		_runner.assert_true(after_t1 - before >= tier1_speed - 0.01, "P26 tier1 moves")

		var sim5 = _harness()
		var n5 = _connect(sim5, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var req5 := _reserve(sim5, n5.sink.node_id, 5)
		_release_packet(sim5, req5)
		_tick_one_packet_step(sim5)
		var p5: float = sim5.packet_system.get_packet_for_request(req5).get_edge_progress()
		var sim1 = _harness()
		var n1 = _connect(sim1, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var req1 := _reserve(sim1, n1.sink.node_id, 1)
		_release_packet(sim1, req1)
		_tick_one_packet_step(sim1)
		var p1: float = sim1.packet_system.get_packet_for_request(req1).get_edge_progress()
		_runner.assert_true(p5 > p1, "P26 tier5 faster than tier1")

		var spacing_sim = _harness()
		var gen2 = spacing_sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var mid2 = spacing_sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(1, 0, 0))
		var sink_a2 = spacing_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var sink_b2 = spacing_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(1, 4, 0))
		_add_edge(spacing_sim.graph, gen2.node_id, mid2.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(spacing_sim.graph, mid2.node_id, sink_a2.node_id, [
			Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0),
		])
		_add_edge(spacing_sim.graph, mid2.node_id, sink_b2.node_id, [
			Vector3i(1, 0, 0), Vector3i(1, 1, 0), Vector3i(1, 2, 0), Vector3i(1, 3, 0), Vector3i(1, 4, 0),
		])
		spacing_sim.generators.register_generator(gen2.node_id, EnergyTier.all_tiers(), true, 2)
		spacing_sim.generator_system.on_generator_registered(gen2.node_id, 2)
		var r1 := _reserve(spacing_sim, sink_a2.node_id, 1)
		_release_packet(spacing_sim, r1)
		for _i in range(8):
			_tick_one_packet_step(spacing_sim)
		var r2 := _reserve(spacing_sim, sink_b2.node_id, 1)
		_produce_ready(spacing_sim, r2)
		_tick_one_packet_step(spacing_sim)
		var p_a = spacing_sim.packet_system.get_packet_for_request(r1)
		var p_b = spacing_sim.packet_system.get_packet_for_request(r2)
		_runner.assert_not_null(p_a, "P22 packet a")
		_runner.assert_not_null(p_b, "P22 packet b")
		if p_a != null and p_b != null:
			var edge_id: int = p_a.get_current_edge_id()
			var occ = spacing_sim.packet_system.get_edge_occupancy(edge_id)
			_runner.assert_true(occ != null and occ.packet_ids.size() >= 2, "P22 two on edge")
			var gap: float = absf(p_a.get_edge_progress() - p_b.get_edge_progress())
			_runner.assert_true(gap >= MIN_SPACING - 0.01, "P22 spacing")

		var overflow = _harness()
		var ov = _connect(overflow, Vector3i(0, 0, 0), Vector3i(1, 0, 0))
		var req_ov := _reserve(overflow, ov.sink.node_id, 1)
		_release_packet(overflow, req_ov)
		var speed: float = MovementConfig.speed_cells_per_second(1)
		var steps_to_end: int = int(ceil(1.0 / (speed * FIXED_STEP))) + 1
		for _i in range(steps_to_end):
			_tick(overflow, FIXED_STEP)
		var pkt = overflow.packet_system.get_packet_for_request(req_ov)
		_runner.assert_not_null(pkt, "P16 packet exists")
		if pkt != null:
			_runner.assert_true(pkt.get_edge_progress() >= 0.5 or pkt.get_route_edge_index() > 0, "P16-P17 overflow or advance")

		var fixed_a = _harness()
		var fa = _connect(fixed_a, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var req_fa := _reserve(fixed_a, fa.sink.node_id, 1)
		_release_packet(fixed_a, req_fa)
		_tick(fixed_a, 0.05)
		var prog_a: float = fixed_a.packet_system.get_packet_for_request(req_fa).get_edge_progress()
		fixed_a.packet_system.drain_remaining_fixed_steps()
		var prog_a_drained: float = fixed_a.packet_system.get_packet_for_request(req_fa).get_edge_progress()

		var fixed_b = _harness()
		var fb = _connect(fixed_b, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var req_fb := _reserve(fixed_b, fb.sink.node_id, 1)
		_release_packet(fixed_b, req_fb)
		_tick(fixed_b, FIXED_STEP)
		var prog_b: float = fixed_b.packet_system.get_packet_for_request(req_fb).get_edge_progress()
		_runner.assert_eq(prog_a_drained, prog_b, "P27 equal sim time")

		var carry = _harness()
		var c = _connect(carry, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var req_c := _reserve(carry, c.sink.node_id, 1)
		_release_packet(carry, req_c)
		_tick(carry, FIXED_STEP * 0.25)
		var acc_after: float = carry.packet_system.get_fixed_step_accumulator()
		_runner.assert_true(acc_after > 0.0, "P28 carries leftover")

		var pause = _harness()
		var p = _connect(pause, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_p := _reserve(pause, p.sink.node_id, 1)
		_produce_ready(pause, req_p)
		pause.packet_system.paused = true
		_tick(pause, 1.0)
		_runner.assert_null(pause.packet_system.get_packet_for_request(req_p), "P30 pause blocks release")

		var scale = _harness()
		var sc = _connect(scale, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var req_sc := _reserve(scale, sc.sink.node_id, 1)
		_release_packet(scale, req_sc)
		scale.packet_system.time_scale = 2.0
		var before_sc: float = scale.packet_system.get_packet_for_request(req_sc).get_edge_progress()
		scale.packet_system.advance(0.5)
		var after_sc: float = scale.packet_system.get_packet_for_request(req_sc).get_edge_progress()
		_runner.assert_true(after_sc > before_sc, "P31 time scale once")
	)


func _run_delivery_tests() -> void:
	_runner.run_case("packet_delivery", func() -> void:
		var sim = _harness()
		var n = _connect(sim, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var request_id := _reserve(sim, n.sink.node_id, 1)
		_release_packet(sim, request_id)
		for _i in range(260):
			_tick(sim, FIXED_STEP)
		_runner.assert_eq(sim.sinks.get_request(request_id).state, DemandRequestState.State.DELIVERED, "P33 delivered")
		_runner.assert_eq(
			sim.sinks.get_runtime_state(n.sink.node_id).state,
			SinkState.State.POWERED,
			"P34 sink powered",
		)
		_runner.assert_null(sim.dispatcher.get_route_for_request(request_id), "P35 route cleaned")
		_runner.assert_null(sim.packet_system.get_packet_for_request(request_id), "P36 packet removed")
	)


func _run_failure_tests() -> void:
	_runner.run_case("packet_failure", func() -> void:
		var sim = _harness()
		var n = _connect(sim, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var request_id := _reserve(sim, n.sink.node_id, 1)
		_release_packet(sim, request_id)
		sim.sinks.advance(sim.sinks.timing.failure_countdown + 1.0)
		_tick(sim, FIXED_STEP)
		_runner.assert_eq(sim.sinks.get_request(request_id).state, DemandRequestState.State.FAILED, "P38 failed terminal")
		_runner.assert_null(sim.packet_system.get_packet_for_request(request_id), "P37 packet destroyed")

		var invalid = _harness()
		var iv = _connect(invalid, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var req_iv := _reserve(invalid, iv.sink.node_id, 1)
		_release_packet(invalid, req_iv)
		var deadline = invalid.sinks.get_request(req_iv).failure_deadline_sim_time
		invalid.graph.remove_edge(invalid.graph.get_all_edge_ids()[0])
		_tick(invalid, 0.5)
		_runner.assert_eq(invalid.sinks.get_request(req_iv).state, DemandRequestState.State.UNASSIGNED, "P40 unassigned")
		_runner.assert_eq(invalid.sinks.get_request(req_iv).failure_deadline_sim_time, deadline, "P41 deadline preserved")
		_runner.assert_null(invalid.packet_system.get_packet_for_request(req_iv), "P39 packet destroyed")

		var disable = _harness()
		var d = _connect(disable, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var req_d := _reserve(disable, d.sink.node_id, 1)
		_release_packet(disable, req_d)
		disable.generators.set_enabled(d.gen.node_id, false)
		_tick(disable, 1.0)
		_runner.assert_not_null(disable.packet_system.get_packet_for_request(req_d), "P43 disable keeps packet")

		var structural = _harness()
		var st = _connect(structural, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var req_st := _reserve(structural, st.sink.node_id, 1)
		_release_packet(structural, req_st)
		structural.graph.remove_node(st.gen.node_id)
		_tick(structural, 0.5)
		_runner.assert_null(structural.packet_system.get_packet_for_request(req_st), "P44 structural destroys")

		var sink_remove = _harness()
		var sr = _connect(sink_remove, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var req_sr := _reserve(sink_remove, sr.sink.node_id, 1)
		_release_packet(sink_remove, req_sr)
		sink_remove.sinks.unregister_sink(sr.sink.node_id)
		_runner.assert_null(sink_remove.packet_system.get_packet_for_request(req_sr), "P45 sink removal cleans")

		var restart = _harness()
		var rs = _connect(restart, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var req_rs := _reserve(restart, rs.sink.node_id, 1)
		_release_packet(restart, req_rs)
		restart.graph.remove_edge(restart.graph.get_all_edge_ids()[0])
		_tick(restart, 0.5)
		_add_edge(restart.graph, rs.gen.node_id, rs.sink.node_id, [Vector3i(0, 0, 0), Vector3i(2, 0, 0), Vector3i(4, 0, 0)])
		_tick(restart, 0.5)
		_tick(restart, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		var job_new = restart.generator_system.get_job_for_request(req_rs)
		_runner.assert_not_null(job_new, "P42 reassignment requires production")
		_runner.assert_eq(job_new.get_state(), ProductionJobState.State.READY_FOR_RELEASE, "P42 full production")
	)


func _run_misc_tests() -> void:
	_runner.run_case("packet_misc", func() -> void:
		var packet_system = _harness().packet_system
		packet_system._blocked_log_keys["packet:1:1:test"] = true
		packet_system._clear_blocked_state_for_packet(1)
		_runner.assert_false(packet_system._blocked_log_keys.has("packet:1:1:test"), "P47 blocked reset")

		var visual_sim = _harness()
		var n = _connect(visual_sim, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req := _reserve(visual_sim, n.sink.node_id, 1)
		var packet_id := _release_packet(visual_sim, req)
		visual_sim.packet_system._binding.remove_visual(packet_id)
		_tick(visual_sim, FIXED_STEP)
		_runner.assert_not_null(visual_sim.packet_system.get_packet_for_request(req), "P46 visual loss ok")

		var tests_dir := ProjectSettings.globalize_path("res://")
		var power_path := tests_dir.path_join("../scenes/Entities/power/power.gd")
		var power_text := FileAccess.get_file_as_string(power_path)
		_runner.assert_true(power_text.contains("func assign_path"), "P48 legacy exists")
		_runner.assert_false(power_text.contains("PacketSystem"), "P48 unused by packet system")
	)
