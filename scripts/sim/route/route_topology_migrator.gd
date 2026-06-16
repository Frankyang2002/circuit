extends RefCounted
## Builds CommittedRoute replacements when an edge splits.
## original_edge_id stays on the upstream segment; routes migrate atomically via LevelSimulation.
class_name RouteTopologyMigrator

const CommittedRoute = preload("committed_route.gd")
const RouteStep = preload("route_step.gd")
const EdgeSplitMigration = preload("../topology/edge_split_migration.gd")
const GraphNodeKind = preload("../graph/graph_node_kind.gd")
const PathInterpolator = preload("../packet/path_interpolator.gd")

const NOT_FOUND_ID: int = -1


static func build_split_replacements(
	graph,
	routes: Dictionary,
	split: EdgeSplitMigration,
	preview: bool = false,
) -> Dictionary:
	var replacements: Dictionary = {}
	if split == null:
		return replacements

	for route_id_key in routes.keys():
		var route_id: int = int(route_id_key)
		var route: CommittedRoute = routes[route_id]
		if route == null:
			continue
		if not route.depends_on_edge(split.original_edge_id):
			continue
		var replacement: CommittedRoute = replacement_for_edge_split(graph, route, split)
		if replacement == null:
			return {}
		if preview:
			if not _validate_replacement_preview(replacement, split):
				return {}
		elif not _validate_replacement(graph, replacement):
			return {}
		replacements[route_id] = replacement
	return replacements


static func replacement_for_edge_split(
	graph,
	route: CommittedRoute,
	split: EdgeSplitMigration,
) -> CommittedRoute:
	if route == null or split == null:
		return null

	var edge_ids: Array[int] = route.get_edge_ids()
	var node_ids: Array[int] = route.get_node_ids()
	var steps: Array = route.get_steps()
	var split_index: int = edge_ids.find(split.original_edge_id)
	if split_index < 0:
		return route

	if split_index + 1 >= node_ids.size():
		return null
	if node_ids[split_index] != split.original_from_node_id:
		return null
	if node_ids[split_index + 1] != split.original_to_node_id:
		return null

	var new_node_ids: Array[int] = node_ids.duplicate()
	new_node_ids.insert(split_index + 1, split.junction_node_id)

	var new_edge_ids: Array[int] = edge_ids.duplicate()
	new_edge_ids.insert(split_index + 1, split.continuation_edge_id)

	var new_steps: Array = []
	for step in steps:
		if step is RouteStep:
			new_steps.append(step.duplicate_step())
	if split_index < new_steps.size():
		var split_step: RouteStep = new_steps[split_index] as RouteStep
		if split_step != null:
			var junction_step := RouteStep.new(
				split.junction_node_id,
				split.original_edge_id,
				split_step.get_energy_tier(),
			)
			new_steps.insert(split_index + 1, junction_step)
			if split_index + 2 < new_steps.size():
				var continuation_step: RouteStep = new_steps[split_index + 2] as RouteStep
				if continuation_step != null:
					continuation_step.set_incoming_edge_id(split.continuation_edge_id)

	var replacement := CommittedRoute.new(
		route.get_route_id(),
		route.get_request_id(),
		route.get_generator_node_id(),
		route.get_sink_node_id(),
		new_node_ids,
		new_edge_ids,
		new_steps,
		route.get_estimated_cost(),
	)
	return replacement


static func _validate_replacement_preview(route: CommittedRoute, split: EdgeSplitMigration) -> bool:
	if route == null or split == null:
		return false
	var node_ids: Array[int] = route.get_node_ids()
	var edge_ids: Array[int] = route.get_edge_ids()
	if edge_ids.size() != node_ids.size() - 1:
		return false
	var split_index: int = edge_ids.find(split.original_edge_id)
	if split_index < 0:
		return true
	if split_index + 2 >= node_ids.size():
		return false
	if node_ids[split_index] != split.original_from_node_id:
		return false
	if node_ids[split_index + 1] != split.junction_node_id:
		return false
	if node_ids[split_index + 2] != split.original_to_node_id:
		return false
	if edge_ids[split_index] != split.original_edge_id:
		return false
	if edge_ids[split_index + 1] != split.continuation_edge_id:
		return false
	if not paths_reproduce_original(split):
		return false
	return true


static func paths_reproduce_original(split: EdgeSplitMigration) -> bool:
	if split.upstream_path.is_empty() or split.continuation_path.is_empty():
		return false
	if split.upstream_path[0] != split.original_path[0]:
		return false
	if split.continuation_path[-1] != split.original_path[-1]:
		return false
	if split.upstream_path[-1] != split.continuation_path[0]:
		return false
	var combined: Array[Vector3i] = split.upstream_path.duplicate()
	for i in range(1, split.continuation_path.size()):
		combined.append(split.continuation_path[i])
	if combined.size() != split.original_path.size():
		return false
	for i in range(split.original_path.size()):
		if combined[i] != split.original_path[i]:
			return false
	return true


static func _validate_replacement(graph, route: CommittedRoute) -> bool:
	if graph == null or route == null:
		return false
	var node_ids: Array[int] = route.get_node_ids()
	var edge_ids: Array[int] = route.get_edge_ids()
	if edge_ids.size() != node_ids.size() - 1:
		return false
	for i in range(edge_ids.size()):
		var edge = graph.get_edge(edge_ids[i])
		if edge == null:
			return false
		if edge.get_from_node_id() != node_ids[i] or edge.get_to_node_id() != node_ids[i + 1]:
			return false
		if not PathInterpolator.validate_path(edge.get_grid_path()):
			return false
	return true
