extends RefCounted
class_name PathInterpolator

const PlacementDraft = preload("../placement_draft.gd")
const PacketMovementConfig = preload("packet_movement_config.gd")
const GridGraphEdge = preload("../graph/grid_graph_edge.gd")


static func is_power_line_wire_type(wire_type: int) -> bool:
	return wire_type == GridGraphEdge.WireType.POWER_LINE


static func is_power_line_path(path: Array[Vector3i], wire_type: int = GridGraphEdge.WireType.STANDARD) -> bool:
	return is_power_line_wire_type(wire_type) and path.size() == 2


static func validate_path(
	path: Array[Vector3i],
	wire_type: int = GridGraphEdge.WireType.STANDARD,
) -> bool:
	if path.size() < 2:
		return false
	if is_power_line_path(path, wire_type):
		return path[0] != path[1] and path[0].z == path[1].z
	for i in range(1, path.size()):
		if not PlacementDraft.is_cardinal_adjacent(path[i - 1], path[i]):
			return false
	return true


static func edge_length_cells(
	path: Array[Vector3i],
	wire_type: int = GridGraphEdge.WireType.STANDARD,
) -> float:
	if path.size() < 2:
		return -1.0
	if is_power_line_path(path, wire_type):
		return _geometric_cell_distance(path[0], path[path.size() - 1])
	return float(path.size() - 1)


## Physical polyline length in world units (handles diagonal power lines).
static func edge_length_world(
	path: Array[Vector3i],
	grid_to_world: Callable,
	wire_type: int = GridGraphEdge.WireType.STANDARD,
) -> float:
	if path.size() < 2 or not grid_to_world.is_valid():
		return 0.0
	if is_power_line_path(path, wire_type):
		var start: Vector2 = grid_to_world.call(path[0])
		var end: Vector2 = grid_to_world.call(path[path.size() - 1])
		return start.distance_to(end)
	var total: float = 0.0
	for i in range(path.size() - 1):
		var a: Vector2 = grid_to_world.call(path[i])
		var b: Vector2 = grid_to_world.call(path[i + 1])
		total += a.distance_to(b)
	return total


static func position_along_path(
	path: Array[Vector3i],
	distance: float,
	grid_to_world: Callable,
	wire_type: int = GridGraphEdge.WireType.STANDARD,
) -> Vector2:
	if path.size() < 2 or not grid_to_world.is_valid():
		return Vector2.ZERO
	var total: float = edge_length_cells(path, wire_type)
	var clamped: float = clampf(distance, 0.0, total)
	if clamped <= 0.0:
		return grid_to_world.call(path[0])
	if clamped >= total:
		return grid_to_world.call(path[path.size() - 1])

	if is_power_line_path(path, wire_type):
		var start: Vector2 = grid_to_world.call(path[0])
		var end: Vector2 = grid_to_world.call(path[path.size() - 1])
		if total <= PacketMovementConfig.PROGRESS_EPSILON:
			return start
		return start.lerp(end, clamped / total)

	var remaining: float = clamped
	for i in range(path.size() - 1):
		var segment_length: float = 1.0
		if remaining <= segment_length - PacketMovementConfig.PROGRESS_EPSILON:
			var seg_start: Vector2 = grid_to_world.call(path[i])
			var seg_end: Vector2 = grid_to_world.call(path[i + 1])
			return seg_start.lerp(seg_end, remaining / segment_length)
		remaining -= segment_length
	return grid_to_world.call(path[path.size() - 1])


## Position by physical distance along the rendered polyline (world units).
static func position_along_path_world(
	path: Array[Vector3i],
	distance_world: float,
	grid_to_world: Callable,
	wire_type: int = GridGraphEdge.WireType.STANDARD,
) -> Vector2:
	if path.size() < 2 or not grid_to_world.is_valid():
		return Vector2.ZERO
	var total: float = edge_length_world(path, grid_to_world, wire_type)
	if total <= PacketMovementConfig.PROGRESS_EPSILON:
		return grid_to_world.call(path[0])
	var clamped: float = clampf(distance_world, 0.0, total)
	if clamped <= 0.0:
		return grid_to_world.call(path[0])
	if clamped >= total:
		return grid_to_world.call(path[path.size() - 1])

	if is_power_line_path(path, wire_type):
		var start: Vector2 = grid_to_world.call(path[0])
		var end: Vector2 = grid_to_world.call(path[path.size() - 1])
		return start.lerp(end, clamped / total)

	var remaining: float = clamped
	for i in range(path.size() - 1):
		var seg_start: Vector2 = grid_to_world.call(path[i])
		var seg_end: Vector2 = grid_to_world.call(path[i + 1])
		var segment_length: float = seg_start.distance_to(seg_end)
		if segment_length <= PacketMovementConfig.PROGRESS_EPSILON:
			continue
		if remaining <= segment_length - PacketMovementConfig.PROGRESS_EPSILON:
			return seg_start.lerp(seg_end, remaining / segment_length)
		remaining -= segment_length
	return grid_to_world.call(path[path.size() - 1])


## Local path direction in world space at a physical distance along the polyline.
## Uses the same segment walk as position_along_path_world. Does not snap angles.
static func tangent_along_path_world(
	path: Array[Vector3i],
	distance_world: float,
	grid_to_world: Callable,
	wire_type: int = GridGraphEdge.WireType.STANDARD,
) -> Vector2:
	if path.size() < 2 or not grid_to_world.is_valid():
		return Vector2.RIGHT
	if is_power_line_path(path, wire_type):
		var start: Vector2 = grid_to_world.call(path[0])
		var end: Vector2 = grid_to_world.call(path[path.size() - 1])
		var delta: Vector2 = end - start
		return delta if delta.length_squared() > 0.0 else Vector2.RIGHT

	var total: float = edge_length_world(path, grid_to_world, wire_type)
	var remaining: float = clampf(distance_world, 0.0, total)
	var last_delta := Vector2.RIGHT
	for i in range(path.size() - 1):
		var seg_start: Vector2 = grid_to_world.call(path[i])
		var seg_end: Vector2 = grid_to_world.call(path[i + 1])
		var delta: Vector2 = seg_end - seg_start
		var segment_length: float = delta.length()
		if segment_length <= PacketMovementConfig.PROGRESS_EPSILON:
			continue
		last_delta = delta
		if remaining <= segment_length - PacketMovementConfig.PROGRESS_EPSILON:
			return delta
		remaining -= segment_length
	return last_delta


static func rotation_along_path_world(
	path: Array[Vector3i],
	distance_world: float,
	grid_to_world: Callable,
	wire_type: int = GridGraphEdge.WireType.STANDARD,
) -> float:
	return tangent_along_path_world(path, distance_world, grid_to_world, wire_type).angle()


static func _geometric_cell_distance(a: Vector3i, b: Vector3i) -> float:
	var dx: float = float(b.x - a.x)
	var dy: float = float(b.y - a.y)
	return sqrt(dx * dx + dy * dy)
