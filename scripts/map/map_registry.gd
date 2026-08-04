extends RefCounted
class_name MapRegistry

const MapDefinitionScript = preload("map_definition.gd")
const MapPresets = preload("map_presets.gd")

const MAP_PATHS: Array[String] = [
	"res://resources/maps/small_open.tres",
	"res://resources/maps/shared_load.tres",
	"res://resources/maps/river_divide.tres",
]


static func get_all_maps() -> Array[MapDefinition]:
	var maps: Array[MapDefinition] = []
	for path in MAP_PATHS:
		if ResourceLoader.exists(path):
			var loaded = load(path)
			if loaded is MapDefinition:
				maps.append(loaded)
	if maps.is_empty():
		maps = [
			MapPresets.small_open(),
			MapPresets.shared_load(),
			MapPresets.river_divide(),
		]
	return maps


static func get_map_by_id(map_id: StringName) -> MapDefinition:
	for map_def in get_all_maps():
		if map_def.map_id == map_id:
			return map_def
	return null
