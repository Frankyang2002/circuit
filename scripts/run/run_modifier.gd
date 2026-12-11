extends RefCounted
class_name RunModifier

enum Type {
	TRAFFIC_JAM,
	RUSH_HOUR,
	ROLLING_BLACKOUT,
}

const _DISPLAY_NAMES: Dictionary = {
	Type.TRAFFIC_JAM: "Traffic Jam",
	Type.RUSH_HOUR: "Rush Hour",
	Type.ROLLING_BLACKOUT: "Rolling Blackout",
}


static func all_types() -> Array[int]:
	return [Type.TRAFFIC_JAM, Type.RUSH_HOUR, Type.ROLLING_BLACKOUT]


static func display_name(modifier_type: int) -> String:
	return String(_DISPLAY_NAMES.get(modifier_type, "Modifier"))


static func is_implemented(modifier_type: int) -> bool:
	return false


static func is_selectable(modifier_type: int) -> bool:
	return is_implemented(modifier_type)


static func normalize_list(raw: Array) -> Array[int]:
	var result: Array[int] = []
	for entry in raw:
		var value: int = int(entry)
		if value in all_types() and not result.has(value):
			result.append(value)
	return result
