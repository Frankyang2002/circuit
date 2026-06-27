extends RefCounted
class_name DemandRequest

const DemandRequestState = preload("demand_request_state.gd")

var request_id: int = -1
var sink_node_id: int = -1
var required_energy_tier: int = 1
var created_at_sim_time: float = 0.0
var failure_deadline_sim_time: float = 0.0
var state: DemandRequestState.State = DemandRequestState.State.UNASSIGNED
var assigned_route_id: int = -1
var assigned_generator_node_id: int = -1
var assigned_packet_id: int = -1
var delivered_energy_tier: int = -1
var slot_index: int = 0


func get_failure_remaining(now: float) -> float:
	return maxf(0.0, failure_deadline_sim_time - now)


func is_past_deadline(now: float) -> bool:
	return now >= failure_deadline_sim_time
