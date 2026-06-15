extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")
const FIXED_STEP: float = 1.0 / 60.0

var _runner: TestSuiteRunner

var MergeArbiter
var MergeArbiterState
var TransferIntent
var MergeLog
var GridGraph
var GraphNodeKind
var PacketSystemScript
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcherScript
var EnergyTier
var ProductionTimingConfig
var DemandRequestState
var MovementConfig


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_arbiter_unit_tests()
	_run_merge_integration_tests()
	_runner.summary("Merge arbitration tests")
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
	MergeArbiter = load(sim_dir.path_join("packet/merge_arbiter.gd"))
	MergeArbiterState = load(sim_dir.path_join("packet/merge_arbiter_state.gd"))
	TransferIntent = load(sim_dir.path_join("packet/transfer_intent.gd"))
	MergeLog = load(sim_dir.path_join("packet/merge_log.gd"))
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	load(sim_dir.path_join("packet/transfer_intent.gd"))
	load(sim_dir.path_join("packet/merge_arbiter_state.gd"))
	load(sim_dir.path_join("packet/merge_log.gd"))
	load(sim_dir.path_join("packet/merge_arbiter.gd"))
	load(sim_dir.path_join("packet/edge_congestion_metrics.gd"))
	PacketSystemScript = load(sim_dir.path_join("packet/packet_system.gd"))
	GeneratorRegistry = load(sim_dir.path_join("generator/generator_registry.gd"))
	GeneratorSystem = load(sim_dir.path_join("generator/generator_system.gd"))
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))
	DemandDispatcherScript = load(sim_dir.path_join("dispatch/demand_dispatcher.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	ProductionTimingConfig = load(sim_dir.path_join("generator/production_timing_config.gd"))
	DemandRequestState = load(sim_dir.path_join("demand/demand_request_state.gd"))
	MovementConfig = load(sim_dir.path_join("packet/packet_movement_config.gd"))
	load(sim_dir.path_join("route/route_validator.gd"))
	load(sim_dir.path_join("route/route_reservation_record.gd"))


func _run_arbiter_unit_tests() -> void:
	_runner.run_case("merge_arbiter_unit", func() -> void:
		var arbiter = MergeArbiter.new()
		var state = arbiter.get_or_create_state(20, [3, 8, 11] as Array[int])
		_runner.assert_eq(state.cursor_index, 0, "M1 cursor starts at 0")

		var intents := {
			3: TransferIntent.create(1, 1, 3, 20, 0.0, 1.0),
			8: TransferIntent.create(2, 2, 8, 20, 0.0, 1.0),
			11: TransferIntent.create(3, 3, 11, 20, 0.0, 1.0),
		}
		var first = arbiter.select_winner(state, intents)
		_runner.assert_eq(int(first.get("incoming_edge_id", -1)), 3, "M2 first channel 3")
		_runner.assert_eq(state.cursor_index, 0, "M3 cursor unchanged before grant")
		arbiter.advance_cursor_after_grant(state, int(first.channel_index), 3)
		_runner.assert_eq(state.cursor_index, 1, "M4 cursor advanced to 8")

		var second = arbiter.select_winner(state, intents)
		_runner.assert_eq(int(second.get("incoming_edge_id", -1)), 8, "M5 second channel 8")
		arbiter.advance_cursor_after_grant(state, int(second.channel_index), 8)
		var third = arbiter.select_winner(state, intents)
		_runner.assert_eq(int(third.get("incoming_edge_id", -1)), 11, "M6 third channel 11")

		var skip_state = arbiter.get_or_create_state(30, [3, 8, 11] as Array[int])
		var skip_intents := {8: TransferIntent.create(4, 4, 8, 30, 0.0, 1.0)}
		var skipped = arbiter.select_winner(skip_state, skip_intents)
		_runner.assert_eq(int(skipped.get("incoming_edge_id", -1)), 8, "M7 inactive channel skipped")

		var graph = GridGraph.new()
		var junction = graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
		var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(5, 0, 0))
		var e3 = graph.add_edge(junction.node_id, sink.node_id, _path([
			Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0),
		])).edge_id
		graph.add_edge(
			graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0)).node_id,
			junction.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
		)
		var e8 = graph.add_edge(
			graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 2, 0)).node_id,
			junction.node_id,
			_path([Vector3i(0, 2, 0), Vector3i(1, 2, 0), Vector3i(2, 2, 0), Vector3i(2, 1, 0), Vector3i(2, 0, 0)]),
		).edge_id
		var channels: Array[int] = MergeArbiter.incoming_channels_for_outgoing(graph, e3)
		_runner.assert_true(channels.size() >= 2, "M8 merge topology channels")
		for i in range(1, channels.size()):
			_runner.assert_true(channels[i] >= channels[i - 1], "M9 channels sorted")

		var reconcile_state = arbiter.get_or_create_state(e3, channels)
		reconcile_state.cursor_index = 1
		var designated: int = reconcile_state.next_channel_edge_id()
		graph.remove_edge(e8)
		var valid: Dictionary = {}
		for edge_id in graph.get_all_edge_ids():
			valid[int(edge_id)] = true
		arbiter.reconcile_topology(graph, valid)
		var after = arbiter.get_state(e3)
		_runner.assert_not_null(after, "M10 arbiter survives incoming removal")
		if after != null:
			_runner.assert_false(after.incoming_channels.has(e8), "M11 removed channel gone")

		arbiter.remove_state(e3, "test")
		_runner.assert_null(arbiter.get_state(e3), "M12 outgoing removal deletes arbiter")
	)


func _run_merge_integration_tests() -> void:
	_runner.run_case("merge_integration", func() -> void:
		var fixture = _two_branch_merge_fixture()
		var sim = fixture.sim
		var trunk_id: int = fixture.trunk_edge_id
		var inc_a: int = fixture.incoming_a
		var inc_b: int = fixture.incoming_b

		var req_a := _reserve(sim, fixture.sink_a_id, 1)
		var req_b := _reserve(sim, fixture.sink_b_id, 2)
		_produce_ready(sim, req_a)
		_produce_ready(sim, req_b)
		for _i in range(4):
			_tick_packet(sim)

		var grants: Array[int] = _grant_sequence(fixture.sim, trunk_id, 800)
		_runner.assert_true(grants.size() >= 2, "M13 grants observed")
		if grants.size() >= 2:
			_runner.assert_true(grants[0] != grants[1], "M14 alternating incoming edges")

		var debug_state: Dictionary = fixture.sim.packet_system.get_merge_debug_state(trunk_id)
		_runner.assert_true(debug_state.has("incoming_channels"), "M15 debug state exposed")

		var grants_step: Array = []
		for _i in range(6):
			var state_before: Dictionary = fixture.sim.packet_system.get_merge_debug_state(trunk_id)
			var grants_before: int = int(state_before.get("cumulative_grants", 0))
			_tick_packet(fixture.sim)
			var state_after: Dictionary = fixture.sim.packet_system.get_merge_debug_state(trunk_id)
			var grants_after: int = int(state_after.get("cumulative_grants", 0))
			if grants_after > grants_before:
				grants_step.append(grants_after - grants_before)
		for delta in grants_step:
			_runner.assert_true(int(delta) <= 1, "M16 one grant per outgoing per step")

		var blocked_b = fixture.sim.packet_system.get_packet_for_request(req_b)
		if blocked_b != null and fixture.sim.packet_system.get_packet_for_request(req_a) != null:
			var pkt_a = fixture.sim.packet_system.get_packet_for_request(req_a)
			if pkt_a.get_current_edge_id() == trunk_id and blocked_b.get_current_edge_id() == inc_b:
				_runner.assert_eq(blocked_b.get_blocked_reason(), "merge_turn_not_granted", "M17 loser blocked reason")

		var run_a = _two_branch_merge_fixture()
		var run_b = _two_branch_merge_fixture()
		_mirror_release(run_a.sim, run_b.sim, fixture)
		var sequence_a: Array[int] = _grant_sequence(run_a.sim, run_a.trunk_edge_id, 20)
		var sequence_b: Array[int] = _grant_sequence(run_b.sim, run_b.trunk_edge_id, 20)
		_runner.assert_eq(sequence_a, sequence_b, "M18 deterministic grant order")

		var delivery = _two_branch_merge_fixture()
		var req_d := _reserve(delivery.sim, delivery.sink_a_id, 1)
		_release(delivery.sim, req_d)
		for _i in range(1200):
			_tick_packet(delivery.sim)
		_runner.assert_eq(
			delivery.sim.sinks.get_request(req_d).state,
			DemandRequestState.State.DELIVERED,
			"M19 delivery through merge",
		)

		var invalid = _two_branch_merge_fixture()
		var req_i := _reserve(invalid.sim, invalid.sink_a_id, 1)
		_release(invalid.sim, req_i)
		var packet = invalid.sim.packet_system.get_packet_for_request(req_i)
		if packet != null:
			var route_edge: int = packet.get_current_edge_id()
			invalid.sim.graph.remove_edge(route_edge)
			invalid.sim.packet_system.on_topology_changed()
			invalid.sim.dispatcher.release_committed_request(req_i, "edge_removed")
		_tick_packet(invalid.sim)
		_runner.assert_null(invalid.sim.packet_system.get_packet_for_request(req_i), "M20 invalidation cleans packet")
	)


func _two_branch_merge_fixture() -> Dictionary:
	var sim = _harness()
	var gen_a = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var gen_b = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 3, 0))
	var junction = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
	var trunk_mid = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 0, 0))
	var sink_a = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
	var sink_b = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 3, 0))
	var incoming_a = sim.graph.add_edge(
		gen_a.node_id,
		junction.node_id,
		_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
	).edge_id
	var incoming_b = sim.graph.add_edge(
		gen_b.node_id,
		junction.node_id,
		_path([
			Vector3i(0, 3, 0), Vector3i(1, 3, 0), Vector3i(2, 3, 0),
			Vector3i(2, 2, 0), Vector3i(2, 1, 0), Vector3i(2, 0, 0),
		]),
	).edge_id
	var trunk = sim.graph.add_edge(
		junction.node_id,
		trunk_mid.node_id,
		_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
	).edge_id
	sim.graph.add_edge(
		trunk_mid.node_id,
		sink_a.node_id,
		_path([Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0)]),
	)
	sim.graph.add_edge(
		trunk_mid.node_id,
		sink_b.node_id,
		_path([
			Vector3i(4, 0, 0), Vector3i(4, 1, 0), Vector3i(4, 2, 0), Vector3i(4, 3, 0),
			Vector3i(5, 3, 0), Vector3i(6, 3, 0),
		]),
	)
	sim.generators.register_generator(gen_a.node_id, [1], true, 2)
	sim.generators.register_generator(gen_b.node_id, EnergyTier.all_tiers(), true, 2)
	sim.generator_system.on_generator_registered(gen_a.node_id, 2)
	sim.generator_system.on_generator_registered(gen_b.node_id, 2)
	return {
		"sim": sim,
		"trunk_edge_id": trunk,
		"incoming_a": incoming_a,
		"incoming_b": incoming_b,
		"sink_a_id": sink_a.node_id,
		"sink_b_id": sink_b.node_id,
	}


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


func _path(cells: Array) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for cell in cells:
		out.append(cell)
	return out


func _tick_packet(sim) -> void:
	sim.packet_system.advance(FIXED_STEP)


func _reserve(sim, sink_id: int, tier: int = 1) -> int:
	var request_id := _make_request(sim, sink_id, tier)
	_tick_no_packets(sim, 0.5)
	return request_id


func _make_request(sim, sink_id: int, tier: int = 1) -> int:
	sim.sinks.register_sink(sink_id, tier, 0.1)
	sim.sinks.advance(0.2)
	return sim.sinks.get_active_request_id(sink_id)


func _tick_no_packets(sim, seconds: float) -> void:
	sim.sinks.advance(seconds)
	sim.dispatcher.advance(seconds)
	sim.generator_system.advance(seconds)


func _produce_ready(sim, request_id: int) -> void:
	var job = sim.generator_system.get_job_for_request(request_id)
	if job == null:
		return
	_tick_no_packets(sim, ProductionTimingConfig.duration_for_tier(job.get_required_energy_tier()) + 0.1)


func _release(sim, request_id: int) -> void:
	_produce_ready(sim, request_id)
	_tick_packet(sim)


func _packet_on_edge(sim, request_id: int, edge_id: int) -> bool:
	var packet = sim.packet_system.get_packet_for_request(request_id)
	return packet != null and packet.get_current_edge_id() == edge_id


func _count_on_edge(sim, edge_id: int) -> int:
	var occ = sim.packet_system.get_edge_occupancy(edge_id)
	if occ == null:
		return 0
	return occ.packet_ids.size()


func _grant_sequence(sim, trunk_id: int, steps: int) -> Array[int]:
	var sequence: Array[int] = []
	for _i in range(steps):
		var state_before: Dictionary = sim.packet_system.get_merge_debug_state(trunk_id)
		var grants_before: int = int(state_before.get("cumulative_grants", 0))
		_tick_packet(sim)
		var state_after: Dictionary = sim.packet_system.get_merge_debug_state(trunk_id)
		var grants_after: int = int(state_after.get("cumulative_grants", 0))
		if grants_after > grants_before:
			sequence.append(int(state_after.get("last_granted_incoming_edge_id", -1)))
	return sequence


func _mirror_release(sim_a, sim_b, fixture: Dictionary) -> void:
	var req_a := _reserve(sim_a, fixture.sink_a_id, 1)
	var req_b := _reserve(sim_b, fixture.sink_b_id, 2)
	_produce_ready(sim_a, req_a)
	_produce_ready(sim_b, req_b)
	_tick_packet(sim_a)
	_tick_packet(sim_b)
