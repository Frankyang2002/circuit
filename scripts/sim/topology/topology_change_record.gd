extends RefCounted
class_name TopologyChangeRecord

const EdgeSplitMigrationScript = preload("edge_split_migration.gd")

var added_edge_ids: Array[int] = []
var removed_edge_ids: Array[int] = []
var modified_edge_ids: Array[int] = []
var added_node_ids: Array[int] = []
var removed_node_ids: Array[int] = []
var modified_node_ids: Array[int] = []
var split_migrations: Array = []


func has_split_migrations() -> bool:
	return not split_migrations.is_empty()


func get_primary_split():
	if split_migrations.is_empty():
		return null
	return split_migrations[0]


func depends_on_edge(edge_id: int) -> bool:
	if edge_id in removed_edge_ids:
		return true
	if edge_id in modified_edge_ids:
		return true
	for migration in split_migrations:
		if migration == null:
			continue
		if (
			edge_id == migration.original_edge_id
			or edge_id == migration.continuation_edge_id
			or edge_id == migration.branch_edge_id
		):
			return true
	return false


func to_dictionary() -> Dictionary:
	var splits: Array = []
	for migration in split_migrations:
		if migration != null:
			splits.append(migration.to_dictionary())
	return {
		"added_edge_ids": added_edge_ids.duplicate(),
		"removed_edge_ids": removed_edge_ids.duplicate(),
		"modified_edge_ids": modified_edge_ids.duplicate(),
		"added_node_ids": added_node_ids.duplicate(),
		"removed_node_ids": removed_node_ids.duplicate(),
		"modified_node_ids": modified_node_ids.duplicate(),
		"split_migrations": splits,
	}
