extends Resource
class_name SinkSpawnZoneDefinition

@export var zone_id: StringName = &""
@export var cells: Array[Vector2i] = []


func duplicate_zone() -> SinkSpawnZoneDefinition:
	var copy := SinkSpawnZoneDefinition.new()
	copy.zone_id = zone_id
	copy.cells = cells.duplicate()
	return copy
