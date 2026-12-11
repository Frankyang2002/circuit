extends RefCounted
class_name DemandLog

const SinkEnergyTier = preload("../sink/sink_energy_tier.gd")
const BugReportLogger = preload("../../debug/bug_report_logger.gd")


static func demand_created(
	request_id: int,
	sink_node_id: int,
	tier: int,
	deadline_sim_time: float,
) -> void:
	print(
		"[DemandCreated] request=%d sink=%d tier=%s deadline=%.2f"
		% [request_id, sink_node_id, SinkEnergyTier.debug_name(tier), deadline_sim_time]
	)


static func sink_critical(sink_node_id: int, request_id: int, remaining: float) -> void:
	print(
		"[SinkCritical] sink=%d request=%d remaining=%.2f"
		% [sink_node_id, request_id, remaining]
	)


static func demand_delivered(request_id: int, sink_node_id: int, powered_for: float) -> void:
	print(
		"[DemandDelivered] request=%d sink=%d powered_for=%.2f"
		% [request_id, sink_node_id, powered_for]
	)


static func sink_failed(sink_node_id: int, request_id: int) -> void:
	print("[SinkFailed] sink=%d request=%d" % [sink_node_id, request_id])
	BugReportLogger.record_event(
		"SinkFailed",
		"sink=%d request=%d" % [sink_node_id, request_id],
	)
