extends RefCounted
class_name EdgeCongestionMetrics

const PacketMovementConfig = preload("packet_movement_config.gd")

const RECENT_BLOCKED_WINDOW: int = 60
const CONGESTED_OCCUPANCY_THRESHOLD: float = 0.75
const CONGESTED_BLOCKED_THRESHOLD: int = 8

var edge_id: int = -1
var packet_count: int = 0
var edge_length: float = 1.0
var occupancy_ratio: float = 0.0
var blocked_steps: int = 0
var recent_blocked_steps: int = 0
var waiting_merge_contenders: int = 0
var cumulative_grants: int = 0
var cumulative_denied: int = 0
var is_congested: bool = false

var _recent_blocked_ring: Array[int] = []
var _blocked_this_step: bool = false


func _init(edge_id_value: int = -1) -> void:
	edge_id = edge_id_value


func begin_fixed_step() -> void:
	waiting_merge_contenders = 0
	_blocked_this_step = false


func update_from_occupancy(count: int, length: float) -> void:
	packet_count = count
	edge_length = maxf(length, PacketMovementConfig.PROGRESS_EPSILON)
	occupancy_ratio = minf(
		1.0,
		float(packet_count) * PacketMovementConfig.MINIMUM_PACKET_SPACING / edge_length,
	)
	_recompute_congested()


func record_blocked_step() -> void:
	if _blocked_this_step:
		return
	_blocked_this_step = true
	blocked_steps += 1
	_recent_blocked_ring.append(1)
	while _recent_blocked_ring.size() > RECENT_BLOCKED_WINDOW:
		_recent_blocked_ring.pop_front()
	recent_blocked_steps = _sum_recent_blocked()
	_recompute_congested()


func record_grant() -> void:
	cumulative_grants += 1


func record_denial() -> void:
	cumulative_denied += 1


func to_dictionary() -> Dictionary:
	return {
		"edge_id": edge_id,
		"packet_count": packet_count,
		"edge_length": edge_length,
		"occupancy_ratio": occupancy_ratio,
		"blocked_steps": blocked_steps,
		"recent_blocked_steps": recent_blocked_steps,
		"waiting_merge_contenders": waiting_merge_contenders,
		"cumulative_grants": cumulative_grants,
		"cumulative_denied": cumulative_denied,
		"is_congested": is_congested,
	}


func _recompute_congested() -> void:
	is_congested = (
		occupancy_ratio >= CONGESTED_OCCUPANCY_THRESHOLD
		or recent_blocked_steps >= CONGESTED_BLOCKED_THRESHOLD
	)


func _sum_recent_blocked() -> int:
	var total: int = 0
	for value in _recent_blocked_ring:
		total += int(value)
	return total
