extends RefCounted
class_name BuildConfig

## Single source of truth for DEV / DEMO / RELEASE behaviour.
## Detected from Godot feature tags; editor play is always DEV.

enum Type {
	DEV,
	DEMO,
	RELEASE,
}

const DEMO_LEVELS := [1, 7, 14]

const CHAPTER_CAPACITOR_REQUIREMENTS := {
	2: 3,
	3: 6,
	4: 12,
	5: 24,
}

static var _override_type: int = -1


static func detect_type() -> Type:
	if OS.has_feature("editor"):
		return Type.DEV
	if OS.has_feature("demo"):
		return Type.DEMO
	return Type.RELEASE


static func get_type() -> Type:
	if _override_type >= 0:
		return _override_type as Type
	return detect_type()


static func is_dev() -> bool:
	return get_type() == Type.DEV


static func is_demo() -> bool:
	return get_type() == Type.DEMO


static func is_release() -> bool:
	return get_type() == Type.RELEASE


static func unlocks_all_campaign_levels() -> bool:
	return is_dev()


static func unlocks_all_chapters() -> bool:
	return is_dev()


static func allows_campaign_level_number(level_number: int) -> bool:
	if not is_demo():
		return true
	return DEMO_LEVELS.has(level_number)


static func is_demo_level_number(level_number: int) -> bool:
	return DEMO_LEVELS.has(level_number)


static func chapter_capacitor_requirement(chapter_number: int) -> int:
	if chapter_number <= 1:
		return 0
	return int(CHAPTER_CAPACITOR_REQUIREMENTS.get(chapter_number, 0))


static func is_chapter_unlocked_by_capacitors(chapter_number: int, total_capacitors: int) -> bool:
	if chapter_number <= 1:
		return true
	return total_capacitors >= chapter_capacitor_requirement(chapter_number)


static func normal_speed_time_scale() -> float:
	return 3.0 if is_dev() else 1.0


static func fast_speed_time_scale() -> float:
	return 2.0


static func slow_speed_time_scale() -> float:
	return 0.5


static func normal_speed_label() -> String:
	return "3×" if is_dev() else "1×"


static func fast_speed_label() -> String:
	return "2×"


static func override_type_for_tests(type: Type) -> void:
	_override_type = int(type)


static func clear_override_for_tests() -> void:
	_override_type = -1
