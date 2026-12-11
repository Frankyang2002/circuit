extends RefCounted
## Test-only persistence isolation.
##
## Every store that writes to user:// is redirected under ROOT before any suite
## runs, so the headless suite can never read, rewrite, quarantine or delete the
## developer's real save data. Cleanup only touches the explicit paths listed in
## _isolated_files() and _isolated_directories(), each re-checked against
## is_safe_cleanup_target() so a broad target such as user:// can never be hit.
class_name TestSaveIsolation

const CampaignProgressSaveDataScript = preload("res://scripts/run/campaign_progress_save_data.gd")
const CampaignAutosaveStoreScript = preload("res://scripts/run/campaign_autosave_store.gd")
const DailyChallengeSaveDataScript = preload("res://scripts/run/daily_challenge_save_data.gd")
const FreePlaySaveDataScript = preload("res://scripts/run/free_play_save_data.gd")
const GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
const BugReportStoreScript = preload("res://scripts/debug/bug_report_store.gd")

const ROOT := "user://test_isolated/"

const CAMPAIGN_PROGRESS_PATH := ROOT + "campaign_progress.save"
const CAMPAIGN_AUTOSAVE_PATH := ROOT + "campaign_autosave.save"
const DAILY_SCORES_PATH := ROOT + "daily_challenge_scores.save"
const FREE_PLAY_SCORES_PATH := ROOT + "free_play_scores.save"
const GAME_SETTINGS_PATH := ROOT + "game_settings.save"
const BUG_REPORTS_ROOT := ROOT + "bug_reports/"

## Scratch artifacts owned by individual suites rather than by a production store.
## Declared here so verify() can prove they sit inside ROOT and never collide
## with a production path, and so no suite invents its own user:// convention.
const GAME_SETTINGS_TEMP_PATH := ROOT + "game_settings_temp.save"
const BUG_REPORTS_TEST_ROOT := ROOT + "bug_reports_test/"
const BUG_REPORT_BLOCKER_PATH := ROOT + "bug_report_blocker"


## Point every persistent store at ROOT. Returns false if isolation cannot be proven.
static func isolate_all() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	CampaignProgressSaveDataScript.use_test_path(CAMPAIGN_PROGRESS_PATH)
	CampaignAutosaveStoreScript.use_test_path(CAMPAIGN_AUTOSAVE_PATH)
	DailyChallengeSaveDataScript.use_test_path(DAILY_SCORES_PATH)
	FreePlaySaveDataScript.use_test_path(FREE_PLAY_SCORES_PATH)
	GameSettingsScript.use_test_path(GAME_SETTINGS_PATH)
	BugReportStoreScript.use_test_root(BUG_REPORTS_ROOT)
	return verify().get("ok", false)


## Active vs production path for every store and scratch artifact, plus any
## isolation problems found. Callers must refuse to run suites unless ok is true.
static func verify() -> Dictionary:
	var entries: Array = []
	var root_problems := _root_problems()
	for row in _store_rows() + _scratch_rows():
		var active := String(row.get("active", ""))
		var production := String(row.get("production", ""))
		var problems: Array = root_problems.duplicate()
		if active.is_empty():
			problems.append("path is empty")
		if not production.is_empty() and active == production:
			problems.append("path equals production path")
		if not active.begins_with(ROOT):
			problems.append("path is outside %s" % ROOT)
		if active == ROOT:
			problems.append("path is the isolated root itself")
		for known in _production_paths():
			if active == known:
				problems.append("path collides with production path %s" % known)
		entries.append({
			"store": String(row.get("store", "")),
			"active": active,
			"production": production,
			"isolated": problems.is_empty(),
			"problems": problems,
		})
	var ok := true
	for entry in entries:
		if not bool(entry.get("isolated", false)):
			ok = false
	return {"ok": ok, "entries": entries}


## True when path may be deleted by test cleanup. Rejects broad targets such as
## user://, the project root, and the isolated root itself.
static func is_safe_cleanup_target(path: String) -> bool:
	if path.is_empty() or not _root_problems().is_empty():
		return false
	if not path.begins_with(ROOT):
		return false
	return path.rstrip("/") != ROOT.rstrip("/")


static func _root_problems() -> Array:
	var problems: Array = []
	if ROOT.is_empty():
		problems.append("isolated root is empty")
		return problems
	if not ROOT.begins_with("user://"):
		problems.append("isolated root is not under user://")
	if ROOT.trim_prefix("user://").rstrip("/").is_empty():
		problems.append("isolated root is the whole user:// directory")
	if not ROOT.ends_with("/"):
		problems.append("isolated root is not a directory path")
	return problems


static func _production_paths() -> Array:
	return [
		CampaignProgressSaveDataScript.DEFAULT_SAVE_PATH,
		CampaignAutosaveStoreScript.DEFAULT_SAVE_PATH,
		DailyChallengeSaveDataScript.SAVE_PATH,
		FreePlaySaveDataScript.SAVE_PATH,
		GameSettingsScript.SAVE_PATH,
		BugReportStoreScript.REPORTS_ROOT,
	]


## Delete the explicitly named isolated files and the isolated scratch
## directories. Every target is re-checked by is_safe_cleanup_target() first.
static func reset_all() -> void:
	for path in _isolated_files():
		_delete_if_exists(path)
		_delete_if_exists(path + ".tmp")
		_delete_if_exists(path + ".corrupt")
	for dir_path in _isolated_directories():
		_delete_directory_if_exists(dir_path)
	CampaignAutosaveStoreScript.invalidate_cache()
	GameSettingsScript.reset_cache()


## Names of any entries left under ROOT. Used to prove teardown emptied it.
static func list_residual_entries() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	var dir := DirAccess.open(ROOT)
	if dir == null:
		return names
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			names.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	return names


static func describe() -> String:
	var lines: PackedStringArray = PackedStringArray()
	var report := verify()
	lines.append("SAVE_ISOLATION: root=%s ok=%s" % [ROOT, str(report.get("ok", false))])
	for entry in report.get("entries", []):
		var production := String(entry.get("production", ""))
		lines.append(
			"  %-20s %-46s %s%s"
			% [
				String(entry.get("store", "")),
				String(entry.get("active", "")),
				"(production %s)" % production if not production.is_empty() else "(suite scratch)",
				"" if bool(entry.get("isolated", false)) else "  !! " + ", ".join(entry.get("problems", [])),
			]
		)
	return "\n".join(lines)


static func _store_rows() -> Array:
	return [
		{
			"store": "campaign_progress",
			"active": CampaignProgressSaveDataScript.save_path,
			"production": CampaignProgressSaveDataScript.DEFAULT_SAVE_PATH,
		},
		{
			"store": "campaign_autosave",
			"active": CampaignAutosaveStoreScript.save_path,
			"production": CampaignAutosaveStoreScript.DEFAULT_SAVE_PATH,
		},
		{
			"store": "daily_scores",
			"active": DailyChallengeSaveDataScript.save_path,
			"production": DailyChallengeSaveDataScript.SAVE_PATH,
		},
		{
			"store": "free_play_scores",
			"active": FreePlaySaveDataScript.save_path,
			"production": FreePlaySaveDataScript.SAVE_PATH,
		},
		{
			"store": "game_settings",
			"active": GameSettingsScript.save_path,
			"production": GameSettingsScript.SAVE_PATH,
		},
		{
			"store": "bug_reports",
			"active": BugReportStoreScript.reports_root,
			"production": BugReportStoreScript.REPORTS_ROOT,
		},
	]


## Suite-owned scratch artifacts that have no production counterpart.
static func _scratch_rows() -> Array:
	return [
		{"store": "settings_temp", "active": GAME_SETTINGS_TEMP_PATH, "production": ""},
		{"store": "bug_reports_scratch", "active": BUG_REPORTS_TEST_ROOT, "production": ""},
		{"store": "bug_report_blocker", "active": BUG_REPORT_BLOCKER_PATH, "production": ""},
	]


static func _isolated_files() -> Array:
	return [
		CAMPAIGN_PROGRESS_PATH,
		CAMPAIGN_AUTOSAVE_PATH,
		DAILY_SCORES_PATH,
		FREE_PLAY_SCORES_PATH,
		GAME_SETTINGS_PATH,
		GAME_SETTINGS_TEMP_PATH,
		BUG_REPORT_BLOCKER_PATH,
	]


static func _isolated_directories() -> Array:
	return [BUG_REPORTS_ROOT, BUG_REPORTS_TEST_ROOT]


static func _delete_if_exists(path: String) -> void:
	if not is_safe_cleanup_target(path):
		push_error("TestSaveIsolation: refusing to delete unsafe target: %s" % path)
		return
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func _delete_directory_if_exists(path: String) -> void:
	if not is_safe_cleanup_target(path):
		push_error("TestSaveIsolation: refusing to remove unsafe directory: %s" % path)
		return
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child := path.path_join(entry)
			if dir.current_is_dir():
				_delete_directory_if_exists(child + "/")
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(child))
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
