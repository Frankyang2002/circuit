extends RefCounted

## Authored expansion region for custom maps. Connectivity is map-territory adjacency,
## not player-network connectivity. Stored for seeded-random selection later.

var region_id: StringName = &""
var cells: Array[Vector2i] = []
var neighbor_ids: Array[StringName] = []


func duplicate_region():
	var copy = get_script().new()
	copy.region_id = region_id
	copy.cells = cells.duplicate()
	copy.neighbor_ids = neighbor_ids.duplicate()
	return copy
