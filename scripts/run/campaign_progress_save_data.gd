extends RefCounted
class_name CampaignProgressSaveData

## Permanent campaign bests. Separate from the in-progress-run autosave.

const SAVE_VERSION: int = 1
const DEFAULT_SAVE_PATH := "user://campaign_progress.save"

static var save_path: String = DEFAULT_SAVE_PATH


static func use_test_path(path: String = "user://campaign_progress_test.save") -> void:
	save_path = path


static func restore_default_path() -> void:
	save_path = DEFAULT_SAVE_PATH


static func reset_for_tests() -> void:
	_delete_if_exists(save_path)
	_delete_if_exists(_tmp_path())


static func load_progress() -> Dictionary:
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
	var levels = data.get("levels", {})
	if typeof(levels) != TYPE_DICTIONARY:
		return {}
	return _normalize_all(levels)


static func save_progress(levels: Dictionary) -> bool:
	var payload := {
		"save_version": SAVE_VERSION,
		"levels": _normalize_all(levels),
	}
	return _write_atomic(JSON.stringify(payload, "\t"))


static func _normalize_all(levels: Dictionary) -> Dictionary:
	var normalized: Dictionary = {}
	for key in levels.keys():
		var entry = levels[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var stars: int = clampi(int(entry.get("best_stars", 0)), 0, 3)
		var score: int = maxi(0, int(entry.get("best_score", 0)))
		var has_record: bool = bool(entry.get("has_record", stars > 0 or score > 0))
		normalized[String(key)] = {
			"best_stars": stars,
			"best_score": score,
			"has_record": has_record,
		}
	return normalized


static func _write_atomic(text: String) -> bool:
	var tmp_path := _tmp_path()
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_path := ProjectSettings.globalize_path(save_path)
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(abs_path)
	var err := DirAccess.rename_absolute(abs_tmp, abs_path)
	if err != OK:
		var tmp_file := FileAccess.open(tmp_path, FileAccess.READ)
		if tmp_file == null:
			return false
		var dest := FileAccess.open(save_path, FileAccess.WRITE)
		if dest == null:
			tmp_file.close()
			return false
		dest.store_string(tmp_file.get_as_text())
		tmp_file.close()
		dest.close()
		_delete_if_exists(tmp_path)
	return FileAccess.file_exists(save_path)


static func _tmp_path() -> String:
	return save_path + ".tmp"


static func _delete_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
