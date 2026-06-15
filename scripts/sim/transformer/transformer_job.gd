extends RefCounted
class_name TransformerJob

const TransformerJobState = preload("transformer_job_state.gd")

var transformer_job_id: int = -1
var packet_id: int = -1
var request_id: int = -1
var route_id: int = -1
var transformer_node_id: int = -1
var input_tier: int = 1
var output_tier: int = 2
var queued_at_sim_time: float = 0.0
var processing_started_at: float = -1.0
var processing_duration: float = 0.0
var processing_remaining: float = 0.0
var state: TransformerJobState.State = TransformerJobState.State.QUEUED


func _init(
	job_id: int,
	packet_id_value: int,
	request_id_value: int,
	route_id_value: int,
	transformer_node_id_value: int,
	input_tier_value: int,
	output_tier_value: int,
	queued_at: float,
	duration: float,
) -> void:
	transformer_job_id = job_id
	packet_id = packet_id_value
	request_id = request_id_value
	route_id = route_id_value
	transformer_node_id = transformer_node_id_value
	input_tier = input_tier_value
	output_tier = output_tier_value
	queued_at_sim_time = queued_at
	processing_duration = duration
	processing_remaining = duration


func get_job_id() -> int:
	return transformer_job_id


func get_packet_id() -> int:
	return packet_id


func get_request_id() -> int:
	return request_id


func get_route_id() -> int:
	return route_id


func get_transformer_node_id() -> int:
	return transformer_node_id


func get_state() -> TransformerJobState.State:
	return state


func get_processing_remaining() -> float:
	return processing_remaining


func mark_processing(started_at: float) -> void:
	state = TransformerJobState.State.PROCESSING
	processing_started_at = started_at
	processing_remaining = processing_duration


func mark_ready_for_output() -> void:
	state = TransformerJobState.State.READY_FOR_OUTPUT
	processing_remaining = 0.0


func mark_cancelled() -> void:
	state = TransformerJobState.State.CANCELLED
	processing_remaining = 0.0


func advance_processing(delta: float) -> void:
	if state != TransformerJobState.State.PROCESSING:
		return
	processing_remaining = maxf(0.0, processing_remaining - delta)
