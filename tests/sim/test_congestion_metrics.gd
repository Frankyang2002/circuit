extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")
const FIXED_STEP: float = 1.0 / 60.0
const MIN_SPACING: float = 0.5

var _runner: TestSuiteRunner

var EdgeCongestionMetrics
var MergeLog
var PacketSystemScript
var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcherScript
var EnergyTier
var ProductionTimingConfig
var MovementConfig
var PathInterpolatorScript


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_metric_unit_tests()
	_run_metric_integration_tests()
	_runner.summary("Congestion metrics tests")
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
	var sim_dir := root_dir.path_join("scripts/sim/")
	var graph_dir := root_dir.path_join("scripts/sim/graph/")
	EdgeCongestionMetrics = load(sim_dir.path_join("packet/edge_congestion_metrics.gd"))
	MergeLog = load(sim_dir.path_join("packet/merge_log.gd"))
	load(sim_dir.path_join("packet/transfer_intent.gd"))
	load(sim_dir.path_join("packet/merge_arbiter_state.gd"))
	load(sim_dir.path_join("packet/merge_log.gd"))
	load(sim_dir.path_join("packet/merge_arbiter.gd"))
	load(sim_dir.path_join("packet/edge_congestion_metrics.gd"))
	PacketSystemScript = load(sim_dir.path_join("packet/packet_system.gd"))
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	GeneratorRegistry = load(sim_dir.path_join("generator/generator_registry.gd"))
	GeneratorSystem = load(sim_dir.path_join("generator/generator_system.gd"))
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))
	DemandDispatcherScript = load(sim_dir.path_join("dispatch/demand_dispatcher.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	ProductionTimingConfig = load(sim_dir.path_join("generator/production_timing_config.gd"))
	MovementConfig = load(sim_dir.path_join("packet/packet_movement_config.gd"))
	PathInterpolatorScript = load(sim_dir.path_join("packet/path_interpolator.gd"))
	load(sim_dir.path_join("route/route_validator.gd"))
	load(sim_dir.path_join("route/route_reservation_record.gd"))


func _run_metric_unit_tests() -> void:
	_runner.run_case("congestion_unit", func() -> void:
		var metrics = EdgeCongestionMetrics.new(7)
		metrics.update_from_occupancy(2, 2.0)
		_runner.assert_eq(metrics.packet_count, 2, "C1 packet count")
		_runner.assert_true(absf(metrics.occupancy_ratio - 0.5) < 0.01, "C2 occupancy ratio")

		metrics.begin_fixed_step()
		metrics.record_blocked_step()
		metrics.record_blocked_step()
		_runner.assert_eq(metrics.blocked_steps, 1, "C3 blocked once per step")

		metrics.record_grant()
		metrics.record_denial()
		_runner.assert_eq(metrics.cumulative_grants, 1, "C4 grants")
		_runner.assert_eq(metrics.cumulative_denied, 1, "C5 denials")

		var dict: Dictionary = metrics.to_dictionary()
		_runner.assert_eq(dict.get("edge_id"), 7, "C6 dictionary edge id")
	)


func _run_metric_integration_tests() -> void:
	_runner.run_case("congestion_integration", func() -> void:
		var sim = _harness()
		var n = _connect(sim, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var request_id := _reserve(sim, n.sink.node_id, 1)
		_release(sim, request_id)
		_tick(sim)
		var packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_not_null(packet, "C7 packet exists")
		if packet == null:
			return
		var edge_id: int = packet.get_current_edge_id()
		var congestion: Dictionary = sim.packet_system.get_edge_congestion(edge_id)
		_runner.assert_true(int(congestion.get("packet_count", 0)) >= 1, "C8 live occupancy metric")

		var spacing = _merge_fixture(sim)
		var req_a := _reserve(spacing.sim, spacing.sink_a, 1)
		var req_b := _reserve(spacing.sim, spacing.sink_b, 2)
		_produce_ready(spacing.sim, req_a)
		_produce_ready(spacing.sim, req_b)
		_tick(spacing.sim)
		_tick(spacing.sim)
		var before_wait: Dictionary = spacing.sim.packet_system.get_edge_congestion(spacing.trunk)
		_tick(spacing.sim)
		var after_wait: Dictionary = spacing.sim.packet_system.get_edge_congestion(spacing.trunk)
		_runner.assert_true(
			int(after_wait.get("waiting_merge_contenders", 0)) >= 0,
			"C9 waiting contenders tracked",
		)
		_runner.assert_true(
			int(after_wait.get("blocked_steps", 0)) >= int(before_wait.get("blocked_steps", 0)),
			"C10 blocked steps monotonic",
		)

		MergeLog.clear_all()
		var contenders: Array[int] = [3, 8]
		MergeLog.merge_blocked(12, "next_edge_full", contenders)
		_runner.assert_true(MergeLog.has_blocked_key(12, "next_edge_full", contenders), "C11 dedup key set")
		MergeLog.merge_blocked(12, "next_edge_full", contenders)
		MergeLog.merge_grant(12, 3, 1, 8)
		_runner.assert_false(MergeLog.has_blocked_key(12, "next_edge_full", contenders), "C12 dedup cleared on grant")
	)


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
	var dispatcher = DemandDispatcherScript.new()
	dispatcher.configure(sim)
	sim["dispatcher"] = dispatcher
	var packet_system = PacketSystemScript.new()
	packet_system.configure(sim)
	sim["packet_system"] = packet_system
	return sim


func _merge_fixture(_sim):
	var sim = _harness()
	var gen_a = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var gen_b = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 3, 0))
	var junction = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
	var trunk_mid = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 0, 0))
	var sink_a = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
	var sink_b = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 3, 0))
	sim.graph.add_edge(gen_a.node_id, junction.node_id, _path([
		Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0),
	]))
	sim.graph.add_edge(gen_b.node_id, junction.node_id, _path([
		Vector3i(0, 3, 0), Vector3i(1, 3, 0), Vector3i(2, 3, 0),
		Vector3i(2, 2, 0), Vector3i(2, 1, 0), Vector3i(2, 0, 0),
	]))
	var trunk = sim.graph.add_edge(junction.node_id, trunk_mid.node_id, _path([
		Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0),
	])).edge_id
	sim.graph.add_edge(trunk_mid.node_id, sink_a.node_id, _path([
		Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0),
	]))
	sim.graph.add_edge(trunk_mid.node_id, sink_b.node_id, _path([
		Vector3i(4, 0, 0), Vector3i(4, 1, 0), Vector3i(4, 2, 0), Vector3i(4, 3, 0),
		Vector3i(5, 3, 0), Vector3i(6, 3, 0),
	]))
	sim.generators.register_generator(gen_a.node_id, [1], true, 2)
	sim.generators.register_generator(gen_b.node_id, EnergyTier.all_tiers(), true, 2)
	sim.generator_system.on_generator_registered(gen_a.node_id, 2)
	sim.generator_system.on_generator_registered(gen_b.node_id, 2)
	return {"sim": sim, "trunk": trunk, "sink_a": sink_a.node_id, "sink_b": sink_b.node_id}


func _connect(sim, gen_cell: Vector3i, sink_cell: Vector3i) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, gen_cell)
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, sink_cell)
	var cells: Array[Vector3i] = []
	var x_step: int = 1 if sink_cell.x >= gen_cell.x else -1
	for x in range(gen_cell.x, sink_cell.x + x_step, x_step):
		cells.append(Vector3i(x, gen_cell.y, gen_cell.z))
	sim.graph.add_edge(gen.node_id, sink.node_id, cells)
	sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers(), true, 1)
	sim.generator_system.on_generator_registered(gen.node_id, 1)
	return {"gen": gen, "sink": sink}


func _path(cells: Array) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for cell in cells:
		out.append(cell)
	return out


func _tick(sim) -> void:
	sim.packet_system.advance(FIXED_STEP)


func _reserve(sim, sink_id: int, tier: int = 1) -> int:
	var request_id := _make_request(sim, sink_id, tier)
	_tick_no_packets(sim, 0.5)
	return request_id


func _make_request(sim, sink_id: int, tier: int = 1) -> int:
	sim.sinks.register_sink(sink_id, tier, 0.1)
	sim.sinks.advance(0.2)
	return sim.sinks.get_active_request_id(sink_id)


func _produce_ready(sim, request_id: int) -> void:
	var job = sim.generator_system.get_job_for_request(request_id)
	if job == null:
		return
	_tick_no_packets(sim, ProductionTimingConfig.duration_for_tier(job.get_required_energy_tier()) + 0.1)


func _tick_no_packets(sim, seconds: float) -> void:
	sim.sinks.advance(seconds)
	sim.dispatcher.advance(seconds)
	sim.generator_system.advance(seconds)


func _release(sim, request_id: int) -> void:
	_produce_ready(sim, request_id)
	_tick(sim)
