extends RefCounted
## Records one edge split for route and packet migration (original_edge_id preserved upstream).
class_name EdgeSplitMigration

var original_edge_id: int = -1
var continuation_edge_id: int = -1
var branch_edge_id: int = -1
var junction_node_id: int = -1

var original_from_node_id: int = -1
var original_to_node_id: int = -1

var split_progress: float = 0.0

var original_path: Array[Vector3i] = []
var upstream_path: Array[Vector3i] = []
var continuation_path: Array[Vector3i] = []


static func create(
	original_edge_id_value: int,
	continuation_edge_id_value: int,
	branch_edge_id_value: int,
	junction_node_id_value: int,
	original_from_node_id_value: int,
	original_to_node_id_value: int,
	split_progress_value: float,
	original_path_value: Array[Vector3i],
	upstream_path_value: Array[Vector3i],
	continuation_path_value: Array[Vector3i],
) -> RefCounted:
	var record := new()
	record.original_edge_id = original_edge_id_value
	record.continuation_edge_id = continuation_edge_id_value
	record.branch_edge_id = branch_edge_id_value
	record.junction_node_id = junction_node_id_value
	record.original_from_node_id = original_from_node_id_value
	record.original_to_node_id = original_to_node_id_value
	record.split_progress = split_progress_value
	record.original_path = original_path_value.duplicate()
	record.upstream_path = upstream_path_value.duplicate()
	record.continuation_path = continuation_path_value.duplicate()
	return record


func to_dictionary() -> Dictionary:
	return {
		"original_edge_id": original_edge_id,
		"continuation_edge_id": continuation_edge_id,
		"branch_edge_id": branch_edge_id,
		"junction_node_id": junction_node_id,
		"original_from_node_id": original_from_node_id,
		"original_to_node_id": original_to_node_id,
		"split_progress": split_progress,
	}
