extends RefCounted
class_name GraphOpResult

enum Code {
	OK,
	NODE_NOT_FOUND,
	EDGE_NOT_FOUND,
	CELL_NOT_FOUND,
	DUPLICATE_NODE_CELL,
	INVALID_PATH,
	PATH_CELL_CONFLICT,
	PORT_VIOLATION,
	CYCLE_DETECTED,
	DUPLICATE_EDGE,
	SPLIT_AT_ENDPOINT,
	SPLIT_AT_UNKNOWN_CELL,
	INVALID_SPLIT_NODE,
	INVARIANT_VIOLATION,
	INCOMPLETE_DRAFT,
	INVALID_START,
	INVALID_DESTINATION,
	SAME_ENDPOINT,
	PATH_TOO_SHORT,
	NON_CARDINAL_STEP,
	REPEATED_PATH_CELL,
	INSUFFICIENT_WIRE,
	UNSUPPORTED_LAYER,
	WIRE_INTERIOR_TO_WIRE_INTERIOR,
}


var ok: bool = false
var code: Code = Code.OK
var message: String = ""
var node_id: int = -1
var edge_id: int = -1
var junction_id: int = -1
var from_node_id: int = -1
var to_node_id: int = -1
var edge_ids: Array[int] = []
var node_ids: Array[int] = []
var cycle_edge_ids: Array[int] = []
var grid_path: Array[Vector3i] = []
var conflict_cell: Vector3i = Vector3i.ZERO
var has_conflict_cell: bool = false
var topology_change = null


static func success(
	code: Code = Code.OK,
	message: String = "",
) -> RefCounted:
	var result: RefCounted = new()
	result.ok = true
	result.code = code
	result.message = message
	return result


static func failure(
	code: Code,
	message: String,
) -> RefCounted:
	var result: RefCounted = new()
	result.ok = false
	result.code = code
	result.message = message
	return result


static func int_array_from(values: Array) -> Array[int]:
	var typed: Array[int] = []
	for value in values:
		typed.append(int(value))
	return typed


static func vector3i_array_from(values: Array) -> Array[Vector3i]:
	var typed: Array[Vector3i] = []
	for value in values:
		typed.append(value)
	return typed


static func set_node_ids(result: RefCounted, values: Array) -> void:
	result.node_ids = int_array_from(values)


static func set_edge_ids(result: RefCounted, values: Array) -> void:
	result.edge_ids = int_array_from(values)


static func set_cycle_edge_ids(result: RefCounted, values: Array) -> void:
	result.cycle_edge_ids = int_array_from(values)


static func set_grid_path(result: RefCounted, values: Array) -> void:
	result.grid_path = vector3i_array_from(values)
