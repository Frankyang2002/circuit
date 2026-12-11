extends RefCounted
## Map preset: river_labyrinth — Spiral Grid.

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")

const TIER_GREEN := 1
const TIER_BLUE := 2
const TIER_CYAN := 3
const TIER_ORANGE := 4
const TIER_RED := 5


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"river_labyrinth"
	map.display_name = "Spiral Grid"
	map.grid_width = 27
	map.grid_height = 27
	var half: int = map.grid_width / 2
	var visual_half: int = MapPresetHelpers.visual_half_for(map)
	MapPresetHelpers.apply_visual_river_split(
		map,
		MapPresetHelpers.spiral_rivers(visual_half, visual_half),
	)
	var rivers := MapPresetHelpers.cell_lookup(map.river_cells)
	var inner := SinkSpawnZoneDefinition.new()
	inner.zone_id = &"inner_core"
	var mid := SinkSpawnZoneDefinition.new()
	mid.zone_id = &"mid_arm"
	var outer := SinkSpawnZoneDefinition.new()
	outer.zone_id = &"outer_rim"
	var high_tier := SinkSpawnZoneDefinition.new()
	high_tier.zone_id = &"high_tier_outer"
	map.tier_zone_cells = []
	_add_pockets(map, rivers, half)
	for x in range(-half, half + 1):
		for y in range(-half, half + 1):
			var cell := Vector2i(x, y)
			if rivers.has(cell):
				continue
			var radius := MapPresetHelpers.cell_radius(cell)
			if radius <= 6.5:
				inner.cells.append(cell)
			elif radius <= 10.5:
				mid.cells.append(cell)
			else:
				outer.cells.append(cell)
				if radius >= 11.0 and (x >= 6 or y >= 6):
					high_tier.cells.append(cell)
	map.sink_spawn_zones = [inner, mid, outer, high_tier]
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(8, 8))
	return map


static func nearest_land(
	map: MapDefinition,
	target: Vector2i,
	avoid: Array[Vector2i] = [],
	min_dist: int = 0,
	required_tier: int = -1,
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
			if required_tier >= 0:
				var zone_tier: int = map.get_zone_tier_at(cell)
				if zone_tier > 0 and zone_tier != required_tier:
					continue
			var blocked := false
			for other in avoid:
				if cell == other:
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


static func _add_pockets(map: MapDefinition, rivers: Dictionary, half: int) -> void:
	var dummy := SinkSpawnZoneDefinition.new()
	MapPresetHelpers.add_land_zone_blob(
		map.tier_zone_cells, dummy, rivers, Vector2i(-3, 2), 2, TIER_GREEN, half, half
	)
	MapPresetHelpers.add_land_zone_blob(
		map.tier_zone_cells, dummy, rivers, Vector2i(4, -3), 2, TIER_BLUE, half, half
	)
	MapPresetHelpers.add_land_zone_blob(
		map.tier_zone_cells, dummy, rivers, Vector2i(5, 4), 2, TIER_CYAN, half, half
	)
	MapPresetHelpers.add_land_zone_blob(
		map.tier_zone_cells, dummy, rivers, Vector2i(-7, -6), 2, TIER_ORANGE, half, half
	)
	MapPresetHelpers.add_land_zone_blob(
		map.tier_zone_cells, dummy, rivers, Vector2i(8, 8), 2, TIER_RED, half, half
	)
	MapPresetHelpers.add_land_zone_blob(
		map.tier_zone_cells, dummy, rivers, Vector2i(-6, 3), 2, TIER_BLUE, half, half
	)
