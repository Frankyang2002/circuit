extends RefCounted
class_name TransferIntent

var packet_id: int = -1
var request_id: int = -1
var from_edge_id: int = -1
var to_edge_id: int = -1
var overflow_distance: float = 0.0
var from_edge_progress: float = 0.0


func _init(
	new_packet_id: int = -1,
	new_request_id: int = -1,
	new_from_edge_id: int = -1,
	new_to_edge_id: int = -1,
	new_overflow_distance: float = 0.0,
	new_from_edge_progress: float = 0.0,
) -> void:
	packet_id = new_packet_id
	request_id = new_request_id
	from_edge_id = new_from_edge_id
	to_edge_id = new_to_edge_id
	overflow_distance = new_overflow_distance
	from_edge_progress = new_from_edge_progress


static func create(
	packet_id: int,
	request_id: int,
	from_edge_id: int,
	to_edge_id: int,
	overflow_distance: float,
	from_edge_progress: float,
) -> TransferIntent:
	return TransferIntent.new(
		packet_id,
		request_id,
		from_edge_id,
		to_edge_id,
		overflow_distance,
		from_edge_progress,
	)
