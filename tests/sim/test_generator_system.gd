extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcher
var DemandRequestState
var ProductionJobState
var ProductionTimingConfig
var QueueCostEstimator
var RouteFinder
var EnergyTier


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_core_tests()
	_run_cancellation_tests()
	_run_estimator_tests()
	_runner.summary("Generator system tests")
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
	DemandRequestState = load(sim_dir.path_join("demand/demand_request_state.gd"))
	ProductionJobState = load(sim_dir.path_join("generator/production_job_state.gd"))
	ProductionTimingConfig = load(sim_dir.path_join("generator/production_timing_config.gd"))
	QueueCostEstimator = load(sim_dir.path_join("generator/queue_cost_estimator.gd"))
	RouteFinder = load(sim_dir.path_join("route/route_finder.gd"))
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


func _reserve(sim, sink_id: int, tier: int = 1) -> int:
	var request_id := _make_request(sim, sink_id, tier)
	_tick(sim, 0.5)
	return request_id


func _run_core_tests() -> void:
	_runner.run_case("production_core", func() -> void:
		var sim = _harness()
		var nodes = _connect(sim, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var request_id := _make_request(sim, nodes.sink.node_id, 1)
		sim.dispatcher.advance(0.5)
		var job = sim.generator_system.get_job_for_request(request_id)
		_runner.assert_true(job != null, "G1 one job")
		_runner.assert_eq(sim.sinks.get_request(request_id).state, DemandRequestState.State.RESERVED, "G4 reserved while queued")
		_runner.assert_eq(job.get_state(), ProductionJobState.State.QUEUED, "G4 job queued")
		_tick(sim, 0.5)
		_runner.assert_eq(sim.generator_system.get_job_for_request(request_id).get_job_id(), job.get_job_id(), "G2 no duplicate")
		_tick(sim, 0.01)
		_runner.assert_eq(sim.sinks.get_request(request_id).state, DemandRequestState.State.PRODUCING, "G5-G6 slot start")
		_runner.assert_eq(job.get_state(), ProductionJobState.State.PRODUCING, "G6 job producing")

		for tier in EnergyTier.all_tiers():
			_runner.assert_eq(
				ProductionTimingConfig.duration_for_tier(tier),
				[2.0, 3.0, 4.0, 5.0, 6.0][tier - 1],
				"G8 tier %d duration" % tier,
			)

		var same_frame = _harness()
		var sf = _connect(same_frame, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_sf := _make_request(same_frame, sf.sink.node_id, 1)
		same_frame.dispatcher.advance(0.5)
		same_frame.generator_system.advance(0.5)
		_runner.assert_eq(
			same_frame.sinks.get_request(req_sf).state,
			DemandRequestState.State.PRODUCING,
			"G7 same frame enqueue and start",
		)

		var complete = _harness()
		var c = _connect(complete, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_c := _reserve(complete, c.sink.node_id, 1)
		var job_c = complete.generator_system.get_job_for_request(req_c)
		_tick(complete, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		_runner.assert_eq(job_c.get_state(), ProductionJobState.State.READY_FOR_RELEASE, "G14 ready once")
		_runner.assert_eq(complete.sinks.get_request(req_c).state, DemandRequestState.State.PRODUCING, "G15 request producing while ready")
		_runner.assert_eq(job_c.get_production_remaining(), 0.0, "G14 remaining zero")

		var multi = _harness(2)
		var m = _connect(multi, Vector3i(0, 0, 0), Vector3i(2, 0, 0), 2)
		var sink2 = multi.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, 2, 0))
		_add_edge(multi.graph, m.gen.node_id, sink2.node_id, [Vector3i(0, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 2, 0)])
		var r1 := _make_request(multi, m.sink.node_id, 1)
		var r2 := _make_request(multi, sink2.node_id, 1)
		_tick(multi, 0.5)
		_tick(multi, 0.01)
		var active_count := 0
		for slot_job in multi.generator_system.get_queue_state(m.gen.node_id).active_slot_job_ids:
			if slot_job > 0:
				active_count += 1
		_runner.assert_eq(active_count, 2, "G12 parallel slots")

		var blocked = _harness(1)
		var b = _connect(blocked, Vector3i(0, 0, 0), Vector3i(2, 0, 0), 1)
		var sink_b2 = blocked.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, 2, 0))
		_add_edge(blocked.graph, b.gen.node_id, sink_b2.node_id, [Vector3i(0, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 2, 0)])
		_reserve(blocked, b.sink.node_id, 1)
		_make_request(blocked, sink_b2.node_id, 1)
		_tick(blocked, 0.5)
		var job_wait = blocked.generator_system.get_job_for_request(blocked.sinks.get_active_request_id(sink_b2.node_id))
		_runner.assert_eq(job_wait.get_state(), ProductionJobState.State.QUEUED, "G13 waits for slot")
	)


func _run_cancellation_tests() -> void:
	_runner.run_case("production_cancel", func() -> void:
		var sim = _harness()
		var n = _connect(sim, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var request_id := _reserve(sim, n.sink.node_id, 1)
		var deadline = sim.sinks.get_request(request_id).failure_deadline_sim_time
		sim.graph.remove_edge(sim.graph.get_all_edge_ids()[0])
		_tick(sim, 0.5)
		_runner.assert_eq(sim.sinks.get_request(request_id).state, DemandRequestState.State.UNASSIGNED, "G17-G20 unassigned")
		_runner.assert_eq(sim.sinks.get_request(request_id).failure_deadline_sim_time, deadline, "G21 deadline preserved")
		_runner.assert_null(sim.generator_system.get_job_for_request(request_id), "G17 cancelled queued")

		var active = _harness()
		var a = _connect(active, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_a := _reserve(active, a.sink.node_id, 1)
		_tick(active, 0.01)
		active.graph.remove_edge(active.graph.get_all_edge_ids()[0])
		_tick(active, 0.5)
		_runner.assert_eq(active.sinks.get_request(req_a).state, DemandRequestState.State.UNASSIGNED, "G18 active invalidated")

		var ready = _harness()
		var r = _connect(ready, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_r := _reserve(ready, r.sink.node_id, 1)
		_tick(ready, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		ready.graph.remove_edge(ready.graph.get_all_edge_ids()[0])
		_tick(ready, 0.5)
		_runner.assert_eq(ready.sinks.get_request(req_r).state, DemandRequestState.State.UNASSIGNED, "G19 ready invalidated")

		var fail = _harness()
		var f = _connect(fail, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_f := _reserve(fail, f.sink.node_id, 1)
		_tick(fail, 0.01)
		fail.sinks.advance(fail.sinks.timing.failure_countdown + 1.0)
		_runner.assert_eq(fail.sinks.get_request(req_f).state, DemandRequestState.State.FAILED, "G23 failed terminal")
		_runner.assert_null(fail.generator_system.get_job_for_request(req_f), "G23 job removed")

		var deliver = _harness()
		var d = _connect(deliver, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_d := _reserve(deliver, d.sink.node_id, 1)
		_runner.assert_true(deliver.sinks.debug_deliver_request(req_d), "G26 debug deliver reserved")
		_runner.assert_null(deliver.generator_system.get_job_for_request(req_d), "G26 job cleaned")

		var deliver_active = _harness()
		var da = _connect(deliver_active, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_da := _reserve(deliver_active, da.sink.node_id, 1)
		_tick(deliver_active, 0.01)
		_runner.assert_true(deliver_active.sinks.debug_deliver_request(req_da), "G27 debug deliver active")
		_runner.assert_null(deliver_active.generator_system.get_job_for_request(req_da), "G27 active cleaned")

		var deliver_ready = _harness()
		var dr = _connect(deliver_ready, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_dr := _reserve(deliver_ready, dr.sink.node_id, 1)
		_tick(deliver_ready, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		_runner.assert_true(deliver_ready.sinks.debug_deliver_request(req_dr), "G28 debug deliver ready")
		_runner.assert_null(deliver_ready.generator_system.get_job_for_request(req_dr), "G28 ready cleaned")

		var disable = _harness()
		var dis = _connect(disable, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_dis := _reserve(disable, dis.sink.node_id, 1)
		var rev_before = disable.generator_system.get_availability_revision()
		disable.generators.set_enabled(dis.gen.node_id, false)
		var affected = disable.generator_system.on_generator_disabled(dis.gen.node_id)
		for req in affected:
			disable.dispatcher.release_committed_request(req, "generator_disabled")
		_runner.assert_eq(disable.sinks.get_request(req_dis).state, DemandRequestState.State.UNASSIGNED, "G29 disable release")
		_runner.assert_true(disable.generator_system.get_availability_revision() > rev_before, "G35 revision bump")

		var edf = _harness(1)
		var e = _connect(edf, Vector3i(0, 0, 0), Vector3i(2, 0, 0), 1)
		var sink_late = edf.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		_add_edge(edf.graph, e.gen.node_id, sink_late.node_id, [Vector3i(0, 0, 0), Vector3i(2, 0, 0), Vector3i(4, 0, 0)])
		var req_early := _make_request(edf, e.sink.node_id, 1)
		var req_late := _make_request(edf, sink_late.node_id, 1)
		edf.sinks.get_request(req_late).failure_deadline_sim_time += 5.0
		_runner.assert_true(edf.sinks.reserve_request(req_early, 1, e.gen.node_id), "G9 reserve early")
		_runner.assert_true(edf.sinks.reserve_request(req_late, 2, e.gen.node_id), "G9 reserve late")
		_runner.assert_true(edf.generator_system.enqueue_for_request(req_early, 1, e.gen.node_id, 1), "G9 enqueue early")
		_runner.assert_true(edf.generator_system.enqueue_for_request(req_late, 2, e.gen.node_id, 1), "G9 enqueue late")
		var queue = edf.generator_system.get_queue_state(e.gen.node_id).queued_job_ids
		_runner.assert_eq(queue.size(), 2, "G9 two queued jobs")
		_runner.assert_eq(
			edf.generator_system.get_job_for_request(queue[0]).get_request_id(),
			req_early,
			"G9 earliest deadline",
		)
		_runner.assert_eq(
			edf.generator_system.get_job_for_request(queue[1]).get_request_id(),
			req_late,
			"G9 later deadline second",
		)

		var pause = _harness()
		var p = _connect(pause, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_p := _reserve(pause, p.sink.node_id, 1)
		var job_p = pause.generator_system.get_job_for_request(req_p)
		pause.generator_system.paused = true
		_tick(pause, ProductionTimingConfig.duration_for_tier(1) + 1.0)
		_runner.assert_eq(job_p.get_state(), ProductionJobState.State.PRODUCING, "G38 paused no complete")

		var preempt = _harness(1)
		var pr = _connect(preempt, Vector3i(0, 0, 0), Vector3i(2, 0, 0), 1)
		var req_pr := _reserve(preempt, pr.sink.node_id, 1)
		_tick(preempt, 0.01)
		var job_pr = preempt.generator_system.get_job_for_request(req_pr)
		var remaining_before = job_pr.get_production_remaining()
		var sink_urgent = preempt.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		_add_edge(preempt.graph, pr.gen.node_id, sink_urgent.node_id, [Vector3i(0, 0, 0), Vector3i(2, 0, 0), Vector3i(4, 0, 0)])
		var req_urgent := _make_request(preempt, sink_urgent.node_id, 1)
		preempt.dispatcher.advance(0.5)
		_runner.assert_eq(job_pr.get_production_remaining(), remaining_before, "G11 no preemption")

		var restart = _harness()
		var rs = _connect(restart, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_rs := _reserve(restart, rs.sink.node_id, 1)
		_tick(restart, ProductionTimingConfig.duration_for_tier(1) * 0.5)
		restart.graph.remove_edge(restart.graph.get_all_edge_ids()[0])
		_tick(restart, 0.5)
		_add_edge(restart.graph, rs.gen.node_id, rs.sink.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_tick(restart, 0.5)
		var job_new = restart.generator_system.get_job_for_request(req_rs)
		_runner.assert_eq(job_new.get_production_duration(), ProductionTimingConfig.duration_for_tier(1), "G22 full duration restart")
	)


func _run_estimator_tests() -> void:
	_runner.run_case("production_estimator", func() -> void:
		var sim = _harness(2)
		var n = _connect(sim, Vector3i(0, 0, 0), Vector3i(2, 0, 0), 2)
		var req := _reserve(sim, n.sink.node_id, 3)
		_tick(sim, 0.01)
		var request = sim.sinks.get_request(req)
		var early_delay = QueueCostEstimator.estimate_queue_start_delay(
			sim.generator_system,
			n.gen.node_id,
			request.failure_deadline_sim_time - 10.0,
			999,
			3,
		)
		var late_delay = QueueCostEstimator.estimate_queue_start_delay(
			sim.generator_system,
			n.gen.node_id,
			request.failure_deadline_sim_time + 10.0,
			1000,
			3,
		)
		_runner.assert_true(early_delay <= late_delay, "G31-G33 deadline ordering")

		var reroute = _harness()
		var r = _connect(reroute, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_r := _make_request(reroute, r.sink.node_id, 1)
		reroute.dispatcher.advance(0.5)
		var route_before = reroute.dispatcher.get_route_for_request(req_r).get_route_id()
		var rev = reroute.generator_system.get_availability_revision()
		reroute.generator_system.advance(0.01)
		_runner.assert_true(reroute.generator_system.get_availability_revision() > rev, "G35 availability changes")
		_runner.assert_eq(reroute.dispatcher.get_route_for_request(req_r).get_route_id(), route_before, "G36 no reroute")

		var handoff = _harness()
		var h = _connect(handoff, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_h := _make_request(handoff, h.sink.node_id, 1)
		handoff.generators.unregister_generator(h.gen.node_id)
		_tick(handoff, 0.5)
		_runner.assert_eq(handoff.sinks.get_request(req_h).state, DemandRequestState.State.UNASSIGNED, "G42 handoff rollback")

		var topo = _harness()
		var gen = topo.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = topo.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		topo.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		topo.generator_system.on_generator_registered(gen.node_id, 1)
		var req_t := _make_request(topo, sink.node_id, 1)
		topo.dispatcher.advance(0.5)
		var rev_t = topo.generator_system.get_availability_revision()
		topo.dispatcher.advance(0.5)
		topo.dispatcher.advance(0.5)
		_runner.assert_eq(topo.sinks.get_request(req_t).state, DemandRequestState.State.UNASSIGNED, "G37 topology stays unassigned")
		_runner.assert_eq(topo.generator_system.get_availability_revision(), rev_t, "G37 no topology retry on availability")

		var scale = _harness()
		var s = _connect(scale, Vector3i(0, 0, 0), Vector3i(2, 0, 0))
		var req_s := _reserve(scale, s.sink.node_id, 1)
		var job_s = scale.generator_system.get_job_for_request(req_s)
		scale.sinks.time_scale = 2.0
		scale.generator_system.time_scale = 2.0
		_tick(scale, ProductionTimingConfig.duration_for_tier(1) * 0.5)
		_runner.assert_true(job_s.get_production_remaining() < ProductionTimingConfig.duration_for_tier(1), "G39 time scale once")

		var finder = RouteFinder.new()
		_runner.assert_true(finder != null, "G41 finder loads")
		var tests_dir := ProjectSettings.globalize_path("res://")
		var route_finder_path := tests_dir.path_join("../scripts/sim/route/route_finder.gd")
		var route_finder_text := FileAccess.get_file_as_string(route_finder_path)
		_runner.assert_false(route_finder_text.contains("best_travel_bound"), "G41 pruning disabled")

		var power_source_path := tests_dir.path_join("../scenes/Entities/PowerSource/power_source.gd")
		var power_source_text := FileAccess.get_file_as_string(power_source_path)
		_runner.assert_false(power_source_text.contains("GridManager.add_entity"), "G40 legacy spawn disabled")
	)
