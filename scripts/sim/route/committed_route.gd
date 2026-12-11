extends RefCounted
class_name CommittedRoute

const RouteStep = preload("route_step.gd")

var _route_id: int = -1
var _request_id: int = -1
var _generator_node_id: int = -1
var _sink_node_id: int = -1
var _node_ids: Array[int] = []
var _edge_ids: Array[int] = []
var _steps: Array = []
var _estimated_cost: float = 0.0


func _init(
	route_id: int,
	request_id: int,
	generator_node_id: int,
	sink_node_id: int,
	node_ids: Array[int],
	edge_ids: Array[int],
	steps: Array,
	estimated_cost: float,
) -> void:
	_route_id = route_id
	_request_id = request_id
	_generator_node_id = generator_node_id
	_sink_node_id = sink_node_id
	_node_ids = node_ids.duplicate()
	_edge_ids = edge_ids.duplicate()
	_steps = []
	for step in steps:
		if step is RouteStep:
			_steps.append(step.duplicate_step())
	_estimated_cost = estimated_cost


func get_route_id() -> int:
	return _route_id


func get_request_id() -> int:
	return _request_id


func get_generator_node_id() -> int:
	return _generator_node_id


func get_sink_node_id() -> int:
	return _sink_node_id


func get_node_ids() -> Array[int]:
	return _node_ids.duplicate()


func get_edge_ids() -> Array[int]:
	return _edge_ids.duplicate()


func get_steps() -> Array:
	var copies: Array = []
	for step in _steps:
		if step is RouteStep:
			copies.append(step.duplicate_step())
	return copies


func get_estimated_cost() -> float:
	return _estimated_cost


func get_production_tier() -> int:
	if _steps.is_empty():
		return 1
	var step = _steps[0]
	if step is RouteStep:
		return step.get_energy_tier()
	return 1


func get_tier_on_edge(edge_index: int) -> int:
	if edge_index < 0 or edge_index >= _edge_ids.size():
		return 1
	if is_transformer_after_edge(edge_index):
		for step in _steps:
			if step is RouteStep and step.is_transformer() and step.get_transformer_node_id() == _node_ids[edge_index + 1]:
				return step.get_tier_before()
	var dest_node_id: int = _node_ids[edge_index + 1]
	for step in _steps:
		if step is RouteStep and not step.is_transformer() and step.get_node_id() == dest_node_id:
			return step.get_energy_tier()
	return 1


func is_transformer_after_edge(edge_index: int) -> bool:
	if edge_index + 1 >= _node_ids.size():
		return false
	var next_node_id: int = _node_ids[edge_index + 1]
	for step in _steps:
		if step is RouteStep and step.is_transformer() and step.get_transformer_node_id() == next_node_id:
			return true
	return false


func get_transformer_step_for_node(node_id: int):
	for step in _steps:
		if step is RouteStep and step.is_transformer() and step.get_transformer_node_id() == node_id:
			return step
	return null


## Edge index leaving `node_id` (the hop after that node). -1 if missing or terminal.
func get_outgoing_edge_index_from_node(node_id: int) -> int:
	var node_index: int = _node_ids.find(node_id)
	if node_index < 0 or node_index >= _edge_ids.size():
		return -1
	return node_index


func get_transformer_step_at_node(node_index: int):
	if node_index < 0 or node_index >= _steps.size():
		return null
	var step = _steps[node_index]
	if step is RouteStep and step.is_transformer():
		return step
	return null


func depends_on_edge(edge_id: int) -> bool:
	return edge_id in _edge_ids


func depends_on_node(node_id: int) -> bool:
	return node_id in _node_ids


func replace_topology(
	node_ids: Array[int],
	edge_ids: Array[int],
	steps: Array,
) -> void:
	_node_ids = node_ids.duplicate()
	_edge_ids = edge_ids.duplicate()
	_steps = []
	for step in steps:
		if step is RouteStep:
			_steps.append(step.duplicate_step())
