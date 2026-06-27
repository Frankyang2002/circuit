extends Node
## Fixed-step packet movement, edge occupancy, and topology-split migration.
## Speed reads UpgradeModifiers each tick so upgrades apply to subsequent movement.
class_name PacketSystem

const PacketRecord = preload("packet_record.gd")
const PacketState = preload("packet_state.gd")
const PacketLog = preload("packet_log.gd")
const PacketBinding = preload("packet_binding.gd")
const PathInterpolator = preload("path_interpolator.gd")
const EdgeOccupancy = preload("edge_occupancy.gd")
const PacketMovementConfig = preload("packet_movement_config.gd")
const TransferIntent = preload("transfer_intent.gd")
const MergeArbiter = preload("merge_arbiter.gd")
const MergeLog = preload("merge_log.gd")
const EdgeCongestionMetrics = preload("edge_congestion_metrics.gd")
const ProductionJobState = preload("../generator/production_job_state.gd")
const DemandRequestState = preload("../demand/demand_request_state.gd")
const VisualLayers = preload("../../visual/visual_layers.gd")
const EdgeSplitMigration = preload("../topology/edge_split_migration.gd")
const GraphNodeKind = preload("../graph/graph_node_kind.gd")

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
var _binding: PacketBinding
var _packet_visual_parent: Node2D = null
var _pending_packet_visual_parent: Node2D = null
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



func configure(level_simulation) -> void:
	_sim = level_simulation
	_binding = PacketBinding.new()
	_binding.name = "PacketBinding"
	add_child(_binding)
	_setup_packet_visual_parent()
	if _sim != null and _sim.sinks != null:
		if not _sim.sinks.request_became_terminal.is_connected(_on_request_became_terminal):
			_sim.sinks.request_became_terminal.connect(_on_request_became_terminal)


func _setup_packet_visual_parent() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return

	var main := tree.root.get_node_or_null("Main")
	if main == null:
		return

	var existing := main.get_node_or_null("PacketVisuals") as Node2D
	if existing != null:
		_finish_packet_visual_parent_setup(existing)
		return

	# A deferred parent has already been created but has not entered
	# the scene tree yet.
	if _pending_packet_visual_parent != null:
		return

	var parent := Node2D.new()
	parent.name = "PacketVisuals"

	_pending_packet_visual_parent = parent

	# Main is still setting up children when PacketSystem.configure()
	# runs, so this must be deferred.
	main.add_child.call_deferred(parent)

	# This runs after the deferred add_child call.
	call_deferred("_finish_packet_visual_parent_setup", parent)

func _finish_packet_visual_parent_setup(parent: Node2D) -> void:
	if not is_instance_valid(parent):
		_pending_packet_visual_parent = null
		return

	# In unusual ordering cases, wait one additional frame for the
	# deferred add_child call to finish.
	if parent.get_parent() == null:
		await get_tree().process_frame

	if not is_instance_valid(parent) or parent.get_parent() == null:
		_pending_packet_visual_parent = null
		return

	_packet_visual_parent = parent
	_pending_packet_visual_parent = null

	_packet_visual_parent.z_index = VisualLayers.PACKETS
	_packet_visual_parent.z_as_relative = false

	if _binding != null:
		_binding.configure(_packet_visual_parent)

	_create_missing_packet_visuals()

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

func _create_missing_packet_visuals() -> void:
	if _binding == null or _packet_visual_parent == null:
		return

	for packet_key in _packets.keys():
		var packet_id := int(packet_key)
		var packet: PacketRecord = _packets.get(packet_id)

		if packet == null or packet.state != PacketState.State.MOVING:
			continue

		if _binding.has_visual(packet_id):
			continue

		_binding.create_visual(
			packet_id,
			packet.request_id,
			packet.energy_tier,
			_packet_world_position(packet),
		)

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

	var stale_metrics: Array[int] = []
	for edge_key in _congestion_metrics.keys():
		var edge_id: int = int(edge_key)
		if not valid_edges.has(edge_id):
			stale_metrics.append(edge_id)
	for edge_id in stale_metrics:
		_congestion_metrics.erase(edge_id)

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
	if route_replacements.is_empty():
		return true
	var plans: Array = _build_split_remap_plans(split, route_replacements)
	var epsilon: float = PacketMovementConfig.PROGRESS_EPSILON
	for plan in plans:
		var packet_id: int = int(plan.get("packet_id", -1))
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null:
			return false
		if bool(plan.get("move_to_continuation", false)):
			var new_progress: float = float(plan.get("new_progress", 0.0))
			var cont_length: float = PathInterpolator.edge_length_cells(split.continuation_path)
			if new_progress > cont_length + epsilon:
				return false
		if plan.has("clamped_progress"):
			var clamped: float = float(plan.get("clamped_progress", 0.0))
			if clamped > split.split_progress + epsilon:
				return false
	for packet_key in _packets.keys():
		var packet_id: int = int(packet_key)
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null or packet.state != PacketState.State.MOVING:
			continue
		if not route_replacements.has(packet.route_id):
			continue
		var route = _sim.dispatcher.get_route(packet.route_id)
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
	if plans.is_empty() and not route_replacements.is_empty():
		# Routes changed but no packet needed remapping.
		pass

	var progress_map: Dictionary = _build_progress_map()
	var affected_edges: Dictionary = {}
	for plan in plans:
		var packet_id: int = int(plan.get("packet_id", -1))
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null:
			return false
		affected_edges[packet.current_edge_id] = true
		if bool(plan.get("move_to_continuation", false)):
			affected_edges[split.continuation_edge_id] = true

	for plan in plans:
		var packet_id: int = int(plan.get("packet_id", -1))
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null:
			return false
		var old_edge_id: int = packet.current_edge_id
		var old_occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(old_edge_id)
		old_occupancy.remove_packet(packet_id)
		progress_map.erase(packet_id)

		if int(plan.get("route_edge_index_delta", 0)) != 0:
			packet.route_edge_index += int(plan.get("route_edge_index_delta", 0))
		if bool(plan.get("move_to_continuation", false)):
			packet.current_edge_id = split.continuation_edge_id
			packet.edge_progress = float(plan.get("new_progress", 0.0))
		elif plan.has("clamped_progress"):
			packet.edge_progress = float(plan.get("clamped_progress", packet.edge_progress))

		var new_edge_id: int = packet.current_edge_id
		var new_occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(new_edge_id)
		progress_map[packet_id] = packet.edge_progress
		new_occupancy.insert_packet(packet_id, progress_map)

	for edge_key in affected_edges.keys():
		var edge_id: int = int(edge_key)
		var occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(edge_id)
		progress_map = _build_progress_map()
		occupancy.resort(progress_map)

	return true


func _build_split_remap_plans(
	split: EdgeSplitMigration,
	route_replacements: Dictionary,
) -> Array:
	var plans: Array = []
	var epsilon: float = PacketMovementConfig.PROGRESS_EPSILON

	for packet_key in _packets.keys():
		var packet_id: int = int(packet_key)
		var packet: PacketRecord = _packets.get(packet_id)
		if packet == null or packet.state != PacketState.State.MOVING:
			continue
		if not route_replacements.has(packet.route_id):
			continue

		var route = _sim.dispatcher.get_route(packet.route_id)
		if route == null:
			return []
		var split_index: int = route.get_edge_ids().find(split.original_edge_id)
		if split_index < 0:
			continue

		var plan: Dictionary = {"packet_id": packet_id}
		if packet.route_edge_index < split_index:
			continue
		if packet.route_edge_index > split_index:
			plan["route_edge_index_delta"] = 1
			plans.append(plan)
			continue
		if packet.current_edge_id != split.original_edge_id:
			return []
		if packet.edge_progress <= split.split_progress + epsilon:
			plan["clamped_progress"] = minf(packet.edge_progress, split.split_progress)
			plans.append(plan)
			continue
		plan["move_to_continuation"] = true
		plan["route_edge_index_delta"] = 1
		plan["new_progress"] = packet.edge_progress - split.split_progress
		plans.append(plan)

	return plans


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

	_advance_moving_packets()
	_process_transfers()
	_process_transformer_admissions()
	_process_arrivals()
	_process_deferred_destroys()
	_update_congestion_from_occupancy()
	_update_visuals()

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
	if _binding != null and _binding.has_visual(packet_id):
		_binding.update_visual_position(packet_id, _transformer_world_position(transformer_node_id))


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
	var next_index: int = packet.route_edge_index + 1
	if next_index >= edge_ids.size():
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
	_binding.update_visual_tier(packet.packet_id, packet.energy_tier)
	if _binding.has_visual(packet.packet_id):
		_binding.update_visual_position(packet.packet_id, _packet_world_position(packet))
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

	if _packet_visual_parent != null:
		_binding.create_visual(
			packet_id,
			packet.request_id,
			packet.energy_tier,
			_packet_world_position(packet),
		)
	if debug_release_fail_after == "visual":
		_binding.remove_visual(packet_id)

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
	if not PathInterpolator.validate_path(path):
		_queue_destroy(packet_id, "malformed_path")
		return
	var edge_length: float = PathInterpolator.edge_length_cells(path)
	if edge_length < 0.0:
		_queue_destroy(packet_id, "malformed_path")
		return

	var progress_map: Dictionary = _build_progress_map()
	var occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(edge_id)
	var ahead_id: int = occupancy.get_packet_ahead(packet_id)
	var max_progress: float = edge_length
	if ahead_id > 0:
		max_progress = minf(
			max_progress,
			float(progress_map.get(ahead_id, 0.0)) - PacketMovementConfig.MINIMUM_PACKET_SPACING,
		)

	var speed: float = PacketMovementConfig.speed_cells_per_second(packet.energy_tier)
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null and _sim.upgrade_service.modifiers != null:
		speed = _sim.upgrade_service.modifiers.get_effective_packet_speed(
			packet.energy_tier,
			edge_id,
		)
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
	if not PathInterpolator.validate_path(next_path):
		_queue_destroy(intent.packet_id, "malformed_path")
		return {"committed": false}
	var next_length: float = PathInterpolator.edge_length_cells(next_path)

	var progress_map: Dictionary = _build_progress_map()
	var capped_overflow: float = minf(intent.overflow_distance, next_length)
	var next_occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(next_edge_id)
	if not next_occupancy.can_enter(progress_map, capped_overflow):
		_block_transfer_intent(intent, BLOCKED_NEXT_EDGE_FULL)
		_record_edge_blocked(intent.from_edge_id)
		_record_edge_blocked(next_edge_id)
		return {"committed": false}

	var from_occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(intent.from_edge_id)
	from_occupancy.remove_packet(intent.packet_id)
	packet.route_edge_index = next_index
	packet.current_edge_id = next_edge_id
	packet.edge_progress = capped_overflow
	progress_map = _build_progress_map()
	next_occupancy.insert_packet(intent.packet_id, progress_map)
	_clear_packet_blocked(intent.packet_id)
	PacketLog.packet_edge_entered(intent.packet_id, next_edge_id, next_index)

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
	var next_length: float = PathInterpolator.edge_length_cells(next_edge.get_grid_path())
	if next_length < 0.0:
		return intent.overflow_distance
	return minf(intent.overflow_distance, next_length)


func _can_enter_outgoing_edge(
	outgoing_edge_id: int,
	progress_map: Dictionary,
	entry_progress: float,
) -> bool:
	var occupancy: EdgeOccupancy = _get_or_create_edge_occupancy(outgoing_edge_id)
	return occupancy.can_enter(progress_map, entry_progress)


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
	var edge_length: float = PathInterpolator.edge_length_cells(edge.get_grid_path())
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
			length = PathInterpolator.edge_length_cells(edge.get_grid_path())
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
		_binding.remove_visual(packet_id)
		_clear_blocked_state_for_packet(packet_id)
		return
	if packet.state == PacketState.State.DESTROYED:
		return
	if _sim != null and "transformer_system" in _sim and _sim.transformer_system != null:
		_sim.transformer_system.cancel_job_for_packet(packet_id, reason)
	packet.state = PacketState.State.DESTROYED
	if should_log and reason != "delivered":
		PacketLog.packet_destroyed(packet_id, packet.request_id, reason)
	_remove_packet_from_occupancy(packet_id, packet.current_edge_id)
	_binding.remove_visual(packet_id)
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


func _build_progress_map() -> Dictionary:
	var progress_map: Dictionary = {}
	for packet_id in _packets.keys():
		var packet: PacketRecord = _packets[int(packet_id)]
		if packet.state == PacketState.State.MOVING:
			progress_map[int(packet_id)] = packet.edge_progress
	return progress_map


func _packet_world_position(packet: PacketRecord) -> Vector2:
	var edge = _sim.graph.get_edge(packet.current_edge_id)
	if edge == null:
		return Vector2.ZERO
	var path: Array[Vector3i] = edge.get_grid_path()
	var edge_length: float = PathInterpolator.edge_length_cells(path)
	var path_pos: Vector2 = PathInterpolator.position_along_path(
		path,
		packet.edge_progress,
		_grid_to_world_callable(),
	)
	if edge_length <= 0.0:
		return path_pos
	if _is_packet_on_final_edge(packet) and packet.edge_progress >= edge_length - 0.35:
		var sink_pos: Vector2 = _sink_world_position(packet.sink_node_id)
		var blend: float = clampf(
			(packet.edge_progress - (edge_length - 0.35)) / 0.35,
			0.0,
			1.0,
		)
		return path_pos.lerp(sink_pos, blend)
	return path_pos


func _is_packet_on_final_edge(packet: PacketRecord) -> bool:
	if _sim == null or _sim.dispatcher == null:
		return false
	var route = _sim.dispatcher.get_route(packet.route_id)
	if route == null:
		return false
	var edge_ids: Array[int] = route.get_edge_ids()
	if edge_ids.is_empty():
		return false
	return packet.route_edge_index >= edge_ids.size() - 1


func _sink_world_position(sink_node_id: int) -> Vector2:
	if _sim == null or _sim.graph == null or sink_node_id <= 0:
		return Vector2.ZERO
	var node = _sim.graph.get_node(sink_node_id)
	if node == null:
		return Vector2.ZERO
	return _grid_to_world_callable().call(node.get_anchor_cell())


func _grid_to_world_callable() -> Callable:
	if _sim != null and _sim.binding != null and _sim.binding.has_method("grid_to_world"):
		return Callable(_sim.binding, "grid_to_world")
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var grid_manager: Node = tree.root.get_node_or_null("GridManager")
		if grid_manager != null and grid_manager.has_method("grid_to_world"):
			return Callable(grid_manager, "grid_to_world")
	return func(cell: Vector3i) -> Vector2:
		return Vector2(cell.x * 64.0, cell.y * 64.0)


func _transformer_world_position(transformer_node_id: int) -> Vector2:
	var node = _sim.graph.get_node(transformer_node_id) if _sim != null else null
	if node == null:
		return Vector2.ZERO
	return _grid_to_world_callable().call(node.get_anchor_cell())


func _update_visuals() -> void:
	if _packet_visual_parent == null:
		_setup_packet_visual_parent()

	if _packet_visual_parent != null:
		_create_missing_packet_visuals()

	for packet_key in _packets.keys():
		var packet_id := int(packet_key)
		var packet: PacketRecord = _packets.get(packet_id)

		if packet == null or packet.state == PacketState.State.DESTROYED:
			continue

		if not _binding.has_visual(packet_id):
			continue

		if packet.state == PacketState.State.MOVING:
			_binding.update_visual_position(
				packet_id,
				_packet_world_position(packet),
			)
		elif packet.state == PacketState.State.ARRIVED:
			_binding.update_visual_position(
				packet_id,
				_sink_world_position(packet.sink_node_id),
			)
		elif packet.state in [
			PacketState.State.WAITING_AT_TRANSFORMER,
			PacketState.State.IN_TRANSFORMER,
			PacketState.State.WAITING_FOR_TRANSFORMER_OUTPUT,
		]:
			if packet.transformer_node_id > 0:
				_binding.update_visual_position(
					packet_id,
					_transformer_world_position(packet.transformer_node_id),
				)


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
	for packet_id in _packets.keys():
		_binding.remove_visual(int(packet_id))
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
	_last_topology_revision = -1
	_fixed_step_accumulator = 0.0
