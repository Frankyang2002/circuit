extends RefCounted
class_name WirePathGeometry

const SHEATH_WIDTH: float = 18.0
const CORE_WIDTH: float = 10.0
## Legacy uniform multiplier (core still uses this).
const POWER_LINE_WIDTH_MULT: float = 0.45
## Outer border slightly thicker than the old uniform power-line scale.
const POWER_LINE_SHEATH_WIDTH_MULT: float = 0.58
const POWER_LINE_SHEATH_WIDTH: float = SHEATH_WIDTH * POWER_LINE_SHEATH_WIDTH_MULT
const POWER_LINE_CORE_WIDTH: float = CORE_WIDTH * POWER_LINE_WIDTH_MULT
## Small centre fill matching cable core width at corners / T / cross junctions.
const JOINT_RADIUS: float = CORE_WIDTH * 0.5
const JOINT_STROKE_WIDTH: float = 1.5
const JOINT_POINTS: int = 16
const HIGHLIGHT_WIDTH: float = 1.5


static func build_ordered_path(
	cells: Array[Vector3i],
	proposed_end: Vector3i = Vector3i.ZERO,
	append_proposed: bool = false,
) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		if path.is_empty() or path[path.size() - 1] != cell:
			path.append(cell)
	if (
		append_proposed
		and proposed_end != Vector3i.ZERO
		and not path.is_empty()
		and path[path.size() - 1] != proposed_end
	):
		path.append(proposed_end)
	return path


static func derive(path: Array[Vector3i]) -> Dictionary:
	var segments: Array = []
	var turn_joints: Array[Vector3i] = []
	if path.size() < 2:
		return {
			"path": path,
			"segments": segments,
			"turn_joints": turn_joints,
			"wire_joint_cells": [] as Array[Vector3i],
			"start": path[0] if not path.is_empty() else Vector3i.ZERO,
			"end": path[path.size() - 1] if not path.is_empty() else Vector3i.ZERO,
		}

	for i in range(path.size() - 1):
		segments.append({"from": path[i], "to": path[i + 1]})

	for i in range(1, path.size() - 1):
		var prev_dir := path[i] - path[i - 1]
		var next_dir := path[i + 1] - path[i]
		if prev_dir != next_dir:
			turn_joints.append(path[i])

	var wire_joint_cells: Array[Vector3i] = []
	for i in range(1, path.size() - 1):
		wire_joint_cells.append(path[i])

	return {
		"path": path,
		"segments": segments,
		"turn_joints": turn_joints,
		"wire_joint_cells": wire_joint_cells,
		"start": path[0],
		"end": path[path.size() - 1],
	}


static func point_to_segment_distance(point: Vector2, seg_start: Vector2, seg_end: Vector2) -> float:
	var seg := seg_end - seg_start
	var length_sq := seg.length_squared()
	if length_sq <= 0.000001:
		return point.distance_to(seg_start)
	var t := clampf(((point - seg_start).dot(seg)) / length_sq, 0.0, 1.0)
	var projection := seg_start + seg * t
	return point.distance_to(projection)


static func path_segment_distance(
	point: Vector2,
	path: Array[Vector3i],
	grid_to_world: Callable,
) -> float:
	if path.size() < 2:
		return INF
	var best := INF
	for i in range(path.size() - 1):
		var start: Vector2 = grid_to_world.call(path[i])
		var end: Vector2 = grid_to_world.call(path[i + 1])
		best = minf(best, point_to_segment_distance(point, start, end))
	return best


static func make_joint_points(radius: float = JOINT_RADIUS, point_count: int = JOINT_POINTS) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for i in point_count:
		var angle := TAU * i / point_count
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	return points
