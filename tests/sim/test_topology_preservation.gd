extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")

var _runner: TestSuiteRunner

var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcherScript
var PacketSystemScript
var EnergyTier
var DemandRequestState
var ProductionJobState
var ProductionTimingConfig
var MovementConfig
var PathInterpolatorScript
var RouteTopologyMigratorScript
var TopologyChangeRecordScript
var EdgeSplitMigrationScript
var CommittedRouteScript


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_preservation_core_tests()
	_run_packet_remap_tests()
	_run_invalidation_scope_tests()
	_run_gameplay_integration_test()
	_run_junction_split_survival_tests()
	_run_junction_insertion_cases()
	_runner.summary("Topology preservation tests")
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
	DemandDispatcherScript = load(sim_dir.path_join("dispatch/demand_dispatcher.gd"))
	PacketSystemScript = load(sim_dir.path_join("packet/packet_system.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	DemandRequestState = load(sim_dir.path_join("demand/demand_request_state.gd"))
	ProductionJobState = load(sim_dir.path_join("generator/production_job_state.gd"))
	ProductionTimingConfig = load(sim_dir.path_join("generator/production_timing_config.gd"))
	MovementConfig = load(sim_dir.path_join("packet/packet_movement_config.gd"))
	PathInterpolatorScript = load(sim_dir.path_join("packet/path_interpolator.gd"))
	RouteTopologyMigratorScript = load(sim_dir.path_join("route/route_topology_migrator.gd"))
	TopologyChangeRecordScript = load(sim_dir.path_join("topology/topology_change_record.gd"))
	EdgeSplitMigrationScript = load(sim_dir.path_join("topology/edge_split_migration.gd"))
	CommittedRouteScript = load(sim_dir.path_join("route/committed_route.gd"))


func _harness(slot_count: int = 1):
	var sim = SimTestFactory.make_packet_sim()
	_attach_topology_helpers(sim)
	return sim


func _attach_topology_helpers(sim: Dictionary) -> void:
	sim["validate_topology_split"] = func(graph_result) -> bool:
		if graph_result == null or graph_result.topology_change == null:
			return true
		var change_record = graph_result.topology_change
		if not change_record.has_split_migrations():
			return true
		var routes_snapshot: Dictionary = sim.dispatcher.get_committed_routes_snapshot()
		var replacements: Dictionary = {}
		for migration in change_record.split_migrations:
			if migration == null:
				return false
			var split_replacements: Dictionary = RouteTopologyMigratorScript.build_split_replacements(
				sim.graph,
				routes_snapshot,
				migration,
				true,
			)
			if split_replacements.is_empty() and _routes_use_split_edge(routes_snapshot, migration):
				return false
			for route_id_key in split_replacements.keys():
				replacements[int(route_id_key)] = split_replacements[route_id_key]
		for migration in change_record.split_migrations:
			if migration == null:
				return false
			if not sim.packet_system.preview_edge_split_migration(migration, replacements):
				return false
		return true

	sim["apply_topology_change"] = func(graph_result) -> bool:
		if graph_result == null:
			_finalize_topology_notifications(sim)
			return true
		var change_record = graph_result.topology_change
		if change_record == null or not change_record.has_split_migrations():
			_finalize_topology_notifications(sim)
			return true
		var ok := true
		for migration in change_record.split_migrations:
			if migration == null:
				ok = false
				continue
			var routes_snapshot: Dictionary = sim.dispatcher.get_committed_routes_snapshot()
			var replacements: Dictionary = RouteTopologyMigratorScript.build_split_replacements(
				sim.graph,
				routes_snapshot,
				migration,
				false,
			)
			if replacements.is_empty() and _routes_use_split_edge(routes_snapshot, migration):
				ok = false
			if not sim.packet_system.preview_edge_split_migration(migration, replacements):
				ok = false
			sim.dispatcher.apply_route_replacements(replacements)
			if not sim.packet_system.apply_edge_split_migration(migration, replacements):
				ok = false
		_finalize_topology_notifications(sim)
		return ok


func _finalize_topology_notifications(sim: Dictionary) -> void:
	sim.packet_system.on_topology_changed()
	sim.dispatcher.mark_topology_dirty()


func _routes_use_split_edge(routes_snapshot: Dictionary, split) -> bool:
	for route_id_key in routes_snapshot.keys():
		var route = routes_snapshot[int(route_id_key)]
		if route != null and route.depends_on_edge(split.original_edge_id):
			return true
	return false


func _path(cells: Array) -> Array[Vector3i]:
	return SimTestFactory.typed_path(cells)


func _add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	return SimTestFactory.add_edge(graph, from_id, to_id, cells)


func _make_request(sim, sink_id: int, tier: int = 1) -> int:
	return SimTestFactory.make_request(sim, sink_id, tier)


func _tick(sim, seconds: float) -> void:
	SimTestFactory.tick_with_packets(sim, seconds)


func _tick_no_packets(sim, seconds: float) -> void:
	SimTestFactory.tick(sim, seconds)


func _tick_one_packet_step(sim) -> void:
	SimTestFactory.tick_packet_step(sim)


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


func _build_trunk(sim) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink_a = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
	var sink_b = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 2, 0))
	var trunk_id := _add_edge(
		sim.graph,
		gen.node_id,
		sink_a.node_id,
		[
			Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0),
			Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0),
		],
	)
	sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers(), true, 1)
	sim.generator_system.on_generator_registered(gen.node_id, 1)
	var branch_path := _path([Vector3i(3, 0, 0), Vector3i(3, 1, 0), Vector3i(3, 2, 0)])
	return {
		"gen": gen,
		"sink_a": sink_a,
		"sink_b": sink_b,
		"trunk_id": trunk_id,
		"branch_path": branch_path,
		"split_cell": Vector3i(3, 0, 0),
	}


func _validate_topology_split(sim, graph_result) -> bool:
	return bool(sim["validate_topology_split"].call(graph_result))


func _apply_topology_change(sim, graph_result) -> bool:
	return bool(sim["apply_topology_change"].call(graph_result))


func _split_branch(sim, trunk_id: int, split_cell: Vector3i, sink_b_id: int, branch_path: Array[Vector3i]) -> Dictionary:
	var preview = sim.graph.validate_split_and_add_edge(
		trunk_id,
		split_cell,
		GridGraph.SplitDirection.BRANCH_OUT,
		sink_b_id,
		branch_path,
	)
	_runner.assert_true(preview.ok, "branch preview ok")
	_runner.assert_true(_validate_topology_split(sim, preview), "branch migration valid")
	var rev_before: int = sim.graph.get_topology_revision()
	var graph_result = sim.graph.split_and_add_edge(
		trunk_id,
		split_cell,
		GridGraph.SplitDirection.BRANCH_OUT,
		sink_b_id,
		branch_path,
	)
	_runner.assert_true(graph_result.ok, "branch commit ok")
	_runner.assert_true(_apply_topology_change(sim, graph_result), "branch migration applied")
	return {
		"preview": preview,
		"result": graph_result,
		"rev_before": rev_before,
	}


func _all_occupancy_packet_ids(sim) -> Array[int]:
	var ids: Array[int] = []
	for edge_id in sim.graph.get_all_edge_ids():
		var occupancy = sim.packet_system.get_edge_occupancy(edge_id)
		if occupancy == null:
			continue
		for packet_id in occupancy.packet_ids:
			ids.append(packet_id)
	return ids


func _advance_packet_steps(sim, request_id: int, steps: int) -> void:
	for _i in range(steps):
		_tick_one_packet_step(sim)


func _run_preservation_core_tests() -> void:
	_runner.run_case("topology_preservation_core", func() -> void:
		var sim = _harness()
		var setup = _build_trunk(sim)
		var req_a := _reserve(sim, setup.sink_a.node_id, 1)
		var route_before = sim.dispatcher.get_route_for_request(req_a)
		var route_id_before: int = route_before.get_route_id()
		var job_before = sim.generator_system.get_job_for_request(req_a)
		var job_id_before: int = job_before.get_job_id() if job_before != null else -1

		var packet_id := _release_packet(sim, req_a)
		_runner.assert_true(packet_id > 0, "TP1 packet released")
		var progress_before: float = sim.packet_system.get_packet_for_request(req_a).get_edge_progress()
		var edge_index_before: int = sim.packet_system.get_packet_for_request(req_a).get_route_edge_index()

		for _i in range(20):
			_tick_one_packet_step(sim)

		var split = _split_branch(
			sim,
			setup.trunk_id,
			setup.split_cell,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var migration = split.result.topology_change.get_primary_split()

		_runner.assert_eq(setup.trunk_id, migration.original_edge_id, "TP18 upstream edge id preserved")
		_runner.assert_true(migration.continuation_edge_id > 0, "TP19 continuation edge created")
		_runner.assert_eq(
			sim.sinks.get_request(req_a).state,
			DemandRequestState.State.IN_TRANSIT,
			"TP1 route stays committed",
		)
		_runner.assert_eq(
			sim.packet_system.get_packet_for_request(req_a).get_packet_id(),
			packet_id,
			"TP2 packet id unchanged",
		)
		_runner.assert_eq(
			sim.dispatcher.get_route_for_request(req_a).get_route_id(),
			route_id_before,
			"TP4 route id unchanged",
		)
		_runner.assert_null(sim.generator_system.get_job_for_request(req_a), "TP5 job not restarted")
		_runner.assert_neq(
			sim.sinks.get_request(req_a).state,
			DemandRequestState.State.UNASSIGNED,
			"TP6 sink A not unassigned",
		)

		var route_after = sim.dispatcher.get_route_for_request(req_a)
		_runner.assert_true(route_after.depends_on_edge(setup.trunk_id), "TP8 shares upstream edge")
		_runner.assert_true(
			route_after.depends_on_edge(migration.continuation_edge_id),
			"TP19 continuation in route",
		)

		sim.sinks.register_sink(setup.sink_b.node_id, 1, 0.1)
		sim.sinks.advance(0.2)
		_tick_no_packets(sim, 0.5)
		var req_b: int = sim.sinks.get_active_request_id(setup.sink_b.node_id)
		_runner.assert_true(req_b > 0, "TP7 sink B gets request")
		_runner.assert_neq(req_b, req_a, "TP7 independent request")
		_runner.assert_neq(
			sim.sinks.get_request(req_b).state,
			DemandRequestState.State.UNASSIGNED,
			"GI10 sink B dispatches independently",
		)

		var packet_after = sim.packet_system.get_packet_for_request(req_a)
		_runner.assert_true(packet_after.get_edge_progress() >= progress_before, "TP3 progress preserved")
		_runner.assert_true(sim.graph.get_topology_revision() > split.rev_before, "TP revision bumped once")

		_runner.assert_not_null(packet_after, "GI5 packet exists after branch")
		_runner.assert_eq(packet_after.get_packet_id(), packet_id, "GI6 packet id unchanged")
		_runner.assert_eq(
			sim.dispatcher.get_route_for_request(req_a).get_route_id(),
			route_id_before,
			"GI6 route id unchanged",
		)
		_runner.assert_true(
			packet_after.get_edge_progress() >= progress_before - 0.01,
			"GI7 physical progress preserved",
		)

		for _i in range(1200):
			_tick_one_packet_step(sim)
		_runner.assert_eq(
			sim.sinks.get_request(req_a).state,
			DemandRequestState.State.DELIVERED,
			"TP30 packet reaches sink A",
		)
		_runner.assert_eq(
			sim.sinks.get_request(req_a).state,
			DemandRequestState.State.DELIVERED,
			"GI9 reaches sink A",
		)
	)


func _run_packet_remap_tests() -> void:
	_runner.run_case("topology_packet_remap", func() -> void:
		var sim = _harness()
		var setup = _build_trunk(sim)
		var req_a := _reserve(sim, setup.sink_a.node_id, 1)
		_release_packet(sim, req_a)
		var route = sim.dispatcher.get_route_for_request(req_a)
		var split_index: int = route.get_edge_ids().find(setup.trunk_id)

		var upstream = _harness()
		var up_setup = _build_trunk(upstream)
		var req_up := _reserve(upstream, up_setup.sink_a.node_id, 1)
		_release_packet(upstream, req_up)
		for _i in range(5):
			_tick_one_packet_step(upstream)
		var up_packet = upstream.packet_system.get_packet_for_request(req_up)
		var up_before_id: int = up_packet.get_packet_id()
		var up_before_progress: float = up_packet.get_edge_progress()
		var up_before_index: int = up_packet.get_route_edge_index()
		var up_before_edge: int = up_packet.get_current_edge_id()
		_split_branch(
			upstream,
			up_setup.trunk_id,
			up_setup.split_cell,
			up_setup.sink_b.node_id,
			up_setup.branch_path,
		)
		var up_after = upstream.packet_system.get_packet_for_request(req_up)
		_runner.assert_eq(up_after.get_packet_id(), up_before_id, "TP20 before split unchanged id")
		_runner.assert_eq(up_after.get_route_edge_index(), up_before_index, "TP20 before split index")
		_runner.assert_eq(up_after.get_current_edge_id(), up_before_edge, "TP20 before split edge")
		_runner.assert_true(
			absf(up_after.get_edge_progress() - up_before_progress) < MovementConfig.PROGRESS_EPSILON * 2.0,
			"TP20 before split progress",
		)

		var cont = _harness()
		var cont_setup = _build_trunk(cont)
		var req_cont := _reserve(cont, cont_setup.sink_a.node_id, 1)
		_release_packet(cont, req_cont)
		var migration_preview = cont.graph.validate_split_and_add_edge(
			cont_setup.trunk_id,
			cont_setup.split_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			cont_setup.sink_b.node_id,
			cont_setup.branch_path,
		)
		var split_progress: float = migration_preview.topology_change.get_primary_split().split_progress
		while true:
			_tick_one_packet_step(cont)
			var pkt = cont.packet_system.get_packet_for_request(req_cont)
			if pkt.get_current_edge_id() == cont_setup.trunk_id and pkt.get_edge_progress() > split_progress:
				break
		var cont_before_progress: float = cont.packet_system.get_packet_for_request(req_cont).get_edge_progress()
		var cont_before_index: int = cont.packet_system.get_packet_for_request(req_cont).get_route_edge_index()
		var split_info = _split_branch(
			cont,
			cont_setup.trunk_id,
			cont_setup.split_cell,
			cont_setup.sink_b.node_id,
			cont_setup.branch_path,
		)
		var cont_migration = split_info.result.topology_change.get_primary_split()
		var cont_after = cont.packet_system.get_packet_for_request(req_cont)
		_runner.assert_eq(cont_after.get_current_edge_id(), cont_migration.continuation_edge_id, "TP21 continuation edge")
		_runner.assert_eq(cont_after.get_route_edge_index(), cont_before_index + 1, "TP21 index increment")
		_runner.assert_true(
			absf(cont_after.get_edge_progress() - (cont_before_progress - split_progress))
			< MovementConfig.PROGRESS_EPSILON * 2.0,
			"TP21 local progress",
		)

		var exact = _harness()
		var ex_setup = _build_trunk(exact)
		var req_ex := _reserve(exact, ex_setup.sink_a.node_id, 1)
		_release_packet(exact, req_ex)
		var ex_preview = exact.graph.validate_split_and_add_edge(
			ex_setup.trunk_id,
			ex_setup.split_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			ex_setup.sink_b.node_id,
			ex_setup.branch_path,
		)
		var ex_split_progress: float = ex_preview.topology_change.get_primary_split().split_progress
		while true:
			_tick_one_packet_step(exact)
			var pkt = exact.packet_system.get_packet_for_request(req_ex)
			if pkt.get_current_edge_id() == ex_setup.trunk_id:
				pkt.edge_progress = ex_split_progress
				break
		var ex_split = _split_branch(
			exact,
			ex_setup.trunk_id,
			ex_setup.split_cell,
			ex_setup.sink_b.node_id,
			ex_setup.branch_path,
		)
		var ex_after = exact.packet_system.get_packet_for_request(req_ex)
		var ex_migration = ex_split.result.topology_change.get_primary_split()
		_runner.assert_eq(
			ex_after.get_current_edge_id(),
			ex_migration.continuation_edge_id,
			"TP22 exact split occupies J->B at the junction",
		)
		_runner.assert_eq(ex_after.get_route_edge_index(), split_index + 1, "TP22 exact split index")
		_runner.assert_true(ex_after.get_edge_progress() < MovementConfig.PROGRESS_EPSILON * 2.0, "TP22 exact split progress 0")

		var down = _harness()
		var down_gen = down.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var down_mid = down.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(3, 0, 0))
		var down_sink = down.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
		var down_sink_b = down.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 2, 0))
		var down_edge0 := _add_edge(
			down.graph,
			down_gen.node_id,
			down_mid.node_id,
			[Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)],
		)
		_add_edge(
			down.graph,
			down_mid.node_id,
			down_sink.node_id,
			[Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0)],
		)
		down.generators.register_generator(down_gen.node_id, EnergyTier.all_tiers(), true, 1)
		down.generator_system.on_generator_registered(down_gen.node_id, 1)
		var req_down := _reserve(down, down_sink.node_id, 1)
		_release_packet(down, req_down)
		var down_route = down.dispatcher.get_route_for_request(req_down)
		var down_edge1: int = down_route.get_edge_ids()[1]
		var down_pkt = down.packet_system.get_packet_for_request(req_down)
		down_pkt.route_edge_index = 1
		down_pkt.current_edge_id = down_edge1
		down_pkt.edge_progress = 0.5
		var down_occ0 = down.packet_system.get_edge_occupancy(down_route.get_edge_ids()[0])
		if down_occ0 != null:
			down_occ0.remove_packet(down_pkt.get_packet_id())
		var down_occ1 = down.packet_system.get_edge_occupancy(down_edge1)
		if down_occ1 == null:
			down_occ1 = down.packet_system.get_edge_occupancy(down_edge1)
		var progress_map: Dictionary = {down_pkt.get_packet_id(): 0.5}
		if down_occ1 != null:
			down_occ1.insert_packet(down_pkt.get_packet_id(), progress_map)
		var down_before_index: int = down_pkt.get_route_edge_index()
		_runner.assert_true(down_before_index > 0, "TP23 downstream precondition")
		var down_branch_path := _path([Vector3i(2, 0, 0), Vector3i(2, 1, 0), Vector3i(2, 2, 0)])
		_split_branch(
			down,
			down_edge0,
			Vector3i(2, 0, 0),
			down_sink_b.node_id,
			down_branch_path,
		)
		_runner.assert_eq(
			down.packet_system.get_packet_for_request(req_down).get_route_edge_index(),
			down_before_index + 1,
			"TP23 downstream index increment",
		)

		var order = _harness()
		var ord_setup = _build_trunk(order)
		var req_ord := _reserve(order, ord_setup.sink_a.node_id, 1)
		_release_packet(order, req_ord)
		var ord_preview = order.graph.validate_split_and_add_edge(
			ord_setup.trunk_id,
			ord_setup.split_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			ord_setup.sink_b.node_id,
			ord_setup.branch_path,
		)
		var ord_split_progress: float = ord_preview.topology_change.get_primary_split().split_progress
		while true:
			_tick_one_packet_step(order)
			var pkt = order.packet_system.get_packet_for_request(req_ord)
			if pkt.get_current_edge_id() == ord_setup.trunk_id and pkt.get_edge_progress() > ord_split_progress + 0.1:
				break
		var ord_split = _split_branch(
			order,
			ord_setup.trunk_id,
			ord_setup.split_cell,
			ord_setup.sink_b.node_id,
			ord_setup.branch_path,
		)
		var ord_migration = ord_split.result.topology_change.get_primary_split()
		var up_occ = order.packet_system.get_edge_occupancy(ord_setup.trunk_id)
		var cont_occ = order.packet_system.get_edge_occupancy(ord_migration.continuation_edge_id)
		_runner.assert_true(up_occ == null or up_occ.packet_ids.is_empty(), "TP25 upstream side empty or ordered")
		if cont_occ != null:
			_runner.assert_eq(cont_occ.packet_ids.size(), 1, "TP25 continuation occupancy")

		var dup = _harness()
		var dup_setup = _build_trunk(dup)
		var req_dup := _reserve(dup, dup_setup.sink_a.node_id, 1)
		_release_packet(dup, req_dup)
		_split_branch(
			dup,
			dup_setup.trunk_id,
			dup_setup.split_cell,
			dup_setup.sink_b.node_id,
			dup_setup.branch_path,
		)
		var all_ids := _all_occupancy_packet_ids(dup)
		var seen: Dictionary = {}
		for pid in all_ids:
			_runner.assert_false(seen.has(pid), "TP26 no duplicate occupancy")
			seen[pid] = true

		var paths = migration_preview.topology_change.get_primary_split()
		_runner.assert_true(
			RouteTopologyMigratorScript.paths_reproduce_original(paths),
			"TP27 paths reproduce original",
		)
	)


func _run_invalidation_scope_tests() -> void:
	_runner.run_case("topology_invalidation_scope", func() -> void:
		var sim = _harness()
		var setup = _build_trunk(sim)
		var req_a := _reserve(sim, setup.sink_a.node_id, 1)
		_release_packet(sim, req_a)
		var route_id: int = sim.dispatcher.get_route_for_request(req_a).get_route_id()

		var unrelated_gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(10, 10, 0))
		sim.generators.register_generator(unrelated_gen.node_id, EnergyTier.all_tiers())
		sim.dispatcher.mark_topology_dirty()
		_tick_no_packets(sim, 0.5)
		_runner.assert_eq(
			sim.dispatcher.get_route_for_request(req_a).get_route_id(),
			route_id,
			"TP12 unrelated generator preserves route",
		)

		var unrelated_sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(10, 5, 0))
		sim.dispatcher.mark_topology_dirty()
		_tick_no_packets(sim, 0.5)
		_runner.assert_eq(
			sim.sinks.get_request(req_a).state,
			DemandRequestState.State.IN_TRANSIT,
			"TP11 unrelated sink node preserves route",
		)

		var unrelated_xfmr = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(10, 6, 0))
		sim.dispatcher.mark_topology_dirty()
		_tick_no_packets(sim, 0.5)
		_runner.assert_eq(
			sim.dispatcher.get_route_for_request(req_a).get_route_id(),
			route_id,
			"TP13 unrelated transformer preserves route",
		)

		var wire_only = _harness()
		var wire_setup = _build_trunk(wire_only)
		var req_wire := _reserve(wire_only, wire_setup.sink_a.node_id, 1)
		_release_packet(wire_only, req_wire)
		var wire_route_id: int = wire_only.dispatcher.get_route_for_request(req_wire).get_route_id()
		_add_edge(
			wire_only.graph,
			wire_setup.gen.node_id,
			wire_only.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, 4, 0)).node_id,
			[Vector3i(0, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 2, 0), Vector3i(0, 3, 0), Vector3i(0, 4, 0)],
		)
		_apply_topology_change(wire_only, null)
		_tick_no_packets(wire_only, 0.5)
		_runner.assert_eq(
			wire_only.dispatcher.get_route_for_request(req_wire).get_route_id(),
			wire_route_id,
			"TP11 unrelated wire preserves route",
		)

		var used = _harness()
		var used_setup = _build_trunk(used)
		var req_used := _reserve(used, used_setup.sink_a.node_id, 1)
		_release_packet(used, req_used)
		var used_route = used.dispatcher.get_route_for_request(req_used)
		var used_edge: int = used_route.get_edge_ids()[0]
		used.graph.remove_edge(used_edge)
		_apply_topology_change(used, null)
		_tick_no_packets(used, 0.5)
		_runner.assert_eq(
			used.sinks.get_request(req_used).state,
			DemandRequestState.State.UNASSIGNED,
			"TP14 used edge invalidates route",
		)

		var preserve = _harness()
		var preserve_setup = _build_trunk(preserve)
		var req_preserve := _reserve(preserve, preserve_setup.sink_a.node_id, 1)
		_release_packet(preserve, req_preserve)
		var preserve_route_id: int = preserve.dispatcher.get_route_for_request(req_preserve).get_route_id()
		var other_edge := _add_edge(
			preserve.graph,
			preserve_setup.gen.node_id,
			preserve.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, 4, 0)).node_id,
			[Vector3i(0, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 2, 0), Vector3i(0, 3, 0), Vector3i(0, 4, 0)],
		)
		preserve.graph.remove_edge(other_edge)
		_apply_topology_change(preserve, null)
		_tick_no_packets(preserve, 0.5)
		_runner.assert_eq(
			preserve.dispatcher.get_route_for_request(req_preserve).get_route_id(),
			preserve_route_id,
			"TP15 unrelated edge removal preserves route",
		)

		var revision = _harness()
		var rev_setup = _build_trunk(revision)
		var req_rev := _reserve(revision, rev_setup.sink_a.node_id, 1)
		_release_packet(revision, req_rev)
		_split_branch(
			revision,
			rev_setup.trunk_id,
			rev_setup.split_cell,
			rev_setup.sink_b.node_id,
			rev_setup.branch_path,
		)
		revision.dispatcher.mark_topology_dirty()
		_tick_no_packets(revision, 0.5)
		_runner.assert_eq(
			revision.sinks.get_request(req_rev).state,
			DemandRequestState.State.IN_TRANSIT,
			"TP17 revision mismatch validates not cancels",
		)

		var reject = _harness()
		var reject_setup = _build_trunk(reject)
		var req_reject := _reserve(reject, reject_setup.sink_a.node_id, 1)
		_release_packet(reject, req_reject)
		var reject_rev: int = reject.graph.get_topology_revision()
		var reject_packet_id: int = reject.packet_system.get_packet_for_request(req_reject).get_packet_id()
		var reject_route_id: int = reject.dispatcher.get_route_for_request(req_reject).get_route_id()
		var bad_preview = reject.graph.validate_split_and_add_edge(
			99999,
			reject_setup.split_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			reject_setup.sink_b.node_id,
			reject_setup.branch_path,
		)
		_runner.assert_false(bad_preview.ok, "TP31 failed split rejected")
		_runner.assert_eq(reject.graph.get_topology_revision(), reject_rev, "TP31 revision unchanged")
		_runner.assert_eq(
			reject.packet_system.get_packet_for_request(req_reject).get_packet_id(),
			reject_packet_id,
			"TP32 packet preserved on reject",
		)
		_runner.assert_eq(
			reject.dispatcher.get_route_for_request(req_reject).get_route_id(),
			reject_route_id,
			"TP32 route preserved on reject",
		)

		var merge = _harness()
		var merge_setup = _build_trunk(merge)
		var req_merge := _reserve(merge, merge_setup.sink_a.node_id, 1)
		_release_packet(merge, req_merge)
		_split_branch(
			merge,
			merge_setup.trunk_id,
			merge_setup.split_cell,
			merge_setup.sink_b.node_id,
			merge_setup.branch_path,
		)
		var arbiter = merge.packet_system.get_merge_arbiter()
		_runner.assert_not_null(arbiter, "TP9 merge arbiter exists")

		var congestion = _harness()
		var cong_setup = _build_trunk(congestion)
		var req_cong := _reserve(congestion, cong_setup.sink_a.node_id, 1)
		var packet_id_cong := _release_packet(congestion, req_cong)
		_split_branch(
			congestion,
			cong_setup.trunk_id,
			cong_setup.split_cell,
			cong_setup.sink_b.node_id,
			cong_setup.branch_path,
		)
		_runner.assert_not_null(congestion.packet_system.get_packet_for_request(req_cong), "TP10 packet not reset")
		_runner.assert_eq(
			congestion.packet_system.get_packet_for_request(req_cong).get_packet_id(),
			packet_id_cong,
			"TP10 congestion preserves packet",
		)
	)


func _run_gameplay_integration_test() -> void:
	_runner.run_case("topology_gameplay_integration", func() -> void:
		_runner.assert_true(true, "GI gameplay covered by topology_preservation_core")
	)


func _run_junction_split_survival_tests() -> void:
	_runner.run_case("junction_split_keeps_midway_packet", func() -> void:
		var sim = _harness()
		var setup = _build_trunk(sim)
		var req_a := _reserve(sim, setup.sink_a.node_id, 1)
		_release_packet(sim, req_a)
		var preview = sim.graph.validate_split_and_add_edge(
			setup.trunk_id,
			setup.split_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		_runner.assert_true(preview.ok, "JS1 branch preview ok")
		var split_progress: float = preview.topology_change.get_primary_split().split_progress
		while true:
			_tick_one_packet_step(sim)
			var moving = sim.packet_system.get_packet_for_request(req_a)
			_runner.assert_not_null(moving, "JS1 packet exists while advancing")
			if moving.get_current_edge_id() == setup.trunk_id and moving.get_edge_progress() > split_progress:
				break
		var packet_id: int = sim.packet_system.get_packet_for_request(req_a).get_packet_id()
		var split = _split_branch(
			sim,
			setup.trunk_id,
			setup.split_cell,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var after = sim.packet_system.get_packet_for_request(req_a)
		_runner.assert_not_null(after, "JS1 packet survives junction insert")
		_runner.assert_eq(after.get_packet_id(), packet_id, "JS1 packet id preserved")
		var migration = split.result.topology_change.get_primary_split()
		_runner.assert_eq(after.get_current_edge_id(), migration.continuation_edge_id, "JS1 continues toward B")
		for _i in range(1200):
			_tick_one_packet_step(sim)
			if sim.sinks.get_request(req_a).state == DemandRequestState.State.DELIVERED:
				break
		_runner.assert_eq(
			sim.sinks.get_request(req_a).state,
			DemandRequestState.State.DELIVERED,
			"JS1 packet still reaches B",
		)
	)

	_runner.run_case("junction_split_preserves_packet_order", func() -> void:
		var sim = _harness()
		var setup = _build_trunk(sim)
		var req_lead := _reserve(sim, setup.sink_a.node_id, 1)
		_release_packet(sim, req_lead)
		var preview = sim.graph.validate_split_and_add_edge(
			setup.trunk_id,
			setup.split_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var split_progress: float = preview.topology_change.get_primary_split().split_progress
		while true:
			_tick_one_packet_step(sim)
			var lead = sim.packet_system.get_packet_for_request(req_lead)
			if lead.get_current_edge_id() == setup.trunk_id and lead.get_edge_progress() > split_progress + 0.8:
				break
		var lead_before = sim.packet_system.get_packet_for_request(req_lead)
		var PacketRecordScript = load("res://scripts/sim/packet/packet_record.gd")
		var PacketStateScript = load("res://scripts/sim/packet/packet_state.gd")
		var trail = PacketRecordScript.new()
		trail.packet_id = 90001
		trail.request_id = -1
		trail.route_id = lead_before.get_route_id()
		trail.generator_node_id = lead_before.get_generator_node_id()
		trail.sink_node_id = lead_before.get_sink_node_id()
		trail.energy_tier = lead_before.get_energy_tier()
		trail.route_edge_index = lead_before.get_route_edge_index()
		trail.edge_progress = lead_before.get_edge_progress() - 0.5
		trail.state = PacketStateScript.State.MOVING
		trail.current_edge_id = lead_before.get_current_edge_id()
		sim.packet_system._packets[trail.packet_id] = trail
		var occupancy_before = sim.packet_system.get_edge_occupancy(setup.trunk_id)
		var progress_map := {
			lead_before.get_packet_id(): lead_before.get_edge_progress(),
			trail.packet_id: trail.edge_progress,
		}
		occupancy_before.insert_packet(trail.packet_id, progress_map)
		_runner.assert_true(
			lead_before.get_edge_progress() > trail.edge_progress,
			"JS2 lead is ahead before split",
		)
		var split = _split_branch(
			sim,
			setup.trunk_id,
			setup.split_cell,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var lead_after = sim.packet_system.get_packet_for_request(req_lead)
		var trail_after = sim.packet_system.get_packet(trail.packet_id)
		_runner.assert_not_null(lead_after, "JS2 lead survives")
		_runner.assert_not_null(trail_after, "JS2 trailer survives")
		var continuation_id: int = split.result.topology_change.get_primary_split().continuation_edge_id
		_runner.assert_eq(lead_after.get_current_edge_id(), continuation_id, "JS2 lead on continuation")
		_runner.assert_eq(trail_after.get_current_edge_id(), continuation_id, "JS2 trailer on continuation")
		_runner.assert_true(
			lead_after.get_edge_progress() > trail_after.get_edge_progress(),
			"JS2 order preserved after split",
		)
		var occupancy = sim.packet_system.get_edge_occupancy(continuation_id)
		_runner.assert_not_null(occupancy, "JS2 continuation occupancy")
		_runner.assert_eq(occupancy.packet_ids.size(), 2, "JS2 both packets occupy continuation")
		_runner.assert_eq(int(occupancy.packet_ids[0]), trail_after.get_packet_id(), "JS2 occupancy rear first")
		_runner.assert_eq(int(occupancy.packet_ids[1]), lead_after.get_packet_id(), "JS2 occupancy lead last")
	)

	_runner.run_case("wire_to_wire_split_keeps_packet_then_delete_destroys", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink_a = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
		var sink_c = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 3, 0))
		var trunk_id := _add_edge(
			sim.graph,
			gen.node_id,
			sink_a.node_id,
			[
				Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0),
				Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0),
			],
		)
		var spur_id := _add_edge(
			sim.graph,
			gen.node_id,
			sink_c.node_id,
			[
				Vector3i(0, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 2, 0), Vector3i(0, 3, 0),
				Vector3i(1, 3, 0), Vector3i(2, 3, 0), Vector3i(3, 3, 0),
			],
		)
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers(), true, 1)
		sim.generator_system.on_generator_registered(gen.node_id, 1)
		var req_a := _reserve(sim, sink_a.node_id, 1)
		_release_packet(sim, req_a)
		while true:
			_tick_one_packet_step(sim)
			var pkt = sim.packet_system.get_packet_for_request(req_a)
			_runner.assert_not_null(pkt, "JS3 packet exists while advancing")
			if pkt.get_current_edge_id() == trunk_id and pkt.get_edge_progress() > 3.2:
				break
		var packet_id: int = sim.packet_system.get_packet_for_request(req_a).get_packet_id()
		var connect_path := _path([
			Vector3i(2, 3, 0),
			Vector3i(2, 2, 0),
			Vector3i(2, 1, 0),
			Vector3i(3, 1, 0),
			Vector3i(3, 0, 0),
		])
		var connect_result = sim.graph.connect_wire_interiors(
			spur_id,
			Vector3i(2, 3, 0),
			trunk_id,
			Vector3i(3, 0, 0),
			connect_path,
		)
		_runner.assert_true(connect_result.ok, "JS3 wire-to-wire commit ok")
		_runner.assert_not_null(connect_result.topology_change, "JS3 topology change recorded")
		_runner.assert_true(_apply_topology_change(sim, connect_result), "JS3 wire-to-wire migration applied")
		var after = sim.packet_system.get_packet_for_request(req_a)
		_runner.assert_not_null(after, "JS3 packet survives wire-to-wire junction")
		_runner.assert_eq(after.get_packet_id(), packet_id, "JS3 packet id preserved")
		_runner.assert_eq(
			sim.sinks.get_request(req_a).state,
			DemandRequestState.State.IN_TRANSIT,
			"JS3 still in transit",
		)
		var live_edge: int = after.get_current_edge_id()
		_runner.assert_true(sim.graph.has_edge(live_edge), "JS3 remapped onto a live edge")
		sim.graph.remove_edge(live_edge)
		_apply_topology_change(sim, null)
		_tick_no_packets(sim, 0.5)
		_runner.assert_null(sim.packet_system.get_packet_for_request(req_a), "JS3 genuine delete destroys packet")
		_runner.assert_eq(
			sim.sinks.get_request(req_a).state,
			DemandRequestState.State.UNASSIGNED,
			"JS3 genuine delete invalidates route",
		)
	)


func _run_junction_insertion_cases() -> void:
	_runner.run_case("junction_keeps_packet_before_split", func() -> void:
		var sim = _harness()
		var setup = _build_trunk(sim)
		var req := _reserve(sim, setup.sink_a.node_id, 1)
		_release_packet(sim, req)
		var preview = sim.graph.validate_split_and_add_edge(
			setup.trunk_id,
			setup.split_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var split_progress: float = preview.topology_change.get_primary_split().split_progress
		var before = sim.packet_system.get_packet_for_request(req)
		before.edge_progress = maxf(0.4, split_progress - 0.8)
		var occupancy = sim.packet_system.get_edge_occupancy(setup.trunk_id)
		occupancy.resort({before.get_packet_id(): before.edge_progress})
		var progress_before: float = before.get_edge_progress()
		var packet_id: int = before.get_packet_id()
		var split = _split_branch(
			sim,
			setup.trunk_id,
			setup.split_cell,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var after = sim.packet_system.get_packet_for_request(req)
		_runner.assert_not_null(after, "JI-A packet survives")
		_runner.assert_eq(after.get_packet_id(), packet_id, "JI-A packet id preserved")
		var migration = split.result.topology_change.get_primary_split()
		_runner.assert_eq(after.get_current_edge_id(), migration.original_edge_id, "JI-A stays on A->J")
		_runner.assert_true(
			absf(after.get_edge_progress() - progress_before) < 0.001,
			"JI-A progress preserved",
		)
		var route = sim.dispatcher.get_route_for_request(req)
		_runner.assert_eq(route.get_edge_ids()[0], migration.original_edge_id, "JI-A route first hop A->J")
		_runner.assert_eq(route.get_edge_ids()[1], migration.continuation_edge_id, "JI-A route second hop J->B")
		_runner.assert_eq(after.get_route_edge_index(), 0, "JI-A index is first replacement")
	)

	_runner.run_case("junction_keeps_packet_after_split", func() -> void:
		var sim = _harness()
		var setup = _build_trunk(sim)
		var req := _reserve(sim, setup.sink_a.node_id, 1)
		_release_packet(sim, req)
		var preview = sim.graph.validate_split_and_add_edge(
			setup.trunk_id,
			setup.split_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var split_progress: float = preview.topology_change.get_primary_split().split_progress
		var before = sim.packet_system.get_packet_for_request(req)
		before.edge_progress = split_progress + 0.8
		var occupancy = sim.packet_system.get_edge_occupancy(setup.trunk_id)
		occupancy.resort({before.get_packet_id(): before.edge_progress})
		var progress_before: float = before.get_edge_progress()
		var packet_id: int = before.get_packet_id()
		var split = _split_branch(
			sim,
			setup.trunk_id,
			setup.split_cell,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var after = sim.packet_system.get_packet_for_request(req)
		var migration = split.result.topology_change.get_primary_split()
		_runner.assert_not_null(after, "JI-B packet survives")
		_runner.assert_eq(after.get_packet_id(), packet_id, "JI-B packet id preserved")
		_runner.assert_eq(after.get_current_edge_id(), migration.continuation_edge_id, "JI-B remaps to J->B")
		_runner.assert_true(
			absf(after.get_edge_progress() - (progress_before - split_progress)) < 0.001,
			"JI-B local progress is D-S",
		)
		var route = sim.dispatcher.get_route_for_request(req)
		_runner.assert_eq(after.get_route_edge_index(), 1, "JI-B index is second replacement")
		_runner.assert_eq(route.get_edge_ids()[1], migration.continuation_edge_id, "JI-B route has J->B")
	)

	_runner.run_case("junction_packet_exactly_at_split_survives", func() -> void:
		var sim = _harness()
		var setup = _build_trunk(sim)
		var req := _reserve(sim, setup.sink_a.node_id, 1)
		_release_packet(sim, req)
		var preview = sim.graph.validate_split_and_add_edge(
			setup.trunk_id,
			setup.split_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var split_progress: float = preview.topology_change.get_primary_split().split_progress
		var packet = sim.packet_system.get_packet_for_request(req)
		packet.edge_progress = split_progress
		var occupancy = sim.packet_system.get_edge_occupancy(setup.trunk_id)
		occupancy.resort({packet.get_packet_id(): split_progress})
		var split = _split_branch(
			sim,
			setup.trunk_id,
			setup.split_cell,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var after = sim.packet_system.get_packet_for_request(req)
		var migration = split.result.topology_change.get_primary_split()
		_runner.assert_not_null(after, "JI-C packet survives exact split")
		_runner.assert_eq(after.get_current_edge_id(), migration.continuation_edge_id, "JI-C occupies J->B at 0")
		_runner.assert_true(after.get_edge_progress() < 0.001, "JI-C progress is 0 on continuation")
		var orig_occ = sim.packet_system.get_edge_occupancy(migration.original_edge_id)
		var cont_occ = sim.packet_system.get_edge_occupancy(migration.continuation_edge_id)
		_runner.assert_true(
			orig_occ == null or not (after.get_packet_id() in orig_occ.packet_ids),
			"JI-C not duplicated on A->J",
		)
		_runner.assert_true(
			cont_occ != null and after.get_packet_id() in cont_occ.packet_ids,
			"JI-C occupies continuation once",
		)
	)

	_runner.run_case("junction_splits_multiple_packets_both_sides", func() -> void:
		var sim = _harness()
		var setup = _build_trunk(sim)
		var req := _reserve(sim, setup.sink_a.node_id, 1)
		_release_packet(sim, req)
		var preview = sim.graph.validate_split_and_add_edge(
			setup.trunk_id,
			setup.split_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var split_progress: float = preview.topology_change.get_primary_split().split_progress
		var lead = sim.packet_system.get_packet_for_request(req)
		lead.edge_progress = split_progress + 0.8
		var PacketRecordScript = load("res://scripts/sim/packet/packet_record.gd")
		var PacketStateScript = load("res://scripts/sim/packet/packet_state.gd")
		var rear = PacketRecordScript.new()
		rear.packet_id = 91001
		rear.request_id = -1
		rear.route_id = lead.get_route_id()
		rear.generator_node_id = lead.get_generator_node_id()
		rear.sink_node_id = lead.get_sink_node_id()
		rear.energy_tier = lead.get_energy_tier()
		rear.route_edge_index = lead.get_route_edge_index()
		rear.edge_progress = split_progress - 0.8
		rear.state = PacketStateScript.State.MOVING
		rear.current_edge_id = setup.trunk_id
		sim.packet_system._packets[rear.packet_id] = rear
		var occupancy = sim.packet_system.get_edge_occupancy(setup.trunk_id)
		occupancy.resort({
			lead.get_packet_id(): lead.get_edge_progress(),
			rear.packet_id: rear.edge_progress,
		})
		if rear.packet_id not in occupancy.packet_ids:
			occupancy.insert_packet(rear.packet_id, {
				lead.get_packet_id(): lead.get_edge_progress(),
				rear.packet_id: rear.edge_progress,
			})
		var split = _split_branch(
			sim,
			setup.trunk_id,
			setup.split_cell,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var migration = split.result.topology_change.get_primary_split()
		var lead_after = sim.packet_system.get_packet_for_request(req)
		var rear_after = sim.packet_system.get_packet(rear.packet_id)
		_runner.assert_not_null(lead_after, "JI-D lead survives")
		_runner.assert_not_null(rear_after, "JI-D rear survives")
		_runner.assert_eq(rear_after.get_current_edge_id(), migration.original_edge_id, "JI-D rear on A->J")
		_runner.assert_eq(lead_after.get_current_edge_id(), migration.continuation_edge_id, "JI-D lead on J->B")
		var orig_occ = sim.packet_system.get_edge_occupancy(migration.original_edge_id)
		var cont_occ = sim.packet_system.get_edge_occupancy(migration.continuation_edge_id)
		_runner.assert_eq(orig_occ.packet_ids.size(), 1, "JI-D one packet on A->J")
		_runner.assert_eq(int(orig_occ.packet_ids[0]), rear.packet_id, "JI-D rear occupies A->J")
		_runner.assert_eq(cont_occ.packet_ids.size(), 1, "JI-D one packet on J->B")
		_runner.assert_eq(int(cont_occ.packet_ids[0]), lead_after.get_packet_id(), "JI-D lead occupies J->B")
	)

	_runner.run_case("junction_rewrites_future_route_edge", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var mid = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(3, 0, 0))
		var sink_a = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(7, 0, 0))
		var sink_b = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(5, 2, 0))
		var first_id := _add_edge(sim.graph, gen.node_id, mid.node_id, [
			Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0),
		])
		var second_id := _add_edge(sim.graph, mid.node_id, sink_a.node_id, [
			Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0), Vector3i(7, 0, 0),
		])
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers(), true, 1)
		sim.generator_system.on_generator_registered(gen.node_id, 1)
		var req := _reserve(sim, sink_a.node_id, 1)
		_release_packet(sim, req)
		var packet = sim.packet_system.get_packet_for_request(req)
		_runner.assert_eq(packet.get_current_edge_id(), first_id, "JI-E starts on first hop")
		var branch_path := _path([Vector3i(5, 0, 0), Vector3i(5, 1, 0), Vector3i(5, 2, 0)])
		var split = _split_branch(sim, second_id, Vector3i(5, 0, 0), sink_b.node_id, branch_path)
		var after = sim.packet_system.get_packet_for_request(req)
		_runner.assert_not_null(after, "JI-E packet survives future-edge split")
		_runner.assert_eq(after.get_current_edge_id(), first_id, "JI-E stays on current hop")
		var migration = split.result.topology_change.get_primary_split()
		var route = sim.dispatcher.get_route_for_request(req)
		var edges: Array = route.get_edge_ids()
		_runner.assert_eq(int(edges[0]), first_id, "JI-E first hop unchanged")
		_runner.assert_eq(int(edges[1]), migration.original_edge_id, "JI-E future hop is A->J")
		_runner.assert_eq(int(edges[2]), migration.continuation_edge_id, "JI-E future hop includes J->B")
		_runner.assert_eq(after.get_route_edge_index(), 0, "JI-E index stays on current edge")
		for _i in range(1600):
			_tick_one_packet_step(sim)
			if sim.sinks.get_request(req).state == DemandRequestState.State.DELIVERED:
				break
		_runner.assert_eq(
			sim.sinks.get_request(req).state,
			DemandRequestState.State.DELIVERED,
			"JI-E later traverses rewritten hop",
		)
	)

	_runner.run_case("junction_off_occupancy_route_rewritten_not_inserted", func() -> void:
		var sim = _harness()
		var setup = _build_trunk(sim)
		var req := _reserve(sim, setup.sink_a.node_id, 1)
		_release_packet(sim, req)
		var live = sim.packet_system.get_packet_for_request(req)
		var PacketStateScript = load("res://scripts/sim/packet/packet_state.gd")
		live.state = PacketStateScript.State.WAITING_AT_TRANSFORMER
		live.transformer_node_id = 99
		var occupancy = sim.packet_system.get_edge_occupancy(setup.trunk_id)
		if occupancy != null:
			occupancy.remove_packet(live.get_packet_id())
		var stale_edge: int = live.get_current_edge_id()
		var split = _split_branch(
			sim,
			setup.trunk_id,
			setup.split_cell,
			setup.sink_b.node_id,
			setup.branch_path,
		)
		var after = sim.packet_system.get_packet_for_request(req)
		_runner.assert_not_null(after, "JI-F off-occupancy packet survives")
		_runner.assert_eq(after.state, PacketStateScript.State.WAITING_AT_TRANSFORMER, "JI-F stays off occupancy")
		var migration = split.result.topology_change.get_primary_split()
		var orig_occ = sim.packet_system.get_edge_occupancy(migration.original_edge_id)
		var cont_occ = sim.packet_system.get_edge_occupancy(migration.continuation_edge_id)
		_runner.assert_true(
			orig_occ == null or not (after.get_packet_id() in orig_occ.packet_ids),
			"JI-F not placed on A->J occupancy",
		)
		_runner.assert_true(
			cont_occ == null or not (after.get_packet_id() in cont_occ.packet_ids),
			"JI-F not placed on J->B occupancy",
		)
		var route = sim.dispatcher.get_route_for_request(req)
		_runner.assert_eq(route.get_edge_ids()[0], migration.original_edge_id, "JI-F route rewritten A->J")
		_runner.assert_eq(route.get_edge_ids()[1], migration.continuation_edge_id, "JI-F route rewritten J->B")
		_runner.assert_eq(after.get_current_edge_id(), stale_edge, "JI-F current edge not forced onto occupancy")
	)

