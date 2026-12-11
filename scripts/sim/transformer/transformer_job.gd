extends RefCounted
class_name TransformerJob

const TransformerJobState = preload("transformer_job_state.gd")
const TransformerRules = preload("transformer_rules.gd")

var transformer_job_id: int = -1
var packet_id: int = -1
var request_id: int = -1
var route_id: int = -1
var transformer_node_id: int = -1
var input_tier: int = 1
var output_tier: int = 2
var current_tier: int = 1
var queued_at_sim_time: float = 0.0
var processing_started_at: float = -1.0
var processing_duration: float = 0.0
var processing_remaining: float = 0.0
var hop_durations: Array[float] = []
var hop_index: int = 0
var hop_remaining: float = 0.0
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
	hop_duration_values: Array = [],
) -> void:
	transformer_job_id = job_id
	packet_id = packet_id_value
	request_id = request_id_value
	route_id = route_id_value
	transformer_node_id = transformer_node_id_value
	input_tier = input_tier_value
	output_tier = output_tier_value
	current_tier = input_tier_value
	queued_at_sim_time = queued_at
	processing_duration = duration
	processing_remaining = duration
	configure_hops(hop_duration_values)


func configure_hops(hop_duration_values: Array) -> void:
	hop_durations.clear()
	for value in hop_duration_values:
		hop_durations.append(float(value))
	if hop_durations.is_empty() and processing_duration > 0.0:
		hop_durations.append(processing_duration)
	hop_index = 0
	hop_remaining = hop_durations[0] if not hop_durations.is_empty() else 0.0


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


func get_current_tier() -> int:
	return current_tier


func get_stage_tiers() -> Array[int]:
	return TransformerRules.inclusive_tier_path(input_tier, output_tier)


func get_hop_count() -> int:
	return hop_durations.size()


func mark_processing(started_at: float) -> void:
	state = TransformerJobState.State.PROCESSING
	processing_started_at = started_at
	processing_remaining = processing_duration
	current_tier = input_tier
	hop_index = 0
	hop_remaining = hop_durations[0] if not hop_durations.is_empty() else processing_duration


func mark_ready_for_output() -> void:
	state = TransformerJobState.State.READY_FOR_OUTPUT
	processing_remaining = 0.0
	hop_remaining = 0.0
	current_tier = output_tier


func mark_cancelled() -> void:
	state = TransformerJobState.State.CANCELLED
	processing_remaining = 0.0
	hop_remaining = 0.0


func advance_processing(delta: float) -> bool:
	if state != TransformerJobState.State.PROCESSING:
		return false
	var remaining_delta: float = delta
	var tier_changed := false
	while remaining_delta > 0.0 and state == TransformerJobState.State.PROCESSING:
		if hop_remaining <= 0.0:
			if not _complete_current_hop():
				break
			tier_changed = true
			continue
		var step: float = minf(remaining_delta, hop_remaining)
		hop_remaining -= step
		processing_remaining = maxf(0.0, processing_remaining - step)
		remaining_delta -= step
		if hop_remaining <= 0.0:
			if _complete_current_hop():
				tier_changed = true
	return tier_changed


func get_stage_fill_ratios() -> Array[float]:
	var stages: Array[int] = get_stage_tiers()
	var fills: Array[float] = []
	fills.resize(stages.size())
	for i in range(fills.size()):
		fills[i] = 0.0
	if fills.is_empty():
		return fills
	if state == TransformerJobState.State.READY_FOR_OUTPUT:
		for i in range(fills.size()):
			fills[i] = 1.0
		return fills
	var hop_progress: float = 1.0
	if hop_index < hop_durations.size() and hop_durations[hop_index] > 0.0:
		hop_progress = clampf(1.0 - (hop_remaining / hop_durations[hop_index]), 0.0, 1.0)
	elif hop_remaining <= 0.0:
		hop_progress = 1.0
	if hop_index <= 0:
		if hop_progress < 0.5:
			fills[0] = hop_progress * 2.0
		else:
			fills[0] = 1.0
			if fills.size() > 1:
				fills[1] = (hop_progress - 0.5) * 2.0
		return fills
	for i in range(mini(hop_index + 1, fills.size())):
		fills[i] = 1.0
	var filling_index: int = hop_index + 1
	if filling_index < fills.size():
		fills[filling_index] = hop_progress
	return fills


func _complete_current_hop() -> bool:
	var stages: Array[int] = get_stage_tiers()
	var next_index: int = hop_index + 1
	if next_index < stages.size():
		current_tier = stages[next_index]
	hop_index += 1
	if hop_index >= hop_durations.size():
		current_tier = output_tier
		processing_remaining = 0.0
		hop_remaining = 0.0
		mark_ready_for_output()
		return true
	hop_remaining = hop_durations[hop_index]
	return true
