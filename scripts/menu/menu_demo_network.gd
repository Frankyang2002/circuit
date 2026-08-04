extends RefCounted
class_name MenuDemoNetwork

const PathInterpolator = preload("../sim/packet/path_interpolator.gd")


static func grid_size_cells() -> Vector2i:
	return Vector2i(14, 11)


static func all_edge_paths() -> Array:
	var seen: Dictionary = {}
	var paths: Array = []
	for path in route_paths().values():
		var key := _path_signature(path)
		if seen.has(key):
			continue
		seen[key] = true
		paths.append(path)
	return paths


static func route_paths() -> Dictionary:
	var layer: int = GameState.BASE
	return {
		"uni_trunk": _path_key("uni_trunk", layer),
		"green_merge": _path_key("green_merge", layer),
		"trunk_east": _path_key("trunk_east", layer),
		"blue_trunk": _path_key("blue_trunk", layer),
		"branch_n1": _path_key("branch_n1", layer),
		"branch_n2": _path_key("branch_n2", layer),
		"branch_n5": _path_key("branch_n5", layer),
		"branch_s3": _path_key("branch_s3", layer),
		"branch_s8": _path_key("branch_s8", layer),
		"branch_s9": _path_key("branch_s9", layer),
		"branch_orange": _path_key("branch_orange", layer),
		"branch_red": _path_key("branch_red", layer),
		"branch_local_green": _path_key("branch_local_green", layer),
		"branch_remote_n": _path_key("branch_remote_n", layer),
		"branch_remote_s": _path_key("branch_remote_s", layer),
	}


static func generator_cells() -> Dictionary:
	var layer: int = GameState.BASE
	return {
		"uni": Vector3i(1, 7, layer),
		"green": Vector3i(1, 2, layer),
		"blue": Vector3i(12, 7, layer),
	}


static func sink_specs() -> Array[Dictionary]:
	var layer: int = GameState.BASE
	return [
		{"id": "s1", "cell": Vector3i(7, 1, layer), "tier": 1, "route": "branch_n1"},
		{"id": "s2", "cell": Vector3i(9, 2, layer), "tier": 2, "route": "branch_n2"},
		{"id": "s3", "cell": Vector3i(6, 9, layer), "tier": 1, "route": "branch_s3"},
		{"id": "s4", "cell": Vector3i(3, 1, layer), "tier": 1, "route": "branch_local_green"},
		{"id": "s5", "cell": Vector3i(11, 2, layer), "tier": 2, "route": "branch_n5"},
		{"id": "s6", "cell": Vector3i(13, 1, layer), "tier": 2, "route": "branch_remote_n"},
		{"id": "s7", "cell": Vector3i(13, 8, layer), "tier": 1, "route": "branch_remote_s"},
		{"id": "s8", "cell": Vector3i(10, 8, layer), "tier": 1, "route": "branch_s8"},
		{"id": "s9", "cell": Vector3i(8, 10, layer), "tier": 3, "route": "branch_s9"},
		{"id": "s10", "cell": Vector3i(5, 2, layer), "tier": 4, "route": "branch_orange"},
		{"id": "s11", "cell": Vector3i(3, 8, layer), "tier": 5, "route": "branch_red"},
	]


static func production_jobs() -> Array[Dictionary]:
	return [
		{"generator": "uni", "tier": 3, "route": "branch_s9", "interval": 10.0, "phase": 0.0},
		{"generator": "uni", "tier": 4, "route": "branch_orange", "interval": 12.0, "phase": 2.0},
		{"generator": "uni", "tier": 5, "route": "branch_red", "interval": 14.0, "phase": 4.5},
		{"generator": "uni", "tier": 2, "route": "branch_n5", "interval": 7.0, "phase": 1.4},
		{"generator": "uni", "tier": 2, "route": "branch_remote_n", "interval": 11.0, "phase": 4.0},
		{"generator": "green", "tier": 1, "route": "branch_n1", "interval": 5.0, "phase": 0.5},
		{"generator": "green", "tier": 1, "route": "branch_local_green", "interval": 5.5, "phase": 1.8},
		{"generator": "green", "tier": 1, "route": "branch_s3", "interval": 8.5, "phase": 2.5},
		{"generator": "green", "tier": 1, "route": "branch_s8", "interval": 9.0, "phase": 3.2},
		{"generator": "green", "tier": 1, "route": "branch_remote_s", "interval": 13.0, "phase": 9.0},
		{"generator": "blue", "tier": 2, "route": "branch_n2", "interval": 6.0, "phase": 0.0},
		{"generator": "blue", "tier": 2, "route": "branch_n5", "interval": 7.5, "phase": 1.2},
		{"generator": "blue", "tier": 2, "route": "branch_remote_n", "interval": 10.0, "phase": 5.5},
	]


static func sink_tier_for_route(route_key: String) -> int:
	for spec in sink_specs():
		if String(spec.get("route", "")) == route_key:
			return int(spec.get("tier", 0))
	return 0


static func is_delivery_allowed(generator_id: String, packet_tier: int, route_key: String) -> bool:
	var sink_tier: int = sink_tier_for_route(route_key)
	if sink_tier <= 0 or packet_tier != sink_tier:
		return false
	match generator_id:
		"uni":
			return true
		"green":
			return packet_tier == 1
		"blue":
			return packet_tier == 2
		_:
			return false


static func validate_network() -> bool:
	for path in all_edge_paths():
		if not PathInterpolator.validate_path(path):
			return false
	for spec in production_jobs():
		var generator_id: String = String(spec.get("generator", ""))
		var route_key: String = String(spec.get("route", ""))
		var packet_tier: int = int(spec.get("tier", 0))
		if not is_delivery_allowed(generator_id, packet_tier, route_key):
			return false
		var delivery_path: Array[Vector3i] = compose_delivery_path(generator_id, route_key)
		if not PathInterpolator.validate_path(delivery_path):
			return false
		var gen_cell: Vector3i = generator_cells().get(generator_id, Vector3i.ZERO)
		if delivery_path.is_empty() or delivery_path[0] != gen_cell:
			return false
	return true


## Full wire path from a generator cell through the shared network to a sink route.
static func compose_delivery_path(generator_id: String, route_key: String) -> Array[Vector3i]:
	var branch: Array[Vector3i] = route_paths().get(route_key, [] as Array[Vector3i])
	if branch.is_empty():
		return [] as Array[Vector3i]
	var approach: Array[Vector3i] = _approach_path(generator_id, route_key, branch[0])
	if approach.is_empty():
		return branch.duplicate()
	return _concat_paths(approach, branch)


static func topology_summary() -> Dictionary:
	return {
		"generators": 3,
		"sinks": sink_specs().size(),
		"routes": route_paths().size(),
		"grid": grid_size_cells(),
	}


static func _path_signature(path: Array[Vector3i]) -> String:
	var parts: PackedStringArray = []
	for cell in path:
		parts.append("%d,%d" % [cell.x, cell.y])
	return "|".join(parts)


static func _path_key(key: String, layer: int) -> Array[Vector3i]:
	match key:
		"uni_trunk":
			return _cells(
				[
					Vector2i(1, 7), Vector2i(2, 7), Vector2i(3, 7), Vector2i(4, 7),
					Vector2i(4, 6), Vector2i(4, 5),
				],
				layer,
			)
		"green_merge":
			return _cells(
				[
					Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2),
					Vector2i(4, 3), Vector2i(4, 4), Vector2i(4, 5),
				],
				layer,
			)
		"trunk_east":
			return _cells(
				[
					Vector2i(4, 5), Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5),
					Vector2i(8, 5), Vector2i(9, 5), Vector2i(10, 5), Vector2i(11, 5),
				],
				layer,
			)
		"blue_trunk":
			return _cells(
				[Vector2i(12, 7), Vector2i(12, 6), Vector2i(12, 5), Vector2i(11, 5)],
				layer,
			)
		"branch_n1":
			return _cells(
				[
					Vector2i(7, 5), Vector2i(7, 4), Vector2i(7, 3), Vector2i(7, 2), Vector2i(7, 1),
				],
				layer,
			)
		"branch_n2":
			return _cells(
				[Vector2i(9, 5), Vector2i(9, 4), Vector2i(9, 3), Vector2i(9, 2)],
				layer,
			)
		"branch_n5":
			return _cells(
				[Vector2i(11, 5), Vector2i(11, 4), Vector2i(11, 3), Vector2i(11, 2)],
				layer,
			)
		"branch_s3":
			return _cells(
				[Vector2i(6, 5), Vector2i(6, 6), Vector2i(6, 7), Vector2i(6, 8), Vector2i(6, 9)],
				layer,
			)
		"branch_s8":
			return _cells(
				[
					Vector2i(6, 8), Vector2i(7, 8), Vector2i(8, 8), Vector2i(9, 8), Vector2i(10, 8),
				],
				layer,
			)
		"branch_s9":
			return _cells([Vector2i(8, 8), Vector2i(8, 9), Vector2i(8, 10)], layer)
		"branch_orange":
			return _cells([Vector2i(5, 5), Vector2i(5, 4), Vector2i(5, 3), Vector2i(5, 2)], layer)
		"branch_red":
			return _cells([Vector2i(3, 7), Vector2i(3, 8)], layer)
		"branch_local_green":
			return _cells([Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 1)], layer)
		"branch_remote_n":
			return _cells(
				[
					Vector2i(11, 5), Vector2i(12, 5), Vector2i(13, 5), Vector2i(13, 4),
					Vector2i(13, 3), Vector2i(13, 2), Vector2i(13, 1),
				],
				layer,
			)
		"branch_remote_s":
			return _cells(
				[
					Vector2i(11, 5), Vector2i(11, 6), Vector2i(11, 7), Vector2i(11, 8),
					Vector2i(12, 8), Vector2i(13, 8),
				],
				layer,
			)
		_:
			return [] as Array[Vector3i]


static func _cells(points: Array[Vector2i], layer: int) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for point in points:
		path.append(Vector3i(point.x, point.y, layer))
	return path


static func _generator_trunk_path(generator_id: String) -> Array[Vector3i]:
	match generator_id:
		"uni":
			return route_paths().get("uni_trunk", [] as Array[Vector3i])
		"green":
			return route_paths().get("green_merge", [] as Array[Vector3i])
		"blue":
			return route_paths().get("blue_trunk", [] as Array[Vector3i])
		_:
			return [] as Array[Vector3i]


static func _concat_paths(a: Array[Vector3i], b: Array[Vector3i]) -> Array[Vector3i]:
	if a.is_empty():
		return b.duplicate()
	if b.is_empty():
		return a.duplicate()
	var result: Array[Vector3i] = a.duplicate()
	var start_index := 0
	if result[result.size() - 1] == b[0]:
		start_index = 1
	for index in range(start_index, b.size()):
		result.append(b[index])
	return result


static func _slice_path(path: Array[Vector3i], from_cell: Vector3i, to_cell: Vector3i) -> Array[Vector3i]:
	var from_index: int = path.find(from_cell)
	var to_index: int = path.find(to_cell)
	if from_index == -1 or to_index == -1:
		return [] as Array[Vector3i]
	if from_index <= to_index:
		return path.slice(from_index, to_index + 1)
	var segment: Array[Vector3i] = path.slice(to_index, from_index + 1)
	segment.reverse()
	return segment


static func _trunk_subpath(from_cell: Vector3i, to_cell: Vector3i) -> Array[Vector3i]:
	return _slice_path(route_paths().get("trunk_east", [] as Array[Vector3i]), from_cell, to_cell)


static func _standard_trunk_approach(generator_id: String, junction: Vector3i) -> Array[Vector3i]:
	var gen_cell: Vector3i = generator_cells().get(generator_id, Vector3i.ZERO)
	var trunk: Array[Vector3i] = _generator_trunk_path(generator_id)
	if trunk.is_empty():
		return [] as Array[Vector3i]
	if junction in trunk:
		return _slice_path(trunk, gen_cell, junction)
	var trunk_link: Array[Vector3i] = _trunk_subpath(trunk[trunk.size() - 1], junction)
	if trunk_link.is_empty():
		return [] as Array[Vector3i]
	return _concat_paths(trunk, trunk_link)


static func _approach_path(generator_id: String, route_key: String, branch_start: Vector3i) -> Array[Vector3i]:
	var layer: int = GameState.BASE
	if route_key == "branch_local_green" and generator_id == "green":
		return [] as Array[Vector3i]
	if route_key == "branch_red" and generator_id == "uni":
		var gen_cell: Vector3i = generator_cells()["uni"]
		return _slice_path(route_paths()["uni_trunk"], gen_cell, branch_start)
	if route_key == "branch_s8":
		var trunk_part: Array[Vector3i] = _standard_trunk_approach(generator_id, Vector3i(6, 5, layer))
		var spur: Array[Vector3i] = _cells(
			[Vector2i(6, 5), Vector2i(6, 6), Vector2i(6, 7), Vector2i(6, 8)],
			layer,
		)
		return _concat_paths(trunk_part, spur)
	if route_key == "branch_s9":
		var trunk_part: Array[Vector3i] = _standard_trunk_approach(generator_id, Vector3i(6, 5, layer))
		var spur: Array[Vector3i] = _cells(
			[
				Vector2i(6, 5), Vector2i(6, 6), Vector2i(6, 7), Vector2i(6, 8),
				Vector2i(7, 8), Vector2i(8, 8),
			],
			layer,
		)
		return _concat_paths(trunk_part, spur)
	return _standard_trunk_approach(generator_id, branch_start)
