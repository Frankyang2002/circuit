extends Resource
class_name MapDefinition

const MapTierZoneCellScript = preload("map_tier_zone_cell.gd")

@export var map_id: StringName = &""
@export var display_name: String = ""
@export var grid_width: int = 11
@export var grid_height: int = 7
@export var playable_origin: Vector2i = Vector2i.ZERO
@export var playable_size: Vector2i = Vector2i(11, 7)
@export var default_obstacle_rules: MapCellRules
@export var obstacle_cells: Array[MapObstacleCell] = []
@export var river_cells: Array[Vector2i] = []
@export var sink_spawn_zones: Array[SinkSpawnZoneDefinition] = []
@export var tier_zone_cells: Array = []
@export var spawn_requires_placed_zone: bool = false


func sync_playable_bounds_from_grid() -> void:
	playable_size = Vector2i(grid_width, grid_height)
	playable_origin = Vector2i(-grid_width / 2, -grid_height / 2)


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
	copy.spawn_requires_placed_zone = spawn_requires_placed_zone
	return copy
