extends RefCounted
class_name TransformerLog

const BugReportLogger = preload("../../debug/bug_report_logger.gd")

static var _blocked_keys: Dictionary = {}


static func clear_blocked(node_id: int, reason: String = "") -> void:
	if reason.is_empty():
		for key in _blocked_keys.keys():
			if String(key).begins_with("%d:" % node_id):
				_blocked_keys.erase(key)
		return
	_blocked_keys.erase("%d:%s" % [node_id, reason])


static func clear_all() -> void:
	_blocked_keys.clear()


static func queued(job_id: int, packet_id: int, transformer_node_id: int) -> void:
	print(
		"[TransformerQueued] job=%d packet=%d transformer=%d"
		% [job_id, packet_id, transformer_node_id]
	)


static func started(job_id: int, packet_id: int, transformer_node_id: int, duration: float) -> void:
	print(
		"[TransformerStarted] job=%d packet=%d transformer=%d duration=%.2f"
		% [job_id, packet_id, transformer_node_id, duration]
	)


static func ready(job_id: int, packet_id: int, transformer_node_id: int) -> void:
	print(
		"[TransformerReady] job=%d packet=%d transformer=%d"
		% [job_id, packet_id, transformer_node_id]
	)


static func input_blocked(packet_id: int, transformer_node_id: int, reason: String) -> void:
	var key := "%d:input:%s" % [transformer_node_id, reason]
	if _blocked_keys.has(key):
		return
	_blocked_keys[key] = true
	print(
		"[TransformerInputBlocked] packet=%d transformer=%d reason=%s"
		% [packet_id, transformer_node_id, reason]
	)
	if reason == "input_tier_mismatch":
		BugReportLogger.record_event(
			"TransformerConversionFailure",
			"packet=%d transformer=%d reason=%s" % [packet_id, transformer_node_id, reason],
		)


static func output_blocked(job_id: int, transformer_node_id: int, reason: String) -> void:
	var key := "%d:output:%s" % [transformer_node_id, reason]
	if _blocked_keys.has(key):
		return
	_blocked_keys[key] = true
	print(
		"[TransformerOutputBlocked] job=%d transformer=%d reason=%s"
		% [job_id, transformer_node_id, reason]
	)


static func released(job_id: int, packet_id: int, transformer_node_id: int, output_tier: int) -> void:
	clear_blocked(transformer_node_id)
	print(
		"[TransformerReleased] job=%d packet=%d transformer=%d tier=%d"
		% [job_id, packet_id, transformer_node_id, output_tier]
	)


static func cancelled(job_id: int, packet_id: int, reason: String) -> void:
	print(
		"[TransformerCancelled] job=%d packet=%d reason=%s"
		% [job_id, packet_id, reason]
	)
