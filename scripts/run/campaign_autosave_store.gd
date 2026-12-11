extends RefCounted
## One active campaign-run autosave, separate from permanent campaign progression.
class_name CampaignAutosaveStore

const SAVE_VERSION: int = 1
const DEFAULT_SAVE_PATH := "user://campaign_autosave.save"

static var save_path: String = DEFAULT_SAVE_PATH
static var debug_file_read_count: int = 0
static var debug_save_count: int = 0
static var debug_clear_count: int = 0
static var debug_corrupt_count: int = 0
static var debug_metadata_access_count: int = 0

static var _metadata_cache: Dictionary = {}
static var _cache_valid: bool = false
static var _corrupt_quarantined: bool = false


static func reset_debug_counters() -> void:
	debug_file_read_count = 0
	debug_save_count = 0
	debug_clear_count = 0
	debug_corrupt_count = 0
	debug_metadata_access_count = 0


static func use_test_path(path: String = "user://campaign_autosave_test.save") -> void:
	save_path = path
	invalidate_cache()
	_corrupt_quarantined = false


static func restore_default_path() -> void:
	save_path = DEFAULT_SAVE_PATH
	invalidate_cache()
	_corrupt_quarantined = false


static func invalidate_cache() -> void:
	_metadata_cache.clear()
	_cache_valid = false


static func reset_for_tests() -> void:
	clear_active_run()
	_delete_if_exists(save_path)
	_delete_if_exists(_tmp_path())
	_delete_if_exists(_corrupt_path())
	invalidate_cache()
	_corrupt_quarantined = false
	reset_debug_counters()


static func get_metadata() -> Dictionary:
	debug_metadata_access_count += 1
	if _cache_valid:
		return _metadata_cache.duplicate(true)
	_load_into_cache()
	return _metadata_cache.duplicate(true)


static func has_active_run() -> bool:
	return bool(get_metadata().get("has_active_run", false))


static func get_saved_level_id() -> StringName:
	if not has_active_run():
		return &""
	return StringName(String(get_metadata().get("level_id", "")))


static func get_saved_phase() -> int:
	if not has_active_run():
		return -1
	return int(get_metadata().get("phase", 0))


static func save_snapshot(snapshot: Dictionary) -> bool:
	if snapshot.is_empty():
		return false
	var level_id := String(snapshot.get("level_id", ""))
	if level_id.is_empty():
		push_warning("CampaignAutosaveStore: refusing save without level_id")
		return false
	var payload := {
		"version": SAVE_VERSION,
		"has_active_run": true,
		"level_id": level_id,
		"phase": int(snapshot.get("phase", 0)),
		"timestamp": float(snapshot.get("timestamp", Time.get_unix_time_from_system())),
		"snapshot": snapshot,
	}
	if not _write_atomic(JSON.stringify(payload)):
		push_warning("CampaignAutosaveStore: failed to write %s" % save_path)
		return false
	debug_save_count += 1
	_corrupt_quarantined = false
	_metadata_cache = _metadata_from_payload(payload)
	_cache_valid = true
	return true


static func load_snapshot() -> Dictionary:
	var payload := _read_payload()
	if payload.is_empty():
		return {}
	var snapshot = payload.get("snapshot", {})
	if typeof(snapshot) != TYPE_DICTIONARY:
		_handle_corrupt("snapshot_not_dictionary")
		return {}
	return snapshot


static func clear_active_run() -> bool:
	debug_clear_count += 1
	_delete_if_exists(save_path)
	_delete_if_exists(_tmp_path())
	_metadata_cache = _empty_metadata()
	_cache_valid = true
	_corrupt_quarantined = false
	return true


static func save_from_director(director) -> bool:
	var CampaignRunSnapshotScript = load("res://scripts/run/campaign_run_snapshot.gd")
	var snapshot: Dictionary = CampaignRunSnapshotScript.capture(director)
	if snapshot.is_empty():
		return false
	return save_snapshot(snapshot)


static func _load_into_cache() -> void:
	if _corrupt_quarantined:
		_metadata_cache = _empty_metadata()
		_cache_valid = true
		return
	var payload := _read_payload()
	if payload.is_empty():
		_metadata_cache = _empty_metadata()
		_cache_valid = true
		return
	_metadata_cache = _metadata_from_payload(payload)
	_cache_valid = true


static func _read_payload() -> Dictionary:
	if _corrupt_quarantined:
		return {}
	if not FileAccess.file_exists(save_path):
		return {}
	debug_file_read_count += 1
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		_handle_corrupt("unreadable")
		return {}
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		_handle_corrupt("invalid_json")
		return {}
	var parsed = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		_handle_corrupt("invalid_json")
		return {}
	var payload: Dictionary = parsed
	var reason := _validate_payload(payload)
	if not reason.is_empty():
		_handle_corrupt(reason)
		return {}
	return payload


static func _validate_payload(payload: Dictionary) -> String:
	if int(payload.get("version", 0)) != SAVE_VERSION:
		return "unsupported_version"
	if not bool(payload.get("has_active_run", false)):
		return ""
	var level_id := String(payload.get("level_id", ""))
	if level_id.is_empty():
		return "missing_level_id"
	if int(payload.get("phase", -1)) < 0:
		return "invalid_phase"
	var snapshot = payload.get("snapshot", {})
	if typeof(snapshot) != TYPE_DICTIONARY:
		return "missing_snapshot"
	if String(snapshot.get("level_id", "")) != level_id:
		return "level_id_mismatch"
	if not snapshot.has("run") or not snapshot.has("simulation"):
		return "missing_required_state"
	return ""


static func _handle_corrupt(reason: String) -> void:
	debug_corrupt_count += 1
	push_warning("CampaignAutosaveStore: corrupt autosave (%s); treating as no save" % reason)
	_quarantine_corrupt_file()
	_metadata_cache = _empty_metadata()
	_cache_valid = true
	_corrupt_quarantined = true


static func _quarantine_corrupt_file() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var abs_src := ProjectSettings.globalize_path(save_path)
	var abs_dst := ProjectSettings.globalize_path(_corrupt_path())
	_delete_if_exists(_corrupt_path())
	var err := DirAccess.rename_absolute(abs_src, abs_dst)
	if err != OK:
		_delete_if_exists(save_path)


static func _metadata_from_payload(payload: Dictionary) -> Dictionary:
	return {
		"has_active_run": bool(payload.get("has_active_run", false)),
		"level_id": String(payload.get("level_id", "")),
		"phase": int(payload.get("phase", 0)),
		"timestamp": float(payload.get("timestamp", 0.0)),
		"version": int(payload.get("version", 0)),
	}


static func _empty_metadata() -> Dictionary:
	return {
		"has_active_run": false,
		"level_id": "",
		"phase": 0,
		"timestamp": 0.0,
		"version": SAVE_VERSION,
	}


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
		## Fallback: copy bytes then remove tmp.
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


static func _corrupt_path() -> String:
	return save_path + ".corrupt"


static func _delete_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
