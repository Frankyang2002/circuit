extends RefCounted
class_name BuildingPlacementService

const GraphNodeKind = preload("graph/graph_node_kind.gd")
const GraphOpResult = preload("graph/graph_op_result.gd")
const PowerSourceScene = preload("res://scenes/Entities/PowerSource/PowerSource.tscn")
const TransformerScene = preload("res://scenes/Entities/transformer/transformer.tscn")

var _sim = null


func configure(level_simulation) -> void:
	_sim = level_simulation


func can_place_at(cell: Vector3i, slot_id: String) -> Dictionary:
	if _sim == null or _sim.upgrade_service == null:
		return {"ok": false, "reason": "no_sim"}
	if not _sim.upgrade_service.has_inventory_for_slot(slot_id):
		return {"ok": false, "reason": "no_inventory"}
	var grid = _get_grid_manager()
	if grid == null:
		return {"ok": false, "reason": "no_grid"}
	if grid.has_method("is_base_cell_in_bounds") and not grid.is_base_cell_in_bounds(cell):
		return {"ok": false, "reason": "out_of_bounds"}
	if not grid.grid.has(cell):
		return {"ok": false, "reason": "out_of_bounds"}
	if cell.z != GameState.BASE:
		return {"ok": false, "reason": "wrong_layer"}
	if grid.get_infrastructure(cell) != null:
		return {"ok": false, "reason": "occupied"}
	if _is_protected_cell(cell):
		return {"ok": false, "reason": "protected_cell"}
	if _sim.graph != null and _sim.graph.get_node_at_cell(cell) != null:
		return {"ok": false, "reason": "graph_occupied"}
	return {"ok": true, "reason": ""}


func commit_place(cell: Vector3i, slot_id: String) -> Dictionary:
	var preview: Dictionary = can_place_at(cell, slot_id)
	if not preview.get("ok", false):
		return preview
	if not _sim.upgrade_service.consume_inventory_for_slot(slot_id):
		return {"ok": false, "reason": "consume_failed"}
	var entity: Entity = _spawn_entity_for_slot(slot_id)
	if entity == null:
		_sim.upgrade_service.refund_inventory_for_slot(slot_id)
		return {"ok": false, "reason": "spawn_failed"}
	entity.placed_from_inventory = true
	entity.inventory_slot_id = slot_id
	var grid = _get_grid_manager()
	grid.add_entity(cell, entity)
	return {"ok": true, "reason": "", "entity": entity}


func reclaim_building(entity: Entity) -> Dictionary:
	if entity == null or not entity.placed_from_inventory:
		return {"ok": false, "reason": "not_reclaimable"}
	if entity.inventory_slot_id.is_empty():
		return {"ok": false, "reason": "missing_slot"}
	if _sim == null or _sim.binding == null or _sim.graph == null:
		return {"ok": false, "reason": "no_sim"}
	var node_id: int = _sim.binding.get_node_id(entity)
	if node_id <= 0:
		return {"ok": false, "reason": "unbound"}
	if (
		_sim.graph.get_outgoing_edge_ids(node_id).size() > 0
		or _sim.graph.get_incoming_edge_ids(node_id).size() > 0
	):
		return {"ok": false, "reason": "still_connected"}
	var slot_id: String = entity.inventory_slot_id
	_sim.unregister_infrastructure(entity)
	_sim.graph.remove_node(node_id)
	var grid = _get_grid_manager()
	if grid != null:
		grid.remove_entity(entity)
		if entity.get_parent() == grid:
			grid.remove_child(entity)
	entity.queue_free()
	if not _sim.upgrade_service.refund_inventory_for_slot(slot_id):
		return {"ok": false, "reason": "refund_failed"}
	return {"ok": true, "reason": "", "slot_id": slot_id}


func is_reclaimable(entity: Entity) -> bool:
	return entity != null and entity.placed_from_inventory and not entity.inventory_slot_id.is_empty()


func _spawn_entity_for_slot(slot_id: String) -> Entity:
	match slot_id:
		"universal_generator":
			var generator = PowerSourceScene.instantiate() as PowerSource
			generator.configure_generator_visual(true, 0)
			generator.production_slot_count = 1
			return generator
		"transformer_up":
			var step_up = TransformerScene.instantiate() as Transformer
			step_up.set_transformation(1, 2)
			return step_up
		"transformer_down":
			var step_down = TransformerScene.instantiate() as Transformer
			step_down.set_transformation(2, 1)
			return step_down
		_:
			if slot_id.begins_with("generator_t"):
				var tier: int = int(slot_id.substr("generator_t".length()))
				var dedicated = PowerSourceScene.instantiate() as PowerSource
				dedicated.configure_generator_visual(false, tier)
				dedicated.production_slot_count = 1
				return dedicated
	return null


func _is_protected_cell(cell: Vector3i) -> bool:
	if _sim == null or _sim.run_director == null or _sim.run_director.config == null:
		return false
	return cell == _sim.run_director.config.get_starting_generator_cell()


func _get_grid_manager():
	return _sim.get_node_or_null("/root/GridManager") if _sim != null else null
