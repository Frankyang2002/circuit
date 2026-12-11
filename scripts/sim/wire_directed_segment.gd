extends RefCounted
class_name WireDirectedSegment

## Canonical key for a directed grid segment between two adjacent cells.
static func segment_key(from_cell: Vector3i, to_cell: Vector3i) -> String:
	return "%s>%s" % [str(from_cell), str(to_cell)]


static func collect_directed_segments(path: Array[Vector3i]) -> Array[Dictionary]:
	var segments: Array[Dictionary] = []
	if path.size() < 2:
		return segments
	for i in range(path.size() - 1):
		segments.append({"from": path[i], "to": path[i + 1]})
	return segments


static func path_has_reverse_overlap(
	path: Array[Vector3i],
	committed_segments: Dictionary,
) -> bool:
	if path.size() < 2:
		return false
	for i in range(path.size() - 1):
		var from_cell: Vector3i = path[i]
		var to_cell: Vector3i = path[i + 1]
		if committed_segments.has(segment_key(to_cell, from_cell)):
			return true
	return false
