extends RefCounted
class_name FreePlaySaveData

const SAVE_PATH := "user://free_play_scores.save"
const SAVE_VERSION: int = 1

static var save_path: String = SAVE_PATH


static func use_test_path(path: String = "user://free_play_scores_test.save") -> void:
	save_path = path


static func restore_default_path() -> void:
	save_path = SAVE_PATH


static func reset_for_tests() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


static func load_scores() -> Dictionary:
	if not FileAccess.file_exists(save_path):
		return {}
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = parsed
	if int(data.get("save_version", 0)) != SAVE_VERSION:
		return {}
	return data.get("maps", {}) if data.get("maps") is Dictionary else {}


static func save_scores(maps: Dictionary) -> bool:
	var payload := {
		"save_version": SAVE_VERSION,
		"maps": maps,
	}
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	return true


static func get_best_score(map_id: StringName, maps: Dictionary = {}) -> int:
	var key := String(map_id)
	var store: Dictionary = maps if not maps.is_empty() else load_scores()
	var entry = store.get(key, {})
	if typeof(entry) != TYPE_DICTIONARY:
		return 0
	return int(entry.get("best_score", 0))


static func record_result(
	map_id: StringName,
	score: int,
	elapsed_time: float,
	peak_active_sinks: int,
	settings: Dictionary = {},
) -> Dictionary:
	var maps: Dictionary = load_scores()
	var key := String(map_id)
	var entry: Dictionary = maps.get(key, {})
	if typeof(entry) != TYPE_DICTIONARY:
		entry = {}
	var previous_best: int = int(entry.get("best_score", 0))
	var is_new_best: bool = score > previous_best
	if is_new_best:
		entry["best_score"] = score
		entry["best_time"] = elapsed_time
		entry["best_peak_active_sinks"] = peak_active_sinks
	entry["last_score"] = score
	entry["last_time"] = elapsed_time
	entry["last_peak_active_sinks"] = peak_active_sinks
	entry["attempts"] = int(entry.get("attempts", 0)) + 1
	if not settings.is_empty():
		entry["last_settings"] = settings.duplicate(true)
	maps[key] = entry
	save_scores(maps)
	return {
		"best_score": int(entry.get("best_score", 0)),
		"is_new_best": is_new_best,
		"previous_best": previous_best,
	}
