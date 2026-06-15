extends RefCounted
class_name PathInterpolator

const PlacementDraft = preload("../placement_draft.gd")
const PacketMovementConfig = preload("packet_movement_config.gd")


static func validate_path(path: Array[Vector3i]) -> bool:
	if path.size() < 2:
		return false
	for i in range(1, path.size()):
		if not PlacementDraft.is_cardinal_adjacent(path[i - 1], path[i]):
			return false
	return true


static func edge_length_cells(path: Array[Vector3i]) -> float:
	if path.size() < 2:
		return -1.0
	return float(path.size() - 1)


static func position_along_path(
	path: Array[Vector3i],
	distance: float,
	grid_to_world: Callable,
) -> Vector2:
	if path.size() < 2 or not grid_to_world.is_valid():
		return Vector2.ZERO
	var total: float = edge_length_cells(path)
	var clamped: float = clampf(distance, 0.0, total)
	if clamped <= 0.0:
		return grid_to_world.call(path[0])
	if clamped >= total:
		return grid_to_world.call(path[path.size() - 1])

	var remaining: float = clamped
	for i in range(path.size() - 1):
		var segment_length: float = 1.0
		if remaining <= segment_length - PacketMovementConfig.PROGRESS_EPSILON:
			var start: Vector2 = grid_to_world.call(path[i])
			var end: Vector2 = grid_to_world.call(path[i + 1])
			return start.lerp(end, remaining / segment_length)
		remaining -= segment_length
	return grid_to_world.call(path[path.size() - 1])
