extends RefCounted
class_name ProductionJob

const ProductionJobState = preload("production_job_state.gd")

var _job_id: int = -1
var _request_id: int = -1
var _generator_node_id: int = -1
var _route_id: int = -1
var _required_energy_tier: int = 1
var _queued_at_sim_time: float = 0.0
var _production_started_at: float = -1.0
var _production_duration: float = 0.0
var _production_remaining: float = 0.0
var _production_completed_at: float = -1.0
var _state: ProductionJobState.State = ProductionJobState.State.QUEUED


func _init(
	job_id: int,
	request_id: int,
	generator_node_id: int,
	route_id: int,
	required_energy_tier: int,
	queued_at_sim_time: float,
	production_duration: float,
) -> void:
	_job_id = job_id
	_request_id = request_id
	_generator_node_id = generator_node_id
	_route_id = route_id
	_required_energy_tier = required_energy_tier
	_queued_at_sim_time = queued_at_sim_time
	_production_duration = production_duration
	_production_remaining = production_duration


func get_job_id() -> int:
	return _job_id


func get_request_id() -> int:
	return _request_id


func get_generator_node_id() -> int:
	return _generator_node_id


func get_route_id() -> int:
	return _route_id


func get_required_energy_tier() -> int:
	return _required_energy_tier


func get_queued_at_sim_time() -> float:
	return _queued_at_sim_time


func get_production_started_at() -> float:
	return _production_started_at


func get_production_duration() -> float:
	return _production_duration


func get_production_remaining() -> float:
	return _production_remaining


func get_production_completed_at() -> float:
	return _production_completed_at


func get_state() -> ProductionJobState.State:
	return _state


func _set_state(new_state: ProductionJobState.State) -> void:
	_state = new_state


func _mark_producing(started_at: float) -> void:
	_state = ProductionJobState.State.PRODUCING
	_production_started_at = started_at
	_production_remaining = _production_duration


func _mark_ready(completed_at: float) -> void:
	_state = ProductionJobState.State.READY_FOR_RELEASE
	_production_remaining = 0.0
	_production_completed_at = completed_at


func _mark_cancelled() -> void:
	_state = ProductionJobState.State.CANCELLED


func _advance_remaining(delta: float) -> void:
	_production_remaining = maxf(0.0, _production_remaining - delta)


func to_snapshot_dictionary() -> Dictionary:
	return {
		"job_id": _job_id,
		"request_id": _request_id,
		"generator_node_id": _generator_node_id,
		"route_id": _route_id,
		"required_energy_tier": _required_energy_tier,
		"queued_at_sim_time": _queued_at_sim_time,
		"production_started_at": _production_started_at,
		"production_duration": _production_duration,
		"production_remaining": _production_remaining,
		"production_completed_at": _production_completed_at,
		"state": int(_state),
	}


static func from_snapshot_dictionary(data: Dictionary) -> ProductionJob:
	var job := ProductionJob.new(
		int(data.get("job_id", -1)),
		int(data.get("request_id", -1)),
		int(data.get("generator_node_id", -1)),
		int(data.get("route_id", -1)),
		int(data.get("required_energy_tier", 1)),
		float(data.get("queued_at_sim_time", 0.0)),
		float(data.get("production_duration", 0.0)),
	)
	job.restore_progress(
		int(data.get("state", ProductionJobState.State.QUEUED)),
		float(data.get("production_remaining", job._production_duration)),
		float(data.get("production_started_at", -1.0)),
		float(data.get("production_completed_at", -1.0)),
	)
	return job


func restore_progress(
	state: int,
	remaining: float,
	started_at: float,
	completed_at: float,
) -> void:
	_state = state
	_production_remaining = remaining
	_production_started_at = started_at
	_production_completed_at = completed_at
