extends RefCounted
class_name LevelRegistry

const LevelDefinitionScript = preload("level_definition.gd")
const LevelPresets = preload("level_presets.gd")

const LEVEL_PATHS: Array[String] = [
	"res://resources/levels/first_connection.tres",
	"res://resources/levels/separate_supplies.tres",
	"res://resources/levels/growing_grid.tres",
]


static func get_all_levels() -> Array[LevelDefinition]:
	var levels: Array[LevelDefinition] = []
	for path in LEVEL_PATHS:
		if ResourceLoader.exists(path):
			var loaded = load(path)
			if loaded is LevelDefinition:
				levels.append(loaded)
	if levels.is_empty():
		levels = LevelPresets.all_levels()
	levels.sort_custom(func(a: LevelDefinition, b: LevelDefinition) -> bool:
		return a.level_number < b.level_number
	)
	return levels


static func get_level_by_id(level_id: StringName) -> LevelDefinition:
	for level in get_all_levels():
		if level.level_id == level_id:
			return level
	return null
