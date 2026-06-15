extends RefCounted
class_name TransformerQueueCostEstimator

const TransformerTimingConfig = preload("transformer_timing_config.gd")


static func estimate_wait(
	transformer_system,
	node_id: int,
	request_deadline: float,
	request_id: int,
) -> float:
	if transformer_system == null or not transformer_system.has_method("estimate_queue_wait"):
		return TransformerTimingConfig.duration_for_input_tier(1)
	return float(
		transformer_system.estimate_queue_wait(node_id, request_deadline, request_id)
	)
