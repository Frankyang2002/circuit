extends RefCounted
## Authoritative logical grid: nodes, edges, adjacency, and topology revision.
## Does not own scene visuals; GridGraphBinding maps edges to Wire nodes.
class_name GridGraph

const GraphNodeKind = preload("graph_node_kind.gd")
const GraphOpResult = preload("graph_op_result.gd")
const GridGraphNode = preload("grid_graph_node.gd")
const GridGraphEdge = preload("grid_graph_edge.gd")
const PathInterpolator = preload("../packet/path_interpolator.gd")
const EdgeSplitMigration = preload("../topology/edge_split_migration.gd")
const TopologyChangeRecord = preload("../topology/topology_change_record.gd")

const NOT_FOUND_ID: int = -1

enum SplitDirection {
	BRANCH_OUT,
	MERGE_IN,
}

var _nodes: Dictionary = {}
var _edges: Dictionary = {}
var _outgoing: Dictionary = {}
var _incoming: Dictionary = {}
var _cell_to_node: Dictionary = {}
var _interior_cells: Dictionary = {}
var _next_node_id: int = 1
var _next_edge_id: int = 1
var _topology_revision: int = 0
var _suppress_topology_revision_bump: bool = false


static func create() -> RefCounted:
	return new()


func get_topology_revision() -> int:
	return _topology_revision


func clear() -> void:
	_nodes.clear()
	_edges.clear()
	_outgoing.clear()
	_incoming.clear()
	_cell_to_node.clear()
	_interior_cells.clear()
	_next_node_id = 1
	_next_edge_id = 1
	_bump_topology_revision()


func add_node(kind: GraphNodeKind.Kind, anchor_cell: Vector3i) -> RefCounted:
	if _cell_to_node.has(anchor_cell):
		return GraphOpResult.failure(
			GraphOpResult.Code.DUPLICATE_NODE_CELL,
			"A node already exists at the anchor cell.",
		)

	var node_id := _next_node_id
	_next_node_id += 1
	var node := GridGraphNode.new(node_id, kind, anchor_cell)
	_nodes[node_id] = node
	_cell_to_node[anchor_cell] = node_id
	_outgoing[node_id] = [] as Array[int]
	_incoming[node_id] = [] as Array[int]

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "Node added.")
	result.node_id = node_id
	_bump_topology_revision()
	return result


func remove_node(node_id: int) -> RefCounted:
	if not _nodes.has(node_id):
		return GraphOpResult.failure(
			GraphOpResult.Code.NODE_NOT_FOUND,
			"Node %d was not found." % node_id,
		)

	var edge_ids_to_remove: Array[int] = []
	for edge_id in _edges.keys():
		var incident_edge = _edges[edge_id]
		if (
			incident_edge.get_from_node_id() == node_id
			or incident_edge.get_to_node_id() == node_id
		):
			edge_ids_to_remove.append(edge_id)

	for edge_id in edge_ids_to_remove:
		var remove_result := _remove_edge_internal(edge_id)
		if not remove_result.ok:
			return remove_result

	var node = _nodes[node_id]
	_cell_to_node.erase(node.get_anchor_cell())
	_nodes.erase(node_id)
	_outgoing.erase(node_id)
	_incoming.erase(node_id)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "Node removed.")
	result.node_id = node_id
	_bump_topology_revision()
	return result


func has_node(node_id: int) -> bool:
	return _nodes.has(node_id)


func get_node(node_id: int) -> RefCounted:
	if not _nodes.has(node_id):
		return null
	return _nodes[node_id]


func get_node_at_cell(cell: Vector3i) -> RefCounted:
	if not _cell_to_node.has(cell):
		return null
	return _nodes[_cell_to_node[cell]]


func get_all_node_ids() -> Array[int]:
	var ids: Array[int] = []
	for node_id in _nodes.keys():
		ids.append(node_id)
	return ids


func add_edge(
	from_node_id: int,
	to_node_id: int,
	grid_path: Array[Vector3i],
	wire_type: int = 0,
) -> RefCounted:
	var validation := _validate_edge_add(from_node_id, to_node_id, grid_path, NOT_FOUND_ID)
	if not validation.ok:
		return validation

	var edge_id := _next_edge_id
	_next_edge_id += 1
	_commit_edge(edge_id, from_node_id, to_node_id, _duplicate_path(grid_path), wire_type)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "Edge added.")
	result.edge_id = edge_id
	return result


func remove_edge(edge_id: int) -> RefCounted:
	if not _edges.has(edge_id):
		return GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"Edge %d was not found." % edge_id,
		)

	var remove_result := _remove_edge_internal(edge_id)
	if not remove_result.ok:
		return remove_result

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "Edge removed.")
	result.edge_id = edge_id
	return result


func has_edge(edge_id: int) -> bool:
	return _edges.has(edge_id)


func get_edge(edge_id: int) -> RefCounted:
	if not _edges.has(edge_id):
		return null
	return _edges[edge_id]


func get_all_edge_ids() -> Array[int]:
	var ids: Array[int] = []
	for edge_id in _edges.keys():
		ids.append(edge_id)
	return ids


func get_outgoing_edge_ids(node_id: int) -> Array[int]:
	if not _outgoing.has(node_id):
		return []
	return _outgoing[node_id].duplicate()


func get_incoming_edge_ids(node_id: int) -> Array[int]:
	if not _incoming.has(node_id):
		return []
	return _incoming[node_id].duplicate()


func get_outgoing_node_ids(node_id: int) -> Array[int]:
	var node_ids: Array[int] = []
	for edge_id in get_outgoing_edge_ids(node_id):
		var edge = _edges[edge_id]
		node_ids.append(edge.get_to_node_id())
	return node_ids


func get_incoming_node_ids(node_id: int) -> Array[int]:
	var node_ids: Array[int] = []
	for edge_id in get_incoming_edge_ids(node_id):
		var edge = _edges[edge_id]
		node_ids.append(edge.get_from_node_id())
	return node_ids


func is_reachable(from_node_id: int, to_node_id: int) -> bool:
	return find_path_node_ids(from_node_id, to_node_id).size() > 0


func get_nodes_reachable_from_generators(excluded_edge_ids: Array[int] = []) -> Dictionary:
	var excluded: Dictionary = {}
	for edge_id in excluded_edge_ids:
		excluded[edge_id] = true

	var reachable: Dictionary = {}
	var queue: Array[int] = []
	for node_id in get_all_node_ids():
		var node = get_node(node_id)
		if node == null:
			continue
		if node.get_kind() == GraphNodeKind.Kind.GENERATOR:
			queue.append(node_id)
			reachable[node_id] = true

	while queue.size() > 0:
		var current_id: int = queue.pop_front()
		for edge_id in get_outgoing_edge_ids(current_id):
			if excluded.has(edge_id):
				continue
			var edge = get_edge(edge_id)
			if edge == null:
				continue
			var next_id: int = edge.get_to_node_id()
			if reachable.has(next_id):
				continue
			reachable[next_id] = true
			queue.append(next_id)
	return reachable


func get_nodes_can_reach_sinks(excluded_edge_ids: Array[int] = []) -> Dictionary:
	var excluded: Dictionary = {}
	for edge_id in excluded_edge_ids:
		excluded[edge_id] = true

	var can_reach: Dictionary = {}
	var queue: Array[int] = []
	for node_id in get_all_node_ids():
		var node = get_node(node_id)
		if node == null:
			continue
		if node.get_kind() == GraphNodeKind.Kind.SINK:
			queue.append(node_id)
			can_reach[node_id] = true

	while queue.size() > 0:
		var current_id: int = queue.pop_front()
		for edge_id in get_incoming_edge_ids(current_id):
			if excluded.has(edge_id):
				continue
			var edge = get_edge(edge_id)
			if edge == null:
				continue
			var prev_id: int = edge.get_from_node_id()
			if can_reach.has(prev_id):
				continue
			can_reach[prev_id] = true
			queue.append(prev_id)
	return can_reach


func collect_orphan_edge_ids_after_removing(removed_edge_ids: Array[int]) -> Array[int]:
	var excluded: Dictionary = {}
	for edge_id in removed_edge_ids:
		excluded[edge_id] = true

	var to_remove: Array[int] = GraphOpResult.int_array_from(removed_edge_ids)
	var seen: Dictionary = {}
	for edge_id in to_remove:
		seen[edge_id] = true

	var from_generators := get_nodes_reachable_from_generators(removed_edge_ids)
	var to_sinks := get_nodes_can_reach_sinks(removed_edge_ids)
	for edge_id in get_all_edge_ids():
		if seen.has(edge_id):
			continue
		var edge = get_edge(edge_id)
		if edge == null:
			continue
		if (
			not from_generators.has(edge.get_from_node_id())
			or not to_sinks.has(edge.get_to_node_id())
		):
			to_remove.append(edge_id)
			seen[edge_id] = true
	return to_remove


func find_path_node_ids(from_node_id: int, to_node_id: int) -> Array[int]:
	if not _nodes.has(from_node_id) or not _nodes.has(to_node_id):
		var empty: Array[int] = []
		return empty

	if from_node_id == to_node_id:
		var self_path: Array[int] = [from_node_id]
		return self_path

	var queue: Array[int] = [from_node_id]
	var parents: Dictionary = {from_node_id: NOT_FOUND_ID}

	while queue.size() > 0:
		var current_id: int = queue.pop_front()
		for next_id in get_outgoing_node_ids(current_id):
			if parents.has(next_id):
				continue
			parents[next_id] = current_id
			if next_id == to_node_id:
				return _reconstruct_node_path(parents, from_node_id, to_node_id)
			queue.append(next_id)

	var empty: Array[int] = []
	return empty


func would_create_cycle(from_node_id: int, to_node_id: int) -> bool:
	if from_node_id == to_node_id:
		return true
	if not _nodes.has(from_node_id) or not _nodes.has(to_node_id):
		return false
	return is_reachable(to_node_id, from_node_id)


func get_cycle_if_edge_added(from_node_id: int, to_node_id: int) -> RefCounted:
	if not _nodes.has(from_node_id) or not _nodes.has(to_node_id):
		return GraphOpResult.failure(
			GraphOpResult.Code.NODE_NOT_FOUND,
			"Both edge endpoints must exist.",
		)

	if from_node_id == to_node_id:
		var self_loop := GraphOpResult.failure(
			GraphOpResult.Code.CYCLE_DETECTED,
			"Self-loops are not allowed.",
		)
		GraphOpResult.set_node_ids(self_loop, [from_node_id, from_node_id])
		return self_loop

	if not would_create_cycle(from_node_id, to_node_id):
		return GraphOpResult.success(GraphOpResult.Code.OK, "Edge would not create a cycle.")

	var parents: Dictionary = {to_node_id: NOT_FOUND_ID}
	var queue: Array[int] = [to_node_id]
	var found := false

	while queue.size() > 0 and not found:
		var current_id: int = queue.pop_front()
		for next_id in get_outgoing_node_ids(current_id):
			if parents.has(next_id):
				continue
			parents[next_id] = current_id
			if next_id == from_node_id:
				found = true
				break
			queue.append(next_id)

	if not found:
		return GraphOpResult.success(GraphOpResult.Code.OK, "Edge would not create a cycle.")

	var path_to_to_from := _reconstruct_node_path(parents, to_node_id, from_node_id)
	if path_to_to_from.is_empty():
		return GraphOpResult.success(GraphOpResult.Code.OK, "Edge would not create a cycle.")

	var ring: Array[int] = GraphOpResult.int_array_from(path_to_to_from)
	if ring.is_empty() or ring[ring.size() - 1] != from_node_id:
		ring.append(from_node_id)

	var cycle_edge_ids: Array[int] = []
	for i in range(ring.size() - 1):
		var edge_id := _find_edge_id(ring[i], ring[i + 1])
		if edge_id != NOT_FOUND_ID and edge_id not in cycle_edge_ids:
			cycle_edge_ids.append(edge_id)

	var result := GraphOpResult.failure(
		GraphOpResult.Code.CYCLE_DETECTED,
		"Adding the edge would create a directed cycle.",
	)
	GraphOpResult.set_node_ids(result, ring)
	GraphOpResult.set_cycle_edge_ids(result, cycle_edge_ids)
	return result


func find_edge_ids_containing_cell(cell: Vector3i) -> Array[int]:
	var edge_ids: Array[int] = []
	for edge_id in _edges.keys():
		var edge = _edges[edge_id]
		if _path_contains_cell(edge.get_grid_path(), cell):
			if edge_id not in edge_ids:
				edge_ids.append(edge_id)
	return edge_ids


func find_interior_wire_cell_edge_id(cell: Vector3i) -> int:
	if not _interior_cells.has(cell):
		return NOT_FOUND_ID
	return _interior_cells[cell]


func split_edge_at_cell(edge_id: int, cell: Vector3i) -> RefCounted:
	if not _edges.has(edge_id):
		return GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"Edge %d was not found." % edge_id,
		)

	var edge = _edges[edge_id]
	var path: Array[Vector3i] = edge.get_grid_path()
	var split_index: int = _find_path_index(path, cell)
	if split_index == NOT_FOUND_ID:
		return GraphOpResult.failure(
			GraphOpResult.Code.SPLIT_AT_UNKNOWN_CELL,
			"Cell is not on the edge path.",
		)

	if split_index <= 0 or split_index >= path.size() - 1:
		return GraphOpResult.failure(
			GraphOpResult.Code.SPLIT_AT_ENDPOINT,
			"Edge can only be split at interior wire cells.",
		)

	var junction_id := NOT_FOUND_ID
	var create_junction := false
	if _cell_to_node.has(cell):
		var existing_node = _nodes[_cell_to_node[cell]]
		if existing_node.get_kind() != GraphNodeKind.Kind.JUNCTION:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVALID_SPLIT_NODE,
				"Split cell is occupied by non-junction infrastructure.",
			)
		junction_id = existing_node.get_id()
	else:
		create_junction = true
		junction_id = _next_node_id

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

	var edge_a_id := _next_edge_id
	var edge_b_id := _next_edge_id + 1
	_next_edge_id += 2

	_remove_edge_internal(edge_id)

	if create_junction:
		var junction := GridGraphNode.new(junction_id, GraphNodeKind.Kind.JUNCTION, cell)
		_nodes[junction_id] = junction
		_cell_to_node[cell] = junction_id
		_outgoing[junction_id] = [] as Array[int]
		_incoming[junction_id] = [] as Array[int]
		_next_node_id += 1

	_commit_edge(edge_a_id, from_node_id, junction_id, path_a)
	_commit_edge(edge_b_id, junction_id, to_node_id, path_b)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "Edge split.")
	result.junction_id = junction_id
	GraphOpResult.set_edge_ids(result, [edge_a_id, edge_b_id])
	return result


func validate_split_and_add_edge(
	existing_edge_id: int,
	split_cell: Vector3i,
	direction: SplitDirection,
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
	direction: SplitDirection,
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


func _evaluate_split_and_add(
	existing_edge_id: int,
	split_cell: Vector3i,
	direction: SplitDirection,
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
	if direction == SplitDirection.BRANCH_OUT:
		new_from_id = junction_id
		new_to_id = external_node_id
		pending_from = create_junction
	elif direction == SplitDirection.MERGE_IN:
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

	var validation_new := _validate_edge_add(
		new_from_id,
		new_to_id,
		_duplicate_path(new_edge_path),
		existing_edge_id,
		pending_to,
		split_cell,
		pending_from,
		split_cell,
	)
	if not validation_new.ok:
		return validation_new

	var cycle_result := _validate_split_and_add_cycle(
		direction,
		create_junction,
		junction_id,
		from_node_id,
		to_node_id,
		external_node_id,
	)
	if not cycle_result.ok:
		return cycle_result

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

	var continuation_edge_id := _next_edge_id
	var branch_edge_id := _next_edge_id + 1
	_next_edge_id += 2

	var original_path: Array[Vector3i] = _edges[existing_edge_id].get_grid_path()
	var split_progress: float = PathInterpolator.edge_length_cells(path_a)

	_suppress_topology_revision_bump = true

	if create_junction:
		var junction := GridGraphNode.new(junction_id, GraphNodeKind.Kind.JUNCTION, split_cell)
		_nodes[junction_id] = junction
		_cell_to_node[split_cell] = junction_id
		_outgoing[junction_id] = [] as Array[int]
		_incoming[junction_id] = [] as Array[int]
		_next_node_id += 1

	var original_edge = _edges.get(existing_edge_id)
	var original_wire_type: int = 0
	if original_edge != null and original_edge.has_method("get_wire_type"):
		original_wire_type = int(original_edge.get_wire_type())
	var resolved_branch_type: int = branch_wire_type if branch_wire_type >= 0 else 0

	# existing_edge_id is updated in place (upstream); continuation keeps original wire type.
	_update_edge_in_place(existing_edge_id, from_node_id, junction_id, path_a)
	_commit_edge(continuation_edge_id, junction_id, to_node_id, path_b, original_wire_type)
	_commit_edge(
		branch_edge_id,
		new_from_id,
		new_to_id,
		_duplicate_path(new_edge_path),
		resolved_branch_type,
	)

	_suppress_topology_revision_bump = false
	_bump_topology_revision()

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


func _validate_split_and_add_cycle(
	direction: SplitDirection,
	create_junction: bool,
	junction_id: int,
	from_node_id: int,
	to_node_id: int,
	external_node_id: int,
) -> GraphOpResult:
	if create_junction:
		if direction == SplitDirection.BRANCH_OUT and is_reachable(external_node_id, from_node_id):
			return GraphOpResult.failure(
				GraphOpResult.Code.CYCLE_DETECTED,
				"Branch would create a directed cycle.",
			)
		if direction == SplitDirection.MERGE_IN and is_reachable(to_node_id, external_node_id):
			return GraphOpResult.failure(
				GraphOpResult.Code.CYCLE_DETECTED,
				"Merge would create a directed cycle.",
			)
		return GraphOpResult.success()

	if direction == SplitDirection.BRANCH_OUT:
		return get_cycle_if_edge_added(junction_id, external_node_id)
	return get_cycle_if_edge_added(external_node_id, junction_id)


func _plan_edge_split(edge_id: int, cell: Vector3i) -> Dictionary:
	if not _edges.has(edge_id):
		return {
			"ok": false,
			"result": GraphOpResult.failure(
				GraphOpResult.Code.EDGE_NOT_FOUND,
				"Edge %d was not found." % edge_id,
			),
		}

	var edge = _edges[edge_id]
	var path: Array[Vector3i] = edge.get_grid_path()
	var split_index: int = _find_path_index(path, cell)
	if split_index == NOT_FOUND_ID:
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

	var junction_id := NOT_FOUND_ID
	var create_junction := false
	if _cell_to_node.has(cell):
		var existing_node = _nodes[_cell_to_node[cell]]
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
		junction_id = _next_node_id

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
	var continuation_edge_id: int = _next_edge_id
	var branch_edge_id: int = _next_edge_id + 1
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
	for node_id in _nodes.keys():
		var node = _nodes[node_id]
		if _cell_to_node.get(node.get_anchor_cell()) != node_id:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Cell-to-node index mismatch for node %d." % node_id,
			)

	for node_id in _nodes.keys():
		var node = _nodes[node_id]
		if not GraphNodeKind.allows_incoming(node.get_kind()) and get_incoming_edge_ids(node_id).size() > 0:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Generator %d has incoming edges." % node_id,
			)
		if not GraphNodeKind.allows_outgoing(node.get_kind()) and get_outgoing_edge_ids(node_id).size() > 0:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Sink %d has outgoing edges." % node_id,
			)

	for edge_id in _edges.keys():
		var edge = _edges[edge_id]
		var path: Array[Vector3i] = edge.get_grid_path()
		var path_check := _validate_path(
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
		if duplicate_check != NOT_FOUND_ID:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Duplicate edge detected for edge %d." % edge_id,
			)

		if _outgoing[edge.get_from_node_id()].has(edge_id) == false:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Outgoing index missing edge %d." % edge_id,
			)
		if _incoming[edge.get_to_node_id()].has(edge_id) == false:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Incoming index missing edge %d." % edge_id,
			)

	for cell in _interior_cells.keys():
		var owner_edge_id: int = _interior_cells[cell]
		var owner_edge = _edges.get(owner_edge_id)
		if owner_edge == null:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Interior cell maps to missing edge %d." % owner_edge_id,
			)
		if not _is_interior_path_cell(owner_edge.get_grid_path(), cell):
			return GraphOpResult.failure(
				GraphOpResult.Code.INVARIANT_VIOLATION,
				"Interior index contains non-interior cell %s." % str(cell),
			)

	for edge_id in _edges.keys():
		var edge = _edges[edge_id]
		for cell in edge.get_grid_path():
			if _is_interior_path_cell(edge.get_grid_path(), cell):
				if _interior_cells.get(cell, NOT_FOUND_ID) != edge_id:
					return GraphOpResult.failure(
						GraphOpResult.Code.INVARIANT_VIOLATION,
						"Interior cell %s is not indexed to edge %d." % [str(cell), edge_id],
					)

	if not _is_dag():
		return GraphOpResult.failure(
			GraphOpResult.Code.INVARIANT_VIOLATION,
			"Graph contains a directed cycle.",
		)

	return GraphOpResult.success(GraphOpResult.Code.OK, "All invariants hold.")


func _validate_edge_add(
	from_node_id: int,
	to_node_id: int,
	grid_path: Array[Vector3i],
	ignore_edge_id: int = NOT_FOUND_ID,
	allow_pending_to_junction: bool = false,
	pending_to_cell: Vector3i = Vector3i.ZERO,
	allow_pending_from_junction: bool = false,
	pending_from_cell: Vector3i = Vector3i.ZERO,
) -> RefCounted:
	var from_exists := _nodes.has(from_node_id)
	var to_exists := _nodes.has(to_node_id)

	if not from_exists and not (allow_pending_from_junction and from_node_id == _next_node_id):
		return GraphOpResult.failure(
			GraphOpResult.Code.NODE_NOT_FOUND,
			"From-node %d was not found." % from_node_id,
		)
	if not to_exists and not (allow_pending_to_junction and to_node_id == _next_node_id):
		return GraphOpResult.failure(
			GraphOpResult.Code.NODE_NOT_FOUND,
			"To-node %d was not found." % to_node_id,
		)

	if from_node_id == to_node_id:
		return GraphOpResult.failure(
			GraphOpResult.Code.CYCLE_DETECTED,
			"Self-loops are not allowed.",
		)

	var from_node = _nodes.get(from_node_id)
	if from_node != null and not GraphNodeKind.allows_outgoing(from_node.get_kind()):
		return GraphOpResult.failure(
			GraphOpResult.Code.PORT_VIOLATION,
			"Node %d cannot have outgoing edges." % from_node_id,
		)

	var to_node = _nodes.get(to_node_id)
	if to_node != null and not GraphNodeKind.allows_incoming(to_node.get_kind()):
		return GraphOpResult.failure(
			GraphOpResult.Code.PORT_VIOLATION,
			"Node %d cannot have incoming edges." % to_node_id,
		)

	if allow_pending_to_junction and to_node == null:
		if _cell_to_node.has(pending_to_cell):
			return GraphOpResult.failure(
				GraphOpResult.Code.DUPLICATE_NODE_CELL,
				"Split cell already has infrastructure.",
			)

	if allow_pending_from_junction and from_node == null:
		if _cell_to_node.has(pending_from_cell):
			return GraphOpResult.failure(
				GraphOpResult.Code.DUPLICATE_NODE_CELL,
				"Split cell already has infrastructure.",
			)

	var path := _duplicate_path(grid_path)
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

	var duplicate_id := _find_duplicate_edge(from_node_id, to_node_id, path, ignore_edge_id)
	if duplicate_id != NOT_FOUND_ID:
		return GraphOpResult.failure(
			GraphOpResult.Code.DUPLICATE_EDGE,
			"An identical edge already exists.",
		)

	var conflict := _validate_interior_conflicts(path, ignore_edge_id)
	if not conflict.ok:
		return conflict

	if ignore_edge_id == NOT_FOUND_ID and would_create_cycle(from_node_id, to_node_id):
		var cycle_result = get_cycle_if_edge_added(from_node_id, to_node_id)
		if cycle_result == null:
			return GraphOpResult.failure(
				GraphOpResult.Code.CYCLE_DETECTED,
				"Adding the edge would create a directed cycle.",
			)
		return cycle_result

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
	if _nodes.has(from_node_id):
		from_anchor = _nodes[from_node_id].get_anchor_cell()
	elif allow_pending_from_junction:
		from_anchor = pending_from_cell
	else:
		return GraphOpResult.failure(
			GraphOpResult.Code.NODE_NOT_FOUND,
			"From-node %d was not found." % from_node_id,
		)

	var to_anchor: Vector3i
	if _nodes.has(to_node_id):
		to_anchor = _nodes[to_node_id].get_anchor_cell()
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
		)
	if path[path.size() - 1] != to_anchor:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Path must end at the to-node anchor cell.",
		)

	var layer_z := path[0].z
	for i in range(1, path.size()):
		if path[i].z != layer_z:
			return GraphOpResult.failure(
				GraphOpResult.Code.INVALID_PATH,
				"All path cells must share the same layer.",
			)
		if not _are_adjacent(path[i - 1], path[i]):
			return GraphOpResult.failure(
				GraphOpResult.Code.INVALID_PATH,
				"Path contains non-adjacent cells.",
			)

	for i in range(1, path.size() - 1):
		if _cell_to_node.has(path[i]):
			var occupant_id: int = _cell_to_node[path[i]]
			var is_pending_endpoint := (
				(allow_pending_to_junction and path[i] == pending_to_cell and occupant_id == to_node_id)
				or (allow_pending_from_junction and path[i] == pending_from_cell and occupant_id == from_node_id)
			)
			if not is_pending_endpoint:
				return GraphOpResult.failure(
					GraphOpResult.Code.INVALID_PATH,
					"Path cannot pass through infrastructure at cell %s." % str(path[i]),
				)

	return GraphOpResult.success()


func _validate_interior_conflicts(
	path: Array[Vector3i],
	ignore_edge_id: int,
) -> RefCounted:
	for i in range(1, path.size() - 1):
		var cell := path[i]
		if not _interior_cells.has(cell):
			continue
		var owner_edge_id: int = _interior_cells[cell]
		if owner_edge_id == ignore_edge_id:
			continue
		return GraphOpResult.failure(
			GraphOpResult.Code.PATH_CELL_CONFLICT,
			"Interior cell %s is already used by edge %d." % [str(cell), owner_edge_id],
		)
	return GraphOpResult.success()


func _update_edge_in_place(
	edge_id: int,
	from_node_id: int,
	to_node_id: int,
	path: Array[Vector3i],
) -> void:
	if not _edges.has(edge_id):
		return
	var edge = _edges[edge_id]
	var old_from: int = edge.get_from_node_id()
	var old_to: int = edge.get_to_node_id()
	_unindex_edge_cells(edge)
	if old_from != from_node_id:
		if _outgoing.has(old_from):
			_outgoing[old_from].erase(edge_id)
		if not _outgoing.has(from_node_id):
			_outgoing[from_node_id] = [] as Array[int]
		_outgoing[from_node_id].append(edge_id)
	if old_to != to_node_id:
		if _incoming.has(old_to):
			_incoming[old_to].erase(edge_id)
		if not _incoming.has(to_node_id):
			_incoming[to_node_id] = [] as Array[int]
		_incoming[to_node_id].append(edge_id)
	edge.rebind(from_node_id, to_node_id, _duplicate_path(path))
	_index_edge_cells(edge)


func _commit_edge(
	edge_id: int,
	from_node_id: int,
	to_node_id: int,
	path: Array[Vector3i],
	wire_type: int = 0,
) -> void:
	if not _outgoing.has(from_node_id):
		_outgoing[from_node_id] = [] as Array[int]
	if not _incoming.has(to_node_id):
		_incoming[to_node_id] = [] as Array[int]

	var edge = GridGraphEdge.new(edge_id, from_node_id, to_node_id, path, wire_type)
	_edges[edge_id] = edge
	_outgoing[from_node_id].append(edge_id)
	_incoming[to_node_id].append(edge_id)
	_index_edge_cells(edge)
	_bump_topology_revision()


func _remove_edge_internal(edge_id: int) -> RefCounted:
	if not _edges.has(edge_id):
		return GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"Edge %d was not found." % edge_id,
		)

	var edge = _edges[edge_id]
	_unindex_edge_cells(edge)
	_outgoing[edge.get_from_node_id()].erase(edge_id)
	_incoming[edge.get_to_node_id()].erase(edge_id)
	_edges.erase(edge_id)
	_bump_topology_revision()
	return GraphOpResult.success()


func _index_edge_cells(edge) -> void:
	var path: Array[Vector3i] = edge.get_grid_path()
	for i in range(1, path.size() - 1):
		_interior_cells[path[i]] = edge.get_id()


func _unindex_edge_cells(edge) -> void:
	var path: Array[Vector3i] = edge.get_grid_path()
	for i in range(1, path.size() - 1):
		var cell := path[i]
		if _interior_cells.get(cell, NOT_FOUND_ID) == edge.get_id():
			_interior_cells.erase(cell)


func _find_duplicate_edge(
	from_node_id: int,
	to_node_id: int,
	path: Array[Vector3i],
	ignore_edge_id: int = NOT_FOUND_ID,
) -> int:
	for edge_id in _edges.keys():
		if edge_id == ignore_edge_id:
			continue
		var edge = _edges[edge_id]
		if edge.get_from_node_id() != from_node_id:
			continue
		if edge.get_to_node_id() != to_node_id:
			continue
		if _paths_equal(edge.get_grid_path(), path):
			return edge_id
	return NOT_FOUND_ID


func _find_edge_id(from_node_id: int, to_node_id: int) -> int:
	for edge_id in get_outgoing_edge_ids(from_node_id):
		var edge = _edges[edge_id]
		if edge.get_to_node_id() == to_node_id:
			return edge_id
	return NOT_FOUND_ID


func _is_dag() -> bool:
	var indegree: Dictionary = {}
	for node_id in _nodes.keys():
		indegree[node_id] = 0

	for edge_id in _edges.keys():
		var edge = _edges[edge_id]
		indegree[edge.get_to_node_id()] = indegree.get(edge.get_to_node_id(), 0) + 1

	var queue: Array[int] = []
	for node_id in indegree.keys():
		if indegree[node_id] == 0:
			queue.append(node_id)

	var visited_count := 0
	while queue.size() > 0:
		var node_id: int = queue.pop_front()
		visited_count += 1
		for next_id in get_outgoing_node_ids(node_id):
			indegree[next_id] -= 1
			if indegree[next_id] == 0:
				queue.append(next_id)

	return visited_count == _nodes.size()


func _reconstruct_node_path(
	parents: Dictionary,
	from_node_id: int,
	to_node_id: int,
) -> Array[int]:
	var path: Array[int] = [to_node_id]
	var current_id: int = to_node_id
	while current_id != from_node_id:
		current_id = parents[current_id]
		if current_id == NOT_FOUND_ID:
			var empty: Array[int] = []
			return empty
		path.append(current_id)
	path.reverse()
	return path


func _duplicate_path(path: Array[Vector3i]) -> Array[Vector3i]:
	var copy: Array[Vector3i] = []
	for cell in path:
		copy.append(cell)
	return copy


func _paths_equal(a: Array[Vector3i], b: Array[Vector3i]) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if a[i] != b[i]:
			return false
	return true


func _path_contains_cell(path: Array[Vector3i], cell: Vector3i) -> bool:
	for path_cell in path:
		if path_cell == cell:
			return true
	return false


func _find_path_index(path: Array[Vector3i], cell: Vector3i) -> int:
	for i in range(path.size()):
		if path[i] == cell:
			return i
	return NOT_FOUND_ID


func _is_interior_path_cell(path: Array[Vector3i], cell: Vector3i) -> bool:
	var index := _find_path_index(path, cell)
	return index > 0 and index < path.size() - 1


func _are_adjacent(a: Vector3i, b: Vector3i) -> bool:
	if a.z != b.z:
		return false
	var dx: int = absi(a.x - b.x)
	var dy: int = absi(a.y - b.y)
	if dx == 0 and dy == 0:
		return false
	return dx <= 1 and dy <= 1


func _bump_topology_revision() -> void:
	if _suppress_topology_revision_bump:
		return
	_topology_revision += 1
