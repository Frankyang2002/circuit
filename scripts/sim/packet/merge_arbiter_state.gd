extends RefCounted
class_name MergeArbiterState

var outgoing_edge_id: int = -1
var incoming_channels: Array[int] = []
var cursor_index: int = 0
var last_granted_incoming_edge_id: int = -1
var cumulative_grants: int = 0
var cumulative_denied: int = 0


func _init(outgoing_edge_id_value: int = -1) -> void:
	outgoing_edge_id = outgoing_edge_id_value


func next_channel_edge_id() -> int:
	if incoming_channels.is_empty():
		return -1
	var index: int = cursor_index % incoming_channels.size()
	return incoming_channels[index]


func duplicate_channels() -> Array[int]:
	return incoming_channels.duplicate()


func to_debug_dictionary() -> Dictionary:
	return {
		"outgoing_edge_id": outgoing_edge_id,
		"incoming_channels": incoming_channels.duplicate(),
		"cursor_index": cursor_index,
		"next_channel_edge_id": next_channel_edge_id(),
		"last_granted_incoming_edge_id": last_granted_incoming_edge_id,
		"cumulative_grants": cumulative_grants,
		"cumulative_denied": cumulative_denied,
	}
