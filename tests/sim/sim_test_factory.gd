extends RefCounted
class_name SimTestFactory

## Shared headless simulation setup for tests. Does not change production behavior.

const PacketMovementConfig = preload("res://scripts/sim/packet/packet_movement_config.gd")
const GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
const GraphNodeKind = preload("res://scripts/sim/graph/graph_node_kind.gd")
const GridGraphBinding = preload("res://scripts/sim/grid_graph_binding.gd")
const PlacementController = preload("res://scripts/sim/placement_controller.gd")
const UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")
const GameBalance = preload("res://scripts/balance/game_balance.gd")
const GeneratorRegistry = preload("res://scripts/sim/generator/generator_registry.gd")
const GeneratorSystem = preload("res://scripts/sim/generator/generator_system.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const DemandDispatcher = preload("res://scripts/sim/dispatch/demand_dispatcher.gd")
const PacketSystem = preload("res://scripts/sim/packet/packet_system.gd")
const TransformerRegistry = preload("res://scripts/sim/transformer/transformer_registry.gd")
const TransformerSystem = preload("res://scripts/sim/transformer/transformer_system.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")


static func packet_fixed_step() -> float:
	return PacketMovementConfig.FIXED_STEP_SECONDS


static func packet_min_spacing() -> float:
	return PacketMovementConfig.MINIMUM_PACKET_SPACING


static func typed_path(cells: Array) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for cell in cells:
		out.append(cell)
	return out


static func add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	return graph.add_edge(from_id, to_id, typed_path(cells)).edge_id


static func make_request(sim, sink_id: int, tier: int = 1) -> int:
	sim.sinks.register_sink(sink_id, tier, 0.1)
	sim.sinks.advance(0.2)
	return sim.sinks.get_active_request_id(sink_id)


static func dispatch(sim) -> void:
	sim.dispatcher.advance(sim.dispatcher.dispatch_interval)


static func tick_production(sim, seconds: float = -1.0) -> void:
	var delta: float = sim.dispatcher.dispatch_interval if seconds < 0.0 else seconds
	sim.generator_system.advance(delta)


static func tick(sim, seconds: float) -> void:
	sim.sinks.advance(seconds)
	sim.dispatcher.advance(seconds)
	sim.generator_system.advance(seconds)


static func tick_with_packets(sim, seconds: float) -> void:
	tick(sim, seconds)
	sim.packet_system.advance(seconds)


static func tick_packet_step(sim) -> void:
	sim.packet_system.advance(packet_fixed_step())


static func wire_length(sim) -> int:
	return int(sim.upgrade_service.get_wire_length_available())


static func power_line_count(sim) -> int:
	return int(sim.upgrade_service.get_power_line_available())


static func set_wire_length(sim, amount: int) -> void:
	sim.upgrade_service.set_starting_inventory(amount, power_line_count(sim))


static func connect_gen_sink(
	sim,
	gen_cell: Vector3i,
	sink_cell: Vector3i,
	slot_count: int = 1,
) -> Dictionary:
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, gen_cell)
	var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, sink_cell)
	add_edge(
		sim.graph,
		gen.node_id,
		sink.node_id,
		[gen_cell, Vector3i((gen_cell.x + sink_cell.x) / 2, gen_cell.y, 0), sink_cell],
	)
	sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers(), true, slot_count)
	sim.generator_system.on_generator_registered(gen.node_id, slot_count)
	return {"gen": gen, "sink": sink}


static func make_placement_sim(
	wire_inventory: int = 20,
	power_lines: int = 0,
	with_binding: bool = true,
) -> Dictionary:
	var sim := {
		"graph": GridGraph.new(),
		"binding": GridGraphBinding.new() if with_binding else null,
		"generators": null,
		"sinks": null,
		"placement": null,
	}
	_attach_upgrade_service(sim, wire_inventory, power_lines)
	sim.placement = PlacementController.new(sim)
	sim.placement.test_spatial_grid = {}
	sim.placement.test_use_spatial_grid = true
	GameBalance.load_default().apply_to_placement(sim.placement)
	return sim


static func make_dispatch_sim(with_transformers: bool = true) -> Dictionary:
	var sim := _base_sim()
	_attach_generator_system(sim)
	_attach_dispatcher(sim)
	if with_transformers:
		_attach_transformers(sim)
	return sim


static func make_packet_sim(with_transformers: bool = false) -> Dictionary:
	var sim := _base_sim()
	_attach_generator_system(sim)
	_attach_dispatcher(sim)
	_attach_packets(sim)
	if with_transformers:
		_attach_transformers(sim)
	return sim


static func _base_sim() -> Dictionary:
	return {
		"graph": GridGraph.new(),
		"generators": GeneratorRegistry.new(),
		"sinks": SinkSystem.new(),
		"binding": null,
		"placement": null,
	}


static func _attach_upgrade_service(sim: Dictionary, wire_inventory: int, power_lines: int) -> void:
	var service := UpgradeService.new()
	service.configure(sim)
	service.set_starting_inventory(wire_inventory, power_lines)
	sim["upgrade_service"] = service


static func _attach_generator_system(sim: Dictionary) -> void:
	var generator_system := GeneratorSystem.new()
	generator_system.configure(sim)
	sim["generator_system"] = generator_system


static func _attach_dispatcher(sim: Dictionary) -> void:
	var dispatcher := DemandDispatcher.new()
	dispatcher.configure(sim)
	sim["dispatcher"] = dispatcher


static func _attach_packets(sim: Dictionary) -> void:
	var packet_system := PacketSystem.new()
	packet_system.configure(sim)
	sim["packet_system"] = packet_system


static func _attach_transformers(sim: Dictionary) -> void:
	sim["transformers"] = TransformerRegistry.new()
	var transformer_system := TransformerSystem.new()
	transformer_system.configure(sim)
	sim["transformer_system"] = transformer_system
