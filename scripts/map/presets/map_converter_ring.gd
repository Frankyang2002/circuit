extends RefCounted
## Map preset: converter_ring

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"converter_ring"
	map.display_name = "Converter Ring"
	# Geometry: 5x5 inner land, 1-cell moat, four land gaps at N/E/S/W.
	# Placement: inner vs outer sink zones. Transformers are player-placed, not fixed on this map.
	map.grid_width = 21
	map.grid_height = 21
	var ring_radius: int = 2
	var gate_cells: Array[Vector2i] = [
		Vector2i(0, ring_radius),
		Vector2i(0, -ring_radius),
		Vector2i(ring_radius, 0),
		Vector2i(-ring_radius, 0),
	]
	var river_cells: Array[Vector2i] = []
	for x in range(-ring_radius, ring_radius + 1):
		for y in [-ring_radius, ring_radius]:
			var cell := Vector2i(x, y)
			if cell in gate_cells:
				continue
			river_cells.append(cell)
	for y in range(-ring_radius, ring_radius + 1):
		for x in [-ring_radius, ring_radius]:
			var cell := Vector2i(x, y)
			if cell in gate_cells:
				continue
			if cell not in river_cells:
				river_cells.append(cell)
	map.river_cells = river_cells
	map.tier_zone_cells = []
	for x in range(-1, 2):
		for y in range(-1, 2):
			var cell := Vector2i(x, y)
			if cell in gate_cells:
				continue
			map.tier_zone_cells.append(MapPresetHelpers.tier_cell(x, y, 1))
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(5, 5))
	var inner := SinkSpawnZoneDefinition.new()
	inner.zone_id = &"inner"
	var outer := SinkSpawnZoneDefinition.new()
	outer.zone_id = &"outer"
	for x in range(-10, 11):
		for y in range(-10, 11):
			var cell := Vector2i(x, y)
			if cell in river_cells:
				continue
			if maxi(absi(cell.x), absi(cell.y)) <= 3:
				inner.cells.append(cell)
			else:
				outer.cells.append(cell)
	map.sink_spawn_zones = [inner, outer]
	return map
