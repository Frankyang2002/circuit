extends RefCounted
## Rolling score-per-second over the last 20 seconds of active gameplay time.
class_name ScoreThroughputTracker

const WINDOW_SECONDS: float = 20.0

var _gameplay_time: float = 0.0
var _events: Array[Dictionary] = []


func reset() -> void:
	_gameplay_time = 0.0
	_events.clear()


func advance_gameplay(delta: float) -> void:
	if delta <= 0.0:
		return
	_gameplay_time += delta
	_prune()


func record_score(amount: int) -> void:
	if amount <= 0:
		return
	_events.append({
		"time": _gameplay_time,
		"score": amount,
	})
	_prune()


func get_output_per_second() -> float:
	_prune()
	var total: int = 0
	for event in _events:
		total += int(event.get("score", 0))
	return float(total) / WINDOW_SECONDS


func format_output() -> String:
	return "%.1f/s" % get_output_per_second()


func _prune() -> void:
	var cutoff: float = _gameplay_time - WINDOW_SECONDS
	while not _events.is_empty() and float(_events[0].get("time", 0.0)) < cutoff:
		_events.remove_at(0)
