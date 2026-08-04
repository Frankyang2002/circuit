extends Node
## Runtime terrain lookup: playable bounds, rivers, and obstacle rules.

const MapDefinitionScript = preload("res://scripts/map/map_definition.gd")
const MapCellRulesScript = preload("res://scripts/map/map_cell_rules.gd")
const TerrainTypeScript = preload("res://scripts/map/terrain_type.gd")
const PlacementFailureReasonScript = preload("res://scripts/map/placement_failure_reason.gd")

signal map_loaded(map_definition: MapDefinition)
signal map_cleared()
signal terrain_changed(cell: Vector2i)
signal playfield_expanded(new_playable_size: Vector2i)

var active: bool = false
var map_definition: MapDefinition = null
var debug_terrain_visible: bool = false

var _playable_origin: Vector2i = Vector2i.ZERO
var _playable_size: Vector2i = Vector2i.ZERO
var _river_cells: Dictionary = {}
var _cell_rules: Dictionary = {}
var _active_zone_ids: Array[StringName] = []
var _zone_cells: Dictionary = {}


func clear() -> void:
	active = false
	map_definition = null
	_playable_origin = Vector2i.ZERO
	_playable_size = Vector2i.ZERO
	_river_cells.clear()
	_cell_rules.clear()
	_active_zone_ids.clear()
	_zone_cells.clear()
	map_cleared.emit()


func load_map(map_def: MapDefinition) -> void:
	clear()
	if map_def == null:
		return
	map_def.sync_playable_bounds_from_grid()
	map_definition = map_def
	active = true
	_playable_origin = map_def.playable_origin
	_playable_size = map_def.playable_size
	for cell in map_def.river_cells:
		_river_cells[cell] = true
	for obstacle in map_def.obstacle_cells:
		if obstacle == null:
			continue
		var obstacle_cell := Vector2i(obstacle.cell_x, obstacle.cell_y)
		var rules: MapCellRules = obstacle.rules
		if rules == null and map_def.default_obstacle_rules != null:
			rules = map_def.default_obstacle_rules
		if rules != null:
			_cell_rules[obstacle_cell] = rules.duplicate_rules()
	for zone in map_def.sink_spawn_zones:
		if zone == null:
			continue
		_zone_cells[zone.zone_id] = zone.cells.duplicate()
	map_loaded.emit(map_def)


func get_playable_origin() -> Vector2i:
	return _playable_origin


func get_playable_size() -> Vector2i:
	return _playable_size


func sync_playable_from_grid(grid) -> void:
	if not active or grid == null or not grid.has_method("get_half_extents"):
		return
	var half: Vector2i = grid.get_half_extents()
	var new_size := Vector2i(half.x * 2 + 1, half.y * 2 + 1)
	var new_origin := Vector2i(-half.x, -half.y)
	if new_size == _playable_size and new_origin == _playable_origin:
		return
	_playable_size = new_size
	_playable_origin = new_origin
	if map_definition != null:
		map_definition.grid_width = _playable_size.x
		map_definition.grid_height = _playable_size.y
		map_definition.playable_size = _playable_size
		map_definition.playable_origin = _playable_origin
	playfield_expanded.emit(_playable_size)


func is_inside_playable_grid(cell: Vector2i) -> bool:
	if _playable_size.x <= 0 or _playable_size.y <= 0:
		return false
	var min_cell := _playable_origin
	var max_cell := _playable_origin + _playable_size - Vector2i.ONE
	return (
		cell.x >= min_cell.x
		and cell.x <= max_cell.x
		and cell.y >= min_cell.y
		and cell.y <= max_cell.y
	)


func is_outside_playable_grid(cell: Vector2i) -> bool:
	return not is_inside_playable_grid(cell)


func get_terrain_type(cell: Vector2i) -> int:
	if not is_inside_playable_grid(cell):
		return TerrainTypeScript.Type.OUTSIDE
	if _river_cells.has(cell):
		return TerrainTypeScript.Type.RIVER
	return TerrainTypeScript.Type.GROUND


func is_playable_ground(cell: Vector2i) -> bool:
	return get_terrain_type(cell) == TerrainTypeScript.Type.GROUND


func is_river(cell: Vector2i) -> bool:
	return _river_cells.has(cell)


func get_river_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell in _river_cells.keys():
		cells.append(cell)
	return cells


func set_river_cell(cell: Vector2i, enabled: bool) -> Dictionary:
	if not is_inside_playable_grid(cell):
		return {
			"ok": false,
			"reason": "river_outside_playable",
			"cell": cell,
		}
	var affected: Array[Vector2i] = [cell]
	for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		var neighbor: Vector2i = cell + offset
		if is_inside_playable_grid(neighbor):
			affected.append(neighbor)
	if enabled:
		_river_cells[cell] = true
	else:
		_river_cells.erase(cell)
	if map_definition != null:
		if enabled and cell not in map_definition.river_cells:
			map_definition.river_cells.append(cell)
		elif not enabled:
			map_definition.river_cells.erase(cell)
	for affected_cell in affected:
		terrain_changed.emit(affected_cell)
	return {"ok": true, "affected": affected}


func blocks_wire(cell: Vector2i) -> bool:
	if is_outside_playable_grid(cell):
		return true
	if is_river(cell):
		return true
	return _obstacle_blocks(cell, "blocks_wires")


func blocks_entity(cell: Vector2i) -> bool:
	if is_outside_playable_grid(cell):
		return true
	if is_river(cell):
		return true
	return _obstacle_blocks(cell, "blocks_entities")


func blocks_sink_spawn(cell: Vector2i) -> bool:
	if is_outside_playable_grid(cell):
		return true
	if is_river(cell):
		return true
	return _obstacle_blocks(cell, "blocks_sink_spawn")


func blocks_power_line_endpoint(cell: Vector2i) -> bool:
	if is_outside_playable_grid(cell):
		return true
	if is_river(cell):
		return true
	return _obstacle_blocks(cell, "blocks_power_line_endpoints")


func blocks_power_line_crossing(cell: Vector2i) -> bool:
	if is_outside_playable_grid(cell):
		return true
	return _obstacle_blocks(cell, "blocks_power_line_crossing")


func path_blocked_by_wires(path: Array) -> bool:
	for cell_variant in path:
		var cell: Vector3i = cell_variant
		if blocks_wire(Vector2i(cell.x, cell.y)):
			return true
	return false


func power_line_segment_blocked(start: Vector3i, end: Vector3i) -> Dictionary:
	var start_2d := Vector2i(start.x, start.y)
	var end_2d := Vector2i(end.x, end.y)
	if blocks_power_line_endpoint(start_2d):
		return {
			"ok": false,
			"reason": "endpoint_blocked",
			"cell": start_2d,
			"failure": PlacementFailureReasonScript.Reason.RIVER_BLOCKED
			if is_river(start_2d)
			else PlacementFailureReasonScript.Reason.POWER_LINE_OUTSIDE_BOUNDS,
		}
	if blocks_power_line_endpoint(end_2d):
		return {
			"ok": false,
			"reason": "endpoint_blocked",
			"cell": end_2d,
			"failure": PlacementFailureReasonScript.Reason.RIVER_BLOCKED
			if is_river(end_2d)
			else PlacementFailureReasonScript.Reason.POWER_LINE_OUTSIDE_BOUNDS,
		}
	for cell in _cells_on_segment(start, end):
		if is_outside_playable_grid(cell):
			return {
				"ok": false,
				"reason": "outside_playable_bounds",
				"cell": cell,
				"failure": PlacementFailureReasonScript.Reason.POWER_LINE_OUTSIDE_BOUNDS,
			}
		if blocks_power_line_crossing(cell):
			return {
				"ok": false,
				"reason": "crossing_blocked",
				"cell": cell,
				"failure": PlacementFailureReasonScript.Reason.RIVER_BLOCKED,
			}
	return {"ok": true}


func placement_failure_for_cell(cell: Vector2i) -> int:
	if is_outside_playable_grid(cell):
		return PlacementFailureReasonScript.Reason.OUTSIDE_PLAYABLE_GRID
	if is_river(cell) or _obstacle_blocks(cell, "blocks_entities"):
		return PlacementFailureReasonScript.Reason.RIVER_BLOCKED
	return PlacementFailureReasonScript.Reason.NONE


func set_active_zones(zone_ids: Array[StringName]) -> void:
	_active_zone_ids = zone_ids.duplicate()


func get_active_zone_ids() -> Array[StringName]:
	return _active_zone_ids.duplicate()


func is_spawn_zone_active(cell: Vector2i) -> bool:
	if not active:
		return true
	if _active_zone_ids.is_empty():
		return true
	for zone_id in _active_zone_ids:
		var cells: Array = _zone_cells.get(zone_id, [])
		for zone_cell in cells:
			if zone_cell == cell:
				return true
	return false


func get_known_zone_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for zone_id in _zone_cells.keys():
		ids.append(zone_id)
	return ids


func get_zone_cells(zone_id: StringName) -> Array[Vector2i]:
	return (_zone_cells.get(zone_id, []) as Array).duplicate()


func get_rules_at(cell: Vector2i) -> MapCellRules:
	return _cell_rules.get(cell, null)


# Backward-compatible aliases
func blocks_wires(cell: Vector2i) -> bool:
	return blocks_wire(cell)


func blocks_entities(cell: Vector2i) -> bool:
	return blocks_entity(cell)


func blocks_power_line_endpoints(cell: Vector2i) -> bool:
	return blocks_power_line_endpoint(cell)


func _obstacle_blocks(cell: Vector2i, property: String) -> bool:
	var rules := get_rules_at(cell)
	if rules == null:
		return false
	match property:
		"blocks_wires":
			return rules.blocks_wires
		"blocks_entities":
			return rules.blocks_entities
		"blocks_sink_spawn":
			return rules.blocks_sink_spawn
		"blocks_power_line_endpoints":
			return rules.blocks_power_line_endpoints
		"blocks_power_line_crossing":
			return rules.blocks_power_line_crossing
	return false


static func _cells_on_segment(start: Vector3i, end: Vector3i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var dx: int = absi(end.x - start.x)
	var dy: int = absi(end.y - start.y)
	var sx: int = 1 if start.x < end.x else -1
	var sy: int = 1 if start.y < end.y else -1
	var err: int = dx - dy
	var x: int = start.x
	var y: int = start.y
	while true:
		cells.append(Vector2i(x, y))
		if x == end.x and y == end.y:
			break
		var e2: int = err * 2
		if e2 > -dy:
			err -= dy
			x += sx
		if e2 < dx:
			err += dx
			y += sy
	return cells
