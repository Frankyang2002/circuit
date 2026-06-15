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
}


var ok: bool = false
var code: Code = Code.OK
var message: String = ""
var node_id: int = -1
var edge_id: int = -1
var junction_id: int = -1
var edge_ids: Array[int] = []
var node_ids: Array[int] = []
var cycle_edge_ids: Array[int] = []
var grid_path: Array[Vector3i] = []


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
