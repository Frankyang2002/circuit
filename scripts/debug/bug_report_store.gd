extends RefCounted
## Filesystem helpers for local bug-report directories.
class_name BugReportStore

const BugReportLoggerScript = preload("bug_report_logger.gd")

const REPORTS_ROOT := "user://bug_reports/"
const REPORT_JSON_NAME := "report.json"
const SCREENSHOT_NAME := "screenshot.png"
const LOG_NAME := "game.log"

static var reports_root: String = REPORTS_ROOT


static func use_test_root(path: String = "user://bug_reports_isolated_test/") -> void:
	reports_root = path


static func restore_default_root() -> void:
	reports_root = REPORTS_ROOT


static func make_directory_slug(datetime: Dictionary) -> String:
	return "bug_%04d-%02d-%02d_%02d%02d%02d" % [
		int(datetime.get("year", 1970)),
		int(datetime.get("month", 1)),
		int(datetime.get("day", 1)),
		int(datetime.get("hour", 0)),
		int(datetime.get("minute", 0)),
		int(datetime.get("second", 0)),
	]


static func uniquify_slug(base: String, existing_names: Array) -> String:
	var used: Dictionary = {}
	for name in existing_names:
		used[String(name)] = true
	if not used.has(base):
		return base
	var suffix: int = 2
	while used.has("%s_%d" % [base, suffix]):
		suffix += 1
	return "%s_%d" % [base, suffix]


static func datetime_from_system() -> Dictionary:
	return Time.get_datetime_dict_from_system()


static func list_directory_names(path: String) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	var dir := DirAccess.open(path)
	if dir == null:
		return names
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if dir.current_is_dir() and file_name != "." and file_name != "..":
			names.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	return names


static func allocate_report_directory(
	reports_root: String = "",
	datetime: Dictionary = {},
) -> Dictionary:
	var root := reports_root if not reports_root.is_empty() else BugReportStore.reports_root
	if not root.ends_with("/"):
		root += "/"
	var root_no_slash := root.rstrip("/")
	if FileAccess.file_exists(root_no_slash):
		BugReportLoggerScript.record_error("Reports root is a file, not a directory: %s" % root_no_slash)
		return {"ok": false, "path": "", "error": "root_create_failed"}
	var make_root := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root))
	if make_root != OK and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(root)):
		BugReportLoggerScript.record_error("Failed to create reports root: %s (%s)" % [root, error_string(make_root)])
		return {"ok": false, "path": "", "error": "root_create_failed"}
	var stamp: Dictionary = datetime if not datetime.is_empty() else datetime_from_system()
	var slug := uniquify_slug(make_directory_slug(stamp), list_directory_names(root))
	var report_dir := root + slug + "/"
	var make_dir := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	if make_dir != OK and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(report_dir)):
		BugReportLoggerScript.record_error("Failed to create report directory: %s (%s)" % [report_dir, error_string(make_dir)])
		return {"ok": false, "path": "", "error": "directory_create_failed"}
	return {"ok": true, "path": report_dir, "error": ""}


static func write_text_file(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		BugReportLoggerScript.record_error(
			"Failed to write %s (%s)" % [path, error_string(FileAccess.get_open_error())]
		)
		return false
	file.store_string(contents)
	return true


static func write_json_file(path: String, data: Dictionary) -> bool:
	return write_text_file(path, JSON.stringify(data, "\t"))


static func write_screenshot(path: String, image: Image) -> bool:
	if image == null or image.get_width() <= 0 or image.get_height() <= 0:
		return false
	var err := image.save_png(path)
	if err != OK:
		BugReportLoggerScript.record_error("Failed to save screenshot: %s (%s)" % [path, error_string(err)])
		return false
	return true
