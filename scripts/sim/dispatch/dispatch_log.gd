extends RefCounted
class_name DispatchLog

const EnergyTier = preload("../energy/energy_tier.gd")
const BugReportLogger = preload("../../debug/bug_report_logger.gd")


static func dispatch_reserved(
	request_id: int,
	generator_node_id: int,
	route_id: int,
	score: float,
	edge_ids: Array[int],
) -> void:
	print(
		"[DispatchReserved] request=%d generator=%d route=%d score=%.2f edges=%s"
		% [request_id, generator_node_id, route_id, score, str(edge_ids)]
	)


static func dispatch_no_route(
	request_id: int,
	sink_node_id: int,
	tier: int,
	reason: String,
) -> void:
	print(
		"[DispatchNoRoute] request=%d sink=%d tier=%s reason=%s"
		% [request_id, sink_node_id, EnergyTier.debug_name(tier), reason]
	)
	BugReportLogger.record_event(
		"RoutingFailure",
		"request=%d tier=%s reason=%s" % [request_id, EnergyTier.debug_name(tier), reason],
	)


static func route_invalidated(
	request_id: int,
	route_id: int,
	reason: String,
	detail: String,
	deadline_unchanged: float,
) -> void:
	print(
		"[RouteInvalidated] request=%d route=%d reason=%s %s deadline_unchanged=%.2f"
		% [request_id, route_id, reason, detail, deadline_unchanged]
	)


static func route_cleaned(request_id: int, route_id: int, final_state: String) -> void:
	print(
		"[RouteCleaned] request=%d route=%d final_state=%s"
		% [request_id, route_id, final_state]
	)
