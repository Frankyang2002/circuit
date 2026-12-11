extends RefCounted
class_name MapTerrainValidator

const MapDefinitionScript = preload("map_definition.gd")
const TerrainTypeScript = preload("terrain_type.gd")
const ExpansionGeneratorScript = preload("expansion_generator.gd")


static func validate(map_def: MapDefinition, map_name: String = "") -> Dictionary:
	var label := map_name if not map_name.is_empty() else String(map_def.map_id if map_def != null else "unknown")
	if map_def == null:
		return _fail(label, Vector2i.ZERO, "map_is_null")
	if map_def.grid_width <= 0 or map_def.grid_height <= 0:
		return _fail(label, Vector2i.ZERO, "playable_size_invalid")
	for cell in map_def.river_cells:
		if not _cell_inside_maximum(map_def, cell):
			return _fail(label, cell, "river_outside_playable")
	for cell in map_def.ground_cells:
		if not _cell_inside_maximum(map_def, cell):
			return _fail(label, cell, "ground_outside_playable")
	for cell in map_def.generator_free_zone_cells:
		if not _cell_inside_maximum(map_def, cell):
			return _fail(label, cell, "generator_free_zone_outside_playable")
		if map_def.is_water_cell(cell):
			return _fail(label, cell, "generator_free_zone_on_water")
		if not map_def.is_land_cell(cell):
			return _fail(label, cell, "generator_free_zone_not_land")
	var stages = ExpansionGeneratorScript.build_stage_set(map_def)
	if not stages.is_monotonic():
		return _fail(label, Vector2i.ZERO, "expansion_not_monotonic")
	return {"ok": true}


static func validate_starting_entity(map_def: MapDefinition, cell: Vector2i, map_name: String = "") -> Dictionary:
	var label := map_name if not map_name.is_empty() else String(map_def.map_id)
	if not _cell_inside_stage0(map_def, cell):
		return _fail(label, cell, "entity_outside_playable")
	if map_def.is_water_cell(cell):
		return _fail(label, cell, "entity_on_river")
	return {"ok": true}


static func _cell_inside_maximum(map_def: MapDefinition, cell: Vector2i) -> bool:
	var half := map_def.get_maximum_half_extents()
	return (
		cell.x >= -half.x
		and cell.x <= half.x
		and cell.y >= -half.y
		and cell.y <= half.y
	)


static func _cell_inside_stage0(map_def: MapDefinition, cell: Vector2i) -> bool:
	var stages = ExpansionGeneratorScript.build_stage_set(map_def)
	return stages.has_cell(0, cell)


static func _fail(map_name: String, cell: Vector2i, reason: String) -> Dictionary:
	return {
		"ok": false,
		"map": map_name,
		"cell": cell,
		"reason": reason,
	}
