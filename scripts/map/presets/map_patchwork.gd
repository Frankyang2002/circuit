extends RefCounted
## Map preset: patchwork

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"patchwork"
	map.display_name = "Patchwork"
	# Geometry: 3x3 colour patches; north-south river with a 3x3 land gap at origin.
	# Placement: west / center / east sink zones.
	map.grid_width = 21
	map.grid_height = 15
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	map.tier_zone_cells = []
	var river_cells: Array[Vector2i] = []
	for col in range(7):
		for row in range(5):
			var ox: int = col * 3 - 9
			var oy: int = row * 3 - 6
			MapPresetHelpers.fill_3x3_patch(map.tier_zone_cells, MapPresetHelpers.patch_tier(col, row), ox, oy, [])
	for x in range(-1, 2):
		for y in range(-half_h, half_h + 1):
			if x == 0 and y >= -1 and y <= 1:
				continue
			river_cells.append(Vector2i(x, y))
	map.tier_zone_cells = MapPresetHelpers.tier_cells_excluding(map.tier_zone_cells, river_cells)
	map.river_cells = river_cells
	var west := SinkSpawnZoneDefinition.new()
	west.zone_id = &"west"
	var center := SinkSpawnZoneDefinition.new()
	center.zone_id = &"center"
	var east := SinkSpawnZoneDefinition.new()
	east.zone_id = &"east"
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if cell in river_cells:
				continue
			if cell.x <= -3:
				west.cells.append(cell)
			elif cell.x >= 3:
				east.cells.append(cell)
			else:
				center.cells.append(cell)
	map.sink_spawn_zones = [west, center, east]
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(6, 4))
	return map
