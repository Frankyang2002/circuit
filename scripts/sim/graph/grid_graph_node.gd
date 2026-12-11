extends RefCounted
class_name GridGraphNode

const GraphNodeKindScript = preload("graph_node_kind.gd")

var _id: int = -1
var _kind: GraphNodeKindScript.Kind = GraphNodeKindScript.Kind.JUNCTION
var _anchor_cell: Vector3i = Vector3i.ZERO


func _init(id: int, kind: GraphNodeKindScript.Kind, anchor_cell: Vector3i) -> void:
	_id = id
	_kind = kind
	_anchor_cell = anchor_cell


func get_id() -> int:
	return _id


func get_kind() -> GraphNodeKindScript.Kind:
	return _kind


func set_kind(kind: GraphNodeKindScript.Kind) -> void:
	_kind = kind


func get_anchor_cell() -> Vector3i:
	return _anchor_cell
