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
