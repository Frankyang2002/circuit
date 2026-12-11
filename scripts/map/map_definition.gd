extends Resource
class_name MapDefinition

const MapTierZoneCellScript = preload("map_tier_zone_cell.gd")
const MapCellRulesScript = preload("map_cell_rules.gd")
const TerrainTypeScript = preload("terrain_type.gd")

@export var map_id: StringName = &""
@export var display_name: String = ""
@export var grid_width: int = 11
@export var grid_height: int = 7
@export var playable_origin: Vector2i = Vector2i.ZERO
@export var playable_size: Vector2i = Vector2i(11, 7)
@export var default_obstacle_rules: MapCellRules
@export var obstacle_cells: Array[MapObstacleCell] = []
@export var river_cells: Array[Vector2i] = []
## Visual-only river continuation beyond the maximum gameplay map.
@export var visual_river_cells: Array[Vector2i] = []
## Default fill for cells without an explicit ground/river override. GROUND = land.
@export var base_terrain: int = TerrainTypeScript.Type.GROUND
## Explicit land overrides, used when base_terrain is RIVER (e.g. Island Planner islands).
@export var ground_cells: Array[Vector2i] = []
@export var sink_spawn_zones: Array[SinkSpawnZoneDefinition] = []
@export var tier_zone_cells: Array = []
## Land cells where generators and transformers cannot be built. Wires may cross; sinks are allowed.
@export var generator_free_zone_cells: Array[Vector2i] = []
@export var spawn_requires_placed_zone: bool = false

## Half extents of the initially unlocked playable area. (-1, -1) = fully unlocked at max size.
@export var starting_grid_half_extents: Vector2i = Vector2i(-1, -1)
## Target unlocked half extents after each expansion, in order. Derived for default rectangular maps.
@export var grid_unlock_half_extent_steps: Array[Vector2i] = []
## Optional authored cumulative playable cell lists for stages 0-5. When set, used instead of rectangles.
@export var expansion_stage_cells: Array = []
## Optional named regions with adjacency, for seeded-random expansion later.
@export var expansion_regions: Array = []
## Extra visual-only cells beyond maximum gameplay territory (rivers may continue here).
@export var visual_padding_cells: int = 3

## Vector2i -> tier. Includes visual-padding authored cells. Rebuilt lazily.
var _zone_tier_by_cell: Dictionary = {}
var _zone_index_size: int = -1


func get_maximum_half_extents() -> Vector2i:
	return Vector2i(grid_width / 2, grid_height / 2)


func sync_playable_bounds_from_grid() -> void:
	playable_size = Vector2i(grid_width, grid_height)
	playable_origin = Vector2i(-grid_width / 2, -grid_height / 2)


func sync_starting_playable_bounds() -> void:
	if starting_grid_half_extents.x >= 0:
		playable_size = Vector2i(
			starting_grid_half_extents.x * 2 + 1,
			starting_grid_half_extents.y * 2 + 1,
		)
		playable_origin = Vector2i(
			-starting_grid_half_extents.x,
			-starting_grid_half_extents.y,
		)
	else:
		sync_playable_bounds_from_grid()


func get_cell_terrain(cell: Vector2i) -> int:
	if cell in ground_cells:
		return TerrainTypeScript.Type.GROUND
	if cell in river_cells:
		return TerrainTypeScript.Type.RIVER
	return base_terrain


func rebuild_zone_index() -> void:
	_zone_tier_by_cell.clear()
	for tz in tier_zone_cells:
		if tz == null:
			continue
		_zone_tier_by_cell[Vector2i(int(tz.cell_x), int(tz.cell_y))] = int(tz.tier)
	_zone_index_size = tier_zone_cells.size()


func get_authored_zone_lookup() -> Dictionary:
	_ensure_zone_index()
	return _zone_tier_by_cell


func get_zone_tier_at(cell: Vector2i) -> int:
	_ensure_zone_index()
	return int(_zone_tier_by_cell.get(cell, 0))


func _ensure_zone_index() -> void:
	if _zone_index_size == tier_zone_cells.size():
		return
	rebuild_zone_index()


func is_water_cell(cell: Vector2i) -> bool:
	return get_cell_terrain(cell) == TerrainTypeScript.Type.RIVER


func is_land_cell(cell: Vector2i) -> bool:
	return get_cell_terrain(cell) == TerrainTypeScript.Type.GROUND


func is_generator_free_zone(cell: Vector2i) -> bool:
	return cell in generator_free_zone_cells


func get_cell_rules_at(cell: Vector2i) -> MapCellRules:
	var rules: MapCellRules = null
	for obstacle in obstacle_cells:
		if obstacle == null:
			continue
		if Vector2i(obstacle.cell_x, obstacle.cell_y) == cell:
			if obstacle.rules != null:
				rules = obstacle.rules
			elif default_obstacle_rules != null:
				rules = default_obstacle_rules
			break
	if is_generator_free_zone(cell):
		if rules == null:
			rules = MapCellRulesScript.new()
		else:
			rules = rules.duplicate_rules()
		rules.blocks_infrastructure = true
	return rules


func get_playable_min_cell() -> Vector2i:
	return playable_origin


func get_playable_max_cell() -> Vector2i:
	return playable_origin + playable_size - Vector2i.ONE


func duplicate_map() -> MapDefinition:
	var copy := MapDefinition.new()
	copy.map_id = map_id
	copy.display_name = display_name
	copy.grid_width = grid_width
	copy.grid_height = grid_height
	copy.playable_origin = playable_origin
	copy.playable_size = playable_size
	if default_obstacle_rules != null:
		copy.default_obstacle_rules = default_obstacle_rules.duplicate_rules()
	for obstacle in obstacle_cells:
		if obstacle is MapObstacleCell:
			var obstacle_copy := MapObstacleCell.new()
			obstacle_copy.cell_x = obstacle.cell_x
			obstacle_copy.cell_y = obstacle.cell_y
			if obstacle.rules != null:
				obstacle_copy.rules = obstacle.rules.duplicate_rules()
			copy.obstacle_cells.append(obstacle_copy)
	copy.river_cells = river_cells.duplicate()
	copy.visual_river_cells = visual_river_cells.duplicate()
	copy.base_terrain = base_terrain
	copy.ground_cells = ground_cells.duplicate()
	for zone in sink_spawn_zones:
		if zone is SinkSpawnZoneDefinition:
			copy.sink_spawn_zones.append(zone.duplicate_zone())
	for tier_zone in tier_zone_cells:
		if tier_zone == null:
			continue
		var tier_copy := MapTierZoneCellScript.new()
		tier_copy.cell_x = tier_zone.cell_x
		tier_copy.cell_y = tier_zone.cell_y
		tier_copy.tier = tier_zone.tier
		copy.tier_zone_cells.append(tier_copy)
	copy.generator_free_zone_cells = generator_free_zone_cells.duplicate()
	copy.spawn_requires_placed_zone = spawn_requires_placed_zone
	copy.starting_grid_half_extents = starting_grid_half_extents
	copy.grid_unlock_half_extent_steps = grid_unlock_half_extent_steps.duplicate()
	copy.expansion_stage_cells = []
	for stage_cells in expansion_stage_cells:
		if stage_cells is Array:
			copy.expansion_stage_cells.append((stage_cells as Array).duplicate())
	copy.expansion_regions = []
	for region in expansion_regions:
		if region != null and region.has_method("duplicate_region"):
			copy.expansion_regions.append(region.duplicate_region())
	copy.visual_padding_cells = visual_padding_cells
	copy.rebuild_zone_index()
	return copy
