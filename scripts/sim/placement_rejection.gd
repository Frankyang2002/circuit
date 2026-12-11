extends RefCounted
class_name PlacementRejection

const GraphOpResult = preload("graph/graph_op_result.gd")
const PlacementDraft = preload("placement_draft.gd")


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
		GraphOpResult.Code.REVERSE_WIRE_OVERLAP:
			return "REVERSE_WIRE_OVERLAP"
		_:
			return str(code)


static func attach_draft_context(result: RefCounted, draft: RefCounted) -> void:
	attach_draft_context_with_graph(result, draft, null)


static func attach_draft_context_with_graph(
	result: RefCounted,
	draft: RefCounted,
	graph,
) -> void:
	if result == null or draft == null:
		return
	result.start_endpoint_label = endpoint_kind_name(draft.start_kind)
	result.end_endpoint_label = endpoint_kind_name(draft.end_kind)
	if draft.start_kind == PlacementDraft.EndpointKind.NODE:
		result.start_endpoint_label = "NODE:%d" % draft.start_node_id
	elif draft.start_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR:
		result.start_endpoint_label = "WIRE:%d@%s" % [draft.start_edge_id, str(draft.start_cell)]
	if draft.end_kind == PlacementDraft.EndpointKind.NODE:
		result.end_endpoint_label = "NODE:%d" % draft.end_node_id
	elif draft.end_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR:
		result.end_endpoint_label = "WIRE:%d@%s" % [draft.end_edge_id, str(draft.end_cell)]

	if draft.start_kind == PlacementDraft.EndpointKind.NODE and graph != null and graph.has_method("get_node"):
		var start_node = graph.get_node(draft.start_node_id)
		if start_node != null:
			result.from_cell = start_node.get_anchor_cell()
			result.has_from_cell = true
			result.has_endpoint_cells = true
	elif draft.start_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR:
		result.from_cell = draft.start_cell
		result.has_from_cell = true
		result.has_endpoint_cells = true

	if draft.end_kind == PlacementDraft.EndpointKind.NODE and graph != null and graph.has_method("get_node"):
		var end_node = graph.get_node(draft.end_node_id)
		if end_node != null:
			result.to_cell = end_node.get_anchor_cell()
			result.has_to_cell = true
			result.has_endpoint_cells = true
	elif draft.end_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR:
		result.to_cell = draft.end_cell
		result.has_to_cell = true
		result.has_endpoint_cells = true


static func endpoint_kind_name(kind: int) -> String:
	match kind:
		PlacementDraft.EndpointKind.NONE:
			return "NONE"
		PlacementDraft.EndpointKind.NODE:
			return "NODE"
		PlacementDraft.EndpointKind.WIRE_INTERIOR:
			return "WIRE_INTERIOR"
		_:
			return str(kind)


static func log_rejection(result: RefCounted, path_length: int = 0) -> void:
	if result == null:
		print('[PlacementRejected] code=NULL message="Result was null"')
		return
	var parts: Array[String] = [
		"[PlacementRejected]",
		"code=%s" % code_name(result.code),
		"detail=%s" % GraphOpResult.rejection_detail_name(result.rejection_detail),
		'message="%s"' % result.message,
		"from_node=%d" % result.from_node_id,
		"to_node=%d" % result.to_node_id,
		"path_length=%d" % path_length,
	]
	if not result.start_endpoint_label.is_empty():
		parts.append("start=%s" % result.start_endpoint_label)
	if not result.end_endpoint_label.is_empty():
		parts.append("end=%s" % result.end_endpoint_label)
	if result.has_from_cell:
		parts.append("from_cell=%s" % str(result.from_cell))
	if result.has_to_cell:
		parts.append("to_cell=%s" % str(result.to_cell))
	if result.edge_id > 0:
		parts.append("edge_id=%d" % result.edge_id)
	if result.has_conflict_cell:
		parts.append("conflict_cell=%s" % str(result.conflict_cell))
	parts.append("same_weak_component=%s" % str(result.same_weak_component).to_lower())
	if not result.directed_reverse_node_path.is_empty():
		parts.append("directed_reverse_path=%s" % str(result.directed_reverse_node_path))
	parts.append(
		"reverse_path_uses_graph_edges=%s" % str(result.reverse_path_uses_graph_edges).to_lower()
	)
	if not result.cycle_edge_ids.is_empty():
		parts.append("cycle_edge_ids=%s" % str(result.cycle_edge_ids))
	if not result.node_ids.is_empty():
		parts.append("cycle_node_ring=%s" % str(result.node_ids))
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
