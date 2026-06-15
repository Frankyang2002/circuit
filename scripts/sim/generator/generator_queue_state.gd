extends RefCounted
class_name GeneratorQueueState

const NOT_FOUND_ID: int = -1

var generator_node_id: int = -1
var queued_job_ids: Array[int] = []
var active_slot_job_ids: Array[int] = []
var ready_job_ids: Array[int] = []


func configure(generator_id: int, slot_count: int) -> void:
	generator_node_id = generator_id
	active_slot_job_ids.clear()
	for _i in range(maxi(1, slot_count)):
		active_slot_job_ids.append(NOT_FOUND_ID)


func set_slot_count(slot_count: int) -> void:
	var count: int = maxi(1, slot_count)
	while active_slot_job_ids.size() < count:
		active_slot_job_ids.append(NOT_FOUND_ID)
	while active_slot_job_ids.size() > count:
		var removed_id: int = active_slot_job_ids.pop_back()
		if removed_id != NOT_FOUND_ID:
			queued_job_ids.insert(0, removed_id)


func get_free_slot_index() -> int:
	for i in range(active_slot_job_ids.size()):
		if active_slot_job_ids[i] == NOT_FOUND_ID:
			return i
	return NOT_FOUND_ID


func remove_from_queue(job_id: int) -> void:
	var index: int = queued_job_ids.find(job_id)
	if index >= 0:
		queued_job_ids.remove_at(index)


func remove_from_ready(job_id: int) -> void:
	var index: int = ready_job_ids.find(job_id)
	if index >= 0:
		ready_job_ids.remove_at(index)


func clear_slot(slot_index: int) -> void:
	if slot_index >= 0 and slot_index < active_slot_job_ids.size():
		active_slot_job_ids[slot_index] = NOT_FOUND_ID


func occupy_slot(slot_index: int, job_id: int) -> void:
	if slot_index >= 0 and slot_index < active_slot_job_ids.size():
		active_slot_job_ids[slot_index] = job_id
