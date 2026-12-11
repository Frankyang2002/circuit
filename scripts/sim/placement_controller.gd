extends RefCounted
## Wire placement drafts, graph commits, and visual attachment via WireVisualBinder.
## Authoritative for placement transactions; delegates topology to GridGraph + LevelSimulation.
class_name PlacementController

signal wire_routes_dismantled(edge_ids: Array, refund_by_type: Dictionary, reason: String)

const BASE_LAYER := 0
const PlacementDraft = preload("placement_draft.gd")
const PlacementSnap = preload("placement_snap.gd")
const PlacementRejection = preload("placement_rejection.gd")
const GraphNodeKind = preload("graph/graph_node_kind.gd")
const GraphOpResult = preload("graph/graph_op_result.gd")
const GridGraph = preload("graph/grid_graph.gd")
const WirePathGeometry = preload("wire_path_geometry.gd")
const WireDirectedSegment = preload("wire_directed_segment.gd")
const WireVisualBinder = preload("wire_visual_binder.gd")
const PowerLineDraft = preload("power_line_draft.gd")
const PowerLinePlacement = preload("power_line_placement.gd")
const PowerLineCost = preload("power_line_cost.gd")
const GridGraphEdge = preload("graph/grid_graph_edge.gd")
const BugReportLogger = preload("../debug/bug_report_logger.gd")

const PathInterpolator = preload("packet/path_interpolator.gd")

var _sim
var test_spatial_grid: Dictionary = {}
var test_use_spatial_grid: bool = false
var placement_debug_free_wires: bool = false
var snap_threshold_px: float = PlacementSnap.DEFAULT_THRESHOLD_PX
var delete_segment_threshold_px: float = PlacementSnap.DEFAULT_THRESHOLD_PX
var power_line_hit_threshold_px: float = PlacementSnap.DEFAULT_THRESHOLD_PX * 1.35
var last_rejection_code: GraphOpResult.Code = GraphOpResult.Code.OK
var last_draft_state: String = "idle"
var last_deletion_preview_edges: Array[int] = []
var _wire_visuals: WireVisualBinder = null
var _power_line_placement: PowerLinePlacement = null

var max_power_line_radius_cells: int:
	get:
		if _power_line_placement == null:
			return 0
		return _power_line_placement.max_power_line_radius_cells
	set(value):
		if _power_line_placement != null:
			_power_line_placement.max_power_line_radius_cells = value


func _init(level_simulation) -> void:
	_sim = level_simulation
	_wire_visuals = WireVisualBinder.new(self)
	_power_line_placement = PowerLinePlacement.new(self)


func _is_headless() -> bool:
	return test_use_spatial_grid


func begin_draft(cell: Vector3i) -> PlacementDraft:
	var draft := PlacementDraft.new()
	draft.reset()
	draft.layer = BASE_LAYER
	draft.is_active = true
	draft.start_cell = cell

	if cell.z != BASE_LAYER:
		draft.is_active = false
		return draft

	var node = _sim.graph.get_node_at_cell(cell)
	if node != null:
		draft.start_kind = PlacementDraft.EndpointKind.NODE
		draft.start_node_id = node.get_id()
		draft.start_cell = node.get_anchor_cell()
		draft.seed_start_cell(draft.start_cell)
		last_draft_state = "active"
		return draft

	var edge_id = _sim.graph.find_interior_wire_cell_edge_id(cell)
	if edge_id != GridGraph.NOT_FOUND_ID:
		draft.start_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
		draft.start_edge_id = edge_id
		draft.seed_start_cell(cell)
		last_draft_state = "active"
		return draft

	draft.is_active = false
	draft.reject_code = GraphOpResult.Code.INVALID_START
	last_rejection_code = GraphOpResult.Code.INVALID_START
	last_draft_state = "rejected"
	return draft


func extend_draft(draft: PlacementDraft, cell: Vector3i) -> bool:
	if not draft.is_active or cell.z != BASE_LAYER:
		return false
	if not _draft_accepts_cell(draft, cell):
		return false
	if not placement_debug_free_wires and _would_exceed_inventory_after_extend(draft, cell):
		last_rejection_code = GraphOpResult.Code.INSUFFICIENT_WIRE
		return false
	var cells_before: Array[Vector3i] = draft.draft_cells.duplicate()
	if not draft.try_extend_to(cell):
		return false
	if _draft_ordered_path_has_reverse_overlap(draft):
		draft.draft_cells = cells_before
		last_rejection_code = GraphOpResult.Code.REVERSE_WIRE_OVERLAP
		return false
	if _draft_has_path_entity_obstruction(draft):
		draft.draft_cells = cells_before
		last_rejection_code = GraphOpResult.Code.INVALID_PATH
		return false
	last_rejection_code = GraphOpResult.Code.OK
	return true


func get_draft_preview_state(
	draft: PlacementDraft,
	proposed_end: Vector3i,
) -> Dictionary:
	var path_cells: Array[Vector3i] = draft.get_ordered_path()
	var can_append_end := (
		proposed_end != Vector3i.ZERO
		and not path_cells.is_empty()
		and path_cells[path_cells.size() - 1] != proposed_end
		and PlacementDraft.is_cardinal_adjacent(path_cells[path_cells.size() - 1], proposed_end)
	)
	var blocked_by_inventory := false
	var blocked_by_reverse_overlap := _draft_ordered_path_has_reverse_overlap(draft)
	var blocked_by_obstruction := false
	var blocked_endpoint := Vector3i.ZERO
	if can_append_end and not placement_debug_free_wires:
		if _would_exceed_inventory_after_extend(draft, proposed_end):
			blocked_by_inventory = true
			blocked_endpoint = proposed_end
	if can_append_end and not blocked_by_reverse_overlap and not blocked_by_inventory:
		var simulated := _simulate_draft_cells_after_extend(draft, proposed_end)
		var simulated_draft := _draft_with_cells(draft, simulated)
		blocked_by_obstruction = _draft_has_path_entity_obstruction(simulated_draft)
		if blocked_by_obstruction:
			blocked_endpoint = proposed_end
		var simulated_overlap := _draft_with_cells(draft, simulated)
		blocked_by_reverse_overlap = _draft_ordered_path_has_reverse_overlap(simulated_overlap)
	return {
		"path_cells": path_cells,
		"proposed_endpoint": proposed_end if can_append_end else Vector3i.ZERO,
		"blocked_endpoint": blocked_endpoint,
		"blocked_by_inventory": blocked_by_inventory,
		"blocked_by_reverse_overlap": blocked_by_reverse_overlap,
		"blocked_by_obstruction": blocked_by_obstruction,
		"preview_rejection_code": (
			GraphOpResult.Code.REVERSE_WIRE_OVERLAP
			if blocked_by_reverse_overlap
			else GraphOpResult.Code.INVALID_PATH
			if blocked_by_obstruction
			else GraphOpResult.Code.OK
		),
		"billable_cost": draft_wire_cost(draft, proposed_end if can_append_end else Vector3i.ZERO),
		"inventory": _get_wire_inventory(),
	}


func draft_wire_cost(draft: PlacementDraft, proposed_end: Vector3i = Vector3i.ZERO) -> int:
	var simulated := _simulate_draft_cells_after_extend(draft, proposed_end)
	var simulated_draft := _draft_with_cells(draft, simulated)
	var preview := _validate_draft(simulated_draft, true, false)
	if preview != null and preview.ok:
		return _wire_cost_for_transaction(simulated_draft, preview)
	return maxi(0, int(PathInterpolator.edge_length_cells(simulated_draft.get_ordered_path())))


func _wire_cost_for_transaction(_draft: PlacementDraft, preview: GraphOpResult) -> int:
	var grid_path: Array[Vector3i] = preview.grid_path
	return maxi(0, int(PathInterpolator.edge_length_cells(grid_path)))


func _draft_accepts_cell(draft: PlacementDraft, cell: Vector3i) -> bool:
	if draft.draft_cells.is_empty():
		return true
	var last: Vector3i = draft.draft_cells[draft.draft_cells.size() - 1]
	if cell == last:
		return true
	if draft.draft_cells.size() >= 2 and cell == draft.draft_cells[draft.draft_cells.size() - 2]:
		return true
	return PlacementDraft.is_cardinal_adjacent(last, cell)


func _would_exceed_inventory_after_extend(draft: PlacementDraft, cell: Vector3i) -> bool:
	var simulated := _simulate_draft_cells_after_extend(draft, cell)
	var simulated_draft := _draft_with_cells(draft, simulated)
	return draft_wire_cost(simulated_draft) > _get_wire_inventory()


func _simulate_draft_cells_after_extend(draft: PlacementDraft, cell: Vector3i) -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	for existing in draft.draft_cells:
		cells.append(existing)
	if cells.is_empty():
		cells.append(cell)
		return cells
	var last: Vector3i = cells[cells.size() - 1]
	if cell == last:
		return cells
	if cells.size() >= 2 and cell == cells[cells.size() - 2]:
		cells.pop_back()
		return cells
	if PlacementDraft.is_cardinal_adjacent(last, cell):
		cells.append(cell)
	return cells


func _draft_has_path_entity_obstruction(draft: PlacementDraft) -> bool:
	var copy := _draft_with_cells(draft, draft.draft_cells.duplicate())
	_resolve_endpoints(copy)
	var path_check := _build_grid_path_with_reason(copy, false)
	if not path_check.ok:
		return false
	return _validate_path_entity_obstruction(copy, path_check.grid_path, false) != null


func _validate_path_entity_obstruction(
	draft: PlacementDraft,
	grid_path: Array[Vector3i],
	log_rejections: bool,
) -> GraphOpResult:
	if grid_path.size() < 2:
		return null
	var start_node_id := _draft_from_node_id(draft)
	var end_node_id := _draft_to_node_id(draft)
	for i in range(1, grid_path.size() - 1):
		var cell: Vector3i = grid_path[i]
		var occupant = _sim.graph.get_node_at_cell(cell)
		if occupant == null:
			continue
		var occupant_id: int = occupant.get_id()
		if occupant_id == start_node_id or occupant_id == end_node_id:
			continue
		if occupant.get_kind() == GraphNodeKind.Kind.JUNCTION:
			continue
		return _reject_draft(
			GraphOpResult.Code.INVALID_PATH,
			"Path cannot pass through infrastructure at cell %s." % str(cell),
			draft,
			i,
			cell,
			GraphOpResult.RejectionDetail.PATH_THROUGH_INFRASTRUCTURE,
			log_rejections,
		)
	return null


func _draft_ordered_path_has_reverse_overlap(draft: PlacementDraft) -> bool:
	if draft == null or _sim == null or _sim.graph == null:
		return false
	var path: Array[Vector3i] = draft.get_ordered_path()
	return _sim.graph.path_has_reverse_wire_overlap(path)


func _draft_with_cells(draft: PlacementDraft, cells: Array[Vector3i]) -> PlacementDraft:
	var copy := PlacementDraft.new()
	copy.layer = draft.layer
	copy.is_active = draft.is_active
	copy.start_kind = draft.start_kind
	copy.start_node_id = draft.start_node_id
	copy.start_edge_id = draft.start_edge_id
	copy.start_cell = draft.start_cell
	copy.end_node_id = -1
	copy.end_edge_id = -1
	copy.end_cell = Vector3i.ZERO
	copy.end_kind = PlacementDraft.EndpointKind.NONE
	copy.draft_cells = cells
	return copy


func _billable_draft_cells(
	draft: PlacementDraft,
	proposed_end: Vector3i = Vector3i.ZERO,
) -> Array[Vector3i]:
	var ordered := WirePathGeometry.build_ordered_path(
		draft.get_ordered_path(),
		proposed_end,
		proposed_end != Vector3i.ZERO,
	)
	var billable: Array[Vector3i] = []
	for cell in ordered:
		if _is_billable_wire_cell(draft, cell, proposed_end):
			if cell not in billable:
				billable.append(cell)
	return billable


func _is_billable_wire_cell(
	draft: PlacementDraft,
	cell: Vector3i,
	proposed_end: Vector3i,
) -> bool:
	if draft.start_kind == PlacementDraft.EndpointKind.NODE:
		var start_node = _sim.graph.get_node(draft.start_node_id)
		if start_node != null and cell == start_node.get_anchor_cell():
			return false
	if proposed_end != Vector3i.ZERO and cell == proposed_end:
		var end_node = _sim.graph.get_node_at_cell(proposed_end)
		if end_node != null:
			return false
	if _sim.graph.get_node_at_cell(cell) != null:
		return false
	# Interior cells on an existing edge are not billable — branching off purchased wire is free.
	if _sim.graph.find_interior_wire_cell_edge_id(cell) != GridGraph.NOT_FOUND_ID:
		return false
	if _is_headless():
		var key := _cell_key(cell)
		if test_spatial_grid.has(key):
			var entry = test_spatial_grid[key]
			if entry.get("kind", "") in ["wire", "junction"]:
				return false
	else:
		var grid_manager = _get_grid_manager()
		if grid_manager != null and grid_manager.get_infrastructure(cell) != null:
			return false
	return true


func _billable_interior_cells(draft: PlacementDraft, grid_path: Array[Vector3i]) -> Array[Vector3i]:
	var billable: Array[Vector3i] = []
	for cell in _interior_cells_from_path(grid_path):
		if _is_billable_wire_cell(draft, cell, Vector3i.ZERO):
			if cell not in billable:
				billable.append(cell)
	return billable


func resolve_snap_target(mouse_world: Vector2) -> Dictionary:
	var snap: Dictionary = PlacementSnap.resolve_grid_cell(
		mouse_world,
		Callable(self, "_world_to_grid"),
	)
	snap["cell"] = _clamp_cell_to_grid(snap.get("cell", Vector3i.ZERO))
	return snap


func _clamp_cell_to_grid(cell: Vector3i) -> Vector3i:
	var grid_manager = _get_grid_manager()
	if grid_manager == null:
		return cell
	if grid_manager.has_method("clamp_to_base_cell"):
		return grid_manager.clamp_to_base_cell(cell)
	if grid_manager.has_method("is_base_cell_in_bounds") and grid_manager.is_base_cell_in_bounds(cell):
		return cell
	return cell


func path_context_at_index(grid_path: Array[Vector3i], index: int) -> Dictionary:
	if index <= 0 or index >= grid_path.size() - 1:
		return {}
	return {
		"prev": grid_path[index - 1],
		"current": grid_path[index],
		"next": grid_path[index + 1],
	}


func interior_path_contexts(grid_path: Array[Vector3i]) -> Array:
	var contexts: Array = []
	for i in range(1, grid_path.size() - 1):
		contexts.append(path_context_at_index(grid_path, i))
	return contexts


func preview_commit(draft: PlacementDraft) -> GraphOpResult:
	return _validate_draft(draft, true, true)


## Commits a validated draft: graph change, inventory debit, visuals, topology notify.
## Transaction rolls back on split validation failure or attach conflict.
func commit_draft(draft: PlacementDraft) -> GraphOpResult:
	var validation := _validate_draft(draft, false, true)
	if validation == null or not validation.ok:
		return validation if validation != null else GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Validation returned no result.",
		)

	var grid_path: Array[Vector3i] = validation.grid_path
	var transaction_kind: String = validation.message

	var wire_cost: int = _wire_cost_for_transaction(draft, validation)
	var inventory_before: int = _get_wire_inventory()

	var billable_cells := _billable_interior_cells(draft, grid_path)
	var prepared_wires := _wire_visuals.prepare_wire_instances(billable_cells, grid_path)
	if prepared_wires.size() != billable_cells.size():
		_wire_visuals.free_prepared_wires(prepared_wires)
		return GraphOpResult.failure(
			GraphOpResult.Code.PATH_CELL_CONFLICT,
			"Wire cells are not available.",
		)

	var graph_result: GraphOpResult
	match transaction_kind:
		"node_to_node":
			graph_result = _sim.graph.add_edge(
				draft.start_node_id,
				draft.end_node_id,
				grid_path,
			)
		"wire_to_node":
			var preview = _sim.graph.validate_split_and_add_edge(
				draft.start_edge_id,
				draft.start_cell,
				GridGraph.SplitDirection.BRANCH_OUT,
				draft.end_node_id,
				grid_path,
			)
			if not preview.ok:
				_wire_visuals.free_prepared_wires(prepared_wires)
				return preview
			graph_result = _sim.graph.split_and_add_edge(
				draft.start_edge_id,
				draft.start_cell,
				GridGraph.SplitDirection.BRANCH_OUT,
				draft.end_node_id,
				grid_path,
			)
		"node_to_wire":
			var preview_merge = _sim.graph.validate_split_and_add_edge(
				draft.end_edge_id,
				draft.end_cell,
				GridGraph.SplitDirection.MERGE_IN,
				draft.start_node_id,
				grid_path,
			)
			if not preview_merge.ok:
				_wire_visuals.free_prepared_wires(prepared_wires)
				return preview_merge
			graph_result = _sim.graph.split_and_add_edge(
				draft.end_edge_id,
				draft.end_cell,
				GridGraph.SplitDirection.MERGE_IN,
				draft.start_node_id,
				grid_path,
			)
		"wire_to_wire":
			var preview_connect = _sim.graph.validate_connect_wire_interiors(
				draft.start_edge_id,
				draft.start_cell,
				draft.end_edge_id,
				draft.end_cell,
				grid_path,
			)
			if not preview_connect.ok:
				_wire_visuals.free_prepared_wires(prepared_wires)
				return preview_connect
			graph_result = _sim.graph.connect_wire_interiors(
				draft.start_edge_id,
				draft.start_cell,
				draft.end_edge_id,
				draft.end_cell,
				grid_path,
			)
		"auto_junctions":
			graph_result = _commit_auto_junction_path(draft, grid_path)
		_:
			_wire_visuals.free_prepared_wires(prepared_wires)
			return GraphOpResult.failure(
				GraphOpResult.Code.INVALID_PATH,
				"Unsupported placement transaction.",
			)

	if not graph_result.ok:
		_wire_visuals.free_prepared_wires(prepared_wires)
		return graph_result

	var affected_edge_ids: Array[int] = []
	if graph_result.edge_ids.is_empty():
		affected_edge_ids = GraphOpResult.int_array_from([graph_result.edge_id])
	else:
		affected_edge_ids = GraphOpResult.int_array_from(graph_result.edge_ids)

	if not _wire_visuals.attach_prepared_wires(prepared_wires, grid_path, graph_result):
		_rollback_graph_commit(graph_result, transaction_kind)
		_wire_visuals.free_prepared_wires(prepared_wires)
		_set_wire_inventory(inventory_before)
		return GraphOpResult.failure(
			GraphOpResult.Code.PATH_CELL_CONFLICT,
			"Failed to attach wire visuals.",
		)

	if transaction_kind in ["wire_to_node", "node_to_wire", "wire_to_wire"]:
		_wire_visuals.finalize_split_visuals(transaction_kind, draft, graph_result)
	elif transaction_kind == "auto_junctions":
		_finalize_auto_junction_visuals(graph_result)
	_wire_visuals.refresh_edge_visuals(affected_edge_ids, graph_result.edge_id, prepared_wires)
	if transaction_kind in ["wire_to_node", "node_to_wire", "wire_to_wire", "auto_junctions"]:
		_log_split_edge_states(affected_edge_ids)
	if graph_result.junction_id > 0:
		_wire_visuals.ensure_junction_marker(graph_result.junction_id)
	for node_id in graph_result.node_ids:
		if int(node_id) > 0:
			_wire_visuals.ensure_junction_marker(int(node_id))

	_consume_wire_inventory(wire_cost)
	_cleanup_degree_zero_junctions()
	PlacementRejection.log_commit(
		inventory_before,
		_get_wire_inventory(),
		graph_result.edge_id,
	)
	_notify_topology_changed(graph_result)
	last_rejection_code = GraphOpResult.Code.OK
	last_draft_state = "idle"
	var from_cell: Vector3i = draft.start_cell
	var to_cell: Vector3i = draft.end_cell
	draft.reset()
	BugReportLogger.record_event(
		"WirePlaced",
		"from=%s to=%s" % [BugReportLogger.format_cell(from_cell), BugReportLogger.format_cell(to_cell)],
	)
	return graph_result


func resolve_delete_selection(mouse_world: Vector2) -> Dictionary:
	var snap := resolve_snap_target(mouse_world)
	var cell: Vector3i = snap["cell"]
	var incident_edges: Array[int] = []

	var interior_edge_id: int = _sim.graph.find_interior_wire_cell_edge_id(cell)
	if interior_edge_id != GridGraph.NOT_FOUND_ID:
		var distance: float = mouse_world.distance_to(_grid_to_world(cell))
		incident_edges = [interior_edge_id]
		PlacementRejection.log_delete_selection(
			mouse_world,
			cell,
			interior_edge_id,
			"interior_cell",
			distance,
			incident_edges,
		)
		return {
			"edge_id": interior_edge_id,
			"cell": cell,
			"selection_mode": "interior_cell",
			"distance": distance,
			"incident_edges": incident_edges,
		}

	var node = _sim.graph.get_node_at_cell(cell)
	if node != null and _is_infrastructure_node_kind(node.get_kind()):
		incident_edges = _collect_incident_edge_ids(node.get_id())

	var best_edge_id: int = GridGraph.NOT_FOUND_ID
	var best_distance: float = delete_segment_threshold_px + 1.0
	var segment_candidates: Array[int] = []
	var edge_ids_to_measure: Array[int] = (
		incident_edges if not incident_edges.is_empty() else _sim.graph.get_all_edge_ids()
	)

	for edge_id in edge_ids_to_measure:
		var edge = _sim.graph.get_edge(edge_id)
		if edge == null:
			continue
		var path: Array[Vector3i] = edge.get_grid_path()
		var threshold: float = delete_segment_threshold_px
		if edge.get_wire_type() == GridGraphEdge.WireType.POWER_LINE:
			threshold = power_line_hit_threshold_px
		var distance: float = WirePathGeometry.path_segment_distance(
			mouse_world,
			path,
			Callable(self, "_grid_to_world"),
		)
		if distance <= threshold:
			segment_candidates.append(edge_id)
			if distance < best_distance:
				best_distance = distance
				best_edge_id = edge_id

	if best_edge_id != GridGraph.NOT_FOUND_ID:
		if incident_edges.is_empty():
			incident_edges = segment_candidates.duplicate()
		PlacementRejection.log_delete_selection(
			mouse_world,
			cell,
			best_edge_id,
			"segment",
			best_distance,
			incident_edges,
		)
		return {
			"edge_id": best_edge_id,
			"cell": cell,
			"selection_mode": "segment",
			"distance": best_distance,
			"incident_edges": incident_edges,
		}

	PlacementRejection.log_delete_selection(
		mouse_world,
		cell,
		GridGraph.NOT_FOUND_ID,
		"none",
		-1.0,
		incident_edges,
	)
	return {
		"edge_id": GridGraph.NOT_FOUND_ID,
		"cell": cell,
		"selection_mode": "none",
		"distance": -1.0,
		"incident_edges": incident_edges,
	}


func preview_deletion_at_cell(cell: Vector3i) -> GraphOpResult:
	return preview_deletion_selection({
		"edge_id": _sim.graph.find_interior_wire_cell_edge_id(cell),
		"cell": cell,
		"selection_mode": "interior_cell",
	})


func preview_deletion_selection(selection: Dictionary) -> GraphOpResult:
	var selected_edge_id: int = selection.get("edge_id", GridGraph.NOT_FOUND_ID)
	if selected_edge_id == GridGraph.NOT_FOUND_ID:
		return GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"No logical edge at the selected position.",
		)

	var selected_ids: Array[int] = _sim.graph.collect_power_line_connection_edge_ids(selected_edge_id)
	if selected_ids.is_empty():
		selected_ids = [selected_edge_id]
	var removed_edges: Array[int] = _sim.graph.collect_orphan_edge_ids_after_removing(selected_ids)
	last_deletion_preview_edges = GraphOpResult.int_array_from(removed_edges)
	var orphan_edges: Array[int] = []
	for edge_id in removed_edges:
		if edge_id != selected_edge_id:
			orphan_edges.append(edge_id)
	PlacementRejection.log_delete_preview(selected_edge_id, removed_edges, orphan_edges)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "Deletion preview.")
	result.edge_id = selected_edge_id
	GraphOpResult.set_edge_ids(result, removed_edges)
	return result


func highlight_deletion_preview(cell: Vector3i) -> void:
	var edge_id: int = _sim.graph.find_interior_wire_cell_edge_id(cell)
	if edge_id == GridGraph.NOT_FOUND_ID:
		return
	var preview := preview_deletion_at_cell(cell)
	_apply_deletion_preview_highlight(preview)


func highlight_deletion_preview_selection(selection: Dictionary) -> void:
	var preview := preview_deletion_selection(selection)
	if preview == null or not preview.ok:
		return
	_apply_deletion_preview_highlight(preview)


func _apply_deletion_preview_highlight(preview: GraphOpResult) -> void:
	for edge_id in preview.edge_ids:
		highlight_logical_edge(edge_id)


func delete_connection_at_cell(cell: Vector3i) -> GraphOpResult:
	var edge_id: int = _sim.graph.find_interior_wire_cell_edge_id(cell)
	return delete_connection_selection({
		"edge_id": edge_id,
		"cell": cell,
		"selection_mode": "interior_cell" if edge_id != GridGraph.NOT_FOUND_ID else "none",
	})


func delete_connection_selection(selection: Dictionary) -> GraphOpResult:
	var cell: Vector3i = selection.get("cell", Vector3i.ZERO)
	if cell.z != BASE_LAYER:
		var layer_failure := GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Only BASE-layer wires can be deleted in Stage 2.",
		)
		PlacementRejection.log_delete_failure(cell, GridGraph.NOT_FOUND_ID, false, false, layer_failure)
		return layer_failure

	var edge_id: int = selection.get("edge_id", GridGraph.NOT_FOUND_ID)
	var has_binding: bool = _wire_visuals.edge_has_visual_binding(edge_id)
	var edge_exists: bool = edge_id != GridGraph.NOT_FOUND_ID and _sim.graph.has_edge(edge_id)
	if edge_id == GridGraph.NOT_FOUND_ID:
		var missing := GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"No logical edge at the selected position.",
		)
		PlacementRejection.log_delete_failure(cell, edge_id, has_binding, edge_exists, missing)
		return missing

	var preview := preview_deletion_selection(selection)
	if preview == null or not preview.ok:
		return preview if preview != null else GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"Deletion preview failed.",
		)
	return _dismantle_edge_ids(
		GraphOpResult.int_array_from(preview.edge_ids),
		edge_id,
		cell,
		"manual_delete",
	)


func dismantle_wire_routes_at_cell(cell: Vector3i, reason: String = "obstruction") -> GraphOpResult:
	if cell.z != BASE_LAYER:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Only BASE-layer wires can be dismantled.",
		)
	var edge_id: int = _resolve_wire_edge_id_at_cell(cell)
	if edge_id == GridGraph.NOT_FOUND_ID:
		purge_stale_wire_occupancy_at_cell(cell)
		return GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"No logical edge at the selected position.",
		)
	var preview := preview_deletion_selection({
		"edge_id": edge_id,
		"cell": cell,
		"selection_mode": "interior_cell",
	})
	if preview == null or not preview.ok:
		return preview if preview != null else GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"Dismantle preview failed.",
		)
	return _dismantle_edge_ids(
		GraphOpResult.int_array_from(preview.edge_ids),
		edge_id,
		cell,
		reason,
	)


func calculate_wire_refund_for_edges(edge_ids: Array[int]) -> Dictionary:
	var refunds: Dictionary = {}
	var seen: Dictionary = {}
	var seen_power_line_connections: Dictionary = {}
	for edge_id in edge_ids:
		if seen.has(edge_id):
			continue
		seen[edge_id] = true
		var edge = _sim.graph.get_edge(edge_id)
		if edge == null:
			continue
		var wire_type: int = int(edge.get_wire_type()) if edge.has_method("get_wire_type") else 0
		var path: Array = edge.get_grid_path()
		var cost: int = 0
		if wire_type == GridGraphEdge.WireType.POWER_LINE:
			var connection_id: int = (
				int(edge.get_connection_id()) if edge.has_method("get_connection_id") else edge_id
			)
			if seen_power_line_connections.has(connection_id):
				continue
			seen_power_line_connections[connection_id] = true
			cost = PowerLineCost.refund_for_edge(edge)
		else:
			cost = maxi(0, int(PathInterpolator.edge_length_cells(path, wire_type)))
		refunds[wire_type] = int(refunds.get(wire_type, 0)) + cost
	return refunds


func _dismantle_edge_ids(
	edges_to_remove: Array[int],
	trigger_edge_id: int,
	cell: Vector3i,
	reason: String,
) -> GraphOpResult:
	var edge_id: int = trigger_edge_id
	var has_binding: bool = _wire_visuals.edge_has_visual_binding(edge_id)
	var edge_exists: bool = edge_id != GridGraph.NOT_FOUND_ID and _sim.graph.has_edge(edge_id)
	var is_power_line: bool = false
	var trigger_edge = _sim.graph.get_edge(edge_id) if edge_id != GridGraph.NOT_FOUND_ID else null
	if trigger_edge != null and trigger_edge.has_method("get_wire_type"):
		is_power_line = int(trigger_edge.get_wire_type()) == GridGraphEdge.WireType.POWER_LINE
	if edge_id == GridGraph.NOT_FOUND_ID:
		return GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"No logical edge at the selected position.",
		)

	highlight_logical_edge(edge_id)

	var edge = _sim.graph.get_edge(edge_id)
	if edge == null:
		purge_stale_wire_occupancy_at_cell(cell)
		var edge_missing := GraphOpResult.failure(GraphOpResult.Code.EDGE_NOT_FOUND, "Edge missing.")
		PlacementRejection.log_delete_failure(cell, edge_id, has_binding, false, edge_missing)
		return edge_missing

	var unique_edges: Array[int] = []
	var seen_edges: Dictionary = {}
	for remove_edge_id in edges_to_remove:
		if seen_edges.has(remove_edge_id):
			continue
		seen_edges[remove_edge_id] = true
		unique_edges.append(remove_edge_id)

	var inventory_before: int = _get_wire_inventory()
	var refund_by_type: Dictionary = calculate_wire_refund_for_edges(unique_edges)
	var removed_edge_ids: Array[int] = []

	var occupancy_cells: Array[Vector3i] = [cell]
	for remove_edge_id in unique_edges:
		var occupancy_edge = _sim.graph.get_edge(remove_edge_id)
		if occupancy_edge == null:
			continue
		for occupancy_cell in _interior_cells_from_path(occupancy_edge.get_grid_path()):
			if occupancy_cell not in occupancy_cells:
				occupancy_cells.append(occupancy_cell)
		var occupancy_path: Array = occupancy_edge.get_grid_path()
		if not occupancy_path.is_empty():
			if occupancy_path[0] not in occupancy_cells:
				occupancy_cells.append(occupancy_path[0])
			if occupancy_path[occupancy_path.size() - 1] not in occupancy_cells:
				occupancy_cells.append(occupancy_path[occupancy_path.size() - 1])

	for remove_edge_id in unique_edges:
		_wire_visuals.destroy_edge_visuals(remove_edge_id)
		var remove_edge = _sim.graph.get_edge(remove_edge_id)
		if remove_edge == null:
			continue
		var remove_result = _sim.graph.remove_edge(remove_edge_id)
		if remove_result == null or not remove_result.ok:
			_set_wire_inventory(inventory_before)
			if remove_result != null:
				PlacementRejection.log_delete_failure(cell, edge_id, has_binding, false, remove_result)
			return remove_result if remove_result != null else GraphOpResult.failure(
				GraphOpResult.Code.EDGE_NOT_FOUND,
				"Edge removal returned no result.",
			)
		removed_edge_ids.append(remove_edge_id)

	_wire_visuals.rebuild_merged_standard_wire_visuals({})
	_grant_wire_refund(refund_by_type)
	_assert_removed_edges_match_preview(unique_edges, removed_edge_ids)
	_cleanup_degree_zero_junctions()
	_wire_visuals.purge_stale_power_line_visuals()
	for occupancy_cell in occupancy_cells:
		purge_stale_wire_occupancy_at_cell(occupancy_cell)
	PlacementRejection.log_delete_batch(
		edge_id,
		removed_edge_ids,
		inventory_before,
		_get_wire_inventory(),
	)
	_notify_topology_changed()
	wire_routes_dismantled.emit(removed_edge_ids, refund_by_type, reason)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "Edges removed.")
	result.edge_id = edge_id
	GraphOpResult.set_edge_ids(result, removed_edge_ids)
	if not removed_edge_ids.is_empty():
		var event_tag := "PowerLineRemoved" if is_power_line else "WireRemoved"
		BugReportLogger.record_event(event_tag, "cell=%s" % BugReportLogger.format_cell(cell))
	return result


func _resolve_wire_edge_id_at_cell(cell: Vector3i) -> int:
	var edge_id: int = _sim.graph.find_interior_wire_cell_edge_id(cell)
	if edge_id != GridGraph.NOT_FOUND_ID:
		return edge_id
	var node = _sim.graph.get_node_at_cell(cell)
	if node == null:
		return GridGraph.NOT_FOUND_ID
	for candidate_edge_id in _sim.graph.get_outgoing_edge_ids(node.get_id()):
		var candidate_edge = _sim.graph.get_edge(candidate_edge_id)
		if candidate_edge == null:
			continue
		var path: Array = candidate_edge.get_grid_path()
		if not path.is_empty() and (path[0] == cell or path[path.size() - 1] == cell):
			return candidate_edge_id
	for candidate_edge_id in _sim.graph.get_incoming_edge_ids(node.get_id()):
		var candidate_edge = _sim.graph.get_edge(candidate_edge_id)
		if candidate_edge == null:
			continue
		var path: Array = candidate_edge.get_grid_path()
		if not path.is_empty() and (path[0] == cell or path[path.size() - 1] == cell):
			return candidate_edge_id
	return GridGraph.NOT_FOUND_ID


func wire_path_contexts_for_edge(edge_id: int) -> Array:
	var edge = _sim.graph.get_edge(edge_id)
	if edge == null:
		return []
	return interior_path_contexts(edge.get_grid_path())


func highlight_logical_edge(edge_id: int) -> void:
	if _sim.binding != null:
		for wire in _sim.binding.get_edge_wires(edge_id):
			if wire != null and wire.has_method("loop_indication"):
				wire.loop_indication()
		var connector = _sim.binding.get_edge_direct_connector(edge_id)
		if connector != null and not (connector is Dictionary) and connector.has_method("loop_indication"):
			connector.loop_indication()
	var edge = _sim.graph.get_edge(edge_id)
	if edge == null:
		return
	if _sim.binding != null:
		for node_id in [edge.get_from_node_id(), edge.get_to_node_id()]:
			var entity = _sim.binding.get_entity(node_id)
			if entity != null and entity.has_method("loop_indication"):
				entity.loop_indication()


func _validate_draft(
	draft: PlacementDraft,
	preview_only: bool,
	log_rejections: bool = false,
) -> GraphOpResult:
	last_draft_state = "validating"
	var completeness := _validate_draft_completeness(draft, log_rejections)
	if completeness != null:
		return completeness

	_resolve_endpoints(draft)

	var path_check := _build_grid_path_with_reason(draft, log_rejections)
	if not path_check.ok:
		return path_check

	if draft.end_kind == PlacementDraft.EndpointKind.NONE:
		return _reject_draft(
			GraphOpResult.Code.INVALID_DESTINATION,
			"Draft has no valid destination endpoint.",
			draft,
			draft.get_ordered_path().size(),
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)

	var grid_path: Array[Vector3i] = path_check.grid_path
	var obstruction := _validate_path_entity_obstruction(draft, grid_path, log_rejections)
	if obstruction != null:
		return obstruction
	if _sim.graph.path_has_reverse_wire_overlap(grid_path):
		return _reject_draft(
			GraphOpResult.Code.REVERSE_WIRE_OVERLAP,
			"Wires cannot run in opposite directions along the same path.",
			draft,
			grid_path.size(),
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)
	var map_runtime = _map_runtime_for_terrain()
	if map_runtime != null and map_runtime.active and map_runtime.path_blocked_by_wires(grid_path):
		return _reject_draft(
			GraphOpResult.Code.INVALID_PATH,
			"Wire path blocked by terrain.",
			draft,
			grid_path.size(),
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)
	var transaction_kind := ""
	if _path_has_mid_wire_contacts(grid_path):
		transaction_kind = "auto_junctions"
	elif (
		draft.start_kind == PlacementDraft.EndpointKind.NODE
		and draft.end_kind == PlacementDraft.EndpointKind.NODE
	):
		transaction_kind = "node_to_node"
		var edge_result = _sim.graph.validate_add_edge(
			draft.start_node_id,
			draft.end_node_id,
			grid_path,
		)
		if edge_result == null or not edge_result.ok:
			return _wrap_graph_rejection(edge_result, draft, grid_path.size(), log_rejections)
	elif (
		draft.start_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR
		and draft.end_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR
	):
		transaction_kind = "wire_to_wire"
		var connect_result = _sim.graph.validate_connect_wire_interiors(
			draft.start_edge_id,
			draft.start_cell,
			draft.end_edge_id,
			draft.end_cell,
			grid_path,
		)
		if connect_result == null or not connect_result.ok:
			return _wrap_graph_rejection(connect_result, draft, grid_path.size(), log_rejections)
	elif (
		draft.start_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR
		and draft.end_kind == PlacementDraft.EndpointKind.NODE
	):
		transaction_kind = "wire_to_node"
		var split_result = _sim.graph.validate_split_and_add_edge(
			draft.start_edge_id,
			draft.start_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			draft.end_node_id,
			grid_path,
		)
		if split_result == null or not split_result.ok:
			return _wrap_graph_rejection(split_result, draft, grid_path.size(), log_rejections)
	elif (
		draft.start_kind == PlacementDraft.EndpointKind.NODE
		and draft.end_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR
	):
		transaction_kind = "node_to_wire"
		var merge_result = _sim.graph.validate_split_and_add_edge(
			draft.end_edge_id,
			draft.end_cell,
			GridGraph.SplitDirection.MERGE_IN,
			draft.start_node_id,
			grid_path,
		)
		if merge_result == null or not merge_result.ok:
			return _wrap_graph_rejection(merge_result, draft, grid_path.size(), log_rejections)
	else:
		return _reject_draft(
			GraphOpResult.Code.INVALID_PATH,
			"Unsupported endpoint pairing.",
			draft,
			grid_path.size(),
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)

	var temp_result := GraphOpResult.success(GraphOpResult.Code.OK, transaction_kind)
	GraphOpResult.set_grid_path(temp_result, grid_path)

	if not placement_debug_free_wires:
		var wire_cost: int = _wire_cost_for_transaction(draft, temp_result)
		if wire_cost > _get_wire_inventory():
			return _reject_draft(
				GraphOpResult.Code.INSUFFICIENT_WIRE,
				"Not enough wire in inventory.",
				draft,
				grid_path.size(),
				Vector3i.ZERO,
				GraphOpResult.RejectionDetail.OTHER,
				log_rejections,
			)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, transaction_kind)
	GraphOpResult.set_grid_path(result, grid_path)
	if preview_only:
		result.message = transaction_kind
	last_rejection_code = GraphOpResult.Code.OK
	last_draft_state = "ready"
	return result


func _validate_draft_completeness(
	draft: PlacementDraft,
	log_rejections: bool = false,
) -> GraphOpResult:
	if draft == null or not draft.is_active:
		return _reject_draft(
			GraphOpResult.Code.INCOMPLETE_DRAFT,
			"No active draft.",
			draft,
			0,
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)

	if draft.layer != BASE_LAYER:
		return _reject_draft(
			GraphOpResult.Code.UNSUPPORTED_LAYER,
			"Only BASE-layer placement is enabled.",
			draft,
			0,
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)

	if draft.start_kind == PlacementDraft.EndpointKind.NONE:
		return _reject_draft(
			GraphOpResult.Code.INVALID_START,
			"Draft has no valid start endpoint.",
			draft,
			0,
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)

	if draft.draft_cells.is_empty():
		return _reject_draft(
			GraphOpResult.Code.INCOMPLETE_DRAFT,
			"Draft has no path cells.",
			draft,
			0,
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)

	if not _has_movement_from_start(draft):
		return _reject_draft(
			GraphOpResult.Code.INCOMPLETE_DRAFT,
			"No movement away from the starting anchor.",
			draft,
			draft.get_ordered_path().size(),
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)

	return null


func _is_same_endpoint(draft: PlacementDraft) -> bool:
	if (
		draft.start_kind == PlacementDraft.EndpointKind.NODE
		and draft.end_kind == PlacementDraft.EndpointKind.NODE
	):
		return draft.start_node_id == draft.end_node_id
	if (
		draft.start_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR
		and draft.end_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR
	):
		return draft.start_edge_id == draft.end_edge_id and draft.start_cell == draft.end_cell
	return false


func _has_movement_from_start(draft: PlacementDraft) -> bool:
	var ordered := draft.get_ordered_path()
	if ordered.size() <= 1:
		return false
	if ordered.size() == 2 and ordered[0] == ordered[1]:
		return false
	return ordered[0] != ordered[ordered.size() - 1]


func _build_grid_path_with_reason(
	draft: PlacementDraft,
	log_rejections: bool = false,
) -> GraphOpResult:
	var path: Array[Vector3i] = []
	var seen_cells: Dictionary = {}
	var permissive_node_path := (
		draft.start_kind == PlacementDraft.EndpointKind.NODE
		and draft.end_kind == PlacementDraft.EndpointKind.NODE
		and _draft_path_reaches_end_anchor(draft)
	)

	if draft.start_kind == PlacementDraft.EndpointKind.NODE:
		var start_node = _sim.graph.get_node(draft.start_node_id)
		if start_node == null:
			return _reject_draft(
				GraphOpResult.Code.INVALID_START,
				"Start node was not found.",
				draft,
				0,
				Vector3i.ZERO,
				GraphOpResult.RejectionDetail.OTHER,
				log_rejections,
			)
		path.append(start_node.get_anchor_cell())
		seen_cells[path[0]] = true
	elif draft.start_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR:
		path.append(draft.start_cell)
		seen_cells[draft.start_cell] = true
	else:
		return _reject_draft(
			GraphOpResult.Code.INVALID_START,
			"Draft has no valid start endpoint.",
			draft,
			0,
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)

	for i in range(draft.draft_cells.size()):
		var cell: Vector3i = draft.draft_cells[i]
		if path.is_empty() or path[path.size() - 1] != cell:
			if (
				not permissive_node_path
				and not path.is_empty()
				and not PlacementDraft.is_cardinal_adjacent(path[path.size() - 1], cell)
			):
				return _reject_draft(
					GraphOpResult.Code.NON_CARDINAL_STEP,
					"Draft path contains a non-cardinal step.",
					draft,
					path.size(),
					cell,
					GraphOpResult.RejectionDetail.OTHER,
					log_rejections,
				)
			if seen_cells.has(cell):
				return _reject_draft(
					GraphOpResult.Code.REPEATED_PATH_CELL,
					"Draft path repeats a cell.",
					draft,
					path.size(),
					cell,
					GraphOpResult.RejectionDetail.OTHER,
					log_rejections,
				)
			path.append(cell)
			seen_cells[cell] = true

	if draft.end_kind == PlacementDraft.EndpointKind.NODE:
		var end_node = _sim.graph.get_node(draft.end_node_id)
		if end_node == null:
			return _reject_draft(
				GraphOpResult.Code.INVALID_DESTINATION,
				"Destination node was not found.",
				draft,
				path.size(),
				Vector3i.ZERO,
				GraphOpResult.RejectionDetail.OTHER,
				log_rejections,
			)
		var end_anchor = end_node.get_anchor_cell()
		if path[path.size() - 1] != end_anchor:
			if (
				not permissive_node_path
				and not PlacementDraft.is_cardinal_adjacent(path[path.size() - 1], end_anchor)
			):
				return _reject_draft(
					GraphOpResult.Code.NON_CARDINAL_STEP,
					"Destination anchor is not cardinally adjacent.",
					draft,
					path.size(),
					end_anchor,
					GraphOpResult.RejectionDetail.OTHER,
					log_rejections,
				)
			path.append(end_anchor)
	elif draft.end_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR:
		if path[path.size() - 1] != draft.end_cell:
			return _reject_draft(
				GraphOpResult.Code.INVALID_DESTINATION,
				"Destination wire interior was not reached.",
				draft,
				path.size(),
				draft.end_cell,
				GraphOpResult.RejectionDetail.OTHER,
				log_rejections,
			)

	if path.size() < 2:
		return _reject_draft(
			GraphOpResult.Code.PATH_TOO_SHORT,
			"Completed path is too short.",
			draft,
			path.size(),
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "Path built.")
	GraphOpResult.set_grid_path(result, path)
	return result


func _reject_draft(
	code: GraphOpResult.Code,
	message: String,
	draft: PlacementDraft,
	path_length: int,
	conflict_cell: Vector3i = Vector3i.ZERO,
	detail: GraphOpResult.RejectionDetail = GraphOpResult.RejectionDetail.OTHER,
	log_rejections: bool = false,
) -> GraphOpResult:
	var result := GraphOpResult.failure(code, message, detail)
	result.from_node_id = _draft_from_node_id(draft)
	result.to_node_id = _draft_to_node_id(draft)
	PlacementRejection.attach_draft_context_with_graph(result, draft, _sim.graph)
	if conflict_cell != Vector3i.ZERO:
		result.conflict_cell = conflict_cell
		result.has_conflict_cell = true
	last_rejection_code = code
	last_draft_state = "rejected"
	if log_rejections:
		PlacementRejection.log_rejection(result, path_length)
	return result


func _wrap_graph_rejection(
	result: GraphOpResult,
	draft: PlacementDraft,
	path_length: int,
	log_rejections: bool = false,
) -> GraphOpResult:
	if result == null:
		return _reject_draft(
			GraphOpResult.Code.INVALID_PATH,
			"Graph validation returned no result.",
			draft,
			path_length,
			Vector3i.ZERO,
			GraphOpResult.RejectionDetail.OTHER,
			log_rejections,
		)
	result.from_node_id = _draft_from_node_id(draft)
	result.to_node_id = _draft_to_node_id(draft)
	PlacementRejection.attach_draft_context_with_graph(result, draft, _sim.graph)
	if result.code == GraphOpResult.Code.CYCLE_DETECTED and result.from_node_id >= 0 and result.to_node_id >= 0:
		result.same_weak_component = _sim.graph.are_in_same_weak_component(
			result.from_node_id,
			result.to_node_id,
		)
	last_rejection_code = result.code
	last_draft_state = "rejected"
	if log_rejections:
		PlacementRejection.log_rejection(result, path_length)
	return result


func _attach_draft_endpoint_cells(result: GraphOpResult, draft: PlacementDraft) -> void:
	PlacementRejection.attach_draft_context_with_graph(result, draft, _sim.graph)


func _log_graph_rejection(result: GraphOpResult, _path_length: int) -> void:
	last_rejection_code = result.code
	last_draft_state = "rejected"


func _draft_from_node_id(draft: PlacementDraft) -> int:
	if draft == null:
		return -1
	if draft.start_kind == PlacementDraft.EndpointKind.NODE:
		return draft.start_node_id
	return -1


func _draft_to_node_id(draft: PlacementDraft) -> int:
	if draft == null:
		return -1
	if draft.end_kind == PlacementDraft.EndpointKind.NODE:
		return draft.end_node_id
	return -1


func _resolve_endpoints(draft: PlacementDraft) -> void:
	if draft.end_kind == PlacementDraft.EndpointKind.NODE and draft.end_node_id >= 0:
		var preset_end_node = _sim.graph.get_node(draft.end_node_id)
		if preset_end_node != null:
			draft.end_cell = preset_end_node.get_anchor_cell()
			return

	if draft.end_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR and draft.end_edge_id >= 0:
		return

	draft.end_kind = PlacementDraft.EndpointKind.NONE
	draft.end_node_id = -1
	draft.end_edge_id = -1
	draft.end_cell = Vector3i.ZERO

	if draft.draft_cells.is_empty():
		return

	var end_cell: Vector3i = draft.draft_cells[draft.draft_cells.size() - 1]
	draft.end_cell = end_cell

	var end_node = _sim.graph.get_node_at_cell(end_cell)
	if end_node != null:
		draft.end_kind = PlacementDraft.EndpointKind.NODE
		draft.end_node_id = end_node.get_id()
		return

	var end_edge_id = _sim.graph.find_interior_wire_cell_edge_id(end_cell)
	if end_edge_id != GridGraph.NOT_FOUND_ID:
		draft.end_kind = PlacementDraft.EndpointKind.WIRE_INTERIOR
		draft.end_edge_id = end_edge_id
		return

	draft.end_kind = PlacementDraft.EndpointKind.NONE


func _build_grid_path(draft: PlacementDraft) -> Array[Vector3i]:
	var path: Array[Vector3i] = []

	if draft.start_kind == PlacementDraft.EndpointKind.NODE:
		var start_node = _sim.graph.get_node(draft.start_node_id)
		if start_node == null:
			return path
		path.append(start_node.get_anchor_cell())
	elif draft.start_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR:
		path.append(draft.start_cell)
	else:
		return path

	for i in range(draft.draft_cells.size()):
		var cell: Vector3i = draft.draft_cells[i]
		if path.is_empty() or path[path.size() - 1] != cell:
			if not path.is_empty() and not PlacementDraft.is_cardinal_adjacent(path[path.size() - 1], cell):
				return []
			path.append(cell)

	if draft.end_kind == PlacementDraft.EndpointKind.NODE:
		var end_node = _sim.graph.get_node(draft.end_node_id)
		if end_node == null:
			return []
		var end_anchor = end_node.get_anchor_cell()
		if path[path.size() - 1] != end_anchor:
			if not PlacementDraft.is_cardinal_adjacent(path[path.size() - 1], end_anchor):
				return []
			path.append(end_anchor)
	elif draft.end_kind == PlacementDraft.EndpointKind.WIRE_INTERIOR:
		if path[path.size() - 1] != draft.end_cell:
			return path

	return path


func _interior_cells_from_path(path: Array[Vector3i]) -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	for i in range(1, path.size() - 1):
		cells.append(path[i])
	return cells


func _path_has_mid_wire_contacts(grid_path: Array[Vector3i]) -> bool:
	if grid_path.size() < 3:
		return false
	for i in range(1, grid_path.size() - 1):
		if _is_existing_wire_contact_cell(grid_path[i]):
			return true
	return false


func _is_existing_wire_contact_cell(cell: Vector3i) -> bool:
	if _sim == null or _sim.graph == null:
		return false
	var node = _sim.graph.get_node_at_cell(cell)
	if node != null:
		return node.get_kind() == GraphNodeKind.Kind.JUNCTION
	return _sim.graph.find_interior_wire_cell_edge_id(cell) != GridGraph.NOT_FOUND_ID


func _cells_share_existing_wire(a: Vector3i, b: Vector3i) -> bool:
	if not PlacementDraft.is_cardinal_adjacent(a, b):
		return false
	if _sim == null or _sim.graph == null:
		return false
	var edge_a: int = _sim.graph.find_interior_wire_cell_edge_id(a)
	var edge_b: int = _sim.graph.find_interior_wire_cell_edge_id(b)
	if edge_a != GridGraph.NOT_FOUND_ID and edge_a == edge_b:
		return true
	for edge_id in _sim.graph.find_edge_ids_containing_cell(a):
		var edge = _sim.graph.get_edge(edge_id)
		if edge == null:
			continue
		var path: Array[Vector3i] = edge.get_grid_path()
		for i in range(path.size() - 1):
			if (path[i] == a and path[i + 1] == b) or (path[i] == b and path[i + 1] == a):
				return true
	return false


func _auto_junction_waypoints(grid_path: Array[Vector3i]) -> Array[Vector3i]:
	var waypoints: Array[Vector3i] = []
	var seen: Dictionary = {}
	if grid_path.is_empty():
		return waypoints
	_append_unique_cell(waypoints, seen, grid_path[0])
	var i: int = 0
	while i < grid_path.size():
		if _is_existing_wire_contact_cell(grid_path[i]):
			var run_start: int = i
			while (
				i + 1 < grid_path.size()
				and _is_existing_wire_contact_cell(grid_path[i + 1])
				and _cells_share_existing_wire(grid_path[i], grid_path[i + 1])
			):
				i += 1
			_append_unique_cell(waypoints, seen, grid_path[run_start])
			_append_unique_cell(waypoints, seen, grid_path[i])
		i += 1
	_append_unique_cell(waypoints, seen, grid_path[grid_path.size() - 1])
	return waypoints


func _append_unique_cell(cells: Array[Vector3i], seen: Dictionary, cell: Vector3i) -> void:
	if seen.has(cell):
		return
	seen[cell] = true
	cells.append(cell)


func _subpath_between(
	grid_path: Array[Vector3i],
	from_cell: Vector3i,
	to_cell: Vector3i,
) -> Array[Vector3i]:
	var start_index: int = -1
	var end_index: int = -1
	for i in range(grid_path.size()):
		if start_index < 0 and grid_path[i] == from_cell:
			start_index = i
		if grid_path[i] == to_cell and start_index >= 0:
			end_index = i
	if start_index < 0 or end_index < 0 or end_index <= start_index:
		return [] as Array[Vector3i]
	return grid_path.slice(start_index, end_index + 1)


func _existing_edge_matches_path(from_node_id: int, to_node_id: int, path: Array[Vector3i]) -> bool:
	if _sim == null or _sim.graph == null:
		return false
	for edge_id in _sim.graph.get_outgoing_edge_ids(from_node_id):
		var edge = _sim.graph.get_edge(edge_id)
		if edge == null or edge.get_to_node_id() != to_node_id:
			continue
		var existing_path: Array[Vector3i] = edge.get_grid_path()
		if existing_path.size() != path.size():
			continue
		var matches := true
		for i in range(path.size()):
			if existing_path[i] != path[i]:
				matches = false
				break
		if matches:
			return true
	return false


func _commit_auto_junction_path(_draft: PlacementDraft, grid_path: Array[Vector3i]) -> GraphOpResult:
	var waypoints: Array[Vector3i] = _auto_junction_waypoints(grid_path)
	if waypoints.size() < 2:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Auto-junction path has no segments.",
		)

	var affected_edge_ids: Array[int] = []
	var junction_ids: Array[int] = []
	var added_edge_ids: Array[int] = []
	var primary_junction_id: int = -1

	for cell in waypoints:
		var edge_id: int = _sim.graph.find_interior_wire_cell_edge_id(cell)
		if edge_id == GridGraph.NOT_FOUND_ID:
			var existing_node = _sim.graph.get_node_at_cell(cell)
			if (
				existing_node != null
				and existing_node.get_kind() == GraphNodeKind.Kind.JUNCTION
				and existing_node.get_id() not in junction_ids
			):
				junction_ids.append(existing_node.get_id())
				if primary_junction_id < 0:
					primary_junction_id = existing_node.get_id()
			continue
		var split_result: GraphOpResult = _sim.graph.split_edge_preserving_id(edge_id, cell)
		if split_result == null or not split_result.ok:
			for added_id in added_edge_ids:
				_sim.graph.remove_edge(added_id)
			return split_result if split_result != null else GraphOpResult.failure(
				GraphOpResult.Code.INVALID_PATH,
				"Failed to split existing wire at %s." % str(cell),
			)
		_notify_topology_changed(split_result)
		for split_edge_id in split_result.edge_ids:
			if int(split_edge_id) not in affected_edge_ids:
				affected_edge_ids.append(int(split_edge_id))
		if split_result.junction_id > 0 and split_result.junction_id not in junction_ids:
			junction_ids.append(split_result.junction_id)
			if primary_junction_id < 0:
				primary_junction_id = split_result.junction_id

	for i in range(waypoints.size() - 1):
		var from_cell: Vector3i = waypoints[i]
		var to_cell: Vector3i = waypoints[i + 1]
		var from_node = _sim.graph.get_node_at_cell(from_cell)
		var to_node = _sim.graph.get_node_at_cell(to_cell)
		if from_node == null or to_node == null:
			for added_id in added_edge_ids:
				_sim.graph.remove_edge(added_id)
			return GraphOpResult.failure(
				GraphOpResult.Code.NODE_NOT_FOUND,
				"Missing junction node on auto-junction path.",
			)
		var subpath: Array[Vector3i] = _subpath_between(grid_path, from_cell, to_cell)
		if subpath.size() < 2:
			for added_id in added_edge_ids:
				_sim.graph.remove_edge(added_id)
			return GraphOpResult.failure(
				GraphOpResult.Code.PATH_TOO_SHORT,
				"Auto-junction segment is too short.",
			)
		if _existing_edge_matches_path(from_node.get_id(), to_node.get_id(), subpath):
			continue
		var add_result: GraphOpResult = _sim.graph.add_edge(
			from_node.get_id(),
			to_node.get_id(),
			subpath,
		)
		if add_result == null or not add_result.ok:
			for added_id in added_edge_ids:
				_sim.graph.remove_edge(added_id)
			return add_result if add_result != null else GraphOpResult.failure(
				GraphOpResult.Code.INVALID_PATH,
				"Failed to add auto-junction segment.",
			)
		added_edge_ids.append(add_result.edge_id)
		if add_result.edge_id not in affected_edge_ids:
			affected_edge_ids.append(add_result.edge_id)

	if added_edge_ids.is_empty() and junction_ids.is_empty():
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Auto-junction path created no new connections.",
		)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "auto_junctions")
	result.junction_id = primary_junction_id
	if not added_edge_ids.is_empty():
		result.edge_id = added_edge_ids[added_edge_ids.size() - 1]
	GraphOpResult.set_edge_ids(result, affected_edge_ids)
	GraphOpResult.set_node_ids(result, junction_ids)
	GraphOpResult.set_cycle_edge_ids(result, added_edge_ids)
	GraphOpResult.set_grid_path(result, grid_path)
	return result


func _finalize_auto_junction_visuals(graph_result: GraphOpResult) -> void:
	if graph_result == null:
		return
	for node_id in graph_result.node_ids:
		var node = _sim.graph.get_node(int(node_id))
		if node == null or node.get_kind() != GraphNodeKind.Kind.JUNCTION:
			continue
		_wire_visuals.convert_split_cell_to_junction(node.get_anchor_cell(), node.get_id())
	if graph_result.junction_id > 0:
		var primary = _sim.graph.get_node(graph_result.junction_id)
		if primary != null:
			_wire_visuals.convert_split_cell_to_junction(primary.get_anchor_cell(), primary.get_id())


func get_wire_network_visual():
	return _wire_visuals.get_wire_network_visual()


func destroy_incident_edge_visuals_for_node(node_id: int) -> void:
	_wire_visuals.destroy_incident_edge_visuals_for_node(node_id)


func refresh_edge_visuals_for_tests(edge_ids: Array) -> void:
	_wire_visuals.refresh_edge_visuals_for_tests(edge_ids)


func rebuild_visuals_from_graph() -> void:
	if _sim == null or _sim.graph == null or _wire_visuals == null:
		return
	var edge_ids: Array[int] = []
	var prepared: Array = []
	for edge_id_variant in _sim.graph.get_all_edge_ids():
		var edge_id: int = int(edge_id_variant)
		edge_ids.append(edge_id)
		var edge = _sim.graph.get_edge(edge_id)
		if edge == null:
			continue
		if _wire_visuals.is_power_line_edge(edge):
			continue
		if _wire_visuals.is_direct_connector_edge(edge.get_grid_path(), edge):
			continue
		var path: Array[Vector3i] = edge.get_grid_path()
		var interiors: Array[Vector3i] = _interior_cells_from_path(path)
		if interiors.is_empty():
			continue
		prepared.append_array(_wire_visuals.prepare_wire_instances(interiors, path))
	_wire_visuals.refresh_edge_visuals(edge_ids, -1, prepared)
	for node_id in _sim.graph.get_all_node_ids():
		var node = _sim.graph.get_node(node_id)
		if node != null and node.get_kind() == GraphNodeKind.Kind.JUNCTION:
			_wire_visuals.ensure_junction_marker(node_id)


func dismantle_incident_edges_for_node(node_id: int, reason: String = "sink_demolished") -> void:
	if _sim == null or _sim.graph == null or not _sim.graph.has_node(node_id):
		return
	var guard: int = 0
	while guard < 64:
		guard += 1
		var incident_edges := _collect_incident_edge_ids(node_id)
		if incident_edges.is_empty():
			break
		var edge_id: int = incident_edges[0]
		if not _sim.graph.has_edge(edge_id):
			continue
		var edge = _sim.graph.get_edge(edge_id)
		if edge == null:
			continue
		var path: Array = edge.get_grid_path()
		var anchor_cell: Vector3i = Vector3i.ZERO
		if not path.is_empty():
			anchor_cell = path[0]
		else:
			var node = _sim.graph.get_node(node_id)
			if node != null:
				anchor_cell = node.get_anchor_cell()
		var preview := preview_deletion_selection({
			"edge_id": edge_id,
			"cell": anchor_cell,
			"selection_mode": "node_incident",
		})
		if preview == null or not preview.ok:
			var fallback_refund: Dictionary = calculate_wire_refund_for_edges([edge_id])
			_wire_visuals.destroy_edge_visuals(edge_id)
			if _sim.graph.has_edge(edge_id):
				_sim.graph.remove_edge(edge_id)
			_wire_visuals.rebuild_merged_standard_wire_visuals({})
			_grant_wire_refund(fallback_refund)
			continue
		var result := _dismantle_edge_ids(
			GraphOpResult.int_array_from(preview.edge_ids),
			edge_id,
			anchor_cell,
			reason,
		)
		if result == null or not result.ok:
			var fallback_refund: Dictionary = calculate_wire_refund_for_edges([edge_id])
			_wire_visuals.destroy_edge_visuals(edge_id)
			if _sim.graph.has_edge(edge_id):
				_sim.graph.remove_edge(edge_id)
			_wire_visuals.rebuild_merged_standard_wire_visuals({})
			_grant_wire_refund(fallback_refund)


func _log_split_edge_states(edge_ids: Array[int]) -> void:
	for edge_id in edge_ids:
		var edge = _sim.graph.get_edge(edge_id)
		if edge == null:
			continue
		var path: Array[Vector3i] = edge.get_grid_path()
		var interior_count: int = _interior_cells_from_path(path).size()
		var bound_wire_count: int = 0
		var direct_connector: bool = false
		if _sim.binding != null:
			bound_wire_count = _sim.binding.get_edge_wires(edge_id).size()
			direct_connector = _sim.binding.has_edge_direct_connector(edge_id)
		print(
			"[SplitEdgeState] edge_id=%d from=%d to=%d path=%s interior_count=%d bound_wire_count=%d direct_connector=%s graph_edge_exists=%s"
			% [
				edge_id,
				edge.get_from_node_id(),
				edge.get_to_node_id(),
				str(path),
				interior_count,
				bound_wire_count,
				str(direct_connector).to_lower(),
				str(_sim.graph.has_edge(edge_id)).to_lower(),
			]
		)


func edge_has_direct_connector(edge_id: int) -> bool:
	return _sim.binding != null and _sim.binding.has_edge_direct_connector(edge_id)


func edge_interior_count(edge_id: int) -> int:
	var edge = _sim.graph.get_edge(edge_id)
	if edge == null:
		return -1
	return _interior_cells_from_path(edge.get_grid_path()).size()


func _collect_incident_edge_ids(node_id: int) -> Array[int]:
	var edge_ids: Array[int] = []
	for edge_id in _sim.graph.get_outgoing_edge_ids(node_id):
		if edge_id not in edge_ids:
			edge_ids.append(edge_id)
	for edge_id in _sim.graph.get_incoming_edge_ids(node_id):
		if edge_id not in edge_ids:
			edge_ids.append(edge_id)
	return edge_ids


func _is_infrastructure_node_kind(kind: int) -> bool:
	return kind in [
		GraphNodeKind.Kind.GENERATOR,
		GraphNodeKind.Kind.SINK,
		GraphNodeKind.Kind.TRANSFORMER,
		GraphNodeKind.Kind.JUNCTION,
		GraphNodeKind.Kind.POWER_LINE_TOWER,
	]


func _assert_removed_edges_match_preview(preview_edges: Array[int], removed_edges: Array[int]) -> void:
	for edge_id in preview_edges:
		if edge_id not in removed_edges:
			push_error(
				"Deletion removed edge set mismatch: preview missing edge %d in %s"
				% [edge_id, str(removed_edges)]
			)
	for edge_id in removed_edges:
		if edge_id not in preview_edges:
			push_error(
				"Deletion removed edge set mismatch: removed edge %d was not in preview %s"
				% [edge_id, str(preview_edges)]
			)


func _cleanup_degree_zero_junctions() -> void:
	for node_id in _sim.graph.get_all_node_ids():
		_try_remove_degree_zero_junction(node_id)


func _cleanup_degree_zero_junctions_for(node_ids: Array) -> void:
	for node_id in node_ids:
		_try_remove_degree_zero_junction(node_id)


func _try_remove_degree_zero_junction(node_id: int) -> void:
	var node = _sim.graph.get_node(node_id)
	if node == null:
		return
	if node.get_kind() == GraphNodeKind.Kind.POWER_LINE_TOWER:
		_power_line_placement.try_remove_degree_zero_tower(node_id)
		return
	if node.get_kind() != GraphNodeKind.Kind.JUNCTION:
		return
	if (
		_sim.graph.get_outgoing_edge_ids(node_id).size() > 0
		or _sim.graph.get_incoming_edge_ids(node_id).size() > 0
	):
		return
	var entity = _sim.binding.get_entity(node_id)
	if entity != null:
		_wire_visuals.free_bound_entity_visual(node_id)
	_sim.binding.unbind_node(node_id)
	var junction_cell: Vector3i = node.get_anchor_cell()
	_sim.graph.remove_node(node_id)
	purge_stale_wire_occupancy_at_cell(junction_cell)


func purge_stale_wire_occupancy_at_cell(cell: Vector3i) -> void:
	if _sim != null and _sim.graph != null:
		_sim.graph.clear_interior_cell_if_unowned(cell)
		if _cell_has_live_wire_or_building(cell):
			return
	if _is_headless():
		test_spatial_grid.erase(_cell_key(cell))
		return
	var grid_manager = _get_grid_manager()
	if grid_manager == null:
		return
	if grid_manager.has_method("clear_wire_occupancy_at_cell"):
		grid_manager.clear_wire_occupancy_at_cell(cell)


func _cell_has_live_wire_or_building(cell: Vector3i) -> bool:
	if _sim == null or _sim.graph == null:
		return false
	if _sim.graph.find_interior_wire_cell_edge_id(cell) != GridGraph.NOT_FOUND_ID:
		return true
	var node = _sim.graph.get_node_at_cell(cell)
	if node == null:
		return false
	if node.get_kind() != GraphNodeKind.Kind.JUNCTION:
		return true
	return (
		_sim.graph.get_outgoing_edge_ids(node.get_id()).size() > 0
		or _sim.graph.get_incoming_edge_ids(node.get_id()).size() > 0
	)


func _is_cell_available_for_new_wire(cell: Vector3i) -> bool:
	if _is_headless():
		return not test_spatial_grid.has(_cell_key(cell))
	var grid_manager = _get_grid_manager()
	if grid_manager == null:
		return false
	var in_bounds: bool = (
		grid_manager.is_base_cell_in_bounds(cell)
		if grid_manager.has_method("is_base_cell_in_bounds")
		else grid_manager.grid.has(cell)
	)
	if not in_bounds:
		return false
	var map_runtime = _map_runtime_for_terrain()
	if map_runtime != null and map_runtime.active and map_runtime.is_outside_playable_grid(Vector2i(cell.x, cell.y)):
		return false
	if map_runtime != null and map_runtime.active and map_runtime.blocks_wire(Vector2i(cell.x, cell.y)):
		return false
	return true


func _get_wire_inventory() -> int:
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		return _sim.upgrade_service.get_wire_length_available()
	return 0


func _set_wire_inventory(value: int) -> void:
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		var inventory = _sim.upgrade_service.inventory
		inventory.standard_wire_length = value
		inventory.inventory_changed.emit()


func _consume_wire_inventory(amount: int) -> void:
	if placement_debug_free_wires or amount <= 0:
		return
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		_sim.upgrade_service.inventory.consume_wire_length(amount)


func _grant_wire_refund(refund_by_type: Dictionary) -> void:
	for wire_type_key in refund_by_type.keys():
		var amount: int = int(refund_by_type[wire_type_key])
		var wire_type: int = int(wire_type_key)
		if wire_type == GridGraphEdge.WireType.POWER_LINE:
			_grant_power_line_inventory(amount)
		else:
			_grant_wire_inventory(amount, wire_type)


func _grant_wire_inventory(amount: int, _wire_type: int = 0) -> void:
	if amount <= 0:
		return
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		_sim.upgrade_service.inventory.grant_wire_length(amount)


func _get_grid_manager():
	var tree = Engine.get_main_loop()
	if tree is SceneTree:
		return tree.root.get_node_or_null("GridManager")
	return null


func _grid_to_world(cell: Vector3i) -> Vector2:
	var grid_manager = _get_grid_manager()
	if grid_manager != null:
		return grid_manager.grid_to_world(cell)
	return Vector2(cell.x * 64.0, cell.y * 64.0)


func _world_to_grid(mouse_world: Vector2) -> Vector3i:
	var grid_manager = _get_grid_manager()
	if grid_manager != null:
		return grid_manager.world_to_grid(mouse_world, BASE_LAYER)
	return Vector3i(
		int(floor(mouse_world.x / 64.0 + 0.5)),
		int(floor(mouse_world.y / 64.0 + 0.5)),
		BASE_LAYER,
	)


func _cell_key(cell: Vector3i) -> String:
	return "%d,%d,%d" % [cell.x, cell.y, cell.z]


func _rollback_graph_commit(graph_result: GraphOpResult, transaction_kind: String) -> void:
	if transaction_kind == "node_to_node" and graph_result.edge_id > 0:
		_sim.graph.remove_edge(graph_result.edge_id)
	elif transaction_kind == "auto_junctions":
		for edge_id in graph_result.cycle_edge_ids:
			_sim.graph.remove_edge(edge_id)
	elif graph_result.edge_ids.size() >= 3:
		for edge_id in graph_result.edge_ids:
			_sim.graph.remove_edge(edge_id)


func _are_adjacent(a: Vector3i, b: Vector3i) -> bool:
	return PlacementDraft.is_cardinal_adjacent(a, b)


func _notify_topology_changed(graph_result = null) -> void:
	if _sim == null or typeof(_sim) == TYPE_DICTIONARY:
		return
	if _sim.has_method("notify_topology_changed"):
		_sim.notify_topology_changed(graph_result)


func reset_for_run() -> void:
	last_rejection_code = GraphOpResult.Code.OK
	last_draft_state = "idle"
	last_deletion_preview_edges.clear()


func clear_all_run_visuals() -> void:
	_wire_visuals.clear_all_run_visuals()


func can_begin_power_line_at(cell: Vector3i) -> bool:
	return _power_line_placement.can_begin_at(cell)


func begin_power_line_draft(cell: Vector3i) -> PowerLineDraft:
	return _power_line_placement.begin_draft(cell)


func cancel_power_line_draft(_draft: PowerLineDraft) -> void:
	_power_line_placement.cancel_draft(_draft)


func get_power_line_preview_state(draft: PowerLineDraft, end_cell: Vector3i) -> Dictionary:
	return _power_line_placement.get_preview_state(draft, end_cell)


func preview_power_line_commit(draft: PowerLineDraft, end_cell: Vector3i) -> GraphOpResult:
	return _power_line_placement.preview_commit(draft, end_cell)


func commit_power_line_draft(draft: PowerLineDraft, end_cell: Vector3i) -> GraphOpResult:
	return _power_line_placement.commit_draft(draft, end_cell)


func place_authored_power_line(from_cell: Vector3i, to_cell: Vector3i) -> GraphOpResult:
	var was_free: bool = placement_debug_free_wires
	placement_debug_free_wires = true
	var draft: PowerLineDraft = begin_power_line_draft(from_cell)
	var result: GraphOpResult = commit_power_line_draft(draft, to_cell)
	if result == null or not result.ok:
		cancel_power_line_draft(draft)
	placement_debug_free_wires = was_free
	return result if result != null else GraphOpResult.failure(
		GraphOpResult.Code.INVALID_PATH,
		"Authored power line placement failed.",
	)


func _get_power_line_inventory() -> int:
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		return _sim.upgrade_service.get_power_line_available()
	return 0


func _consume_power_line_inventory(amount: int) -> void:
	if placement_debug_free_wires or amount <= 0:
		return
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		_sim.upgrade_service.inventory.consume_power_line(amount)


func _grant_power_line_inventory(amount: int) -> void:
	if amount <= 0:
		return
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		_sim.upgrade_service.inventory.grant_power_line(amount)


func _map_runtime():
	var tree := Engine.get_main_loop()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("/root/MapRuntime")


func _map_runtime_for_terrain():
	if _is_headless():
		return null
	return _map_runtime()


func _draft_path_reaches_end_anchor(draft: PlacementDraft) -> bool:
	if draft.end_kind != PlacementDraft.EndpointKind.NODE or draft.end_node_id < 0:
		return false
	var end_node = _sim.graph.get_node(draft.end_node_id)
	if end_node == null:
		return false
	var end_anchor: Vector3i = end_node.get_anchor_cell()
	if draft.draft_cells.is_empty():
		return false
	return draft.draft_cells[draft.draft_cells.size() - 1] == end_anchor
