extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")
const PowerLineTimingConfig = preload("res://scripts/sim/power_line_timing_config.gd")
const PacketRecord = preload("res://scripts/sim/packet/packet_record.gd")
const PacketMovementConfig = preload("res://scripts/sim/packet/packet_movement_config.gd")
const GridGraphEdge = preload("res://scripts/sim/graph/grid_graph_edge.gd")
const GraphNodeKind = preload("res://scripts/sim/graph/graph_node_kind.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const ProductionTimingConfig = preload("res://scripts/sim/generator/production_timing_config.gd")
const UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const UpgradeModifiers = preload("res://scripts/upgrades/upgrade_modifiers.gd")
const UpgradeBalanceConfig = preload("res://scripts/upgrades/upgrade_balance_config.gd")
const GameBalance = preload("res://scripts/balance/game_balance.gd")
const PacketVisualScript = preload("res://scenes/Entities/packet/packet_visual.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_config_tests()
	_run_movement_tests()
	_run_timing_tests()
	_run_packet_visual_tests()
	_runner.summary("Power-line travel tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _approx(actual: float, expected: float, eps: float = 0.0001) -> bool:
	return absf(actual - expected) <= eps


func _run_config_tests() -> void:
	_runner.run_case("power_line_travel_multiplier_is_named_balance_value", func() -> void:
		_runner.assert_true(
			_approx(GameBalance.load_default().power_line_travel_speed_multiplier, 1.25),
			"PLT1 GameBalance stores 1.25",
		)
		_runner.assert_true(
			_approx(PacketMovementConfig.power_line_travel_speed_multiplier(), 1.25),
			"PLT1 PacketMovementConfig reads 1.25",
		)
		_runner.assert_true(
			_approx(PacketMovementConfig.apply_power_line_travel_speed(120.0), 150.0),
			"PLT1 120 * 1.25 = 150",
		)
	)


func _run_movement_tests() -> void:
	_runner.run_case("ordinary_wire_speed_ignores_power_line_multiplier", func() -> void:
		var sim = _standard_wire_sim()
		var request_id := _reserve(sim, sim.sink_id, 1)
		_release_packet(sim, request_id)
		var packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_true(packet != null, "PLT2 packet on ordinary wire")
		_runner.assert_eq(packet.power_line_phase, PacketRecord.PowerLinePhase.NONE, "PLT2 not on power line")
		_runner.assert_false(packet.is_travelling_on_power_line(), "PLT2 not travelling on power line")
		var before: float = packet.get_edge_progress()
		SimTestFactory.tick_packet_step(sim)
		packet = sim.packet_system.get_packet_for_request(request_id)
		var delta: float = packet.get_edge_progress() - before
		var expected: float = PacketMovementConfig.speed_cells_per_second(1) * SimTestFactory.packet_fixed_step()
		_runner.assert_true(_approx(delta, expected, 0.005), "PLT2 ordinary wire uses normal speed")
		_runner.assert_true(
			not _approx(delta, PacketMovementConfig.apply_power_line_travel_speed(expected), 0.005),
			"PLT2 power-line multiplier does not leak onto wires",
		)
	)

	_runner.run_case("power_line_travelling_uses_current_speed_times_multiplier", func() -> void:
		var sim = _power_line_sim()
		var request_id := _reserve(sim, sim.sink_id, 1)
		_release_packet(sim, request_id)
		_tick_until_travelling(sim, request_id)
		var packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_true(packet != null, "PLT3 travelling packet exists")
		_runner.assert_eq(packet.power_line_phase, PacketRecord.PowerLinePhase.TRAVELLING, "PLT3 travelling phase")
		_runner.assert_true(packet.is_travelling_on_power_line(), "PLT3 travelling flag")
		var before: float = packet.get_edge_progress()
		SimTestFactory.tick_packet_step(sim)
		packet = sim.packet_system.get_packet_for_request(request_id)
		var delta: float = packet.get_edge_progress() - before
		var normal: float = PacketMovementConfig.speed_cells_per_second(1) * SimTestFactory.packet_fixed_step()
		var expected: float = PacketMovementConfig.apply_power_line_travel_speed(normal)
		_runner.assert_true(_approx(delta, expected, 0.02), "PLT3 travelling uses 1.25x normal speed")
		_runner.assert_false(_approx(delta, normal, 0.01), "PLT3 travelling is faster than ordinary wire speed")
	)

	_runner.run_case("power_line_multiplier_stacks_on_upgraded_packet_speed", func() -> void:
		var sim = _power_line_sim()
		_attach_upgrades(sim)
		sim.upgrade_service.state.global_packet_speed_level = 1
		var upgraded: float = sim.upgrade_service.modifiers.get_effective_packet_speed(1)
		var base_speed: float = PacketMovementConfig.speed_cells_per_second(1)
		_runner.assert_true(upgraded > base_speed, "PLT4 upgrade increases current packet speed")
		var request_id := _reserve(sim, sim.sink_id, 1)
		_release_packet(sim, request_id)
		_tick_until_travelling(sim, request_id)
		var packet = sim.packet_system.get_packet_for_request(request_id)
		var before: float = packet.get_edge_progress()
		SimTestFactory.tick_packet_step(sim)
		packet = sim.packet_system.get_packet_for_request(request_id)
		var delta: float = packet.get_edge_progress() - before
		var expected: float = PacketMovementConfig.apply_power_line_travel_speed(upgraded) * SimTestFactory.packet_fixed_step()
		_runner.assert_true(_approx(delta, expected, 0.02), "PLT4 1.25x applies on top of upgraded speed")
		_runner.assert_true(
			_approx(PacketMovementConfig.apply_power_line_travel_speed(upgraded), upgraded * 1.25),
			"PLT4 effective power-line speed is upgraded * 1.25",
		)
	)


func _run_timing_tests() -> void:
	_runner.run_case("load_and_unload_durations_ignore_travel_multiplier", func() -> void:
		var original: GameBalance = GameBalance.load_default()
		var edited: GameBalance = original.duplicate(true) as GameBalance
		edited.power_line_travel_speed_multiplier = 10.0
		GameBalance.replace_cached_for_tests(edited)
		var sim = _power_line_sim()
		var request_id := _reserve(sim, sim.sink_id, 1)
		_release_packet(sim, request_id)
		var packet = sim.packet_system.get_packet_for_request(request_id)
		var load_time: float = PowerLineTimingConfig.load_time_for_tier(1)
		_runner.assert_true(_approx(packet.power_line_phase_duration, load_time), "PLT5 load duration unchanged")
		_tick_packets(sim, load_time - 0.05)
		packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_eq(packet.power_line_phase, PacketRecord.PowerLinePhase.LOADING, "PLT5 still loading")
		_tick_until_travelling(sim, request_id)
		packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_eq(packet.power_line_phase, PacketRecord.PowerLinePhase.TRAVELLING, "PLT5 load time still 1s")
		var unload_time: float = PowerLineTimingConfig.unload_time_for_tier(1)
		_tick_until_phase(sim, request_id, PacketRecord.PowerLinePhase.UNLOADING)
		packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_true(packet != null, "PLT5 packet still exists at unload")
		if packet != null:
			_runner.assert_true(
				packet.power_line_phase == PacketRecord.PowerLinePhase.UNLOADING
				or packet.power_line_phase == PacketRecord.PowerLinePhase.WAITING_TO_EXIT,
				"PLT5 reaches unload",
			)
			if packet.power_line_phase == PacketRecord.PowerLinePhase.UNLOADING:
				_runner.assert_true(_approx(packet.power_line_phase_duration, unload_time), "PLT5 unload duration unchanged")
		GameBalance.replace_cached_for_tests(original)
	)

	_runner.run_case("infrastructure_efficiency_still_affects_load_unload_not_travel_multiplier", func() -> void:
		var sim = _power_line_sim()
		_attach_upgrades(sim)
		sim.upgrade_service.state.tier_packet_speed_level = {1: 1}
		var modifiers = sim.upgrade_service.modifiers
		var base = UpgradeModifiers.new()
		base.configure(UpgradeState.new(), UpgradeBalanceConfig.new())
		var load_duration: float = modifiers.get_power_line_load_duration(1)
		var unload_duration: float = modifiers.get_power_line_unload_duration(1)
		_runner.assert_true(
			_approx(load_duration, base.get_power_line_load_duration(1) / 1.15),
			"PLT6 IE still shortens loading",
		)
		_runner.assert_true(
			_approx(unload_duration, base.get_power_line_unload_duration(1) / 1.15),
			"PLT6 IE still shortens unloading",
		)
		_runner.assert_true(
			not _approx(load_duration, base.get_power_line_load_duration(1) / 1.25),
			"PLT6 1.25 travel multiplier is not applied to load duration",
		)
		var request_id := _reserve(sim, sim.sink_id, 1)
		_release_packet(sim, request_id)
		var packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_true(_approx(packet.power_line_phase_duration, load_duration, 0.001), "PLT6 sim uses IE load time")
		_tick_packets(sim, load_duration - 0.05)
		packet = sim.packet_system.get_packet_for_request(request_id)
		_runner.assert_eq(packet.power_line_phase, PacketRecord.PowerLinePhase.LOADING, "PLT6 still loading under IE")
		_tick_until_travelling(sim, request_id)
		packet = sim.packet_system.get_packet_for_request(request_id)
		var before: float = packet.get_edge_progress()
		SimTestFactory.tick_packet_step(sim)
		packet = sim.packet_system.get_packet_for_request(request_id)
		var delta: float = packet.get_edge_progress() - before
		var current_speed: float = modifiers.get_effective_packet_speed(1)
		var expected: float = PacketMovementConfig.apply_power_line_travel_speed(current_speed) * SimTestFactory.packet_fixed_step()
		_runner.assert_true(_approx(delta, expected, 0.02), "PLT6 travel uses packet speed * 1.25, not IE duration")
	)


func _run_packet_visual_tests() -> void:
	_runner.run_case("travelling_packet_keeps_tier_sprite_not_flow_dash", func() -> void:
		var visual = PacketVisualScript.new()
		visual.configure(1, 1, 2)
		_runner.assert_false(
			visual.has_method("set_transport_visual_mode"),
			"PacketVisual has no power-line dash mode",
		)
		_runner.assert_false(
			visual.has_method("uses_power_line_dash"),
			"PacketVisual has no dash helper",
		)
		_runner.assert_true(visual.sprite != null, "packet still has a tier sprite")
		_runner.assert_not_null(visual.sprite.texture, "packet still uses its tier texture")
		visual.free()
	)


func _standard_wire_sim() -> Dictionary:
	var sim = SimTestFactory.make_packet_sim()
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	SimTestFactory.add_edge(
		sim.graph,
		gen.node_id,
		sink.node_id,
		[Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)],
	)
	sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers(), true, 1)
	sim.generator_system.on_generator_registered(gen.node_id, 1)
	sim["gen_id"] = gen.node_id
	sim["sink_id"] = sink.node_id
	return sim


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
	sim["tower_id"] = tower.node_id
	sim["sink_id"] = sink.node_id
	sim["edge_id"] = added.edge_id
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


func _tick_until_travelling(sim, request_id: int) -> void:
	_tick_until_phase(sim, request_id, PacketRecord.PowerLinePhase.TRAVELLING)


func _tick_until_phase(sim, request_id: int, phase: int) -> void:
	for _i in range(360):
		var packet = sim.packet_system.get_packet_for_request(request_id)
		if packet != null and packet.power_line_phase == phase:
			return
		SimTestFactory.tick_packet_step(sim)
