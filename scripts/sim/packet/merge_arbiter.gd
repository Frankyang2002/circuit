extends RefCounted
class_name MergeArbiter

const MergeArbiterState = preload("merge_arbiter_state.gd")
const TransferIntent = preload("transfer_intent.gd")
const MergeLog = preload("merge_log.gd")

var _states: Dictionary = {}


static func incoming_channels_for_outgoing(graph, outgoing_edge_id: int) -> Array[int]:
	if graph == null or outgoing_edge_id <= 0:
		return []
	var outgoing_edge = graph.get_edge(outgoing_edge_id)
	if outgoing_edge == null:
		return []
	var junction_id: int = outgoing_edge.get_from_node_id()
	var channels: Array[int] = []
	for incoming_edge_id in graph.get_incoming_edge_ids(junction_id):
		channels.append(int(incoming_edge_id))
	channels.sort()
	return channels


func get_state(outgoing_edge_id: int) -> MergeArbiterState:
	return _states.get(outgoing_edge_id)


func get_or_create_state(
	outgoing_edge_id: int,
	incoming_channels: Array[int],
) -> MergeArbiterState:
	var state: MergeArbiterState = _states.get(outgoing_edge_id)
	if state == null:
		state = MergeArbiterState.new(outgoing_edge_id)
		_states[outgoing_edge_id] = state
	state.incoming_channels = incoming_channels.duplicate()
	if state.incoming_channels.is_empty():
		state.cursor_index = 0
	elif state.cursor_index >= state.incoming_channels.size():
		state.cursor_index %= state.incoming_channels.size()
	return state


func select_winner(
	state: MergeArbiterState,
	front_intents_by_channel: Dictionary,
) -> Dictionary:
	if state == null or front_intents_by_channel.is_empty():
		return {}
	if state.incoming_channels.is_empty():
		return {}

	var channel_count: int = state.incoming_channels.size()
	var scan_index: int = state.cursor_index % channel_count

	for _attempt in range(channel_count):
		var incoming_edge_id: int = state.incoming_channels[scan_index]
		if front_intents_by_channel.has(incoming_edge_id):
			var intent: TransferIntent = _pick_front_intent(
				front_intents_by_channel[incoming_edge_id]
			)
			if intent != null:
				return {
					"incoming_edge_id": incoming_edge_id,
					"channel_index": scan_index,
					"intent": intent,
				}
		scan_index = (scan_index + 1) % channel_count

	return {}


func advance_cursor_after_grant(
	state: MergeArbiterState,
	granted_channel_index: int,
	granted_incoming_edge_id: int,
) -> void:
	if state == null or state.incoming_channels.is_empty():
		return
	state.last_granted_incoming_edge_id = granted_incoming_edge_id
	state.cumulative_grants += 1
	state.cursor_index = (granted_channel_index + 1) % state.incoming_channels.size()


func record_denial(state: MergeArbiterState) -> void:
	if state != null:
		state.cumulative_denied += 1


func reconcile_topology(graph, valid_edge_ids: Dictionary) -> void:
	var outgoing_ids: Array[int] = []
	for key in _states.keys():
		outgoing_ids.append(int(key))
	outgoing_ids.sort()

	for outgoing_edge_id in outgoing_ids:
		if not valid_edge_ids.has(outgoing_edge_id):
			remove_state(outgoing_edge_id, "edge_removed")
			continue
		var channels: Array[int] = incoming_channels_for_outgoing(graph, outgoing_edge_id)
		if channels.is_empty():
			remove_state(outgoing_edge_id, "no_incoming_channels")
			continue
		var state: MergeArbiterState = _states[outgoing_edge_id]
		_reconcile_state_channels(state, channels)


func remove_state(outgoing_edge_id: int, reason: String) -> void:
	if not _states.has(outgoing_edge_id):
		return
	MergeLog.merge_state_reset(outgoing_edge_id, reason)
	_states.erase(outgoing_edge_id)


func clear_all() -> void:
	_states.clear()
	MergeLog.clear_all()


func get_debug_state(outgoing_edge_id: int) -> Dictionary:
	var state: MergeArbiterState = _states.get(outgoing_edge_id)
	if state == null:
		return {}
	return state.to_debug_dictionary()


func _reconcile_state_channels(state: MergeArbiterState, new_channels: Array[int]) -> void:
	var old_channels: Array[int] = state.incoming_channels.duplicate()
	var designated_next_edge_id: int = state.next_channel_edge_id()
	state.incoming_channels = new_channels.duplicate()

	if state.incoming_channels.is_empty():
		remove_state(state.outgoing_edge_id, "no_incoming_channels")
		return

	state.cursor_index = _resolve_cursor_after_reconcile(
		old_channels,
		state.incoming_channels,
		designated_next_edge_id,
		state.cursor_index,
	)


static func _resolve_cursor_after_reconcile(
	old_channels: Array[int],
	new_channels: Array[int],
	designated_next_edge_id: int,
	old_cursor_index: int,
) -> int:
	if new_channels.is_empty():
		return 0

	if designated_next_edge_id > 0:
		var preserved_index: int = new_channels.find(designated_next_edge_id)
		if preserved_index >= 0:
			return preserved_index

	if old_channels.is_empty():
		return 0

	var start_index: int = old_cursor_index % old_channels.size()
	for offset in range(old_channels.size()):
		var candidate_edge_id: int = old_channels[(start_index + offset) % old_channels.size()]
		var candidate_index: int = new_channels.find(candidate_edge_id)
		if candidate_index >= 0:
			return candidate_index

	return 0


static func _pick_front_intent(channel_intents) -> TransferIntent:
	if channel_intents == null:
		return null
	if channel_intents is TransferIntent:
		return channel_intents
	if channel_intents is Array:
		var intents: Array = channel_intents
		if intents.is_empty():
			return null
		var best: TransferIntent = intents[0]
		for i in range(1, intents.size()):
			var candidate: TransferIntent = intents[i]
			if candidate.from_edge_progress > best.from_edge_progress:
				best = candidate
			elif (
				absf(candidate.from_edge_progress - best.from_edge_progress)
				<= 0.00001
				and candidate.packet_id < best.packet_id
			):
				best = candidate
		return best
	return null
