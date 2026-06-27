extends RefCounted
## Wire placement drafts, graph commits, and visual attachment.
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
const EdgeDirectConnector = preload("edge_direct_connector.gd")
const VisualLayers = preload("../visual/visual_layers.gd")

const PathInterpolator = preload("packet/path_interpolator.gd")

var _sim
var test_spatial_grid: Dictionary = {}
var test_wire_inventory: int = -1
var placement_debug_free_wires: bool = false
var snap_threshold_px: float = PlacementSnap.DEFAULT_THRESHOLD_PX
var delete_segment_threshold_px: float = PlacementSnap.DEFAULT_THRESHOLD_PX
var last_rejection_code: GraphOpResult.Code = GraphOpResult.Code.OK
var last_draft_state: String = "idle"
var last_deletion_preview_edges: Array[int] = []


func _init(level_simulation) -> void:
	_sim = level_simulation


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
	last_rejection_code = GraphOpResult.Code.OK
	return draft.try_extend_to(cell)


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
	var blocked_endpoint := Vector3i.ZERO
	if can_append_end and not placement_debug_free_wires:
		if _would_exceed_inventory_after_extend(draft, proposed_end):
			blocked_by_inventory = true
			blocked_endpoint = proposed_end
	return {
		"path_cells": path_cells,
		"proposed_endpoint": proposed_end if can_append_end else Vector3i.ZERO,
		"blocked_endpoint": blocked_endpoint,
		"blocked_by_inventory": blocked_by_inventory,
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
	if test_wire_inventory >= 0:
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
	var prepared_wires := _prepare_wire_instances(billable_cells, grid_path)
	if prepared_wires.size() != billable_cells.size():
		_free_prepared_wires(prepared_wires)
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
				_free_prepared_wires(prepared_wires)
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
				_free_prepared_wires(prepared_wires)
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
				_free_prepared_wires(prepared_wires)
				return preview_connect
			graph_result = _sim.graph.connect_wire_interiors(
				draft.start_edge_id,
				draft.start_cell,
				draft.end_edge_id,
				draft.end_cell,
				grid_path,
			)
		_:
			_free_prepared_wires(prepared_wires)
			return GraphOpResult.failure(
				GraphOpResult.Code.INVALID_PATH,
				"Unsupported placement transaction.",
			)

	if not graph_result.ok:
		_free_prepared_wires(prepared_wires)
		return graph_result

	var affected_edge_ids: Array[int] = []
	if graph_result.edge_ids.is_empty():
		affected_edge_ids = GraphOpResult.int_array_from([graph_result.edge_id])
	else:
		affected_edge_ids = GraphOpResult.int_array_from(graph_result.edge_ids)

	if not _attach_prepared_wires(prepared_wires, billable_cells, grid_path, graph_result):
		_rollback_graph_commit(graph_result, transaction_kind)
		_free_prepared_wires(prepared_wires)
		_set_wire_inventory(inventory_before)
		return GraphOpResult.failure(
			GraphOpResult.Code.PATH_CELL_CONFLICT,
			"Failed to attach wire visuals.",
		)

	if transaction_kind in ["wire_to_node", "node_to_wire", "wire_to_wire"]:
		_finalize_split_visuals(transaction_kind, draft, graph_result)
	_refresh_edge_visuals(affected_edge_ids, graph_result.edge_id, prepared_wires)
	if transaction_kind in ["wire_to_node", "node_to_wire", "wire_to_wire"]:
		_log_split_edge_states(affected_edge_ids)
	if graph_result.junction_id > 0 and _needs_junction_marker(graph_result.junction_id):
		if test_wire_inventory >= 0:
			var junction_node = _sim.graph.get_node(graph_result.junction_id)
			if junction_node != null:
				test_spatial_grid[_cell_key(junction_node.get_anchor_cell())] = {"kind": "junction"}
		else:
			_spawn_junction_marker(graph_result.junction_id)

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
	draft.reset()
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
		var distance: float = WirePathGeometry.path_segment_distance(
			mouse_world,
			path,
			Callable(self, "_grid_to_world"),
		)
		if distance <= delete_segment_threshold_px:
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

	var selected_ids: Array[int] = [selected_edge_id]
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
	var has_binding: bool = _edge_has_visual_binding(edge_id)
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
	for edge_id in edge_ids:
		if seen.has(edge_id):
			continue
		seen[edge_id] = true
		var edge = _sim.graph.get_edge(edge_id)
		if edge == null:
			continue
		var wire_type: int = int(edge.get_wire_type()) if edge.has_method("get_wire_type") else 0
		var path: Array = edge.get_grid_path()
		var cost: int = maxi(0, int(PathInterpolator.edge_length_cells(path)))
		refunds[wire_type] = int(refunds.get(wire_type, 0)) + cost
	return refunds


func _dismantle_edge_ids(
	edges_to_remove: Array[int],
	trigger_edge_id: int,
	cell: Vector3i,
	reason: String,
) -> GraphOpResult:
	var edge_id: int = trigger_edge_id
	var has_binding: bool = _edge_has_visual_binding(edge_id)
	var edge_exists: bool = edge_id != GridGraph.NOT_FOUND_ID and _sim.graph.has_edge(edge_id)
	if edge_id == GridGraph.NOT_FOUND_ID:
		return GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"No logical edge at the selected position.",
		)

	highlight_logical_edge(edge_id)

	var edge = _sim.graph.get_edge(edge_id)
	if edge == null:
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

	for remove_edge_id in unique_edges:
		var remove_edge = _sim.graph.get_edge(remove_edge_id)
		if remove_edge == null:
			continue
		_destroy_edge_visuals(remove_edge_id)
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

	_grant_wire_refund(refund_by_type)
	_assert_removed_edges_match_preview(unique_edges, removed_edge_ids)
	_cleanup_degree_zero_junctions()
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

	var path_check := _build_grid_path_with_reason(draft, log_rejections)
	if not path_check.ok:
		return path_check

	var grid_path: Array[Vector3i] = path_check.grid_path
	var transaction_kind := ""

	if (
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
			if not path.is_empty() and not PlacementDraft.is_cardinal_adjacent(path[path.size() - 1], cell):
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
			if not PlacementDraft.is_cardinal_adjacent(path[path.size() - 1], end_anchor):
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


func _prepare_wire_instances(interior_cells: Array[Vector3i], grid_path: Array[Vector3i]) -> Array:
	if test_wire_inventory >= 0:
		var prepared: Array = []
		for cell in interior_cells:
			if not _is_cell_available_for_new_wire(cell):
				return []
			prepared.append({"wire": null, "cell": cell})
		return prepared

	var wires: Array = []
	for i in range(interior_cells.size()):
		var cell: Vector3i = interior_cells[i]
		if not _is_cell_available_for_new_wire(cell):
			_free_prepared_wires(wires)
			return []
		var grid_manager = _get_grid_manager()
		if grid_manager == null or grid_manager.WireScene == null:
			_free_prepared_wires(wires)
			return []
		var wire = grid_manager.WireScene.instantiate()
		var path_index := grid_path.find(cell)
		var prev_cell: Vector3i = grid_path[path_index - 1]
		var next_cell: Vector3i = grid_path[path_index + 1]
		wire.set_path_context(prev_cell, next_cell)
		wires.append({"wire": wire, "cell": cell})
	return wires


func _attach_prepared_wires(
	prepared_wires: Array,
	interior_cells: Array[Vector3i],
	grid_path: Array[Vector3i],
	graph_result: GraphOpResult,
) -> bool:
	if test_wire_inventory >= 0:
		for entry in prepared_wires:
			var cell: Vector3i = entry["cell"]
			if test_spatial_grid.has(_cell_key(cell)):
				return false
			test_spatial_grid[_cell_key(cell)] = {"kind": "wire"}
		return true

	for entry in prepared_wires:
		var wire = entry["wire"]
		var cell: Vector3i = entry["cell"]
		var grid_manager = _get_grid_manager()
		if grid_manager == null or grid_manager.get_infrastructure(cell) != null:
			return false
		wire.grid_position = cell
		grid_manager.add_entity(cell, wire)
		wire.set_path_context(
			grid_path[grid_path.find(cell) - 1],
			grid_path[grid_path.find(cell) + 1],
		)
		wire.update_visuals()
	return true


func _bind_edge_visuals(
	affected_edge_ids: Array[int],
	graph_result: GraphOpResult,
	prepared_wires: Array,
	_grid_path: Array[Vector3i],
) -> void:
	_refresh_edge_visuals(affected_edge_ids, graph_result.edge_id, prepared_wires)


func _refresh_edge_visuals(
	affected_edge_ids: Array[int],
	_new_edge_id: int,
	prepared_wires: Array,
) -> void:
	if test_wire_inventory >= 0:
		for edge_id in affected_edge_ids:
			var edge = _sim.graph.get_edge(edge_id)
			if edge == null:
				continue
			if _is_direct_connector_edge(edge.get_grid_path()):
				_bind_direct_connector_stub(edge_id, edge.get_grid_path())
			else:
				_sim.binding.bind_edge_direct_connector(edge_id, null)
				_sim.binding.bind_edge_wires(edge_id, [])
		return

	var prepared_by_cell: Dictionary = {}
	for entry in prepared_wires:
		var wire_cell: Vector3i = entry["cell"]
		prepared_by_cell[_cell_key(wire_cell)] = entry["wire"]

	for edge_id in affected_edge_ids:
		var edge = _sim.graph.get_edge(edge_id)
		if edge == null:
			continue
		_rebind_edge_visuals(edge_id, edge.get_grid_path(), prepared_by_cell)


func _rebind_edge_visuals(
	edge_id: int,
	path: Array[Vector3i],
	prepared_by_cell: Dictionary = {},
) -> void:
	if _is_direct_connector_edge(path):
		_destroy_edge_wire_visuals(edge_id)
		_spawn_or_refresh_direct_connector(edge_id, path)
		return

	_destroy_edge_direct_connector_visual(edge_id)
	var edge = _sim.graph.get_edge(edge_id)
	var wires: Array = []
	for i in range(1, path.size() - 1):
		var cell := path[i]
		var prev_cell: Vector3i = path[i - 1]
		var next_cell: Vector3i = path[i + 1]
		var grid_manager = _get_grid_manager()
		var wire = prepared_by_cell.get(_cell_key(cell))
		if wire == null and grid_manager != null:
			wire = grid_manager.get_infrastructure(cell)
		if wire is Node2D and wire.has_method("set_path_context"):
			wire.set_path_context(prev_cell, next_cell)
			VisualLayers.apply_wire_root(wire)
			wire.update_visuals()
			wires.append(wire)
	if _sim.binding != null:
		_sim.binding.bind_edge_wires(edge_id, wires)


func _is_direct_connector_edge(path: Array[Vector3i]) -> bool:
	return path.size() == 2


func _spawn_or_refresh_direct_connector(edge_id: int, path: Array[Vector3i]) -> void:
	if path.size() < 2:
		return
	var from_cell: Vector3i = path[0]
	var to_cell: Vector3i = path[path.size() - 1]
	if test_wire_inventory >= 0:
		_bind_direct_connector_stub(edge_id, path)
		return

	var grid_manager = _get_grid_manager()
	var grid_to_world := Callable(self, "_grid_to_world")
	if grid_manager != null and grid_manager.has_method("grid_to_world"):
		grid_to_world = Callable(grid_manager, "grid_to_world")

	var existing = _sim.binding.get_edge_direct_connector(edge_id) if _sim.binding != null else null
	if existing != null and not (existing is Dictionary) and existing.has_method("configure"):
		if grid_manager != null and existing.get_parent() == null:
			grid_manager.add_child(existing)
		existing.configure(edge_id, from_cell, to_cell, grid_to_world)
		return

	var connector = EdgeDirectConnector.new()
	connector.name = "DirectConnector_%d" % edge_id
	if grid_manager != null:
		grid_manager.add_child(connector)
	connector.configure(edge_id, from_cell, to_cell, grid_to_world)
	if _sim.binding != null:
		_sim.binding.bind_edge_direct_connector(edge_id, connector)
		_sim.binding.bind_edge_wires(edge_id, [])


func _bind_direct_connector_stub(edge_id: int, path: Array[Vector3i]) -> void:
	if _sim.binding == null:
		return
	_sim.binding.bind_edge_direct_connector(edge_id, {
		"kind": "direct_connector",
		"from": path[0],
		"to": path[path.size() - 1],
	})
	_sim.binding.bind_edge_wires(edge_id, [])


func _destroy_edge_direct_connector_visual(edge_id: int) -> void:
	if _sim.binding == null:
		return
	var connector = _sim.binding.get_edge_direct_connector(edge_id)
	if connector == null:
		return
	if connector is Dictionary:
		_sim.binding.bind_edge_direct_connector(edge_id, null)
		return
	if connector is Node:
		var grid_manager = _get_grid_manager()
		if grid_manager != null and connector.get_parent() == grid_manager:
			grid_manager.remove_child(connector)
		connector.queue_free()
	_sim.binding.bind_edge_direct_connector(edge_id, null)


func _destroy_edge_wire_visuals(edge_id: int) -> void:
	if _sim.binding == null:
		return
	for wire in _sim.binding.get_edge_wires(edge_id):
		if wire == null:
			continue
		var grid_manager = _get_grid_manager()
		if grid_manager != null:
			grid_manager.remove_entity(wire)
			grid_manager.remove_child(wire)
		wire.queue_free()
	_sim.binding.bind_edge_wires(edge_id, [])


func destroy_incident_edge_visuals_for_node(node_id: int) -> void:
	if _sim == null or _sim.graph == null:
		return
	var edge_ids: Array[int] = []
	edge_ids.append_array(_sim.graph.get_outgoing_edge_ids(node_id))
	edge_ids.append_array(_sim.graph.get_incoming_edge_ids(node_id))
	var seen: Dictionary = {}
	for edge_id in edge_ids:
		if seen.has(edge_id):
			continue
		seen[edge_id] = true
		_destroy_edge_wire_visuals(edge_id)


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


func refresh_edge_visuals_for_tests(edge_ids: Array) -> void:
	var typed_ids: Array[int] = []
	for edge_id in edge_ids:
		typed_ids.append(int(edge_id))
	_refresh_edge_visuals(typed_ids, -1, [])


func _edge_has_visual_binding(edge_id: int) -> bool:
	if edge_id == GridGraph.NOT_FOUND_ID or _sim.binding == null:
		return false
	return (
		not _sim.binding.get_edge_wires(edge_id).is_empty()
		or _sim.binding.has_edge_direct_connector(edge_id)
	)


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


func _finalize_split_visuals(
	transaction_kind: String,
	draft: PlacementDraft,
	graph_result: GraphOpResult,
) -> void:
	var old_edge_id := GridGraph.NOT_FOUND_ID
	var split_cell := Vector3i.ZERO
	if transaction_kind == "wire_to_node":
		old_edge_id = draft.start_edge_id
		split_cell = draft.start_cell
	elif transaction_kind == "node_to_wire":
		old_edge_id = draft.end_edge_id
		split_cell = draft.end_cell
	elif transaction_kind == "wire_to_wire":
		_sim.binding.unbind_edge(draft.start_edge_id)
		if draft.start_edge_id != draft.end_edge_id:
			_sim.binding.unbind_edge(draft.end_edge_id)
		var start_junction = _sim.graph.get_node_at_cell(draft.start_cell)
		var end_junction = _sim.graph.get_node_at_cell(draft.end_cell)
		if start_junction != null:
			_convert_split_cell_to_junction(draft.start_cell, start_junction.get_id())
		if end_junction != null:
			_convert_split_cell_to_junction(draft.end_cell, end_junction.get_id())
		return
	else:
		return

	_sim.binding.unbind_edge(old_edge_id)
	if graph_result.junction_id > 0:
		_convert_split_cell_to_junction(split_cell, graph_result.junction_id)


func _convert_split_cell_to_junction(cell: Vector3i, junction_id: int) -> void:
	if test_wire_inventory >= 0:
		test_spatial_grid.erase(_cell_key(cell))
		test_spatial_grid[_cell_key(cell)] = {"kind": "junction"}
		return

	var grid_manager = _get_grid_manager()
	if grid_manager == null:
		return
	var existing = grid_manager.get_infrastructure(cell)
	if existing != null:
		grid_manager.remove_entity(existing)
		grid_manager.remove_child(existing)
		existing.queue_free()
	_spawn_junction_marker(junction_id)


func _destroy_edge_visuals(edge_id: int) -> void:
	if test_wire_inventory >= 0:
		var edge = _sim.graph.get_edge(edge_id)
		if edge != null:
			for cell in _interior_cells_from_path(edge.get_grid_path()):
				test_spatial_grid.erase(_cell_key(cell))
		if _sim.binding != null:
			_sim.binding.unbind_edge(edge_id)
		return

	_destroy_edge_wire_visuals(edge_id)
	_destroy_edge_direct_connector_visual(edge_id)
	if _sim.binding != null:
		_sim.binding.unbind_edge(edge_id)


func _spawn_junction_marker(junction_id: int) -> void:
	var junction_node = _sim.graph.get_node(junction_id)
	if junction_node == null:
		return
	var cell: Vector3i = junction_node.get_anchor_cell()
	var grid_manager = _get_grid_manager()
	if grid_manager == null or grid_manager.get_infrastructure(cell) != null:
		return
	var script_path := "res://scenes/Entities/junction/junction_marker.gd"
	if not ResourceLoader.exists(script_path):
		return
	var marker_script = load(script_path)
	var marker = Node2D.new()
	if marker_script != null:
		marker.set_script(marker_script)
	grid_manager.add_entity(cell, marker)
	_sim.binding.bind_junction(junction_id, marker)


func _needs_junction_marker(junction_id: int) -> bool:
	return _sim.binding.get_entity(junction_id) == null


func _cleanup_degree_zero_junctions() -> void:
	for node_id in _sim.graph.get_all_node_ids():
		_try_remove_degree_zero_junction(node_id)


func _cleanup_degree_zero_junctions_for(node_ids: Array) -> void:
	for node_id in node_ids:
		_try_remove_degree_zero_junction(node_id)


func _try_remove_degree_zero_junction(node_id: int) -> void:
	var node = _sim.graph.get_node(node_id)
	if node == null or node.get_kind() != GraphNodeKind.Kind.JUNCTION:
		return
	if (
		_sim.graph.get_outgoing_edge_ids(node_id).size() > 0
		or _sim.graph.get_incoming_edge_ids(node_id).size() > 0
	):
		return
	var entity = _sim.binding.get_entity(node_id)
	if entity != null:
		var grid_manager = _get_grid_manager()
		if grid_manager != null:
			grid_manager.remove_entity(entity)
			grid_manager.remove_child(entity)
		entity.queue_free()
	_sim.binding.unbind_node(node_id)
	_sim.graph.remove_node(node_id)


func _is_cell_available_for_new_wire(cell: Vector3i) -> bool:
	if test_wire_inventory >= 0:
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
	return true


func _get_wire_inventory() -> int:
	if test_wire_inventory >= 0:
		return test_wire_inventory
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		return _sim.upgrade_service.get_wire_length_available()
	var game_state = _get_game_state()
	if game_state == null:
		return 0
	return game_state.wire_inventory[BASE_LAYER]


func _set_wire_inventory(value: int) -> void:
	if test_wire_inventory >= 0:
		test_wire_inventory = value
		return
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		var inventory = _sim.upgrade_service.inventory
		inventory.standard_wire_length = value
		inventory.inventory_changed.emit()
		return
	var game_state = _get_game_state()
	if game_state != null:
		game_state.wire_inventory[BASE_LAYER] = value


func _consume_wire_inventory(amount: int) -> void:
	if placement_debug_free_wires or amount <= 0:
		return
	if test_wire_inventory >= 0:
		_set_wire_inventory(_get_wire_inventory() - amount)
		return
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		_sim.upgrade_service.inventory.consume_wire_length(amount)


func _grant_wire_refund(refund_by_type: Dictionary) -> void:
	for wire_type_key in refund_by_type.keys():
		_grant_wire_inventory(int(refund_by_type[wire_type_key]), int(wire_type_key))


func _grant_wire_inventory(amount: int, _wire_type: int = 0) -> void:
	if amount <= 0:
		return
	if test_wire_inventory >= 0:
		_set_wire_inventory(_get_wire_inventory() + amount)
		return
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		_sim.upgrade_service.inventory.grant_wire_length(amount)
		return
	var game_state = _get_game_state()
	if game_state != null:
		game_state.wire_inventory[BASE_LAYER] += amount


func _get_grid_manager():
	var tree = Engine.get_main_loop()
	if tree is SceneTree:
		return tree.root.get_node_or_null("GridManager")
	return null


func _get_game_state():
	var tree = Engine.get_main_loop()
	if tree is SceneTree:
		return tree.root.get_node_or_null("GameState")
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


func _free_prepared_wires(prepared_wires: Array) -> void:
	for entry in prepared_wires:
		var wire = entry.get("wire")
		if wire != null:
			wire.queue_free()


func _rollback_graph_commit(graph_result: GraphOpResult, transaction_kind: String) -> void:
	if transaction_kind == "node_to_node" and graph_result.edge_id > 0:
		_sim.graph.remove_edge(graph_result.edge_id)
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
