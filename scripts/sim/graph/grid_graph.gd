extends RefCounted
## Authoritative logical grid: nodes, edges, adjacency, and topology revision.
## Does not own scene visuals; GridGraphBinding maps edges to Wire nodes.
class_name GridGraph

const GraphNodeKind = preload("graph_node_kind.gd")
const GraphOpResult = preload("graph_op_result.gd")
const GridGraphNode = preload("grid_graph_node.gd")
const GridGraphEdge = preload("grid_graph_edge.gd")
const GridGraphMutations = preload("grid_graph_mutations.gd")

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

var _mutations: GridGraphMutations


func _init() -> void:
	_mutations = GridGraphMutations.new(self)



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


func get_next_node_id() -> int:
	return _next_node_id


func get_next_edge_id() -> int:
	return _next_edge_id


func get_all_node_ids() -> Array[int]:
	var ids: Array[int] = []
	for node_id in _nodes.keys():
		ids.append(node_id)
	return ids


func validate_add_edge(
	from_node_id: int,
	to_node_id: int,
	grid_path: Array[Vector3i],
	ignore_edge_id: int = NOT_FOUND_ID,
	wire_type: int = 0,
) -> RefCounted:
	return _mutations.validate_add_edge(
		from_node_id,
		to_node_id,
		grid_path,
		ignore_edge_id,
		false,
		Vector3i.ZERO,
		false,
		Vector3i.ZERO,
		wire_type,
	)




func add_edge(
	from_node_id: int,
	to_node_id: int,
	grid_path: Array[Vector3i],
	wire_type: int = 0,
) -> RefCounted:
	var validation := _mutations.validate_add_edge(
		from_node_id,
		to_node_id,
		grid_path,
		NOT_FOUND_ID,
		false,
		Vector3i.ZERO,
		false,
		Vector3i.ZERO,
		wire_type,
	)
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
	clear_stale_interior_cells()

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


func are_in_same_weak_component(node_a: int, node_b: int) -> bool:
	if node_a == node_b:
		return true
	if not _nodes.has(node_a) or not _nodes.has(node_b):
		return false
	var visited: Dictionary = {}
	var queue: Array[int] = [node_a]
	visited[node_a] = true
	while queue.size() > 0:
		var current_id: int = queue.pop_front()
		if current_id == node_b:
			return true
		for next_id in get_outgoing_node_ids(current_id):
			if not visited.has(next_id):
				visited[next_id] = true
				queue.append(next_id)
		for prev_id in get_incoming_node_ids(current_id):
			if not visited.has(prev_id):
				visited[prev_id] = true
				queue.append(prev_id)
	return false


func find_directed_reverse_path(from_node_id: int, to_node_id: int) -> Array[int]:
	## Returns directed node path from `from_node_id` to `to_node_id` using outgoing edges only.
	return find_path_node_ids(from_node_id, to_node_id)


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


func collect_power_line_connection_edge_ids(edge_id: int) -> Array[int]:
	var result: Array[int] = []
	var selected = get_edge(edge_id)
	if selected == null:
		return result
	if selected.get_wire_type() != GridGraphEdge.WireType.POWER_LINE:
		result.append(edge_id)
		return result
	var connection_id: int = int(selected.get_connection_id())
	for candidate_id_variant in get_all_edge_ids():
		var candidate_id: int = int(candidate_id_variant)
		var candidate = get_edge(candidate_id)
		if candidate == null:
			continue
		if candidate.get_wire_type() != GridGraphEdge.WireType.POWER_LINE:
			continue
		if int(candidate.get_connection_id()) != connection_id:
			continue
		result.append(candidate_id)
	return result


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
		# Power-line connections are only removed when explicitly selected.
		# Orphan cleanup may still walk through remaining power lines when
		# deciding which ordinary wires became invalid.
		if edge.get_wire_type() == GridGraphEdge.WireType.POWER_LINE:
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


func validate_add_power_line_edge(
	from_node_id: int,
	to_node_id: int,
	grid_path: Array[Vector3i],
	create_start_tower: bool,
	start_cell: Vector3i,
	create_end_tower: bool,
	end_cell: Vector3i,
) -> RefCounted:
	return _mutations.validate_add_power_line_edge(
		from_node_id,
		to_node_id,
		grid_path,
		create_start_tower,
		start_cell,
		create_end_tower,
		end_cell,
	)


func get_cycle_if_edge_added(from_node_id: int, to_node_id: int) -> RefCounted:
	return _mutations.get_cycle_if_edge_added(from_node_id, to_node_id)


func build_committed_directed_segment_set() -> Dictionary:
	return _mutations.build_committed_directed_segment_set()


func path_has_reverse_wire_overlap(path: Array[Vector3i]) -> bool:
	return _mutations.path_has_reverse_wire_overlap(path)


func split_edge_at_cell(edge_id: int, cell: Vector3i) -> RefCounted:
	return _mutations.split_edge_at_cell(edge_id, cell)


func validate_split_edge_preserving_id(edge_id: int, cell: Vector3i) -> GraphOpResult:
	return _mutations.validate_split_edge_preserving_id(edge_id, cell)


func split_edge_preserving_id(edge_id: int, cell: Vector3i) -> GraphOpResult:
	return _mutations.split_edge_preserving_id(edge_id, cell)


func validate_split_and_add_edge(
	existing_edge_id: int,
	split_cell: Vector3i,
	direction: SplitDirection,
	external_node_id: int,
	new_edge_path: Array[Vector3i],
	branch_wire_type: int = -1,
) -> GraphOpResult:
	return _mutations.validate_split_and_add_edge(
		existing_edge_id,
		split_cell,
		direction,
		external_node_id,
		new_edge_path,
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
	return _mutations.split_and_add_edge(
		existing_edge_id,
		split_cell,
		direction,
		external_node_id,
		new_edge_path,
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
	return _mutations.validate_connect_wire_interiors(
		start_edge_id,
		start_cell,
		end_edge_id,
		end_cell,
		connecting_path,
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
	return _mutations.connect_wire_interiors(
		start_edge_id,
		start_cell,
		end_edge_id,
		end_cell,
		connecting_path,
		branch_wire_type,
	)


func validate_invariants() -> RefCounted:
	return _mutations.validate_invariants()


func would_create_cycle(from_node_id: int, to_node_id: int) -> bool:
	if from_node_id == to_node_id:
		return true
	if not _nodes.has(from_node_id) or not _nodes.has(to_node_id):
		return false
	return is_reachable(to_node_id, from_node_id)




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


func clear_stale_interior_cells() -> void:
	var stale: Array[Vector3i] = []
	for cell in _interior_cells.keys():
		var owner_edge_id: int = int(_interior_cells[cell])
		if not _edges.has(owner_edge_id):
			stale.append(cell)
			continue
		var owner_edge = _edges[owner_edge_id]
		if owner_edge == null or not _is_interior_path_cell(owner_edge.get_grid_path(), cell):
			stale.append(cell)
	for cell in stale:
		_interior_cells.erase(cell)


func clear_interior_cell_if_unowned(cell: Vector3i) -> void:
	if not _interior_cells.has(cell):
		return
	var owner_edge_id: int = int(_interior_cells[cell])
	if not _edges.has(owner_edge_id):
		_interior_cells.erase(cell)
		return
	var owner_edge = _edges[owner_edge_id]
	if owner_edge == null or not _is_interior_path_cell(owner_edge.get_grid_path(), cell):
		_interior_cells.erase(cell)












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
	connection_id: int = -1,
) -> void:
	if not _outgoing.has(from_node_id):
		_outgoing[from_node_id] = [] as Array[int]
	if not _incoming.has(to_node_id):
		_incoming[to_node_id] = [] as Array[int]

	var edge = GridGraphEdge.new(edge_id, from_node_id, to_node_id, path, wire_type)
	if wire_type == GridGraphEdge.WireType.POWER_LINE:
		edge.set_connection_id(connection_id if connection_id > 0 else edge_id)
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
	clear_stale_interior_cells()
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


func restore_from_snapshot(data: Dictionary) -> void:
	clear()
	_suppress_topology_revision_bump = true
	for node_data in data.get("nodes", []):
		if typeof(node_data) != TYPE_DICTIONARY:
			continue
		var cell_raw = node_data.get("cell", [0, 0, 0])
		var cell := Vector3i.ZERO
		if cell_raw is Array and cell_raw.size() >= 2:
			cell = Vector3i(
				int(cell_raw[0]),
				int(cell_raw[1]),
				int(cell_raw[2]) if cell_raw.size() > 2 else 0,
			)
		_restore_node(
			int(node_data.get("id", -1)),
			int(node_data.get("kind", GraphNodeKind.Kind.JUNCTION)),
			cell,
		)
	for edge_data in data.get("edges", []):
		if typeof(edge_data) != TYPE_DICTIONARY:
			continue
		var path: Array[Vector3i] = []
		for cell_raw in edge_data.get("path", []):
			if cell_raw is Array and cell_raw.size() >= 2:
				path.append(Vector3i(
					int(cell_raw[0]),
					int(cell_raw[1]),
					int(cell_raw[2]) if cell_raw.size() > 2 else 0,
				))
		var edge_id: int = int(edge_data.get("id", -1))
		if edge_id <= 0 or path.is_empty():
			continue
		_commit_edge(
			edge_id,
			int(edge_data.get("from", -1)),
			int(edge_data.get("to", -1)),
			path,
			int(edge_data.get("wire_type", 0)),
			int(edge_data.get("connection_id", -1)),
		)
	_next_node_id = maxi(1, int(data.get("next_node_id", _next_node_id)))
	_next_edge_id = maxi(1, int(data.get("next_edge_id", _next_edge_id)))
	_suppress_topology_revision_bump = false
	_topology_revision = maxi(0, int(data.get("topology_revision", _topology_revision)))


func _restore_node(node_id: int, kind: GraphNodeKind.Kind, anchor_cell: Vector3i) -> void:
	if node_id <= 0 or _nodes.has(node_id) or _cell_to_node.has(anchor_cell):
		return
	var node := GridGraphNode.new(node_id, kind, anchor_cell)
	_nodes[node_id] = node
	_cell_to_node[anchor_cell] = node_id
	_outgoing[node_id] = [] as Array[int]
	_incoming[node_id] = [] as Array[int]
