extends Node
## Root simulation coordinator: owns graph, binding, placement, and child systems.
## Wires infrastructure registration from GridManager into logical subsystems.
## Does not own spatial grid cells (GridManager) or run lifecycle (RunDirector).
class_name LevelSimulation

const GridGraph = preload("graph/grid_graph.gd")
const GridGraphBinding = preload("grid_graph_binding.gd")
const PlacementController = preload("placement_controller.gd")
const GraphNodeKind = preload("graph/graph_node_kind.gd")
const SinkSystem = preload("sink/sink_system.gd")
const SinkState = preload("sink/sink_state.gd")
const GeneratorRegistry = preload("generator/generator_registry.gd")
const GeneratorSystem = preload("generator/generator_system.gd")
const DemandDispatcher = preload("dispatch/demand_dispatcher.gd")
const PacketSystem = preload("packet/packet_system.gd")
const EnergyTier = preload("energy/energy_tier.gd")
const RouteTopologyMigrator = preload("route/route_topology_migrator.gd")
const TopologyChangeRecord = preload("topology/topology_change_record.gd")
const EdgeSplitMigration = preload("topology/edge_split_migration.gd")
const CommittedRoute = preload("route/committed_route.gd")
const TransformerRegistry = preload("transformer/transformer_registry.gd")
const TransformerSystem = preload("transformer/transformer_system.gd")
const ProgressionSystem = preload("../progression/progression_system.gd")
const RewardProgressionConfig = preload("../progression/reward_progression_config.gd")
const UpgradeService = preload("../upgrades/upgrade_service.gd")
const BuildingPlacementService = preload("building_placement_service.gd")
const ZonePlacementService = preload("zone_placement_service.gd")
const SinkDemolishService = preload("sink_demolish_service.gd")
const GameBalanceScript = preload("../balance/game_balance.gd")

var graph: GridGraph
var binding: GridGraphBinding
var placement: PlacementController
var sinks: SinkSystem
var generators: GeneratorRegistry
var generator_system: GeneratorSystem
var dispatcher: DemandDispatcher
var packet_system: PacketSystem
var transformers: TransformerRegistry
var transformer_system: TransformerSystem
var progression_system: ProgressionSystem
var upgrade_service: UpgradeService
var building_placement: BuildingPlacementService
var zone_placement: ZonePlacementService
var sink_demolish: SinkDemolishService
var run_director: RunDirector
var autostart_run: bool = true

const RunDirector = preload("res://scripts/run/run_director.gd")

## Emitted after subsystems are configured and GridManager is registered.
signal startup_ready()


func _apply_global_balance() -> void:
	var balance: GameBalance = GameBalanceScript.load_default()
	if balance == null:
		return
	balance.apply_to_upgrade_balance(upgrade_service.balance)
	balance.apply_to_reward_weights(upgrade_service.weight_config)
	if sinks != null:
		balance.apply_to_sink_timing(sinks.timing)
	if placement != null:
		balance.apply_to_placement(placement)


func _ready() -> void:
	graph = GridGraph.new()
	binding = GridGraphBinding.new()
	placement = PlacementController.new(self)
	sinks = SinkSystem.new()
	sinks.name = "SinkSystem"
	add_child(sinks)
	generators = GeneratorRegistry.new()
	generator_system = GeneratorSystem.new()
	generator_system.name = "GeneratorSystem"
	add_child(generator_system)
	dispatcher = DemandDispatcher.new()
	dispatcher.name = "DemandDispatcher"
	add_child(dispatcher)
	packet_system = PacketSystem.new()
	packet_system.name = "PacketSystem"
	add_child(packet_system)
	transformers = TransformerRegistry.new()
	transformer_system = TransformerSystem.new()
	transformer_system.name = "TransformerSystem"
	add_child(transformer_system)
	progression_system = ProgressionSystem.new()
	progression_system.name = "ProgressionSystem"
	add_child(progression_system)
	upgrade_service = UpgradeService.new()
	upgrade_service.name = "UpgradeService"
	add_child(upgrade_service)
	building_placement = BuildingPlacementService.new()
	building_placement.configure(self)
	zone_placement = ZonePlacementService.new()
	zone_placement.configure(self)
	sink_demolish = SinkDemolishService.new()
	sink_demolish.configure(self)
	run_director = RunDirector.new()
	run_director.name = "RunDirector"
	add_child(run_director)
	generator_system.configure(self)
	dispatcher.configure(self)
	packet_system.configure(self)
	transformer_system.configure(self)
	upgrade_service.configure(self)
	_apply_global_balance()
	progression_system.configure(self, RewardProgressionConfig.build_library())
	sinks.configure(self)
	sinks.delivery_completed.connect(progression_system.on_delivery_completed)
	run_director.configure(self)
	run_director.bind_startup(self)
	var grid = get_node_or_null("/root/GridManager")
	if grid != null:
		grid.register_level_simulation(self)
	_register_existing_infrastructure()
	_bind_wire_flow_visual()
	startup_ready.emit()


func _bind_wire_flow_visual() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var main = tree.root.get_node_or_null("Main")
	if main == null:
		return
	var flow_visual = main.get_node_or_null("WireFlowVisual")
	if flow_visual != null and flow_visual.has_method("bind_simulation"):
		flow_visual.bind_simulation(self)


func reset_wire_flow_visual() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var main = tree.root.get_node_or_null("Main")
	if main == null:
		return
	var flow_visual = main.get_node_or_null("WireFlowVisual")
	if flow_visual != null and flow_visual.has_method("reset_for_run"):
		flow_visual.reset_for_run()
	if flow_visual != null and flow_visual.has_method("bind_simulation"):
		flow_visual.bind_simulation(self)
	if flow_visual != null:
		flow_visual.set_process(true)


func _process(delta: float) -> void:
	if run_director != null:
		run_director.advance(delta)
	if not _simulation_should_run():
		return
	if progression_system != null:
		progression_system.advance_score_throughput(delta)
	sinks.advance(delta)
	dispatcher.advance(delta)
	generator_system.advance(delta)
	transformer_system.advance(delta)
	packet_system.advance(delta)


func apply_game_speed_on_run_start() -> void:
	var game_state = get_node_or_null("/root/GameState")
	if game_state == null:
		return
	var GameSettingsScript = load("res://scripts/settings/game_settings.gd")
	if GameSettingsScript != null:
		var settings = GameSettingsScript.get_settings()
		if settings != null and game_state.has_method("set_game_speed"):
			game_state.set_game_speed(settings.get_default_game_speed_enum())
			return
	if game_state.has_method("reset_game_speed"):
		game_state.reset_game_speed()


## Preview-only: returns false if split would orphan committed routes or packets.
func validate_topology_split(graph_result) -> bool:
	if graph_result == null or graph_result.topology_change == null:
		return true
	var change_record = graph_result.topology_change
	if not (change_record is TopologyChangeRecord) and not change_record.has_method("has_split_migrations"):
		return true
	if not change_record.has_split_migrations():
		return true
	var routes_snapshot: Dictionary = dispatcher.get_committed_routes_snapshot()
	var replacements: Dictionary = {}
	for migration in change_record.split_migrations:
		var split: EdgeSplitMigration = migration as EdgeSplitMigration
		if split == null:
			return false
		var split_replacements: Dictionary = RouteTopologyMigrator.build_split_replacements(
			graph,
			routes_snapshot,
			split,
			true,
		)
		if split_replacements.is_empty() and _routes_use_split_edge(routes_snapshot, split):
			return false
		for route_id_key in split_replacements.keys():
			replacements[int(route_id_key)] = split_replacements[route_id_key]
	for migration in change_record.split_migrations:
		var split: EdgeSplitMigration = migration as EdgeSplitMigration
		if split == null:
			return false
		if not packet_system.preview_edge_split_migration(split, replacements):
			return false
	return true


func notify_topology_changed(graph_result = null) -> void:
	if graph_result != null:
		apply_topology_change(graph_result)
		return
	_finalize_topology_notifications()


## Applies route replacements and packet migrations atomically for each split.
func apply_topology_change(graph_result) -> bool:
	if graph_result == null:
		_finalize_topology_notifications()
		return true
	var change_record = graph_result.topology_change if graph_result != null else null
	if change_record == null or not change_record.has_method("has_split_migrations"):
		_finalize_topology_notifications()
		return true
	if not change_record.has_split_migrations():
		_finalize_topology_notifications()
		return true

	var ok := true
	for migration in change_record.split_migrations:
		var split: EdgeSplitMigration = migration as EdgeSplitMigration
		if split == null:
			ok = false
			continue
		var routes_snapshot: Dictionary = dispatcher.get_committed_routes_snapshot()
		var replacements: Dictionary = RouteTopologyMigrator.build_split_replacements(
			graph,
			routes_snapshot,
			split,
			false,
		)
		if replacements.is_empty() and _routes_use_split_edge(routes_snapshot, split):
			ok = false
		if not packet_system.preview_edge_split_migration(split, replacements):
			ok = false
		dispatcher.apply_route_replacements(replacements)
		if not packet_system.apply_edge_split_migration(split, replacements):
			ok = false

	_finalize_topology_notifications()
	return ok


func _routes_use_split_edge(routes_snapshot: Dictionary, split: EdgeSplitMigration) -> bool:
	for route_id_key in routes_snapshot.keys():
		var route: CommittedRoute = routes_snapshot[int(route_id_key)]
		if route != null and route.depends_on_edge(split.original_edge_id):
			return true
	return false


func _finalize_topology_notifications() -> void:
	if packet_system != null:
		packet_system.on_topology_changed()
	if transformer_system != null:
		transformer_system.on_topology_changed()
	if dispatcher != null:
		dispatcher.mark_topology_dirty()


func notify_generators_changed() -> void:
	if dispatcher != null:
		dispatcher.mark_generators_dirty()


## Sets paused on all tick subsystems together (reward pause, player pause, win/loss).
func set_simulation_paused(paused: bool, _reason: String = "") -> void:
	if sinks != null:
		sinks.paused = paused
	if dispatcher != null:
		dispatcher.paused = paused
	if generator_system != null:
		generator_system.paused = paused
	if transformer_system != null:
		transformer_system.paused = paused
	if packet_system != null:
		packet_system.paused = paused


## Restores per-subsystem paused flags from SimulationPauseSnapshot (test path).
func restore_simulation_pause_snapshot(snapshot) -> void:
	if snapshot == null:
		return
	if sinks != null:
		sinks.paused = snapshot.sink_paused
	if dispatcher != null:
		dispatcher.paused = snapshot.dispatcher_paused
	if generator_system != null:
		generator_system.paused = snapshot.generator_paused
	if transformer_system != null:
		transformer_system.paused = snapshot.transformer_paused
	if packet_system != null:
		packet_system.paused = snapshot.packet_paused


func get_run_director() -> RunDirector:
	return run_director


func is_placement_input_allowed() -> bool:
	if run_director == null:
		return _game_state_normal()
	return run_director.is_placement_input_allowed()


func refresh_grid_bounds() -> void:
	if run_director != null and run_director.has_method("refresh_spawn_grid_bounds"):
		run_director.refresh_spawn_grid_bounds()


func expand_playfield(cells_per_axis: int) -> void:
	var grid = get_node_or_null("/root/GridManager")
	if grid == null:
		return
	grid.expand_field(cells_per_axis, cells_per_axis)


func unlock_next_playfield_region(cells_per_axis: int = 1) -> bool:
	var map_runtime = get_node_or_null("/root/MapRuntime")
	if map_runtime != null and map_runtime.active:
		if map_runtime.unlock_next_region(cells_per_axis):
			refresh_grid_bounds()
			return true
		return false
	expand_playfield(cells_per_axis)
	return true


func _game_state_normal() -> bool:
	var gs = get_node_or_null("/root/GameState")
	if gs == null:
		return true
	return gs.game_state == gs.NORMAL


func _simulation_should_run() -> bool:
	if run_director != null and run_director.run_state != RunState.State.RUNNING:
		return false
	if sinks.paused:
		return false
	return _game_state_normal()


func register_infrastructure(entity: Entity) -> void:
	if entity == null:
		return

	var kind = _kind_for_entity(entity)
	if kind == null:
		return

	if binding.has_entity(entity):
		var existing_node_id: int = binding.get_node_id(entity)
		_bind_entity_proxy(entity, existing_node_id)
		if kind == GraphNodeKind.Kind.SINK and existing_node_id > 0:
			_register_sink_entity(existing_node_id, entity)
		elif kind == GraphNodeKind.Kind.GENERATOR and existing_node_id > 0:
			_register_generator_entity(existing_node_id, entity)
			_apply_placed_infrastructure_zone(existing_node_id, entity)
		elif kind == GraphNodeKind.Kind.TRANSFORMER and existing_node_id > 0:
			_register_transformer_entity(existing_node_id, entity)
			_apply_placed_infrastructure_zone(existing_node_id, entity)
		return

	var existing = graph.get_node_at_cell(entity.grid_position)
	var node_id: int = -1
	if existing != null:
		node_id = existing.get_id()
		binding.bind_node(node_id, entity)
	else:
		var result = graph.add_node(kind, entity.grid_position)
		if not result.ok:
			return
		node_id = result.node_id
		binding.bind_node(node_id, entity)
		notify_topology_changed()

	if kind == GraphNodeKind.Kind.SINK and node_id > 0:
		_register_sink_entity(node_id, entity)
	elif kind == GraphNodeKind.Kind.GENERATOR and node_id > 0:
		_register_generator_entity(node_id, entity)
		_apply_placed_infrastructure_zone(node_id, entity)
	elif kind == GraphNodeKind.Kind.TRANSFORMER and node_id > 0:
		_register_transformer_entity(node_id, entity)
		_apply_placed_infrastructure_zone(node_id, entity)

	_bind_entity_proxy(entity, node_id)


func unregister_infrastructure(entity: Entity) -> void:
	if entity == null:
		return
	var node_id: int = binding.get_node_id(entity)
	if node_id <= 0:
		return
	if graph.has_node(node_id):
		var node = graph.get_node(node_id)
		if node != null:
			if node.get_kind() == GraphNodeKind.Kind.SINK:
				sinks.unregister_sink(node_id)
			elif node.get_kind() == GraphNodeKind.Kind.GENERATOR:
				_handle_generator_unavailable(node_id, "generator_unregistered")
				if zone_placement != null:
					zone_placement.clear_infrastructure_zone(node_id)
				upgrade_service.on_infrastructure_unregistered(node_id)
				generators.unregister_generator(node_id)
				notify_generators_changed()
			elif node.get_kind() == GraphNodeKind.Kind.TRANSFORMER:
				_handle_transformer_unavailable(node_id, "transformer_unregistered")
				if zone_placement != null:
					zone_placement.clear_infrastructure_zone(node_id)
				upgrade_service.on_infrastructure_unregistered(node_id)
				transformers.unregister_transformer(node_id)
				notify_transformers_changed()
	binding.unbind_node(node_id)


func _register_existing_infrastructure() -> void:
	var grid = get_node_or_null("/root/GridManager")
	if grid == null:
		return
	for cell in grid.grid.keys():
		var entity: Entity = grid.get_infrastructure(cell)
		if entity != null:
			register_infrastructure(entity)


func _bind_entity_proxy(entity: Entity, node_id: int) -> void:
	if entity == null or node_id <= 0:
		return
	if not entity.has_method("bind_simulation_proxy"):
		return
	entity.bind_simulation_proxy(self, node_id)


const RunState = preload("../run/run_state.gd")

func _register_sink_entity(node_id: int, entity: Entity) -> void:
	var tier: int = 1
	var initial_duration: float = -1.0
	var registration_options: Dictionary = {}
	if entity is PowerSink:
		tier = maxi(1, entity.demand_tier)
		initial_duration = entity.configured_initial_powered_duration
		if entity.is_starting_sink:
			registration_options["is_starting_sink"] = true
			registration_options["initial_request_deadline"] = entity.configured_initial_request_deadline
			registration_options["initial_demand_delay"] = entity.configured_initial_demand_delay
		elif entity.configured_grace_period >= 0.0:
			registration_options["grace_period"] = entity.configured_grace_period
		if entity.awaiting_spawn_activation:
			registration_options["start_state"] = SinkState.State.SPAWN_ANIMATING
			registration_options["spawn_animation_complete"] = false
	sinks.register_sink(node_id, tier, initial_duration, registration_options)
	if zone_placement != null:
		zone_placement.apply_sink_spawn_zone(entity.grid_position, tier)


func _register_transformer_entity(node_id: int, entity: Entity) -> void:
	if entity is Transformer and entity.is_generic:
		transformers.register_generic_transformer(node_id, entity.direction)
	else:
		var input_tier: int = 1
		var output_tier: int = 2
		if entity is Transformer:
			input_tier = entity.input_tier
			output_tier = entity.output_tier
		transformers.register_transformer(node_id, input_tier, output_tier)
	transformer_system.on_transformer_registered(node_id)
	upgrade_service.on_infrastructure_registered(node_id)
	notify_transformers_changed()


func notify_transformers_changed() -> void:
	if dispatcher != null:
		dispatcher.mark_transformers_dirty()


func _handle_transformer_unavailable(node_id: int, reason: String) -> void:
	if transformer_system == null:
		return
	var cancelled_packets: Array[int] = transformer_system.cancel_jobs_for_transformer(node_id, reason)
	if packet_system != null:
		for packet_id in cancelled_packets:
			packet_system.destroy_packet(packet_id, reason)
	if dispatcher != null:
		dispatcher.mark_transformers_dirty()


func reapply_infrastructure_zones() -> void:
	var grid = get_node_or_null("/root/GridManager")
	if grid == null:
		return
	if zone_placement != null:
		zone_placement.begin_bulk_zone_update()
	for cell in grid.grid.keys():
		var entity: Entity = grid.get_infrastructure(cell)
		if entity == null:
			continue
		var node_id: int = binding.get_node_id(entity) if binding != null else -1
		if node_id <= 0:
			continue
		_apply_placed_infrastructure_zone(node_id, entity)
	if zone_placement != null:
		zone_placement.end_bulk_zone_update()


func _apply_placed_infrastructure_zone(node_id: int, entity: Entity) -> void:
	if zone_placement == null or entity == null:
		return
	var tier: int = 0
	if entity.has_method("infrastructure_zone_tier"):
		tier = int(entity.infrastructure_zone_tier())
	if not EnergyTier.is_zone_visual_tier(tier):
		return
	zone_placement.apply_infrastructure_zone(node_id, entity.grid_position, tier)


func _register_generator_entity(node_id: int, entity: Entity) -> void:
	var slot_count: int = 1
	var is_universal: bool = false
	var dedicated_tier: int = 1
	if entity is PowerSource:
		slot_count = maxi(1, entity.production_slot_count)
		is_universal = entity.is_universal
		dedicated_tier = maxi(1, entity.supply_tier)
	if is_universal:
		generators.register_universal_generator(node_id, true, slot_count)
	else:
		generators.register_dedicated_generator(node_id, dedicated_tier, true, slot_count)
	generator_system.on_generator_registered(node_id, slot_count)
	upgrade_service.on_infrastructure_registered(node_id)
	notify_generators_changed()


func on_generator_disabled(node_id: int) -> void:
	generators.set_enabled(node_id, false)
	_handle_generator_unavailable(node_id, "generator_disabled")
	notify_generators_changed()


func _handle_generator_unavailable(node_id: int, reason: String) -> void:
	if generator_system == null or dispatcher == null:
		return
	var affected_request_ids: Array[int] = []
	if reason == "generator_unregistered":
		affected_request_ids = generator_system.on_generator_unregistered(node_id)
	else:
		affected_request_ids = generator_system.on_generator_disabled(node_id)
	for request_id in affected_request_ids:
		dispatcher.release_committed_request(request_id, reason)


func _kind_for_entity(entity: Entity):
	if entity is PowerSource:
		return GraphNodeKind.Kind.GENERATOR
	if entity is PowerSink:
		return GraphNodeKind.Kind.SINK
	if entity is Transformer:
		return GraphNodeKind.Kind.TRANSFORMER
	if entity is PowerLineTowerMarker:
		return GraphNodeKind.Kind.POWER_LINE_TOWER
	return null


func clear_all_runtime_sinks() -> void:
	clear_all_runtime_objects()


func clear_all_runtime_objects() -> void:
	if upgrade_service != null:
		upgrade_service.cancel_placement_mode()
	if run_director != null and run_director._development_system != null:
		run_director._development_system.reset_for_run()
	if dispatcher != null:
		dispatcher.reset_for_run()
	if packet_system != null:
		packet_system.reset_for_run()
	if generator_system != null:
		generator_system.reset_for_run()
	if transformer_system != null:
		transformer_system.reset_for_run()
	if sinks != null:
		for sink_node_id in sinks.get_all_sink_node_ids():
			sinks.unregister_sink(sink_node_id)
		sinks.reset_for_run()
	if generators != null:
		generators.clear()
	if transformers != null:
		transformers.clear()
	if binding != null:
		binding.clear_all()
	if graph != null:
		graph.clear()
	if placement != null:
		if placement.has_method("reset_for_run"):
			placement.reset_for_run()
		if placement.has_method("clear_all_run_visuals"):
			placement.clear_all_run_visuals()
	reset_wire_flow_visual()
	var grid = get_node_or_null("/root/GridManager")
	if grid != null and grid.has_method("clear_all_runtime_objects"):
		grid.clear_all_runtime_objects(self)
	elif grid != null:
		if grid.has_method("clear_infrastructure"):
			grid.clear_infrastructure(self)
		if grid.has_method("clear_all_runtime_sinks"):
			grid.clear_all_runtime_sinks(self)
	var input_manager = get_node_or_null("/root/InputManager")
	if input_manager != null and input_manager.has_method("reset_previews_for_run"):
		input_manager.reset_previews_for_run()


func _exit_tree() -> void:
	clear_all_runtime_objects()
	var grid = get_node_or_null("/root/GridManager")
	if grid != null:
		if grid.has_method("clear_level_simulation_reference"):
			grid.clear_level_simulation_reference()
		elif grid.has_method("register_level_simulation"):
			grid.register_level_simulation(null)
