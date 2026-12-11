extends RefCounted
class_name SinkRuntimeState

const SinkState = preload("sink_state.gd")

var sink_node_id: int = -1
var required_energy_tier: int = 1
var state: SinkState.State = SinkState.State.POWERED
var powered_remaining: float = 0.0
var active_request_id: int = -1
var grace_remaining: float = 0.0
var pending_powered_duration: float = -1.0
var spawn_animation_complete: bool = true
var start_demanding_on_run_start: bool = false
var awaiting_first_demand: bool = false
var pending_first_request_deadline: float = -1.0
var visual_tier: int = 1
var stored_energy: float = 0.0
var received_power: int = 0
var demand_cycle_required_power: int = 1
var failure_life_cost: int = 0
var pending_request_ids: Array[int] = []
var failure_deadline_sim_time: float = 0.0
var active_failure_deadline_duration: float = 0.0
var powered_duration_total: float = 0.0
