extends RefCounted
## Tile-by-tile zone placement. Zones restrict sink spawn tier; replace-only, no refund.
class_name ZonePlacementService

const EnergyTier = preload("../sim/energy/energy_tier.gd")
const MapRuntimeAccess = preload("../map/map_runtime_access.gd")
const UpgradeStateScript = preload("../upgrades/upgrade_state.gd")

signal zone_changed(cell: Vector3i, tier: int)
signal zones_changed()

var _sim = null
var _bulk_depth: int = 0
var _bulk_dirty: bool = false


func configure(level_simulation) -> void:
	_sim = level_simulation


func can_place_at(cell: Vector3i, tier: int) -> Dictionary:
	if _sim == null or _sim.upgrade_service == null:
		return {"ok": false, "reason": "no_sim"}
	if not EnergyTier.is_valid(tier):
		return {"ok": false, "reason": "invalid_tier"}
	var grid = _get_grid_manager()
	if grid == null:
		return {"ok": false, "reason": "no_grid"}
	if grid.has_method("is_base_cell_in_bounds") and not grid.is_base_cell_in_bounds(cell):
		return {"ok": false, "reason": "out_of_bounds"}
	if not grid.grid.has(cell):
		return {"ok": false, "reason": "out_of_bounds"}
	if cell.z != GameState.BASE:
		return {"ok": false, "reason": "wrong_layer"}
	if _is_protected_cell(cell):
		return {"ok": false, "reason": "protected_cell"}
	if _has_blocking_infrastructure(cell):
		return {"ok": false, "reason": "occupied"}
	var existing_tier: int = get_zone_tier(cell)
	if existing_tier == tier:
		return {"ok": false, "reason": "same_tier_zone"}
	return {"ok": true, "reason": ""}


func cells_in_rectangle(anchor: Vector3i, end: Vector3i) -> Array[Vector3i]:
	var bounds: Dictionary = _normalize_rectangle(anchor, end)
	var cells: Array[Vector3i] = []
	for x in range(bounds["min_x"], bounds["max_x"] + 1):
		for y in range(bounds["min_y"], bounds["max_y"] + 1):
			cells.append(Vector3i(x, y, GameState.BASE))
	return cells


func evaluate_rectangle(anchor: Vector3i, end: Vector3i, tier: int) -> Dictionary:
	var cells: Array[Vector3i] = cells_in_rectangle(anchor, end)
	var valid_cells: Array[Vector3i] = []
	var invalid_count: int = 0
	for cell in cells:
		if can_place_at(cell, tier).get("ok", false):
			valid_cells.append(cell)
		else:
			invalid_count += 1
	var available_tokens: int = 0
	if _sim != null and _sim.upgrade_service != null:
		available_tokens = _sim.upgrade_service.inventory.get_zone_token_count(tier)
	return {
		"cells": cells,
		"valid_cells": valid_cells,
		"valid_count": valid_cells.size(),
		"invalid_count": invalid_count,
		"available_tokens": available_tokens,
		"placeable_count": mini(valid_cells.size(), available_tokens),
	}


func commit_rectangle(anchor: Vector3i, end: Vector3i, tier: int) -> Dictionary:
	var evaluation: Dictionary = evaluate_rectangle(anchor, end, tier)
	var valid_cells: Array = evaluation.get("valid_cells", [])
	if valid_cells.is_empty():
		return {"ok": false, "reason": "no_valid_cells", "placed_count": 0}
	var slot_id: String = _slot_id_for_tier(tier)
	var placed_count: int = 0
	for cell in valid_cells:
		if not _sim.upgrade_service.has_inventory_for_slot(slot_id):
			break
		if not _sim.upgrade_service.consume_inventory_for_slot(slot_id):
			break
		_sim.upgrade_service.state.set_zone_tier(cell, tier)
		_emit_zone_cell(cell, tier)
		placed_count += 1
	if placed_count > 0:
		_emit_zones_changed()
	return {
		"ok": placed_count > 0,
		"reason": "" if placed_count > 0 else "consume_failed",
		"placed_count": placed_count,
		"requested_count": valid_cells.size(),
	}


func commit_place(cell: Vector3i, tier: int) -> Dictionary:
	return commit_rectangle(cell, cell, tier)


func get_zone_tier(cell: Vector3i) -> int:
	if _sim == null or _sim.upgrade_service == null:
		return 0
	return _sim.upgrade_service.state.get_zone_tier(cell)


func get_base_zone_tier(cell: Vector3i) -> int:
	if _sim == null or _sim.upgrade_service == null:
		return 0
	return _sim.upgrade_service.state.get_base_zone_tier(cell)


## Places a tier zone on the sink's tile (no inventory cost).
func apply_sink_spawn_zone(sink_cell: Vector3i, tier: int) -> bool:
	return apply_authored_zone(sink_cell, tier)


func apply_authored_zone(cell: Vector3i, tier: int) -> bool:
	if _sim == null or _sim.upgrade_service == null:
		return false
	if not EnergyTier.is_zone_visual_tier(tier):
		return false
	var grid = _get_grid_manager()
	if grid == null:
		return false
	if grid.has_method("has_cell") and not grid.has_cell(cell):
		return false
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active and not map_runtime.is_cell_in_maximum_map(Vector2i(cell.x, cell.y)):
		return false
	_sim.upgrade_service.state.set_zone_tier(cell, tier)
	_emit_zone_cell(cell, tier)
	_emit_zones_changed()
	return true


func apply_infrastructure_zone(node_id: int, cell: Vector3i, tier: int) -> bool:
	if _sim == null or _sim.upgrade_service == null:
		return false
	if node_id <= 0 or not EnergyTier.is_zone_visual_tier(tier):
		return false
	_sim.upgrade_service.state.set_infrastructure_zone(node_id, cell, tier)
	_emit_zone_cell(cell, get_zone_tier(cell))
	_emit_zones_changed()
	return true


func clear_infrastructure_zone(node_id: int) -> bool:
	if _sim == null or _sim.upgrade_service == null:
		return false
	var key: String = String(_sim.upgrade_service.state.infrastructure_zone_cell_by_node.get(node_id, ""))
	if not _sim.upgrade_service.state.clear_infrastructure_zone(node_id):
		return false
	var cell: Vector3i = UpgradeStateScript.cell_from_key(key) if key != "" else Vector3i.ZERO
	_emit_zone_cell(cell, get_zone_tier(cell))
	_emit_zones_changed()
	return true


func apply_authored_map_zones(map_def) -> int:
	if map_def == null:
		return 0
	begin_bulk_zone_update()
	var placed: int = 0
	for tier_zone in map_def.tier_zone_cells:
		if tier_zone == null:
			continue
		var cell := Vector3i(tier_zone.cell_x, tier_zone.cell_y, GameState.BASE)
		if apply_authored_zone(cell, tier_zone.tier):
			placed += 1
	end_bulk_zone_update()
	return placed


func clear_zone_at(cell: Vector3i) -> bool:
	if _sim == null or _sim.upgrade_service == null:
		return false
	if get_base_zone_tier(cell) <= 0:
		return false
	_sim.upgrade_service.state.set_zone_tier(cell, 0)
	_emit_zone_cell(cell, get_zone_tier(cell))
	_emit_zones_changed()
	return true


func begin_bulk_zone_update() -> void:
	_bulk_depth += 1


func end_bulk_zone_update() -> void:
	_bulk_depth = maxi(_bulk_depth - 1, 0)
	if _bulk_depth > 0:
		return
	if not _bulk_dirty:
		return
	_bulk_dirty = false
	zones_changed.emit()


func _emit_zone_cell(cell: Vector3i, tier: int) -> void:
	if _bulk_depth > 0:
		_bulk_dirty = true
		return
	zone_changed.emit(cell, tier)


func _emit_zones_changed() -> void:
	if _bulk_depth > 0:
		_bulk_dirty = true
		return
	zones_changed.emit()


func _normalize_rectangle(anchor: Vector3i, end: Vector3i) -> Dictionary:
	return {
		"min_x": mini(anchor.x, end.x),
		"max_x": maxi(anchor.x, end.x),
		"min_y": mini(anchor.y, end.y),
		"max_y": maxi(anchor.y, end.y),
	}


func _has_blocking_infrastructure(cell: Vector3i) -> bool:
	var grid = _get_grid_manager()
	if grid == null:
		return false
	var entity = grid.get_infrastructure(cell)
	if entity == null:
		return false
	return not (entity is Wire)


func _is_protected_cell(cell: Vector3i) -> bool:
	if _sim == null or _sim.run_director == null or _sim.run_director.config == null:
		return false
	return _sim.run_director.config.is_starting_infrastructure_cell(cell)


func _slot_id_for_tier(tier: int) -> String:
	return "zone_t%d" % tier


func _get_grid_manager():
	return _sim.get_node_or_null("/root/GridManager") if _sim != null else null
