extends RefCounted
## Generic Remover: sinks (no refund), or manually placed generators/transformers (refund item).
class_name SinkDemolishService

const SinkState = preload("sink/sink_state.gd")

var _sim = null


func configure(level_simulation) -> void:
	_sim = level_simulation


func can_demolish(entity: Entity) -> bool:
	if entity == null:
		return false
	if entity is PowerSink:
		return _can_demolish_sink(entity)
	if _is_placed_generator_or_transformer(entity):
		return _can_demolish_placed_building(entity)
	return false


func try_demolish(entity: Entity) -> Dictionary:
	if _sim == null or _sim.upgrade_service == null:
		return {"ok": false, "reason": "no_sim"}
	if not can_demolish(entity):
		return {"ok": false, "reason": "invalid_target"}
	if not _sim.upgrade_service.consume_inventory_for_slot("demolish"):
		return {"ok": false, "reason": "no_tokens"}
	if entity is PowerSink:
		return _demolish_sink(entity)
	return _demolish_placed_building(entity)


func _is_placed_generator_or_transformer(entity: Entity) -> bool:
	if entity is PowerSource or entity is Transformer:
		return true
	var slot_id: String = entity.inventory_slot_id
	return (
		slot_id.begins_with("generator_t")
		or slot_id == "universal_generator"
		or slot_id.begins_with("transformer_")
	)


func _can_demolish_sink(entity: Entity) -> bool:
	if entity.is_starting_sink:
		return false
	if _sim == null or _sim.binding == null or _sim.sinks == null:
		return true
	var node_id: int = _sim.binding.get_node_id(entity)
	if node_id <= 0:
		return false
	var runtime = _sim.sinks.get_runtime_state(node_id)
	if runtime == null:
		return false
	if runtime.state == SinkState.State.SPAWN_ANIMATING:
		return false
	return true


func _can_demolish_placed_building(entity: Entity) -> bool:
	if entity.is_fixed_infrastructure:
		return false
	if not entity.placed_from_inventory:
		return false
	if entity.inventory_slot_id.is_empty():
		return false
	return true


func _demolish_sink(entity: Entity) -> Dictionary:
	var node_id: int = _sim.binding.get_node_id(entity) if _sim.binding != null else -1
	if node_id <= 0:
		_sim.upgrade_service.inventory.grant_demolish_tokens(1)
		return {"ok": false, "reason": "unbound"}

	var request_id: int = _sim.sinks.get_active_request_id(node_id) if _sim.sinks != null else -1
	if request_id > 0 and _sim.dispatcher != null:
		_sim.dispatcher.release_committed_request(request_id, "sink_demolished")

	var sink_cell: Vector3i = entity.grid_position
	if _sim.placement != null and _sim.placement.has_method("dismantle_incident_edges_for_node"):
		_sim.placement.dismantle_incident_edges_for_node(node_id, "sink_demolished")
	if _sim.zone_placement != null:
		_sim.zone_placement.clear_zone_at(sink_cell)

	_remove_entity_from_world(entity, node_id)
	if _sim.run_director != null and _sim.run_director.has_method("_sync_failure_count"):
		_sim.run_director._sync_failure_count()
	if _sim.has_method("notify_topology_changed"):
		_sim.notify_topology_changed()
	return {"ok": true, "reason": "", "node_id": node_id}


func _demolish_placed_building(entity: Entity) -> Dictionary:
	var node_id: int = _sim.binding.get_node_id(entity) if _sim.binding != null else -1
	if node_id <= 0:
		_sim.upgrade_service.inventory.grant_demolish_tokens(1)
		return {"ok": false, "reason": "unbound"}
	var slot_id: String = entity.inventory_slot_id
	if _sim.placement != null and _sim.placement.has_method("dismantle_incident_edges_for_node"):
		_sim.placement.dismantle_incident_edges_for_node(node_id, "building_removed")
	if _sim.zone_placement != null:
		_sim.zone_placement.clear_infrastructure_zone(node_id)
	_remove_entity_from_world(entity, node_id)
	if not _sim.upgrade_service.refund_inventory_for_slot(slot_id):
		_sim.upgrade_service.inventory.grant_demolish_tokens(1)
		return {"ok": false, "reason": "refund_failed"}
	if _sim.has_method("notify_topology_changed"):
		_sim.notify_topology_changed()
	return {"ok": true, "reason": "", "node_id": node_id, "slot_id": slot_id}


func _remove_entity_from_world(entity: Entity, node_id: int) -> void:
	_sim.unregister_infrastructure(entity)
	if _sim.graph != null and _sim.graph.has_node(node_id):
		_sim.graph.remove_node(node_id)
	var grid = _get_grid_manager()
	if grid != null:
		grid.remove_entity(entity)
		if entity.get_parent() == grid:
			grid.remove_child(entity)
	entity.queue_free()


func _get_grid_manager():
	return _sim.get_node_or_null("/root/GridManager") if _sim != null else null
