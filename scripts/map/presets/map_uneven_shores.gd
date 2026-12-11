extends RefCounted
## Map preset: uneven_shores

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"uneven_shores"
	map.display_name = "Uneven Shores"
	# Geometry: winding 2-cell river; asymmetric banks.
	# Placement: small_shore / near_large / large_shore sink zones.
	# Constraint: generator-free strip on the large shore.
	map.grid_width = 23
	map.grid_height = 19
	map.sync_playable_bounds_from_grid()
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	var river_cells: Array[Vector2i] = MapPresetHelpers._uneven_shores_river_cells(half_h)
	map.river_cells = river_cells
	var small_shore := SinkSpawnZoneDefinition.new()
	small_shore.zone_id = &"small_shore"
	var near_large := SinkSpawnZoneDefinition.new()
	near_large.zone_id = &"near_large"
	var large_shore := SinkSpawnZoneDefinition.new()
	large_shore.zone_id = &"large_shore"
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if cell in river_cells:
				continue
			var boundary_x: int = MapPresetHelpers._uneven_shores_river_column(y)
			if cell.x < boundary_x:
				small_shore.cells.append(cell)
			elif cell.x <= boundary_x + 3:
				near_large.cells.append(cell)
			else:
				large_shore.cells.append(cell)
	map.sink_spawn_zones = [small_shore, near_large, large_shore]
	# map.generator_free_zone_cells = MapPresetHelpers._uneven_shores_generator_free_cells(half_h)
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(6, 4))
	map.expansion_stage_cells = _eastward_expansion_stage_cells(
		Vector2i(6, 4),
		map.get_maximum_half_extents(),
	)
	return map


static func _eastward_expansion_stage_cells(start_half: Vector2i, max_half: Vector2i) -> Array:
	var stages: Array = []
	var min_x: int = -start_half.x
	var max_x: int = start_half.x
	var min_y: int = -start_half.y
	var max_y: int = start_half.y
	for _stage in range(6):
		var cells: Array[Vector2i] = []
		var x0: int = maxi(min_x, -max_half.x)
		var x1: int = mini(max_x, max_half.x)
		var y0: int = maxi(min_y, -max_half.y)
		var y1: int = mini(max_y, max_half.y)
		for x in range(x0, x1 + 1):
			for y in range(y0, y1 + 1):
				cells.append(Vector2i(x, y))
		stages.append(cells)
		max_x = mini(max_x + 2, max_half.x)
		min_y = maxi(min_y - 1, -max_half.y)
		max_y = mini(max_y + 1, max_half.y)
	return stages
