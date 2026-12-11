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
	REVERSE_WIRE_OVERLAP,
}


enum RejectionDetail {
	NONE,
	DIRECTED_CYCLE,
	PATH_START_ANCHOR_MISMATCH,
	PATH_END_ANCHOR_MISMATCH,
	PATH_NON_ADJACENT,
	PATH_THROUGH_INFRASTRUCTURE,
	INTERIOR_CELL_OCCUPIED,
	JUNCTION_SPLIT_INVALID,
	DUPLICATE_EDGE,
	PORT_VIOLATION,
	NODE_NOT_FOUND,
	OTHER,
}


var ok: bool = false
var code: Code = Code.OK
var rejection_detail: RejectionDetail = RejectionDetail.NONE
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
var from_cell: Vector3i = Vector3i.ZERO
var to_cell: Vector3i = Vector3i.ZERO
var has_endpoint_cells: bool = false
var has_from_cell: bool = false
var has_to_cell: bool = false
var start_endpoint_label: String = ""
var end_endpoint_label: String = ""
var same_weak_component: bool = false
var directed_reverse_node_path: Array[int] = []
var reverse_path_uses_graph_edges: bool = true


static func rejection_detail_name(detail: RejectionDetail) -> String:
	match detail:
		RejectionDetail.DIRECTED_CYCLE:
			return "DIRECTED_CYCLE"
		RejectionDetail.PATH_START_ANCHOR_MISMATCH:
			return "PATH_START_ANCHOR_MISMATCH"
		RejectionDetail.PATH_END_ANCHOR_MISMATCH:
			return "PATH_END_ANCHOR_MISMATCH"
		RejectionDetail.PATH_NON_ADJACENT:
			return "PATH_NON_ADJACENT"
		RejectionDetail.PATH_THROUGH_INFRASTRUCTURE:
			return "PATH_THROUGH_INFRASTRUCTURE"
		RejectionDetail.INTERIOR_CELL_OCCUPIED:
			return "INTERIOR_CELL_OCCUPIED"
		RejectionDetail.JUNCTION_SPLIT_INVALID:
			return "JUNCTION_SPLIT_INVALID"
		RejectionDetail.DUPLICATE_EDGE:
			return "DUPLICATE_EDGE"
		RejectionDetail.PORT_VIOLATION:
			return "PORT_VIOLATION"
		RejectionDetail.NODE_NOT_FOUND:
			return "NODE_NOT_FOUND"
		RejectionDetail.OTHER:
			return "OTHER"
		_:
			return "NONE"


static func attach_endpoint_cells(result: RefCounted, from_cell: Vector3i, to_cell: Vector3i) -> void:
	if result == null:
		return
	result.from_cell = from_cell
	result.to_cell = to_cell
	result.has_endpoint_cells = true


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
	detail: RejectionDetail = RejectionDetail.OTHER,
) -> RefCounted:
	var result: RefCounted = new()
	result.ok = false
	result.code = code
	result.message = message
	result.rejection_detail = detail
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


static func set_directed_reverse_node_path(result: RefCounted, values: Array = []) -> void:
	result.directed_reverse_node_path = int_array_from(values)


static func set_grid_path(result: RefCounted, values: Array) -> void:
	result.grid_path = vector3i_array_from(values)
