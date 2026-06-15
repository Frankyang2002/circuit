extends RefCounted
class_name EdgeOccupancy

const PacketMovementConfig = preload("packet_movement_config.gd")

var edge_id: int = -1
var packet_ids: Array[int] = []


func _init(edge_id_value: int = -1) -> void:
	edge_id = edge_id_value


func can_enter(progress_by_packet: Dictionary, packet_progress: float = 0.0) -> bool:
	if packet_ids.is_empty():
		return true
	var min_progress: float = INF
	for packet_id in packet_ids:
		min_progress = minf(min_progress, float(progress_by_packet.get(packet_id, 0.0)))
	return (
		min_progress
		>= PacketMovementConfig.MINIMUM_PACKET_SPACING + packet_progress - PacketMovementConfig.PROGRESS_EPSILON
	)


func get_packet_ahead(packet_id: int) -> int:
	var index: int = packet_ids.find(packet_id)
	if index < 0:
		return -1
	if index >= packet_ids.size() - 1:
		return -1
	return packet_ids[index + 1]


func insert_packet(packet_id: int, progress_by_packet: Dictionary) -> void:
	if packet_id in packet_ids:
		return
	packet_ids.append(packet_id)
	resort(progress_by_packet)


func remove_packet(packet_id: int) -> void:
	var index: int = packet_ids.find(packet_id)
	if index >= 0:
		packet_ids.remove_at(index)


func resort(progress_by_packet: Dictionary) -> void:
	packet_ids.sort_custom(func(a: int, b: int) -> bool:
		var a_progress: float = float(progress_by_packet.get(a, 0.0))
		var b_progress: float = float(progress_by_packet.get(b, 0.0))
		if a_progress != b_progress:
			return a_progress < b_progress
		return a < b
	)
