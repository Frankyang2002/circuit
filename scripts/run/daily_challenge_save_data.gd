extends RefCounted
class_name DailyChallengeSaveData

## Per-challenge official daily results vs personal bests (including archive replays).

const SAVE_PATH := "user://daily_challenge_scores.save"
const SAVE_VERSION: int = 3
const LEGACY_SAVE_VERSION_V1: int = 1
const LEGACY_SAVE_VERSION_V2: int = 2

static var save_path: String = SAVE_PATH


static func use_test_path(path: String = "user://daily_challenge_scores_test.save") -> void:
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
	var version: int = int(data.get("save_version", 0))
	var challenges: Dictionary = {}
	if data.get("challenges") is Dictionary:
		challenges = data.get("challenges")
	if version == SAVE_VERSION:
		return _normalize_all(challenges)
	if version == LEGACY_SAVE_VERSION_V1 or version == LEGACY_SAVE_VERSION_V2:
		var migrated: Dictionary = migrate_legacy_to_v3(challenges)
		save_scores(migrated)
		return migrated
	## Unknown future / corrupt version — do not wipe silently into gameplay defaults.
	return {}


static func save_scores(challenges: Dictionary) -> bool:
	var payload := {
		"save_version": SAVE_VERSION,
		"challenges": challenges,
	}
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	return true


## Migrate v1/v2 entries into the three-stat archive model.
## Prior single/official scores become official daily values; personal best remains/is copied.
static func migrate_legacy_to_v3(challenges: Dictionary) -> Dictionary:
	var migrated: Dictionary = {}
	for key in challenges.keys():
		var entry = challenges[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		migrated[String(key)] = _normalize_entry(entry)
	return migrated


static func get_best_score(challenge_id: StringName, challenges: Dictionary = {}) -> int:
	## Compatibility alias for personal best (local PB shown in UI).
	return get_personal_best(challenge_id, challenges)


static func get_personal_best(challenge_id: StringName, challenges: Dictionary = {}) -> int:
	var entry: Dictionary = _entry_for(challenge_id, challenges)
	return int(entry.get("personal_best_score", entry.get("personal_best", 0)))


static func get_daily_score(challenge_id: StringName, challenges: Dictionary = {}) -> int:
	var entry: Dictionary = _entry_for(challenge_id, challenges)
	return int(entry.get("official_daily_score", entry.get("official_best", 0)))


static func get_official_best(challenge_id: StringName, challenges: Dictionary = {}) -> int:
	## Compatibility alias for official daily score.
	return get_daily_score(challenge_id, challenges)


static func get_daily_rank(challenge_id: StringName, challenges: Dictionary = {}) -> int:
	var entry: Dictionary = _entry_for(challenge_id, challenges)
	var rank: int = int(entry.get("official_daily_rank", 0))
	if rank <= 0:
		rank = int(entry.get("player_rank", 0))
	if rank <= 0:
		rank = int(entry.get("rank", 0))
	return maxi(0, rank)


static func get_player_rank(challenge_id: StringName, challenges: Dictionary = {}) -> int:
	## Compatibility alias for official daily rank.
	return get_daily_rank(challenge_id, challenges)


static func get_attempts(challenge_id: StringName, challenges: Dictionary = {}) -> int:
	var entry: Dictionary = _entry_for(challenge_id, challenges)
	return int(entry.get("attempts", 0))


static func record_result(
	challenge_id: StringName,
	score: int,
	elapsed_time: float,
	peak_active_sinks: int,
	meta: Dictionary = {},
	leaderboard_eligible: bool = true,
) -> Dictionary:
	var challenges: Dictionary = load_scores()
	var key := String(challenge_id)
	var entry: Dictionary = _normalize_entry(challenges.get(key, {}))
	var previous_personal: int = int(entry.get("personal_best_score", 0))
	var previous_official: int = int(entry.get("official_daily_score", 0))
	var is_new_personal: bool = score > previous_personal
	var is_new_official: bool = leaderboard_eligible and score > previous_official

	if is_new_personal:
		entry["personal_best_score"] = score
		entry["personal_best"] = score
		entry["best_score"] = score
		entry["best_time"] = elapsed_time
		entry["best_peak_active_sinks"] = peak_active_sinks
		entry["personal_best_time"] = elapsed_time
		entry["personal_best_peak_active_sinks"] = peak_active_sinks

	if is_new_official:
		entry["official_daily_score"] = score
		entry["official_best"] = score
		entry["official_best_time"] = elapsed_time
		entry["official_best_peak_active_sinks"] = peak_active_sinks
		## Optional rank from an online submit path — never invent one locally.
		var meta_rank: int = int(meta.get("official_daily_rank", meta.get("rank", 0)))
		if meta_rank > 0:
			entry["official_daily_rank"] = meta_rank
			entry["player_rank"] = meta_rank

	entry["last_score"] = score
	entry["last_time"] = elapsed_time
	entry["last_peak_active_sinks"] = peak_active_sinks
	entry["attempts"] = int(entry.get("attempts", 0)) + 1
	entry["last_leaderboard_eligible"] = leaderboard_eligible
	if not meta.is_empty():
		entry["last_meta"] = meta.duplicate(true)
	challenges[key] = entry
	save_scores(challenges)
	return {
		"best_score": int(entry.get("personal_best_score", 0)),
		"personal_best": int(entry.get("personal_best_score", 0)),
		"personal_best_score": int(entry.get("personal_best_score", 0)),
		"official_best": int(entry.get("official_daily_score", 0)),
		"official_daily_score": int(entry.get("official_daily_score", 0)),
		"official_daily_rank": int(entry.get("official_daily_rank", 0)),
		"is_new_best": is_new_personal,
		"is_new_personal_best": is_new_personal,
		"is_new_official_best": is_new_official,
		"previous_best": previous_personal,
		"previous_official_best": previous_official,
	}


static func _entry_for(challenge_id: StringName, challenges: Dictionary) -> Dictionary:
	var key := String(challenge_id)
	var store: Dictionary = challenges if not challenges.is_empty() else load_scores()
	return _normalize_entry(store.get(key, {}))


static func _normalize_all(challenges: Dictionary) -> Dictionary:
	var normalized: Dictionary = {}
	for key in challenges.keys():
		var entry = challenges[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		normalized[String(key)] = _normalize_entry(entry)
	return normalized


static func _normalize_entry(raw) -> Dictionary:
	var entry: Dictionary = {}
	if typeof(raw) == TYPE_DICTIONARY:
		entry = (raw as Dictionary).duplicate(true)

	var legacy_best: int = int(entry.get("best_score", 0))
	var personal: int = 0
	if entry.has("personal_best_score"):
		personal = int(entry.get("personal_best_score", 0))
	elif entry.has("personal_best"):
		personal = int(entry.get("personal_best", 0))
	else:
		personal = legacy_best

	var daily_score: int = 0
	if entry.has("official_daily_score"):
		daily_score = int(entry.get("official_daily_score", 0))
	elif entry.has("official_best"):
		daily_score = int(entry.get("official_best", 0))
	else:
		## v1 single-score saves: treat prior best as official-day result too.
		daily_score = legacy_best

	var daily_rank: int = 0
	if entry.has("official_daily_rank"):
		daily_rank = int(entry.get("official_daily_rank", 0))
	elif entry.has("player_rank"):
		daily_rank = int(entry.get("player_rank", 0))
	elif entry.has("rank"):
		daily_rank = int(entry.get("rank", 0))

	entry["personal_best_score"] = personal
	entry["personal_best"] = personal
	entry["best_score"] = personal
	entry["official_daily_score"] = daily_score
	entry["official_best"] = daily_score
	entry["official_daily_rank"] = maxi(0, daily_rank)
	if daily_rank > 0:
		entry["player_rank"] = daily_rank
	if not entry.has("attempts"):
		entry["attempts"] = 0
	return entry
