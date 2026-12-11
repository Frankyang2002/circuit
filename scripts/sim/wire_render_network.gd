extends RefCounted
class_name WireRenderNetwork

## Derived undirected wire graph for rendering.
## Logical GridGraph edges stay authoritative for gameplay; this merges shared
## grid segments so overlapping routes draw as one continuous network.
##
## Canonical wire node = grid cell centre (GridManager.grid_to_world).

const GridGraphEdge = preload("graph/grid_graph_edge.gd")

## undirected_key -> { "a": Vector3i, "b": Vector3i, "edge_ids": Array[int] }
var edges: Dictionary = {}
## cell_key -> { "cell": Vector3i, "neighbors": Array[Vector3i], "edge_ids": Array[int], "degree": int }
var nodes: Dictionary = {}
var invalid_step_count: int = 0


static func undirected_edge_key(a: Vector3i, b: Vector3i) -> String:
	var first := a
	var second := b
	if _cell_less(b, a):
		first = b
		second = a
	return "%d,%d,%d|%d,%d,%d" % [first.x, first.y, first.z, second.x, second.y, second.z]


static func cell_key(cell: Vector3i) -> String:
	return "%d,%d,%d" % [cell.x, cell.y, cell.z]


static func _cell_less(a: Vector3i, b: Vector3i) -> bool:
	if a.x != b.x:
		return a.x < b.x
	if a.y != b.y:
		return a.y < b.y
	return a.z < b.z


static func is_orthogonal_adjacent(a: Vector3i, b: Vector3i) -> bool:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	var dz := absi(a.z - b.z)
	return dz == 0 and (dx + dy) == 1


## Remove consecutive duplicates; preserve order. Does not trim endpoints.
static func normalize_path(path: Array[Vector3i]) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for cell in path:
		if out.is_empty() or out[out.size() - 1] != cell:
			out.append(cell)
	return out


static func build_from_graph(graph) -> WireRenderNetwork:
	var network := WireRenderNetwork.new()
	if graph == null or not graph.has_method("get_all_edge_ids"):
		return network
	for edge_id_variant in graph.get_all_edge_ids():
		var edge_id: int = int(edge_id_variant)
		var edge = graph.get_edge(edge_id)
		if edge == null:
			continue
		if edge.has_method("get_wire_type") and edge.get_wire_type() == GridGraphEdge.WireType.POWER_LINE:
			continue
		network.add_path(edge.get_grid_path(), edge_id)
	return network


static func build_from_paths(paths: Array) -> WireRenderNetwork:
	var network := WireRenderNetwork.new()
	for path_index in range(paths.size()):
		var path: Array[Vector3i] = paths[path_index]
		network.add_path(path, path_index)
	return network


func add_path(raw_path: Array[Vector3i], edge_id: int) -> void:
	var path := normalize_path(raw_path)
	if path.size() < 2:
		return
	for i in range(path.size() - 1):
		var a: Vector3i = path[i]
		var b: Vector3i = path[i + 1]
		if not is_orthogonal_adjacent(a, b):
			invalid_step_count += 1
			push_warning(
				"WireRenderNetwork: invalid non-orthogonal step %s -> %s (edge %d)"
				% [str(a), str(b), edge_id]
			)
			continue
		_add_edge(a, b, edge_id)
		_add_neighbour(a, b, edge_id)
		_add_neighbour(b, a, edge_id)


func _add_edge(a: Vector3i, b: Vector3i, edge_id: int) -> void:
	var key := undirected_edge_key(a, b)
	if not edges.has(key):
		var first := a
		var second := b
		if _cell_less(b, a):
			first = b
			second = a
		edges[key] = {
			"a": first,
			"b": second,
			"edge_ids": [] as Array[int],
		}
	var edge_ids: Array = edges[key]["edge_ids"]
	if edge_id not in edge_ids:
		edge_ids.append(edge_id)


func _add_neighbour(cell: Vector3i, neighbor: Vector3i, edge_id: int) -> void:
	var key := cell_key(cell)
	if not nodes.has(key):
		nodes[key] = {
			"cell": cell,
			"neighbors": [] as Array[Vector3i],
			"edge_ids": [] as Array[int],
		}
	var entry: Dictionary = nodes[key]
	var neighbors: Array = entry["neighbors"]
	if neighbor not in neighbors:
		neighbors.append(neighbor)
	var edge_ids: Array = entry["edge_ids"]
	if edge_id not in edge_ids:
		edge_ids.append(edge_id)


func has_cell(cell: Vector3i) -> bool:
	return nodes.has(cell_key(cell))


func get_neighbors(cell: Vector3i) -> Array[Vector3i]:
	var entry = nodes.get(cell_key(cell))
	var result: Array[Vector3i] = []
	if entry == null:
		return result
	for neighbor in entry["neighbors"]:
		result.append(neighbor)
	return result


func get_degree(cell: Vector3i) -> int:
	return get_neighbors(cell).size()


func get_unique_segments() -> Array:
	var segments: Array = []
	for key in edges.keys():
		var entry: Dictionary = edges[key]
		segments.append({
			"a": entry["a"],
			"b": entry["b"],
			"edge_ids": (entry["edge_ids"] as Array).duplicate(),
		})
	return segments


func get_all_nodes() -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	for key in nodes.keys():
		cells.append(nodes[key]["cell"])
	return cells


func get_wire_cells() -> Array[Vector3i]:
	return get_all_nodes()


func is_corner_or_junction(cell: Vector3i) -> bool:
	var neighbors := get_neighbors(cell)
	if neighbors.size() >= 3:
		return true
	if neighbors.size() != 2:
		return false
	var d0: Vector3i = neighbors[0] - cell
	var d1: Vector3i = neighbors[1] - cell
	return not (d0.x == -d1.x and d0.y == -d1.y and d0.z == -d1.z)


func is_endpoint(cell: Vector3i) -> bool:
	return get_degree(cell) == 1


func segment_count() -> int:
	return edges.size()


func node_count() -> int:
	return nodes.size()
