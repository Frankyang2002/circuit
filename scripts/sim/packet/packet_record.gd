extends RefCounted
class_name PacketRecord

const PacketState = preload("packet_state.gd")

enum PowerLinePhase {
	NONE,
	QUEUED,
	LOADING,
	TRAVELLING,
	UNLOADING,
	WAITING_TO_EXIT,
}

var packet_id: int = -1
var request_id: int = -1
var route_id: int = -1
var generator_node_id: int = -1
var sink_node_id: int = -1
var energy_tier: int = 1

var route_edge_index: int = 0
var edge_progress: float = 0.0

var state: PacketState.State = PacketState.State.MOVING
var released_at_sim_time: float = 0.0
var may_move_next_fixed_step: bool = false

var blocked_edge_id: int = -1
var blocked_reason: String = ""
var current_edge_id: int = -1
var transformer_node_id: int = -1
var transformer_job_id: int = -1
var power_line_phase: int = PowerLinePhase.NONE
var power_line_remaining: float = 0.0
var power_line_phase_duration: float = 0.0


func get_packet_id() -> int:
	return packet_id


func get_request_id() -> int:
	return request_id


func get_route_id() -> int:
	return route_id


func get_generator_node_id() -> int:
	return generator_node_id


func get_sink_node_id() -> int:
	return sink_node_id


func get_energy_tier() -> int:
	return energy_tier


func get_route_edge_index() -> int:
	return route_edge_index


func get_edge_progress() -> float:
	return edge_progress


func get_state() -> PacketState.State:
	return state


func get_released_at_sim_time() -> float:
	return released_at_sim_time


func get_may_move_next_fixed_step() -> bool:
	return may_move_next_fixed_step


func get_blocked_edge_id() -> int:
	return blocked_edge_id


func get_blocked_reason() -> String:
	return blocked_reason


func get_current_edge_id() -> int:
	return current_edge_id


func get_power_line_phase() -> int:
	return power_line_phase


func is_travelling_on_power_line() -> bool:
	return power_line_phase == PowerLinePhase.TRAVELLING
