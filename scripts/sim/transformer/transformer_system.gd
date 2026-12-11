extends Node
## Tier-conversion queues at transformer nodes. Shares production-speed modifiers with generators.
class_name TransformerSystem

const TransformerJob = preload("transformer_job.gd")
const TransformerJobState = preload("transformer_job_state.gd")
const TransformerQueueState = preload("transformer_queue_state.gd")
const TransformerRules = preload("transformer_rules.gd")
const TransformerTimingConfig = preload("transformer_timing_config.gd")
const TransformerLog = preload("transformer_log.gd")
const TransformerMetrics = preload("transformer_metrics.gd")
const PacketState = preload("../packet/packet_state.gd")
const DemandRequestState = preload("../demand/demand_request_state.gd")

const NOT_FOUND_ID: int = -1
const HYPOTHETICAL_JOB_ID_OFFSET: int = 2_000_000_000
const INF: float = 1.0e30

var paused: bool = false
var time_scale: float = 1.0

var _sim
var _next_job_id: int = 1
var _jobs: Dictionary = {}
var _packet_to_job: Dictionary = {}
var _queues: Dictionary = {}
var _metrics: Dictionary = {}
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


func get_sim_time() -> float:
	return _sim_time


func get_job(job_id: int) -> TransformerJob:
	return _jobs.get(job_id)


func get_job_for_packet(packet_id: int) -> TransformerJob:
	var job_id: int = _packet_to_job.get(packet_id, NOT_FOUND_ID)
	if job_id <= 0:
		return null
	return get_job(job_id)


func get_queue_state(transformer_node_id: int) -> TransformerQueueState:
	return _queues.get(transformer_node_id)


func on_transformer_registered(node_id: int) -> void:
	var runtime = _registry().get_runtime(node_id) if _registry() != null else null
	if runtime == null:
		return
	_ensure_queue_state(node_id, runtime.processing_slot_count)


func estimate_queue_wait(node_id: int, hypothetical_deadline: float, request_id: int) -> float:
	var runtime = _registry().get_runtime(node_id) if _registry() != null else null
	var queue_state: TransformerQueueState = _queues.get(node_id)
	if runtime == null or queue_state == null:
		return TransformerTimingConfig.duration_for_input_tier(1)

	var slot_count: int = maxi(1, queue_state.active_slot_job_ids.size())
	var slot_available: Array[float] = []
	slot_available.resize(slot_count)
	for i in range(slot_count):
		slot_available[i] = 0.0

	for slot_index in range(queue_state.active_slot_job_ids.size()):
		var job_id: int = queue_state.active_slot_job_ids[slot_index]
		if job_id <= 0:
			continue
		var job: TransformerJob = _jobs.get(job_id)
		if job == null:
			continue
		if job.get_state() == TransformerJobState.State.PROCESSING:
			slot_available[slot_index] = job.get_processing_remaining()
		elif job.get_state() == TransformerJobState.State.READY_FOR_OUTPUT:
			slot_available[slot_index] = INF

	var entries: Array = []
	for queued_job_id in queue_state.queued_job_ids:
		var queued_job: TransformerJob = _jobs.get(queued_job_id)
		if queued_job == null:
			continue
		var request = _sim.sinks.get_request(queued_job.get_request_id()) if _sim != null else null
		if request == null:
			continue
		entries.append({
			"deadline": request.failure_deadline_sim_time,
			"request_id": request.request_id,
			"job_id": queued_job.get_job_id(),
			"duration": queued_job.processing_duration,
			"is_hypothetical": false,
		})

	entries.append({
		"deadline": hypothetical_deadline,
		"request_id": request_id,
		"job_id": HYPOTHETICAL_JOB_ID_OFFSET + request_id,
		"duration": _hypothetical_processing_duration(runtime.input_tier, node_id),
		"is_hypothetical": true,
	})

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["deadline"] != b["deadline"]:
			return a["deadline"] < b["deadline"]
		if a["request_id"] != b["request_id"]:
			return a["request_id"] < b["request_id"]
		return a["job_id"] < b["job_id"]
	)

	for entry in entries:
		var earliest_slot: int = 0
		var earliest_time: float = slot_available[0]
		for i in range(1, slot_count):
			if slot_available[i] < earliest_time:
				earliest_time = slot_available[i]
				earliest_slot = i
		if entry.get("is_hypothetical", false):
			return earliest_time
		slot_available[earliest_slot] = earliest_time + float(entry["duration"])

	return 0.0


func try_admit_packet(packet_id: int) -> bool:
	if _sim == null or _sim.packet_system == null:
		return false
	var packet = _sim.packet_system.get_packet(packet_id)
	if packet == null:
		return false
	var route = _sim.dispatcher.get_route(packet.route_id) if _sim.dispatcher != null else null
	if route == null:
		return false
	var node_ids: Array[int] = route.get_node_ids()
	var edge_index: int = packet.route_edge_index
	if edge_index + 1 >= node_ids.size():
		return false
	var transformer_node_id: int = node_ids[edge_index + 1]
	var runtime = _registry().get_runtime(transformer_node_id) if _registry() != null else null
	if runtime == null or not runtime.enabled:
		TransformerLog.input_blocked(packet_id, transformer_node_id, "transformer_unregistered")
		return false
	if not route.is_transformer_after_edge(edge_index):
		return false
	var transformer_step = route.get_transformer_step_for_node(transformer_node_id)
	if transformer_step == null:
		TransformerLog.input_blocked(packet_id, transformer_node_id, "input_tier_mismatch")
		return false
	var input_tier: int = packet.energy_tier
	var output_tier: int = transformer_step.get_tier_after()
	if transformer_step.get_tier_before() != input_tier:
		TransformerLog.input_blocked(packet_id, transformer_node_id, "input_tier_mismatch")
		return false
	if not runtime.is_valid_transition(input_tier, output_tier):
		TransformerLog.input_blocked(packet_id, transformer_node_id, "input_tier_mismatch")
		return false

	_ensure_queue_state(transformer_node_id, runtime.processing_slot_count)
	var queue_state: TransformerQueueState = _queues[transformer_node_id]
	if queue_state.queued_job_ids.size() >= runtime.input_queue_capacity:
		_record_blocked_input(transformer_node_id)
		TransformerLog.input_blocked(packet_id, transformer_node_id, "transformer_queue_full")
		return false
	if _packet_to_job.has(packet_id):
		return false

	var hop_durations: Array[float] = _hop_durations_for_conversion(
		input_tier,
		output_tier,
		transformer_node_id,
	)
	var duration: float = 0.0
	for hop_duration in hop_durations:
		duration += hop_duration
	var job := TransformerJob.new(
		_next_job_id,
		packet_id,
		packet.request_id,
		packet.route_id,
		transformer_node_id,
		input_tier,
		output_tier,
		_sim_time,
		duration,
		hop_durations,
	)
	_next_job_id += 1
	_jobs[job.get_job_id()] = job
	_packet_to_job[packet_id] = job.get_job_id()
	_insert_job_edf(transformer_node_id, job.get_job_id())

	packet.state = PacketState.State.WAITING_AT_TRANSFORMER
	packet.transformer_node_id = transformer_node_id
	packet.transformer_job_id = job.get_job_id()
	_sim.packet_system.on_packet_admitted_to_transformer(packet_id, transformer_node_id)

	TransformerLog.queued(job.get_job_id(), packet_id, transformer_node_id)
	TransformerLog.clear_blocked(transformer_node_id, "transformer_queue_full")
	return true


func attempt_ready_outputs() -> void:
	var job_ids: Array[int] = _collect_output_candidates()
	for job_id in job_ids:
		_try_release_job_output(job_id)


func cancel_job_for_packet(packet_id: int, reason: String) -> bool:
	var job_id: int = _packet_to_job.get(packet_id, NOT_FOUND_ID)
	if job_id <= 0:
		return false
	return _cancel_job(job_id, reason)


func cancel_job_for_request(request_id: int, reason: String) -> bool:
	var cancelled := false
	for packet_id_key in _packet_to_job.keys():
		var job_id: int = int(_packet_to_job[packet_id_key])
		var job: TransformerJob = _jobs.get(job_id)
		if job == null or job.get_request_id() != request_id:
			continue
		if _cancel_job(job_id, reason):
			cancelled = true
	return cancelled


func cancel_jobs_for_transformer(transformer_node_id: int, reason: String) -> Array[int]:
	var cancelled_packets: Array[int] = []
	var queue_state: TransformerQueueState = _queues.get(transformer_node_id)
	if queue_state == null:
		return cancelled_packets
	var job_ids: Array[int] = []
	job_ids.append_array(queue_state.queued_job_ids)
	for slot_job_id in queue_state.active_slot_job_ids:
		if slot_job_id > 0 and slot_job_id not in job_ids:
			job_ids.append(slot_job_id)
	job_ids.append_array(queue_state.output_buffer_job_ids)
	for job_id in job_ids:
		var job: TransformerJob = _jobs.get(job_id)
		if job == null or job.get_state() == TransformerJobState.State.CANCELLED:
			continue
		if _cancel_job(job_id, reason):
			cancelled_packets.append(job.get_packet_id())
	return cancelled_packets


func on_topology_changed() -> void:
	attempt_ready_outputs()


func get_primary_processing_job(transformer_node_id: int) -> TransformerJob:
	var queue_state: TransformerQueueState = _queues.get(transformer_node_id)
	if queue_state == null:
		return null
	for slot_index in range(queue_state.active_slot_job_ids.size()):
		var job_id: int = queue_state.active_slot_job_ids[slot_index]
		if job_id <= 0:
			continue
		var job: TransformerJob = _jobs.get(job_id)
		if job == null:
			continue
		if job.get_state() == TransformerJobState.State.PROCESSING:
			return job
	return null


func get_processing_progress(job: TransformerJob) -> float:
	if job == null:
		return 0.0
	if job.processing_duration <= 0.0:
		return 1.0
	return clampf(
		1.0 - (job.get_processing_remaining() / job.processing_duration),
		0.0,
		1.0,
	)


func get_stage_progress_state(job: TransformerJob) -> Dictionary:
	if job == null:
		return {}
	return {
		"stage_tiers": job.get_stage_tiers(),
		"fills": job.get_stage_fill_ratios(),
		"current_tier": job.get_current_tier(),
		"output_tier": job.output_tier,
		"input_tier": job.input_tier,
		"processing": job.get_state() == TransformerJobState.State.PROCESSING,
	}


func get_transformer_metrics(node_id: int) -> Dictionary:
	var metrics: TransformerMetrics = _metrics.get(node_id)
	if metrics == null:
		return {}
	return metrics.to_dictionary()


func get_transformer_debug_state(node_id: int) -> Dictionary:
	var runtime = _registry().get_runtime(node_id) if _registry() != null else null
	var queue_state: TransformerQueueState = _queues.get(node_id)
	var active_jobs: Array = []
	if queue_state != null:
		for slot_index in range(queue_state.active_slot_job_ids.size()):
			var job_id: int = queue_state.active_slot_job_ids[slot_index]
			if job_id <= 0:
				continue
			var job: TransformerJob = _jobs.get(job_id)
			if job == null:
				continue
			active_jobs.append({
				"job_id": job.get_job_id(),
				"packet_id": job.get_packet_id(),
				"remaining": job.get_processing_remaining(),
				"state": job.get_state(),
			})
	return {
		"transformer_node_id": node_id,
		"input_tier": runtime.input_tier if runtime != null else -1,
		"output_tier": runtime.output_tier if runtime != null else -1,
		"enabled": runtime.enabled if runtime != null else false,
		"queue_length": queue_state.queued_job_ids.size() if queue_state != null else 0,
		"buffer_length": queue_state.output_buffer_job_ids.size() if queue_state != null else 0,
		"active_jobs": active_jobs,
	}


func _registry():
	return _sim.transformers if _sim != null and "transformers" in _sim else null


func _ensure_queue_state(transformer_node_id: int, slot_count: int) -> void:
	if not _queues.has(transformer_node_id):
		var queue_state := TransformerQueueState.new()
		queue_state.configure(transformer_node_id, slot_count)
		_queues[transformer_node_id] = queue_state
		_metrics[transformer_node_id] = TransformerMetrics.new()
		return
	var queue_state: TransformerQueueState = _queues[transformer_node_id]
	queue_state.set_slot_count(slot_count)


func _insert_job_edf(transformer_node_id: int, job_id: int) -> void:
	var queue_state: TransformerQueueState = _queues.get(transformer_node_id)
	var job: TransformerJob = _jobs.get(job_id)
	if queue_state == null or job == null:
		return
	var request = _sim.sinks.get_request(job.get_request_id())
	if request == null:
		return
	var insert_index: int = queue_state.queued_job_ids.size()
	for i in range(queue_state.queued_job_ids.size()):
		var other_id: int = queue_state.queued_job_ids[i]
		var other_job: TransformerJob = _jobs.get(other_id)
		if other_job == null:
			continue
		var other_request = _sim.sinks.get_request(other_job.get_request_id())
		if other_request == null:
			continue
		if _edf_before(request, job.get_job_id(), other_request, other_job.get_job_id()):
			insert_index = i
			break
	queue_state.queued_job_ids.insert(insert_index, job_id)
	_sync_metrics(transformer_node_id)


func _edf_before(request_a, job_id_a: int, request_b, job_id_b: int) -> bool:
	if request_a.failure_deadline_sim_time != request_b.failure_deadline_sim_time:
		return request_a.failure_deadline_sim_time < request_b.failure_deadline_sim_time
	if request_a.request_id != request_b.request_id:
		return request_a.request_id < request_b.request_id
	return job_id_a < job_id_b


func _fill_slots() -> void:
	for transformer_node_id in _queues.keys():
		var queue_state: TransformerQueueState = _queues[transformer_node_id]
		while queue_state.queued_job_ids.size() > 0:
			var slot_index: int = queue_state.get_free_slot_index()
			if slot_index == NOT_FOUND_ID:
				break
			var job_id: int = queue_state.queued_job_ids[0]
			queue_state.queued_job_ids.remove_at(0)
			_start_job_in_slot(int(transformer_node_id), slot_index, job_id)


func _start_job_in_slot(transformer_node_id: int, slot_index: int, job_id: int) -> void:
	var job: TransformerJob = _jobs.get(job_id)
	if job == null or job.get_state() != TransformerJobState.State.QUEUED:
		return
	job.mark_processing(_sim_time)
	var queue_state: TransformerQueueState = _queues[transformer_node_id]
	queue_state.occupy_slot(slot_index, job_id)
	var packet = _sim.packet_system.get_packet(job.get_packet_id())
	if packet != null:
		packet.state = PacketState.State.IN_TRANSFORMER
	_sync_job_packet_tier(job)
	TransformerLog.started(job.get_job_id(), job.get_packet_id(), transformer_node_id, job.processing_duration)
	_sync_metrics(transformer_node_id)


func _advance_active_jobs(delta: float) -> void:
	for transformer_node_id in _queues.keys():
		var queue_state: TransformerQueueState = _queues[transformer_node_id]
		var runtime = _registry().get_runtime(int(transformer_node_id)) if _registry() != null else null
		if runtime == null:
			continue
		for slot_index in range(queue_state.active_slot_job_ids.size()):
			var job_id: int = queue_state.active_slot_job_ids[slot_index]
			if job_id <= 0:
				continue
			var job: TransformerJob = _jobs.get(job_id)
			if job == null:
				continue
			if job.get_state() == TransformerJobState.State.READY_FOR_OUTPUT:
				continue
			if job.get_state() != TransformerJobState.State.PROCESSING:
				continue
			var tier_changed: bool = job.advance_processing(delta)
			if tier_changed:
				_sync_job_packet_tier(job)
			if (
				job.get_state() == TransformerJobState.State.PROCESSING
				and job.get_processing_remaining() > 0.0
			):
				continue
			if job.get_state() != TransformerJobState.State.READY_FOR_OUTPUT:
				job.mark_ready_for_output()
				_sync_job_packet_tier(job)
			var packet = _sim.packet_system.get_packet(job.get_packet_id())
			if packet != null:
				packet.state = PacketState.State.WAITING_FOR_TRANSFORMER_OUTPUT
			TransformerLog.ready(job.get_job_id(), job.get_packet_id(), int(transformer_node_id))
			if _try_release_job_output(job_id):
				continue
			if queue_state.output_buffer_job_ids.size() < runtime.output_buffer_capacity:
				queue_state.clear_slot(slot_index)
				queue_state.output_buffer_job_ids.append(job_id)
			else:
				_record_blocked_output(int(transformer_node_id))
				TransformerLog.output_blocked(job_id, int(transformer_node_id), "output_buffer_full")
		_sync_metrics(int(transformer_node_id))


func _collect_output_candidates() -> Array[int]:
	var candidates: Array[int] = []
	for transformer_node_id in _queues.keys():
		var queue_state: TransformerQueueState = _queues[transformer_node_id]
		for job_id in queue_state.output_buffer_job_ids:
			candidates.append(job_id)
		for slot_index in range(queue_state.active_slot_job_ids.size()):
			var slot_job_id: int = queue_state.active_slot_job_ids[slot_index]
			if slot_job_id <= 0:
				continue
			var job: TransformerJob = _jobs.get(slot_job_id)
			if job != null and job.get_state() == TransformerJobState.State.READY_FOR_OUTPUT:
				if slot_job_id not in candidates:
					candidates.append(slot_job_id)
	candidates.sort()
	return candidates


func _try_release_job_output(job_id: int) -> bool:
	var job: TransformerJob = _jobs.get(job_id)
	if job == null or job.get_state() != TransformerJobState.State.READY_FOR_OUTPUT:
		return false
	if _sim == null or _sim.packet_system == null:
		return false
	if _sim.packet_system.try_release_transformer_output(job):
		_remove_job(job_id)
		var metrics: TransformerMetrics = _metrics.get(job.transformer_node_id)
		if metrics != null:
			metrics.cumulative_processed += 1
		TransformerLog.released(
			job.get_job_id(),
			job.get_packet_id(),
			job.transformer_node_id,
			job.output_tier,
		)
		_sync_metrics(job.transformer_node_id)
		return true
	_record_blocked_output(job.transformer_node_id)
	TransformerLog.output_blocked(job_id, job.transformer_node_id, "outgoing_edge_blocked")
	return false


func _cancel_job(job_id: int, reason: String) -> bool:
	var job: TransformerJob = _jobs.get(job_id)
	if job == null or job.get_state() == TransformerJobState.State.CANCELLED:
		return false
	var transformer_node_id: int = job.transformer_node_id
	var queue_state: TransformerQueueState = _queues.get(transformer_node_id)
	if queue_state != null:
		queue_state.remove_from_queue(job_id)
		queue_state.remove_from_buffer(job_id)
		for slot_index in range(queue_state.active_slot_job_ids.size()):
			if queue_state.active_slot_job_ids[slot_index] == job_id:
				queue_state.clear_slot(slot_index)
	job.mark_cancelled()
	_packet_to_job.erase(job.get_packet_id())
	var metrics: TransformerMetrics = _metrics.get(transformer_node_id)
	if metrics != null:
		metrics.cumulative_cancelled += 1
	TransformerLog.cancelled(job.get_job_id(), job.get_packet_id(), reason)
	_sync_metrics(transformer_node_id)
	return true


func _remove_job(job_id: int) -> void:
	var job: TransformerJob = _jobs.get(job_id)
	if job == null:
		return
	var queue_state: TransformerQueueState = _queues.get(job.transformer_node_id)
	if queue_state != null:
		queue_state.remove_from_queue(job_id)
		queue_state.remove_from_buffer(job_id)
		for slot_index in range(queue_state.active_slot_job_ids.size()):
			if queue_state.active_slot_job_ids[slot_index] == job_id:
				queue_state.clear_slot(slot_index)
	_packet_to_job.erase(job.get_packet_id())
	_jobs.erase(job_id)


func _cleanup_terminal_jobs() -> void:
	if _sim == null or _sim.sinks == null:
		return
	for packet_id_key in _packet_to_job.keys():
		var job_id: int = int(_packet_to_job[packet_id_key])
		var job: TransformerJob = _jobs.get(job_id)
		if job == null:
			continue
		var request = _sim.sinks.get_request(job.get_request_id())
		if request == null:
			continue
		if request.state in [
			DemandRequestState.State.FAILED,
			DemandRequestState.State.DELIVERED,
			DemandRequestState.State.CANCELLED,
		]:
			_cancel_job(job_id, "request_terminal")


func _on_request_became_terminal(request_id: int, _final_state: int) -> void:
	cancel_job_for_request(request_id, "request_terminal")


func reset_for_run() -> void:
	_next_job_id = 1
	_jobs.clear()
	_packet_to_job.clear()
	_queues.clear()
	_metrics.clear()
	_sim_time = 0.0
	paused = false


func capture_snapshot() -> Dictionary:
	var jobs: Array = []
	for job_id in _jobs.keys():
		var job: TransformerJob = _jobs[job_id]
		if job == null:
			continue
		jobs.append({
			"transformer_job_id": job.transformer_job_id,
			"packet_id": job.packet_id,
			"request_id": job.request_id,
			"route_id": job.route_id,
			"transformer_node_id": job.transformer_node_id,
			"input_tier": job.input_tier,
			"output_tier": job.output_tier,
			"current_tier": job.current_tier,
			"queued_at_sim_time": job.queued_at_sim_time,
			"processing_started_at": job.processing_started_at,
			"processing_duration": job.processing_duration,
			"processing_remaining": job.processing_remaining,
			"hop_durations": job.hop_durations.duplicate(),
			"hop_index": job.hop_index,
			"hop_remaining": job.hop_remaining,
			"state": int(job.state),
		})
	var queues: Array = []
	for transformer_id in _queues.keys():
		var queue: TransformerQueueState = _queues[transformer_id]
		if queue == null:
			continue
		queues.append({
			"transformer_node_id": int(queue.transformer_node_id),
			"queued_job_ids": queue.queued_job_ids.duplicate(),
			"active_slot_job_ids": queue.active_slot_job_ids.duplicate(),
			"output_buffer_job_ids": queue.output_buffer_job_ids.duplicate(),
		})
	return {
		"sim_time": _sim_time,
		"next_job_id": _next_job_id,
		"jobs": jobs,
		"queues": queues,
	}


func restore_snapshot(data: Dictionary) -> void:
	reset_for_run()
	_sim_time = float(data.get("sim_time", 0.0))
	_next_job_id = maxi(1, int(data.get("next_job_id", 1)))
	for job_data in data.get("jobs", []):
		if typeof(job_data) != TYPE_DICTIONARY:
			continue
		var hop_raw: Array = job_data.get("hop_durations", [])
		var job := TransformerJob.new(
			int(job_data.get("transformer_job_id", -1)),
			int(job_data.get("packet_id", -1)),
			int(job_data.get("request_id", -1)),
			int(job_data.get("route_id", -1)),
			int(job_data.get("transformer_node_id", -1)),
			int(job_data.get("input_tier", 1)),
			int(job_data.get("output_tier", 2)),
			float(job_data.get("queued_at_sim_time", 0.0)),
			float(job_data.get("processing_duration", 0.0)),
			hop_raw,
		)
		job.current_tier = int(job_data.get("current_tier", job.input_tier))
		job.processing_started_at = float(job_data.get("processing_started_at", -1.0))
		job.processing_remaining = float(job_data.get("processing_remaining", job.processing_duration))
		job.hop_index = int(job_data.get("hop_index", 0))
		job.hop_remaining = float(job_data.get("hop_remaining", 0.0))
		job.state = int(job_data.get("state", 0))
		if job.transformer_job_id <= 0:
			continue
		_jobs[job.transformer_job_id] = job
		_packet_to_job[job.packet_id] = job.transformer_job_id
		_next_job_id = maxi(_next_job_id, job.transformer_job_id + 1)
	for queue_data in data.get("queues", []):
		if typeof(queue_data) != TYPE_DICTIONARY:
			continue
		var transformer_id: int = int(queue_data.get("transformer_node_id", -1))
		if transformer_id <= 0:
			continue
		var queue := TransformerQueueState.new()
		var active_ids: Array = queue_data.get("active_slot_job_ids", [])
		queue.configure(transformer_id, maxi(1, active_ids.size()))
		queue.queued_job_ids.clear()
		for job_id in queue_data.get("queued_job_ids", []):
			queue.queued_job_ids.append(int(job_id))
		queue.active_slot_job_ids.clear()
		for job_id in active_ids:
			queue.active_slot_job_ids.append(int(job_id))
		queue.output_buffer_job_ids.clear()
		for job_id in queue_data.get("output_buffer_job_ids", []):
			queue.output_buffer_job_ids.append(int(job_id))
		_queues[transformer_id] = queue


func _record_blocked_input(node_id: int) -> void:
	var metrics: TransformerMetrics = _metrics.get(node_id)
	if metrics != null:
		metrics.blocked_input_steps += 1


func _record_blocked_output(node_id: int) -> void:
	var metrics: TransformerMetrics = _metrics.get(node_id)
	if metrics != null:
		metrics.blocked_output_steps += 1


func _sync_metrics(node_id: int) -> void:
	var metrics: TransformerMetrics = _metrics.get(node_id)
	var runtime = _registry().get_runtime(node_id) if _registry() != null else null
	var queue_state: TransformerQueueState = _queues.get(node_id)
	if metrics == null or runtime == null or queue_state == null:
		return
	metrics.input_queue_count = queue_state.queued_job_ids.size()
	metrics.input_queue_capacity = runtime.input_queue_capacity
	metrics.processing_slot_count = runtime.processing_slot_count
	metrics.output_buffer_capacity = runtime.output_buffer_capacity
	metrics.output_buffer_count = queue_state.output_buffer_job_ids.size()
	var active_count: int = 0
	for slot_job_id in queue_state.active_slot_job_ids:
		if slot_job_id > 0:
			active_count += 1
	metrics.active_processing_count = active_count


func _hypothetical_processing_duration(input_tier: int, transformer_node_id: int) -> float:
	return _conversion_duration_for(input_tier, input_tier + 1, transformer_node_id)


func _conversion_duration_for(
	input_tier: int,
	output_tier: int,
	transformer_node_id: int,
) -> float:
	var total: float = 0.0
	for hop_duration in _hop_durations_for_conversion(input_tier, output_tier, transformer_node_id):
		total += hop_duration
	return total


func _hop_durations_for_conversion(
	input_tier: int,
	output_tier: int,
	transformer_node_id: int,
) -> Array[float]:
	var durations: Array[float] = []
	var from_tiers: Array[int] = TransformerTimingConfig.hop_from_tiers(input_tier, output_tier)
	if from_tiers.is_empty() and input_tier != output_tier:
		from_tiers.append(input_tier)
	for from_tier in from_tiers:
		durations.append(_hop_duration_for_tier(from_tier, transformer_node_id))
	return durations


func _hop_duration_for_tier(input_tier: int, transformer_node_id: int) -> float:
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null and _sim.upgrade_service.modifiers != null:
		return _sim.upgrade_service.modifiers.get_transformer_processing_duration(
			input_tier,
			transformer_node_id,
		)
	return TransformerTimingConfig.duration_for_input_tier(input_tier)


func _sync_job_packet_tier(job: TransformerJob) -> void:
	if job == null or _sim == null or _sim.packet_system == null:
		return
	if _sim.packet_system.has_method("sync_packet_energy_tier"):
		_sim.packet_system.sync_packet_energy_tier(job.get_packet_id(), job.get_current_tier())
		return
	var packet = _sim.packet_system.get_packet(job.get_packet_id())
	if packet != null:
		packet.energy_tier = job.get_current_tier()
