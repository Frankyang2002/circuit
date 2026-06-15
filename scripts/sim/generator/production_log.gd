extends RefCounted
class_name ProductionLog

const EnergyTier = preload("../energy/energy_tier.gd")


static func production_queued(
	job_id: int,
	request_id: int,
	generator_node_id: int,
	tier: int,
	deadline: float,
) -> void:
	print(
		"[ProductionQueued] job=%d request=%d generator=%d tier=%s deadline=%.2f"
		% [job_id, request_id, generator_node_id, EnergyTier.debug_name(tier), deadline]
	)


static func production_started(
	job_id: int,
	request_id: int,
	generator_node_id: int,
	duration: float,
) -> void:
	print(
		"[ProductionStarted] job=%d request=%d generator=%d duration=%.2f"
		% [job_id, request_id, generator_node_id, duration]
	)


static func production_ready(
	job_id: int,
	request_id: int,
	generator_node_id: int,
	route_id: int,
) -> void:
	print(
		"[ProductionReady] job=%d request=%d generator=%d route=%d"
		% [job_id, request_id, generator_node_id, route_id]
	)


static func production_cancelled(job_id: int, request_id: int, reason: String) -> void:
	print(
		"[ProductionCancelled] job=%d request=%d reason=%s"
		% [job_id, request_id, reason]
	)


static func production_handoff_failed(
	request_id: int,
	route_id: int,
	generator_node_id: int,
	reason: String,
) -> void:
	print(
		"[ProductionHandoffFailed] request=%d route=%d generator=%d reason=%s"
		% [request_id, route_id, generator_node_id, reason]
	)
