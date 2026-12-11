extends RefCounted
class_name SinkAccessibilityValidator

const GridGraph = preload("../sim/graph/grid_graph.gd")
const GraphNodeKind = preload("../sim/graph/graph_node_kind.gd")
const MapRuntimeAccess = preload("../map/map_runtime_access.gd")

const CARDINAL_OFFSETS: Array[Vector3i] = [
	Vector3i(1, 0, 0),
	Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0),
	Vector3i(0, -1, 0),
]


func configure(level_simulation, config: RunConfig, grid_half_width: int = 5, grid_half_height: int = 3) -> void:
	_sim = level_simulation
	_config = config
	_grid_half_width = grid_half_width
	_grid_half_height = grid_half_height


func is_valid_sink_spawn(candidate_cell: Vector3i, extra_blocked: Dictionary = {}) -> bool:
	return all_sinks_can_reach_central_grid(candidate_cell, extra_blocked)


func is_in_bounds(cell: Vector3i) -> bool:
	return _cell_in_bounds(cell)


func all_sinks_can_reach_central_grid(candidate_cell: Vector3i, extra_blocked: Dictionary = {}) -> bool:
	if not _cell_in_bounds(candidate_cell):
		return false
	var sink_anchors: Array[Vector3i] = _collect_sink_anchor_cells()
	if candidate_cell not in sink_anchors:
		sink_anchors.append(candidate_cell)
	var blocked: Dictionary = _build_sink_blocked_cells(sink_anchors, extra_blocked)
	var reachable: Dictionary = _flood_fill_from_central(blocked)
	for anchor in sink_anchors:
		if not _sink_has_reachable_connection(anchor, reachable, blocked):
			return false
	return true


static func get_sink_connection_cells(anchor_cell: Vector3i) -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	for offset in CARDINAL_OFFSETS:
		var adj: Vector3i = anchor_cell + offset
		if adj.z == anchor_cell.z:
			cells.append(adj)
	return cells


func get_central_grid_cell() -> Vector3i:
	if _config != null:
		return _config.get_starting_generator_cell()
	return Vector3i.ZERO


func _collect_sink_anchor_cells() -> Array[Vector3i]:
	var anchors: Array[Vector3i] = []
	if _sim == null or _sim.graph == null or _sim.sinks == null:
		return anchors
	for sink_node_id in _sim.sinks.get_all_sink_node_ids():
		var node = _sim.graph.get_node(sink_node_id)
		if node == null:
			continue
		var anchor: Vector3i = node.get_anchor_cell()
		if anchor not in anchors:
			anchors.append(anchor)
	return anchors


func _build_sink_blocked_cells(sink_anchors: Array[Vector3i], extra_blocked: Dictionary) -> Dictionary:
	var blocked: Dictionary = extra_blocked.duplicate()
	for anchor in sink_anchors:
		blocked[anchor] = true
	return blocked


func _flood_fill_from_central(blocked: Dictionary) -> Dictionary:
	var reachable: Dictionary = {}
	var origin: Vector3i = get_central_grid_cell()
	if not _cell_in_bounds(origin):
		return reachable
	var queue: Array[Vector3i] = [origin]
	reachable[origin] = true
	while queue.size() > 0:
		var cell: Vector3i = queue.pop_front()
		for offset in CARDINAL_OFFSETS:
			var next_cell: Vector3i = cell + offset
			if reachable.has(next_cell):
				continue
			if not _is_cell_traversable(next_cell, blocked):
				continue
			reachable[next_cell] = true
			queue.append(next_cell)
	return reachable


func _sink_has_reachable_connection(
	anchor_cell: Vector3i,
	reachable: Dictionary,
	blocked: Dictionary,
) -> bool:
	for conn in get_sink_connection_cells(anchor_cell):
		if blocked.has(conn):
			continue
		if reachable.has(conn):
			return true
	return false


func _is_cell_traversable(cell: Vector3i, blocked: Dictionary) -> bool:
	if blocked.has(cell):
		return false
	if not _cell_in_bounds(cell):
		return false
	if _is_power_entity_cell(cell):
		return false
	return true


func _is_power_entity_cell(_cell: Vector3i) -> bool:
	return false


func _cell_in_bounds(cell: Vector3i) -> bool:
	var base_layer: int = _base_layer()
	if cell.z != base_layer:
		return false
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active:
		return map_runtime.is_cell_playable(Vector2i(cell.x, cell.y))
	if (
		cell.x < -_grid_half_width
		or cell.x > _grid_half_width
		or cell.y < -_grid_half_height
		or cell.y > _grid_half_height
	):
		return false
	var grid = _grid_manager()
	if grid == null or grid.grid == null:
		return true
	return grid.grid.has(cell)


func _base_layer() -> int:
	var gs = _game_state()
	if gs != null:
		return gs.BASE
	return 0


func _grid_manager():
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		return tree.root.get_node_or_null("GridManager")
	return null


func _game_state():
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		return tree.root.get_node_or_null("GameState")
	return null


var _sim
var _config: RunConfig
var _grid_half_width: int = 5
var _grid_half_height: int = 3
