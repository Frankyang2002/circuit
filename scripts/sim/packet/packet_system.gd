extends Node
## Fixed-step packet movement, edge occupancy, and topology-split migration.
## Speed reads UpgradeModifiers each tick so upgrades apply to subsequent movement.
class_name PacketSystem

const PacketRecord = preload("packet_record.gd")
const PacketState = preload("packet_state.gd")
const PacketLog = preload("packet_log.gd")
const PacketBinding = preload("packet_binding.gd")
const PacketVisualSync = preload("packet_visual_sync.gd")
const PathInterpolator = preload("path_interpolator.gd")
const EdgeOccupancy = preload("edge_occupancy.gd")
const PacketMovementConfig = preload("packet_movement_config.gd")
const TransferIntent = preload("transfer_intent.gd")
const MergeArbiter = preload("merge_arbiter.gd")
const MergeArbiterState = preload("merge_arbiter_state.gd")
const MergeLog = preload("merge_log.gd")
const EdgeCongestionMetrics = preload("edge_congestion_metrics.gd")
const ProductionJobState = preload("../generator/production_job_state.gd")
const DemandRequestState = preload("../demand/demand_request_state.gd")
const EdgeSplitMigration = preload("../topology/edge_split_migration.gd")
const GraphNodeKind = preload("../graph/graph_node_kind.gd")
const PowerLineTimingConfig = preload("../power_line_timing_config.gd")

signal packet_released(packet_id: int, request_id: int)

const NOT_FOUND_ID: int = -1
const MAX_TRANSFER_PASSES_PER_STEP: int = 8

const BLOCKED_NEXT_EDGE_FULL := "next_edge_full"
const BLOCKED_MERGE_TURN := "merge_turn_not_granted"
const BLOCKED_PACKET_AHEAD := "packet_ahead"
const BLOCKED_TRANSFORMER_QUEUE_FULL := "transformer_queue_full"

var paused: bool = false
var time_scale: float = 1.0

var debug_release_fail_after: String = ""


var _sim
var _visual_sync: PacketVisualSync
var _binding: PacketBinding
var _next_packet_id: int = 1
var _packets: Dictionary = {}
var _request_to_packet: Dictionary = {}
# Authoritative per-edge packet slots; movement consults occupancy before transfer.
var _edge_occupancy: Dictionary = {}
var _fixed_step_accumulator: float = 0.0
var _sim_time: float = 0.0

var _arrival_queue: Array[int] = []
var _destroy_queue: Array = []
var _transfer_intents: Array = []
var _transformer_admission_queue: Array[int] = []
var _released_this_step: Array[int] = []
var _blocked_log_keys: Dictionary = {}
var _merge_arbiter: MergeArbiter = MergeArbiter.new()
var _congestion_metrics: Dictionary = {}
var _last_topology_revision: int = -1
var _power_line_queue: Dictionary = {}
var _power_line_active_id: Dictionary = {}



func configure(level_simulation) -> void:
	_sim = level_simulation
	_visual_sync = PacketVisualSync.new()
	_visual_sync.name = "PacketVisualSync"
	add_child(_visual_sync)
	_visual_sync.configure(self)
	_binding = _visual_sync.get_binding()
	if _sim != null and _sim.sinks != null:
		if not _sim.sinks.request_became_terminal.is_connected(_on_request_became_terminal):
			_sim.sinks.request_became_terminal.connect(_on_request_became_terminal)


func advance(raw_delta: float) -> void:
	if paused or raw_delta <= 0.0:
		return
	var scaled_delta: float = raw_delta * time_scale
	_sim_time += scaled_delta
	_fixed_step_accumulator += scaled_delta
	var steps: int = 0
	while (
		_fixed_step_accumulator >= PacketMovementConfig.FIXED_STEP_SECONDS
		and steps < PacketMovementConfig.MAX_STEPS_PER_FRAME
	):
		_fixed_step_accumulator -= PacketMovementConfig.FIXED_STEP_SECONDS
		steps += 1
		_advance_fixed_step()


func get_packet(packet_id: int) -> PacketRecord:
	return _packets.get(packet_id)


func get_packet_for_request(request_id: int) -> PacketRecord:
	var packet_id: int = _request_to_packet.get(request_id, NOT_FOUND_ID)
	if packet_id <= 0:
		return null
	return get_packet(packet_id)


func get_edge_congestion(edge_id: int) -> Dictionary:
	var metrics: EdgeCongestionMetrics = _congestion_metrics.get(edge_id)
	if metrics == null:
		return {}
	return metrics.to_dictionary()


func get_congestion_metrics_snapshot() -> Dictionary:
	return _congestion_metrics.duplicate()


func is_edge_congested(edge_id: int) -> bool:
	var metrics: EdgeCongestionMetrics = _congestion_metrics.get(edge_id)
	return metrics != null and metrics.is_congested


func get_merge_debug_state(outgoing_edge_id: int) -> Dictionary:
	return _merge_arbiter.get_debug_state(outgoing_edge_id).duplicate(true)


func on_topology_changed() -> void:
	if _sim == null or _sim.graph == null:
		return
	var revision: int = _sim.graph.get_topology_revision()
	if revision == _last_topology_revision:
		return
	_last_topology_revision = revision

	var valid_edges: Dictionary = {}
	for edge_id in _sim.graph.get_all_edge_ids():
		valid_edges[int(edge_id)] = true

	var stale_occupancy: Array[int] = []
	for edge_key in _edge_occupancy.keys():
		var edge_id: int = int(edge_key)
		if not valid_edges.has(edge_id):
			stale_occupancy.append(edge_id)
	for edge_id in stale_occupancy:
		_edge_occupancy.erase(edge_id)

	var stale_packets: Array[int] = []
	for packet_id in _packets.keys():
		var packet = _packets[packet_id]
		if packet == null:
			continue
		if int(packet.current_edge_id) > 0 and not valid_edges.has(int(packet.current_edge_id)):
			stale_packets.append(int(packet_id))
	for packet_id in stale_packets:
		_destroy_packet(packet_id, "edge_removed")

	var stale_metrics: Array[int] = []
	for edge_key in _congestion_metrics.keys():
		var edge_id: int = int(edge_key)
		if not valid_edges.has(edge_id):
			stale_metrics.append(edge_id)
	for edge_id in stale_metrics:
		_congestion_metrics.erase(edge_id)

	for edge_key in _power_line_queue.keys():
		var edge_id: int = int(edge_key)
		if not valid_edges.has(edge_id):
			_power_line_queue.erase(edge_id)
			_power_line_active_id.erase(edge_id)

	_merge_arbiter.reconcile_topology(_sim.graph, valid_edges)
	MergeLog.clear_all()
	_blocked_log_keys.clear()


func get_edge_occupancy(edge_id: int) -> EdgeOccupancy:
	return _edge_occupancy.get(edge_id)


func get_merge_arbiter() -> MergeArbiter:
	return _merge_arbiter


func get_fixed_step_accumulator() -> float:
	return _fixed_step_accumulator


func get_sim_time() -> float:
	return _sim_time


func destroy_packet_for_request(request_id: int, reason: String) -> bool:
	var packet_id: int = _request_to_packet.get(request_id, NOT_FOUND_ID)
	if packet_id <= 0:
		return false
	_destroy_packet(packet_id, reason)
	return true


func preview_edge_split_migration(
	split: EdgeSplitMigration,
	route_replacements: Dictionary,
) -> bool:
	if split == null:
		return true
	var plans: Array = _build_split_remap_plans(split, route_replacements)
	var epsilon: float = PacketMovementConfig.PROGRESS_EPSILON
	var cont_length: float = PathInterpolator.edge_length_cells(split.continuation_path)
	for plan in plans:
		var packet_id: int = int(plan.get("packet_id", -1))
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null:
			return false
		if bool(plan.get("move_to_continuation", false)):
			var new_progress: float = float(plan.get("new_progress", 0.0))
			if new_progress > cont_length + epsilon:
				return false
		if plan.has("clamped_progress"):
			var clamped: float = float(plan.get("clamped_progress", 0.0))
			if clamped > split.split_progress + epsilon:
				return false
	for packet_key in _packets.keys():
		var packet: PacketRecord = _packets.get(int(packet_key))
		if packet == null:
			continue
		if not route_replacements.has(packet.route_id):
			continue
		var route = _sim.dispatcher.get_route(packet.route_id) if _sim != null and _sim.dispatcher != null else null
		if route == null:
			return false
	return true


func apply_edge_split_migration(
	split: EdgeSplitMigration,
	route_replacements: Dictionary,
) -> bool:
	if split == null:
		return true
	var plans: Array = _build_split_remap_plans(split, route_replacements)

	var progress_map: Dictionary = _build_progress_map()
	var affected_edges: Dictionary = {}
	for plan in plans:
		var packet_id: int = int(plan.get("packet_id", -1))
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null:
			return false
		if not bool(plan.get("update_occupancy", true)):
			continue
		affected_edges[packet.current_edge_id] = true
		if bool(plan.get("move_to_continuation", false)):
			affected_edges[split.continuation_edge_id] = true

	for plan in plans:
		var packet_id: int = int(plan.get("packet_id", -1))
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null:
			return false
		var update_occupancy: bool = bool(plan.get("update_occupancy", true))
		if update_occupancy:
			var old_edge_id: int = packet.current_edge_id
			var old_occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(old_edge_id)
			old_occupancy.remove_packet(packet_id)
			progress_map.erase(packet_id)

		if bool(plan.get("move_to_continuation", false)):
			packet.current_edge_id = split.continuation_edge_id
			packet.edge_progress = float(plan.get("new_progress", 0.0))
		elif plan.has("clamped_progress"):
			packet.edge_progress = float(plan.get("clamped_progress", packet.edge_progress))

		if not update_occupancy:
			continue
		var new_edge_id: int = packet.current_edge_id
		var new_occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(new_edge_id)
		progress_map[packet_id] = packet.edge_progress
		new_occupancy.insert_packet(packet_id, progress_map)

	for edge_key in affected_edges.keys():
		var edge_id: int = int(edge_key)
		var occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(edge_id)
		progress_map = _build_progress_map()
		occupancy.resort(progress_map)

	_sync_route_edge_indices_after_split(split, route_replacements)
	return true


func _build_split_remap_plans(
	split: EdgeSplitMigration,
	route_replacements: Dictionary,
) -> Array:
	var plans: Array = []
	var occupying: Dictionary = {}
	var occupancy: EdgeOccupancy = _edge_occupancy.get(split.original_edge_id)
	if occupancy != null:
		for packet_id in occupancy.packet_ids:
			occupying[int(packet_id)] = true
	for packet_key in _packets.keys():
		var packet: PacketRecord = _packets.get(int(packet_key))
		if packet == null:
			continue
		if packet.current_edge_id == split.original_edge_id and not _is_transformer_associated(packet):
			occupying[packet.packet_id] = true

	## Physical occupants of the split edge remap by distance, preserving order.
	for packet_id_key in occupying.keys():
		var packet_id: int = int(packet_id_key)
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null:
			continue
		var plan: Dictionary = {
			"packet_id": packet_id,
			"update_occupancy": true,
		}
		if packet.edge_progress < split.split_progress:
			plan["clamped_progress"] = packet.edge_progress
		else:
			plan["move_to_continuation"] = true
			plan["new_progress"] = packet.edge_progress - split.split_progress
		plans.append(plan)

	## Committed routes are already rewritten. Off-occupancy packets only need index sync.
	for packet_key in _packets.keys():
		var packet_id: int = int(packet_key)
		if occupying.has(packet_id):
			continue
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null:
			continue
		if not route_replacements.has(packet.route_id):
			continue
		plans.append({
			"packet_id": packet_id,
			"update_occupancy": false,
		})
	return plans


func _sync_route_edge_indices_after_split(
	split: EdgeSplitMigration,
	route_replacements: Dictionary,
) -> void:
	if _sim == null or _sim.dispatcher == null:
		return
	for packet_key in _packets.keys():
		var packet: PacketRecord = _packets.get(int(packet_key))
		if packet == null:
			continue
		if not route_replacements.has(packet.route_id):
			continue
		var route = _sim.dispatcher.get_route(packet.route_id)
		if route == null:
			continue
		var new_edges: Array[int] = route.get_edge_ids()
		var current_index: int = new_edges.find(packet.current_edge_id)
		var original_index: int = new_edges.find(split.original_edge_id)
		var continuation_index: int = new_edges.find(split.continuation_edge_id)
		if current_index >= 0:
			if (
				_is_transformer_associated(packet)
				and packet.current_edge_id == split.original_edge_id
				and continuation_index >= 0
			):
				## Stale incoming-edge id from a hop already completed into the transformer.
				packet.route_edge_index = continuation_index
			else:
				packet.route_edge_index = current_index
			continue
		var old_index: int = packet.route_edge_index
		if original_index >= 0 and old_index < original_index:
			packet.route_edge_index = old_index
		elif continuation_index >= 0 and old_index >= original_index:
			packet.route_edge_index = continuation_index + (old_index - original_index)
		elif original_index >= 0:
			packet.route_edge_index = original_index
		packet.route_edge_index = clampi(packet.route_edge_index, 0, maxi(new_edges.size() - 1, 0))


func _is_transformer_associated(packet: PacketRecord) -> bool:
	if packet == null:
		return false
	if packet.transformer_node_id > 0 or packet.transformer_job_id > 0:
		return true
	return packet.state in [
		PacketState.State.WAITING_AT_TRANSFORMER,
		PacketState.State.IN_TRANSFORMER,
		PacketState.State.WAITING_FOR_TRANSFORMER_OUTPUT,
	]


func drain_remaining_fixed_steps() -> void:
	while _fixed_step_accumulator >= PacketMovementConfig.FIXED_STEP_SECONDS:
		_fixed_step_accumulator -= PacketMovementConfig.FIXED_STEP_SECONDS
		_advance_fixed_step()


func _advance_fixed_step() -> void:
	_arrival_queue.clear()
	_destroy_queue.clear()
	_transfer_intents.clear()
	_transformer_admission_queue.clear()
	_released_this_step.clear()
	_begin_congestion_step()

	_attempt_transformer_outputs()
	_attempt_release_ready_jobs()
	for packet_id in _released_this_step:
		var packet: PacketRecord = _packets.get(packet_id)
		if packet != null:
			packet.may_move_next_fixed_step = false

	_advance_power_line_processing()
	_advance_moving_packets()
	_process_transfers()
	_process_transformer_admissions()
	_process_arrivals()
	_process_deferred_destroys()
	_update_congestion_from_occupancy()
	if _visual_sync != null:
		_visual_sync.update_all_visuals()

	for packet_id in _packets.keys():
		var packet: PacketRecord = _packets.get(int(packet_id))
		if packet != null and packet.state == PacketState.State.MOVING:
			packet.may_move_next_fixed_step = true


func _attempt_transformer_outputs() -> void:
	if _sim == null or not ("transformer_system" in _sim) or _sim.transformer_system == null:
		return
	_sim.transformer_system.attempt_ready_outputs()


func _next_node_is_transformer(route, edge_index: int) -> bool:
	if route.is_transformer_after_edge(edge_index):
		return true
	var node_ids: Array[int] = route.get_node_ids()
	if edge_index + 1 >= node_ids.size():
		return false
	var next_node_id: int = node_ids[edge_index + 1]
	var node = _sim.graph.get_node(next_node_id)
	return node != null and node.get_kind() == GraphNodeKind.Kind.TRANSFORMER


func _process_transformer_admissions() -> void:
	if _sim == null or not ("transformer_system" in _sim) or _sim.transformer_system == null:
		return
	for packet_id in _transformer_admission_queue:
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null or packet.state != PacketState.State.MOVING:
			continue
		if _sim.transformer_system.try_admit_packet(packet_id):
			continue
		_log_packet_blocked(packet_id, packet.current_edge_id, BLOCKED_TRANSFORMER_QUEUE_FULL)


func on_packet_admitted_to_transformer(packet_id: int, transformer_node_id: int) -> void:
	var packet: PacketRecord = _packets.get(packet_id)
	if packet == null:
		return
	_remove_packet_from_occupancy(packet_id, packet.current_edge_id)
	_clear_packet_blocked(packet_id)
	if _visual_sync != null:
		_visual_sync.on_packet_admitted_to_transformer(packet_id, transformer_node_id)


func sync_packet_energy_tier(packet_id: int, tier: int) -> void:
	var packet: PacketRecord = _packets.get(packet_id)
	if packet == null:
		return
	packet.energy_tier = maxi(1, mini(5, tier))
	if _visual_sync != null:
		_visual_sync.sync_packet_energy_tier(packet.packet_id, packet.energy_tier)


func try_release_transformer_output(job) -> bool:
	if job == null:
		return false
	var packet: PacketRecord = _packets.get(job.get_packet_id())
	if packet == null:
		return false
	var route = _sim.dispatcher.get_route(packet.route_id) if _sim != null and _sim.dispatcher != null else null
	if route == null:
		return false
	var edge_ids: Array[int] = route.get_edge_ids()
	var next_index: int = -1
	if route.has_method("get_outgoing_edge_index_from_node"):
		next_index = int(route.get_outgoing_edge_index_from_node(job.transformer_node_id))
	if next_index < 0:
		next_index = packet.route_edge_index + 1
	if next_index < 0 or next_index >= edge_ids.size():
		return false
	var next_edge_id: int = edge_ids[next_index]
	var progress_map: Dictionary = _build_progress_map()
	var next_occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(next_edge_id)
	if not next_occupancy.can_enter(progress_map, 0.0):
		return false

	packet.energy_tier = job.output_tier
	packet.route_edge_index = next_index
	packet.current_edge_id = next_edge_id
	packet.edge_progress = 0.0
	packet.state = PacketState.State.MOVING
	packet.may_move_next_fixed_step = false
	packet.transformer_node_id = -1
	packet.transformer_job_id = -1
	progress_map = _build_progress_map()
	next_occupancy.insert_packet(packet.packet_id, progress_map)
	_maybe_begin_power_line(packet)
	if _visual_sync != null:
		_visual_sync.on_transformer_output_released(packet)
	return true


func destroy_packet(packet_id: int, reason: String) -> bool:
	if not _packets.has(packet_id):
		return false
	_destroy_packet(packet_id, reason)
	return true


func _attempt_release_ready_jobs() -> void:
	if _sim == null or _sim.generator_system == null:
		return
	for candidate in _sim.generator_system.get_ready_release_candidates():
		_try_release_ready_job(int(candidate["job_id"]))


func _try_release_ready_job(job_id: int) -> bool:
	var job = _sim.generator_system.get_job(job_id)
	if job == null or job.get_state() != ProductionJobState.State.READY_FOR_RELEASE:
		return false
	var request_id: int = job.get_request_id()
	var request = _sim.sinks.get_request(request_id)
	if request == null or request.state != DemandRequestState.State.PRODUCING:
		return false
	if _request_to_packet.has(request_id):
		return false
	var route = _sim.dispatcher.get_route_for_request(request_id)
	if route == null:
		return false
	var production_tier: int = route.get_production_tier()
	if (
		route.get_request_id() != request_id
		or route.get_generator_node_id() != job.get_generator_node_id()
		or route.get_sink_node_id() != request.sink_node_id
		or job.get_required_energy_tier() != production_tier
	):
		return false
	var edge_ids: Array[int] = route.get_edge_ids()
	if edge_ids.is_empty():
		return false
	var first_edge_id: int = edge_ids[0]
	var progress_map: Dictionary = _build_progress_map()
	var occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(first_edge_id)
	if not occupancy.can_enter(progress_map, 0.0):
		_log_release_blocked(request_id, job_id, first_edge_id, "entry_spacing")
		return false

	var packet_id: int = _next_packet_id
	_next_packet_id += 1
	var packet := PacketRecord.new()
	packet.packet_id = packet_id
	packet.request_id = request_id
	packet.route_id = route.get_route_id()
	packet.generator_node_id = job.get_generator_node_id()
	packet.sink_node_id = request.sink_node_id
	packet.energy_tier = production_tier
	packet.route_edge_index = 0
	packet.edge_progress = 0.0
	packet.state = PacketState.State.MOVING
	packet.released_at_sim_time = _sim_time
	packet.may_move_next_fixed_step = false
	packet.current_edge_id = first_edge_id

	if not _sim.sinks.begin_transit(request_id, packet_id):
		return false
	if debug_release_fail_after == "begin_transit":
		_sim.sinks.rollback_transit(request_id)
		return false

	progress_map = _build_progress_map()
	occupancy.insert_packet(packet_id, progress_map)
	if debug_release_fail_after == "occupancy":
		occupancy.remove_packet(packet_id)
		_sim.sinks.rollback_transit(request_id)
		return false

	_packets[packet_id] = packet
	_request_to_packet[request_id] = packet_id
	_maybe_begin_power_line(packet)
	if debug_release_fail_after == "register":
		_remove_packet_record(packet_id)
		occupancy.remove_packet(packet_id)
		_sim.sinks.rollback_transit(request_id)
		return false

	if not _sim.generator_system.consume_ready_job(job_id):
		_remove_packet_record(packet_id)
		occupancy.remove_packet(packet_id)
		_sim.sinks.rollback_transit(request_id)
		return false
	if debug_release_fail_after == "consume_job":
		# Cannot restore consumed job; rollback transit and packet only.
		_remove_packet_record(packet_id)
		occupancy.remove_packet(packet_id)
		_sim.sinks.rollback_transit(request_id)
		return false

	if _visual_sync != null and _visual_sync.has_visual_parent():
		_visual_sync.create_visual_for_packet(packet_id)
	if debug_release_fail_after == "visual":
		_visual_sync.remove_visual(packet_id)

	_clear_blocked_state_for_request(request_id)
	_released_this_step.append(packet_id)
	PacketLog.packet_released(
		packet_id,
		request_id,
		packet.generator_node_id,
		packet.route_id,
		packet.energy_tier,
	)
	packet_released.emit(packet_id, request_id)
	return true


func _advance_moving_packets() -> void:
	var edge_ids: Array[int] = []
	for edge_id in _edge_occupancy.keys():
		edge_ids.append(int(edge_id))
	edge_ids.sort()

	for edge_id in edge_ids:
		var occupancy: EdgeOccupancy = _edge_occupancy[edge_id]
		if occupancy.packet_ids.is_empty():
			continue
		var progress_map: Dictionary = _build_progress_map()
		occupancy.resort(progress_map)
		var ordered: Array[int] = occupancy.packet_ids.duplicate()
		ordered.sort_custom(func(a: int, b: int) -> bool:
			var a_progress: float = float(progress_map.get(a, 0.0))
			var b_progress: float = float(progress_map.get(b, 0.0))
			if a_progress != b_progress:
				return a_progress > b_progress
			return a < b
		)
		for packet_id in ordered:
			_advance_packet_on_edge(packet_id, edge_id)


func _advance_packet_on_edge(packet_id: int, edge_id: int) -> void:
	var packet: PacketRecord = _packets.get(packet_id)
	if packet == null or packet.state != PacketState.State.MOVING:
		return
	if packet.current_edge_id != edge_id:
		return
	if _is_power_line_edge_id(edge_id):
		if (
			packet.power_line_phase == PacketRecord.PowerLinePhase.WAITING_TO_EXIT
			or packet.power_line_phase == PacketRecord.PowerLinePhase.TRAVELLING
		):
			pass
		elif packet.power_line_phase == PacketRecord.PowerLinePhase.NONE:
			_enqueue_power_line(packet)
			return
		else:
			return
	if not packet.may_move_next_fixed_step:
		return
	if packet_id in _released_this_step:
		return

	var route = _sim.dispatcher.get_route(packet.route_id)
	if route == null:
		_queue_destroy(packet_id, "missing_route")
		return

	var edge_ids: Array[int] = route.get_edge_ids()
	if packet.route_edge_index < 0 or packet.route_edge_index >= edge_ids.size():
		_queue_destroy(packet_id, "malformed_route")
		return

	var edge = _sim.graph.get_edge(edge_id)
	if edge == null:
		_queue_destroy(packet_id, "missing_edge")
		return
	var path: Array[Vector3i] = edge.get_grid_path()
	var wire_type: int = _edge_wire_type(edge)
	if not PathInterpolator.validate_path(path, wire_type):
		_queue_destroy(packet_id, "malformed_path")
		return
	var edge_length: float = PathInterpolator.edge_length_cells(path, wire_type)
	if edge_length < 0.0:
		_queue_destroy(packet_id, "malformed_path")
		return

	var progress_map: Dictionary = _build_progress_map()
	var occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(edge_id)
	var ahead_id: int = _get_blocking_packet_ahead(occupancy, packet_id)
	var max_progress: float = edge_length
	if ahead_id > 0:
		max_progress = minf(
			max_progress,
			float(progress_map.get(ahead_id, 0.0)) - PacketMovementConfig.MINIMUM_PACKET_SPACING,
		)

	var speed: float = _packet_travel_speed(packet, edge_id)
	var remaining_move: float = speed * PacketMovementConfig.FIXED_STEP_SECONDS
	var start_progress: float = packet.edge_progress
	var target_progress: float = minf(start_progress + remaining_move, max_progress)
	target_progress = maxf(target_progress, start_progress)

	if ahead_id > 0 and target_progress > max_progress + PacketMovementConfig.PROGRESS_EPSILON:
		_log_packet_blocked(packet_id, edge_id, BLOCKED_PACKET_AHEAD)
	elif target_progress <= start_progress + PacketMovementConfig.PROGRESS_EPSILON and remaining_move > 0.0:
		if ahead_id > 0:
			_log_packet_blocked(packet_id, edge_id, BLOCKED_PACKET_AHEAD)
			_record_edge_blocked(edge_id)

	packet.edge_progress = target_progress
	progress_map[packet_id] = target_progress
	occupancy.resort(progress_map)
	_clear_packet_blocked_if_moved(packet)

	if target_progress < edge_length - PacketMovementConfig.PROGRESS_EPSILON:
		return

	if (
		_is_power_line_edge_id(edge_id)
		and packet.power_line_phase == PacketRecord.PowerLinePhase.TRAVELLING
	):
		packet.edge_progress = edge_length
		progress_map[packet_id] = packet.edge_progress
		occupancy.resort(progress_map)
		_start_power_line_unloading(packet)
		return

	var is_final_edge: bool = packet.route_edge_index >= edge_ids.size() - 1
	if is_final_edge:
		var node_ids: Array[int] = route.get_node_ids()
		if node_ids.is_empty() or node_ids[node_ids.size() - 1] != packet.sink_node_id:
			_queue_destroy(packet_id, "malformed_route")
			return
		packet.state = PacketState.State.ARRIVED
		_arrival_queue.append(packet_id)
		return

	var overflow: float = target_progress - edge_length
	if overflow < 0.0:
		overflow = 0.0
	var remaining_after_edge: float = remaining_move - maxf(0.0, edge_length - start_progress)
	if remaining_after_edge > overflow:
		overflow = remaining_after_edge

	var next_index: int = packet.route_edge_index + 1
	if next_index >= edge_ids.size():
		return
	if _next_node_is_transformer(route, packet.route_edge_index):
		packet.edge_progress = minf(target_progress, edge_length)
		progress_map[packet_id] = packet.edge_progress
		occupancy.resort(progress_map)
		_transformer_admission_queue.append(packet_id)
		return
	var next_edge_id: int = edge_ids[next_index]
	_transfer_intents.append(
		TransferIntent.create(
			packet_id,
			packet.request_id,
			edge_id,
			next_edge_id,
			overflow,
			target_progress,
		),
	)


func _process_transfers() -> void:
	if _transfer_intents.is_empty():
		return

	var pending_intents: Array = _transfer_intents.duplicate()
	_transfer_intents.clear()
	var passes: int = 0
	while not pending_intents.is_empty() and passes < MAX_TRANSFER_PASSES_PER_STEP:
		passes += 1
		var overflow_intents: Array = []
		_process_transfer_intent_batch(pending_intents, overflow_intents)
		pending_intents = overflow_intents


func _process_transfer_intent_batch(pending_intents: Array, overflow_intents: Array) -> void:
	var by_outgoing: Dictionary = {}
	for raw_intent in pending_intents:
		var intent: TransferIntent = raw_intent as TransferIntent
		if intent == null:
			continue
		if not by_outgoing.has(intent.to_edge_id):
			by_outgoing[intent.to_edge_id] = [] as Array
		(by_outgoing[intent.to_edge_id] as Array).append(intent)

	var outgoing_ids: Array[int] = []
	for key in by_outgoing.keys():
		outgoing_ids.append(int(key))
	outgoing_ids.sort()

	for outgoing_edge_id in outgoing_ids:
		_process_outgoing_edge_transfers(
			outgoing_edge_id,
			by_outgoing[outgoing_edge_id] as Array,
			overflow_intents,
		)


func _process_outgoing_edge_transfers(
	outgoing_edge_id: int,
	intents: Array,
	overflow_intents: Array,
) -> void:
	var incoming_channels: Array[int] = MergeArbiter.incoming_channels_for_outgoing(
		_sim.graph,
		outgoing_edge_id,
	)
	var front_by_channel: Dictionary = _front_intents_by_channel(intents)
	if front_by_channel.is_empty():
		return

	var contender_channel_ids: Array[int] = []
	for channel_key in front_by_channel.keys():
		contender_channel_ids.append(int(channel_key))
	contender_channel_ids.sort()

	var outgoing_metrics: EdgeCongestionMetrics = _get_or_create_congestion_metrics(outgoing_edge_id)
	outgoing_metrics.waiting_merge_contenders = contender_channel_ids.size()

	var progress_map: Dictionary = _build_progress_map()
	var any_can_enter: bool = false
	for channel_id in contender_channel_ids:
		var intent: TransferIntent = front_by_channel[channel_id]
		var capped_overflow: float = _cap_transfer_overflow(intent)
		if _can_enter_outgoing_edge(outgoing_edge_id, progress_map, capped_overflow):
			any_can_enter = true
			break

	if not any_can_enter:
		_block_merge_contenders(front_by_channel, outgoing_edge_id, BLOCKED_NEXT_EDGE_FULL)
		_record_edge_blocked(outgoing_edge_id)
		for channel_id in contender_channel_ids:
			_record_edge_blocked(int(channel_id))
		MergeLog.merge_blocked(outgoing_edge_id, BLOCKED_NEXT_EDGE_FULL, contender_channel_ids)
		return

	var use_arbiter: bool = incoming_channels.size() > 1
	var selected_intent: TransferIntent = null
	var selected_channel_index: int = -1
	var granted_incoming_edge_id: int = -1
	var arbiter_state = null

	if use_arbiter:
		arbiter_state = _merge_arbiter.get_or_create_state(outgoing_edge_id, incoming_channels)
		var winner: Dictionary = _merge_arbiter.select_winner(arbiter_state, front_by_channel)
		if winner.is_empty():
			return
		selected_intent = winner.get("intent") as TransferIntent
		selected_channel_index = int(winner.get("channel_index", -1))
		granted_incoming_edge_id = int(winner.get("incoming_edge_id", -1))
	else:
		granted_incoming_edge_id = contender_channel_ids[0]
		selected_intent = front_by_channel[granted_incoming_edge_id] as TransferIntent
		selected_channel_index = 0

	if selected_intent == null:
		return

	var commit_result: Dictionary = _try_commit_transfer(selected_intent, overflow_intents)
	if bool(commit_result.get("committed", false)):
		if use_arbiter and arbiter_state != null:
			_merge_arbiter.advance_cursor_after_grant(
				arbiter_state,
				selected_channel_index,
				granted_incoming_edge_id,
			)
			var next_cursor_edge_id: int = arbiter_state.next_channel_edge_id()
			MergeLog.merge_grant(
				outgoing_edge_id,
				granted_incoming_edge_id,
				selected_intent.packet_id,
				next_cursor_edge_id,
			)
		outgoing_metrics.record_grant()
		for channel_id in contender_channel_ids:
			if int(channel_id) == granted_incoming_edge_id:
				continue
			var loser_intent: TransferIntent = front_by_channel[channel_id] as TransferIntent
			_block_transfer_intent(loser_intent, BLOCKED_MERGE_TURN)
			outgoing_metrics.record_denial()
			if use_arbiter and arbiter_state != null:
				_merge_arbiter.record_denial(arbiter_state)
	else:
		_clamp_packet_at_edge_end(selected_intent)


func _try_commit_transfer(intent: TransferIntent, overflow_intents: Array) -> Dictionary:
	var packet: PacketRecord = _packets.get(intent.packet_id)
	if packet == null or packet.state != PacketState.State.MOVING:
		return {"committed": false}
	if packet.current_edge_id != intent.from_edge_id:
		return {"committed": false}

	var route = _sim.dispatcher.get_route(packet.route_id)
	if route == null:
		_queue_destroy(intent.packet_id, "missing_route")
		return {"committed": false}

	var edge_ids: Array[int] = route.get_edge_ids()
	var node_ids: Array[int] = route.get_node_ids()
	var next_index: int = packet.route_edge_index + 1
	if next_index >= edge_ids.size() or next_index >= node_ids.size() - 1:
		return {"committed": false}

	var next_edge_id: int = edge_ids[next_index]
	if next_edge_id != intent.to_edge_id:
		return {"committed": false}

	var current_edge = _sim.graph.get_edge(intent.from_edge_id)
	var next_edge = _sim.graph.get_edge(next_edge_id)
	if current_edge == null or next_edge == null:
		_queue_destroy(intent.packet_id, "missing_edge")
		return {"committed": false}
	if current_edge.get_to_node_id() != node_ids[packet.route_edge_index + 1]:
		_queue_destroy(intent.packet_id, "edge_connectivity")
		return {"committed": false}
	if next_edge.get_from_node_id() != node_ids[packet.route_edge_index + 1]:
		_queue_destroy(intent.packet_id, "edge_connectivity")
		return {"committed": false}
	if next_edge.get_to_node_id() != node_ids[packet.route_edge_index + 2]:
		_queue_destroy(intent.packet_id, "edge_connectivity")
		return {"committed": false}

	var next_path: Array[Vector3i] = next_edge.get_grid_path()
	var next_wire_type: int = _edge_wire_type(next_edge)
	if not PathInterpolator.validate_path(next_path, next_wire_type):
		_queue_destroy(intent.packet_id, "malformed_path")
		return {"committed": false}
	var next_length: float = PathInterpolator.edge_length_cells(next_path, next_wire_type)

	var progress_map: Dictionary = _build_progress_map()
	var capped_overflow: float = minf(intent.overflow_distance, next_length)
	var next_occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(next_edge_id)
	var entering_power_line: bool = PathInterpolator.is_power_line_wire_type(next_wire_type)
	if entering_power_line:
		capped_overflow = 0.0
	if not next_occupancy.can_enter(progress_map, capped_overflow):
		_block_transfer_intent(intent, BLOCKED_NEXT_EDGE_FULL)
		_record_edge_blocked(intent.from_edge_id)
		_record_edge_blocked(next_edge_id)
		return {"committed": false}

	var from_occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(intent.from_edge_id)
	from_occupancy.remove_packet(intent.packet_id)
	_clear_power_line_state(packet)
	packet.route_edge_index = next_index
	packet.current_edge_id = next_edge_id
	packet.edge_progress = capped_overflow
	progress_map = _build_progress_map()
	next_occupancy.insert_packet(intent.packet_id, progress_map)
	_clear_packet_blocked(intent.packet_id)
	PacketLog.packet_edge_entered(intent.packet_id, next_edge_id, next_index)
	if entering_power_line:
		_enqueue_power_line(packet)
		return {"committed": true}

	if capped_overflow < intent.overflow_distance - PacketMovementConfig.PROGRESS_EPSILON:
		var remaining_overflow: float = intent.overflow_distance - capped_overflow
		if packet.route_edge_index < edge_ids.size() - 1:
			var follow_edge_id: int = edge_ids[packet.route_edge_index + 1]
			overflow_intents.append(
				TransferIntent.create(
					intent.packet_id,
					intent.request_id,
					next_edge_id,
					follow_edge_id,
					remaining_overflow,
					packet.edge_progress,
				),
			)

	return {"committed": true}


func _front_intents_by_channel(intents: Array) -> Dictionary:
	var grouped: Dictionary = {}
	for raw_intent in intents:
		var intent: TransferIntent = raw_intent as TransferIntent
		if intent == null:
			continue
		if not grouped.has(intent.from_edge_id):
			grouped[intent.from_edge_id] = [] as Array
		(grouped[intent.from_edge_id] as Array).append(intent)

	var front_by_channel: Dictionary = {}
	for channel_key in grouped.keys():
		var channel_intents: Array = grouped[channel_key] as Array
		channel_intents.sort_custom(func(a: TransferIntent, b: TransferIntent) -> bool:
			if a.from_edge_progress != b.from_edge_progress:
				return a.from_edge_progress > b.from_edge_progress
			return a.packet_id < b.packet_id
		)
		front_by_channel[int(channel_key)] = channel_intents[0]
	return front_by_channel


func _cap_transfer_overflow(intent: TransferIntent) -> float:
	var next_edge = _sim.graph.get_edge(intent.to_edge_id)
	if next_edge == null:
		return intent.overflow_distance
	var next_length: float = PathInterpolator.edge_length_cells(
		next_edge.get_grid_path(),
		_edge_wire_type(next_edge),
	)
	if next_length < 0.0:
		return intent.overflow_distance
	return minf(intent.overflow_distance, next_length)


func _can_enter_outgoing_edge(
	outgoing_edge_id: int,
	progress_map: Dictionary,
	entry_progress: float,
) -> bool:
	var occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(outgoing_edge_id)
	var check_progress: float = 0.0 if _is_power_line_edge_id(outgoing_edge_id) else entry_progress
	return occupancy.can_enter(progress_map, check_progress)


func _block_merge_contenders(front_by_channel: Dictionary, edge_id: int, reason: String) -> void:
	for channel_key in front_by_channel.keys():
		var intent: TransferIntent = front_by_channel[channel_key] as TransferIntent
		_block_transfer_intent(intent, reason)
		_clamp_packet_at_edge_end(intent)


func _block_transfer_intent(intent: TransferIntent, reason: String) -> void:
	if intent == null:
		return
	_log_packet_blocked(intent.packet_id, intent.from_edge_id, reason)


func _clamp_packet_at_edge_end(intent: TransferIntent) -> void:
	if intent == null:
		return
	var packet: PacketRecord = _packets.get(intent.packet_id)
	if packet == null:
		return
	var edge = _sim.graph.get_edge(intent.from_edge_id)
	if edge == null:
		return
	var edge_length: float = PathInterpolator.edge_length_cells(
		edge.get_grid_path(),
		_edge_wire_type(edge),
	)
	if edge_length < 0.0:
		return
	packet.edge_progress = edge_length


func _begin_congestion_step() -> void:
	for key in _congestion_metrics.keys():
		var metrics: EdgeCongestionMetrics = _congestion_metrics[int(key)]
		if metrics != null:
			metrics.begin_fixed_step()


func _update_congestion_from_occupancy() -> void:
	for edge_key in _edge_occupancy.keys():
		var edge_id: int = int(edge_key)
		var occupancy: EdgeOccupancy = _edge_occupancy[edge_id]
		var edge = _sim.graph.get_edge(edge_id) if _sim != null else null
		var length: float = 1.0
		if edge != null:
			length = PathInterpolator.edge_length_cells(
				edge.get_grid_path(),
				_edge_wire_type(edge),
			)
			if length < 0.0:
				length = 1.0
		var metrics: EdgeCongestionMetrics = _get_or_create_congestion_metrics(edge_id)
		metrics.update_from_occupancy(occupancy.packet_ids.size(), length)


func _get_or_create_congestion_metrics(edge_id: int) -> EdgeCongestionMetrics:
	if not _congestion_metrics.has(edge_id):
		_congestion_metrics[edge_id] = EdgeCongestionMetrics.new(edge_id)
	return _congestion_metrics[edge_id]


func _record_edge_blocked(edge_id: int) -> void:
	var metrics: EdgeCongestionMetrics = _get_or_create_congestion_metrics(edge_id)
	metrics.record_blocked_step()


func _packet_travel_speed(packet: PacketRecord, edge_id: int) -> float:
	var speed: float = PacketMovementConfig.speed_cells_per_second(packet.energy_tier)
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null and _sim.upgrade_service.modifiers != null:
		speed = _sim.upgrade_service.modifiers.get_effective_packet_speed(
			packet.energy_tier,
			edge_id,
		)
	speed *= _run_packet_speed_multiplier()
	if packet.power_line_phase == PacketRecord.PowerLinePhase.TRAVELLING:
		speed = PacketMovementConfig.apply_power_line_travel_speed(speed)
	return speed


func _run_packet_speed_multiplier() -> float:
	if _sim == null:
		return 1.0
	var director = _get_run_director()
	if director == null:
		return 1.0
	var config = _read_config_from_director(director)
	if config == null:
		return 1.0
	return maxf(0.1, float(config.packet_speed_multiplier_override))


func _get_run_director():
	if _sim is Dictionary:
		return _sim.get("run_director") if _sim.has("run_director") else null
	if "run_director" in _sim:
		return _sim.run_director
	return null


func _read_config_from_director(director):
	if director is Dictionary:
		return director.get("config")
	if director != null and "config" in director:
		return director.config
	return null


func _process_arrivals() -> void:
	for packet_id in _arrival_queue:
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null:
			continue
		PacketLog.packet_arrived(packet.packet_id, packet.request_id, packet.sink_node_id)
		if _sim.sinks.deliver_request(packet.request_id, packet.packet_id):
			_queue_destroy(packet_id, "delivered", false)
		else:
			_queue_destroy(packet_id, "delivery_failed")


func _process_deferred_destroys() -> void:
	var seen: Dictionary = {}
	for entry in _destroy_queue:
		var packet_id: int = int(entry["packet_id"])
		if seen.has(packet_id):
			continue
		seen[packet_id] = true
		_destroy_packet(packet_id, String(entry["reason"]), bool(entry.get("log", true)))


func _destroy_packet(packet_id: int, reason: String, should_log: bool = true) -> void:
	var packet: PacketRecord = _packets.get(packet_id)
	if packet == null:
		if _visual_sync != null:
			_visual_sync.remove_visual(packet_id)
		_clear_blocked_state_for_packet(packet_id)
		return
	if packet.state == PacketState.State.DESTROYED:
		return
	if _sim != null and "transformer_system" in _sim and _sim.transformer_system != null:
		_sim.transformer_system.cancel_job_for_packet(packet_id, reason)
	_remove_from_power_line_queues(packet_id, packet.current_edge_id)
	packet.state = PacketState.State.DESTROYED
	if should_log and reason != "delivered":
		PacketLog.packet_destroyed(packet_id, packet.request_id, reason)
	_remove_packet_from_occupancy(packet_id, packet.current_edge_id)
	_promote_power_line_queue(packet.current_edge_id)
	if _visual_sync != null:
		_visual_sync.remove_visual(packet_id)
	_remove_packet_record(packet_id)
	_clear_blocked_state_for_packet(packet_id)


func _queue_destroy(packet_id: int, reason: String, should_log: bool = true) -> void:
	_destroy_queue.append({
		"packet_id": packet_id,
		"reason": reason,
		"log": should_log,
	})


func _remove_packet_record(packet_id: int) -> void:
	var packet: PacketRecord = _packets.get(packet_id)
	if packet != null:
		_request_to_packet.erase(packet.request_id)
	_packets.erase(packet_id)


func _remove_packet_from_occupancy(packet_id: int, edge_id: int) -> void:
	if edge_id <= 0:
		return
	var occupancy: EdgeOccupancy = _edge_occupancy.get(edge_id)
	if occupancy != null:
		occupancy.remove_packet(packet_id)


func _get_or_create_edge_occupancy(edge_id: int) -> EdgeOccupancy:
	if not _edge_occupancy.has(edge_id):
		_edge_occupancy[edge_id] = EdgeOccupancy.new(edge_id)
	return _edge_occupancy[edge_id]


func _get_blocking_packet_ahead(occupancy: EdgeOccupancy, packet_id: int) -> int:
	var ahead_id: int = occupancy.get_packet_ahead(packet_id)
	while ahead_id > 0:
		var ahead_packet: PacketRecord = _packets.get(ahead_id)
		if ahead_packet == null:
			break
		if ahead_packet.power_line_phase != PacketRecord.PowerLinePhase.QUEUED:
			break
		ahead_id = occupancy.get_packet_ahead(ahead_id)
	return ahead_id


func _build_progress_map() -> Dictionary:
	var progress_map: Dictionary = {}
	for packet_id in _packets.keys():
		var packet: PacketRecord = _packets[int(packet_id)]
		if packet.state == PacketState.State.MOVING:
			progress_map[int(packet_id)] = packet.edge_progress
	return progress_map


func _log_release_blocked(request_id: int, job_id: int, edge_id: int, reason: String) -> void:
	var key: String = "release:%d:%d:%s" % [request_id, edge_id, reason]
	if _blocked_log_keys.has(key):
		return
	_blocked_log_keys[key] = true
	PacketLog.packet_release_blocked(request_id, job_id, edge_id, reason)


func _log_packet_blocked(packet_id: int, edge_id: int, reason: String) -> void:
	var packet: PacketRecord = _packets.get(packet_id)
	if packet == null:
		return
	var key: String = "packet:%d:%d:%s" % [packet_id, edge_id, reason]
	if _blocked_log_keys.has(key):
		return
	_blocked_log_keys[key] = true
	packet.blocked_edge_id = edge_id
	packet.blocked_reason = reason
	PacketLog.packet_blocked(packet_id, edge_id, reason)


func _clear_packet_blocked(packet_id: int) -> void:
	var packet: PacketRecord = _packets.get(packet_id)
	if packet == null:
		return
	packet.blocked_edge_id = NOT_FOUND_ID
	packet.blocked_reason = ""
	_clear_blocked_state_for_packet(packet_id)


func _clear_packet_blocked_if_moved(packet: PacketRecord) -> void:
	if packet.blocked_edge_id <= 0:
		return
	_clear_packet_blocked(packet.packet_id)


func _clear_blocked_state_for_packet(packet_id: int) -> void:
	var keys_to_erase: Array[String] = []
	for key in _blocked_log_keys.keys():
		if String(key).begins_with("packet:%d:" % packet_id):
			keys_to_erase.append(String(key))
	for key in keys_to_erase:
		_blocked_log_keys.erase(key)


func _clear_blocked_state_for_request(request_id: int) -> void:
	var keys_to_erase: Array[String] = []
	for key in _blocked_log_keys.keys():
		if String(key).begins_with("release:%d:" % request_id):
			keys_to_erase.append(String(key))
	for key in keys_to_erase:
		_blocked_log_keys.erase(key)


func _on_request_became_terminal(request_id: int, final_state: int) -> void:
	if final_state == DemandRequestState.State.DELIVERED:
		return
	destroy_packet_for_request(request_id, DemandRequestState.State.keys()[final_state].to_lower())


func reset_for_run() -> void:
	reset_all()


func reset_all() -> void:
	if _visual_sync != null:
		_visual_sync.clear_all_visuals()
	_packets.clear()
	_request_to_packet.clear()
	_edge_occupancy.clear()
	_arrival_queue.clear()
	_destroy_queue.clear()
	_transfer_intents.clear()
	_transformer_admission_queue.clear()
	_released_this_step.clear()
	_blocked_log_keys.clear()
	_congestion_metrics.clear()
	_merge_arbiter.clear_all()
	_power_line_queue.clear()
	_power_line_active_id.clear()
	_last_topology_revision = -1
	_fixed_step_accumulator = 0.0
	_sim_time = 0.0
	_next_packet_id = 1


func capture_snapshot() -> Dictionary:
	var packets: Array = []
	for packet_id in _packets.keys():
		var packet: PacketRecord = _packets[packet_id]
		if packet == null:
			continue
		packets.append({
			"packet_id": packet.packet_id,
			"request_id": packet.request_id,
			"route_id": packet.route_id,
			"generator_node_id": packet.generator_node_id,
			"sink_node_id": packet.sink_node_id,
			"energy_tier": packet.energy_tier,
			"route_edge_index": packet.route_edge_index,
			"edge_progress": packet.edge_progress,
			"state": int(packet.state),
			"released_at_sim_time": packet.released_at_sim_time,
			"may_move_next_fixed_step": packet.may_move_next_fixed_step,
			"blocked_edge_id": packet.blocked_edge_id,
			"blocked_reason": packet.blocked_reason,
			"current_edge_id": packet.current_edge_id,
			"transformer_node_id": packet.transformer_node_id,
			"transformer_job_id": packet.transformer_job_id,
			"power_line_phase": packet.power_line_phase,
			"power_line_remaining": packet.power_line_remaining,
			"power_line_phase_duration": packet.power_line_phase_duration,
		})
	var occupancy: Array = []
	for edge_id in _edge_occupancy.keys():
		var record: EdgeOccupancy = _edge_occupancy[edge_id]
		if record == null:
			continue
		occupancy.append({
			"edge_id": int(record.edge_id),
			"packet_ids": record.packet_ids.duplicate(),
		})
	var power_line_queues: Array = []
	for edge_id in _power_line_queue.keys():
		var queued: Array = []
		for packet_id in _power_line_queue[edge_id]:
			queued.append(int(packet_id))
		power_line_queues.append({
			"edge_id": int(edge_id),
			"packet_ids": queued,
		})
	var power_line_active: Array = []
	for edge_id in _power_line_active_id.keys():
		power_line_active.append({
			"edge_id": int(edge_id),
			"packet_id": int(_power_line_active_id[edge_id]),
		})
	var merge_states: Array = []
	if _merge_arbiter != null:
		for outgoing_id in _merge_arbiter._states.keys():
			var merge_state: MergeArbiterState = _merge_arbiter._states[outgoing_id]
			if merge_state == null:
				continue
			merge_states.append({
				"outgoing_edge_id": merge_state.outgoing_edge_id,
				"incoming_channels": merge_state.incoming_channels.duplicate(),
				"cursor_index": merge_state.cursor_index,
				"last_granted_incoming_edge_id": merge_state.last_granted_incoming_edge_id,
				"cumulative_grants": merge_state.cumulative_grants,
				"cumulative_denied": merge_state.cumulative_denied,
			})
	return {
		"sim_time": _sim_time,
		"next_packet_id": _next_packet_id,
		"fixed_step_accumulator": _fixed_step_accumulator,
		"last_topology_revision": _last_topology_revision,
		"packets": packets,
		"occupancy": occupancy,
		"power_line_queues": power_line_queues,
		"power_line_active": power_line_active,
		"merge_states": merge_states,
	}


func restore_snapshot(data: Dictionary) -> void:
	reset_all()
	_sim_time = float(data.get("sim_time", 0.0))
	_next_packet_id = maxi(1, int(data.get("next_packet_id", 1)))
	_fixed_step_accumulator = float(data.get("fixed_step_accumulator", 0.0))
	_last_topology_revision = int(data.get("last_topology_revision", -1))
	for packet_data in data.get("packets", []):
		if typeof(packet_data) != TYPE_DICTIONARY:
			continue
		var packet := PacketRecord.new()
		packet.packet_id = int(packet_data.get("packet_id", -1))
		packet.request_id = int(packet_data.get("request_id", -1))
		packet.route_id = int(packet_data.get("route_id", -1))
		packet.generator_node_id = int(packet_data.get("generator_node_id", -1))
		packet.sink_node_id = int(packet_data.get("sink_node_id", -1))
		packet.energy_tier = int(packet_data.get("energy_tier", 1))
		packet.route_edge_index = int(packet_data.get("route_edge_index", 0))
		packet.edge_progress = float(packet_data.get("edge_progress", 0.0))
		packet.state = int(packet_data.get("state", PacketState.State.MOVING))
		packet.released_at_sim_time = float(packet_data.get("released_at_sim_time", 0.0))
		packet.may_move_next_fixed_step = bool(packet_data.get("may_move_next_fixed_step", false))
		packet.blocked_edge_id = int(packet_data.get("blocked_edge_id", -1))
		packet.blocked_reason = String(packet_data.get("blocked_reason", ""))
		packet.current_edge_id = int(packet_data.get("current_edge_id", -1))
		packet.transformer_node_id = int(packet_data.get("transformer_node_id", -1))
		packet.transformer_job_id = int(packet_data.get("transformer_job_id", -1))
		packet.power_line_phase = int(packet_data.get("power_line_phase", PacketRecord.PowerLinePhase.NONE))
		packet.power_line_remaining = float(packet_data.get("power_line_remaining", 0.0))
		packet.power_line_phase_duration = float(packet_data.get("power_line_phase_duration", 0.0))
		if packet.packet_id <= 0:
			continue
		_packets[packet.packet_id] = packet
		_request_to_packet[packet.request_id] = packet.packet_id
		_next_packet_id = maxi(_next_packet_id, packet.packet_id + 1)
	for occupancy_data in data.get("occupancy", []):
		if typeof(occupancy_data) != TYPE_DICTIONARY:
			continue
		var edge_id: int = int(occupancy_data.get("edge_id", -1))
		if edge_id <= 0:
			continue
		var occupancy := EdgeOccupancy.new(edge_id)
		for packet_id in occupancy_data.get("packet_ids", []):
			occupancy.packet_ids.append(int(packet_id))
		_edge_occupancy[edge_id] = occupancy
	for queue_data in data.get("power_line_queues", []):
		if typeof(queue_data) != TYPE_DICTIONARY:
			continue
		var edge_id: int = int(queue_data.get("edge_id", -1))
		if edge_id <= 0:
			continue
		var queued: Array[int] = []
		for packet_id in queue_data.get("packet_ids", []):
			queued.append(int(packet_id))
		_power_line_queue[edge_id] = queued
	for active_data in data.get("power_line_active", []):
		if typeof(active_data) != TYPE_DICTIONARY:
			continue
		_power_line_active_id[int(active_data.get("edge_id", -1))] = int(active_data.get("packet_id", -1))
	if _merge_arbiter != null:
		_merge_arbiter.clear_all()
		for merge_data in data.get("merge_states", []):
			if typeof(merge_data) != TYPE_DICTIONARY:
				continue
			var merge_state := MergeArbiterState.new(int(merge_data.get("outgoing_edge_id", -1)))
			for channel_id in merge_data.get("incoming_channels", []):
				merge_state.incoming_channels.append(int(channel_id))
			merge_state.cursor_index = int(merge_data.get("cursor_index", 0))
			merge_state.last_granted_incoming_edge_id = int(merge_data.get("last_granted_incoming_edge_id", -1))
			merge_state.cumulative_grants = int(merge_data.get("cumulative_grants", 0))
			merge_state.cumulative_denied = int(merge_data.get("cumulative_denied", 0))
			_merge_arbiter._states[merge_state.outgoing_edge_id] = merge_state


func _is_power_line_edge_id(edge_id: int) -> bool:
	if _sim == null or _sim.graph == null or edge_id <= 0:
		return false
	var edge = _sim.graph.get_edge(edge_id)
	return PathInterpolator.is_power_line_wire_type(_edge_wire_type(edge))


func _maybe_begin_power_line(packet: PacketRecord) -> void:
	if packet == null:
		return
	if not _is_power_line_edge_id(packet.current_edge_id):
		return
	if packet.power_line_phase != PacketRecord.PowerLinePhase.NONE:
		return
	_enqueue_power_line(packet)


func _enqueue_power_line(packet: PacketRecord) -> void:
	if packet == null:
		return
	var edge_id: int = packet.current_edge_id
	if not _power_line_queue.has(edge_id):
		var queued: Array[int] = []
		_power_line_queue[edge_id] = queued
	var queue: Array[int] = _power_line_queue[edge_id]
	if packet.packet_id in queue:
		return
	if int(_power_line_active_id.get(edge_id, -1)) == packet.packet_id:
		return
	if packet.power_line_phase == PacketRecord.PowerLinePhase.LOADING:
		return
	packet.power_line_phase = PacketRecord.PowerLinePhase.QUEUED
	packet.power_line_remaining = 0.0
	packet.power_line_phase_duration = 0.0
	packet.edge_progress = 0.0
	queue.append(packet.packet_id)
	_promote_power_line_queue(edge_id)


func _promote_power_line_queue(edge_id: int) -> void:
	if _edge_has_loading_packet(edge_id):
		return
	if not _power_line_queue.has(edge_id):
		return
	var queue: Array[int] = _power_line_queue[edge_id]
	while not queue.is_empty():
		var packet_id: int = queue[0]
		queue.remove_at(0)
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null or packet.state != PacketState.State.MOVING:
			continue
		if packet.current_edge_id != edge_id:
			continue
		if not _power_line_entry_clear_for(packet_id, edge_id):
			queue.insert(0, packet_id)
			return
		_start_power_line_loading(packet)
		return


func _edge_has_loading_packet(edge_id: int) -> bool:
	var active_id: int = int(_power_line_active_id.get(edge_id, -1))
	if active_id > 0:
		var active: PacketRecord = _packets.get(active_id)
		if (
			active != null
			and active.state == PacketState.State.MOVING
			and active.current_edge_id == edge_id
			and active.power_line_phase == PacketRecord.PowerLinePhase.LOADING
		):
			return true
	for packet_key in _packets.keys():
		var packet: PacketRecord = _packets.get(int(packet_key))
		if packet == null or packet.state != PacketState.State.MOVING:
			continue
		if packet.current_edge_id != edge_id:
			continue
		if packet.power_line_phase == PacketRecord.PowerLinePhase.LOADING:
			return true
	return false


func _power_line_entry_clear_for(packet_id: int, edge_id: int) -> bool:
	var occupancy: EdgeOccupancy = _edge_occupancy.get(edge_id)
	if occupancy == null:
		return true
	for other_id in occupancy.packet_ids:
		if int(other_id) == packet_id:
			continue
		var other: PacketRecord = _packets.get(int(other_id))
		if other == null or other.state != PacketState.State.MOVING:
			continue
		if other.power_line_phase == PacketRecord.PowerLinePhase.LOADING:
			return false
		if other.edge_progress < PacketMovementConfig.MINIMUM_PACKET_SPACING - PacketMovementConfig.PROGRESS_EPSILON:
			return false
	return true


func _start_power_line_loading(packet: PacketRecord) -> void:
	packet.power_line_phase = PacketRecord.PowerLinePhase.LOADING
	packet.power_line_phase_duration = _power_line_load_duration(packet.energy_tier)
	packet.power_line_remaining = packet.power_line_phase_duration
	packet.edge_progress = 0.0
	_power_line_active_id[packet.current_edge_id] = packet.packet_id
	if packet.power_line_remaining <= PacketMovementConfig.PROGRESS_EPSILON:
		_start_power_line_travelling(packet)


func _start_power_line_travelling(packet: PacketRecord) -> void:
	var edge_id: int = packet.current_edge_id
	if int(_power_line_active_id.get(edge_id, -1)) == packet.packet_id:
		_power_line_active_id.erase(edge_id)
	packet.power_line_phase = PacketRecord.PowerLinePhase.TRAVELLING
	packet.power_line_remaining = 0.0
	packet.power_line_phase_duration = 0.0
	packet.edge_progress = 0.0
	_promote_power_line_queue(edge_id)


func _start_power_line_unloading(packet: PacketRecord) -> void:
	var edge = _sim.graph.get_edge(packet.current_edge_id) if _sim != null and _sim.graph != null else null
	var path: Array[Vector3i] = edge.get_grid_path() if edge != null else []
	var length: float = PathInterpolator.edge_length_cells(path, _edge_wire_type(edge))
	packet.power_line_phase = PacketRecord.PowerLinePhase.UNLOADING
	packet.power_line_phase_duration = _power_line_unload_duration(packet.energy_tier)
	packet.power_line_remaining = packet.power_line_phase_duration
	packet.edge_progress = maxf(0.0, length)
	if packet.power_line_remaining <= PacketMovementConfig.PROGRESS_EPSILON:
		_complete_power_line_processing(packet)


func _advance_power_line_processing() -> void:
	var packet_ids: Array[int] = []
	for packet_key in _packets.keys():
		var packet: PacketRecord = _packets.get(int(packet_key))
		if packet == null or packet.state != PacketState.State.MOVING:
			continue
		if (
			packet.power_line_phase == PacketRecord.PowerLinePhase.LOADING
			or packet.power_line_phase == PacketRecord.PowerLinePhase.UNLOADING
		):
			packet_ids.append(int(packet_key))
	packet_ids.sort()
	var delta: float = PacketMovementConfig.FIXED_STEP_SECONDS
	for packet_id in packet_ids:
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null or packet.state != PacketState.State.MOVING:
			continue
		if (
			packet.power_line_phase != PacketRecord.PowerLinePhase.LOADING
			and packet.power_line_phase != PacketRecord.PowerLinePhase.UNLOADING
		):
			continue
		packet.power_line_remaining = maxf(0.0, packet.power_line_remaining - delta)
		if packet.power_line_remaining > PacketMovementConfig.PROGRESS_EPSILON:
			continue
		if packet.power_line_phase == PacketRecord.PowerLinePhase.LOADING:
			_start_power_line_travelling(packet)
		elif packet.power_line_phase == PacketRecord.PowerLinePhase.UNLOADING:
			_complete_power_line_processing(packet)


func _complete_power_line_processing(packet: PacketRecord) -> void:
	packet.power_line_phase = PacketRecord.PowerLinePhase.WAITING_TO_EXIT
	packet.power_line_remaining = 0.0
	packet.power_line_phase_duration = 0.0


func _clear_power_line_state(packet: PacketRecord) -> void:
	if packet == null:
		return
	var edge_id: int = packet.current_edge_id
	_remove_from_power_line_queues(packet.packet_id, edge_id)
	packet.power_line_phase = PacketRecord.PowerLinePhase.NONE
	packet.power_line_remaining = 0.0
	packet.power_line_phase_duration = 0.0
	_promote_power_line_queue(edge_id)


func get_power_line_process_state(node_id: int) -> Dictionary:
	if node_id <= 0 or _sim == null or _sim.graph == null:
		return {}
	for packet_key in _packets.keys():
		var packet: PacketRecord = _packets.get(int(packet_key))
		if packet == null or packet.state != PacketState.State.MOVING:
			continue
		if (
			packet.power_line_phase != PacketRecord.PowerLinePhase.LOADING
			and packet.power_line_phase != PacketRecord.PowerLinePhase.UNLOADING
		):
			continue
		var edge = _sim.graph.get_edge(packet.current_edge_id)
		if edge == null:
			continue
		var show_at_node := false
		if packet.power_line_phase == PacketRecord.PowerLinePhase.LOADING:
			show_at_node = edge.get_from_node_id() == node_id
		elif packet.power_line_phase == PacketRecord.PowerLinePhase.UNLOADING:
			show_at_node = edge.get_to_node_id() == node_id
		if not show_at_node:
			continue
		var duration: float = packet.power_line_phase_duration
		var fill: float = 1.0
		if duration > PacketMovementConfig.PROGRESS_EPSILON:
			fill = clampf(1.0 - (packet.power_line_remaining / duration), 0.0, 1.0)
		return {
			"stage_tiers": [packet.energy_tier],
			"fills": [fill],
			"energy_tier": packet.energy_tier,
			"progress": fill,
			"phase": packet.power_line_phase,
			"packet_id": packet.packet_id,
		}
	return {}


func _remove_from_power_line_queues(packet_id: int, edge_id: int) -> void:
	if int(_power_line_active_id.get(edge_id, -1)) == packet_id:
		_power_line_active_id.erase(edge_id)
	if _power_line_queue.has(edge_id):
		var queue: Array[int] = _power_line_queue[edge_id]
		var index: int = queue.find(packet_id)
		if index >= 0:
			queue.remove_at(index)
	for queued_edge_id in _power_line_queue.keys():
		if int(queued_edge_id) == edge_id:
			continue
		var other_queue: Array[int] = _power_line_queue[queued_edge_id]
		var other_index: int = other_queue.find(packet_id)
		if other_index >= 0:
			other_queue.remove_at(other_index)
	for active_edge_id in _power_line_active_id.keys():
		if int(active_edge_id) == edge_id:
			continue
		if int(_power_line_active_id[active_edge_id]) == packet_id:
			_power_line_active_id.erase(active_edge_id)


func _power_line_load_duration(tier: int) -> float:
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null and _sim.upgrade_service.modifiers != null:
		if _sim.upgrade_service.modifiers.has_method("get_power_line_load_duration"):
			return _sim.upgrade_service.modifiers.get_power_line_load_duration(tier)
	return PowerLineTimingConfig.load_time_for_tier(tier)


func _power_line_unload_duration(tier: int) -> float:
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null and _sim.upgrade_service.modifiers != null:
		if _sim.upgrade_service.modifiers.has_method("get_power_line_unload_duration"):
			return _sim.upgrade_service.modifiers.get_power_line_unload_duration(tier)
	return PowerLineTimingConfig.unload_time_for_tier(tier)


func _edge_wire_type(edge) -> int:
	if edge != null and edge.has_method("get_wire_type"):
		return int(edge.get_wire_type())
	return 0
