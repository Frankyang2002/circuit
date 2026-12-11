extends RefCounted
## Power-line draft, validation, commit, and tower/visual attachment.
## Owned by PlacementController; not a public gameplay API.

const BASE_LAYER := 0
const PowerLineDraft = preload("power_line_draft.gd")
const PowerLineVisual = preload("power_line_visual.gd")
const PowerLineCost = preload("power_line_cost.gd")
const GraphNodeKind = preload("graph/graph_node_kind.gd")
const GraphOpResult = preload("graph/graph_op_result.gd")
const GridGraph = preload("graph/grid_graph.gd")
const GridGraphEdge = preload("graph/grid_graph_edge.gd")
const PlacementRejection = preload("placement_rejection.gd")
const PathInterpolator = preload("packet/path_interpolator.gd")
const BugReportLogger = preload("../debug/bug_report_logger.gd")
const GameBalanceScript = preload("../balance/game_balance.gd")

var _placement
var max_power_line_radius_cells: int = 0


func _init(placement) -> void:
	_placement = placement
	var balance: GameBalance = GameBalanceScript.load_default()
	if balance != null:
		max_power_line_radius_cells = balance.power_line_max_range_cells


func can_begin_at(cell: Vector3i) -> bool:
	return bool(_resolve_endpoint(cell, true).get("ok", false))


func begin_draft(cell: Vector3i) -> PowerLineDraft:
	var draft := PowerLineDraft.new()
	draft.layer = BASE_LAYER
	var resolution := _resolve_endpoint(cell, true)
	if not resolution.get("ok", false):
		draft.reject_code = int(resolution.get("code", GraphOpResult.Code.INVALID_START))
		draft.reject_reason = String(resolution.get("message", "Invalid start endpoint."))
		_placement.last_rejection_code = draft.reject_code
		return draft
	draft.begin_first_endpoint(
		cell,
		int(resolution.get("kind", PowerLineDraft.EndpointKind.NONE)),
		int(resolution.get("node_id", -1)),
		int(resolution.get("edge_id", -1)),
	)
	_placement.last_rejection_code = GraphOpResult.Code.OK
	_placement.last_draft_state = "power_line_pending"
	return draft


func cancel_draft(_draft: PowerLineDraft) -> void:
	if _draft != null:
		_draft.reset()
	_placement.last_draft_state = "idle"
	_placement.last_rejection_code = GraphOpResult.Code.OK


func get_preview_state(draft: PowerLineDraft, end_cell: Vector3i) -> Dictionary:
	var preview := preview_commit(draft, end_cell)
	var blocked_by_inventory := false
	if preview != null and preview.code == GraphOpResult.Code.INSUFFICIENT_WIRE:
		blocked_by_inventory = true
	return {
		"start_cell": draft.start_cell if draft != null else Vector3i.ZERO,
		"end_cell": end_cell,
		"valid": preview != null and preview.ok,
		"blocked_by_inventory": blocked_by_inventory,
		"preview": preview,
		"inventory": _placement._get_power_line_inventory(),
	}


func preview_commit(draft: PowerLineDraft, end_cell: Vector3i) -> GraphOpResult:
	return _validate_commit(draft, end_cell, true)


func commit_draft(draft: PowerLineDraft, end_cell: Vector3i) -> GraphOpResult:
	var validation := _validate_commit(draft, end_cell, true)
	if validation == null or not validation.ok:
		return validation if validation != null else GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Power line validation returned no result.",
		)

	var inventory_before: int = _placement._get_power_line_inventory()
	var cost: int = PowerLineCost.placement_cost(draft.start_cell, end_cell)
	var end_resolution := _resolve_endpoint(end_cell, false)
	var uses_wire_interior := (
		draft.start_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR
		or int(end_resolution.get("kind", -1)) == PowerLineDraft.EndpointKind.WIRE_INTERIOR
	)
	var graph_result: GraphOpResult
	if uses_wire_interior:
		graph_result = _commit_wire_interior_power_line(draft, end_cell, end_resolution, validation.grid_path)
	else:
		graph_result = _commit_node_or_empty_power_line(draft, end_cell, end_resolution, validation)
	if graph_result == null or not graph_result.ok:
		return graph_result if graph_result != null else GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Power line commit returned no result.",
		)

	_placement._consume_power_line_inventory(cost)
	PlacementRejection.log_commit(
		inventory_before,
		_placement._get_power_line_inventory(),
		graph_result.edge_id,
	)
	_placement._notify_topology_changed(graph_result)
	_placement.last_rejection_code = GraphOpResult.Code.OK
	_placement.last_draft_state = "idle"
	var from_cell: Vector3i = draft.start_cell
	var to_cell: Vector3i = end_cell
	draft.reset()
	BugReportLogger.record_event(
		"PowerLinePlaced",
		"from=%s to=%s" % [BugReportLogger.format_cell(from_cell), BugReportLogger.format_cell(to_cell)],
	)
	return graph_result


func _validate_commit(
	draft: PowerLineDraft,
	end_cell: Vector3i,
	log_rejections: bool,
) -> GraphOpResult:
	if draft == null or not draft.is_active or not draft.awaiting_second:
		return GraphOpResult.failure(
			GraphOpResult.Code.INCOMPLETE_DRAFT,
			"No pending power line start endpoint.",
		)
	if end_cell.z != BASE_LAYER:
		return GraphOpResult.failure(
			GraphOpResult.Code.UNSUPPORTED_LAYER,
			"Only BASE-layer placement is enabled.",
		)
	if end_cell == draft.start_cell:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Power line endpoints must be different cells.",
		)
	var endpoint_distance: float = _endpoint_distance_cells(draft.start_cell, end_cell)
	if endpoint_distance > float(max_power_line_radius_cells):
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Power line exceeds maximum placement radius of %d cells." % max_power_line_radius_cells,
		)

	var end_resolution := _resolve_endpoint(end_cell, false)
	if not end_resolution.get("ok", false):
		return GraphOpResult.failure(
			int(end_resolution.get("code", GraphOpResult.Code.INVALID_DESTINATION)),
			String(end_resolution.get("message", "Invalid destination endpoint.")),
		)

	var grid_path: Array[Vector3i] = [draft.start_cell, end_cell]
	var map_runtime = _placement._map_runtime_for_terrain()
	if map_runtime != null and map_runtime.active:
		var crossing_check: Dictionary = map_runtime.power_line_segment_blocked(draft.start_cell, end_cell)
		if not crossing_check.get("ok", true):
			return GraphOpResult.failure(
				GraphOpResult.Code.INVALID_PATH,
				"Power line blocked by terrain.",
			)

	var start_kind: int = draft.start_kind
	var end_kind: int = int(end_resolution.get("kind", -1))
	var topology_check: GraphOpResult
	if (
		start_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR
		or end_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR
	):
		topology_check = _validate_wire_interior_power_line(draft, end_cell, end_resolution, grid_path)
	else:
		topology_check = _validate_node_or_empty_power_line(
			draft,
			end_cell,
			end_resolution,
			grid_path,
			log_rejections,
		)
	if topology_check == null or not topology_check.ok:
		return topology_check if topology_check != null else GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Graph rejected the power line path.",
		)

	if not _placement.placement_debug_free_wires:
		var cost: int = PowerLineCost.placement_cost(draft.start_cell, end_cell)
		if cost > _placement._get_power_line_inventory():
			return GraphOpResult.failure(
				GraphOpResult.Code.INSUFFICIENT_WIRE,
				"Not enough power lines in inventory.",
			)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "power_line")
	GraphOpResult.set_grid_path(result, grid_path)
	result.from_node_id = topology_check.from_node_id
	result.to_node_id = topology_check.to_node_id
	return result


func _endpoint_distance_cells(from_cell: Vector3i, to_cell: Vector3i) -> float:
	var path: Array[Vector3i] = [from_cell, to_cell]
	return PathInterpolator.edge_length_cells(path, GridGraphEdge.WireType.POWER_LINE)


func _resolve_endpoint(cell: Vector3i, is_from: bool) -> Dictionary:
	if cell.z != BASE_LAYER:
		return _endpoint_failure(GraphOpResult.Code.UNSUPPORTED_LAYER, "Only BASE-layer endpoints are supported.")
	var map_runtime = _placement._map_runtime_for_terrain()
	if map_runtime != null and map_runtime.active and map_runtime.is_outside_playable_grid(Vector2i(cell.x, cell.y)):
		return _endpoint_failure(
			GraphOpResult.Code.INVALID_PATH,
			"Power line endpoint outside playable grid.",
		)
	if map_runtime != null and map_runtime.active and map_runtime.blocks_power_line_endpoint(Vector2i(cell.x, cell.y)):
		return _endpoint_failure(GraphOpResult.Code.INVALID_PATH, "Power line endpoint blocked by terrain.")

	var sim = _placement._sim
	var node = sim.graph.get_node_at_cell(cell)
	if node != null:
		if is_from and not GraphNodeKind.allows_outgoing(node.get_kind()):
			return _endpoint_failure(
				GraphOpResult.Code.INVALID_START,
				"Endpoint cannot emit power in this direction.",
			)
		if not is_from and not GraphNodeKind.allows_incoming(node.get_kind()):
			return _endpoint_failure(
				GraphOpResult.Code.INVALID_DESTINATION,
				"Endpoint cannot receive power in this direction.",
			)
		return {
			"ok": true,
			"kind": PowerLineDraft.EndpointKind.NODE,
			"node_id": node.get_id(),
			"edge_id": -1,
		}

	if not _is_cell_available_for_endpoint(cell):
		return _endpoint_failure(GraphOpResult.Code.INVALID_PATH, "Cell is out of bounds.")

	var interior_edge_id: int = sim.graph.find_interior_wire_cell_edge_id(cell)
	if interior_edge_id != GridGraph.NOT_FOUND_ID:
		return {
			"ok": true,
			"kind": PowerLineDraft.EndpointKind.WIRE_INTERIOR,
			"node_id": -1,
			"edge_id": interior_edge_id,
		}

	if _occupancy_blocks_new_tower(cell):
		return _endpoint_failure(GraphOpResult.Code.PATH_CELL_CONFLICT, "Cell is occupied.")

	return {
		"ok": true,
		"kind": PowerLineDraft.EndpointKind.EMPTY,
		"node_id": -1,
		"edge_id": -1,
	}


func _endpoint_failure(code: GraphOpResult.Code, message: String) -> Dictionary:
	return {"ok": false, "code": code, "message": message}


func _occupancy_blocks_new_tower(cell: Vector3i) -> bool:
	if _placement._is_headless():
		if not _placement.test_spatial_grid.has(_placement._cell_key(cell)):
			return false
		var kind := String(_placement.test_spatial_grid[_placement._cell_key(cell)].get("kind", ""))
		return kind != "wire" and kind != "junction"
	var grid_manager = _placement._get_grid_manager()
	if grid_manager == null:
		return true
	var entity = grid_manager.get_infrastructure(cell)
	if entity == null:
		return false
	if entity is Wire:
		return false
	var script = entity.get_script()
	if script != null and String(script.resource_path).ends_with("junction_marker.gd"):
		return false
	return true


func _validate_node_or_empty_power_line(
	draft: PowerLineDraft,
	end_cell: Vector3i,
	end_resolution: Dictionary,
	grid_path: Array[Vector3i],
	log_rejections: bool,
) -> GraphOpResult:
	var sim = _placement._sim
	var from_node_id: int = draft.start_node_id
	var to_node_id: int = int(end_resolution.get("node_id", -1))
	var create_start_tower := draft.start_kind == PowerLineDraft.EndpointKind.EMPTY
	var create_end_tower := int(end_resolution.get("kind", -1)) == PowerLineDraft.EndpointKind.EMPTY

	if draft.start_kind == PowerLineDraft.EndpointKind.NODE:
		from_node_id = draft.start_node_id
	elif create_start_tower:
		from_node_id = sim.graph.get_next_node_id()
	else:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_START,
			"Unsupported power line start endpoint.",
		)

	if int(end_resolution.get("kind", -1)) == PowerLineDraft.EndpointKind.NODE:
		to_node_id = int(end_resolution.get("node_id", -1))
	elif create_end_tower:
		to_node_id = sim.graph.get_next_node_id() + (1 if create_start_tower else 0)
	else:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_DESTINATION,
			"Unsupported power line destination endpoint.",
		)

	var edge_validation: RefCounted = sim.graph.validate_add_power_line_edge(
		from_node_id,
		to_node_id,
		grid_path,
		create_start_tower,
		draft.start_cell,
		create_end_tower,
		end_cell,
	)
	if edge_validation == null or not edge_validation.ok:
		return edge_validation if edge_validation != null else GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Graph rejected the power line path.",
		)

	var result := GraphOpResult.success(GraphOpResult.Code.OK, "power_line")
	result.from_node_id = from_node_id
	result.to_node_id = to_node_id
	return result


func _validate_wire_interior_power_line(
	draft: PowerLineDraft,
	end_cell: Vector3i,
	end_resolution: Dictionary,
	grid_path: Array[Vector3i],
) -> GraphOpResult:
	var sim = _placement._sim
	var start_kind: int = draft.start_kind
	var end_kind: int = int(end_resolution.get("kind", -1))
	var end_edge_id: int = int(end_resolution.get("edge_id", -1))

	if start_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR and end_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR:
		var connect_preview = sim.graph.validate_connect_wire_interiors(
			draft.start_edge_id,
			draft.start_cell,
			end_edge_id,
			end_cell,
			grid_path,
			GridGraphEdge.WireType.POWER_LINE,
		)
		return connect_preview if connect_preview != null else GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Graph rejected the power line path.",
		)

	if start_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR and end_kind == PowerLineDraft.EndpointKind.NODE:
		return _validate_split_power_line(
			draft.start_edge_id,
			draft.start_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			int(end_resolution.get("node_id", -1)),
			grid_path,
		)

	if start_kind == PowerLineDraft.EndpointKind.NODE and end_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR:
		return _validate_split_power_line(
			end_edge_id,
			end_cell,
			GridGraph.SplitDirection.MERGE_IN,
			draft.start_node_id,
			grid_path,
		)

	if start_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR and end_kind == PowerLineDraft.EndpointKind.EMPTY:
		return _validate_split_to_pending_tower(draft.start_edge_id, draft.start_cell)

	if start_kind == PowerLineDraft.EndpointKind.EMPTY and end_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR:
		return _validate_split_to_pending_tower(end_edge_id, end_cell)

	return GraphOpResult.failure(
		GraphOpResult.Code.INVALID_PATH,
		"Unsupported power line endpoint pairing.",
	)


func _validate_split_power_line(
	edge_id: int,
	split_cell: Vector3i,
	direction: int,
	external_node_id: int,
	grid_path: Array[Vector3i],
) -> GraphOpResult:
	var preview = _placement._sim.graph.validate_split_and_add_edge(
		edge_id,
		split_cell,
		direction,
		external_node_id,
		grid_path,
		GridGraphEdge.WireType.POWER_LINE,
	)
	return preview if preview != null else GraphOpResult.failure(
		GraphOpResult.Code.INVALID_PATH,
		"Graph rejected the power line path.",
	)


func _validate_split_to_pending_tower(edge_id: int, split_cell: Vector3i) -> GraphOpResult:
	if edge_id < 0 or _placement._sim.graph.get_edge(edge_id) == null:
		return GraphOpResult.failure(
			GraphOpResult.Code.EDGE_NOT_FOUND,
			"Wire edge was not found for tower conversion.",
		)
	if _placement._sim.graph.find_interior_wire_cell_edge_id(split_cell) != edge_id:
		return GraphOpResult.failure(
			GraphOpResult.Code.SPLIT_AT_UNKNOWN_CELL,
			"Cell is not an interior wire cell.",
		)
	return GraphOpResult.success(GraphOpResult.Code.OK, "power_line")


func _commit_node_or_empty_power_line(
	draft: PowerLineDraft,
	end_cell: Vector3i,
	end_resolution: Dictionary,
	validation: GraphOpResult,
) -> GraphOpResult:
	var created_tower_ids: Array[int] = []
	var from_node_id: int = int(validation.from_node_id)
	var to_node_id: int = int(validation.to_node_id)
	var create_start_tower := draft.start_kind == PowerLineDraft.EndpointKind.EMPTY
	var create_end_tower := int(end_resolution.get("kind", -1)) == PowerLineDraft.EndpointKind.EMPTY
	var sim = _placement._sim

	if create_start_tower:
		var tower_result = sim.graph.add_node(
			GraphNodeKind.Kind.POWER_LINE_TOWER,
			draft.start_cell,
		)
		if not tower_result.ok:
			return tower_result
		from_node_id = tower_result.node_id
		created_tower_ids.append(from_node_id)
		_spawn_tower_marker(from_node_id)

	if create_end_tower:
		var tower_result = sim.graph.add_node(
			GraphNodeKind.Kind.POWER_LINE_TOWER,
			end_cell,
		)
		if not tower_result.ok:
			for tower_id in created_tower_ids:
				_remove_tower_node(tower_id)
			return tower_result
		to_node_id = tower_result.node_id
		created_tower_ids.append(to_node_id)
		_spawn_tower_marker(to_node_id)

	var grid_path: Array[Vector3i] = validation.grid_path
	var graph_result = sim.graph.add_edge(
		from_node_id,
		to_node_id,
		grid_path,
		GridGraphEdge.WireType.POWER_LINE,
	)
	if not graph_result.ok:
		for tower_id in created_tower_ids:
			_remove_tower_node(tower_id)
		return graph_result

	spawn_or_refresh(graph_result.edge_id, grid_path)
	return graph_result


func _commit_wire_interior_power_line(
	draft: PowerLineDraft,
	end_cell: Vector3i,
	end_resolution: Dictionary,
	grid_path: Array[Vector3i],
) -> GraphOpResult:
	var sim = _placement._sim
	var start_kind: int = draft.start_kind
	var end_kind: int = int(end_resolution.get("kind", -1))
	var created_tower_ids: Array[int] = []
	var graph_result: GraphOpResult = null

	if start_kind == PowerLineDraft.EndpointKind.EMPTY:
		var tower_result = sim.graph.add_node(GraphNodeKind.Kind.POWER_LINE_TOWER, draft.start_cell)
		if not tower_result.ok:
			return tower_result
		created_tower_ids.append(tower_result.node_id)
		_spawn_tower_marker(tower_result.node_id)
		graph_result = sim.graph.split_and_add_edge(
			int(end_resolution.get("edge_id", -1)),
			end_cell,
			GridGraph.SplitDirection.MERGE_IN,
			tower_result.node_id,
			grid_path,
			GridGraphEdge.WireType.POWER_LINE,
		)
	elif end_kind == PowerLineDraft.EndpointKind.EMPTY:
		var tower_result = sim.graph.add_node(GraphNodeKind.Kind.POWER_LINE_TOWER, end_cell)
		if not tower_result.ok:
			return tower_result
		created_tower_ids.append(tower_result.node_id)
		_spawn_tower_marker(tower_result.node_id)
		graph_result = sim.graph.split_and_add_edge(
			draft.start_edge_id,
			draft.start_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			tower_result.node_id,
			grid_path,
			GridGraphEdge.WireType.POWER_LINE,
		)
	elif start_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR and end_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR:
		graph_result = sim.graph.connect_wire_interiors(
			draft.start_edge_id,
			draft.start_cell,
			int(end_resolution.get("edge_id", -1)),
			end_cell,
			grid_path,
			GridGraphEdge.WireType.POWER_LINE,
		)
	elif start_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR and end_kind == PowerLineDraft.EndpointKind.NODE:
		graph_result = sim.graph.split_and_add_edge(
			draft.start_edge_id,
			draft.start_cell,
			GridGraph.SplitDirection.BRANCH_OUT,
			int(end_resolution.get("node_id", -1)),
			grid_path,
			GridGraphEdge.WireType.POWER_LINE,
		)
	elif start_kind == PowerLineDraft.EndpointKind.NODE and end_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR:
		graph_result = sim.graph.split_and_add_edge(
			int(end_resolution.get("edge_id", -1)),
			end_cell,
			GridGraph.SplitDirection.MERGE_IN,
			draft.start_node_id,
			grid_path,
			GridGraphEdge.WireType.POWER_LINE,
		)
	else:
		return GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Unsupported power line endpoint pairing.",
		)

	if graph_result == null or not graph_result.ok:
		for tower_id in created_tower_ids:
			_remove_tower_node(tower_id)
		return graph_result if graph_result != null else GraphOpResult.failure(
			GraphOpResult.Code.INVALID_PATH,
			"Failed to attach power line to existing wire.",
		)

	_promote_split_cells_to_towers(draft, end_cell, end_resolution, graph_result)
	_refresh_split_wire_visuals(graph_result)
	spawn_or_refresh(graph_result.edge_id, grid_path)
	return graph_result


func _promote_split_cells_to_towers(
	draft: PowerLineDraft,
	end_cell: Vector3i,
	end_resolution: Dictionary,
	graph_result: GraphOpResult,
) -> void:
	var cells: Array[Vector3i] = []
	if draft.start_kind == PowerLineDraft.EndpointKind.WIRE_INTERIOR:
		cells.append(draft.start_cell)
	if int(end_resolution.get("kind", -1)) == PowerLineDraft.EndpointKind.WIRE_INTERIOR:
		cells.append(end_cell)
	if graph_result.junction_id > 0:
		var junction = _placement._sim.graph.get_node(graph_result.junction_id)
		if junction != null:
			var junction_cell: Vector3i = junction.get_anchor_cell()
			if junction_cell not in cells:
				cells.append(junction_cell)
	for node_id in graph_result.node_ids:
		var node = _placement._sim.graph.get_node(node_id)
		if node == null:
			continue
		var node_cell: Vector3i = node.get_anchor_cell()
		if node_cell not in cells:
			cells.append(node_cell)
	for cell in cells:
		var node = _placement._sim.graph.get_node_at_cell(cell)
		if node == null:
			continue
		_promote_node_to_tower(node.get_id())


func _promote_node_to_tower(node_id: int) -> void:
	var node = _placement._sim.graph.get_node(node_id)
	if node == null:
		return
	if node.get_kind() == GraphNodeKind.Kind.JUNCTION:
		node.set_kind(GraphNodeKind.Kind.POWER_LINE_TOWER)
	if node.get_kind() == GraphNodeKind.Kind.POWER_LINE_TOWER:
		_spawn_tower_marker(node_id)


func _refresh_split_wire_visuals(graph_result: GraphOpResult) -> void:
	if _placement._wire_visuals == null or graph_result == null:
		return
	var affected: Array[int] = []
	if graph_result.edge_ids.is_empty():
		if graph_result.edge_id > 0:
			affected.append(graph_result.edge_id)
	else:
		affected = GraphOpResult.int_array_from(graph_result.edge_ids)
	_placement._wire_visuals.refresh_edge_visuals(affected, graph_result.edge_id, [])


func _tower_has_incident_edges(node_id: int) -> bool:
	var graph = _placement._sim.graph
	return (
		graph.get_outgoing_edge_ids(node_id).size() > 0
		or graph.get_incoming_edge_ids(node_id).size() > 0
	)


func _is_cell_available_for_endpoint(cell: Vector3i) -> bool:
	if _placement._is_headless():
		return true
	var grid_manager = _placement._get_grid_manager()
	if grid_manager == null:
		return false
	var in_bounds: bool = (
		grid_manager.is_base_cell_in_bounds(cell)
		if grid_manager.has_method("is_base_cell_in_bounds")
		else grid_manager.grid.has(cell)
	)
	return in_bounds


func spawn_or_refresh(edge_id: int, path: Array[Vector3i]) -> void:
	if path.size() < 2:
		return
	var from_cell: Vector3i = path[0]
	var to_cell: Vector3i = path[path.size() - 1]
	var sim = _placement._sim
	if _placement._is_headless():
		if sim.binding != null:
			sim.binding.bind_edge_direct_connector(edge_id, {
				"kind": "power_line",
				"from": from_cell,
				"to": to_cell,
			})
			sim.binding.bind_edge_wires(edge_id, [])
		return

	var grid_manager = _placement._get_grid_manager()
	var grid_to_world := Callable(_placement, "_grid_to_world")
	if grid_manager != null and grid_manager.has_method("grid_to_world"):
		grid_to_world = Callable(grid_manager, "grid_to_world")

	var existing = sim.binding.get_edge_direct_connector(edge_id) if sim.binding != null else null
	if existing != null and not (existing is Dictionary) and (existing is PowerLineVisual):
		if grid_manager != null and existing.get_parent() == null:
			grid_manager.add_child(existing)
		existing.configure(edge_id, from_cell, to_cell, grid_to_world)
		return
	if existing != null and not (existing is Dictionary) and existing is Node:
		if existing.get_parent() != null:
			existing.get_parent().remove_child(existing)
		existing.free()
		if sim.binding != null:
			sim.binding.bind_edge_direct_connector(edge_id, null)

	var visual = PowerLineVisual.new()
	visual.name = "PowerLine_%d" % edge_id
	if grid_manager != null:
		grid_manager.add_child(visual)
	visual.configure(edge_id, from_cell, to_cell, grid_to_world)
	if sim.binding != null:
		sim.binding.bind_edge_direct_connector(edge_id, visual)
		sim.binding.bind_edge_wires(edge_id, [])


func _spawn_tower_marker(node_id: int) -> void:
	var sim = _placement._sim
	if _placement._is_headless():
		var node = sim.graph.get_node(node_id)
		if node != null:
			_placement.test_spatial_grid[_placement._cell_key(node.get_anchor_cell())] = {
				"kind": "power_line_tower",
			}
		return
	var node = sim.graph.get_node(node_id)
	if node == null:
		return
	var cell: Vector3i = node.get_anchor_cell()
	var grid_manager = _placement._get_grid_manager()
	if grid_manager == null:
		return
	var script_path := "res://scenes/Entities/power_line/power_line_tower_marker.gd"
	if not ResourceLoader.exists(script_path):
		return
	var marker_script = load(script_path)
	var marker = Node2D.new()
	if marker_script != null:
		marker.set_script(marker_script)
	grid_manager.add_entity(cell, marker)
	sim.binding.bind_junction(node_id, marker)
	if marker.has_method("bind_simulation_proxy"):
		marker.bind_simulation_proxy(sim, node_id)


func _remove_tower_node(node_id: int) -> void:
	var sim = _placement._sim
	var node = sim.graph.get_node(node_id)
	if node == null:
		return
	var cell: Vector3i = node.get_anchor_cell()
	if _placement._is_headless():
		_placement.test_spatial_grid.erase(_placement._cell_key(cell))
	else:
		var grid_manager = _placement._get_grid_manager()
		if grid_manager != null:
			var entity = grid_manager.get_infrastructure(cell)
			if entity != null:
				grid_manager.remove_entity(entity)
				grid_manager.remove_child(entity)
				entity.queue_free()
	if sim.binding != null:
		sim.binding.unbind_node(node_id)
	sim.graph.remove_node(node_id)


func try_remove_degree_zero_tower(node_id: int) -> void:
	var node = _placement._sim.graph.get_node(node_id)
	if node == null or node.get_kind() != GraphNodeKind.Kind.POWER_LINE_TOWER:
		return
	if _tower_has_incident_edges(node_id):
		return
	_remove_tower_node(node_id)
