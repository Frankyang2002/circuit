extends RefCounted
class_name TransformerMetrics

var input_queue_count: int = 0
var input_queue_capacity: int = 0
var active_processing_count: int = 0
var processing_slot_count: int = 0
var output_buffer_count: int = 0
var output_buffer_capacity: int = 0
var blocked_input_steps: int = 0
var blocked_output_steps: int = 0
var cumulative_processed: int = 0
var cumulative_cancelled: int = 0
var recent_wait_estimate: float = 0.0


func to_dictionary() -> Dictionary:
	return {
		"input_queue_count": input_queue_count,
		"input_queue_capacity": input_queue_capacity,
		"active_processing_count": active_processing_count,
		"processing_slot_count": processing_slot_count,
		"output_buffer_count": output_buffer_count,
		"output_buffer_capacity": output_buffer_capacity,
		"blocked_input_steps": blocked_input_steps,
		"blocked_output_steps": blocked_output_steps,
		"cumulative_processed": cumulative_processed,
		"cumulative_cancelled": cumulative_cancelled,
		"recent_wait_estimate": recent_wait_estimate,
	}
