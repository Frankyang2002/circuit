extends RefCounted
class_name PlacementSnap

const DEFAULT_THRESHOLD_PX := 26.0


static func resolve_endpoint(
	mouse_world: Vector2,
	graph,
	grid_to_world: Callable,
	world_to_grid: Callable,
	threshold_px: float = DEFAULT_THRESHOLD_PX,
) -> Dictionary:
	var default_cell: Vector3i = world_to_grid.call(mouse_world)
	var best_node_cell: Vector3i = Vector3i(999999, 999999, 999999)
	var best_interior_cell: Vector3i = Vector3i(999999, 999999, 999999)
	var best_node_dist := threshold_px + 1.0
	var best_interior_dist := threshold_px + 1.0

	for node_id in graph.get_all_node_ids():
		var node = graph.get_node(node_id)
		if node == null:
			continue
		var cell: Vector3i = node.get_anchor_cell()
		var dist := mouse_world.distance_to(grid_to_world.call(cell))
		if dist <= threshold_px and dist < best_node_dist:
			best_node_dist = dist
			best_node_cell = cell

	for edge_id in graph.get_all_edge_ids():
		var edge = graph.get_edge(edge_id)
		if edge == null:
			continue
		var path: Array[Vector3i] = edge.get_grid_path()
		for i in range(1, path.size() - 1):
			var cell: Vector3i = path[i]
			var dist := mouse_world.distance_to(grid_to_world.call(cell))
			if dist <= threshold_px and dist < best_interior_dist:
				best_interior_dist = dist
				best_interior_cell = cell

	if best_node_cell != Vector3i(999999, 999999, 999999):
		return {
			"cell": best_node_cell,
			"snapped": true,
			"kind": "node",
		}
	if best_interior_cell != Vector3i(999999, 999999, 999999):
		return {
			"cell": best_interior_cell,
			"snapped": true,
			"kind": "interior",
		}
	return {
		"cell": default_cell,
		"snapped": false,
		"kind": "grid",
	}


static func dominant_cardinal_step(from_world: Vector2, to_world: Vector2) -> Vector2i:
	var delta := to_world - from_world
	if absf(delta.x) >= absf(delta.y):
		if absf(delta.x) < 0.001:
			return Vector2i.ZERO
		return Vector2i(int(sign(delta.x)), 0)
	if absf(delta.y) < 0.001:
		return Vector2i.ZERO
	return Vector2i(0, int(sign(delta.y)))
