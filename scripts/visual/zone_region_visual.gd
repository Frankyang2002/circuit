extends RefCounted
class_name ZoneRegionVisual

const TerritoryVisualsScript = preload("res://scripts/map/territory_visuals.gd")
const MapRuntimeAccess = preload("res://scripts/map/map_runtime_access.gd")
const GlobalColoursScript = preload("res://autoloader/GlobalColours.gd")
const CORNER_ARC_SEGMENTS := 5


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
		_draw_component(
			canvas,
			cell_set,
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
	var fill := GlobalColoursScript.tier_fill(tier)
	var outline := GlobalColoursScript.tier_outline(tier)
	if is_preview:
		fill.a = GlobalColoursScript.ZONE_PREVIEW_FILL_ALPHA if preview_valid else 0.12
		outline.a = GlobalColoursScript.ZONE_PREVIEW_OUTLINE_ALPHA if preview_valid else 0.35
		if not preview_valid:
			outline = GlobalColoursScript.WIRE_PREVIEW_INVALID
			outline.a = 0.55
	else:
		fill.a = GlobalColoursScript.ZONE_FILL_ALPHA
		outline.a = GlobalColoursScript.ZONE_OUTLINE_ALPHA

	var radius: float = minf(corner_radius, minf(cell_size.x, cell_size.y) * 0.42)
	for key in cell_set.keys():
		var coord: Vector2i = key as Vector2i
		var cell_fill := fill
		var cell_outline := outline
		var map_runtime = MapRuntimeAccess.get_runtime()
		if not is_preview and map_runtime != null and map_runtime.active:
			var state: int = map_runtime.get_territory_state(coord)
			var fill_alpha: float = cell_fill.a
			var outline_alpha: float = cell_outline.a
			cell_fill = TerritoryVisualsScript.apply(cell_fill, state)
			cell_outline = TerritoryVisualsScript.apply(cell_outline, state)
			cell_fill.a = fill_alpha
			cell_outline.a = outline_alpha
		var points := _build_cell_polygon(cell_set, coord, cell_size, radius)
		if points.size() < 3:
			continue
		canvas.draw_colored_polygon(points, cell_fill)
		_draw_cell_exterior_outline(
			canvas,
			cell_set,
			coord,
			cell_size,
			radius,
			cell_outline,
			outline_width,
		)


static func _build_cell_polygon(
	cell_set: Dictionary,
	coord: Vector2i,
	cell_size: Vector2,
	radius: float,
) -> PackedVector2Array:
	var x: int = coord.x
	var y: int = coord.y
	var has_up := cell_set.has(Vector2i(x, y - 1))
	var has_down := cell_set.has(Vector2i(x, y + 1))
	var has_left := cell_set.has(Vector2i(x - 1, y))
	var has_right := cell_set.has(Vector2i(x + 1, y))

	var center := GridManager.grid_to_world(Vector3i(x, y, GameState.BASE))
	var half := cell_size * 0.5
	var left: float = center.x - half.x
	var top: float = center.y - half.y
	var right: float = center.x + half.x
	var bottom: float = center.y + half.y
	var r: float = minf(radius, minf(half.x, half.y) * 0.48)

	return _rounded_rect_points(
		left,
		top,
		right,
		bottom,
		r,
		not has_up and not has_left,
		not has_up and not has_right,
		not has_down and not has_right,
		not has_down and not has_left,
	)


static func _draw_cell_exterior_outline(
	canvas: CanvasItem,
	cell_set: Dictionary,
	coord: Vector2i,
	cell_size: Vector2,
	radius: float,
	color: Color,
	width: float,
) -> void:
	var x: int = coord.x
	var y: int = coord.y
	var has_up := cell_set.has(Vector2i(x, y - 1))
	var has_down := cell_set.has(Vector2i(x, y + 1))
	var has_left := cell_set.has(Vector2i(x - 1, y))
	var has_right := cell_set.has(Vector2i(x + 1, y))
	var round_tl := not has_up and not has_left
	var round_tr := not has_up and not has_right
	var round_br := not has_down and not has_right
	var round_bl := not has_down and not has_left

	var center := GridManager.grid_to_world(Vector3i(x, y, GameState.BASE))
	var half := cell_size * 0.5
	var left: float = center.x - half.x
	var top: float = center.y - half.y
	var right: float = center.x + half.x
	var bottom: float = center.y + half.y
	var r: float = maxf(0.0, minf(radius, minf(half.x, half.y) * 0.48))

	if round_tl:
		_draw_polyline(canvas, _arc_points(Vector2(left + r, top + r), r, PI, PI * 1.5), color, width)
	if round_tr:
		_draw_polyline(canvas, _arc_points(Vector2(right - r, top + r), r, PI * 1.5, TAU), color, width)
	if round_br:
		_draw_polyline(canvas, _arc_points(Vector2(right - r, bottom - r), r, 0.0, PI * 0.5), color, width)
	if round_bl:
		_draw_polyline(canvas, _arc_points(Vector2(left + r, bottom - r), r, PI * 0.5, PI), color, width)

	if not has_up:
		var top_edge := PackedVector2Array()
		top_edge.append(Vector2(left + r, top) if round_tl else Vector2(left, top))
		top_edge.append(Vector2(right - r, top) if round_tr else Vector2(right, top))
		_draw_polyline(canvas, top_edge, color, width)

	if not has_right:
		var right_edge := PackedVector2Array()
		right_edge.append(Vector2(right, top + r) if round_tr else Vector2(right, top))
		right_edge.append(Vector2(right, bottom - r) if round_br else Vector2(right, bottom))
		_draw_polyline(canvas, right_edge, color, width)

	if not has_down:
		var bottom_edge := PackedVector2Array()
		bottom_edge.append(Vector2(right - r, bottom) if round_br else Vector2(right, bottom))
		bottom_edge.append(Vector2(left + r, bottom) if round_bl else Vector2(left, bottom))
		_draw_polyline(canvas, bottom_edge, color, width)

	if not has_left:
		var left_edge := PackedVector2Array()
		left_edge.append(Vector2(left, bottom - r) if round_bl else Vector2(left, bottom))
		left_edge.append(Vector2(left, top + r) if round_tl else Vector2(left, top))
		_draw_polyline(canvas, left_edge, color, width)


static func _draw_polyline(
	canvas: CanvasItem,
	points: PackedVector2Array,
	color: Color,
	width: float,
) -> void:
	if points.size() >= 2:
		canvas.draw_polyline(points, color, width, false)


static func _arc_points(
	center: Vector2,
	radius: float,
	start_angle: float,
	end_angle: float,
) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps: int = maxi(2, CORNER_ARC_SEGMENTS)
	for step in range(steps + 1):
		var t: float = float(step) / float(steps)
		var angle: float = lerpf(start_angle, end_angle, t)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return points


static func _rounded_rect_points(
	left: float,
	top: float,
	right: float,
	bottom: float,
	radius: float,
	round_tl: bool,
	round_tr: bool,
	round_br: bool,
	round_bl: bool,
) -> PackedVector2Array:
	var points := PackedVector2Array()
	var r: float = maxf(0.0, minf(radius, minf(right - left, bottom - top) * 0.5))

	if r <= 0.5:
		points.append(Vector2(left, top))
		points.append(Vector2(right, top))
		points.append(Vector2(right, bottom))
		points.append(Vector2(left, bottom))
		return points

	if round_tl:
		_append_arc(points, Vector2(left + r, top + r), r, PI, PI * 1.5)
	else:
		points.append(Vector2(left, top))

	if round_tr:
		points.append(Vector2(right - r, top))
		_append_arc(points, Vector2(right - r, top + r), r, PI * 1.5, TAU)
	else:
		points.append(Vector2(right, top))

	if round_br:
		points.append(Vector2(right, bottom - r))
		_append_arc(points, Vector2(right - r, bottom - r), r, 0.0, PI * 0.5)
	else:
		points.append(Vector2(right, bottom))

	if round_bl:
		points.append(Vector2(left + r, bottom))
		_append_arc(points, Vector2(left + r, bottom - r), r, PI * 0.5, PI)
	else:
		points.append(Vector2(left, bottom))

	if round_tl:
		points.append(Vector2(left, top + r))

	return points


static func _append_arc(
	points: PackedVector2Array,
	center: Vector2,
	radius: float,
	start_angle: float,
	end_angle: float,
) -> void:
	var steps: int = maxi(2, CORNER_ARC_SEGMENTS)
	for step in range(steps + 1):
		if step == 0 and not points.is_empty():
			continue
		var t: float = float(step) / float(steps)
		var angle: float = lerpf(start_angle, end_angle, t)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)


static func cell_set_from_cells(cells: Array) -> Dictionary:
	var set: Dictionary = {}
	for cell in cells:
		if cell is Vector3i:
			set[Vector2i(cell.x, cell.y)] = true
		elif cell is Vector2i:
			set[cell] = true
	return set


static func group_coords_by_tier(coords: Dictionary, get_tier_fn: Callable) -> Dictionary:
	var by_tier: Dictionary = {}
	for key in coords.keys():
		var coord: Vector2i = key as Vector2i
		var tier: int = int(get_tier_fn.call(Vector3i(coord.x, coord.y, GameState.BASE)))
		if tier <= 0:
			continue
		if not by_tier.has(tier):
			by_tier[tier] = {}
		by_tier[tier][coord] = true
	return by_tier


static func collect_cells_by_tier(get_tier_fn: Callable) -> Dictionary:
	var by_tier: Dictionary = {}
	var half_width: int = GridManager.draw_range.x / 2
	var half_height: int = GridManager.draw_range.y / 2
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active:
		var visual_half: Vector2i = map_runtime.get_visual_half_extents()
		half_width = visual_half.x
		half_height = visual_half.y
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
