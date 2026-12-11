extends RefCounted
## Facade for local bug reports: collect metadata, write files, attach optional extras.
## Full entity snapshots are not written yet; add game_state.json later beside report.json.
class_name BugReportManager

const BugReportCollectorScript = preload("bug_report_collector.gd")
const BugReportStoreScript = preload("bug_report_store.gd")
const BugReportLoggerScript = preload("bug_report_logger.gd")

const REPORTS_ROOT := BugReportStoreScript.REPORTS_ROOT
const EMPTY_DESCRIPTION_ERROR := "empty_description"
const REPORT_FORMAT_VERSION: int = 1


static func validate_description(description: String) -> String:
	if description.strip_edges().is_empty():
		return EMPTY_DESCRIPTION_ERROR
	return ""


static func build_report_payload(description: String, steps: String, metadata: Dictionary) -> Dictionary:
	var data: Dictionary = {}
	data["report_format_version"] = REPORT_FORMAT_VERSION
	_copy_if_present(data, metadata, "timestamp")
	_copy_if_present(data, metadata, "version")
	_copy_if_present(data, metadata, "mode")
	_copy_if_present(data, metadata, "level")
	_copy_if_present(data, metadata, "map")
	_copy_if_present(data, metadata, "map_id")
	_copy_if_present(data, metadata, "seed")
	_copy_if_present(data, metadata, "run_time_seconds")
	_copy_if_present(data, metadata, "paused")
	_copy_if_present(data, metadata, "game_speed")
	_copy_if_present(data, metadata, "os")
	_copy_if_present(data, metadata, "resolution")
	_copy_if_present(data, metadata, "window_mode")
	if metadata.has("grid") and metadata["grid"] is Dictionary and not (metadata["grid"] as Dictionary).is_empty():
		data["grid"] = (metadata["grid"] as Dictionary).duplicate(true)
	data["description"] = description.strip_edges()
	var steps_text := steps.strip_edges()
	if not steps_text.is_empty():
		data["steps"] = steps_text
	return data


static func collect_metadata(sources: Dictionary = {}) -> Dictionary:
	return BugReportCollectorScript.collect(sources)


static func save_report(
	description: String,
	steps: String = "",
	include_screenshot: bool = true,
	screenshot: Image = null,
	reports_root: String = "",
	sources: Dictionary = {},
) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"path": "",
		"error": "",
		"screenshot_saved": false,
		"log_saved": false,
	}
	var validation := validate_description(description)
	if not validation.is_empty():
		result["error"] = validation
		return result

	var allocated: Dictionary = BugReportStoreScript.allocate_report_directory(reports_root)
	if not bool(allocated.get("ok", false)):
		result["error"] = String(allocated.get("error", "directory_create_failed"))
		return result

	var report_dir := String(allocated.get("path", ""))
	result["path"] = report_dir
	var metadata := collect_metadata(sources)
	var payload := build_report_payload(description, steps, metadata)
	var json_ok := BugReportStoreScript.write_json_file(
		report_dir + BugReportStoreScript.REPORT_JSON_NAME,
		payload,
	)
	if not json_ok:
		result["error"] = "json_write_failed"
		return result

	if include_screenshot:
		if screenshot != null:
			result["screenshot_saved"] = BugReportStoreScript.write_screenshot(
				report_dir + BugReportStoreScript.SCREENSHOT_NAME,
				screenshot,
			)
			if not bool(result["screenshot_saved"]):
				BugReportLoggerScript.record_error("Screenshot capture/save failed; text report kept.")
		else:
			BugReportLoggerScript.record("Screenshot requested but no image was provided; text report kept.")

	var log_text := BugReportLoggerScript.collect_log_text()
	if not log_text.is_empty():
		result["log_saved"] = BugReportStoreScript.write_text_file(
			report_dir + BugReportStoreScript.LOG_NAME,
			log_text,
		)
		if not bool(result["log_saved"]):
			BugReportLoggerScript.record_error("Could not write game.log; text report kept.")

	result["ok"] = true
	return result


static func _copy_if_present(target: Dictionary, source: Dictionary, key: String) -> void:
	if not source.has(key):
		return
	var value = source[key]
	if value == null:
		return
	if value is String and String(value).is_empty():
		return
	target[key] = value
