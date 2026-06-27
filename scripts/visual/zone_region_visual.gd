extends RefCounted
class_name ZoneRegionVisual

const CORNER_ARC_SEGMENTS := 6


static func draw_placed_regions(
	canvas: CanvasItem,
	cells_by_tier: Dictionary,
	cell_size: Vector2,
	corner_radius: float,
	outline_width: float,
) -> void:
	for tier_key in cells_by_tier.keys():
		var tier: int = int(tier_key)
		var cell_set: Dictionary = cells_by_tier[tier_key]
		for component in _connected_components(cell_set):
			_draw_component(
				canvas,
				component,
				tier,
				cell_size,
				corner_radius,
				outline_width,
				false,
			)


static func draw_preview_region(
	canvas: CanvasItem,
	cell_set: Dictionary,
	tier: int,
	cell_size: Vector2,
	corner_radius: float,
	outline_width: float,
	valid: bool,
) -> void:
	_draw_component(
		canvas,
		cell_set,
		tier,
		cell_size,
		corner_radius,
		outline_width,
		true,
		valid,
	)


static func _draw_component(
	canvas: CanvasItem,
	cell_set: Dictionary,
	tier: int,
	cell_size: Vector2,
	corner_radius: float,
	outline_width: float,
	is_preview: bool,
	preview_valid: bool = true,
) -> void:
	if cell_set.is_empty():
		return
	var fill := GlobalColours.tier_fill(tier)
	var outline := GlobalColours.tier_outline(tier)
	if is_preview:
		fill.a = GlobalColours.ZONE_PREVIEW_FILL_ALPHA if preview_valid else 0.12
		outline.a = GlobalColours.ZONE_PREVIEW_OUTLINE_ALPHA if preview_valid else 0.35
		if not preview_valid:
			outline = GlobalColours.WIRE_PREVIEW_INVALID
			outline.a = 0.55
	else:
		fill.a = GlobalColours.ZONE_FILL_ALPHA
		outline.a = GlobalColours.ZONE_OUTLINE_ALPHA

	var radius: float = minf(corner_radius, cell_size.x * 0.42)
	var outline_points := _build_rounded_outline(cell_set, cell_size, radius)
	if outline_points.size() >= 3:
		canvas.draw_colored_polygon(outline_points, fill)
		var closed := outline_points.duplicate()
		closed.append(outline_points[0])
		canvas.draw_polyline(closed, outline, outline_width, true)


static func _build_rounded_outline(
	cell_set: Dictionary,
	cell_size: Vector2,
	corner_radius: float,
) -> PackedVector2Array:
	var edges: Array = _collect_exterior_edges(cell_set)
	if edges.is_empty():
		return PackedVector2Array()
	var loop: PackedVector2Array = _chain_edges_to_polygon(edges)
	if loop.size() < 3:
		return loop
	return _round_orthogonal_corners(loop, corner_radius)


static func _collect_exterior_edges(cell_set: Dictionary) -> Array:
	var edges: Array = []
	for key in cell_set.keys():
		var coord: Vector2i = key as Vector2i
		var x: int = coord.x
		var y: int = coord.y
		if not cell_set.has(Vector2i(x, y - 1)):
			edges.append({"from": Vector2i(x, y), "to": Vector2i(x + 1, y)})
		if not cell_set.has(Vector2i(x + 1, y)):
			edges.append({"from": Vector2i(x + 1, y), "to": Vector2i(x + 1, y + 1)})
		if not cell_set.has(Vector2i(x, y + 1)):
			edges.append({"from": Vector2i(x + 1, y + 1), "to": Vector2i(x, y + 1)})
		if not cell_set.has(Vector2i(x - 1, y)):
			edges.append({"from": Vector2i(x, y + 1), "to": Vector2i(x, y)})
	return edges


static func _chain_edges_to_polygon(edges: Array) -> PackedVector2Array:
	var next_by_corner: Dictionary = {}
	for edge in edges:
		next_by_corner[edge["from"]] = edge["to"]

	var start: Vector2i = edges[0]["from"]
	for edge in edges:
		for corner in [edge["from"], edge["to"]]:
			if corner.y < start.y or (corner.y == start.y and corner.x < start.x):
				start = corner

	var loop := PackedVector2Array()
	var current: Vector2i = start
	var guard: int = 0
	while guard < 4096:
		loop.append(_corner_to_world(current))
		if not next_by_corner.has(current):
			break
		var next_corner: Vector2i = next_by_corner[current]
		if next_corner == start:
			break
		current = next_corner
		guard += 1
	return loop


static func _corner_to_world(corner: Vector2i) -> Vector2:
	var center := GridManager.grid_to_world(Vector3i(corner.x, corner.y, GameState.BASE))
	return center - GridManager.cell_size * 0.5


static func _round_orthogonal_corners(
	points: PackedVector2Array,
	radius: float,
) -> PackedVector2Array:
	if points.size() < 3:
		return points
	var clockwise := _polygon_is_clockwise(points)
	var rounded := PackedVector2Array()
	var count: int = points.size()
	for i in range(count):
		var prev: Vector2 = points[(i - 1 + count) % count]
		var curr: Vector2 = points[i]
		var next: Vector2 = points[(i + 1) % count]
		var incoming: Vector2 = (curr - prev).normalized()
		var outgoing: Vector2 = (next - curr).normalized()
		if absf(incoming.dot(outgoing)) > 0.05:
			rounded.append(curr)
			continue
		var turn: float = incoming.x * outgoing.y - incoming.y * outgoing.x
		var is_convex: bool = turn > 0.0 if not clockwise else turn < 0.0
		if not is_convex:
			rounded.append(curr)
			continue
		var max_trim: float = minf(
			prev.distance_to(curr) * 0.48,
			next.distance_to(curr) * 0.48,
		)
		var trim: float = minf(radius, max_trim)
		if trim <= 0.5:
			rounded.append(curr)
			continue
		var arc_start: Vector2 = curr + incoming * trim
		var arc_end: Vector2 = curr + outgoing * trim
		var bisector: Vector2 = incoming - outgoing
		if bisector.length_squared() < 0.001:
			rounded.append(curr)
			continue
		var arc_center: Vector2 = curr + bisector.normalized() * trim * sqrt(2.0)
		rounded.append(arc_start)
		_append_outward_arc(rounded, arc_center, arc_start, arc_end, trim)
	return rounded


static func _polygon_is_clockwise(points: PackedVector2Array) -> bool:
	var sum: float = 0.0
	for i in range(points.size()):
		var p1: Vector2 = points[i]
		var p2: Vector2 = points[(i + 1) % points.size()]
		sum += (p2.x - p1.x) * (p2.y + p1.y)
	return sum > 0.0


static func _append_outward_arc(
	points: PackedVector2Array,
	center: Vector2,
	start: Vector2,
	end: Vector2,
	arc_radius: float,
) -> void:
	var start_angle: float = (start - center).angle()
	var end_angle: float = (end - center).angle()
	var delta: float = end_angle - start_angle
	while delta <= -PI:
		delta += TAU
	while delta > PI:
		delta -= TAU
	if absf(delta) > PI * 0.5:
		if delta > 0.0:
			delta -= TAU
		else:
			delta += TAU
	var steps: int = maxi(2, CORNER_ARC_SEGMENTS)
	for step in range(1, steps):
		var t: float = float(step) / float(steps)
		var angle: float = start_angle + delta * t
		points.append(center + Vector2(cos(angle), sin(angle)) * arc_radius)
	points.append(end)


static func _connected_components(cell_set: Dictionary) -> Array:
	var unvisited: Dictionary = cell_set.duplicate()
	var components: Array = []
	while not unvisited.is_empty():
		var start: Vector2i = unvisited.keys()[0]
		var component: Dictionary = {}
		var queue: Array[Vector2i] = [start]
		unvisited.erase(start)
		component[start] = true
		while not queue.is_empty():
			var current: Vector2i = queue.pop_front()
			for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
				var neighbor: Vector2i = current + offset
				if not unvisited.has(neighbor):
					continue
				unvisited.erase(neighbor)
				component[neighbor] = true
				queue.append(neighbor)
		components.append(component)
	return components


static func cell_set_from_cells(cells: Array) -> Dictionary:
	var set: Dictionary = {}
	for cell in cells:
		if cell is Vector3i:
			set[Vector2i(cell.x, cell.y)] = true
		elif cell is Vector2i:
			set[cell] = true
	return set


static func collect_cells_by_tier(get_tier_fn: Callable) -> Dictionary:
	var by_tier: Dictionary = {}
	var draw_range := GridManager.draw_range
	var half_width: int = draw_range.x / 2
	var half_height: int = draw_range.y / 2
	for x in range(-half_width, half_width + 1):
		for y in range(-half_height, half_height + 1):
			var cell := Vector3i(x, y, GameState.BASE)
			var tier: int = int(get_tier_fn.call(cell))
			if tier <= 0:
				continue
			if not by_tier.has(tier):
				by_tier[tier] = {}
			by_tier[tier][Vector2i(x, y)] = true
	return by_tier
