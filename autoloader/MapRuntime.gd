extends Node
## Runtime terrain lookup: maximum map, territory stages, rivers, and obstacle rules.

const MapDefinitionScript = preload("res://scripts/map/map_definition.gd")
const MapCellRulesScript = preload("res://scripts/map/map_cell_rules.gd")
const TerrainTypeScript = preload("res://scripts/map/terrain_type.gd")
const PlacementFailureReasonScript = preload("res://scripts/map/placement_failure_reason.gd")
const TerritoryStateScript = preload("res://scripts/map/territory_state.gd")
const ExpansionGeneratorScript = preload("res://scripts/map/expansion_generator.gd")
const ExpansionStageSetScript = preload("res://scripts/map/expansion_stage_set.gd")
const BugReportLogger = preload("res://scripts/debug/bug_report_logger.gd")
const CameraReadabilityScript = preload("res://scripts/camera/camera_readability.gd")

signal map_loaded(map_definition: MapDefinition)
signal map_cleared()
signal terrain_changed(cell: Vector2i)
signal playfield_expanded(new_playable_size: Vector2i)
signal region_unlocked(new_playable_size: Vector2i)

var active: bool = false
var map_definition: MapDefinition = null
var debug_terrain_visible: bool = false

var _playable_origin: Vector2i = Vector2i.ZERO
var _playable_size: Vector2i = Vector2i.ZERO
var _maximum_half_extents: Vector2i = Vector2i.ZERO
var _visual_half_extents: Vector2i = Vector2i.ZERO
var _unlocked_half_extents: Vector2i = Vector2i.ZERO
var _stage_index: int = 0
var _stage_set = null
var _playable_mask: Dictionary = {}
var _next_expansion_mask: Dictionary = {}
var _uses_rectangular_playable: bool = true
var _river_cells: Dictionary = {}
var _authored_river_cells: Dictionary = {}
var _ground_cells: Dictionary = {}
var _base_terrain: int = TerrainTypeScript.Type.GROUND
var _cell_rules: Dictionary = {}
var _active_zone_ids: Array[StringName] = []
var _zone_cells: Dictionary = {}


func clear() -> void:
	active = false
	map_definition = null
	_playable_origin = Vector2i.ZERO
	_playable_size = Vector2i.ZERO
	_maximum_half_extents = Vector2i.ZERO
	_visual_half_extents = Vector2i.ZERO
	_unlocked_half_extents = Vector2i.ZERO
	_stage_index = 0
	_stage_set = null
	_playable_mask.clear()
	_next_expansion_mask.clear()
	_uses_rectangular_playable = true
	_river_cells.clear()
	_authored_river_cells.clear()
	_ground_cells.clear()
	_base_terrain = TerrainTypeScript.Type.GROUND
	_cell_rules.clear()
	_active_zone_ids.clear()
	_zone_cells.clear()
	map_cleared.emit()


func load_map(map_def: MapDefinition) -> void:
	clear()
	if map_def == null:
		return
	map_definition = map_def
	if map_definition.has_method("rebuild_zone_index"):
		map_definition.rebuild_zone_index()
	active = true
	_maximum_half_extents = map_def.get_maximum_half_extents()
	var padding: int = maxi(0, map_def.visual_padding_cells)
	_visual_half_extents = Vector2i(
		_maximum_half_extents.x + padding,
		_maximum_half_extents.y + padding,
	)
	_stage_set = ExpansionGeneratorScript.build_stage_set(map_def)
	_stage_index = 0
	_base_terrain = map_def.base_terrain
	if _base_terrain != TerrainTypeScript.Type.RIVER:
		_base_terrain = TerrainTypeScript.Type.GROUND
	for cell in map_def.ground_cells:
		_ground_cells[cell] = true
	for cell in map_def.river_cells:
		_authored_river_cells[cell] = true
		_river_cells[cell] = true
	for cell in map_def.visual_river_cells:
		_river_cells[cell] = true
	_extend_rivers_into_visual_padding()
	for obstacle in map_def.obstacle_cells:
		if obstacle == null:
			continue
		var obstacle_cell := Vector2i(obstacle.cell_x, obstacle.cell_y)
		var rules: MapCellRules = obstacle.rules
		if rules == null and map_def.default_obstacle_rules != null:
			rules = map_def.default_obstacle_rules
		if rules != null:
			_cell_rules[obstacle_cell] = rules.duplicate_rules()
	for cell in map_def.generator_free_zone_cells:
		var gfz_rules: MapCellRules = _cell_rules.get(cell, null)
		if gfz_rules == null:
			gfz_rules = MapCellRulesScript.new()
		else:
			gfz_rules = gfz_rules.duplicate_rules()
		gfz_rules.blocks_infrastructure = true
		_cell_rules[cell] = gfz_rules
	for zone in map_def.sink_spawn_zones:
		if zone == null:
			continue
		_zone_cells[zone.zone_id] = zone.cells.duplicate()
	_apply_current_stage()
	_warn_if_stage_unreadable()
	map_loaded.emit(map_def)


func get_playable_origin() -> Vector2i:
	return _playable_origin


func get_playable_size() -> Vector2i:
	return _playable_size


func get_playable_min_cell() -> Vector2i:
	return _playable_origin


func get_playable_max_cell() -> Vector2i:
	if _playable_size.x <= 0 or _playable_size.y <= 0:
		return _playable_origin
	return _playable_origin + _playable_size - Vector2i.ONE


func get_playable_frame_rect(margin_cells: int = CameraReadabilityScript.PLAYABLE_FRAME_MARGIN_CELLS) -> Rect2i:
	if _playable_size.x <= 0 or _playable_size.y <= 0:
		return Rect2i()
	return CameraReadabilityScript.playable_frame_rect(_playable_origin, _playable_size, margin_cells)


func get_base_terrain() -> int:
	return _base_terrain


func get_maximum_half_extents() -> Vector2i:
	return _maximum_half_extents


func get_visual_half_extents() -> Vector2i:
	return _visual_half_extents


func get_unlocked_half_extents() -> Vector2i:
	return _unlocked_half_extents


func get_expansion_stage() -> int:
	return _stage_index


func get_max_expansion_stage() -> int:
	if _stage_set == null:
		return 0
	return _stage_set.last_distinct_stage()


func uses_rectangular_playable() -> bool:
	return _uses_rectangular_playable


func get_stage_set():
	return _stage_set


func get_maximum_map_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(-_maximum_half_extents.x, _maximum_half_extents.x + 1):
		for y in range(-_maximum_half_extents.y, _maximum_half_extents.y + 1):
			cells.append(Vector2i(x, y))
	return cells


func get_visual_map_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(-_visual_half_extents.x, _visual_half_extents.x + 1):
		for y in range(-_visual_half_extents.y, _visual_half_extents.y + 1):
			cells.append(Vector2i(x, y))
	return cells


func get_unlocked_cells() -> Array[Vector2i]:
	return ExpansionStageSetScript.cells_from_mask(_playable_mask)


func is_cell_in_maximum_map(cell: Vector2i) -> bool:
	return (
		cell.x >= -_maximum_half_extents.x
		and cell.x <= _maximum_half_extents.x
		and cell.y >= -_maximum_half_extents.y
		and cell.y <= _maximum_half_extents.y
	)


func is_cell_in_visual_map(cell: Vector2i) -> bool:
	return (
		cell.x >= -_visual_half_extents.x
		and cell.x <= _visual_half_extents.x
		and cell.y >= -_visual_half_extents.y
		and cell.y <= _visual_half_extents.y
	)


func is_cell_playable(cell: Vector2i) -> bool:
	return _playable_mask.has(cell)


func is_cell_next_expansion(cell: Vector2i) -> bool:
	return _next_expansion_mask.has(cell)


func is_cell_unlocked(cell: Vector2i) -> bool:
	return is_cell_playable(cell)


func is_cell_locked(cell: Vector2i) -> bool:
	return is_cell_in_maximum_map(cell) and not is_cell_playable(cell)


func get_territory_state(cell: Vector2i) -> int:
	if is_cell_playable(cell):
		return TerritoryStateScript.State.PLAYABLE
	if is_cell_next_expansion(cell):
		return TerritoryStateScript.State.NEXT_EXPANSION
	return TerritoryStateScript.State.LOCKED


func is_maximum_area_unlocked() -> bool:
	return _stage_index >= get_max_expansion_stage()


func unlock_next_region(_expansion_cells: int = 1) -> bool:
	if is_maximum_area_unlocked():
		return false
	var previous_stage: int = _stage_index
	_stage_index = mini(_stage_index + 1, ExpansionGeneratorScript.EXPANSION_COUNT)
	if _stage_index == previous_stage:
		return false
	var before_size: Vector2i = _playable_size
	var before_count: int = _playable_mask.size()
	_apply_current_stage()
	if _playable_mask.size() <= before_count and _playable_size == before_size:
		_stage_index = previous_stage
		_apply_current_stage()
		return false
	BugReportLogger.record_event(
		"GridExpanded",
		"%dx%d -> %dx%d (stage %d)" % [
			before_size.x, before_size.y, _playable_size.x, _playable_size.y, _stage_index
		],
	)
	_warn_if_stage_unreadable()
	return true


func unlock_to_maximum() -> void:
	if map_definition == null:
		return
	_stage_index = get_max_expansion_stage()
	_apply_current_stage()


func reset_unlock_state() -> void:
	if map_definition == null:
		return
	_stage_index = 0
	_apply_current_stage()


func restore_expansion_stage(stage: int) -> void:
	if map_definition == null:
		return
	_stage_index = clampi(stage, 0, get_max_expansion_stage())
	_apply_current_stage()


func sync_playable_from_grid(_grid) -> void:
	# Legacy tests may still call this after expand_field; unlock state is authoritative.
	pass


func is_inside_playable_grid(cell: Vector2i) -> bool:
	return is_cell_playable(cell)


func is_outside_playable_grid(cell: Vector2i) -> bool:
	return not is_cell_playable(cell)


func get_terrain_type(cell: Vector2i) -> int:
	if not is_cell_in_visual_map(cell) and not is_cell_in_maximum_map(cell):
		return TerrainTypeScript.Type.OUTSIDE
	if _ground_cells.has(cell):
		return TerrainTypeScript.Type.GROUND
	if _river_cells.has(cell):
		return TerrainTypeScript.Type.RIVER
	return _base_terrain


func is_playable_ground(cell: Vector2i) -> bool:
	return get_terrain_type(cell) == TerrainTypeScript.Type.GROUND and is_cell_playable(cell)


func is_river(cell: Vector2i) -> bool:
	return get_terrain_type(cell) == TerrainTypeScript.Type.RIVER


func get_river_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell in get_visual_map_cells():
		if get_terrain_type(cell) == TerrainTypeScript.Type.RIVER:
			cells.append(cell)
	return cells


func set_river_cell(cell: Vector2i, enabled: bool) -> Dictionary:
	if not is_cell_in_maximum_map(cell):
		return {
			"ok": false,
			"reason": "river_outside_maximum_map",
			"cell": cell,
		}
	var affected: Array[Vector2i] = [cell]
	for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		var neighbor: Vector2i = cell + offset
		if is_cell_in_visual_map(neighbor):
			affected.append(neighbor)
	if enabled:
		_river_cells[cell] = true
		_authored_river_cells[cell] = true
		_ground_cells.erase(cell)
	else:
		_river_cells.erase(cell)
		_authored_river_cells.erase(cell)
		if _base_terrain == TerrainTypeScript.Type.RIVER:
			_ground_cells[cell] = true
	if map_definition != null:
		if enabled and cell not in map_definition.river_cells:
			map_definition.river_cells.append(cell)
		elif not enabled:
			map_definition.river_cells.erase(cell)
	_rebuild_visual_rivers()
	for affected_cell in affected:
		terrain_changed.emit(affected_cell)
	return {"ok": true, "affected": affected}


func blocks_wire(cell: Vector2i) -> bool:
	return _placement_blocked(cell, "blocks_wires")


func blocks_entity(cell: Vector2i) -> bool:
	return _placement_blocked(cell, "blocks_entities")


func blocks_infrastructure(cell: Vector2i) -> bool:
	return _placement_blocked(cell, "blocks_infrastructure")


func blocks_sink_spawn(cell: Vector2i) -> bool:
	return _placement_blocked(cell, "blocks_sink_spawn")


func blocks_power_line_endpoint(cell: Vector2i) -> bool:
	return _placement_blocked(cell, "blocks_power_line_endpoints")


func blocks_power_line_crossing(cell: Vector2i) -> bool:
	if not is_cell_in_maximum_map(cell):
		return true
	if is_cell_locked(cell):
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
	var start_failure := _endpoint_failure(start_2d)
	if start_failure != PlacementFailureReasonScript.Reason.NONE:
		return {
			"ok": false,
			"reason": "endpoint_blocked",
			"cell": start_2d,
			"failure": start_failure,
		}
	var end_failure := _endpoint_failure(end_2d)
	if end_failure != PlacementFailureReasonScript.Reason.NONE:
		return {
			"ok": false,
			"reason": "endpoint_blocked",
			"cell": end_2d,
			"failure": end_failure,
		}
	for cell in _cells_on_segment(start, end):
		if not is_cell_unlocked(cell):
			return {
				"ok": false,
				"reason": "outside_playable_bounds",
				"cell": cell,
				"failure": (
					PlacementFailureReasonScript.Reason.LOCKED_REGION
					if is_cell_locked(cell)
					else PlacementFailureReasonScript.Reason.POWER_LINE_OUTSIDE_BOUNDS
				),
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
	if not is_cell_in_maximum_map(cell):
		return PlacementFailureReasonScript.Reason.OUTSIDE_PLAYABLE_GRID
	if is_cell_locked(cell):
		return PlacementFailureReasonScript.Reason.LOCKED_REGION
	if is_river(cell) or _obstacle_blocks(cell, "blocks_entities"):
		return PlacementFailureReasonScript.Reason.RIVER_BLOCKED
	if _obstacle_blocks(cell, "blocks_infrastructure"):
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


func get_eligible_expansion_region_ids() -> Array[StringName]:
	var eligible: Array[StringName] = []
	if _stage_set == null:
		return eligible
	var playable_ids: Dictionary = {}
	for region in _stage_set.regions:
		if _region_intersects_playable(region):
			playable_ids[region.region_id] = true
	for region in _stage_set.regions:
		if playable_ids.has(region.region_id):
			continue
		if _region_is_fully_playable(region):
			continue
		var adjacent := false
		for neighbor_id in region.neighbor_ids:
			if playable_ids.has(neighbor_id):
				adjacent = true
				break
		if adjacent:
			eligible.append(region.region_id)
	return eligible


func _apply_current_stage() -> void:
	if _stage_set == null:
		_playable_mask.clear()
		_next_expansion_mask.clear()
		_playable_origin = Vector2i.ZERO
		_playable_size = Vector2i.ZERO
		return
	_playable_mask = _stage_set.get_mask(_stage_index).duplicate()
	_next_expansion_mask = _stage_set.next_delta(_stage_index)
	_uses_rectangular_playable = _stage_set.is_rectangular_stage(_stage_index)
	var bounds: Rect2i = _stage_set.bounding_rect(_stage_index)
	_playable_origin = bounds.position
	_playable_size = bounds.size
	var max_cell := bounds.position + bounds.size - Vector2i.ONE
	_unlocked_half_extents = Vector2i(
		maxi(absi(bounds.position.x), absi(max_cell.x)),
		maxi(absi(bounds.position.y), absi(max_cell.y)),
	)
	if map_definition != null:
		map_definition.playable_origin = _playable_origin
		map_definition.playable_size = _playable_size
	playfield_expanded.emit(_playable_size)
	region_unlocked.emit(_playable_size)


func _placement_blocked(cell: Vector2i, property: String) -> bool:
	if not is_cell_in_maximum_map(cell):
		return true
	if is_cell_locked(cell):
		return true
	if is_river(cell):
		return true
	return _obstacle_blocks(cell, property)


func _endpoint_failure(cell: Vector2i) -> int:
	if blocks_power_line_endpoint(cell):
		if is_river(cell):
			return PlacementFailureReasonScript.Reason.RIVER_BLOCKED
		if is_cell_locked(cell):
			return PlacementFailureReasonScript.Reason.LOCKED_REGION
		return PlacementFailureReasonScript.Reason.POWER_LINE_OUTSIDE_BOUNDS
	return PlacementFailureReasonScript.Reason.NONE


func _obstacle_blocks(cell: Vector2i, property: String) -> bool:
	var rules := get_rules_at(cell)
	if rules == null:
		return false
	match property:
		"blocks_wires":
			return rules.blocks_wires
		"blocks_entities":
			return rules.blocks_entities
		"blocks_infrastructure":
			return rules.blocks_infrastructure
		"blocks_sink_spawn":
			return rules.blocks_sink_spawn
		"blocks_power_line_endpoints":
			return rules.blocks_power_line_endpoints
		"blocks_power_line_crossing":
			return rules.blocks_power_line_crossing
	return false


func _extend_rivers_into_visual_padding() -> void:
	if map_definition != null and not map_definition.visual_river_cells.is_empty():
		return
	var padding: int = _visual_half_extents.x - _maximum_half_extents.x
	if padding <= 0:
		return
	var extras: Array[Vector2i] = []
	for cell in _authored_river_cells.keys():
		if cell.x == _maximum_half_extents.x:
			for i in range(1, padding + 1):
				extras.append(Vector2i(cell.x + i, cell.y))
		if cell.x == -_maximum_half_extents.x:
			for i in range(1, padding + 1):
				extras.append(Vector2i(cell.x - i, cell.y))
		if cell.y == _maximum_half_extents.y:
			for i in range(1, padding + 1):
				extras.append(Vector2i(cell.x, cell.y + i))
		if cell.y == -_maximum_half_extents.y:
			for i in range(1, padding + 1):
				extras.append(Vector2i(cell.x, cell.y - i))
	for extra in extras:
		if is_cell_in_visual_map(extra):
			_river_cells[extra] = true


func _rebuild_visual_rivers() -> void:
	_river_cells.clear()
	for cell in _authored_river_cells.keys():
		_river_cells[cell] = true
	if map_definition != null:
		for cell in map_definition.visual_river_cells:
			_river_cells[cell] = true
	_extend_rivers_into_visual_padding()


func _warn_if_stage_unreadable() -> void:
	if not CameraReadabilityScript.fits_min_zoom(_playable_size):
		push_warning(
			"Playable territory %dx%d at stage %d requires zoom below MIN_GAMEPLAY_ZOOM (%.2f). Camera will not shrink further."
			% [_playable_size.x, _playable_size.y, _stage_index, CameraReadabilityScript.MIN_GAMEPLAY_ZOOM]
		)


func _region_intersects_playable(region) -> bool:
	if region == null:
		return false
	for cell in region.cells:
		if _playable_mask.has(cell):
			return true
	return false


func _region_is_fully_playable(region) -> bool:
	if region == null or region.cells.is_empty():
		return false
	for cell in region.cells:
		if not _playable_mask.has(cell):
			return false
	return true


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
