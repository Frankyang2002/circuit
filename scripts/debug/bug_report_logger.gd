extends RefCounted
## Small ring-buffer plus optional copy of Godot's file log.
## Does not replace engine logging; used only when assembling a bug report.
class_name BugReportLogger

const MAX_ENTRIES: int = 200
const GODOT_LOG_PATH := "user://logs/godot.log"
const DEFAULT_MAX_CHARS: int = 100000

static var _entries: Array[String] = []


static func record(message: String) -> void:
	var trimmed := message.strip_edges()
	if trimmed.is_empty():
		return
	_entries.append(trimmed)
	while _entries.size() > MAX_ENTRIES:
		_entries.pop_front()


static func record_event(tag: String, details: String = "") -> void:
	if details.strip_edges().is_empty():
		record("[%s]" % tag)
	else:
		record("[%s] %s" % [tag, details.strip_edges()])


static func format_cell(cell: Vector3i) -> String:
	return "(%d,%d)" % [cell.x, cell.y]


static func record_error(message: String) -> void:
	record("ERROR: %s" % message)
	push_error("BugReport: %s" % message)


static func get_entries() -> Array[String]:
	return _entries.duplicate()


static func clear() -> void:
	_entries.clear()


static func collect_log_text(max_chars: int = DEFAULT_MAX_CHARS) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var file_text := read_godot_log_tail(max_chars)
	if not file_text.is_empty():
		parts.append(file_text)
	if not _entries.is_empty():
		if not parts.is_empty():
			parts.append("")
		parts.append("--- BugReportLogger ---")
		parts.append("\n".join(_entries))
	var combined := "\n".join(parts)
	if max_chars > 0 and combined.length() > max_chars:
		return combined.substr(combined.length() - max_chars)
	return combined


static func read_godot_log_tail(max_chars: int = DEFAULT_MAX_CHARS) -> String:
	if not FileAccess.file_exists(GODOT_LOG_PATH):
		return ""
	var file := FileAccess.open(GODOT_LOG_PATH, FileAccess.READ)
	if file == null:
		record_error("Could not read engine log: %s" % GODOT_LOG_PATH)
		return ""
	var text := file.get_as_text()
	if max_chars > 0 and text.length() > max_chars:
		return text.substr(text.length() - max_chars)
	return text
