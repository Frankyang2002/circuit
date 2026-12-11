extends RefCounted
## Uploads an already-saved local bug report to the public Worker endpoint.
## Networking stays here; the UI only awaits the result. No secrets are stored.
class_name BugReportUploader

const BugReportStoreScript = preload("bug_report_store.gd")
const BugReportLoggerScript = preload("bug_report_logger.gd")

const ENDPOINT := "https://powergrid-bug-api.goldhex6.workers.dev"
const TIMEOUT_SECONDS := 12.0
const HTTP_RESULT_SUCCESS := 0


static func make_boundary() -> String:
	return "----PowerGridBoundary%d%d" % [Time.get_ticks_usec(), randi()]


static func collect_parts(report_dir: String) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"error": "",
		"parts": [],
	}
	var dir := _normalized_dir(report_dir)
	if dir.is_empty():
		result["error"] = "missing_report_dir"
		return result
	var report_path := dir + BugReportStoreScript.REPORT_JSON_NAME
	if not FileAccess.file_exists(report_path):
		result["error"] = "missing_report_json"
		return result
	var report_bytes := FileAccess.get_file_as_bytes(report_path)
	if report_bytes.is_empty():
		result["error"] = "empty_report_json"
		return result
	var parts: Array = []
	parts.append(_part("report", BugReportStoreScript.REPORT_JSON_NAME, "application/json", report_bytes))
	var screenshot_path := dir + BugReportStoreScript.SCREENSHOT_NAME
	if FileAccess.file_exists(screenshot_path):
		var shot_bytes := FileAccess.get_file_as_bytes(screenshot_path)
		if not shot_bytes.is_empty():
			parts.append(_part("screenshot", BugReportStoreScript.SCREENSHOT_NAME, "image/png", shot_bytes))
	var log_path := dir + BugReportStoreScript.LOG_NAME
	if FileAccess.file_exists(log_path):
		var log_bytes := FileAccess.get_file_as_bytes(log_path)
		if not log_bytes.is_empty():
			parts.append(_part("log", BugReportStoreScript.LOG_NAME, "text/plain", log_bytes))
	result["ok"] = true
	result["parts"] = parts
	return result


static func build_multipart(parts: Array, boundary: String) -> PackedByteArray:
	var body := PackedByteArray()
	for part in parts:
		if not part is Dictionary:
			continue
		var field := String(part.get("field", ""))
		var filename := String(part.get("filename", ""))
		var content_type := String(part.get("content_type", "application/octet-stream"))
		var bytes: PackedByteArray = part.get("bytes", PackedByteArray())
		_append_utf8(body, "--%s\r\n" % boundary)
		_append_utf8(
			body,
			'Content-Disposition: form-data; name="%s"; filename="%s"\r\n' % [field, filename],
		)
		_append_utf8(body, "Content-Type: %s\r\n\r\n" % content_type)
		body.append_array(bytes)
		_append_utf8(body, "\r\n")
	_append_utf8(body, "--%s--\r\n" % boundary)
	return body


static func prepare_request(report_dir: String, boundary: String = "") -> Dictionary:
	var collected := collect_parts(report_dir)
	if not bool(collected.get("ok", false)):
		return {
			"ok": false,
			"error": String(collected.get("error", "prepare_failed")),
			"body": PackedByteArray(),
			"headers": PackedStringArray(),
			"boundary": "",
			"parts": [],
		}
	var bound := boundary if not boundary.is_empty() else make_boundary()
	var body := build_multipart(collected.get("parts", []), bound)
	var headers := PackedStringArray([
		"Content-Type: multipart/form-data; boundary=%s" % bound,
	])
	return {
		"ok": true,
		"error": "",
		"body": body,
		"headers": headers,
		"boundary": bound,
		"parts": collected.get("parts", []),
	}


static func parse_response(http_result: int, status_code: int, body: PackedByteArray) -> Dictionary:
	var parsed: Dictionary = {
		"ok": false,
		"report_id": "",
		"error": "",
		"status_code": status_code,
	}
	if http_result != HTTP_RESULT_SUCCESS:
		parsed["error"] = _http_result_status(http_result)
		return parsed
	if status_code < 200 or status_code >= 300:
		parsed["error"] = "http_%d" % status_code
		var failed = _try_parse_json(body)
		if failed is Dictionary and String(failed.get("error", "")) != "":
			parsed["error"] = String(failed.get("error"))
		return parsed
	var data = _try_parse_json(body)
	if not data is Dictionary:
		parsed["error"] = "malformed_response"
		return parsed
	if not bool(data.get("ok", false)):
		var message := String(data.get("error", ""))
		parsed["error"] = message if not message.is_empty() else "rejected"
		return parsed
	parsed["ok"] = true
	parsed["report_id"] = String(data.get("report_id", ""))
	return parsed


static func validate_upload_target(report_dir: String, host: Node) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"report_id": "",
		"error": "",
		"status_code": 0,
		"prepared": {},
	}
	var prepared := prepare_request(report_dir)
	if not bool(prepared.get("ok", false)):
		result["error"] = String(prepared.get("error", "prepare_failed"))
		return result
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		result["error"] = "no_http_host"
		return result
	result["ok"] = true
	result["prepared"] = prepared
	return result


static func upload_saved_report(report_dir: String, host: Node) -> Dictionary:
	var validated := validate_upload_target(report_dir, host)
	if not bool(validated.get("ok", false)):
		var failed: Dictionary = {
			"ok": false,
			"report_id": "",
			"error": String(validated.get("error", "upload_failed")),
			"status_code": 0,
		}
		BugReportLoggerScript.record_event("BugReportUploadFailed", "status=%s" % failed["error"])
		return failed

	var prepared: Dictionary = validated.get("prepared", {})
	BugReportLoggerScript.record_event("BugReportUploadStarted")
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT_SECONDS
	http.use_threads = true
	host.add_child(http)
	var err := http.request_raw(
		ENDPOINT,
		prepared["headers"],
		HTTPClient.METHOD_POST,
		prepared["body"],
	)
	if err != OK:
		BugReportLoggerScript.record_event("BugReportUploadFailed", "status=request_failed")
		_free_http(http)
		return {
			"ok": false,
			"report_id": "",
			"error": "request_failed",
			"status_code": 0,
		}

	var completed: Array = await http.request_completed
	_free_http(http)
	var http_result: int = int(completed[0]) if completed.size() > 0 else -1
	var status_code: int = int(completed[1]) if completed.size() > 1 else 0
	var response_body: PackedByteArray = completed[3] if completed.size() > 3 else PackedByteArray()
	var parsed := parse_response(http_result, status_code, response_body)
	if bool(parsed.get("ok", false)):
		var report_id := String(parsed.get("report_id", ""))
		var details := "report_id=%s" % report_id if not report_id.is_empty() else "report_id="
		BugReportLoggerScript.record_event("BugReportUploadSuccess", details)
	else:
		BugReportLoggerScript.record_event(
			"BugReportUploadFailed",
			"status=%s" % String(parsed.get("error", "upload_failed")),
		)
	return parsed


static func packed_contains_text(data: PackedByteArray, text: String) -> bool:
	var needle := text.to_utf8_buffer()
	var needle_size: int = needle.size()
	var data_size: int = data.size()
	if needle_size == 0 or needle_size > data_size:
		return false
	var last: int = data_size - needle_size
	for i in range(last + 1):
		var matched := true
		for j in range(needle_size):
			if data[i + j] != needle[j]:
				matched = false
				break
		if matched:
			return true
	return false


static func _part(field: String, filename: String, content_type: String, bytes: PackedByteArray) -> Dictionary:
	return {
		"field": field,
		"filename": filename,
		"content_type": content_type,
		"bytes": bytes,
	}


static func _normalized_dir(report_dir: String) -> String:
	var dir := report_dir.strip_edges()
	if dir.is_empty():
		return ""
	if not dir.ends_with("/"):
		dir += "/"
	return dir


static func _append_utf8(body: PackedByteArray, text: String) -> void:
	body.append_array(text.to_utf8_buffer())


static func _try_parse_json(body: PackedByteArray) -> Variant:
	if body.is_empty():
		return null
	var text := body.get_string_from_utf8().strip_edges()
	if text.is_empty() or (not text.begins_with("{") and not text.begins_with("[")):
		return null
	return JSON.parse_string(text)


static func _http_result_status(http_result: int) -> String:
	match http_result:
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "dns"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "tls"
		HTTPRequest.RESULT_TIMEOUT:
			return "timeout"
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CONNECTION_ERROR:
			return "connect"
		HTTPRequest.RESULT_NO_RESPONSE:
			return "no_response"
		_:
			return "transport_%d" % http_result


static func _free_http(http: HTTPRequest) -> void:
	if http == null or not is_instance_valid(http):
		return
	http.cancel_request()
	http.queue_free()
