extends RefCounted
class_name PlacementRejection

const GraphOpResult = preload("graph/graph_op_result.gd")


static func code_name(code: GraphOpResult.Code) -> String:
	match code:
		GraphOpResult.Code.OK:
			return "OK"
		GraphOpResult.Code.INCOMPLETE_DRAFT:
			return "INCOMPLETE_DRAFT"
		GraphOpResult.Code.INVALID_START:
			return "INVALID_START"
		GraphOpResult.Code.INVALID_DESTINATION:
			return "INVALID_DESTINATION"
		GraphOpResult.Code.SAME_ENDPOINT:
			return "SAME_ENDPOINT"
		GraphOpResult.Code.PATH_TOO_SHORT:
			return "PATH_TOO_SHORT"
		GraphOpResult.Code.NON_CARDINAL_STEP:
			return "NON_CARDINAL_STEP"
		GraphOpResult.Code.REPEATED_PATH_CELL:
			return "REPEATED_PATH_CELL"
		GraphOpResult.Code.INSUFFICIENT_WIRE:
			return "INSUFFICIENT_WIRE"
		GraphOpResult.Code.UNSUPPORTED_LAYER:
			return "UNSUPPORTED_LAYER"
		GraphOpResult.Code.WIRE_INTERIOR_TO_WIRE_INTERIOR:
			return "WIRE_INTERIOR_TO_WIRE_INTERIOR"
		GraphOpResult.Code.PORT_VIOLATION:
			return "PORT_VIOLATION"
		GraphOpResult.Code.CYCLE_DETECTED:
			return "CYCLE_DETECTED"
		GraphOpResult.Code.PATH_CELL_CONFLICT:
			return "PATH_CELL_CONFLICT"
		GraphOpResult.Code.DUPLICATE_EDGE:
			return "DUPLICATE_EDGE"
		GraphOpResult.Code.INVALID_PATH:
			return "INVALID_PATH"
		_:
			return str(code)


static func log_rejection(result: RefCounted, path_length: int = 0) -> void:
	if result == null:
		print('[PlacementRejected] code=NULL message="Result was null"')
		return
	var parts: Array[String] = [
		"[PlacementRejected]",
		"code=%s" % code_name(result.code),
		'message="%s"' % result.message,
		"from=%d" % result.from_node_id,
		"to=%d" % result.to_node_id,
		"path_length=%d" % path_length,
	]
	if result.edge_id > 0:
		parts.append("edge_id=%d" % result.edge_id)
	if result.has_conflict_cell:
		parts.append("conflict_cell=%s" % str(result.conflict_cell))
	if not result.cycle_edge_ids.is_empty():
		parts.append("cycle_edge_ids=%s" % str(result.cycle_edge_ids))
	print(" ".join(parts))


static func log_commit(inventory_before: int, inventory_after: int, edge_id: int) -> void:
	print(
		"[PlacementCommitted] wire_inventory=%d->%d edge_id=%d"
		% [inventory_before, inventory_after, edge_id]
	)


static func log_delete_batch(
	selected_edge_id: int,
	removed_edges: Array,
	inventory_before: int,
	inventory_after: int,
) -> void:
	print(
		"[EdgeDeleted] selected_edge=%d removed_edges=%s inventory=%d->%d"
		% [selected_edge_id, str(removed_edges), inventory_before, inventory_after]
	)


static func log_delete_preview(
	selected_edge_id: int,
	all_removed_edges: Array,
	orphan_edges: Array = [],
) -> void:
	var computed_orphans: Array = []
	if orphan_edges.is_empty():
		for edge_id in all_removed_edges:
			if edge_id != selected_edge_id:
				computed_orphans.append(edge_id)
	else:
		computed_orphans = orphan_edges
	print(
		"[DeletePreview] selected_edge=%d orphan_edges=%s all_removed_edges=%s"
		% [selected_edge_id, str(computed_orphans), str(all_removed_edges)]
	)


static func log_delete_selection(
	cursor: Vector2,
	cell: Vector3i,
	selected_edge_id: int,
	selection_mode: String,
	distance: float,
	incident_edges: Array,
) -> void:
	print(
		"[DeleteSelection] cursor=%s cell=%s selected_edge=%d selection_mode=%s distance=%s incident_edges=%s"
		% [
			str(cursor),
			str(cell),
			selected_edge_id,
			selection_mode,
			str(distance),
			str(incident_edges),
		]
	)


static func log_delete(inventory_before: int, inventory_after: int, edge_id: int) -> void:
	log_delete_batch(edge_id, [edge_id], inventory_before, inventory_after)


static func log_delete_failure(
	cell: Vector3i,
	edge_id: int,
	has_binding: bool,
	edge_exists: bool,
	result: RefCounted,
) -> void:
	if result == null:
		print(
			'[DeleteRejected] cell=%s edge_id=%d binding=%s edge_exists=%s code=NULL message="Result was null"'
			% [str(cell), edge_id, str(has_binding).to_lower(), str(edge_exists).to_lower()]
		)
		return
	print(
		'[DeleteRejected] cell=%s edge_id=%d binding=%s edge_exists=%s code=%s message="%s"'
		% [
			str(cell),
			edge_id,
			str(has_binding).to_lower(),
			str(edge_exists).to_lower(),
			code_name(result.code),
			result.message,
		]
	)
