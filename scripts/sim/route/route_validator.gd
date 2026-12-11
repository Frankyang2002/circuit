extends RefCounted
class_name RouteValidator

const GraphNodeKind = preload("../graph/graph_node_kind.gd")
const DemandRequestState = preload("../demand/demand_request_state.gd")
const EnergyTier = preload("../energy/energy_tier.gd")
const PathInterpolator = preload("../packet/path_interpolator.gd")
const RouteStep = preload("route_step.gd")


static func validate(
	graph,
	generators,
	sinks,
	request,
	route,
	transformer_registry = null,
) -> Dictionary:
	if request == null or route == null:
		return {"ok": false, "reason": "missing_request_or_route"}
	if request.state not in [
		DemandRequestState.State.RESERVED,
		DemandRequestState.State.PRODUCING,
		DemandRequestState.State.IN_TRANSIT,
	]:
		return {"ok": false, "reason": "request_not_committed"}
	if request.request_id != route.get_request_id():
		return {"ok": false, "reason": "request_route_mismatch"}
	if request.sink_node_id != route.get_sink_node_id():
		return {"ok": false, "reason": "sink_mismatch"}

	var sink_node = graph.get_node(route.get_sink_node_id())
	if sink_node == null or sink_node.get_kind() != GraphNodeKind.Kind.SINK:
		return {"ok": false, "reason": "missing_sink"}

	var generator_node = graph.get_node(route.get_generator_node_id())
	if generator_node == null or generator_node.get_kind() != GraphNodeKind.Kind.GENERATOR:
		return {"ok": false, "reason": "missing_generator"}

	var production_tier: int = route.get_production_tier()
	if request.state in [
		DemandRequestState.State.RESERVED,
		DemandRequestState.State.PRODUCING,
	]:
		if generators.get_runtime(route.get_generator_node_id()) == null:
			return {"ok": false, "reason": "generator_unregistered"}
		if not generators.can_produce(route.get_generator_node_id(), production_tier):
			return {"ok": false, "reason": "generator_tier_mismatch"}

	var node_ids: Array[int] = route.get_node_ids()
	var edge_ids: Array[int] = route.get_edge_ids()
	if node_ids.is_empty():
		return {"ok": false, "reason": "empty_route"}
	if edge_ids.size() != node_ids.size() - 1:
		return {"ok": false, "reason": "edge_node_mismatch"}
	if node_ids[0] != route.get_generator_node_id():
		return {"ok": false, "reason": "route_not_from_generator"}
	if node_ids[node_ids.size() - 1] != route.get_sink_node_id():
		return {"ok": false, "reason": "route_not_to_sink"}

	for node_id in node_ids:
		var node = graph.get_node(node_id)
		if node == null:
			return {"ok": false, "reason": "missing_node", "node_id": node_id}
		if node.get_kind() == GraphNodeKind.Kind.TRANSFORMER:
			if transformer_registry == null:
				return {"ok": false, "reason": "transformer_unregistered", "node_id": node_id}
			var runtime = transformer_registry.get_runtime(node_id)
			if runtime == null or not runtime.enabled:
				return {"ok": false, "reason": "transformer_unregistered", "node_id": node_id}

	for i in range(edge_ids.size()):
		var edge_id: int = edge_ids[i]
		var edge = graph.get_edge(edge_id)
		if edge == null:
			return {"ok": false, "reason": "missing_edge", "edge_id": edge_id}
		if edge.get_from_node_id() != node_ids[i] or edge.get_to_node_id() != node_ids[i + 1]:
			return {"ok": false, "reason": "edge_connectivity", "edge_id": edge_id}
		if not PathInterpolator.validate_path(edge.get_grid_path(), edge.get_wire_type()):
			return {"ok": false, "reason": "malformed_path", "edge_id": edge_id}

	var sink_tier: int = route.get_tier_on_edge(edge_ids.size() - 1)
	if sink_tier != request.required_energy_tier:
		return {"ok": false, "reason": "tier_mismatch"}

	for step in route.get_steps():
		if step is RouteStep and step.is_transformer():
			var runtime = transformer_registry.get_runtime(step.get_transformer_node_id()) if transformer_registry != null else null
			if runtime == null or not runtime.enabled:
				return {"ok": false, "reason": "transformer_unregistered"}
			if (
				not runtime.is_valid_transition(step.get_tier_before(), step.get_tier_after())
			):
				return {"ok": false, "reason": "transformer_tier_mismatch"}

	return {"ok": true, "reason": ""}
