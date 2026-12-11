extends Node
## Per-generator production queues. Universal and dedicated generators share this system.
## Job duration is fixed at enqueue; speed upgrades affect only future jobs.
class_name GeneratorSystem

const ProductionJob = preload("production_job.gd")
const ProductionJobState = preload("production_job_state.gd")
const ProductionTimingConfig = preload("production_timing_config.gd")
const ProductionLog = preload("production_log.gd")
const GeneratorQueueState = preload("generator_queue_state.gd")
const DemandRequestState = preload("../demand/demand_request_state.gd")

signal job_started(job_id: int, request_id: int)
signal job_ready(job_id: int, request_id: int)
signal availability_changed()

const NOT_FOUND_ID: int = -1
const HYPOTHETICAL_JOB_ID_OFFSET: int = 1_000_000_000

var paused: bool = false
var time_scale: float = 1.0

var _sim
var _next_job_id: int = 1
var _availability_revision: int = 0
var _jobs: Dictionary = {}
var _request_to_job: Dictionary = {}
var _route_to_job: Dictionary = {}
var _queues: Dictionary = {}
var _sim_time: float = 0.0


func configure(level_simulation) -> void:
	_sim = level_simulation
	if _sim != null and _sim.sinks != null:
		if not _sim.sinks.request_became_terminal.is_connected(_on_request_became_terminal):
			_sim.sinks.request_became_terminal.connect(_on_request_became_terminal)


func advance(raw_delta: float) -> void:
	if paused or raw_delta <= 0.0:
		return
	var delta: float = raw_delta * time_scale
	_sim_time += delta
	_cleanup_terminal_jobs()
	_fill_slots()
	_advance_active_jobs(delta)
	_fill_slots()


func get_availability_revision() -> int:
	return _availability_revision


func get_sim_time() -> float:
	return _sim_time


func get_job(job_id: int) -> ProductionJob:
	return _jobs.get(job_id)


func get_job_for_request(request_id: int) -> ProductionJob:
	var job_id: int = _request_to_job.get(request_id, NOT_FOUND_ID)
	if job_id <= 0:
		return null
	return get_job(job_id)


func get_queue_state(generator_node_id: int) -> GeneratorQueueState:
	return _queues.get(generator_node_id)


func get_request_for_job(job: ProductionJob):
	if job == null or _sim == null or _sim.sinks == null:
		return null
	return _sim.sinks.get_request(job.get_request_id())


func enqueue_for_request(
	request_id: int,
	route_id: int,
	generator_node_id: int,
	required_energy_tier: int,
) -> bool:
	if _sim == null or _sim.sinks == null or _sim.generators == null:
		return false
	if not _sim.sinks.can_enqueue_production(request_id):
		return false
	if _request_to_job.has(request_id):
		var existing_id: int = _request_to_job[request_id]
		var existing: ProductionJob = _jobs.get(existing_id)
		if existing != null and existing.get_state() != ProductionJobState.State.CANCELLED:
			return true
	var runtime = _sim.generators.get_runtime(generator_node_id)
	if runtime == null or not runtime.enabled:
		return false
	if not _sim.generators.can_produce(generator_node_id, required_energy_tier):
		return false
	_ensure_queue_state(generator_node_id, runtime.production_slot_count)
	var request = _sim.sinks.get_request(request_id)
	if request == null:
		return false
	# Duration snapshot at enqueue — active jobs keep this value if upgrades change later.
	var duration: float = _production_duration_for_job(required_energy_tier, runtime)
	var job := ProductionJob.new(
		_next_job_id,
		request_id,
		generator_node_id,
		route_id,
		required_energy_tier,
		_sim_time,
		duration,
	)
	_next_job_id += 1
	_jobs[job.get_job_id()] = job
	_request_to_job[request_id] = job.get_job_id()
	_route_to_job[route_id] = job.get_job_id()
	_insert_job_edf(generator_node_id, job.get_job_id())
	_bump_availability()
	ProductionLog.production_queued(
		job.get_job_id(),
		request_id,
		generator_node_id,
		required_energy_tier,
		request.failure_deadline_sim_time,
	)
	return true


func cancel_job_for_request(request_id: int, reason: String) -> bool:
	var job_id: int = _request_to_job.get(request_id, NOT_FOUND_ID)
	if job_id <= 0:
		return false
	return _cancel_job(job_id, reason)


func cancel_jobs_for_generator(generator_node_id: int, reason: String) -> Array[int]:
	var cancelled_requests: Array[int] = []
	var queue_state: GeneratorQueueState = _queues.get(generator_node_id)
	if queue_state == null:
		return cancelled_requests
	var job_ids: Array[int] = []
	job_ids.append_array(queue_state.queued_job_ids)
	for slot_job_id in queue_state.active_slot_job_ids:
		if slot_job_id > 0 and slot_job_id not in job_ids:
			job_ids.append(slot_job_id)
	job_ids.append_array(queue_state.ready_job_ids)
	for job_id in job_ids:
		var job: ProductionJob = _jobs.get(job_id)
		if job == null or job.get_state() == ProductionJobState.State.CANCELLED:
			continue
		var request_id: int = job.get_request_id()
		if _cancel_job(job_id, reason) and request_id not in cancelled_requests:
			cancelled_requests.append(request_id)
	return cancelled_requests


func debug_consume_ready_job(job_id: int) -> bool:
	return consume_ready_job(job_id)


func consume_ready_job(job_id: int) -> bool:
	var job: ProductionJob = _jobs.get(job_id)
	if job == null or job.get_state() != ProductionJobState.State.READY_FOR_RELEASE:
		return false
	var queue_state: GeneratorQueueState = _queues.get(job.get_generator_node_id())
	if queue_state != null:
		queue_state.remove_from_ready(job_id)
	_remove_job_mappings(job)
	_bump_availability()
	return true


func get_ready_release_candidates() -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for generator_node_id in _queues.keys():
		var queue_state: GeneratorQueueState = _queues[generator_node_id]
		for buffer_index in range(queue_state.ready_job_ids.size()):
			var job_id: int = queue_state.ready_job_ids[buffer_index]
			candidates.append({
				"job_id": job_id,
				"generator_node_id": int(generator_node_id),
				"buffer_index": buffer_index,
			})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["generator_node_id"] != b["generator_node_id"]:
			return int(a["generator_node_id"]) < int(b["generator_node_id"])
		if a["buffer_index"] != b["buffer_index"]:
			return int(a["buffer_index"]) < int(b["buffer_index"])
		return int(a["job_id"]) < int(b["job_id"])
	)
	return candidates


func get_primary_producing_job(generator_node_id: int) -> ProductionJob:
	var queue_state: GeneratorQueueState = _queues.get(generator_node_id)
	if queue_state == null:
		return null
	for slot_index in range(queue_state.active_slot_job_ids.size()):
		var job_id: int = queue_state.active_slot_job_ids[slot_index]
		if job_id <= 0:
			continue
		var job: ProductionJob = _jobs.get(job_id)
		if job == null:
			continue
		if job.get_state() == ProductionJobState.State.PRODUCING:
			return job
	return null


func get_production_progress(job: ProductionJob) -> float:
	if job == null:
		return 0.0
	var duration: float = job.get_production_duration()
	if duration <= 0.0:
		return 1.0
	return clampf(1.0 - (job.get_production_remaining() / duration), 0.0, 1.0)


func get_debug_state(generator_node_id: int) -> Dictionary:
	var runtime = _sim.generators.get_runtime(generator_node_id) if _sim != null else null
	var queue_state: GeneratorQueueState = _queues.get(generator_node_id)
	var active_jobs: Array = []
	var ready_count: int = 0
	var queue_length: int = 0
	if queue_state != null:
		queue_length = queue_state.queued_job_ids.size()
		ready_count = queue_state.ready_job_ids.size()
		for slot_index in range(queue_state.active_slot_job_ids.size()):
			var job_id: int = queue_state.active_slot_job_ids[slot_index]
			if job_id <= 0:
				continue
			var job: ProductionJob = _jobs.get(job_id)
			if job == null:
				continue
			active_jobs.append({
				"job_id": job.get_job_id(),
				"request_id": job.get_request_id(),
				"remaining": job.get_production_remaining(),
				"state": job.get_state(),
			})
	return {
		"generator_node_id": generator_node_id,
		"tiers": runtime.producible_tiers.duplicate() if runtime != null else [],
		"slot_count": runtime.production_slot_count if runtime != null else 0,
		"queue_length": queue_length,
		"active_jobs": active_jobs,
		"ready_count": ready_count,
		"availability_revision": _availability_revision,
	}


func on_generator_registered(generator_node_id: int, slot_count: int) -> void:
	_ensure_queue_state(generator_node_id, slot_count)


func on_generator_unregistered(generator_node_id: int) -> Array[int]:
	return cancel_jobs_for_generator(generator_node_id, "generator_unregistered")


func on_generator_disabled(generator_node_id: int) -> Array[int]:
	return cancel_jobs_for_generator(generator_node_id, "generator_disabled")


func _ensure_queue_state(generator_node_id: int, slot_count: int) -> void:
	if not _queues.has(generator_node_id):
		var queue_state := GeneratorQueueState.new()
		queue_state.configure(generator_node_id, slot_count)
		_queues[generator_node_id] = queue_state
		return
	var queue_state: GeneratorQueueState = _queues[generator_node_id]
	queue_state.set_slot_count(slot_count)


func _insert_job_edf(generator_node_id: int, job_id: int) -> void:
	var queue_state: GeneratorQueueState = _queues.get(generator_node_id)
	var job: ProductionJob = _jobs.get(job_id)
	if queue_state == null or job == null:
		return
	var request = _sim.sinks.get_request(job.get_request_id())
	if request == null:
		return
	var insert_index: int = queue_state.queued_job_ids.size()
	for i in range(queue_state.queued_job_ids.size()):
		var other_id: int = queue_state.queued_job_ids[i]
		var other_job: ProductionJob = _jobs.get(other_id)
		if other_job == null:
			continue
		var other_request = _sim.sinks.get_request(other_job.get_request_id())
		if other_request == null:
			continue
		if _edf_before(request, job.get_job_id(), other_request, other_job.get_job_id()):
			insert_index = i
			break
	queue_state.queued_job_ids.insert(insert_index, job_id)


func _edf_before(
	request_a,
	job_id_a: int,
	request_b,
	job_id_b: int,
) -> bool:
	if request_a.failure_deadline_sim_time != request_b.failure_deadline_sim_time:
		return request_a.failure_deadline_sim_time < request_b.failure_deadline_sim_time
	if request_a.request_id != request_b.request_id:
		return request_a.request_id < request_b.request_id
	return job_id_a < job_id_b


func _fill_slots() -> void:
	for generator_node_id in _queues.keys():
		var queue_state: GeneratorQueueState = _queues[generator_node_id]
		while queue_state.queued_job_ids.size() > 0:
			var slot_index: int = queue_state.get_free_slot_index()
			if slot_index == NOT_FOUND_ID:
				break
			var job_id: int = queue_state.queued_job_ids[0]
			queue_state.queued_job_ids.remove_at(0)
			_start_job_in_slot(generator_node_id, slot_index, job_id)


func _start_job_in_slot(generator_node_id: int, slot_index: int, job_id: int) -> void:
	var job: ProductionJob = _jobs.get(job_id)
	if job == null or job.get_state() != ProductionJobState.State.QUEUED:
		return
	if not _sim.sinks.begin_production(job.get_request_id()):
		queue_state_requeue_front(generator_node_id, job_id)
		return
	job._mark_producing(_sim_time)
	var queue_state: GeneratorQueueState = _queues[generator_node_id]
	queue_state.occupy_slot(slot_index, job_id)
	_bump_availability()
	ProductionLog.production_started(
		job.get_job_id(),
		job.get_request_id(),
		generator_node_id,
		job.get_production_duration(),
	)
	job_started.emit(job.get_job_id(), job.get_request_id())


func queue_state_requeue_front(generator_node_id: int, job_id: int) -> void:
	var queue_state: GeneratorQueueState = _queues.get(generator_node_id)
	if queue_state == null:
		return
	_insert_job_edf(generator_node_id, job_id)


func _advance_active_jobs(delta: float) -> void:
	for generator_node_id in _queues.keys():
		var queue_state: GeneratorQueueState = _queues[generator_node_id]
		for slot_index in range(queue_state.active_slot_job_ids.size()):
			var job_id: int = queue_state.active_slot_job_ids[slot_index]
			if job_id <= 0:
				continue
			var job: ProductionJob = _jobs.get(job_id)
			if job == null or job.get_state() != ProductionJobState.State.PRODUCING:
				continue
			job._advance_remaining(delta)
			if job.get_production_remaining() > 0.0:
				continue
			job._mark_ready(_sim_time)
			queue_state.clear_slot(slot_index)
			queue_state.ready_job_ids.append(job_id)
			_bump_availability()
			ProductionLog.production_ready(
				job.get_job_id(),
				job.get_request_id(),
				generator_node_id,
				job.get_route_id(),
			)
			job_ready.emit(job.get_job_id(), job.get_request_id())


func _cancel_job(job_id: int, reason: String) -> bool:
	var job: ProductionJob = _jobs.get(job_id)
	if job == null or job.get_state() == ProductionJobState.State.CANCELLED:
		return false
	var generator_node_id: int = job.get_generator_node_id()
	var queue_state: GeneratorQueueState = _queues.get(generator_node_id)
	if queue_state != null:
		queue_state.remove_from_queue(job_id)
		queue_state.remove_from_ready(job_id)
		for slot_index in range(queue_state.active_slot_job_ids.size()):
			if queue_state.active_slot_job_ids[slot_index] == job_id:
				queue_state.clear_slot(slot_index)
	job._mark_cancelled()
	_remove_job_mappings(job)
	_bump_availability()
	ProductionLog.production_cancelled(job.get_job_id(), job.get_request_id(), reason)
	return true


func _remove_job_mappings(job: ProductionJob) -> void:
	if job == null:
		return
	if _request_to_job.get(job.get_request_id(), NOT_FOUND_ID) == job.get_job_id():
		_request_to_job.erase(job.get_request_id())
	if _route_to_job.get(job.get_route_id(), NOT_FOUND_ID) == job.get_job_id():
		_route_to_job.erase(job.get_route_id())


func _cleanup_terminal_jobs() -> void:
	if _sim == null or _sim.sinks == null:
		return
	for request_id in _request_to_job.keys():
		var request = _sim.sinks.get_request(int(request_id))
		if request == null:
			continue
		if request.state in [
			DemandRequestState.State.FAILED,
			DemandRequestState.State.DELIVERED,
			DemandRequestState.State.CANCELLED,
		]:
			cancel_job_for_request(int(request_id), "request_terminal")


func _on_request_became_terminal(request_id: int, _final_state: int) -> void:
	cancel_job_for_request(request_id, "request_terminal")


func reset_for_run() -> void:
	_next_job_id = 1
	_availability_revision = 0
	_jobs.clear()
	_request_to_job.clear()
	_route_to_job.clear()
	_queues.clear()
	_sim_time = 0.0
	paused = false


func capture_snapshot() -> Dictionary:
	var jobs: Array = []
	for job_id in _jobs.keys():
		var job: ProductionJob = _jobs[job_id]
		if job != null:
			jobs.append(job.to_snapshot_dictionary())
	var queues: Array = []
	for generator_id in _queues.keys():
		var queue: GeneratorQueueState = _queues[generator_id]
		if queue == null:
			continue
		queues.append({
			"generator_node_id": int(queue.generator_node_id),
			"queued_job_ids": queue.queued_job_ids.duplicate(),
			"active_slot_job_ids": queue.active_slot_job_ids.duplicate(),
			"ready_job_ids": queue.ready_job_ids.duplicate(),
		})
	return {
		"sim_time": _sim_time,
		"next_job_id": _next_job_id,
		"availability_revision": _availability_revision,
		"jobs": jobs,
		"queues": queues,
	}


func restore_snapshot(data: Dictionary) -> void:
	reset_for_run()
	_sim_time = float(data.get("sim_time", 0.0))
	_next_job_id = maxi(1, int(data.get("next_job_id", 1)))
	_availability_revision = int(data.get("availability_revision", 0))
	for job_data in data.get("jobs", []):
		if typeof(job_data) != TYPE_DICTIONARY:
			continue
		var job: ProductionJob = ProductionJob.from_snapshot_dictionary(job_data)
		if job.get_job_id() <= 0:
			continue
		_jobs[job.get_job_id()] = job
		_request_to_job[job.get_request_id()] = job.get_job_id()
		_route_to_job[job.get_route_id()] = job.get_job_id()
		_next_job_id = maxi(_next_job_id, job.get_job_id() + 1)
	for queue_data in data.get("queues", []):
		if typeof(queue_data) != TYPE_DICTIONARY:
			continue
		var generator_id: int = int(queue_data.get("generator_node_id", -1))
		if generator_id <= 0:
			continue
		var queue := GeneratorQueueState.new()
		var active_ids: Array = queue_data.get("active_slot_job_ids", [])
		queue.configure(generator_id, maxi(1, active_ids.size()))
		queue.queued_job_ids.clear()
		for job_id in queue_data.get("queued_job_ids", []):
			queue.queued_job_ids.append(int(job_id))
		queue.active_slot_job_ids.clear()
		for job_id in active_ids:
			queue.active_slot_job_ids.append(int(job_id))
		queue.ready_job_ids.clear()
		for job_id in queue_data.get("ready_job_ids", []):
			queue.ready_job_ids.append(int(job_id))
		_queues[generator_id] = queue


func _bump_availability() -> void:
	_availability_revision += 1
	availability_changed.emit()


func _production_duration_for_job(tier: int, runtime) -> float:
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null and _sim.upgrade_service.modifiers != null:
		return _sim.upgrade_service.modifiers.get_production_duration(
			tier,
			runtime.generator_node_id,
			runtime.is_universal,
		)
	return ProductionTimingConfig.duration_for_tier(tier, runtime)
