extends RefCounted
class_name BalanceMetricsCollector

const SinkState = preload("../sim/sink/sink_state.gd")
const DemandRequestState = preload("../sim/demand/demand_request_state.gd")


static func build_snapshot(sim, run_director = null) -> Dictionary:
	if sim == null:
		return {}
	var generators: Dictionary = _generator_metrics(sim)
	var tiers: Dictionary = _tier_metrics(sim)
	var edges: Dictionary = _edge_metrics(sim)
	var pacing: Dictionary = {}
	if run_director != null and run_director.has_method("get_debug_pacing_snapshot"):
		pacing = run_director.get_debug_pacing_snapshot()
	return {
		"generators": generators,
		"tiers": tiers,
		"edges": edges,
		"pacing": pacing,
	}


static func _generator_metrics(sim) -> Dictionary:
	var out: Dictionary = {}
	if sim.generator_system == null or sim.generators == null:
		return out
	for node_id in sim.generators.get_generator_node_ids():
		var queue = sim.generator_system.get_queue_state(node_id)
		var queued: int = queue.queued_job_ids.size() if queue != null else 0
		var active: int = 0
		var ready: int = queue.ready_job_ids.size() if queue != null else 0
		if queue != null:
			for job_id in queue.active_slot_job_ids:
				if job_id > 0:
					active += 1
		out[node_id] = {
			"queued_jobs": queued,
			"active_production_jobs": active,
			"ready_for_release_jobs": ready,
		}
	return out


static func _tier_metrics(sim) -> Dictionary:
	var out: Dictionary = {}
	if sim.sinks == null:
		return out
	for tier in range(1, 6):
		out[tier] = {
			"active_requests": 0,
			"missed_deadlines": 0,
		}
	for request_id in sim.sinks.get_request_history():
		var request = sim.sinks.get_request(request_id)
		if request == null:
			continue
		var tier: int = request.required_energy_tier
		if not out.has(tier):
			out[tier] = {"active_requests": 0, "missed_deadlines": 0}
		if request.state in [
			DemandRequestState.State.UNASSIGNED,
			DemandRequestState.State.RESERVED,
			DemandRequestState.State.PRODUCING,
			DemandRequestState.State.IN_TRANSIT,
		]:
			out[tier]["active_requests"] += 1
		elif request.state == DemandRequestState.State.FAILED:
			out[tier]["missed_deadlines"] += 1
	return out


static func _edge_metrics(sim) -> Dictionary:
	var out: Dictionary = {}
	if sim.packet_system == null or sim.graph == null:
		return out
	for edge_id in sim.graph.get_all_edge_ids():
		var occupancy = sim.packet_system.get_edge_occupancy(edge_id)
		var count: int = occupancy.packet_ids.size() if occupancy != null else 0
		var blocked: int = 0
		var congestion = sim.packet_system.get_edge_congestion(edge_id)
		if congestion is Dictionary:
			blocked = int(congestion.get("blocked_entry_steps", 0))
		out[edge_id] = {
			"peak_packet_count": count,
			"blocked_entry_steps": blocked,
		}
	return out
