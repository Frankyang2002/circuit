extends RefCounted
class_name GridGraphEdge

var _id: int = -1
var _from_node_id: int = -1
var _to_node_id: int = -1
var _grid_path: Array[Vector3i] = []


func _init(
	id: int,
	from_node_id: int,
	to_node_id: int,
	grid_path: Array[Vector3i],
) -> void:
	_id = id
	_from_node_id = from_node_id
	_to_node_id = to_node_id
	_grid_path = grid_path.duplicate()


func get_id() -> int:
	return _id


func get_from_node_id() -> int:
	return _from_node_id


func get_to_node_id() -> int:
	return _to_node_id


func get_grid_path() -> Array[Vector3i]:
	return _grid_path.duplicate()


func rebind(from_node_id: int, to_node_id: int, grid_path: Array[Vector3i]) -> void:
	_from_node_id = from_node_id
	_to_node_id = to_node_id
	_grid_path = grid_path.duplicate()
