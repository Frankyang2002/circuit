extends RefCounted
## Map preset: shared_load (Free Play / Daily only; not a campaign level)

const MapDefinition = preload("../map_definition.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"shared_load"
	map.display_name = "Shared Load"
	map.grid_width = 15
	map.grid_height = 9
	map.sync_playable_bounds_from_grid()
	# Geometry: open 15x9 grid. No rivers or obstacles.
	# Placement: east / north / south sink spawn zones.
	var east := SinkSpawnZoneDefinition.new()
	east.zone_id = &"east"
	for x in range(1, 8):
		for y in range(-4, 5):
			east.cells.append(Vector2i(x, y))
	var north := SinkSpawnZoneDefinition.new()
	north.zone_id = &"north"
	for x in range(-5, 6):
		for y in range(2, 5):
			north.cells.append(Vector2i(x, y))
	var south := SinkSpawnZoneDefinition.new()
	south.zone_id = &"south"
	for x in range(-5, 6):
		for y in range(-4, -1):
			south.cells.append(Vector2i(x, y))
	map.sink_spawn_zones = [east, north, south]
	return map
