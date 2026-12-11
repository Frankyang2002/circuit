extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")
const PowerLineTimingConfig = preload("res://scripts/sim/power_line_timing_config.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeApplicationService = preload("res://scripts/upgrades/upgrade_application_service.gd")
const UpgradeInventory = preload("res://scripts/upgrades/upgrade_inventory.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const UpgradeModifiers = preload("res://scripts/upgrades/upgrade_modifiers.gd")
const UpgradeBalanceConfig = preload("res://scripts/upgrades/upgrade_balance_config.gd")
const PacketRecord = preload("res://scripts/sim/packet/packet_record.gd")
const PacketMovementConfig = preload("res://scripts/sim/packet/packet_movement_config.gd")
const GridGraphEdge = preload("res://scripts/sim/graph/grid_graph_edge.gd")
const GraphNodeKind = preload("res://scripts/sim/graph/graph_node_kind.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const DemandRequestState = preload("res://scripts/sim/demand/demand_request_state.gd")
const ProductionTimingConfig = preload("res://scripts/sim/generator/production_timing_config.gd")
const UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_modifier_tests()
	_run_power_line_processing_tests()
	_runner.summary("Infrastructure efficiency tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _approx(actual: float, expected: float, eps: float = 0.0001) -> bool:
	return absf(actual - expected) <= eps


func _run_modifier_tests() -> void:
	_runner.run_case("transformer_hop_duration_is_tier_independent", func() -> void:
		var base = UpgradeModifiers.new()
		base.configure(UpgradeState.new(), UpgradeBalanceConfig.new(), null)
		var green: float = base.get_transformer_processing_duration(1, 1)
		var cyan: float = base.get_transformer_processing_duration(3, 1)
		var red: float = base.get_transformer_processing_duration(5, 1)
		_runner.assert_true(_approx(green, cyan), "IE-T green and cyan hop durations match")
		_runner.assert_true(_approx(green, red), "IE-T red hop duration matches green")
		_runner.assert_true(_approx(green, TransformerTimingConfig.duration_for_input_tier(1)), "IE-T hop uses base duration")
		var hops: Array[int] = TransformerTimingConfig.hop_from_tiers(1, 5)
		_runner.assert_eq(hops.size(), 4, "IE-T green to red still four hops")
		_runner.assert_eq(hops[0], 1, "IE-T first hop is green")
		_runner.assert_eq(hops[1], 2, "IE-T second hop is blue")
		_runner.assert_eq(hops[2], 3, "IE-T third hop is cyan")
		_runner.assert_eq(hops[3], 4, "IE-T fourth hop is orange")
		_runner.assert_true(
			_approx(TransformerTimingConfig.duration_for_conversion(1, 5), green * 4.0),
			"IE-T green to red totals four equal hops",
		)
		_runner.assert_true(
			_approx(TransformerTimingConfig.duration_for_conversion(5, 1), green * 4.0),
			"IE-T red to green still four hops",
		)
	)

	_runner.run_case("infrastructure_efficiency_shortens_every_transformer_hop", func() -> void:
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var modifiers = UpgradeModifiers.new()
		var balance := UpgradeBalanceConfig.new()
		app.configure(registry, state, UpgradeInventory.new(), balance, modifiers, null)
		var base = UpgradeModifiers.new()
		base.configure(UpgradeState.new(), balance, null)
		_runner.assert_true(app.apply("minor_tier_packet_speed_t3").get("ok", false), "IE-T apply cyan IE")
		_runner.assert_true(
			_approx(
				modifiers.get_transformer_processing_duration(3, 1),
				base.get_transformer_processing_duration(3, 1) / 1.15,
			),
			"IE-T cyan hop is faster after IE",
		)
		_runner.assert_true(
			_approx(
				modifiers.get_transformer_processing_duration(1, 1),
				base.get_transformer_processing_duration(1, 1),
			),
			"IE-T green hop unchanged by cyan IE",
		)
	)

	_runner.run_case("pause_production_time_matches_simulation_duration", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var state = UpgradeState.new()
		var modifiers = UpgradeModifiers.new()
		modifiers.configure(state, balance, null)
		var UpgradeDisplayText = load("res://scripts/upgrades/upgrade_display_text.gd")
		var green_before: float = modifiers.get_production_duration(1, 0, false)
		_runner.assert_true(_approx(green_before, ProductionTimingConfig.base_duration_for_tier(1)), "IE-P green matches sim base")
		_runner.assert_eq(
			UpgradeDisplayText.format_seconds(green_before),
			UpgradeDisplayText.format_seconds(ProductionTimingConfig.base_duration_for_tier(1)),
			"IE-P displayed green production time matches sim",
		)
		var app := UpgradeApplicationService.new()
		app.configure(UpgradeDefaults.build_registry(), state, UpgradeInventory.new(), balance, modifiers, null)
		_runner.assert_true(app.apply("minor_tier_production_t1").get("ok", false), "IE-P apply green production")
		var green_after: float = modifiers.get_production_duration(1, 0, false)
		_runner.assert_true(green_after < green_before, "IE-P production upgrade shortens displayed time")
		_runner.assert_true(
			_approx(green_after, green_before / 1.15),
			"IE-P displayed time uses the same production formula",
		)
	)

	_runner.run_case("green_infrastructure_efficiency_is_colour_specific", func() -> void:
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var inventory = UpgradeInventory.new()
		var modifiers = UpgradeModifiers.new()
		var balance := UpgradeBalanceConfig.new()
		app.configure(registry, state, inventory, balance, modifiers, null)
		var base = UpgradeModifiers.new()
		base.configure(UpgradeState.new(), balance, null)
		_runner.assert_true(app.apply("minor_tier_packet_speed_t1").get("ok", false), "IE1 apply green")
		_runner.assert_true(_approx(modifiers.get_infrastructure_efficiency(1), 1.15), "IE1 green is 1.15")
		_runner.assert_true(
			_approx(
				modifiers.get_transformer_processing_duration(1, 1),
				base.get_transformer_processing_duration(1, 1) / 1.15,
			),
			"IE1 green transformers divide once by efficiency",
		)
		_runner.assert_true(
			_approx(
				modifiers.get_power_line_processing_duration(1),
				base.get_power_line_processing_duration(1) / 1.15,
			),
			"IE1 green power lines divide once by efficiency",
		)
		for other_tier in [2, 3, 4, 5]:
			_runner.assert_true(
				_approx(modifiers.get_infrastructure_efficiency(other_tier), 1.0),
				"IE1 T%d efficiency unchanged" % other_tier,
			)
			_runner.assert_true(
				_approx(
					modifiers.get_transformer_processing_duration(other_tier, 1),
					base.get_transformer_processing_duration(other_tier, 1),
				),
				"IE1 T%d transformers unchanged" % other_tier,
			)
			_runner.assert_true(
				_approx(
					modifiers.get_power_line_load_duration(other_tier),
					base.get_power_line_load_duration(other_tier),
				),
				"IE1 T%d power-line load unchanged" % other_tier,
			)
			_runner.assert_true(
				_approx(
					modifiers.get_effective_packet_speed(other_tier),
					base.get_effective_packet_speed(other_tier),
				),
				"IE1 T%d packet speed unchanged" % other_tier,
			)
			_runner.assert_true(
				_approx(
					modifiers.get_powered_duration_for_tier(other_tier),
					base.get_powered_duration_for_tier(other_tier),
				),
				"IE1 T%d duration unchanged" % other_tier,
			)
		_runner.assert_eq(inventory.standard_wire_length, 0, "IE1 grants no wires")
	)

	_runner.run_case("blue_infrastructure_efficiency_does_not_affect_green", func() -> void:
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var modifiers = UpgradeModifiers.new()
		var balance := UpgradeBalanceConfig.new()
		app.configure(registry, state, UpgradeInventory.new(), balance, modifiers, null)
		var base = UpgradeModifiers.new()
		base.configure(UpgradeState.new(), balance, null)
		_runner.assert_true(app.apply("minor_tier_packet_speed_t2").get("ok", false), "IE2 apply blue")
		_runner.assert_true(_approx(modifiers.get_infrastructure_efficiency(2), 1.15), "IE2 blue is 1.15")
		_runner.assert_true(_approx(modifiers.get_infrastructure_efficiency(1), 1.0), "IE2 green unchanged")
		_runner.assert_true(
			_approx(
				modifiers.get_transformer_processing_duration(1, 1),
				base.get_transformer_processing_duration(1, 1),
			),
			"IE2 green transformers unchanged",
		)
		_runner.assert_true(
			_approx(
				modifiers.get_power_line_processing_duration(1),
				base.get_power_line_processing_duration(1),
			),
			"IE2 green power lines unchanged",
		)
	)


func _run_power_line_processing_tests() -> void:
	_runner.run_case("power_line_packets_load_then_unload", func() -> void:
		var sim = _power_line_sim()
		var request_id := _reserve(sim, sim.sink_id, 1)
		_release_packet(sim, request_id)
		var packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_true(packet != null, "IE3 packet released")
		_runner.assert_eq(packet.power_line_phase, PacketRecord.PowerLinePhase.LOADING, "IE3 starts loading")
		_runner.assert_true(packet.edge_progress <= 0.001, "IE3 stays at source pole while loading")
		var load_state: Dictionary = sim.packet_system.get_power_line_process_state(sim.gen_id)
		_runner.assert_true(not load_state.get("stage_tiers", []).is_empty(), "IE3 loading indicator at entry pole")
		_runner.assert_true(float(load_state.get("fills", [0.0])[0]) < 0.5, "IE3 loading fill starts low")
		var load_time: float = PowerLineTimingConfig.load_time_for_tier(1)
		_tick_packets(sim, load_time - 0.05)
		packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_eq(packet.power_line_phase, PacketRecord.PowerLinePhase.LOADING, "IE3 still loading")
		_tick_packets(sim, 0.15)
		packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_true(packet != null, "IE3 packet still exists after load")
		_runner.assert_eq(
			packet.power_line_phase,
			PacketRecord.PowerLinePhase.TRAVELLING,
			"IE3 begins travelling after load time",
		)
		_runner.assert_true(packet.edge_progress < 1.5, "IE3 does not teleport to destination")
		var travel_state: Dictionary = sim.packet_system.get_power_line_process_state(sim.gen_id)
		_runner.assert_true(travel_state.get("stage_tiers", []).is_empty(), "IE3 hides indicator while travelling")
		var travel_time: float = 2.0 / PacketMovementConfig.apply_power_line_travel_speed(
			PacketMovementConfig.speed_cells_per_second(1)
		)
		_tick_packets(sim, travel_time + 0.05)
		packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_true(packet != null, "IE3 packet still exists after travel")
		_runner.assert_true(
			packet.power_line_phase == PacketRecord.PowerLinePhase.UNLOADING
			or packet.power_line_phase == PacketRecord.PowerLinePhase.WAITING_TO_EXIT,
			"IE3 begins unloading after travel",
		)
		_runner.assert_true(packet.edge_progress > 1.5, "IE3 is at destination pole while unloading")
		if packet.power_line_phase == PacketRecord.PowerLinePhase.UNLOADING:
			var unload_state: Dictionary = sim.packet_system.get_power_line_process_state(sim.tower_id)
			_runner.assert_true(not unload_state.get("stage_tiers", []).is_empty(), "IE3 unloading indicator at exit pole")
			_runner.assert_eq(int(unload_state.get("energy_tier", 0)), 1, "IE3 unload uses packet tier")
			var entry_idle: Dictionary = sim.packet_system.get_power_line_process_state(sim.gen_id)
			_runner.assert_true(entry_idle.get("stage_tiers", []).is_empty(), "IE3 entry indicator hidden while unloading")
		var delivered := false
		for _i in range(180):
			_tick_packets(sim, SimTestFactory.packet_fixed_step())
			var request = sim.sinks.get_request(request_id)
			if request != null and request.state == DemandRequestState.State.DELIVERED:
				delivered = true
				break
		_runner.assert_true(delivered, "IE3 packet delivers after unload")
	)

	_runner.run_case("power_line_packets_queue_in_order", func() -> void:
		var sim = _power_line_sim(2)
		var request_a := _reserve(sim, sim.sink_id, 1)
		_release_packet(sim, request_a)
		var request_b := _reserve(sim, sim.sink_b_id, 1)
		_release_packet(sim, request_b)
		var packet_a = sim.packet_system.get_packet_for_request(request_a)
		var packet_b = sim.packet_system.get_packet_for_request(request_b)
		_runner.assert_true(packet_a != null, "IE4 first packet released")
		_runner.assert_eq(packet_a.power_line_phase, PacketRecord.PowerLinePhase.LOADING, "IE4 first packet loads")
		_runner.assert_true(packet_b == null, "IE4 second packet waits off the power line")
		_tick_packets(sim, PowerLineTimingConfig.load_time_for_tier(1) + 0.05)
		packet_a = sim.packet_system.get_packet_for_request(request_a)
		packet_b = sim.packet_system.get_packet_for_request(request_b)
		_runner.assert_true(packet_a != null, "IE4 first packet still present")
		_runner.assert_eq(packet_a.power_line_phase, PacketRecord.PowerLinePhase.TRAVELLING, "IE4 first packet travels")
		_runner.assert_true(
			packet_b == null or packet_a.edge_progress + 0.001 >= PacketMovementConfig.MINIMUM_PACKET_SPACING,
			"IE4 second packet stays off until entry spacing is free",
		)
		_tick_packets(sim, PacketMovementConfig.MINIMUM_PACKET_SPACING / PacketMovementConfig.speed_cells_per_second(1) + 0.05)
		packet_a = sim.packet_system.get_packet_for_request(request_a)
		packet_b = sim.packet_system.get_packet_for_request(request_b)
		_runner.assert_true(packet_a != null, "IE4 first packet still travelling")
		_runner.assert_true(packet_b != null, "IE4 second packet enters after spacing")
		_runner.assert_eq(packet_b.power_line_phase, PacketRecord.PowerLinePhase.LOADING, "IE4 second packet loads")
		_runner.assert_true(packet_b.edge_progress <= 0.001, "IE4 second packet loads at entry")
		_runner.assert_true(packet_a.edge_progress + 0.001 >= packet_b.edge_progress, "IE4 order preserved")
	)

	_runner.run_case("power_line_queues_on_incoming_wire", func() -> void:
		var sim = _power_line_approach_sim(2)
		var request_a := _reserve(sim, sim.sink_id, 1)
		_release_packet(sim, request_a)
		var request_b := _reserve(sim, sim.sink_b_id, 1)
		_release_packet(sim, request_b)
		var reached_loading := false
		for _i in range(240):
			_tick_packets(sim, SimTestFactory.packet_fixed_step())
			var packet_a = sim.packet_system.get_packet_for_request(request_a)
			if packet_a != null and packet_a.power_line_phase == PacketRecord.PowerLinePhase.LOADING:
				reached_loading = true
				var packet_b = sim.packet_system.get_packet_for_request(request_b)
				_runner.assert_true(packet_b != null, "IE4b follower exists on the approach")
				_runner.assert_ne(packet_b.current_edge_id, sim.edge_id, "IE4b follower stays on incoming wire")
				_runner.assert_ne(
					packet_b.power_line_phase,
					PacketRecord.PowerLinePhase.LOADING,
					"IE4b follower is not loading at the same pole",
				)
				break
		_runner.assert_true(reached_loading, "IE4b leader reaches power-line loading")
	)

	_runner.run_case("power_line_exit_occupancy_prevents_stacking", func() -> void:
		var sim = _power_line_sim(2)
		var request_a := _reserve(sim, sim.sink_id, 1)
		_release_packet(sim, request_a)
		_tick_packets(sim, PowerLineTimingConfig.load_time_for_tier(1) + 0.2)
		var request_b := _reserve(sim, sim.sink_b_id, 1)
		_release_packet(sim, request_b)
		var saw_unload := false
		for _i in range(360):
			_tick_packets(sim, SimTestFactory.packet_fixed_step())
			var packet_a = sim.packet_system.get_packet_for_request(request_a)
			var packet_b = sim.packet_system.get_packet_for_request(request_b)
			if packet_a == null or packet_b == null:
				continue
			if packet_a.current_edge_id != sim.edge_id or packet_b.current_edge_id != sim.edge_id:
				continue
			_runner.assert_true(
				packet_b.edge_progress <= packet_a.edge_progress + 0.001,
				"IE4c no overtaking on the power line",
			)
			if (
				packet_a.power_line_phase == PacketRecord.PowerLinePhase.UNLOADING
				or packet_a.power_line_phase == PacketRecord.PowerLinePhase.WAITING_TO_EXIT
			):
				saw_unload = true
				_runner.assert_true(
					packet_b.edge_progress
					<= packet_a.edge_progress - PacketMovementConfig.MINIMUM_PACKET_SPACING + 0.02,
					"IE4c follower stays spaced off the exit pole",
				)
				break
		_runner.assert_true(saw_unload, "IE4c leader reaches the exit pole")
	)

	_runner.run_case("removing_power_line_destroys_processing_packet", func() -> void:
		var sim = _power_line_sim()
		var request_id := _reserve(sim, sim.sink_id, 1)
		_release_packet(sim, request_id)
		_runner.assert_true(sim.packet_system.get_packet_for_request(request_id) != null, "IE6 packet exists")
		sim.graph.remove_edge(sim.edge_id)
		sim.packet_system.on_topology_changed()
		_runner.assert_true(sim.packet_system.get_packet_for_request(request_id) == null, "IE6 packet destroyed")
	)

	_runner.run_case("green_efficiency_does_not_speed_blue_power_line_in_sim", func() -> void:
		var sim = _power_line_sim()
		_attach_upgrades(sim)
		var app := UpgradeApplicationService.new()
		app.configure(
			sim.upgrade_service.registry,
			sim.upgrade_service.state,
			sim.upgrade_service.inventory,
			sim.upgrade_service.balance,
			sim.upgrade_service.modifiers,
			sim.graph,
		)
		_runner.assert_true(app.apply("minor_tier_packet_speed_t1").get("ok", false), "IE5 apply green")
		var green_load: float = sim.upgrade_service.modifiers.get_power_line_load_duration(1)
		var blue_load: float = sim.upgrade_service.modifiers.get_power_line_load_duration(2)
		_runner.assert_true(green_load < PowerLineTimingConfig.load_time_for_tier(1), "IE5 green load faster")
		_runner.assert_true(
			_approx(blue_load, PowerLineTimingConfig.load_time_for_tier(2)),
			"IE5 blue load unchanged in live modifiers",
		)
	)


func _power_line_sim(slot_count: int = 1) -> Dictionary:
	var sim = SimTestFactory.make_packet_sim()
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var tower = sim.graph.add_node(GraphNodeKind.Kind.POWER_LINE_TOWER, Vector3i(2, 0, 0))
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	var added = sim.graph.add_edge(
		gen.node_id,
		tower.node_id,
		SimTestFactory.typed_path([Vector3i(0, 0, 0), Vector3i(2, 0, 0)]),
		GridGraphEdge.WireType.POWER_LINE,
	)
	SimTestFactory.add_edge(
		sim.graph,
		tower.node_id,
		sink.node_id,
		[Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)],
	)
	sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers(), true, slot_count)
	sim.generator_system.on_generator_registered(gen.node_id, slot_count)
	sim["gen_id"] = gen.node_id
	sim["sink_id"] = sink.node_id
	sim["tower_id"] = tower.node_id
	sim["edge_id"] = added.edge_id
	if slot_count > 1:
		var sink_b = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 2, 0))
		SimTestFactory.add_edge(
			sim.graph,
			tower.node_id,
			sink_b.node_id,
			[Vector3i(2, 0, 0), Vector3i(2, 1, 0), Vector3i(2, 2, 0)],
		)
		sim["sink_b_id"] = sink_b.node_id
	return sim


func _power_line_approach_sim(slot_count: int = 2) -> Dictionary:
	var sim = SimTestFactory.make_packet_sim()
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var tower_in = sim.graph.add_node(GraphNodeKind.Kind.POWER_LINE_TOWER, Vector3i(2, 0, 0))
	var tower_out = sim.graph.add_node(GraphNodeKind.Kind.POWER_LINE_TOWER, Vector3i(4, 0, 0))
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
	SimTestFactory.add_edge(
		sim.graph,
		gen.node_id,
		tower_in.node_id,
		[Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)],
	)
	var added = sim.graph.add_edge(
		tower_in.node_id,
		tower_out.node_id,
		SimTestFactory.typed_path([Vector3i(2, 0, 0), Vector3i(4, 0, 0)]),
		GridGraphEdge.WireType.POWER_LINE,
	)
	SimTestFactory.add_edge(
		sim.graph,
		tower_out.node_id,
		sink.node_id,
		[Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0)],
	)
	sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers(), true, slot_count)
	sim.generator_system.on_generator_registered(gen.node_id, slot_count)
	sim["gen_id"] = gen.node_id
	sim["sink_id"] = sink.node_id
	sim["tower_id"] = tower_in.node_id
	sim["edge_id"] = added.edge_id
	var sink_b = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 2, 0))
	SimTestFactory.add_edge(
		sim.graph,
		tower_out.node_id,
		sink_b.node_id,
		[Vector3i(4, 0, 0), Vector3i(4, 1, 0), Vector3i(4, 2, 0)],
	)
	sim["sink_b_id"] = sink_b.node_id
	return sim


func _attach_upgrades(sim: Dictionary) -> void:
	var service := UpgradeService.new()
	service.configure(sim)
	sim["upgrade_service"] = service


func _reserve(sim, sink_id: int, tier: int) -> int:
	var request_id := SimTestFactory.make_request(sim, sink_id, tier)
	SimTestFactory.tick(sim, 0.5)
	return request_id


func _release_packet(sim, request_id: int) -> void:
	var job = sim.generator_system.get_job_for_request(request_id)
	if job != null:
		SimTestFactory.tick(sim, ProductionTimingConfig.duration_for_tier(job.get_required_energy_tier()) + 0.1)
	SimTestFactory.tick_packet_step(sim)


func _tick_packets(sim, seconds: float) -> void:
	var remaining: float = seconds
	var step: float = SimTestFactory.packet_fixed_step()
	while remaining > 0.0:
		var dt: float = minf(step, remaining)
		sim.packet_system.advance(dt)
		remaining -= dt
