extends Node2D
class_name WireFlowVisual

const PathInterpolator = preload("../sim/packet/path_interpolator.gd")
const VisualLayers = preload("visual_layers.gd")

const PELLET_RADIUS: float = 4.0
const PELLETS_PER_CELL: int = 2
const FLOW_SPEED_CELLS_PER_SECOND: float = 1.2

var _sim = null
var _pellets: Array[Polygon2D] = []
var _segments: Array = []
var _flow_distance: float = 0.0
var _tracked_edge_ids: PackedInt32Array = PackedInt32Array()


func bind_simulation(level_simulation) -> void:
	_sim = level_simulation
	_sync_network_segments(true)


func _ready() -> void:
	pass


func _process(delta: float) -> void:
	if _sim == null or _sim.graph == null:
		return
	_sync_network_segments(false)
	if _pellets.is_empty():
		return
	_flow_distance += FLOW_SPEED_CELLS_PER_SECOND * delta
	_update_pellet_positions()


func _sync_network_segments(force: bool) -> void:
	if _sim == null or _sim.graph == null:
		return
	var edge_ids: Array[int] = _sim.graph.get_all_edge_ids()
	edge_ids.sort()
	var packed := PackedInt32Array(edge_ids)
	if not force and packed == _tracked_edge_ids:
		return
	_tracked_edge_ids = packed
	_segments.clear()
	var pellet_start: int = 0
	for edge_id in edge_ids:
		var edge = _sim.graph.get_edge(edge_id)
		if edge == null:
			continue
		var path: Array[Vector3i] = edge.get_grid_path()
		if not PathInterpolator.validate_path(path):
			continue
		var edge_length: float = PathInterpolator.edge_length_cells(path)
		if edge_length <= 0.0:
			continue
		var pellet_count: int = int(edge_length) * PELLETS_PER_CELL
		_segments.append({
			"path": path,
			"length": edge_length,
			"pellet_start": pellet_start,
			"pellet_count": pellet_count,
		})
		pellet_start += pellet_count
	_ensure_pellet_count(pellet_start)


func _ensure_pellet_count(target_count: int) -> void:
	while _pellets.size() < target_count:
		var pellet := _make_pellet()
		add_child(pellet)
		_pellets.append(pellet)
	while _pellets.size() > target_count:
		var extra: Polygon2D = _pellets.pop_back()
		if extra != null:
			extra.queue_free()
	for pellet in _pellets:
		if pellet != null:
			pellet.visible = true


func _update_pellet_positions() -> void:
	var grid_to_world := _grid_to_world_callable()
	for segment in _segments:
		var length: float = float(segment.get("length", 0.0))
		var pellet_count: int = int(segment.get("pellet_count", 0))
		var pellet_start: int = int(segment.get("pellet_start", 0))
		if length <= 0.0 or pellet_count <= 0:
			continue
		var spacing: float = length / float(pellet_count)
		var path: Array[Vector3i] = segment.get("path", [] as Array[Vector3i])
		for pellet_index in range(pellet_count):
			var pellet: Polygon2D = _pellets[pellet_start + pellet_index]
			if pellet == null:
				continue
			var distance: float = fmod(_flow_distance + float(pellet_index) * spacing, length)
			pellet.position = PathInterpolator.position_along_path(path, distance, grid_to_world)
			pellet.visible = true


func _make_pellet() -> Polygon2D:
	var pellet := Polygon2D.new()
	var points: PackedVector2Array = []
	for i in range(12):
		var angle := TAU * float(i) / 12.0
		points.append(Vector2(cos(angle), sin(angle)) * PELLET_RADIUS)
	pellet.polygon = points
	pellet.color = GlobalColours.WIRE_FLOW_PELLET
	VisualLayers.apply_wire_child(pellet, VisualLayers.WIRE_LINE_CORE + 2)
	return pellet


func _grid_to_world_callable() -> Callable:
	if _sim != null and _sim.binding != null and _sim.binding.has_method("grid_to_world"):
		return Callable(_sim.binding, "grid_to_world")
	var grid_manager: Node = get_node_or_null("/root/GridManager")
	if grid_manager != null and grid_manager.has_method("grid_to_world"):
		return Callable(grid_manager, "grid_to_world")
	return func(cell: Vector3i) -> Vector2:
		return Vector2(cell.x * 64.0, cell.y * 64.0)
