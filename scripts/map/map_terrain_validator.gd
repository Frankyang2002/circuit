extends RefCounted
class_name MapTerrainValidator

const MapDefinitionScript = preload("map_definition.gd")
const TerrainTypeScript = preload("terrain_type.gd")


static func validate(map_def: MapDefinition, map_name: String = "") -> Dictionary:
	var label := map_name if not map_name.is_empty() else String(map_def.map_id if map_def != null else "unknown")
	if map_def == null:
		return _fail(label, Vector2i.ZERO, "map_is_null")
	map_def.sync_playable_bounds_from_grid()
	if map_def.playable_size.x <= 0 or map_def.playable_size.y <= 0:
		return _fail(label, Vector2i.ZERO, "playable_size_invalid")
	for cell in map_def.river_cells:
		if not _cell_inside_playable(map_def, cell):
			return _fail(label, cell, "river_outside_playable")
	return {"ok": true}


static func validate_starting_entity(map_def: MapDefinition, cell: Vector2i, map_name: String = "") -> Dictionary:
	var label := map_name if not map_name.is_empty() else String(map_def.map_id)
	if not _cell_inside_playable(map_def, cell):
		return _fail(label, cell, "entity_outside_playable")
	if cell in map_def.river_cells:
		return _fail(label, cell, "entity_on_river")
	return {"ok": true}


static func _cell_inside_playable(map_def: MapDefinition, cell: Vector2i) -> bool:
	map_def.sync_playable_bounds_from_grid()
	var min_cell := map_def.get_playable_min_cell()
	var max_cell := map_def.get_playable_max_cell()
	return (
		cell.x >= min_cell.x
		and cell.x <= max_cell.x
		and cell.y >= min_cell.y
		and cell.y <= max_cell.y
	)


static func _fail(map_name: String, cell: Vector2i, reason: String) -> Dictionary:
	return {
		"ok": false,
		"map": map_name,
		"cell": cell,
		"reason": reason,
	}
