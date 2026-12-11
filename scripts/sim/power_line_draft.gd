extends RefCounted
class_name PowerLineDraft

enum EndpointKind {
	NONE,
	NODE,
	WIRE_INTERIOR,
	EMPTY,
}

var layer: int = 0
var is_active: bool = false
var awaiting_second: bool = false
var reject_code: int = 0
var reject_reason: String = ""

var start_cell: Vector3i = Vector3i.ZERO
var start_kind: EndpointKind = EndpointKind.NONE
var start_node_id: int = -1
var start_edge_id: int = -1


func reset() -> void:
	is_active = false
	awaiting_second = false
	reject_code = 0
	reject_reason = ""
	start_cell = Vector3i.ZERO
	start_kind = EndpointKind.NONE
	start_node_id = -1
	start_edge_id = -1


func begin_first_endpoint(
	cell: Vector3i,
	kind: EndpointKind,
	node_id: int = -1,
	edge_id: int = -1,
) -> void:
	reset()
	is_active = true
	awaiting_second = true
	start_cell = cell
	start_kind = kind
	start_node_id = node_id
	start_edge_id = edge_id
