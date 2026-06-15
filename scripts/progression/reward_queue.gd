extends RefCounted
class_name RewardQueue

const RewardQueueEntry = preload("reward_queue_entry.gd")

var _entries: Array = []


func size() -> int:
	return _entries.size()


func is_empty() -> bool:
	return _entries.is_empty()


func enqueue(entry) -> void:
	_entries.append(entry)


func peek():
	if _entries.is_empty():
		return null
	return _entries[0]


func pop_front():
	if _entries.is_empty():
		return null
	var entry = _entries[0]
	_entries.remove_at(0)
	return entry


func duplicate_entries() -> Array:
	var copies: Array = []
	for entry in _entries:
		if _is_entry(entry):
			var copy = RewardQueueEntry.new()
			copy.milestone_key = entry.milestone_key
			copy.milestone_id = entry.milestone_id
			copy.cycle_id = entry.cycle_id
			copy.reward_type = entry.reward_type
			copy.threshold = entry.threshold
			copy.cycle_index = entry.cycle_index
			copies.append(copy)
	return copies


func load_entries(entries: Array) -> void:
	_entries.clear()
	for raw in entries:
		if _is_entry(raw):
			_entries.append(raw)
		elif raw is Dictionary:
			_entries.append(RewardQueueEntry.from_dictionary(raw))


func to_dictionary_array() -> Array:
	var out: Array = []
	for entry in _entries:
		if _is_entry(entry):
			out.append(entry.to_dictionary())
	return out


func _is_entry(entry) -> bool:
	return entry != null and entry.get_script() == RewardQueueEntry
