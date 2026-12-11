extends RefCounted
## Graph mutation planning, validation, and complex topology edits for GridGraph.
class_name GridGraphMutations

const GraphNodeKind = preload("graph_node_kind.gd")
const GraphOpResult = preload("graph_op_result.gd")
const GridGraphNode = preload("grid_graph_node.gd")
const GridGraphEdge = preload("grid_graph_edge.gd")
const PathInterpolator = preload("../packet/path_interpolator.gd")
const EdgeSplitMigration = preload("../topology/edge_split_migration.gd")
const TopologyChangeRecord = preload("../topology/topology_change_record.gd")
const WireDirectedSegment = preload("../wire_directed_segment.gd")

var _graph: GridGraph


func _init(graph: GridGraph) -> void:
	_graph = graph


func validate_add_edge(
	from_node_id: int,
	to_node_id: int,
	grid_path: Array[Vector3i],
	ignore_edge_id: int = GridGraph.NOT_FOUND_ID,
	allow_pending_to_junction: bool = false,
	pending_to_cell: Vector3i = Vector3i.ZERO,
	allow_pending_from_junction: bool = false,
	pending_from_cell: Vector3i = Vector3i.ZERO,
	wire_type: int = 0,
) -> RefCounted:
	return _validate_edge_add(
		from_node_id,
		to_node_id,
		grid_path,
		ignore_edge_id,
		allow_pending_to_junction,
		pending_to_cell,
		allow_pending_from_junction,
		pending_from_cell,
		wire_type,
	)


func validate_add_power_line_edge(
	from_node_id: int,
	to_node_id: int,
	grid_path: Array[Vector3i],
	create_start_tower: bool,
	start_cell: Vector3i,
	create_end_tower: bool,
	end_cell: Vector3i,
) -> RefCounted:
	var validation := _validate_edge_add(
		from_node_id,
		to_node_id,
		grid_path,
		GridGraph.NOT_FOUND_ID,
		create_end_tower,
		end_cell,
		create_start_tower,
		start_cell,
		GridGraphEdge.WireType.POWER_LINE,
	)
	if not validation.ok:
		return validation
	var duplicate_id := _find_duplicate_edge(from_node_id, to_node_id, grid_path, GridGraph.NOT_FOUND_ID)
	if duplicate_id == GridGraph.NOT_FOUND_ID:
		duplicate_id = _find_power_line_pair_edge_id(from_node_id, to_node_id)
	if duplicate_id != GridGraph.NOT_FOUND_ID:
		return GraphOpResult.failure(
			GraphOpResult.Code.DUPLICATE_EDGE,
			"A power line already exists between these poles.",
			GraphOpResult.RejectionDetail.DUPLICATE_EDGE,
		)
	return validation


func get_cycle_if_edge_added(from_node_id: int, to_node_id: int) -> RefCounted:
	if not _graph._nodes.has(from_node_id) or not _graph._nodes.has(to_node_id):
		return GraphOpResult.failure(
			GraphOpResult.Code.NODE_NOT_FOUND,
			"Both edge endpoints must exist.",
			GraphOpResult.RejectionDetail.NODE_NOT_FOUND,
		)

	if from_node_id == to_node_id:
		var self_loop := GraphOpResult.failure(
			GraphOpResult.Code.CYCLE_DETECTED,
			"Self-loops are not allowed.",
			GraphOpResult.RejectionDetail.DIRECTED_CYCLE,
		)
		GraphOpResult.set_node_ids(self_loop, [from_node_id, from_node_id])
		self_loop.same_weak_component = true
		GraphOpResult.set_directed_reverse_node_path(self_loop, [from_node_id])
		self_loop.reverse_path_uses_graph_edges = true
		return self_loop

	var same_component: bool = _graph.are_in_same_weak_component(from_node_id, to_node_id)
	if not _graph.would_create_cycle(from_node_id, to_node_id):
		var ok_result := GraphOpResult.success(
			GraphOpResult.Code.OK,
			"Edge would not create a directed cycle.",
		)
		ok_result.same_weak_component = same_component
		GraphOpResult.set_directed_reverse_node_path(ok_result)
		ok_result.reverse_path_uses_graph_edges = true
		return ok_result

	var reverse_path: Array[int] = _graph.find_directed_reverse_path(to_node_id, from_node_id)
	var parents: Dictionary = {to_node_id: GridGraph.NOT_FOUND_ID}
	var queue: Array[int] = [to_node_id]
	var found := false

	while queue.size() > 0 and not found:
		var current_id: int = queue.pop_front()
		for next_id in _graph.get_outgoing_node_ids(current_id):
			if parents.has(next_id):
				continue
			parents[next_id] = current_id
			if next_id == from_node_id:
				found = true
				break
			queue.append(next_id)

	if not found:
		var no_cycle := GraphOpResult.success(
			GraphOpResult.Code.OK,
			"Edge would not create a directed cycle.",
		)
		no_cycle.same_weak_component = same_component
		GraphOpResult.set_directed_reverse_node_path(no_cycle)
		no_cycle.reverse_path_uses_graph_edges = true
		return no_cycle

	var path_to_from := _graph._reconstruct_node_path(parents, to_node_id, from_node_id)
	if path_to_from.is_empty():
		var empty_path := GraphOpResult.success(
			GraphOpResult.Code.OK,
			"Edge would not create a directed cycle.",
		)
		empty_path.same_weak_component = same_component
		return empty_path

	var ring: Array[int] = GraphOpResult.int_array_from(path_to_from)
	if ring.is_empty() or ring[ring.size() - 1] != from_node_id:
		ring.append(from_node_id)

	var cycle_edge_ids: Array[int] = []
	for i in range(ring.size() - 1):
		var edge_id := _find_edge_id(ring[i], ring[i + 1])
		if edge_id != GridGraph.NOT_FOUND_ID and edge_id not in cycle_edge_ids:
			cycle_edge_ids.append(edge_id)

	var result := GraphOpResult.failure(
		GraphOpResult.Code.CYCLE_DETECTED,
		"Adding the edge would create a directed cycle.",
		GraphOpResult.RejectionDetail.DIRECTED_CYCLE,
	)
	GraphOpResult.set_node_ids(result, ring)
	GraphOpResult.set_cycle_edge_ids(result, cycle_edge_ids)
	result.same_weak_component = same_component
	GraphOpResult.set_directed_reverse_node_path(result, reverse_path)
	result.reverse_path_uses_graph_edges = true
	return result


func _check_split_branch_cycle(
	direction: GridGraph.SplitDirection,
	new_from_id: int,
	new_to_id: int,
	create_junction: bool,
	split_upstream_node_id: int,
	split_downstream_node_id: int,
) -> RefCounted:
	if direction == GridGraph.SplitDirection.BRANCH_OUT:
		if create_junction:
			if _graph.is_reachable(new_to_id, split_upstream_node_id):
				return _split_branch_cycle_failure(
					new_from_id,
					new_to_id,
					split_upstream_node_id,
					"Branch would create a directed cycle through a new junction.",
				)
			return GraphOpResult.success(
				GraphOpResult.Code.OK,
				"No directed cycle through new junction.",
			)
		return get_cycle_if_edge_added(new_from_id, new_to_id)

	if create_junction:
		if _graph.is_reachable(split_downstream_node_id, new_from_id):
			return _split_branch_cycle_failure(
				new_from_id,
				new_to_id,
				split_downstream_node_id,
				"Merge would create a directed cycle through a new junction.",
			)
		return GraphOpResult.success(
			GraphOpResult.Code.OK,
			"No directed cycle through new junction.",
		)
	return get_cycle_if_edge_added(new_from_id, new_to_id)


func _check_connect_wire_cycle(
	start_junction_id: int,
	end_junction_id: int,
	start_plan: Dictionary,
	end_plan: Dictionary,
) -> RefCounted:
	var create_start: bool = bool(start_plan.get("create_junction", false))
	var create_end: bool = bool(end_plan.get("create_junction", false))
	var start_upstream: int = int(start_plan.get("from_node_id", GridGraph.NOT_FOUND_ID))
	var end_downstream: int = int(end_plan.get("to_node_id", GridGraph.NOT_FOUND_ID))

	if not create_start and not create_end:
		return get_cycle_if_edge_added(start_junction_id, end_junction_id)

	if create_start and not create_end:
		if _graph.is_reachable(end_junction_id, start_upstream):
			return _split_branch_cycle_failure(
				start_junction_id,
				end_junction_id,
				start_upstream,
				"Wire connect would create a directed cycle through a new start junction.",
			)
		var ok_start := GraphOpResult.success(
			GraphOpResult.Code.OK,
			"No directed cycle through new start junction.",
		)
		ok_start.same_weak_component = _graph.are_in_same_weak_component(start_junction_id, end_junction_id)
		return ok_start

	if create_end and not create_start:
		if _graph.is_reachable(end_downstream, start_junction_id):
			return _split_branch_cycle_failure(
				start_junction_id,
				end_junction_id,
				end_downstream,
				"Wire connect would create a directed cycle through a new end junction.",
			)
		var ok_end := GraphOpResult.success(
			GraphOpResult.Code.OK,
			"No directed cycle through new end junction.",
		)
		ok_end.same_weak_component = _graph.are_in_same_weak_component(start_junction_id, end_junction_id)
		return ok_end

	if _graph.is_reachable(end_downstream, start_upstream):
		return _split_branch_cycle_failure(
			start_junction_id,
			end_junction_id,
			end_downstream,
			"Wire connect would create a directed cycle through new junctions.",
		)
	return GraphOpResult.success(
		GraphOpResult.Code.OK,
		"No directed cycle through new junctions.",
	)


func _split_branch_cycle_failure(
	proposed_from_id: int,
	proposed_to_id: int,
	reverse_start_node_id: int,
	message: String,
) -> RefCounted:
	var reverse_path: Array[int] = _graph.find_directed_reverse_path(reverse_start_node_id, proposed_from_id)
	var result := GraphOpResult.failure(
		GraphOpResult.Code.CYCLE_DETECTED,
		message,
		GraphOpResult.RejectionDetail.DIRECTED_CYCLE,
	)
	result.from_node_id = proposed_from_id
	result.to_node_id = proposed_to_id
	result.same_weak_component = _graph.are_in_same_weak_component(proposed_from_id, proposed_to_id)
	GraphOpResult.set_directed_reverse_node_path(result, reverse_path)
	result.reverse_path_uses_graph_edges = true
	return result
func build_committed_directed_segment_set() -> Dictionary:
	var segments: Dictionary = {}
	for edge_id in _graph._edges.keys():
		var edge = _graph._edges[edge_id]
		if edge == null:
			continue
		var path: Array[Vector3i] = edge.get_grid_path()
		for i in range(path.size() - 1):
			segments[WireDirectedSegment.segment_key(path[i], path[i + 1])] = true
	return segments


func path_has_reverse_wire_overlap(path: Array[Vector3i]) -> bool:
	return WireDirectedSegment.path_has_reverse_overlap(path, build_committed_directed_segment_set())


func split_edge_at_cell(edge_id: int, cell: Vector3i) -> RefCounted:
	if not _graph._edges.has(edge_id):
		return GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"Edge %d was not found." % edge_id,
		)

	var edge = _graph._edges[edge_id]
	var path: Array[Vector3i] = edge.get_grid_path()
	var split_index: int = _graph._find_path_index(path, cell)
	if split_index == GridGraph.NOT_FOUND_ID:
		return GraphOpResult.failure(
			GraphOpResult.Code.SPLIT_AT_UNKNOWN_CELL,
			"Cell is not on the edge path.",
		)

	if split_index <= 0 or split_index >= path.size() - 1:
		return GraphOpResult.failure(
			GraphOpResult.Code.SPLIT_AT_ENDPOINT,
			"Edge can only be split at interior wire cells.",
		)

	var junction_id := GridGraph.NOT_FOUND_ID
	var create_junction := false
	if _graph._cell_to_node.has(cell):
		var existing_node = _graph._nodes[_graph._cell_to_node[cell]]
		if existing_node.get_kind() != GraphNodeKind.Kind.JUNCTION:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVALID_SPLIT_NODE,
				"Split cell is occupied by non-junction infrastructure.",
			)
		junction_id = existing_node.get_id()
	else:
		create_junction = true
		junction_id = _graph._next_node_id

	var path_a: Array[Vector3i] = path.slice(0, split_index + 1)
	var path_b: Array[Vector3i] = path.slice(split_index, path.size())
	var from_node_id: int = edge.get_from_node_id()
	var to_node_id: int = edge.get_to_node_id()

	var validation_a := _validate_edge_add(
		from_node_id,
		junction_id,
		path_a,
		edge_id,
		create_junction,
		cell,
		false,
		Vector3i.ZERO,
	)
	if not validation_a.ok:
		return validation_a

	var validation_b := _validate_edge_add(
		junction_id,
		to_node_id,
		path_b,
		edge_id,
		false,
		Vector3i.ZERO,
		create_junction,
		cell,
	)
	if not validation_b.ok:
		return validation_b

	var edge_a_id := _graph._next_edge_id
	var edge_b_id := _graph._next_edge_id + 1
	_graph._next_edge_id += 2

	_graph._remove_edge_internal(edge_id)

	if create_junction:
		var junction := GridGraphNode.new(junction_id, GraphNodeKind.Kind.JUNCTION, cell)
		_graph._nodes[junction_id] = junction
		_graph._cell_to_node[cell] = junction_id
		_graph._outgoing[junction_id] = [] as Array[int]
		_graph._incoming[junction_id] = [] as Array[int]
		_graph._next_node_id += 1

	var original_wire_type: int = 0
	var original_connection_id: int = GridGraph.NOT_FOUND_ID
	if edge != null and edge.has_method("get_wire_type"):
		original_wire_type = int(edge.get_wire_type())
	if edge != null and edge.has_method("get_connection_id"):
		original_connection_id = int(edge.get_connection_id())
	_graph._commit_edge(
		edge_a_id,
		from_node_id,
		junction_id,
		path_a,
		original_wire_type,
		original_connection_id,
	)
	_graph._commit_edge(
		edge_b_id,
		junction_id,
		to_node_id,
		path_b,
		original_wire_type,
		original_connection_id,
	)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "Edge split.")
	result.junction_id = junction_id
	GraphOpResult.set_edge_ids(result, [edge_a_id, edge_b_id])
	return result


func validate_split_edge_preserving_id(edge_id: int, cell: Vector3i) -> GraphOpResult:
	return _evaluate_split_preserving_id(edge_id, cell, false)


func split_edge_preserving_id(edge_id: int, cell: Vector3i) -> GraphOpResult:
	return _evaluate_split_preserving_id(edge_id, cell, true)


func _evaluate_split_preserving_id(edge_id: int, cell: Vector3i, commit: bool) -> GraphOpResult:
	var plan := _plan_edge_split(edge_id, cell)
	if not plan.get("ok", false):
		return plan["result"]

	var junction_id: int = plan["junction_id"]
	var create_junction: bool = plan["create_junction"]
	var path_a: Array[Vector3i] = plan["path_a"]
	var path_b: Array[Vector3i] = plan["path_b"]
	var from_node_id: int = plan["from_node_id"]
	var to_node_id: int = plan["to_node_id"]

	var validation_a := _validate_edge_add(
		from_node_id,
		junction_id,
		path_a,
		edge_id,
		create_junction,
		cell,
		false,
		Vector3i.ZERO,
	)
	if not validation_a.ok:
		return validation_a

	var validation_b := _validate_edge_add(
		junction_id,
		to_node_id,
		path_b,
		edge_id,
		false,
		Vector3i.ZERO,
		create_junction,
		cell,
	)
	if not validation_b.ok:
		return validation_b

	if not commit:
		var preview_change := _build_preserving_split_topology_change_record(
			edge_id,
			plan,
			path_a,
			path_b,
			junction_id,
			from_node_id,
			to_node_id,
			create_junction,
		)
		var preview_result := GraphOpResult.success(GraphOpResult.Code.OK, "Edge split is valid.")
		preview_result.junction_id = junction_id
		preview_result.topology_change = preview_change
		return preview_result

	var continuation_edge_id := _graph._next_edge_id
	_graph._next_edge_id += 1

	var original_path: Array[Vector3i] = _graph._edges[edge_id].get_grid_path()
	var split_progress: float = PathInterpolator.edge_length_cells(path_a)

	_graph._suppress_topology_revision_bump = true

	if create_junction:
		var junction := GridGraphNode.new(junction_id, GraphNodeKind.Kind.JUNCTION, cell)
		_graph._nodes[junction_id] = junction
		_graph._cell_to_node[cell] = junction_id
		_graph._outgoing[junction_id] = [] as Array[int]
		_graph._incoming[junction_id] = [] as Array[int]
		_graph._next_node_id += 1

	var original_edge = _graph._edges.get(edge_id)
	var original_wire_type: int = 0
	var original_connection_id: int = GridGraph.NOT_FOUND_ID
	if original_edge != null and original_edge.has_method("get_wire_type"):
		original_wire_type = int(original_edge.get_wire_type())
	if original_edge != null and original_edge.has_method("get_connection_id"):
		original_connection_id = int(original_edge.get_connection_id())

	_graph._update_edge_in_place(edge_id, from_node_id, junction_id, path_a)
	_graph._commit_edge(
		continuation_edge_id,
		junction_id,
		to_node_id,
		path_b,
		original_wire_type,
		original_connection_id,
	)

	_graph._suppress_topology_revision_bump = false
	_graph._bump_topology_revision()

	var migration := EdgeSplitMigration.create(
		edge_id,
		continuation_edge_id,
		GridGraph.NOT_FOUND_ID,
		junction_id,
		from_node_id,
		to_node_id,
		split_progress,
		original_path,
		path_a,
		path_b,
	)
	var change_record := TopologyChangeRecord.new()
	change_record.added_edge_ids = [continuation_edge_id]
	change_record.modified_edge_ids = [edge_id]
	if create_junction:
		change_record.added_node_ids = [junction_id]
	change_record.split_migrations.append(migration)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "Edge split at junction.")
	result.junction_id = junction_id
	GraphOpResult.set_edge_ids(result, [edge_id, continuation_edge_id])
	result.edge_id = continuation_edge_id
	result.topology_change = change_record
	return result


func validate_split_and_add_edge(
	existing_edge_id: int,
	split_cell: Vector3i,
	direction: GridGraph.SplitDirection,
	external_node_id: int,
	new_edge_path: Array[Vector3i],
	branch_wire_type: int = -1,
) -> GraphOpResult:
	return _evaluate_split_and_add(
		existing_edge_id,
		split_cell,
		direction,
		external_node_id,
		new_edge_path,
		false,
		branch_wire_type,
	)


func split_and_add_edge(
	existing_edge_id: int,
	split_cell: Vector3i,
	direction: GridGraph.SplitDirection,
	external_node_id: int,
	new_edge_path: Array[Vector3i],
	branch_wire_type: int = -1,
) -> GraphOpResult:
	return _evaluate_split_and_add(
		existing_edge_id,
		split_cell,
		direction,
		external_node_id,
		new_edge_path,
		true,
		branch_wire_type,
	)


func validate_connect_wire_interiors(
	start_edge_id: int,
	start_cell: Vector3i,
	end_edge_id: int,
	end_cell: Vector3i,
	connecting_path: Array[Vector3i],
	branch_wire_type: int = -1,
) -> GraphOpResult:
	return _evaluate_connect_wire_interiors(
		start_edge_id,
		start_cell,
		end_edge_id,
		end_cell,
		connecting_path,
		false,
		branch_wire_type,
	)


func connect_wire_interiors(
	start_edge_id: int,
	start_cell: Vector3i,
	end_edge_id: int,
	end_cell: Vector3i,
	connecting_path: Array[Vector3i],
	branch_wire_type: int = -1,
) -> GraphOpResult:
	return _evaluate_connect_wire_interiors(
		start_edge_id,
		start_cell,
		end_edge_id,
		end_cell,
		connecting_path,
		true,
		branch_wire_type,
	)


func _evaluate_connect_wire_interiors(
	start_edge_id: int,
	start_cell: Vector3i,
	end_edge_id: int,
	end_cell: Vector3i,
	connecting_path: Array[Vector3i],
	commit: bool,
	branch_wire_type: int = -1,
) -> GraphOpResult:
	var path := _graph._duplicate_path(connecting_path)
	if path.size() < 2:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Connecting path is too short.",
		)
	if path[0] != start_cell or path[path.size() - 1] != end_cell:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Connecting path must begin and end at the selected wire cells.",
		)

	var start_plan := _plan_edge_split(start_edge_id, start_cell)
	if not start_plan.get("ok", false):
		return start_plan["result"]

	var end_plan: Dictionary
	if start_edge_id == end_edge_id:
		end_plan = _plan_second_split_on_same_edge(start_plan, start_cell, end_cell)
	else:
		end_plan = _plan_edge_split(end_edge_id, end_cell)
	if not end_plan.get("ok", false):
		return end_plan["result"]

	var start_junction_id: int = int(start_plan["junction_id"])
	var end_junction_id: int = int(end_plan["junction_id"])
	var create_start_junction: bool = bool(start_plan["create_junction"])
	var create_end_junction: bool = bool(end_plan["create_junction"])
	if create_start_junction and create_end_junction and start_junction_id == end_junction_id:
		end_junction_id = start_junction_id + 1

	var wire_type: int = branch_wire_type if branch_wire_type >= 0 else 0
	var validation := _validate_edge_add(
		start_junction_id,
		end_junction_id,
		path,
		GridGraph.NOT_FOUND_ID,
		create_end_junction,
		end_cell,
		create_start_junction,
		start_cell,
		wire_type,
	)
	if not validation.ok:
		return validation

	if not commit:
		var preview := GraphOpResult.success(GraphOpResult.Code.OK, "wire_to_wire")
		GraphOpResult.set_grid_path(preview, path)
		preview.junction_id = start_junction_id
		GraphOpResult.set_node_ids(preview, [start_junction_id, end_junction_id])
		return preview

	var start_split := split_edge_preserving_id(start_edge_id, start_cell)
	if not start_split.ok:
		return start_split
	start_junction_id = start_split.junction_id

	var resolved_end_edge_id: int = end_edge_id
	if start_edge_id == end_edge_id:
		resolved_end_edge_id = _find_edge_id_with_interior_cell(end_cell)
		if resolved_end_edge_id == GridGraph.NOT_FOUND_ID:
			return GraphOpResult.failure(
				GraphOpResult.Code.EDGE_NOT_FOUND,
				"Could not resolve edge containing the destination wire cell.",
			)

	var end_split := split_edge_preserving_id(resolved_end_edge_id, end_cell)
	if not end_split.ok:
		return end_split
	end_junction_id = end_split.junction_id

	var connect_result := _graph.add_edge(start_junction_id, end_junction_id, path, wire_type)
	if not connect_result.ok:
		return connect_result

	var affected_edge_ids: Array[int] = []
	for edge_id in start_split.edge_ids:
		if int(edge_id) not in affected_edge_ids:
			affected_edge_ids.append(int(edge_id))
	for edge_id in end_split.edge_ids:
		if int(edge_id) not in affected_edge_ids:
			affected_edge_ids.append(int(edge_id))
	if connect_result.edge_id not in affected_edge_ids:
		affected_edge_ids.append(connect_result.edge_id)

	var change_record := TopologyChangeRecord.new()
	_append_topology_change(change_record, start_split.topology_change)
	_append_topology_change(change_record, end_split.topology_change)
	if connect_result.edge_id > 0 and connect_result.edge_id not in change_record.added_edge_ids:
		change_record.added_edge_ids.append(connect_result.edge_id)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "wire_to_wire")
	result.edge_id = connect_result.edge_id
	GraphOpResult.set_edge_ids(result, affected_edge_ids)
	result.junction_id = start_junction_id
	GraphOpResult.set_node_ids(result, [start_junction_id, end_junction_id])
	GraphOpResult.set_grid_path(result, path)
	result.topology_change = change_record
	return result


func _plan_second_split_on_same_edge(
	first_plan: Dictionary,
	start_cell: Vector3i,
	end_cell: Vector3i,
) -> Dictionary:
	var original_path: Array[Vector3i] = first_plan.get("original_path", [] as Array[Vector3i])
	var start_index: int = _graph._find_path_index(original_path, start_cell)
	var end_index: int = _graph._find_path_index(original_path, end_cell)
	if start_index == GridGraph.NOT_FOUND_ID or end_index == GridGraph.NOT_FOUND_ID:
		return {
			"ok": false,
			"result": GraphOpResult.failure(
				GraphOpResult.Code.SPLIT_AT_UNKNOWN_CELL,
				"Split cell is not on the edge path.",
			),
		}
	if end_index == start_index:
		return {
			"ok": false,
			"result": GraphOpResult.failure(
				GraphOpResult.Code.SAME_ENDPOINT,
				"Source and destination are the same wire cell.",
			),
		}

	var segment_path: Array[Vector3i]
	if end_index > start_index:
		segment_path = first_plan.get("path_b", [] as Array[Vector3i])
	else:
		segment_path = first_plan.get("path_a", [] as Array[Vector3i])

	var split_index: int = _graph._find_path_index(segment_path, end_cell)
	if split_index <= 0 or split_index >= segment_path.size() - 1:
		return {
			"ok": false,
			"result": GraphOpResult.failure(
				GraphOpResult.Code.SPLIT_AT_ENDPOINT,
				"Edge can only be split at interior wire cells.",
			),
		}

	var junction_id := GridGraph.NOT_FOUND_ID
	var create_junction := false
	if _graph._cell_to_node.has(end_cell):
		var existing_node = _graph._nodes[_graph._cell_to_node[end_cell]]
		if existing_node.get_kind() != GraphNodeKind.Kind.JUNCTION:
			return {
				"ok": false,
				"result": GraphOpResult.failure(
					GraphOpResult.Code.INVALID_SPLIT_NODE,
					"Split cell is occupied by non-junction infrastructure.",
				),
			}
		junction_id = existing_node.get_id()
	else:
		create_junction = true
		junction_id = _graph._next_node_id

	return {
		"ok": true,
		"junction_id": junction_id,
		"create_junction": create_junction,
	}


func _find_edge_id_with_interior_cell(cell: Vector3i) -> int:
	return _graph.find_interior_wire_cell_edge_id(cell)


func _evaluate_split_and_add(
	existing_edge_id: int,
	split_cell: Vector3i,
	direction: GridGraph.SplitDirection,
	external_node_id: int,
	new_edge_path: Array[Vector3i],
	commit: bool,
	branch_wire_type: int = -1,
) -> GraphOpResult:
	var plan := _plan_edge_split(existing_edge_id, split_cell)
	if not plan.get("ok", false):
		return plan["result"]

	var junction_id: int = plan["junction_id"]
	var create_junction: bool = plan["create_junction"]
	var path_a: Array[Vector3i] = plan["path_a"]
	var path_b: Array[Vector3i] = plan["path_b"]
	var from_node_id: int = plan["from_node_id"]
	var to_node_id: int = plan["to_node_id"]

	var new_from_id: int
	var new_to_id: int
	var pending_from := false
	var pending_to := false
	if direction == GridGraph.SplitDirection.BRANCH_OUT:
		new_from_id = junction_id
		new_to_id = external_node_id
		pending_from = create_junction
	elif direction == GridGraph.SplitDirection.MERGE_IN:
		new_from_id = external_node_id
		new_to_id = junction_id
		pending_to = create_junction
	else:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Unknown split direction.",
		)

	var validation_a := _validate_edge_add(
		from_node_id,
		junction_id,
		path_a,
		existing_edge_id,
		create_junction,
		split_cell,
		false,
		Vector3i.ZERO,
	)
	if not validation_a.ok:
		return validation_a

	var validation_b := _validate_edge_add(
		junction_id,
		to_node_id,
		path_b,
		existing_edge_id,
		false,
		Vector3i.ZERO,
		create_junction,
		split_cell,
	)
	if not validation_b.ok:
		return validation_b

	var resolved_branch_type: int = branch_wire_type if branch_wire_type >= 0 else 0
	var validation_new := _validate_edge_add(
		new_from_id,
		new_to_id,
		_graph._duplicate_path(new_edge_path),
		existing_edge_id,
		pending_to,
		split_cell,
		pending_from,
		split_cell,
		resolved_branch_type,
	)
	if not validation_new.ok:
		return validation_new

	if not commit:
		var preview_change := _build_split_topology_change_record(
			existing_edge_id,
			plan,
			path_a,
			path_b,
			junction_id,
			from_node_id,
			to_node_id,
			create_junction,
		)
		var preview_result := GraphOpResult.success(GraphOpResult.Code.OK, "Split-and-add edge is valid.")
		preview_result.topology_change = preview_change
		return preview_result

	var continuation_edge_id := _graph._next_edge_id
	var branch_edge_id := _graph._next_edge_id + 1
	_graph._next_edge_id += 2

	var original_path: Array[Vector3i] = _graph._edges[existing_edge_id].get_grid_path()
	var split_progress: float = PathInterpolator.edge_length_cells(path_a)

	_graph._suppress_topology_revision_bump = true

	if create_junction:
		var junction := GridGraphNode.new(junction_id, GraphNodeKind.Kind.JUNCTION, split_cell)
		_graph._nodes[junction_id] = junction
		_graph._cell_to_node[split_cell] = junction_id
		_graph._outgoing[junction_id] = [] as Array[int]
		_graph._incoming[junction_id] = [] as Array[int]
		_graph._next_node_id += 1

	var original_edge = _graph._edges.get(existing_edge_id)
	var original_wire_type: int = 0
	var original_connection_id: int = GridGraph.NOT_FOUND_ID
	if original_edge != null and original_edge.has_method("get_wire_type"):
		original_wire_type = int(original_edge.get_wire_type())
	if original_edge != null and original_edge.has_method("get_connection_id"):
		original_connection_id = int(original_edge.get_connection_id())

	# existing_edge_id is updated in place (upstream); continuation keeps original wire type
	# and power-line connection identity so junction splits stay one removable connection.
	_graph._update_edge_in_place(existing_edge_id, from_node_id, junction_id, path_a)
	_graph._commit_edge(
		continuation_edge_id,
		junction_id,
		to_node_id,
		path_b,
		original_wire_type,
		original_connection_id,
	)
	_graph._commit_edge(
		branch_edge_id,
		new_from_id,
		new_to_id,
		_graph._duplicate_path(new_edge_path),
		resolved_branch_type,
	)

	_graph._suppress_topology_revision_bump = false
	_graph._bump_topology_revision()

	var migration := EdgeSplitMigration.create(
		existing_edge_id,
		continuation_edge_id,
		branch_edge_id,
		junction_id,
		from_node_id,
		to_node_id,
		split_progress,
		original_path,
		path_a,
		path_b,
	)
	var change_record := TopologyChangeRecord.new()
	change_record.added_edge_ids = [continuation_edge_id, branch_edge_id]
	change_record.modified_edge_ids = [existing_edge_id]
	if create_junction:
		change_record.added_node_ids = [junction_id]
	change_record.split_migrations.append(migration)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "Edge split and branch added.")
	result.junction_id = junction_id
	GraphOpResult.set_edge_ids(result, [existing_edge_id, continuation_edge_id, branch_edge_id])
	result.edge_id = branch_edge_id
	result.topology_change = change_record
	return result


func _plan_edge_split(edge_id: int, cell: Vector3i) -> Dictionary:
	if not _graph._edges.has(edge_id):
		return {
			"ok": false,
			"result": GraphOpResult.failure(
				GraphOpResult.Code.EDGE_NOT_FOUND,
				"Edge %d was not found." % edge_id,
			),
		}

	var edge = _graph._edges[edge_id]
	var path: Array[Vector3i] = edge.get_grid_path()
	var split_index: int = _graph._find_path_index(path, cell)
	if split_index == GridGraph.NOT_FOUND_ID:
		return {
			"ok": false,
			"result": GraphOpResult.failure(
				GraphOpResult.Code.SPLIT_AT_UNKNOWN_CELL,
				"Cell is not on the edge path.",
			),
		}

	if split_index <= 0 or split_index >= path.size() - 1:
		return {
			"ok": false,
			"result": GraphOpResult.failure(
				GraphOpResult.Code.SPLIT_AT_ENDPOINT,
				"Edge can only be split at interior wire cells.",
			),
		}

	var junction_id := GridGraph.NOT_FOUND_ID
	var create_junction := false
	if _graph._cell_to_node.has(cell):
		var existing_node = _graph._nodes[_graph._cell_to_node[cell]]
		if existing_node.get_kind() != GraphNodeKind.Kind.JUNCTION:
			return {
				"ok": false,
				"result": GraphOpResult.failure(
					GraphOpResult.Code.INVALID_SPLIT_NODE,
					"Split cell is occupied by non-junction infrastructure.",
				),
			}
		junction_id = existing_node.get_id()
	else:
		create_junction = true
		junction_id = _graph._next_node_id

	return {
		"ok": true,
		"from_node_id": edge.get_from_node_id(),
		"to_node_id": edge.get_to_node_id(),
		"junction_id": junction_id,
		"create_junction": create_junction,
		"path_a": path.slice(0, split_index + 1),
		"path_b": path.slice(split_index, path.size()),
		"original_path": path,
	}


func _append_topology_change(into: TopologyChangeRecord, other) -> void:
	if into == null or other == null or not (other is TopologyChangeRecord):
		return
	var source: TopologyChangeRecord = other as TopologyChangeRecord
	for edge_id in source.added_edge_ids:
		if int(edge_id) not in into.added_edge_ids:
			into.added_edge_ids.append(int(edge_id))
	for edge_id in source.removed_edge_ids:
		if int(edge_id) not in into.removed_edge_ids:
			into.removed_edge_ids.append(int(edge_id))
	for edge_id in source.modified_edge_ids:
		if int(edge_id) not in into.modified_edge_ids:
			into.modified_edge_ids.append(int(edge_id))
	for node_id in source.added_node_ids:
		if int(node_id) not in into.added_node_ids:
			into.added_node_ids.append(int(node_id))
	for node_id in source.removed_node_ids:
		if int(node_id) not in into.removed_node_ids:
			into.removed_node_ids.append(int(node_id))
	for node_id in source.modified_node_ids:
		if int(node_id) not in into.modified_node_ids:
			into.modified_node_ids.append(int(node_id))
	for migration in source.split_migrations:
		into.split_migrations.append(migration)


func _build_preserving_split_topology_change_record(
	existing_edge_id: int,
	plan: Dictionary,
	path_a: Array[Vector3i],
	path_b: Array[Vector3i],
	junction_id: int,
	from_node_id: int,
	to_node_id: int,
	create_junction: bool,
) -> TopologyChangeRecord:
	var continuation_edge_id: int = _graph._next_edge_id
	var original_path: Array[Vector3i] = plan.get("original_path", path_a)
	var split_progress: float = PathInterpolator.edge_length_cells(path_a)
	var migration := EdgeSplitMigration.create(
		existing_edge_id,
		continuation_edge_id,
		GridGraph.NOT_FOUND_ID,
		junction_id,
		from_node_id,
		to_node_id,
		split_progress,
		original_path,
		path_a,
		path_b,
	)
	var change_record := TopologyChangeRecord.new()
	change_record.added_edge_ids = [continuation_edge_id]
	change_record.modified_edge_ids = [existing_edge_id]
	if create_junction:
		change_record.added_node_ids = [junction_id]
	change_record.split_migrations.append(migration)
	return change_record


func _build_split_topology_change_record(
	existing_edge_id: int,
	plan: Dictionary,
	path_a: Array[Vector3i],
	path_b: Array[Vector3i],
	junction_id: int,
	from_node_id: int,
	to_node_id: int,
	create_junction: bool,
) -> TopologyChangeRecord:
	var continuation_edge_id: int = _graph._next_edge_id
	var branch_edge_id: int = _graph._next_edge_id + 1
	var original_path: Array[Vector3i] = plan.get("original_path", path_a)
	var split_progress: float = PathInterpolator.edge_length_cells(path_a)
	var migration := EdgeSplitMigration.create(
		existing_edge_id,
		continuation_edge_id,
		branch_edge_id,
		junction_id,
		from_node_id,
		to_node_id,
		split_progress,
		original_path,
		path_a,
		path_b,
	)
	var change_record := TopologyChangeRecord.new()
	change_record.added_edge_ids = [continuation_edge_id, branch_edge_id]
	change_record.modified_edge_ids = [existing_edge_id]
	if create_junction:
		change_record.added_node_ids = [junction_id]
	change_record.split_migrations.append(migration)
	return change_record
func validate_invariants() -> RefCounted:
	for node_id in _graph._nodes.keys():
		var node = _graph._nodes[node_id]
		if _graph._cell_to_node.get(node.get_anchor_cell()) != node_id:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Cell-to-node index mismatch for node %d." % node_id,
			)

	for node_id in _graph._nodes.keys():
		var node = _graph._nodes[node_id]
		if not GraphNodeKind.allows_incoming(node.get_kind()) and _graph.get_incoming_edge_ids(node_id).size() > 0:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Generator %d has incoming edges." % node_id,
			)
		if not GraphNodeKind.allows_outgoing(node.get_kind()) and _graph.get_outgoing_edge_ids(node_id).size() > 0:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Sink %d has outgoing edges." % node_id,
			)

	for edge_id in _graph._edges.keys():
		var edge = _graph._edges[edge_id]
		var path: Array[Vector3i] = edge.get_grid_path()
		var path_check: RefCounted
		if edge.get_wire_type() == GridGraphEdge.WireType.POWER_LINE:
			path_check = _validate_power_line_path_geometry(
				path,
				_graph._nodes[edge.get_from_node_id()].get_anchor_cell(),
				_graph._nodes[edge.get_to_node_id()].get_anchor_cell(),
			)
		else:
			path_check = _validate_path(
				edge.get_from_node_id(),
				edge.get_to_node_id(),
				path,
			)
		if not path_check.ok:
			path_check.message = "Edge %d failed path validation: %s" % [edge_id, path_check.message]
			return path_check

		var duplicate_check := _find_duplicate_edge(
			edge.get_from_node_id(),
			edge.get_to_node_id(),
			path,
			edge_id,
		)
		if duplicate_check != GridGraph.NOT_FOUND_ID:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Duplicate edge detected for edge %d." % edge_id,
			)

		if _graph._outgoing[edge.get_from_node_id()].has(edge_id) == false:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Outgoing index missing edge %d." % edge_id,
			)
		if _graph._incoming[edge.get_to_node_id()].has(edge_id) == false:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Incoming index missing edge %d." % edge_id,
			)

	for cell in _graph._interior_cells.keys():
		var owner_edge_id: int = _graph._interior_cells[cell]
		var owner_edge = _graph._edges.get(owner_edge_id)
		if owner_edge == null:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Interior cell maps to missing edge %d." % owner_edge_id,
			)
		if not _graph._is_interior_path_cell(owner_edge.get_grid_path(), cell):
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Interior index contains non-interior cell %s." % str(cell),
			)

	for edge_id in _graph._edges.keys():
		var edge = _graph._edges[edge_id]
		for cell in edge.get_grid_path():
			if _graph._is_interior_path_cell(edge.get_grid_path(), cell):
				if _graph._interior_cells.get(cell, GridGraph.NOT_FOUND_ID) != edge_id:
					return GraphOpResult.failure(
						GraphOpResult.Code.INVARIANT_VIOLATION,
						"Interior cell %s is not indexed to edge %d." % [str(cell), edge_id],
					)

	return GraphOpResult.success(GraphOpResult.Code.OK, "All invariants hold.")


func _validate_edge_add(
	from_node_id: int,
	to_node_id: int,
	grid_path: Array[Vector3i],
	ignore_edge_id: int = GridGraph.NOT_FOUND_ID,
	allow_pending_to_junction: bool = false,
	pending_to_cell: Vector3i = Vector3i.ZERO,
	allow_pending_from_junction: bool = false,
	pending_from_cell: Vector3i = Vector3i.ZERO,
	wire_type: int = 0,
) -> RefCounted:
	var from_exists := _graph._nodes.has(from_node_id)
	var to_exists := _graph._nodes.has(to_node_id)

	if not from_exists and not (allow_pending_from_junction and from_node_id >= _graph._next_node_id):
		return GraphOpResult.failure(
			GraphOpResult.Code.NODE_NOT_FOUND,
			"From-node %d was not found." % from_node_id,
		)
	if not to_exists and not (allow_pending_to_junction and to_node_id >= _graph._next_node_id):
		return GraphOpResult.failure(
			GraphOpResult.Code.NODE_NOT_FOUND,
			"To-node %d was not found." % to_node_id,
		)

	var path := _graph._duplicate_path(grid_path)
	var required_start := _required_path_endpoint_cell(
		from_node_id,
		allow_pending_from_junction,
		pending_from_cell,
	)
	var required_end := _required_path_endpoint_cell(
		to_node_id,
		allow_pending_to_junction,
		pending_to_cell,
	)
	var geometry_result: RefCounted
	if wire_type == GridGraphEdge.WireType.POWER_LINE:
		geometry_result = _validate_power_line_path_geometry(path, required_start, required_end)
	else:
		geometry_result = _validate_path_geometry(path, required_start, required_end)
	if not geometry_result.ok:
		return geometry_result

	if wire_type == GridGraphEdge.WireType.POWER_LINE:
		var pair_id := _find_power_line_pair_edge_id(from_node_id, to_node_id, ignore_edge_id)
		if pair_id != GridGraph.NOT_FOUND_ID:
			return GraphOpResult.failure(
				GraphOpResult.Code.DUPLICATE_EDGE,
				"A power line already exists between these poles.",
				GraphOpResult.RejectionDetail.DUPLICATE_EDGE,
			)

	if wire_type != GridGraphEdge.WireType.POWER_LINE:
		var path_result := _validate_path(
			from_node_id,
			to_node_id,
			path,
			allow_pending_to_junction,
			pending_to_cell,
			allow_pending_from_junction,
			pending_from_cell,
		)
		if not path_result.ok:
			return path_result

	return GraphOpResult.success()


func _validate_power_line_path_geometry(
	path: Array[Vector3i],
	required_start: Vector3i,
	required_end: Vector3i,
) -> RefCounted:
	if path.size() != 2:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Power line path must contain exactly two cells.",
		)
	if path[0] == path[1]:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Power line endpoints must be different cells.",
		)
	if required_start != Vector3i.ZERO and path[0] != required_start:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Path must start at the from-node anchor cell.",
			GraphOpResult.RejectionDetail.PATH_START_ANCHOR_MISMATCH,
		)
	if required_end != Vector3i.ZERO and path[1] != required_end:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Path must end at the to-node anchor cell.",
			GraphOpResult.RejectionDetail.PATH_END_ANCHOR_MISMATCH,
		)
	if path[0].z != path[1].z:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Power line endpoints must share the same layer.",
		)
	return GraphOpResult.success()


func _required_path_endpoint_cell(
	node_id: int,
	allow_pending_junction: bool,
	pending_cell: Vector3i,
) -> Vector3i:
	if _graph._nodes.has(node_id):
		return _graph._nodes[node_id].get_anchor_cell()
	if allow_pending_junction:
		return pending_cell
	return Vector3i.ZERO


func _validate_path_geometry(
	path: Array[Vector3i],
	required_start: Vector3i,
	required_end: Vector3i,
) -> RefCounted:
	if path.is_empty():
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Edge path cannot be empty.",
		)
	if path.size() < 2:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Edge path must contain at least two cells.",
		)
	if required_start != Vector3i.ZERO and path[0] != required_start:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Path must start at the from-node anchor cell.",
			GraphOpResult.RejectionDetail.PATH_START_ANCHOR_MISMATCH,
		)
	if required_end != Vector3i.ZERO and path[path.size() - 1] != required_end:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Path must end at the to-node anchor cell.",
			GraphOpResult.RejectionDetail.PATH_END_ANCHOR_MISMATCH,
		)

	var layer_z := path[0].z
	for i in range(1, path.size()):
		if path[i].z != layer_z:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVALID_PATH,
				"All path cells must share the same layer.",
			)
		if not _graph._are_adjacent(path[i - 1], path[i]):
			return GraphOpResult.failure(
				GraphOpResult.Code.INVALID_PATH,
				"Path contains non-adjacent cells.",
				GraphOpResult.RejectionDetail.PATH_NON_ADJACENT,
			)

	return GraphOpResult.success()


func _validate_path(
	from_node_id: int,
	to_node_id: int,
	path: Array[Vector3i],
	allow_pending_to_junction: bool = false,
	pending_to_cell: Vector3i = Vector3i.ZERO,
	allow_pending_from_junction: bool = false,
	pending_from_cell: Vector3i = Vector3i.ZERO,
) -> RefCounted:
	if path.is_empty():
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Edge path cannot be empty.",
		)

	var from_anchor: Vector3i
	if _graph._nodes.has(from_node_id):
		from_anchor = _graph._nodes[from_node_id].get_anchor_cell()
	elif allow_pending_from_junction:
		from_anchor = pending_from_cell
	else:
		return GraphOpResult.failure(
			GraphOpResult.Code.NODE_NOT_FOUND,
			"From-node %d was not found." % from_node_id,
		)

	var to_anchor: Vector3i
	if _graph._nodes.has(to_node_id):
		to_anchor = _graph._nodes[to_node_id].get_anchor_cell()
	elif allow_pending_to_junction:
		to_anchor = pending_to_cell
	else:
		return GraphOpResult.failure(
			GraphOpResult.Code.NODE_NOT_FOUND,
			"To-node %d was not found." % to_node_id,
		)

	if path[0] != from_anchor:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Path must start at the from-node anchor cell.",
			GraphOpResult.RejectionDetail.PATH_START_ANCHOR_MISMATCH,
		)
	if path[path.size() - 1] != to_anchor:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Path must end at the to-node anchor cell.",
			GraphOpResult.RejectionDetail.PATH_END_ANCHOR_MISMATCH,
		)

	var layer_z := path[0].z
	for i in range(1, path.size()):
		if path[i].z != layer_z:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVALID_PATH,
				"All path cells must share the same layer.",
			)
		if not _graph._are_adjacent(path[i - 1], path[i]):
			return GraphOpResult.failure(
				GraphOpResult.Code.INVALID_PATH,
				"Path contains non-adjacent cells.",
				GraphOpResult.RejectionDetail.PATH_NON_ADJACENT,
			)

	for i in range(1, path.size() - 1):
		if _graph._cell_to_node.has(path[i]):
			var occupant_id: int = _graph._cell_to_node[path[i]]
			var is_pending_endpoint := (
				(allow_pending_to_junction and path[i] == pending_to_cell and occupant_id == to_node_id)
				or (allow_pending_from_junction and path[i] == pending_from_cell and occupant_id == from_node_id)
			)
			if not is_pending_endpoint:
				return GraphOpResult.failure(
					GraphOpResult.Code.INVALID_PATH,
					"Path cannot pass through infrastructure at cell %s." % str(path[i]),
					GraphOpResult.RejectionDetail.PATH_THROUGH_INFRASTRUCTURE,
				)

	return GraphOpResult.success()


func _validate_interior_conflicts(
	path: Array[Vector3i],
	ignore_edge_id: int,
) -> RefCounted:
	for i in range(1, path.size() - 1):
		var cell := path[i]
		if not _graph._interior_cells.has(cell):
			continue
		var owner_edge_id: int = _graph._interior_cells[cell]
		if owner_edge_id == ignore_edge_id:
			continue
		var conflict := GraphOpResult.failure(
			GraphOpResult.Code.PATH_CELL_CONFLICT,
			"Interior cell %s is already used by edge %d." % [str(cell), owner_edge_id],
			GraphOpResult.RejectionDetail.INTERIOR_CELL_OCCUPIED,
		)
		conflict.conflict_cell = cell
		conflict.has_conflict_cell = true
		conflict.edge_id = owner_edge_id
		return conflict
	return GraphOpResult.success()
func _find_duplicate_edge(
	from_node_id: int,
	to_node_id: int,
	path: Array[Vector3i],
	ignore_edge_id: int = GridGraph.NOT_FOUND_ID,
) -> int:
	for edge_id in _graph._edges.keys():
		if edge_id == ignore_edge_id:
			continue
		var edge = _graph._edges[edge_id]
		if edge.get_from_node_id() != from_node_id:
			continue
		if edge.get_to_node_id() != to_node_id:
			continue
		if _graph._paths_equal(edge.get_grid_path(), path):
			return edge_id
	return GridGraph.NOT_FOUND_ID


func _find_edge_id(from_node_id: int, to_node_id: int) -> int:
	for edge_id in _graph.get_outgoing_edge_ids(from_node_id):
		var edge = _graph._edges[edge_id]
		if edge.get_to_node_id() == to_node_id:
			return edge_id
	return GridGraph.NOT_FOUND_ID


func _find_power_line_edge_id(from_node_id: int, to_node_id: int, ignore_edge_id: int = GridGraph.NOT_FOUND_ID) -> int:
	for edge_id in _graph.get_outgoing_edge_ids(from_node_id):
		if edge_id == ignore_edge_id:
			continue
		var edge = _graph._edges[edge_id]
		if edge.get_wire_type() != GridGraphEdge.WireType.POWER_LINE:
			continue
		if edge.get_to_node_id() == to_node_id:
			return edge_id
	return GridGraph.NOT_FOUND_ID


func _find_power_line_pair_edge_id(
	from_node_id: int,
	to_node_id: int,
	ignore_edge_id: int = GridGraph.NOT_FOUND_ID,
) -> int:
	var forward_id: int = _find_power_line_edge_id(from_node_id, to_node_id, ignore_edge_id)
	if forward_id != GridGraph.NOT_FOUND_ID:
		return forward_id
	return _find_power_line_edge_id(to_node_id, from_node_id, ignore_edge_id)


func _is_dag() -> bool:
	var indegree: Dictionary = {}
	for node_id in _graph._nodes.keys():
		indegree[node_id] = 0

	for edge_id in _graph._edges.keys():
		var edge = _graph._edges[edge_id]
		indegree[edge.get_to_node_id()] = indegree.get(edge.get_to_node_id(), 0) + 1

	var queue: Array[int] = []
	for node_id in indegree.keys():
		if indegree[node_id] == 0:
			queue.append(node_id)

	var visited_count := 0
	while queue.size() > 0:
		var node_id: int = queue.pop_front()
		visited_count += 1
		for next_id in _graph.get_outgoing_node_ids(node_id):
			indegree[next_id] -= 1
			if indegree[next_id] == 0:
				queue.append(next_id)

	return visited_count == _graph._nodes.size()
