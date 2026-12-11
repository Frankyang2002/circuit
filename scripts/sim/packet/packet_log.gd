extends RefCounted
class_name PacketLog

const EnergyTier = preload("../energy/energy_tier.gd")
const BugReportLogger = preload("../../debug/bug_report_logger.gd")


static func packet_released(
	packet_id: int,
	request_id: int,
	generator_node_id: int,
	route_id: int,
	tier: int,
) -> void:
	print(
		"[PacketReleased] packet=%d request=%d generator=%d route=%d tier=%s"
		% [packet_id, request_id, generator_node_id, route_id, EnergyTier.debug_name(tier)]
	)


static func packet_release_blocked(
	request_id: int,
	job_id: int,
	edge_id: int,
	reason: String,
) -> void:
	print(
		"[PacketReleaseBlocked] request=%d job=%d edge=%d reason=%s"
		% [request_id, job_id, edge_id, reason]
	)


static func packet_blocked(packet_id: int, edge_id: int, reason: String) -> void:
	print("[PacketBlocked] packet=%d edge=%d reason=%s" % [packet_id, edge_id, reason])


static func packet_edge_entered(packet_id: int, edge_id: int, route_index: int) -> void:
	print(
		"[PacketEdgeEntered] packet=%d edge=%d route_index=%d"
		% [packet_id, edge_id, route_index]
	)


static func packet_arrived(packet_id: int, request_id: int, sink_node_id: int) -> void:
	print(
		"[PacketArrived] packet=%d request=%d sink=%d"
		% [packet_id, request_id, sink_node_id]
	)


static func packet_destroyed(packet_id: int, request_id: int, reason: String) -> void:
	print(
		"[PacketDestroyed] packet=%d request=%d reason=%s"
		% [packet_id, request_id, reason]
	)
	BugReportLogger.record_event(
		"PacketDestroyed",
		"packet=%d request=%d reason=%s" % [packet_id, request_id, reason],
	)
