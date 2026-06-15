extends RefCounted
class_name MergeLog

static var _blocked_log_keys: Dictionary = {}


static func merge_grant(
	outgoing_edge_id: int,
	incoming_edge_id: int,
	packet_id: int,
	cursor_next_edge_id: int,
) -> void:
	print(
		"[MergeGrant] outgoing=%d incoming=%d packet=%d cursor_next=%d"
		% [outgoing_edge_id, incoming_edge_id, packet_id, cursor_next_edge_id]
	)
	clear_blocked_for_outgoing(outgoing_edge_id)


static func merge_blocked(
	outgoing_edge_id: int,
	reason: String,
	contender_channel_ids: Array[int],
) -> void:
	var signature := _contender_signature(contender_channel_ids)
	var key: String = "merge:%d:%s:%s" % [outgoing_edge_id, reason, signature]
	if _blocked_log_keys.has(key):
		return
	_blocked_log_keys[key] = true
	print(
		"[MergeBlocked] outgoing=%d reason=%s contenders=%s"
		% [outgoing_edge_id, reason, str(contender_channel_ids)]
	)


static func merge_state_reset(outgoing_edge_id: int, reason: String) -> void:
	print("[MergeStateReset] outgoing=%d reason=%s" % [outgoing_edge_id, reason])
	clear_blocked_for_outgoing(outgoing_edge_id)


static func clear_blocked_for_outgoing(outgoing_edge_id: int) -> void:
	var prefix: String = "merge:%d:" % outgoing_edge_id
	var keys_to_erase: Array[String] = []
	for key in _blocked_log_keys.keys():
		if String(key).begins_with(prefix):
			keys_to_erase.append(String(key))
	for key in keys_to_erase:
		_blocked_log_keys.erase(key)


static func clear_all() -> void:
	_blocked_log_keys.clear()


static func has_blocked_key(outgoing_edge_id: int, reason: String, contender_channel_ids: Array[int]) -> bool:
	var signature := _contender_signature(contender_channel_ids)
	var key: String = "merge:%d:%s:%s" % [outgoing_edge_id, reason, signature]
	return _blocked_log_keys.has(key)


static func _contender_signature(contender_channel_ids: Array[int]) -> String:
	var sorted_ids: Array[int] = contender_channel_ids.duplicate()
	sorted_ids.sort()
	return ",".join(sorted_ids.map(func(id: int) -> String: return str(id)))
