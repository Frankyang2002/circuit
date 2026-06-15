extends RefCounted
class_name QueueCostEstimator

const ProductionTimingConfig = preload("production_timing_config.gd")
const ProductionJobState = preload("production_job_state.gd")


static func estimate_queue_start_delay(
	generator_system,
	generator_node_id: int,
	hypothetical_deadline: float,
	hypothetical_request_id: int,
	required_energy_tier: int,
	modifiers = null,
	generators = null,
) -> float:
	if generator_system == null:
		return 0.0
	var queue_state = generator_system.get_queue_state(generator_node_id)
	if queue_state == null:
		return 0.0

	var slot_count: int = maxi(1, queue_state.active_slot_job_ids.size())
	var slot_available: Array[float] = []
	slot_available.resize(slot_count)
	for i in range(slot_count):
		slot_available[i] = 0.0

	for slot_index in range(queue_state.active_slot_job_ids.size()):
		var job_id: int = queue_state.active_slot_job_ids[slot_index]
		if job_id <= 0:
			continue
		var job = generator_system.get_job(job_id)
		if job == null or job.get_state() != ProductionJobState.State.PRODUCING:
			continue
		slot_available[slot_index] = job.get_production_remaining()

	var entries: Array = []
	for job_id in queue_state.queued_job_ids:
		var job = generator_system.get_job(job_id)
		if job == null:
			continue
		var request = generator_system.get_request_for_job(job)
		if request == null:
			continue
		entries.append({
			"deadline": request.failure_deadline_sim_time,
			"request_id": request.request_id,
			"job_id": job.get_job_id(),
			"duration": job.get_production_duration(),
			"is_hypothetical": false,
		})

	entries.append({
		"deadline": hypothetical_deadline,
		"request_id": hypothetical_request_id,
		"job_id": 1_000_000_000 + hypothetical_request_id,
		"duration": _hypothetical_job_duration(
			required_energy_tier,
			generator_node_id,
			modifiers,
			generators,
		),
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


static func _hypothetical_job_duration(
	tier: int,
	generator_node_id: int,
	modifiers = null,
	generators = null,
) -> float:
	if modifiers != null and generators != null and generator_node_id > 0:
		var runtime = generators.get_runtime(generator_node_id)
		if runtime != null:
			return modifiers.get_production_duration(
				tier,
				generator_node_id,
				runtime.is_universal,
			)
	return ProductionTimingConfig.duration_for_tier(tier)
