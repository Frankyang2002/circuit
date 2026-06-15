extends RefCounted
class_name PlacementDraft

enum EndpointKind {
	NONE,
	NODE,
	WIRE_INTERIOR,
}

var layer: int = 0
var is_active: bool = false
var reject_reason: String = ""
var reject_code: int = 0
var start_kind: EndpointKind = EndpointKind.NONE
var end_kind: EndpointKind = EndpointKind.NONE
var start_node_id: int = -1
var start_edge_id: int = -1
var start_cell: Vector3i = Vector3i.ZERO
var end_node_id: int = -1
var end_edge_id: int = -1
var end_cell: Vector3i = Vector3i.ZERO
var draft_cells: Array[Vector3i] = []


func reset() -> void:
	is_active = false
	reject_reason = ""
	reject_code = 0
	start_kind = EndpointKind.NONE
	end_kind = EndpointKind.NONE
	start_node_id = -1
	start_edge_id = -1
	start_cell = Vector3i.ZERO
	end_node_id = -1
	end_edge_id = -1
	end_cell = Vector3i.ZERO
	draft_cells.clear()


static func is_cardinal_adjacent(a: Vector3i, b: Vector3i) -> bool:
	if a.z != b.z:
		return false
	var dx: int = absi(a.x - b.x)
	var dy: int = absi(a.y - b.y)
	return (dx == 1 and dy == 0) or (dx == 0 and dy == 1)


func seed_start_cell(cell: Vector3i) -> void:
	draft_cells.clear()
	draft_cells.append(cell)


func try_extend_to(cell: Vector3i) -> bool:
	if draft_cells.is_empty():
		draft_cells.append(cell)
		return true

	var last: Vector3i = draft_cells[draft_cells.size() - 1]
	if cell == last:
		return true

	if draft_cells.size() >= 2 and cell == draft_cells[draft_cells.size() - 2]:
		draft_cells.pop_back()
		return true

	if is_cardinal_adjacent(last, cell):
		draft_cells.append(cell)
		return true

	return false


func get_ordered_path() -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in draft_cells:
		if path.is_empty() or path[path.size() - 1] != cell:
			path.append(cell)
	return path


func preview_segment_count() -> int:
	var path := get_ordered_path()
	return maxi(path.size() - 1, 0)
