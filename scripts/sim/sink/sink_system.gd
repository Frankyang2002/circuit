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
const SinkTierConfig = preload("sink_tier_config.gd")
const SinkPoweredDurationConfig = preload("sink_powered_duration_config.gd")
const SinkRunTimingPolicy = preload("sink_run_timing_policy.gd")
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
signal sink_visual_tier_upgraded(sink_node_id: int, old_tier: int, new_tier: int)

const NOT_FOUND_ID: int = -1
const MIN_PHASE_MULTIPLIER: float = 0.01

var timing := SinkTimingConfig.new()
var tier_config: SinkTierConfig = SinkTierConfig.default_config()
var run_timing_policy = null
var random: SimRandom = SimRandom.new()
var paused: bool = false
var time_scale: float = 1.0
var run_grace_active: bool = false

var _phase_powered_duration_multiplier: float = 1.0
var _phase_request_deadline_multiplier: float = 1.0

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
	elif bool(registration_options.get("is_starting_sink", false)):
		var demand_delay: float = float(registration_options.get("initial_demand_delay", 0.0))
		var first_deadline: float = float(registration_options.get("initial_request_deadline", -1.0))
		runtime.awaiting_first_demand = true
		runtime.pending_first_request_deadline = first_deadline
		runtime.state = SinkState.State.UNPOWERED
		runtime.powered_remaining = 0.0
		runtime.grace_remaining = maxf(0.0, demand_delay)
		if demand_delay <= 0.0:
			_activate_starting_first_demand(runtime)
	elif bool(registration_options.get("start_demanding_on_run_start", false)):
		# Legacy test hook: immediate demand once run grace activates.
		runtime.state = SinkState.State.UNPOWERED
		runtime.powered_remaining = 0.0
		runtime.start_demanding_on_run_start = true
	else:
		var duration: float = initial_powered_duration
		if duration < 0.0:
			duration = random.jittered_duration(
				timing.powered_duration,
				timing.initial_duration_jitter_fraction,
			)
		_enter_initial_powered_state(runtime, _apply_phase_powered_multiplier(duration))
	_sink_states[sink_node_id] = runtime
	sink_runtime_changed.emit(sink_node_id)


func configure_run_timing_policy(policy = null) -> void:
	run_timing_policy = policy.duplicate_policy() if policy != null else SinkRunTimingPolicy.new()


func _ensure_run_timing_policy() -> void:
	if run_timing_policy == null:
		run_timing_policy = SinkRunTimingPolicy.new()


func set_phase_demand_multipliers(
	powered_duration_multiplier: float,
	request_deadline_multiplier: float,
) -> void:
	_phase_powered_duration_multiplier = maxf(MIN_PHASE_MULTIPLIER, powered_duration_multiplier)
	_phase_request_deadline_multiplier = maxf(MIN_PHASE_MULTIPLIER, request_deadline_multiplier)


func reset_phase_demand_multipliers() -> void:
	_phase_powered_duration_multiplier = 1.0
	_phase_request_deadline_multiplier = 1.0


func get_phase_demand_multipliers() -> Dictionary:
	return {
		"powered_duration_multiplier": _phase_powered_duration_multiplier,
		"request_deadline_multiplier": _phase_request_deadline_multiplier,
	}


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
		_begin_demand_cycle(runtime)


func activate_sink_after_spawn(sink_node_id: int, first_request_deadline: float = -1.0) -> void:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null:
		return
	if runtime.state != SinkState.State.SPAWN_ANIMATING:
		return
	runtime.spawn_animation_complete = true
	if first_request_deadline < 0.0:
		first_request_deadline = _resolve_dynamic_first_request_deadline()
	_begin_demand_cycle_with_deadline(
		runtime,
		_apply_phase_request_deadline_multiplier(first_request_deadline),
	)
	sink_activated.emit(sink_node_id)


func unregister_sink(sink_node_id: int) -> void:
	if not _sink_states.has(sink_node_id):
		return
	var runtime: SinkRuntimeState = _sink_states[sink_node_id]
	_cancel_all_pending(runtime)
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


func get_dead_sink_count() -> int:
	var count: int = 0
	for sink_node_id in _sink_states.keys():
		var runtime: SinkRuntimeState = _sink_states[sink_node_id]
		if runtime.state == SinkState.State.FAILED:
			count += 1
	return count


func get_failure_life_loss() -> int:
	var total: int = 0
	for sink_node_id in _sink_states.keys():
		var runtime: SinkRuntimeState = _sink_states[sink_node_id]
		if runtime.state != SinkState.State.FAILED:
			continue
		var cost: int = runtime.failure_life_cost
		if cost <= 0:
			cost = _required_power(runtime)
		total += cost
	return total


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
	if runtime.pending_request_ids.is_empty():
		return NOT_FOUND_ID
	return runtime.pending_request_ids[0]


func get_pending_request_ids(sink_node_id: int) -> Array[int]:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null:
		return []
	return runtime.pending_request_ids.duplicate()


func get_required_power(sink_node_id: int) -> int:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null:
		return 1
	return _required_power(runtime)


func get_received_power(sink_node_id: int) -> int:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null:
		return 0
	return runtime.received_power


func is_demand_slot_filled(sink_node_id: int, slot_index: int) -> bool:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null:
		return false
	return slot_index >= 0 and slot_index < runtime.received_power


func get_powered_progress_ratio(sink_node_id: int) -> float:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null or runtime.powered_duration_total <= 0.0:
		return 0.0
	return clampf(runtime.powered_remaining / runtime.powered_duration_total, 0.0, 1.0)


func get_failure_remaining_for_sink(sink_node_id: int) -> float:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null:
		return 0.0
	return maxf(0.0, runtime.failure_deadline_sim_time - _sim_time)


func get_failure_progress_ratio(sink_node_id: int) -> float:
	if timing.failure_countdown <= 0.0:
		return 0.0
	var remaining: float = get_failure_remaining_for_sink(sink_node_id)
	return clampf(1.0 - (remaining / timing.failure_countdown), 0.0, 1.0)


func get_failure_remaining_ratio(sink_node_id: int) -> float:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	if runtime == null:
		return 1.0
	var total: float = runtime.active_failure_deadline_duration
	if total <= 0.0:
		total = timing.failure_countdown
	if total <= 0.0:
		return 1.0
	var remaining: float = maxf(0.0, runtime.failure_deadline_sim_time - _sim_time)
	return clampf(remaining / total, 0.0, 1.0)


func configure(level_simulation, tier_config_resource: SinkTierConfig = null) -> void:
	_level_sim = level_simulation
	if tier_config_resource != null:
		tier_config = tier_config_resource


func set_tier_config(tier_config_resource: SinkTierConfig) -> void:
	tier_config = tier_config_resource if tier_config_resource != null else SinkTierConfig.default_config()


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
	if runtime.state == SinkState.State.FAILED:
		return false
	if request_id not in runtime.pending_request_ids:
		return false
	if request.state in [
		DemandRequestState.State.DELIVERED,
		DemandRequestState.State.FAILED,
		DemandRequestState.State.CANCELLED,
	]:
		return false
	if runtime.state not in [SinkState.State.REQUESTING, SinkState.State.CRITICAL]:
		return false
	var delivered_tier: int = request.required_energy_tier
	if _level_sim != null and _level_sim.packet_system != null:
		var packet = _level_sim.packet_system.get_packet(packet_id)
		if packet != null:
			delivered_tier = packet.energy_tier
	request.delivered_energy_tier = delivered_tier
	request.state = DemandRequestState.State.DELIVERED
	request.assigned_packet_id = NOT_FOUND_ID
	request_became_terminal.emit(request_id, DemandRequestState.State.DELIVERED)
	request_delivered.emit(request_id, request.sink_node_id)
	delivery_completed.emit(request_id, request.sink_node_id)
	DemandLog.demand_delivered(request_id, request.sink_node_id, timing.powered_duration)
	_apply_delivery_effects(runtime, request)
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
	if runtime == null or runtime.pending_request_ids.is_empty():
		return false
	return _deliver_request_for_sink(sink_node_id, runtime.pending_request_ids[0])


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
	if runtime.awaiting_first_demand:
		if runtime.grace_remaining > 0.0:
			runtime.grace_remaining -= delta
			if runtime.grace_remaining > 0.0:
				return
			runtime.grace_remaining = 0.0
		_activate_starting_first_demand(runtime)
		return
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
	_enter_initial_powered_state(runtime, _apply_phase_powered_multiplier(duration))


func _advance_powered(runtime: SinkRuntimeState, delta: float) -> void:
	if not runtime.pending_request_ids.is_empty():
		return
	runtime.powered_remaining -= delta
	if runtime.powered_remaining > 0.0:
		return
	runtime.powered_remaining = 0.0
	_begin_demand_cycle(runtime)


func _advance_requesting(runtime: SinkRuntimeState, _delta: float) -> void:
	if runtime.pending_request_ids.is_empty():
		return
	var remaining: float = get_failure_remaining_for_sink(runtime.sink_node_id)
	var remaining_ratio: float = get_failure_remaining_ratio(runtime.sink_node_id)
	var critical_fraction: float = _critical_threshold_fraction()
	if runtime.state == SinkState.State.REQUESTING and remaining_ratio <= critical_fraction:
		_set_sink_state(runtime, SinkState.State.CRITICAL)
		var primary_id: int = runtime.pending_request_ids[0]
		DemandLog.sink_critical(runtime.sink_node_id, primary_id, remaining)
		sink_entered_critical.emit(runtime.sink_node_id, primary_id, remaining)
	elif runtime.state == SinkState.State.CRITICAL and remaining_ratio > critical_fraction:
		_set_sink_state(runtime, SinkState.State.REQUESTING)
	if _sim_time < runtime.failure_deadline_sim_time:
		return
	_fail_sink(runtime)


func _begin_demand_cycle(runtime: SinkRuntimeState) -> void:
	var failure_duration: float = timing.failure_countdown * _phase_request_deadline_multiplier
	_begin_demand_cycle_with_deadline(runtime, failure_duration)


func _begin_demand_cycle_with_deadline(runtime: SinkRuntimeState, failure_duration: float) -> void:
	if runtime.state == SinkState.State.FAILED:
		return
	if not runtime.pending_request_ids.is_empty():
		return
	runtime.received_power = 0
	runtime.demand_cycle_required_power = _required_power(runtime)
	var deadline_duration: float = maxf(0.1, failure_duration)
	runtime.active_failure_deadline_duration = deadline_duration
	runtime.failure_deadline_sim_time = _sim_time + deadline_duration
	for slot_index in range(runtime.demand_cycle_required_power):
		var request: DemandRequest = _create_single_request(runtime, slot_index)
		runtime.pending_request_ids.append(request.request_id)
	_sync_active_request_id(runtime)
	_set_sink_state(runtime, SinkState.State.REQUESTING)


func _create_single_request(runtime: SinkRuntimeState, slot_index: int) -> DemandRequest:
	var request := DemandRequest.new()
	request.request_id = _next_request_id
	_next_request_id += 1
	request.sink_node_id = runtime.sink_node_id
	request.required_energy_tier = runtime.required_energy_tier
	request.slot_index = slot_index
	request.created_at_sim_time = _sim_time
	request.failure_deadline_sim_time = runtime.failure_deadline_sim_time
	request.state = DemandRequestState.State.UNASSIGNED
	_requests[request.request_id] = request
	_request_history.append(request.request_id)
	DemandLog.demand_created(
		request.request_id,
		runtime.sink_node_id,
		request.required_energy_tier,
		request.failure_deadline_sim_time,
	)
	request_created.emit(request.request_id, runtime.sink_node_id)
	return request


func _deliver_request_for_sink(sink_node_id: int, request_id: int) -> bool:
	var runtime: SinkRuntimeState = _sink_states.get(sink_node_id)
	var request: DemandRequest = _requests.get(request_id)
	if runtime == null or request == null:
		return false
	if request.sink_node_id != sink_node_id:
		return false
	if runtime.state == SinkState.State.FAILED:
		return false
	if request_id not in runtime.pending_request_ids:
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
	_apply_delivery_effects(runtime, request)
	return true


func _apply_delivery_effects(runtime: SinkRuntimeState, request: DemandRequest) -> void:
	runtime.stored_energy += tier_config.energy_per_delivery
	_try_upgrade_visual_tier(runtime)
	runtime.pending_request_ids.erase(request.request_id)
	_sync_active_request_id(runtime)
	request.assigned_route_id = NOT_FOUND_ID
	request.assigned_generator_node_id = NOT_FOUND_ID
	runtime.received_power += 1
	if runtime.received_power >= runtime.demand_cycle_required_power:
		runtime.received_power = runtime.demand_cycle_required_power
		runtime.powered_remaining = _powered_duration_for_runtime(runtime)
		runtime.powered_duration_total = runtime.powered_remaining
		_set_sink_state(runtime, SinkState.State.POWERED)
	else:
		sink_runtime_changed.emit(runtime.sink_node_id)


func _try_upgrade_visual_tier(runtime: SinkRuntimeState) -> void:
	while runtime.visual_tier < tier_config.max_visual_tier:
		var next_tier: int = runtime.visual_tier + 1
		var threshold: float = tier_config.get_upgrade_threshold(next_tier)
		if runtime.stored_energy < threshold:
			break
		var old_tier: int = runtime.visual_tier
		runtime.visual_tier = next_tier
		sink_visual_tier_upgraded.emit(runtime.sink_node_id, old_tier, next_tier)
		sink_runtime_changed.emit(runtime.sink_node_id)


func _required_power(runtime: SinkRuntimeState) -> int:
	var max_tier: int = 3
	if tier_config != null:
		max_tier = maxi(1, tier_config.max_visual_tier)
	return clampi(runtime.visual_tier, 1, max_tier)


func _sync_active_request_id(runtime: SinkRuntimeState) -> void:
	if runtime.pending_request_ids.is_empty():
		runtime.active_request_id = NOT_FOUND_ID
		_active_request_by_sink.erase(runtime.sink_node_id)
	else:
		runtime.active_request_id = runtime.pending_request_ids[0]
		_active_request_by_sink[runtime.sink_node_id] = runtime.active_request_id


func _cancel_all_pending(runtime: SinkRuntimeState) -> void:
	for request_id in runtime.pending_request_ids.duplicate():
		_cancel_request(request_id)
	runtime.pending_request_ids.clear()
	_sync_active_request_id(runtime)


func _fail_sink(runtime: SinkRuntimeState) -> void:
	if runtime.state == SinkState.State.FAILED:
		return
	var primary_id: int = (
		runtime.pending_request_ids[0]
		if not runtime.pending_request_ids.is_empty()
		else NOT_FOUND_ID
	)
	for request_id in runtime.pending_request_ids.duplicate():
		var pending_request: DemandRequest = _requests.get(request_id)
		if pending_request == null:
			continue
		pending_request.state = DemandRequestState.State.FAILED
		request_became_terminal.emit(request_id, DemandRequestState.State.FAILED)
		pending_request.assigned_route_id = NOT_FOUND_ID
		pending_request.assigned_generator_node_id = NOT_FOUND_ID
		pending_request.assigned_packet_id = NOT_FOUND_ID
	runtime.pending_request_ids.clear()
	_sync_active_request_id(runtime)
	runtime.failure_life_cost = _required_power(runtime)
	_set_sink_state(runtime, SinkState.State.FAILED)
	DemandLog.sink_failed(runtime.sink_node_id, primary_id)
	sink_failed.emit(runtime.sink_node_id, primary_id)


func _powered_duration_for_runtime(runtime: SinkRuntimeState) -> float:
	var duration: float = SinkPoweredDurationConfig.base_duration_for_tier(runtime.required_energy_tier)
	if _level_sim != null and "upgrade_service" in _level_sim and _level_sim.upgrade_service != null and _level_sim.upgrade_service.modifiers != null:
		duration *= _level_sim.upgrade_service.modifiers.get_tier_powered_duration_multiplier(
			runtime.required_energy_tier
		)
	return _apply_phase_powered_multiplier(duration)


func _enter_initial_powered_state(runtime: SinkRuntimeState, duration: float) -> void:
	runtime.powered_remaining = duration
	runtime.powered_duration_total = duration
	runtime.demand_cycle_required_power = _required_power(runtime)
	runtime.received_power = runtime.demand_cycle_required_power
	_set_sink_state(runtime, SinkState.State.POWERED)


func _resolve_starting_initial_powered_duration(configured_duration: float) -> float:
	_ensure_run_timing_policy()
	var base_duration: float
	if configured_duration > 0.0:
		base_duration = configured_duration
	elif run_timing_policy.starting_sink_grace_period > 0.0:
		base_duration = run_timing_policy.starting_sink_grace_period
	else:
		base_duration = random.jittered_duration(
			timing.powered_duration,
			timing.initial_duration_jitter_fraction,
		)
	return _apply_phase_powered_multiplier(base_duration)


func _resolve_dynamic_initial_powered_duration(override_duration: float) -> float:
	_ensure_run_timing_policy()
	var base_duration: float
	if override_duration > 0.0:
		base_duration = override_duration
	elif run_timing_policy.dynamic_sink_initial_powered_duration > 0.0:
		base_duration = run_timing_policy.dynamic_sink_initial_powered_duration
	else:
		base_duration = timing.powered_duration
	return _apply_phase_powered_multiplier(base_duration)


func _resolve_starting_first_request_deadline() -> float:
	_ensure_run_timing_policy()
	if run_timing_policy.starting_sink_first_request_deadline > 0.0:
		return run_timing_policy.starting_sink_first_request_deadline
	return timing.failure_countdown


func _resolve_dynamic_first_request_deadline() -> float:
	_ensure_run_timing_policy()
	if run_timing_policy.dynamic_sink_first_request_deadline > 0.0:
		return run_timing_policy.dynamic_sink_first_request_deadline
	return timing.failure_countdown


func _activate_starting_first_demand(runtime: SinkRuntimeState) -> void:
	if not runtime.awaiting_first_demand:
		return
	var deadline: float = runtime.pending_first_request_deadline
	if deadline < 0.0:
		deadline = _resolve_starting_first_request_deadline()
	runtime.awaiting_first_demand = false
	_begin_demand_cycle_with_deadline(
		runtime,
		_apply_phase_request_deadline_multiplier(deadline),
	)


func _apply_phase_request_deadline_multiplier(base_duration: float) -> float:
	return base_duration * _phase_request_deadline_multiplier


func _apply_phase_powered_multiplier(base_duration: float) -> float:
	return base_duration * _phase_powered_duration_multiplier


func _powered_duration_for_delivery(tier: int) -> float:
	var duration: float = SinkPoweredDurationConfig.base_duration_for_tier(tier)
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
	if runtime != null:
		runtime.pending_request_ids.erase(request_id)
		_sync_active_request_id(runtime)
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
	run_timing_policy = SinkRunTimingPolicy.new()
	reset_phase_demand_multipliers()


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
		"visual_tier": runtime.visual_tier,
		"stored_energy": runtime.stored_energy,
		"received_power": runtime.received_power,
		"demand_cycle_required_power": runtime.demand_cycle_required_power,
		"pending_request_ids": runtime.pending_request_ids.duplicate(),
		"failure_deadline_sim_time": runtime.failure_deadline_sim_time,
		"active_failure_deadline_duration": runtime.active_failure_deadline_duration,
		"powered_duration_total": runtime.powered_duration_total,
		"failure_life_cost": runtime.failure_life_cost,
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
	runtime.visual_tier = maxi(1, int(data.get("visual_tier", 1)))
	runtime.stored_energy = float(data.get("stored_energy", 0.0))
	runtime.received_power = int(data.get("received_power", 0))
	runtime.demand_cycle_required_power = int(data.get("demand_cycle_required_power", 1))
	var pending_raw: Array = data.get("pending_request_ids", [])
	runtime.pending_request_ids.clear()
	for pending_id in pending_raw:
		runtime.pending_request_ids.append(int(pending_id))
	runtime.failure_deadline_sim_time = float(data.get("failure_deadline_sim_time", 0.0))
	runtime.active_failure_deadline_duration = float(data.get("active_failure_deadline_duration", 0.0))
	runtime.powered_duration_total = float(data.get("powered_duration_total", 0.0))
	runtime.failure_life_cost = int(data.get("failure_life_cost", 0))
	runtime.active_request_id = (
		runtime.pending_request_ids[0]
		if not runtime.pending_request_ids.is_empty()
		else int(data.get("active_request_id", NOT_FOUND_ID))
	)
	_sink_states[sink_node_id] = runtime


func restore_snapshot(data: Dictionary) -> void:
	_sim_time = float(data.get("sim_time", 0.0))
	_next_request_id = maxi(1, int(data.get("next_request_id", 1)))
	run_grace_active = bool(data.get("run_grace_active", false))
	_phase_powered_duration_multiplier = float(data.get("phase_powered_duration_multiplier", 1.0))
	_phase_request_deadline_multiplier = float(data.get("phase_request_deadline_multiplier", 1.0))
	for runtime_data in data.get("runtimes", []):
		if typeof(runtime_data) != TYPE_DICTIONARY:
			continue
		load_runtime_from_dictionary(runtime_data)
		var runtime: SinkRuntimeState = _sink_states.get(int(runtime_data.get("sink_node_id", -1)))
		if runtime != null:
			runtime.awaiting_first_demand = bool(runtime_data.get("awaiting_first_demand", false))
			runtime.pending_first_request_deadline = float(
				runtime_data.get("pending_first_request_deadline", -1.0)
			)
	_requests.clear()
	_request_history.clear()
	_active_request_by_sink.clear()
	for request_data in data.get("requests", []):
		if typeof(request_data) != TYPE_DICTIONARY:
			continue
		var request := DemandRequest.new()
		request.request_id = int(request_data.get("request_id", -1))
		request.sink_node_id = int(request_data.get("sink_node_id", -1))
		request.required_energy_tier = int(request_data.get("required_energy_tier", 1))
		request.created_at_sim_time = float(request_data.get("created_at_sim_time", 0.0))
		request.failure_deadline_sim_time = float(request_data.get("failure_deadline_sim_time", 0.0))
		request.state = int(request_data.get("state", DemandRequestState.State.UNASSIGNED))
		request.assigned_route_id = int(request_data.get("assigned_route_id", -1))
		request.assigned_generator_node_id = int(request_data.get("assigned_generator_node_id", -1))
		request.assigned_packet_id = int(request_data.get("assigned_packet_id", -1))
		request.delivered_energy_tier = int(request_data.get("delivered_energy_tier", -1))
		request.slot_index = int(request_data.get("slot_index", 0))
		if request.request_id <= 0:
			continue
		_requests[request.request_id] = request
		_next_request_id = maxi(_next_request_id, request.request_id + 1)
	for history_id in data.get("request_history", []):
		_request_history.append(int(history_id))
	for sink_node_id in _sink_states.keys():
		var runtime: SinkRuntimeState = _sink_states[sink_node_id]
		if runtime != null and runtime.active_request_id > 0:
			_active_request_by_sink[int(sink_node_id)] = runtime.active_request_id


func _critical_threshold_fraction() -> float:
	if timing.critical_threshold_fraction > 0.0:
		return clampf(timing.critical_threshold_fraction, 0.0, 1.0)
	if timing.failure_countdown <= 0.0:
		return 0.33
	return clampf(timing.critical_threshold / timing.failure_countdown, 0.0, 1.0)
