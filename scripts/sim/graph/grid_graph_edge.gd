extends RefCounted
class_name GridGraphEdge

enum WireType {
	STANDARD,
	POWER_LINE,
}

var _id: int = -1
var _from_node_id: int = -1
var _to_node_id: int = -1
var _grid_path: Array[Vector3i] = []
var _wire_type: WireType = WireType.STANDARD
var _connection_id: int = -1


func _init(
	id: int,
	from_node_id: int,
	to_node_id: int,
	grid_path: Array[Vector3i],
	wire_type: WireType = WireType.STANDARD,
) -> void:
	_id = id
	_from_node_id = from_node_id
	_to_node_id = to_node_id
	_grid_path = grid_path.duplicate()
	_wire_type = wire_type


func get_id() -> int:
	return _id


func get_from_node_id() -> int:
	return _from_node_id


func get_to_node_id() -> int:
	return _to_node_id


func get_grid_path() -> Array[Vector3i]:
	return _grid_path.duplicate()


func get_wire_type() -> WireType:
	return _wire_type


func set_wire_type(wire_type: WireType) -> void:
	_wire_type = wire_type


func get_connection_id() -> int:
	return _connection_id if _connection_id > 0 else _id


func set_connection_id(connection_id: int) -> void:
	_connection_id = connection_id


func rebind(from_node_id: int, to_node_id: int, grid_path: Array[Vector3i]) -> void:
	_from_node_id = from_node_id
	_to_node_id = to_node_id
	_grid_path = grid_path.duplicate()
