extends RefCounted
## Removes sink entities from the grid using demolish tokens.
class_name SinkDemolishService

var _sim = null


func configure(level_simulation) -> void:
	_sim = level_simulation


func can_demolish(entity: Entity) -> bool:
	if entity == null or not (entity is PowerSink):
		return false
	if entity.is_starting_sink:
		return false
	return true


func try_demolish(entity: Entity) -> Dictionary:
	if _sim == null or _sim.upgrade_service == null:
		return {"ok": false, "reason": "no_sim"}
	if not can_demolish(entity):
		return {"ok": false, "reason": "invalid_target"}
	if not _sim.upgrade_service.consume_inventory_for_slot("demolish"):
		return {"ok": false, "reason": "no_tokens"}
	var node_id: int = _sim.binding.get_node_id(entity) if _sim.binding != null else -1
	if node_id <= 0:
		_sim.upgrade_service.inventory.grant_demolish_tokens(1)
		return {"ok": false, "reason": "unbound"}

	var request_id: int = _sim.sinks.get_active_request_id(node_id) if _sim.sinks != null else -1
	if request_id > 0 and _sim.dispatcher != null:
		_sim.dispatcher.release_committed_request(request_id, "sink_demolished")

	if _sim.placement != null and _sim.placement.has_method("destroy_incident_edge_visuals_for_node"):
		_sim.placement.destroy_incident_edge_visuals_for_node(node_id)

	_sim.unregister_infrastructure(entity)
	if _sim.graph != null and _sim.graph.has_node(node_id):
		_sim.graph.remove_node(node_id)

	var grid = _get_grid_manager()
	if grid != null:
		grid.remove_entity(entity)
		if entity.get_parent() == grid:
			grid.remove_child(entity)
	entity.queue_free()

	if _sim.run_director != null and _sim.run_director.has_method("_sync_failure_count"):
		_sim.run_director._sync_failure_count()
	if _sim.has_method("notify_topology_changed"):
		_sim.notify_topology_changed()

	return {"ok": true, "reason": "", "node_id": node_id}


func _get_grid_manager():
	return _sim.get_node_or_null("/root/GridManager") if _sim != null else null
