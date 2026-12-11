extends RefCounted
## Ordinary wire scene visuals: per-cell wire entities, merged network stroke, junction markers,
## and direct connectors. Owned by PlacementController; does not mutate the graph.
class_name WireVisualBinder

const WireRenderNetwork = preload("wire_render_network.gd")
const WireNetworkVisual = preload("../visual/wire_network_visual.gd")
const EdgeDirectConnector = preload("edge_direct_connector.gd")
const PowerLineVisual = preload("power_line_visual.gd")
const GraphNodeKind = preload("graph/graph_node_kind.gd")
const GraphOpResult = preload("graph/graph_op_result.gd")
const GridGraph = preload("graph/grid_graph.gd")
const GridGraphEdge = preload("graph/grid_graph_edge.gd")
const VisualLayers = preload("../visual/visual_layers.gd")
const PlacementDraft = preload("placement_draft.gd")

var _owner
var _wire_network_visual: WireNetworkVisual = null


func _init(placement_controller) -> void:
	_owner = placement_controller


func _sim():
	return _owner._sim if _owner != null else null


func prepare_wire_instances(interior_cells: Array[Vector3i], grid_path: Array[Vector3i]) -> Array:
	if _owner._is_headless():
		var prepared: Array = []
		for cell in interior_cells:
			if not _owner._is_cell_available_for_new_wire(cell):
				return []
			prepared.append({"wire": null, "cell": cell})
		return prepared

	var wires: Array = []
	for i in range(interior_cells.size()):
		var cell: Vector3i = interior_cells[i]
		if not _owner._is_cell_available_for_new_wire(cell):
			free_prepared_wires(wires)
			return []
		var grid_manager = _owner._get_grid_manager()
		if grid_manager == null or grid_manager.WireScene == null:
			free_prepared_wires(wires)
			return []
		var wire = grid_manager.WireScene.instantiate()
		var path_index := grid_path.find(cell)
		var prev_cell: Vector3i = grid_path[path_index - 1]
		var next_cell: Vector3i = grid_path[path_index + 1]
		wire.set_path_context(prev_cell, next_cell)
		wires.append({"wire": wire, "cell": cell})
	return wires


func attach_prepared_wires(
	prepared_wires: Array,
	_grid_path: Array[Vector3i],
	graph_result: GraphOpResult,
) -> bool:
	if _owner._is_headless():
		for entry in prepared_wires:
			var cell: Vector3i = entry["cell"]
			if _owner.test_spatial_grid.has(_owner._cell_key(cell)):
				return false
			_owner.test_spatial_grid[_owner._cell_key(cell)] = {"kind": "wire"}
		return true

	for entry in prepared_wires:
		var wire = entry["wire"]
		var cell: Vector3i = entry["cell"]
		var grid_manager = _owner._get_grid_manager()
		if grid_manager == null or grid_manager.get_infrastructure(cell) != null:
			return false
		wire.grid_position = cell
		grid_manager.add_entity(cell, wire)
		wire.set_path_context(
			_grid_path[_grid_path.find(cell) - 1],
			_grid_path[_grid_path.find(cell) + 1],
		)
		wire.update_visuals()
	return true


func free_prepared_wires(prepared_wires: Array) -> void:
	for entry in prepared_wires:
		var wire = entry.get("wire")
		if wire != null:
			wire.queue_free()


func refresh_edge_visuals(
	affected_edge_ids: Array[int],
	_new_edge_id: int,
	prepared_wires: Array,
) -> void:
	var sim = _sim()
	if sim == null:
		return
	if _owner._is_headless():
		for edge_id in affected_edge_ids:
			var edge = sim.graph.get_edge(edge_id)
			if edge == null:
				continue
			if is_power_line_edge(edge):
				_owner._power_line_placement.spawn_or_refresh(edge_id, edge.get_grid_path())
			elif is_direct_connector_edge(edge.get_grid_path(), edge):
				_bind_direct_connector_stub(edge_id, edge.get_grid_path())
			else:
				sim.binding.bind_edge_direct_connector(edge_id, null)
				sim.binding.bind_edge_wires(edge_id, [])
		return

	var prepared_by_cell: Dictionary = {}
	for entry in prepared_wires:
		var wire_cell: Vector3i = entry["cell"]
		prepared_by_cell[_owner._cell_key(wire_cell)] = entry["wire"]

	for edge_id in affected_edge_ids:
		var edge = sim.graph.get_edge(edge_id)
		if edge == null:
			continue
		if is_power_line_edge(edge):
			_destroy_edge_wire_visuals_exclusive(edge_id)
			_destroy_edge_direct_connector_visual(edge_id)
			_owner._power_line_placement.spawn_or_refresh(edge_id, edge.get_grid_path())
		elif is_direct_connector_edge(edge.get_grid_path(), edge):
			_destroy_edge_wire_visuals_exclusive(edge_id)
			_spawn_or_refresh_direct_connector(edge_id, edge.get_grid_path())
		else:
			_destroy_edge_direct_connector_visual(edge_id)

	rebuild_merged_standard_wire_visuals(prepared_by_cell)


func refresh_edge_visuals_for_tests(edge_ids: Array) -> void:
	var typed_ids: Array[int] = []
	for edge_id in edge_ids:
		typed_ids.append(int(edge_id))
	refresh_edge_visuals(typed_ids, -1, [])


func get_wire_network_visual() -> WireNetworkVisual:
	return _wire_network_visual


func rebuild_merged_standard_wire_visuals(prepared_by_cell: Dictionary = {}) -> void:
	var sim = _sim()
	if sim == null or sim.graph == null or sim.binding == null:
		return
	var network: WireRenderNetwork = WireRenderNetwork.build_from_graph(sim.graph)
	var grid_manager = _owner._get_grid_manager()
	var wires_by_cell: Dictionary = {}

	for cell in network.get_all_nodes():
		if _cell_is_graph_junction(cell):
			continue
		if _cell_is_graph_endpoint_anchor(cell):
			continue
		var wire = prepared_by_cell.get(_owner._cell_key(cell))
		if wire == null and grid_manager != null:
			var existing = grid_manager.get_infrastructure(cell)
			if existing != null and (
				existing.has_method("set_neighbors") or existing.has_method("set_path_context")
			):
				wire = existing
		if wire == null or not (wire is Node2D):
			continue
		var neighbors: Array[Vector3i] = network.get_neighbors(cell)
		if wire.has_method("set_neighbors"):
			wire.set_neighbors(neighbors)
		elif neighbors.size() >= 2:
			wire.set_path_context(neighbors[0], neighbors[1])
		elif neighbors.size() == 1:
			wire.set_path_context(neighbors[0], neighbors[0])
		VisualLayers.apply_wire_root(wire)
		if wire.has_method("update_visuals"):
			wire.update_visuals()
		wires_by_cell[_owner._cell_key(cell)] = wire

	for edge_id_variant in sim.graph.get_all_edge_ids():
		var edge_id: int = int(edge_id_variant)
		var edge = sim.graph.get_edge(edge_id)
		if edge == null or is_power_line_edge(edge):
			continue
		var path: Array[Vector3i] = edge.get_grid_path()
		if is_direct_connector_edge(path, edge):
			continue
		var wires: Array = []
		for cell in _owner._interior_cells_from_path(path):
			var wire = wires_by_cell.get(_owner._cell_key(cell))
			if wire != null and wire not in wires:
				wires.append(wire)
		sim.binding.bind_edge_wires(edge_id, wires)

	if not _owner._is_headless():
		var visual := _ensure_wire_network_visual()
		if visual != null:
			visual.rebuild(network)


func rebind_edge_visuals(
	edge_id: int,
	path: Array[Vector3i],
	prepared_by_cell: Dictionary = {},
) -> void:
	var sim = _sim()
	if sim == null:
		return
	var edge = sim.graph.get_edge(edge_id)
	if is_power_line_edge(edge):
		_destroy_edge_wire_visuals_exclusive(edge_id)
		_destroy_edge_direct_connector_visual(edge_id)
		_owner._power_line_placement.spawn_or_refresh(edge_id, path)
		return
	if is_direct_connector_edge(path, edge):
		_destroy_edge_wire_visuals_exclusive(edge_id)
		_spawn_or_refresh_direct_connector(edge_id, path)
		return
	_destroy_edge_direct_connector_visual(edge_id)
	rebuild_merged_standard_wire_visuals(prepared_by_cell)


func finalize_split_visuals(
	transaction_kind: String,
	draft: PlacementDraft,
	graph_result: GraphOpResult,
) -> void:
	var sim = _sim()
	if sim == null:
		return
	var old_edge_id := GridGraph.NOT_FOUND_ID
	var split_cell := Vector3i.ZERO
	if transaction_kind == "wire_to_node":
		old_edge_id = draft.start_edge_id
		split_cell = draft.start_cell
	elif transaction_kind == "node_to_wire":
		old_edge_id = draft.end_edge_id
		split_cell = draft.end_cell
	elif transaction_kind == "wire_to_wire":
		sim.binding.unbind_edge(draft.start_edge_id)
		if draft.start_edge_id != draft.end_edge_id:
			sim.binding.unbind_edge(draft.end_edge_id)
		var start_junction = sim.graph.get_node_at_cell(draft.start_cell)
		var end_junction = sim.graph.get_node_at_cell(draft.end_cell)
		if start_junction != null:
			convert_split_cell_to_junction(draft.start_cell, start_junction.get_id())
		if end_junction != null:
			convert_split_cell_to_junction(draft.end_cell, end_junction.get_id())
		return
	else:
		return

	sim.binding.unbind_edge(old_edge_id)
	if graph_result.junction_id > 0:
		convert_split_cell_to_junction(split_cell, graph_result.junction_id)


func convert_split_cell_to_junction(cell: Vector3i, junction_id: int) -> void:
	if _owner._is_headless():
		_owner.test_spatial_grid.erase(_owner._cell_key(cell))
		_owner.test_spatial_grid[_owner._cell_key(cell)] = {"kind": "junction"}
		return

	var grid_manager = _owner._get_grid_manager()
	if grid_manager == null:
		return
	var existing = grid_manager.get_infrastructure(cell)
	if existing != null:
		grid_manager.remove_entity(existing)
		grid_manager.remove_child(existing)
		existing.queue_free()
	spawn_junction_marker(junction_id)


func needs_junction_marker(junction_id: int) -> bool:
	var sim = _sim()
	if sim == null:
		return false
	return sim.binding.get_entity(junction_id) == null


func ensure_junction_marker(junction_id: int) -> void:
	if not needs_junction_marker(junction_id):
		return
	if _owner._is_headless():
		var sim = _sim()
		if sim == null:
			return
		var junction_node = sim.graph.get_node(junction_id)
		if junction_node != null:
			_owner.test_spatial_grid[_owner._cell_key(junction_node.get_anchor_cell())] = {
				"kind": "junction",
			}
		return
	spawn_junction_marker(junction_id)


func spawn_junction_marker(junction_id: int) -> void:
	var sim = _sim()
	if sim == null:
		return
	var junction_node = sim.graph.get_node(junction_id)
	if junction_node == null:
		return
	var cell: Vector3i = junction_node.get_anchor_cell()
	var grid_manager = _owner._get_grid_manager()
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
	sim.binding.bind_junction(junction_id, marker)


func destroy_edge_visuals(edge_id: int) -> void:
	var sim = _sim()
	if sim == null:
		return
	if _owner._is_headless():
		var edge = sim.graph.get_edge(edge_id)
		if edge != null:
			for cell in _owner._interior_cells_from_path(edge.get_grid_path()):
				if not _cell_still_used_by_other_standard_edge(cell, edge_id):
					_owner.test_spatial_grid.erase(_owner._cell_key(cell))
		_destroy_edge_direct_connector_visual(edge_id)
		if sim.binding != null:
			sim.binding.unbind_edge(edge_id)
		return

	_destroy_edge_wire_visuals_exclusive(edge_id)
	_destroy_edge_direct_connector_visual(edge_id)
	if sim.binding != null:
		sim.binding.unbind_edge(edge_id)


func purge_stale_power_line_visuals() -> void:
	var sim = _sim()
	var live_edge_ids: Dictionary = {}
	var live_connectors: Dictionary = {}
	if sim != null and sim.graph != null:
		for edge_id_variant in sim.graph.get_all_edge_ids():
			var edge_id: int = int(edge_id_variant)
			if not is_power_line_edge(sim.graph.get_edge(edge_id)):
				continue
			live_edge_ids[edge_id] = true
			if sim.binding != null:
				var live_connector = sim.binding.get_edge_direct_connector(edge_id)
				if live_connector != null and not (live_connector is Dictionary):
					live_connectors[live_connector] = true
	var stale_bound_ids: Array[int] = []
	if sim != null and sim.binding != null:
		for edge_id_variant in sim.binding.get_bound_edge_ids():
			var edge_id: int = int(edge_id_variant)
			if live_edge_ids.has(edge_id):
				continue
			var connector = sim.binding.get_edge_direct_connector(edge_id)
			if _is_power_line_connector(connector):
				stale_bound_ids.append(edge_id)
	for edge_id in stale_bound_ids:
		_destroy_edge_direct_connector_visual(edge_id)
		if sim != null and sim.binding != null:
			sim.binding.unbind_edge(edge_id)
	if _owner == null or _owner._is_headless():
		return
	var grid_manager = _owner._get_grid_manager()
	if grid_manager == null:
		return
	var removable: Array = []
	for child in grid_manager.get_children():
		if child == null:
			continue
		var is_power_line_node: bool = (
			child is PowerLineVisual or String(child.name).begins_with("PowerLine_")
		)
		if not is_power_line_node:
			continue
		if live_connectors.has(child):
			continue
		removable.append(child)
	for node in removable:
		if node.get_parent() == grid_manager:
			grid_manager.remove_child(node)
		if is_instance_valid(node):
			node.free()


func destroy_incident_edge_visuals_for_node(node_id: int) -> void:
	var sim = _sim()
	if sim == null or sim.graph == null:
		return
	var edge_ids: Array[int] = []
	edge_ids.append_array(sim.graph.get_outgoing_edge_ids(node_id))
	edge_ids.append_array(sim.graph.get_incoming_edge_ids(node_id))
	var seen: Dictionary = {}
	for edge_id in edge_ids:
		if seen.has(edge_id):
			continue
		seen[edge_id] = true
		_destroy_edge_wire_visuals_exclusive(edge_id)


func edge_has_visual_binding(edge_id: int) -> bool:
	var sim = _sim()
	if edge_id == GridGraph.NOT_FOUND_ID or sim == null or sim.binding == null:
		return false
	return (
		not sim.binding.get_edge_wires(edge_id).is_empty()
		or sim.binding.has_edge_direct_connector(edge_id)
	)


func free_bound_entity_visual(node_id: int) -> void:
	var sim = _sim()
	if sim == null or sim.binding == null:
		return
	var entity = sim.binding.get_entity(node_id)
	if entity == null:
		return
	var grid_manager = _owner._get_grid_manager()
	if grid_manager != null:
		grid_manager.remove_entity(entity)
		grid_manager.remove_child(entity)
	entity.queue_free()


func clear_all_run_visuals() -> void:
	var sim = _sim()
	if sim == null:
		return
	var edge_ids: Dictionary = {}
	if sim.graph != null:
		for edge_id in sim.graph.get_all_edge_ids():
			edge_ids[int(edge_id)] = true
	if sim.binding != null:
		for edge_id in sim.binding.get_bound_edge_ids():
			edge_ids[int(edge_id)] = true
	for edge_id in edge_ids.keys():
		destroy_edge_visuals(int(edge_id))
	if _wire_network_visual != null and is_instance_valid(_wire_network_visual):
		_wire_network_visual.reset_for_run()
		_wire_network_visual.queue_free()
	_wire_network_visual = null
	_sweep_orphan_run_visual_nodes()


func is_direct_connector_edge(path: Array[Vector3i], edge = null) -> bool:
	if path.size() != 2:
		return false
	if edge != null and edge.has_method("get_wire_type"):
		if edge.get_wire_type() == GridGraphEdge.WireType.POWER_LINE:
			return false
	return true


func is_power_line_edge(edge) -> bool:
	return (
		edge != null
		and edge.has_method("get_wire_type")
		and edge.get_wire_type() == GridGraphEdge.WireType.POWER_LINE
	)


func _ensure_wire_network_visual() -> WireNetworkVisual:
	if _wire_network_visual != null and is_instance_valid(_wire_network_visual):
		return _wire_network_visual
	var grid_manager = _owner._get_grid_manager()
	if grid_manager == null:
		return null
	var visual := WireNetworkVisual.new()
	visual.name = "WireNetworkVisual"
	var grid_to_world := Callable(_owner, "_grid_to_world")
	if grid_manager.has_method("grid_to_world"):
		grid_to_world = Callable(grid_manager, "grid_to_world")
	visual.configure(grid_to_world)
	grid_manager.add_child(visual)
	_wire_network_visual = visual
	return _wire_network_visual


func _cell_is_graph_junction(cell: Vector3i) -> bool:
	var sim = _sim()
	if sim == null or sim.graph == null:
		return false
	var node = sim.graph.get_node_at_cell(cell)
	if node == null:
		return false
	return node.get_kind() == GraphNodeKind.Kind.JUNCTION


func _cell_is_graph_endpoint_anchor(cell: Vector3i) -> bool:
	var sim = _sim()
	if sim == null or sim.graph == null:
		return false
	var node = sim.graph.get_node_at_cell(cell)
	if node == null:
		return false
	return node.get_kind() != GraphNodeKind.Kind.JUNCTION


func _spawn_or_refresh_direct_connector(edge_id: int, path: Array[Vector3i]) -> void:
	if path.size() < 2:
		return
	var from_cell: Vector3i = path[0]
	var to_cell: Vector3i = path[path.size() - 1]
	if _owner._is_headless():
		_bind_direct_connector_stub(edge_id, path)
		return

	var sim = _sim()
	var grid_manager = _owner._get_grid_manager()
	var grid_to_world := Callable(_owner, "_grid_to_world")
	if grid_manager != null and grid_manager.has_method("grid_to_world"):
		grid_to_world = Callable(grid_manager, "grid_to_world")

	var shared = _find_shared_direct_connector(from_cell, to_cell, edge_id)
	if shared != null and not (shared is PowerLineVisual):
		if sim != null and sim.binding != null:
			sim.binding.bind_edge_direct_connector(edge_id, shared)
			sim.binding.bind_edge_wires(edge_id, [])
		return

	var existing = sim.binding.get_edge_direct_connector(edge_id) if sim != null and sim.binding != null else null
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
	if sim != null and sim.binding != null:
		sim.binding.bind_edge_direct_connector(edge_id, connector)
		sim.binding.bind_edge_wires(edge_id, [])


func _find_shared_direct_connector(from_cell: Vector3i, to_cell: Vector3i, excluding_edge_id: int):
	var sim = _sim()
	if sim == null or sim.binding == null or sim.graph == null:
		return null
	var want_key := WireRenderNetwork.undirected_edge_key(from_cell, to_cell)
	for other_id_variant in sim.binding.get_bound_edge_ids():
		var other_id: int = int(other_id_variant)
		if other_id == excluding_edge_id:
			continue
		var connector = sim.binding.get_edge_direct_connector(other_id)
		if connector == null or connector is Dictionary:
			continue
		if connector is PowerLineVisual:
			continue
		var other_edge = sim.graph.get_edge(other_id)
		if other_edge == null or is_power_line_edge(other_edge):
			continue
		var other_path: Array[Vector3i] = other_edge.get_grid_path()
		if other_path.size() < 2:
			continue
		var other_key := WireRenderNetwork.undirected_edge_key(
			other_path[0],
			other_path[other_path.size() - 1],
		)
		if other_key == want_key:
			return connector
	return null


func _bind_direct_connector_stub(edge_id: int, path: Array[Vector3i]) -> void:
	var sim = _sim()
	if sim == null or sim.binding == null:
		return
	sim.binding.bind_edge_direct_connector(edge_id, {
		"kind": "direct_connector",
		"from": path[0],
		"to": path[path.size() - 1],
	})
	sim.binding.bind_edge_wires(edge_id, [])


func _destroy_edge_direct_connector_visual(edge_id: int) -> void:
	var sim = _sim()
	if sim == null or sim.binding == null:
		return
	var connector = sim.binding.get_edge_direct_connector(edge_id)
	if connector == null:
		return
	if connector is Dictionary:
		sim.binding.bind_edge_direct_connector(edge_id, null)
		return
	if connector is Node and _direct_connector_shared_by_other_edge(connector, edge_id):
		sim.binding.bind_edge_direct_connector(edge_id, null)
		return
	if connector is Node:
		_unbind_connector_from_other_edges(connector, edge_id)
		var grid_manager = _owner._get_grid_manager()
		if grid_manager != null and connector.get_parent() == grid_manager:
			grid_manager.remove_child(connector)
		elif connector.get_parent() != null:
			connector.get_parent().remove_child(connector)
		connector.free()
	sim.binding.bind_edge_direct_connector(edge_id, null)


func _unbind_connector_from_other_edges(connector: Node, excluding_edge_id: int) -> void:
	var sim = _sim()
	if sim == null or sim.binding == null:
		return
	var stale_ids: Array[int] = []
	for other_id_variant in sim.binding.get_bound_edge_ids():
		var other_id: int = int(other_id_variant)
		if other_id == excluding_edge_id:
			continue
		if sim.binding.get_edge_direct_connector(other_id) == connector:
			stale_ids.append(other_id)
	for other_id in stale_ids:
		sim.binding.bind_edge_direct_connector(other_id, null)


func _direct_connector_shared_by_other_edge(connector: Node, excluding_edge_id: int) -> bool:
	var sim = _sim()
	if sim == null or sim.binding == null:
		return false
	var require_power_line := connector is PowerLineVisual
	for other_id_variant in sim.binding.get_bound_edge_ids():
		var other_id: int = int(other_id_variant)
		if other_id == excluding_edge_id:
			continue
		var other = sim.binding.get_edge_direct_connector(other_id)
		if other != connector:
			continue
		if require_power_line:
			var other_edge = sim.graph.get_edge(other_id) if sim.graph != null else null
			if not is_power_line_edge(other_edge):
				continue
		return true
	return false


func _is_power_line_connector(connector) -> bool:
	if connector is PowerLineVisual:
		return true
	if connector is Dictionary and String(connector.get("kind", "")) == "power_line":
		return true
	if connector is Node and String(connector.name).begins_with("PowerLine_"):
		return true
	return false


func _destroy_edge_wire_visuals_exclusive(edge_id: int) -> void:
	var sim = _sim()
	if sim == null or sim.binding == null:
		return
	var cells: Array[Vector3i] = []
	var edge = sim.graph.get_edge(edge_id) if sim.graph != null else null
	if edge != null:
		cells = _owner._interior_cells_from_path(edge.get_grid_path())
	else:
		for wire in sim.binding.get_edge_wires(edge_id):
			if wire != null and wire.get("grid_position") != null:
				cells.append(wire.grid_position)

	sim.binding.bind_edge_wires(edge_id, [])
	var grid_manager = _owner._get_grid_manager()
	for cell in cells:
		if _cell_still_used_by_other_standard_edge(cell, edge_id):
			continue
		if grid_manager == null:
			continue
		var infra = grid_manager.get_infrastructure(cell)
		if infra == null:
			continue
		if not infra.has_method("set_path_context") and not infra.has_method("set_neighbors"):
			continue
		grid_manager.remove_entity(infra)
		grid_manager.remove_child(infra)
		infra.free()


func _cell_still_used_by_other_standard_edge(cell: Vector3i, excluding_edge_id: int) -> bool:
	var sim = _sim()
	if sim == null or sim.graph == null:
		return false
	for other_id in sim.graph.find_edge_ids_containing_cell(cell):
		if int(other_id) == excluding_edge_id:
			continue
		var other = sim.graph.get_edge(other_id)
		if other == null or is_power_line_edge(other):
			continue
		var path: Array[Vector3i] = other.get_grid_path()
		if is_direct_connector_edge(path, other):
			continue
		for interior in _owner._interior_cells_from_path(path):
			if interior == cell:
				return true
	return false


func _sweep_orphan_run_visual_nodes() -> void:
	var grid_manager = _owner._get_grid_manager()
	if grid_manager == null:
		return
	var removable: Array = []
	for child in grid_manager.get_children():
		if child == null:
			continue
		if child is WireNetworkVisual:
			removable.append(child)
			continue
		if child.has_method("set_path_context") or child.has_method("set_neighbors"):
			removable.append(child)
			continue
		if child is EdgeDirectConnector or child is PowerLineVisual:
			removable.append(child)
			continue
		if child.name.begins_with("DirectConnector_") or child.name.begins_with("PowerLine_"):
			removable.append(child)
	for node in removable:
		if node is Entity and grid_manager.has_method("remove_entity"):
			grid_manager.remove_entity(node)
		if node.get_parent() == grid_manager:
			grid_manager.remove_child(node)
		if is_instance_valid(node):
			node.free()
