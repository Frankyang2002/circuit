extends Node
## Owns sink lifecycle timers, demand requests, and delivery/failure transitions.
## Emits delivery_completed for real gameplay deliveries and debug_deliver_* helpers.
class_name SinkSystem

const DemandRequest = preload("../demand/demand_request.gd")
const DemandRequestState = preload("../demand/demand_request_state.gd")
const DemandLog = preload("../demand/demand_log.gd")
const SinkRuntimeState = preload("sink_runtime_state.gd")
const SinkState = preload("sink_state.gd")
const SinkTimingConfig = preload("sink_timing_config.gd")
const SimRandom = preload("../sim_random.gd")

## New UNASSIGNED demand after powered timer expires (gameplay only).
signal request_created(request_id: int, sink_node_id: int)
signal sink_state_changed(sink_node_id: int, old_state: int, new_state: int)
signal request_delivered(request_id: int, sink_node_id: int)
## Emitted on successful deliver_request and debug_deliver_* (progression listens).
signal delivery_completed(request_id: int, sink_node_id: int)
signal request_reserved(request_id: int, route_id: int, generator_node_id: int)
signal request_unassigned(request_id: int, reason: String)
signal request_became_terminal(request_id: int, final_state: int)
## Emitted when request deadline passes without delivery (gameplay only).
signal sink_failed(sink_node_id: int, request_id: int)
signal sink_entered_critical(sink_node_id: int, request_id: int, remaining: float)
signal sink_runtime_changed(sink_node_id: int)
signal sink_activated(sink_node_id: int)

const NOT_FOUND_ID: int = -1

var timing := SinkTimingConfig.new()
var random: SimRandom = SimRandom.new()
var paused: bool = false
var time_scale: float = 1.0
var run_grace_active: bool = false

var _level_sim = null
var _sim_time: float = 0.0
var _next_request_id: int = 1
var _sink_states: Dictionary = {}
var _requests: Dictionary = {}
var _request_history: Array[int] = []
var _active_request_by_sink: Dictionary = {}


func advance(raw_delta: float) -> void:
	if paused or raw_delta <= 0.0:
		return
	var delta: float = raw_delta * time_scale
	_sim_time += delta
	for sink_node_id in _sink_states.keys():
		_advance_sink(int(sink_node_id), delta)


func register_sink(
	sink_node_id: int,
	required_energy_tier: int,
	initial_powered_duration: float = -1.0,
	registration_options: Dictionary = {},
) -> void:
	if _sink_states.has(sink_node_id):
		return
	var runtime := SinkRuntimeState.new()
	runtime.sink_node_id = sink_node_id
	runtime.required_energy_tier = required_energy_tier
	var grace_period: float = float(registration_options.get("grace_period", 0.0))
	var start_state: int = int(registration_options.get("start_state", -1))
	runtime.pending_powered_duration = initial_powered_duration
	runtime.spawn_animation_complete = bool(
		registration_options.get("spawn_animation_complete", true)
	)
	if grace_period > 0.0:
		runtime.state = SinkState.State.UNPOWERED
		runtime.grace_remaining = grace_period
		runtime.powered_remaining = 0.0
	elif start_state == SinkState.State.SPAWN_ANIMATING:
		runtime.state = SinkState.State.SPAWN_ANIMATING
		runtime.spawn_animation_complete = false
		runtime.powered_remaining = 0.0
	elif start_state == SinkState.State.UNPOWERED:
		runtime.state = SinkState.State.UNPOWERED
		runtime.powered_remaining = 0.0
	elif bool(registration_options.get("start_demanding_on_run_start", false)):
		runtime.state = SinkState.State.UNPOWERED
		runtime.powered_remaining = 0.0
		runtime.start_demanding_on_run_start = true
	else:
		runtime.state = SinkState.State.POWERED
		if initial_powered_duration >= 0.0:
			runtime.powered_remaining = initial_powered_duration
		else:
			runtime.powered_remaining = random.jittered_duration(
				timing.powered_duration,
				timing.initial_duration_jitter_fraction,
			)
	_sink_states[sink_node_id] = runtime
	sink_runtime_changed.emit(sink_node_id)


func set_run_grace_active(active: bool) -> void:
	run_grace_active = active
	if not active:
		return
	for sink_node_id in _sink_states.keys():
		var runtime: SinkRuntimeState = _sink_states[sink_node_id]
		if not runtime.start_demanding_on_run_start:
			continue
		if runtime.state == SinkState.State.FAILED:
			continue
		runtime.start_demanding_on_run_start = false
		_create_request(runtime)


func activate_sink_after_spawn(sink_node_id: int, initial_powered_duration: float = -1.0) -> void:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null:
		return
	if runtime.state != SinkState.State.SPAWN_ANIMATING:
		return
	if initial_powered_duration >= 0.0:
		runtime.pending_powered_duration = initial_powered_duration
	runtime.powered_remaining = 0.0
	runtime.spawn_animation_complete = true
	_create_request(runtime)
	sink_activated.emit(sink_node_id)


func unregister_sink(sink_node_id: int) -> void:
	if not _sink_states.has(sink_node_id):
		return
	var runtime: SinkRuntimeState = _sink_states[sink_node_id]
	if runtime.active_request_id != NOT_FOUND_ID:
		_cancel_request(runtime.active_request_id)
	_sink_states.erase(sink_node_id)
	sink_runtime_changed.emit(sink_node_id)


func get_all_sink_node_ids() -> Array[int]:
	var ids: Array[int] = []
	for sink_node_id in _sink_states.keys():
		ids.append(int(sink_node_id))
	ids.sort()
	return ids


func get_non_failed_sink_count() -> int:
	var count: int = 0
	for sink_node_id in _sink_states.keys():
		var runtime: SinkRuntimeState = _sink_states[sink_node_id]
		if runtime.state != SinkState.State.FAILED:
			count += 1
	return count


func get_runtime_state(sink_node_id: int) -> SinkRuntimeState:
	return _sink_states.get(sink_node_id)


func get_request(request_id: int) -> DemandRequest:
	return _requests.get(request_id)


func get_request_history() -> Array[int]:
	return _request_history.duplicate()


func get_active_request_id(sink_node_id: int) -> int:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null:
		return NOT_FOUND_ID
	return runtime.active_request_id


func configure(level_simulation) -> void:
	_level_sim = level_simulation


func get_sim_time() -> float:
	return _sim_time


func get_unassigned_request_ids() -> Array[int]:
	var ids: Array[int] = []
	for request_id in _requests.keys():
		var request: DemandRequest = _requests[request_id]
		if request.state == DemandRequestState.State.UNASSIGNED:
			ids.append(int(request_id))
	ids.sort()
	return ids


func get_reserved_request_ids() -> Array[int]:
	var ids: Array[int] = []
	for request_id in _requests.keys():
		var request: DemandRequest = _requests[request_id]
		if request.state == DemandRequestState.State.RESERVED:
			ids.append(int(request_id))
	ids.sort()
	return ids


func get_producing_request_ids() -> Array[int]:
	var ids: Array[int] = []
	for request_id in _requests.keys():
		var request: DemandRequest = _requests[request_id]
		if request.state == DemandRequestState.State.PRODUCING:
			ids.append(int(request_id))
	ids.sort()
	return ids


func can_dispatch_request(request_id: int) -> bool:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return false
	return request.state == DemandRequestState.State.UNASSIGNED


func can_enqueue_production(request_id: int) -> bool:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return false
	return request.state == DemandRequestState.State.RESERVED


func reserve_request(
	request_id: int,
	route_id: int,
	generator_node_id: int,
) -> bool:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return false
	if request.state != DemandRequestState.State.UNASSIGNED:
		return false
	request.state = DemandRequestState.State.RESERVED
	request.assigned_route_id = route_id
	request.assigned_generator_node_id = generator_node_id
	request_reserved.emit(request_id, route_id, generator_node_id)
	sink_runtime_changed.emit(request.sink_node_id)
	return true


func begin_production(request_id: int) -> bool:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return false
	if request.state != DemandRequestState.State.RESERVED:
		return false
	request.state = DemandRequestState.State.PRODUCING
	sink_runtime_changed.emit(request.sink_node_id)
	return true


func get_in_transit_request_ids() -> Array[int]:
	var ids: Array[int] = []
	for request_id in _requests.keys():
		var request: DemandRequest = _requests[request_id]
		if request.state == DemandRequestState.State.IN_TRANSIT:
			ids.append(int(request_id))
	ids.sort()
	return ids


func get_request_packet_id(request_id: int) -> int:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return NOT_FOUND_ID
	return request.assigned_packet_id


func begin_transit(request_id: int, packet_id: int) -> bool:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return false
	if request.state != DemandRequestState.State.PRODUCING:
		return false
	if request.assigned_packet_id != NOT_FOUND_ID:
		return false
	request.state = DemandRequestState.State.IN_TRANSIT
	request.assigned_packet_id = packet_id
	sink_runtime_changed.emit(request.sink_node_id)
	return true


func rollback_transit(request_id: int) -> bool:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return false
	if request.state != DemandRequestState.State.IN_TRANSIT:
		return false
	request.state = DemandRequestState.State.PRODUCING
	request.assigned_packet_id = NOT_FOUND_ID
	sink_runtime_changed.emit(request.sink_node_id)
	return true


## Validates IN_TRANSIT packet match; emits delivery_completed on success.
func deliver_request(request_id: int, packet_id: int) -> bool:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return false
	if request.state != DemandRequestState.State.IN_TRANSIT:
		return false
	if request.assigned_packet_id != packet_id:
		return false
	var runtime: SinkRuntimeState = _sink_states.get(request.sink_node_id)
	if runtime == null:
		return false
	if runtime.active_request_id != request_id:
		return false
	if runtime.state == SinkState.State.FAILED:
		return false
	if request.state in [
		DemandRequestState.State.DELIVERED,
		DemandRequestState.State.FAILED,
		DemandRequestState.State.CANCELLED,
	]:
		return false
	if runtime.state not in [SinkState.State.REQUESTING, SinkState.State.CRITICAL]:
		return false
	request.state = DemandRequestState.State.DELIVERED
	request.assigned_packet_id = NOT_FOUND_ID
	request_became_terminal.emit(request_id, DemandRequestState.State.DELIVERED)
	request_delivered.emit(request_id, request.sink_node_id)
	delivery_completed.emit(request_id, request.sink_node_id)
	DemandLog.demand_delivered(request_id, request.sink_node_id, timing.powered_duration)
	runtime.active_request_id = NOT_FOUND_ID
	_active_request_by_sink.erase(request.sink_node_id)
	request.assigned_route_id = NOT_FOUND_ID
	request.assigned_generator_node_id = NOT_FOUND_ID
	runtime.powered_remaining = _powered_duration_for_delivery(request.required_energy_tier)
	_set_sink_state(runtime, SinkState.State.POWERED)
	return true


func release_to_unassigned(request_id: int, reason: String = "") -> bool:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return false
	if request.state not in [
		DemandRequestState.State.RESERVED,
		DemandRequestState.State.PRODUCING,
		DemandRequestState.State.IN_TRANSIT,
	]:
		return false
	request.state = DemandRequestState.State.UNASSIGNED
	request.assigned_route_id = NOT_FOUND_ID
	request.assigned_generator_node_id = NOT_FOUND_ID
	request.assigned_packet_id = NOT_FOUND_ID
	request_unassigned.emit(request_id, reason)
	sink_runtime_changed.emit(request.sink_node_id)
	return true


func release_reservation(request_id: int, reason: String = "") -> bool:
	return release_to_unassigned(request_id, reason)


func cancel_request(request_id: int) -> bool:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return false
	if request.state == DemandRequestState.State.CANCELLED:
		return true
	if request.state in [
		DemandRequestState.State.DELIVERED,
		DemandRequestState.State.FAILED,
	]:
		return false
	_cancel_request(request_id)
	return true


func debug_deliver_request(request_id: int) -> bool:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return false
	return _deliver_request_for_sink(request.sink_node_id, request_id)


func debug_deliver_active_request_for_sink(sink_node_id: int) -> bool:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null or runtime.active_request_id == NOT_FOUND_ID:
		return false
	return _deliver_request_for_sink(sink_node_id, runtime.active_request_id)


func unassign_request(request_id: int) -> bool:
	return release_reservation(request_id, "unassign")


func _advance_sink(sink_node_id: int, delta: float) -> void:
	var runtime: SinkRuntimeState = _sink_states[sink_node_id]
	match runtime.state:
		SinkState.State.POWERED:
			_advance_powered(runtime, delta)
		SinkState.State.UNPOWERED:
			_advance_unpowered(runtime, delta)
		SinkState.State.REQUESTING, SinkState.State.CRITICAL:
			_advance_requesting(runtime, delta)
		SinkState.State.FAILED, SinkState.State.SPAWN_ANIMATING:
			pass


func _advance_unpowered(runtime: SinkRuntimeState, delta: float) -> void:
	if runtime.grace_remaining > 0.0:
		if not run_grace_active:
			return
		runtime.grace_remaining -= delta
		if runtime.grace_remaining > 0.0:
			return
		runtime.grace_remaining = 0.0
	var duration: float = runtime.pending_powered_duration
	if duration < 0.0:
		duration = random.jittered_duration(
			timing.powered_duration,
			timing.initial_duration_jitter_fraction,
		)
	runtime.powered_remaining = duration
	_set_sink_state(runtime, SinkState.State.POWERED)


func _advance_powered(runtime: SinkRuntimeState, delta: float) -> void:
	if runtime.active_request_id != NOT_FOUND_ID:
		return
	runtime.powered_remaining -= delta
	if runtime.powered_remaining > 0.0:
		return
	runtime.powered_remaining = 0.0
	_create_request(runtime)


func _advance_requesting(runtime: SinkRuntimeState, delta: float) -> void:
	var request: DemandRequest = _requests.get(runtime.active_request_id)
	if request == null:
		return
	var remaining: float = request.get_failure_remaining(_sim_time)
	if remaining <= timing.critical_threshold and runtime.state == SinkState.State.REQUESTING:
		_set_sink_state(runtime, SinkState.State.CRITICAL)
		DemandLog.sink_critical(runtime.sink_node_id, request.request_id, remaining)
		sink_entered_critical.emit(runtime.sink_node_id, request.request_id, remaining)
	if not request.is_past_deadline(_sim_time):
		return
	_fail_sink(runtime, request)


func _create_request(runtime: SinkRuntimeState) -> void:
	if runtime.state == SinkState.State.FAILED:
		return
	if runtime.active_request_id != NOT_FOUND_ID:
		return
	var request := DemandRequest.new()
	request.request_id = _next_request_id
	_next_request_id += 1
	request.sink_node_id = runtime.sink_node_id
	request.required_energy_tier = runtime.required_energy_tier
	request.created_at_sim_time = _sim_time
	request.failure_deadline_sim_time = _sim_time + timing.failure_countdown
	request.state = DemandRequestState.State.UNASSIGNED
	_requests[request.request_id] = request
	_request_history.append(request.request_id)
	_active_request_by_sink[runtime.sink_node_id] = request.request_id
	runtime.active_request_id = request.request_id
	_set_sink_state(runtime, SinkState.State.REQUESTING)
	DemandLog.demand_created(
		request.request_id,
		runtime.sink_node_id,
		request.required_energy_tier,
		request.failure_deadline_sim_time,
	)
	request_created.emit(request.request_id, runtime.sink_node_id)


func _deliver_request_for_sink(sink_node_id: int, request_id: int) -> bool:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	var request: DemandRequest = _requests.get(request_id)
	if runtime == null or request == null:
		return false
	if request.sink_node_id != sink_node_id:
		return false
	if runtime.state == SinkState.State.FAILED:
		return false
	if runtime.active_request_id != request_id:
		return false
	if request.state not in [
		DemandRequestState.State.UNASSIGNED,
		DemandRequestState.State.RESERVED,
		DemandRequestState.State.PRODUCING,
	]:
		return false
	if runtime.state not in [SinkState.State.REQUESTING, SinkState.State.CRITICAL]:
		return false
	request.state = DemandRequestState.State.DELIVERED
	request_became_terminal.emit(request_id, DemandRequestState.State.DELIVERED)
	request_delivered.emit(request_id, sink_node_id)
	DemandLog.demand_delivered(request_id, sink_node_id, timing.powered_duration)
	runtime.active_request_id = NOT_FOUND_ID
	_active_request_by_sink.erase(sink_node_id)
	request.assigned_route_id = NOT_FOUND_ID
	request.assigned_generator_node_id = NOT_FOUND_ID
	runtime.powered_remaining = _powered_duration_for_delivery(request.required_energy_tier)
	_set_sink_state(runtime, SinkState.State.POWERED)
	return true


func _fail_sink(runtime: SinkRuntimeState, request: DemandRequest) -> void:
	request.state = DemandRequestState.State.FAILED
	request_became_terminal.emit(request.request_id, DemandRequestState.State.FAILED)
	DemandLog.sink_failed(runtime.sink_node_id, request.request_id)
	sink_failed.emit(runtime.sink_node_id, request.request_id)
	runtime.active_request_id = NOT_FOUND_ID
	_active_request_by_sink.erase(runtime.sink_node_id)
	request.assigned_route_id = NOT_FOUND_ID
	request.assigned_generator_node_id = NOT_FOUND_ID
	request.assigned_packet_id = NOT_FOUND_ID
	_set_sink_state(runtime, SinkState.State.FAILED)


func _powered_duration_for_delivery(tier: int) -> float:
	var duration: float = timing.powered_duration
	if _level_sim != null and "upgrade_service" in _level_sim and _level_sim.upgrade_service != null and _level_sim.upgrade_service.modifiers != null:
		duration *= _level_sim.upgrade_service.modifiers.get_tier_powered_duration_multiplier(tier)
	return duration


func _cancel_request(request_id: int) -> void:
	var request: DemandRequest = _requests.get(request_id)
	if request == null:
		return
	request.state = DemandRequestState.State.CANCELLED
	request_became_terminal.emit(request_id, DemandRequestState.State.CANCELLED)
	_active_request_by_sink.erase(request.sink_node_id)
	var runtime: SinkRuntimeState = _sink_states.get(request.sink_node_id)
	if runtime != null and runtime.active_request_id == request_id:
		runtime.active_request_id = NOT_FOUND_ID
	request.assigned_route_id = NOT_FOUND_ID
	request.assigned_generator_node_id = NOT_FOUND_ID
	request.assigned_packet_id = NOT_FOUND_ID


func _set_sink_state(runtime: SinkRuntimeState, new_state: SinkState.State) -> void:
	if runtime.state == new_state:
		return
	var old_state: SinkState.State = runtime.state
	runtime.state = new_state
	sink_state_changed.emit(runtime.sink_node_id, old_state, new_state)
	sink_runtime_changed.emit(runtime.sink_node_id)


func reset_for_run() -> void:
	_sim_time = 0.0
	_next_request_id = 1
	_sink_states.clear()
	_requests.clear()
	_request_history.clear()
	_active_request_by_sink.clear()
	paused = false
	run_grace_active = false


func runtime_to_dictionary(sink_node_id: int) -> Dictionary:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null:
		return {}
	return {
		"sink_node_id": runtime.sink_node_id,
		"required_energy_tier": runtime.required_energy_tier,
		"state": int(runtime.state),
		"powered_remaining": runtime.powered_remaining,
		"active_request_id": runtime.active_request_id,
		"grace_remaining": runtime.grace_remaining,
		"pending_powered_duration": runtime.pending_powered_duration,
		"spawn_animation_complete": runtime.spawn_animation_complete,
		"start_demanding_on_run_start": runtime.start_demanding_on_run_start,
	}


func load_runtime_from_dictionary(data: Dictionary) -> void:
	var sink_node_id: int = int(data.get("sink_node_id", -1))
	if sink_node_id < 0:
		return
	var runtime := SinkRuntimeState.new()
	runtime.sink_node_id = sink_node_id
	runtime.required_energy_tier = int(data.get("required_energy_tier", 1))
	runtime.state = int(data.get("state", SinkState.State.POWERED))
	runtime.powered_remaining = float(data.get("powered_remaining", 0.0))
	runtime.active_request_id = int(data.get("active_request_id", NOT_FOUND_ID))
	runtime.grace_remaining = float(data.get("grace_remaining", 0.0))
	runtime.pending_powered_duration = float(data.get("pending_powered_duration", -1.0))
	runtime.spawn_animation_complete = bool(data.get("spawn_animation_complete", true))
	runtime.start_demanding_on_run_start = bool(data.get("start_demanding_on_run_start", false))
	_sink_states[sink_node_id] = runtime
