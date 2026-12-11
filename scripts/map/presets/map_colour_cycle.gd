extends RefCounted
## Map preset: colour_cycle — three widening river wedges.

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"colour_cycle"
	map.display_name = "Colour Cycle"
	map.grid_width = 25
	map.grid_height = 25
	var half: int = map.grid_width / 2
	var visual_half: int = MapPresetHelpers.visual_half_for(map)
	MapPresetHelpers.apply_visual_river_split(
		map,
		MapPresetHelpers.radiating_widening_rivers(visual_half, visual_half),
	)
	var rivers := MapPresetHelpers.cell_lookup(map.river_cells)
	for cell in map.visual_river_cells:
		rivers[cell] = true
	var green := SinkSpawnZoneDefinition.new()
	green.zone_id = &"green_wedge"
	var blue := SinkSpawnZoneDefinition.new()
	blue.zone_id = &"blue_wedge"
	var cyan := SinkSpawnZoneDefinition.new()
	cyan.zone_id = &"cyan_wedge"
	map.tier_zone_cells = []
	for x in range(-visual_half, visual_half + 1):
		for y in range(-visual_half, visual_half + 1):
			var cell := Vector2i(x, y)
			if rivers.has(cell):
				continue
			var wedge: int = MapPresetHelpers.wedge_index(cell)
			var tier: int = MapPresetHelpers.WEDGE_ZONE_TIERS[wedge]
			map.tier_zone_cells.append(MapPresetHelpers.tier_cell(cell.x, cell.y, tier))
			if not MapPresetHelpers.is_inside_max_map(map, cell):
				continue
			match wedge:
				0:
					green.cells.append(cell)
				1:
					blue.cells.append(cell)
				_:
					cyan.cells.append(cell)
	map.sink_spawn_zones = [green, blue, cyan]
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(7, 7))
	return map


static func nearest_land(
	map: MapDefinition,
	target: Vector2i,
	wedge: int,
	avoid: Array[Vector2i] = [],
	min_dist: int = 0,
) -> Vector2i:
	var start := map.starting_grid_half_extents
	var best := target
	var best_dist := 999
	var found := false
	for x in range(-start.x, start.x + 1):
		for y in range(-start.y, start.y + 1):
			var cell := Vector2i(x, y)
			if map.is_water_cell(cell):
				continue
			if MapPresetHelpers.wedge_index(cell) != wedge:
				continue
			var blocked := false
			for other in avoid:
				if absi(cell.x - other.x) + absi(cell.y - other.y) < maxi(min_dist, 1) and cell == other:
					blocked = true
					break
				if absi(cell.x - other.x) + absi(cell.y - other.y) < min_dist:
					blocked = true
					break
			if blocked:
				continue
			var dist: int = absi(cell.x - target.x) + absi(cell.y - target.y)
			if dist < best_dist:
				best_dist = dist
				best = cell
				found = true
	return best if found else target
