extends RefCounted
## Explicit campaign-run simulation snapshot. Does not serialize Node trees.
class_name CampaignRunSnapshot

const SAVE_VERSION: int = 1
const RunSerialization = preload("run_serialization.gd")
const GraphNodeKind = preload("../sim/graph/graph_node_kind.gd")
const CommittedRoute = preload("../sim/route/committed_route.gd")
const RouteStep = preload("../sim/route/route_step.gd")
const RouteReservationRecord = preload("../sim/route/route_reservation_record.gd")
const PacketRecord = preload("../sim/packet/packet_record.gd")
const EdgeOccupancy = preload("../sim/packet/edge_occupancy.gd")
const MergeArbiterState = preload("../sim/packet/merge_arbiter_state.gd")
const ProductionJob = preload("../sim/generator/production_job.gd")
const DemandRequest = preload("../sim/demand/demand_request.gd")
const PowerSourceScene = preload("res://scenes/Entities/PowerSource/PowerSource.tscn")
const PowerSinkScene = preload("res://scenes/Entities/PowerSink/PowerSink.tscn")
const TransformerScene = preload("res://scenes/Entities/transformer/transformer.tscn")


static func capture(director) -> Dictionary:
	if director == null or director._sim == null:
		return {}
	if director._run_bootstrap == null or not director._run_bootstrap.is_campaign():
		return {}
	var sim = director._sim
	var level_id := _campaign_level_id(director)
	if level_id.is_empty():
		return {}
	var data: Dictionary = {
		"snapshot_version": SAVE_VERSION,
		"level_id": level_id,
		"phase": int(director.phase_index),
		"timestamp": Time.get_unix_time_from_system(),
		"run": RunSerialization.to_dictionary(director),
		"session": _capture_session(director),
		"simulation": _capture_simulation(sim),
		"map": _capture_map(director),
	}
	return data


static func restore(director, data: Dictionary) -> bool:
	if director == null or director._sim == null or data.is_empty():
		return false
	if int(data.get("snapshot_version", 0)) != SAVE_VERSION:
		push_warning("CampaignRunSnapshot: unsupported snapshot_version")
		return false
	var level_id := String(data.get("level_id", ""))
	if level_id.is_empty():
		return false
	var sim = director._sim
	if not _restore_simulation(sim, data.get("simulation", {})):
		return false
	_restore_map(director, data.get("map", {}))
	var run_data: Dictionary = data.get("run", {})
	if run_data.is_empty():
		return false
	run_data["entity_snapshot_included"] = false
	run_data["suppress_spatial_warning"] = true
	if not director.load_from_dictionary(run_data):
		return false
	_restore_session(director, data.get("session", {}))
	_restore_packet_visuals(sim)
	return true


static func _campaign_level_id(director) -> String:
	if director.config != null and not String(director.config.campaign_level_id).is_empty():
		return String(director.config.campaign_level_id)
	if director._run_bootstrap != null and director._run_bootstrap.level_definition != null:
		return String(director._run_bootstrap.level_definition.level_id)
	return ""


static func _capture_session(director) -> Dictionary:
	var spawn = director._spawn_system
	return {
		"peak_active_sinks": director._peak_active_sinks,
		"run_generation": director._run_generation,
		"initial_sink_spawn_remaining": director._initial_sink_spawn_remaining,
		"initial_sink_spawn_timer": director._initial_sink_spawn_timer,
		"initial_sinks_complete": director._initial_sinks_complete,
		"reward_prior_run_state": director._reward_prior_run_state,
		"counted_delivery_request_ids": director._counted_delivery_request_ids.duplicate(),
		"spawn": {
			"next_spawn_in": spawn.next_spawn_in if spawn != null else 0.0,
			"spawn_retry_in": spawn.spawn_retry_in if spawn != null else 0.0,
			"spawn_interval_index": spawn.spawn_interval_index if spawn != null else 0,
			"queued_sink_tier": spawn.queued_sink_tier if spawn != null else 0,
			"queued_sink_revision": spawn.queued_sink_revision if spawn != null else 0,
			"scheduled_interval": spawn.scheduled_interval if spawn != null else 0.0,
			"retry_interval": spawn.retry_interval if spawn != null else 0.0,
		},
	}


static func _restore_session(director, data: Dictionary) -> void:
	if data.is_empty():
		return
	director._peak_active_sinks = int(data.get("peak_active_sinks", 0))
	director._run_generation = int(data.get("run_generation", director._run_generation))
	director._initial_sink_spawn_remaining = int(data.get("initial_sink_spawn_remaining", 0))
	director._initial_sink_spawn_timer = float(data.get("initial_sink_spawn_timer", 0.0))
	director._initial_sinks_complete = bool(data.get("initial_sinks_complete", true))
	director._reward_prior_run_state = int(data.get("reward_prior_run_state", director._reward_prior_run_state))
	var counted: Dictionary = {}
	var counted_raw = data.get("counted_delivery_request_ids", {})
	if typeof(counted_raw) == TYPE_DICTIONARY:
		for key in counted_raw.keys():
			counted[int(key)] = true
	director._counted_delivery_request_ids = counted
	var spawn_data: Dictionary = data.get("spawn", {})
	var spawn = director._spawn_system
	if spawn != null and not spawn_data.is_empty():
		spawn.next_spawn_in = float(spawn_data.get("next_spawn_in", 0.0))
		spawn.spawn_retry_in = float(spawn_data.get("spawn_retry_in", 0.0))
		spawn.spawn_interval_index = int(spawn_data.get("spawn_interval_index", 0))
		spawn.queued_sink_tier = int(spawn_data.get("queued_sink_tier", 0))
		spawn.queued_sink_revision = int(spawn_data.get("queued_sink_revision", 0))
		spawn.scheduled_interval = float(spawn_data.get("scheduled_interval", 0.0))
		spawn.retry_interval = float(spawn_data.get("retry_interval", 0.0))


static func _capture_map(director) -> Dictionary:
	var map_runtime = director._map_runtime() if director.has_method("_map_runtime") else null
	if map_runtime == null:
		var tree = Engine.get_main_loop()
		if tree is SceneTree:
			map_runtime = tree.root.get_node_or_null("/root/MapRuntime")
	if map_runtime == null or not map_runtime.active:
		return {}
	var zones: Array = []
	for zone_id in map_runtime._active_zone_ids:
		zones.append(String(zone_id))
	return {
		"expansion_stage": int(map_runtime.get_expansion_stage()),
		"active_zone_ids": zones,
	}


static func _restore_map(director, data: Dictionary) -> void:
	if data.is_empty():
		return
	var map_runtime = director._map_runtime() if director.has_method("_map_runtime") else null
	if map_runtime == null:
		var tree = Engine.get_main_loop()
		if tree is SceneTree:
			map_runtime = tree.root.get_node_or_null("/root/MapRuntime")
	if map_runtime == null or not map_runtime.active:
		return
	if map_runtime.has_method("restore_expansion_stage"):
		map_runtime.restore_expansion_stage(int(data.get("expansion_stage", 0)))
	var zones: Array[StringName] = []
	for zone_id in data.get("active_zone_ids", []):
		zones.append(StringName(String(zone_id)))
	map_runtime.set_active_zones(zones)


static func _capture_simulation(sim) -> Dictionary:
	return {
		"graph": _capture_graph(sim.graph),
		"generators": _capture_generators(sim),
		"transformers": _capture_transformers(sim),
		"sinks": _capture_sinks(sim),
		"generator_system": _capture_generator_system(sim),
		"transformer_system": _capture_transformer_system(sim),
		"dispatcher": _capture_dispatcher(sim),
		"packets": _capture_packets(sim),
		"upgrade_state": sim.upgrade_service.to_dictionary() if sim.upgrade_service != null else {},
	}


static func _restore_simulation(sim, data: Dictionary) -> bool:
	if typeof(data) != TYPE_DICTIONARY or data.is_empty():
		return false
	if not _restore_graph(sim.graph, data.get("graph", {})):
		return false
	_restore_entities(sim, data)
	_restore_generators(sim, data.get("generators", []))
	_restore_transformers(sim, data.get("transformers", []))
	_restore_sinks(sim, data.get("sinks", {}))
	_restore_generator_system(sim, data.get("generator_system", {}))
	_restore_transformer_system(sim, data.get("transformer_system", {}))
	_restore_dispatcher(sim, data.get("dispatcher", {}))
	_restore_packets(sim, data.get("packets", {}))
	if sim.upgrade_service != null and data.has("upgrade_state"):
		sim.upgrade_service.load_from_dictionary(data["upgrade_state"])
	_rebuild_visuals(sim)
	return true


static func _capture_graph(graph) -> Dictionary:
	if graph == null:
		return {}
	var nodes: Array = []
	for node_id in graph.get_all_node_ids():
		var node = graph.get_node(node_id)
		if node == null:
			continue
		nodes.append({
			"id": int(node.get_id()),
			"kind": int(node.get_kind()),
			"cell": cell_to_array(node.get_anchor_cell()),
		})
	var edges: Array = []
	for edge_id in graph.get_all_edge_ids():
		var edge = graph.get_edge(edge_id)
		if edge == null:
			continue
		var path: Array = []
		for cell in edge.get_grid_path():
			path.append(cell_to_array(cell))
		edges.append({
			"id": int(edge.get_id()),
			"from": int(edge.get_from_node_id()),
			"to": int(edge.get_to_node_id()),
			"path": path,
			"wire_type": int(edge.get_wire_type()),
			"connection_id": int(edge.get_connection_id()) if edge.has_method("get_connection_id") else int(edge.get_id()),
		})
	return {
		"next_node_id": int(graph.get_next_node_id()),
		"next_edge_id": int(graph.get_next_edge_id()),
		"topology_revision": int(graph.get_topology_revision()),
		"nodes": nodes,
		"edges": edges,
	}


static func _restore_graph(graph, data: Dictionary) -> bool:
	if graph == null or data.is_empty():
		return false
	if not data.has("nodes") or not data.has("edges"):
		return false
	graph.restore_from_snapshot(data)
	return graph.get_all_node_ids().size() == (data.get("nodes", []) as Array).size()


static func _capture_generators(sim) -> Array:
	var entries: Array = []
	if sim.generators == null:
		return entries
	for node_id in sim.generators.get_generator_node_ids():
		var runtime = sim.generators.get_runtime(node_id)
		if runtime == null:
			continue
		entries.append({
			"node_id": int(runtime.generator_node_id),
			"producible_tiers": runtime.producible_tiers.duplicate(),
			"enabled": runtime.enabled,
			"production_slot_count": runtime.production_slot_count,
			"is_universal": runtime.is_universal,
			"dedicated_tier": runtime.dedicated_tier,
		})
	return entries


static func _restore_generators(sim, entries: Array) -> void:
	if sim.generators == null:
		return
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var node_id: int = int(entry.get("node_id", -1))
		if node_id <= 0:
			continue
		var tiers: Array[int] = ints_from(entry.get("producible_tiers", []))
		sim.generators.register_generator(
			node_id,
			tiers,
			bool(entry.get("enabled", true)),
			int(entry.get("production_slot_count", 1)),
			bool(entry.get("is_universal", false)),
			int(entry.get("dedicated_tier", 0)),
		)
		if sim.generator_system != null:
			sim.generator_system.on_generator_registered(
				node_id,
				int(entry.get("production_slot_count", 1)),
			)


static func _capture_transformers(sim) -> Array:
	var entries: Array = []
	if sim.transformers == null:
		return entries
	for node_id in sim.transformers.get_transformer_node_ids():
		var runtime = sim.transformers.get_runtime(node_id)
		if runtime == null:
			continue
		entries.append({
			"node_id": int(runtime.transformer_node_id),
			"input_tier": runtime.input_tier,
			"output_tier": runtime.output_tier,
			"enabled": runtime.enabled,
			"input_queue_capacity": runtime.input_queue_capacity,
			"processing_slot_count": runtime.processing_slot_count,
			"output_buffer_capacity": runtime.output_buffer_capacity,
			"is_generic": runtime.is_generic,
			"direction": runtime.direction,
		})
	return entries


static func _restore_transformers(sim, entries: Array) -> void:
	if sim.transformers == null:
		return
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var node_id: int = int(entry.get("node_id", -1))
		if node_id <= 0:
			continue
		if bool(entry.get("is_generic", false)):
			sim.transformers.register_generic_transformer(
				node_id,
				int(entry.get("direction", 0)),
				bool(entry.get("enabled", true)),
				int(entry.get("input_queue_capacity", 3)),
				int(entry.get("processing_slot_count", 1)),
				int(entry.get("output_buffer_capacity", 1)),
			)
		else:
			sim.transformers.register_transformer(
				node_id,
				int(entry.get("input_tier", 1)),
				int(entry.get("output_tier", 2)),
				bool(entry.get("enabled", true)),
				int(entry.get("input_queue_capacity", 3)),
				int(entry.get("processing_slot_count", 1)),
				int(entry.get("output_buffer_capacity", 1)),
			)
		if sim.transformer_system != null:
			sim.transformer_system.on_transformer_registered(node_id)


static func _capture_sinks(sim) -> Dictionary:
	if sim.sinks == null:
		return {}
	var runtimes: Array = []
	for sink_id in sim.sinks.get_all_sink_node_ids():
		var data: Dictionary = sim.sinks.runtime_to_dictionary(sink_id)
		var runtime = sim.sinks.get_runtime_state(sink_id)
		if runtime != null:
			data["awaiting_first_demand"] = runtime.awaiting_first_demand
			data["pending_first_request_deadline"] = runtime.pending_first_request_deadline
		runtimes.append(data)
	var requests: Array = []
	for request_id in sim.sinks.get_request_history():
		var request = sim.sinks.get_request(request_id)
		if request == null:
			continue
		requests.append({
			"request_id": request.request_id,
			"sink_node_id": request.sink_node_id,
			"required_energy_tier": request.required_energy_tier,
			"created_at_sim_time": request.created_at_sim_time,
			"failure_deadline_sim_time": request.failure_deadline_sim_time,
			"state": int(request.state),
			"assigned_route_id": request.assigned_route_id,
			"assigned_generator_node_id": request.assigned_generator_node_id,
			"assigned_packet_id": request.assigned_packet_id,
			"delivered_energy_tier": request.delivered_energy_tier,
			"slot_index": request.slot_index,
		})
	return {
		"sim_time": sim.sinks._sim_time,
		"next_request_id": sim.sinks._next_request_id,
		"run_grace_active": sim.sinks.run_grace_active,
		"phase_powered_duration_multiplier": sim.sinks._phase_powered_duration_multiplier,
		"phase_request_deadline_multiplier": sim.sinks._phase_request_deadline_multiplier,
		"runtimes": runtimes,
		"requests": requests,
		"request_history": sim.sinks.get_request_history().duplicate(),
	}


static func _restore_sinks(sim, data: Dictionary) -> void:
	if sim.sinks == null or data.is_empty():
		return
	sim.sinks.restore_snapshot(data)


static func _capture_generator_system(sim) -> Dictionary:
	if sim.generator_system == null:
		return {}
	return sim.generator_system.capture_snapshot()


static func _restore_generator_system(sim, data: Dictionary) -> void:
	if sim.generator_system == null or data.is_empty():
		return
	sim.generator_system.restore_snapshot(data)


static func _capture_transformer_system(sim) -> Dictionary:
	if sim.transformer_system == null:
		return {}
	return sim.transformer_system.capture_snapshot()


static func _restore_transformer_system(sim, data: Dictionary) -> void:
	if sim.transformer_system == null or data.is_empty():
		return
	sim.transformer_system.restore_snapshot(data)


static func _capture_dispatcher(sim) -> Dictionary:
	if sim.dispatcher == null:
		return {}
	return sim.dispatcher.capture_snapshot()


static func _restore_dispatcher(sim, data: Dictionary) -> void:
	if sim.dispatcher == null or data.is_empty():
		return
	sim.dispatcher.restore_snapshot(data)


static func _capture_packets(sim) -> Dictionary:
	if sim.packet_system == null:
		return {}
	return sim.packet_system.capture_snapshot()


static func _restore_packets(sim, data: Dictionary) -> void:
	if sim.packet_system == null or data.is_empty():
		return
	sim.packet_system.restore_snapshot(data)


static func _restore_entities(sim, data: Dictionary) -> void:
	var tree = Engine.get_main_loop()
	if tree == null or not (tree is SceneTree):
		return
	var grid = tree.root.get_node_or_null("/root/GridManager")
	if grid == null or sim.graph == null:
		return
	var generators: Dictionary = {}
	for entry in data.get("generators", []):
		if typeof(entry) == TYPE_DICTIONARY:
			generators[int(entry.get("node_id", -1))] = entry
	var transformers: Dictionary = {}
	for entry in data.get("transformers", []):
		if typeof(entry) == TYPE_DICTIONARY:
			transformers[int(entry.get("node_id", -1))] = entry
	var sink_by_id: Dictionary = {}
	var sink_data: Dictionary = data.get("sinks", {})
	for runtime_data in sink_data.get("runtimes", []):
		if typeof(runtime_data) == TYPE_DICTIONARY:
			sink_by_id[int(runtime_data.get("sink_node_id", -1))] = runtime_data
	for node_id in sim.graph.get_all_node_ids():
		var node = sim.graph.get_node(node_id)
		if node == null:
			continue
		var kind: int = int(node.get_kind())
		var cell: Vector3i = node.get_anchor_cell()
		if kind == GraphNodeKind.Kind.GENERATOR:
			var entity = PowerSourceScene.instantiate()
			var gen_data: Dictionary = generators.get(node_id, {})
			entity.is_universal = bool(gen_data.get("is_universal", entity.is_universal))
			entity.supply_tier = int(gen_data.get("dedicated_tier", entity.supply_tier))
			entity.production_slot_count = int(gen_data.get("production_slot_count", 1))
			grid.add_entity(cell, entity)
		elif kind == GraphNodeKind.Kind.SINK:
			var entity = PowerSinkScene.instantiate()
			var sink_entry: Dictionary = sink_by_id.get(node_id, {})
			entity.demand_tier = int(sink_entry.get("required_energy_tier", 1))
			entity.visual_tier = int(sink_entry.get("visual_tier", entity.demand_tier))
			grid.add_entity(cell, entity)
		elif kind == GraphNodeKind.Kind.TRANSFORMER:
			var entity = TransformerScene.instantiate()
			var xf_data: Dictionary = transformers.get(node_id, {})
			entity.input_tier = int(xf_data.get("input_tier", 1))
			entity.output_tier = int(xf_data.get("output_tier", 2))
			entity.is_generic = bool(xf_data.get("is_generic", false))
			entity.direction = int(xf_data.get("direction", entity.direction))
			grid.add_entity(cell, entity)


static func _rebuild_visuals(sim) -> void:
	if sim.placement != null and sim.placement.has_method("rebuild_visuals_from_graph"):
		sim.placement.rebuild_visuals_from_graph()


static func _restore_packet_visuals(sim) -> void:
	if sim.packet_system == null:
		return
	var visual_sync = sim.packet_system._visual_sync
	if visual_sync == null:
		return
	for packet_id in sim.packet_system._packets.keys():
		visual_sync.create_visual_for_packet(int(packet_id))


static func cell_to_array(cell: Vector3i) -> Array:
	return [cell.x, cell.y, cell.z]


static func array_to_cell(value) -> Vector3i:
	if value is Vector3i:
		return value
	if value is Array and value.size() >= 2:
		var z: int = int(value[2]) if value.size() > 2 else 0
		return Vector3i(int(value[0]), int(value[1]), z)
	return Vector3i.ZERO


static func ints_from(value) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		for item in value:
			out.append(int(item))
	return out
